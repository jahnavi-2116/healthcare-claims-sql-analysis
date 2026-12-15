-- 01b_load_raw.sql
-- Load the Synthea CSVs into the raw layer. Run from the repo root with psql:
--   psql -d healthcare -v csv_dir="$PWD/data/raw" -f sql/01b_load_raw.sql
-- \copy runs on the client, so no server file permissions are needed.
-- (\copy does not expand psql variables, so we \cd into the folder first.)

\set ON_ERROR_STOP on
\timing on
\cd :csv_dir

\copy raw.patients            FROM 'patients.csv' WITH (FORMAT csv, HEADER true)
\copy raw.organizations       FROM 'organizations.csv' WITH (FORMAT csv, HEADER true)
\copy raw.providers           FROM 'providers.csv' WITH (FORMAT csv, HEADER true)
\copy raw.payers              FROM 'payers.csv' WITH (FORMAT csv, HEADER true)
\copy raw.payer_transitions   FROM 'payer_transitions.csv' WITH (FORMAT csv, HEADER true)
\copy raw.encounters          FROM 'encounters.csv' WITH (FORMAT csv, HEADER true)
\copy raw.conditions          FROM 'conditions.csv' WITH (FORMAT csv, HEADER true)
\copy raw.medications         FROM 'medications.csv' WITH (FORMAT csv, HEADER true)
\copy raw.procedures          FROM 'procedures.csv' WITH (FORMAT csv, HEADER true)
\copy raw.observations        FROM 'observations.csv' WITH (FORMAT csv, HEADER true)
\copy raw.immunizations       FROM 'immunizations.csv' WITH (FORMAT csv, HEADER true)
\copy raw.claims              FROM 'claims.csv' WITH (FORMAT csv, HEADER true)
\copy raw.claims_transactions FROM 'claims_transactions.csv' WITH (FORMAT csv, HEADER true)

ANALYZE;
