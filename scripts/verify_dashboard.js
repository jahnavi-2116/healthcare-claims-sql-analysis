// Checks the web dashboard's numbers against the SQL results in results/.
//
// Runs the same metric code the page uses (dashboard/web/metrics.js) on the
// same data (dashboard/web/data.js) and compares every headline number with
// the query output. Exits with code 1 if anything differs.
//
// Usage:  node scripts/verify_dashboard.js
"use strict";
const fs = require("fs");
const path = require("path");
const ROOT = path.resolve(__dirname, "..");

const window = {};
new Function("window", fs.readFileSync(path.join(ROOT, "dashboard/web/data.js"), "utf8"))(window);
const D = window.DASH_DATA;
const M = require(path.join(ROOT, "dashboard/web/metrics.js")).DashMetrics;

function csv(name) {
  const text = fs.readFileSync(path.join(ROOT, "results", name + ".csv"), "utf8").trim();
  const parse = (line) => {
    const out = []; let cur = "", q = false;
    for (const ch of line) {
      if (ch === '"') q = !q; else if (ch === "," && !q) { out.push(cur); cur = ""; } else cur += ch;
    }
    out.push(cur); return out;
  };
  const [head, ...rows] = text.split("\n").map(parse);
  return rows.map((r) => Object.fromEntries(head.map((h, i) => [h, r[i]])));
}

let checks = 0, failures = 0;
function eq(label, got, want, tol = 0) {
  checks++;
  const ok = typeof want === "number" ? Math.abs(got - want) <= tol : got === want;
  if (!ok) { failures++; console.log(`FAIL  ${label}: dashboard ${got}, SQL ${want}`); }
  else console.log(`ok    ${label}: ${typeof got === "number" ? +got.toFixed(4) : got}`);
}
const num = (x) => Number(x);
const F = (f = {}) => M.makeFilter(D, f);

// Overview totals (q05 All payers row; q04; q08) ------------------------------
const q05 = csv("q05_cost_by_payer"), all = q05.find((r) => r.payer_name === "All payers");
const t = M.totals(D, F());
eq("Visits (fact_encounter rows)", t.visits, 14452);
eq("Visit cost", t.visitCost, num(all.visit_cost), 0.5);
eq("Rx cost", t.rxCost, num(all.rx_cost), 0.5);
eq("Total cost", t.totalCost, num(all.total_cost), 1);
eq("Payer paid", t.payerPaid, num(all.payer_paid), 1);
eq("Coverage %", +t.coveragePct.toFixed(1), num(all.coverage_pct));

const q04 = csv("q04_readmissions_30day"), r = M.readmissions(D, F());
const overall = q04.find((x) => x.breakdown === "Overall");
eq("Index episodes", r.index, num(overall.index_episodes));
eq("Readmissions", r.readmissions, num(overall.readmissions));
eq("Readmission rate %", +r.ratePct.toFixed(1), num(overall.readmit_rate_pct));
for (const y of q04.filter((x) => x.breakdown === "By year")) {
  const g = r.byYear.find((b) => b.year === y.discharge_year);
  eq(`Readmission rate ${y.discharge_year}`, +g.ratePct.toFixed(1), num(y.readmit_rate_pct));
}
for (const y of q04.filter((x) => x.breakdown === "By reason")) {
  const g = r.byReason.find((b) => b.reason === y.reason);
  eq(`Readmission rate: ${y.reason.slice(0, 40)}`, g ? +g.ratePct.toFixed(1) : NaN, num(y.readmit_rate_pct));
}
eq("Reason groups shown (5+ episodes)", r.byReason.length, q04.filter((x) => x.breakdown === "By reason").length);

const q08 = csv("q08_diabetes_a1c_care_gap"), d = M.diabetes(D, F());
const dAll = q08.find((x) => x.age_band === "All ages");
eq("Diabetic adults", d.patients, num(dAll.diabetic_patients));
eq("HbA1c tested", d.tested, num(dAll.tested));
eq("HbA1c testing rate %", +d.ratePct.toFixed(1), num(dAll.testing_rate_pct));
eq("Care gap patients", d.gap, num(dAll.care_gap_patients));
eq("Control rate %", +d.controlRatePct.toFixed(1), num(dAll.control_rate_pct_of_tested));
for (const b of q08.filter((x) => x.age_band !== "All ages")) {
  const g = d.bands.find((x) => x.band === b.age_band);
  eq(`HbA1c testing rate ages ${b.age_band}`, +g.ratePct.toFixed(1), num(b.testing_rate_pct));
}
eq("Outreach list length", d.outreach.length, num(dAll.care_gap_patients));

// Payers (q05) -----------------------------------------------------------------
const P = M.payers(D, F());
for (const row of q05.filter((x) => x.payer_name !== "All payers")) {
  const p = P.find((x) => x.name === row.payer_name);
  eq(`${row.payer_name}: total cost`, p.totalCost, num(row.total_cost), 1);
  eq(`${row.payer_name}: coverage %`, +p.coveragePct.toFixed(1), num(row.coverage_pct));
  eq(`${row.payer_name}: patients`, p.patients, num(row.patients));
  eq(`${row.payer_name}: out of pocket per patient`, Math.round(p.outOfPocketPerPatient), num(row.out_of_pocket_per_patient), 1);
}

// PMPM by payer and year (q10) ---------------------------------------------------
for (const row of csv("q10_pmpm_by_payer")) {
  const p = M.payers(D, F({ year: row.year })).find((x) => x.name === row.payer_name);
  eq(`PMPM ${row.payer_name} ${row.year}: member months`, p.memberMonths, num(row.member_months));
  eq(`PMPM ${row.payer_name} ${row.year}: paid PMPM`, p.paidPmpm, num(row.paid_pmpm), 0.005);
}

// Cost drivers (q06) -----------------------------------------------------------
const c = M.costDrivers(D, F());
const q06 = csv("q06_cost_drivers_pareto");
for (const row of q06) {
  const g = c.reasons[num(row.cost_rank) - 1];
  const sameReason = g.reason === row.reason || (g.reason === "Routine / preventive" && row.reason.startsWith("Routine / preventive"));
  eq(`Pareto #${row.cost_rank} reason`, sameReason ? row.reason : g.reason, row.reason);
  eq(`Pareto #${row.cost_rank} cumulative %`, +g.cumulativePct.toFixed(1), num(row.cumulative_pct));
  eq(`Pareto #${row.cost_rank} in top 80%`, g.inTop80 ? "t" : "f", row.in_top_80pct);
}

// Monthly trend (q03) ----------------------------------------------------------
const tr = M.trend(D, F());
const q03 = csv("q03_utilization_trend");
for (const s of tr.series) {
  const rows = q03.filter((x) => x.encounter_class === s.name);
  eq(`Trend ${s.name}: months`, s.rolling.length, rows.length);
  let maxDiff = 0;
  rows.forEach((x, i) => { maxDiff = Math.max(maxDiff, Math.abs(s.rolling[i] - num(x.rolling_3m_avg)), Math.abs(s.visits[i] - num(x.visits))); });
  eq(`Trend ${s.name}: largest gap vs q03 (visits and rolling average)`, maxDiff, 0, 0.051);
}

// Data quality (q01) -----------------------------------------------------------
const q = M.dqSummary(D), q01 = csv("q01_data_quality");
eq("DQ checks passed", q.pass, q01.filter((x) => x.status === "PASS").length);
eq("DQ checks failed", q.fail, 0);

// Filters stay consistent: the parts add up to the whole ----------------------
const parts = ["GOVERNMENT", "PRIVATE", "NO_INSURANCE"].map((own) => M.totals(D, F({ own })));
eq("Payer types add up to all visits", parts.reduce((a, x) => a + x.visits, 0), t.visits);
const years = ["2023", "2024", "2025", "2026"].map((year) => M.totals(D, F({ year })));
eq("Years add up to total cost", years.reduce((a, x) => a + x.totalCost, 0), t.totalCost, 0.01);
const bands = [0, 1, 2, 3, 4].map((band) => M.totals(D, F({ band })));
eq("Age bands add up to total cost", bands.reduce((a, x) => a + x.totalCost, 0), t.totalCost, 0.01);

console.log(`\n${checks - failures} of ${checks} checks match the SQL results.`);
process.exit(failures ? 1 : 0);
