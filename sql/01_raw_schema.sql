-- 01_raw_schema.sql
-- Landing (raw) layer: one table per Synthea CSV, every column TEXT.
-- Loading everything as text means a bad value never stops the load;
-- type casting and validation happen in 02_core_schema.sql.

DROP SCHEMA IF EXISTS raw CASCADE;
CREATE SCHEMA raw;

CREATE TABLE raw.patients (
    id TEXT,
    birthdate TEXT,
    deathdate TEXT,
    ssn TEXT,
    drivers TEXT,
    passport TEXT,
    prefix TEXT,
    first TEXT,
    middle TEXT,
    last TEXT,
    suffix TEXT,
    maiden TEXT,
    marital TEXT,
    race TEXT,
    ethnicity TEXT,
    gender TEXT,
    birthplace TEXT,
    address TEXT,
    city TEXT,
    state TEXT,
    county TEXT,
    fips TEXT,
    zip TEXT,
    lat TEXT,
    lon TEXT,
    healthcare_expenses TEXT,
    healthcare_coverage TEXT,
    income TEXT
);

CREATE TABLE raw.organizations (
    id TEXT,
    name TEXT,
    address TEXT,
    city TEXT,
    state TEXT,
    zip TEXT,
    lat TEXT,
    lon TEXT,
    phone TEXT,
    revenue TEXT,
    utilization TEXT,
    npi TEXT
);

CREATE TABLE raw.providers (
    id TEXT,
    organization TEXT,
    name TEXT,
    gender TEXT,
    speciality TEXT,
    address TEXT,
    city TEXT,
    state TEXT,
    zip TEXT,
    lat TEXT,
    lon TEXT,
    encounters TEXT,
    procedures TEXT,
    npi TEXT
);

CREATE TABLE raw.payers (
    id TEXT,
    name TEXT,
    ownership TEXT,
    address TEXT,
    city TEXT,
    state_headquartered TEXT,
    zip TEXT,
    phone TEXT,
    amount_covered TEXT,
    amount_uncovered TEXT,
    revenue TEXT,
    covered_encounters TEXT,
    uncovered_encounters TEXT,
    covered_medications TEXT,
    uncovered_medications TEXT,
    covered_procedures TEXT,
    uncovered_procedures TEXT,
    covered_immunizations TEXT,
    uncovered_immunizations TEXT,
    unique_customers TEXT,
    qols_avg TEXT,
    member_months TEXT
);

CREATE TABLE raw.payer_transitions (
    patient TEXT,
    memberid TEXT,
    start_date TEXT,
    end_date TEXT,
    payer TEXT,
    secondary_payer TEXT,
    plan_ownership TEXT,
    owner_name TEXT
);

CREATE TABLE raw.encounters (
    id TEXT,
    start TEXT,
    stop TEXT,
    patient TEXT,
    organization TEXT,
    provider TEXT,
    payer TEXT,
    encounterclass TEXT,
    code TEXT,
    description TEXT,
    base_encounter_cost TEXT,
    total_claim_cost TEXT,
    payer_coverage TEXT,
    reasoncode TEXT,
    reasondescription TEXT
);

CREATE TABLE raw.conditions (
    start TEXT,
    stop TEXT,
    patient TEXT,
    encounter TEXT,
    system TEXT,
    code TEXT,
    description TEXT
);

CREATE TABLE raw.medications (
    start TEXT,
    stop TEXT,
    patient TEXT,
    payer TEXT,
    encounter TEXT,
    code TEXT,
    description TEXT,
    base_cost TEXT,
    payer_coverage TEXT,
    dispenses TEXT,
    totalcost TEXT,
    reasoncode TEXT,
    reasondescription TEXT
);

CREATE TABLE raw.procedures (
    start TEXT,
    stop TEXT,
    patient TEXT,
    encounter TEXT,
    system TEXT,
    code TEXT,
    description TEXT,
    base_cost TEXT,
    reasoncode TEXT,
    reasondescription TEXT
);

CREATE TABLE raw.observations (
    date TEXT,
    patient TEXT,
    encounter TEXT,
    category TEXT,
    code TEXT,
    description TEXT,
    value TEXT,
    units TEXT,
    type TEXT
);

CREATE TABLE raw.immunizations (
    date TEXT,
    patient TEXT,
    encounter TEXT,
    code TEXT,
    description TEXT,
    base_cost TEXT
);

CREATE TABLE raw.claims (
    id TEXT,
    patientid TEXT,
    providerid TEXT,
    primarypatientinsuranceid TEXT,
    secondarypatientinsuranceid TEXT,
    departmentid TEXT,
    patientdepartmentid TEXT,
    diagnosis1 TEXT,
    diagnosis2 TEXT,
    diagnosis3 TEXT,
    diagnosis4 TEXT,
    diagnosis5 TEXT,
    diagnosis6 TEXT,
    diagnosis7 TEXT,
    diagnosis8 TEXT,
    referringproviderid TEXT,
    appointmentid TEXT,
    currentillnessdate TEXT,
    servicedate TEXT,
    supervisingproviderid TEXT,
    status1 TEXT,
    status2 TEXT,
    statusp TEXT,
    outstanding1 TEXT,
    outstanding2 TEXT,
    outstandingp TEXT,
    lastbilleddate1 TEXT,
    lastbilleddate2 TEXT,
    lastbilleddatep TEXT,
    healthcareclaimtypeid1 TEXT,
    healthcareclaimtypeid2 TEXT
);

CREATE TABLE raw.claims_transactions (
    id TEXT,
    claimid TEXT,
    chargeid TEXT,
    patientid TEXT,
    type TEXT,
    amount TEXT,
    method TEXT,
    fromdate TEXT,
    todate TEXT,
    placeofservice TEXT,
    procedurecode TEXT,
    modifier1 TEXT,
    modifier2 TEXT,
    diagnosisref1 TEXT,
    diagnosisref2 TEXT,
    diagnosisref3 TEXT,
    diagnosisref4 TEXT,
    units TEXT,
    departmentid TEXT,
    notes TEXT,
    unitamount TEXT,
    transferoutid TEXT,
    transfertype TEXT,
    payments TEXT,
    adjustments TEXT,
    transfers TEXT,
    outstanding TEXT,
    appointmentid TEXT,
    linenote TEXT,
    patientinsuranceid TEXT,
    feescheduleid TEXT,
    providerid TEXT,
    supervisingproviderid TEXT
);

