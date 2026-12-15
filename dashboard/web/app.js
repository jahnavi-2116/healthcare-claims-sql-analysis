/* Draws the dashboard in the browser from window.DASH_DATA and DashMetrics. */
(function () {
  "use strict";
  const D = window.DASH_DATA, M = window.DashMetrics, C = M.charts;
  const state = { page: "overview", year: "all", own: "all", band: "all" };
  const $ = (s) => document.querySelector(s);
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const money0 = M.fmt.money0;
  const moneyM = (v) => "$" + (v / 1e6).toFixed(1) + "M";
  const p1 = (v) => (v === null ? "–" : v.toFixed(1) + "%");
  const n0 = (v) => v.toLocaleString("en-US");

  function theme() {
    const cs = getComputedStyle(document.documentElement);
    const v = (n) => cs.getPropertyValue(n).trim();
    return { surface: v("--surface-1"), text: v("--text-primary"), text2: v("--text-secondary"), grid: v("--grid"),
      s1: v("--series-1"), s2: v("--series-2"), s3: v("--series-3"), muted: v("--muted"), font: "Inter, system-ui, -apple-system, Segoe UI, sans-serif" };
  }

  function plot(id, spec) {
    const el = document.getElementById(id);
    if (el) Plotly.react(el, spec.data, spec.layout, { displayModeBar: false, responsive: true });
  }

  const kpi = (label, value, sub) => `<div class="kpi"><div class="kpi-label">${esc(label)}</div><div class="kpi-value">${value}</div>${sub ? `<div class="kpi-sub">${sub}</div>` : ""}</div>`;
  const card = (title, body, note) => `<section class="card"><h3>${esc(title)}</h3>${body}${note ? `<p class="note">${note}</p>` : ""}</section>`;
  const chart = (id, h) => `<div id="${id}" class="chart" style="height:${h}px"></div>`;
  function table(headers, rows, numericFrom) {
    const th = headers.map((h, i) => `<th class="${i >= numericFrom ? "num" : ""}">${esc(h)}</th>`).join("");
    const tr = rows.map((r) => "<tr>" + r.map((c, i) => `<td class="${i >= numericFrom ? "num" : ""}">${esc(c)}</td>`).join("") + "</tr>").join("");
    return `<div class="table-wrap"><table><thead><tr>${th}</tr></thead><tbody>${tr}</tbody></table></div>`;
  }

  // Swatch legend for the payer-type colours (identity is never colour alone).
  const ownLegend = `<div class="legend"><span><i style="background:var(--series-1)"></i>Government</span><span><i style="background:var(--series-2)"></i>Private</span><span><i style="background:var(--series-3)"></i>No insurance</span></div>`;

  const notApplied = (what) => `<span class="badge">${what}</span>`;

  // ------------------------------------------------------------------ pages
  const pages = {
    overview(F, T) {
      const t = M.totals(D, F), r = M.readmissions(D, F), d = M.diabetes(D, F), q = M.dqSummary(D);
      $("#page").innerHTML = `
        <div class="kpis">
          ${kpi("Patients seen", n0(t.patientsSeen))}
          ${kpi("Visits", n0(t.visits))}
          ${kpi("Total cost", moneyM(t.totalCost), `Visits ${moneyM(t.visitCost)} · Rx ${moneyM(t.rxCost)}`)}
          ${kpi("Payer coverage", p1(t.coveragePct), "of total cost")}
          ${kpi("30-day readmissions", p1(r.ratePct), `${r.readmissions} of ${r.index} episodes`)}
          ${kpi("HbA1c testing", p1(d.ratePct), `${d.tested} of ${d.patients} diabetic adults`)}
        </div>
        <div class="grid two">
          ${card("Monthly visits by care setting (3-month rolling average)", chart("c-trend", 300), "Top three care settings for the current filters.")}
          ${card("Total cost by payer", ownLegend + chart("c-payer", 300))}
        </div>
        <div class="dq-strip"><span class="dot pass"></span>${q.pass} data quality checks passed · <span class="dot ${q.fail ? "fail" : "pass"}"></span>${q.fail} failed · ${q.info} informational</div>`;
      plot("c-trend", C.trendChart(M.trend(D, F), T));
      plot("c-payer", C.costByPayerChart(M.payers(D, F), T));
    },

    cost(F, T) {
      const c = M.costDrivers(D, F), top80 = c.reasons.filter((r) => r.inTop80).length;
      $("#page").innerHTML = `
        <div class="grid two">
          ${card(`${top80} visit reasons make up 80% of visit cost`, chart("c-pareto", 360), "Share of visit cost for the top 10 reasons, with the running total. Blue reasons are inside the first 80%.")}
          ${card("Visit cost by care setting and year", table(["Care setting", ...c.matrix.years], c.matrix.rows.map((r) => [M.fmt.settingLabel(r.setting), ...r.values.map(money0)]), 1))}
        </div>
        ${card("Top 15 visit reasons", table(["#", "Reason", "Visits", "Visit cost", "Cost per visit", "% of cost", "Cumulative %"],
          c.reasons.slice(0, 15).map((r) => [r.rank, M.fmt.tidy(r.reason), n0(r.visits), money0(r.cost), money0(r.costPerVisit), p1(r.pctOfCost), p1(r.cumulativePct)]), 2))}`;
      plot("c-pareto", C.paretoChart(c, T));
    },

    readm(F, T) {
      const r = M.readmissions(D, F), m = D.method;
      const unfiltered = !F.yearSet && !F.bandSet;
      $("#page").innerHTML = `
        ${F.ownSet ? `<p class="filter-note">${notApplied("Payer filter not applied")} An episode can span more than one payer, so readmissions are shown for all payers.</p>` : ""}
        <div class="kpis three">
          ${kpi("Index episodes", n0(r.index))}
          ${kpi("Readmitted within 30 days", n0(r.readmissions))}
          ${kpi("30-day readmission rate", p1(r.ratePct))}
        </div>
        <div class="grid two">
          ${card("Readmission rate by discharge year", chart("c-ryear", 280), "Discharges in the last 30 days of the window are left out, because their follow-up is incomplete.")}
          ${card("Readmission rate by reason (5+ episodes)", chart("c-rreason", 280), "Small groups. Read these as directional.")}
        </div>
        ${card("Why the definition matters",
          `<p class="lead">Counting every hospital stay separately gives <b>${m[0][3].toFixed(1)}%</b> (${m[0][2]} of ${m[0][1]}). Linking stays that start within a day of the last discharge into one episode, as CMS does for transfers, gives <b>${m[1][3].toFixed(1)}%</b> (${m[1][2]} of ${m[1][1]}).</p>`,
          unfiltered ? "Whole study window, all patients." : "These two figures are for the whole study window and all patients, whatever the filters.")}`;
      plot("c-ryear", C.readmByYearChart(r, T));
      plot("c-rreason", C.readmByReasonChart(r, T));
    },

    payers(F, T) {
      const rows = M.payers(D, F), byYear = M.pmpmByYear(D, state);
      const tableRows = [];
      for (const y of byYear) for (const r of y.rows) if (r.memberMonths > 0)
        tableRows.push([M.fmt.payerLabel(r.name), y.year, n0(r.memberMonths), money0(r.payerPaid), r.own === "NO_INSURANCE" ? "–" : money0(r.paidPmpm)]);
      tableRows.sort((a, b) => a[0].localeCompare(b[0]) || a[1].localeCompare(b[1]));
      $("#page").innerHTML = `
        <div class="grid two">
          ${card("Payer-paid cost per member per month (PMPM)", ownLegend + chart("c-pmpm", 330), "What each plan paid for visits and prescriptions, divided by its member months. Pick a single year to compare with the year rows below.")}
          ${card("Out-of-pocket cost per patient", ownLegend + chart("c-oop", 330), "Patient share of visit and prescription cost, divided by patients with any cost under that payer.")}
        </div>
        ${card("Member months and PMPM by payer and year", table(["Payer", "Year", "Member months", "Payer paid", "Paid PMPM"], tableRows, 2),
          "Plan names come from Synthea's built-in list; all amounts are simulated. 2023 covers December only and 2026 runs January to November.")}`;
      plot("c-pmpm", C.pmpmChart(rows, T));
      plot("c-oop", C.oopChart(rows, T));
    },

    diabetes(F, T) {
      const d = M.diabetes(D, F);
      const ignored = [F.yearSet && "Year", F.ownSet && "Payer"].filter(Boolean);
      $("#page").innerHTML = `
        ${ignored.length ? `<p class="filter-note">${notApplied(ignored.join(" and ") + " filter not applied")} The measure always uses the last 12 months of the window and covers all payers.</p>` : ""}
        <div class="kpis four">
          ${kpi("Diabetic adults (18–75)", n0(d.patients))}
          ${kpi("HbA1c testing rate", p1(d.ratePct), `${d.tested} tested in the last 12 months`)}
          ${kpi("Care gap", n0(d.gap), "patients with no HbA1c test")}
          ${kpi("Control rate (below 8%)", p1(d.controlRatePct), "of those tested")}
        </div>
        <div class="grid two">
          ${card("HbA1c testing rate by age band", chart("c-a1c", 280), "Synthea treats almost every diabetic patient to target, so the control rate is unrealistically high. The testing gap is the useful result.")}
          ${card(`Outreach list: ${d.gap} patients with no HbA1c test`, table(["Patient (synthetic ID)", "Age band"], d.outreach.map((o) => [o.id, o.band]), 2))}
        </div>`;
      plot("c-a1c", C.a1cChart(d, T));
    },

    dq() {
      const q = M.dqSummary(D);
      $("#page").innerHTML = `
        <div class="kpis three">
          ${kpi("Checks passed", n0(q.pass))}
          ${kpi("Checks failed", n0(q.fail))}
          ${kpi("Informational", n0(q.info), "counts reported, not pass or fail")}
        </div>
        ${card("Every automated check (sql/03_data_quality.sql)", table(["Area", "Check", "Expected", "Actual", "Status"], q.rows, 2),
          "These run on the whole database, so the filters don't apply here.")}`;
    },
  };

  // ------------------------------------------------------------- controls
  function render() {
    const F = M.makeFilter(D, state), T = theme();
    document.querySelectorAll(".tab").forEach((b) => b.setAttribute("aria-selected", String(b.dataset.page === state.page)));
    $("#filters").style.visibility = state.page === "dq" ? "hidden" : "visible";
    pages[state.page](F, T);
  }

  function init() {
    const years = [...new Set(D.months.map((m) => m.slice(0, 4)))];
    const yearLabel = (y) => (y === years[0] ? `${y} (Dec only)` : y === years[years.length - 1] ? `${y} (Jan–Nov)` : y);
    $("#f-year").innerHTML = `<option value="all">All (Dec 2023 – Nov 2026)</option>` + years.map((y) => `<option value="${y}">${yearLabel(y)}</option>`).join("");
    $("#f-own").innerHTML = `<option value="all">All payers</option>` + Object.entries(M.OWN_LABEL).map(([k, v]) => `<option value="${k}">${v}</option>`).join("");
    $("#f-band").innerHTML = `<option value="all">All ages</option>` + D.bands.map((b, i) => `<option value="${i}">${b}</option>`).join("");
    for (const [id, key] of [["#f-year", "year"], ["#f-own", "own"], ["#f-band", "band"]])
      $(id).addEventListener("change", (e) => { state[key] = e.target.value; render(); });
    $("#f-reset").addEventListener("click", () => {
      Object.assign(state, { year: "all", own: "all", band: "all" });
      ["#f-year", "#f-own", "#f-band"].forEach((id) => ($(id).value = "all"));
      render();
    });
    document.querySelectorAll(".tab").forEach((b) => b.addEventListener("click", () => { state.page = b.dataset.page; render(); }));
    window.matchMedia("(prefers-color-scheme: dark)").addEventListener("change", render);
    render();
  }
  document.addEventListener("DOMContentLoaded", init);
})();
