#!/usr/bin/env bash
# Build the database from the Synthea CSVs and run every analysis.
#
# Usage:  ./scripts/run_all.sh [database_name]   (default: healthcare)
# Needs:  PostgreSQL 14+ client tools (psql, createdb) and the CSVs in data/raw/
set -euo pipefail

DB="${1:-healthcare}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

if [ ! -f data/raw/encounters.csv ]; then
  echo "data/raw/ is empty. See data/README.md to generate the CSVs." >&2
  exit 1
fi

createdb "$DB" 2>/dev/null || echo "Database $DB already exists, rebuilding its schemas."

run() { echo "==> $1"; psql -q -v ON_ERROR_STOP=1 -d "$DB" "${@:2}" -f "$1"; }

run sql/01_raw_schema.sql
run sql/01b_load_raw.sql -v csv_dir="$ROOT/data/raw"
run sql/02_core_schema.sql
run sql/02b_transform_load.sql
run sql/02c_constraints_indexes.sql
run sql/03_data_quality.sql -o /dev/null
run sql/04_views.sql

# Export results: one CSV per analysis query
mkdir -p results
psql -q -d "$DB" --csv -c "SELECT category, check_name, expected, actual, status FROM dq.check_results ORDER BY check_id" \
     > results/q01_data_quality.csv
for f in sql/03_analysis/q*.sql; do
  name="$(basename "$f" .sql)"
  echo "==> $name"
  psql -q -v ON_ERROR_STOP=1 -d "$DB" --csv -f "$f" > "results/$name.csv"
done

# Export the reporting views for Power BI (CSV option, no database needed)
mkdir -p dashboard/data
for v in dim_date dim_patient dim_payer fact_encounter fact_prescription \
         fact_readmission fact_member_month fact_diabetes_measure dq_summary; do
  # ORDER BY keeps the files stable between runs, so git diffs show real changes only
  psql -q -d "$DB" --csv -c "SELECT * FROM mart.$v ORDER BY 1, 2" > "dashboard/data/$v.csv"
done

echo "Done. Results are in results/ and dashboard/data/."
