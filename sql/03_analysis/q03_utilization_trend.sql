-- Q3. How is utilization changing?
-- Monthly visits by care setting, with month-over-month change and a
-- 3-month rolling average to smooth out noise.
--
-- Techniques: generate_series() calendar spine (so months with zero
--             visits still appear), CROSS JOIN, DATE_TRUNC, LAG(),
--             moving average with a ROWS window frame.

WITH sp AS (SELECT * FROM ref.study_period),
months AS (
    SELECT generate_series(sp.start_date, sp.end_date, INTERVAL '1 month')::date AS month
    FROM sp
),
settings AS (
    SELECT DISTINCT encounter_class FROM core.encounters
),
visits AS (
    SELECT DATE_TRUNC('month', e.start_ts)::date AS month,
           e.encounter_class,
           COUNT(*)                AS visits,
           SUM(e.total_claim_cost) AS cost
    FROM core.encounters e
    CROSS JOIN sp
    WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
    GROUP BY 1, 2
),
spine AS (
    SELECT m.month, s.encounter_class,
           COALESCE(v.visits, 0) AS visits,
           COALESCE(v.cost, 0)   AS cost
    FROM months m
    CROSS JOIN settings s
    LEFT JOIN visits v USING (month, encounter_class)
)
SELECT month,
       encounter_class,
       visits,
       visits - LAG(visits) OVER w                                    AS mom_change,
       ROUND(100.0 * (visits - LAG(visits) OVER w)
             / NULLIF(LAG(visits) OVER w, 0), 1)                       AS mom_pct,
       ROUND(AVG(visits) OVER (w ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 1)
                                                                       AS rolling_3m_avg,
       ROUND(cost, 2)                                                  AS cost
FROM spine
WINDOW w AS (PARTITION BY encounter_class ORDER BY month)
ORDER BY encounter_class, month;
