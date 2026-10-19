"""103: utfall för lärandet och efterkontroll på den verkliga deploymenten.
Utfallen är idempotenta (en omstart räknar inte två gånger), ett blockerat
försök är aldrig ett fel, och en push är inget leveranskvitto förrän den
publicerade adressen visar den nya versionen."""
import io
import json
import sys
import types
import unittest
import urllib.error
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_aterupptagning as ater  # noqa: E402  (stubs, ResumeDB och git-hjälpen)

worker, Res = ater.worker, ater.Res
REPO = Path(__file__).resolve().parents[1]
import efterkontroll  # noqa: E402

TASK = ater.TASK


class _Svar(io.BytesIO):
    def __init__(self, text, status=200):
        super().__init__(text.encode("utf-8"))
        self.status = status

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class Sajt:
    """En attrapp av den publicerade sajten; versionen syns efter n anrop."""
    def __init__(self, efter=1, start="<title>Frisör</title><a href='https://buy.stripe.com/x'>Köp</a>", saknas=404,
                 startstatus=200):
        self.efter, self.start, self.saknas, self.startstatus, self.anrop = efter, start, saknas, startstatus, []

    def __call__(self, req, timeout=None):
        url = req.full_url
        self.anrop.append(url)
        if "/zeus-version.json" in url:
            n = sum(1 for u in self.anrop if "/zeus-version.json" in u)
            text = efterkontroll.versionsinnehall(TASK if n >= self.efter else "gammalt")
            return _Svar(text)
        if "zeus-finns-inte" in url:
            raise urllib.error.HTTPError(url, self.saknas, "x", {}, None) if self.saknas >= 400 else None
        if self.startstatus != 200:
            raise urllib.error.HTTPError(url, self.startstatus, "x", {}, None)
        return _Svar(self.start)


def kor(sajt, **kw):
    klocka = [0.0]

    def sov(s):
        klocka[0] += s
    return efterkontroll.kontrollera("https://frisor.example.se", TASK, fetch=sajt, sov=sov, nu=lambda: klocka[0], **kw)


class Efterkontroll(unittest.TestCase):
    def test_the_new_version_is_awaited_and_then_checked(self):
        res = kor(Sajt(efter=3), kopknapp=True)
        self.assertTrue(res["ok"], res)
        self.assertEqual(res["forsok"], 3)

    def test_an_old_deployment_is_never_a_receipt(self):
        res = kor(Sajt(efter=10_000), vanta_s=60, intervall_s=10)
        self.assertFalse(res["ok"])
        self.assertIn("den nya versionen syntes inte inom 60 s", res["fel"][0])

    def test_a_broken_live_site_fails(self):
        self.assertIn("startsidan svarade 500", kor(Sajt(startstatus=500))["fel"])
        self.assertIn("köpknappen till Stripe finns inte på den publicerade startsidan",
                      kor(Sajt(start="<title>X</title>"), kopknapp=True)["fel"])
        self.assertIn("startsidan saknar titel", kor(Sajt(start="<p>tom</p>"))["fel"])

    def test_nothing_is_bought_or_submitted(self):
        sajt = Sajt()
        kor(sajt, kopknapp=True)
        self.assertFalse(any("stripe.com" in u for u in sajt.anrop))
        self.assertTrue(all(u.startswith("https://frisor.example.se/") for u in sajt.anrop))

    def test_without_an_https_address_nothing_is_fetched(self):
        sajt = Sajt()
        self.assertFalse(efterkontroll.kontrollera("http://frisor.example.se", TASK, fetch=sajt)["ok"])
        self.assertEqual(sajt.anrop, [])


class Kategorier(unittest.TestCase):
    def test_a_block_is_never_a_failure_to_learn_around(self):
        self.assertEqual(worker.utfall_for_fel("växeln HTTP 402 budget_sparr: budget_spärr: slut"), ("blockerad", "budget"))
        self.assertEqual(worker.utfall_for_fel("steget agent återupptas inte: zeus_spärr: nödstoppet är på"), ("avbruten", "avbrott"))
        self.assertEqual(worker.utfall_for_fel("zeus_spärr: projektet är inte aktivt eller saknar mandat"), ("blockerad", "mandat"))
        self.assertEqual(worker.utfall_for_fel("Godkännandet kunde inte begäras; uppdraget stoppas: x"), ("blockerad", "godkannande"))
        self.assertEqual(worker.utfall_for_fel("växeln HTTP 409 ingen_modell: ingen"), ("misslyckad", "modell"))
        self.assertEqual(worker.utfall_for_fel("något annat"), ("misslyckad", "annat"))

    def test_the_cause_is_masked_before_it_leaves_the_worker(self):
        db = UtfallDB()
        worker.registrera_utfall(db, TASK, "uppdrag", "misslyckad", "annat", "fel med sk-ant-api03-SYNTETISKT0123456789abcdef")
        self.assertNotIn("SYNTETISKT", json.dumps(db.utfall))


class UtfallDB(ater.ResumeDB):
    def __init__(self):
        super().__init__()
        self.utfall = {}

    def rpc(self, name, args):
        if name == "zeus_utfall_registrera":
            self.calls.append(name)
            ny = args["p_nyckel"] not in self.utfall
            self.utfall.setdefault(args["p_nyckel"], args)
            return types.SimpleNamespace(execute=lambda: Res({"ny": ny}))
        return super().rpc(name, args)


class ProjektetGenomOmstart(ater.Projekt):
    def setUp(self):
        super().setUp()
        self.db = UtfallDB.__new__(UtfallDB)
        UtfallDB.__init__(self.db)
        self.db.rows["agent_workers"] = [{"id": "w1", "enabled": True}]
        self.db.rows["agent_tasks"] = [{"id": TASK, "status": "claimed", "claimed_by": "w1"}]
        self.db.rows["board_projects"] = [{"id": "p1", "slug": "frisor", "status": "aktiv"}]

    def test_outcomes_are_counted_once_and_the_live_site_is_checked_once(self):
        self.db.krasch_vid.add("zeus_projekt_kvitto")
        self.kor(self.task, krasch="zeus_projekt_kvitto")
        self.omstart()
        row = self.kor(self.task)
        self.assertEqual(row["status"], "completed", row.get("error"))
        self.assertEqual(len(self.efterkontroller), 1)
        self.assertIn("verifierad leverans", row["result"])
        steg = sorted(a["p_steg"] for a in self.db.utfall.values())
        self.assertEqual(steg, ["efterkontroll", "publicering", "uppdrag"])
        self.assertTrue(all(a["p_utfall"] == "lyckad" for a in self.db.utfall.values()))
        self.assertEqual(json.loads(ater.git(self.origin, "show", "main:frisor/zeus-version.json"))["uppdrag"], TASK)


# Föräldrarnas tester körs redan i test_aterupptagning; här bara de nya.
for namn in [n for n in dir(ater.Projekt) if n.startswith("test_")]:
    setattr(ProjektetGenomOmstart, namn, None)


class ByggetsUtfall(ater.Bygge):
    def setUp(self):
        super().setUp()
        db = UtfallDB()
        db.rows = self.db.rows
        self.db = db

    def test_a_delivered_build_has_one_test_and_one_delivery_outcome(self):
        self.db.krasch_vid.add("zeus_leverans_kvittera")
        self.kor(self.task, krasch="zeus_leverans_kvittera")
        self.omstart()
        self.kor(self.task)
        steg = sorted((a["p_steg"], a["p_utfall"]) for a in self.db.utfall.values())
        self.assertEqual(steg, [("leverans", "lyckad"), ("tester", "lyckad"), ("uppdrag", "lyckad")])

    def test_an_emergency_stop_is_recorded_as_aborted_not_failed(self):
        self.db.nodstopp = True
        self.kor(self.task)
        (a,) = [a for a in self.db.utfall.values() if a["p_steg"] == "uppdrag"]
        self.assertEqual((a["p_utfall"], a["p_kategori"]), ("avbruten", "avbrott"))


for namn in [n for n in dir(ater.Bygge) if n.startswith("test_")]:
    setattr(ByggetsUtfall, namn, None)


if __name__ == "__main__":
    unittest.main()
