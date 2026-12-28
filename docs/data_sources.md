# Data Sources

This document tracks each raw data source feeding into the final compiled 
dataset: what it looks like, known issues, and the cleaning/transformation steps
required before it can be merged. This file is updated as sources are collected, 
inspected, and cleaned.

**Endorser scope.** Version 1 of the final dataset covers endorsements by
sitting governors, U.S. senators and U.S. representatives (including non-voting
delegates and governors of U.S. territories), classified by the office held on the date of the endorsement; officeholders-elect
are included between the November general election they won and taking office
(see `docs/final_schema.md`, Endorser scope). Several sources also record other
endorsers. Those rows are kept in the raw and reviewed files and removed during
cleaning. Each source below notes what its scope means for version 1.

---

## Source 1: The Party Decides — Endorsement Data

**Acquisition Status:** File acquired (direct download)
**Processing Status:** Final clean complete (2026-12-23;
`scripts/07_final_clean/final_clean_source1_party_decides.R` →
`data/08_source_final/source1_party_decides_final.csv`): standardized, scoped,
corrected, matched to the officeholder roster (`endorser_id` and `endorser_type`
assigned at Match) and switches coded; merged. No row with a
text date is undated in the final dataset (see `final_schema.md`).

**Format:** .xls (Excel 97-2003 format)
**File name(s):** 
- `data/00_raw/party_decides/endorsement_data.xls` (5.4MB; acquired as `Endorsement data.xls`)
- `data/00_raw/party_decides/codebook_endorsement_data.doc` (165KB; acquired as `Codebook for endorsement data.doc`)
**Author(s):** Marty Cohen, David Karol, Hans Noel, and John Zaller
**Provider/origin:** Direct download from Marty Cohen's personal website (http://www.martycohen.net/)
**Date acquired:** 12/09/25
**Date range covered:** 1979-01-06 to 2004-01-19 (endorsement report dates); covers
10 nomination contests from 1980 to 2004.
**Unit of observation:** Endorsement event-level

### Structure

**Sheet 1: 1980-2004 (main data)**
- 39 documented variables (A-AM), matching codebook exactly
- 7,325 real data rows (endorsements)
- Contests covered: 1980D, 1980R, 1984D, 1988D, 1988R, 1992D, 1996R, 2000D, 
 2000R, 2004D
- Row counts by contest range from 226 (1980D) to 1,974 (2004D)
- 5,928 distinct endorsers; 7,325 distinct endorsement events (primary key)
 
 **Sheet 2: Extra Variables (undocumented — not in codebook)**
- 16 additional variables: National, Intense policy demander, In-group (1) 
  & (2), Out-group (1) & (2), David's ideology, Wes/Mark's ideology, 
  Nominate, Discrete, Mainstream, Weighted mainstream, Distance from median 
  good/bad, Weighted good distance from median
- 7,325 distinct rows
- Joins to main sheet 1:1 via `Endorsement number`

### Known Issues

1. **Undocumented sheet:** "Extra Variables" is not described anywhere in the
codebook. Variable meanings are inferable from names but not authoritative.
2. **Referenced but missing data:** The codebook file's internal metadata title 
is "Two data sets: 1980-2004 and 1972-1976," but only the 1980-2004 data is present 
in this download. The 1972-1976 data is recovered from a second data set provided by FiveThirtyEight.
3. **Inconsistent missing-value coding:** Several nominally-numeric columns (e.g, `Home state endorsement`,
`Geography`, `Endorser's ideology`, `Weighted ideological distance`, `Weighted breadth`)
mix real numeric values with literal space-character strings (`' '`, `'  '`) as
missing-value placeholders, causing these columns to be read as text rather than numeric.
`Count` similarly mixes numbers with the literal string `"unknown"`.
4. **DATE column mixes real dates and text:** 18 rows hold text instead of a date: 
"NO DATE" (7 rows, 1996R, all from the supplemental search) and bounds without a 
year such as "pre-October 22nd" or "post-October 6th" (11 rows, 2000R; one, 
"pre-January 21st, 2000", gives a year). `Cal quart` and `Pol quart` are blank for all 18.
5. **Substantial missingness in ideological variables:**  `Breadth`, `Breadth dummy`,
`Endorser's ideology`, and related weighted columns are missing for ~61–62% of 
rows (4,486–4,512 of 7,325). Per the codebook, this reflects real limitations in 
ideology coding (see Appendix C), not a data error. It substantially limits the 
usable sample for any ideology-based analysis.
6. **Gap in Endorser number sequence**: `Endorser number` spans 1–5,929 (5,929 
possible IDs, matching the codebook's stated range), but only 5,928 distinct values 
actually appear in the data — **endorser number 5105 never occurs**. Likely an ID 
left over from the original researchers' own data cleaning (e.g., a removed duplicate), 
but worth confirming rather than assuming if endorser-level analysis is planned.
7. **State codes need recoding:** many values have trailing spaces; `AMSAM`, `GUAM` 
and `NMI` are not postal codes (→ AS, GU, MP); two labor-union rows list several 
states ("IN, KY"; "NJ, PA, DE, MD") and get `endorser_state = NA`, with the original kept in `src_state_raw`.

### Cleaning / Transformation Steps Needed

- [x] Read the `.xls` directly with `readxl` (all columns as text); the raw
      file stays as acquired, so no conversion is needed
- [x] Drop the trailing blank row (7,325 rows kept)
- [x] Convert space-only cells and `"unknown"` (`Count`) to `NA`
- [x] Parse `DATE` from Excel day counts to ISO dates
- [x] Treat the 18 text dates (`date = NA` at standardizing, text kept in
      `date_raw`; dated later, see `final_schema.md`)
- [x] Standardize `Endorsee` via `data/lookups/crosswalks/candidate_names.csv`
- [x] Recode states to postal codes (see Known Issue 7)
- [x] Map columns to the final schema; `source_dataset = "Cohen et al. 2008"`
- [x] "Extra variables" sheet not joined: undocumented and not in the schema;
      can be joined on `Endorsement number` if an analysis needs it
- [x] Ideology-related columns (~61-62% missing) carried over as given
- [x] Keep only in-scope rows for version 1 (`scripts/04_scope/`): 1,377 rows
      kept, including four set by `scope_overrides.csv` whose description
      gives another office (Hodges and Barnes, "Former governor" after their
      November 2002 defeats; Reynolds and Walsh, state legislature)
- [x] Apply source corrections (`corrections_source1_party_decides.csv`, 18 rows): 1,373 rows
- [x] Match endorsers to the officeholder roster (`scripts/06_match/`): 1,375
      rows with `endorser_id` and `endorser_type` (see Endorser Matching)
- [x] Final clean (`scripts/07_final_clean/`): 1,375 rows in
      `data/08_source_final/` (see Final Clean)
      
### Join Key(s)

- `Endorsement number` — joins main sheet to "Extra variables" sheet, 
  1:1 relationship (both trimmed to 7,325 rows)
- `Endorser number` — links endorsers who appear across multiple contests 
  (5,928 distinct endorsers across 7,325 endorsements, so this is not 
  unique per row)
  
### Notes

- Primary/foundational data source for this project.
- This dataset supported the research underlying Cohen, Karol, Noel, and Zaller's 
  2008 book *The Party Decides: Presidential Nominations Before and After Reform* 
  (University of Chicago Press). The book's appendix to Chapter 6, "A Closer Look 
  at the Endorsement Data," provides a more reference for understanding data construction
  and coding decisions.
- Source 1 covers many endorser types (officeholders at every level, party
  officials, interest groups, newspapers, individuals). Version 1 uses its
  governor, senator and representative rows only. Former officeholders, which
  Source 1 records with their own Appendix B weights, are out of scope.
- Codebook (`codebook_endorsement_data.doc`) should be reviewed alongside the
  raw data file before/during inspection.
- Citation for this data source:
  > Cohen, Marty, David Karol, Hans Noel, and John Zaller. 2008. *The Party 
  > Decides: Presidential Nominations Before and After Reform.* Chicago: 
  > University of Chicago Press.

--- 

## Source 2: FiveThirtyEight Presidential Primary Endorsements Data

**Acquisition Status:** File acquired (shared directly by source)
**Processing Status:** Final clean complete (2026-12-23;
`scripts/07_final_clean/final_clean_source2_fivethirtyeight.R` →
`data/08_source_final/source2_fivethirtyeight_final.csv`, not in the public repo,
like the raw file): standardized, scoped, corrected, matched to the officeholder
roster (`endorser_id` and `endorser_type` assigned at Match), withdrawals
classified and switches coded; merged, with weights (Appendix B) and the other
derived fields assigned at the merged final clean.

**Format:** .xlsx
**File name(s):** `data/00_raw/fivethirtyeight/prez_primary_endorsements_1972-2012.xlsx` (received as `Prez primary endorsements 1972-2012.xlsx`)
(2 sheets: "Pivot table", "Raw data")
**Provider/origin:** Shared via email by Nathaniel Rakich (FiveThirtyEight) in 
response to inquiry about the data underlying FiveThirtyEight's endorsement trackers
**Date acquired:** November 27, 2024
**Date range covered:** 1971-02-07 to 2012-08-26 (endorsement dates); covers 16 nomination
contests from 1972 to 2012
**Unit of observation:** Endorsement event-level

### Structure

**Sheet 1: "Raw data"**
- 10 columns: `contest`, `endorsee`, `endorser`, `description`, `date`, `state`,
`count`, `points`, `source`, `url`
- 3,422 rows, no blank padding rows, no exact duplicates
- Contests: 1972D, 1976D, 1976R, 1980D, 1980R, 1984D, 1988D, 1988R, 1992D, 1996R,
2000D, 2000R, 2004D, 2008D, 2008R, 2012R
- `url` column is entirely empty— appears to be a vestigial column
- `source` column is missing for 48 rows (all within 2008D/2008R contests)

**Sheet 2: "Pivot table"**
- A pre-built Excel pivot table (75 rows × 8 columns) summarizing points by 
  candidate for a single contest (2012R in the visible view). Not a 
  distinct data source. This is a derived summary view Excel retains 
  alongside the raw data, not something to import for cleaning.

### Known Issues

1. **Substantial contest overlap with Source 1, much of it same-provenance**: 2,097
  of 3,422 rows (61%) fall within Source 1's contest range (1980-2004). Of those
  overlapping rows, 1,408 (67%) explicitly cite "Marty Cohen (The Party Decides)"
  as their source. Critically, **Source 2 only includes endorsements from Governors, U.S. Senators, and U.S. Representatives**,
  which is a narrower scope than Source 1. This means that for the 1980-2004 overlap period,
  Source 2 is primarily a subset of Source 1, rather than independent or additive data. Under
  the merge decision (see Notes), overlapping rows are merged with Source 1 by the Source
  Precedence rule in `docs/final_schema.md`: rows that match Source 1 collapse into one row,
  and Source 2 rows with no Source 1 match are kept.
2. **Contests unique to Source 2:** 1972D, 1976D, 1976R, 2008D, 2008R, and 2012R
  do not appear in Source 1. Notable, **1972D, 1976D, and 1976R may fill the gap** left
  by the "missing" 1972-1976 dataset referenced in Source 1's codebook.
3. **Inconsistent state code casing:** `state` mixes uppercase (`CA`, `NY`) and lowercase
  (`ca`, `ny`) postal abbreviations for the same states, plus one full-text outlier,
  `"Northern Marina Islands"` (also likely misspelled), alongside the standard abbreviation
  `CNMI` used elsewhere. Needs standardization to a single consistent format.
4. **Negative `count` values:** 410 rows (12%) have `count = -1`, with `points`
   of -1, -5 or -10 by office. Coded `record_type = "withdrawal"`; at final
   clean, the 398 that record a switch are dropped, one lapse is dropped and
   one is kept (see final_schema.md, Withdrawals and switches). Source 1 has
   no withdrawals.
5. **`url` column is entirely empty** and likely safe to drop.
6. **48 rows missing `source`** (all in 2008D/2008R)— need to find alternative means of
  verifying provenance of specific endorsements.
7. **`points` is a weight by office:** representative 1, senator 5, governor 10 
  (negative for retractions). It repeats `description` and is not comparable with 
  Source 1's `Weight`; dropped in cleaning. Rows are weighted with Appendix B instead (see Notes).
8. **`description` has only three values:** U.S. Representative (2,476 rows),
   U.S. Senator (597), Governor (349). Source 2 records no former officeholders
   or leadership roles, so only the basic Appendix B category weights can be
   applied to its rows.
9. **Nine January 1 dates** (1976D, 1976R, 1980R, 1992D, 2008D), including
   four Illinois representatives endorsing Ford on 1976-01-01. They may stand
   in for a list date, but no rule separates them from real dates; kept as
   given. The share of 1st-of-month dates overall (2.6%) shows no general use
   of the 1st as a stand-in.
10. **One group row:** 1996R, endorser "Unknown", 3 U.S. representatives (NC)
    endorsing Dole, `count = 3`, `points = 3`. The same row is in Source 1;
    kept as given.
11. **Retractions in sequence** (summary in the cleaning script, matching on
    endorser name and state): of 410 retractions, 370 follow an endorsement
    of the same candidate and precede an endorsement of another (switches);
    34 have no later endorsement in Source 2; 6 retract a candidate the
    endorser had not endorsed earlier in Source 2.
12. **Swapped retractions (likely source errors):** in rows 1200, 1377, 1381,
    1448 and 1665, the retraction carries the *new* candidate's name and the
    *old* endorsement's date. Swapping them gives an ordinary switch that
    matches Source 1's endorsement dates (e.g. Hull: McCain 1999-02-23, then
    Bush 1999-09-28). The same pattern, with the year 2000 for 1999, explains
    Bilbray's rows 1871-1872 (2000R, dated 2000-10-20; Elizabeth Dole
    withdrew 1999-10-20). Row 1826 (Bartlett) retracts Quayle where the
    sequence implies Forbes. Rows kept as written; corrections in
    `data/lookups/crosswalks/corrections_source2_fivethirtyeight.csv` once verified against a news report.
13. **Two endorsers named Mike Rogers** (AL and MI, both U.S. representatives,
    2008R and 2012R): name alone does not identify an endorser. Michigan
    Rogers' rows 3285-3286 (2012R) endorse and retract Romney on the same day;
    unresolved.
14. **Office changes:** Roger Wicker (2008R) appears as both representative
    and senator (appointed to the Senate December 2007), with repeated
    Thompson rows. Source 2 may re-record an endorsement when the endorser's
    office changes; to be checked with `points`.Under the office-at-time-of-endorsement 
    rule this is an error to check.
15. **How Source 2's negative-count rows were made.** By the evidence on each row:
    135 say "superseded", 46 cite Marty Cohen (Source 1, which records no
    withdrawals), 228 cite another source and 1 is blank. The first two groups
    (181 rows, 44%) are FiveThirtyEight's records of a switch, not reported
    withdrawals; they are dropped at final clean, with the switch coded on
    the new endorsement (see final_schema.md, Withdrawals and switches).

### Cleaning / Transformation Steps Needed

- [X] Import only the "Raw data" sheet; discard/ignore "Pivot table"
- [X] Standardize `state` via `data/lookups/reference/state_codes.csv` (upper-case
      first; "Northern Marina Islands" and `CNMI` → `MP` are listed there)
- [X] Code rows with negative `points` or `count` as `record_type = "withdrawal"` (classified at final clean)
- [X] Drop `points` after coding retractions (not carried into the final dataset)
- [x] Assign `weight` and `weight_category` from the Party Decides weighting system
    (codebook Appendix B; done at the merged final clean)
- [X] Drop empty `url` column
- [X] Rename columns to match final schema naming convention
- [x] Keep only in-scope rows for version 1 (`scripts/04_scope/`): 3,422 rows kept (all rows)
- [x] Apply source corrections (`corrections_source2_fivethirtyeight.csv`, 69 rows): 3,403 rows
- [x] Match endorsers to the officeholder roster (`scripts/06_match/`): 3,405
      rows with `endorser_id` and `endorser_type` (see Endorser Matching)
- [x] Final clean (`scripts/07_final_clean/`): 3,003 rows (3,002
      endorsements, 1 withdrawal) in `data/08_source_final/` (gitignored);
      398 switch-record withdrawals, 1 lapse and 3 repeated endorsements
      dropped; 403 switches coded (see Final Clean)
- [x] **Merge with Source 1 for 1980-2004** using the Source Precedence rule in
    `docs/final_schema.md`: match on a composite key (see Join Keys); for matched pairs keep
    the more detailed row and list the other source in `also_in_sources`; keep Source 2 rows
    with no Source 1 match, after checking them by hand for name-matching misses

### Join Key(s)

- No pre-built numeric ID (unlike Source 1's `Endorsement number`/`Endorser number`).
Matching to Source 1 will likely require a composite key — candidate/contest/endorser name/date —
with attention to name-formatting differences between sources. Since the Match stage, every
row carries `endorser_id`, so the merge compares `endorser_id` + `endorsee` + `contest_id`
(Source Precedence in `docs/final_schema.md`) rather than names.

### Notes

- This source directly overlaps in provenance with Source 1 for a majority 
  of shared-period rows, since FiveThirtyEight's own dataset cites Marty 
  Cohen's "The Party Decides" data as a source. However, since Source 2 is 
  scoped only to Governor/Senator/Representative endorsers, it is best 
  understood as **a subset of Source 1 for 1980-2004**, not an independent 
  or additive source for that period. Its unique contribution is the
  1972-1976 and 2008-2012 contests Source 1 lacks.
- **Merge decision (2026-10-16):** Source 2's 1980-2004 rows are merged with
  Source 1 under the Source Precedence rule in `docs/final_schema.md`, the same
  rule used for every overlap, rather than excluded or used only as a check.
  Because Source 2 is mostly a subset, most of its overlapping rows are expected
  to match Source 1 and collapse into Source 1's row, with Source 2 recorded in
  `also_in_sources`. Any Source 2 row with no Source 1 match is kept, so the
  merge also reveals where the two datasets disagree.
- No codebook was provided with this file; column meanings were inferred 
  from header names and data inspection. `points` appears to be a weighted 
  measure similar in spirit to Source 1's `Weight`/`Adjusted weight`.
- **Weight decision (2026-10-16):** `points` are dropped. The final dataset has
  a single `weight` field using the Party Decides weighting system (Cohen et al.
  codebook, Appendix B) for every source. Source 2 rows receive the Appendix B
  weight for their `description`, and `weight_category` records the category
  used. `points` are still used during cleaning to identify negative-count rows.
- The raw data file (`prez_primary_endorsements_1972-2012.xlsx`) is intentionally 
  excluded from this public repository, since it was shared directly by Nathaniel 
  Rakich via personal correspondence and its terms for redistribution were not specified.
  Per the decision in `docs/final_schema.md`, Source 2 rows are still included in the
  final dataset; the README states that the raw file is available on request from
  FiveThirtyEight, so replicators know the Source 2 cleaning step cannot be re-run from
  the public repo alone.
- Source 2's scope (governors, U.S. senators, U.S. representatives) matches
  the version 1 endorser scope, so all of its rows are in scope. Rows are still
  checked against the office-at-time-of-endorsement rule (see Known Issue 14).
  
---
 
## Source 3: Democracy in Action — Endorsement Pages
 
**Acquisition Status:** File acquired (HTML pages saved directly from the website)
**Processing Status:** Final clean complete (2026-12-23;
`scripts/07_final_clean/final_clean_source3_dia.R` →
`data/08_source_final/source3_dia_final.csv`): standardized, scoped, corrected,
matched to the officeholder roster (`endorser_id` and `endorser_type` assigned at
Match), 21 undated rows dated and switches coded; merged, with weights (Appendix B)
and the other derived fields assigned at the merged final clean.
 
**Format:** .html (one saved web page per election cycle and endorser type)
**File name(s):** `data/00_raw/dia/dia_<year>_<type>.html` (11 files;
see table below). Extracted output: `data/01_extracted/dia/*_extracted.csv`.
Text-safe review copies: `data/02_review/dia/*_review.xlsx`. Reviewed exports
and change logs: `data/03_reviewed/dia/`.
**Author(s):** Eric M. Appleman
**Provider/origin:** Democracy in Action (p2004.org, p2008.org, p2012.org, p2016.org,
democracyinaction.us), a site documenting U.S. presidential campaigns
**Date acquired:** September–October 2026 (first committed 2026-09-10 to 2026-10-14;
see per-file table)
**Date range covered:** the 2004–2020 nomination cycles: 2004D, 2008D, 2008R,
2012D (organizations page only; Obama was unopposed), 2012R, 2016D, 2016R and
2020D (see per-file table for each page's cut-off date)
**Unit of observation:** Endorsement event-level after extraction (one row per
endorser–candidate pair). The raw pages are curated lists, not datasets.

**Version 1 scope.** Only the four officials files (2008, 2012, 2016, 2020)
contain in-scope endorsers. The 2016 and 2020 officials pages also list
statewide officials other than governors (e.g. lieutenant governors,
attorneys general), which are out of scope. The labor, newspaper and
organization files (7 files) are out of scope for version 1; they stay
reviewed in the repository for later versions.
 
### Files
 
| Raw file | Page title | Page dated | Extraction script | Extracted rows | First committed | Review status |
| --- | --- | --- | --- | --- | --- | --- |
| `dia_2004_labor.html` | Labor Endorsements in the Race for the 2004 Dem. Nomination | through Feb. 19, 2004 (AFL-CIO endorsement of Kerry) | `extract_dia_2004_labor.R` | 78 | 2026-10-14 | complete |
| `dia_2008_labor.html` | Labor Endorsements in the 2008 Primary Campaigns | not stated (latest entry May 21, 2008) | `extract_dia_2008_labor.R` | 73 | 2026-10-12 | complete |
| `dia_2008_newspapers.html` | Endorsements by Newspapers and Magazines in the 2008 Primary Campaign | updated May 5, 2008 | `extract_dia_2008_newspapers.R` | 350 | 2026-09-17 | complete |
| `dia_2008_officials.html` | Endorsements by Congressmen Senators and Governors--Feb. 5 Edition | last revised Feb. 27, 2008 | `extract_dia_2008_officials.R` | 386 | 2026-09-10 | complete |
| `dia_2008_organizations.html` | Endorsements by National Organizations | not stated | `extract_dia_2008_organizations.R` | 15 | 2026-09-17 | complete |
| `dia_2012_newspapers.html` | Endorsements by Newspapers and Magazines the 2012 Presidential Primary Campaign | updated March 31, 2012 | `extract_dia_2012_newspapers.R` | 58 | 2026-09-17 | complete |
| `dia_2012_officials.html` | National Endorsements 2012 Republican Presidential Candidates | not stated | `extract_dia_2012_officials.R` | 157 | 2026-09-10 | complete |
| `dia_2012_organizations.html` | Endorsements by National Organizations in the 2012 Presidential Campaign | updated April 7, 2013 | `extract_dia_2012_organizations.R` | 42 | 2026-09-17 | complete |
| `dia_2016_officials.html` | Endorsements by Federal and Statewide Elected Officials in the 2016 Republican Presidential Primary | updated January 13, 2016 | `extract_dia_2016_officials.R` | 143 | 2026-10-14 | complete |
| `dia_2016_organizations.html` | Endorsements by National Organizations in the 2016 Presidential Campaign | updated September 26, 2016 | `extract_dia_2016_organizations.R` | 77 | 2026-10-14 | complete |
| `dia_2020_officials.html` | Endorsements by Federal and Statewide Elected Officials in the 2020 Democratic Presidential Primary | updated January 31, 2020 | `extract_dia_2020_officials.R` | 156 | 2026-10-14 | complete |
 
Extracted row counts include rows flagged for review (`parsed_ok = FALSE`, e.g.
`[PAGE NOTE]` and `[UNMATCHED]` rows), so they are not final endorsement counts.
 
### Structure
 
- **No common structure across pages.** Each page has its own HTML layout, so each
  file has its own extraction script in `scripts/01_extraction/`. The layouts fall
  into four types:
  - **Line lists** (organizations, newspapers): one endorsement per `<br>`-separated
    line under a candidate heading.
  - **Column-aligned tables** (2016 and 2020 officials): names, dates and links are
    in separate table cells, lined up line by line; blank lines are spacers that
    keep the columns aligned.
  - **Narrative blocks** (2004 and 2008 labor): one table cell or paragraph per
    union, with the endorsement date written inside prose.
  - **Free text between tables** (2020 statewide officials, page notes).
- **Extracted output columns.** All 11 CSVs share 16 core columns: `contest_id`,
  `year`, `party`, `endorsee`, `endorser_name`, `endorser_description`,
  `endorser_party_note`, `state`, `district`, `date_raw`, `note`,
  `switch_direction`, `switch_candidate`, `evidence_url`, `parsed_ok`, `raw_text`.
  The five files extracted in Oct. 2026 also have `record_type`, plus
  page-specific columns at the end (e.g. `section`, `all_dates`, `table_column`,
  `line_in_cell`, `date_ditto`, `endorsee_raw`). Each script's header comment
  documents its extra columns.
- **`raw_text`** keeps the source line (or, for column-aligned tables,
  `name | date | link`) so every row can be checked against the page.
- **Cross-reference grids** at the bottom of the 2012, 2016 and 2020 officials
  pages (all governors / senators / House members by state) have no dates or
  links and are not extracted. They could serve as a completeness check later.
- **Encoding:** 2004 and 2008 pages are ISO-8859-1; 2012 onward are UTF-8. Each
  script reads its page with the matching encoding and writes UTF-8.
  
### Known Issues
 
1. **Pages are snapshots, not complete records.** Each page stops at its own
   cut-off date (see table). Endorsements made after that date are missing, e.g.
   the 2016 officials page covers only endorsements through Jan. 13, 2016, and the
   2020 page only through Jan. 31, 2020. The 2004 labor page states its cut-off
   as a deliberate choice: "This list reflects endorsements during the period
   when the nomination was being contested, up through to the AFL-CIO's
   endorsement of Sen. Kerry on February 19, 2004."
2. **Republican-only and Democratic-only officials pages.** 2012 and 2016 officials
   cover only the Republican primary; 2020 officials only the Democratic primary.
   There is no 2016D or 2020R officials page, and labor pages exist only for 2004
   and 2008.
3. **General-election endorsements are mixed in.** The 2016 organizations page lists
   endorsements for the nominees (Clinton, Trump) dated after the primaries were
   settled. Kept as-is; a post-primary indicator is to be added later.
4. **Inconsistent date formats:** `MM/DD/YY` (2012 onward), `Month D, YYYY` and
   `Mon. D, YYYY` (2004, 2008), month-only dates (`May 2007`, `April 2007`), ditto
   marks (`"`), `?`, and text such as `from beg.`. Typos in the source include
   `12/13.19` and a 2008 Notes entry dated `Mar. 17, 2007` for a 2008 event.
   `date_raw` is kept as written; parsing to ISO dates happens at cleaning.
5. **Several dates per entry (labor pages).** Narratives mention founding dates,
   earlier endorsements and forum dates. The scripts choose the date nearest the
   candidate's name and keep every date found in `all_dates`.
6. **Misaligned columns (2016 officials).** In Bush's statewide column, one date
   line is missing a line break, shifting every date below it. Corrected by a
   hand-coded table in the script (`date_hand_corrected = TRUE` on 4 rows).
7. **Dates shared by a group.** Some groups are listed under one date (Kasich's Ohio
   statewide officials, 2016; Booker's New Jersey House delegation, 2020;
   comma-separated statewide lists, 2020). The scripts copy the date to each
   member and say so in `note`.
8. **Rows covering several endorsers** (e.g. "Ten SEIU State Councils", "SEIU Locals
   1199 and 32BJ", TCU inside the IAM cell, three UFCW locals in one line) are
   split into one row per endorser in the 2004 and 2008 labor extractions. Newspaper 
   entries naming several papers from one publisher or group (e.g. "Salmon Press 
   [11 newspapers]", "Oakland Tribune, Contra Costa Times", Seacoast Media Group) 
   are kept as one row: the group's papers share an editorial, and the page lists 
   them as one entry (2008 and 2012 newspapers).
9. **Switches and withdrawals are written in prose** ("Originally endorsed Sen.
   Edwards", "Withdrew endorsement on February 7, 2004", a "second endorsements"
   legend on the 2020 page). Captured in `switch_direction` / `switch_candidate`
   and, for AFSCME 2004, a separate `record_type = "withdrawal"` row.
10. **Non-endorsements are listed alongside endorsements** ("No National
    Endorsement", "No Endorsement, At Least for Now", the 2008 labor Notes,
    "favorite son" resolutions). Excluded by the 2008 labor and 2016 organizations
    scripts.
11. **Source errors kept as written**, e.g. "Rep. Marco Rubio (UT-3)" (2016; UT-3 was
    Jason Chaffetz), California House seats written as `CD-41` (2012), several
    organization homepage links on the 2008 labor page pointing to the wrong
    union, and press-release file names whose dates don't match the displayed date
    (2016 organizations).
12. **Inconsistent conventions between older and newer extractions.** The six files
    extracted in Sept. 2026 keep candidate names as written on the page
    (`CLINTON`, `Clinton`, `Mitt Romney`) and at-large districts as written (`AL`),
    and have no `record_type` column. The five files extracted in Oct. 2026 use
    standardized full names (page heading kept in `endorsee_raw` /
    `section_heading`), code at-large districts as `0`, and include `record_type`.
13. **Endorsee misassigned under mid-paragraph headings (2008 officials).** The
    script assigns each paragraph to the first candidate heading in it. The
    "Biden" and "Giuliani" headings sit mid-paragraph, so Obama's House
    endorsers (rows 291-348) were labeled Biden and Giuliani's endorsers
    (rows 118-145) were labeled Paul. The script also captured only "switched
    from" wording, missing "previously backed" and "earlier was a candidate".
    Both corrected in manual review.
14. **Dates inside text (2008 officials, 39 rows):** the page writes the date and
    its source together, e.g. "Dec. 8, 2006 Daily News", "reported by CBS News on
    Jan. 27, 2007". Cleaning takes the single date and adds the remaining text to
    `src_note`.
15. **Dates not parsed in the rough clean (120 rows):** blank (85); month-only,
    written out ("Feb. 2007") or as MM/YY ("02/19"); damaged ("01/ /08"); two dates
    in one value ("May 15, 2007/Sept. 25, 2007", 2008 officials row 159); no year
    ("Jan. 10 article", row 46). All get `date = NA`, `date_precision = "none"`.
16. **Page typo in a date:** "12/13.19" (2020 officials row 14, Roybal-Allard);
    to be corrected through `corrections_source3_dia.csv`.
    
### Cleaning / Transformation Steps Needed
 
- [X] Finish manual review of each `*_review.xlsx` file in Excel
- [X] Combine the 11 reviewed files into one Source 3 dataset
- [X] Bring the Sept. 2026 extractions in line: candidate names via
      `candidate_names.csv`, at-large districts as `0`, `record_type` set
- [X] Parse `date_raw` with `parse_dates()` (common formats and single dates
      inside text); rare formats left `NA` (Known Issue 15)
- [X] Rename columns to the final schema; `source_dataset = "Democracy in Action"`,
      rows keyed by `src_row_key` (`<file>:<row_id>`)
- [X] Keep `switch_direction` / `switch_candidate` as `src_` columns; at
      final clean they are checked against the coded switches (4 stated
      switches, from the endorser's own or a relative's campaign, are not
      rows in the source)
- [x] Apply `corrections_source3_dia.csv` (24 lines; 757 rows after; Culberson's
      Cruz endorsement redated from 2015-05-21 to 2015-04-17, found at the merge; Trone–Delaney, 2017, dropped; CD states, date typo,
      dates for Eshoo's Dodd, Lungren's Gingrich and Wagner's Bush endorsements, a missing state, a reversed name, ...)
- [x] Date 21 undated rows at final clean (table in the script): "from the
      start" rows take the candidate's entry date; row 168 is month-only
      (`"month"`); rows 46 and 159 and the rest from Nexis Uni or the article
      cited. Lantos (row 206) and 52 rows with no date stay undated
- [x] Resolve relative evidence links at final clean against each year's
      site (p2012.org, p2016.org, democracyinaction.us/2020), taken from the
      source's own absolute links (62 rows)
- [x] Post-primary indicator from dates and `contests.csv` after merging; the
      page flags are kept as `src_post_primary`
- [x] Keep only in-scope rows for version 1 (`scripts/04_scope/`): the officials
      files, governors, U.S. senators and U.S. representatives only; 758 rows kept
- [x] Match endorsers to the officeholder roster (`scripts/06_match/`): 757 rows
      with `endorser_id` and `endorser_type` (see Endorser Matching)
- [x] Final clean (`scripts/07_final_clean/`): 757 rows in
      `data/08_source_final/`; districts from the roster (10 differed from
      the source, which is kept in `src_district_raw`; see Final Clean)
      
### Join Key(s)
 
- No IDs in the source. Matching to Sources 1 and 2 (2004D, 2008D/R, 2012R) will
  need a composite key — `contest_id` + standardized `endorsee` + standardized
  endorser name (+ `state`/`district` for officials) — with attention to name
  formats (e.g. "Rep. Mike Rogers (AL-3)" vs. Source 1/2 formats). Since the Match
  stage, rows carry `endorser_id`, so the merge compares `endorser_id` + `endorsee` +
  `contest_id` rather than names.
  
### Notes
 
- For version 1, Source 3's main contribution is officeholder endorsements for
  2016R and 2020D, which Sources 1 and 2 do not cover, and dated officeholder
  endorsements for 2008 and 2012 to check against Source 2. Its newspapers,
  national organizations and labor unions (2004–2016) are out of scope for
  version 1.
- For 2008 and 2012 officials, Source 3 overlaps with Source 2's Governor / Senator /
  Representative scope and can serve as a cross-check.
- Decisions applied in the Oct. 2026 extractions (non-endorsements excluded,
  withdrawals coded, multi-endorser rows split, names standardized, at-large
  districts as `0`) are recorded in each script's header comment and in the
  commit history (`d0da47d`, `acae0bc`, `f72b9bc`).
- The NY AFL-CIO resolution was included in review.
- Citation for this data source:
  > Appleman, Eric M. Democracy in Action. "[page title]." [p2008.org / p2012.org /
  > etc.]. Accessed [date].

---
 
## Source 4: Ballotpedia — Presidential Election Endorsements
 
**Acquisition Status:** File acquired (HTML pages saved directly from the website)
**Processing Status:** Final clean complete and merged (2026-12-23;
`scripts/07_final_clean/final_clean_source4_ballotpedia.R` →
`data/08_source_final/source4_ballotpedia_final.csv`): standardized, scoped,
corrected, matched to the officeholder roster (`endorser_id` and `endorser_type`
assigned at Match), de-duplicated within the source, blank states and
descriptions filled, and switches coded. The 2016 page was added on
2026-12-23 and taken through every stage.
 
**Format:** .html (one saved web page per Ballotpedia endorsements page)
**File name(s):** `data/00_raw/ballotpedia/bp_<cycle>_<page>.html` (4 files; see table below).
Extracted output: `data/01_extracted/ballotpedia/*_extracted.csv`. Text-safe review
copies: `data/02_review/ballotpedia/*_review.xlsx`. Reviewed exports and change
logs: `data/03_reviewed/ballotpedia/`.
**Author(s):** Ballotpedia staff
**Provider/origin:** Ballotpedia (ballotpedia.org), an encyclopedia of U.S. politics and
elections published by the Lucy Burns Institute
**Date acquired:** October 16, 2026 (pages saved and first committed 2026-10-16, commit
`fbe281f`); the 2016 page on December 23, 2026 (downloaded with `download.file()`
in R)
**Date range covered:** the 2012–2024 cycles. The 2020 and 2024 pages have endorsement
dates from 2017-07-28 to 2024-10-08; the 2016 page gives months only (June 2013 to
November 2016), and each entry links to its source; the master table (2012, 2016,
2020, 2024) has no dates.
**Unit of observation:** Endorsement event-level after extraction (one row per
endorser–candidate pair). The raw pages are curated lists and tables, not datasets.
 
### Files
 
| Raw file | Page title | URL | Extraction script | Extracted rows | First committed | Review status |
| --- | --- | --- | --- | --- | --- | --- |
| `bp_2020_crossparty.html` | Presidential election endorsements, 2020 | https://ballotpedia.org/Presidential_election_endorsements,_2020 | `extract_bp_2020_crossparty.R` | 283 | 2026-10-16 | complete |
| `bp_2024_endorsements.html` | Presidential election endorsements, 2024 | https://ballotpedia.org/Presidential_election_endorsements,_2024 | `extract_bp_2024_endorsements.R` | 958 | 2026-10-16 | complete |
| `bp_2016_endorsements.html` | Presidential endorsements, 2016 | https://ballotpedia.org/Presidential_endorsements,_2016 | `extract_bp_2016_endorsements.R` | 709 | 2026-12-23 | complete |
| `bp_master_endorsements.html` | Presidential election endorsements | https://ballotpedia.org/Presidential_election_endorsements | `extract_bp_master_endorsements.R` | 2,823 | 2026-10-16 | complete |
 
All four pages are UTF-8. No rows are flagged `parsed_ok = FALSE`.
 
### Structure
 
- **`bp_2020_crossparty.html`** (despite the file name, two parts, recorded in
  `page_section`):
  - "Noteworthy cross-party endorsements": two bulleted lists, Republicans endorsing
    Joe Biden (32) and Democrats endorsing Donald Trump (8). General-election
    endorsements; no endorsement dates.
  - "Democratic primary endorsements": three tables, governors (10), U.S. senators
    (22) and U.S. representatives (211), with columns Name | State | Party |
    Candidate | Date (+ source link).
- **`bp_2024_endorsements.html`** (three parts):
  - "Noteworthy cross-party endorsements": five bulleted lists (75 items);
    no endorsement dates.
  - "General endorsements from noteworthy officeholders": Harris table (291 rows)
    and Trump table (322 rows). Despite the section name, many Trump rows are dated
    during the primary (from Nov. 2022).
  - "Republican primary endorsements": tables by office (governors 21, U.S. senators
    38, U.S. representatives 171) and one table per withdrawn candidate (DeSantis 17,
    Burgum 3, Haley 13, Pence 4, Ramaswamy 1, Scott 2).
- **`bp_2016_endorsements.html`**: 19 tables. Candidate tables (Democratic,
  Republican, third-party and withdrawn candidates) with columns Name | Job
  title | Status | Candidate | Date | Source; endorser-type tables (members of
  Congress, state executives, state legislators, mayors, influencers, former
  presidential candidates) with Name | Candidate | Date | Source. Dates are
  months ("July 2016"); 690 page rows. A cell naming two candidates ("Ted Cruz
  (primary) Donald Trump (general)") is split in two, so 709 rows are
  extracted: the general row gets the date, source and switch, the primary row
  is undated (17 switches, 19 extra rows). Each row's description is its job
  title (candidate tables) or the table's title.
- **`bp_master_endorsements.html`**: Ballotpedia's master table of every presidential
  endorsement it tracks, one sortable table with columns Endorser | Endorsee (+ source
  link and the candidate's party labels) | Election | Stage | Outcome. 2,823 rows:
  2012 (853), 2016 (673), 2020 (495), 2024 (802).
- **Extracted output columns.** All four CSVs share the 16 core columns used for
  Democracy in Action (`contest_id`, `year`, `party`, `endorsee`, `endorser_name`,
  `endorser_description`, `endorser_party_note`, `state`, `district`, `date_raw`,
  `note`, `switch_direction`, `switch_candidate`, `evidence_url`, `parsed_ok`,
  `raw_text`) plus `record_type` and `endorsee_raw`. Page-specific columns:
  - 2020 and 2024 pages: `page_section`, `source_table`, `endorser_url`, `citation`,
    `source_date`; 2024 also has `duplicate_in_page`.
  - Master table: `endorsee_party_label`, `endorser_url`, `election_raw`, `stage`,
    `outcome`, `multiple_endorsees_same_cycle`.
  - 2016 page: `page_section`, `source_table`, `endorser_url`, `citation`,
    `source_date` (the date in the article's URL, `YYYY-MM-DD`, 203 rows),
    `duplicate_in_page` (104 rows) and `stage` (Primary or General, for split
    cells).
- **Conventions** follow the Oct. 2026 Democracy in Action extractions: `party` and
  `contest_id` are the candidate's party; the endorser's party is in
  `endorser_party_note`; candidate names are standardized (page form kept in
  `endorsee_raw`); `record_type = "endorsement"` on every row.
  
### Known Issues
 
1. **The master table has no dates, offices, states or endorser party.**
   `date_raw`, `endorser_description`, `state` and `endorser_party_note` are blank for
   all 2,823 rows. Without dates, a switch cannot be told apart from a dual
   endorsement; 362 rows are flagged `multiple_endorsees_same_cycle = TRUE`.
2. **Heavy overlap between pages and with other sources.** The master table's 2020
   and 2024 rows largely repeat the two cycle pages, which have dates and offices. Its
   2012 and 2016 rows overlap Democracy in Action. `endorser_url` (the endorser's
   Ballotpedia page) is the best join key between Ballotpedia files; it is blank for
   19 rows (2020), 36 (2024) and 22 (master).
3. **Duplicates within the 2024 page.** The same endorsement often appears in more
   than one table (e.g. in both the Trump table and the senators table): 460 rows are
   flagged `duplicate_in_page = TRUE`.
4. **General-election and cross-party endorsements are mixed in.** Cross-party lists
   (40 rows in 2020, 75 in 2024), the 2024 general tables (613 rows) and master rows
   with `stage = "General"` (241). Per `docs/final_schema.md`, these are kept and
   flagged with `post_primary`.
5. **Non-major-party contests.** The master table has Gary Johnson (Libertarian)
   rows: `2012L` (3) and `2016L` (10). Per `docs/final_schema.md`, these are dropped.
6. **Placeholder dates in the 2024 page.** Nine rows (7 Harris, 2 Trump, all in the
   general tables) show "October 16, 2026", the date the page was saved, in the Date
   column. Ballotpedia appears to show the current date where no endorsement date was
   entered. These are not endorsement dates and must be treated as missing.
7. **No endorsement dates for list items.** The cross-party list items (115 rows)
   have only a footnote citation. The citation is kept in `citation` and its first
   date in `source_date`; `date_raw` is blank. Per `docs/final_schema.md`,
   `source_date` may stand in, with `date_precision = "source"`.
8. **Missing endorser detail.**
   - The 2024 general tables (613 rows) give name, state and party only, with no
     office or title, so `endorser_description` is blank. These rows cannot be
     assigned an `endorser_type` or Appendix B `weight` until a description is 
     added. For version 1, a row only needs enough detail to tell whether the
     endorser held one of the three offices on the endorsement date.
   - `state` is blank for 92 rows in 2024 (91 in the Harris table) and 12 in 2020.
   - No table gives district numbers; `district` is blank throughout.
9. **Switches are inferred, not stated.** Ballotpedia lists an endorser once per
   candidate endorsed. Within each table, rows after an endorser's first are coded as
   switches (`switch_direction = "from"`): 50 rows in 2020, 8 in 2024. Cleared in 
   manual review (2020 and 2024 files), so that switch_direction records only switches
   a source states; switches are derived from endorsement dates in R for all sources.
10. **Evidence links need cleaning.** `evidence_url` holds "source not available"
    (21 rows in 2024, 34 in master), "N/A" (2 in master), and in a few rows a URL
    wrapped in HTML paragraph markup (3 in 2020, 9 in master).
11. **Source errors kept as written**, e.g. "Harbors Mayor Chris Swanson" (the town
    is Two Harbors, MN; no state given), blank State cells for delegates (e.g. Stacey
    Plaskett, USVI) and for Kamala Harris as a senator. List-item states written as
    "Ill.", "Penn.", "Texas" are converted to postal codes, with the original kept in
    `raw_text`.
12. **`stage` and `outcome` describe the candidate, not the endorser.** `outcome` is
    the candidate's result (e.g. "Won General", "Withdrew in Convention"); `stage` is
    "Primary", "General", "Primary, General" or blank.
13. **The 2016 page's descriptions are not the office held on the date.** On the
    endorser tables they are the table's title ("U.S. Representative" for every
    member listed; "Former presidential candidate" for sitting senators such as
    Lindsey Graham); on the candidate tables they are the endorser's office when the
    page was last edited (Mike Pence is "Vice President of the United States" for a
    May 2016 endorsement made as governor). Scope uses the roster date test
    instead.
14. **The 2016 page gives months, not days.** The article's URL date is used where
    there is one (185 in-scope rows); 6 of these are in a different month from the
    page's (e.g. Hirono, page November 2015, article 2015-02-02). Other rows are
    month dates (the 1st). Two page dates are wrong: Westmoreland and Salmon
    (February 2015 for Rubio, who entered in April 2015; their articles are from
    February 2016) and Wagner (March 2015 for Cruz; corrected to 2016-03-11).
15. **Other 2016 page issues.** Four "qualified support" rows for the nominees
    (Aderholt, Barrasso, Bilirakis, Amodei) are not endorsements and are dropped in
    review. 32 endorsements appear twice on the page (a candidate table and an
    endorser table). One split cell names the wrong primary candidate: Labrador
    endorsed Cruz, not Kasich (row dropped at Correct). Another names a primary
    candidate with no support elsewhere: Frelinghuysen for Cruz (row dropped).
    
### Cleaning / Transformation Steps Needed
 
- [X] Review `bp_2020_crossparty_review.xlsx` and `bp_2024_endorsements_review.xlsx`
      in Excel against the pages: check that each row matches the page and that the
      inferred switches are correct. Cells blank on the page stay blank in review.
- [X] Review `bp_master_endorsements_review.xlsx` by sample: check a random sample of
      rows (e.g. 100, fixed seed) plus every row with a blank or unusual value against
      the page; widen the check if the sample turns up extraction errors
- [X] Drop `2012L` and `2016L` rows (13), and the 2016 page's `2016L` and `2016G`
      rows (21)
- [X] Treat the nine "October 16, 2026" dates as missing
- [X] Parse `date_raw` with `parse_dates()`; use `source_date` with
      `date_precision = "source"` where the page gives no date (115 rows)
- [X] 2016 page: use the article's URL date (`source_date`) where there is one,
      even where its month differs from the page's; otherwise the page's month
      as the 1st, with `date_precision = "month"`
- [X] Rename columns to the final schema; `source_dataset = "Ballotpedia"`, rows
      keyed by `src_row_key`; `endorser_url` kept as `src_endorser_url`
- [x] Keep one copy of each endorsement within Source 4 (`duplicate_in_page`
      groups and master-table rows repeating the 2016, 2020 and 2024 pages):
      done at final clean by the Source Precedence rule; 1,424 rows dropped,
      keys in `src_duplicate_rows`
- [x] Fill blank states, descriptions and districts from the officeholder
      roster at final clean
- [x] Set `post_primary` from `date`, or `page_section` and `stage` for undated
      rows and month dates in the settlement month (merged final clean)
- [x] Identify which endorsers in the 2024 general tables (613 rows) and the
      master table are sitting governors, U.S. senators or U.S.
      representatives: done at Define scope and Match, against the
      officeholder roster (see Endorser Matching); full descriptions for
      other endorsers are left for later versions.
- [x] Clean `evidence_url`: no markup, "source not available" or "N/A" is left in
      the in-scope rows; at final clean, links separated by spaces are separated
      by "; " (14 rows) and a link starting "www." gets "https://"
- [x] Match Source 4 rows to other sources at the merge, using the Source
      Precedence rule in `docs/final_schema.md`
- [x] Keep only in-scope rows for version 1; other officeholders (e.g. mayors,
      state legislators), former officeholders and individuals in the
      cross-party lists are out of scope (`scripts/04_scope/`; 2,778 rows kept,
      424 of them from the 2016 page, whose rows are scoped by the roster date
      test, not by description). `scope_overrides.csv` brings in five sitting
      officeholders the name and state checks missed (Malloy, Murphy, Levin,
      McAuliffe, Clay) and the 2016 page's copies of four of them; it removes
      Burgum's 2016 Trump endorsement, which the undated-row window let in
      although he became governor on 2016-12-15, the master table's Jindal
      endorsement of Rubio (2016-02-05, after he left office on 2016-01-11),
      and the master table's Chris Murphy endorsement of Perry (a South Carolina
      state representative, not the Connecticut congressman)
- [x] Apply source corrections (`corrections_source4_ballotpedia.csv`, 556 lines for
      267 rows, including states for five master-table rows, Labrador's 2016
      page row naming Kasich, Frelinghuysen's naming Cruz, the
      master table's Steve King endorsement of Romney (2012R; its evidence is about a Colorado
      state senator, not the Iowa congressman, whose own endorsement stays from Source 2), Wagner's date, two endorsees the master
      table exchanged (Bilirakis and Mike Bishop, 2016R), and dates added or made exact on
      2026-12-27 and 2026-12-28; see Source Corrections, Dates): 2,771 rows
- [x] Match endorsers to the officeholder roster (`scripts/06_match/`): 2,771 rows
      with `endorser_id` and `endorser_type` (see Endorser Matching)
- [x] Final clean (`scripts/07_final_clean/`): 1,347 rows in
      `data/08_source_final/` (see Final Clean)
      
### Join Key(s)
 
- Between Ballotpedia files: `endorser_url` + `endorsee` + `contest_id`.
- With other sources: a composite key of `contest_id` + standardized `endorsee` +
  standardized endorser name (+ `state` for officials). No district numbers are
  available to help match House members. Since the Match stage, rows carry
  `endorser_id`, so the merge compares `endorser_id` + `endorsee` + `contest_id`.
  
### Notes
 
- Source 4's main contribution is **coverage after Democracy in Action's cut-off
  dates and for 2024**: the full 2020 Democratic primary for governors, senators and
  representatives (DiA's 2020 page stops at Jan. 31, 2020), the 2024 Republican
  primary, and 2024 general-election endorsements by officeholders..
- The master table adds 2012 and 2016 endorsements, but without dates or offices, so
  its main use for those cycles is as a cross-check on Democracy in Action. The
  2016 page dates the 2016 endorsements (month or article date); before it was
  added, every 2016D row in the merged file was undated.
- Extraction decisions (sections kept, inferred switches, standardized candidate
  names, flags for duplicates and multiple endorsees) are recorded in each script's
  header comment.
- Citation for this data source:
  > Ballotpedia. "[page title]." https://ballotpedia.org/[page]. Accessed
  > October 16, 2026 (the 2016 page: December 23, 2026).
  

## Source 5: Hand-Collected Endorsements

**Acquisition Status:** Entered by hand (ongoing)
**Processing Status:** Final clean complete (2026-12-28;
`scripts/07_final_clean/final_clean_source5_hand_collected.R` →
`data/08_source_final/source5_hand_collected_final.csv`)

**Format:** .csv (one row per endorsement)
**File name(s):** `data/03_reviewed/hand_collected/hand_collected_endorsements.csv`
**Compiled by:** Katherine Parslow, from news reports and campaign press
releases; each row gives its evidence
**Contests covered:** 2008R (1 row: Walden endorsing McCain), 2016D (4 rows:
Grijalva endorsing Clinton in January 2014, Kaptur in October 2016, Brady and
Boyle by April 2016), 2020D (6 rows endorsing Biden: Kate Brown, Warren, Pelosi,
Jayapal, Newsom and Evers), 2024D (3 rows endorsing Biden: Omar, Tina Smith and
Hickenlooper) and 2016R (41 rows: Bryant and Pence
endorsing Cruz, Peter King endorsing Rubio, and 38 from the 2016R check below)
**Purpose:** Adds in-scope endorsements that Sources 1–4 do not list.

**How rows are entered.**
- Values are entered in the final schema's formats, with the endorser's
  roster ID (`officeholders.csv`), so the standardize, scope, corrections and
  match stages are not needed. `source_dataset` is `"Hand-collected"` and
  `source_row_key` is `"hand_collected:<row_id>"`, so a `row_id` is never
  reused or changed.
- The final-clean script stops if the endorser did not hold a version 1 office
  on the date; if the name, office, description, party, state or district
  entered differs from the roster's; if the evidence is missing; or if the
  date is not written `YYYY-MM-DD`, with `date_precision` `"day"` or, for the
  date of the article cited, `"source"`.
- `endorser_region` and `home_state_endorsement` come from the reference
  tables. The weight entered is checked against the Appendix B rule at the
  merged final clean. Switches are coded at the merge.
- `evidence_type`, `evidence_title`, `evidence_date`, `evidence_other` and
  `entry_note` are kept as `src_` columns and are not in the final dataset.

**Known issues.**
- **2016R check (2026-12-28).** The 2016R rows were compared with lists of each
  candidate's endorsers: Democracy in Action's campaign organization pages
  (p2016.org, for Bush, Carson, Christie, Cruz, Kasich, Paul, Rubio, Trump and
  Walker), Wikipedia's lists for Cruz, Kasich and Trump, an archived copy of
  its list for Rubio (EverybodyWiki), and parts of The Hill's list of
  lawmakers' endorsements. 38 in-scope endorsements that no source had were
  added (rows 7-44), whether or not the endorser switched: 22 for Rubio, 12
  for Cruz, 3 for Kasich and 1 for Christie. 14 of them are switches, and 3
  existing rows became switches (Toomey and Ribble to Cruz, Benishek to
  Trump).
- **Limits of the check.** It covered endorsements before the nomination was
  settled (2016-05-04). Later endorsements of Trump are a partial sample: the
  dataset has 8 senators and 7 governors for him in all, against 31 and 20 on
  Wikipedia's list. Left out for lack of evidence: Renacci for Trump (his
  later campaign said he endorsed in a private meeting on 2016-03-12), Duncan
  Hunter for Huckabee and Ribble for Walker (only on The Hill's list, with no
  date), and Boustany for Bush (on a campaign list, but Democracy in Action
  says he had not endorsed publicly). Territorial governors are out of scope
  (Calvo for Cruz, Torres for Trump).
- **Statements short of an endorsement.** Haley and Sasse for Cruz are kept,
  with a note on each row. Haley said her support fell short of a formal
  endorsement; Sasse said he had voted for Cruz, and his aides told Politico
  this was not an official endorsement. Risch for Cruz is left out: he said on
  CNN on 2016-04-06 that he preferred Cruz, but two days later that he had not
  endorsed him (Spokesman-Review, 2016-04-10).
- **2020D check (2026-12-28, in progress).** Ballotpedia stopped covering the
  Democratic contest on 2020-04-08, when Biden became the presumptive nominee, so
  later endorsements are missing from every source. Six with a campaign press
  release or news report are added. More are listed on Wikipedia and are not added until
  their evidence is checked.
- **2016D check (2026-12-28, in progress).** Brady and Boyle are on PoliticsPA's list of
  2016-04-28, which already dates Doyle. Other Clinton endorsers on Wikipedia's
  list have no date there and are not added yet.
- **2024D.** Omar, Smith and Hickenlooper are named in articles already cited for
  other rows. Smith and Hickenlooper repeated the campaign's slogan and praised Biden
  without using the word endorse. The article on Omar and Smith gives no
  day, so they take the date of the campaign launch (2023-04-25), the earliest possible one.
- **Other contests** have not been checked this way. The rows for Walden (2008R),
  Grijalva and Kaptur (2016D) were found while checking the same endorsers' other rows.

---

## Officeholder Roster (reference table)

**File:** `data/lookups/reference/officeholders.csv`
**Status:** Complete for Congress and governors, 1969–2024 (committed
2026-12-11). 14,675 rows: 13,006 U.S. House (including 135 delegate rows),
1,142 U.S. Senate, 527 governor rows (7 for territorial governors,
added 2026-12-23). Structure and columns are described in
`docs/final_schema.md` (Reference Tables).
**Purpose:** Lists everyone who held a version 1 office on each date, so that
endorsers can be identified (`endorser_id`) and their office on the
endorsement date determined, and so officeholders who did not endorse can be
counted.

### Sources

1. **Members of Congress:** the `unitedstates/congress-legislators` project
   (https://github.com/unitedstates/congress-legislators), files
   `legislators-historical.yaml` and `legislators-current.yaml` at commit
   `feb08e19f01fbdb257645874b700e6f5ed24ccec` (2026-12-02), downloaded
   2026-12-11. Every term overlapping 1969-01-01 to 2024-12-31 is included,
   with Bioguide IDs; terms are split at recorded party switches. The
   `source` column links each row to the pinned file. The YAML files are not
   stored in the repository.
2. **Governors:** Wikipedia's "List of governors of [State]" pages, one per
   state, retrieved December 2026. A few rows come from other pages, each
   linked in `source`: acting periods not dated on the state lists (Rose
   Mofford, Arizona 1988; George Ariyoshi, Hawaii 1973–1974; Earl Ray Tomblin,
   West Virginia 2010–2011) and Richard Codey's 2007 acting period in New
   Jersey (Rutgers Center on the American Governor). Party switches in office
   (Charlie Crist, 2010-04-29; Jim Justice, 2017-08-03) split a term into two
   rows.
   Territorial governors (2026-12-23): only the five who endorse in a
   source, from Wikipedia's lists of governors of Puerto Rico (Pedro
   Rosselló; Luis Fortuño, under his Bioguide ID), American Samoa (Togiola
   Tulafono, acting from 2003-03-26), the Northern Mariana Islands (Benigno
   Fitial, two rows for his 2011 party change) and Guam (Eddie Baza Calvo).
3. **Cross-check (not a source of rows):** Jacob Kaplan, "United States
   Governors 1775–2020" (openICPSR), which records governors by year without
   exact dates. Every state-year from 1969 to 2020 was compared with the
   governor rows. All disagreements were errors or gaps in the Kaplan file or
   effects of its year-level coding (two governors in a changeover year);
   none required a change to the roster, except that the comparison found ten
   governors whose terms ended in January 1969, which were added. Examples of
   Kaplan errors: term years "1951 - 1995" for John Howard Pyle (Arizona) and
   "1873 - 1975" for Robert Furnas (Nebraska); Louisiana terms for Edwin
   Edwards and Mike Foster (checked against the Louisiana Secretary of State);
   no governor recorded for 170 state-years (e.g. North Carolina 2017–2020,
   Utah 2010–2020). The file is not stored in the repository.

**Standardized names (2026-12-14).** `standardized_name` gives the name each
person is known by, from `data/lookups/crosswalks/standardized_names.csv`
(`basis` column): for members of Congress the title of their Wikipedia
article, as recorded in congress-legislators' `id.wikipedia` at the pinned
commit (2,734 people), and for governors who never served in Congress the name
on Wikipedia's list of governors, which is also the article title (379
people). Wikipedia titles follow the name most commonly used in reliable sources,
so they keep a middle initial where that is usual ("Robert D. Ray") and use
nicknames where those are ("Sonny Callahan"). Suffixes are kept where the name
uses them; sons known by another name than their father carry none ("Al Gore",
"Jimmy Duncan", "Lacy Clay", "Jay Rhodes", "Rob Menendez", "Mike Collins").
Unrelated people who share a name (e.g. two "Mike Rogers") keep it; their
`endorser_id`s tell them apart.

### Known Issues

1. **Imprecise House dates before 1989 (144 rows, `dates_exact = FALSE`).**
   Where a House seat changed hands during a Congress (death, resignation,
   special election), the source sometimes gives both members the full
   Congress dates, so both appear to hold the seat at once (e.g. Edwin
   Edwards and John Breaux, LA-7, 1971–1973). All such rows are House terms
   starting 1967–1987. Check exact dates on the Bioguide site if an
   endorsement falls in one of these terms.
2. **Acting periods left out:** acting governors whose dates the sources do
   not give (Jeff Kottkamp, Florida 2008; Joe Scarnati and Kim Ward,
   Pennsylvania) and the brief acting periods while a governor was out of
   state, which sources do not record consistently.
3. **Ariyoshi's acting start date** is given as 1973-10-17 (his and John
   Burns's Wikipedia pages, NGA); other pages give 1973-10-26.
4. **Party values for Congress are as the source writes them**, including
   minor labels; one value, `AL` for Aníbal Acevedo-Vilá (PR, 2001), appears
   to be a source error.
5. **Governors in office at the end of 2024** have a blank `end_date`
   (40 rows); members of Congress in office have the scheduled end of their
   term.

### Checks run

- Exactly 100 senators in office on sample dates from 1972 to 2024; 430–436
  voting House members (vacancies) plus delegates.
- Every state has a governor (regular or acting) on every day from
  1969-01-01 to 2024-12-31; no two regular governors overlap in a state.
- No person has overlapping terms in Congress; no ID has two names.
- Office changes and departures are dated (e.g. Roger Wicker: House until
  2007-12-31, Senate from 2007-12-31 by appointment).
- Governors matched to Bioguide IDs were checked by hand, including
  same-name relatives (e.g. Bob Casey Sr., Larry Hogan and Tom Kean are not
  their congressional namesakes) and a governor who served in Congress for
  another state (Mitt Romney).
- Michelle Lujan Grisham's governor row (from 2019) had a generated ID,
  `E00245`, instead of her Bioguide ID; corrected to `L000580` with last name
  "Lujan Grisham" (2026-12-14). No other governor who served in Congress has a
  generated ID (checked by name and state).
- William Lacy Clay Sr. (C000488, MO-1, 1969–2001) and his son Wm. Lacy Clay
  (C001049, 2001–2021) checked before matching (2026-12-14): terms are
  correct and do not overlap. The son's first name is listed as "Wm.", so
  sources' "William Lacy Clay" rows from 2001 on are settled in review.

## Voteview Ideology Scores

**File:** `data/00_raw/voteview/HSall_members.csv` (members of every Congress,
1789 to the 119th; one row per member, chamber and Congress)
**Downloaded:** 2026-12-28 from
https://voteview.com/static/data/out/members/HSall_members.csv. Voteview
updates this file, so the copy used is kept in the repository.
**Purpose:** Left–right ideology scores for endorsers who were in Congress. It is
not a source of endorsements.

**Scores used.** `nominate_dim1` (in the dataset as `endorser_nominate`) gives each
member one position for their whole career, on the assumption that it does not
change. `nokken_poole_dim1` (`endorser_nokken_poole`) is estimated for each
Congress separately, on the same scale. Over the 3,918 rows with both, the two
correlate at 0.99; the median absolute difference is 0.03 and the largest 0.73.

**Join** (`scripts/09_final_clean/final_clean_merged.R`, step 2c). By Bioguide ID,
chamber (from `endorser_type`) and the Congress sitting on the endorsement date.
- 3,913 rows match directly.
- 5 representatives-elect (2024R, November 2022) have no row for the 117th
  Congress and take the 118th, their first.
- A member who changed party during a Congress has two rows and two scores; the
  row of `endorser_party` is used.
- 17 rows of non-voting delegates have no score for that Congress: 12 have no
  Voteview row and 5 have a row with empty scores. Delegates could vote in the
  Committee of the Whole, and so be scored, only in some Congresses. Two of
  the 17 rows (Eleanor Holmes Norton, 1999; Gregorio Sablan, 2016)
  take the career score Voteview gives them in other Congresses, for
  `endorser_nominate` only. The other 15 are by delegates Voteview never scores.
- Governors are left empty, including the 108 rows of governors who served in
  Congress at another time, because the score would describe a different office.
- The script stops if a voting member has no score.

**Known issues.** Voteview keeps Joe Lieberman as a Democrat after 2006;
`endorser_party` has him as an Independent. His score is the same either way.
A career score uses votes cast after the endorsement. Nokken–Poole scores near −1 or 1
(e.g. Bill Clay 1988, Russ Feingold 2008) come from members who voted with one
side on nearly every vote in that Congress and should not be over-interpreted.

**Relation to Source 1's ideology score.** `endorser_ideology` measures
extremity within a party, not left–right position. Where the authors could not
rate an endorser, they calculated the value from the absolute value of
NOMINATE, so it is not an independent measure. Within each party it correlates with
`endorser_nominate` at about 0.95 in absolute value among representatives and
0.89 to 0.97 among senators; over both parties together the correlation is about 0. The
formula printed in their codebook, 1.02 + 2.915 × |NOMINATE|, does not fit the
data. With a constant of −1.02, the median gap from the values in the file is
0.08; with 1.02 it is 2.0. The sign is probably a misprint.

**Citation:**
> Lewis, Jeffrey B., Keith Poole, Howard Rosenthal, Adam Boche, Aaron Rudkin, and
> Luke Sonnet. 2026. *Voteview: Congressional Roll-Call Votes Database*.
> https://voteview.com/. Accessed December 28, 2026.

---

## DIME CFscores

**File:** `data/00_raw/dime/dime_recipients_1979_2024.csv.gz` (479,502 rows; one row
per candidate or committee, office and election cycle, 1980–2024). It is not in the
repository because of its size (30 MB). The scores used are in
`data/lookups/reference/dime_cfscores.csv`.
**Downloaded:** 2026-12-28 from https://data.stanford.edu/dime (version 4.0;
Open Data Commons Attribution License).
**Purpose:** One left–right scale for governors and members of Congress. It is
not a source of endorsements.

**Score used.** `recipient.cfscore`, one score per person for their whole career.
DIME also has a score for each election cycle. It is not used, because most
governors were not raising money in the year they endorsed: of 348 governor
rows checked, 154 had a score for that cycle.

**Match** (`scripts/lookups/make_dime_cfscores.R`). DIME identifies people by
`bonica.rid`.
- Members of Congress (1,575 endorsers): Bioguide ID to ICPSR code in Voteview, then
  ICPSR code to `bonica.rid`.
- Governors, and members whose ICPSR code is missing or wrong in DIME (249
  endorsers): matched on name and state and checked by hand, in
  `data/lookups/crosswalks/dime_ids.csv`. A governor's race for governor is
  preferred; 53 governor rows use the record of another office because DIME has
  no such race for them. Where one governor has several records, the one with
  the most donors is used.
- One person has one record, so the score is the same whichever office they
  endorsed from. Rick Scott and Pete Ricketts have separate records for
  governor and senator; the governor's is used. Jim Justice has the record of
  his 2024 Republican Senate race, because he endorsed as a Republican.

**Rows without a score (173).**
- 130 rows: no record. DIME starts with the 1980 election, and its governor
  races in effect with 1990. From 1996 on, 287 of 296 governor rows have a score;
  before, 63 of 148.
- 27 rows: the record combines two relatives, with over 10% of the donors
  belonging to the other person: Mac and Mike Collins, John Duncan Sr. and
  Jimmy Duncan, Dale and Dan Kildee, Connie Mack III (and IV, who has another
  record), Yvette Clarke (with her mother, Una Clarke) and Matt Mead (with his mother,
  Mary Mead).
- 13 rows: fewer than 25 donors.
- 3 rows: unattributed representatives.

**Known issues.** Scores are kept as DIME publishes them.
- A career score covers both parties of someone who changed party. Jeff Van Drew's
  2019 endorsement as a Democrat has 1.164, and John B. Anderson's of 1976, as a
  Republican, has −0.590, from his 1980 independent campaign. `endorser_nominate`
  has a score for each party.
- Some scores are at odds with the person's record: Bob Carr (Democrat, MI) 1.119,
  Michael Dukakis (Democrat) 0.272, and Chris Christie (Republican) 0.131, where his
  races for governor score 0.40 to 0.45. Edwin Edwards's 0.409 is from one 2014 House race.
- 101 rows have a score on the other party's side of zero, mostly conservative
  Democrats, moderate Republicans and members who changed party.
- CFscores come from donations and NOMINATE from votes. Over the 3,844 rows with
  both they correlate at 0.94, but within a party (one row per person) at 0.40 for
  Democrats and 0.72 for Republicans.

**Citation:**
> Bonica, Adam. 2024. *Database on Ideology, Money in Politics, and Elections:
> Public version 4.0*. Stanford, CA: Stanford University Libraries.
> https://data.stanford.edu/dime.

---

## Candidate Scores

**File:** `data/lookups/reference/candidate_scores.csv`, written by
`scripts/lookups/make_candidate_scores.R` from the DIME and Voteview files above.
**Purpose:** Scores for the endorsees, on the endorsers' two scales, so that the two
can be compared.

**Match.** `data/lookups/crosswalks/candidate_ids.csv` has one row per candidate and
contest, with the roster's ID and DIME's `bonica.rid`, matched on name and checked by hand.

**CFscore** (161 of 173 candidate-contest rows). DIME's career score on one record:
- The record of the presidential campaign, where DIME keeps one apart from the
  person's other offices. This applies to 17 candidates, such as John
  Hickenlooper (−0.603, against −0.957 as an endorser). `note` gives the other
  record, and the script lists the candidates with a different score as an endorser.
- Otherwise the person's one record, which can combine presidential and other races.
- Joe Biden has two: −0.588 (races of 1980 to 2016) for 1988D and 2008D, and −1.006
  (2020 campaign) for 2020D and 2024D. DIME has no record of the 2024 campaign, for
  him or for Kamala Harris, whose record ends in 2022.
- **Donald Trump's score is built differently.** For eight nominees (both Bushes,
  both Clintons, Dole, Kerry, McCain and Romney) DIME separates primary and
  general-election donors, and the primary record is used. Trump has one record
  (1.563) with the donors of both, from 2016 to 2024, and it is used for 2016R, 2020R and
  2024R. For all eight, the general-election score is farther from 0 than the primary
  one, by 0.11 to 0.50, so Trump's score is probably farther from 0 than a primary-only
  score would be. Take care when comparing his distance from endorsers with that
  of his rivals. The same holds for Biden's 2020 record. Other nominees with one record, such as
  Obama and Reagan, may be affected too.
- No score: Muskie, Mills, Fred Harris, Humphrey, Bentsen, Ford, Kirkpatrick,
  Powell and Morry Taylor have no record; Mario Cuomo has 1 donor.
- Michael Bloomberg's score rests on 128 donors, because he paid for his own campaign.

**NOMINATE** (116 rows). DW-NOMINATE first dimension for candidates who served in
Congress, before or after the contest. Phil Gramm and Arlen Specter, who served in both
parties, have their Republican scores. Voteview's scores for presidents are not used:
they come from positions a president took on bills, not from votes cast. This leaves 801 rows
empty for five presidents who were never in Congress (Carter, Reagan, Clinton,
George W. Bush and Trump).

**Comparing endorser and endorsee.** Subtract scores on the same scale only.
- 4,173 rows have both CFscores; 2,910 have both NOMINATE scores.
- The two measures give different answers. Over the 2,825 rows with all four
  scores, the absolute CFscore distance and the absolute NOMINATE distance correlate at 0.15.
- Career scores use donations and votes from after the endorsement. A candidate's
  CFscore also draws on donors to the presidential campaign itself.

---

## Endorser Matching

**Scripts:** `scripts/06_match/match_<source>.R`, one per source, each calling
`match_to_roster()` (`scripts/functions/match_to_roster.R`; its header comment
gives the full rules).
**Output:** `data/07_matched/<source>_matched.csv`, the corrected rows with
`endorser_id`, `endorser_type` and the working field `match_method`
(`"auto"` or `"review"`, dropped at final clean).
**Status:** complete for Sources 1–4 (2026-12-14); every row has an
`endorser_id`. Source 5's rows are entered with their roster IDs.

**How rows are matched.**
- A row's name is reduced to its first and last word without suffixes, with
  nicknames mapped through `data/lookups/crosswalks/nicknames.csv`, and
  compared with the roster's names within the row's state (nationwide when the
  row has no state).
- A row is matched automatically when exactly one person with that name held
  exactly one version 1 office on the endorsement date.
- An undated row is tested against a window: January 1 two years before the
  contest year to the end of the contest year, narrowed to the endorsee's
  candidacy (`entry_date` to `exit_date` in `candidates.csv`) where known. It
  is matched automatically when exactly one person with that name held exactly
  one office during the window and held it to the window's end.
- Source 4 rows without a date use a date read from a tweet or a dated URL in
  the evidence link (`src_link_date`, found at Define scope) for matching only;
  the `date` column is not changed.
- All other rows are settled by hand in `data/lookups/crosswalks/match_<source>_review.csv`
  (Excel; one line per endorser and state, with the possible roster matches and
  their terms). A decision is applied only to rows on which that person held
  office on the date (or in the window), in the row's state. This keeps
  same-name relatives apart (William Lacy Clay Sr. and Jr.) and catches wrong
  states in the sources (Herschler, WV for WY) and IDs pasted into the wrong
  line of a review file.
- Decisions are reused across sources: lines without a decision are filled
  from the other sources' review files and from Source 4's scope identity
  review when those agree (column `copied_from`). A row without a state takes a
  decision made for the same name in any state.
- Officeholders-elect: a decided person who held no office on the endorsement
  date is matched when the date falls between the November general election
  and the January start of the term won in it; `endorser_type` is the office
  won (five Source 4 rows, November 2022). Winners of special elections are
  not covered.
- Rows that record several unnamed endorsers are split into one row per
  `U#####` ID (see Source Corrections, Unattributed endorsers).

**Results.**

| Source | Corrected rows | Matched rows | Automatic | By review | Review lines |
| --- | --- | --- | --- | --- | --- |
| 1. The Party Decides | 1,373 | 1,375 | 1,303 | 72 | 62 |
| 2. FiveThirtyEight | 3,403 | 3,405 | 3,287 | 118 | 86 |
| 3. Democracy in Action | 757 | 757 | 732 | 25 | 36 |
| 4. Ballotpedia | 2,771 | 2,771 | 2,708 | 63 | 54 |

Sources 1 and 2 have two more matched than corrected rows because their row
for three unnamed North Carolina representatives is split into three.

**Source errors found by matching** were added to the corrections files and
the corrections re-run: wrong or missing states (Sheffield, AL for AK;
Herschler, WV for WY; McConnell, blank), a reversed name ("Scott Austin" for
Austin Scott), descriptions naming an office held later or earlier (Roemer,
Wicker), endorsements made before taking or after leaving office (Campbell,
Anaya, Paterson, Edwards, Trone, Bonior) or by someone who never held a
version 1 office (Mendoza), and wrong or missing dates (Cazayoux, Kim,
Ricketts, Budd, Armstrong). For Cazayoux (2008-06-12) and Armstrong
(2024-06-08) no report of the day was found; the date is that of a report
of the endorsement or support, as their correction reasons state.

## Final Clean

**Scripts:** `scripts/07_final_clean/final_clean_<source>.R`, one per source
(no shared function; each script's header comment gives its steps).
**Output:** `data/08_source_final/<source>_final.csv` (Source 2's is gitignored).
**Status:** complete for all five sources (2026-12-27). The steps below are for
Sources 1–4; see Source 5 for its own.

**Steps common to all sources.**
- Each row is tied to one roster term of its `endorser_id` in its
  `endorser_type`: the term covering the endorsement date; for an
  officeholder-elect, the term won; for an undated row, the terms overlapping
  the contest window used at Match, used where they agree. In Source 4, when no
  term overlaps the window narrowed to the endorsee's candidacy (Andrews and
  Bishop, reported in January 2014), the whole contest window is used, and a
  district is filled only where the terms agree.
- `endorser` becomes the roster's `standardized_name`; the source's spelling
  is kept in `src_endorser_raw`.
- `district` comes from the roster term for representatives and delegates
  (delegates are `0`); blank `endorser_state` and `endorser_description` are
  filled from it, and a roster delegate's description becomes "Delegate to
  Congress" where the source gives "U.S. Representative" (13 rows in
  Sources 2–4). Every source ends with the same four descriptions:
  Governor, U.S. Senator, U.S. Representative, Delegate to Congress, except
  30 rows from Ballotpedia's 2016 page, which keep the page's job title or
  table title (Decision 2026-12-23; see final_schema.md,
  `endorser_description`).
- `endorser_region` comes from `state_codes.csv` and `home_state_endorsement`
  from `candidates.csv`; Source 1's own values are kept as `src_` columns.
- `match_method` is dropped.
- Switches: `previous_endorsee` and `switch_type` are coded from the
  endorser's rows in the source (see final_schema.md, Withdrawals and
  switches, Update 2026-12-23). Each script prints, or for Source 2 writes to
  `data/scratch/switches_source2_fivethirtyeight.csv`, every endorser with
  more than one endorsement in a contest and how the switches are coded.

| Source | Rows in | Rows out | Names changed | Filled from the roster |
| --- | --- | --- | --- | --- |
| 1. The Party Decides | 1,375 | 1,375 | 327 | 1,019 districts |
| 2. FiveThirtyEight | 3,405 | 3,003 | 825 | 2,462 districts; 7 delegate labels |
| 3. Democracy in Action | 757 | 757 | 82 | 8 districts; 10 replaced; 1 delegate label |
| 4. Ballotpedia | 2,771 | 1,347 | 164 | 610 states, 487 descriptions, 1,017 districts; 5 delegate labels |

| Source | Switches | after_exit | defection | after_withdrawal |
| --- | --- | --- | --- | --- |
| 1. The Party Decides | 42 | 32 | 10 | 0 |
| 2. FiveThirtyEight | 403 | 340 | 62 | 1 |
| 3. Democracy in Action | 41 | 36 | 5 | 0 |
| 4. Ballotpedia | 135 | 134 | 1 | 0 |

**Source-specific steps.**
- Source 1: `endorsement_evidence` added as `NA`. Regions recoded in 206 rows
  and home-state flags in 2. `endorser_description` (29 free-text values) is
  recoded to the four common labels in 1,031 rows; the source's text is kept
  in `src_endorser_description`, as it names the leadership roles used for
  Appendix B weights. Eleanor Holmes Norton (`party_decides:3001`, DC, 1999)
  is "U.S. rep." in the source and "Delegate to Congress" from the roster; her
  `weight` stays 0.4 as Source 1 gives it, where Appendix B gives delegates
  0.2 (to settle with the Appendix B weights).
- Source 2: of 400 withdrawals, 398 that record a switch are dropped, the
  Wicker–Thompson lapse is dropped and Johanns–Quayle is kept; Johanns's
  later Bush endorsement is `"after_withdrawal"`. Three repeated endorsements
  are reduced to the earlier row, the later key kept in `src_duplicate_rows`:
  O'Brien–Bush 1980R (`fivethirtyeight:193` kept, `:206` dropped) and
  Cellucci–Bush 2000R (`:1378` kept, `:1389` dropped), the kept row in each being the copy of
  Source 1's; and Fitial–Romney 2012R (`:3330` kept, with a Marianas
  Variety link, `:3331` dropped).
- Source 3: undated rows are ordered by exit date (Minner, Paulsen,
  Conaway, Carter).
- Source 4: undated rows (the 2016 master
  table; the primary halves of the 2016 page's split cells) are ordered by
  exit date. A month-only date in the month the previous endorsee left is
  `after_exit` (Bridenstine and Labrador, Trump in May 2016). One defection:
  Grijalva, Clinton in June 2016, before Sanders left on 2016-07-26. The 2016
  page's stated switch candidate (`src_switch_candidate`) agrees with the
  coding except Labrador's.
- Source 3: 21 undated rows dated, relative evidence links made absolute (see
  Source 3 checklist).
- Source 4: duplicates removed by the Source Precedence rule, applied within
  the source (date precision, then endorser detail, then page before master
  table). The 2016 page's rows are kept over their undated master-table copies.
  Where duplicates disagree on the date, the page's date is kept: Kim
  2024-07-22, Ricketts 2024-03-06, Armstrong 2024-02-06. The master-table
  dates corrected at Match (Kim, Ricketts, Armstrong 2024-06-08) are on rows
  dropped here.

## Merge

**Script:** `scripts/08_merge/merge_sources.R` (its header comment gives the
steps).
**Output:** `data/09_merged/merged_endorsements.csv`.
**Status:** complete (2026-12-28): 4,382 rows (4,381 endorsements, 1
withdrawal), 1,953 endorsers, 21 contests.

**How rows are merged.**
- Rows with the same `endorser_id`, `endorsee`, `contest_id` and
  `record_type` are one endorsement, unless the endorser endorsed another
  candidate between them (Blackburn, 2008R, kept as two Romney rows; Grijalva,
  2016D, kept as two Clinton rows). One row
  is kept by the Source Precedence rule (`docs/final_schema.md`); the others
  are named in `also_in_sources`.
- Date conflicts are decided in `data/lookups/crosswalks/merge_date_review.csv`
  (Excel): 63 conflicts. 50 are decided: 15 keep the rule's row; 35 keep
  another source's row (26 Source 4, 12 Source 3, 11 Source 2, 1 Source 1 in
  all), mostly because that source gives evidence for its date. 13 from the
  2016 page (2016R) are left to the rule, which keeps Democracy in Action's
  day date over Ballotpedia's month or article date. A month-only date agrees
  with any date in its month, so 51 more pairs from the 2016 page are not
  conflicts.
- Blank `endorsement_evidence`, `weight`, `endorser_ideology` and
  `ideological_distance` are filled from the rows not kept (evidence filled in
  1,470 rows).
- `notes` (293 rows): the date or evidence of a row not kept where it differs
  from the kept row's, and nine notes from
  `data/lookups/crosswalks/merge_notes.csv`: three Democracy in Action
  footnotes (Craig, Feinstein, McGovern) and six on how an endorsement was
  coded (Eshoo and Wagner, whose first endorsements have no direct announcement on
  record; Peltola, who in July 2024 denied having endorsed Biden; DeFazio, who
  supported Clinton but declined to endorse her as a superdelegate; Haley
  and Sasse, whose support for Cruz stopped short of an endorsement).
- Switches are recoded from the merged rows: 592 (524 `after_exit`, 67
  `defection`, 1 `after_withdrawal`), including switches split across
  sources. A month-only date in the month the previous endorsee left is
  `after_exit`, as at final clean. Two source codings are replaced: Johanns's Bush endorsement becomes
  `after_withdrawal` (the Source 2 withdrawal), and Blackburn's McCain
  endorsement follows her second Romney endorsement.

| Source | Rows in | Rows kept |
| --- | --- | --- |
| 1. The Party Decides | 1,375 | 1,375 |
| 2. FiveThirtyEight | 3,003 | 1,633 |
| 3. Democracy in Action | 757 | 228 |
| 4. Ballotpedia | 1,347 | 1,091 |
| 5. Hand-collected | 55 | 55 |

2,288 rows are in one source, 2,033 in two and 61 in three.

**Checks run (2026-12-23; dates and offices rechecked 2026-12-27).**
- Every endorsee is in `candidates.csv` for its contest; each `endorser_id`
  has one name and one state, matching the roster.
- Dated rows: the endorser held the office on the date, or had been elected
  to it (the five November 2022 members-elect); Strickland and Kennedy
  (2003-01-04/05) fall in the roster's gap between Congresses. No endorsement
  is dated after the endorsee left the race.
- Districts match the roster term on the date; regions and home-state flags
  match the reference tables.
- Each switch's `previous_endorsee` is an earlier endorsement by the same
  endorser in the contest, and its `switch_type` agrees with the exit dates.

**Known issues.**
- 47 Source 2 rows give "(538-collected) -" as evidence, with no link, and
  are in no other source.
- Source 1's ideology scores carry the floating-point digits of the xls
  file (e.g. `0.5628743260000002`).
- Joaquín Castro's endorsement of Julián Castro is dated from the roster
  entry date (2019-01-12) and has no `date_raw`.

## Merged Final Clean

**Script:** `scripts/09_final_clean/final_clean_merged.R` (its header comment
gives the steps).
**Output:** `data/10_final/endorsements.csv` (the final dataset) and
`data/lookups/reference/endorser_ids.csv`.
**Status:** complete (2026-12-28): 4,382 rows, 35 columns in the schema's
order.

- **Weights** (Appendix B, the same rule for every source): Members of
  Congress 0.4 (3,084 rows), Senator 0.6 (738), Governor 0.8 (444), House
  leader 0.6 (66), Senate leader 0.8 (26), Non-voting delegate to Congress
  0.2 (24). Leader posts come from `congressional_leaders.csv` by date. Where
  Source 1's own weight differs, it and Source 1's description are added to
  `notes` (22 rows).
- **post_primary** (`settlement_date` in `contests.csv`): TRUE 497, FALSE
  3,885, no blanks. 1 row from the
  2016 page has a month-only date in the settlement month (May 2016 for
  2016R, June 2016 for 2016D), set from the page's general-election label. An
  undated row with no label is FALSE when the endorsee left the race by the
  settlement date; no row now needs this rule.
- **endorsement_id**: 1 to 4,382 after sorting by `contest_id`, `date`
  (undated last), `endorsee`, `endorser` and `source_row_key`.
- **endorser_party** (added 2026-12-23): the party of the roster term on the
  endorsement date (the term won for officeholders-elect; for undated rows,
  the evidence link's date or the term during the endorsee's candidacy).
  Democrat 2,426, Republican 1,945, Independent 11, including 3 unattributed endorsers coded by inference. Four
  rows are recoded to Democrat: Puerto Rico's Popular Democrat and New
  Progressive delegates (Acevedo Vilá, Corrada del Río) and Scheuer's
  Democrat-Liberal term (New York).
- **endorser_nominate**, **endorser_nokken_poole** (added 2026-12-28): Voteview
  scores for 3,920 of the 3,938 rows by members of Congress (3,918 for
  `endorser_nokken_poole`; see Voteview
  Ideology Scores).
- **endorser_cfscore** (added 2026-12-28): DIME career CFscores for 4,209 rows
  (350 of 444 by governors, 3,859 of 3,938 by members of Congress); see DIME
  CFscores.
- **endorsee_cfscore**, **endorsee_nominate** (added 2026-12-28): candidates'
  scores for 4,303 and 3,220 rows; see Candidate Scores.
- **endorser_ids.csv**: 1,953 endorsers (1,713 Bioguide IDs, 237 generated,
  3 unattributed).

## Source Corrections

Errors made by a source itself (as opposed to extraction errors, which were
fixed in manual review) are kept as written in the raw and reviewed files and
corrected in R from one file per source, `data/lookups/crosswalks/corrections_<source>.csv`. Each correction
records the row, the column, the value before and after, and the evidence.
A row the evidence shows is not an endorsement is marked for removal
(`column = row`, `value_corrected = drop`).

**How errors were found.** Sources 1 and 2 overlap for 1980–2004, and many
Source 2 rows were taken from Source 1. Source 2's negative-count rows were checked
against the endorsements in both sources: a retraction should follow an
endorsement of the same candidate by the same endorser. Retractions that did
not were examined with Source 1 and contemporary news reports (Nexis Uni,
ProQuest News & Newspapers). This found errors in Source 2 (retractions
naming the wrong candidate or date) and, through them, in Source 1
(endorsement dates taken from reports that did not describe an endorsement,
and one row coded from a report of expected rather than declared support).
Matching endorsers to the officeholder roster found further source errors:
wrong states, descriptions naming an office held earlier or later, and
endorsements made before the endorser took office or after they left it.

**Dates (2026-12-27 and 2026-12-28).** 103 undated Source 4 rows and three Source 3
rows (Eshoo for Dodd, Lungren for Gingrich, Wagner for Bush) were dated, and 73 rows from
the 2016 page with a month-only date were given an exact day or an article
date, so that `post_primary` could be set from the date. Dates come from the
row's own evidence link, other news reports and campaign press releases, and
Ballotpedia's "Republicans and their declared positions on Donald Trump,
2016". `date_precision` is `"day"` where a report gives the day and
`"source"` where only the article's date is known. Statements of support that
stopped short of a formal endorsement are kept (Rand Paul and Roy Blunt for
Trump, DeFazio for Clinton; see What counts as an endorsement). Forty-six evidence links were also
corrected or added. Some article dates are bounds. Jim Costa's endorsement of
Clinton takes the publication date of a list by The Hill (2015-04-15) that was
updated until June 2016, so he may have endorsed later. Vargas and Ruiz
(2016-02-29), Rush (2016-02-23), Doyle (2016-04-28) and DeSaulnier (2016-05-13)
take the date of the first report found of their support for Clinton, so they
may have endorsed earlier. The same is true of Schatz (2024-01-27), Van Hollen
(2024-05-19), Fetterman (2023-11-04) and Ossoff (2024-03-09) for Biden. Balint's
date (2023-03-02) is a statement that she would back Biden if he ran, made before
he announced. Lungren's date (2012-03-28) is a meeting of Gingrich's congressional
backers, so he may also have endorsed earlier. Frelinghuysen for Cruz (2016R)
was dropped as a source error. Eshoo's
date (2007-08-23) is a report that she had already endorsed Dodd. No row is now
undated.

**2016R dates (2026-12-28).** 46 of the 47 rows with a month-only date were dated
(41 to the day, 5 to an article date), and 15 rows with an article date were given
an exact day. Eight dates moved to an earlier report: Portman for Trump
(2016-05-06, from an article of August 2016), Barr and Guthrie for Paul (2015-04-06;
the page gives May and November 2015), Crawford and Westmoreland for Rubio
(2016-02-03 and 2016-02-04), Meadows for Cruz (2016-01-27), Sanford for Cruz
(2016-02-19), and Ribble for Cruz (2016-04-02). Buck for Trump (2016-07-21) and Franks for Huckabee (2016-01-12) take
the first dated report found, so they may have endorsed earlier. Labrador
(2016-05-06) said he would support and vote for Trump but not endorse him. Messer
for Bush takes the day of his announcement (2015-11-13), although the campaign had
named him on a list of 2015-10-15. Whitfield for Paul (2015-04-01) takes
the date of the Politico article that reports his support. One row keeps the month:
Bridenstine for Trump (May 2016; the report is undated, but follows Cruz's exit).

**List dates and 2016D dates (2026-12-28).** 169 Source 2 rows dated 2008-07-10 cite
The Hill's list of congressional endorsements, archived that day. Their `date_precision` is
`"source"` (final clean, step 8). Cohen et al. dates are kept as `"day"`, although
many in 1980R, 1988D and 1988R fall on a few Saturdays (149 rows on 1988-01-30), which
suggests that they are publication dates. In 2016D, 59 rows with a month-only date were
dated from their own evidence: 57 to the date of the article or list, read from its link, and
2 to the day of the endorser's own post (Beyer, Wolf). Of these, 25 take the day The
Hill's list of 2016 endorsements was archived (2015-05-05) and three the day its Clinton
list was published (2015-04-15). 82 rows in 2016D keep a month. Dates were also corrected for Dodd
(2008-02-26, the source had 2007), Glenn Thompson (2012-04-23), Steve King
(2012-05-14) and Sanders (2008-06-05).

**Limits.** This was a targeted check, not an audit. Source 1 errors were
found only where a Source 2 anomaly pointed to them; rows that look ordinary
in both sources were not checked against news reports. Corrections are made
only when contemporary reports support them; each is cited in its source's corrections file.

**What counts as an endorsement.** Corrections follow each source's own
definition. Sources record public statements of support short of a formal
endorsement, e.g. governors urging George W. Bush to run in February 1999;
these rows are kept as coded. A row is corrected only when the evidence shows
no public statement of support was made (e.g. a report that an endorser was
"expected to support" a candidate), or that it was made on a different date.

**Scope.** For version 1, corrections are needed only for in-scope rows
(governors, U.S. senators and U.S. representatives). Source errors noted for
other endorsers are left uncorrected until the scope is extended.

**Unattributed endorsers.** Source 1 codes three unnamed North Carolina U.S.
representatives endorsing Dole on 1995-06-02 (`party_decides:2487`, endorser
"Unknown", count 3), separately from Coble and Burr; Source 2 copied the row
(`fivethirtyeight:1229`). A Congressional Quarterly report counts three House
members from the state among Dole's backers without naming them, and searches
did not identify them. Instead of dropping the row, each endorser gets an ID
(`U00001`–`U00003`) in `data/lookups/reference/unattributed_endorsers.csv`,
and the row is split at Match into three rows with count 1. They count toward
candidate-level totals, but endorser-level fields that need a named person
(e.g. ideology) are not available for them.



