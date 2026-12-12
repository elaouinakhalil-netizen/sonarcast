#!/usr/bin/env python3
"""Collect free-licence candidate photos for the app background.

Searches Wikimedia Commons for anglers fighting fish at sea, keeps only
freely licensed, large, sharp photos, and saves 800 px previews plus their
credits into ./hero_candidates/ so one can be chosen by eye.
Standard library only.
"""
import json
import re
import time
import urllib.parse
import urllib.request
from pathlib import Path

UA = "SonarCast/1.0 (fishing app; https://github.com/elaouinakhalil-netizen/sonarcast)"
OUT = Path("hero_candidates")
QUERIES = [
    "angler fighting fish boat sea",
    "fisherman bent rod fish boat",
    "sport fishing boat rod bent",
    "big game fishing rod",
    "fisherman catching fish sea boat rod",
    "fishing rod bent sea",
    "surf fishing rod bent",
    "deep sea fishing",
    "tuna fishing rod",
    "angler holding big fish boat",
]
FREE = re.compile(r"^(cc0|public domain|pd|cc by(-sa)? [1-4]\.0|cc by(-sa)? 2\.5|cc by(-sa)? 3\.0)", re.I)


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=25) as r:
        return r.read()


def plain(html):
    return re.sub(r"\s+", " ", re.sub(r"<[^>]*>", " ", html or "")).strip()


def main():
    OUT.mkdir(exist_ok=True)
    seen, picked = set(), []
    for q in QUERIES:
        params = urllib.parse.urlencode({
            "action": "query", "format": "json", "generator": "search",
            "gsrsearch": f"{q} filetype:bitmap", "gsrnamespace": "6", "gsrlimit": "20",
            "prop": "imageinfo", "iiprop": "url|size|extmetadata", "iiurlwidth": "800",
        })
        try:
            data = json.loads(get(f"https://commons.wikimedia.org/w/api.php?{params}"))
        except Exception as e:  # noqa: BLE001
            print("search failed", q, e)
            continue
        for page in (data.get("query") or {}).get("pages", {}).values():
            title = page.get("title")
            info = (page.get("imageinfo") or [None])[0]
            if not info or title in seen:
                continue
            seen.add(title)
            ext = info.get("extmetadata") or {}
            lic = (ext.get("LicenseShortName") or {}).get("value", "")
            if not FREE.match(lic.strip()) or info.get("width", 0) < 1400:
                continue
            picked.append({
                "n": len(picked) + 1,
                "title": title,
                "license": lic,
                "author": plain((ext.get("Artist") or {}).get("value")),
                "desc": plain((ext.get("ImageDescription") or {}).get("value"))[:160],
                "width": info.get("width"), "height": info.get("height"),
                "thumb": info.get("thumburl"), "page": info.get("descriptionurl"),
                "original": info.get("url"),
            })
        time.sleep(0.5)
    picked = picked[:40]
    for c in picked:
        try:
            (OUT / f"{c['n']:02d}.jpg").write_bytes(get(c["thumb"]))
        except Exception as e:  # noqa: BLE001
            print("download failed", c["title"], e)
        time.sleep(0.2)
    (OUT / "index.json").write_text(json.dumps(picked, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{len(picked)} candidates")


if __name__ == "__main__":
    main()
