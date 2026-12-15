# Power BI dashboard: build spec

This is the blueprint for `healthcare_claims.pbix`. Everything the report needs is already in the database as the `mart` views (see `sql/04_views.sql`), so the dashboard holds no business logic of its own: every number on it can be traced back to a SQL file in this repo.

## 1. Connect

**Option A, live database (recommended):** Power BI Desktop > Get data > PostgreSQL database > server `localhost`, database `healthcare` > Import mode. Pick the nine views in the `mart` schema.

**Option B, no database:** Get data > Text/CSV and load the nine files in `dashboard/data/` (produced by `scripts/run_all.sh`).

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
| `fact_diabetes_measure` | one row per patient in the diabetes measure | `patient_id` |
| `dq_summary` | one row per data quality check | `check_name` |

Relationships (all one-to-many, single direction, from dimension to fact):

| From (one side) | To (many side) |
|---|---|
| `dim_date[date]` | `fact_encounter[visit_date]`, `fact_prescription[start_date]`, `fact_readmission[discharge_date]`, `fact_member_month[month]` |
| `dim_patient[patient_id]` | `fact_encounter`, `fact_prescription`, `fact_readmission`, `fact_member_month`, `fact_diabetes_measure` |
| `dim_payer[payer_id]` | `fact_encounter`, `fact_prescription`, `fact_member_month` |

Then: mark `dim_date` as the date table (Table tools > Mark as date table > `date`), set `dim_date[month_label]` to sort by `dim_date[month]`, and hide every `*_id` column from report view.

## 3. DAX measures

Put these in a dedicated `_Measures` table (Enter data > empty table) so they are easy to find.

```DAX
-- Volume
Visits = COUNTROWS ( fact_encounter )
Patients Seen = DISTINCTCOUNT ( fact_encounter[patient_id] )

-- Cost (visits + prescriptions)
Visit Cost = SUM ( fact_encounter[total_cost] )
Rx Cost = SUM ( fact_prescription[total_cost] )
Total Cost = [Visit Cost] + [Rx Cost]
Total Payer Paid = SUM ( fact_encounter[payer_paid] ) + SUM ( fact_prescription[payer_paid] )
Total Patient Paid = [Total Cost] - [Total Payer Paid]
Coverage % = DIVIDE ( [Total Payer Paid], [Total Cost] )
Cost per Visit = DIVIDE ( [Visit Cost], [Visits] )

-- Trend
Visits Prior Month =
    CALCULATE ( [Visits], DATEADD ( dim_date[date], -1, MONTH ) )
Visits MoM % = DIVIDE ( [Visits] - [Visits Prior Month], [Visits Prior Month] )
Visits 3M Rolling Avg =
    -- average of the months that have data, so the first months match q03
    AVERAGEX (
        CALCULATETABLE (
            VALUES ( dim_date[month] ),
            DATESINPERIOD ( dim_date[date], MAX ( dim_date[date] ), -3, MONTH )
        ),
        [Visits]
    )

-- Readmissions (logic matches sql/03_analysis/q04_readmissions_30day.sql)
Index Episodes = COUNTROWS ( fact_readmission )
Readmissions 30d = SUM ( fact_readmission[is_readmitted_30d] )
Readmission Rate 30d = DIVIDE ( [Readmissions 30d], [Index Episodes] )

-- PMPM (logic matches q10_pmpm_by_payer.sql)
Member Months = COUNTROWS ( fact_member_month )
Paid PMPM = DIVIDE ( [Total Payer Paid], [Member Months] )
Cost PMPM = DIVIDE ( [Total Cost], [Member Months] )

-- Diabetes HbA1c measure (logic matches q08_diabetes_a1c_care_gap.sql)
Diabetic Patients = COUNTROWS ( fact_diabetes_measure )
A1c Tested = SUM ( fact_diabetes_measure[is_tested] )
A1c Testing Rate = DIVIDE ( [A1c Tested], [Diabetic Patients] )
A1c Care Gap Patients = [Diabetic Patients] - [A1c Tested]
A1c Control Rate = DIVIDE ( SUM ( fact_diabetes_measure[is_controlled] ), [A1c Tested] )

-- Data quality
DQ Checks Passed =
    CALCULATE ( COUNTROWS ( dq_summary ), dq_summary[status] = "PASS" )
DQ Checks Failed =
    CALCULATE ( COUNTROWS ( dq_summary ), dq_summary[status] = "FAIL" ) + 0
```

Formats: cost measures as currency with 0 decimals; `%` measures as percentage with 1 decimal; PMPM as currency with 0 decimals.

## 4. Pages

Every page has the same filter row at the top: a `dim_date[date]` between-slicer, a `dim_payer[ownership]` slicer and a `dim_patient[age_band]` slicer.

### Page 1: Overview
- **Card row:** Patients Seen, Visits, Total Cost, Coverage %, Readmission Rate 30d, A1c Testing Rate
- **Line chart:** `dim_date[month]` on the axis, Visits 3M Rolling Avg as the value, `fact_encounter[care_setting]` as the legend (top 3 settings through a Top N visual filter)
- **Bar chart:** Total Cost by `dim_payer[payer_name]`, sorted descending
- **Small card, bottom right:** DQ Checks Passed and DQ Checks Failed (should read 28 and 0)

### Page 2: Cost drivers
- **Bar chart (horizontal):** Visit Cost by `fact_encounter[reason]`, Top 10 filter, with a tooltip showing Visits and Cost per Visit
- **Table:** reason, Visits, Patients Seen, Visit Cost, Cost per Visit
- **Matrix:** `care_setting` rows × `dim_date[year]` columns, Visit Cost values

### Page 3: Readmissions
- **Cards:** Index Episodes, Readmissions 30d, Readmission Rate 30d
- **Column chart:** Readmission Rate 30d by `dim_date[year]`
- **Bar chart:** Readmission Rate 30d by `fact_readmission[reason]` (visual filter: Index Episodes >= 5, so tiny groups don't mislead)
- **Text box:** "Same-day transfers are linked into one episode. Counting each stay separately would show 19.2% instead of 10.3% (see q04b)."

### Page 4: Payers and PMPM
- **Matrix:** `dim_payer[payer_name]` rows × `dim_date[year]` columns, values Member Months, Paid PMPM
- **Bar chart:** Paid PMPM by payer_name, colored by ownership
- **Bar chart:** Total Patient Paid divided by Patients Seen by payer (out-of-pocket per patient)

### Page 5: Diabetes care gap
- **Cards:** Diabetic Patients, A1c Testing Rate, A1c Care Gap Patients
- **Bar chart:** A1c Testing Rate by `dim_patient[age_band]`
- **Table (outreach list):** `fact_diabetes_measure` filtered to `is_tested = 0`, showing patient_id, age_band and last_a1c_date. This is the list a care team would work from.

## 5. Check the numbers before publishing

With no slicers applied, the cards should match the SQL results in `results/`:

| Measure | Expected | From |
|---|---|---|
| Visits | 14,452 | `fact_encounter` row count |
| Visit Cost | $47,420,458 | `q05_cost_by_payer.csv`, All payers row |
| Total Cost | $54,216,342 | `q05_cost_by_payer.csv` |
| Coverage % | 74.8% | `q05_cost_by_payer.csv` |
| Readmission Rate 30d | 10.3% (16 of 155) | `q04_readmissions_30day.csv` |
| A1c Testing Rate | 74.5% (70 of 94) | `q08_diabetes_a1c_care_gap.csv` |

## 6. Save
Save as `dashboard/healthcare_claims.pbix`, export each page as a PNG into `dashboard/screenshots/`, and add the Overview screenshot to the README.
