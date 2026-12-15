-- 03_data_quality.sql
-- Q1. Can we trust the data? Data quality and reconciliation checks.
--
-- Every check writes one row to dq.check_results with the value expected,
-- the value found and PASS / FAIL / INFO, so the audit trail is a table
-- you can query, export or put on a dashboard (the same idea as a UAT
-- reconciliation log in a system migration).
--
-- Techniques: anti-joins, COUNT(*) FILTER, CTE chains, UNION ALL,
--             set comparison, window functions (gaps and overlaps).

\set ON_ERROR_STOP on

DROP SCHEMA IF EXISTS dq CASCADE;
CREATE SCHEMA dq;

CREATE TABLE dq.check_results (
    check_id     SERIAL PRIMARY KEY,
    category     TEXT NOT NULL,
    check_name   TEXT NOT NULL,
    expected     NUMERIC,
    actual       NUMERIC,
    status       TEXT GENERATED ALWAYS AS (
                    CASE WHEN expected IS NULL THEN 'INFO'
                         WHEN expected = actual THEN 'PASS'
                         ELSE 'FAIL' END) STORED,
    note         TEXT,
    checked_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 1. Completeness: every raw row made it into core -------------------------
INSERT INTO dq.check_results (category, check_name, expected, actual)
SELECT 'Completeness', 'Row count raw vs core: ' || r.tbl, r.n_raw, c.n_core
FROM (
          SELECT 'patients' AS tbl, COUNT(*) AS n_raw FROM raw.patients
    UNION ALL SELECT 'organizations',       COUNT(*) FROM raw.organizations
    UNION ALL SELECT 'providers',           COUNT(*) FROM raw.providers
    UNION ALL SELECT 'payers',              COUNT(*) FROM raw.payers
    UNION ALL SELECT 'payer_transitions',   COUNT(*) FROM raw.payer_transitions
    UNION ALL SELECT 'encounters',          COUNT(*) FROM raw.encounters
    UNION ALL SELECT 'conditions',          COUNT(*) FROM raw.conditions
    UNION ALL SELECT 'medications',         COUNT(*) FROM raw.medications
    UNION ALL SELECT 'procedures',          COUNT(*) FROM raw.procedures
    UNION ALL SELECT 'observations',        COUNT(*) FROM raw.observations
    UNION ALL SELECT 'immunizations',       COUNT(*) FROM raw.immunizations
    UNION ALL SELECT 'claims',              COUNT(*) FROM raw.claims
    UNION ALL SELECT 'claims_transactions', COUNT(*) FROM raw.claims_transactions
) r
JOIN (
          SELECT 'patients' AS tbl, COUNT(*) AS n_core FROM core.patients
    UNION ALL SELECT 'organizations',       COUNT(*) FROM core.organizations
    UNION ALL SELECT 'providers',           COUNT(*) FROM core.providers
    UNION ALL SELECT 'payers',              COUNT(*) FROM core.payers
    UNION ALL SELECT 'payer_transitions',   COUNT(*) FROM core.payer_transitions
    UNION ALL SELECT 'encounters',          COUNT(*) FROM core.encounters
    UNION ALL SELECT 'conditions',          COUNT(*) FROM core.conditions
    UNION ALL SELECT 'medications',         COUNT(*) FROM core.medications
    UNION ALL SELECT 'procedures',          COUNT(*) FROM core.procedures
    UNION ALL SELECT 'observations',        COUNT(*) FROM core.observations
    UNION ALL SELECT 'immunizations',       COUNT(*) FROM core.immunizations
    UNION ALL SELECT 'claims',              COUNT(*) FROM core.claims
    UNION ALL SELECT 'claims_transactions', COUNT(*) FROM core.claims_transactions
) c USING (tbl);

-- 2. Uniqueness: duplicate business keys in the source ---------------------
INSERT INTO dq.check_results (category, check_name, expected, actual)
SELECT 'Uniqueness', 'Duplicate encounter IDs in source', 0,
       COUNT(*) - COUNT(DISTINCT id) FROM raw.encounters
UNION ALL
SELECT 'Uniqueness', 'Duplicate claim IDs in source', 0,
       COUNT(*) - COUNT(DISTINCT id) FROM raw.claims
UNION ALL
SELECT 'Uniqueness', 'Exact duplicate condition rows (same patient, encounter, code, date)', 0,
       COUNT(*) FROM (
           SELECT patient_id, encounter_id, code, start_date
           FROM core.conditions
           GROUP BY 1, 2, 3, 4 HAVING COUNT(*) > 1) d;

-- 3. Referential integrity: orphans (anti-joins) ----------------------------
INSERT INTO dq.check_results (category, check_name, expected, actual)
SELECT 'Referential integrity', 'Encounters with no matching patient', 0, COUNT(*)
FROM core.encounters e LEFT JOIN core.patients p USING (patient_id)
WHERE p.patient_id IS NULL
UNION ALL
SELECT 'Referential integrity', 'Encounters with no claim', 0, COUNT(*)
FROM core.encounters e
WHERE NOT EXISTS (SELECT 1 FROM core.claims c WHERE c.encounter_id = e.encounter_id)
UNION ALL
SELECT 'Referential integrity', 'Claims with no CHARGE line', 0, COUNT(*)
FROM core.claims c
WHERE NOT EXISTS (SELECT 1 FROM core.claims_transactions t
                  WHERE t.claim_id = c.claim_id AND t.transaction_type = 'CHARGE');

-- 4. Validity: values that should be impossible ------------------------------
INSERT INTO dq.check_results (category, check_name, expected, actual)
SELECT 'Validity', 'Encounters that end before they start', 0,
       COUNT(*) FILTER (WHERE stop_ts < start_ts) FROM core.encounters
UNION ALL
SELECT 'Validity', 'Encounters after the data extract date', 0,
       COUNT(*) FILTER (WHERE start_ts::date > sp.as_of_date)
FROM core.encounters CROSS JOIN ref.study_period sp
UNION ALL
-- Finding: Synthea records a "Death Certification" visit 1-14 days after
-- death. That is expected paperwork, so it is reported separately and only
-- clinical visits after death count as an error.
SELECT 'Validity', 'Clinical encounters after the patient''s death date', 0, COUNT(*)
FROM core.encounters e JOIN core.patients p USING (patient_id)
WHERE e.start_ts::date > p.death_date
  AND e.description <> 'Death Certification'
UNION ALL
SELECT 'Validity', 'Payer paid more than the encounter cost', 0,
       COUNT(*) FILTER (WHERE payer_coverage > total_claim_cost) FROM core.encounters
UNION ALL
SELECT 'Validity', 'Observations flagged numeric but not parseable', 0,
       COUNT(*) FILTER (WHERE value_type = 'numeric' AND value_numeric IS NULL)
FROM core.observations;

-- 5. Financial reconciliation ------------------------------------------------
-- Each encounter has one "visit" claim plus one claim per prescription.
-- The visit claim's CHARGE lines should add up to encounters.total_claim_cost.
WITH charge_lines AS (
    SELECT c.claim_id, c.encounter_id, t.amount,
           EXISTS (SELECT 1 FROM core.medications m
                   WHERE m.encounter_id = c.encounter_id
                     AND m.rxnorm_code = t.procedure_code) AS is_rx_line
    FROM core.claims c
    JOIN core.claims_transactions t
      ON t.claim_id = c.claim_id AND t.transaction_type = 'CHARGE'
),
claim_totals AS (
    SELECT claim_id, encounter_id, SUM(amount) AS charges,
           BOOL_AND(is_rx_line) AS is_rx_claim
    FROM charge_lines
    GROUP BY claim_id, encounter_id
),
visit_claims AS (
    SELECT encounter_id, SUM(charges) AS visit_charges, COUNT(*) AS n_visit_claims
    FROM claim_totals
    WHERE NOT is_rx_claim
    GROUP BY encounter_id
)
INSERT INTO dq.check_results (category, check_name, expected, actual, note)
SELECT 'Reconciliation', 'Encounters whose cost matches their visit-claim charges (to the cent)',
       COUNT(*),
       COUNT(*) FILTER (WHERE ABS(e.total_claim_cost - COALESCE(v.visit_charges, 0)) < 0.005),
       'Prescription claims are excluded: they are billed as separate claims'
FROM core.encounters e
LEFT JOIN visit_claims v USING (encounter_id)
UNION ALL
SELECT 'Reconciliation', 'Encounters with exactly one visit claim',
       (SELECT COUNT(*) FROM core.encounters),
       (SELECT COUNT(*) FROM visit_claims WHERE n_visit_claims = 1), NULL;

-- Ledger balance: on every claim, line-level charges = line-level payments,
-- and the claim header's outstanding balance should agree with the lines.
WITH ledger AS (
    SELECT t.claim_id,
           SUM(t.amount)   FILTER (WHERE t.transaction_type = 'CHARGE')  AS charges,
           SUM(t.payments) FILTER (WHERE t.transaction_type = 'PAYMENT') AS payments
    FROM core.claims_transactions t
    GROUP BY t.claim_id
)
INSERT INTO dq.check_results (category, check_name, expected, actual, note)
SELECT 'Reconciliation', 'Claims where line charges = line payments',
       COUNT(*),
       COUNT(*) FILTER (WHERE ABS(l.charges - COALESCE(l.payments, 0)) < 0.005),
       NULL
FROM ledger l
UNION ALL
-- Finding: on the open (BILLED) claims the header still shows a balance
-- even though the lines are paid in full. Reported, not "fixed": the
-- analysis uses line-level amounts, which reconcile.
SELECT 'Reconciliation', 'Claim headers showing a balance the line ledger does not',
       NULL,
       COUNT(*) FILTER (WHERE COALESCE(c.outstanding_primary, 0)
                            + COALESCE(c.outstanding_secondary, 0)
                            + COALESCE(c.outstanding_patient, 0) > 0
                          AND ABS(l.charges - COALESCE(l.payments, 0)) < 0.005),
       'Source inconsistency on open claims; analysis uses line-level amounts'
FROM ledger l JOIN core.claims c USING (claim_id);

-- 6. Coverage history: overlapping plan periods per patient (window LAG) ----
WITH ordered AS (
    SELECT patient_id, coverage_start, coverage_end,
           LAG(coverage_end) OVER (PARTITION BY patient_id ORDER BY coverage_start) AS prev_end
    FROM core.payer_transitions
)
INSERT INTO dq.check_results (category, check_name, expected, actual)
SELECT 'Consistency', 'Coverage periods that overlap the previous period', 0,
       COUNT(*) FILTER (WHERE coverage_start < prev_end)
FROM ordered;

-- 7. Informational profile ---------------------------------------------------
INSERT INTO dq.check_results (category, check_name, actual, note)
SELECT 'Profile', 'Claims still open (status BILLED)',
       COUNT(*) FILTER (WHERE status_primary = 'BILLED' OR status_patient = 'BILLED'), NULL
FROM core.claims
UNION ALL
SELECT 'Profile', 'Death certification visits dated after death',
       COUNT(*), 'Expected Synthea behaviour, excluded from the validity check'
FROM core.encounters e JOIN core.patients p USING (patient_id)
WHERE e.start_ts::date > p.death_date AND e.description = 'Death Certification'
UNION ALL
SELECT 'Profile', 'Encounters with no reason code (%)',
       ROUND(100.0 * COUNT(*) FILTER (WHERE reason_code IS NULL) / COUNT(*), 1),
       'Expected: wellness and routine visits have no reason'
FROM core.encounters;

-- Summary --------------------------------------------------------------------
SELECT category, check_name, expected, actual, status
FROM dq.check_results
ORDER BY check_id;

SELECT status, COUNT(*) AS checks
FROM dq.check_results
GROUP BY status
ORDER BY status;
