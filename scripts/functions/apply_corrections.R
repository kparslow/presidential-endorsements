# ==============================================================================
# apply_corrections()
#
# Apply one source's corrections file to that source's in-scope rows.
# Used by the scripts in scripts/05_correct/.
#
#   data         the source's scoped rows, every column read as text (na = "")
#   corrections  the source's corrections file, read the same way, with columns
#                source_row_key, column, value_raw, value_corrected, reason
#
# A correction either changes one value (column = a column of data) or removes
# a row (column = "row", value_corrected = "drop"). A blank value_raw or
# value_corrected is NA, so a blank cell can be filled and a value can be
# emptied.
#
# Every correction is checked before anything changes; the function stops and
# lists the problems if any check fails:
#   - source_row_key is a row of data
#   - column is a column of data, or "row"
#   - no source_row_key + column pair appears twice
#   - a "row" correction has value_corrected = "drop"
#   - a dropped row has no other corrections
#   - reason is not blank
#   - the current value equals value_raw (so a correction never overwrites a
#     value that has changed upstream since it was written)
#
# Returns data with the values changed and the dropped rows removed. No columns
# are added. Prints the number of values changed and rows dropped.
# ==============================================================================

apply_corrections <- function(data, corrections) {
  stopifnot(!anyDuplicated(data$source_row_key))

  changes <- dplyr::filter(corrections, column != "row")
  drops   <- dplyr::filter(corrections, column == "row")

  # Current value of each change's cell (NA where the key or column is missing;
  # those cases are reported by the checks below).
  row_index <- match(changes$source_row_key, data$source_row_key)
  current <- vapply(seq_len(nrow(changes)), \(i) {
    col <- changes$column[i]
    if (is.na(row_index[i]) || !col %in% names(data)) return(NA_character_)
    data[[col]][row_index[i]]
  }, character(1))
  # Two values match when both are blank, or both are filled and equal.
  same <- (is.na(current) & is.na(changes$value_raw)) |
    (!is.na(current) & !is.na(changes$value_raw) & current == changes$value_raw)
  same[is.na(same)] <- FALSE

  pair <- paste(corrections$source_row_key, corrections$column)
  problems <- list(
    "source_row_key not in the data" =
      dplyr::filter(corrections, !source_row_key %in% data$source_row_key),
    "column not in the data" =
      dplyr::filter(corrections, column != "row", !column %in% names(data)),
    "source_row_key + column corrected more than once" =
      corrections[pair %in% pair[duplicated(pair)], ],
    "row correction that is not \"drop\"" =
      dplyr::filter(drops, !value_corrected %in% "drop"),
    "dropped row with other corrections" =
      dplyr::filter(changes, source_row_key %in% drops$source_row_key),
    "blank reason" =
      dplyr::filter(corrections, is.na(reason) | trimws(reason) == ""),
    "current value differs from value_raw" =
      dplyr::mutate(changes, current_value = current)[!same, ] |>
        dplyr::filter(source_row_key %in% data$source_row_key,
                      column %in% names(data))
  )
  problems <- problems[vapply(problems, nrow, integer(1)) > 0]
  if (length(problems) > 0) {
    for (p in names(problems)) {
      cat("\nProblem:", p, "\n")
      print(dplyr::select(problems[[p]], -dplyr::any_of("reason")),
            n = Inf, width = Inf)
    }
    stop("Fix the corrections file before applying it.", call. = FALSE)
  }

  # Change values, one cell at a time.
  for (i in seq_len(nrow(changes))) {
    data[[changes$column[i]]][row_index[i]] <- changes$value_corrected[i]
  }
  # Remove dropped rows.
  out <- dplyr::filter(data, !source_row_key %in% drops$source_row_key)

  cat("Values changed:", nrow(changes), "| rows dropped:", nrow(drops),
      "| rows out:", nrow(out), "\n")
  out
}
