#!/usr/bin/env python3
"""
SonarCast world spot atlas builder.

Turns OpenStreetMap data into fishing spots for every country on Earth and
(optionally) uploads them to the Supabase table `public.atlas_spots`.

Data source: Geofabrik extracts (https://download.geofabrik.de), one file per
country (or per state/region for big countries). © OpenStreetMap contributors,
ODbL 1.0: the app must keep showing "© OpenStreetMap contributors".

What becomes a spot
  saltwater : beaches, capes, piers, breakwaters, groynes, marinas, harbours,
              lagoons, leisure=fishing on the coast
  freshwater: named rivers and wadis (one point every ~15 km along the river),
              dams, reservoirs, named lakes, leisure=fishing inland

Requirements
  * Python 3.9+ (standard library only)
  * osmium-tool on PATH  (Ubuntu/Debian: apt install osmium-tool,
                          macOS: brew install osmium-tool)

Examples
  # one country, write NDJSON only
  python3 tools/atlas/build_atlas.py --region africa/morocco
  # a whole continent and upload to Supabase
  SUPABASE_URL=https://xxxx.supabase.co SUPABASE_SERVICE_KEY=... \
    python3 tools/atlas/build_atlas.py --continent europe --upload
  # the whole world (takes hours, see .github/workflows/atlas.yml)
  python3 tools/atlas/build_atlas.py --continent all --upload
"""
from __future__ import annotations

import argparse
import json
import math
import os
import shutil
import subprocess
import sys
import time
import urllib.request
from dataclasses import dataclass, field
from pathlib import Path

GEOFABRIK_INDEX = "https://download.geofabrik.de/index-v1-nogeom.json"
USER_AGENT = "SonarCast-atlas/1.0 (+https://sonarcast.app)"
CONTINENTS = ["africa", "asia", "australia-oceania", "central-america", "europe", "north-america", "russia", "south-america"]

RIVER_SAMPLE_KM = 15.0
RIVER_MAX_POINTS = 12
DEDUPE_M = 300.0
MIN_LAKE_DIAG_M = 250.0

SALT = {"ocean", "sea", "beach", "coastalCliffs", "harbor", "reef", "offshore"}

OSMIUM_FILTERS = [
    "nwr/leisure=fishing",
    "nwr/natural=beach",
    "nwr/natural=cape",
    "nwr/man_made=pier,breakwater,groyne",
    "nwr/leisure=marina",
    "nwr/harbour=yes",
    "w/waterway=river",
    "nwr/waterway=dam",
    "nwr/natural=water",
    "nwr/landuse=reservoir",
    "n/place=city,town",
]

HARD_SURFACES = {"pebbles", "pebblestone", "shingle", "gravel", "rocks", "rock", "stone"}


# --------------------------------------------------------------------------
# Classification (same rules as the app's OsmSpotService)
# --------------------------------------------------------------------------
def classify(t: dict) -> tuple[str, str] | None:
    """Returns (environment, terrain) or None when the feature isn't a spot."""
    if t.get("waterway") == "dam":
        return "dam", "mixed"
    if t.get("natural") == "beach":
        return "beach", "rocky" if t.get("surface") in HARD_SURFACES else "sandy"
    if t.get("natural") == "cape":
        return "coastalCliffs", "rocky"
    mm = t.get("man_made")
    if mm in ("breakwater", "groyne"):
        return "harbor", "rocky"
    if mm == "pier":
        return "harbor", "mixed"
    if t.get("leisure") == "marina" or t.get("harbour") == "yes":
        return "harbor", "mixed"
    if t.get("waterway") == "river":
        return "river", "mixed"
    if t.get("natural") == "water":
        w = t.get("water")
        if w == "reservoir":
            return "reservoir", "mixed"
        if w == "lagoon":
            return "sea", "sandy"
        if w == "river":
            return "river", "mixed"
        if w in (None, "lake", "oxbow"):
            return "lake", "mixed"
        return None
    if t.get("landuse") == "reservoir":
        return "reservoir", "mixed"
    if t.get("leisure") == "fishing":
        if t.get("waterway") or t.get("water") == "river":
            return "river", "mixed"
        if t.get("fishing") == "sea" or t.get("natural") == "coastline":
            return "sea", "mixed"
        return "lake", "mixed"
    return None


def needs_name(env: str, t: dict) -> bool:
    """Rivers and lakes are only useful with a name; jetties and beaches are fine without."""
    if env in ("river", "lake", "reservoir"):
        return t.get("leisure") != "fishing"
    return False


# --------------------------------------------------------------------------
# Geometry helpers
# --------------------------------------------------------------------------
def hav_m(lat1, lon1, lat2, lon2) -> float:
    r = math.pi / 180
    x = math.sin((lat2 - lat1) * r / 2) ** 2 + math.cos(lat1 * r) * math.cos(lat2 * r) * math.sin((lon2 - lon1) * r / 2) ** 2
    return 2 * 6371000 * math.asin(min(1.0, math.sqrt(x)))


def _outer_rings(geom: dict) -> list[list]:
    if geom["type"] == "Polygon":
        return [geom["coordinates"][0]]
    if geom["type"] == "MultiPolygon":
        return [p[0] for p in geom["coordinates"]]
    return []


def representative_points(geom: dict, env: str) -> list[tuple[float, float]]:
    """(lat, lon) points for a feature. Rivers get several points along the line."""
    gt = geom["type"]
    if gt == "Point":
        lon, lat = geom["coordinates"][:2]
        return [(lat, lon)]
    if gt in ("LineString", "MultiLineString"):
        lines = [geom["coordinates"]] if gt == "LineString" else geom["coordinates"]
        if env == "river":
            pts: list[tuple[float, float]] = []
            for line in lines:
                walked = RIVER_SAMPLE_KM * 500.0  # first sample ~7.5 km in
                prev = None
                for lon, lat, *_ in line:
                    if prev is not None:
                        walked += hav_m(prev[0], prev[1], lat, lon)
                    if walked >= RIVER_SAMPLE_KM * 1000.0:
                        pts.append((lat, lon))
                        walked = 0.0
                    prev = (lat, lon)
            if not pts:
                line = max(lines, key=len)
                lon, lat, *_ = line[len(line) // 2]
                pts = [(lat, lon)]
            return pts
        line = max(lines, key=len)
        lon, lat, *_ = line[len(line) // 2]
        return [(lat, lon)]
    rings = _outer_rings(geom)
    if rings:
        ring = max(rings, key=len)
        lat = sum(c[1] for c in ring) / len(ring)
        lon = sum(c[0] for c in ring) / len(ring)
        return [(lat, lon)]
    return []


def bbox_diag_m(geom: dict) -> float:
    rings = _outer_rings(geom)
    if not rings:
        return 0.0
    xs = [c[0] for r in rings for c in r]
    ys = [c[1] for r in rings for c in r]
    return hav_m(min(ys), min(xs), max(ys), max(xs))


class Grid:
    """Tiny spatial hash for nearest-town lookups and de-duplication."""

    def __init__(self, cell_deg: float):
        self.cell = cell_deg
        self.cells: dict[tuple[int, int], list] = {}

    def _key(self, lat, lon):
        return (int(math.floor(lat / self.cell)), int(math.floor(lon / self.cell)))

    def add(self, lat, lon, item):
        self.cells.setdefault(self._key(lat, lon), []).append((lat, lon, item))

    def near(self, lat, lon, rings=1):
        ky, kx = self._key(lat, lon)
        for dy in range(-rings, rings + 1):
            for dx in range(-rings, rings + 1):
                yield from self.cells.get((ky + dy, kx + dx), ())


# --------------------------------------------------------------------------
# Feature → spots
# --------------------------------------------------------------------------
@dataclass
class Spot:
    id: str
    country: str
    name: str
    name_ar: str | None
    name_en: str | None
    region: str | None
    lat: float
    lon: float
    env: str
    terrain: str
    species: list = field(default_factory=list)

    def row(self) -> dict:
        return {
            "id": self.id, "country": self.country, "name": self.name, "name_ar": self.name_ar,
            "name_en": self.name_en, "region": self.region, "lat": round(self.lat, 5), "lon": round(self.lon, 5),
            "env": self.env, "terrain": self.terrain, "species": self.species,
        }


def read_features(path: Path):
    with open(path, "r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip().lstrip("\x1e")
            if not line:
                continue
            try:
                yield json.loads(line)
            except json.JSONDecodeError:
                continue


def build_spots(features, country: str) -> list[Spot]:
    feats = list(features)
    towns = Grid(0.5)
    for f in feats:
        p = f.get("properties") or {}
        if p.get("place") in ("city", "town") and p.get("name") and f["geometry"]["type"] == "Point":
            lon, lat = f["geometry"]["coordinates"][:2]
            towns.add(lat, lon, (p["name"], p.get("place") == "city"))

    def nearest_town(lat, lon):
        best, best_d = None, 60000.0
        for rings in (1, 2):
            for tlat, tlon, (name, is_city) in towns.near(lat, lon, rings):
                d = hav_m(lat, lon, tlat, tlon) * (0.7 if is_city else 1.0)
                if d < best_d:
                    best, best_d = name, d
            if best:
                break
        return best

    spots: list[Spot] = []
    taken = Grid(0.01)
    river_points: dict[str, int] = {}
    for f in feats:
        p = f.get("properties") or {}
        if p.get("place") in ("city", "town"):
            continue
        kind = classify(p)
        if not kind:
            continue
        env, terrain = kind
        name = (p.get("name") or "").strip()
        if not name and needs_name(env, p):
            continue
        geom = f.get("geometry") or {}
        if env == "lake" and geom.get("type") in ("Polygon", "MultiPolygon") and bbox_diag_m(geom) < MIN_LAKE_DIAG_M:
            continue
        osm_type = (p.get("@type") or "x")[0]
        osm_id = p.get("@id") or abs(hash(json.dumps(geom)[:200]))
        pts = representative_points(geom, env)
        for i, (lat, lon) in enumerate(pts):
            if env == "river":
                key = f"{name}|{country}"
                if river_points.get(key, 0) >= RIVER_MAX_POINTS:
                    break
            dup = any(e == env and hav_m(lat, lon, la, lo) < DEDUPE_M for la, lo, e in taken.near(lat, lon))
            if dup:
                continue
            taken.add(lat, lon, env)
            if env == "river":
                river_points[key] = river_points.get(key, 0) + 1
            town = nearest_town(lat, lon)
            spots.append(Spot(
                id=f"osm_{osm_type}{osm_id}" + (f"_{i}" if len(pts) > 1 else ""),
                country=country,
                name=name,
                name_ar=(p.get("name:ar") or None),
                name_en=(p.get("name:en") or None),
                region=town,
                lat=lat, lon=lon, env=env, terrain=terrain,
            ))
    return spots


# --------------------------------------------------------------------------
# Geofabrik regions
# --------------------------------------------------------------------------
def http_get(url: str, dest: Path | None = None, retries: int = 4):
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=120) as res:
                if dest is None:
                    return res.read()
                tmp = dest.with_suffix(dest.suffix + ".part")
                with open(tmp, "wb") as fh:
                    shutil.copyfileobj(res, fh, length=1 << 20)
                tmp.rename(dest)
                return dest
        except Exception as e:  # noqa: BLE001
            wait = 10 * (attempt + 1)
            print(f"  ! {url}: {e} (retry in {wait}s)", file=sys.stderr)
            time.sleep(wait)
    raise RuntimeError(f"download failed: {url}")


@dataclass
class Region:
    id: str
    path: str      # e.g. "africa/morocco"
    pbf: str
    country: str   # ISO alpha-2, "" when unknown


def load_regions() -> list[Region]:
    """All leaf extracts (countries, or states/regions for big countries)."""
    index = json.loads(http_get(GEOFABRIK_INDEX))
    feats = {f["properties"]["id"]: f["properties"] for f in index["features"]}
    parents = {p.get("parent") for p in feats.values() if p.get("parent")}

    def chain(pid):
        out = []
        while pid:
            out.append(pid)
            pid = feats.get(pid, {}).get("parent")
        return out

    def country_of(pid):
        for x in chain(pid):
            codes = feats[x].get("iso3166-1:alpha2") or []
            if codes:
                return codes[0]
        return ""

    regions = []
    for pid, p in feats.items():
        if pid in parents:
            continue  # use the smaller children instead
        pbf = (p.get("urls") or {}).get("pbf")
        if not pbf:
            continue
        path = "/".join(reversed(chain(pid)))
        regions.append(Region(pid, path, pbf, country_of(pid)))
    return sorted(regions, key=lambda r: r.path)


# --------------------------------------------------------------------------
# Processing one region
# --------------------------------------------------------------------------
def run(cmd: list[str]):
    print("  $ " + " ".join(cmd))
    subprocess.run(cmd, check=True)


def process_region(region: Region, work: Path, out: Path, keep_pbf: bool) -> list[Spot]:
    work.mkdir(parents=True, exist_ok=True)
    out.mkdir(parents=True, exist_ok=True)
    safe = region.path.replace("/", "__")
    pbf = work / f"{safe}.osm.pbf"
    filtered = work / f"{safe}.filtered.osm.pbf"
    seq = work / f"{safe}.geojsonseq"
    if not pbf.exists():
        print(f"  ↓ {region.pbf}")
        http_get(region.pbf, pbf)
    run(["osmium", "tags-filter", str(pbf), *OSMIUM_FILTERS, "-o", str(filtered), "--overwrite"])
    run(["osmium", "export", str(filtered), "-f", "geojsonseq", "-o", str(seq), "--overwrite",
         "-a", "type,id", "--format-option=print_record_separator=false"])
    spots = build_spots(read_features(seq), region.country)
    with open(out / f"{safe}.ndjson", "w", encoding="utf-8") as fh:
        for s in spots:
            fh.write(json.dumps(s.row(), ensure_ascii=False) + "\n")
    for f in (filtered, seq) + (() if keep_pbf else (pbf,)):
        f.unlink(missing_ok=True)
    return spots


def upload(spots: list[Spot], url: str, key: str, batch: int = 1000):
    endpoint = url.rstrip("/") + "/rest/v1/atlas_spots?on_conflict=id"
    headers = {
        "apikey": key, "Authorization": f"Bearer {key}", "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates,return=minimal", "User-Agent": USER_AGENT,
    }
    for i in range(0, len(spots), batch):
        body = json.dumps([s.row() for s in spots[i:i + batch]], ensure_ascii=False).encode("utf-8")
        for attempt in range(5):
            try:
                req = urllib.request.Request(endpoint, data=body, headers=headers, method="POST")
                urllib.request.urlopen(req, timeout=120).read()
                break
            except Exception as e:  # noqa: BLE001
                print(f"  ! upload batch {i}: {e}", file=sys.stderr)
                time.sleep(5 * (attempt + 1))
        else:
            raise RuntimeError("upload failed")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--region", action="append", help="Geofabrik path, e.g. africa/morocco (repeatable)")
    g.add_argument("--continent", help="|".join(CONTINENTS) + " or all")
    g.add_argument("--list", action="store_true", help="print all regions and exit")
    ap.add_argument("--work", default="atlas_work", help="download/scratch folder")
    ap.add_argument("--out", default="atlas_out", help="NDJSON output folder")
    ap.add_argument("--upload", action="store_true", help="upsert into Supabase (needs SUPABASE_URL + SUPABASE_SERVICE_KEY)")
    ap.add_argument("--keep-pbf", action="store_true")
    ap.add_argument("--skip-done", action="store_true", help="skip regions whose NDJSON already exists")
    a = ap.parse_args(argv)

    if shutil.which("osmium") is None and not a.list:
        sys.exit("osmium-tool is required (apt install osmium-tool / brew install osmium-tool)")
    regions = load_regions()
    if a.list:
        for r in regions:
            print(f"{r.path}\t{r.country}")
        return
    if a.region:
        wanted = set(a.region)
        regions = [r for r in regions if r.path in wanted or r.id in wanted]
    elif a.continent != "all":
        regions = [r for r in regions if r.path.startswith(a.continent + "/") or r.path == a.continent]
    url, key = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_SERVICE_KEY")
    if a.upload and not (url and key):
        sys.exit("--upload needs SUPABASE_URL and SUPABASE_SERVICE_KEY")

    total = 0
    for n, r in enumerate(regions, 1):
        done = Path(a.out) / (r.path.replace("/", "__") + ".ndjson")
        if a.skip_done and done.exists():
            continue
        print(f"[{n}/{len(regions)}] {r.path} ({r.country or '?'})")
        try:
            spots = process_region(r, Path(a.work), Path(a.out), a.keep_pbf)
        except Exception as e:  # noqa: BLE001
            print(f"  ! failed: {e}", file=sys.stderr)
            continue
        total += len(spots)
        print(f"  ✓ {len(spots)} spots")
        if a.upload and spots:
            upload(spots, url, key)
    print(f"done: {total} spots")


if __name__ == "__main__":
    main()
