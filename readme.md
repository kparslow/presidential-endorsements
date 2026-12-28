presidential-endorsements
================

# Presidential Endorsements Data

The project compiles and cleans data from presidential primary contests
to create a history of endorsements by political insiders. Version 1
covers endorsements by governors, U.S. senators, U.S. representatives,
non-voting delegates and officeholders-elect (see Scope of Version 1).
The purpose of the dataset is to document and analyze patterns in the
endorsement behavior of political insiders for the purpose of
understanding who they endorse and when they endorse.

## Project Status

*In development, after version 1.1.1*: codes the party of three
unattributed endorsers, removes one misidentified endorser and two
endorsements recorded in error, adds or corrects dates for 2008, 2012,
2016 and 2024 endorsements, adds endorsements missing from 2016, 2020
and 2024, adds a fifth source of hand-collected endorsements, and adds
NOMINATE ideology scores for members of Congress and CFscores for
governors and members of Congress, with both scores for the candidates.
The final dataset is `data/10_final/endorsements.csv`: 4,382 rows (4,381
endorsements and 1 withdrawal) by governors, U.S. senators, U.S.
representatives and non-voting delegates in 21 Democratic and Republican
nomination contests, 1972–2024, with 1,953 endorsers listed in
`data/lookups/reference/endorser_ids.csv`. Its variables and coverage
are described in `docs/codebook.md`; how it was built from the five
sources is documented in `docs/data_sources.md` and
`docs/final_schema.md`.

## Overview

Endorsements act as a strategic tool for political insiders and elites
to transmit information about candidates and influence voter beliefs and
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
- Non-voting delegates to the U.S. House and governors of U.S.
  territories are included.
- Officeholders-elect are included between the November general election
  they won and taking office the next January, classified by the office
  won. Winners of special elections are not included before they take
  office.
- Former officeholders, candidates who have not yet won, and party
  officials (for example, national or state party chairs) are excluded.
- Endorsements by other types of endorsers that appear in the sources
  remain in the raw and reviewed source files, so later versions can
  build on them.

## Repository Structure

    .
    ├── data
    │   ├── 00_raw
    │   ├── 01_extracted
    │   ├── 02_review
    │   ├── 03_reviewed
    │   ├── 04_standardized
    │   ├── 05_scoped
    │   ├── 06_corrected
    │   ├── 07_matched
    │   ├── 08_source_final
    │   ├── 09_merged
    │   ├── 10_final
    │   └── lookups
    ├── docs
    └── scripts
        ├── 01_extraction
        ├── 02_review
        ├── 03_standardize
        ├── 04_scope
        ├── 05_correct
        ├── 06_match
        ├── 07_final_clean
        ├── 08_merge
        ├── 09_final_clean
        ├── functions
        └── lookups

- `data/00_raw/` — source files as acquired, one folder per source
  (`party_decides/`, `fivethirtyeight/`, `dia/`, `ballotpedia/`) and
  Voteview’s member scores (`voteview/`); never edited. The DIME file
  (`dime/`) is not in the repository; see `docs/data_sources.md`
- `data/01_extracted/` — endorsements extracted from the HTML sources to
  CSV
- `data/02_review/` — Excel review copies, edited by hand
- `data/03_reviewed/` — reviewed files exported to CSV, each with a
  change log, and the hand-collected endorsements (`hand_collected/`),
  entered directly
- `data/04_standardized/` — one standardized file per source, in the
  final-schema columns
- `data/05_scoped/` — in-scope rows per source (`*_scoped.csv`) and the
  rows left out (`*_excluded.csv`)
- `data/06_corrected/` — scoped rows with source corrections applied
- `data/07_matched/` — corrected rows with `endorser_id` and
  `endorser_type` from the officeholder roster
- `data/08_source_final/` — one final file per source: in-scope rows
  with standardized names and fields filled or recoded from the
  reference tables
- `data/09_merged/` — the five sources merged, one row per endorsement
- `data/10_final/` — the final dataset (`endorsements.csv`)
- `data/lookups/reference/` — reference tables released with the data
  (candidates, candidate scores, contests, congressional leaders, DIME
  CFscores, endorser IDs, officeholders, states, unattributed endorsers)
- `data/lookups/crosswalks/` — tables that translate source values into
  standard ones (candidate names, nicknames, standardized endorser
  names, DIME IDs, candidate IDs, source corrections) and the Excel
  review files for scope and matching decisions
- `docs/` — the codebook for the final dataset (`codebook.md`), data
  source documentation (`data_sources.md`), the final dataset schema
  (`final_schema.md`) and the manual review protocol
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
- `scripts/07_final_clean/` — one final-clean script per source
- `scripts/08_merge/` — merges the five sources’ final files
- `scripts/09_final_clean/` — final clean of the merged file (weights,
  post-primary flag, endorsement IDs, endorser ID table)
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
5.  **Hand-collected endorsements** — endorsements missing from the
    other sources, entered from news reports and press releases; 2008R,
    2016D, 2016R, 2020D and 2024D (55 rows)

The FiveThirtyEight raw file was shared through personal correspondence
and is not included in this repository. Its intermediate files
(standardized, scoped, corrected and matched) are likewise excluded; the
cleaning script stops with a message if the raw file is absent. Its rows
are included in the final dataset; the raw file is available on request
from FiveThirtyEight.

## Reproducing the Pipeline

Scripts are organized by stage in `scripts/` (extraction, review,
lookups, standardizing, scope, corrections, matching, final clean,
merge, merged final clean), and are run from the repository root in that
order.

## Requirements

- R version 4.5.2 (2025-10-31)
- Key packages: `dplyr`, `readr`, `stringr`, `purrr`, `tibble`, `tidyr`,
  `lubridate`, `stringi` (all stages); `rvest`, `xml2`, `readxl`
  (extraction); `openxlsx` (review copies); `fs` (this README)

## Data Editing Notes

Manual data entry/edits are made in Excel and documented via Git commit
messages. See commit history for full change log of data edits.

## Citation

If you use this dataset, please cite the version you used. Each version
is a tagged release on GitHub (`v1.0`, `v1.1`, …); releases from
`v1.1.1` on are archived on Zenodo with a DOI.

> Parslow, Katherine. 2026. *Presidential Primary Endorsements by
> Officeholders, 1972–2024*. Version 1.1.1 \[dataset\]. Zenodo.
> <https://doi.org/10.5281/zenodo.25582263>.

``` bibtex
@misc{parslow2026endorsements,
  author       = {Parslow, Katherine},
  title        = {Presidential Primary Endorsements by Officeholders, 1972--2024},
  year         = {2026},
  version      = {1.1.1},
  publisher    = {Zenodo},
  doi          = {10.5281/zenodo.25582263},
  note         = {Dataset},
  howpublished = {\url{https://github.com/kparslow/presidential-endorsements}}
}
```

Please also cite the sources whose rows you rely on (`source_dataset`):

- Cohen, Marty, David Karol, Hans Noel, and John Zaller. 2008. *The
  Party Decides: Presidential Nominations Before and After Reform*.
  Chicago: University of Chicago Press.
- FiveThirtyEight presidential primary endorsement data, 1972–2012,
  shared by Nathaniel Rakich.
- Appleman, Eric M. *Democracy in Action* presidential campaign pages.
- Ballotpedia, presidential endorsement pages.

If you use the ideology scores `endorser_nominate`,
`endorser_nokken_poole` or `endorsee_nominate`, also cite:

- Lewis, Jeffrey B., Keith Poole, Howard Rosenthal, Adam Boche, Aaron
  Rudkin, and Luke Sonnet. 2026. *Voteview: Congressional Roll-Call
  Votes Database*. <https://voteview.com/>.

If you use `endorser_cfscore` or `endorsee_cfscore`, also cite:

- Bonica, Adam. 2024. *Database on Ideology, Money in Politics, and
  Elections: Public version 4.0*. Stanford, CA: Stanford University
  Libraries. <https://data.stanford.edu/dime>.

Full citations for each source are in `docs/data_sources.md`.

## License

The dataset and documentation are licensed under the Creative Commons
Attribution 4.0 International License (CC BY 4.0; see
`LICENSE-DATA.md`). The code in `scripts/` is licensed under the MIT
License (see `LICENSE`). The raw source files remain subject to their
providers’ terms (see `LICENSE-DATA.md`).

## Author

Katherine Parslow, Vanderbilt University Department of Economics.
Contact: <katherine.r.parslow@vanderbilt.edu>
