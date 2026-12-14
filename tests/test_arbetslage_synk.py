"""Arbetsläget (147): synkskriptets bild av PR:er och steg. Inget nätverk."""
import datetime as dt
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import arbetslage_synk as s  # noqa: E402

NU = dt.datetime(2026, 10, 22, 10, 0, tzinfo=dt.timezone.utc)
SHA = "a" * 40


def pr(nr, **kw):
    base = {"number": nr, "title": f"PR {nr}", "state": "open", "draft": True, "merged_at": None,
            "html_url": f"https://github.com/Carneteg/Project-Zeus/pull/{nr}", "head": {"sha": SHA, "ref": "claude/x"},
            "updated_at": "2026-10-22T09:00:00Z", "body": ""}
    base.update(kw)
    return base


BLOCK = """Beskrivning.

<!-- zeus-läge
läge: väntar
ansvarig: Tobias
väntar på: Merge (Tobias)
nästa: Driftsätt workern före 146
område: C1 3A agent
-->
"""



# Granskningen av 3190cab8 (A1b): obligatoriska kontroller räknas bara från Kontrakt (GitHub Actions, rätt check suite).
BUNDEN = {"app": {"id": 15368}, "check_suite": {"id": 1}}
KONTRAKT_RUN = {"check_suite_id": 1, "path": ".github/workflows/kontrakt.yml"}

class Block(unittest.TestCase):
    def test_the_hidden_block_gives_the_fields(self):
        self.assertEqual(s.lasa_block(BLOCK), {"lage": "vantar", "ansvarig": "tobias", "vantar_pa": "Merge (Tobias)",
                                               "nasta": "Driftsätt workern före 146", "omrade": "C1 3A agent"})

    def test_unknown_values_and_lines_are_ignored(self):
        b = "<!-- zeus-läge\nläge: kanske\nansvarig: någon\nhemligt: x\nnästa: ok\n-->"
        self.assertEqual(s.lasa_block(b), {"nasta": "ok"})
        self.assertEqual(s.lasa_block("ingen rad"), {})
        self.assertEqual(s.lasa_block(None), {})


class Ci(unittest.TestCase):
    def test_ci_state_from_check_runs(self):
        ok = {"status": "completed", "conclusion": "success"}
        self.assertEqual(s.ci_lage([ok, ok]), "gron")
        self.assertEqual(s.ci_lage([ok, {"status": "completed", "conclusion": "failure"}]), "rod")
        self.assertEqual(s.ci_lage([ok, {"status": "in_progress", "conclusion": None}]), "kor")
        self.assertEqual(s.ci_lage([]), "okand")


class Rader(unittest.TestCase):
    def test_open_pr_with_block(self):
        r = s.rad_fran_pr(pr(154, body=BLOCK), [{"status": "completed", "conclusion": "success"}], 1)
        self.assertEqual((r["nyckel"], r["lage"], r["ansvarig"], r["pr_lage"], r["ci"], r["head_sha"]),
                         ("pr-154", "vantar", "tobias", "utkast", "gron", SHA))

    def test_open_pr_without_block_gets_its_state_from_draft_and_ci(self):
        # Tobias 2026-10-30: "Ingen zeus-läge-rad" säger ingenting; läget härleds i stället.
        gron, rod = [{"status": "completed", "conclusion": "success"}], [{"status": "completed", "conclusion": "failure"}]
        kor = [{"status": "in_progress", "conclusion": None}]
        fall = [(pr(160, draft=False), [], ("vantar", "claude", "CI har inte startat")),
                (pr(161, draft=False), kor, ("vantar", "claude", "CI körs")),
                (pr(162, draft=False), rod, ("pagar", "claude", None)),
                (pr(163, draft=False), gron, ("vantar", "claude", "Granskning och beslutsunderlag")),
                (pr(164), gron, ("pagar", "claude", None))]
        for p, checks, (lage, ansvarig, vantar) in fall:
            r = s.rad_fran_pr(p, checks, 1)
            self.assertEqual((r["lage"], r["ansvarig"], r["vantar_pa"] or None), (lage, ansvarig, vantar), p["number"])
            self.assertNotIn("zeus-läge", r["vantar_pa"] + r["nasta"])
            self.assertTrue(r["nasta"])
        self.assertIn("exakt granskad kodversion", s.rad_fran_pr(pr(163, draft=False), gron, 1)["nasta"])

    def test_a_partial_block_keeps_its_fields_and_fills_the_rest(self):
        r = s.rad_fran_pr(pr(165, draft=False, body="<!-- zeus-läge\nnästa: Driftsätt 184\n-->"),
                          [{"status": "completed", "conclusion": "success"}], 1)
        self.assertEqual((r["lage"], r["ansvarig"], r["vantar_pa"], r["nasta"]), ("vantar", "claude", "Granskning och beslutsunderlag", "Driftsätt 184"))

    def test_merged_requires_result_evidence_and_closed_is_left_out(self):
        r = s.rad_fran_pr(pr(148, state="closed", merged_at="2026-10-21T10:00:00Z", body=BLOCK), None, 1)
        self.assertEqual((r["lage"], r["pr_lage"]), ("vantar", "mergad"))
        self.assertNotIn("ci", r)
        self.assertIsNone(s.rad_fran_pr(pr(150, state="closed"), None, 1))

    def test_codex_branch_defaults_to_codex(self):
        self.assertEqual(s.rad_fran_pr(pr(155, head={"sha": SHA, "ref": "codex/ci-146"}), [], 1)["ansvarig"], "codex")

    def test_snapshot_skips_old_merges_and_adds_steps(self):
        prs = [pr(157), pr(148, state="closed", merged_at="2026-10-21T10:00:00Z"),
               pr(120, state="closed", merged_at="2026-10-01T10:00:00Z")]
        steg = [{"nyckel": "drift-146", "lage": "stoppad", "sak": "Köra 146 i drift", "ansvarig": "tobias"}]
        bild = s.ogonblicksbild(prs, {157: []}, steg, NU)
        self.assertEqual([r["nyckel"] for r in bild], ["pr-157", "pr-148", "drift-146"])
        self.assertEqual([r["ordning"] for r in bild], [1, 2, 3])

    def test_invalid_step_stops_the_sync(self):
        for bad in ({"nyckel": "pr-1", "lage": "klar", "sak": "x", "ansvarig": "claude"},
                    {"nyckel": "x", "lage": "kanske", "sak": "x", "ansvarig": "claude"},
                    {"nyckel": "x", "lage": "klar", "sak": "x", "ansvarig": "någon"}):
            with self.assertRaises(ValueError):
                s.rader_fran_steg([bad], 1)

    def test_rows_only_carry_fields_the_database_accepts(self):
        sql = (ROOT / "supabase" / "migrations" / "147_arbetslage.sql").read_text(encoding="utf-8")
        tillatna = set(re.search(r"k not in\s*\((.*?)\)\) then", sql, re.S).group(1).replace("'", "").replace("\n", "")
                       .replace(" ", "").split(","))
        steg = json.loads((ROOT / "docs" / "arbetslage.json").read_text(encoding="utf-8"))["steg"]
        bild = s.ogonblicksbild([pr(154, body=BLOCK), pr(148, state="closed", merged_at="2026-10-21T10:00:00Z")],
                                {154: []}, steg, NU)
        for r in bild:
            self.assertLessEqual(set(r), tillatna, r["nyckel"])
            self.assertIn(r["lage"], ("pagar", "vantar", "stoppad", "ej_paborjad", "klar"))

    def test_the_committed_steps_file_is_a_valid_backlog(self):
        # Tobias 2026-10-27: docs/arbetslage.json är Zeus prioriterade backlogg (Zeus bygglogg).
        steg = json.loads((ROOT / "docs" / "arbetslage.json").read_text(encoding="utf-8"))["steg"]
        rader = s.rader_fran_steg(steg, 1)
        nycklar = [r["nyckel"] for r in rader]
        self.assertEqual(len(nycklar), len(set(nycklar)), "varje steg har en egen nyckel")
        self.assertEqual([r["ordning"] for r in rader], list(range(1, len(rader) + 1)), "listans ordning är prioriteten")


class Paginering(unittest.TestCase):
    """C2 R2: alla öppna PR:er och alla mergade inom sju dygn, oavsett hur många nyare poster som finns."""

    def fejk(self, oppna, stangda):
        anrop = []

        def get(url, token):
            anrop.append(url)
            if "/check-runs" in url:
                return {"check_runs": [{"status": "completed", "conclusion": "success"}]}
            q = dict(x.split("=", 1) for x in url.split("?", 1)[1].split("&"))
            lista = oppna if q["state"] == "open" else stangda
            sida, per = int(q["page"]), int(q["per_page"])
            return lista[(sida - 1) * per: sida * per]
        return get, anrop

    def tid(self, timmar):
        return (NU - dt.timedelta(hours=timmar)).strftime("%Y-%m-%dT%H:%M:%SZ")

    def test_more_than_50_newer_items_and_an_old_open_pr_are_all_included(self):
        # 130 mergade inom sju dygn (nyast först), sedan äldre; en öppen PR som inte ändrats på en månad.
        stangda = [pr(1000 + i, state="closed", merged_at=self.tid(i), updated_at=self.tid(i)) for i in range(130)]
        stangda += [pr(500 + i, state="closed", merged_at=self.tid(200 + i), updated_at=self.tid(200 + i)) for i in range(150)]
        gammal = pr(7, updated_at=self.tid(24 * 30))
        get, anrop = self.fejk([gammal], stangda)
        prs, checks = s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)
        nr = {p["number"] for p in prs}
        self.assertIn(7, nr)
        self.assertTrue(all(1000 + i in nr for i in range(130)))
        self.assertEqual(set(checks), {7})
        # Stängda hämtas tills sidan passerat gränsen (sida 2 slutar efter sju dygn), inte alla 280.
        self.assertEqual(sum("state=closed" in u for u in anrop), 2)
        rader = s.ogonblicksbild(prs, checks, [], NU)
        self.assertEqual(sum(r["pr_lage"] == "mergad" for r in rader), 130)
        self.assertIn("pr-7", {r["nyckel"] for r in rader})

    def test_every_open_page_is_read(self):
        oppna = [pr(2000 + i) for i in range(150)]
        get, anrop = self.fejk(oppna, [])
        prs, _ = s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)
        self.assertEqual(len(prs), 150)
        self.assertEqual(sum("state=open" in u for u in anrop), 2)

    def test_more_than_200_rows_keeps_open_steps_and_newest_merged(self):
        # Som 2026-11-05: 196 mergade på en vecka, 2 öppna och 7 steg = 205 rader.
        stangda = [pr(3000 + i, state="closed", merged_at=self.tid(i % 150 + i / 1000), updated_at=self.tid(i % 150))
                   for i in range(196)]
        # Stängda utan merge blir inga rader och får inte ta plats under taket.
        stangda += [pr(6000 + i, state="closed", updated_at=self.tid(i)) for i in range(31)]
        oppna = [pr(4000), pr(4001)]
        steg = [{"nyckel": f"steg-{i}", "lage": "väntar", "ansvarig": "tobias", "sak": f"Steg {i}"} for i in range(7)]
        get, _ = self.fejk(oppna, stangda)
        prs, checks = s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)
        rader = s.ogonblicksbild(prs, checks, steg, NU)
        self.assertEqual(len(rader), 200)
        nycklar = {r["nyckel"] for r in rader}
        self.assertTrue({"pr-4000", "pr-4001"} <= nycklar)
        self.assertTrue({f"steg-{i}" for i in range(7)} <= nycklar)
        self.assertEqual(sum(r.get("pr_lage") == "mergad" for r in rader), 191)
        # De fem som föll bort är de som mergades längst tillbaka.
        aldst = sorted((p for p in stangda if p["merged_at"]), key=lambda p: p["merged_at"])[:5]
        self.assertFalse({f"pr-{p['number']}" for p in aldst} & nycklar)
        self.assertEqual([r["ordning"] for r in rader], list(range(1, 201)))
        self.assertEqual(len(nycklar), 200)

    def test_open_and_steps_over_200_writes_nothing(self):
        oppna = [pr(5000 + i) for i in range(195)]
        steg = [{"nyckel": f"steg-{i}", "lage": "pågår", "ansvarig": "claude", "sak": f"Steg {i}"} for i in range(6)]
        get, _ = self.fejk(oppna, [])
        prs, checks = s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)
        with self.assertRaises(ValueError):
            s.ogonblicksbild(prs, checks, steg, NU)

    def test_endless_pages_stop_the_sync(self):
        get = lambda url, token: [pr(1, state="closed", merged_at=self.tid(1), updated_at=self.tid(1))] * s.SIDA
        with self.assertRaises(ValueError):
            s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)


class Main(unittest.TestCase):
    def test_without_token_nothing_is_fetched(self):
        import os
        saved = os.environ.pop("GITHUB_TOKEN", None)
        try:
            self.assertEqual(s.main(["--torr"]), 2)
        finally:
            if saved is not None:
                os.environ["GITHUB_TOKEN"] = saved


class Parallellt(unittest.TestCase):
    """Actions-kostnad punkt 6: läsningen görs parallellt men ger exakt samma bild, och ett fel stoppar som förut."""

    def natet(self, n_oppna=12, n_mergade=20):
        import threading
        import time
        prs = [pr(100 + i, draft=bool(i % 3), head={"sha": f"{i:040x}", "ref": "claude/x"}) for i in range(n_oppna)]
        mergade = [pr(400 + i, state="closed", merged_at="2026-10-22T08:00:00Z", merged=True,
                      head={"sha": f"{900 + i:040x}", "ref": "claude/x"}, merge_commit_sha=f"{700 + i:040x}")
                   for i in range(n_mergade)]
        alla = {p["number"]: p for p in prs + mergade}
        samtidiga, lock, anrop = [0, 0], threading.Lock(), []

        def get(url, token):
            with lock:
                samtidiga[0] += 1
                samtidiga[1] = max(samtidiga)
                anrop.append(url)
            time.sleep(0.002)
            with lock:
                samtidiga[0] -= 1
            commit_match = re.search(r"/commits/([0-9a-f]{40})$", url)
            if commit_match and any(p["head"]["sha"] == commit_match.group(1) for p in alla.values()):
                return {"sha": commit_match.group(1),
                        "commit": {"committer": {"date": "2026-10-22T08:00:00Z"}}}
            if "/check-runs" in url:
                sha = url.split("/commits/")[1].split("/")[0]
                return {"check_runs": [{"id": int(sha, 16) % 97 + 1, "name": n, "head_sha": sha, "status": "completed",
                                        "conclusion": "success" if int(sha, 16) % 4 else "failure", **BUNDEN}
                                       for n in s.cockpit_atgarder.REQUIRED]}
            if "/actions/runs?" in url:
                return {"workflow_runs": [KONTRAKT_RUN]}
            if "/pulls?" in url:
                q = dict(x.split("=", 1) for x in url.split("?", 1)[1].split("&"))
                return prs if q["state"] == "open" and q["page"] == "1" else []
            m = re.search(r"/pulls/(\d+)(/\w+)?", url)
            if m and m.group(2) == "/files":
                return [{"filename": f"docs/x{m.group(1)}.md", "status": "modified"}] if "page=1" in url else []
            if m and m.group(2):
                return []
            if m:
                return dict(alla[int(m.group(1))], merged=bool(alla[int(m.group(1))].get("merged_at")),
                            mergeable_state="clean", changed_files=1, base={"ref": "main"})
            raise AssertionError(url)
        return get, anrop, samtidiga, {p["number"] for p in mergade}

    def bild(self, workers):
        old = s.cockpit_atgarder.PARALLELLA
        s.cockpit_atgarder.PARALLELLA = workers
        try:
            get, anrop, samtidiga, sparade = self.natet()
            prs, checks = s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)
            underlag = s.cockpit_atgarder.collect(prs, checks, "t", get, NU, sparade)
            rader = s.ogonblicksbild(prs, checks, [], NU)
            return prs, checks, underlag, rader, sorted(anrop), samtidiga[1]
        finally:
            s.cockpit_atgarder.PARALLELLA = old

    def test_samma_bild_och_samma_anrop_som_seriellt(self):
        seriell, parallell = self.bild(1), self.bild(8)
        self.assertEqual(seriell[1], parallell[1], "check runs per PR")
        self.assertEqual(list(seriell[2]), list(parallell[2]), "samma PR:er i samma ordning")
        self.assertEqual(seriell[2], parallell[2], "samma bevis per PR")
        self.assertEqual(seriell[3], parallell[3], "samma rader")
        self.assertEqual(seriell[4], parallell[4], "samma GitHub-anrop, inga tappade")
        self.assertEqual(seriell[5], 1)
        self.assertGreater(parallell[5], 1)
        self.assertLessEqual(parallell[5], 8)
        self.assertEqual(len(parallell[2]), 12 + 20)
        self.assertTrue(all(b["kallor_ok"] for b in parallell[2].values()))

    def test_ett_fel_i_lasningen_stoppar_synken_som_forut(self):
        natet = self.natet()[0]

        def get(url, token):
            if "/check-runs" in url and f"{3:040x}" in url:
                raise OSError("nätet")
            return natet(url, token)
        with self.assertRaises(OSError):
            s.hamta_github("Carneteg/Project-Zeus", "t", NU, get)

    def test_parallellt_behaller_ordningen(self):
        self.assertEqual(s.cockpit_atgarder.parallellt(lambda x: x * 2, range(50)), [x * 2 for x in range(50)])
        self.assertEqual(s.cockpit_atgarder.parallellt(lambda x: x, []), [])


class PerHandelse(unittest.TestCase):
    """GITHUB_TOKEN-kvoten: en workflow_run läser bara sin egen PR och skriver aldrig en delbild som raderar andra."""

    FLODE = "Zeus arbetsläge sync"
    FLODEN = ("Zeus arbetsläge sync", "Zeus ägarbeslut (verkställ ja)", "Något helt annat")

    def natet(self, n_oppna=12):
        prs = [pr(100 + i, draft=False, head={"sha": f"{i + 1:040x}", "ref": "claude/x"}) for i in range(n_oppna)]
        alla = {p["number"]: p for p in prs}
        anrop = []

        def get(url, token):
            anrop.append(url)
            commit_match = re.search(r"/commits/([0-9a-f]{40})$", url)
            if commit_match and any(p["head"]["sha"] == commit_match.group(1) for p in alla.values()):
                return {"sha": commit_match.group(1),
                        "commit": {"committer": {"date": "2026-10-22T08:00:00Z"}}}
            if "/check-runs" in url:
                sha = url.split("/commits/")[1].split("/")[0]
                return {"check_runs": [{"id": 1, "name": n, "head_sha": sha, "status": "completed", "conclusion": "success",
                                        **BUNDEN} for n in s.cockpit_atgarder.REQUIRED]}
            if "/actions/runs?" in url:
                return {"workflow_runs": [KONTRAKT_RUN]}
            if "/pulls?" in url:
                q = dict(x.split("=", 1) for x in url.split("?", 1)[1].split("&"))
                return prs if q["state"] == "open" and q["page"] == "1" else []
            m = re.search(r"/pulls/(\d+)(/\w+)?", url)
            if m and m.group(2) == "/files":
                return [{"filename": f"docs/x{m.group(1)}.md", "status": "modified"}] if "page=1" in url else []
            if m and m.group(2):
                return []
            if m:
                return dict(alla[int(m.group(1))], merged=False, mergeable_state="clean", changed_files=1, base={"ref": "main"})
            raise AssertionError(url)
        return get, anrop

    def handelse(self, prs, **extra):
        import shutil
        import tempfile
        d = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        f = Path(d) / "event.json"
        f.write_text(json.dumps({"workflow_run": {"pull_requests": prs, **extra}}), encoding="utf-8")
        return {"GITHUB_EVENT_NAME": "workflow_run", "GITHUB_WORKFLOW": self.FLODE, "GITHUB_EVENT_PATH": str(f)}

    def event_pr(self, nr, base="main"):
        return {"number": nr, "base": {"ref": base, "repo": {"url": s.cockpit_atgarder.ROOT}}}

    def kor(self, env, get, fragor=(), stangda=None):
        """main() med falsk GitHub och falsk Supabase. Returnerar (exitkod, publicerade PR, skrivna bilder).
        fragor: Cockpits väntande frågor (B6) som vantande_cockpitfragor ger; stangda samlar (id, orsak)."""
        import os
        from unittest import mock
        publicerade, skrivna = [], []
        stangda = [] if stangda is None else stangda
        with mock.patch.dict(os.environ, {**env, "GITHUB_TOKEN": "t", "SUPABASE_URL": "https://x.example",
                                           "SUPABASE_SERVICE_ROLE_KEY": "k"}, clear=False), \
                mock.patch.object(s, "_get", get), \
                mock.patch.object(s, "skriv", lambda rader: skrivna.append(rader) or {"skrivna": len(rader), "borttagna": 0}), \
                mock.patch.object(s.cockpit_atgarder, "tracked_prs", lambda: set()), \
                mock.patch.object(s, "vantande_cockpitfragor", lambda: [dict(f) for f in fragor]), \
                mock.patch.object(s, "stang_fraga", lambda i, o: stangda.append((i, o))), \
                mock.patch.object(s.cockpit_atgarder, "publish", lambda u, send=None: publicerade.extend(u) or
                                  {nr: {} for nr in u}), \
                mock.patch("sys.stdout"), mock.patch("sys.stderr"):
            kod = s.main([])
        return kod, publicerade, skrivna

    def test_workflow_run_med_en_pr_laser_bara_den_prn(self):
        get, anrop = self.natet()
        kod, publicerade, skrivna = self.kor(self.handelse([self.event_pr(103)]), get)
        self.assertEqual((kod, publicerade, skrivna), (0, [103], []))
        self.assertFalse([u for u in anrop if "/pulls?" in u], "ingen listning av alla PR:er")
        self.assertEqual(sum(u.endswith(f"/commits/{4:040x}") for u in anrop), 1)
        self.assertTrue(all("/pulls/103" in u or (f"/commits/{4:040x}/" in u or u.endswith(f"/commits/{4:040x}")) or f"/actions/runs?head_sha={4:040x}&" in u
                            for u in anrop), anrop)
        self.assertLessEqual(len(anrop), 9, anrop)

    def test_pr_mot_annat_an_main_och_tom_handelse_gor_inga_anrop(self):
        for prs in ([], [self.event_pr(103, base="annan")]):
            get, anrop = self.natet()
            self.assertEqual(self.kor(self.handelse(prs), get), (0, [], []))
            self.assertEqual(anrop, [])

    def test_felaktig_handelse_stanger_utan_anrop(self):
        import os
        import shutil
        import tempfile
        d = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, d, ignore_errors=True)
        skrivs = {"dubbel": '{"workflow_run": {"pull_requests": [], "pull_requests": []}}', "ej_json": "{",
                  "ingen_lista": '{"workflow_run": {"pull_requests": null}}', "ingen_run": "[]",
                  "nr_som_text": '{"workflow_run": {"pull_requests": [{"number": "1", "base": {"ref": "main"}}]}}',
                  "nr_bool": '{"workflow_run": {"pull_requests": [{"number": true, "base": {"ref": "main"}}]}}',
                  "nr_noll": '{"workflow_run": {"pull_requests": [{"number": 0, "base": {"ref": "main"}}]}}',
                  "utan_base": '{"workflow_run": {"pull_requests": [{"number": 5}]}}',
                  "annat_repo": '{"workflow_run": {"pull_requests": [{"number": 5, "base": {"ref": "main", "repo": {"url": "x"}}}]}}',
                  "nan": '{"workflow_run": {"pull_requests": [], "x": NaN}}',
                  "for_manga": json.dumps({"workflow_run": {"pull_requests": [self.event_pr(i + 1) for i in range(21)]}}),
                  "for_stor": " " * (s.MAX_HANDELSE + 1) + "{}"}
        miljoer = {k: {"GITHUB_EVENT_NAME": "workflow_run", "GITHUB_WORKFLOW": self.FLODE,
                       "GITHUB_EVENT_PATH": str(d / k)} for k in skrivs}
        for k, v in skrivs.items():
            (d / k).write_text(v, encoding="utf-8")
        miljoer["saknas"] = {"GITHUB_EVENT_NAME": "workflow_run", "GITHUB_WORKFLOW": self.FLODE,
                             "GITHUB_EVENT_PATH": str(d / "finns_inte")}
        miljoer["ingen_sokvag"] = {"GITHUB_EVENT_NAME": "workflow_run", "GITHUB_WORKFLOW": self.FLODE,
                                   "GITHUB_EVENT_PATH": ""}
        for namn, env in miljoer.items():
            get, anrop = self.natet()
            self.assertEqual(self.kor(env, get), (2, [], []), namn)
            self.assertEqual(anrop, [], namn)

    def test_workflow_run_fran_bada_floden_och_okant_flode_ger_delkorning(self):
        agarbeslut = open(ROOT / ".github" / "workflows" / "zeus-agarbeslut.yml", encoding="utf-8").read()
        self.assertTrue(agarbeslut.startswith("name: Zeus ägarbeslut (verkställ ja)"))
        for namn in self.FLODEN:
            get, anrop = self.natet()
            env = {**self.handelse([self.event_pr(103)]), "GITHUB_WORKFLOW": namn}
            self.assertEqual(self.kor(env, get), (0, [103], []), namn)
            self.assertLessEqual(len(anrop), 9, namn)

    def test_schema_och_dispatch_och_okand_handelse_kor_full_genomgang_som_forut(self):
        for env in ({"GITHUB_EVENT_NAME": "schedule", "GITHUB_WORKFLOW": self.FLODEN[0]},
                    {"GITHUB_EVENT_NAME": "workflow_dispatch", "GITHUB_WORKFLOW": self.FLODEN[1]},
                    {"GITHUB_EVENT_NAME": "workflow_dispatch", "GITHUB_WORKFLOW": self.FLODEN[0]},
                    {"GITHUB_EVENT_NAME": "nagot_nytt", "GITHUB_WORKFLOW": self.FLODEN[2]}):
            get, anrop = self.natet()
            kod, publicerade, skrivna = self.kor(env, get)
            self.assertEqual(kod, 0, env)
            self.assertEqual(sorted(publicerade), list(range(100, 112)), env)
            self.assertEqual(len(skrivna), 1, "hela bilden skrivs")
            self.assertEqual(sorted(r["pr"] for r in skrivna[0] if r.get("pr")), list(range(100, 112)))
            self.assertTrue([u for u in anrop if "/pulls?state=open" in u])
            self.assertGreater(len(anrop), 12 * 5)

    def test_en_delvis_korning_skriver_ingen_bild_som_tar_bort_andra_prs_lage(self):
        # zeus_arbetslage_synk raderar källans rader som saknas i bilden, och service_role kan inte läsa tabellen
        # för att slå ihop. Därför får en delvis körning aldrig anropa skriv().
        get, _ = self.natet()
        _, _, skrivna = self.kor(self.handelse([self.event_pr(100), self.event_pr(101)]), get)
        self.assertEqual(skrivna, [])
        import inspect
        self.assertNotIn("skriv(", inspect.getsource(s.delvis_genomgang))

    def test_delvis_antal_anrop_ar_begransat_per_pr_och_mycket_under_full_genomgang(self):
        get, delvis = self.natet(30)
        self.kor(self.handelse([self.event_pr(100)]), get)
        get2, full = self.natet(30)
        self.kor({"GITHUB_EVENT_NAME": "schedule"}, get2)
        self.assertLessEqual(len(delvis), 9)
        self.assertGreater(len(full), 30 * 5)

    def test_stangd_pr_i_handelsen_ger_inget_bevis(self):
        get, anrop = self.natet()
        inre = get
        get = lambda u, t: dict(inre(u, t), state="closed") if re.search(r"/pulls/\d+$", u) else inre(u, t)
        self.assertEqual(self.kor(self.handelse([self.event_pr(100)]), get), (0, [], []))
        self.assertEqual(len(anrop), 1)


class CockpitfragorB6(unittest.TestCase):
    """B6/B16 (2026-12-01): Cockpits väntande fråga om skyddad merge står aldrig kvar för en annan head eller en
    mergad PR, och en fråga för en öppen PR på samma head rörs aldrig."""

    FLODE = PerHandelse.FLODE
    natet, handelse, event_pr, kor = PerHandelse.natet, PerHandelse.handelse, PerHandelse.event_pr, PerHandelse.kor

    def fraga(self, nr, head, id_=None):
        return {"id": id_ or f"id-{nr}", "pr": nr, "head": head}

    def natet_med(self, andrade):
        """Nätet från PerHandelse, där andrade = {nr: fält} ändrar PR:en (state, merged, head)."""
        get, anrop = self.natet()
        inre = get

        def ny(u, t):
            m = re.search(r"/pulls/(\d+)$", u)
            if m and int(m.group(1)) in andrade:
                return dict(inre(u, t), **andrade[int(m.group(1))])
            if m and int(m.group(1)) not in range(100, 112):
                raise AssertionError(u)
            return inre(u, t)
        return ny, anrop

    def test_oppen_pr_pa_samma_head_ror_aldrig_fragan(self):
        get, _ = self.natet()
        for env in (self.handelse([]), self.handelse([self.event_pr(100)]), {"GITHUB_EVENT_NAME": "schedule"}):
            stangda = []
            kod, _, _ = self.kor(env, get, fragor=[self.fraga(100, f"{1:040x}")], stangda=stangda)
            self.assertEqual((kod, stangda), (0, []), env)

    def test_ny_head_gor_fragan_inaktuell_med_orsak(self):
        get, _ = self.natet()  # PR 101 har head 2 (natet), frågan gällde head 9
        for env in (self.handelse([]), {"GITHUB_EVENT_NAME": "schedule"}):
            stangda = []
            kod, _, _ = self.kor(env, get, fragor=[self.fraga(101, "9" * 40), self.fraga(100, f"{1:040x}")],
                                 stangda=stangda)
            self.assertEqual(kod, 0)
            self.assertEqual([i for i, _ in stangda], ["id-101"], env)
            self.assertIn("PR #101 är öppen med head " + f"{2:040x}", stangda[0][1])
            self.assertIn("gällde head " + "9" * 40, stangda[0][1])

    def test_mergad_pr_rapporteras_i_delvis_korning_och_lamnas_till_svepet(self):
        merge = {"state": "closed", "merged": True, "merged_at": "2026-10-22T09:30:00Z",
                 "merge_commit_sha": "e" * 40, "merged_by": {"login": "Carneteg"}}
        get, _ = self.natet_med({105: merge})
        stangda = []
        kod, publicerade, skrivna = self.kor(self.handelse([]), get, fragor=[self.fraga(105, f"{6:040x}")],
                                             stangda=stangda)
        # Cockpits bevis publiceras för den mergade PR:en (ärendet visar mergad; svepet 341 stänger frågan).
        self.assertEqual((kod, publicerade, skrivna, stangda), (0, [105], [], []))

    def test_stangd_eller_mergad_pa_annan_head_blir_inaktuell(self):
        for falt, lage in (({"state": "closed", "merged": False}, "stängd utan merge"),
                           ({"state": "closed", "merged": True, "merged_at": "2026-10-22T09:30:00Z"}, "mergad")):
            get, _ = self.natet_med({104: falt})
            stangda = []
            kod, _, _ = self.kor(self.handelse([]), get, fragor=[self.fraga(104, "7" * 40)], stangda=stangda)
            self.assertEqual((kod, [i for i, _ in stangda]), (0, ["id-104"]))
            self.assertIn(f"PR #104 är {lage} med head", stangda[0][1])

    def test_okand_las_ger_ingen_andring(self):
        for trasig in (None, {"number": 999}, {"number": 100, "state": "open", "head": {"sha": "kort"}},
                       {"number": 100, "state": "konstig", "head": {"sha": "b" * 40}}):
            self.assertIsNone(s.inaktuell_orsak(self.fraga(100, "a" * 40), trasig), trasig)

    def test_raderna_laser_bara_egna_vantande_fragor(self):
        ok = {"id": "u1", "pr_nummer": 7, "bunt": "cockpit272:7:" + "a" * 40, "status": "vantar", "svar": None,
              "typ": "ovrigt", "fragat_av": "cockpit_atgard"}
        rader = [ok, dict(ok, id="u2", svar="ja"), dict(ok, id="u3", pr_nummer=8), dict(ok, id="u4", bunt="annan"),
                 dict(ok, id="u5", status="ja"), dict(ok, id="u6", fragat_av="codex"), "skrap"]
        urls = []
        self.assertEqual(s.vantande_cockpitfragor(lambda u: urls.append(u) or rader),
                         [{"id": "u1", "pr": 7, "head": "a" * 40}])
        self.assertIn("status=eq.vantar", urls[0])
        for fel in (None, {"x": 1}, [ok] * (s.MAX_FRAGOR + 1)):
            with self.assertRaises(ValueError):
                s.vantande_cockpitfragor(lambda u, fel=fel: fel)

    def test_stangningen_gar_via_befintlig_rpc(self):
        anrop = []
        s.stang_fraga("u1", "orsak", send=lambda path, body: anrop.append((path, body)))
        self.assertEqual(anrop, [("/rest/v1/rpc/zeus_agarbeslut_verkstall",
                                  {"p_id": "u1", "p_status": "inaktuell", "p_resultat": "orsak"})])

    def test_fragan_lases_fore_prn_och_bara_vantande_fragor_fran_fore_publiceringen_prova(self):
        ordning = []

        def get(u, t):
            ordning.append("lista" if "/pulls?" in u else "pr")
            return [] if "/pulls?" in u else {"number": 1, "state": "open", "head": {"sha": "b" * 40}}
        fragor, prs = s.fragor_och_prs("t", get, las=lambda: ordning.append("fragor") or [self.fraga(1, "a" * 40)])
        self.assertEqual(ordning, ["fragor", "lista", "pr"])
        # En fråga som Cockpits rapport stängde under publiceringen, och en ny fråga, rörs inte.
        nya = [self.fraga(1, "b" * 40, id_="ny")]
        stangda = []
        self.assertEqual(s.avstam_cockpitfragor(fragor, prs, las=lambda: nya, stang=lambda i, o: stangda.append(i)), [])
        self.assertEqual(stangda, [])
        ut = s.avstam_cockpitfragor(fragor, prs, las=lambda: fragor + nya, stang=lambda i, o: stangda.append(i))
        self.assertEqual((stangda, [f["id"] for f in ut]), (["id-1"], ["id-1"]))

    def test_fel_i_lasningen_stoppar_inte_synken(self):
        """Granskningens fynd 2 på da940cc7: ett fel i B6-läsningen hoppar bara över avstämningen."""
        def las():
            raise OSError("supabase nere")
        self.assertEqual(s.fragor_och_prs_tryggt("t", lambda u, t: None, las=las), ([], {}))
        def get(u, t):
            raise ValueError("github nere")
        self.assertEqual(s.fragor_och_prs_tryggt("t", get, las=lambda: [self.fraga(1, "a" * 40)]), ([], {}))

    def test_fel_i_omlasningen_stanger_inget(self):
        """Gemini på 7bedf761: omläsningen efter publiceringen kastar inte; inget stängs."""
        fragor = [self.fraga(1, "a" * 40)]
        prs = {1: {"number": 1, "state": "open", "head": {"sha": "b" * 40}, "base": {"ref": "main"}}}
        def las():
            raise OSError("supabase nere")
        stangda = []
        self.assertEqual(s.avstam_cockpitfragor(fragor, prs, las=las, stang=lambda i, o: stangda.append(i)), [])
        self.assertEqual(stangda, [])

    def test_ett_nekat_stangande_stoppar_inte_resten(self):
        """Granskningens fynd 1: svarar ägaren nej just innan, kastar RPC:n; nästa fråga prövas ändå."""
        fragor = [self.fraga(1, "a" * 40), self.fraga(2, "a" * 40)]
        prs = {n: {"number": n, "state": "open", "head": {"sha": "b" * 40}, "base": {"ref": "main"}} for n in (1, 2)}
        stangda = []
        def stang(i, o):
            if i == "id-1":
                raise RuntimeError("redan besvarad")
            stangda.append(i)
        ut = s.avstam_cockpitfragor(fragor, prs, las=lambda: fragor, stang=stang)
        self.assertEqual((stangda, [f["id"] for f in ut]), (["id-2"], ["id-2"]))

    def test_listningen_tacker_och_inga_fragor_ger_inga_anrop(self):
        anrop = []
        lista = [{"number": 7, "state": "closed", "merged_at": "x", "head": {"sha": "c" * 40}, "base": {"ref": "main"}}]
        get = lambda u, t: anrop.append(u) or (lista if "/pulls?" in u else None)
        fragor, prs = s.fragor_och_prs("t", get, las=lambda: [self.fraga(7, "c" * 40)])
        self.assertEqual((len(anrop), list(prs), list(s.stangda_prs(prs))), (1, [7], [7]))
        anrop.clear()
        self.assertEqual(s.fragor_och_prs("t", get, las=lambda: []), ([], {}))
        self.assertEqual(anrop, [])


class Workflow(unittest.TestCase):
    def test_synken_triggas_av_kontrakt_och_schema_men_inte_av_agarbeslut(self):
        wf = (ROOT / ".github" / "workflows" / "zeus-arbetslage-synk.yml").read_text(encoding="utf-8")
        on = wf.split("\non:\n")[1].split("\npermissions:")[0]
        self.assertIn("workflows: ['Kontrakt']\n", on)
        self.assertIn("- cron: '7 * * * *'", on)
        self.assertNotIn("ägarbeslut", on)
        self.assertIn("group: zeus-arbetslage-synk\n  cancel-in-progress: false", wf)
        self.assertIn("timeout-minutes: 5", wf)


if __name__ == "__main__":
    unittest.main()

