"""Steg 2: hämta, kontrollera, räkna och skriv facts.json. Publicerar inget.

    python run.py                      # alla elområden, i dag
    python run.py --zones SE3 --date 2026-10-11
    python run.py --fixtures tests/fixtures --zones SE3 --days 0

Om något dygn som behövs inte går att hämta eller inte klarar kontrollen
skrivs INGEN ny facts.json. Den gamla ligger kvar, så sajten visar hellre
gårdagens kontrollerade siffror än dagens okontrollerade.
"""
import argparse
import json
import os
import sys
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import calc   # noqa: E402
import facts  # noqa: E402
import spot   # noqa: E402

CACHE = HERE / "data" / "spot"


def stockholm_today():
    """Dagens datum i Sverige. Byggmaskiner i molnet går på UTC, och strax
    efter midnatt svensk tid är det fortfarande gårdagen där."""
    try:
        from zoneinfo import ZoneInfo
        return datetime.now(ZoneInfo("Europe/Stockholm")).date()
    except Exception:  # Windows utan tzdata: datorns egen klocka är svensk
        return date.today()
OFFERS = HERE / "offers.json"
OUT = HERE / "out" / "facts.json"


def get_day(day, zone, fixtures=None, cache=True):
    """Ett validerat dygn. Passerade dygn ändras inte och sparas lokalt."""
    if fixtures:
        path = Path(fixtures) / f"{day.isoformat()}_{zone}.json"
        if not path.exists():
            raise spot.NotPublished(f"{zone} {day}: ingen testfil")
        raw = json.loads(path.read_text(encoding="utf-8"))
        return {"zone": zone, "date": day.isoformat(), "source": spot.SOURCE_NAME,
                "source_url": spot.url_for(day, zone), "fetched_at": "testdata",
                "intervals": spot.parse(raw, day, zone)}
    cached = CACHE / zone / f"{day.isoformat()}.json"
    if cache and cached.exists():
        return spot.from_json(json.loads(cached.read_text(encoding="utf-8")))
    bundle = spot.fetch(day, zone)
    if cache and day < stockholm_today():
        cached.parent.mkdir(parents=True, exist_ok=True)
        cached.write_text(json.dumps(spot.to_json(bundle), ensure_ascii=False), encoding="utf-8")
    return bundle


def collect(zones, today, days, fixtures=None):
    out = {}
    for zone in zones:
        z = {"idag": get_day(today, zone, fixtures)}
        try:
            z["imorgon"] = get_day(today + timedelta(days=1), zone, fixtures)
        except spot.NotPublished:
            z["imorgon"] = None
        hist_days = spot.days_back(today, days) if days else [today]
        z["historik"] = [z["idag"] if d == today else get_day(d, zone, fixtures)
                         for d in hist_days]
        out[zone] = z
    return out


def write_atomic(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=1, default=str), encoding="utf-8")
    os.replace(tmp, path)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--zones", default=",".join(spot.ZONES))
    ap.add_argument("--date", default=stockholm_today().isoformat())
    ap.add_argument("--days", type=int, default=30, help="historik i dygn (0 = bara i dag)")
    ap.add_argument("--fixtures", help="läs testfiler i stället för källan")
    ap.add_argument("--out", default=str(OUT))
    a = ap.parse_args(argv)

    today = date.fromisoformat(a.date)
    zones = [z.strip() for z in a.zones.split(",") if z.strip()]
    try:
        data = collect(zones, today, a.days, a.fixtures)
    except (spot.DataError, spot.NotPublished) as e:
        print("STOPP, ingen ny facts.json skrevs:", e)
        return 2

    raw_offers = json.loads(OFFERS.read_text(encoding="utf-8")) if OFFERS.exists() else []
    offers, rejected = calc.load_offers(raw_offers, today)
    generated = datetime.now(timezone.utc).isoformat(timespec="seconds")
    result = facts.build(generated, data, offers, rejected)
    write_atomic(Path(a.out), result)

    print(f"facts.json: {len(result['facts'])} fakta, {len(offers)} avtal godkända, "
          f"{len(rejected)} avvisade -> {a.out}")
    for zone in zones:
        f = result["facts"]
        line = f"  {zone} i dag {f[f'spot.{zone}.idag.snitt']['display']}"
        if f"spot.{zone}.imorgon.snitt" in f:
            line += f", i morgon {f[f'spot.{zone}.imorgon.snitt']['display']}"
        print(line)
    for r in rejected:
        print("  AVVISAT:", r)
    return 0


if __name__ == "__main__":
    sys.exit(main())
