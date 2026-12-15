"""Render preview images of the web dashboard for the README.

The images are drawn from the same data (dashboard/web/data.js) and the same chart
code (dashboard/web/metrics.js) the web page uses, with no filters applied. They are
composed here, not captured from a browser, so the page chrome is a close copy of
the web page rather than a screenshot of it.

Needs: node, pip install plotly kaleido==0.2.1 pillow
Usage: python3 scripts/render_dashboard_previews.py
Output: docs/dashboard/*.png
"""
import io
import json
import os
import subprocess
from pathlib import Path

import plotly
from kaleido.scopes.plotly import PlotlyScope
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "dashboard"
FONT_DIR = Path("/usr/share/fonts/opentype/inter")

W = 1400            # page width in px
PAD = 40            # outer padding
GAP = 20            # space between cards
CARD_W = W - 2 * PAD
CHART_H = 400
PAGE_BG, SURFACE, BORDER = "#f9f9f9", "#ffffff", "#e6e6e6"
TEXT, TEXT2, ACCENT = "#191919", "#666666", "#257de0"
OWN_LEGEND = [("Government", "#257de0"), ("Private", "#f47230"), ("No insurance", "#00b894")]
TABS = ["Overview", "Cost drivers", "Readmissions", "Payers & PMPM", "Diabetes care gap", "Data quality"]


def font(weight, size):
    for name in (f"Inter-{weight}.otf", "Inter-Regular.otf"):
        p = FONT_DIR / name
        if p.exists():
            return ImageFont.truetype(str(p), size)
    return ImageFont.truetype("DejaVuSans.ttf", size)


def render_chart(scope, spec, width, height):
    fig = {"data": spec["data"], "layout": {**spec["layout"], "width": width, "height": height,
                                             "paper_bgcolor": SURFACE, "plot_bgcolor": SURFACE}}
    png = scope.transform(fig, format="png", width=width, height=height, scale=1)
    return Image.open(io.BytesIO(png)).convert("RGB")


def card(draw, x, y, w, h):
    draw.rounded_rectangle([x, y, x + w, y + h], radius=10, fill=SURFACE, outline=BORDER, width=1)


def page_image(scope, key, page):
    kpis, charts = page["kpis"], page["charts"]
    kpi_h = 104 if kpis else 0
    header_h = 150
    def chart_h(spec):
        # A table is sized to its rows; charts get the standard height.
        d0 = spec["data"][0]
        return 32 + 26 * len(d0["cells"]["values"][0]) + 6 if d0.get("type") == "table" else CHART_H
    height = header_h + (kpi_h + GAP if kpis else 0) + sum(chart_h(c[1]) + 56 + GAP for c in charts) + PAD - GAP + 40
    img = Image.new("RGB", (W, height), PAGE_BG)
    d = ImageDraw.Draw(img)

    # Header and tab strip, as on the web page.
    d.text((PAD, 30), "Healthcare Claims Dashboard", font=font("SemiBold", 26), fill=TEXT)
    d.text((PAD, 66), "Synthetic Michigan claims (Synthea) · Dec 2023 to Nov 2026 · no filters applied",
           font=font("Regular", 15), fill=TEXT2)
    tx, ty = PAD, 104
    for t in TABS:
        f = font("Medium", 15)
        tw = d.textlength(t, font=f)
        active = t == page["title"]
        d.text((tx, ty), t, font=f, fill=TEXT if active else TEXT2)
        if active:
            d.rectangle([tx, ty + 26, tx + tw, ty + 28], fill=ACCENT)
        tx += tw + 30
    d.line([PAD, ty + 29, W - PAD, ty + 29], fill=BORDER, width=1)

    y = header_h
    if kpis:
        n = len(kpis)
        kw = (CARD_W - GAP * (n - 1)) / n
        for i, (label, value, sub) in enumerate(kpis):
            x = PAD + i * (kw + GAP)
            card(d, x, y, kw, kpi_h)
            d.text((x + 16, y + 14), label, font=font("Medium", 14), fill=TEXT2)
            d.text((x + 16, y + 38), value, font=font("SemiBold", 28), fill=TEXT)
            if sub:
                sf = font("Regular", 12)
                while d.textlength(sub, font=sf) > kw - 28 and len(sub) > 4:
                    sub = sub[:-2].rstrip() + "…"
                d.text((x + 16, y + 78), sub, font=sf, fill=TEXT2)
        y += kpi_h + GAP

    for title, spec, *extra in charts:
        h = chart_h(spec)
        chart_card_h = h + 56
        card(d, PAD, y, CARD_W, chart_card_h)
        d.text((PAD + 20, y + 16), title, font=font("SemiBold", 17), fill=TEXT)
        if extra and extra[0] == "own":   # payer-type swatch legend, as on the web page
            lx, lf = PAD + 40 + d.textlength(title, font=font("SemiBold", 17)), font("Regular", 13)
            for name, colour in OWN_LEGEND:
                d.rounded_rectangle([lx, y + 21, lx + 11, y + 32], radius=2, fill=colour)
                d.text((lx + 17, y + 18), name, font=lf, fill=TEXT2)
                lx += 17 + d.textlength(name, font=lf) + 18
        chart = render_chart(scope, spec, CARD_W - 40, h)
        img.paste(chart, (PAD + 20, y + 46))
        y += chart_card_h + GAP

    d.text((PAD, height - 34), "Preview drawn from the dashboard's own data and chart code. "
           "All data is synthetic; no real patients.", font=font("Regular", 12), fill=TEXT2)
    return img


def main():
    snap = subprocess.run(["node", str(ROOT / "scripts" / "dashboard_snapshot.js")],
                          check=True, capture_output=True, text=True).stdout
    pages = json.loads(snap)
    scope = PlotlyScope(plotlyjs=os.path.join(os.path.dirname(plotly.__file__), "package_data", "plotly.min.js"))
    OUT.mkdir(parents=True, exist_ok=True)
    for i, (key, page) in enumerate(pages.items(), start=1):
        path = OUT / f"{i}_{key}.png"
        page_image(scope, key, page).save(path, optimize=True)
        print("wrote", path.relative_to(ROOT))


if __name__ == "__main__":
    main()
