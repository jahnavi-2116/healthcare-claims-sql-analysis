-- Q9. Which facilities cost more than expected for the care they deliver?
-- A hospital that sees sicker patients will cost more per visit, so raw
-- cost per visit is unfair. This query uses a case-mix adjusted
-- observed-to-expected (O/E) ratio:
--   expected cost of a visit = average cost of all visits of the same type
--                              (care setting + visit code) in the window
--   O/E = facility's actual cost / sum of its visits' expected costs
-- O/E above 1.00 means the facility costs more than peers for the same mix
-- of visits; below 1.00 means less. Facilities with fewer than 100 visits
-- are left out as too small to judge.
--
-- Facility names are masked. Synthea assigns patients to real Michigan
-- facilities taken from public directories, but every cost here is
-- simulated, so naming a real hospital next to a "costs more" result
-- would be misleading.
--
-- Techniques: AVG() OVER (PARTITION BY ...) as a per-row benchmark,
--             ratio of sums, RANK() and NTILE() for quartiles, HAVING.

WITH sp AS (SELECT * FROM ref.study_period),
visits AS (
    SELECT e.organization_id,
           e.encounter_class,
           e.total_claim_cost,
           AVG(e.total_claim_cost) OVER (PARTITION BY e.encounter_class, e.code) AS expected_cost
    FROM core.encounters e
    CROSS JOIN sp
    WHERE e.start_ts::date BETWEEN sp.start_date AND sp.end_date
),
by_facility AS (
    SELECT v.organization_id,
           COUNT(*)                                                AS visits,
           COUNT(*) FILTER (WHERE v.encounter_class IN ('inpatient', 'emergency')) AS acute_visits,
           SUM(v.total_claim_cost)                                 AS observed_cost,
           SUM(v.expected_cost)                                    AS expected_cost
    FROM visits v
    GROUP BY v.organization_id
    HAVING COUNT(*) >= 100
)
SELECT RANK() OVER (ORDER BY f.observed_cost / f.expected_cost DESC) AS oe_rank,
       'Facility ' || LPAD(DENSE_RANK() OVER (ORDER BY f.organization_id)::text, 2, '0') AS facility,
       f.visits,
       ROUND(100.0 * f.acute_visits / f.visits, 1)                  AS pct_acute_visits,
       ROUND(f.observed_cost / f.visits, 0)                         AS cost_per_visit,
       ROUND(f.expected_cost / f.visits, 0)                         AS expected_cost_per_visit,
       ROUND(f.observed_cost / f.expected_cost, 2)                  AS oe_ratio,
       ROUND(f.observed_cost - f.expected_cost, 0)                  AS cost_above_expected,
       NTILE(4) OVER (ORDER BY f.observed_cost / f.expected_cost)   AS oe_quartile
FROM by_facility f
ORDER BY oe_rank;
