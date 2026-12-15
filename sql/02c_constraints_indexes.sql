-- 02c_constraints_indexes.sql
-- Foreign keys and indexes, added after the bulk load.
-- If any FK fails, the source has orphan rows: 03_data_quality.sql
-- reports the same checks as counts so they can be traced.

\set ON_ERROR_STOP on
\timing on

BEGIN;

-- Foreign keys ---------------------------------------------------------------
ALTER TABLE core.providers          ADD CONSTRAINT fk_providers_org      FOREIGN KEY (organization_id)    REFERENCES core.organizations;
ALTER TABLE core.payer_transitions  ADD CONSTRAINT fk_cov_patient        FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.payer_transitions  ADD CONSTRAINT fk_cov_payer          FOREIGN KEY (payer_id)           REFERENCES core.payers;
ALTER TABLE core.payer_transitions  ADD CONSTRAINT fk_cov_payer2         FOREIGN KEY (secondary_payer_id) REFERENCES core.payers;
ALTER TABLE core.encounters         ADD CONSTRAINT fk_enc_patient        FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.encounters         ADD CONSTRAINT fk_enc_org            FOREIGN KEY (organization_id)    REFERENCES core.organizations;
ALTER TABLE core.encounters         ADD CONSTRAINT fk_enc_provider       FOREIGN KEY (provider_id)        REFERENCES core.providers;
ALTER TABLE core.encounters         ADD CONSTRAINT fk_enc_payer          FOREIGN KEY (payer_id)           REFERENCES core.payers;
ALTER TABLE core.conditions         ADD CONSTRAINT fk_cond_patient       FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.conditions         ADD CONSTRAINT fk_cond_encounter     FOREIGN KEY (encounter_id)       REFERENCES core.encounters;
ALTER TABLE core.medications        ADD CONSTRAINT fk_med_patient        FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.medications        ADD CONSTRAINT fk_med_encounter      FOREIGN KEY (encounter_id)       REFERENCES core.encounters;
ALTER TABLE core.medications        ADD CONSTRAINT fk_med_payer          FOREIGN KEY (payer_id)           REFERENCES core.payers;
ALTER TABLE core.procedures         ADD CONSTRAINT fk_proc_patient       FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.procedures         ADD CONSTRAINT fk_proc_encounter     FOREIGN KEY (encounter_id)       REFERENCES core.encounters;
ALTER TABLE core.observations       ADD CONSTRAINT fk_obs_patient        FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.observations       ADD CONSTRAINT fk_obs_encounter      FOREIGN KEY (encounter_id)       REFERENCES core.encounters;
ALTER TABLE core.immunizations      ADD CONSTRAINT fk_imm_patient        FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.immunizations      ADD CONSTRAINT fk_imm_encounter      FOREIGN KEY (encounter_id)       REFERENCES core.encounters;
ALTER TABLE core.claims             ADD CONSTRAINT fk_claim_patient      FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.claims             ADD CONSTRAINT fk_claim_provider     FOREIGN KEY (provider_id)        REFERENCES core.providers;
ALTER TABLE core.claims             ADD CONSTRAINT fk_claim_encounter    FOREIGN KEY (encounter_id)       REFERENCES core.encounters;
ALTER TABLE core.claims             ADD CONSTRAINT fk_claim_payer1       FOREIGN KEY (primary_payer_id)   REFERENCES core.payers;
ALTER TABLE core.claims             ADD CONSTRAINT fk_claim_payer2       FOREIGN KEY (secondary_payer_id) REFERENCES core.payers;
ALTER TABLE core.claims_transactions ADD CONSTRAINT fk_ctx_claim         FOREIGN KEY (claim_id)           REFERENCES core.claims;
ALTER TABLE core.claims_transactions ADD CONSTRAINT fk_ctx_patient       FOREIGN KEY (patient_id)         REFERENCES core.patients;
ALTER TABLE core.claims_transactions ADD CONSTRAINT fk_ctx_pos           FOREIGN KEY (place_of_service_id) REFERENCES core.organizations;

-- Indexes: every FK column used in joins, plus the access paths the
-- analysis queries use most (patient timelines and code lookups).
CREATE INDEX ix_enc_patient_start   ON core.encounters (patient_id, start_ts);
CREATE INDEX ix_enc_class_start     ON core.encounters (encounter_class, start_ts);
CREATE INDEX ix_enc_org             ON core.encounters (organization_id);
CREATE INDEX ix_enc_provider        ON core.encounters (provider_id);
CREATE INDEX ix_enc_payer           ON core.encounters (payer_id);
CREATE INDEX ix_cond_patient        ON core.conditions (patient_id);
CREATE INDEX ix_cond_code           ON core.conditions (code);
CREATE INDEX ix_cond_encounter      ON core.conditions (encounter_id);
CREATE INDEX ix_med_encounter       ON core.medications (encounter_id);
CREATE INDEX ix_med_patient         ON core.medications (patient_id);
CREATE INDEX ix_proc_encounter      ON core.procedures (encounter_id);
CREATE INDEX ix_obs_patient_code_ts ON core.observations (patient_id, loinc_code, observed_ts);
CREATE INDEX ix_imm_encounter       ON core.immunizations (encounter_id);
CREATE INDEX ix_cov_patient         ON core.payer_transitions (patient_id, coverage_start);
CREATE INDEX ix_claims_encounter    ON core.claims (encounter_id);
CREATE INDEX ix_claims_patient      ON core.claims (patient_id);
CREATE INDEX ix_ctx_claim_type      ON core.claims_transactions (claim_id, transaction_type);
CREATE INDEX ix_ctx_patient         ON core.claims_transactions (patient_id);

COMMIT;

ANALYZE;
