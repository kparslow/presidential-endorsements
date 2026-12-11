# ==============================================================================
# Build the endorser lookup: data/lookups/crosswalks/endorser_names.csv
#
# One row per spelling of an endorser's name + state, as written in any
# source. Each row says which person (or organization) the spelling means:
# a standard name and an endorser_id. Rows with the same endorser + id_state
# are one endorser and share one endorser_id.
#
# Decisions (2026-12-04):
#   - Key: name + state, not contest. A spelling means the same endorser in
#     every contest; father/son pairs are told apart by hand (see `contests`).
#   - Standard name: the most frequent spelling in the group, ties to the
#     longest. Display only; matching uses endorser_id.
#   - People and organizations share the table.
#   - endorser_id is assigned here (E00001, ...). Bioguide IDs for members of
#     Congress may replace these later.
#
# Columns:
#   endorser_raw      the name as written in the standardized source data
#   endorser_state    the state as written in the standardized source data (blank =
#                     no state)
#   endorser          standard name. Proposed by this script; edit by hand.
#   id_state          the state that identifies the endorser. Usually
#                     endorser_state; for a spelling with no state, the state
#                     of the one stated spelling with the same name key, if
#                     there is exactly one. Edit by hand.
#   endorser_id       written by this script from endorser + id_state; never
#                     edit by hand
#   flag              why a row needs review (blank = nothing to check):
#                       "several spellings"  more than one spelling was grouped
#                       "no state: matched by name"  id_state taken from a
#                                            stated spelling with the same key,
#                                            but the match is doubtful (no
#                                            shared party, or contests more
#                                            than 8 years apart). Close
#                                            matches are not flagged.
#                       "no state: several matches"  same key in several states
#                       "possible match"     a similar name in the same state
#                                            (see possible_matches)
#   possible_matches  standard names of the similar groups
#   reviewed          "yes" once checked by hand
#   name_key          the matching key (scripts/functions/endorser_key.R)
#   n_rows, sources, contests   where the spelling occurs
#
# Review in Excel: filter flag to non-blank and reviewed to blank.
#   - Same endorser under two spellings: give both rows the same endorser
#     and id_state.
#   - Two endorsers under one spelling group: give them different endorser
#     names (e.g. add "Sr." / "Jr.").
#   - Then set reviewed = "yes". Re-run this script to update endorser_id.
#
# Safe to re-run: endorser, id_state and reviewed already in the table are
# kept. New spellings get a proposal; spellings no longer found in any
# source are listed in the Console and removed. endorser_id values are kept
# for endorsers already in the table; new endorsers get the next number.
#
# Input:  data/04_standardized/source*.csv (all four; Source 2 is
#         local only, so run this on the computer that has it)
#         data/lookups/crosswalks/nicknames.csv (hand-entered: nickname -> first_name)
# Output: data/lookups/crosswalks/endorser_names.csv
# Also uses: scripts/functions/endorser_key.R
#
# PART 1 explores the spellings (printout only); PART 2 builds the table.
# ==============================================================================

library(readr)
library(dplyr)
library(stringr)
library(purrr)
library(tidyr)

source("scripts/functions/paths.R")

source("scripts/functions/endorser_key.R")

out_path <- file.path(dir_crosswalk, "endorser_names.csv")
explore  <- TRUE   # FALSE skips the exploration printout

paths <- c(
  "Source 1" = file.path(dir_standardized, "source1_party_decides_standardized.csv"),
  "Source 2" = file.path(dir_standardized, "source2_fivethirtyeight_standardized.csv"),
  "Source 3" = file.path(dir_standardized, "source3_dia_standardized.csv"),
  "Source 4" = file.path(dir_standardized, "source4_ballotpedia_standardized.csv")
)

# All four sources are required: building without one would remove its
# spellings, and the hand-entered names with them.
missing <- paths[!file.exists(paths)]
if (length(missing) > 0) {
  stop("Missing standardized source file(s): ", paste(missing, collapse = ", "),
       "\nRun the cleaning scripts first (Source 2 needs the local raw file).",
       call. = FALSE)
}

nicknames <- read_csv(file.path(dir_crosswalk, "nicknames.csv"), col_types = "cc")

# ---- Read: one row per endorsement row --------------------------------------
rows <- imap(paths, \(p, src) {
  read_csv(p, col_types = cols(.default = "c")) |>
    transmute(source = src, contest_id,
              endorser_raw = endorser, endorser_state)
}) |>
  list_rbind() |>
  filter(!is.na(endorser_raw))

# ---- One row per spelling + state -------------------------------------------
spellings <- rows |>
  group_by(endorser_raw, endorser_state) |>
  summarise(n_rows   = n(),
            sources  = paste(sort(unique(source)), collapse = "; "),
            contests = paste(sort(unique(contest_id)), collapse = "; "),
            .groups  = "drop") |>
  mutate(name_key = endorser_key(endorser_raw, nicknames),
         # nothing left after the key steps (e.g. only initials): the
         # spelling is its own key, so such names are never grouped together
         name_key = coalesce(name_key, str_to_lower(endorser_raw)))

# ==============================================================================
# PART 1: Explore the spellings
# Printout only: nothing here changes the data.
# ==============================================================================

if (explore) {
  cat("\n=== 1. Rows and spellings per source ===\n")
  print(rows |>
          group_by(source) |>
          summarise(rows         = n(),
                    no_state     = sum(is.na(endorser_state)),
                    spellings    = n_distinct(endorser_raw, endorser_state),
                    .groups = "drop"))
  cat("Spellings (name + state) across all sources:", nrow(spellings), "\n")
  
  cat("\n=== 2. Name keys with more than one spelling (same state) ===\n")
  multi <- spellings |>
    group_by(name_key, endorser_state) |>
    filter(n_distinct(endorser_raw) > 1) |>
    ungroup()
  cat("Keys:", n_distinct(multi$name_key, multi$endorser_state),
      " spellings in them:", nrow(multi), "\n")
  print(multi |>
          arrange(endorser_state, name_key) |>
          select(endorser_state, name_key, endorser_raw, n_rows) |>
          head(40), n = Inf)
  
  cat("\n=== 3. Nicknames used (first word changed by nicknames.csv) ===\n")
  first_raw <- str_to_lower(word(str_squish(
    str_replace_all(spellings$endorser_raw, "[^A-Za-z ]", " ")), 1))
  used <- tibble(nickname = first_raw) |>
    filter(nickname %in% nicknames$nickname) |>
    count(nickname, sort = TRUE)
  print(used, n = Inf)
  
  cat("\n=== 4. Spellings with no state ===\n")
  no_state <- filter(spellings, is.na(endorser_state))
  stated_keys <- spellings |>
    filter(!is.na(endorser_state)) |>
    distinct(name_key, endorser_state) |>
    count(name_key, name = "n_states")
  print(no_state |>
          left_join(stated_keys, by = "name_key") |>
          mutate(match = case_when(is.na(n_states) ~ "no stated spelling",
                                   n_states == 1   ~ "one state",
                                   TRUE            ~ "several states")) |>
          count(match))
}

# ==============================================================================
# PART 2: Build the table
# ==============================================================================

# ---- Hand-entered values from the previous run -------------------------------
if (file.exists(out_path)) {
  old <- read_csv(out_path, col_types = cols(.default = "c"), na = "")
  
  gone <- anti_join(old, spellings, by = c("endorser_raw", "endorser_state"))
  if (nrow(gone) > 0) {
    message(nrow(gone), " spelling(s) no longer found in any source; removed:")
    print(select(gone, endorser_raw, endorser_state, endorser), n = Inf)
  }
  old <- old |>
    select(endorser_raw, endorser_state, endorser, id_state,
           endorser_id_old = endorser_id, reviewed) |>
    mutate(in_old = TRUE)
} else {
  old <- tibble(endorser_raw = character(), endorser_state = character(),
                endorser = character(), id_state = character(),
                endorser_id_old = character(), reviewed = character(),
                in_old = logical())
}

spellings <- left_join(spellings, old, by = c("endorser_raw", "endorser_state")) |>
  mutate(in_old = coalesce(in_old, FALSE))

# ---- id_state: the state that identifies the endorser ------------------------
# A spelling with no state takes the state of the stated spellings with the
# same key, when they are all in one state.
stated <- spellings |>
  filter(!is.na(endorser_state), !is.na(name_key)) |>
  distinct(name_key, endorser_state) |>
  group_by(name_key) |>
  summarise(n_states    = n(),
            match_state = if (n() == 1) endorser_state else NA_character_,
            .groups = "drop")

spellings <- spellings |>
  left_join(stated, by = "name_key") |>
  mutate(
    id_state   = if_else(in_old, id_state, coalesce(endorser_state, match_state)),
    flag_state = case_when(!is.na(endorser_state) ~ NA_character_,
                           n_states == 1          ~ "no state: matched by name",
                           n_states > 1           ~ "no state: several matches",
                           TRUE                   ~ NA_character_)
  )

# A match by name is only flagged when it is doubtful: the stateless spelling
# and the stated one share no party, or their nearest contests are more than
# max_gap_years apart (more than two cycles). Close matches in the same party
# are accepted without review (decided 2026-12-04).
max_gap_years <- 8

contest_parts <- \(x) {
  c_ids <- unique(unlist(str_split(x, "; ")))
  list(year = as.integer(str_sub(c_ids, 1, 4)), party = str_sub(c_ids, 5, 5))
}

stated_contests <- spellings |>
  filter(!is.na(endorser_state)) |>
  group_by(name_key) |>
  summarise(contests_stated = paste(contests, collapse = "; "), .groups = "drop")

spellings <- spellings |>
  left_join(stated_contests, by = "name_key") |>
  mutate(
    match_doubtful = map2_lgl(contests, contests_stated, \(a, b) {
      if (is.na(b)) return(NA)
      a <- contest_parts(a); b <- contest_parts(b)
      min(abs(outer(a$year, b$year, "-"))) > max_gap_years ||
        !any(a$party %in% b$party)
    }),
    flag_state = if_else(flag_state %in% "no state: matched by name" &
                           !match_doubtful, NA_character_, flag_state)
  ) |>
  select(-contests_stated, -match_doubtful)

# ---- endorser: proposed standard name for new spellings ----------------------
# Group = name_key + id_state. A name already entered for the group wins;
# otherwise the most frequent spelling, ties to the longest.
proposals <- spellings |>
  group_by(name_key, id_state) |>
  summarise(
    proposed   = if (any(!is.na(endorser))) {
      names(sort(table(endorser), decreasing = TRUE))[1]
    } else {
      endorser_raw[order(-n_rows, -nchar(endorser_raw),
                         endorser_raw)][1]
    },
    n_spelling = n_distinct(endorser_raw),
    .groups = "drop")

spellings <- spellings |>
  left_join(proposals, by = c("name_key", "id_state")) |>
  mutate(endorser = coalesce(endorser, proposed))

# ---- Possible matches: similar names in the same state -----------------------
# Only names of 2-4 words (people; long organization names give too many false
# pairs). Two tests:
#   - same surname, same first initial, different key
#     ("Jim Thompson" / "James Robert Thompson", "Al Lawson" / "Alfred Lawson")
#   - same first name, surnames one or two letters apart ("Bilbray" / "Bibray";
#     two letters only when both surnames have 5+ letters)
groups <- spellings |>
  filter(!is.na(name_key), str_count(name_key, " ") %in% 1:3) |>
  group_by(name_key, id_state) |>
  summarise(group_name = first(endorser), .groups = "drop") |>
  mutate(first_name = word(name_key, 1), surname = key_surname(name_key))

pairs_initial <- inner_join(groups, groups, by = c("id_state", "surname"),
                            suffix = c("", ".y"), relationship = "many-to-many") |>
  filter(name_key != name_key.y,
         str_sub(first_name, 1, 1) == str_sub(first_name.y, 1, 1))

pairs_typo <- inner_join(groups, groups, by = c("id_state", "first_name"),
                         suffix = c("", ".y"), relationship = "many-to-many") |>
  filter(surname != surname.y) |>
  mutate(d = as.numeric(mapply(\(a, b) drop(adist(a, b)), surname, surname.y))) |>
  filter(d == 1 | (d == 2 & nchar(surname) >= 5 & nchar(surname.y) >= 5))

matches <- bind_rows(pairs_initial, pairs_typo) |>
  distinct(name_key, id_state, group_name.y) |>
  group_by(name_key, id_state) |>
  summarise(possible_matches = paste(sort(group_name.y), collapse = "; "),
            .groups = "drop")

spellings <- left_join(spellings, matches, by = c("name_key", "id_state"))

# ---- flag ---------------------------------------------------------------------
spellings <- spellings |>
  mutate(flag = pmap_chr(
    list(if_else(n_spelling > 1, "several spellings", NA_character_),
         flag_state,
         if_else(!is.na(possible_matches), "possible match", NA_character_)),
    \(...) { f <- c(...); f <- f[!is.na(f)]
    if (length(f) == 0) NA_character_ else paste(f, collapse = "; ") }))

# ---- endorser_id ----------------------------------------------------------------
# One ID per endorser + id_state. IDs from the previous run are kept; when two
# old IDs now belong to one endorser (merged by hand) the smaller is kept, and
# when one old ID now belongs to two endorsers (split by hand) the first keeps
# it and the other gets a new one.
old_ids <- spellings |>
  filter(!is.na(endorser_id_old)) |>
  group_by(endorser, id_state) |>
  summarise(endorser_id = min(endorser_id_old),
            n_old_ids   = n_distinct(endorser_id_old), .groups = "drop") |>
  arrange(endorser_id, id_state, endorser) |>
  mutate(endorser_id = if_else(duplicated(endorser_id), NA_character_,
                               endorser_id))

persons <- spellings |>
  distinct(endorser, id_state) |>
  left_join(old_ids, by = c("endorser", "id_state")) |>
  arrange(id_state, endorser)

next_n <- max(c(0L, as.integer(str_remove(persons$endorser_id, "^E"))),
              na.rm = TRUE)
new_id <- is.na(persons$endorser_id)
persons$endorser_id[new_id] <- sprintf("E%05d", next_n + seq_len(sum(new_id)))

spellings <- left_join(spellings, select(persons, endorser, id_state, endorser_id),
                       by = c("endorser", "id_state"))

# ---- Checks -------------------------------------------------------------------
stopifnot(
  !any(duplicated(spellings[c("endorser_raw", "endorser_state")])),
  !any(is.na(spellings$endorser)),
  !any(is.na(spellings$endorser_id)),
  !any(duplicated(persons$endorser_id))
)

# ---- Report and write -----------------------------------------------------------
cat("\n=== Report ===\n")
cat("Spellings:", nrow(spellings), " endorsers (IDs):", nrow(persons),
    " new IDs this run:", sum(new_id), "\n")
merged <- filter(old_ids, n_old_ids > 1)
if (nrow(merged) > 0) {
  cat("\nEndorsers that had more than one ID (merged by hand; smaller kept):\n")
  print(merged, n = Inf)
}

cat("\nRows by flag (reviewed / not yet):\n")
print(spellings |>
        mutate(flag = coalesce(flag, "(none)"),
               reviewed = if_else(reviewed %in% "yes", "reviewed", "not yet")) |>
        count(flag, reviewed) |>
        pivot_wider(names_from = reviewed, values_from = n,
                    values_fill = 0), n = Inf)

out <- spellings |>
  select(endorser_raw, endorser_state, endorser, id_state, endorser_id,
         flag, possible_matches, reviewed, name_key, n_rows, sources,
         contests) |>
  arrange(id_state, name_key, endorser_raw)

write_excel_csv(out, out_path, na = "")  # byte-order mark so Excel reads UTF-8
cat("\nWritten:", out_path, "(", nrow(out), "rows )\n")