/*
 * Dashboard metrics and chart specs.
 *
 * Pure functions: they take the aggregated data (window.DASH_DATA, built by
 * scripts/build_dashboard.py) and the current filters, and return numbers and
 * Plotly figure specs. The browser page (app.js) draws them; the check script
 * (scripts/verify_dashboard.js) runs the same functions in Node and compares
 * every number with the SQL results in results/.
 *
 * Each measure follows the DAX in dashboard/POWER_BI_SPEC.md, so the web
 * dashboard and the Power BI report show the same numbers.
 */
(function (root) {
  "use strict";

  const ALL = "all";

  // ---------------------------------------------------------------- filters
  function makeFilter(D, f) {
    const year = f.year || ALL, own = f.own || ALL, band = f.band === undefined ? ALL : f.band;
    const monthYear = D.months.map((m) => m.slice(0, 4));
    return {
      month: (m) => year === ALL || monthYear[m] === year,
      year: (y) => year === ALL || String(y) === year,
      payer: (p) => own === ALL || D.payers[p][1] === own,
      band: (b) => band === ALL || String(b) === String(band),
      yearSet: year !== ALL, ownSet: own !== ALL, bandSet: band !== ALL,
    };
  }

  const sum = (a) => a.reduce((x, y) => x + y, 0);
  const pct = (n, d) => (d ? (100 * n) / d : null);

  // Visits, cost and coverage ------------------------------------------------
  function totals(D, F) {
    let visits = 0, vCost = 0, vPaid = 0, rCost = 0, rPaid = 0;
    for (const [m, , p, b, , n, c, pd] of D.enc)
      if (F.month(m) && F.payer(p) && F.band(b)) { visits += n; vCost += c; vPaid += pd; }
    for (const [m, p, b, c, pd] of D.rx)
      if (F.month(m) && F.payer(p) && F.band(b)) { rCost += c; rPaid += pd; }
    const seen = new Set();
    for (const [pt, m, p, b] of D.seen) if (F.month(m) && F.payer(p) && F.band(b)) seen.add(pt);
    return {
      visits, patientsSeen: seen.size,
      visitCost: vCost / 100, rxCost: rCost / 100,
      totalCost: (vCost + rCost) / 100, payerPaid: (vPaid + rPaid) / 100,
      patientPaid: (vCost + rCost - vPaid - rPaid) / 100,
      coveragePct: pct(vPaid + rPaid, vCost + rCost),
    };
  }

  // Readmissions (payer filter does not apply: an episode can span payers)
  function readmissions(D, F) {
    const rows = D.readm.filter(([b, y]) => F.band(b) && F.year(y));
    const idx = rows.length, readm = sum(rows.map((r) => r[3]));
    const byYear = {}, byReason = {};
    for (const [, y, r, rd] of rows) {
      (byYear[y] = byYear[y] || [0, 0])[0]++; byYear[y][1] += rd;
      const name = D.readmReasons[r];
      (byReason[name] = byReason[name] || [0, 0])[0]++; byReason[name][1] += rd;
    }
    return {
      index: idx, readmissions: readm, ratePct: pct(readm, idx),
      byYear: Object.keys(byYear).sort().map((y) => ({ year: y, index: byYear[y][0], readmissions: byYear[y][1], ratePct: pct(byYear[y][1], byYear[y][0]) })),
      // groups under 5 episodes are hidden, as in q04
      byReason: Object.entries(byReason).filter(([, v]) => v[0] >= 5)
        .map(([reason, v]) => ({ reason, index: v[0], readmissions: v[1], ratePct: pct(v[1], v[0]) }))
        .sort((a, b) => b.ratePct - a.ratePct || b.index - a.index),
    };
  }

  // Diabetes HbA1c measure (fixed measurement year; only the age filter applies)
  function diabetes(D, F) {
    const rows = D.dm.filter(([, b]) => F.band(b));
    const n = rows.length, tested = sum(rows.map((r) => r[2])), controlled = sum(rows.map((r) => r[3]));
    const bands = ["18-44", "45-64", "65-75"].map((band) => {
      const g = rows.filter((r) => r[0] === band), t = sum(g.map((r) => r[2]));
      return { band, patients: g.length, tested: t, ratePct: pct(t, g.length), gap: g.length - t };
    }).filter((g) => g.patients > 0);
    const outreach = rows.filter((r) => r[2] === 0)
      .map((r) => ({ id: r[6], band: r[0] }))
      .sort((a, b) => a.band.localeCompare(b.band) || a.id.localeCompare(b.id));
    return { patients: n, tested, ratePct: pct(tested, n), gap: n - tested, controlRatePct: pct(controlled, tested), bands, outreach };
  }

  // Monthly visits by care setting, 3-month rolling average (q03)
  function trend(D, F) {
    const months = D.months.map((_, i) => i).filter(F.month);
    const bySetting = D.settings.map(() => months.map(() => 0));
    const pos = new Map(months.map((m, i) => [m, i]));
    for (const [m, s, p, b, , n] of D.enc)
      if (pos.has(m) && F.payer(p) && F.band(b)) bySetting[s][pos.get(m)] += n;
    const top = D.settings.map((name, s) => ({ name, s, total: sum(bySetting[s]) }))
      .sort((a, b) => b.total - a.total).slice(0, 3);
    const roll = (v) => v.map((_, i) => sum(v.slice(Math.max(0, i - 2), i + 1)) / Math.min(3, i + 1));
    return {
      months: months.map((m) => D.months[m]),
      series: top.map((t) => ({ name: t.name, visits: bySetting[t.s], rolling: roll(bySetting[t.s]) })),
    };
  }

  // Cost by payer, out-of-pocket per patient, PMPM ----------------------------
  function payers(D, F) {
    const P = D.payers.map(([name, own]) => ({ name, own, visitCost: 0, rxCost: 0, paid: 0, memberMonths: 0, patients: new Set() }));
    for (const [m, , p, b, , , c, pd] of D.enc) if (F.month(m) && F.band(b)) { P[p].visitCost += c; P[p].paid += pd; }
    for (const [m, p, b, c, pd] of D.rx) if (F.month(m) && F.band(b)) { P[p].rxCost += c; P[p].paid += pd; }
    for (const [m, p, b, n] of D.mm) if (F.month(m) && F.band(b)) P[p].memberMonths += n;
    for (const [pt, m, p, b] of D.costpat) if (F.month(m) && F.band(b)) P[p].patients.add(pt);
    return P.map((x, i) => ({ i, ...x })).filter((x) => F.payer(x.i)).map((x) => {
      const cost = x.visitCost + x.rxCost, patients = x.patients.size;
      return {
        name: x.name, own: x.own, totalCost: cost / 100, payerPaid: x.paid / 100,
        coveragePct: pct(x.paid, cost), patients, memberMonths: x.memberMonths,
        outOfPocketPerPatient: patients ? (cost - x.paid) / 100 / patients : null,
        paidPmpm: x.memberMonths ? x.paid / 100 / x.memberMonths : null,
      };
    });
  }

  function pmpmByYear(D, f) {
    const years = [...new Set(D.months.map((m) => m.slice(0, 4)))]
      .filter((y) => !f.year || f.year === ALL || f.year === y);
    return years.map((year) => ({ year, rows: payers(D, makeFilter(D, { ...f, year })) }));
  }

  // Cost drivers (Pareto, q06) ------------------------------------------------
  function costDrivers(D, F) {
    const R = D.reasons.map((reason) => ({ reason, visits: 0, cost: 0 }));
    const years = [...new Set(D.months.map((m) => m.slice(0, 4)))];
    const matrix = D.settings.map(() => years.map(() => 0));
    for (const [m, s, p, b, r, n, c] of D.enc) {
      if (!(F.payer(p) && F.band(b))) continue;
      if (F.month(m)) { R[r].visits += n; R[r].cost += c; }
      matrix[s][years.indexOf(D.months[m].slice(0, 4))] += c;
    }
    const total = sum(R.map((r) => r.cost));
    let run = 0;
    const ranked = R.filter((r) => r.visits > 0).sort((a, b) => b.cost - a.cost).map((r, i) => {
      const before = run; run += r.cost;
      return { rank: i + 1, reason: r.reason, visits: r.visits, cost: r.cost / 100,
        costPerVisit: r.cost / 100 / r.visits, pctOfCost: pct(r.cost, total),
        cumulativePct: pct(run, total), inTop80: pct(before, total) < 80 };
    });
    const keepYears = years.filter((y) => F.year(y));
    return {
      reasons: ranked,
      matrix: { years: keepYears, rows: D.settings.map((s, i) => ({ setting: s, values: keepYears.map((y) => matrix[i][years.indexOf(y)] / 100) }))
        .filter((r) => sum(r.values) > 0).sort((a, b) => sum(b.values) - sum(a.values)) },
    };
  }

  function dqSummary(D) {
    const count = (s) => D.dq.filter((r) => r[4] === s).length;
    return { pass: count("PASS"), fail: count("FAIL"), info: count("INFO"), rows: D.dq };
  }

  // ------------------------------------------------------------ chart specs
  const OWN_LABEL = { GOVERNMENT: "Government", PRIVATE: "Private", NO_INSURANCE: "No insurance" };
  const payerLabel = (n) => (n === "NO_INSURANCE" ? "No insurance" : n);
  const tidy = (s) => s.replace(/\s+\((disorder|finding|procedure|situation|regime\/therapy)\)$/, "").replace(/\s{2,}/g, " ");
  const SETTING_LABEL = { snf: "Skilled nursing", urgentcare: "Urgent care", ambulatory: "Ambulatory", inpatient: "Inpatient",
    wellness: "Wellness", outpatient: "Outpatient", emergency: "Emergency", hospice: "Hospice", home: "Home health", virtual: "Virtual" };
  const settingLabel = (s) => SETTING_LABEL[s] || s[0].toUpperCase() + s.slice(1);
  const short = (s, n) => (s.length > n ? s.slice(0, n - 1) + "…" : s);
  const money0 = (v) => "$" + Math.round(v).toLocaleString("en-US");

  function baseLayout(T, extra) {
    return Object.assign({
      paper_bgcolor: T.surface, plot_bgcolor: T.surface,
      font: { family: T.font, size: 12, color: T.text2 },
      margin: { l: 10, r: 20, t: 10, b: 30 },
      showlegend: false, hoverlabel: { font: { family: T.font } },
    }, extra);
  }
  const axis = (T, extra) => Object.assign({ gridcolor: T.grid, linecolor: T.grid, zeroline: false, tickfont: { color: T.text2 }, automargin: true, fixedrange: true }, extra);

  function trendChart(t, T) {
    const colors = [T.s1, T.s2, T.s3];
    const data = t.series.map((s, i) => ({
      type: "scatter", mode: "lines", x: t.months, y: s.rolling, name: s.name,
      line: { color: colors[i], width: 2 }, customdata: s.visits,
      hovertemplate: "%{x|%b %Y}<br>" + settingLabel(s.name) + ": %{customdata} visits<br>3-month average: %{y:.0f}<extra></extra>",
    }));
    // direct labels at the line ends instead of a legend
    const annotations = t.series.map((s, i) => ({
      x: t.months[t.months.length - 1], y: s.rolling[s.rolling.length - 1], xanchor: "left", xshift: 6,
      text: settingLabel(s.name), showarrow: false, font: { color: T.text, size: 12 },
    }));
    return { data, layout: baseLayout(T, { margin: { l: 10, r: 90, t: 10, b: 30 }, hovermode: "x unified",
      xaxis: axis(T, { showgrid: false, tickformat: "%b %Y" }), yaxis: axis(T, { title: { text: "Visits per month", font: { size: 11 } }, rangemode: "tozero" }), annotations }) };
  }

  function hbar(items, T, opts) {
    const it = items.slice().reverse();
    return {
      data: [{ type: "bar", orientation: "h", y: it.map((d) => d.label), x: it.map((d) => d.value),
        marker: { color: it.map((d) => d.color || T.s1), line: { width: 0 } }, width: 0.7,
        text: it.map((d) => d.text), textposition: "outside", cliponaxis: false, textfont: { color: T.text, size: 11 },
        customdata: it.map((d) => d.hover || d.text), hovertemplate: "%{y}<br>%{customdata}<extra></extra>" }],
      layout: baseLayout(T, { margin: { l: 10, r: opts.right || 70, t: 10, b: 20 }, bargap: 0.25,
        xaxis: axis(T, { showgrid: true, showticklabels: false, rangemode: "tozero" }),
        yaxis: axis(T, { showgrid: false, ticks: "", tickfont: { color: T.text, size: 11 } }) }),
    };
  }

  function costByPayerChart(rows, T) {
    const own = { GOVERNMENT: T.s1, PRIVATE: T.s2, NO_INSURANCE: T.s3 };
    return hbar(rows.slice().sort((a, b) => b.totalCost - a.totalCost).map((r) => ({
      label: payerLabel(r.name), value: r.totalCost, color: own[r.own],
      text: "$" + (r.totalCost / 1e6).toFixed(1) + "M",
      hover: money0(r.totalCost) + " · payer covered " + (r.coveragePct === null ? "n/a" : r.coveragePct.toFixed(1) + "%") })), T, { right: 60 });
  }

  function paretoChart(c, T) {
    const top = c.reasons.slice(0, 10);
    return hbar(top.map((r) => ({ label: short(tidy(r.reason), 34), value: r.pctOfCost, color: r.inTop80 ? T.s1 : T.muted,
      text: r.pctOfCost.toFixed(1) + "%  (cum. " + r.cumulativePct.toFixed(0) + "%)",
      hover: money0(r.cost) + " · " + r.visits.toLocaleString("en-US") + " visits · " + money0(r.costPerVisit) + " per visit" })), T, { right: 120 });
  }

  function readmByYearChart(r, T) {
    return {
      data: [{ type: "bar", x: r.byYear.map((y) => y.year), y: r.byYear.map((y) => y.ratePct), marker: { color: T.s1 }, width: 0.55,
        text: r.byYear.map((y) => y.ratePct.toFixed(1) + "%"), textposition: "outside", cliponaxis: false, textfont: { color: T.text },
        customdata: r.byYear.map((y) => y.readmissions + " of " + y.index + " episodes"),
        hovertemplate: "%{x}: %{y:.1f}%<br>%{customdata}<extra></extra>" }],
      layout: baseLayout(T, { margin: { l: 10, r: 10, t: 20, b: 30 },
        xaxis: axis(T, { type: "category", showgrid: false }), yaxis: axis(T, { ticksuffix: "%", rangemode: "tozero" }) }),
    };
  }

  function readmByReasonChart(r, T) {
    return hbar(r.byReason.map((g) => ({ label: short(tidy(g.reason), 34), value: g.ratePct,
      text: g.ratePct.toFixed(1) + "%  (" + g.readmissions + " of " + g.index + ")" })), T, { right: 100 });
  }

  function pmpmChart(rows, T) {
    const own = { GOVERNMENT: T.s1, PRIVATE: T.s2, NO_INSURANCE: T.s3 };
    return hbar(rows.filter((r) => r.own !== "NO_INSURANCE" && r.paidPmpm !== null)
      .sort((a, b) => b.paidPmpm - a.paidPmpm)
      .map((r) => ({ label: payerLabel(r.name), value: r.paidPmpm, color: own[r.own], text: money0(r.paidPmpm),
        hover: money0(r.paidPmpm) + " per member per month · " + r.memberMonths.toLocaleString("en-US") + " member months" })), T, { right: 60 });
  }

  function oopChart(rows, T) {
    const own = { GOVERNMENT: T.s1, PRIVATE: T.s2, NO_INSURANCE: T.s3 };
    return hbar(rows.filter((r) => r.outOfPocketPerPatient !== null)
      .sort((a, b) => b.outOfPocketPerPatient - a.outOfPocketPerPatient)
      .map((r) => ({ label: payerLabel(r.name), value: r.outOfPocketPerPatient, color: own[r.own], text: money0(r.outOfPocketPerPatient),
        hover: money0(r.outOfPocketPerPatient) + " per patient · " + r.patients + " patients" })), T, { right: 60 });
  }

  function a1cChart(d, T) {
    return {
      data: [{ type: "bar", x: d.bands.map((b) => "Ages " + b.band), y: d.bands.map((b) => b.ratePct), marker: { color: T.s1 }, width: 0.55,
        text: d.bands.map((b) => b.ratePct.toFixed(1) + "%"), textposition: "outside", cliponaxis: false, textfont: { color: T.text },
        customdata: d.bands.map((b) => b.tested + " of " + b.patients + " tested · " + b.gap + " with a care gap"),
        hovertemplate: "%{x}: %{y:.1f}%<br>%{customdata}<extra></extra>" }],
      layout: baseLayout(T, { margin: { l: 10, r: 10, t: 20, b: 30 },
        xaxis: axis(T, { showgrid: false }), yaxis: axis(T, { ticksuffix: "%", range: [0, 105] }) }),
    };
  }

  root.DashMetrics = {
    ALL, OWN_LABEL, makeFilter, totals, readmissions, diabetes, trend, payers, pmpmByYear, costDrivers, dqSummary,
    charts: { trendChart, costByPayerChart, paretoChart, readmByYearChart, readmByReasonChart, pmpmChart, oopChart, a1cChart },
    fmt: { money0, tidy, payerLabel, settingLabel },
  };
})(typeof module !== "undefined" && module.exports ? module.exports : window);
