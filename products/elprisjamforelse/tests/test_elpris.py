"""Steg 2-tester: datahämtare, kalkylator och facts.json.

Testdatan i fixtures/ är riktiga svar från Elpriset just nu:
  2026-10-11 SE1/SE3  96 kvartspriser (vanligt dygn)
  2025-10-26 SE4     100 kvartspriser (vintertid, 25 timmar)
  2025-03-30 SE3      23 timpriser    (sommartid, 23 timmar)
Förväntade värden räknas här med enkel aritmetik, inte med koden som testas.
"""
import io
import json
import sys
import tempfile
import unittest
import urllib.error
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))

import calc   # noqa: E402
import facts  # noqa: E402
import run    # noqa: E402
import spot   # noqa: E402

FIX = HERE / "fixtures"


def raw(name):
    return json.loads((FIX / f"{name}.json").read_text(encoding="utf-8"))


def parsed(name):
    d, zone = name.rsplit("_", 1)
    return spot.parse(raw(name), date.fromisoformat(d), zone)


class Datahamtaren(unittest.TestCase):
    def test_real_days_parse_including_dst(self):
        for name, n, hours in (("2026-10-11_SE3", 96, 24), ("2025-10-26_SE4", 100, 25),
                               ("2025-03-30_SE3", 23, 23)):
            ivs = parsed(name)
            self.assertEqual(len(ivs), n, name)
            span = (ivs[-1]["end"] - ivs[0]["start"]).total_seconds() / 3600
            self.assertEqual(span, hours, name)

    def test_gap_in_series_is_refused(self):
        r = raw("2026-10-11_SE3")
        del r[10]
        with self.assertRaisesRegex(spot.DataError, "hål"):
            spot.parse(r, date(2026, 10, 11), "SE3")

    def test_source_dst_end_offset_bug_is_handled(self):
        r = raw("2025-10-26_SE4")
        self.assertEqual(r[11]["time_end"], "2025-10-26T03:00:00+01:00")  # källans fel
        ivs = spot.parse(r, date(2025, 10, 26), "SE4")
        self.assertEqual(ivs[11]["end"], ivs[12]["start"])
        self.assertEqual((ivs[11]["end"] - ivs[11]["start"]).total_seconds(), 900)

    def test_absurd_price_is_refused(self):
        r = raw("2026-10-11_SE3")
        r[5]["SEK_per_kWh"] = 250.0
        with self.assertRaisesRegex(spot.DataError, "orimligt"):
            spot.parse(r, date(2026, 10, 11), "SE3")

    def test_negative_price_is_allowed(self):
        r = raw("2026-10-11_SE3")
        r[5]["SEK_per_kWh"] = -0.12
        self.assertEqual(spot.parse(r, date(2026, 10, 11), "SE3")[5]["sek_per_kwh"], -0.12)

    def test_wrong_day_and_bad_shapes_are_refused(self):
        with self.assertRaisesRegex(spot.DataError, "börjar"):
            spot.parse(raw("2026-10-11_SE3"), date(2026, 10, 12), "SE3")
        for bad in ([], {}, [{"SEK_per_kWh": True, "time_start": "2026-10-11T00:00:00+02:00",
                               "time_end": "2026-10-11T00:15:00+02:00"}],
                    [{"SEK_per_kWh": 1, "time_start": "2026-10-11T00:00:00",
                      "time_end": "2026-10-11T00:15:00"}]):
            with self.assertRaises(spot.DataError):
                spot.parse(bad, date(2026, 10, 11), "SE3")

    def test_half_day_is_refused(self):
        with self.assertRaisesRegex(spot.DataError, "dygn"):
            spot.parse(raw("2026-10-11_SE3")[:48], date(2026, 10, 11), "SE3")

    def test_fetch_maps_404_to_not_published_and_garbage_to_data_error(self):
        def not_found(url, timeout):
            raise urllib.error.HTTPError(url, 404, "nf", {}, None)
        with self.assertRaises(spot.NotPublished):
            spot.fetch(date(2026, 10, 12), "SE3", opener=not_found)

        class Resp(io.BytesIO):
            def __enter__(self): return self
            def __exit__(self, *a): return False
        with self.assertRaises(spot.DataError):
            spot.fetch(date(2026, 10, 11), "SE3", opener=lambda u, timeout: Resp(b"<html>"))
        ok = spot.fetch(date(2026, 10, 11), "SE3", opener=lambda u, timeout: Resp(
            json.dumps(raw("2026-10-11_SE3")).encode()))
        self.assertEqual(ok["source_url"], spot.url_for(date(2026, 10, 11), "SE3"))
        self.assertEqual(len(ok["intervals"]), 96)


class Kalkylatorn(unittest.TestCase):
    def test_uniform_day_mean_is_plain_mean(self):
        for name in ("2026-10-11_SE3", "2025-10-26_SE4", "2025-03-30_SE3"):
            prices = [r["SEK_per_kWh"] for r in raw(name)]
            self.assertAlmostEqual(calc.weighted_mean(parsed(name)),
                                   sum(prices) / len(prices), places=12)

    def test_mixed_resolution_is_time_weighted(self):
        t0 = datetime(2026, 1, 1, tzinfo=timezone(timedelta(hours=1)))
        ivs = [{"start": t0, "end": t0 + timedelta(hours=1), "sek_per_kwh": 1.0}]
        for q in range(4):
            s = t0 + timedelta(hours=1, minutes=15 * q)
            ivs.append({"start": s, "end": s + timedelta(minutes=15), "sek_per_kwh": 2.0})
        self.assertAlmostEqual(calc.weighted_mean(ivs), 1.5)   # plain mean would say 1.8

    def test_dst_end_keeps_the_repeated_hour_apart(self):
        self.assertEqual(len(calc.hourly(parsed("2025-10-26_SE4"))), 25)
        self.assertEqual(len(calc.hourly(parsed("2025-03-30_SE3"))), 23)

    def test_cheapest_and_dearest_hour_match_hand_count(self):
        r = raw("2026-10-11_SE3")
        hours = [sum(x["SEK_per_kWh"] for x in r[i:i + 4]) / 4 for i in range(0, 96, 4)]
        s = calc.day_stats(parsed("2026-10-11_SE3"))
        self.assertEqual(s["cheapest_hour"].hour, hours.index(min(hours)))
        self.assertEqual(s["dearest_hour"].hour, hours.index(max(hours)))
        self.assertAlmostEqual(s["cheapest_hour_price"], min(hours), places=12)
        self.assertEqual(s["min"], min(x["SEK_per_kWh"] for x in r))
        self.assertEqual(s["max"], max(x["SEK_per_kWh"] for x in r))

    def test_change_pct(self):
        self.assertAlmostEqual(calc.change_pct(1.2, 1.0), 20.0)
        self.assertAlmostEqual(calc.change_pct(-0.5, -1.0), 50.0)
        self.assertIsNone(calc.change_pct(1.0, 0))


TODAY = date(2026, 10, 11)


def offer(**kw):
    base = {"supplier": "Alfa El", "contract": "rörligt", "zones": ["SE3"],
            "paslag_ore_per_kwh": 5.0, "manadsavgift_kr": 40.0, "moms_inkluderad": False,
            "source_url": "https://example.se/priser", "checked_at": "2026-10-10",
            "affiliate": False}
    base.update(kw)
    return base


class Elavtal(unittest.TestCase):
    def test_annual_cost_by_hand(self):
        o = calc.validate_offer(offer(), TODAY)
        c = calc.annual_cost(5000, 0.80, o)
        self.assertAlmostEqual(c["ex_moms"], 5000 * 0.85 + 12 * 40)   # 4730
        self.assertAlmostEqual(c["inkl_moms"], 4730 * 1.25)            # 5912,50

    def test_fixed_price_ignores_spot(self):
        o = calc.validate_offer(offer(contract="fast", fast_pris_ore_per_kwh=90.0), TODAY)
        self.assertEqual(calc.annual_cost(2000, 0.10, o), calc.annual_cost(2000, 3.00, o))

    def test_prices_with_moms_are_normalised(self):
        o = calc.validate_offer(offer(paslag_ore_per_kwh=6.25, manadsavgift_kr=50.0,
                                      moms_inkluderad=True), TODAY)
        self.assertAlmostEqual(o["price_ore_ex_moms"], 5.0)
        self.assertAlmostEqual(o["manadsavgift_ex_moms"], 40.0)

    def test_untrustworthy_offers_are_rejected_with_a_reason(self):
        bad = [offer(checked_at="2026-09-01"), offer(checked_at="2026-10-12"),
               offer(source_url="http://example.se"), offer(contract="timpris"),
               offer(paslag_ore_per_kwh=-1), {"supplier": "Halv"},
               offer(contract="fast")]
        ok, rejected = calc.load_offers(bad + [offer()], TODAY)
        self.assertEqual(len(ok), 1)
        self.assertEqual(len(rejected), len(bad))
        self.assertTrue(any("äldre än 14" in r for r in rejected))

    def test_ranking_is_by_cost_only_and_ties_share_a_place(self):
        raw_offers = [offer(supplier="Dyr", paslag_ore_per_kwh=9.0, affiliate=True),
                      offer(supplier="Billig", paslag_ore_per_kwh=1.0),
                      offer(supplier="Billig 2", paslag_ore_per_kwh=1.0),
                      offer(supplier="Fel område", zones=["SE1"], paslag_ore_per_kwh=0.0)]
        ok, _ = calc.load_offers(raw_offers, TODAY)
        rows = calc.rank_offers(ok, "SE3", 5000, 0.8)
        self.assertEqual([r["supplier"] for r in rows], ["Billig", "Billig 2", "Dyr"])
        self.assertEqual([r["placering"] for r in rows], [1, 1, 3])
        flipped = [dict(o, affiliate=not o.get("affiliate")) for o in ok]
        self.assertEqual([r["supplier"] for r in calc.rank_offers(flipped, "SE3", 5000, 0.8)],
                         ["Billig", "Billig 2", "Dyr"])


class FactsJson(unittest.TestCase):
    def run_cli(self, *args):
        tmp = Path(tempfile.mkdtemp()) / "facts.json"
        code = run.main(["--fixtures", str(FIX), "--out", str(tmp), *args])
        return code, tmp

    def test_end_to_end_on_real_days(self):
        code, out = self.run_cli("--zones", "SE1,SE3", "--date", "2026-10-11", "--days", "0")
        self.assertEqual(code, 0)
        data = json.loads(out.read_text(encoding="utf-8"))
        f = data["facts"]
        prices = [r["SEK_per_kWh"] for r in raw("2026-10-11_SE3")]
        mean = sum(prices) / len(prices)
        self.assertAlmostEqual(f["spot.SE3.idag.snitt"]["value"], mean, places=12)
        self.assertEqual(f["spot.SE3.idag.snitt"]["display"],
                         f"{mean * 100:.1f}".replace(".", ",") + " öre/kWh")
        self.assertIn("elprisetjustnu.se", f["spot.SE3.idag.snitt"]["source"])
        self.assertNotIn("spot.SE3.imorgon.snitt", f)   # i morgon finns inte i testdatan
        for key, item in f.items():
            self.assertTrue(item["source"] and item["as_of"] and isinstance(item["display"], str), key)
        self.assertEqual(f["avtal.SE3.villa.antal"]["value"], 0)  # inga avtal förrän de är kontrollerade

    def test_missing_day_stops_without_touching_old_facts(self):
        code, out = self.run_cli("--zones", "SE3", "--date", "2026-10-11", "--days", "0")
        before = out.read_text(encoding="utf-8")
        code2 = run.main(["--fixtures", str(FIX), "--out", str(out), "--zones", "SE3",
                          "--date", "2026-10-11", "--days", "3"])
        self.assertEqual(code2, 2)
        self.assertEqual(out.read_text(encoding="utf-8"), before)

    def test_display_formats(self):
        self.assertEqual(facts.ore(0.4567), "45,7 öre/kWh")
        self.assertEqual(facts.ore(-0.012), "−1,2 öre/kWh")
        self.assertEqual(facts.kr(12345.6), "12 346 kr")
        self.assertEqual(facts.pct(12.4), "+12 %")
        self.assertEqual(facts.pct(-3.6), "−4 %")
        self.assertEqual(facts.hour_span(datetime(2026, 1, 1, 23)), "kl. 23–00")


if __name__ == "__main__":
    unittest.main()
