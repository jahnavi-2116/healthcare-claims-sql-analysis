# Entity relationship diagram

Core schema (`core.*`). GitHub draws this diagram automatically.

```mermaid
erDiagram
    PATIENTS ||--o{ ENCOUNTERS : has
    PATIENTS ||--o{ PAYER_TRANSITIONS : "is covered by"
    PAYERS ||--o{ PAYER_TRANSITIONS : covers
    PAYERS ||--o{ ENCOUNTERS : pays
    ORGANIZATIONS ||--o{ PROVIDERS : employs
    ORGANIZATIONS ||--o{ ENCOUNTERS : hosts
    PROVIDERS ||--o{ ENCOUNTERS : sees
    ENCOUNTERS ||--o{ CONDITIONS : records
    ENCOUNTERS ||--o{ MEDICATIONS : prescribes
    ENCOUNTERS ||--o{ PROCEDURES : performs
    ENCOUNTERS ||--o{ OBSERVATIONS : measures
    ENCOUNTERS ||--o{ IMMUNIZATIONS : gives
    ENCOUNTERS ||--|{ CLAIMS : "is billed on"
    CLAIMS ||--|{ CLAIMS_TRANSACTIONS : "has lines"

    PATIENTS {
        uuid patient_id PK
        date birth_date
        date death_date
        char gender
        text race
        text county
    }
    PAYERS {
        uuid payer_id PK
        text payer_name
        text ownership
    }
    PAYER_TRANSITIONS {
        bigint coverage_id PK
        uuid patient_id FK
        uuid payer_id FK
        timestamptz coverage_start
        timestamptz coverage_end
    }
    ORGANIZATIONS {
        uuid organization_id PK
        text name
        text city
    }
    PROVIDERS {
        uuid provider_id PK
        uuid organization_id FK
        text specialty
    }
    ENCOUNTERS {
        uuid encounter_id PK
        uuid patient_id FK
        uuid organization_id FK
        uuid provider_id FK
        uuid payer_id FK
        timestamptz start_ts
        timestamptz stop_ts
        text encounter_class
        numeric total_claim_cost
        numeric payer_coverage
        text reason_description
    }
    CONDITIONS {
        bigint condition_id PK
        uuid patient_id FK
        uuid encounter_id FK
        text code "SNOMED CT"
        date start_date
        date stop_date
    }
    MEDICATIONS {
        bigint medication_id PK
        uuid encounter_id FK
        text rxnorm_code
        int dispenses
        numeric total_cost
    }
    PROCEDURES {
        bigint procedure_id PK
        uuid encounter_id FK
        text code "SNOMED CT"
        numeric base_cost
    }
    OBSERVATIONS {
        bigint observation_id PK
        uuid encounter_id FK
        text loinc_code
        numeric value_numeric
    }
    IMMUNIZATIONS {
        bigint immunization_id PK
        uuid encounter_id FK
        text cvx_code
    }
    CLAIMS {
        uuid claim_id PK
        uuid encounter_id FK
        uuid primary_payer_id FK
        text status_primary
    }
    CLAIMS_TRANSACTIONS {
        uuid transaction_id PK
        uuid claim_id FK
        text transaction_type
        numeric amount
        numeric payments
    }
```

Reporting layer (`mart.*`, a star schema for Power BI): `dim_date`, `dim_patient` and `dim_payer` joined to `fact_encounter`, `fact_prescription`, `fact_readmission`, `fact_member_month` and `fact_diabetes_measure`. See [`dashboard/POWER_BI_SPEC.md`](../dashboard/POWER_BI_SPEC.md).
