# =============================================================================
# correct_source3_dia.R
#
# Purpose: Apply the Source 3 (Democracy in Action) source corrections to its in-scope rows.
#
# Input:  data/05_scoped/source3_dia_scoped.csv
#         data/lookups/crosswalks/corrections_source3_dia.csv
# Output: data/06_corrected/source3_dia_corrected.csv
#
# Uses apply_corrections() (scripts/functions/apply_corrections.R), which checks
# every correction against the data before changing anything. Rows marked
# "drop" are removed and not saved; the corrections file records which rows
# and why. No columns are added.
# =============================================================================

library(readr)
library(dplyr)

source("scripts/functions/paths.R")
source("scripts/functions/apply_corrections.R")

in_path          <- file.path(dir_scoped, "source3_dia_scoped.csv")
corrections_path <- file.path(dir_crosswalk, "corrections_source3_dia.csv")
out_path         <- file.path(dir_corrected, "source3_dia_corrected.csv")

dir.create(dir_corrected, showWarnings = FALSE)

# ---- Read -------------------------------------------------------------------
scoped <- read_csv(in_path, col_types = cols(.default = col_character()), na = "")
stopifnot(nrow(scoped) == 758)

corrections <- read_csv(corrections_path,
                        col_types = cols(.default = col_character()), na = "")

# ---- Apply ------------------------------------------------------------------
corrected <- apply_corrections(scoped, corrections)
stopifnot(identical(names(corrected), names(scoped)))

# ---- Write ------------------------------------------------------------------
write_csv(corrected, out_path, na = "")
