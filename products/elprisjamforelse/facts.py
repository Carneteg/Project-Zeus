"""facts.json: den enda platsen där sajtens siffror finns.

Skribenten får nycklarna, aldrig talen. Varje fakta-post bär sitt värde,
den färdiga visningstexten, enhet, källa, datum och metod. Granskaren i
steg 3 jämför varje siffra på en färdig sida mot "display" här.
"""
from datetime import date

import calc

SPOT_SOURCE = "Elpriset just nu (elprisetjustnu.se), spotpris exkl. moms"
SPOT_METHOD = "tidsviktat snitt av kvarts-/timpriser"


def ore(sek_per_kwh):
    return f"{sek_per_kwh * 100:.1f}".replace(".", ",").replace("-", "−") + " öre/kWh"


def kr(amount):
    return f"{round(amount):,}".replace(",", " ").replace("-", "−") + " kr"


def pct(value):
    if value is None:
        return "–"
    sign = "+" if value > 0 else ("−" if value < 0 else "±")
    return f"{sign}{abs(value):.0f} %"


WEEKDAYS = ("måndag", "tisdag", "onsdag", "torsdag", "fredag", "lördag", "söndag")
MONTHS = ("januari", "februari", "mars", "april", "maj", "juni", "juli",
          "augusti", "september", "oktober", "november", "december")
# Under denna skillnad (procent) kallas två snitt "ungefär lika".
SAME_THRESHOLD_PCT = 3.0


def date_text(iso):
    d = date.fromisoformat(iso)
    return f"{WEEKDAYS[d.weekday()]} {d.day} {MONTHS[d.month - 1]} {d.year}"


def period_text(first, last):
    a, b = date.fromisoformat(first), date.fromisoformat(last)
    if a == b:
        return f"{b.day} {MONTHS[b.month - 1]} {b.year}"
    left = f"{a.day} {MONTHS[a.month - 1]}" + ("" if a.year == b.year else f" {a.year}")
    return f"{left}–{b.day} {MONTHS[b.month - 1]} {b.year}"


def direction(change):
    """Ord, inte tal, så att skribenten kan beskriva riktningen utan att räkna."""
    if change is None or abs(change) < SAME_THRESHOLD_PCT:
        return "ungefär lika"
    return "högre" if change > 0 else "lägre"


def hour_span(dt):
    return f"kl. {dt.hour:02d}–{(dt.hour + 1) % 24:02d}"


class Facts:
    def __init__(self, generated_at):
        self.generated_at = generated_at
        self.items = {}

    def add(self, key, value, display, unit, source, as_of, method=None):
        if key in self.items:
            raise KeyError(f"fakta-nyckeln {key} finns redan")
        self.items[key] = {"value": value, "display": display, "unit": unit,
                           "source": source, "as_of": as_of, "method": method}

    def to_json(self):
        return {"generated_at": self.generated_at, "facts": self.items}


def add_day(facts, zone, role, bundle):
    s = calc.day_stats(bundle["intervals"])
    p = f"spot.{zone}.{role}"
    d = bundle["date"]
    src = f"{SPOT_SOURCE} ({bundle['source_url']})"
    facts.add(f"{p}.datum", d, d, "datum", src, d)
    facts.add(f"{p}.datum_text", date_text(d), date_text(d), "datum", src, d)
    facts.add(f"{p}.snitt", s["mean"], ore(s["mean"]), "öre/kWh", src, d, SPOT_METHOD)
    facts.add(f"{p}.lagst", s["min"], ore(s["min"]), "öre/kWh", src, d, "lägsta kvarts-/timpris")
    facts.add(f"{p}.hogst", s["max"], ore(s["max"]), "öre/kWh", src, d, "högsta kvarts-/timpris")
    facts.add(f"{p}.billigaste_timme", s["cheapest_hour"].isoformat(),
              hour_span(s["cheapest_hour"]), "klocktimme", src, d, "lägsta timsnitt")
    facts.add(f"{p}.billigaste_timme_pris", s["cheapest_hour_price"],
              ore(s["cheapest_hour_price"]), "öre/kWh", src, d, "timsnitt, tidsviktat")
    facts.add(f"{p}.dyraste_timme", s["dearest_hour"].isoformat(),
              hour_span(s["dearest_hour"]), "klocktimme", src, d, "högsta timsnitt")
    facts.add(f"{p}.dyraste_timme_pris", s["dearest_hour_price"],
              ore(s["dearest_hour_price"]), "öre/kWh", src, d, "timsnitt, tidsviktat")
    for i, h in enumerate(calc.hourly(bundle["intervals"])):
        facts.add(f"{p}.timme.{i:02d}.tid", h["start"].isoformat(), hour_span(h["start"]),
                  "klocktimme", src, d)
        facts.add(f"{p}.timme.{i:02d}.pris", h["sek_per_kwh"], ore(h["sek_per_kwh"]),
                  "öre/kWh", src, d, "timsnitt, tidsviktat")
    return s


def build(generated_at, zones, offers, offer_rejections):
    """zones: {"SE3": {"idag": bundle, "imorgon": bundle|None,
                       "historik": [bundle, ...]}}"""
    facts = Facts(generated_at)
    for zone, z in sorted(zones.items()):
        today = add_day(facts, zone, "idag", z["idag"])
        if z.get("imorgon"):
            tomorrow = add_day(facts, zone, "imorgon", z["imorgon"])
            ch = calc.change_pct(tomorrow["mean"], today["mean"])
            facts.add(f"spot.{zone}.imorgon_mot_idag", ch, pct(ch), "procent",
                      SPOT_SOURCE, z["imorgon"]["date"], "skillnad mellan dygnssnitten")
            facts.add(f"spot.{zone}.imorgon_mot_idag.riktning", direction(ch), direction(ch),
                      "ord", SPOT_SOURCE, z["imorgon"]["date"],
                      f"högre/lägre vid minst {SAME_THRESHOLD_PCT:g} % skillnad")
        hist = z["historik"]
        first, last = hist[0]["date"], hist[-1]["date"]
        mean30 = calc.period_mean([b["intervals"] for b in hist])
        span = f"{first}–{last}"
        facts.add(f"spot.{zone}.snitt_{len(hist)}d", mean30, ore(mean30), "öre/kWh",
                  SPOT_SOURCE, span, SPOT_METHOD + f", {len(hist)} dygn")
        ch = calc.change_pct(today["mean"], mean30)
        facts.add(f"spot.{zone}.idag_mot_{len(hist)}d", ch, pct(ch), "procent",
                  SPOT_SOURCE, span, "dagens snitt mot periodens snitt")
        facts.add(f"spot.{zone}.idag_mot_{len(hist)}d.riktning", direction(ch), direction(ch),
                  "ord", SPOT_SOURCE, span,
                  f"högre/lägre vid minst {SAME_THRESHOLD_PCT:g} % skillnad")
        facts.add(f"spot.{zone}.historik_dygn", len(hist), str(len(hist)), "dygn",
                  SPOT_SOURCE, span, "antal dygn i perioden")
        facts.add(f"spot.{zone}.historik_period", span, period_text(first, last), "period",
                  SPOT_SOURCE, span)

        for pkey, profile in calc.PROFILES.items():
            rows = calc.rank_offers(offers, zone, profile["kwh_per_year"], mean30)
            base = f"avtal.{zone}.{pkey}"
            facts.add(f"{base}.antal", len(rows), str(len(rows)), "st",
                      "elbolagens egna prissidor", span, "avtal som klarat kontrollen")
            for r in rows:
                k = f"{base}.{r['placering']}.{_slug(r['supplier'])}.{_slug(r['contract'])}"
                src = f"{r['supplier']} ({r['source_url']}), kontrollerat {r['checked_at']}"
                method = (f"{profile['kwh_per_year']} kWh/år, spotsnitt {span}, "
                          "inkl. moms, exkl. nätavgift och energiskatt")
                facts.add(f"{k}.elbolag", r["supplier"], r["supplier"], "namn", src, r["checked_at"])
                facts.add(f"{k}.arskostnad", r["inkl_moms"], kr(r["inkl_moms"]), "kr/år",
                          src, r["checked_at"], method)
    out = facts.to_json()
    out["avvisade_avtal"] = offer_rejections
    return out


def _slug(s):
    table = str.maketrans("åäöÅÄÖé", "aaoAAOe")
    s = s.translate(table).lower()
    return "".join(c if c.isalnum() else "_" for c in s).strip("_")
