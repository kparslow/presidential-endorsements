# =============================================================================
# scope_source4_ballotpedia.R
#
# Purpose: Keep the Source 4 (Ballotpedia) rows whose endorser is in scope for
#          version 1: a sitting governor (states and territories), U.S. senator, U.S.
#          representative or non-voting delegate to Congress.
#
# Input:  data/04_standardized/source4_ballotpedia_standardized.csv
#         data/05_scoped/source1-3 *_scoped.csv and *_excluded.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/crosswalks/endorser_names.csv (id_state only)
#         data/lookups/crosswalks/nicknames.csv
#         data/lookups/crosswalks/scope_overrides.csv (see Overrides below)
#         data/lookups/crosswalks/scope_source4_identity_review.csv
#         data/lookups/crosswalks/scope_source4_contest_review.csv
#         (both review files are written by this script and edited in Excel)
# Output: data/05_scoped/source4_ballotpedia_scoped.csv   (in-scope rows)
#         data/05_scoped/source4_ballotpedia_excluded.csv (out and review
#         rows, with scope_status)
#
# Steps, in order. Each row is settled by the first step that applies.
#
#   1. Link dates. src_link_date is read from the evidence link
#      (endorsement_evidence), with src_link_date_type:
#        "tweet"   X/Twitter status link; the post ID encodes its time
#        "url"     a date in the link's path (/2016/03/01/ or 2016-03-01)
#        "wayback" a Wayback Machine capture date: the endorsement was made
#                  on or before it (an upper bound, not a date)
#      "tweet" and "url" dates are used when date is blank.
#   2. Description. Rows with an endorser_description are in if it names a
#      current in-scope office (list below) and out otherwise. Not used for
#      the 2016 page (bp_2016_endorsements), whose descriptions are not the
#      office held on the date: on the endorsement tables they are the
#      table's title ("U.S. Representative" for every member listed, sitting
#      or not; "Former presidential candidate" for sitting senators such as
#      Lindsey Graham), and on the candidate tables they are the person's
#      office when the page was last edited (Mike Pence is "Vice President of
#      the United States" for a May 2016 endorsement made as governor). These
#      rows go to steps 3 and 4, which test the office held on the date.
#   3. Borrowed description. A row not settled by step 2 takes the scope status
#      of the same endorser (first and last name) in the same contest in
#      Sources 1-3, when those rows agree.
#   4. Roster. The rest are matched to the roster by first and last name,
#      within the endorser's state (endorser_state, else id_state from
#      endorser_names.csv; nationwide when neither is known).
#        Dated rows (date, or a tweet/url link date): in if exactly one
#        matched person held office on the date (start <= date < end); out
#        if none did; identity review if several did.
#        Undated rows: the window is January 1 two years before the contest
#        year to December 31 of the contest year, ending earlier at a
#        wayback date. In if the matched person held office for the whole
#        window, or started during it and held office to its end; out if at
#        no point in it; contest review if for part of it.
#        No name match: if a roster person with the same surname and state
#        held office on the date (or in the window), identity review;
#        otherwise out.
#      Consecutive terms in one office are merged (roster_spans()), so the
#      days between a term's end and the next swearing-in are not a gap.
#
# Review files (Excel; save as CSV; re-run). Decisions are never overwritten,
# and keys the data no longer flags stay in the file and are listed in the
# Console.
#   scope_source4_identity_review.csv, one row per endorser + state:
#     enter a roster endorser_id from possible_matches (or another roster
#     ID), or "none" if the endorser is not in the roster. The next run
#     applies the date test or the window to that person.
#   scope_source4_contest_review.csv, one row per roster person + contest:
#     enter "in" or "out" in scope_decision.
#
# Overrides: data/lookups/crosswalks/scope_overrides.csv (source_row_key,
# scope_decision "in"/"out", reason) is applied after every rule and review
# decision, for rows the rules classify wrongly (e.g. a description naming an
# earlier office). Edit it in the RStudio text editor and re-run.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)
library(purrr)
library(tidyr)

source("scripts/functions/paths.R")
source("scripts/functions/endorser_key.R")
source("scripts/functions/roster_match.R")

in_path         <- file.path(dir_standardized, "source4_ballotpedia_standardized.csv")
identity_path   <- file.path(dir_crosswalk, "scope_source4_identity_review.csv")
contest_path    <- file.path(dir_crosswalk, "scope_source4_contest_review.csv")
scoped_path     <- file.path(dir_scoped, "source4_ballotpedia_scoped.csv")
excluded_path   <- file.path(dir_scoped, "source4_ballotpedia_excluded.csv")

dir.create(dir_scoped, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
std <- read_text(in_path)
stopifnot(nrow(std) == 4735, !anyDuplicated(std$source_row_key))
std_names <- names(std)

roster    <- read_text(file.path(dir_reference, "officeholders.csv"))
nicknames <- read_text(file.path(dir_crosswalk, "nicknames.csv"))
id_states <- read_text(file.path(dir_crosswalk, "endorser_names.csv")) |>
  select(endorser = endorser_raw, endorser_state, id_state)

spans <- roster_spans(roster)
rnames <- roster_names(roster, nicknames)

# ---- 1. Link dates ----------------------------------------------------------
# Tweet IDs since November 2010 hold the posting time: the ID shifted right
# by 22 bits is milliseconds since 2010-11-04 01:42:54.657 UTC. Dividing by
# 2^22 does the shift; a double loses only bits that the shift drops anyway.
tweet_date <- function(id) {
  ms <- floor(as.numeric(id) / 2^22) + 1288834974657
  d <- as.Date(as.POSIXct(ms / 1000, origin = "1970-01-01", tz = "UTC"))
  if_else(d >= as.Date("2010-11-04") & d <= Sys.Date(), d, as.Date(NA))
}

link <- std$endorsement_evidence
tweet_id <- str_match(link, "(?:twitter|x)\\.com/[^/]+/status(?:es)?/(\\d+)")[, 2]
url_ymd  <- str_match(link, "/((?:19|20)\\d\\d)/(\\d{1,2})/(\\d{1,2})(?:/|$)")
url_iso  <- str_match(link, "[/_-]((?:19|20)\\d\\d)-(\\d\\d)-(\\d\\d)")
wayback  <- str_match(link, "web\\.archive\\.org/web/(\\d{8})")[, 2]

link_tweet   <- tweet_date(tweet_id)
# A format string makes impossible dates (and "NA-NA-NA") NA instead of an error
link_url     <- coalesce(
  as.Date(paste(url_ymd[, 2], url_ymd[, 3], url_ymd[, 4], sep = "-"), format = "%Y-%m-%d"),
  as.Date(paste(url_iso[, 2], url_iso[, 3], url_iso[, 4], sep = "-"), format = "%Y-%m-%d"))
link_wayback <- as.Date(wayback, format = "%Y%m%d")

std <- std |>
  mutate(
    src_link_date_type = case_when(!is.na(link_tweet)   ~ "tweet",
                                   !is.na(link_url)     ~ "url",
                                   !is.na(link_wayback) ~ "wayback"),
    src_link_date = format(coalesce(link_tweet, link_url, link_wayback))
  )

cat("\n=== Link dates by file ===\n")
print(count(std, src_file, src_link_date_type))

# ---- 2. Description ---------------------------------------------------------
in_scope_descriptions <- c(
  "U.S. Representative", "U.S. Rep.", "U.S. Senator", "U.S. Sen.",
  "Governor", "Gov.", "Indiana Governor", "Iowa Gov.", "New Hampshire Gov.",
  "Vermont Gov."
)

no_description_step <- "bp_2016_endorsements"   # see step 2 in the header

std <- std |>
  mutate(use_description = !is.na(endorser_description) &
                           !src_file %in% no_description_step,
         step = if_else(use_description, "description", NA),
         scope_status = case_when(
           !use_description ~ NA,
           endorser_description %in% in_scope_descriptions ~ "in",
           .default = "out")) |>
  select(-use_description)

cat("\n=== Step 2: descriptions classified out ===\n")
print(count(filter(std, step == "description", scope_status == "out"),
            endorser_description, sort = TRUE), n = Inf)

# ---- 3. Borrowed description ------------------------------------------------
other_files <- c("source1_party_decides", "source2_fivethirtyeight", "source3_dia")
other <- map(other_files, \(f) bind_rows(
  read_text(file.path(dir_scoped, paste0(f, "_scoped.csv"))) |>
    mutate(scope_status = "in"),
  read_text(file.path(dir_scoped, paste0(f, "_excluded.csv"))))) |>
  bind_rows() |>
  filter(scope_status %in% c("in", "out")) |>
  mutate(name_key = first_last_key(endorser_key(endorser, nicknames))) |>
  filter(!is.na(name_key)) |>
  group_by(name_key, contest_id) |>
  summarise(borrowed = if (n_distinct(scope_status) == 1) first(scope_status)
                       else NA_character_,
            .groups = "drop") |>
  filter(!is.na(borrowed))

std <- std |>
  mutate(name_key = first_last_key(endorser_key(endorser, nicknames)),
         surname  = key_surname(endorser_key(endorser, nicknames))) |>
  left_join(other, by = c("name_key", "contest_id")) |>
  mutate(step = if_else(is.na(step) & !is.na(borrowed), "borrowed", step),
         scope_status = coalesce(scope_status, borrowed)) |>
  select(-borrowed)

# ---- 4. Roster --------------------------------------------------------------
r <- std |>
  filter(is.na(step)) |>
  left_join(id_states, by = c("endorser", "endorser_state")) |>
  mutate(
    match_state = coalesce(endorser_state, id_state),
    test_date   = case_when(!is.na(date) ~ as.Date(date),
                            src_link_date_type %in% c("tweet", "url") ~
                              as.Date(src_link_date)),
    win_start   = as.Date(paste0(as.integer(year) - 2, "-01-01")),
    win_end     = pmin(as.Date(paste0(as.integer(year) + 1, "-01-01")),
                       if_else(src_link_date_type == "wayback",
                               as.Date(src_link_date) + 1, as.Date(NA)),
                       na.rm = TRUE)
  ) |>
  select(source_row_key, endorser, match_state, contest_id, name_key, surname,
         test_date, win_start, win_end)

# Identity decisions entered so far
identity_old <- if (file.exists(identity_path)) read_text(identity_path) else
  tibble(endorser = character(), match_state = character(),
         endorser_id = character())
stopifnot(all(is.na(identity_old$endorser_id) |
              identity_old$endorser_id %in% c("none", roster$endorser_id)))
decided <- filter(identity_old, !is.na(endorser_id)) |>
  select(endorser, match_state, decided_id = endorser_id)
r <- left_join(r, decided, by = c("endorser", "match_state"))

# Candidates: the decided person, else everyone with the same name key
# (in the same state when the state is known)
by_decision <- r |> filter(!is.na(decided_id), decided_id != "none") |>
  transmute(source_row_key, endorser_id = decided_id)
by_name <- bind_rows(
  r |> filter(is.na(decided_id), !is.na(match_state)) |>
    inner_join(distinct(rnames, endorser_id, state, name_key),
               by = c("name_key", "match_state" = "state"),
               relationship = "many-to-many"),
  r |> filter(is.na(decided_id), is.na(match_state)) |>
    inner_join(distinct(rnames, endorser_id, name_key), by = "name_key",
               relationship = "many-to-many")
) |> distinct(source_row_key, endorser_id)
candidates <- bind_rows(by_decision, by_name)

# Surname fallback: same surname and state, for rows with no name match
by_surname <- r |>
  filter(is.na(decided_id), !is.na(match_state),
         !source_row_key %in% by_name$source_row_key) |>
  inner_join(distinct(rnames, endorser_id, state, surname),
             by = c("surname", "match_state" = "state"),
             relationship = "many-to-many") |>
  distinct(source_row_key, endorser_id)

# Spans of each candidate, tested against the row's date or window
test_spans <- function(cand) {
  cand |>
    inner_join(select(r, source_row_key, test_date, win_start, win_end),
               by = "source_row_key") |>
    inner_join(spans, by = "endorser_id", relationship = "many-to-many") |>
    mutate(hit = if_else(!is.na(test_date),
                         start <= test_date & test_date < end,
                         start < win_end & end > win_start)) |>
    filter(hit)
}
hits    <- test_spans(candidates)
sur_hit <- test_spans(by_surname)

# Coverage of the window by one person: union of their spans
coverage <- function(h) {
  h |>
    arrange(source_row_key, start) |>
    group_by(source_row_key) |>
    summarise(
      first_start = min(start),
      last_end    = max(end),
      gapless     = all(as.numeric(start[-1]) <=
                          cummax(as.numeric(end))[-n()] + 7),
      win_start = first(win_start), win_end = first(win_end),
      .groups = "drop") |>
    mutate(cover = case_when(
      gapless & first_start <= win_start & last_end >= win_end ~ "whole",
      gapless & first_start >  win_start & last_end >= win_end ~ "started in window",
      .default = "part"))
}

row_hits <- hits |>
  group_by(source_row_key) |>
  summarise(n_people = n_distinct(endorser_id),
            hit_id   = first(endorser_id), .groups = "drop")

undated_one <- hits |>
  filter(is.na(test_date)) |>
  semi_join(filter(row_hits, n_people == 1), by = "source_row_key") |>
  coverage()

r <- r |>
  left_join(row_hits, by = "source_row_key") |>
  left_join(select(undated_one, source_row_key, cover), by = "source_row_key") |>
  mutate(
    has_name     = source_row_key %in% candidates$source_row_key,
    contest_case = has_name & n_people %in% 1 & is.na(test_date) &
                   cover %in% "part",
    roster_status = case_when(
      decided_id %in% "none"                       ~ "out",
      has_name & is.na(n_people)                   ~ "out",
      has_name & n_people > 1                      ~ "review_identity",
      has_name & !is.na(test_date)                 ~ "in",
      has_name & cover %in% c("whole", "started in window") ~ "in",
      contest_case                                 ~ "review_contest",
      source_row_key %in% sur_hit$source_row_key   ~ "review_identity",
      .default = "out")
  )

# Contest decisions entered so far
contest_old <- if (file.exists(contest_path)) read_text(contest_path) else
  tibble(endorser_id = character(), contest_id = character(),
         scope_decision = character())
stopifnot(all(contest_old$scope_decision %in% c("in", "out", NA)))
r <- r |>
  left_join(select(contest_old, hit_id = endorser_id, contest_id, scope_decision),
            by = c("hit_id", "contest_id")) |>
  mutate(roster_status = if_else(contest_case & !is.na(scope_decision),
                                 scope_decision, roster_status))

# ---- Review files -----------------------------------------------------------
fmt_spans <- function(ids) {
  spans |> filter(endorser_id %in% ids) |> arrange(endorser_id, start) |>
    group_by(endorser_id) |>
    summarise(txt = paste0(first(endorser_id), " ", first(full_name), " (",
                           first(state), "): ",
                           paste0(endorser_type, " ", start, " to ",
                                  if_else(end == as.Date("9999-12-31"), "",
                                          format(end)),
                                  collapse = "; ")),
              .groups = "drop")
}

# Identity file: keys flagged now, plus keys already decided
identity_now <- r |>
  filter(roster_status == "review_identity" | !is.na(decided_id)) |>
  left_join(bind_rows(hits, sur_hit) |> distinct(source_row_key, endorser_id),
            by = "source_row_key") |>
  left_join(fmt_spans(unique(c(hits$endorser_id, sur_hit$endorser_id))),
            by = "endorser_id") |>
  group_by(endorser, match_state) |>
  summarise(n_rows   = n_distinct(source_row_key),
            contests = paste(sort(unique(contest_id)), collapse = "; "),
            possible_matches = paste(sort(unique(na.omit(txt))), collapse = " | "),
            .groups = "drop") |>
  left_join(select(identity_old, endorser, match_state, endorser_id),
            by = c("endorser", "match_state")) |>
  mutate(across(everything(), as.character))   # same types as the file read back

identity_gone <- anti_join(identity_old, identity_now,
                           by = c("endorser", "match_state"))
if (nrow(identity_gone) > 0) {
  cat("\n=== Identity review keys no longer flagged (kept in the file) ===\n")
  print(identity_gone, n = Inf)
}
write_excel_csv(bind_rows(identity_now, identity_gone), identity_path, na = "")

# Contest file: one row per roster person + contest
contest_now <- r |>
  filter(contest_case) |>
  group_by(endorser_id = hit_id, contest_id) |>
  summarise(endorser = paste(sort(unique(endorser)), collapse = "; "),
            n_rows   = n(),
            window_start = format(min(win_start)),
            window_end   = format(max(win_end) - 1),
            .groups = "drop") |>
  left_join(fmt_spans(unique(r$hit_id)) |> rename(terms = txt),
            by = "endorser_id") |>
  left_join(select(contest_old, endorser_id, contest_id, scope_decision),
            by = c("endorser_id", "contest_id")) |>
  mutate(across(everything(), as.character))

contest_gone <- anti_join(contest_old, contest_now,
                          by = c("endorser_id", "contest_id"))
if (nrow(contest_gone) > 0) {
  cat("\n=== Contest review keys no longer flagged (kept in the file) ===\n")
  print(contest_gone, n = Inf)
}
write_excel_csv(bind_rows(contest_now, contest_gone), contest_path, na = "")

cat("\n=== Identity reviews without a decision:",
    sum(is.na(identity_now$endorser_id)),
    "| Contest reviews without a decision:",
    sum(is.na(contest_now$scope_decision)), "===\n")

# ---- Final status -----------------------------------------------------------
std <- std |>
  left_join(select(r, source_row_key, roster_status), by = "source_row_key") |>
  mutate(step = coalesce(step, "roster"),
         scope_status = coalesce(scope_status, roster_status),
         scope_status = if_else(str_starts(scope_status, "review"),
                                "review", scope_status))

# ---- Overrides --------------------------------------------------------------
overrides <- read_text(file.path(dir_crosswalk, "scope_overrides.csv")) |>
  filter(str_starts(source_row_key, "bp_"))
stopifnot(all(overrides$scope_decision %in% c("in", "out")),
          all(overrides$source_row_key %in% std$source_row_key))
std <- std |>
  left_join(select(overrides, source_row_key, override = scope_decision),
            by = "source_row_key", relationship = "one-to-one") |>
  mutate(step = if_else(!is.na(override), "override", step),
         scope_status = coalesce(override, scope_status)) |>
  select(-override)
cat("\n=== Scope overrides applied:", nrow(overrides), "===\n")

cat("\n=== Scope status by step ===\n")
print(count(std, step, scope_status))
cat("\n=== Scope status by file ===\n")
print(count(std, src_file, scope_status))

# ---- Write ------------------------------------------------------------------
out_names <- c(std_names, "src_link_date", "src_link_date_type")

scoped   <- std |> filter(scope_status == "in") |> select(all_of(out_names))
excluded <- std |> filter(scope_status != "in") |>
  select(all_of(out_names), scope_status)

stopifnot(nrow(scoped) + nrow(excluded) == nrow(std))

write_csv(scoped,   scoped_path,   na = "")
write_csv(excluded, excluded_path, na = "")
