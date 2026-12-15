-- Q8. Are diabetic patients getting their HbA1c tested, and is it controlled?
-- Modeled on the HEDIS "Glycemic Status Assessment for Patients with
-- Diabetes" measure, simplified:
--   Denominator: patients aged 18-75 at the end of the measurement year,
--                alive, with an active diabetes diagnosis (SNOMED value set).
--   Numerator 1: at least one HbA1c test (LOINC 4548-4) in the
--                measurement year (the last 12 months of the window).
--   Numerator 2: most recent HbA1c in the year is below 8.0%.
--   Care gap:    patients in the denominator with no test in the year.
--
-- Note: Synthea's diabetes model treats almost every patient to target,
-- so the control rate is unrealistically high. The testing gap is the
-- more useful result here.
--
-- Techniques: value-set joins, EXISTS, DISTINCT ON for "latest value per
--             patient", LEFT JOIN to keep untested patients, FILTER counts.

WITH sp AS (SELECT * FROM ref.study_period),
my AS (                                   -- measurement year
    SELECT (sp.end_date - INTERVAL '1 year' + INTERVAL '1 day')::date AS my_start,
           sp.end_date                                                AS my_end
    FROM sp
),
denominator AS (
    SELECT p.patient_id,
           EXTRACT(YEAR FROM AGE(my.my_end, p.birth_date))::int AS age
    FROM core.patients p CROSS JOIN my
    WHERE EXTRACT(YEAR FROM AGE(my.my_end, p.birth_date)) BETWEEN 18 AND 75
      AND (p.death_date IS NULL OR p.death_date > my.my_end)
      AND EXISTS (
          SELECT 1
          FROM core.conditions c
          JOIN ref.value_sets vs
            ON vs.value_set = 'diabetes'
           AND vs.code_system = c.code_system
           AND vs.code = c.code
          WHERE c.patient_id = p.patient_id
            AND c.start_date <= my.my_end
            AND (c.stop_date IS NULL OR c.stop_date >= my.my_start))
),
latest_a1c AS (
    SELECT DISTINCT ON (o.patient_id)
           o.patient_id, o.observed_ts, o.value_numeric AS a1c
    FROM core.observations o
    JOIN ref.value_sets vs
      ON vs.value_set = 'hba1c_test' AND vs.code = o.loinc_code
    CROSS JOIN my
    WHERE o.observed_ts::date BETWEEN my.my_start AND my.my_end
    ORDER BY o.patient_id, o.observed_ts DESC
),
scored AS (
    SELECT d.patient_id, d.age, l.a1c,
           l.patient_id IS NOT NULL AS tested,
           l.a1c < 8.0              AS controlled,
           CASE WHEN d.age < 45 THEN '18-44'
                WHEN d.age < 65 THEN '45-64'
                ELSE '65-75' END    AS age_band
    FROM denominator d
    LEFT JOIN latest_a1c l USING (patient_id)
)
SELECT COALESCE(age_band, 'All ages')                                  AS age_band,
       COUNT(*)                                                         AS diabetic_patients,
       COUNT(*) FILTER (WHERE tested)                                   AS tested,
       ROUND(100.0 * COUNT(*) FILTER (WHERE tested) / COUNT(*), 1)      AS testing_rate_pct,
       COUNT(*) FILTER (WHERE NOT tested)                               AS care_gap_patients,
       COUNT(*) FILTER (WHERE controlled)                               AS controlled_below_8,
       ROUND(100.0 * COUNT(*) FILTER (WHERE controlled)
             / NULLIF(COUNT(*) FILTER (WHERE tested), 0), 1)            AS control_rate_pct_of_tested,
       ROUND(AVG(a1c), 2)                                               AS avg_latest_a1c
FROM scored
GROUP BY ROLLUP (age_band)
ORDER BY age_band NULLS LAST;
