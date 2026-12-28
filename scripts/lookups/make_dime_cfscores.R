# ============================================================================
# Build the CFscore table: data/lookups/reference/dime_cfscores.csv
#
# One row per endorser with a career CFscore from DIME (Database on Ideology,
# Money in Politics, and Elections, version 4.0; Bonica 2024). CFscores place
# candidates on one left-right scale from the donors they share, so governors
# and members of Congress can be compared.
#
# The raw DIME file is not in the repository (30 MB). Download the candidate
# file from https://data.stanford.edu/dime and save it as
# data/00_raw/dime/dime_recipients_1979_2024.csv.gz. Only this script needs
# it; the pipeline reads the table this script writes.
#
# Input:  data/00_raw/dime/dime_recipients_1979_2024.csv.gz
#         data/00_raw/voteview/HSall_members.csv (Bioguide ID to ICPSR code)
#         data/09_merged/merged_endorsements.csv (the endorsers)
#         data/lookups/crosswalks/dime_ids.csv (hand-checked DIME IDs)
# Output: data/lookups/reference/dime_cfscores.csv
#
# Matching an endorser to a DIME record (bonica.rid):
#   1. dime_ids.csv, where the endorser is in it. It has every governor
#      (DIME has no ID shared with this project, so they were matched by name
#      and state and checked) and the members of Congress whose ICPSR code is
#      missing or wrong in DIME. status is "matched", "not_in_dime" or
#      "pooled" (DIME's record combines the endorser with a relative who
#      gives over 10% of its donors, so its score is neither person's).
#   2. Other members of Congress: Bioguide ID to ICPSR code in Voteview, and
#      ICPSR code to bonica.rid in DIME.
# One person has one record, so one score, whichever office they endorsed
# from. Records with fewer than 25 donors over the career are not used.
#
# Run after 08_merge and before 09_final_clean, and only when endorsers are
# added or dime_ids.csv changes. The script stops if a governor is missing
# from dime_ids.csv or a member matches more than one record; add a line for
# them to dime_ids.csv.
# ============================================================================

library(readr)
library(dplyr)
library(stringr)

source("scripts/functions/paths.R")

min_donors <- 25

dime_path <- file.path(dir_raw, "dime", "dime_recipients_1979_2024.csv.gz")
out_path  <- file.path(dir_reference, "dime_cfscores.csv")

if (!file.exists(dime_path)) {
  stop("The raw DIME file is not in ", dirname(dime_path),
       "; see the header of this script")
}

# ---- Read -------------------------------------------------------------------
# DIME has one row per candidate, office and election cycle; the career score
# is the same on every row of a bonica.rid
dime_rows <- read_csv(dime_path,
                      col_select = c(bonica.rid, name, cycle, recipient.type,
                                     ICPSR2, recipient.cfscore,
                                     num.givers.total),
                      col_types = cols(.default = col_character())) |>
  filter(recipient.type == "cand")

dime <- dime_rows |>
  group_by(bonica_rid = bonica.rid) |>
  summarise(dime_name   = first(name),
            cfscore     = first(recipient.cfscore),
            n_scores    = n_distinct(recipient.cfscore),
            num_donors  = max(as.integer(num.givers.total)),
            first_cycle = min(cycle),
            last_cycle  = max(cycle))
stopifnot(all(dime$n_scores == 1))

endorsers <- read_csv(file.path(dir_merged, "merged_endorsements.csv"),
                      col_types = cols(.default = col_character()),
                      na = "") |>
  filter(!str_detect(endorser_id, "^U\\d{5}$")) |>
  group_by(endorser_id) |>
  summarise(endorser = first(endorser),
            governor = any(endorser_type == "governor"))

crosswalk <- read_csv(file.path(dir_crosswalk, "dime_ids.csv"),
                      col_types = cols(.default = col_character()), na = "")
stopifnot(!anyDuplicated(crosswalk$endorser_id),
          all(crosswalk$status %in% c("matched", "not_in_dime", "pooled")),
          all((crosswalk$status == "matched") == !is.na(crosswalk$bonica_rid)),
          all(na.omit(crosswalk$bonica_rid) %in% dime$bonica_rid))

# ---- 1. Hand-checked IDs ----------------------------------------------------
unchecked <- filter(endorsers, governor,
                    !endorser_id %in% crosswalk$endorser_id)
if (nrow(unchecked) > 0) {
  print(unchecked, n = Inf)
  stop("Governors not in dime_ids.csv (above)")
}

by_crosswalk <- crosswalk |>
  filter(status == "matched", endorser_id %in% endorsers$endorser_id) |>
  transmute(endorser_id, bonica_rid, matched_by = "crosswalk")

# ---- 2. Members of Congress, by ICPSR code ----------------------------------
icpsr <- read_csv(file.path(dir_raw, "voteview", "HSall_members.csv"),
                  col_types = cols(.default = col_character())) |>
  filter(chamber %in% c("House", "Senate"), !is.na(bioguide_id)) |>
  distinct(endorser_id = bioguide_id, icpsr = str_remove(icpsr, "\\.0$"))

by_icpsr <- endorsers |>
  filter(!endorser_id %in% crosswalk$endorser_id) |>
  inner_join(icpsr, by = "endorser_id", relationship = "one-to-many") |>
  inner_join(distinct(dime_rows, icpsr = ICPSR2, bonica_rid = bonica.rid),
             by = "icpsr", relationship = "many-to-many") |>
  distinct(endorser_id, bonica_rid) |>
  mutate(matched_by = "icpsr")

ambiguous <- filter(by_icpsr, n() > 1, .by = endorser_id)
if (nrow(ambiguous) > 0) {
  print(left_join(ambiguous, dime, by = "bonica_rid"), n = Inf, width = Inf)
  stop("Members with more than one DIME record (above)")
}

# ---- Combine ----------------------------------------------------------------
matched <- bind_rows(by_crosswalk, by_icpsr) |>
  left_join(dime, by = "bonica_rid", relationship = "many-to-one") |>
  left_join(select(endorsers, endorser_id, endorser), by = "endorser_id",
            relationship = "one-to-one") |>
  select(endorser_id, endorser, bonica_rid, dime_name, matched_by, cfscore,
         num_donors, first_cycle, last_cycle) |>
  arrange(endorser_id)

# Two endorsers must not share a record
stopifnot(!anyDuplicated(matched$endorser_id),
          !anyDuplicated(matched$bonica_rid))

too_few <- filter(matched, is.na(cfscore) | num_donors < min_donors)
scores  <- filter(matched, !is.na(cfscore), num_donors >= min_donors)

cat("\n=== Endorsers:", nrow(endorsers), "| with a CFscore:", nrow(scores),
    "( crosswalk", sum(scores$matched_by == "crosswalk"), ", ICPSR",
    sum(scores$matched_by == "icpsr"), ") | matched, under", min_donors,
    "donors:", nrow(too_few), "| no usable record:",
    nrow(endorsers) - nrow(matched), "===\n")
cat("\n=== Under", min_donors, "donors, not used ===\n")
print(select(too_few, endorser_id, endorser, dime_name, cfscore, num_donors),
      n = Inf, width = Inf)
cat("\n=== Member of Congress with no DIME record and no line in",
    "dime_ids.csv ===\n")
endorsers |>
  filter(!endorser_id %in% c(crosswalk$endorser_id, by_icpsr$endorser_id)) |>
  print(n = Inf)

write_csv(scores, out_path, na = "")
cat("\n=== Written:", out_path, "(", nrow(scores), "rows ) ===\n")
