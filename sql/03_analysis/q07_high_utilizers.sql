-- Q7. Who are the highest-cost patients, and what do they have in common?
-- Patients are split into 20 equal groups by total cost in the study
-- window (visits + prescriptions). The top group (top 5%) is compared with
-- everyone else on how common each chronic condition is. "Lift" = how many
-- times more common the condition is among the top 5%.
--
-- Techniques: NTILE(20), share-of-total, conditional aggregation,
--             EXISTS semi-joins, a ratio-of-rates (lift) calculation.

WITH sp AS (SELECT * FROM ref.study_period),
patient_cost AS (
    SELECT patient_id, SUM(cost) AS cost
    FROM (
        SELECT e.patient_id, e.total_claim_cost AS cost
        FROM core.encounters e CROSS JOIN sp
        WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
        UNION ALL
        SELECT m.patient_id, m.total_cost
        FROM core.medications m CROSS JOIN sp
        WHERE m.start_ts::date BETWEEN sp.start_date AND sp.end_date
    ) c
    GROUP BY patient_id
),
tiered AS (
    SELECT patient_id, cost,
           NTILE(20) OVER (ORDER BY cost DESC) = 1 AS is_top5
    FROM patient_cost
),
summary AS (
    SELECT COUNT(*) FILTER (WHERE is_top5)                       AS top5_patients,
           COUNT(*) FILTER (WHERE NOT is_top5)                   AS other_patients,
           ROUND(100.0 * SUM(cost) FILTER (WHERE is_top5) / SUM(cost), 1) AS top5_pct_of_cost,
           ROUND(AVG(cost) FILTER (WHERE is_top5), 0)            AS top5_avg_cost,
           ROUND(AVG(cost) FILTER (WHERE NOT is_top5), 0)        AS other_avg_cost
    FROM tiered
),
-- chronic conditions active at any point in the window
-- (findings, situations and one-off problems are left out)
chronic AS (
    SELECT DISTINCT c.patient_id, c.description AS condition
    FROM core.conditions c CROSS JOIN sp
    WHERE c.description LIKE '%(disorder)'
      AND c.start_date <= sp.end_date
      AND (c.stop_date IS NULL OR c.stop_date >= sp.start_date)
      AND c.stop_date IS NULL                     -- still active = chronic
),
prevalence AS (
    SELECT ch.condition,
           COUNT(*) FILTER (WHERE t.is_top5)     AS top5_with,
           COUNT(*) FILTER (WHERE NOT t.is_top5) AS others_with
    FROM chronic ch
    JOIN tiered t USING (patient_id)
    GROUP BY ch.condition
)
SELECT p.condition,
       p.top5_with,
       ROUND(100.0 * p.top5_with   / s.top5_patients, 1)  AS pct_of_top5,
       ROUND(100.0 * p.others_with / s.other_patients, 1) AS pct_of_others,
       ROUND((1.0 * p.top5_with / s.top5_patients)
             / NULLIF(1.0 * p.others_with / s.other_patients, 0), 1) AS lift,
       s.top5_patients, s.top5_pct_of_cost, s.top5_avg_cost, s.other_avg_cost
FROM prevalence p CROSS JOIN summary s
WHERE p.top5_with >= 5                            -- at least 5 top-5% patients
ORDER BY lift DESC NULLS FIRST, p.top5_with DESC
LIMIT 15;
