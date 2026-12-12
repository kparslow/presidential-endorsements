# ==============================================================================
# std_cols: the columns a standardized file may contain, in this order.
#
# Each standardizing script ends with
#   clean <- select(clean, any_of(std_cols), starts_with("src_"))
# so it keeps the columns it supplies, in this order, followed by its src_
# columns. Columns a source cannot supply are added (as NA) in the final clean;
# fields that later stages fill are not listed here. See the stage table in
# docs/final_schema.md.
# ==============================================================================

std_cols <- c(
  "contest_id", "year", "party", "endorsee", "endorser",
  "endorser_description", "endorser_state", "district",
  "date", "date_precision", "date_raw", "weight", "record_type",
  "source_dataset", "source_row_key", "endorsement_evidence",
  # supplementary
  "count", "endorser_region", "endorser_ideology",
  "ideological_distance", "home_state_endorsement"
)