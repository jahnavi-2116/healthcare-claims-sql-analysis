# Power BI dashboard: build spec

This is the design spec for [`healthcare_claims.pbix`](healthcare_claims.pbix), which is finished; screenshots of each page are in [`docs/dashboard/powerbi/`](../docs/dashboard/powerbi/). To build it, follow [`powerbi/BUILD_GUIDE.md`](powerbi/BUILD_GUIDE.md), which uses the kit in [`powerbi/`](powerbi/): a theme, every measure in one pasteable file, typed load queries and a click-by-click guide. The finished interactive version of the same report is the web dashboard in [`web/`](web/). Everything the report needs is already in the database as the `mart` views (see `sql/04_views.sql`), so the dashboard holds no business logic of its own: every number on it can be traced back to a SQL file in this repo.

## 1. Connect

**Option A, live database (recommended):** Power BI Desktop > Get data > PostgreSQL database > server `localhost`, database `healthcare` > Import mode. Pick the nine views in the `mart` schema.

**Option B, no database:** Get data > Text/CSV and load the nine files in `dashboard/data/` (produced by `scripts/run_all.sh`), or paste the typed queries in `powerbi/load_tables.pq`.

## 2. Data model (star schema)

| Table | Grain | Key |
|---|---|---|
| `dim_date` | one row per day, Dec 1 2023 to Nov 30 2026 | `date` |
| `dim_patient` | one row per patient (demographics, age band, county; no identifiers) | `patient_id` |
| `dim_payer` | one row per payer | `payer_id` |
| `fact_encounter` | one row per visit | `encounter_id` |
| `fact_prescription` | one row per prescription | `medication_id` |
| `fact_readmission` | one row per index hospital episode | `patient_id` + `discharge_date` |
| `fact_member_month` | one row per patient per payer per month enrolled | `patient_id` + `payer_id` + `month` |
| `fact_diabetes_measure` | one row per patient in the diabetes measure, with `measure_age_band` (age at the end of the measure window) | `patient_id` |
| `dq_summary` | one row per data quality check | `check_name` |

Relationships (all one-to-many, single direction, from dimension to fact):

| From (one side) | To (many side) |
|---|---|
| `dim_date[date]` | `fact_encounter[visit_date]`, `fact_prescription[start_date]`, `fact_readmission[discharge_date]`, `fact_member_month[month]` |
| `dim_patient[patient_id]` | `fact_encounter`, `fact_prescription`, `fact_readmission`, `fact_member_month`, `fact_diabetes_measure` |
| `dim_payer[payer_id]` | `fact_encounter`, `fact_prescription`, `fact_member_month` |

Then: mark `dim_date` as the date table (Table tools > Mark as date table > `date`), set `dim_date[month_label]` to sort by `dim_date[month]`, and hide every `*_id` column from report view.

## 3. DAX measures

All 31 measures live in [`powerbi/measures.dax`](powerbi/measures.dax), in a `_Measures` table, and are added in one step from DAX query view. Each section of that file names the SQL file it mirrors.

| Group | Measures |
|---|---|
| Volume | Visits, Patients Seen, Patients With Cost |
| Cost (q05) | Visit Cost, Rx Cost, Total Cost, Total Payer Paid, Total Patient Paid, Coverage %, Cost per Visit, Out of Pocket per Patient |
| Cost drivers (q06) | Visit Cost % of Total, Cumulative Visit Cost %, In Top 80% |
| Trend (q03) | Visits Prior Month, Visits MoM %, Visits 3M Rolling Avg |
| Readmissions (q04) | Index Episodes, Readmissions 30d, Readmission Rate 30d |
| PMPM (q10) | Member Months, Paid PMPM, Cost PMPM |
| Diabetes (q08) | Diabetic Patients, A1c Tested, A1c Testing Rate, A1c Care Gap Patients, A1c Control Rate |
| Data quality | DQ Checks Passed, DQ Checks Failed, DQ Checks Info |

Two definitions worth knowing:
- **Out of Pocket per Patient** divides by Patients With Cost (anyone with a visit or a prescription under that payer), which is how q05 counts patients.
- **Visits 3M Rolling Avg** averages only the months that have data, so the first months of the window match q03.

Formats: cost measures as currency with 0 decimals; `%` measures as percentage with 1 decimal; PMPM as currency with 0 decimals.

## 4. Pages

Every page has the same filter row at the top, matching the web dashboard: a `dim_date[year]` slicer, a `dim_payer[ownership]` slicer and a `dim_patient[age_band]` slicer, synced across pages. The payer slicer does not reach readmissions (an episode can span payers), and the year and payer slicers do not reach the diabetes measure (it has its own 12-month window).

### Page 1: Overview
- **Card row:** Patients Seen, Visits, Total Cost, Coverage %, Readmission Rate 30d, A1c Testing Rate
- **Line chart:** `dim_date[month]` on the axis, Visits 3M Rolling Avg as the value, `fact_encounter[care_setting]` as the legend (top 3 settings through a Top N visual filter)
- **Bar chart:** Total Cost by `dim_payer[payer_name]`, sorted descending
- **Small card, bottom right:** DQ Checks Passed, Failed and Info (should read 28, 0 and 4)

### Page 2: Cost drivers
- **Bar chart (horizontal):** Visit Cost % of Total by `fact_encounter[reason]`, Top 10 filter, bars coloured by In Top 80%, tooltip with Cumulative Visit Cost %, Visits and Cost per Visit
- **Table:** reason, Visits, Patients Seen, Visit Cost, Cost per Visit
- **Matrix:** `care_setting` rows × `dim_date[year]` columns, Visit Cost values

### Page 3: Readmissions
- **Cards:** Index Episodes, Readmissions 30d, Readmission Rate 30d
- **Column chart:** Readmission Rate 30d by `dim_date[year]`
- **Bar chart:** Readmission Rate 30d by `fact_readmission[reason]` (visual filter: Index Episodes >= 5, so tiny groups don't mislead)
- **Text box:** "Transfers and follow-on stays that start within a day of discharge are linked into one episode. Counting each stay separately would show 19.2% instead of 10.3% (see q04b)."

### Page 4: Payers and PMPM
- **Matrix:** `dim_payer[payer_name]` rows × `dim_date[year]` columns, values Member Months, Paid PMPM
- **Bar chart:** Paid PMPM by payer_name, colored by ownership (uninsured left out: no plan pays)
- **Bar chart:** Out of Pocket per Patient by payer, colored by ownership

### Page 5: Diabetes care gap
- **Cards:** Diabetic Patients, A1c Testing Rate, A1c Care Gap Patients, A1c Control Rate
- **Bar chart:** A1c Testing Rate by `fact_diabetes_measure[measure_age_band]` (18-44, 45-64, 65-75, the bands q08 uses)
- **Table (outreach list):** `fact_diabetes_measure` filtered to `is_tested = 0`, showing patient_id, measure_age_band and last_a1c_date. This is the list a care team would work from.

### Page 6: Data quality
- **Cards:** DQ Checks Passed, Failed and Info
- **Table:** `dq_summary` with status coloured (PASS green, FAIL red, INFO gray)

## 5. Check the numbers before publishing

With no slicers applied, the cards should match the SQL results in `results/`. The full list, with filtered spot checks, is in section 6 of `powerbi/BUILD_GUIDE.md`.

| Measure | Expected | From |
|---|---|---|
| Visits | 14,452 | `fact_encounter` row count |
| Visit Cost | $47,420,458 | `q05_cost_by_payer.csv`, All payers row |
| Total Cost | $54,216,342 | `q05_cost_by_payer.csv` |
| Coverage % | 74.8% | `q05_cost_by_payer.csv` |
| Readmission Rate 30d | 10.3% (16 of 155) | `q04_readmissions_30day.csv` |
| A1c Testing Rate | 74.5% (70 of 94) | `q08_diabetes_a1c_care_gap.csv` |

## 6. Save
Save as `dashboard/healthcare_claims.pbix`, export each page as a PNG into `docs/dashboard/powerbi/`, and add the Overview screenshot to the README.
