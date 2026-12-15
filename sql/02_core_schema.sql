-- 02_core_schema.sql
-- Core (analytics) layer: typed tables with direct identifiers removed.
--
-- Design notes
-- * Direct identifiers in the source (name, SSN, driver's licence, passport,
--   street address, birthplace, map coordinates) are NOT carried into core.
--   The data is synthetic, but the pipeline follows HIPAA's minimum-necessary
--   idea. Dates and ZIP codes are kept because the analysis needs them.
-- * Primary keys are declared here. Foreign keys and secondary indexes are
--   added in 02c_constraints_indexes.sql AFTER the bulk load, which is much
--   faster than checking every row against an index during the insert.
-- * Money is NUMERIC(14,2), never FLOAT, so totals reconcile to the cent.

\set ON_ERROR_STOP on

DROP SCHEMA IF EXISTS core CASCADE;
CREATE SCHEMA core;

DROP SCHEMA IF EXISTS ref CASCADE;
CREATE SCHEMA ref;

-- ---------------------------------------------------------------------------
-- Reference tables
-- ---------------------------------------------------------------------------

-- One place to change the analysis window: every query joins to this row.
CREATE TABLE ref.study_period (
    period_id    SMALLINT PRIMARY KEY DEFAULT 1 CHECK (period_id = 1),
    start_date   DATE NOT NULL,
    end_date     DATE NOT NULL,
    as_of_date   DATE NOT NULL,          -- data extract date (last day simulated)
    CHECK (start_date < end_date AND end_date <= as_of_date)
);
-- 36 full months. The data was generated with an end date of 2026-12-01
-- (Synthea -e 20261201), so nothing exists after the as-of date.
INSERT INTO ref.study_period (start_date, end_date, as_of_date)
VALUES ('2023-12-01', '2026-11-30', '2026-12-01');

-- Clinical value sets, the same way HEDIS measures are specified:
-- a named list of codes from a standard code system.
CREATE TABLE ref.value_sets (
    value_set     TEXT NOT NULL,
    code_system   TEXT NOT NULL CHECK (code_system IN ('SNOMED-CT', 'LOINC')),
    code          TEXT NOT NULL,
    description   TEXT NOT NULL,
    PRIMARY KEY (value_set, code_system, code)
);
INSERT INTO ref.value_sets VALUES
    ('diabetes',  'SNOMED-CT', '44054006',        'Diabetes mellitus type 2'),
    ('diabetes',  'SNOMED-CT', '127013003',       'Disorder of kidney due to diabetes mellitus'),
    ('diabetes',  'SNOMED-CT', '90781000119102',  'Microalbuminuria due to type 2 diabetes mellitus'),
    ('diabetes',  'SNOMED-CT', '157141000119108', 'Proteinuria due to type 2 diabetes mellitus'),
    ('diabetes',  'SNOMED-CT', '368581000119106', 'Neuropathy due to type 2 diabetes mellitus'),
    ('diabetes',  'SNOMED-CT', '1551000119108',   'Nonproliferative diabetic retinopathy due to type 2 diabetes mellitus'),
    ('diabetes',  'SNOMED-CT', '97331000119101',  'Macular edema and retinopathy due to type 2 diabetes mellitus'),
    ('diabetes',  'SNOMED-CT', '1501000119109',   'Proliferative diabetic retinopathy due to type 2 diabetes mellitus'),
    ('hba1c_test','LOINC',     '4548-4',          'Hemoglobin A1c/Hemoglobin.total in Blood');

-- ---------------------------------------------------------------------------
-- Dimension-like tables
-- ---------------------------------------------------------------------------

CREATE TABLE core.patients (
    patient_id           UUID PRIMARY KEY,
    birth_date           DATE NOT NULL,
    death_date           DATE,
    gender               CHAR(1) NOT NULL CHECK (gender IN ('F', 'M')),
    race                 TEXT,
    ethnicity            TEXT,
    marital_status       CHAR(1),
    city                 TEXT,
    county               TEXT,
    state                TEXT,
    zip                  TEXT,
    income               INTEGER CHECK (income >= 0),
    lifetime_patient_paid    NUMERIC(14,2),   -- HEALTHCARE_EXPENSES
    lifetime_payer_paid      NUMERIC(14,2),   -- HEALTHCARE_COVERAGE
    CHECK (death_date IS NULL OR death_date >= birth_date)
);

CREATE TABLE core.organizations (
    organization_id  UUID PRIMARY KEY,
    name             TEXT NOT NULL,
    city             TEXT,
    state            CHAR(2),
    zip              TEXT,
    revenue          NUMERIC(14,2),
    utilization      INTEGER
);

CREATE TABLE core.providers (
    provider_id      UUID PRIMARY KEY,
    organization_id  UUID NOT NULL,
    gender           CHAR(1),
    specialty        TEXT NOT NULL,
    city             TEXT,
    state            CHAR(2)
);

CREATE TABLE core.payers (
    payer_id         UUID PRIMARY KEY,
    payer_name       TEXT NOT NULL UNIQUE,
    ownership        TEXT NOT NULL CHECK (ownership IN ('GOVERNMENT', 'PRIVATE', 'NO_INSURANCE'))
);

-- Coverage history: one row per patient per plan period.
CREATE TABLE core.payer_transitions (
    coverage_id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id           UUID NOT NULL,
    member_id            UUID,
    coverage_start       TIMESTAMPTZ NOT NULL,
    coverage_end         TIMESTAMPTZ,
    payer_id             UUID NOT NULL,
    secondary_payer_id   UUID,
    plan_ownership       TEXT,
    CHECK (coverage_end IS NULL OR coverage_end >= coverage_start)
);

-- ---------------------------------------------------------------------------
-- Fact-like tables
-- ---------------------------------------------------------------------------

CREATE TABLE core.encounters (
    encounter_id         UUID PRIMARY KEY,
    patient_id           UUID NOT NULL,
    organization_id      UUID NOT NULL,
    provider_id          UUID NOT NULL,
    payer_id             UUID NOT NULL,
    start_ts             TIMESTAMPTZ NOT NULL,
    stop_ts              TIMESTAMPTZ,
    encounter_class      TEXT NOT NULL CHECK (encounter_class IN
                         ('ambulatory','emergency','home','hospice','inpatient',
                          'outpatient','snf','urgentcare','virtual','wellness')),
    code                 TEXT NOT NULL,
    description          TEXT,
    base_encounter_cost  NUMERIC(14,2) NOT NULL CHECK (base_encounter_cost >= 0),
    total_claim_cost     NUMERIC(14,2) NOT NULL CHECK (total_claim_cost >= 0),
    payer_coverage       NUMERIC(14,2) NOT NULL CHECK (payer_coverage >= 0),
    reason_code          TEXT,
    reason_description   TEXT,
    CHECK (stop_ts IS NULL OR stop_ts >= start_ts),
    CHECK (payer_coverage <= total_claim_cost)
);

CREATE TABLE core.conditions (
    condition_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id       UUID NOT NULL,
    encounter_id     UUID NOT NULL,
    start_date       DATE NOT NULL,
    stop_date        DATE,
    code_system      TEXT NOT NULL,
    code             TEXT NOT NULL,
    description      TEXT
);

CREATE TABLE core.medications (
    medication_id    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id       UUID NOT NULL,
    payer_id         UUID NOT NULL,
    encounter_id     UUID NOT NULL,
    start_ts         TIMESTAMPTZ NOT NULL,
    stop_ts          TIMESTAMPTZ,
    rxnorm_code      TEXT NOT NULL,
    description      TEXT,
    base_cost        NUMERIC(14,2),
    payer_coverage   NUMERIC(14,2),
    dispenses        INTEGER CHECK (dispenses >= 0),
    total_cost       NUMERIC(14,2),
    reason_code      TEXT,
    reason_description TEXT
);

CREATE TABLE core.procedures (
    procedure_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id       UUID NOT NULL,
    encounter_id     UUID NOT NULL,
    start_ts         TIMESTAMPTZ NOT NULL,
    stop_ts          TIMESTAMPTZ,
    code_system      TEXT NOT NULL,
    code             TEXT NOT NULL,
    description      TEXT,
    base_cost        NUMERIC(14,2) CHECK (base_cost >= 0),
    reason_code      TEXT,
    reason_description TEXT
);

CREATE TABLE core.observations (
    observation_id   BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id       UUID NOT NULL,
    encounter_id     UUID,
    observed_ts      TIMESTAMPTZ NOT NULL,
    category         TEXT,
    loinc_code       TEXT NOT NULL,
    description      TEXT,
    value_text       TEXT,
    value_numeric    NUMERIC,          -- filled only when the value is numeric
    units            TEXT,
    value_type       TEXT
);

CREATE TABLE core.immunizations (
    immunization_id  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id       UUID NOT NULL,
    encounter_id     UUID NOT NULL,
    administered_ts  TIMESTAMPTZ NOT NULL,
    cvx_code         TEXT NOT NULL,
    description      TEXT,
    base_cost        NUMERIC(14,2)
);

-- One claim per encounter for the visit itself, plus one claim per
-- prescription written at that encounter.
CREATE TABLE core.claims (
    claim_id                 UUID PRIMARY KEY,
    patient_id               UUID NOT NULL,
    provider_id              UUID NOT NULL,
    encounter_id             UUID NOT NULL,            -- APPOINTMENTID
    primary_payer_id         UUID,
    secondary_payer_id       UUID,
    department_id            INTEGER,
    diagnosis1               TEXT,
    diagnosis2               TEXT,
    diagnosis3               TEXT,
    diagnosis4               TEXT,
    service_date             TIMESTAMPTZ NOT NULL,
    status_primary           TEXT,
    status_secondary         TEXT,
    status_patient           TEXT,
    outstanding_primary      NUMERIC(14,2),
    outstanding_secondary    NUMERIC(14,2),
    outstanding_patient      NUMERIC(14,2),
    last_billed_primary      TIMESTAMPTZ,
    last_billed_patient      TIMESTAMPTZ,
    claim_type_primary       SMALLINT
);

-- Claim line ledger: CHARGE, PAYMENT, TRANSFERIN, TRANSFEROUT.
CREATE TABLE core.claims_transactions (
    transaction_id       UUID PRIMARY KEY,
    claim_id             UUID NOT NULL,
    charge_id            INTEGER,
    patient_id           UUID NOT NULL,
    encounter_id         UUID,
    transaction_type     TEXT NOT NULL CHECK (transaction_type IN
                         ('CHARGE','PAYMENT','TRANSFERIN','TRANSFEROUT')),
    amount               NUMERIC(14,2),
    payment_method       TEXT,
    from_ts              TIMESTAMPTZ,
    to_ts                TIMESTAMPTZ,
    place_of_service_id  UUID,
    procedure_code       TEXT,
    line_description     TEXT,
    units                INTEGER,
    unit_amount          NUMERIC(14,2),
    payments             NUMERIC(14,2),
    adjustments          NUMERIC(14,2),
    transfers            NUMERIC(14,2),
    outstanding          NUMERIC(14,2),
    transfer_type        TEXT,
    provider_id          UUID
);
