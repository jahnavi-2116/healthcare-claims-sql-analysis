// Writes the dashboard's default view (no filters) as JSON: KPI values and the
// exact Plotly chart specs the web page draws. scripts/render_dashboard_previews.py
// turns this into the preview images in docs/dashboard/.
//
// Usage:  node scripts/dashboard_snapshot.js > snapshot.json
"use strict";
const fs = require("fs");
const path = require("path");
const ROOT = path.resolve(__dirname, "..");
const window = {};
new Function("window", fs.readFileSync(path.join(ROOT, "dashboard/web/data.js"), "utf8"))(window);
const D = window.DASH_DATA;
const M = require(path.join(ROOT, "dashboard/web/metrics.js")).DashMetrics;
const C = M.charts;

const T = { surface: "#ffffff", text: "#191919", text2: "#666666", grid: "#ececec",
  s1: "#257de0", s2: "#f47230", s3: "#00b894", muted: "#b3b3b3", font: "Inter, DejaVu Sans, sans-serif" };
const F = M.makeFilter(D, {});
const money0 = M.fmt.money0, moneyM = (v) => "$" + (v / 1e6).toFixed(1) + "M", p1 = (v) => v.toFixed(1) + "%", n0 = (v) => v.toLocaleString("en-US");

const t = M.totals(D, F), r = M.readmissions(D, F), d = M.diabetes(D, F), c = M.costDrivers(D, F), P = M.payers(D, F);
const top80 = c.reasons.filter((x) => x.inTop80).length;

function tableSpec(headers, rows, numericFrom) {
  return {
    data: [{ type: "table", columnwidth: headers.map((_, i) => (i === 0 ? 2.2 : 1)),
      header: { values: headers, align: headers.map((_, i) => (i >= numericFrom ? "right" : "left")), fill: { color: "#ffffff" },
        font: { color: "#666666", size: 12, family: T.font }, line: { color: "#e6e6e6" }, height: 28 },
      cells: { values: headers.map((_, i) => rows.map((row) => row[i])), align: headers.map((_, i) => (i >= numericFrom ? "right" : "left")),
        fill: { color: "#ffffff" }, font: { color: "#191919", size: 12, family: T.font }, line: { color: "#e6e6e6" }, height: 26 } }],
    layout: { margin: { l: 2, r: 2, t: 2, b: 2 }, paper_bgcolor: "#ffffff" },
  };
}

const pages = {
  overview: {
    title: "Overview",
    kpis: [["Patients seen", n0(t.patientsSeen), ""], ["Visits", n0(t.visits), ""],
      ["Total cost", moneyM(t.totalCost), `Visits ${moneyM(t.visitCost)} · Rx ${moneyM(t.rxCost)}`],
      ["Payer coverage", p1(t.coveragePct), "of total cost"],
      ["30-day readmissions", p1(r.ratePct), `${r.readmissions} of ${r.index} episodes`],
      ["HbA1c testing", p1(d.ratePct), `${d.tested} of ${d.patients} diabetic adults`]],
    charts: [["Monthly visits by care setting (3-month rolling average)", C.trendChart(M.trend(D, F), T)],
      ["Total cost by payer", C.costByPayerChart(P, T), "own"]],
  },
  cost_drivers: {
    title: "Cost drivers",
    kpis: [],
    charts: [[`${top80} visit reasons make up 80% of visit cost`, C.paretoChart(c, T)],
      ["Visit cost by care setting and year", tableSpec(["Care setting", ...c.matrix.years],
        c.matrix.rows.map((x) => [M.fmt.settingLabel(x.setting), ...x.values.map(money0)]), 1)]],
  },
  readmissions: {
    title: "Readmissions",
    kpis: [["Index episodes", n0(r.index), ""], ["Readmitted within 30 days", n0(r.readmissions), ""], ["30-day readmission rate", p1(r.ratePct), `${D.method[0][3].toFixed(1)}% if each stay is counted separately`]],
    charts: [["Readmission rate by discharge year", C.readmByYearChart(r, T)], ["Readmission rate by reason (5+ episodes)", C.readmByReasonChart(r, T)]],
  },
  payers_pmpm: {
    title: "Payers & PMPM",
    kpis: [],
    charts: [["Payer-paid cost per member per month, whole window", C.pmpmChart(P, T), "own"], ["Out-of-pocket cost per patient", C.oopChart(P, T), "own"]],
  },
  diabetes: {
    title: "Diabetes care gap",
    kpis: [["Diabetic adults (18-75)", n0(d.patients), ""], ["HbA1c testing rate", p1(d.ratePct), `${d.tested} tested in the last 12 months`],
      ["Care gap", n0(d.gap), "patients with no HbA1c test"], ["Control rate (below 8%)", p1(d.controlRatePct), "of those tested"]],
    charts: [["HbA1c testing rate by age band", C.a1cChart(d, T)],
      [`Outreach list: ${d.gap} patients with no HbA1c test`, tableSpec(["Patient (synthetic ID)", "Age band"], d.outreach.slice(0, 10).map((o) => [o.id, o.band]), 2)]],
  },
};
process.stdout.write(JSON.stringify(pages));
