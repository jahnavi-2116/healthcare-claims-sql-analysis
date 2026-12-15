-- Q5. What does care cost, and how much does each payer cover?
-- Visit costs and prescription costs in the study window, split into what
-- the payer paid and what the patient paid out of pocket.
--
-- Payer names are Synthea's built-in plan list. Their coverage levels are
-- simulation settings, not the real companies' benefits.
--
-- Techniques: UNION ALL to stack two cost sources, multi-table joins,
--             NULLIF to avoid divide-by-zero, ROLLUP for a grand total,
--             RANK() on a computed ratio.

WITH sp AS (SELECT * FROM ref.study_period),
costs AS (
    SELECT e.payer_id, e.patient_id, 'Visits' AS source,
           e.total_claim_cost AS total_cost, e.payer_coverage AS payer_paid
    FROM core.encounters e CROSS JOIN sp
    WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
    UNION ALL
    SELECT m.payer_id, m.patient_id, 'Prescriptions',
           m.total_cost, m.payer_coverage * m.dispenses
    FROM core.medications m CROSS JOIN sp
    WHERE m.start_ts::date BETWEEN sp.start_date AND sp.end_date
),
by_payer AS (
    SELECT COALESCE(py.payer_name, 'All payers')            AS payer_name,
           COALESCE(py.ownership, '')                       AS ownership,
           COUNT(DISTINCT c.patient_id)                     AS patients,
           SUM(c.total_cost) FILTER (WHERE source = 'Visits')        AS visit_cost,
           SUM(c.total_cost) FILTER (WHERE source = 'Prescriptions') AS rx_cost,
           SUM(c.total_cost)                                AS total_cost,
           SUM(c.payer_paid)                                AS payer_paid,
           SUM(c.total_cost - c.payer_paid)                 AS patient_paid,
           GROUPING(py.payer_name)                          AS is_total
    FROM costs c
    JOIN core.payers py USING (payer_id)
    GROUP BY ROLLUP ((py.payer_name, py.ownership))
)
SELECT payer_name,
       ownership,
       patients,
       ROUND(visit_cost, 0)                                   AS visit_cost,
       ROUND(rx_cost, 0)                                      AS rx_cost,
       ROUND(total_cost, 0)                                   AS total_cost,
       ROUND(payer_paid, 0)                                   AS payer_paid,
       ROUND(patient_paid, 0)                                 AS patient_paid,
       ROUND(100.0 * payer_paid / NULLIF(total_cost, 0), 1)   AS coverage_pct,
       ROUND(patient_paid / NULLIF(patients, 0), 0)           AS out_of_pocket_per_patient,
       CASE WHEN is_total = 0 THEN
           RANK() OVER (PARTITION BY is_total ORDER BY payer_paid / NULLIF(total_cost, 0) DESC)
       END                                                    AS coverage_rank
FROM by_payer
ORDER BY is_total, total_cost DESC;
