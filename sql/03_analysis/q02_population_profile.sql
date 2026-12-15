-- Q2. Who are our patients?
-- Active population (at least one visit in the study window, alive at the
-- end of it) by age band, gender and the payer that covered them on the
-- last day of the window.
--
-- Techniques: CTEs, CASE bucketing, AGE() date math, a correlated
--             LATERAL lookup, conditional aggregates (FILTER), ROLLUP
--             for the total row, ordered-set aggregate MODE().

WITH sp AS (SELECT * FROM ref.study_period),
active AS (
    SELECT DISTINCT e.patient_id
    FROM core.encounters e
    CROSS JOIN sp
    WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
),
profile AS (
    SELECT p.patient_id,
           p.gender,
           EXTRACT(YEAR FROM AGE(sp.end_date, p.birth_date))::int AS age,
           COALESCE(pay.payer_name, 'No coverage record') AS payer_name,
           COALESCE(pay.ownership, 'NONE')              AS payer_type
    FROM active a
    JOIN core.patients p USING (patient_id)
    CROSS JOIN sp
    -- the plan in force on the last day of the window (latest start wins)
    LEFT JOIN LATERAL (
        SELECT py.payer_name, py.ownership
        FROM core.payer_transitions t
        JOIN core.payers py USING (payer_id)
        WHERE t.patient_id = p.patient_id
          AND t.coverage_start::date <= sp.end_date
          AND (t.coverage_end IS NULL OR t.coverage_end::date >= sp.end_date)
        ORDER BY t.coverage_start DESC
        LIMIT 1
    ) pay ON TRUE
    WHERE p.death_date IS NULL OR p.death_date > sp.end_date
),
banded AS (
    SELECT *,
           CASE WHEN age < 18 THEN '0-17'
                WHEN age < 35 THEN '18-34'
                WHEN age < 50 THEN '35-49'
                WHEN age < 65 THEN '50-64'
                ELSE '65+' END AS age_band
    FROM profile
)
SELECT age_band,
       COUNT(*)                                              AS patients,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM banded), 1) AS pct_of_patients,
       COUNT(*) FILTER (WHERE gender = 'F')                  AS female,
       COUNT(*) FILTER (WHERE gender = 'M')                  AS male,
       ROUND(AVG(age), 1)                                    AS avg_age,
       COUNT(*) FILTER (WHERE payer_type = 'GOVERNMENT')     AS government_plan,
       COUNT(*) FILTER (WHERE payer_type = 'PRIVATE')        AS private_plan,
       COUNT(*) FILTER (WHERE payer_type IN ('NO_INSURANCE', 'NONE')) AS uninsured,
       MODE() WITHIN GROUP (ORDER BY payer_name)             AS most_common_payer
FROM banded
GROUP BY ROLLUP (age_band)
ORDER BY age_band NULLS LAST;
