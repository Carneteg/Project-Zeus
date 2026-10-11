"""Kalkylatorn: varje siffra som sajten visar räknas här, av vanlig kod.

Skribenten (AI) får aldrig räkna. Den får färdiga värden via facts.py och
skriver bara ord runt dem.

Metodval som syns på sajten:
- Snittpriser är TIDSVIKTADE: varje intervall väger efter sin längd, så
  att kvartspriser, timpriser och dygn på 23 eller 25 timmar blir rätt.
- Årskostnaden är ELHANDELN: förbrukning × (spotsnitt + påslag) eller
  förbrukning × fast pris, plus månadsavgifter, plus 25 % moms. Nätavgift
  och energiskatt ingår inte; de betalas till nätbolaget och är lika
  oavsett vilket elavtal man väljer.
- Rangordningen bygger bara på årskostnaden. Om ett elbolag ger oss
  provision påverkar det aldrig ordningen.
"""
from datetime import date, timedelta

MOMS = 0.25
CONTRACTS = ("rörligt", "fast")
PROFILES = {
    "lagenhet": {"label": "Lägenhet", "kwh_per_year": 2000},
    "villa": {"label": "Villa utan elvärme", "kwh_per_year": 5000},
    "villa_elvarme": {"label": "Villa med elvärme", "kwh_per_year": 20000},
}
MAX_OFFER_AGE_DAYS = 14


def _seconds(iv):
    return (iv["end"] - iv["start"]).total_seconds()


def weighted_mean(intervals):
    total = sum(_seconds(iv) for iv in intervals)
    if total <= 0:
        raise ValueError("inga intervall att räkna på")
    return sum(iv["sek_per_kwh"] * _seconds(iv) for iv in intervals) / total


def hourly(intervals):
    """Slå ihop till klocktimmar (lokal tid), tidsviktat. Vid omställningen
    till vintertid finns samma klocktimme två gånger; de hålls isär."""
    buckets = {}
    for iv in intervals:
        hour_start = iv["start"].replace(minute=0, second=0, microsecond=0)
        buckets.setdefault(hour_start, []).append(iv)
    return [
        {"start": h, "sek_per_kwh": weighted_mean(ivs)}
        for h, ivs in sorted(buckets.items())
    ]


def day_stats(intervals):
    hours = hourly(intervals)
    cheapest = min(hours, key=lambda h: (h["sek_per_kwh"], h["start"]))
    dearest = max(hours, key=lambda h: (h["sek_per_kwh"], -h["start"].timestamp()))
    return {
        "mean": weighted_mean(intervals),
        "min": min(iv["sek_per_kwh"] for iv in intervals),
        "max": max(iv["sek_per_kwh"] for iv in intervals),
        "cheapest_hour": cheapest["start"],
        "cheapest_hour_price": cheapest["sek_per_kwh"],
        "dearest_hour": dearest["start"],
        "dearest_hour_price": dearest["sek_per_kwh"],
        "intervals": len(intervals),
    }


def period_mean(days):
    """Tidsviktat snitt över flera dygn (lista av intervall-listor)."""
    return weighted_mean([iv for day in days for iv in day])


def change_pct(new, old):
    if old == 0:
        return None
    return (new - old) / abs(old) * 100


# ---------- elavtal ----------

class OfferError(ValueError):
    pass


def validate_offer(offer, today):
    """Kontrollera ett elavtal innan det får jämföras. Returnerar en
    normaliserad kopia med alla belopp exklusive moms."""
    o = dict(offer)
    for key in ("supplier", "contract", "zones", "manadsavgift_kr",
                "moms_inkluderad", "source_url", "checked_at"):
        if key not in o:
            raise OfferError(f"{o.get('supplier', '?')}: saknar {key}")
    if o["contract"] not in CONTRACTS:
        raise OfferError(f"{o['supplier']}: okänd avtalstyp {o['contract']}")
    if not str(o["source_url"]).startswith("https://"):
        raise OfferError(f"{o['supplier']}: källan måste vara en https-länk")
    checked = date.fromisoformat(o["checked_at"])
    if checked > today:
        raise OfferError(f"{o['supplier']}: kontrollerad i framtiden ({checked})")
    if today - checked > timedelta(days=MAX_OFFER_AGE_DAYS):
        raise OfferError(f"{o['supplier']}: priset är äldre än {MAX_OFFER_AGE_DAYS} dagar")
    price_key = "paslag_ore_per_kwh" if o["contract"] == "rörligt" else "fast_pris_ore_per_kwh"
    if price_key not in o:
        raise OfferError(f"{o['supplier']}: {o['contract']} avtal saknar {price_key}")
    for key in (price_key, "manadsavgift_kr"):
        v = o[key]
        if isinstance(v, bool) or not isinstance(v, (int, float)) or v < 0 or v > 1000:
            raise OfferError(f"{o['supplier']}: orimligt värde för {key}: {v}")
    factor = 1 / (1 + MOMS) if o["moms_inkluderad"] else 1.0
    o["price_ore_ex_moms"] = o[price_key] * factor
    o["manadsavgift_ex_moms"] = o["manadsavgift_kr"] * factor
    return o


def load_offers(raw_offers, today):
    """Dela upp i godkända och avvisade (med skäl). Ett avvisat avtal visas
    aldrig; skälet hamnar i rapporten till styrelsen."""
    ok, rejected = [], []
    for raw in raw_offers:
        try:
            ok.append(validate_offer(raw, today))
        except (OfferError, ValueError) as e:
            rejected.append(str(e))
    return ok, rejected


def annual_cost(kwh, spot_mean_sek, offer):
    """Årskostnad för elhandeln i kronor, exkl. och inkl. moms."""
    if offer["contract"] == "rörligt":
        sek_per_kwh = spot_mean_sek + offer["price_ore_ex_moms"] / 100
    else:
        sek_per_kwh = offer["price_ore_ex_moms"] / 100
    ex_moms = kwh * sek_per_kwh + 12 * offer["manadsavgift_ex_moms"]
    return {"ex_moms": ex_moms, "inkl_moms": ex_moms * (1 + MOMS)}


def rank_offers(offers, zone, kwh, spot_mean_sek):
    """Rangordna avtalen i ett elområde efter årskostnad inkl. moms.
    Lika kostnad (på öret) ger delad placering."""
    rows = []
    for o in offers:
        if zone not in o["zones"] and o["zones"] != "alla":
            continue
        cost = annual_cost(kwh, spot_mean_sek, o)
        rows.append({"supplier": o["supplier"], "contract": o["contract"],
                     "source_url": o["source_url"], "checked_at": o["checked_at"],
                     **cost})
    rows.sort(key=lambda r: (round(r["inkl_moms"], 2), r["supplier"], r["contract"]))
    place, prev = 0, None
    for i, r in enumerate(rows, start=1):
        key = round(r["inkl_moms"], 2)
        if key != prev:
            place, prev = i, key
        r["placering"] = place
    return rows
