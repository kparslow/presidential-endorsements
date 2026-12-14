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
has been acquired, extracted and reviewed. For all four sources the
in-scope rows have been selected, source errors corrected, and every
endorser matched to the officeholder roster (`endorser_id`,
`endorser_type`). The final clean of each source and the merge are next.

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
- Officeholders-elect are included between the November general election
  they won and taking office the next January, classified by the office
  won.
- Former officeholders, candidates who have not yet won, and party
  officials (for example, national or state party chairs) are excluded.
- Endorsements by other types of endorsers that appear in the sources
  remain in the raw and reviewed source files, so later versions can
  build on them.

## Repository Structure

    .
    ├── README.Rmd
    ├── README.md
    ├── data
    │   ├── 00_raw
    │   │   ├── ballotpedia
    │   │   ├── dia
    │   │   ├── fivethirtyeight
    │   │   └── party_decides
    │   ├── 01_extracted
    │   │   ├── ballotpedia
    │   │   └── dia
    │   ├── 02_review
    │   │   ├── ballotpedia
    │   │   └── dia
    │   ├── 03_reviewed
    │   │   ├── ballotpedia
    │   │   └── dia
    │   ├── 04_standardized
    │   │   ├── source1_party_decides_standardized.csv
    │   │   ├── source2_fivethirtyeight_standardized.csv
    │   │   ├── source3_dia_standardized.csv
    │   │   └── source4_ballotpedia_standardized.csv
    │   ├── 05_scoped
    │   │   ├── source1_party_decides_excluded.csv
    │   │   ├── source1_party_decides_scoped.csv
    │   │   ├── source2_fivethirtyeight_excluded.csv
    │   │   ├── source2_fivethirtyeight_scoped.csv
    │   │   ├── source3_dia_excluded.csv
    │   │   ├── source3_dia_scoped.csv
    │   │   ├── source4_ballotpedia_excluded.csv
    │   │   └── source4_ballotpedia_scoped.csv
    │   ├── 06_corrected
    │   │   ├── source1_party_decides_corrected.csv
    │   │   ├── source2_fivethirtyeight_corrected.csv
    │   │   ├── source3_dia_corrected.csv
    │   │   └── source4_ballotpedia_corrected.csv
    │   ├── 07_matched
    │   │   ├── source1_party_decides_matched.csv
    │   │   ├── source2_fivethirtyeight_matched.csv
    │   │   ├── source3_dia_matched.csv
    │   │   └── source4_ballotpedia_matched.csv
    │   ├── lookups
    │   │   ├── crosswalks
    │   │   └── reference
    │   └── scratch
    │       ├── exploration
    │       ├── pass1_options.csv
    │       ├── roster
    │       └── source4_old.csv
    ├── docs
    │   ├── data_sources.md
    │   ├── final_schema.md
    │   ├── hidden
    │   │   └── review_log.csv
    │   └── review_protocol.md
    ├── output
    └── scripts
        ├── 01_extraction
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
        ├── 02_review
        │   ├── make_review_copies.R
        │   └── read_reviewed.R
        ├── 03_standardize
        │   ├── standardize_source1_party_decides.R
        │   ├── standardize_source2_fivethirtyeight.R
        │   ├── standardize_source3_dia.R
        │   └── standardize_source4_ballotpedia.R
        ├── 04_scope
        │   ├── scope_source1_party_decides.R
        │   ├── scope_source2_fivethirtyeight.R
        │   ├── scope_source3_dia.R
        │   └── scope_source4_ballotpedia.R
        ├── 05_correct
        │   ├── correct_source1_party_decides.R
        │   ├── correct_source2_fivethirtyeight.R
        │   ├── correct_source3_dia.R
        │   └── correct_source4_ballotpedia.R
        ├── 06_match
        │   ├── match_source1_party_decides.R
        │   ├── match_source2_fivethirtyeight.R
        │   ├── match_source3_dia.R
        │   └── match_source4_ballotpedia.R
        ├── functions
        │   ├── apply_corrections.R
        │   ├── endorser_key.R
        │   ├── match_to_roster.R
        │   ├── parse_dates.R
        │   ├── paths.R
        │   ├── roster_match.R
        │   ├── standardize_state.R
        │   └── standardized_columns.R
        ├── lookups
        │   ├── make_candidate_names.R
        │   ├── make_candidates.R
        │   ├── make_endorser_names.R
        │   └── make_state_codes.R
        └── scratch
            └── scratch.R

- `data/00_raw/` — source files as acquired, one folder per source
  (`party_decides/`, `fivethirtyeight/`, `dia/`, `ballotpedia/`); never
  edited
- `data/01_extracted/` — endorsements extracted from the HTML sources to
  CSV
- `data/02_review/` — Excel review copies, the only files edited by hand
- `data/03_reviewed/` — reviewed files exported to CSV, each with a
  change log
- `data/04_standardized/` — one standardized file per source, in the
  final-schema columns
- `data/05_scoped/` — in-scope rows per source (`*_scoped.csv`) and the
  rows left out (`*_excluded.csv`)
- `data/06_corrected/` — scoped rows with source corrections applied
- `data/07_matched/` — corrected rows with `endorser_id` and
  `endorser_type` from the officeholder roster
- `data/lookups/reference/` — reference tables released with the data
  (candidates, officeholders, states, unattributed endorsers)
- `data/lookups/crosswalks/` — tables that translate source values into
  standard ones (candidate names, nicknames, source corrections) and the
  Excel review files for scope and matching decisions
- `docs/` — data source documentation (`data_sources.md`), the final
  dataset schema (`final_schema.md`) and the manual review protocol
  (`review_protocol.md`)
- `scripts/01_extraction/` — one script per HTML page, extracting
  endorsements to CSV
- `scripts/02_review/` — creates the Excel review copies and exports the
  reviews
- `scripts/03_standardize/` — one standardizing script per source
- `scripts/04_scope/` — one script per source keeping the in-scope rows
- `scripts/05_correct/` — one script per source applying its corrections
  file
- `scripts/06_match/` — one script per source matching endorsers to the
  officeholder roster
- `scripts/lookups/` — builds and checks the lookup tables
- `scripts/functions/` — shared functions (e.g. `standardize_state()`,
  `apply_corrections()`, `match_to_roster()`) and the folder paths used
  by every script (`paths.R`)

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
and is not included in this repository. Its intermediate files
(standardized, scoped, corrected and matched) are likewise excluded; the
cleaning script stops with a message if the raw file is absent. Its rows
are included in the final dataset; the raw file is available on request
from FiveThirtyEight.

## Reproducing the Pipeline

Scripts are organized by stage in `scripts/` (extraction, review,
lookups, standardizing, scope, corrections, matching), and are run from
the repository root in that order. A single script to run the full
pipeline in order will be added once the cleaning and merging stages are
written.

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
