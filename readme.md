presidential-endorsements
================

# Presidential Endorsements Data

The project compiles and cleans data from presidential primary contests
to create a history of endorsements by political insiders. Version 1
covers endorsements by governors, U.S. senators and U.S. representatives
(see Scope of Version 1). The purpose of the dataset is to document and
analyze patterns in the endorsement behavior of political insiders for
the purpose of understanding who they endorse and when they endorse.

## Project Status

*In progress — data compilation phase.* Raw data from all four sources
has been acquired and extracted. Manual review is complete. All four
sources have a rough clean (intermediate files); source corrections and
merging are next.

## Overview

Endorsements act as a strategic tool for political insiders and elite to
transmit information about candidates and influence voter beliefs and
behavior. Other data sets tracking endorsement-level activity have
limited scope and are often disjointed by individual election contests.
Earlier more comprehensive endorsement data sets, e.g. Cohen et
al. (2008), have not maintained data from elections over the past two
decades. This project builds on the comprehensive data set built by
Cohen et al. to create an up-to-date database of endorsements beginning
in 1972 up to the 2024 presidential primary.

## Scope of Version 1

Version 1 of the dataset is limited to endorsements by sitting
governors, U.S. senators and U.S. representatives (including non-voting
delegates to the U.S. House).

Recent endorsement trackers, such as FiveThirtyEight and Democracy in
Action, record endorsements by these major officeholders most
consistently. Coverage of other endorsers (state and local officials,
newspapers, organizations and individuals) varies across sources and
election years, and extending it to recent contests requires substantial
new data collection. Combining these endorser types now would produce
changes over time that reflect which sources cover a contest rather than
changes in endorsement behavior.

The dataset was built primarily to support dissertation research that
relies most directly on endorsements by major officeholders. The first
version of the dataset is therefore limited in the types of endorsers it
covers. Future versions will extend coverage to other types of
endorsers.

The scope is applied with these rules:

- An endorser is classified by the office held on the date of the
  endorsement. An endorser who changes office during a contest (for
  example, from the House to the Senate) is classified separately for
  each endorsement.
- Non-voting delegates to the U.S. House are included.
- Former officeholders, officeholders-elect who have not yet taken
  office, and party officials (for example, national or state party
  chairs) are excluded.
- Endorsements by other types of endorsers that appear in the sources
  remain in the raw and reviewed source files, so later versions can
  build on them.

## Repository Structure

    .
    ├── README.Rmd
    ├── README.md
    ├── data
    │   ├── lookups
    │   │   ├── candidate_names.csv
    │   │   ├── candidates.csv
    │   │   ├── endorser_names.csv
    │   │   ├── nicknames.csv
    │   │   ├── source_corrections.csv
    │   │   └── state_codes.csv
    │   ├── processed
    │   │   └── intermediate
    │   ├── raw
    │   │   ├── Ballotpedia
    │   │   ├── Codebook for endorsement data.doc
    │   │   ├── Democracy in Action
    │   │   ├── Endorsement data.xls
    │   │   └── Prez primary endorsements 1972-2012.xlsx
    │   └── scratch
    │       └── pass1_options.csv
    ├── docs
    │   ├── data_sources.md
    │   ├── final_schema.md
    │   ├── hidden
    │   │   └── review_log.csv
    │   └── review_protocol.md
    ├── output
    └── scripts
        ├── cleaning
        │   ├── clean_source1_party_decides.R
        │   ├── clean_source2_fivethirtyeight.R
        │   ├── clean_source3_dia.R
        │   └── clean_source4_ballotpedia.R
        ├── extraction
        │   ├── extract_bp_2020_crossparty.R
        │   ├── extract_bp_2024_endorsements.R
        │   ├── extract_bp_master_endorsements.R
        │   ├── extract_dia_2004_labor.R
        │   ├── extract_dia_2008_labor.R
        │   ├── extract_dia_2008_newspapers.R
        │   ├── extract_dia_2008_officials.R
        │   ├── extract_dia_2008_organizations.R
        │   ├── extract_dia_2012_newspapers.R
        │   ├── extract_dia_2012_officials.R
        │   ├── extract_dia_2012_organizations.R
        │   ├── extract_dia_2016_officials.R
        │   ├── extract_dia_2016_organizations.R
        │   └── extract_dia_2020_officials.R
        ├── functions
        │   ├── endorser_key.R
        │   ├── parse_dates.R
        │   └── standardize_state.R
        ├── lookups
        │   ├── make_candidate_names.R
        │   ├── make_candidates.R
        │   ├── make_endorser_names.R
        │   └── make_state_codes.R
        ├── review
        │   ├── make_review_copies.R
        │   └── read_reviewed.R
        └── scratch
            └── scratch.R

- `data/raw/` — source files as acquired, with extracted (`extracted/`),
  manually reviewed (`review/`) and exported (`reviewed/`, with change
  logs) copies for the HTML sources
- `data/lookups/` — standard names and reference tables (candidates,
  states)
- `data/processed/intermediate/` — one cleaned file per source
- `docs/` — data source documentation (`data_sources.md`), the final
  dataset schema (`final_schema.md`) and the manual review protocol
  (`review_protocol.md`)
- `scripts/extraction/` — one script per HTML page, extracting
  endorsements to CSV
- `scripts/review/` — creates the Excel review copies and exports the
  reviews
- `scripts/lookups/` — builds and checks the lookup tables
- `scripts/cleaning/` — one cleaning script per source
- `scripts/functions/` — shared functions used by several scripts
  (e.g. `standardize_state()`)

## Data Sources

This project compiles data from the following sources (see
`docs/data_sources.md` for full documentation of structure, known
issues, and cleaning steps for each):

1.  **The Party Decides** — Cohen, Karol, Noel, and Zaller (2008);
    1980–2004 contests
    - covers many endorser types; Version 1 uses its officeholder rows
      only.
2.  **FiveThirtyEight (538)** — endorsement data shared by Nathaniel
    Rakich; 1972–2012 contests
3.  **Democracy in Action** — Eric M. Appleman’s endorsement pages;
    2004–2020 contests
4.  **Ballotpedia** — presidential endorsement pages; 2012–2024 contests

The FiveThirtyEight raw file was shared through personal correspondence
and is not included in this repository. Its cleaned intermediate file is
likewise excluded; the cleaning script stops with a message if the raw
file is absent. Its rows are included in the final dataset; the raw file
is available on request from FiveThirtyEight.

## Reproducing the Pipeline

Scripts are organized by stage in `scripts/` (extraction, review,
lookups, cleaning). A single script to run the full pipeline in order
will be added once the cleaning and merging stages are written.

## Requirements

- R version \[output of `R.version.string`\]
- Key packages: `readxl`, `lubridate`, `tidyr`, `rvest`, `xml2`,
  `stringr`, `dplyr`, `purrr`, `tibble` (extraction); `readr`,
  `openxlsx` (review copies); `fs` (this README)

## Data Editing Notes

Manual data entry/edits are made in Excel and documented via Git commit
messages. See commit history for full change log of data edits.

## Author

Katherine Parslow, Vanderbilt University Department of Economics.
Contact: <katherine.r.parslow@vanderbilt.edu>
