-- Q4. How often are inpatients readmitted within 30 days, and after what?
--
-- Method
-- 1. Stays that start within 1 day of the previous discharge are treated
--    as one hospital episode (a transfer or a staged procedure, such as a
--    diagnostic admission followed by surgery), the way CMS links transfers.
--    This is a classic "gaps and islands" problem.
-- 2. An index episode is one discharged in the study window. It counts as
--    readmitted when the patient's next episode starts within 30 days
--    (all-cause, like CMS's Hospital Readmissions Reduction Program).
-- 3. Episodes discharged in the last 30 days of the window (incomplete
--    follow-up) and patients who died during the stay are excluded.
--
-- Techniques: LAG() + running SUM() to build islands, LEAD() over a
--             patient timeline, interval arithmetic, GROUPING SETS for
--             overall / by year / by reason in one pass.

WITH sp AS (SELECT * FROM ref.study_period),
stays AS (
    SELECT e.patient_id, e.start_ts, e.stop_ts, e.total_claim_cost,
           e.reason_description,
           -- 1 when this stay starts a new episode, 0 when it continues one
           CASE WHEN e.start_ts <= LAG(e.stop_ts) OVER pt + INTERVAL '1 day'
                THEN 0 ELSE 1 END AS new_episode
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
    SELECT patient_id, episode_no,
           MIN(start_ts)                 AS admit_ts,
           MAX(stop_ts)                  AS discharge_ts,
           COUNT(*)                      AS linked_stays,
           SUM(total_claim_cost)         AS episode_cost,
           -- reason of the first stay in the episode
           (ARRAY_AGG(COALESCE(reason_description, 'No reason recorded')
                      ORDER BY start_ts))[1] AS reason
    FROM numbered
    GROUP BY patient_id, episode_no
),
followed AS (
    SELECT ep.*,
           LEAD(admit_ts) OVER (PARTITION BY patient_id ORDER BY admit_ts) AS next_admit_ts
    FROM episodes ep
),
index_episodes AS (
    SELECT f.*,
           f.next_admit_ts <= f.discharge_ts + INTERVAL '30 days' AS readmitted_30d,
           EXTRACT(EPOCH FROM f.next_admit_ts - f.discharge_ts) / 86400.0 AS days_to_readmit
    FROM followed f
    JOIN core.patients p USING (patient_id)
    CROSS JOIN sp
    WHERE f.discharge_ts::date BETWEEN sp.start_date AND sp.end_date - 30
      AND (p.death_date IS NULL OR p.death_date > f.discharge_ts::date)
)
SELECT CASE WHEN GROUPING(reason) = 0 THEN 'By reason'
            WHEN GROUPING(EXTRACT(YEAR FROM discharge_ts)) = 0 THEN 'By year'
            ELSE 'Overall' END                                     AS breakdown,
       EXTRACT(YEAR FROM discharge_ts)::int                        AS discharge_year,
       reason,
       COUNT(*)                                                    AS index_episodes,
       SUM(linked_stays - 1)                                       AS transfers_linked,
       COUNT(*) FILTER (WHERE readmitted_30d)                      AS readmissions,
       ROUND(100.0 * COUNT(*) FILTER (WHERE readmitted_30d) / COUNT(*), 1) AS readmit_rate_pct,
       ROUND(AVG(days_to_readmit) FILTER (WHERE readmitted_30d), 1)        AS avg_days_to_readmit,
       ROUND(AVG(episode_cost), 0)                                 AS avg_episode_cost
FROM index_episodes
GROUP BY GROUPING SETS ((), (EXTRACT(YEAR FROM discharge_ts)), (reason))
HAVING GROUPING(reason) = 1 OR COUNT(*) >= 5        -- hide reason groups under 5 episodes
ORDER BY breakdown DESC, discharge_year, readmit_rate_pct DESC NULLS LAST, index_episodes DESC;
