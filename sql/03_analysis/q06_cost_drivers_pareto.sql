-- Q6. Which conditions drive most of the spending? (Pareto / 80-20)
-- Visit cost in the study window grouped by the reason for the visit,
-- ranked, with a running share of total cost. Rows up to the 80% line are
-- flagged as the "vital few".
--
-- Techniques: DENSE_RANK(), running total with SUM() OVER (ORDER BY ...
--             ROWS UNBOUNDED PRECEDING), share-of-total, CASE flags.

WITH sp AS (SELECT * FROM ref.study_period),
by_reason AS (
    SELECT COALESCE(e.reason_description, 'Routine / preventive (no reason recorded)') AS reason,
           COUNT(*)                     AS visits,
           COUNT(DISTINCT e.patient_id) AS patients,
           SUM(e.total_claim_cost)      AS cost
    FROM core.encounters e CROSS JOIN sp
    WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
    GROUP BY 1
),
ranked AS (
    SELECT *,
           DENSE_RANK() OVER (ORDER BY cost DESC)                         AS cost_rank,
           100.0 * cost / SUM(cost) OVER ()                               AS pct_of_cost,
           100.0 * SUM(cost) OVER (ORDER BY cost DESC, reason
                                   ROWS UNBOUNDED PRECEDING) / SUM(cost) OVER () AS cumulative_pct
    FROM by_reason
)
SELECT cost_rank,
       reason,
       visits,
       patients,
       ROUND(cost, 0)                  AS cost,
       ROUND(cost / visits, 0)         AS cost_per_visit,
       ROUND(pct_of_cost, 1)           AS pct_of_cost,
       ROUND(cumulative_pct, 1)        AS cumulative_pct,
       -- a row is in the vital few if the running total had not yet hit 80%
       -- before it was added
       (cumulative_pct - pct_of_cost) < 80 AS in_top_80pct
FROM ranked
ORDER BY cost_rank
LIMIT 25;
