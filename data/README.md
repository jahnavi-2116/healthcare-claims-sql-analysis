# Data

The raw CSVs are **not committed** (about 850 MB). Generate them yourself in a minute or two. The seed and dates are fixed, so every result reproduces exactly. (This was checked by generating the data twice from scratch and diffing every query output. Row order and generated row IDs vary between runs, but no result changes.)

## What the data is

[Synthea](https://github.com/synthetichealth/synthea) (MITRE, Apache 2.0 license) simulates realistic patient lifetimes: visits, diagnoses, prescriptions, labs, insurance coverage and itemized claims. **Every patient is synthetic.** There is no real patient data and no PHI anywhere in this project.

Synthea assigns simulated patients to real Michigan facilities and to a built-in list of insurer names. All costs, coverage levels and outcomes are simulated and say nothing about those organizations. That's also why the facility comparison in Q9 masks facility names.

## Generate it

Needs Java 17 or newer.

```bash
# 1. Download the Synthea release jar (about 200 MB)
curl -L -o synthea-with-dependencies.jar \
  https://github.com/synthetichealth/synthea/releases/download/master-branch-latest/synthea-with-dependencies.jar

# 2. Simulate 1,000 living Michigan residents (plus those who died during the simulation)
java -jar synthea-with-dependencies.jar \
  -s 2116 -cs 2116 -r 20261130 -e 20261201 -p 1000 \
  --exporter.csv.export=true --exporter.fhir.export=false \
  --exporter.hospital.fhir.export=false --exporter.practitioner.fhir.export=false \
  Michigan

# 3. Copy the CSVs into this folder
mkdir -p data/raw && cp output/csv/*.csv data/raw/
```

| Flag | Meaning |
|---|---|
| `-s 2116` / `-cs 2116` | random seeds for patients and clinicians (fixed, so the data is reproducible) |
| `-p 1000` | 1,000 living patients at the end of the simulation |
| `-r 20261130` | reference date used for ages |
| `-e 20261201` | simulation end date, so re-running later gives the same data |
| `Michigan` | where the patients live |

Built with Synthea build `0857400` (the `version.txt` inside the jar). A newer Synthea build can produce different numbers from the same seed.

## What you get

| File | Rows | Used in |
|---|---:|---|
| patients.csv | 1,117 | demographics, deaths |
| organizations.csv | 1,352 | facilities |
| providers.csv | 1,352 | clinicians |
| payers.csv | 10 | insurers |
| payer_transitions.csv | 46,486 | coverage history (member months) |
| encounters.csv | 63,542 | visits, costs, readmissions |
| conditions.csv | 39,830 | diagnoses (SNOMED CT) |
| medications.csv | 54,579 | prescriptions (RxNorm) |
| procedures.csv | 179,416 | procedures (SNOMED CT) |
| observations.csv | 818,048 | labs and vitals (LOINC) |
| immunizations.csv | 16,303 | vaccines (CVX) |
| claims.csv | 118,121 | claim headers |
| claims_transactions.csv | 1,210,915 | claim line ledger |

Synthea also writes allergies, care plans, devices, imaging studies and supplies, which this project doesn't use. Column definitions are in [Synthea's CSV data dictionary](https://github.com/synthetichealth/synthea/wiki/CSV-File-Data-Dictionary) and in [`docs/data_dictionary.md`](../docs/data_dictionary.md) for the cleaned tables.
