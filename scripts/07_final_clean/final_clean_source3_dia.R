# =============================================================================
# final_clean_source3_dia.R
#
# Purpose: Final clean of Source 3 (Democracy in Action, officials pages
#          2008-2020): the matched rows with dates for 20 undated rows, the
#          endorser's standardized name, blanks filled from the officeholder
#          roster, region and home-state flags from the reference tables, and
#          relative evidence links made absolute.
#
# Input:  data/07_matched/source3_dia_matched.csv
#         data/lookups/reference/officeholders.csv (roster)
#         data/lookups/reference/candidates.csv
#         data/lookups/reference/state_codes.csv (region)
# Output: data/08_source_final/source3_dia_final.csv
#
# Steps:
#   1. Dates for undated rows (table below). The source gives no date, or one
#      that cannot be parsed, for these 21 rows. Rows saying the endorser
#      backed the candidate "from the start" (or similar) take the
#      candidate's entry date in candidates.csv; a month-only date is the
#      first of the month with date_precision "month"; the other dates come
#      from Nexis Uni or the article cited. date_raw keeps the source's text.
#      dia_2008_officials:206 (Lantos, "early 2007") stays undated. The other
#      56 undated rows give no date at all and stay undated.
#   2. Roster term. Each row is tied to one roster term of its endorser_id in
#      its endorser_type (non-voting delegates are "us_representative"):
#        - dated row: the term that covers the endorsement date;
#        - officeholder-elect (no term covers the date): the term won, the
#          first one starting after the date;
#        - undated row: the terms overlapping the contest window used at
#          Match (January 1 two years before the contest year to the end of
#          the contest year, narrowed to the endorsee's candidacy), used
#          only when they agree on state, district and delegate status.
#   3. Name. endorser becomes the roster's standardized_name; the name as the
#      source writes it moves to src_endorser_raw.
#   4. From the term: district for every representative and delegate
#      (delegates are 0 in the roster), replacing the source's district,
#      which stays in src_district_raw; blank endorser_state and
#      endorser_description are filled, and the values the source gives for
#      them are not changed, except that every roster delegate's description
#      becomes "Delegate to Congress".
#   5. Added from reference tables (Source 3 gives neither):
#        endorser_region         region of endorser_state in state_codes.csv
#        home_state_endorsement  TRUE when endorser_state is the endorsee's
#                                home_state in candidates.csv
#   6. Evidence links. Relative links (e.g. "../romney/romney062011prid.html")
#      are made absolute with the site each page belongs to:
#        dia_2012_officials  https://www.p2012.org/
#        dia_2016_officials  https://www.p2016.org/
#        dia_2020_officials  https://www.democracyinaction.us/2020/
#      A link with no folder (e.g. "kasich010916pr.html") is placed in the
#      candidate's folder, named by the letters before the first digit.
#      Several links in one cell stay separated by "; ".
#   7. match_method, a working field of the Match stage, is dropped.
#   8. Switches. previous_endorsee and switch_type for each endorsement, from
#      the endorser's rows (same endorser_id, same contest). Row a comes
#      before row r when
#        - both are dated: a's date is earlier; on the same day, a's
#          candidate left the race first (exit_date in candidates.csv; the
#          nominee, with no exit date, leaves last);
#        - either is undated: a's candidate left the race first (the
#          nominee, with no exit date, leaves last). In every Source 3 case
#          the undated row is for a candidate who left and the dated row is
#          for the eventual nominee.
#      When both candidates have the same exit date (or both are nominees)
#      and a row is undated, the order of the two rows is unknown.
#        - previous_endorsee is the candidate of the latest earlier row (the
#          earlier row with no other earlier row after it); NA for the
#          endorser's first endorsement, when the latest earlier rows name
#          more than one candidate, or when they name r's own candidate;
#        - switch_type is "after_exit" when r is dated on or after the
#          previous endorsee's exit_date, when r is undated (ordered after
#          the previous endorsee by exit), or when the previous endorsee
#          never entered the race (declared = FALSE in candidates.csv);
#          otherwise "defection". Source 3's officials pages have no withdrawals.
#      Switches the source states (src_switch_direction "from"/"to") are
#      compared with this order; those it does not give are printed, and the
#      date order is kept. Every endorser with more than one endorsement in a
#      contest is printed with the coding, for checking.
# =============================================================================

library(readr)
library(dplyr)
library(stringr)
library(purrr)

source("scripts/functions/paths.R")

in_path  <- file.path(dir_matched, "source3_dia_matched.csv")
out_path <- file.path(dir_source_final, "source3_dia_final.csv")

dir.create(dir_source_final, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
matched <- read_text(in_path)
stopifnot(nrow(matched) == 757, !anyDuplicated(matched$source_row_key),
          !anyNA(matched$endorser_id), !anyNA(matched$endorser_type))

roster      <- read_text(file.path(dir_reference, "officeholders.csv"))
candidates  <- read_text(file.path(dir_reference, "candidates.csv"))
state_codes <- read_text(file.path(dir_reference, "state_codes.csv"))

# ---- 1. Dates for undated rows ----------------------------------------------
# basis records where each date comes from; it is not written to the output.
new_dates <- tribble(
  ~source_row_key,          ~new_date,    ~new_precision, ~basis,
  "dia_2008_officials:170", "2007-01-25", "day",   "entry date (Hunter): \"from the start\"",
  "dia_2008_officials:173", "2007-01-20", "day",   "entry date (Brownback): \"from the beginning of the campaign\"",
  "dia_2008_officials:262", "2007-01-20", "day",   "entry date (Clinton): support \"goes back several years\"",
  "dia_2008_officials:307", "2007-02-10", "day",   "entry date (Obama): \"from day one\"",
  "dia_2008_officials:355", "2007-01-11", "day",   "entry date (Dodd): \"from the time of his announcement\"",
  "dia_2008_officials:356", "2007-01-11", "day",   "entry date (Dodd): \"from the time of his announcement\"",
  "dia_2008_officials:357", "2007-01-11", "day",   "entry date (Dodd): \"from the time of his announcement\"",
  "dia_2008_officials:12",  "2006-07-19", "day",   "Salt Lake Tribune, 2006-07-19",
  "dia_2008_officials:283", "2006-11-27", "day",   "Nexis Uni",
  "dia_2008_officials:343", "2007-04-13", "day",   "Nexis Uni",
  "dia_2008_officials:362", "2007-02-03", "day",   "Nexis Uni",
  "dia_2012_officials:115", "2012-01-13", "day",   "Politico, 2012-01-13",
  "dia_2020_officials:127", "2019-07-30", "day",   "McGovern campaign post on X, 2019-07-30",
  "dia_2008_officials:368", "2007-03-08", "day",   "Nexis Uni",
  "dia_2008_officials:159", "2007-09-25", "day",   "Nexis Uni; the second of the two dates the source gives",
  "dia_2008_officials:46",  "2007-01-10", "day",   "Nexis Uni; The Hill article of Jan. 10 that the source cites",
  "dia_2008_officials:104", "2007-02-13", "day",   "Nexis Uni",
  "dia_2008_officials:215", "2007-06-30", "day",   "Nexis Uni",
  "dia_2008_officials:354", "2007-03-08", "day",   "Nexis Uni",
  "dia_2008_officials:168", "2007-02-01", "month", "month only in the source (\"Feb. 2007\")",
  "dia_2020_officials:78",  "2019-01-12", "day",   "entry date (Julian Castro): note \"from beg.\""
)
stopifnot(all(new_dates$source_row_key %in% matched$source_row_key))
# Every row in the table must still be undated in the matched file
stopifnot(all(is.na(matched$date[matched$source_row_key %in%
                                   new_dates$source_row_key])))

matched <- matched |>
  left_join(select(new_dates, -basis), by = "source_row_key",
            relationship = "one-to-one") |>
  mutate(date           = coalesce(new_date, date),
         date_precision = coalesce(new_precision, date_precision)) |>
  select(-new_date, -new_precision)

# ---- 2. Roster term ---------------------------------------------------------
terms <- roster |>
  transmute(endorser_id, endorser_type = office, standardized_name,
            term_state = state, term_district = district,
            delegate = delegate == "TRUE",
            start = as.Date(start_date),
            end = coalesce(as.Date(end_date), as.Date("9999-12-31")))

candidacy <- candidates |>
  transmute(contest_id, endorsee = candidate, entry = as.Date(entry_date),
            exit_next = as.Date(exit_date) + 1)

rows <- matched |>
  left_join(candidacy, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  transmute(source_row_key, endorser_id, endorser_type,
            test_date = as.Date(date),
            win_start = as.Date(paste0(as.integer(year) - 2, "-01-01")),
            win_end   = as.Date(paste0(as.integer(year) + 1, "-01-01")),
            n_start = pmax(win_start, entry, na.rm = TRUE),
            n_end   = pmin(win_end, exit_next, na.rm = TRUE),
            win_start = if_else(n_start < n_end, n_start, win_start),
            win_end   = if_else(n_start < n_end, n_end, win_end)) |>
  inner_join(terms, by = c("endorser_id", "endorser_type"),
             relationship = "many-to-many")

on_date <- rows |>
  filter(!is.na(test_date), start <= test_date, test_date < end)
elect <- rows |>
  filter(!is.na(test_date), test_date < start,
         !source_row_key %in% on_date$source_row_key) |>
  group_by(source_row_key) |>
  slice_min(start, n = 1) |>
  ungroup()
undated <- rows |>
  filter(is.na(test_date), start < win_end, end > win_start) |>
  group_by(source_row_key) |>
  filter(n_distinct(term_state) == 1, n_distinct(term_district) == 1,
         n_distinct(delegate) == 1) |>
  slice_min(start, n = 1) |>
  ungroup()

term <- bind_rows(on_date, elect, undated) |>
  select(source_row_key, standardized_name, term_state, term_district,
         delegate)
stopifnot(!anyDuplicated(term$source_row_key))

no_term <- anti_join(matched, term, by = "source_row_key")
if (nrow(no_term) > 0) {
  cat("\n=== Rows without a single roster term (name kept; no fills) ===\n")
  print(select(no_term, source_row_key, endorser, endorser_id, date),
        n = Inf)
}

# ---- 6. Evidence links (function used below) --------------------------------
site <- c(dia_2012_officials = "https://www.p2012.org/",
          dia_2016_officials = "https://www.p2016.org/",
          dia_2020_officials = "https://www.democracyinaction.us/2020/")

# One link: absolute links are kept; a relative link is resolved against a
# page in the candidate's folder on the file's site. For "../x/y.html" the
# folder does not matter; for "y.html" it is the folder the link points to.
absolute_link <- function(link, file) {
  if (is.na(link) || str_detect(link, "^https?://")) return(link)
  folder <- str_extract(basename(link), "^[a-z]+")
  xml2::url_absolute(link, paste0(site[[file]], folder, "/page.html"))
}
absolute_links <- function(cell, file) {
  if (is.na(cell)) return(NA_character_)
  str_split_1(cell, fixed("; ")) |>
    map_chr(absolute_link, file = file) |>
    paste(collapse = "; ")
}

# ---- 3-7. Name, blanks, additions, links, working field ---------------------
regions <- state_codes |>
  distinct(state_code, region) |>
  rename(endorser_state = state_code, endorser_region = region)
stopifnot(!anyDuplicated(regions$endorser_state))
home_states <- candidates |>
  transmute(contest_id, endorsee = candidate, home_state)

final <- matched |>
  left_join(term, by = "source_row_key") |>
  mutate(
    src_endorser_raw = endorser,
    endorser = coalesce(standardized_name, endorser),
    filled_state = is.na(endorser_state) & !is.na(term_state),
    endorser_state = coalesce(endorser_state, term_state),
    district_differs = !is.na(district) & !is.na(term_district) &
      district != term_district,
    filled_district = is.na(district) &
      endorser_type == "us_representative" & !is.na(term_district),
    district = if_else(endorser_type == "us_representative",
                       coalesce(term_district, district), NA_character_),
    filled_desc = is.na(endorser_description),
    endorser_description = coalesce(endorser_description, case_when(
      endorser_type == "governor"   ~ "Governor",
      endorser_type == "us_senator" ~ "U.S. Senator",
      delegate                      ~ "Delegate to Congress",
      .default                      = "U.S. Representative")),
    relabeled_delegate = delegate %in% TRUE &
      endorser_description != "Delegate to Congress",
    endorser_description = if_else(delegate %in% TRUE,
                                   "Delegate to Congress",
                                   endorser_description),
    relative_link = !is.na(endorsement_evidence) &
      str_detect(endorsement_evidence, "(^|; )(?!https?://)"),
    endorsement_evidence = map2_chr(endorsement_evidence, src_file,
                                    absolute_links)) |>
  relocate(src_endorser_raw, .after = endorser) |>
  left_join(regions, by = "endorser_state", relationship = "many-to-one") |>
  left_join(home_states, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(home_state_endorsement = if_else(endorser_state == home_state,
                                          "TRUE", "FALSE")) |>
  relocate(endorser_region, home_state_endorsement,
           .after = endorsement_evidence)
stopifnot(!anyNA(final$home_state), !anyNA(final$endorser_region))

cat("\n=== Dates added:", nrow(new_dates),
    "| rows still undated:", sum(is.na(final$date)), "===\n")
cat("\n=== Names changed:", sum(final$endorser != final$src_endorser_raw),
    "| states filled:", sum(final$filled_state),
    "| descriptions filled:", sum(final$filled_desc),
    "| delegates relabeled:", sum(final$relabeled_delegate),
    "| districts filled:", sum(final$filled_district),
    "| districts replaced from the roster:",
    sum(final$district_differs), "===\n")
cat("\n=== Relative links made absolute:", sum(final$relative_link),
    "| home-state endorsements:",
    sum(final$home_state_endorsement == "TRUE"), "===\n")

final <- final |>
  select(-standardized_name, -term_state, -term_district, -delegate,
         -filled_state, -filled_desc, -relabeled_delegate, -filled_district,
         -district_differs,
         -relative_link, -match_method, -home_state)
stopifnot(nrow(final) == nrow(matched))

# ---- 8. Switches ---------------------------------------------------------------
cand <- candidates |>
  transmute(contest_id, endorsee = candidate,
            exit = as.Date(exit_date), declared = declared == "TRUE")

rows_sw <- final |>
  transmute(source_row_key, endorser_id, contest_id, endorsee,
            day = as.Date(date)) |>
  left_join(cand, by = c("contest_id", "endorsee"),
            relationship = "many-to-one") |>
  mutate(exit_order = coalesce(exit, as.Date("9999-12-31")))

# TRUE when row x comes before row y (see the header, step 8)
comes_before <- function(day_x, exit_order_x, day_y, exit_order_y) {
  if_else(!is.na(day_x) & !is.na(day_y),
          day_x < day_y | (day_x == day_y & exit_order_x < exit_order_y),
          exit_order_x < exit_order_y)
}

# All pairs of rows by the same endorser in the same contest
pairs <- inner_join(rows_sw, rows_sw, by = c("endorser_id", "contest_id"),
                    suffix = c("_x", "_y"), relationship = "many-to-many") |>
  filter(source_row_key_x != source_row_key_y)

earlier <- pairs |>
  filter(comes_before(day_x, exit_order_x, day_y, exit_order_y))

# Earlier rows (x) that another earlier row (z) comes after
superseded <- earlier |>
  select(source_row_key_y, source_row_key_x, day_x, exit_order_x) |>
  inner_join(earlier |>
               select(source_row_key_y, source_row_key_z = source_row_key_x,
                      day_z = day_x, exit_order_z = exit_order_x),
             by = "source_row_key_y", relationship = "many-to-many") |>
  filter(comes_before(day_x, exit_order_x, day_z, exit_order_z)) |>
  distinct(source_row_key_y, source_row_key_x)

latest <- earlier |>
  anti_join(superseded, by = c("source_row_key_y", "source_row_key_x")) |>
  group_by(source_row_key = source_row_key_y) |>
  summarise(previous = if (n_distinct(endorsee_x) == 1) first(endorsee_x)
                       else NA_character_,
            own = first(endorsee_y), .groups = "drop") |>
  mutate(previous_endorsee = if_else(previous == own, NA_character_,
                                     previous)) |>
  select(source_row_key, previous_endorsee)

coded <- rows_sw |>
  left_join(latest, by = "source_row_key", relationship = "one-to-one") |>
  left_join(select(cand, contest_id, previous_endorsee = endorsee,
                   previous_exit = exit, previous_declared = declared),
            by = c("contest_id", "previous_endorsee"),
            relationship = "many-to-one") |>
  mutate(switch_type = case_when(
    is.na(previous_endorsee) ~ NA_character_,
    !previous_declared ~ "after_exit",
    is.na(day) ~ "after_exit",
    !is.na(previous_exit) & day >= previous_exit ~ "after_exit",
    .default = "defection"))

final <- final |>
  left_join(select(coded, source_row_key, previous_endorsee, switch_type),
            by = "source_row_key", relationship = "one-to-one") |>
  relocate(previous_endorsee, switch_type, .after = record_type)

cat("\n=== Switches coded:", sum(!is.na(final$switch_type)),
    "| after_exit:", sum(final$switch_type == "after_exit", na.rm = TRUE),
    "| defection:", sum(final$switch_type == "defection", na.rm = TRUE),
    "===\n")

# Switches the source states that the date order does not give
last_name <- function(x) str_to_lower(word(x, -1))
stated_from <- final |>
  filter(src_switch_direction == "from",
         is.na(previous_endorsee) |
           last_name(previous_endorsee) != last_name(src_switch_candidate))
stated_to <- final |>
  filter(src_switch_direction == "to") |>
  left_join(final |>
              filter(!is.na(previous_endorsee)) |>
              select(endorser_id, contest_id, endorsee = previous_endorsee,
                     later = endorsee),
            by = c("endorser_id", "contest_id", "endorsee"),
            relationship = "many-to-many") |>
  filter(is.na(later) |
           last_name(later) != last_name(src_switch_candidate))
cat("\n=== Stated switches not given by the date order:",
    nrow(stated_from) + nrow(stated_to), "===\n")
bind_rows(stated_from, stated_to) |>
  transmute(source_row_key, endorser, endorsee, date,
            stated = paste(src_switch_direction, src_switch_candidate),
            previous_endorsee) |>
  print(n = Inf, width = Inf)

cat("\n=== Endorsers with more than one endorsement in a contest",
    "(rows in order) ===\n")
final |>
  group_by(endorser_id, contest_id) |>
  filter(n() > 1) |>
  ungroup() |>
  left_join(select(cand, contest_id, endorsee, exit, declared),
            by = c("contest_id", "endorsee"), relationship = "many-to-one") |>
  arrange(contest_id, endorser, !is.na(previous_endorsee), date) |>
  transmute(contest_id, endorser, endorsee, date,
            exit = if_else(declared, as.character(exit), "never ran"),
            previous_endorsee, switch_type,
            stated = if_else(is.na(src_switch_direction), NA_character_,
                             paste(src_switch_direction,
                                   src_switch_candidate))) |>
  print(n = Inf, width = Inf)

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
