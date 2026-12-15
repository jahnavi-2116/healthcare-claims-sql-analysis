"""Build the interactive web dashboard (dashboard/web/index.html).

Reads the mart extracts in dashboard/data/ (written by scripts/run_all.sh),
aggregates them into a compact data file, and writes one self-contained
HTML page: data + plotly.js + the dashboard code, so it opens offline by
double-clicking and also works on GitHub Pages.

Money is carried in integer cents so totals match the SQL to the cent.

Usage:  pip install plotly   (only to get a local copy of plotly.js)
        python scripts/build_dashboard.py
"""
import csv
import json
import pathlib
from collections import defaultdict

import plotly

ROOT = pathlib.Path(__file__).resolve().parents[1]
DATA = ROOT / "dashboard" / "data"
WEB = ROOT / "dashboard" / "web"
RES = ROOT / "results"


def rows(name, folder=DATA):
    with open(folder / f"{name}.csv", newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def cents(x):
    return int(round(float(x or 0) * 100))


# Dimensions -----------------------------------------------------------------
payers = sorted(rows("dim_payer"), key=lambda r: r["payer_name"])
payer_ix = {p["payer_id"]: i for i, p in enumerate(payers)}
BANDS = ["0-17", "18-34", "35-49", "50-64", "65+"]
band_of = {p["patient_id"]: BANDS.index(p["age_band"]) for p in rows("dim_patient")}
months = sorted({r["month"] for r in rows("dim_date")})
month_ix = {m: i for i, m in enumerate(months)}

patient_ix = {}
def pix(pid):
    return patient_ix.setdefault(pid, len(patient_ix))

def month_of(d):
    return month_ix[d[:7] + "-01"]

# Visits -----------------------------------------------------------------------
enc = rows("fact_encounter")
settings = sorted({r["care_setting"] for r in enc})
reasons = sorted({r["reason"] for r in enc})
enc_agg = defaultdict(lambda: [0, 0, 0])
seen = set()          # (patient, month, payer) for patients seen
costpat = set()       # (patient, month, payer) for patients with any cost (visits or Rx)
for r in enc:
    m, p, b = month_of(r["visit_date"]), payer_ix[r["payer_id"]], band_of[r["patient_id"]]
    k = (m, settings.index(r["care_setting"]), p, b, reasons.index(r["reason"]))
    a = enc_agg[k]
    a[0] += 1
    a[1] += cents(r["total_cost"])
    a[2] += cents(r["payer_paid"])
    seen.add((pix(r["patient_id"]), m, p, b))
    costpat.add((pix(r["patient_id"]), m, p, b))

# Prescriptions ----------------------------------------------------------------
rx_agg = defaultdict(lambda: [0, 0])
for r in rows("fact_prescription"):
    m, p, b = month_of(r["start_date"]), payer_ix[r["payer_id"]], band_of[r["patient_id"]]
    a = rx_agg[(m, p, b)]
    a[0] += cents(r["total_cost"])
    a[1] += cents(r["payer_paid"])
    costpat.add((pix(r["patient_id"]), m, p, b))

# Member months ------------------------------------------------------------------
mm_agg = defaultdict(int)
for r in rows("fact_member_month"):
    mm_agg[(month_ix[r["month"]], payer_ix[r["payer_id"]], band_of[r["patient_id"]])] += 1

# Readmissions -------------------------------------------------------------------
readm_reasons = sorted({r["reason"] for r in rows("fact_readmission")})
readm = [[band_of[r["patient_id"]], int(r["discharge_date"][:4]),
          readm_reasons.index(r["reason"]), int(r["is_readmitted_30d"]), cents(r["episode_cost"])]
         for r in rows("fact_readmission")]

# Diabetes measure ---------------------------------------------------------------
dm = [[r["measure_age_band"], band_of[r["patient_id"]], int(r["is_tested"]), int(r["is_controlled"]),
       r["last_a1c_date"], r["last_a1c"], r["patient_id"][:8]]
      for r in rows("fact_diabetes_measure")]

# Data quality and the readmission method check ----------------------------------
dq = [[r["category"], r["check_name"], r["expected"], r["actual"], r["status"]] for r in rows("dq_summary")]
method = [[r["method"], int(r["index_events"]), int(r["readmissions"]), float(r["readmit_rate_pct"])]
          for r in rows("q04b_readmissions_method_check", RES)]

data = {
    "months": months,
    "payers": [[p["payer_name"], p["ownership"]] for p in payers],
    "bands": BANDS,
    "settings": settings,
    "reasons": reasons,
    "enc": [list(k) + v for k, v in sorted(enc_agg.items())],
    "rx": [list(k) + v for k, v in sorted(rx_agg.items())],
    "mm": [list(k) + [v] for k, v in sorted(mm_agg.items())],
    "seen": sorted(seen),
    "costpat": sorted(costpat),
    "readmReasons": readm_reasons,
    "readm": readm,
    "dm": dm,
    "dq": dq,
    "method": method,
}
data_js = "window.DASH_DATA = " + json.dumps(data, separators=(",", ":")) + ";\n"
(WEB / "data.js").write_text(data_js, encoding="utf-8")

plotly_js = (pathlib.Path(plotly.__file__).parent / "package_data" / "plotly.min.js").read_text(encoding="utf-8")
template = (WEB / "template.html").read_text(encoding="utf-8")
html = (template
        .replace("<!--PLOTLY-->", "<script>" + plotly_js + "</script>")
        .replace("<!--DATA-->", "<script>" + data_js + "</script>")
        .replace("<!--METRICS-->", "<script>" + (WEB / "metrics.js").read_text(encoding="utf-8") + "</script>")
        .replace("<!--APP-->", "<script>" + (WEB / "app.js").read_text(encoding="utf-8") + "</script>"))
(WEB / "index.html").write_text(html, encoding="utf-8")
print(f"Wrote {WEB / 'index.html'} ({len(html) / 1e6:.1f} MB) and data.js ({len(data_js) / 1e3:.0f} KB)")
