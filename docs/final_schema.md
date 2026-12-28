# Final Dataset Schema

**Unit of observation:** One row per individual endorsement event, i.e., one endorser (individual
or group) endorsing one candidate in one contest.

**Scope:** Democratic and Republican presidential nomination contests. Rows for other parties'
contests are dropped during cleaning. Endorsements made after a nomination was settled
(including cross-party endorsements) are kept and flagged with `post_primary`.

**Endorser scope (version 1):** Endorsements by sitting governors, U.S. senators and U.S.
representatives, including non-voting delegates to the U.S. House and governors of U.S. territories. An endorser is classified by
the office held on the date of the endorsement. Officeholders-elect who won a November general
election and endorsed before taking office the next January are included, classified by the office
they won. Former officeholders, candidates who have not yet won, and party officials are excluded. Rows for other endorsers remain in the raw
and reviewed source files and are removed when each source is scoped (`data/05_scoped/`, with the rows left out in `<source>_excluded.csv`); later versions will extend the scope.
See Open Harmonization Decisions (Endorser scope) for the rules and the reasons.

This schema is the structure of the final dataset. Sources 1–4 reach it in
stages, and each stage adds the fields it can fill. Source 5 (hand-collected
endorsements) is entered in the schema's formats and joins at final clean:

| Stage | Output | Fields added or filled |
| --- | --- | --- |
| Standardize | `data/04_standardized/` | Fields the source supplies, in common formats (`contest_id`, `year`, `party`, `endorsee`, `endorser`, `endorser_description`, `endorser_state`, `district`, `date`, `date_precision`, `record_type`, `source_dataset`, `endorsement_evidence`, supplementary fields; `weight` for Source 1), plus `source_row_key` and `src_` columns |
| Define scope | `data/05_scoped/` | No new fields; keeps in-scope rows (the rest go to `<source>_excluded.csv`); rows the rules classify wrongly are set in `scope_overrides.csv` (Sources 1 and 4) |
| Corrections | `data/06_corrected/` | No new fields; values corrected from `corrections_<source>.csv` |
| Match | `data/07_matched/` | `endorser_id`, `endorser_type`, and the working field `match_method` (`"auto"` or `"review"`); a row recording several unnamed endorsers is split into one row per `U#####` ID |
| Final clean | `data/08_source_final/` | `endorser` set to the roster's standardized name (source name in `src_endorser_raw`); `district` from the roster term; blank `endorser_state` and `endorser_description` filled from it; `endorser_region` and `home_state_endorsement` from the reference tables (a source's own values kept as `src_` columns); roster delegates' `endorser_description` set to "Delegate to Congress"; one row per endorsement within a source (Sources 2 and 4; dropped rows listed in `src_duplicate_rows`); `previous_endorsee` and `switch_type` coded; `match_method` dropped. Source 5: entered values checked against the roster |
| Merge | `data/09_merged/` | `also_in_sources` and `notes`; blank `endorsement_evidence`, `weight`, `endorser_ideology` and `ideological_distance` filled from the rows not kept; `previous_endorsee` and `switch_type` recoded from the merged rows; `src_` columns dropped |
| Merged final clean | `data/10_final/` | `weight` and `weight_category` (Appendix B, the same rule for every source); `post_primary`; `endorser_party`; `endorser_nominate` and `endorser_nokken_poole` (Voteview); `endorser_cfscore` (DIME); `endorsee_cfscore` and `endorsee_nominate`; `endorsement_id`; columns in the schema's order; `data/lookups/reference/endorser_ids.csv` written |

Intermediate files carry only the fields their stage has filled, not empty
placeholders for later ones. Columns prefixed `src_` keep source-specific
detail for later steps and are not part of the final dataset. In the final
dataset, core fields are filled for every row; supplementary fields only where
a source supports them.

---

## Core Fields (required from every source)

These are the minimum fields needed for any source — including manually collected data — to
be usable in the final dataset.

| Field | Type | Description | Notes |
| --- | --- | --- | --- |
| `endorsement_id` | integer | Unique ID for each row in the final dataset | Assigned last, at the merged final clean, after a fixed sort (`contest_id`, `date` with undated rows last, `endorsee`, `endorser`, `source_row_key`), so IDs are reproducible when the pipeline is re-run. Not present in intermediate files, which identify rows by `source_row_key` |
| `contest_id` | string | Standardized contest code, e.g. `"2004D"` | Source 1 & 2 already use this format; confirm new sources match. Only `D` and `R` contests are kept |
| `year` | integer | Election year | Derive from `contest_id` if not given directly |
| `party` | string | `"D"` or `"R"` | Derive from `contest_id` if not given directly. Rows for other parties (e.g. Ballotpedia's `2012L`, `2016L`) are dropped. Kept as a string code rather than a number, so it needs no lookup and matches `contest_id`; Source 1's numeric party code stays in a `src_` column |
| `endorsee` | string | Candidate being endorsed | Standardize name format (e.g., full name, consistent capitalization) across sources |
| `endorser` | string | Name of the person or group making the endorsement | Standardize name format. Each standardized name (with `endorser_state`, to separate people who share a name) maps to one `endorser_id` |
| `endorser_id` | string | Stable identifier for the endorser, the same across sources and contests | Bioguide ID (e.g. `S000148`) for anyone who has ever served in Congress, even when they endorsed as a governor or private citizen; a pipeline-generated ID (`E00001`, `E00002`, ...) for everyone else, including organizations and newspapers; a `U#####` ID (`U00001`, ...) for each endorser a source records without naming, listed in `data/lookups/reference/unattributed_endorsers.csv`. Assigned at Match from the officeholder roster (`officeholders.csv`); `data/lookups/reference/endorser_ids.csv` (one row per ID) is built later from the IDs assigned. Never `NA` |
| `endorser_description` | string | Describes the endorser's office or role on the date of the endorsement. An endorser whose office changes later in the contest keeps the description, and the weight, that applied when they endorsed; the change creates no new row. | Version 1 values: `"Governor"`, `"U.S. Senator"`, `"U.S. Representative"`, `"Delegate to Congress"`, set at final clean: Source 1's text is recoded from `endorser_type` and the roster (its own text, which names leadership roles used for `weight_category`, is kept in `src_endorser_description`); Sources 2–4 keep the description they give, with blanks filled from the roster; in every source, roster delegates are "Delegate to Congress". Exception (Decision 2026-12-23): 30 rows from Ballotpedia's 2016 page keep the page's job title or table title (e.g. "Governor of Maine", "Former presidential candidate", and "Vice President of the United States" for Mike Pence's May 2016 endorsement as governor); `endorser_type` gives the office held on the date. Not every endorser holds elected office in later versions. Categorized in `endorser_type` |
| `endorser_type` | string | Office held by the endorser on the date of the endorsement | Assigned at Match from the officeholder roster; `endorser_description` serves as a cross-check. Version 1 values: `"governor"`, `"us_senator"`, `"us_representative"` (non-voting delegates are coded `"us_representative"`; `endorser_description` records that they are delegates). Reserved for later versions: `"other_official"`, `"organization"`, `"labor_union"`, `"newspaper"`, `"other"` |
| `endorser_party` | string | Endorser's party on the date of the endorsement | Set at the merged final clean from the officeholder roster: the party of the term in force on the date (for an officeholder-elect, the term won; for an undated row, the term during the endorsee's candidacy). Values: `"Democrat"`, `"Republican"`, `"Independent"`. New York's Democrat-Liberal fusion line and Puerto Rico's Popular Democrat and New Progressive delegates, who caucused with House Democrats, are `"Democrat"`. The 3 unattributed endorsers are coded Republican by inference: they endorsed Bob Dole in the 1996 Republican contest, and the source does not state their party. Never missing. |
| `endorser_state` | string | State associated with the endorser | Standardize to uppercase 2-letter postal code |
| `district` | numeric | District of the endorser | At-large districts coded as `0` |
| `date` | date | Date of the endorsement | Standardize to ISO format (`YYYY-MM-DD`). Month-only dates are coded as the first of the month; dates that cannot be determined are `NA`. See `date_precision` |
| `date_precision` | string | How exact `date` is | Allowed values: `"day"` (exact date), `"month"` (month known, day set to 1), `"source"` (no exact endorsement date; `date` is the publication date of the cited evidence, e.g. Ballotpedia's `source_date`; on Ballotpedia's 2016 page it is used in place of the page's month), `"none"` (`date` is `NA`). A month-only date agrees with any date in its month when sources are merged |
| `post_primary` | boolean, nullable | Whether the endorsement was made after the contest's nomination was settled | Set at the merged final clean from `settlement_date` in `contests.csv`. Dated rows: `TRUE` if `date` is after the settlement date, `FALSE` otherwise; source labels are not used. Undated rows, and month-only dates in the month of the settlement date: the source's label (Democracy in Action's post-primary flag; Ballotpedia's `stage`, or a "General endorsements" or "primary endorsements" section) gives `TRUE` (general) or `FALSE` (primary). With no label: `FALSE` when the endorsee left the race on or before the settlement date (`exit_date` in `candidates.csv`), otherwise `NA` (no rows) |
| `weight` | numeric | Endorsement weight, 0.1–0.9, using the Party Decides weighting system (Cohen et al. codebook, Appendix B) | Assigned at the merged final clean by the same rule for every source, Source 1 included: Governor 0.8, Senate leader 0.8, Senator 0.6, House leader 0.6, Members of Congress 0.4, Non-voting delegate to Congress 0.2. A leader post counts when `congressional_leaders.csv` has the endorser in it on the endorsement date. Where Source 1's own `Weight` differs, it is recorded in `notes` (22 rows). Named-individual exceptions and "Former" weights are not used (former officeholders are outside version 1); Source 1's `Adjusted weight` and Source 2's `points` are not used |
| `weight_category` | string | The Appendix B category used to assign `weight`, e.g. `"Governor"`, `"Senate leader"` | Records how each weight was chosen, so assignments can be checked and corrected. Finer than `endorser_type`: it also distinguishes leadership positions (e.g. a Senate Majority Leader has `endorser_type = "us_senator"` and `weight_category = "Senate leader"`). Values, in Appendix B's names: `"Governor"`, `"Senate leader"`, `"Senator"`, `"House leader"`, `"Members of Congress"`, `"Non-voting delegate to Congress"` |
| `record_type` | string | `"endorsement"` or `"withdrawal"` | Each row records something an endorser did. `"endorsement"`: a public declaration of support. `"withdrawal"`: a public withdrawal of support reported by a source (e.g. AFSCME withdrawing its endorsement of Dean, 2004-02-07, while he was still running). Support that lapses because a candidate leaves the race is not a row; switches are recorded on the new endorsement (`previous_endorsee`, `switch_type`). Source 2's negative-count rows are classified at its final clean (see Open Decisions); one is kept as a withdrawal (Johanns–Quayle, 1999-05-07) |
| `previous_endorsee` | string, nullable | For an `"endorsement"` row, the candidate the same endorser endorsed most recently before it in the same contest | Coded at each source's final clean from the endorser's endorsements (same `endorser_id`, same `contest_id`) in order: by date; on the same day, the candidate who left the race first comes first (`exit_date` in `candidates.csv`; the nominee leaves last); when a row is undated, by exit date alone. Switches a source states (Source 3 `src_switch_direction`) are checked against this order, not used in its place. `NA` for an endorser's first endorsement in a contest, when the latest earlier row names the same candidate, and for unattributed endorsers (`U#####`). After the merge, every switch is recoded from the merged rows in the same order (see Withdrawals and switches, Update 2026-12-23) |
| `switch_type` | string, nullable | How the endorser came to switch, for rows with a `previous_endorsee` | Checked in this order: `"after_withdrawal"` if a kept `"withdrawal"` row by the same endorser for the previous endorsee falls between the two endorsements; `"after_exit"` if this endorsement is dated on or after the previous endorsee's `exit_date` (`candidates.csv`), has a month-only date in the month of that exit, is undated (ordered after the previous endorsee by exit date), or the previous endorsee never entered the race (`declared = FALSE`); `"defection"` otherwise, including a switch away from the eventual nominee. `NA` when there is no `previous_endorsee` |
| `source_dataset` | string | Which raw source this row originated from (`"Cohen et al. 2008"`, `"FiveThirtyEight"`, `"Democracy in Action"`, `"Ballotpedia"` or `"Hand-collected"`) | Essential for provenance. When an endorsement appears in several sources, this is the source of the row kept (see Source Precedence) |
| `source_row_key` | string | Identifies the row in its source file, as `"<source or file>:<row>"`, e.g. `"party_decides:4372"`, `"fivethirtyeight:1200"`, `"dia_2008_officials:46"`, `"hand_collected:1"` | Assigned at standardizing (Source 5: from the `row_id` entered) and kept in the final dataset for provenance. A row split at Match into unattributed endorsers gets one key per endorser, `"<key>-1"`, `"<key>-2"`, ... (e.g. `"party_decides:2487-1"`). When duplicates are merged, it is the key of the row kept. The per-source corrections files (`corrections_<source>.csv`) identify rows by this key (their `source_row_key` column) |
| `also_in_sources` | string, nullable | Other sources that list the same endorsement, separated by `"; "` | Filled during de-duplication; `NA` if only one source lists it |
| `endorsement_evidence` | string (URL or citation) | Citation or link to the original public evidence of the endorsement — e.g., a news article or press release announcing it | Distinct from `source_dataset`; Source 2: the citation in its source column, which may name a dataset rather than an article. |

---

## Supplementary Fields (populate where available; NA otherwise)

These carry extra detail that only some sources provide. Keeping them separate from the core spine
means the dataset doesn't force other sources to fabricate values they don't have.

| Field | Type | Description | Notes |
| --- | --- | --- | --- |
| `count` | numeric | Raw count measure | Source 1 (`Count`/`Adjusted count`), Source 2 (`count`) |
| `endorser_region` | string | Region of endorser's state | From the `region` column of `state_codes.csv`, set at final clean for every source; Source 1's own `Region` is kept in `src_endorser_region` |
| `endorser_ideology` | numeric | Ideological extremity of the endorser within their party (Cohen et al.) | Source 1 only, carried over as given. Party-relative (1 = strong ideologue, 0 = party mainstream, −1 = moderate), so not comparable with `endorser_nominate`; difficult to measure for non-elected officials |
| `ideological_distance` | numeric | Distance between endorser and endorsee ideology (Cohen et al.) | Source 1 only: absolute difference between its endorser and candidate ratings |
| `endorser_nominate` | numeric | DW-NOMINATE first dimension of the endorser, one score per career | Set at the merged final clean from Voteview's `nominate_dim1`, joined on `endorser_id` (Bioguide), chamber and Congress. Senators, representatives and delegates only; `NA` for governors, including those who served in Congress at another time |
| `endorser_nokken_poole` | numeric | Nokken–Poole first dimension of the endorser, for the Congress of the endorsement | Set with `endorser_nominate`, from `nokken_poole_dim1` |
| `endorser_cfscore` | numeric | Career CFscore of the endorser, from campaign donations | Set at the merged final clean from `dime_cfscores.csv`, joined on `endorser_id`. One score per person, for governors and members of Congress; `NA` when DIME has no usable record |
| `endorsee_cfscore` | numeric | Career CFscore of the endorsee, from campaign donations | Set at the merged final clean from `candidate_scores.csv`, joined on `contest_id` and `endorsee`. Same scale as `endorser_cfscore`; `NA` when DIME has no usable record |
| `endorsee_nominate` | numeric | DW-NOMINATE first dimension of the endorsee | Set with `endorsee_cfscore`. Same scale as `endorser_nominate`; `NA` for candidates who never served in Congress, including presidents |
| `home_state_endorsement` | boolean | Whether endorser is from endorsee's home state | `TRUE` when `endorser_state` is the endorsee's `home_state` in `candidates.csv`; set at final clean for every source; Source 1's own value is kept in `src_home_state_endorsement` |
| `date_raw` | string | Date as written in the source, before parsing | Real dates as `YYYY-MM-DD`; text kept as written (e.g. Source 1 "pre-October 22nd") |
| `notes` | string, nullable | Details from other sources that the merged row does not otherwise keep | Set at the merge; parts separated by `" \| "`: source footnotes from `data/lookups/crosswalks/merge_notes.csv` (`"<source> footnote: ..."`, or a comment on how the endorsement was coded), then, for each overlapping row not kept, its date and evidence where they differ from the kept row's (`"<source> (<source_row_key>): date YYYY-MM-DD; evidence <link>"`). `NA` when neither applies |

---

## Reference Tables (`data/lookups/reference/`)

Facts about contests, candidates, endorsers and officeholders that the
endorsement sources do not provide. Each table is a CSV, so it can be edited
in Excel and its changes reviewed in Git. These tables are released with the
final dataset and documented in this section.

| Table | One row per | Key | Fields | Status |
| --- | --- | --- | --- | --- |
| `contests.csv` | contest | `contest_id` | `contest_id`, `nominee`, `first_contest_date`, `first_contest`, `delegate_majority_date`, `last_rival`, `last_rival_exit_date`, `settlement_date`, `convention_start`, `convention_end`, `first_contest_source`, `delegate_majority_source`, `rivals_source`, `notes` | done (21 contests) |
| `candidates.csv` | candidate × contest | `contest_id` + `candidate` | `contest_id`, `candidate`, `entry_date`, `exit_date`, `home_state`, `declared`, `date_source`, `notes` | done (173 rows: 156 declared candidates, 17 who never entered) |
| `candidate_scores.csv` | candidate × contest | `contest_id` + `candidate` | `contest_id`, `candidate`, `endorser_id` (the roster's ID, where they have one), `bonica_rid` (DIME's ID), `dime_name`, `cfscore`, `num_donors`, `first_cycle`, `last_cycle`, `nominate` | done (173 rows: 161 with a CFscore, 116 with a NOMINATE score); written by `scripts/lookups/make_candidate_scores.R` |
| `congressional_leaders.csv` | person × leadership post × term | `endorser_id` + `post` + `start_date` | `endorser_id`, `name`, `chamber`, `post`, `start_date`, `end_date`, `source` | done (148 rows, 112 people) |
| `dime_cfscores.csv` | endorser with a CFscore | `endorser_id` | `endorser_id`, `endorser`, `bonica_rid` (DIME's ID), `dime_name`, `matched_by` (`"crosswalk"` or `"icpsr"`), `cfscore`, `num_donors`, `first_cycle`, `last_cycle` | done (1,824 of 1,950 named endorsers); written by `scripts/lookups/make_dime_cfscores.R` |
| `endorser_ids.csv` | endorser | `endorser_id` | `endorser_id`, `endorser` (standardized name), `endorser_state`, `id_source` (`"bioguide"`, `"generated"` or `"unattributed"`) | done (1,953: 1,713 Bioguide, 237 generated, 3 unattributed); written by the merged final clean |
| `officeholders.csv` | person × office × term | `endorser_id` + `office` + `start_date` | see `officeholders.csv` columns below | done (14,676 rows: Congress and governors, 1969–2024, and six territorial governors) |
| `unattributed_endorsers.csv` | unattributed endorser × source row | `endorser_id` + `source_row_key` | `endorser_id`, `source_row_key`, `endorser_type`, `state`, `party`, `contest_id`, `note` | done (6 rows: U00001–U00003 for `party_decides:2487` and `fivethirtyeight:1229`) |
| `state_codes.csv` | way of writing a state | `state_raw` | `state_raw`, `state_code`, `state_name`, `note` | done (56 postal codes + source variants) |

`contests.csv` columns:
- `delegate_majority_date`: the date the nominee had a majority of delegates
  (blank or the nominating vote when no one had one before the convention).
- `last_rival_exit_date`: exit date of the last declared rival to leave;
  blank when a rival stayed in until the convention.
- `settlement_date`: the earlier of `delegate_majority_date` and
  `last_rival_exit_date`; `post_primary` is `TRUE` after it.
- `convention_start`, `convention_end`: dates of the party's convention.
- `*_source`: citations for the dates; `notes`: how each date was chosen.

`congressional_leaders.csv` posts: Senate Democratic and Republican leaders
and whips; Speaker; House Democratic and Republican leaders and whips; DCCC
and NRCC chairs; CBC chair. Deputy whips are not included. Dates follow the
roster's convention (`start_date <= date < end_date`).

`candidates.csv` columns:
- `declared`: TRUE if the person formally entered the race; FALSE if sources
  record endorsements of someone who never ran (e.g. Mario Cuomo, 1988D).
- `entry_date`: date of the formal announcement of candidacy (YYYY-MM-DD).
  When a candidate campaigned through an exploratory committee and never made
  a separate formal announcement, the date the committee was announced or
  filed, with a note in `notes`. Blank if `declared` is FALSE.
- `exit_date`: date the candidate withdrew or suspended the campaign. For a
  candidate who stayed in until the convention, the date of withdrawal or
  concession there. Blank for the nominee, and if `declared` is FALSE.
- `home_state`: postal code of the state the candidate represented or lived
  in during the campaign.
- `date_source`: citation or URL for `entry_date` and `exit_date`.
- `notes`: anything a user of the table should know.

`officeholders.csv` columns (one row per person, office and continuous term;
a term is split where the person changed party during it):
- `endorser_id`: Bioguide ID for anyone who has served in Congress, including
  governors who served there before or after; a generated `E#####` ID for
  other governors. Source rows get these IDs at Match (`scripts/06_match/`);
  the provisional IDs in `endorser_names.csv` are not used.
- `standardized_name`: the name the person is known by (e.g. "Newt Gingrich",
  not "Newton Leroy Gingrich"), the same on every row of a person. Members of
  Congress: the title of their Wikipedia article (congress-legislators
  `id.wikipedia`), without disambiguators; governors who never served in
  Congress: the name on Wikipedia's list of governors of the state. Accents are
  kept; a suffix is kept where the name uses it, so a father and son with the
  same name stay apart. Set by `scripts/lookups/add_standardized_names.R` from
  `data/lookups/crosswalks/standardized_names.csv`.
- `full_name`, `first_name`, `middle_name`, `last_name`, `suffix`, `nickname`:
  name parts used for matching endorsers to the roster.
- `office`: `governor`, `us_senator` or `us_representative`.
- `delegate`: `TRUE` for non-voting delegates and resident commissioners to the
  U.S. House (DC, PR, GU, VI, AS, MP); coded `us_representative`.
- `state`, `district` (House only; at-large seats and delegates `0`),
  `senate_class` (Senate only).
- `party`: Congress as written in the source; governors reduced to
  `Democrat`, `Republican`, `Independent` or `Other` (state affiliates such as
  Minnesota's DFL count as `Democrat`). The final dataset's `endorser_party`
  is coded from it (`Democrat`, `Republican` or `Independent`).
- `start_date`, `end_date`: an officeholder is in office on a date when
  `start_date <= date < end_date`, so a changeover date belongs to the
  incoming officeholder. A blank `end_date` (governors only) means still in
  office at the end of 2024.
- `how_started`: `appointment` or `special-election` (Congress, where the
  source says), `acting` (acting governors).
- `source`: URL of the source for the row.
- `dates_exact`: `FALSE` where the dates are known to be imprecise (see
  `docs/data_sources.md`, Officeholder Roster).

Acting governors are included, including those who acted while the governor
remained in office (e.g. during an impeachment trial or illness), so a state
can have a governor and an acting governor on the same date. Governors of
U.S. territories are listed only for the six who endorse in a source (Pedro
Rosselló, Luis Fortuño and Alejandro García Padilla, Puerto Rico; Togiola
Tulafono, American Samoa; Benigno Fitial, Northern Mariana Islands; Eddie Baza
Calvo, Guam; added 2026-12-23), so the roster cannot count territorial
governors who did not endorse.

Relationships to the final dataset:
- Every `contest_id` in the final dataset exists in `contests.csv`.
- Every `endorsee` + `contest_id` exists in `candidates.csv`.
- Every `endorser_id` exists in `endorser_ids.csv`, and each ID has exactly one standardized name.
- Every endorser in the final dataset is in office on the endorsement date according to
  `officeholders.csv`, in the row's state. Unattributed endorsers (`U#####`) are the
  exception: their office, state and party come from `unattributed_endorsers.csv`. The roster lists every state governor, U.S. senator, U.S. representative and
  non-voting delegate in office from 1969 to 2024, so it also identifies officeholders who did not
  endorse.
- `post_primary` is derived from `contests.settlement_date` (and `candidates.exit_date` for undated rows with no label); `home_state_endorsement`
  is derived from `candidates.home_state` at final clean.
- `endorser_party` is derived from `officeholders.party`, from the term in force on
  the endorsement date, at the merged final clean; for unattributed endorsers, from
  `unattributed_endorsers.party`.

`state_codes.csv` is a reference table independent of the sources: the 56
postal codes (50 states, DC and five territories) with their names, plus the
other ways sources write a state (e.g. `GUAM`, `USVI`). Cleaning scripts check
every source's states against it and stop on a value it does not list.

The pipeline's working lookups (`candidate_ids.csv`, `candidate_names.csv`, `dime_ids.csv`, `nicknames.csv`, `tpd_weights.csv`,
`corrections_<source>.csv`, and the review files `scope_<source>_*_review.csv` and
`match_<source>_review.csv`) are stored in `data/lookups/crosswalks/`. They translate
source values into standard ones, and are not reference tables.
---

## Source Precedence

When the same endorsement (same `endorser_id`, `endorsee` and `contest_id`) appears in more than one
source, one row is kept, chosen in this order:

1. The row with the most exact date (`date_precision`: `day` > `month` > `source` > `none`).
2. If tied, the row with more endorser detail (`endorser_state`, `district`, `endorser_description`
   filled).
3. If still tied, the source listed first: Source 1 (Cohen et al.), Source 2 (FiveThirtyEight),
   Source 3 (Democracy in Action), Source 4 (Ballotpedia), Source 5 (hand-collected).

The other sources are recorded in `also_in_sources`. This rule also applies to the 1980–2004
overlap between Sources 1 and 2.

Two rows of one endorser for one candidate are separate endorsements when
the endorser endorsed another candidate between them (Marsha Blackburn,
2008R: Romney, then Thompson, then Romney again).

**Date conflicts.** When overlapping rows give different dates, the choice
is made in `data/lookups/crosswalks/merge_date_review.csv` (Excel): one line
per conflict, with each source's date and evidence, the row the rule keeps,
and the decision (`keep_source`, `note`). Decision (2026-12-23): keep the
date of the source that gives evidence for it; where several do, the date
the evidence supports (checked in Nexis Uni). Dates and evidence of the
rows not kept are recorded in `notes`. A month-only date agrees with any date
in its month (e.g. Ballotpedia's "June 2015" and Democracy in Action's
2015-06-12), so such a pair is not a conflict and adds no note (Decision
2026-12-23).

---

## Open Harmonization Decisions

These need to be settled before/during the cleaning scripts, and are 
tracked here so they don't get lost:

- [x] **Endorser scope**: which endorser types does the dataset cover?
      - **Decision (2026-12-07):** Version 1 covers sitting governors, U.S.
        senators and U.S. representatives only. This replaces the earlier
        plan to build the dataset with every endorser type and choose the
        analysis sample later.
      - **Reasons:** Recent endorsement trackers (FiveThirtyEight, Democracy
        in Action) record endorsements by these officeholders most
        consistently. Coverage of other endorsers (state and local officials,
        newspapers, organizations, individuals) varies across sources and
        election years, so combining them would produce changes over time
        that reflect source coverage rather than endorsement behavior, and
        extending that coverage to recent contests requires substantial new
        data collection. The dataset's first use is dissertation research
        that relies most directly on major officeholders.
      - **Rules:** (1) An endorser is classified by the office held on the
        date of the endorsement; an endorser who changes office during a
        contest is classified separately for each endorsement (e.g. Roger
        Wicker, 2008R: endorsed Fred Thompson as a U.S. representative in
        September 2007 and John McCain as a U.S. senator in 2008, after his
        appointment to the Senate on 2007-12-31).
        (2) Non-voting delegates to the U.S. House and governors of U.S.
        territories are included (territorial governors: Decision
        2026-12-23; previously excluded).
        (3) Former officeholders are excluded. (4) Officeholders-elect are
        included from the November general election they won until they
        take office the next January, classified by the office won
        (Decision 2026-12-14; previously excluded). Candidates who have not
        yet won, and winners of special elections before they take office,
        are excluded (e.g. Doug Burgum's 2016 endorsement of Trump, made
        as a candidate for governor). (5) Party officials (e.g.
        national or state party chairs) are excluded unless they also hold
        one of the three offices.
      - **Out-of-scope rows** stay in the raw and reviewed source files, so
        later versions can extend the scope without repeating extraction or
        review.
- [x] **Weight/count comparability**: Source 1 and Source 2 use different 
      scales for endorsement "weight." Decide whether to (a) keep both as 
      raw, source-specific values and avoid direct comparison, or (b) 
      develop a normalized/standardized weight for cross-source analysis.
      - **Decision (2026-10-16):** Neither. The final dataset has one
        `weight` field using the Party Decides weighting system (codebook
        Appendix B), applied to every source. Source 1's `Weight` is used as
        given; Source 2's `points` are dropped, and Sources 2–4 are weighted
        by the Appendix B rules. `Adjusted weight` is not carried over;
        `count` is kept, so it can be recomputed if needed.
- [x] **Applying Appendix B to Sources 2–4**: write the rules for assigning
      weights where Appendix B is silent or ambiguous, in a lookup table
      (e.g. `data/lookups/crosswalks/tpd_weights.csv`, transcribed from Appendix B).
      Cases to cover for version 1: the weight for non-voting delegates to
      the U.S. House; whether leadership weights (Senate leader 0.8, House
      leader 0.6) apply by position at the time of endorsement; and whether
      named exceptions are extended to comparable post-2004 figures or left
      at the category weight. Deferred until the scope is extended: endorser
      types not in Appendix B (e.g. online groups, super PACs) and how
      "Former" is detected from descriptions. Check the rules by re-deriving Source 1's own `Weight` values
      from its `Description` and comparing. Source 2 rows can receive only the 
      basic category weights (representative, senator, governor); it records no 
      former officeholders or leadership roles.
      - **Decision (2026-12-23):** One rule for every source, applied at the
        merged final clean (see `weight` in Core Fields). Delegates get
        Appendix B's 0.2. Leadership weights apply by the post held on the
        endorsement date, from `congressional_leaders.csv` (floor leaders,
        whips, the Speaker, DCCC, NRCC and CBC chairs; not deputy whips);
        an undated row uses its evidence link's date, else the post must
        cover the endorsee's whole candidacy in the contest window. Named
        exceptions are not extended past 2004. Source 1's weights are
        recomputed by the same rule; its own weight is recorded in `notes`
        where it differs (22 rows).
- [x] **1980-2004 merge policy**: Per prior documentation, Source 1 is 
      likely sufficient alone for 1980-2004; confirm this holds once 
      `endorser_description` is populated for Source 1, then decide whether 
      Source 2's overlapping rows are excluded entirely or retained as a 
      validation check.
      - **Decision (2026-10-16):** Neither. Overlapping rows are merged under
        the Source Precedence rule like any other overlap. Matching rows
        collapse into one, with the other source in `also_in_sources`; Source
        2 rows with no Source 1 match are kept.
- [x] **`endorser_description` categorization for cross-source comparability**: since this field is free text rather than structured, decide whether a derived categorical field (e.g., isolating Governors/Senators/Representatives) is needed to compare against Source 2's narrower scope, and if so, how to parse it out of Source 1's `Description` and Source 2's `description` text consistently.
      - **Decision (2026-10-16):** Add `endorser_type` with controlled values
        (see Core Fields). Parsing rules are written in the cleaning scripts.
- [x] **Withdrawals and switches**: sources record them differently (Source 1:
      a second endorsement row; Source 2: a negative-count row plus a new
      endorsement; Source 3: `switch_direction`/`switch_candidate`; Source 4:
      none stated).
      - **Decision (2026-12-04):** Event model. A row is something an endorser
        did: `record_type` is `"endorsement"` or `"withdrawal"` (renamed from
        `"retraction"`); a withdrawal is a public act reported by a source.
        No rows are created for support that lapses when a candidate leaves
        the race. Switches are derived the same way for every source and
        recorded on the new endorsement in `previous_endorsee` and
        `switch_type` (`"after_withdrawal"`, `"after_exit"`, `"defection"`).
        Source 2's negative-count rows are classified after the sources are merged: rows that
        record a switch (an endorsement of another candidate by the same
        endorser on or after the same date) are folded into
        `previous_endorsee` and not kept; standalone rows dated before the
        candidate's exit are kept as `"withdrawal"` after checking.
      - **Update (2026-12-23):** Switches are coded at each source's final
        clean, one script per source, rather than after the merge. Source
        2's negative-count rows are classified there: 398 dated the same
        day as the endorser's endorsement of another candidate are dropped
        (the switch is on that endorsement), the one dated on the
        candidate's exit day (Wicker–Thompson) is dropped as a lapse, and
        Johanns–Quayle (before Quayle's exit) is kept as a withdrawal.
        Same-day endorsements of two candidates (Leavitt, Ehrlich) are
        ordered by exit date. Rows with an undated endorsement are ordered
        by exit date: the candidate who left first was endorsed first.
        A switch away from a candidate who never entered the race is
        `"after_exit"`. Simultaneous support is not a separate
        `switch_type`; it is `"defection"`. Switches a source states are
        checked against the date order, which is kept. After the merge,
        every switch is recoded from the merged rows in the same order.
        This replaces a source's coding where the merged rows differ
        (Johanns: a Source 2 withdrawal on a row kept from Source 1;
        Blackburn: a second Romney endorsement from Source 3) and adds
        the 25 switches split across sources.
- [x] **Does Source 1 include retractions at all?**
      - **Decision (2026-12-01):** No. Source 1 has no negative counts and no
        description mentions a withdrawal; every row is coded
        `record_type = "endorsement"`.
- [x] **Coding at-large districts:** At-large districts are coded as `0`
- [x] **General-election endorsements**: keep or exclude endorsements made
      after the nomination was settled?
      - **Decision (2026-10-16):** Keep and flag with `post_primary`.
        Rationale: the choice can be reversed at analysis time by filtering.
- [x] **Settlement date for each contest**: define the date after which an
      endorsement counts as `post_primary` (e.g. the date the nominee
      clinched a delegate majority, or the last rival's withdrawal), and
      record it per contest in a lookup table.
      - **Decision (2026-12-23):** The earlier of the date the nominee had a
        delegate majority and the exit date of the last declared rival
        (whether or not anyone endorsed the rival), in `contests.csv`.
        Dated rows are flagged by date alone; undated rows by the source's
        label. A month-only date in the settlement month is treated as
        undated (the 1st of May 2016 is before 2016R's settlement on May 4).
        **Added 2026-12-28:** with no label, `FALSE` when the endorsee left
        the race on or before the settlement date.
- [x] **Non-major-party contests**: keep or drop Ballotpedia's `2012L` and
      `2016L` rows (13 rows)?
      - **Decision (2026-10-16):** Drop. `party` stays `"D"` or `"R"`. The
        2016 page adds 21 more (`2016L` 20, `2016G` 1), also dropped.
- [x] **Cross-party endorsements** (e.g. Republicans endorsing Biden in 2020):
      - **Decision (2026-10-16):** Treated like general-election endorsements:
        kept, flagged with `post_primary = TRUE`.
- [x] **Dates that are not exact days** (month-only, `?`, blank, text):
      - **Decision (2026-10-16):** Month-only dates become the first of the
        month; undeterminable dates become `NA`. Add `date_precision`.
- [x] **Ballotpedia list items with no endorsement date**: may the cited
      article's date (`source_date`) stand in?
      - **Decision (2026-10-16):** Yes, with `date_precision = "source"`.
      - **Update (2026-12-23):** On the 2016 page, which gives months only,
        the article's date (from its URL) is used in place of the page's
        month wherever there is one, including the six rows where its month
        differs; the page's month is kept in `date_raw`.
- [x] **Overlapping sources**: which row is kept when several sources list
      the same endorsement?
      - **Decision (2026-10-16):** Most detailed row; see Source Precedence.
- [x] **Source 2 rows in the published dataset**: the FiveThirtyEight raw
      file cannot be redistributed.
      - **Decision (2026-10-16):** Include Source 2 rows in the final dataset.
        The README states that the raw file is available on request from
        FiveThirtyEight, so replicators know the cleaning step for Source 2
        cannot be re-run from the public repo alone.
- [x] **Stable endorser identifier**: how to identify the same endorser
      across sources and contests when name spellings differ?
      - **Decision (2026-11-09):** Add `endorser_id` (see Core Fields):
        Bioguide ID for anyone who has served in Congress, a generated
        `E#####` ID for all others, assigned through
        `data/lookups/reference/endorser_ids.csv`. Matching in de-duplication and
        `previous_endorsee` uses `endorser_id`, not the name.
      - **Update (2026-12-14):** IDs are assigned at Match from
        `officeholders.csv`; `endorser_ids.csv` is built later from the IDs
        assigned. Endorsers a source records without naming get `U#####` IDs
        (`unattributed_endorsers.csv`).
- [x] **Officeholder roster design**
      - **Decision (2026-12-11):** One row per person × office × term with
        start and end dates, rather than one row per officeholder × contest,
        so that office changes within a contest (e.g. an appointment to the
        Senate) are recorded by date. Covers terms overlapping 1969-01-01 to
        2024-12-31. Includes non-voting delegates and acting governors;
        excludes territorial governors. Governors who never served in
        Congress get new `E#####` IDs; the IDs in `endorser_names.csv` are
        provisional and are replaced by the roster's.
      - **Update (2026-12-23):** The five territorial governors who endorse
        in a source are added (seven rows; IDs `E00381`–`E00384`, and
        Fortuño's Bioguide ID `F000452`), consistent with including
        non-voting delegates, and a sixth from the 2016 page, García Padilla
        (`E00385`). Other territorial governors are not listed.
- [x] **Endorser matching** (Match stage, `scripts/06_match/`)
      - **Decision (2026-12-14):** Its own stage after corrections, writing
        `data/07_matched/`; final clean and merge move to `08_source_final`
        and `09_merged`. Adds `endorser_id`, `endorser_type` and the working
        field `match_method`. Shared function `match_to_roster()`; one
        Excel review file per source (one line per endorser and state),
        with decisions reused across sources. A decision applies only where
        the person held office on the date (or in the window), in the row's
        state. Undated rows are tested against the contest window narrowed
        to the endorsee's candidacy. Source errors found while matching go
        to the corrections files. See `docs/data_sources.md`, Endorser
        Matching.
- [x] **Final clean** (`scripts/07_final_clean/`)
      - **Decision (2026-12-22):** One script per source, no shared
        function. Each row is tied to one roster term (the term covering
        the date; for an officeholder-elect, the term won; for an undated
        row, the terms overlapping the contest window). `endorser` becomes
        the roster's `standardized_name`. `district` comes from the
        roster term, replacing a source's district (kept in
        `src_district_raw`). Blank states and descriptions are filled
        from the term; values the source gives are kept, except Source
        1's free-text descriptions, which are recoded to the common
        labels (kept in `src_endorser_description`), and roster delegates,
        labeled "Delegate to Congress" in every source (2026-12-23). Repeated endorsements
        of one candidate by one endorser within a source are reduced to
        the earlier row (Source 2: O'Brien, Cellucci, Fitial).
        `endorser_region` and `home_state_endorsement` come from
        `state_codes.csv` and `candidates.csv`. Source 4's duplicates
        within the source are removed by the Source Precedence rule,
        with the page row preferred to the master table when tied.
        Switches are coded in each script (see Withdrawals and switches,
        Update 2026-12-23). See `docs/data_sources.md`, Final Clean.
- [x] **Merge** (`scripts/08_merge/`)
      - **Decision (2026-12-23):** One script. Overlaps are merged by the
        Source Precedence rule, with date conflicts decided in
        `merge_date_review.csv`. Blank evidence, weight and ideology
        fields of the kept row are filled from the other rows. What the
        kept row does not carry (other dates and evidence, source
        footnotes) goes in `notes`; nothing from a dropped row is lost.
        All `src_` columns are dropped (they stay in
        `data/08_source_final/`). Switches are recoded from the merged
        rows. See `docs/data_sources.md`, Merge.
- [x] **Merged final clean** (`scripts/09_final_clean/`)
      - **Decision (2026-12-23):** One script on the merged file: `weight`
        and `weight_category` for every source, `post_primary`,
        `endorser_party` (added 2026-12-23, from the roster term on the
        date), `endorsement_id`, the columns in the schema's order, and
        `endorser_ids.csv`. Writes `data/10_final/endorsements.csv`. See
        `docs/data_sources.md`, Merged Final Clean.
- [x] **Ballotpedia's 2016 page** (`bp_2016_endorsements`)
      - **Decision (2026-12-23):** Added, because the master table's 2016
        rows have no dates. All 19 tables are extracted; a cell naming two
        candidates ("Ted Cruz (primary) Donald Trump (general)") is split
        into an undated primary row and a dated general row. Its
        descriptions are not used for scope (they are table titles or the
        endorser's later office); the roster date test decides. Its rows
        are kept over their master-table copies within Source 4.
        Nominees' "qualified support" rows are dropped in review. A
        month-only switch in the month of the previous endorsee's exit is
        `"after_exit"`.
- [x] **Row identifiers and which stage fills each field**
      - **Decision (2026-12-11):** `endorsement_id` is assigned last, in
        the final dataset only. Before that, rows are identified by
        `source_row_key`, which is also kept in the final dataset.
        Intermediate files carry only the fields their stage has filled
        (see the stage table at the top). `party` stays `"D"`/`"R"`.
        Source-specific numbering, such as Source 1's contest number and
        numeric party code, stays in `src_` columns. `endorser_type` comes
        from the officeholder roster, and `weight_category` is a separate,
        finer field recording the Appendix B category behind each weight.
- [x] **Endorsements missing from every source**
      - **Decision (2026-12-27):** Added as Source 5, a file entered by hand
        with evidence for each row, rather than through the corrections
        files, which change or drop a source's rows but do not add any.
        `source_dataset` is `"Hand-collected"`. The first rows are three
        2016R endorsements found while checking other rows; see
        `docs/data_sources.md`, Source 5, for the limits this puts on
        switch counts.
- [x] **Text dates that give a bound** (Source 1: "pre-October 22nd",
      "post-October 6th"; 11 rows): keep as `NA`, record a range
      (`date_earliest`/`date_latest`), or add researched dates through a
      hand-entered lookup with citations. Check Source 2 for matches first.
      - **Resolved (2026-12-23):** Three of the 11 rows are in scope, and
        none is undated in the final dataset: Bilbray (`party_decides:5345`)
        and Leavitt (`:4644`) are dated by corrections from contemporary
        reports, and Morella (`:5346`) is dropped as not an endorsement.
        The other eight are out of scope. `date_raw` keeps the text.

---