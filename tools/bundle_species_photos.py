#!/usr/bin/env python3
"""Download one free-licence photo per species into the app at build time.

The library then shows every fish photo instantly and offline, instead of
asking Wikipedia and Wikimedia Commons from the phone. Credits (author and
licence) go to assets/data/species_credits.json for the on-photo credit line.

Only Wikimedia Commons images are used. A species whose photo cannot be
fetched is skipped: the app then falls back to loading it online.
Standard library only, so it runs on any CI runner.
"""
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "lib/core/data/encyclopedia_data.dart"
OUT_IMG = ROOT / "assets/images/species"
OUT_DATA = ROOT / "assets/data"
PUBSPEC = ROOT / "pubspec.yaml"
UA = "SonarCast/1.0 (fishing app build; https://github.com/elaouinakhalil-netizen/sonarcast)"
WIDTH = 640


def get(url, binary=False, tries=3):
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA, "Api-User-Agent": UA})
            with urllib.request.urlopen(req, timeout=20) as r:
                data = r.read()
                return data if binary else json.loads(data.decode("utf-8"))
        except Exception as e:  # noqa: BLE001
            if i == tries - 1:
                print(f"  ! {url[:90]} -> {e}")
                return None
            time.sleep(1.5 * (i + 1))


def plain(html):
    if not html:
        return None
    text = re.sub(r"<[^>]*>", " ", html)
    text = text.replace("&amp;", "&").replace("&quot;", '"').replace("&#39;", "'")
    text = re.sub(r"\s+", " ", text).strip()
    return text or None


def commons_name(url):
    parts = urllib.parse.urlparse(url).path.split("/")
    if "thumb" in parts:
        i = parts.index("thumb")
        if len(parts) > i + 3:
            return urllib.parse.unquote(parts[i + 3])
    return urllib.parse.unquote(parts[-1])


def main():
    src = DATA.read_text(encoding="utf-8")
    species = re.findall(r"Species\(\s*id:\s*'([^']+)',.*?scientific:\s*['\"]([^'\"]+)['\"]", src, re.S)
    print(f"{len(species)} species")
    OUT_IMG.mkdir(parents=True, exist_ok=True)
    OUT_DATA.mkdir(parents=True, exist_ok=True)
    credits = {}
    for sid, sci in species:
        title = urllib.parse.quote(sci.replace(" ", "_"))
        summary = get(f"https://en.wikipedia.org/api/rest_v1/page/summary/{title}")
        if not summary:
            continue
        original = (summary.get("originalimage") or {}).get("source") or (summary.get("thumbnail") or {}).get("source")
        if not original or "/wikipedia/commons/" not in original:
            print(f"  - {sid}: no Commons image")
            continue
        name = commons_name(original)
        q = urllib.parse.urlencode({
            "action": "query", "titles": f"File:{name}", "prop": "imageinfo",
            "iiprop": "url|extmetadata", "iiurlwidth": str(WIDTH), "format": "json",
        })
        meta = get(f"https://commons.wikimedia.org/w/api.php?{q}") or {}
        pages = (meta.get("query") or {}).get("pages") or {}
        info = None
        for page in pages.values():
            info = (page.get("imageinfo") or [None])[0]
        url = (info or {}).get("thumburl") or original
        img = get(url, binary=True)
        if not img or len(img) < 2000:
            continue
        (OUT_IMG / f"{sid}.jpg").write_bytes(img)
        ext = (info or {}).get("extmetadata") or {}
        credits[sid] = {
            "author": plain((ext.get("Artist") or {}).get("value")),
            "license": (ext.get("LicenseShortName") or {}).get("value"),
            "file": (info or {}).get("descriptionurl"),
        }
        print(f"  + {sid}: {len(img) // 1024} KB")
        time.sleep(0.3)

    # Background photo: angler fighting a fish at sea, Gulf of Mexico
    # (Lsuff, CC BY-SA 3.0, https://commons.wikimedia.org/wiki/File:Deepsea.JPG).
    hero_dir = ROOT / "assets/images/hero"
    hero_dir.mkdir(parents=True, exist_ok=True)
    hero = get("https://upload.wikimedia.org/wikipedia/commons/thumb/7/77/Deepsea.JPG/1280px-Deepsea.JPG", binary=True)
    has_hero = bool(hero and len(hero) > 20000)
    if has_hero:
        (hero_dir / "background.jpg").write_bytes(hero)
        print(f"  + background: {len(hero) // 1024} KB")

    (OUT_DATA / "species_credits.json").write_text(json.dumps(credits, ensure_ascii=False, indent=1), encoding="utf-8")

    # Declare the folders as assets (Flutter does not include sub-folders by itself).
    pub = PUBSPEC.read_text(encoding="utf-8")
    lines = []
    if credits and "assets/images/species/" not in pub:
        lines.append("    - assets/images/species/")
    if has_hero and "assets/images/hero/" not in pub:
        lines.append("    - assets/images/hero/")
    if "assets/data/" not in pub:
        lines.append("    - assets/data/")
    if lines:
        pub = pub.replace("    - assets/images/\n", "    - assets/images/\n" + "\n".join(lines) + "\n", 1)
        PUBSPEC.write_text(pub, encoding="utf-8")
    print(f"bundled {len(credits)} photos")


if __name__ == "__main__":
    sys.exit(main())
