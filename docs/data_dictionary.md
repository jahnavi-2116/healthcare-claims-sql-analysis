# Data dictionary

Generated from the live database (`information_schema.columns`), with a plain-English description added for each column. The `raw` schema is a straight text copy of the CSVs and is described in [Synthea's data dictionary](https://github.com/synthetichealth/synthea/wiki/CSV-File-Data-Dictionary).

## Schema `core`

Cleaned, typed tables loaded from the Synthea CSVs. Direct identifiers (names, SSNs, licence and passport numbers, street addresses, birthplace and map coordinates) are dropped on the way in. Dates and ZIP codes are kept for the analysis.

### `core.claims`

| Column | Type | Description |
|---|---|---|
| `claim_id` | uuid | Claim key |
| `patient_id` | uuid | Patient key (UUID) |
| `provider_id` | uuid | Clinician key |
| `encounter_id` | uuid | Visit key |
| `primary_payer_id` | uuid | Primary payer on the claim |
| `secondary_payer_id` | uuid | Secondary payer, if any |
| `department_id` | integer | Billing department |
| `diagnosis1` | text | First diagnosis code on the claim (SNOMED) |
| `diagnosis2` | text | Second diagnosis code |
| `diagnosis3` | text | Third diagnosis code |
| `diagnosis4` | text | Fourth diagnosis code |
| `service_date` | timestamp with time zone | Date of service |
| `status_primary` | text | Claim status with the primary payer (CLOSED or BILLED) |
| `status_secondary` | text | Claim status with the secondary payer |
| `status_patient` | text | Claim status with the patient |
| `outstanding_primary` | numeric | Header balance owed by primary payer |
| `outstanding_secondary` | numeric | Header balance owed by secondary payer |
| `outstanding_patient` | numeric | Header balance owed by the patient |
| `last_billed_primary` | timestamp with time zone | Last time the primary payer was billed |
| `last_billed_patient` | timestamp with time zone | Last time the patient was billed |
| `claim_type_primary` | smallint | Claim type with the primary payer (1 = professional, 2 = institutional) |

### `core.claims_transactions`

| Column | Type | Description |
|---|---|---|
| `transaction_id` | uuid | Line key |
| `claim_id` | uuid | Claim key |
| `charge_id` | integer | Line number within the claim |
| `patient_id` | uuid | Patient key (UUID) |
| `encounter_id` | uuid | Visit key |
| `transaction_type` | text | CHARGE, PAYMENT, TRANSFERIN or TRANSFEROUT |
| `amount` | numeric | Charge amount (CHARGE lines) |
| `payment_method` | text | How the payment was made |
| `from_ts` | timestamp with time zone | Line service start |
| `to_ts` | timestamp with time zone | Line service end |
| `place_of_service_id` | uuid | Facility where the service happened |
| `procedure_code` | text | Code of the charged item (SNOMED, LOINC, CVX or RxNorm) |
| `line_description` | text | Description of the charged item |
| `units` | integer | Units of the result |
| `unit_amount` | numeric | Price per unit |
| `payments` | numeric | Amount paid (PAYMENT lines) |
| `adjustments` | numeric | Adjustment amount |
| `transfers` | numeric | Amount transferred to another payer or the patient |
| `outstanding` | numeric | Balance after this line |
| `transfer_type` | text | Who the balance was transferred to |
| `provider_id` | uuid | Clinician key |

### `core.conditions`

| Column | Type | Description |
|---|---|---|
| `condition_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `encounter_id` | uuid | Visit key |
| `start_date` | date | Start date |
| `stop_date` | date | Date the condition resolved, if it did |
| `code_system` | text | SNOMED-CT or LOINC |
| `code` | text | Clinical code (SNOMED CT unless code_system says otherwise) |
| `description` | text | Text description of the code |

### `core.encounters`

| Column | Type | Description |
|---|---|---|
| `encounter_id` | uuid | Visit key |
| `patient_id` | uuid | Patient key (UUID) |
| `organization_id` | uuid | Facility key |
| `provider_id` | uuid | Clinician key |
| `payer_id` | uuid | Payer key |
| `start_ts` | timestamp with time zone | Start date and time |
| `stop_ts` | timestamp with time zone | End date and time |
| `encounter_class` | text | Care setting: ambulatory, emergency, inpatient, outpatient, wellness, urgentcare, snf, home, hospice, virtual |
| `code` | text | Clinical code (SNOMED CT unless code_system says otherwise) |
| `description` | text | Text description of the code |
| `base_encounter_cost` | numeric | Cost of the visit itself, before procedures, tests and vaccines |
| `total_claim_cost` | numeric | Total charges on the visit claim (reconciles to claim lines) |
| `payer_coverage` | numeric | Amount the payer paid |
| `reason_code` | text | SNOMED code for the reason for the visit |
| `reason_description` | text | Reason for the visit |

### `core.immunizations`

| Column | Type | Description |
|---|---|---|
| `immunization_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `encounter_id` | uuid | Visit key |
| `administered_ts` | timestamp with time zone | When the vaccine was given |
| `cvx_code` | text | CVX vaccine code |
| `description` | text | Text description of the code |
| `base_cost` | numeric | Cost per unit or per dispense |

### `core.medications`

| Column | Type | Description |
|---|---|---|
| `medication_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `payer_id` | uuid | Payer key |
| `encounter_id` | uuid | Visit key |
| `start_ts` | timestamp with time zone | Start date and time |
| `stop_ts` | timestamp with time zone | End date and time |
| `rxnorm_code` | text | RxNorm drug code |
| `description` | text | Text description of the code |
| `base_cost` | numeric | Cost per unit or per dispense |
| `payer_coverage` | numeric | Amount the payer paid |
| `dispenses` | integer | Number of fills |
| `total_cost` | numeric | Total cost (all fills) |
| `reason_code` | text | SNOMED code for the reason for the visit |
| `reason_description` | text | Reason for the visit |

### `core.observations`

| Column | Type | Description |
|---|---|---|
| `observation_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `encounter_id` | uuid | Visit key |
| `observed_ts` | timestamp with time zone | When the result was taken |
| `category` | text | Completeness, uniqueness, validity, reconciliation, consistency or profile |
| `loinc_code` | text | LOINC lab or vital code |
| `description` | text | Text description of the code |
| `value_text` | text | Result as recorded |
| `value_numeric` | numeric | Result as a number (numeric results only) |
| `units` | text | Units of the result |
| `value_type` | text | numeric or text |

### `core.organizations`

| Column | Type | Description |
|---|---|---|
| `organization_id` | uuid | Facility key |
| `name` | text | Facility name |
| `city` | text | City |
| `state` | character | State |
| `zip` | text | ZIP code |
| `revenue` | numeric | Simulated revenue |
| `utilization` | integer | Simulated number of visits |

### `core.patients`

| Column | Type | Description |
|---|---|---|
| `patient_id` | uuid | Patient key (UUID) |
| `birth_date` | date | Date of birth |
| `death_date` | date | Date of death, if any |
| `gender` | character | F or M |
| `race` | text | Race |
| `ethnicity` | text | Hispanic or nonhispanic |
| `marital_status` | character | M, S, D or W |
| `city` | text | City |
| `county` | text | County of residence |
| `state` | text | State |
| `zip` | text | ZIP code |
| `income` | integer | Annual household income |
| `lifetime_patient_paid` | numeric | Lifetime amount the patient paid (source HEALTHCARE_EXPENSES) |
| `lifetime_payer_paid` | numeric | Lifetime amount payers paid (source HEALTHCARE_COVERAGE) |

### `core.payer_transitions`

| Column | Type | Description |
|---|---|---|
| `coverage_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `member_id` | uuid | Member ID on the plan |
| `coverage_start` | timestamp with time zone | Plan start |
| `coverage_end` | timestamp with time zone | Plan end |
| `payer_id` | uuid | Payer key |
| `secondary_payer_id` | uuid | Secondary payer, if any |
| `plan_ownership` | text | Who holds the plan (self, spouse, guardian) |

### `core.payers`

| Column | Type | Description |
|---|---|---|
| `payer_id` | uuid | Payer key |
| `payer_name` | text | Insurer or program name |
| `ownership` | text | GOVERNMENT, PRIVATE or NO_INSURANCE |

### `core.procedures`

| Column | Type | Description |
|---|---|---|
| `procedure_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `encounter_id` | uuid | Visit key |
| `start_ts` | timestamp with time zone | Start date and time |
| `stop_ts` | timestamp with time zone | End date and time |
| `code_system` | text | SNOMED-CT or LOINC |
| `code` | text | Clinical code (SNOMED CT unless code_system says otherwise) |
| `description` | text | Text description of the code |
| `base_cost` | numeric | Cost per unit or per dispense |
| `reason_code` | text | SNOMED code for the reason for the visit |
| `reason_description` | text | Reason for the visit |

### `core.providers`

| Column | Type | Description |
|---|---|---|
| `provider_id` | uuid | Clinician key |
| `organization_id` | uuid | Facility key |
| `gender` | character | F or M |
| `specialty` | text | Clinician specialty |
| `city` | text | City |
| `state` | character | State |

## Schema `mart`

Reporting views (star schema) that Power BI reads.

### `mart.dim_date`

| Column | Type | Description |
|---|---|---|
| `date` | date | Calendar date |
| `month` | date | First day of the month |
| `year` | integer | Calendar year |
| `quarter` | integer | Calendar quarter |
| `month_label` | text | For example Jan 2025 |

### `mart.dim_patient`

| Column | Type | Description |
|---|---|---|
| `patient_id` | uuid | Patient key (UUID) |
| `gender` | character | F or M |
| `race` | text | Race |
| `ethnicity` | text | Hispanic or nonhispanic |
| `county` | text | County of residence |
| `age` | integer | Age at the end of the study window |
| `age_band` | text | 0-17, 18-34, 35-49, 50-64, 65+ |
| `is_deceased` | integer | 1 if died by the end of the study window |

### `mart.dim_payer`

| Column | Type | Description |
|---|---|---|
| `payer_id` | uuid | Payer key |
| `payer_name` | text | Insurer or program name |
| `ownership` | text | GOVERNMENT, PRIVATE or NO_INSURANCE |

### `mart.dq_summary`

| Column | Type | Description |
|---|---|---|
| `category` | text | Completeness, uniqueness, validity, reconciliation, consistency or profile |
| `check_name` | text | What the check tests |
| `expected` | numeric | Value expected when the data is clean |
| `actual` | numeric | Value found |
| `status` | text | PASS, FAIL or INFO |
| `checked_at` | timestamp with time zone | When the check ran |

### `mart.fact_diabetes_measure`

| Column | Type | Description |
|---|---|---|
| `patient_id` | uuid | Patient key (UUID) |
| `measure_age_band` | text | Age band for the measure (18-44, 45-64, 65-75), age at the end of the measurement year |
| `last_a1c_date` | date | Date of latest HbA1c |
| `last_a1c` | numeric | Latest HbA1c result (%) |
| `is_tested` | integer | 1 if HbA1c was tested in the measurement year |
| `is_controlled` | integer | 1 if the latest HbA1c was below 8.0% |

### `mart.fact_encounter`

| Column | Type | Description |
|---|---|---|
| `encounter_id` | uuid | Visit key |
| `patient_id` | uuid | Patient key (UUID) |
| `payer_id` | uuid | Payer key |
| `visit_date` | date | Visit date |
| `care_setting` | text | Care setting (encounter_class) |
| `visit_type` | text | Visit description |
| `reason` | text | Reason for the visit or index episode |
| `total_cost` | numeric | Total cost (all fills) |
| `payer_paid` | numeric | Amount the payer paid |
| `patient_paid` | numeric | Total cost minus payer paid |
| `duration_hours` | numeric | Visit length in hours (2 decimals) |

### `mart.fact_member_month`

| Column | Type | Description |
|---|---|---|
| `payer_id` | uuid | Payer key |
| `patient_id` | uuid | Patient key (UUID) |
| `month` | date | First day of the month |

### `mart.fact_prescription`

| Column | Type | Description |
|---|---|---|
| `medication_id` | bigint | Surrogate key |
| `patient_id` | uuid | Patient key (UUID) |
| `payer_id` | uuid | Payer key |
| `start_date` | date | Start date |
| `drug` | text | Drug name and strength |
| `dispenses` | integer | Number of fills |
| `total_cost` | numeric | Total cost (all fills) |
| `payer_paid` | numeric | Amount the payer paid |
| `patient_paid` | numeric | Total cost minus payer paid |

### `mart.fact_readmission`

| Column | Type | Description |
|---|---|---|
| `patient_id` | uuid | Patient key (UUID) |
| `admit_date` | date | Admission date (first stay in the episode) |
| `discharge_date` | date | Discharge date (last stay in the episode) |
| `reason` | text | Reason for the visit or index episode |
| `episode_cost` | numeric | Cost of all linked stays in the episode |
| `is_readmitted_30d` | integer | 1 if the next hospital episode started within 30 days of discharge |

## Schema `ref`

Reference tables: the study window and the clinical code lists.

### `ref.study_period`

| Column | Type | Description |
|---|---|---|
| `period_id` | smallint | Always 1 (single-row table) |
| `start_date` | date | Start date |
| `end_date` | date | End date |
| `as_of_date` | date | Data extract date |

### `ref.value_sets`

| Column | Type | Description |
|---|---|---|
| `value_set` | text | Name of the code list |
| `code_system` | text | SNOMED-CT or LOINC |
| `code` | text | Clinical code (SNOMED CT unless code_system says otherwise) |
| `description` | text | Text description of the code |

## Schema `dq`

Data quality results written by 03_data_quality.sql.

### `dq.check_results`

| Column | Type | Description |
|---|---|---|
| `check_id` | integer | Check number |
| `category` | text | Completeness, uniqueness, validity, reconciliation, consistency or profile |
| `check_name` | text | What the check tests |
| `expected` | numeric | Value expected when the data is clean |
| `actual` | numeric | Value found |
| `status` | text | PASS, FAIL or INFO |
| `note` | text | Explanation of the result |
| `checked_at` | timestamp with time zone | When the check ran |
