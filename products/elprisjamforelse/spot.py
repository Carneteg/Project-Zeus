"""Datahämtaren: spotpriser per elområde från Elpriset just nu.

Ingen AI här. Allt som kommer in kontrolleras innan det får räknas på:
fel form, hål i tidsserien eller orimliga priser stoppar körningen i
stället för att bli en siffra på sajten.

Källa: https://www.elprisetjustnu.se/elpris-api (fri att använda, de ber
om källhänvisning). Priserna är spotpris exklusive moms, påslag, skatt
och nätavgift. Kvartspriser (96 per dygn) sedan 2025-10-01, timpriser före.
"""
import json
import urllib.error
import urllib.request
from datetime import date, datetime, timedelta, timezone

API = "https://www.elprisetjustnu.se/api/v1/prices/{y}/{m:02d}-{d:02d}_{zone}.json"
SOURCE_NAME = "Elpriset just nu (elprisetjustnu.se)"
ZONES = ("SE1", "SE2", "SE3", "SE4")

# Utanför detta spann är det datafel, inte marknad. Spotpriset kan bli
# negativt; det högsta svenska timpriset hittills ligger kring 8 kr/kWh.
MIN_SEK_PER_KWH = -2.0
MAX_SEK_PER_KWH = 30.0
ALLOWED_MINUTES = (15, 60)
# Källan blockerar Pythons standard-User-Agent (HTTP 403). Säg vilka vi är.
USER_AGENT = "elprisjamforelse/0.1 (Refraim AB; spotpris med kallhanvisning)"


class DataError(Exception):
    """Källan svarade, men med något vi inte litar på."""


class NotPublished(Exception):
    """Dagen finns inte än (morgondagen publiceras tidigast 13:00)."""


def url_for(day, zone):
    if zone not in ZONES:
        raise ValueError(f"okänt elområde: {zone}")
    return API.format(y=day.year, m=day.month, d=day.day, zone=zone)


def parse(raw, day, zone):
    """Validera källans JSON och gör om den till intervall:
    [{"start": datetime, "end": datetime, "sek_per_kwh": float}, ...]"""
    if not isinstance(raw, list) or not raw:
        raise DataError(f"{zone} {day}: tomt eller fel format")
    rows = []
    for i, row in enumerate(raw):
        try:
            price = row["SEK_per_kWh"]
            start = datetime.fromisoformat(row["time_start"])
            end = datetime.fromisoformat(row["time_end"])
        except (KeyError, TypeError, ValueError) as e:
            raise DataError(f"{zone} {day}: rad {i} saknar fält ({e})")
        if isinstance(price, bool) or not isinstance(price, (int, float)):
            raise DataError(f"{zone} {day}: rad {i} har pris som inte är ett tal")
        if not MIN_SEK_PER_KWH <= price <= MAX_SEK_PER_KWH:
            raise DataError(f"{zone} {day}: rad {i} har orimligt pris {price} kr/kWh")
        if start.tzinfo is None or end.tzinfo is None:
            raise DataError(f"{zone} {day}: rad {i} saknar tidszon")
        rows.append((start, end, float(price)))

    # Källans time_end har fel tidszon på raden där klockan ställs tillbaka
    # (2025-10-26 02:45: slut "03:00+01:00" i stället för "03:00+02:00").
    # Starttiderna stämmer, så varje intervall slutar där nästa börjar;
    # bara sista radens time_end används.
    intervals = []
    for i, (start, end, price) in enumerate(rows):
        if i + 1 < len(rows):
            end = rows[i + 1][0]
        minutes = (end - start).total_seconds() / 60
        if minutes not in ALLOWED_MINUTES:
            raise DataError(f"{zone} {day}: hål, överlapp eller udda längd "
                            f"({minutes:g} min) vid rad {i}")
        intervals.append({"start": start, "end": end, "sek_per_kwh": price})

    if intervals[0]["start"].date() != day:
        raise DataError(f"{zone} {day}: serien börjar {intervals[0]['start'].date()}")
    hours = (intervals[-1]["end"] - intervals[0]["start"]).total_seconds() / 3600
    if hours not in (23, 24, 25):  # 23 och 25 vid sommartidsbytena
        raise DataError(f"{zone} {day}: serien täcker {hours:g} timmar, inte ett dygn")
    return intervals


def fetch(day, zone, timeout=20, opener=urllib.request.urlopen):
    """Hämta och validera ett dygn. Returnerar ett paket med källa och
    hämtningstid, så att varje siffra senare kan spåras."""
    url = url_for(day, zone)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT,
                                               "Accept": "application/json"})
    try:
        with opener(req, timeout=timeout) as resp:
            raw = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        if e.code == 404:
            raise NotPublished(f"{zone} {day} är inte publicerad än")
        raise DataError(f"{zone} {day}: HTTP {e.code} från källan")
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError) as e:
        raise DataError(f"{zone} {day}: källan svarade inte som väntat ({e})")
    return {
        "zone": zone,
        "date": day.isoformat(),
        "source": SOURCE_NAME,
        "source_url": url,
        "fetched_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "intervals": parse(raw, day, zone),
    }


def days_back(today, n):
    """De n senaste hela dygnen före today, äldst först."""
    return [today - timedelta(days=k) for k in range(n, 0, -1)]


def to_json(bundle):
    out = dict(bundle)
    out["intervals"] = [
        {"start": iv["start"].isoformat(), "end": iv["end"].isoformat(),
         "sek_per_kwh": iv["sek_per_kwh"]}
        for iv in bundle["intervals"]
    ]
    return out


def from_json(data):
    data = dict(data)
    data["intervals"] = [
        {"start": datetime.fromisoformat(iv["start"]),
         "end": datetime.fromisoformat(iv["end"]),
         "sek_per_kwh": float(iv["sek_per_kwh"])}
        for iv in data["intervals"]
    ]
    return data


def parse_day(s):
    return date.fromisoformat(s)
