# =============================================================================
# final_clean_merged.R
#
# Purpose: Final clean of the merged file: the fields the schema assigns after
#          the merge (weight, weight_category, post_primary, endorser_party,
#          endorser_nominate, endorser_nokken_poole, endorser_cfscore,
#          endorsee_cfscore, endorsee_nominate, endorsement_id), the schema's column order, and the endorser ID table.
#
# Input:  data/09_merged/merged_endorsements.csv
#         data/08_source_final/source1_party_decides_final.csv (Source 1's
#           own description, for the notes on changed weights)
#         data/08_source_final/source3_dia_final.csv,
#         data/08_source_final/source4_ballotpedia_final.csv (the sources'
#           primary/general labels, for undated rows)
#         data/lookups/reference/officeholders.csv (delegate flag, party)
#         data/lookups/reference/congressional_leaders.csv
#         data/lookups/reference/contests.csv (settlement_date)
#         data/lookups/reference/candidates.csv (candidacy windows)
#         data/00_raw/voteview/HSall_members.csv (NOMINATE scores)
#         data/lookups/reference/dime_cfscores.csv (CFscores; built by
#           scripts/lookups/make_dime_cfscores.R)
#         data/lookups/reference/candidate_scores.csv (the candidates' scores;
#           built by scripts/lookups/make_candidate_scores.R)
# Output: data/10_final/endorsements.csv
#         data/lookups/reference/endorser_ids.csv
#
# Steps:
#   1. weight and weight_category, by the Party Decides weighting system
#      (codebook Appendix B), the same rule for every source:
#        Governor                          0.8
#        Senate leader                     0.8  party floor leader or whip
#        Senator                           0.6
#        House leader                      0.6  Speaker, party floor leader
#                                               or whip, DCCC or NRCC chair,
#                                               CBC chair
#        Members of Congress               0.4
#        Non-voting delegate to Congress   0.2  roster delegates
#      A leader post counts when congressional_leaders.csv has the endorser
#      in it on the endorsement date (start_date <= date < end_date). An
#      undated row uses the date in its evidence link (/YYYY/MM/ or
#      /YYYY/MM/DD/; the 15th when the day is missing); without one, the
#      post must cover the endorsee's whole candidacy within the contest
#      window (January 1 two years before the contest year to December 31 of
#      it). Where this differs from Source 1's own weight, Source 1's weight
#      and description are added to notes.
#   2. post_primary. Dated rows: TRUE when date is after the contest's
#      settlement_date (contests.csv), FALSE otherwise; source labels are not
#      used. Undated rows: the source's label (Source 3 src_post_primary;
#      Source 4 src_stage, or src_page_section "General endorsements ..." /
#      "... primary endorsements"): general TRUE, primary FALSE. With no
#      label, FALSE when the endorsee left the race (exit_date in
#      candidates.csv) on or before the settlement_date, since the
#      endorsement came while they were running (decision 2026-12-28);
#      otherwise NA.
#      A month-only date in the month of the settlement_date cannot place
#      the row before or after it (the 1st of May 2016 is before 2016R's
#      settlement on May 4), so it is treated as undated (decision
#      2026-12-23).
#   2b. endorser_party: the party of the roster term (officeholders.csv,
#      same endorser_id and office) in force on the endorsement date, or on
#      the date in the evidence link for an undated row (as in step 1); for
#      an officeholder-elect, the term won (the first starting after the
#      date); for an undated row without a link date, the terms overlapping
#      the endorsee's candidacy within the contest window, when they agree.
#      Coded Democrat, Republican or Independent (decision 2026-12-23):
#      Democrat-Liberal (New York fusion) and Puerto Rico's Popular
#      Democrat and New Progressive delegates, who caucused with House
#      Democrats, are Democrat. Unattributed endorsers (U#####)
#      have no roster term; their party is from unattributed_endorsers.csv.
#   2c. endorser_nominate and endorser_nokken_poole: Voteview's first-dimension
#      scores (nominate_dim1, nokken_poole_dim1) for senators,
#      representatives and delegates, joined on Bioguide ID, chamber and the
#      Congress sitting on the endorsement date. A Congress starts on
#      January 3 of an odd year (every row is after 1934). An
#      officeholder-elect has no Voteview row in that chamber yet and takes
#      the next Congress, the one they were elected to. A member who changed
#      party during a Congress has one Voteview row per party; the row of
#      endorser_party is used. A delegate Voteview does not score in that
#      Congress but does in another takes the career score
#      (endorser_nominate) only: delegates could vote in the Committee of the
#      Whole, and so be scored, only in some Congresses. Empty for governors (including those who
#      served in Congress at another time), the unattributed endorsers, and
#      delegates Voteview never scores (decision 2026-12-28).
#   2d. endorser_cfscore: DIME's career CFscore, joined on endorser_id. One
#      score per person, for governors and members of Congress alike. Empty
#      when DIME has no usable record; the reasons are in dime_ids.csv
#      (decision 2026-12-28).
#   2e. endorsee_cfscore and endorsee_nominate: the candidate's career CFscore
#      and DW-NOMINATE first dimension, joined on contest_id and endorsee, on
#      the same scales as endorser_cfscore and endorser_nominate.
#      endorsee_nominate is empty for candidates who never served in
#      Congress, including presidents (decision 2026-12-28).
#   3. endorsement_id: 1, 2, ... after sorting by contest_id, date (undated
#      last), endorsee, endorser and source_row_key, so the IDs are the same
#      on every run while the data do not change.
#   4. Columns in the schema's order (core fields, then supplementary).
#      count (Sources 1 and 2 only) is left out: record_type says the same
#      (decision 2026-12-28).
#   5. endorser_ids.csv: one row per endorser_id with the standardized name,
#      state and id_source ("bioguide", "generated" or "unattributed").
# =============================================================================

library(readr)
library(dplyr)
library(stringr)
library(tidyr)

source("scripts/functions/paths.R")

merged_path   <- file.path(dir_merged, "merged_endorsements.csv")
out_path      <- file.path(dir_final, "endorsements.csv")
ids_path      <- file.path(dir_reference, "endorser_ids.csv")
dir.create(dir_final, showWarnings = FALSE)

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

merged       <- read_text(merged_path)
officeholder <- read_text(file.path(dir_reference, "officeholders.csv"))
leaders      <- read_text(file.path(dir_reference,
                                    "congressional_leaders.csv"))
contests     <- read_text(file.path(dir_reference, "contests.csv"))
unattributed <- read_text(file.path(dir_reference,
                                    "unattributed_endorsers.csv")) |>
  distinct(endorser_id, unattributed_party = party)
candidates   <- read_text(file.path(dir_reference, "candidates.csv"))
cfscores     <- read_text(file.path(dir_reference, "dime_cfscores.csv")) |>
  select(endorser_id, endorser_cfscore = cfscore)
cand_scores  <- read_text(file.path(dir_reference, "candidate_scores.csv")) |>
  select(contest_id, endorsee = candidate, endorsee_cfscore = cfscore,
         endorsee_nominate = nominate)
s1_desc      <- read_text(file.path(dir_source_final,
                                    "source1_party_decides_final.csv")) |>
  select(source_row_key, src_endorser_description)
s3_labels    <- read_text(file.path(dir_source_final,
                                    "source3_dia_final.csv")) |>
  select(source_row_key, src_post_primary)
s4_labels    <- read_text(file.path(dir_source_final,
                                    "source4_ballotpedia_final.csv")) |>
  select(source_row_key, src_stage, src_page_section)

stopifnot(nrow(merged) == 4382, !anyDuplicated(merged$source_row_key),
          all(merged$contest_id %in% contests$contest_id))

# ---- 1. Weights -------------------------------------------------------------
delegates <- officeholder |>
  filter(delegate == "TRUE") |>
  distinct(endorser_id) |>
  pull()

# Date used to look up a leader post: the endorsement date, else a date in
# the evidence link
link_date <- function(evidence) {
  m <- str_match(coalesce(evidence, ""),
                 "/((?:19|20)\\d{2})/(\\d{2})/(?:(\\d{2})(?=/|$))?")
  text <- if_else(is.na(m[, 2]), NA_character_,
                  paste(m[, 2], m[, 3], coalesce(m[, 4], "15"), sep = "-"))
  # An explicit format gives NA for an impossible date (e.g. month 13)
  format(as.Date(text, format = "%Y-%m-%d"))
}

windows <- merged |>
  left_join(select(candidates, contest_id, endorsee = candidate,
                   entry_date, exit_date),
            by = c("contest_id", "endorsee"), relationship = "many-to-one") |>
  transmute(source_row_key,
            lookup_date = coalesce(date, link_date(endorsement_evidence)),
            win_start = pmax(coalesce(entry_date, paste0(as.integer(year) - 2,
                                                         "-01-01")),
                             paste0(as.integer(year) - 2, "-01-01")),
            win_end = pmin(coalesce(exit_date, paste0(year, "-12-31")),
                           paste0(year, "-12-31")))

leader_rows <- merged |>
  filter(endorser_type %in% c("us_senator", "us_representative")) |>
  select(source_row_key, endorser_id, endorser_type) |>
  inner_join(windows, by = "source_row_key") |>
  inner_join(leaders |>
               mutate(endorser_type = if_else(chamber == "senate",
                                              "us_senator",
                                              "us_representative")) |>
               select(endorser_id, endorser_type, post, start_date, end_date),
             by = c("endorser_id", "endorser_type"),
             relationship = "many-to-many") |>
  filter(if_else(!is.na(lookup_date),
                 start_date <= lookup_date & lookup_date < end_date,
                 start_date <= win_start & end_date > win_end)) |>
  group_by(source_row_key) |>
  summarise(leader_post = paste(sort(unique(post)), collapse = "; "),
            .groups = "drop")

weights <- tribble(
  ~weight_category,                  ~new_weight,
  "Governor",                        "0.8",
  "Senate leader",                   "0.8",
  "Senator",                         "0.6",
  "House leader",                    "0.6",
  "Members of Congress",             "0.4",
  "Non-voting delegate to Congress", "0.2")

final <- merged |>
  left_join(leader_rows, by = "source_row_key") |>
  mutate(weight_category = case_when(
    endorser_type == "governor"                     ~ "Governor",
    endorser_type == "us_senator" & !is.na(leader_post) ~ "Senate leader",
    endorser_type == "us_senator"                   ~ "Senator",
    endorser_id %in% delegates                      ~ "Non-voting delegate to Congress",
    !is.na(leader_post)                             ~ "House leader",
    .default                                        = "Members of Congress")) |>
  left_join(weights, by = "weight_category", relationship = "many-to-one") |>
  left_join(s1_desc, by = "source_row_key", relationship = "one-to-one") |>
  mutate(weight_changed = !is.na(weight) &
           as.numeric(weight) != as.numeric(new_weight),
         weight_note = if_else(
           weight_changed,
           paste0(source_dataset, " (", source_row_key, "): weight ", weight,
                  " (description \"", src_endorser_description, "\")"),
           NA_character_),
         notes = case_when(
           is.na(weight_note) ~ notes,
           is.na(notes)       ~ weight_note,
           .default           = paste(notes, weight_note, sep = " | ")),
         source_weight = weight,
         weight = new_weight)
stopifnot(!anyNA(final$weight))

cat("\n=== weight_category ===\n")
print(count(final, weight_category, weight))

cat("\n=== Rows with a leader post:", sum(!is.na(final$leader_post)),
    "| on the endorsement date:",
    sum(!is.na(final$leader_post) & !is.na(final$date)),
    "| on the evidence link date (undated):",
    sum(!is.na(final$leader_post) & is.na(final$date) &
          !is.na(link_date(final$endorsement_evidence))),
    "| covering the whole candidacy (undated):",
    sum(!is.na(final$leader_post) & is.na(final$date) &
          is.na(link_date(final$endorsement_evidence))), "===\n")

cat("\n=== Source 1 weights replaced:", sum(final$weight_changed), "===\n")
final |>
  filter(weight_changed) |>
  transmute(contest_id, endorser, date, src_endorser_description,
            source_weight, weight, weight_category, leader_post) |>
  arrange(contest_id, endorser) |>
  print(n = Inf, width = Inf)

# ---- 2. post_primary --------------------------------------------------------
final <- final |>
  left_join(select(contests, contest_id, settlement_date),
            by = "contest_id", relationship = "many-to-one") |>
  left_join(select(candidates, contest_id, endorsee = candidate,
                   endorsee_exit = exit_date),
            by = c("contest_id", "endorsee"), relationship = "many-to-one") |>
  left_join(s3_labels, by = "source_row_key", relationship = "one-to-one") |>
  left_join(s4_labels, by = "source_row_key", relationship = "one-to-one") |>
  mutate(
    label_general = src_post_primary %in% "TRUE" | src_stage %in% "General" |
      str_detect(coalesce(src_page_section, ""), "^General"),
    label_primary = src_post_primary %in% "FALSE" | src_stage %in% "Primary" |
      str_detect(coalesce(src_page_section, ""), "primary endorsements$"),
    settlement_month = date_precision %in% "month" &
      substr(date, 1, 7) == substr(settlement_date, 1, 7),
    exit_before_settlement = !is.na(endorsee_exit) &
      endorsee_exit <= settlement_date,
    post_primary = case_when(
      !is.na(date) & !settlement_month ~
        if_else(date > settlement_date, "TRUE", "FALSE"),
      label_general ~ "TRUE",
      label_primary ~ "FALSE",
      exit_before_settlement ~ "FALSE",
      .default      = NA_character_))
stopifnot(!any(final$label_general & final$label_primary))

cat("\n=== post_primary: TRUE", sum(final$post_primary %in% "TRUE"),
    "| FALSE", sum(final$post_primary %in% "FALSE"),
    "| NA", sum(is.na(final$post_primary)),
    "| undated rows set from source labels:",
    sum(is.na(final$date) & (final$label_general | final$label_primary)),
    "| from the endorsee's exit:",
    sum(is.na(final$date) & !final$label_general & !final$label_primary &
          final$exit_before_settlement),
    "| month dates in the settlement month:", sum(final$settlement_month),
    "(set from labels:",
    sum(final$settlement_month & !is.na(final$post_primary)), ") ===\n")
final |>
  count(contest_id, settlement_date, post_primary) |>
  pivot_wider(names_from = post_primary, values_from = n, values_fill = 0,
              names_prefix = "post_primary_") |>
  print(n = Inf, width = Inf)

# ---- 2b. endorser_party -----------------------------------------------------
party_map <- c("Democrat" = "Democrat", "Democrat-Liberal" = "Democrat",
               "Popular Democrat" = "Democrat", "New Progressive" = "Democrat",
               "Republican" = "Republican", "Independent" = "Independent")

party_terms <- officeholder |>
  transmute(endorser_id, endorser_type = office, start_date,
            end_date = coalesce(end_date, "9999-12-31"), roster_party = party)

# One roster party per row (see the header, step 2b); NA if the terms disagree
row_party <- final |>
  select(source_row_key, endorser_id, endorser_type) |>
  inner_join(windows, by = "source_row_key", relationship = "one-to-one") |>
  inner_join(party_terms, by = c("endorser_id", "endorser_type"),
             relationship = "many-to-many") |>
  mutate(cover   = !is.na(lookup_date) & start_date <= lookup_date &
                     lookup_date < end_date,
         later   = !is.na(lookup_date) & start_date > lookup_date,
         overlap = is.na(lookup_date) & start_date <= win_end &
                     end_date > win_start) |>
  group_by(source_row_key) |>
  summarise(roster_party = {
    p <- if (any(cover)) roster_party[cover]
         else if (any(later)) roster_party[later][order(start_date[later])][1]
         else roster_party[overlap]
    p <- unique(p)
    if (length(p) == 1) p else NA_character_
  }, .groups = "drop")

unmapped <- setdiff(na.omit(row_party$roster_party), names(party_map))
if (length(unmapped) > 0) {
  stop("Roster party values with no endorser_party code: ",
       paste(unmapped, collapse = ", "))
}

final <- final |>
  left_join(row_party, by = "source_row_key", relationship = "one-to-one") |>
  left_join(unattributed, by = "endorser_id", relationship = "many-to-one") |>
  mutate(endorser_party = coalesce(unname(party_map[roster_party]),
                                   unattributed_party))

no_party <- filter(final, is.na(endorser_party))
if (nrow(no_party) > 0) {
  print(select(no_party, source_row_key, endorser, endorser_id, contest_id,
               date), n = Inf, width = Inf)
  stop("Named endorsers without an endorser_party (above)")
}

cat("\n=== endorser_party:",
    paste(names(table(final$endorser_party)), table(final$endorser_party),
          sep = " ", collapse = " | "),
    "| from unattributed_endorsers.csv:", sum(is.na(final$roster_party)),
    "| recoded to Democrat:",
    sum(final$roster_party %in% c("Democrat-Liberal", "Popular Democrat",
                                  "New Progressive")), "===\n")

# ---- 2c. NOMINATE scores ----------------------------------------------------
voteview <- read_csv(file.path(dir_raw, "voteview", "HSall_members.csv"),
                     col_types = cols(.default = col_character())) |>
  filter(chamber %in% c("House", "Senate"), !is.na(bioguide_id)) |>
  transmute(endorser_id = bioguide_id, chamber,
            congress = as.integer(congress),
            voteview_party = case_when(
              as.numeric(party_code) == 100 ~ "Democrat",
              as.numeric(party_code) == 200 ~ "Republican",
              .default                      = "Independent"),
            endorser_nominate = nominate_dim1,
            endorser_nokken_poole = nokken_poole_dim1)

# Number of the Congress sitting on a date (the 1st met in 1789)
congress_on <- function(date) {
  year <- as.integer(substr(date, 1, 4))
  year <- if_else(substr(date, 6, 10) < "01-03", year - 1L, year)
  (year - 1789L) %/% 2L + 1L
}

members <- final |>
  filter(endorser_type %in% c("us_senator", "us_representative"),
         str_detect(endorser_id, "^[A-Z]\\d{6}$")) |>
  transmute(source_row_key, endorser, endorser_id, endorser_party, date,
            weight_category,
            chamber = if_else(endorser_type == "us_senator", "Senate",
                              "House"),
            sitting = congress_on(date))
stopifnot(!anyNA(members$sitting))

# Every Voteview row for the sitting Congress and the next one; keep the
# sitting Congress when it is there, and the next one only for an
# officeholder-elect (an endorsement between the November election and
# January 3)
member_scores <- members |>
  inner_join(voteview, by = c("endorser_id", "chamber"),
             relationship = "many-to-many") |>
  mutate(elect = congress == sitting + 1L &
           (substr(date, 6, 7) %in% c("11", "12") &
              as.integer(substr(date, 1, 4)) %% 2L == 0L |
              substr(date, 6, 10) %in% c("01-01", "01-02"))) |>
  filter(congress == sitting | elect) |>
  group_by(source_row_key) |>
  filter(congress == min(congress)) |>
  # Two rows in one Congress: the member changed party
  filter(n() == 1 | voteview_party == endorser_party) |>
  ungroup()
stopifnot(!anyDuplicated(member_scores$source_row_key))

# Career score for delegates with none in the sitting Congress
career_scores <- members |>
  filter(weight_category == "Non-voting delegate to Congress",
         !source_row_key %in% member_scores$source_row_key[
           !is.na(member_scores$endorser_nominate)]) |>
  inner_join(voteview |>
               filter(!is.na(endorser_nominate)) |>
               distinct(endorser_id, chamber, career = endorser_nominate),
             by = c("endorser_id", "chamber"),
             relationship = "many-to-many")
stopifnot(!anyDuplicated(career_scores$source_row_key))

final <- final |>
  left_join(select(member_scores, source_row_key, endorser_nominate,
                   endorser_nokken_poole),
            by = "source_row_key", relationship = "one-to-one") |>
  left_join(select(career_scores, source_row_key, career),
            by = "source_row_key", relationship = "one-to-one") |>
  mutate(endorser_nominate = coalesce(endorser_nominate, career)) |>
  select(-career)

no_score <- members |>
  filter(source_row_key %in%
           final$source_row_key[is.na(final$endorser_nominate)])
if (any(no_score$weight_category != "Non-voting delegate to Congress")) {
  print(filter(no_score,
               weight_category != "Non-voting delegate to Congress"),
        n = Inf, width = Inf)
  stop("Voting members of Congress without a NOMINATE score (above)")
}

cat("\n=== NOMINATE scores:", sum(!is.na(final$endorser_nominate)),
    "| Nokken-Poole:", sum(!is.na(final$endorser_nokken_poole)),
    "| officeholders-elect, scored in their first Congress:",
    sum(member_scores$elect),
    "| delegates with a career score only:", nrow(career_scores),
    "| delegates without a score:", nrow(no_score),
    "| governors and unattributed (empty):",
    nrow(final) - nrow(members), "===\n")
cat("\n=== Party in Voteview differs from endorser_party ===\n")
member_scores |>
  filter(voteview_party != endorser_party) |>
  select(source_row_key, endorser, date, endorser_party, voteview_party,
         endorser_nominate) |>
  print(n = Inf, width = Inf)

# ---- 2d. CFscores -----------------------------------------------------------
final <- final |>
  left_join(cfscores, by = "endorser_id", relationship = "many-to-one")

cat("\n=== CFscores:", sum(!is.na(final$endorser_cfscore)), "===\n")
final |>
  group_by(endorser_type, endorser_party) |>
  summarise(rows = n(), with_cfscore = sum(!is.na(endorser_cfscore)),
            mean_cfscore = round(mean(as.numeric(endorser_cfscore),
                                      na.rm = TRUE), 2),
            .groups = "drop") |>
  print(n = Inf)

# ---- 2e. Candidates' scores -------------------------------------------------
missing_cand <- anti_join(final, cand_scores, by = c("contest_id", "endorsee"))
if (nrow(missing_cand) > 0) {
  print(distinct(missing_cand, contest_id, endorsee), n = Inf)
  stop("Endorsees not in candidate_scores.csv (above); rerun ",
       "scripts/lookups/make_candidate_scores.R")
}

final <- final |>
  left_join(cand_scores, by = c("contest_id", "endorsee"),
            relationship = "many-to-one")

cat("\n=== Endorsee CFscores:", sum(!is.na(final$endorsee_cfscore)),
    "| with both CFscores:",
    sum(!is.na(final$endorsee_cfscore) & !is.na(final$endorser_cfscore)),
    "| endorsee NOMINATE:", sum(!is.na(final$endorsee_nominate)),
    "| with both NOMINATE scores:",
    sum(!is.na(final$endorsee_nominate) & !is.na(final$endorser_nominate)),
    "===\n")

# ---- 3. endorsement_id ------------------------------------------------------
final <- final |>
  arrange(contest_id, is.na(date), date, endorsee, endorser, source_row_key) |>
  mutate(endorsement_id = as.character(row_number()))

# ---- 4. Columns in the schema's order ---------------------------------------
final <- final |>
  select(endorsement_id, contest_id, year, party, endorsee, endorser,
         endorser_id, endorser_description, endorser_type, endorser_party,
         endorser_state,
         district, date, date_precision, post_primary, weight,
         weight_category, record_type, previous_endorsee, switch_type,
         source_dataset, source_row_key, also_in_sources,
         endorsement_evidence, endorser_region, endorser_ideology,
         ideological_distance, endorser_nominate, endorser_nokken_poole,
         endorser_cfscore, endorsee_cfscore, endorsee_nominate,
         home_state_endorsement, date_raw, notes)

stopifnot(nrow(final) == 4382, !anyDuplicated(final$endorsement_id),
          !anyNA(select(final, endorsement_id, contest_id, year, party,
                        endorsee, endorser, endorser_id, endorser_description,
                        endorser_type, endorser_state, date_precision,
                        weight, weight_category, record_type,
                        source_dataset, source_row_key)))

# ---- 5. Endorser IDs --------------------------------------------------------
endorser_ids <- final |>
  distinct(endorser_id, endorser, endorser_state) |>
  mutate(id_source = case_when(
    str_detect(endorser_id, "^[A-Z]\\d{6}$") ~ "bioguide",
    str_detect(endorser_id, "^E\\d{5}$")     ~ "generated",
    str_detect(endorser_id, "^U\\d{5}$")     ~ "unattributed")) |>
  arrange(endorser_id)
stopifnot(!anyDuplicated(endorser_ids$endorser_id),
          !anyNA(endorser_ids$id_source))

cat("\n=== Endorser IDs:", nrow(endorser_ids), "|",
    paste(names(table(endorser_ids$id_source)), table(endorser_ids$id_source),
          sep = ": ", collapse = " | "), "===\n")

# ---- Write ------------------------------------------------------------------
write_csv(final, out_path, na = "")
write_csv(endorser_ids, ids_path, na = "")
cat("\n=== Written:", out_path, "(", nrow(final), "rows ) and", ids_path,
    "===\n")
