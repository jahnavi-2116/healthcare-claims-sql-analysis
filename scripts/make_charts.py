"""Draw the README charts from the CSVs in results/.

Usage:  python scripts/make_charts.py
Needs:  pandas, matplotlib
"""
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "results"
OUT = ROOT / "docs" / "charts"
OUT.mkdir(parents=True, exist_ok=True)

TEXT, TEXT2, GRID, MUTED = "#191919", "#666666", "#e6e6e6", "#b3b3b3"
SERIES = ["#257de0", "#f47230", "#00b894"]   # validated categorical slots 1-3

plt.rcParams.update({
    "font.family": "DejaVu Sans", "font.size": 10,
    "text.color": TEXT, "axes.labelcolor": TEXT2,
    "xtick.color": TEXT2, "ytick.color": TEXT2,
    "axes.edgecolor": GRID, "axes.spines.top": False, "axes.spines.right": False,
    "axes.titlesize": 12, "axes.titleweight": "bold", "axes.titlelocation": "left",
    "figure.dpi": 150, "savefig.bbox": "tight", "savefig.facecolor": "white",
})


def style_hbar(ax):
    ax.spines["left"].set_visible(False)
    ax.spines["bottom"].set_visible(False)
    ax.tick_params(length=0)
    ax.xaxis.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)


def note(fig, text, y=-0.02):
    fig.text(0.0, y, text, fontsize=8, color=TEXT2, ha="left", va="top")


# 1. Monthly visits for the three busiest care settings ----------------------
df = pd.read_csv(RES / "q03_utilization_trend.csv", parse_dates=["month"])
top = df.groupby("encounter_class")["visits"].sum().nlargest(3).index.tolist()
fig, ax = plt.subplots(figsize=(8, 4))
for color, setting in zip(SERIES, top):
    s = df[df.encounter_class == setting].sort_values("month")
    ax.plot(s.month, s.rolling_3m_avg, color=color, linewidth=2, label=setting.title())
    ax.text(s.month.iloc[-1] + pd.Timedelta(days=12), s.rolling_3m_avg.iloc[-1],
            setting.title(), color=TEXT, va="center", fontsize=9)
ax.set_title("Monthly visits by care setting (3-month rolling average)")
ax.set_ylabel("Visits per month")
ax.yaxis.grid(True, color=GRID, linewidth=0.8)
ax.set_ylim(bottom=0)
ax.set_xlim(right=s.month.iloc[-1] + pd.Timedelta(days=110))
note(fig, "Source: results/q03_utilization_trend.csv. Synthetic data (Synthea), Dec 2023 - Nov 2026.")
fig.savefig(OUT / "utilization_trend.png")
plt.close(fig)

# 2. Pareto of visit cost by reason -----------------------------------------
df = pd.read_csv(RES / "q06_cost_drivers_pareto.csv").head(10).iloc[::-1]
df["reason"] = df.reason.str.replace(r" \((finding|disorder|procedure|regime/therapy)\)", "", regex=True)
colors = [SERIES[0] if v == "t" else MUTED for v in df.in_top_80pct]
fig, ax = plt.subplots(figsize=(8, 4.6))
ax.barh(df.reason, df.pct_of_cost, color=colors, height=0.7, edgecolor="white", linewidth=2)
for y, (v, c) in enumerate(zip(df.pct_of_cost, df.cumulative_pct)):
    ax.text(v + 0.4, y, f"{v:.1f}%  (cumulative {c:.0f}%)", va="center", fontsize=8.5, color=TEXT)
ax.set_title("Seven visit reasons drive 80% of visit cost")
ax.set_xlabel("Share of visit cost in the study window (%)")
ax.set_xlim(0, df.pct_of_cost.max() * 1.55)
style_hbar(ax)
note(fig, "Blue = reasons inside the first 80% of cost. Source: results/q06_cost_drivers_pareto.csv. Synthetic data.")
fig.savefig(OUT / "cost_pareto.png")
plt.close(fig)

# 3. Readmission rate: method sensitivity ------------------------------------
df = pd.read_csv(RES / "q04b_readmissions_method_check.csv").iloc[::-1]
fig, ax = plt.subplots(figsize=(8, 2.2))
ax.barh(df.method, df.readmit_rate_pct, color=[SERIES[0], MUTED], height=0.6)
for y, (r, n, k) in enumerate(zip(df.readmit_rate_pct, df.index_events, df.readmissions)):
    ax.text(r + 0.3, y, f"{r:.1f}%  ({k} of {n})", va="center", fontsize=9, color=TEXT)
ax.set_title("30-day readmission rate nearly halves once transfers are linked")
ax.set_xlabel("All-cause 30-day readmission rate (%)")
ax.set_xlim(0, df.readmit_rate_pct.max() * 1.35)
style_hbar(ax)
note(fig, "Source: results/q04b_readmissions_method_check.csv. Synthetic data.", y=-0.16)
fig.savefig(OUT / "readmission_method.png")
plt.close(fig)

# 4. Paid PMPM by payer, 2025 -------------------------------------------------
df = pd.read_csv(RES / "q10_pmpm_by_payer.csv")
df = df[(df.year == 2025) & (df.ownership != "NO_INSURANCE")].sort_values("paid_pmpm")
own_color = {"GOVERNMENT": SERIES[0], "PRIVATE": SERIES[1]}
fig, ax = plt.subplots(figsize=(8, 4))
ax.barh(df.payer_name, df.paid_pmpm, color=[own_color[o] for o in df.ownership],
        height=0.7, edgecolor="white", linewidth=2)
for y, v in enumerate(df.paid_pmpm):
    ax.text(v + 25, y, f"${v:,.0f}", va="center", fontsize=9, color=TEXT)
ax.set_title("Payer-paid cost per member per month (PMPM), 2025")
ax.set_xlabel("Paid PMPM ($)")
ax.set_xlim(0, df.paid_pmpm.max() * 1.18)
handles = [plt.Rectangle((0, 0), 1, 1, color=c) for c in own_color.values()]
ax.legend(handles, ["Government plan", "Private plan"], frameon=False, loc="lower right")
style_hbar(ax)
note(fig, "Plan names are Synthea's built-in list; amounts are simulated. Source: results/q10_pmpm_by_payer.csv.")
fig.savefig(OUT / "pmpm_by_payer.png")
plt.close(fig)

print("Charts written to", OUT)
