-- Q4b. Sensitivity check: how much does linking transfers change the rate?
-- Same 30-day rule as Q4, computed two ways side by side:
--   "Stays counted separately" treats every inpatient stay as its own index
--   stay, so a same-day transfer looks like a readmission.
--   "Transfers linked into episodes" is the method used in Q4.
--
-- Techniques: LEAD(), LAG() + running SUM() islands, UNION ALL of two
--             methods into one comparison table.

WITH sp AS (SELECT * FROM ref.study_period),
stays AS (
    SELECT e.patient_id, e.start_ts, e.stop_ts,
           LEAD(e.start_ts) OVER pt AS next_admit_ts,
           CASE WHEN e.start_ts <= LAG(e.stop_ts) OVER pt + INTERVAL '1 day'
                THEN 0 ELSE 1 END   AS new_episode
    FROM core.encounters e
    WHERE e.encounter_class = 'inpatient'
    WINDOW pt AS (PARTITION BY e.patient_id ORDER BY e.start_ts)
),
episodes AS (
    SELECT patient_id, MIN(start_ts) AS admit_ts, MAX(stop_ts) AS discharge_ts
    FROM (SELECT *, SUM(new_episode) OVER (PARTITION BY patient_id ORDER BY start_ts
                                           ROWS UNBOUNDED PRECEDING) AS episode_no
          FROM stays) s
    GROUP BY patient_id, episode_no
),
both_methods AS (
    SELECT 'Stays counted separately' AS method, patient_id,
           stop_ts AS discharge_ts, next_admit_ts
    FROM stays
    UNION ALL
    SELECT 'Transfers linked into episodes', patient_id, discharge_ts,
           LEAD(admit_ts) OVER (PARTITION BY patient_id ORDER BY admit_ts)
    FROM episodes
)
SELECT b.method,
       COUNT(*)                                                         AS index_events,
       COUNT(*) FILTER (WHERE b.next_admit_ts <= b.discharge_ts + INTERVAL '30 days') AS readmissions,
       ROUND(100.0 * COUNT(*) FILTER (WHERE b.next_admit_ts <= b.discharge_ts + INTERVAL '30 days')
             / COUNT(*), 1)                                             AS readmit_rate_pct
FROM both_methods b
JOIN core.patients p USING (patient_id)
CROSS JOIN sp
WHERE b.discharge_ts::date BETWEEN sp.start_date AND sp.end_date - 30
  AND (p.death_date IS NULL OR p.death_date > b.discharge_ts::date)
GROUP BY b.method
ORDER BY readmit_rate_pct DESC;
