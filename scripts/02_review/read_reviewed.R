# ==============================================================================
# read_reviewed.R
#
# Purpose: Turn each manually reviewed Excel file into plain-text records that
#          Git can show line by line:
#            1. *_reviewed.csv  - the reviewed data, every row and column
#            2. *_changes.csv   - the change log: one line per changed cell,
#                                 added row and dropped row
#
# Input: data/02_review/<source>/*_review.xlsx (manual review)
#       data/01_extracted/<source>/*_extracted.csv (before review)
# Output: data/03_reviewed/<source>/*_reviewed.csv
#       data/03_reviewed/<source>/*_changes.csv
#
# Rows marked review_action = "drop" are KEPT in *_reviewed.csv, so the file
# is a complete record of the review. They are removed in the cleaning
# scripts with filter(!review_action %in% "drop").
#
# Checks (see docs/review_protocol.md):
#   Structural problems stop the script before anything is written:
#     - a row_id appears twice
#     - a row_id is neither in the extracted file nor an added row (new-1, ...)
#     - a row of the extracted file is missing from the review copy
#     - a column of the extracted file is missing from the review copy
#     - review_action is not blank, edited, drop, added or flag
#   Review problems are listed in the Console but do not stop the script:
#     - review_action is set but review_note is blank
#     - a cell differs from the extracted file but review_action is blank
#     - review_action is "edited" but no cell differs
#     - review_action is "flag" (should be resolved before a file is complete)
#     - parsed_ok is FALSE and review_action is blank
#   Fix review problems in Excel, then re-run. The outputs are overwritten
#   on every run, so they always match the current review copies.
#
# row_id is the row's position in the extracted CSV (see make_review_copies.R),
# so the extracted file gets the same row_id here before the two are joined.
# ==============================================================================

library(readxl)
library(readr)
library(dplyr)
library(tidyr)
library(purrr)
library(stringr)

source("scripts/functions/paths.R")

sources       <- c("dia", "ballotpedia")
valid_actions <- c("edited", "drop", "added", "flag")   # plus blank

# ---- Normalize text before comparing ----------------------------------------
# Applied to both files, so the comparison sees only real edits:
#   1. Line endings: Excel writes line breaks inside a cell as \r\n (Windows
#      style) when it saves a file; the extracted CSVs use \n. Convert \r\n
#      and lone \r to \n.
#   2. str_trim() removes spaces and line breaks at either end
#      (read_excel's own trim_ws does not remove line breaks).
# Example: Ballotpedia evidence_url values wrapped in "\n<p>...\n</p>\n".
normalize_text <- function(x) str_trim(str_replace_all(x, "\r\n?", "\n"))

# ---- Read one pair of files ---------------------------------------------------

read_pair <- function(review_path) {
  name   <- str_remove(basename(review_path), "_review\\.xlsx$")
  source_name <- basename(dirname(review_path))       # dia or ballotpedia
  x_path <- file.path(dir_extracted, source_name, paste0(name, "_extracted.csv"))
  
  # Text only, so Excel's cell types cannot change any value. Both files go
  # through normalize_text() (see above).
  reviewed <- read_excel(review_path, col_types = "text") |>
    filter(!if_all(everything(), is.na)) |>            # empty formatted rows
    mutate(across(everything(), normalize_text)) |>
    mutate(review_action = str_to_lower(review_action))
  
  extracted <- read_csv(x_path, col_types = cols(.default = col_character()),
                        na = "", show_col_types = FALSE) |>
    mutate(across(everything(), normalize_text)) |>
    mutate(row_id = as.character(row_number()), .before = 1)
  
  list(name = name, source_name = source_name, reviewed = reviewed, extracted = extracted)
}

# ---- Structural checks: stop if any fail ------------------------------------

check_structure <- function(p) {
  r <- p$reviewed; x <- p$extracted
  problems <- c(
    if (any(is.na(r$row_id)))
      "rows with a blank row_id",
    if (any(duplicated(r$row_id)))
      paste("duplicated row_id:", paste(unique(r$row_id[duplicated(r$row_id)]),
                                        collapse = ", ")),
    {bad <- setdiff(r$row_id, x$row_id)
    bad <- bad[!str_detect(bad, "^new-\\d+$")]
    if (length(bad)) paste("row_id not in extracted file:",
                           paste(bad, collapse = ", "))},
    {gone <- setdiff(x$row_id, r$row_id)
    if (length(gone)) paste("extracted rows missing from review copy:",
                            paste(gone, collapse = ", "))},
    {miss <- setdiff(names(x), names(r))
    if (length(miss)) paste("columns missing:", paste(miss, collapse = ", "))},
    {bad <- setdiff(na.omit(r$review_action), valid_actions)
    if (length(bad)) paste("invalid review_action:", paste(bad, collapse = ", "))}
  )
  if (length(problems)) {
    stop(p$name, ":\n  ", paste(problems, collapse = "\n  "), call. = FALSE)
  }
}

# ---- Change log: one line per difference --------------------------------------

make_changes <- function(p) {
  r <- p$reviewed; x <- p$extracted
  data_cols <- setdiff(names(x), "row_id")
  
  # Long format: one line per row_id x column, extracted and reviewed values
  # side by side. NA and "" are treated as the same (a blank cell).
  long <- function(df, value_name) {
    df |>
      select(row_id, all_of(data_cols)) |>
      pivot_longer(-row_id, names_to = "column", values_to = value_name) |>
      mutate("{value_name}" := coalesce(.data[[value_name]], ""))
  }
  
  cell_changes <- full_join(long(x, "value_extracted"),
                            long(r, "value_reviewed"),
                            by = c("row_id", "column")) |>
    mutate(value_extracted = coalesce(value_extracted, "")) |>   # added rows
    filter(value_extracted != value_reviewed)
  
  drops <- r |>
    filter(review_action %in% "drop") |>
    transmute(row_id, column = NA_character_,
              value_extracted = NA_character_, value_reviewed = NA_character_)
  
  bind_rows(cell_changes, drops) |>
    left_join(select(r, row_id, review_action, review_note), by = "row_id") |>
    mutate(file = p$name, .before = 1) |>
    select(file, row_id, review_action, column,
           value_extracted, value_reviewed, review_note) |>
    arrange(suppressWarnings(as.numeric(row_id)), row_id, column)
}

# ---- Review checks: listed, not fatal -----------------------------------------

check_review <- function(p, changes) {
  r <- p$reviewed
  if (!"parsed_ok" %in% names(r)) r$parsed_ok <- NA_character_
  changed_ids <- unique(changes$row_id[!is.na(changes$column)])
  
  r |>
    mutate(issue = case_when(
      !is.na(review_action) & is.na(review_note)
      ~ "review_action set but review_note blank",
      is.na(review_action) & row_id %in% changed_ids
      ~ "cell changed but review_action blank",
      review_action %in% "edited" & !row_id %in% changed_ids
      ~ "marked edited but no cell changed",
      review_action %in% "flag"
      ~ "flag not resolved",
      str_to_upper(coalesce(parsed_ok, "")) == "FALSE" & is.na(review_action)
      ~ "parsed_ok FALSE with no review_action",
      TRUE ~ NA_character_)) |>
    filter(!is.na(issue)) |>
    transmute(file = p$name, row_id, review_action, issue)
}

# ---- Run ------------------------------------------------------------------------

review_files <- map(sources, \(s) list.files(file.path(dir_review, s),
                                             # skip Excel lock files (~$...)
                                             pattern = "^[^~].*_review\\.xlsx$",
                                             full.names = TRUE)) |>
  unlist()
if (length(review_files) == 0) stop("No review files found. Is the working ",
                                    "directory the project root?")

pairs <- map(review_files, read_pair)
walk(pairs, check_structure)            # stops here if any file is broken

all_changes <- list()
all_issues  <- list()

for (p in pairs) {
  changes <- make_changes(p)
  issues  <- check_review(p, changes)
  
  out_dir <- file.path(dir_reviewed, p$source_name)
  dir.create(out_dir, showWarnings = FALSE)
  write_csv(p$reviewed, file.path(out_dir, paste0(p$name, "_reviewed.csv")),
            na = "")
  write_csv(changes, file.path(out_dir, paste0(p$name, "_changes.csv")),
            na = "")
  
  all_changes[[p$name]] <- changes
  all_issues[[p$name]]  <- issues
}

# ---- Report -------------------------------------------------------------------

summary_tbl <- map_dfr(pairs, \(p) tibble(
  file    = p$name,
  rows    = nrow(p$reviewed),
  edited  = sum(p$reviewed$review_action %in% "edited"),
  added   = sum(p$reviewed$review_action %in% "added"),
  dropped = sum(p$reviewed$review_action %in% "drop"),
  cells_changed = sum(!is.na(all_changes[[p$name]]$column))
))
cat("\nReview summary:\n")
print(summary_tbl, n = Inf)

issues <- bind_rows(all_issues)
if (nrow(issues) > 0) {
  cat("\nReview problems to fix in Excel (", nrow(issues), "):\n", sep = "")
  print(issues, n = Inf)
} else {
  cat("\nNo review problems found.\n")
}
cat("\nWritten to", dir_reviewed, "\n")