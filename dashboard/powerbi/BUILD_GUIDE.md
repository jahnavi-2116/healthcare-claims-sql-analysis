# Build the Power BI report, step by step

This kit turns the nine `mart` tables into the same six-page report as the web dashboard in `dashboard/web/`. Plan on 1.5 to 2 hours in Power BI Desktop the first time. Nothing here needs a database: everything loads from `dashboard/data/`.

| File | What it does |
|---|---|
| `theme.json` | Colours, fonts and card styling that match the web dashboard |
| `load_tables.pq` | Optional Power Query for each table with exact column types |
| `measures.dax` | All 31 measures, added in one step from DAX query view, plus a check row |
| this guide | Model, pages, formats and the numbers to check |

The web dashboard (`dashboard/web/index.html`) is the reference: open it next to Power BI and your numbers should match it for the same filters.

## 1. Load the data (10 minutes)

1. Open Power BI Desktop > Blank report. File > Options and settings > Options > Current File > Data Load: untick **Autodetect new relationships after data is loaded** and **Auto date/time**.
2. **Fast way:** Home > Get data > Text/CSV, pick `dashboard/data/dim_date.csv` > Load. Repeat for the other eight files.
   **Exact-types way:** follow the steps at the top of `load_tables.pq` (one parameter, then one blank query per table).
3. View > Themes > Browse for themes > `dashboard/powerbi/theme.json`.
4. In Table view, check the types on these columns, whichever way you loaded:
   - every `*_id` column: Text
   - `visit_date`, `start_date`, `admit_date`, `discharge_date`, `month`, `date`, `last_a1c_date`: Date
   - `total_cost`, `payer_paid`, `patient_paid`, `episode_cost`: Fixed decimal number
   - `is_readmitted_30d`, `is_tested`, `is_controlled`, `is_deceased`: Whole number

## 2. Model (10 minutes)

Model view. Delete any relationship Power BI guessed on its own, then drag these. All are one-to-many, single direction, dimension to fact.

| From (one side) | To (many side) |
|---|---|
| `dim_date[date]` | `fact_encounter[visit_date]` |
| `dim_date[date]` | `fact_prescription[start_date]` |
| `dim_date[date]` | `fact_readmission[discharge_date]` |
| `dim_date[date]` | `fact_member_month[month]` |
| `dim_patient[patient_id]` | `patient_id` in all five fact tables |
| `dim_payer[payer_id]` | `fact_encounter[payer_id]`, `fact_prescription[payer_id]`, `fact_member_month[payer_id]` |

Then:
- Select `dim_date` > Table tools > Mark as date table > `date`.
- `dim_date[month_label]` > Column tools > Sort by column > `month`.
- Hide every `*_id` column except `fact_diabetes_measure[patient_id]` (the outreach table shows it).
- `fact_readmission` has no payer link on purpose: one hospital episode can span two payers, so the payer slicer does not apply to readmissions (the web dashboard does the same).
- `fact_diabetes_measure` links only to patients: the measure has its own 12-month window, so year and payer slicers do not apply to it.

## 3. Measures (10 minutes)

1. Home > Enter data > name the table `_Measures` > Load.
2. DAX query view > paste all of `measures.dax` > click **Update model: Add 31 new measures** > Run.
3. Compare the check row with section 6. If any number differs, stop and fix the model before building pages.
4. Delete `Column1` from `_Measures`.
5. Set formats (select the measure > Measure tools):

| Format | Measures |
|---|---|
| Currency, 0 decimals | Visit Cost, Rx Cost, Total Cost, Total Payer Paid, Total Patient Paid, Cost per Visit, Out of Pocket per Patient, Paid PMPM, Cost PMPM |
| Percentage, 1 decimal | Coverage %, Visits MoM %, Readmission Rate 30d, A1c Testing Rate, A1c Control Rate, Visit Cost % of Total, Cumulative Visit Cost % |
| Whole number, thousands separator | everything else |

## 4. The filter row (5 minutes, then copy to every page)

At the top of page 1 add three slicers and line them up in one row:
- `dim_date[year]`, style Tile (2023 holds December only, 2026 runs January to November)
- `dim_payer[ownership]`, style Dropdown
- `dim_patient[age_band]`, style Dropdown

Select all three > Copy > paste on each new page > choose **Sync** when asked, so a filter set on one page carries to the others.

## 5. Pages (60 to 75 minutes)

Canvas: View > Page view > Fit to page; Page format > Canvas settings > 16:9. Give every visual the title shown in quotes.

### Page 1: Overview
1. Six **Card (new)** visuals in a row: Patients Seen, Visits, Total Cost, Coverage %, Readmission Rate 30d, A1c Testing Rate. Card titles: "Patients seen", "Visits", "Total cost", "Payer coverage", "30-day readmissions", "HbA1c testing".
2. **Line chart** "Monthly visits by care setting (3-month rolling average)": X-axis `dim_date[month]` (turn off the date hierarchy: click the arrow on the field > `month`), Y-axis Visits 3M Rolling Avg, Legend `fact_encounter[care_setting]`. Filters pane > `care_setting` > Top N > Top 3 by Visits.
3. **Stacked bar chart** "Total cost by payer" (stacked, so each payer's single bar stays full width): Y-axis `dim_payer[payer_name]`, X-axis Total Cost, Legend `dim_payer[ownership]`, sorted by Total Cost descending. Format > Bars > Colors: GOVERNMENT `#257DE0`, PRIVATE `#F47230`, NO_INSURANCE `#00B894` (Power BI orders the legend alphabetically, so set these by hand). Data labels on.
4. Small **Multi-row card** in a corner: DQ Checks Passed, DQ Checks Failed, DQ Checks Info.

### Page 2: Cost drivers
1. **Clustered bar chart** "Visit reasons that make up 80% of visit cost": Y-axis `fact_encounter[reason]`, X-axis Visit Cost % of Total, sorted descending. Filters pane > `reason` > Top N > Top 10 by Visit Cost. Tooltips: Cumulative Visit Cost %, Visits, Cost per Visit. Format > Bars > Colors > fx > Rules on In Top 80%: 1 = `#257DE0`, 0 = `#B3B3B3`.
2. **Table**: `reason`, Visits, Patients Seen, Visit Cost, Cost per Visit, Cumulative Visit Cost %.
3. **Matrix** "Visit cost by care setting and year": Rows `care_setting`, Columns `dim_date[year]`, Values Visit Cost.

### Page 3: Readmissions
1. Cards: Index Episodes, Readmissions 30d, Readmission Rate 30d.
2. **Clustered column chart** "Readmission rate by discharge year": X `dim_date[year]`, Y Readmission Rate 30d, data labels on.
3. **Clustered bar chart** "Readmission rate by reason (5+ episodes)": Y `fact_readmission[reason]`, X Readmission Rate 30d. Filters pane > Readmission Rate's visual filter > add Index Episodes, "is greater than or equal to" 5. Tooltips: Readmissions 30d, Index Episodes.
4. **Text box**: "Transfers and follow-on stays that start within a day of discharge are linked into one episode, as CMS does for transfers. Counting each stay separately would show 19.2% instead of 10.3% (see q04b). The 16 readmissions come from 6 patients."

### Page 4: Payers & PMPM
1. **Stacked bar chart** "Payer-paid cost per member per month": Y `payer_name`, X Paid PMPM, Legend `ownership` with the same colours as page 1. Visual filter: `ownership` is not NO_INSURANCE (an uninsured patient has no plan paying).
2. **Stacked bar chart** "Out-of-pocket cost per patient": Y `payer_name`, X Out of Pocket per Patient, Legend `ownership`.
3. **Matrix** "Member months and PMPM by payer and year": Rows `payer_name`, Columns `dim_date[year]`, Values Member Months, Paid PMPM.

### Page 5: Diabetes care gap
1. Cards: Diabetic Patients, A1c Testing Rate, A1c Care Gap Patients, A1c Control Rate.
2. **Clustered column chart** "HbA1c testing rate by age band": X `fact_diabetes_measure[measure_age_band]` (not `dim_patient[age_band]`: the measure uses age at the end of its window, in the 18-44 / 45-64 / 65-75 bands of q08), Y A1c Testing Rate.
3. **Table** "Outreach list": `fact_diabetes_measure[patient_id]`, `measure_age_band`, `last_a1c_date`, `last_a1c`. Visual filter: `is_tested` is 0. This is the list a care team would call.
4. Text box: "Year and payer filters do not apply here: the measure has its own 12-month window."

### Page 6: Data quality
1. Cards: DQ Checks Passed, DQ Checks Failed, DQ Checks Info.
2. **Table**: `dq_summary[category]`, `check_name`, `expected`, `actual`, `status`.
3. Optional status colour (colour rules need numbers, so use a small measure): `Status Color = SWITCH ( SELECTEDVALUE ( dq_summary[status] ), "PASS", "#CAECC8", "FAIL", "#F9BEBE", "#E0E0E0" )`, then Format > Cell elements > status > Background color > fx > Format style: Field value > Status Color.

## 6. Check the numbers

With no slicers set, these must match. They come from `results/` and were checked against the web dashboard by `scripts/verify_dashboard.js` (216 of 216 match).

| Measure | Expected | Source |
|---|---|---|
| Visits | 14,452 | `fact_encounter` rows |
| Patients Seen | 1,019 | q05, All payers |
| Visit Cost | $47,420,458 | q05 |
| Rx Cost | $6,795,884 | q05 |
| Total Cost | $54,216,342 | q05 |
| Coverage % | 74.8% | q05 |
| Out of Pocket per Patient | $13,432 | q05 |
| Index Episodes / Readmissions 30d | 155 / 16 | q04 |
| Readmission Rate 30d | 10.3% | q04 |
| Member Months | 35,704 | `fact_member_month` rows |
| Diabetic Patients / A1c Tested | 94 / 70 | q08 |
| A1c Testing Rate / Control Rate | 74.5% / 98.6% | q08 |
| DQ Checks Passed / Failed / Info | 28 / 0 / 4 | q01 |

Spot checks with filters:
- Payer = Medicare (page 4): Out of Pocket per Patient $14,374 (q05) and Paid PMPM $1,577 for the whole window (the web dashboard shows the same).
- Page 2, top reason: Normal pregnancy at 33.8% of visit cost; seven reasons reach 80.3% (q06).
- Page 3, year 2024: 7 of 58, 12.1% (q04).
- Page 5, 65-75 band: 20 of 24 tested, 83.3% (q08).

## 7. Save and share

1. Save as `dashboard/healthcare_claims.pbix`.
2. File > Export > Export to PDF, or take a screenshot of each page into `docs/dashboard/powerbi/`.
3. Add the Overview screenshot to the README next to the web dashboard previews.
