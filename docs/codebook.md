# Codebook: Presidential Primary Endorsements by Officeholders, Version 1

**File:** `data/10_final/endorsements.csv` (UTF-8, comma-separated; 4,382 rows,
35 columns). Companion file: `data/lookups/reference/endorser_ids.csv`, one row
per endorser.

**Unit of observation:** one endorsement, or one public withdrawal of an
endorsement, by one endorser of one candidate in one presidential nomination
contest.

**Coverage:** 21 Democratic and Republican nomination contests, 1972 to 2024
(Table 1). Endorsers are sitting governors (including governors of U.S.
territories), U.S. senators, U.S. representatives and non-voting delegates to
the U.S. House, classified by the office they held on the date of the
endorsement. Officeholders-elect are included between the November general
election they won and taking office the next January, classified by the
office won. Former officeholders, candidates, party officials and other
endorsers are not included.

**Sources:** each row comes from one of five sources: Cohen, Karol, Noel and
Zaller's *The Party Decides* data (1980–2004), FiveThirtyEight's presidential
primary endorsement data (1972–2012), Democracy in Action (2004–2020),
Ballotpedia (2012–2024), and endorsements missing from those four that were
collected by hand from news reports and press releases (55 rows, 2008R, 2016D, 2016R, 2020D and 2024D). Where
several sources list the same endorsement, one row is kept and the others are
named in `also_in_sources`. Most hand-collected rows (38) come from
a check of 2016R against lists of each candidate's endorsers; other contests
have not been checked this way. The check covered endorsements made before the
2016R nomination was settled (2016-05-04). Later endorsements of Donald Trump,
which have `post_primary` `TRUE`, are only a partial sample.

**Missing values** are empty cells. The Values column below says what an empty
cell means for each variable.

---

## Variable Dictionary

| Variable | Type | Description | Values; missing |
| --- | --- | --- | --- |
| `endorsement_id` | integer | Row identifier | 1 to 4,382, assigned after sorting by `contest_id`, `date` (undated rows last), `endorsee`, `endorser` and `source_row_key`. Never missing. IDs may change between versions of the dataset; use `source_row_key` to follow a row across versions |
| `contest_id` | string | Nomination contest: election year and party | e.g. `"2016R"`. 21 contests (Table 1). Never missing |
| `year` | integer | Election year of the contest | 1972–2024. Never missing |
| `party` | string | Party of the contest (the endorsee's party) | `"D"` or `"R"`. Never missing |
| `endorsee` | string | Candidate endorsed | Full name, the same spelling in every source (e.g. "George H.W. Bush"). 144 candidate–contest pairs. Never missing |
| `endorser` | string | Endorser's name | The name the person is commonly known by, the same on every row of one person (e.g. "Newt Gingrich"). Two people can share a name; use `endorser_id` to identify a person. Never missing |
| `endorser_id` | string | Stable identifier for the endorser, the same across contests | Bioguide ID (e.g. `"S000148"`) for anyone who has served in Congress, even when endorsing as a governor; `"E#####"` for governors who never served in Congress; `"U#####"` for three North Carolina representatives a source counts without naming (1996R). 1,953 endorsers. Never missing |
| `endorser_description` | string | Endorser's office as the source describes it | `"U.S. Representative"` (3,138), `"U.S. Senator"` (756), `"Governor"` (434), `"Delegate to Congress"` (24). 30 rows from Ballotpedia's 2016 page keep the page's text, which may name a later office (e.g. "Vice President of the United States" for Mike Pence's May 2016 endorsement, made as governor of Indiana); use `endorser_type` for the office held on the date. Never missing |
| `endorser_type` | string | Office held on the date of the endorsement | `"us_representative"` (3,174, including non-voting delegates), `"us_senator"` (764), `"governor"` (444). From the officeholder roster. Never missing |
| `endorser_party` | string | Endorser's party on the date of the endorsement | `"Democrat"` (2,426), `"Republican"` (1,945), `"Independent"` (11). From the officeholder roster term in force on the date, so an endorser who changed party has the party of each endorsement's date (e.g. Joe Lieberman: Democrat in 2000, Independent in 2008). Puerto Rico's delegates (Popular Democrat, New Progressive) and New York's Democrat-Liberal line are coded Democrat. The 3 unattributed endorsers are coded Republican by inference: they endorsed Bob Dole in the 1996 Republican contest, and the source does not state their party. Never missing. |
| `endorser_state` | string | State or territory the endorser represented or governed | Two-letter postal code; includes DC, PR, GU, VI, AS and MP. Never missing |
| `district` | integer | House district | Representatives and delegates only; at-large seats and delegates are `0`. Empty for senators and governors, and for the 3 unattributed representatives |
| `date` | date | Date of the endorsement | `YYYY-MM-DD`, 1971-02-07 to 2024-09-26. How exact it is is in `date_precision`. Never missing |
| `date_precision` | string | How exact `date` is | `"day"` (3,962): the day of the endorsement. `"month"` (83): only the month is known; `date` is the 1st. `"source"` (337): `date` is the date of the article or list cited as evidence, used where no exact endorsement date is known. 169 of these (2008D and 2008R) are dated 2008-07-10, the day The Hill's list of endorsements was archived; the endorsements were made on or before it. `"none"`: no date (no rows in this version). Never missing |
| `post_primary` | boolean | Whether the endorsement came after the nomination was settled | `TRUE` (497) or `FALSE` (3,885). The settlement date is the earlier of the day the nominee won a delegate majority and the day the last rival left the race (Table 1). Dated rows are compared with it; an endorsement on the settlement date itself is `FALSE`. Undated rows, and rows with a month date in the settlement month, use the source's label as a general- or primary-election endorsement; without a label, they are `FALSE` if the endorsee left the race by the settlement date (no rows now). Never missing |
| `weight` | numeric | Endorsement weight, Party Decides weighting system (Cohen et al. codebook, Appendix B) | 0.8, 0.6, 0.4 or 0.2, by `weight_category`. Never missing |
| `weight_category` | string | Appendix B category behind `weight` | `"Governor"` 0.8 (444); `"Senate leader"` 0.8 (26): party floor leader or whip; `"Senator"` 0.6 (738); `"House leader"` 0.6 (66): Speaker, party floor leader or whip, DCCC or NRCC chair, CBC chair; `"Members of Congress"` 0.4 (3,084); `"Non-voting delegate to Congress"` 0.2 (24). Leadership posts are by the post held on the date. Never missing |
| `record_type` | string | What the row records | `"endorsement"` (4,381) or `"withdrawal"` (1: Mike Johanns withdrawing his endorsement of Dan Quayle, 1999). Support that lapses because a candidate leaves the race is not a row. Never missing |
| `previous_endorsee` | string | Candidate the same endorser endorsed most recently before this endorsement, in the same contest | Filled for 592 switches. Rows are ordered by date; undated rows, and rows on the same day, are ordered by the date each candidate left the race. Empty for an endorser's first endorsement in a contest |
| `switch_type` | string | How the endorser came to switch | `"after_exit"` (524): this endorsement is dated on or after the previous endorsee left the race (or in the same month, for a month date), is undated, or the previous endorsee never entered the race. `"defection"` (67): the previous endorsee was still in the race. `"after_withdrawal"` (1): the endorser had publicly withdrawn the earlier endorsement. Empty when `previous_endorsee` is empty |
| `source_dataset` | string | Source of the row kept | `"FiveThirtyEight"` (1,633), `"Cohen et al. 2008"` (1,375), `"Ballotpedia"` (1,091), `"Democracy in Action"` (228), `"Hand-collected"` (55). Where sources overlap, the row with the most exact date is kept, then the one with more endorser detail, then the source listed first here in source order (Cohen et al., FiveThirtyEight, Democracy in Action, Ballotpedia, hand-collected); some date conflicts were decided from the evidence. Never missing |
| `source_row_key` | string | The row's identifier in its source file | `"<source or file>:<row>"`, e.g. `"party_decides:4372"`, `"dia_2008_officials:46"`, `"bp_2016_endorsements:93"`, `"hand_collected:1"`. A source row recording several unnamed endorsers is split, with `"-1"`, `"-2"`, ... added. Never missing |
| `also_in_sources` | string | Other sources that list the same endorsement | Source names separated by `"; "`. Filled for 2,095 rows (2,034 in two sources, 61 in three). Empty when only one source lists it |
| `endorsement_evidence` | string | Link to or citation of public evidence of the endorsement (news article, press release, post) | URLs separated by `"; "` where there are several. FiveThirtyEight's citations sometimes name a dataset rather than an article. Empty for 72 rows |
| `endorser_region` | string | Region of `endorser_state` | Party Decides regions: `"South"`, `"Northeast"`, `"West"`, `"Midwest"`, `"Plains"`, `"Southwest"`; `"Own"` for Alaska, Hawaii and DC, each its own region; `"Other"` for the territories. Never missing |
| `endorser_ideology` | numeric | How ideologically extreme the endorser is within their own party (not a left–right position) | From Cohen et al. (their codebook, Appendix C), about −1.0 to 1.4. `1`: extremely liberal Democrat or extremely conservative Republican; `0`: party mainstream; `-1`: conservative Democrat or liberal Republican. Ratings by one of the authors, or, where he gave none, a value they calculated from the absolute value of NOMINATE. A Democrat and a Republican with the same value are on opposite sides. Filled for 1,332 Cohen et al. rows only; empty otherwise |
| `ideological_distance` | numeric | Distance between endorser and endorsee ideology | From Cohen et al.: the absolute difference between `endorser_ideology` and their rating of the candidate on the same scale (0 to about 1.5). Filled for 1,331 Cohen et al. rows only; empty otherwise |
| `endorser_nominate` | numeric | Endorser's left–right position in Congress: DW-NOMINATE first dimension, one score per career | From Voteview (`nominate_dim1`), −0.764 (liberal) to 0.936 (conservative). The same on every row of one person, whatever the year or chamber, except that a member who changed party has a separate score for each party. Uses votes from the whole career, including votes after the endorsement. Filled for 3,920 rows. Empty for governors (444), including those who served in Congress at another time; 15 rows of non-voting delegates Voteview never scores; and the 3 unattributed representatives |
| `endorser_nokken_poole` | numeric | Endorser's left–right position in the Congress of the endorsement: Nokken–Poole first dimension | From Voteview (`nokken_poole_dim1`), −0.995 to 0.993, on the same scale as `endorser_nominate`. Estimated from one Congress's votes, so it can change over a career but is less precise. The Congress is the one sitting on `date`; for 5 representatives-elect (2024R), the one they were elected to. Filled for 3,918 rows: the same rows as `endorser_nominate`, except two delegates' endorsements in a Congress in which Voteview did not score them (Eleanor Holmes Norton, 1999; Gregorio Sablan, 2016) |
| `endorser_cfscore` | numeric | Endorser's left–right position from campaign donations: career CFscore | From DIME 4.0 (`recipient.cfscore`), −1.161 (liberal) to 1.611 (conservative). Estimated from which donors gave to the endorser's own campaigns, so governors and members of Congress are on one scale. A different scale from NOMINATE (correlation 0.94 over both parties; 0.40 among Democrats and 0.72 among Republicans). The same on every row of one person, including a member who changed party. Uses donations from the whole career, including after the endorsement. Filled for 4,209 rows (350 of 444 by governors). Empty where DIME has no record of the endorser (130 rows, 122 of them before 1996), where its record pools them with a relative (27) or has fewer than 25 donors (13), and for the 3 unattributed representatives; the reasons are in `data/lookups/crosswalks/dime_ids.csv` |
| `endorsee_cfscore` | numeric | Endorsee's left–right position from campaign donations: career CFscore | From DIME 4.0, on the same scale as `endorser_cfscore`; −1.141 to 1.563. From the record of the presidential campaign where DIME keeps one apart, so someone who is both a candidate and an endorser can have a different score in each role. The same in every contest, except for Joe Biden: −0.588 in 1988D and 2008D, −1.006 in 2020D and 2024D. Filled for 4,303 rows; 4,173 have both CFscores. Empty for Muskie, Mills, Bentsen, Humphrey, Fred Harris, Ford, Powell and Mario Cuomo (79 rows), who have no DIME record or too few donors. **Donald Trump's score (1.563) and Biden's −1.006 are built differently:** their records include general-election donors, which are left out for eight other nominees and tend to move a score away from 0 (see Candidate Scores in `data_sources.md`) |
| `endorsee_nominate` | numeric | Endorsee's left–right position in Congress: DW-NOMINATE first dimension | From Voteview, on the same scale as `endorser_nominate`; −0.744 to 0.877. Candidates who served in Congress before or after the contest. Filled for 3,220 rows; 2,910 have both NOMINATE scores. Empty for candidates who never served in Congress (1,162 rows), including Donald Trump, George W. Bush, Ronald Reagan, Bill Clinton and Jimmy Carter: Voteview's scores for presidents come from positions they took on bills, not votes cast |
| `home_state_endorsement` | boolean | Whether `endorser_state` is the endorsee's home state | `TRUE` (542) or `FALSE` (3,840). Never missing |
| `date_raw` | string | The date as the source wrote it | Dates as `YYYY-MM-DD`; text as written (e.g. "June 2016", "Dec. 6, 2011", "pre-October 20th"). Where `date` was set from other evidence, `date_raw` keeps the source's text (for 7 rows from Ballotpedia's 2024 page this is "October 16, 2026", the date the page was saved, not a date of endorsement). Empty where the source gives no date |
| `notes` | string | Details from other sources that the row does not otherwise carry | Parts separated by `" \| "`: source footnotes and comments on how an endorsement was coded; the date and evidence of an overlapping row from another source that was not kept, where they differ (`"<source> (<source_row_key>): date YYYY-MM-DD; evidence <link>"`); Cohen et al.'s own weight where it differs from `weight`. Filled for 316 rows |

---

## Coverage Tables

**Table 1. Rows by contest**

Settlement date: the date after which `post_primary` is `TRUE`. Candidates:
the number endorsed in the dataset. Source columns count the row kept, by
`source_dataset`; "In 2+ sources" counts rows with `also_in_sources` filled.

| Contest | Nominee | Settlement date | Candidates | Rows | Governors | Senators | Representatives | Cohen et al. | FiveThirtyEight | Democracy in Action | Ballotpedia | Hand-collected | In 2+ sources | Switches |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1972D | George McGovern | 1972-07-12 | 4 | 32 | 6 | 14 | 12 | 0 | 32 | 0 | 0 | 0 | 0 | 0 |
| 1976D | Jimmy Carter | 1976-06-09 | 7 | 36 | 4 | 4 | 28 | 0 | 36 | 0 | 0 | 0 | 0 | 0 |
| 1976R | Gerald Ford | 1976-08-18 | 2 | 36 | 13 | 11 | 12 | 0 | 36 | 0 | 0 | 0 | 0 | 0 |
| 1980D | Jimmy Carter | 1980-06-03 | 2 | 52 | 22 | 14 | 16 | 52 | 0 | 0 | 0 | 0 | 50 | 0 |
| 1980R | Ronald Reagan | 1980-05-24 | 8 | 162 | 15 | 35 | 112 | 68 | 94 | 0 | 0 | 0 | 68 | 22 |
| 1984D | Walter Mondale | 1984-06-06 | 7 | 212 | 26 | 21 | 165 | 158 | 54 | 0 | 0 | 0 | 155 | 11 |
| 1988D | Michael Dukakis | 1988-06-07 | 10 | 229 | 22 | 36 | 171 | 142 | 87 | 0 | 0 | 0 | 140 | 20 |
| 1988R | George H.W. Bush | 1988-04-26 | 7 | 175 | 17 | 29 | 129 | 160 | 15 | 0 | 0 | 0 | 159 | 8 |
| 1992D | Bill Clinton | 1992-06-02 | 6 | 142 | 23 | 37 | 82 | 65 | 77 | 0 | 0 | 0 | 65 | 6 |
| 1996R | Bob Dole | 1996-03-19 | 9 | 203 | 30 | 52 | 121 | 163 | 40 | 0 | 0 | 0 | 163 | 12 |
| 2000D | Al Gore | 2000-03-14 | 2 | 194 | 16 | 41 | 137 | 156 | 38 | 0 | 0 | 0 | 156 | 8 |
| 2000R | George W. Bush | 2000-03-14 | 9 | 283 | 35 | 56 | 192 | 254 | 29 | 0 | 0 | 0 | 252 | 31 |
| 2004D | John Kerry | 2004-03-13 | 10 | 274 | 14 | 34 | 226 | 157 | 117 | 0 | 0 | 0 | 153 | 60 |
| 2008D | Barack Obama | 2008-06-03 | 6 | 436 | 34 | 64 | 338 | 0 | 426 | 10 | 0 | 0 | 196 | 130 |
| 2008R | John McCain | 2008-03-04 | 7 | 339 | 20 | 61 | 258 | 0 | 333 | 5 | 0 | 1 | 161 | 92 |
| 2012R | Mitt Romney | 2012-05-29 | 7 | 221 | 29 | 36 | 156 | 0 | 219 | 2 | 0 | 0 | 160 | 11 |
| 2016D | Hillary Clinton | 2016-06-06 | 3 | 243 | 15 | 45 | 183 | 0 | 0 | 0 | 239 | 4 | 0 | 3 |
| 2016R | Donald Trump | 2016-05-04 | 14 | 246 | 25 | 38 | 183 | 0 | 0 | 108 | 97 | 41 | 90 | 51 |
| 2020D | Joe Biden | 2020-04-08 | 16 | 248 | 13 | 23 | 212 | 0 | 0 | 103 | 139 | 6 | 127 | 52 |
| 2024D | Kamala Harris | 2024-07-22 | 2 | 338 | 37 | 66 | 235 | 0 | 0 | 0 | 335 | 3 | 0 | 61 |
| 2024R | Donald Trump | 2024-03-06 | 6 | 281 | 28 | 47 | 206 | 0 | 0 | 0 | 281 | 0 | 0 | 14 |
| **Total** | | | 144 | 4,382 | 444 | 764 | 3,174 | 1,375 | 1,633 | 228 | 1,091 | 55 | 2,095 | 592 |

Representatives include non-voting delegates (24 rows). The 1972R, 1984R,
1992R, 1996D, 2004R, 2012D and 2020R contests, in which a sitting president
sought renomination, are not covered by any source and are not in the
dataset. The two contests with an incumbent that are covered are 1976R (Ford)
and 1980D (Carter).

**Table 2. Date precision and post-primary flag by contest**

| Contest | day | month | source | none | `post_primary` TRUE | FALSE | empty |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1972D | 32 | 0 | 0 | 0 | 0 | 32 | 0 |
| 1976D | 36 | 0 | 0 | 0 | 0 | 36 | 0 |
| 1976R | 36 | 0 | 0 | 0 | 0 | 36 | 0 |
| 1980D | 52 | 0 | 0 | 0 | 0 | 52 | 0 |
| 1980R | 162 | 0 | 0 | 0 | 25 | 137 | 0 |
| 1984D | 212 | 0 | 0 | 0 | 9 | 203 | 0 |
| 1988D | 229 | 0 | 0 | 0 | 8 | 221 | 0 |
| 1988R | 175 | 0 | 0 | 0 | 3 | 172 | 0 |
| 1992D | 142 | 0 | 0 | 0 | 6 | 136 | 0 |
| 1996R | 203 | 0 | 0 | 0 | 8 | 195 | 0 |
| 2000D | 194 | 0 | 0 | 0 | 3 | 191 | 0 |
| 2000R | 283 | 0 | 0 | 0 | 3 | 280 | 0 |
| 2004D | 274 | 0 | 0 | 0 | 25 | 249 | 0 |
| 2008D | 402 | 0 | 34 | 0 | 143 | 293 | 0 |
| 2008R | 203 | 0 | 136 | 0 | 140 | 199 | 0 |
| 2012R | 221 | 0 | 0 | 0 | 31 | 190 | 0 |
| 2016D | 17 | 82 | 144 | 0 | 10 | 233 | 0 |
| 2016R | 228 | 1 | 17 | 0 | 29 | 217 | 0 |
| 2020D | 248 | 0 | 0 | 0 | 6 | 242 | 0 |
| 2024D | 332 | 0 | 6 | 0 | 12 | 326 | 0 |
| 2024R | 281 | 0 | 0 | 0 | 36 | 245 | 0 |
| **Total** | 3,962 | 83 | 337 | 0 | 497 | 3,885 | 0 |

Dates are least exact for 2016D, where Ballotpedia gives months and article
dates, and for 2008R, where 136 endorsements of McCain are known only from a
list archived on 2008-07-10. Some of those may have come before the nomination was
settled, although `post_primary` is `TRUE` for all of them. In 2016R, most of these have been replaced with exact dates from news
reports and campaign press releases. No row is undated.

Coverage after the nomination was settled differs by contest. In 2020D it is
incomplete: Ballotpedia stopped covering the contest when Biden became the
presumptive nominee (2020-04-08), and only a few later endorsements have been added by hand.
Do not compare post-primary endorsements in 2020D with those in 2024D.
