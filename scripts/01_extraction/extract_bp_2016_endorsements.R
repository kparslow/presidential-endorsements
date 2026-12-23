# ============================================================================
# Extract endorsements from Ballotpedia: "Presidential endorsements, 2016"
#
# Input: data/00_raw/ballotpedia/bp_2016_endorsements.html
#        (https://ballotpedia.org/Presidential_endorsements,_2016, downloaded
#        2026-12-23 with download.file() in R)
# Output: data/01_extracted/ballotpedia/bp_2016_endorsements_extracted.csv
#
# The page has 19 endorsement tables (class "wikitable"; the two navigation
# boxes at the end are skipped), recorded in `source_table`:
#   1. Candidate tables -- "Endorsements of 2016 presidential candidate X"
#      for Clinton, Trump, Johnson, Stein, Cruz, Kasich and Sanders (10 rows
#      each; Stein 1). Columns Name | Status | Job title | Date | Source. The
#      candidate is in the title; Job title ("U.S. House, Ohio, District 13")
#      goes to endorser_description and Status ("Incumbent", "Former
#      representative") to note.
#   2. "2016 Republican Nominee Qualified Support" (4 rows): Title |
#      Supporter | Date | Source; endorsee Donald Trump; note "qualified
#      support".
#   3. Tables by endorser type -- governors (30), lieutenant governors (5),
#      attorneys general (3), U.S. senators (64), U.S. representatives
#      (285), mayors (28), former presidential candidates (14), state
#      senators (34), state representatives (65), influencer individuals
#      (40) and organizations (57). Columns <type> | Candidate | Date |
#      Source; endorser_description is the type from the table title
#      ("U.S. Senator"). The senators table's first header reads "State
#      Sen." on the page; the title is used instead.
#
# NOTE on two-candidate cells: 19 rows name a primary and a general-election
# candidate in one cell, e.g. Ken Buck: "Ted Cruz (primary) Donald Trump
# (general)", July 2016. Each becomes two rows, with stage "Primary" and
# "General". The page's date and source belong to the general-election
# endorsement, so the primary row has no date_raw or evidence_url and its
# note says so; the general row gets switch_direction "from" and
# switch_candidate the primary candidate (unless both name the same
# candidate, as for Clinton). Cells naming one candidate with "(primary)"
# get stage "Primary"; other rows have no stage.
#
# NOTE on dates: the page gives the month only ("July 2016"; one row
# "September, 2015"). date_raw keeps it as written. Where the source link's
# URL contains a date (/YYYY/MM/DD/), it goes in source_date as YYYY-MM-DD
# (the article's date, not necessarily the endorsement's).
#
# NOTE on switches within a table: an endorser listed more than once in the
# same table is put in date order, and every row after the first gets
# switch_direction = "from" and switch_candidate = the previous candidate,
# as in the 2024 page's script.
#
# NOTE on duplicates: the same endorsement often appears in a candidate
# table and an endorser-type table. All rows are kept; duplicate_in_page =
# TRUE marks rows whose endorser (Ballotpedia page link) + candidate + date
# appear in more than one table.
#
# Column conventions follow the 2024 page's script: `party` and `contest_id`
# are the CANDIDATE's party (2016D / 2016R; Johnson "L" and Stein "G", for
# rows dropped later as non-major-party contests). The endorser's party,
# from the party icon in the name cell, goes in endorser_party_note. A
# state written after the name, "Jim Jordan (Ohio)" or "Filemon Vela (Texas
# U.S. representative)", is moved to `state` as a postal code; the page's
# form stays in raw_text. "Elizabeth Warren/Issues and analysis" (a link
# label in the Clinton table) is cut to the name.
#
# NOTE on source quirks (kept in output rather than silently "corrected"):
#   - The tables have no district numbers outside the candidate tables'
#     Job title; district is blank.
#   - Some candidate-table rows have a blank Status and Job title
#     (organizations, Elizabeth Warren).
# ============================================================================

library(rvest)
library(xml2)
library(stringr)
library(dplyr)
library(purrr)
library(tibble)
source("scripts/functions/paths.R")

# ---- Config ----------------------------------------------------------------
input_path  <- file.path(dir_raw, "ballotpedia", "bp_2016_endorsements.html")
output_path <- file.path(dir_extracted, "ballotpedia", "bp_2016_endorsements_extracted.csv")
year <- 2016

# ---- Helper functions -------------------------------------------------------

node_text <- function(x) str_squish(str_replace_all(xml_text(x), "\u00a0", " "))

# Candidate -> party of the nomination contest
candidate_party <- c(
  "Hillary Clinton" = "D", "Bernie Sanders" = "D", "Martin O'Malley" = "D",
  "Donald Trump" = "R", "Ted Cruz" = "R", "John Kasich" = "R",
  "Marco Rubio" = "R", "Ben Carson" = "R", "Jeb Bush" = "R",
  "Chris Christie" = "R", "Carly Fiorina" = "R", "Lindsey Graham" = "R",
  "Mike Huckabee" = "R", "Rand Paul" = "R",
  "Gary Johnson" = "L", "Jill Stein" = "G"
)

# Endorser type from an endorser-type table's title
office_from_title <- function(title) {
  case_when(
    str_detect(title, "by Governors$")                     ~ "Governor",
    str_detect(title, "by Lt\\. Governors$")               ~ "Lieutenant Governor",
    str_detect(title, "by Attorneys General$")             ~ "Attorney General",
    str_detect(title, "by U\\.S\\. Senators$")             ~ "U.S. Senator",
    str_detect(title, "by U\\.S\\. Representatives$")      ~ "U.S. Representative",
    str_detect(title, "by Mayors$")                        ~ "Mayor",
    str_detect(title, "by Former Presidential Candidates$") ~ "Former presidential candidate",
    str_detect(title, "by State Senators$")                ~ "State Senator",
    str_detect(title, "by State Representatives$")         ~ "State Representative",
    str_detect(title, "by Influencer Individuals$")        ~ "Influencer (individual)",
    str_detect(title, "by Influencer Organizations$")      ~ "Influencer (organization)",
    TRUE ~ NA_character_
  )
}

# "Jim Jordan (Ohio)", "Filemon Vela (Texas U.S. representative)" ->
# name and state name
split_name_state <- function(x) {
  m <- str_match(x, "^(.+?) \\(([A-Z][A-Za-z ]+?)(?: U\\.S\\. representative| representative| congressman)?\\)$")
  is_state <- !is.na(m[, 3]) & m[, 3] %in% state.name
  list(name  = if_else(is_state, m[, 2], x),
       state = if_else(is_state, state.abb[match(m[, 3], state.name)], NA_character_))
}

# Date in a link's URL (/2016/08/07/) -> "2016-08-07"
url_date <- function(url) {
  m <- str_match(url, "/((?:19|20)\\d{2})/(\\d{2})/(\\d{2})(?:/|$)")
  d <- as.Date(paste(m[, 2], m[, 3], m[, 4], sep = "-"), format = "%Y-%m-%d")
  if_else(is.na(d), NA_character_, format(d))
}

# "Ted Cruz (primary) Donald Trump (general)" -> candidates and stages
split_candidates <- function(cell) {
  m <- str_match_all(cell, "(.+?) \\((primary|general)\\)")[[1]]
  if (nrow(m) == 0) return(tibble(endorsee = cell, stage = NA_character_))
  tibble(endorsee = str_squish(m[, 2]), stage = str_to_title(m[, 3]))
}

# ---- Step 1: Read HTML ------------------------------------------------------

doc <- read_html(input_path, encoding = "UTF-8")
tables <- xml_find_all(doc, "//table[contains(@class, 'wikitable')]")
stopifnot(length(tables) == 19)

# ---- Step 2: Parse each table -----------------------------------------------

parse_table <- function(tbl) {
  rows    <- xml_find_all(tbl, ".//tr")
  title   <- node_text(rows[[1]])
  header  <- node_text(xml_find_all(rows[[2]], "./th"))
  section <- node_text(xml_find_first(tbl, "preceding::h2[1]"))
  title_candidate <- str_match(title, "presidential candidate (.+)$")[1, 2]
  if (str_detect(title, "Republican Nominee Qualified Support")) title_candidate <- "Donald Trump"
  data_rows <- rows[-(1:2)]
  # Skip the empty footer row (one cell spanning the table)
  data_rows <- data_rows[map_lgl(data_rows, ~ length(xml_find_all(.x, "./td")) == length(header))]

  map_dfr(data_rows, function(r) {
    cells <- xml_find_all(r, "./td")
    vals  <- setNames(node_text(cells), header)
    name_col <- if (header[1] == "Title") 2 else 1
    # The name cell's first link that is not the party icon
    name_links <- xml_find_all(cells[[name_col]], ".//a[not(img)]")
    party_icon <- xml_attr(xml_find_first(cells[[name_col]], ".//a/img"), "alt")
    name_state <- split_name_state(str_remove(vals[[name_col]], "/Issues and analysis$"))
    evidence   <- xml_attr(xml_find_all(cells[[length(cells)]], ".//a"), "href")
    evidence   <- if (length(evidence) > 0) paste(evidence, collapse = "; ") else NA_character_

    if (header[1] == "Name" && "Job title" %in% header) {          # candidate tables
      description <- na_if(vals[["Job title"]], "")
      status      <- na_if(vals[["Status"]], "")
      cands       <- tibble(endorsee = title_candidate, stage = NA_character_)
    } else if (header[1] == "Title") {                             # qualified support
      description <- vals[["Title"]]
      status      <- "qualified support"
      cands       <- tibble(endorsee = title_candidate, stage = NA_character_)
    } else {                                                       # endorser-type tables
      description <- office_from_title(title)
      status      <- NA_character_
      cands       <- split_candidates(vals[["Candidate"]])
    }
    two <- nrow(cands) == 2
    tibble(
      page_section         = section,
      source_table         = title,
      endorsee_raw         = cands$endorsee,
      stage                = cands$stage,
      endorser_name        = name_state$name,
      endorser_description = description,
      endorser_party_note  = party_icon,
      state                = name_state$state,
      # In a two-candidate cell the date and source are the general row's
      date_raw             = if (two) c(NA, vals[["Date"]]) else vals[["Date"]],
      evidence_url         = if (two) c(NA, evidence) else evidence,
      note                 = if (two) c(paste0(c(status, "date and source on the page are for the general-election endorsement"), collapse = "; "), status) else status,
      switch_direction     = if (two && cands$endorsee[1] != cands$endorsee[2]) c(NA, "from") else NA_character_,
      switch_candidate     = if (two && cands$endorsee[1] != cands$endorsee[2]) c(NA, cands$endorsee[1]) else NA_character_,
      .split               = two,
      endorser_url         = if (length(name_links) > 0) xml_attr(name_links[[1]], "href") else NA_character_,
      raw_text             = paste(vals, collapse = " | ")
    )
  })
}

df <- map_dfr(tables, parse_table)
cat("Table rows extracted (after splitting two-candidate cells):", nrow(df), "\n")

# Switches: an endorser listed more than once in the same table. Rows from
# two-candidate cells are left out (their switch is set above).
parse_month <- function(x) {
  m <- str_match(x, "^([A-Z][a-z]+),? (\\d{4})$")
  as.Date(ifelse(is.na(match(m[, 2], month.name)), NA,
                 sprintf("%s-%02d-01", m[, 3], match(m[, 2], month.name))))
}
df <- df %>%
  mutate(endorsee = endorsee_raw, .date = parse_month(date_raw), .row = row_number()) %>%
  group_by(source_table, endorser_url, .split) %>%
  arrange(.date, .row, .by_group = TRUE) %>%
  mutate(
    .later = !.split & !is.na(endorser_url) & row_number() > 1 &
      endorsee != lag(endorsee),
    switch_direction = if_else(.later, "from", switch_direction),
    switch_candidate = if_else(.later, lag(endorsee), switch_candidate)
  ) %>%
  ungroup() %>%
  arrange(.row)

# ---- Step 3: Constant fields, checks, column order --------------------------

stopifnot(all(df$endorsee %in% names(candidate_party)))

df <- df %>%
  mutate(
    party        = unname(candidate_party[endorsee]),
    contest_id   = paste0(year, party),
    year         = year,
    district     = NA_character_,
    record_type  = "endorsement",
    endorser_url = if_else(str_starts(endorser_url, "/"), paste0("https://ballotpedia.org", endorser_url), endorser_url),
    source_date  = url_date(evidence_url),
    citation     = NA_character_,
    parsed_ok    = !is.na(endorser_name) & endorser_name != "" & !is.na(endorsee) &
                   (is.na(date_raw) | !is.na(.date)),
    raw_text     = if_else(parsed_ok, raw_text, paste0("[UNMATCHED] ", raw_text))
  )

# Same endorser (Ballotpedia link) + candidate + date in more than one table
dup_key  <- paste(df$endorser_url, df$endorsee, df$date_raw)
n_tables <- tapply(df$source_table, dup_key, function(x) length(unique(x)))
df$duplicate_in_page <- !is.na(df$endorser_url) & !is.na(df$date_raw) &
  as.vector(n_tables[dup_key]) > 1

df <- df %>%
  select(
    contest_id, year, party, endorsee,
    endorser_name, endorser_description, endorser_party_note,
    state, district,
    date_raw, note, record_type, switch_direction, switch_candidate,
    evidence_url,
    parsed_ok, raw_text,
    # Ballotpedia-specific columns (see header comments)
    endorsee_raw, page_section, source_table, endorser_url, citation, source_date,
    duplicate_in_page, stage
  )

# ---- Step 4: Validation checkpoints, report, and write out -----------------
# Expected from manual inspection: 690 table rows (10 x 6 candidate tables,
# Stein 1, qualified support 4, and 30 + 5 + 3 + 64 + 285 + 28 + 14 + 34 +
# 65 + 40 + 57 by endorser type), plus 19 extra rows from two-candidate
# cells (11 representatives, 1 former candidate, 7 organizations), of which
# 17 are switches (the other two name Clinton twice); 104 rows are flagged
# duplicate_in_page.

cat("\nRows per section and table:\n")
print(count(df, page_section, source_table), n = Inf)

cat("\nRows by stage:\n")
print(count(df, stage))

cat("\nTwo-candidate cells (both rows):\n")
print(df %>% filter(str_detect(raw_text, "\\(general\\)")) %>%
        select(endorser_name, endorsee, stage, date_raw, switch_candidate), n = Inf)

cat("\nSwitches:", sum(!is.na(df$switch_direction)),
    "| duplicate_in_page:", sum(df$duplicate_in_page),
    "| source_date from the link:", sum(!is.na(df$source_date)),
    "| state from the name:", sum(!is.na(df$state)), "\n")

stopifnot(
  nrow(df) == 690 + 19,
  sum(!is.na(df$switch_direction)) == 17,
  sum(df$duplicate_in_page) == 104,
  all(df$parsed_ok)
)

cat("\nEndorsements per candidate:\n")
print(count(df, endorsee, sort = TRUE), n = Inf)

dir.create(dirname(output_path), recursive = TRUE, showWarnings = FALSE)
write.csv(df, output_path, row.names = FALSE, na = "", fileEncoding = "UTF-8")
