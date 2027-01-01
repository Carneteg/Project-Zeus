"""L1.0, GitHub-fixturer utan nät och adresskanning av all ny kod och data i leveransen."""
import datetime as dt
from pathlib import Path
import re
import unittest
from unittest.mock import patch

from scripts import inget_fastnar as v

ROOT = Path(__file__).resolve().parents[1]
SHA = "a" * 40


class Vakt(unittest.TestCase):
    def test_adresser(self):
        pattern = re.compile(rb"[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}")
        self.assertTrue(pattern.search(b"prov" + bytes([64]) + b"example.invalid"))
        files = [p for d in ("supabase", "tests", "docs/zeus", "scripts", ".github/workflows")
                 for p in (ROOT / d).rglob("*") if p.is_file() and p.suffix != ".pyc" and
                 ("inget_fastnar" in p.name or "inget-fastnar" in p.name or "agarlarm" in p.parts
                  or p.name.startswith("476"))]
        self.assertGreaterEqual(len(files), 11)
        for p in files:
            self.assertIsNone(pattern.search(p.read_bytes()), str(p))

    @patch.object(v, "rpc")
    @patch.object(v, "pages", return_value=[])
    def test_pr(self, pages, rpc):
        now = dt.datetime(2026, 12, 17, tzinfo=dt.timezone.utc)
        pr = dict(number=17, head=dict(repo=dict(full_name=v.REPO), ref="codex/prov", sha=SHA),
                  updated_at="2026-12-16T00:00:00Z")
        v.observe(pr, now - dt.timedelta(seconds=1))
        rpc.assert_not_called()
        v.observe(pr, now)
        self.assertEqual(rpc.call_args.kwargs["p_pr"], 17)
        self.assertEqual(rpc.call_args.kwargs["p_roll"], "codex")
        rpc.reset_mock()
        pr["updated_at"] = "2026-12-17T00:00:00Z"
        v.observe(pr, now, dict(id="ref", tid="2026-12-16T00:00:00Z"))
        rpc.assert_called_once_with("avsluta", p_id="ref", p_bevis="sha:" + SHA)
        pr["head"]["repo"] = {}
        v.observe(pr, now)
        rpc.assert_called_once()

    @patch.object(v, "pages")
    def test_bara_etikett(self, pages):
        job = dict(conclusion="failure", name=v.DB, id=1, app=dict(slug="github-actions"))
        error = dict(annotation_level="failure", title="Databaskedjan väntar på klar-for-merge",
                     message="Ändringen kräver databaskedjan")
        for jobs, statuses, errors, expected in [
            ([job], [], [error, dict(error, message="Process completed with exit code 1.")], True),
            ([job], [], [error], True), ([job, job], [], [], False),
            ([job], [dict(context="bygg", state="error")], [], False),
            ([job], [], [error, error], False), ([job], [], [dict(error, title="SQL")], False)]:
            pages.side_effect = [jobs, statuses, errors]
            self.assertEqual(v.etikett(SHA), expected)

    @patch.object(v, "rpc")
    @patch.object(v, "pages")
    def test_drift_och_varv(self, pages, rpc):
        row = dict(body="Granskningsrunda 3/3\nGODKÄNN " + SHA, author_association="OWNER")
        pages.side_effect = [[row], [], [dict(filename=v.DRIFT)]]
        pr = dict(number=21, head=dict(repo=dict(full_name=v.REPO), ref="om/prov", sha=SHA),
                  updated_at="2026-12-16T00:00:00Z")
        now = dt.datetime(2026, 12, 16, tzinfo=dt.timezone.utc)
        v.observe(pr, now)
        self.assertIn("DRIFT_JA", rpc.call_args.kwargs["p_steg"])
        pages.side_effect = [[dict(row, body="Granskningsrunda 3/3\nÅTGÄRDA " + SHA)], []]
        v.observe(pr, now)
        self.assertEqual(rpc.call_args.kwargs["p_varv"], 4)

    @patch.object(v, "rpc")
    @patch.object(v, "pages")
    def test_ny_head_efter_godkannande_ar_ingen_agarfraga(self, pages, rpc):
        gammal = "b" * 40
        pr = dict(number=22, head=dict(repo=dict(full_name=v.REPO), ref="claude/prov", sha=SHA),
                  updated_at="2026-12-16T00:00:00Z")
        now = dt.datetime(2026, 12, 16, tzinfo=dt.timezone.utc)

        def rad(body):
            return dict(body=body, author_association="OWNER")

        ja = rad("Granskningsrunda 3/3\n\nGODKÄNN på `" + gammal + "`, runda 1 var UNDERKÄNN")
        tva = rad("Granskningsrunda 2/3\n\nGODKÄNN på " + gammal)
        for rader, fraga in [([ja], False),
                             ([ja, rad("ÅTGÄRDA på " + SHA)], True),
                             ([ja, rad("UNDERKÄNN på " + SHA)], True),
                             ([rad("GODKÄNN på " + gammal), rad("Granskningsrunda 3/3 UNDERKÄNN")], True),
                             ([rad("Granskningsrunda 3/3")], True),
                             ([tva, rad("Granskningsrunda 3/3\n\n@Carneteg Beslut behövs")], True),
                             ([tva, rad("Granskningsrunda 3/3\n\nTvå blockerande fynd (P1)")], True),
                             ([tva, rad("Granskningsrunda 3/3\n\nGODKÄNN EFTER RÄTTNING på " + gammal)], True),
                             # Utlåtandet på rubrikraden, som i #1787 och #1826.
                             ([rad("Granskningsrunda 3/3, fristående: GODKÄNN `" + gammal + "`")], False),
                             ([rad("Granskningsrunda 3/3, fristående: GODKÄNN EFTER RÄTTNING " + gammal)], True),
                             ([rad("Granskningsrunda 3/3, fristående: UNDERKÄNN, inte GODKÄNN " + gammal)], True),
                             # Former ur verkliga kommentarer.
                             ([rad("## Granskningsrunda 3/3: GODKÄNN\n\n" + gammal)], False),
                             ([rad("Granskningsrunda 3/3 · GODKÄNN\n\n" + gammal)], False),
                             ([rad("**Granskningsrunda 3/3:** GODKÄNN " + gammal)], False),
                             ([rad("Granskningsrunda 3/3: **GODKÄNN** `" + gammal + "`")], False),
                             ([rad("Granskningsrunda 3/3: `GODKÄNN " + gammal + "`")], False),
                             ([rad("Granskningsrunda 3/3. GODKÄNN på " + gammal)], False),
                             ([rad("Granskningsrunda 3/3, fristående (OpenAI) GODKÄNN på " + gammal)], False),
                             ([rad("Granskningsrunda 3/3: GODKÄNN saknas")], True),
                             ([rad("Granskningsrunda 3/3: ÄNDRA på " + gammal + " (ett fel). GODKÄNN först efter rättning")], True),
                             ([rad("Granskningsrunda 3/3: GODKÄNN krävs på ny head")], True),
                             ([rad("Granskningsrunda 3/3\n\nGODKÄNN, GODKÄNN EFTER RÄTTNING eller UNDERKÄNN")], True),
                             ([rad("Granskningsrunda 3/3 · GODKÄNN EFTER RÄTTNING")], True),
                             ([rad("Granskningsrunda 3/3: GODKÄNN  EFTER RÄTTNING")], True),
                             ([rad("## Granskningsrunda 3/3: UNDERKÄNN")], True),
                             ([rad("Granskningsrunda 3/3, mall: GODKÄNN, GODKÄNN EFTER RÄTTNING eller UNDERKÄNN")], True),
                             ([rad("Granskningsrunda 3/3: UNDERKÄNN, krav för nästa runda: GODKÄNN")], True),
                             # Ett senare nej på samma head tar tillbaka ett ja.
                             ([rad("Granskningsrunda 2/3\n\nGODKÄNN " + SHA), rad("Granskningsrunda 3/3\n\nUNDERKÄNN " + SHA)], True),
                             ([ja, rad("@Carneteg Beslut behövs")], True),
                             ([rad("Granskningsrunda 3/3"), dict(tva, state="DISMISSED")], True),
                             ([tva, rad("Granskningsrunda 3/3\n\nGODKÄNN på " + gammal), rad("Till Codex: klart")], False),
                             ([dict(ja, author_association="NONE"), rad("Granskningsrunda 3/3")], True)]:
            rpc.reset_mock()
            # kommentarer, granskningar och, när ägaren inte frågas, etikettens kontroller
            pages.side_effect = [rader, []] + ([] if fraga else [[]])
            v.observe(pr, now)
            if fraga:
                self.assertEqual(rpc.call_args.kwargs["p_varv"], 4, rader)
            else:
                rpc.assert_not_called()

    @patch.object(v, "rpc")
    @patch.object(v, "etikett", return_value=True)
    @patch.object(v, "granskning", return_value=(0, False, False))
    def test_utkast_och_etikett(self, granskning, etikett, rpc):
        start = dt.datetime(2026, 12, 16, tzinfo=dt.timezone.utc)
        pr = dict(number=23, head=dict(repo=dict(full_name=v.REPO), ref="codex/prov", sha=SHA),
                  updated_at=start.isoformat(), draft=True)
        tidigare = dict(id="ref", tid=start.isoformat())
        v.observe(pr, start + dt.timedelta(hours=24, seconds=-1), tidigare)
        rpc.assert_not_called()
        etikett.assert_not_called()

        v.observe(pr, start + dt.timedelta(hours=24), tidigare)
        rpc.assert_called_once()
        self.assertEqual(rpc.call_args.kwargs["p_steg"], "Följ upp PR utan rörelse")
        etikett.assert_not_called()

        rpc.reset_mock()
        v.observe(dict(pr, draft=False), start)
        etikett.assert_called_once_with(SHA)
        rpc.assert_called_once()
        self.assertEqual(rpc.call_args.kwargs["p_steg"], "OM kontrollerar etikettgrinden")

    @patch.object(v, "rpc")
    @patch.object(v, "pages", return_value=[dict(filename=v.DRIFT)])
    @patch.object(v, "granskning")
    def test_utkast_behaller_drift_och_agarfraga(self, granskning, pages, rpc):
        now = dt.datetime(2026, 12, 16, tzinfo=dt.timezone.utc)
        pr = dict(number=24, head=dict(repo=dict(full_name=v.REPO), ref="codex/prov", sha=SHA),
                  updated_at=now.isoformat(), draft=True)
        granskning.return_value = (1, True, True)
        v.observe(pr, now)
        self.assertIn("DRIFT_JA", rpc.call_args.kwargs["p_steg"])
        rpc.reset_mock()
        granskning.return_value = (3, False, False)
        v.observe(pr, now)
        self.assertEqual(rpc.call_args.kwargs["p_steg"], "Beslut behövs efter tre granskningsrundor")
