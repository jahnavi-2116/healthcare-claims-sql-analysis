-- 04_views.sql
-- Reporting layer for Power BI / Tableau. Dashboards read these views,
-- never the core tables directly, so business logic lives in one place
-- (SQL under version control) instead of being rebuilt in each report.
-- The views form a star schema (dim_* and fact_*), and yes/no fields are
-- 1/0 integer flags so a BI tool can SUM them into counts and rates.

\set ON_ERROR_STOP on

DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

-- Date dimension for the study window (one row per day)
CREATE VIEW mart.dim_date AS
SELECT d::date                               AS date,
       DATE_TRUNC('month', d)::date          AS month,
       EXTRACT(YEAR FROM d)::int             AS year,
       EXTRACT(QUARTER FROM d)::int          AS quarter,
       TO_CHAR(d, 'Mon YYYY')                AS month_label
FROM ref.study_period sp,
     generate_series(sp.start_date, sp.end_date, INTERVAL '1 day') AS d;

-- Patient dimension (demographics, age band, county; no identifiers) with age band at the end of the window
CREATE VIEW mart.dim_patient AS
SELECT p.patient_id,
       p.gender,
       p.race,
       p.ethnicity,
       p.county,
       EXTRACT(YEAR FROM AGE(sp.end_date, p.birth_date))::int AS age,
       CASE WHEN AGE(sp.end_date, p.birth_date) < INTERVAL '18 years' THEN '0-17'
            WHEN AGE(sp.end_date, p.birth_date) < INTERVAL '35 years' THEN '18-34'
            WHEN AGE(sp.end_date, p.birth_date) < INTERVAL '50 years' THEN '35-49'
            WHEN AGE(sp.end_date, p.birth_date) < INTERVAL '65 years' THEN '50-64'
            ELSE '65+' END                                    AS age_band,
       (p.death_date IS NOT NULL AND p.death_date <= sp.end_date)::int AS is_deceased
FROM core.patients p CROSS JOIN ref.study_period sp;

CREATE VIEW mart.dim_payer AS
SELECT payer_id, payer_name, ownership FROM core.payers;

-- Visit fact: one row per encounter in the window
CREATE VIEW mart.fact_encounter AS
SELECT e.encounter_id,
       e.patient_id,
       e.payer_id,
       e.start_ts::date                                AS visit_date,
       e.encounter_class                               AS care_setting,
       e.description                                   AS visit_type,
       COALESCE(e.reason_description, 'Routine / preventive') AS reason,
       e.total_claim_cost                              AS total_cost,
       e.payer_coverage                                AS payer_paid,
       e.total_claim_cost - e.payer_coverage           AS patient_paid,
       ROUND(EXTRACT(EPOCH FROM (e.stop_ts - e.start_ts)) / 3600.0, 2) AS duration_hours
FROM core.encounters e CROSS JOIN ref.study_period sp
WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date;

-- Prescription fact
CREATE VIEW mart.fact_prescription AS
SELECT m.medication_id,
       m.patient_id,
       m.payer_id,
       m.start_ts::date                    AS start_date,
       m.description                       AS drug,
       m.dispenses,
       m.total_cost,
       m.payer_coverage * m.dispenses      AS payer_paid,
       m.total_cost - m.payer_coverage * m.dispenses AS patient_paid
FROM core.medications m CROSS JOIN ref.study_period sp
WHERE m.start_ts::date BETWEEN sp.start_date AND sp.end_date;

-- Readmission fact: one row per index hospital episode (logic from Q4)
CREATE VIEW mart.fact_readmission AS
WITH stays AS (
    SELECT e.patient_id, e.start_ts, e.stop_ts, e.total_claim_cost, e.reason_description,
           CASE WHEN e.start_ts <= LAG(e.stop_ts) OVER pt + INTERVAL '1 day' THEN 0 ELSE 1 END AS new_episode
    FROM core.encounters e
    WHERE e.encounter_class = 'inpatient'
    WINDOW pt AS (PARTITION BY e.patient_id ORDER BY e.start_ts)
),
numbered AS (
    SELECT *, SUM(new_episode) OVER (PARTITION BY patient_id ORDER BY start_ts
                                     ROWS UNBOUNDED PRECEDING) AS episode_no
    FROM stays
),
episodes AS (
    SELECT patient_id, episode_no, MIN(start_ts) AS admit_ts, MAX(stop_ts) AS discharge_ts,
           SUM(total_claim_cost) AS episode_cost,
           (ARRAY_AGG(COALESCE(reason_description, 'No reason recorded') ORDER BY start_ts))[1] AS reason
    FROM numbered GROUP BY patient_id, episode_no
),
followed AS (
    SELECT ep.*, LEAD(admit_ts) OVER (PARTITION BY patient_id ORDER BY admit_ts) AS next_admit_ts
    FROM episodes ep
)
SELECT f.patient_id,
       f.admit_ts::date                    AS admit_date,
       f.discharge_ts::date                AS discharge_date,
       f.reason,
       f.episode_cost,
       COALESCE(f.next_admit_ts <= f.discharge_ts + INTERVAL '30 days', FALSE)::int AS is_readmitted_30d
FROM followed f
JOIN core.patients p USING (patient_id)
CROSS JOIN ref.study_period sp
WHERE f.discharge_ts::date BETWEEN sp.start_date AND sp.end_date - 30
  AND (p.death_date IS NULL OR p.death_date > f.discharge_ts::date);

-- Monthly membership by payer, for PMPM (logic from Q10)
CREATE VIEW mart.fact_member_month AS
SELECT DISTINCT t.payer_id, t.patient_id, m::date AS month
FROM ref.study_period sp
CROSS JOIN generate_series(sp.start_date, sp.end_date, INTERVAL '1 month') AS m
JOIN core.payer_transitions t
  ON t.coverage_start::date <= m::date
 AND (t.coverage_end IS NULL OR t.coverage_end::date > m::date);

-- Diabetes measure: one row per patient in the denominator (logic from Q8)
CREATE VIEW mart.fact_diabetes_measure AS
WITH my AS (
    SELECT (end_date - INTERVAL '1 year' + INTERVAL '1 day')::date AS my_start, end_date AS my_end
    FROM ref.study_period
),
den AS (
    SELECT p.patient_id,
           EXTRACT(YEAR FROM AGE(my.my_end, p.birth_date))::int AS age
    FROM core.patients p CROSS JOIN my
    WHERE EXTRACT(YEAR FROM AGE(my.my_end, p.birth_date)) BETWEEN 18 AND 75
      AND (p.death_date IS NULL OR p.death_date > my.my_end)
      AND EXISTS (SELECT 1 FROM core.conditions c
                  JOIN ref.value_sets vs ON vs.value_set = 'diabetes'
                   AND vs.code_system = c.code_system AND vs.code = c.code
                  WHERE c.patient_id = p.patient_id
                    AND c.start_date <= my.my_end
                    AND (c.stop_date IS NULL OR c.stop_date >= my.my_start))
),
latest AS (
    SELECT DISTINCT ON (o.patient_id) o.patient_id, o.observed_ts::date AS last_a1c_date, o.value_numeric AS last_a1c
    FROM core.observations o
    JOIN ref.value_sets vs ON vs.value_set = 'hba1c_test' AND vs.code = o.loinc_code
    CROSS JOIN my
    WHERE o.observed_ts::date BETWEEN my.my_start AND my.my_end
    ORDER BY o.patient_id, o.observed_ts DESC
)
SELECT d.patient_id,
       -- age bands used by the HEDIS-style measure (same as q08)
       CASE WHEN d.age < 45 THEN '18-44' WHEN d.age < 65 THEN '45-64' ELSE '65-75' END AS measure_age_band,
       l.last_a1c_date, l.last_a1c,
       (l.patient_id IS NOT NULL)::int          AS is_tested,
       COALESCE(l.last_a1c < 8.0, FALSE)::int   AS is_controlled
FROM den d LEFT JOIN latest l USING (patient_id);

-- Data quality log, so the dashboard can show the checks passed
CREATE VIEW mart.dq_summary AS
SELECT category, check_name, expected, actual, status, checked_at
FROM dq.check_results;
