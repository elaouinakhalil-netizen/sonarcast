#!/usr/bin/env python3
"""Builds docs/ (GitHub Pages) with privacy.html, terms.html and support.html from
assets/legal/*.md, filled with your publisher details from config.json.

    python3 tools/build_site.py
Then GitHub → Settings → Pages → Branch: main, folder /docs.
Your URLs: https://<user>.github.io/<repo>/privacy.html (and terms.html, support.html)."""
import html, json, re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
cfg = json.loads((ROOT / "config.json").read_text()) if (ROOT / "config.json").exists() else json.loads((ROOT / "config.example.json").read_text())
FILL = {"{COMPANY}": cfg.get("PUBLISHER_NAME", "SonarCast"), "{SUPPORT_EMAIL}": cfg.get("SUPPORT_EMAIL", ""),
        "{GOVERNING_LAW}": cfg.get("GOVERNING_LAW", ""), "{DATE}": "6 December 2026"}

def inline(s):
    s = html.escape(s)
    s = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", s)
    s = re.sub(r"(?<![\w@.])_([^_]+)_(?![\w@.])", r"<i>\1</i>", s)
    s = re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', s)
    return s

def md(text):
    for k, v in FILL.items():
        text = text.replace(k, v)
    out, in_ul, in_tb = [], False, False
    for line in text.split("\n"):
        if not line.startswith("- ") and in_ul: out.append("</ul>"); in_ul = False
        if not line.startswith("|") and in_tb: out.append("</table>"); in_tb = False
        if line.startswith("# "): out.append(f"<h1>{inline(line[2:])}</h1>")
        elif line.startswith("## "): out.append(f"<h2>{inline(line[3:])}</h2>")
        elif line.startswith("- "):
            if not in_ul: out.append("<ul>"); in_ul = True
            out.append(f"<li>{inline(line[2:])}</li>")
        elif line.startswith("|"):
            if re.match(r"^\|[\s\-|]+\|$", line): continue
            cells = [c.strip() for c in line.strip("|").split("|")]
            tag = "th" if not in_tb else "td"
            if not in_tb: out.append("<table>"); in_tb = True
            out.append("<tr>" + "".join(f"<{tag}>{inline(c)}</{tag}>" for c in cells) + "</tr>")
        elif line.strip(): out.append(f"<p>{inline(line)}</p>")
    if in_ul: out.append("</ul>")
    if in_tb: out.append("</table>")
    return "\n".join(out)

PAGE = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{title}</title><style>body{{font:16px/1.6 system-ui,-apple-system,Segoe UI,Roboto,sans-serif;max-width:760px;margin:0 auto;padding:24px;color:#0b192c;background:#f4f7fb}}
h1{{color:#060d1f}}h2{{margin-top:32px;color:#0b6e63}}table{{border-collapse:collapse;width:100%;font-size:14px}}td,th{{border:1px solid #cfd8e3;padding:8px;text-align:left;vertical-align:top}}
a{{color:#0b6e63}}header{{font-weight:900;letter-spacing:2px;color:#00a88f;margin-bottom:12px}}</style></head>
<body><header>◉ SONARCAST</header>{body}<p style="margin-top:40px;font-size:13px"><a href="privacy.html">Privacy</a> · <a href="terms.html">Terms</a> · <a href="support.html">Support</a></p></body></html>"""

docs = ROOT / "docs"; docs.mkdir(exist_ok=True)
for name, title in [("privacy", "SonarCast Privacy Policy"), ("terms", "SonarCast Terms of Use")]:
    (docs / f"{name}.html").write_text(PAGE.format(title=title, body=md((ROOT / f"assets/legal/{name}.md").read_text())), encoding="utf-8")
support = f"""# SonarCast Support

Questions, a spot to correct, a bug or a refund question? Email **{FILL['{SUPPORT_EMAIL}']}**. We usually answer within 2 working days.

## Subscriptions
- **Cancel**: iPhone → Settings → your name → Subscriptions → SonarCast. Android → Google Play → Profile → Payments & subscriptions → Subscriptions.
- **Restore Premium on a new phone**: SonarCast → Settings → Restore purchases (same Apple ID / Google account).
- **Refunds** are handled by Apple (reportaproblem.apple.com) or Google Play.

## Delete your data
In the app: Settings → Account & privacy → Delete my account & data. Or email us.

## Report content
Use the Report button on any community post. We review reports within 24 hours.
"""
(docs / "support.html").write_text(PAGE.format(title="SonarCast Support", body=md(support)), encoding="utf-8")
(docs / "index.html").write_text(PAGE.format(title="SonarCast", body=md("# SonarCast\n\nFishing spots, tides and bite times for anglers worldwide.")), encoding="utf-8")
print("docs/ built:", ", ".join(p.name for p in docs.iterdir()))
