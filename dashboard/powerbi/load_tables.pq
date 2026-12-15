// Power Query (M) for loading the nine CSV files in dashboard/data/ with exact column types.
//
// Optional: Get data > Text/CSV also works and guesses the same types. Use these queries
// when you want the types fixed (ids as text, money as fixed decimal, flags as whole numbers)
// and one folder setting to change when the files move.
//
// How to use:
//   1. Home > Transform data > Manage parameters > New parameter
//        Name: DataFolder   Type: Text   Current value: the full path to dashboard\data\ ending in a backslash
//        e.g.  C:\Users\you\healthcare-claims-sql-analysis\dashboard\data\
//   2. For each block below: New source > Blank query > Advanced editor > paste the block
//      (from "let" to the last line) > Done, then rename the query to the name in the header.
//   3. Close & apply.
//
// Every query reads the file as UTF-8 and types columns with the en-US culture, so dates
// (YYYY-MM-DD) and decimals parse the same on any Windows region setting.

// ===== Query name: dim_date =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "dim_date.csv"),
        [Delimiter = ",", Columns = 5, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"date", type date},
            {"month", type date},
            {"year", Int64.Type},
            {"quarter", Int64.Type},
            {"month_label", type text}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: dim_patient =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "dim_patient.csv"),
        [Delimiter = ",", Columns = 8, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"patient_id", type text},
            {"gender", type text},
            {"race", type text},
            {"ethnicity", type text},
            {"county", type text},
            {"age", Int64.Type},
            {"age_band", type text},
            {"is_deceased", Int64.Type}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: dim_payer =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "dim_payer.csv"),
        [Delimiter = ",", Columns = 3, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"payer_id", type text},
            {"payer_name", type text},
            {"ownership", type text}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: fact_encounter =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "fact_encounter.csv"),
        [Delimiter = ",", Columns = 11, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"encounter_id", type text},
            {"patient_id", type text},
            {"payer_id", type text},
            {"visit_date", type date},
            {"care_setting", type text},
            {"visit_type", type text},
            {"reason", type text},
            {"total_cost", Currency.Type},
            {"payer_paid", Currency.Type},
            {"patient_paid", Currency.Type},
            {"duration_hours", type number}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: fact_prescription =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "fact_prescription.csv"),
        [Delimiter = ",", Columns = 9, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"medication_id", type text},
            {"patient_id", type text},
            {"payer_id", type text},
            {"start_date", type date},
            {"drug", type text},
            {"dispenses", Int64.Type},
            {"total_cost", Currency.Type},
            {"payer_paid", Currency.Type},
            {"patient_paid", Currency.Type}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: fact_readmission =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "fact_readmission.csv"),
        [Delimiter = ",", Columns = 6, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"patient_id", type text},
            {"admit_date", type date},
            {"discharge_date", type date},
            {"reason", type text},
            {"episode_cost", Currency.Type},
            {"is_readmitted_30d", Int64.Type}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: fact_member_month =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "fact_member_month.csv"),
        [Delimiter = ",", Columns = 3, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"payer_id", type text},
            {"patient_id", type text},
            {"month", type date}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: fact_diabetes_measure =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "fact_diabetes_measure.csv"),
        [Delimiter = ",", Columns = 6, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"patient_id", type text},
            {"measure_age_band", type text},
            {"last_a1c_date", type date},
            {"last_a1c", type number},
            {"is_tested", Int64.Type},
            {"is_controlled", Int64.Type}
        },
        "en-US"
    )
in
    Typed

// ===== Query name: dq_summary =====
let
    Source = Csv.Document(
        File.Contents(DataFolder & "dq_summary.csv"),
        [Delimiter = ",", Columns = 6, Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
    ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true]),
    Typed = Table.TransformColumnTypes(
        Promoted,
        {
            {"category", type text},
            {"check_name", type text},
            {"expected", type text},
            {"actual", type text},
            {"status", type text},
            {"checked_at", type text}
        },
        "en-US"
    )
in
    Typed
