# ==============================================================================
# parse_dates()
#
# Parse date text as written in a source (date_raw) into a Date and a
# date_precision value. Shared by the cleaning scripts for Sources 3 and 4.
#
#   x   character vector of date text
#
# Returns a tibble with one row per element of x:
#   date            Date, or NA
#   date_precision  "day" when a full date was parsed; "none" otherwise
#   date_text       text around a date found inside a longer value (step 2),
#                   e.g. "Daily News" from "Dec. 8, 2006 Daily News"; NA
#                   otherwise. The cleaning script keeps it in its notes.
#
# Step 1: the whole value is a date in one of these formats:
#   MM/DD/YY or M/D/YY      "12/06/11", "12/2/07"   two-digit year = 20YY
#   Mon. D, YYYY            "Dec. 6, 2011", "Sept. 25, 2007" (period optional)
#   Month D, YYYY           "December 6, 2011"
#
# Step 2 (only when step 1 fails): the value contains exactly ONE date in the
# "Mon. D, YYYY" / "Month D, YYYY" form, with other text around it, e.g.
#   "Dec. 8, 2006 Daily News", "reported by CBS News on Jan. 27, 2007".
# The date is taken; the rest of the text is returned in date_text.
# Values with two dates ("May 15, 2007/Sept. 25, 2007") are NOT parsed.
#
# Everything else returns NA and "none": blanks, month-only text ("May 2007",
# "02/19"), damaged dates ("01/ /08"), dates without a year ("Jan. 10
# article"), and impossible dates ("02/30/08").
#
# Assumption (docs/data_sources.md): two-digit years are 20YY, since every
# contest in Sources 3 and 4 is 2004 or later. Do not use this function for
# sources with dates before 2000.
# ==============================================================================

parse_dates <- function(x) {
  x   <- stringr::str_squish(x)
  out <- rep(as.Date(NA), length(x))
  txt <- rep(NA_character_, length(x))
  
  # Build a Date from parts; impossible dates become NA.
  to_date <- function(y, m, d) {
    as.Date(sprintf("%04d-%02d-%02d", y, m, d), format = "%Y-%m-%d")
  }
  
  # Month words: full names, usual abbreviations, and "Sept".
  month_words <- c(month.name, month.abb, "Sept")
  month_num   <- c(1:12, 1:12, 9)
  month_re    <- paste0("(", paste(month_words, collapse = "|"), ")")
  named_date  <- paste0("\\b", month_re, "\\.? (\\d{1,2}), (\\d{4})\\b")
  
  # ---- Step 1a: MM/DD/YY (whole value) ----------------------------------------
  m1  <- stringr::str_match(x, "^(\\d{1,2})/(\\d{1,2})/(\\d{2})$")
  ok1 <- !is.na(m1[, 1])
  out[ok1] <- to_date(2000L + as.integer(m1[ok1, 4]),
                      as.integer(m1[ok1, 2]), as.integer(m1[ok1, 3]))
  
  # ---- Step 1b: Month D, YYYY (whole value) ------------------------------------
  m2  <- stringr::str_match(x, paste0("^", month_re, "\\.? (\\d{1,2}), (\\d{4})$"))
  ok2 <- !is.na(m2[, 1])
  mon <- month_num[match(m2[, 2], month_words)]
  out[ok2] <- to_date(as.integer(m2[ok2, 4]), mon[ok2], as.integer(m2[ok2, 3]))
  
  # ---- Step 2: exactly one Month D, YYYY inside other text ----------------------
  n_found <- stringr::str_count(x, named_date)
  ok3 <- !ok1 & !ok2 & !is.na(n_found) & n_found == 1
  m3  <- stringr::str_match(x[ok3], named_date)
  out[ok3] <- to_date(as.integer(m3[, 4]),
                      month_num[match(m3[, 2], month_words)],
                      as.integer(m3[, 3]))
  # The rest of the text, with leftover punctuation at either end removed
  # ("Newsday, Jan. 30, 2007" -> "Newsday").
  rest <- stringr::str_squish(stringr::str_remove(x[ok3], named_date))
  rest <- stringr::str_remove_all(rest, "^[,;:/.[:space:]]+|[,;:/.[:space:]]+$")
  txt[ok3] <- ifelse(rest == "", NA, rest)
  
  tibble::tibble(
    date           = out,
    date_precision = ifelse(is.na(out), "none", "day"),
    date_text      = ifelse(is.na(out), NA_character_, txt)
  )
}

# ---- Test (run by hand after any change) ------------------------------------
# parse_dates(c("12/06/11", "12/2/07", "Dec. 6, 2011", "Sept. 25, 2007",
#               "December 6, 2011", "Dec. 8, 2006 Daily News",
#               "reported by CBS News on Jan. 27, 2007",
#               "Newsday, Jan. 30, 2007",
#               "May 15, 2007/Sept. 25, 2007", "for ex. Jan. 10 article",
#               "May 2007", "02/19", "", NA, "01/ /08", "02/30/08"))
# Expected (date, precision, date_text):
#   2011-12-06 day NA; 2007-12-02 day NA; 2011-12-06 day NA;
#   2007-09-25 day NA; 2011-12-06 day NA;
#   2006-12-08 day "Daily News"; 2007-01-27 day "reported by CBS News on";
#   2007-01-30 day "Newsday";
#   the last eight: NA none NA.