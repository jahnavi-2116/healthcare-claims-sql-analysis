-- 02b_transform_load.sql
-- Cast raw TEXT into typed core tables. NULLIF(x, '') turns empty strings
-- into NULLs before casting; any value that cannot be cast makes the load
-- fail loudly instead of silently dropping rows.

\set ON_ERROR_STOP on
\timing on

BEGIN;

INSERT INTO core.patients
SELECT id::uuid, birthdate::date, NULLIF(deathdate, '')::date, gender,
       race, ethnicity, NULLIF(marital, ''), city, county, state, zip,
       NULLIF(income, '')::int,
       healthcare_expenses::numeric(14,2), healthcare_coverage::numeric(14,2)
FROM raw.patients;

INSERT INTO core.organizations
SELECT id::uuid, name, city, state, zip, revenue::numeric(14,2), utilization::int
FROM raw.organizations;

INSERT INTO core.providers
SELECT id::uuid, organization::uuid, gender, speciality, city, state
FROM raw.providers;

INSERT INTO core.payers
SELECT id::uuid, name, ownership
FROM raw.payers;

INSERT INTO core.payer_transitions
    (patient_id, member_id, coverage_start, coverage_end, payer_id, secondary_payer_id, plan_ownership)
SELECT patient::uuid, NULLIF(memberid, '')::uuid, start_date::timestamptz,
       NULLIF(end_date, '')::timestamptz, payer::uuid,
       NULLIF(secondary_payer, '')::uuid, NULLIF(plan_ownership, '')
FROM raw.payer_transitions;

INSERT INTO core.encounters
SELECT id::uuid, patient::uuid, organization::uuid, provider::uuid, payer::uuid,
       start::timestamptz, NULLIF(stop, '')::timestamptz, encounterclass, code, description,
       base_encounter_cost::numeric(14,2), total_claim_cost::numeric(14,2),
       payer_coverage::numeric(14,2), NULLIF(reasoncode, ''), NULLIF(reasondescription, '')
FROM raw.encounters;

INSERT INTO core.conditions
    (patient_id, encounter_id, start_date, stop_date, code_system, code, description)
SELECT patient::uuid, encounter::uuid, start::date, NULLIF(stop, '')::date, system, code, description
FROM raw.conditions;

INSERT INTO core.medications
    (patient_id, payer_id, encounter_id, start_ts, stop_ts, rxnorm_code, description,
     base_cost, payer_coverage, dispenses, total_cost, reason_code, reason_description)
SELECT patient::uuid, payer::uuid, encounter::uuid, start::timestamptz, NULLIF(stop, '')::timestamptz,
       code, description, base_cost::numeric(14,2), payer_coverage::numeric(14,2),
       dispenses::int, totalcost::numeric(14,2), NULLIF(reasoncode, ''), NULLIF(reasondescription, '')
FROM raw.medications;

INSERT INTO core.procedures
    (patient_id, encounter_id, start_ts, stop_ts, code_system, code, description,
     base_cost, reason_code, reason_description)
SELECT patient::uuid, encounter::uuid, start::timestamptz, NULLIF(stop, '')::timestamptz,
       system, code, description, base_cost::numeric(14,2),
       NULLIF(reasoncode, ''), NULLIF(reasondescription, '')
FROM raw.procedures;

-- Observations hold both numbers and text (e.g. smoking status), so the
-- numeric copy is filled only when the source says the value is numeric.
INSERT INTO core.observations
    (patient_id, encounter_id, observed_ts, category, loinc_code, description,
     value_text, value_numeric, units, value_type)
SELECT patient::uuid, NULLIF(encounter, '')::uuid, date::timestamptz, NULLIF(category, ''),
       code, description, value,
       CASE WHEN type = 'numeric' AND value ~ '^-?[0-9]+(\.[0-9]+)?$' THEN value::numeric END,
       NULLIF(units, ''), type
FROM raw.observations;

INSERT INTO core.immunizations
    (patient_id, encounter_id, administered_ts, cvx_code, description, base_cost)
SELECT patient::uuid, encounter::uuid, date::timestamptz, code, description, base_cost::numeric(14,2)
FROM raw.immunizations;

INSERT INTO core.claims
SELECT id::uuid, patientid::uuid, providerid::uuid, appointmentid::uuid,
       NULLIF(primarypatientinsuranceid, '')::uuid, NULLIF(secondarypatientinsuranceid, '')::uuid,
       NULLIF(departmentid, '')::int,
       NULLIF(diagnosis1, ''), NULLIF(diagnosis2, ''), NULLIF(diagnosis3, ''), NULLIF(diagnosis4, ''),
       servicedate::timestamptz,
       NULLIF(status1, ''), NULLIF(status2, ''), NULLIF(statusp, ''),
       NULLIF(outstanding1, '')::numeric(14,2), NULLIF(outstanding2, '')::numeric(14,2),
       NULLIF(outstandingp, '')::numeric(14,2),
       NULLIF(lastbilleddate1, '')::timestamptz, NULLIF(lastbilleddatep, '')::timestamptz,
       NULLIF(healthcareclaimtypeid1, '')::smallint
FROM raw.claims;

INSERT INTO core.claims_transactions
SELECT id::uuid, claimid::uuid, NULLIF(chargeid, '')::int, patientid::uuid,
       NULLIF(appointmentid, '')::uuid, type,
       NULLIF(amount, '')::numeric(14,2), NULLIF(method, ''),
       NULLIF(fromdate, '')::timestamptz, NULLIF(todate, '')::timestamptz,
       NULLIF(placeofservice, '')::uuid, NULLIF(procedurecode, ''), NULLIF(notes, ''),
       NULLIF(units, '')::int, NULLIF(unitamount, '')::numeric(14,2),
       NULLIF(payments, '')::numeric(14,2), NULLIF(adjustments, '')::numeric(14,2),
       NULLIF(transfers, '')::numeric(14,2), NULLIF(outstanding, '')::numeric(14,2),
       NULLIF(transfertype, ''), NULLIF(providerid, '')::uuid
FROM raw.claims_transactions;

COMMIT;
