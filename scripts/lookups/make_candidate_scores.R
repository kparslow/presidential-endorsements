# ============================================================================
# Build the candidate score table: data/lookups/reference/candidate_scores.csv
#
# One row per candidate x contest in candidates.csv, with the candidate's
# career CFscore (DIME 4.0; Bonica 2024) and DW-NOMINATE first dimension
# (Voteview), on the same scales as the endorsers' scores.
#
# Input:  data/lookups/reference/candidates.csv
#         data/lookups/crosswalks/candidate_ids.csv (hand-checked IDs)
#         data/lookups/reference/dime_cfscores.csv (the endorsers' CFscores)
#         data/00_raw/dime/dime_recipients_1979_2024.csv.gz (not in the
#           repository; see make_dime_cfscores.R)
#         data/00_raw/voteview/HSall_members.csv
# Output: data/lookups/reference/candidate_scores.csv
#
# candidate_ids.csv has one row per candidate x contest: endorser_id (the
# roster's ID, blank for someone never in the roster), bonica_rid (DIME's
# ID), status ("matched" or "not_in_dime") and note.
#
# cfscore: DIME's career score on one record (decisions 2026-12-28).
#   - The record of the presidential campaign, where DIME keeps one apart from
#     the person's other offices; otherwise their only record. So someone who
#     is both a candidate and an endorser can have a different score in each
#     role (listed in the output).
#   - For eight nominees (both Bushes, both Clintons, Dole, Kerry, McCain,
#     Romney) DIME has a separate general-election record, with an ID ending
#     in "nominee"; the primary one is used.
#   - Donald Trump's and Joe Biden's 2020 records have an ID ending in
#     "nominee" too, but hold primary and general-election donors together,
#     and are used because there is no other. Biden's 2020 record is used for
#     2020D and 2024D, and his earlier record for 1988D and 2008D.
#   - Records with fewer than 25 donors are not used.
# nominate: candidates who served in Congress, joined on Bioguide ID, whether
#   they served before or after the contest. Someone who served in both
#   parties has the score of the contest's party. Voteview's scores for
#   presidents are not used: they come from positions a president took on
#   bills, not from votes cast.
#
# Run after make_dime_cfscores.R and before 09_final_clean, and only when
# candidates.csv, candidate_ids.csv or the endorsers' scores change.
# ============================================================================

library(readr)
library(dplyr)

source("scripts/functions/paths.R")

min_donors <- 25

dime_path <- file.path(dir_raw, "dime", "dime_recipients_1979_2024.csv.gz")
out_path  <- file.path(dir_reference, "candidate_scores.csv")

if (!file.exists(dime_path)) {
  stop("The raw DIME file is not in ", dirname(dime_path),
       "; see the header of make_dime_cfscores.R")
}

read_text <- function(path) {
  read_csv(path, col_types = cols(.default = col_character()), na = "")
}

# ---- Read -------------------------------------------------------------------
candidates <- read_text(file.path(dir_reference, "candidates.csv")) |>
  select(contest_id, candidate)
ids <- read_text(file.path(dir_crosswalk, "candidate_ids.csv"))
endorser_scores <- read_text(file.path(dir_reference, "dime_cfscores.csv"))

stopifnot(!anyDuplicated(select(ids, contest_id, candidate)),
          nrow(anti_join(candidates, ids,
                         by = c("contest_id", "candidate"))) == 0,
          nrow(ids) == nrow(candidates),
          all(ids$status %in% c("matched", "not_in_dime")),
          all((ids$status == "matched") == !is.na(ids$bonica_rid)))

# ---- CFscores ---------------------------------------------------------------
dime <- read_csv(dime_path,
                 col_select = c(bonica.rid, name, cycle, recipient.type,
                                recipient.cfscore, num.givers.total),
                 col_types = cols(.default = col_character())) |>
  filter(recipient.type == "cand", bonica.rid %in% ids$bonica_rid) |>
  group_by(bonica_rid = bonica.rid) |>
  summarise(dime_name   = first(name),
            cfscore     = first(recipient.cfscore),
            num_donors  = max(as.integer(num.givers.total)),
            first_cycle = min(cycle),
            last_cycle  = max(cycle))
stopifnot(all(na.omit(ids$bonica_rid) %in% dime$bonica_rid))

# Candidates scored on another record than the one they have as an endorser
cat("\n=== Candidates with a different CFscore as an endorser ===\n")
ids |>
  inner_join(select(endorser_scores, endorser_id, endorser_rid = bonica_rid,
                    endorser_cfscore = cfscore),
             by = "endorser_id", relationship = "many-to-one") |>
  filter(bonica_rid != endorser_rid) |>
  left_join(dime, by = "bonica_rid", relationship = "many-to-one") |>
  select(contest_id, candidate, bonica_rid, cfscore, endorser_rid,
         endorser_cfscore) |>
  print(n = Inf, width = Inf)

# ---- NOMINATE ---------------------------------------------------------------
nominate <- read_text(file.path(dir_raw, "voteview", "HSall_members.csv")) |>
  filter(chamber %in% c("House", "Senate"), !is.na(bioguide_id),
         !is.na(nominate_dim1)) |>
  distinct(endorser_id = bioguide_id,
           party = case_when(as.numeric(party_code) == 100 ~ "D",
                             as.numeric(party_code) == 200 ~ "R",
                             .default                      = "I"),
           nominate = nominate_dim1)

# One score per candidate and contest: the only one, or the contest party's
nominate_scores <- candidates |>
  left_join(select(ids, contest_id, candidate, endorser_id),
            by = c("contest_id", "candidate"), relationship = "one-to-one") |>
  inner_join(nominate, by = "endorser_id", relationship = "many-to-many") |>
  filter(n_distinct(nominate) == 1 |
           party == substr(contest_id, 5, 5), .by = c(contest_id, candidate)) |>
  distinct(contest_id, candidate, nominate)
stopifnot(!anyDuplicated(select(nominate_scores, contest_id, candidate)))

# ---- Combine ----------------------------------------------------------------
scores <- candidates |>
  left_join(select(ids, contest_id, candidate, endorser_id, bonica_rid),
            by = c("contest_id", "candidate"), relationship = "one-to-one") |>
  left_join(dime, by = "bonica_rid", relationship = "many-to-one") |>
  mutate(cfscore = if_else(num_donors >= min_donors, cfscore,
                           NA_character_)) |>
  left_join(nominate_scores, by = c("contest_id", "candidate"),
            relationship = "one-to-one") |>
  arrange(contest_id, candidate)
stopifnot(nrow(scores) == nrow(candidates))

cat("\n=== Candidate rows:", nrow(scores), "| with a CFscore:",
    sum(!is.na(scores$cfscore)), "| with a NOMINATE score:",
    sum(!is.na(scores$nominate)), "===\n")
cat("\n=== No CFscore ===\n")
scores |>
  filter(is.na(cfscore)) |>
  select(contest_id, candidate, bonica_rid, num_donors) |>
  print(n = Inf)

write_csv(scores, out_path, na = "")
cat("\n=== Written:", out_path, "(", nrow(scores), "rows ) ===\n")
