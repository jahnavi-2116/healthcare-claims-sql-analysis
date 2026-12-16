# Healthcare Claims & Utilization Analysis in SQL

**PostgreSQL · SQL (CTEs, window functions, gaps-and-islands) · Data quality & reconciliation · HEDIS-style measures · Interactive dashboard · Power BI**

An end-to-end analytics project on a 13-table synthetic claims database: 1,117 Michigan patients, 63,542 visits and 1.2 million claim lines. The project builds a layered PostgreSQL warehouse (raw → typed core → reporting mart), runs 28 automated data quality and reconciliation checks, and answers 10 business questions a health plan or hospital analytics team would ask: utilization trends, 30-day readmissions, cost drivers, payer coverage, high-cost patients, a diabetes care gap, case-mix adjusted facility benchmarking and PMPM.

> All data is synthetic, generated with [Synthea](https://github.com/synthetichealth/synthea). No real patients, no PHI.

![Power BI dashboard overview](docs/dashboard/powerbi/1_overview.png)

**[Open the live interactive dashboard](https://jahnavi-2116.github.io/healthcare-claims-sql-analysis/dashboard/web/)** in your browser, no download or install needed.

---

## Key findings

Study window: **Dec 1, 2023 – Nov 30, 2026** (36 months). 14,452 visits, $54.2M in visit and prescription costs.

1. **The data reconciles to the cent.** All 28 automated checks pass. Every one of the 63,542 visits matches its claim lines exactly once prescription claims (billed separately) are separated out. Three source issues turned up and are documented instead of hidden (see [Data quality](#data-quality)).
2. **30-day readmission rate: 10.3%** (16 of 155 hospital episodes). Counting each stay separately would report **19.2%**, because a transfer or a follow-on stay that starts within a day of discharge looks like a readmission. Linking those into one episode, as CMS does for transfers, nearly halves the rate. The 16 readmissions come from just 6 patients, and 11 of them from two lung cancer patients with repeat admissions, so the rate is driven by a few people.
3. **Seven visit reasons drive 80% of visit cost.** Pregnancy care alone is 33.8%, and routine/preventive visits are 12.1%.
4. **The top 5% of patients (51 people) account for 35.2% of all cost**, averaging $374K each against $36K for everyone else. Diabetic kidney disease and CKD stage 3 are 3 to 5 times more common in this group (5 to 10 patients each, so directional), which points to kidney care as a place to focus care management.
5. **Uninsured patients paid $38,970 each out of pocket** over three years, against $1,256 for Medicaid members. Payers covered 74.8% of total cost overall.
6. **Diabetes care gap: 24 of 94 diabetic adults (25.5%) had no HbA1c test in the last 12 months.** Ages 45–64 are the biggest group to reach (17 patients, 72.6% tested).
7. **Facility cost efficiency varies about 1.8×.** After adjusting for each facility's mix of visit types, observed-to-expected cost ranges from 0.70 to 1.26 across the 32 facilities with 100+ visits.
8. **Payer-paid PMPM in 2025 ranged from $488 to $2,312.** Dual-eligible (Medicare + Medicaid) members cost the most per month.

<p>
<img src="docs/charts/readmission_method.png" width="49%" alt="Readmission rate: 19.2% counting each stay separately vs 10.3% with transfers linked">
<img src="docs/charts/cost_pareto.png" width="49%" alt="Pareto of visit cost by reason: seven reasons reach 80%">
</p>
<p>
<img src="docs/charts/utilization_trend.png" width="49%" alt="Monthly visits by care setting, 3-month rolling average">
<img src="docs/charts/pmpm_by_payer.png" width="49%" alt="Payer-paid PMPM by payer, 2025">
</p>

---

## What I'd recommend

If this were a real health plan's data, these are the four actions I would bring to the care management and finance teams. The data is synthetic and some groups are small, so each one is a starting point to confirm, not a final answer.

1. **Put kidney care into the high-cost care management program.** The top 5% of patients drive 35.2% of cost, and early kidney disease linked to diabetes is 3 to 5 times more common in that group. Screening diabetic members for protein in the urine and CKD stage, and managing them early, targets the costliest group before they get there.
2. **Work the HbA1c outreach list, starting with ages 45–64.** 24 diabetic adults had no HbA1c test in 12 months, and 17 of them are 45–64. The dashboard's outreach list gives the patient, age band and county, so outreach can start this month. In the HEDIS HbA1c control measure a member with no test counts as poorly controlled, so closing these gaps also lifts that score.
3. **Manage readmissions patient by patient, not with a broad program.** 16 readmissions come from 6 patients, 11 of them from two lung cancer patients. A care manager assigned to those few people would do more than a plan-wide discharge program. Report the episode-linked 10.3% rate, as CMS does, so the number is comparable.
4. **Review the two facilities that cost most above expected.** Facility 16 and Facility 27 run 26% and 20% above the cost expected for their mix of visits, about $660K together. A claims review of their visit types and coding is the next step before any contract conversation.

---

## Business questions

| # | Question | SQL | Techniques |
|---|---|---|---|
| 1 | Can we trust the data? (completeness, keys, validity, financial reconciliation) | [03_data_quality.sql](sql/03_data_quality.sql) | anti-joins, `COUNT(*) FILTER`, CTE chains, `LAG()` overlap check, results logged to a table |
| 2 | Who are our patients? | [q02](sql/03_analysis/q02_population_profile.sql) | `LATERAL` join, `AGE()`, `CASE` banding, `ROLLUP`, `MODE() WITHIN GROUP` |
| 3 | How is utilization changing month to month? | [q03](sql/03_analysis/q03_utilization_trend.sql) | `generate_series` calendar spine, `LAG()`, rolling average with a `ROWS` frame |
| 4 | How often are patients readmitted within 30 days, and after what? | [q04](sql/03_analysis/q04_readmissions_30day.sql), [q04b](sql/03_analysis/q04b_readmissions_method_check.sql) | gaps-and-islands episode linking, `LEAD()`, interval math, `GROUPING SETS` |
| 5 | What does care cost, and how much does each payer cover? | [q05](sql/03_analysis/q05_cost_by_payer.sql) | `UNION ALL` of fact sources, `ROLLUP`, `NULLIF`, `RANK()` |
| 6 | Which conditions drive most of the spending? | [q06](sql/03_analysis/q06_cost_drivers_pareto.sql) | Pareto with running `SUM() OVER`, `DENSE_RANK()` |
| 7 | Who are the highest-cost patients, and what do they share? | [q07](sql/03_analysis/q07_high_utilizers.sql) | `NTILE(20)`, conditional aggregation, prevalence lift |
| 8 | Are diabetic patients getting HbA1c tests (HEDIS-style)? | [q08](sql/03_analysis/q08_diabetes_a1c_care_gap.sql) | SNOMED/LOINC value sets, `EXISTS`, `DISTINCT ON` for latest result |
| 9 | Which facilities cost more than expected for their case mix? | [q09](sql/03_analysis/q09_facility_benchmarking.sql) | observed/expected ratio with `AVG() OVER (PARTITION BY ...)`, `NTILE(4)` |
| 10 | What does each payer spend per member per month? | [q10](sql/03_analysis/q10_pmpm_by_payer.sql) | member months from date ranges × month spine, YoY with `LAG()` |

Every query opens with a comment block giving the business question, the method and the techniques used. Outputs are saved in [`results/`](results/).

---

## How it's built

```
CSV files ──► raw (all TEXT) ──► core (typed, keyed, identifiers removed) ──► mart (star schema views) ──► Power BI
                                        │
                                        └──► dq.check_results (28 checks, PASS/FAIL logged)
```

- **raw:** each CSV lands as-is, every column `TEXT`, so a bad value can never stop the load. The same pattern is used in enterprise migrations.
- **core:** 13 typed tables with primary keys, 27 foreign keys, `CHECK` constraints and 18 indexes. Money is `NUMERIC(14,2)`, never float. Direct identifiers (names, SSNs, licence and passport numbers, street addresses, birthplace and map coordinates) are dropped on the way in, following HIPAA's minimum-necessary idea even though the data is synthetic. Dates and ZIP codes stay because the analysis needs them, so core is not fully de-identified under HIPAA Safe Harbor. The reporting views carry only demographics (gender, race, ethnicity), age, age band and county.
- **ref:** a one-row `study_period` table that every query reads, so the analysis window changes in one place, and clinical **value sets** (SNOMED CT diabetes codes, LOINC HbA1c) defined the way HEDIS specifies measures.
- **mart:** dimension and fact views that Power BI reads, so the business logic stays in version-controlled SQL instead of being rebuilt inside the report.

Diagram: [docs/erd.md](docs/erd.md) · Column definitions: [docs/data_dictionary.md](docs/data_dictionary.md)

## Data quality

[`sql/03_data_quality.sql`](sql/03_data_quality.sql) writes each check to `dq.check_results` with expected value, actual value and status, so the audit trail can be queried and shown on the dashboard. Current result: **28 PASS, 0 FAIL, 4 informational** ([results/q01_data_quality.csv](results/q01_data_quality.csv)).

| Area | What's checked |
|---|---|
| Completeness | Row counts raw vs core for all 13 tables |
| Uniqueness | Duplicate visit and claim IDs, duplicate diagnosis rows |
| Referential integrity | Orphan visits, visits with no claim, claims with no charge line |
| Validity | Visits ending before they start, after the extract date, or after death; payer paying more than cost |
| Reconciliation | Visit cost = visit-claim charges (63,542 of 63,542); claim line charges = line payments (118,121 of 118,121) |
| Consistency | Overlapping insurance coverage periods |

Source issues found and how they were handled:
- **Prescriptions are billed on separate claims.** Matching visit cost to *all* claims on a visit fails for about 44% of visits. Separating out the prescription claims makes all 63,542 visits reconcile to the cent.
- **114 open claims show a header balance that the line ledger doesn't.** The lines are paid in full. This is reported, not "fixed", and the analysis uses line-level amounts.
- **107 "Death Certification" visits are dated 1–14 days after death.** That's expected paperwork, so the validity check covers clinical visits only, and there are none after death.

## Dashboard

The reporting views feed a six-page dashboard: **Overview, Cost drivers, Readmissions, Payers & PMPM, Diabetes care gap and Data quality**, with year, payer-type and age-band filters on every page.

**Interactive web dashboard (finished).** [Open it live here](https://jahnavi-2116.github.io/healthcare-claims-sql-analysis/dashboard/web/). It is one self-contained file, [`dashboard/web/index.html`](dashboard/web/index.html), so you can also download it and open it in any browser with no internet. Charts show details on hover, most pages add a detail table (top visit reasons, PMPM by payer and year, the diabetes outreach list, every data quality check), and it follows light or dark mode. Every number is computed in the browser from the mart extracts, and [`scripts/verify_dashboard.js`](scripts/verify_dashboard.js) runs the same code against the SQL results in `results/`: **216 of 216 checks match**, for the totals and the payer, year, age-band and reason breakdowns.

**Power BI report (finished).** [`dashboard/healthcare_claims.pbix`](dashboard/healthcare_claims.pbix) is the same six pages built in Power BI Desktop, with synced year, payer-type and age-band slicers. The data is imported, so the file opens with every chart filled in. To refresh it from the CSVs in [`dashboard/data/`](dashboard/data/), open Transform data > Data source settings and use Change Source to point each file at that folder on your machine. Its cards match the SQL results: 1,019 patients, 14,452 visits, $54.2M total cost, 74.8% payer coverage, 10.3% readmissions and 74.5% HbA1c testing.

The Overview page is shown at the top of this README.

<details>
<summary>The other five Power BI pages</summary>

| Cost drivers | Readmissions |
|---|---|
| ![Power BI cost drivers page](docs/dashboard/powerbi/2_cost_drivers.png) | ![Power BI readmissions page](docs/dashboard/powerbi/3_readmissions.png) |
| **Payers & PMPM** | **Diabetes care gap** |
| ![Power BI payers and PMPM page](docs/dashboard/powerbi/4_payers_pmpm.png) | ![Power BI diabetes care gap page](docs/dashboard/powerbi/5_diabetes_care_gap.png) |
| **Data quality** | |
| ![Power BI data quality page](docs/dashboard/powerbi/6_data_quality.png) | |

</details>

**Power BI kit.** [`dashboard/powerbi/`](dashboard/powerbi/) rebuilds the report from scratch in Power BI Desktop from the same CSVs, no PostgreSQL needed: a matching theme, all 31 DAX measures added in one step, typed Power Query loads, and a [page-by-page build guide](dashboard/powerbi/BUILD_GUIDE.md) that ends with the numbers each card must show. The design spec is in [`dashboard/POWER_BI_SPEC.md`](dashboard/POWER_BI_SPEC.md).

**Web dashboard previews:**

| Overview | Cost drivers |
|---|---|
| ![Web dashboard overview](docs/dashboard/1_overview.png) | ![Cost drivers page](docs/dashboard/2_cost_drivers.png) |
| **Readmissions** | **Payers & PMPM** |
| ![Readmissions page](docs/dashboard/3_readmissions.png) | ![Payers and PMPM page](docs/dashboard/4_payers_pmpm.png) |
| **Diabetes care gap** | |
| ![Diabetes care gap page](docs/dashboard/5_diabetes.png) | |

The web preview images are drawn by [`scripts/render_dashboard_previews.py`](scripts/render_dashboard_previews.py) from the dashboard's own data and chart code, with no filters set.

## Run it yourself

Needs PostgreSQL 14+ (`psql`, `createdb`) and Java 17+ for Synthea.

```bash
git clone https://github.com/jahnavi-2116/healthcare-claims-sql-analysis.git
cd healthcare-claims-sql-analysis

# 1. Generate the data (about a minute): see data/README.md
# 2. Build the database, run every check and query, export results (about 30 seconds)
./scripts/run_all.sh healthcare

# 3. Optional: redraw the charts
pip install pandas matplotlib
python scripts/make_charts.py

# 4. Optional: rebuild the web dashboard and check it against the SQL results (needs Node 18+)
pip install plotly
python scripts/build_dashboard.py
node scripts/verify_dashboard.js

# 5. Optional: redraw the dashboard preview images
pip install kaleido==0.2.1 pillow
python scripts/render_dashboard_previews.py
```

## Repository layout

```
├── sql/
│   ├── 01_raw_schema.sql            landing tables (TEXT)
│   ├── 01b_load_raw.sql             \copy the CSVs
│   ├── 02_core_schema.sql           typed tables, reference tables, value sets
│   ├── 02b_transform_load.sql       cast raw → core, drop identifiers
│   ├── 02c_constraints_indexes.sql  foreign keys and indexes after the load
│   ├── 03_data_quality.sql          Q1: 28 checks, logged to dq.check_results
│   ├── 03_analysis/                 Q2–Q10, one file per question
│   └── 04_views.sql                 mart star schema for BI
├── results/                         CSV output of every query
├── dashboard/
│   ├── data/                        CSV extracts of the nine mart views
│   ├── web/                         interactive dashboard (index.html) and its source
│   ├── powerbi/                     theme, DAX measures, load queries, build guide
│   ├── healthcare_claims.pbix       finished Power BI report
│   └── POWER_BI_SPEC.md             report design spec
├── docs/                            ERD, data dictionary, charts, dashboard previews
│                                    and Power BI screenshots
├── scripts/                         run_all.sh, make_charts.py, dashboard build,
│                                    check and preview scripts
└── data/README.md                   how to generate the data
```

## Limitations

- **Synthetic data.** The rates show the method, not real-world benchmarks. For example, Synthea treats nearly every diabetic patient to target, so HbA1c *control* (98.6%) is unrealistically high, and the testing gap is the more useful result.
- **Small inpatient volume** (155 index episodes over three years, 16 readmissions from 6 patients), so readmission rates by year and by reason swing widely (2026 has none) and should be read as directional. Groups under 5 episodes are hidden.
- **Simplified measures.** The readmission and diabetes measures follow the logic of CMS HRRP and HEDIS but leave out their full exclusion lists (planned readmissions, hospice, frailty and so on).
- **Real names, simulated costs.** Synthea places patients at real Michigan facilities and uses real insurer names, but every cost and coverage level is simulated. Facility names are masked in Q9 for that reason.

---

**Jahnavi Reddy Gujju** · M.S. Health & Bioinformatics, Grand Valley State University · [LinkedIn](https://www.linkedin.com/in/jahnavi-gujju-0591aa445) · [GitHub](https://github.com/jahnavi-2116)
