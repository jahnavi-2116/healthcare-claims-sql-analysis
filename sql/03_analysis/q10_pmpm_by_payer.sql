-- Q10. What does each payer spend per member per month (PMPM)?
-- PMPM is the standard way health plans compare cost: total paid divided
-- by member months (one member enrolled for one month = one member month).
--
-- Member months come from the coverage history: a patient counts in a
-- month if a plan with that payer covered the first day of the month.
-- Paid amounts are what the payer covered on visits and prescriptions
-- (prescriptions are counted in the month they were started).
--
-- Techniques: generate_series() month spine joined to date ranges
--             (range overlap), aggregating two fact sources separately
--             before joining (avoids double counting), YoY change with LAG().

WITH sp AS (SELECT * FROM ref.study_period),
months AS (
    SELECT generate_series(sp.start_date, sp.end_date, INTERVAL '1 month')::date AS month
    FROM sp
),
member_months AS (
    SELECT t.payer_id, EXTRACT(YEAR FROM m.month)::int AS yr,
           COUNT(DISTINCT (t.patient_id, m.month))      AS member_months
    FROM months m
    JOIN core.payer_transitions t
      ON t.coverage_start::date <= m.month
     AND (t.coverage_end IS NULL OR t.coverage_end::date > m.month)
    GROUP BY 1, 2
),
paid AS (
    SELECT payer_id, yr, SUM(paid) AS paid, SUM(cost) AS cost
    FROM (
        SELECT e.payer_id, EXTRACT(YEAR FROM e.start_ts)::int AS yr,
               e.payer_coverage AS paid, e.total_claim_cost AS cost
        FROM core.encounters e CROSS JOIN sp
        WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
        UNION ALL
        SELECT m.payer_id, EXTRACT(YEAR FROM m.start_ts)::int,
               m.payer_coverage * m.dispenses, m.total_cost
        FROM core.medications m CROSS JOIN sp
        WHERE m.start_ts::date BETWEEN sp.start_date AND sp.end_date
    ) x
    GROUP BY 1, 2
),
pmpm AS (
    SELECT py.payer_name, py.ownership, mm.yr,
           mm.member_months,
           COALESCE(pd.paid, 0) AS paid,
           COALESCE(pd.cost, 0) AS cost,
           COALESCE(pd.paid, 0) / mm.member_months AS paid_pmpm,
           COALESCE(pd.cost, 0) / mm.member_months AS cost_pmpm
    FROM member_months mm
    JOIN core.payers py USING (payer_id)
    LEFT JOIN paid pd USING (payer_id, yr)
)
SELECT payer_name,
       ownership,
       yr                                         AS year,
       member_months,
       ROUND(paid, 0)                             AS payer_paid,
       ROUND(paid_pmpm, 2)                        AS paid_pmpm,
       ROUND(cost_pmpm, 2)                        AS total_cost_pmpm,
       ROUND(100.0 * (paid_pmpm - LAG(paid_pmpm) OVER w)
             / NULLIF(LAG(paid_pmpm) OVER w, 0), 1) AS paid_pmpm_yoy_pct
FROM pmpm
WHERE yr >= 2024                                  -- full calendar years only
WINDOW w AS (PARTITION BY payer_name ORDER BY yr)
ORDER BY payer_name, yr;
