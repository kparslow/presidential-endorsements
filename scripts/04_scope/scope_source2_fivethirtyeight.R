# =============================================================================
# scope_source2_fivethirtyeight.R
#
# Purpose: Keep the Source 2 rows whose endorser is in scope for version 1.
#
# Input:  data/04_standardized/source2_fivethirtyeight_standardized.csv
# Output: data/05_scoped/source2_fivethirtyeight_scoped.csv   (in-scope rows)
#         data/05_scoped/source2_fivethirtyeight_excluded.csv (other rows,
#         with scope_status)
#
# Rule: endorser_description has only three values in this source: "U.S.
# Representative", "U.S. Senator" and "Governor". All three are in-scope
# offices, so every row is "in", except territorial governors (PR, GU, AS,
# MP, VI), which are out. The script stops if any other value appears, so a
# changed input cannot pass through unchecked.
#
# Not in the public repo: both outputs are gitignored, like the raw and
# standardized files.
# =============================================================================

library(readr)
library(dplyr)

source("scripts/functions/paths.R")

in_path       <- file.path(dir_standardized, "source2_fivethirtyeight_standardized.csv")
scoped_path   <- file.path(dir_scoped, "source2_fivethirtyeight_scoped.csv")
excluded_path <- file.path(dir_scoped, "source2_fivethirtyeight_excluded.csv")

dir.create(dir_scoped, showWarnings = FALSE)

# ---- Read -------------------------------------------------------------------
std <- read_csv(in_path, col_types = cols(.default = col_character()), na = "")
stopifnot(nrow(std) == 3422, !anyDuplicated(std$source_row_key))
std_names <- names(std)

# ---- Rule -------------------------------------------------------------------
in_scope_descriptions <- c("U.S. Representative", "U.S. Senator", "Governor")

territories <- c("PR", "GU", "AS", "MP", "VI")

std <- std |>
  mutate(scope_status = case_when(
    endorser_description == "Governor" & endorser_state %in% territories ~ "out",
    endorser_description %in% in_scope_descriptions ~ "in"))

cat("\n=== Scope status by description ===\n")
print(count(std, endorser_description, scope_status))

stopifnot(!anyNA(std$scope_status))

# ---- Write ------------------------------------------------------------------
scoped   <- std |> filter(scope_status == "in") |> select(all_of(std_names))
excluded <- std |> filter(scope_status != "in") |>
  select(all_of(std_names), scope_status)

stopifnot(nrow(scoped) + nrow(excluded) == nrow(std))

write_csv(scoped,   scoped_path,   na = "")
write_csv(excluded, excluded_path, na = "")