"""361: händelser i koden. Skriptet scripts/kodhandelser.py och workflowen zeus-kodhandelser*.yml, utan nätverk."""
import importlib.util
import io
import json
import os
import re
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

import sys  # noqa: E402
sys.path.insert(0, str(Path(__file__).resolve().parent))
import forkvakt  # noqa: E402

REPO = Path(__file__).resolve().parents[1]
_spec = importlib.util.spec_from_file_location("kodhandelser", REPO / "scripts" / "kodhandelser.py")
kh = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(kh)

SQL = (REPO / "supabase" / "migrations" / "361_kodhandelser.sql").read_text(encoding="utf-8")
WF = (REPO / ".github" / "workflows" / "zeus-kodhandelser.yml").read_text(encoding="utf-8")
WF_PUSH = (REPO / ".github" / "workflows" / "zeus-kodhandelser-push.yml").read_text(encoding="utf-8")
SHA = "a" * 40
RES = {"uppdrag": [
    {"id": "x", "gren": "codex/byggplan-jsonblock", "byggare": "codex", "reserv": "claude"},
    {"id": "y", "gren": "claude/overtagen", "byggare": "claude", "reserv": "codex"},
    {"id": "z", "gren": "claude/overtagen", "byggare": "codex", "reserv": "claude"},
]}


def pr_handelse(action, ref="codex/byggplan-jsonblock", merged=False, sender=None, head_repo="Carneteg/Project-Zeus"):
    return {
        "action": action,
        "repository": {"full_name": "Carneteg/Project-Zeus"},
        "sender": sender or {"login": "Carneteg", "type": "User"},
        "pull_request": {
            "number": 1043, "merged": merged, "merged_at": "2026-11-25T08:00:00Z" if merged else None,
            "closed_at": "2026-11-25T06:08:43Z", "created_at": "2026-11-24T10:00:00Z", "updated_at": "2026-11-25T07:00:00Z",
            "head": {"ref": ref, "sha": SHA, "repo": {"full_name": head_repo}},
        },
    }


def push_handelse(branch="claude/routning-skriva-353", commit=None, actor=None, name="Zeus kodhändelser push", event="push"):
    return {"workflow_run": {
        "id": 46000000100, "name": name, "event": event, "head_branch": branch, "head_sha": SHA,
        "created_at": "2026-11-25T06:42:00Z", "repository": {"full_name": "Carneteg/Project-Zeus"},
        "head_repository": {"full_name": "Carneteg/Project-Zeus"},
        "actor": actor or {"login": "Carneteg", "type": "User"}, "triggering_actor": actor or {"login": "Carneteg", "type": "User"},
        "head_commit": commit or {"message": "Merge branch 'main' into claude/routning-skriva-353",
                                  "author": {"name": "Tobias Carneteg", "email": "tobias.carneteg@gmail.com"}},
        "pull_requests": [{"number": 1050}],
    }}


class Faltet(unittest.TestCase):
    def test_skriptets_falt_ar_funktionens(self):
        m = re.search(r"v_tillatna constant text\[\] := array\[(.*?)\];", SQL, re.S)
        self.assertIsNotNone(m)
        tillatna = set(re.findall(r"'([a-z_]+)'", m.group(1)))
        rad = kh.rad_ur_pr(pr_handelse("closed"), 123, RES)
        self.assertEqual(set(rad), tillatna)
        self.assertEqual(set(kh.rad_ur_push(push_handelse(), RES)), tillatna)

    def test_handelserna_och_parterna_ar_databasens(self):
        handelser = set(re.search(r"v_handelse not in \(([^)]*)\)", SQL).group(1).replace("'", "").replace(" ", "").split(","))
        self.assertEqual(handelser, set(kh.PR_HANDELSE.values()) | {"stangd", "mergad", "pushad"})
        parter = re.search(r"v_parter constant text\[\] := array\[([^\]]*)\]", SQL).group(1)
        self.assertEqual(tuple(re.findall(r"'([a-z]+)'", parter)), kh.PARTER)


class PrHandelser(unittest.TestCase):
    def test_stangd_mergad_oppnad_igen_och_uppdaterad(self):
        r = kh.rad_ur_pr(pr_handelse("closed"), 45000000001, RES)
        self.assertEqual((r["github_id"], r["handelse"], r["tid"], r["pr"], r["gren"]),
                         ("pr:45000000001", "stangd", "2026-11-25T06:08:43Z", 1043, "codex/byggplan-jsonblock"))
        self.assertEqual((r["uppdrag_part"], r["uppdrag_reserv"], r["aktor"], r["aktor_part"], r["head_sha"]),
                         ("codex", "claude", "Carneteg", None, SHA))
        r = kh.rad_ur_pr(pr_handelse("closed", merged=True), 1, RES)
        self.assertEqual((r["handelse"], r["tid"]), ("mergad", "2026-11-25T08:00:00Z"))
        self.assertEqual(kh.rad_ur_pr(pr_handelse("reopened"), 1)["handelse"], "oppnad_igen")
        self.assertEqual(kh.rad_ur_pr(pr_handelse("opened"), 1)["tid"], "2026-11-24T10:00:00Z")
        self.assertEqual(kh.rad_ur_pr(pr_handelse("synchronize"), 1)["handelse"], "uppdaterad")
        self.assertIsNone(kh.rad_ur_pr(pr_handelse("labeled"), 1))

    def test_parten_ur_appen_bot_kontot_eller_commiten(self):
        self.assertEqual(kh.rad_ur_pr(pr_handelse("closed"), 1, RES, via_app="cursor")["aktor_part"], "cursor")
        r = kh.rad_ur_pr(pr_handelse("closed", sender={"login": "cursor[bot]", "type": "Bot"}), 1)
        self.assertEqual((r["via_app"], r["aktor_part"]), ("cursor", "cursor"))
        commit = {"message": "Rätta\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>\nClaude-Session: x", "author": {}}
        self.assertEqual(kh.rad_ur_pr(pr_handelse("synchronize"), 1, commit=commit)["aktor_part"], "claude")
        # En stängning tar aldrig parten ur commiten: den som stänger har inte skrivit den.
        self.assertIsNone(kh.rad_ur_pr(pr_handelse("closed"), 1, commit=commit)["aktor_part"])

    def test_uppdragsraden_och_fork(self):
        # Den senaste raden för grenen gäller (bytet förs in i uppdragsraden).
        r = kh.rad_ur_pr(pr_handelse("closed", ref="claude/overtagen"), 1, RES)
        self.assertEqual((r["uppdrag_part"], r["uppdrag_reserv"]), ("codex", "claude"))
        r = kh.rad_ur_pr(pr_handelse("closed", ref="claude/x"), 1, RES)
        self.assertEqual((r["uppdrag_part"], r["uppdrag_reserv"]), (None, None))
        r = kh.rad_ur_pr(pr_handelse("closed", ref="claude/overtagen", head_repo="Ond/Project-Zeus"), 1, RES)
        self.assertEqual((r["gren"], r["uppdrag_part"]), (None, None), "en fork räknas aldrig som en part")


class Pushar(unittest.TestCase):
    def test_push_ur_workflow_run(self):
        r = kh.rad_ur_push(push_handelse(), RES)
        self.assertEqual((r["github_id"], r["handelse"], r["tid"], r["gren"], r["pr"], r["aktor"], r["aktor_part"]),
                         ("push:46000000100", "pushad", "2026-11-25T06:42:00Z", "claude/routning-skriva-353", 1050,
                          "Carneteg", None))
        cursor = {"message": "x\n\nCo-authored-by: Carneteg <Carneteg@users.noreply.github.com>",
                  "author": {"name": "Cursor Agent", "email": "cursoragent@cursor.com"}}
        self.assertEqual(kh.rad_ur_push(push_handelse(commit=cursor))["aktor_part"], "cursor")

    def test_annat_an_push_registreras_inte(self):
        self.assertIsNone(kh.rad_ur_push(push_handelse(event="workflow_dispatch")))
        self.assertIsNone(kh.rad_ur_push(push_handelse(name="Något annat")))

    def test_squashade_mainmerge_med_flera_parter_ar_okand(self):
        msg = "K2 (#1038)\n\nCo-authored-by: Cursor Agent <cursoragent@cursor.com>\nCo-Authored-By: Claude <x>"
        self.assertIsNone(kh.part_ur_commit({"message": msg, "author": {"name": "Carneteg", "email": "c@x"}}))
        self.assertIsNone(kh.part_ur_commit({"message": msg, "author": {"name": "Cursor Agent", "email": "cursoragent@cursor.com"}}))
        self.assertEqual(kh.part_ur_commit({"message": "x\n\nCo-authored-by: Codex <c@x>", "author": {}}), "codex")


class ViaApp(unittest.TestCase):
    def test_senaste_handelsen_av_aktoren(self):
        h = [{"event": "closed", "actor": {"login": "Carneteg"}, "performed_via_github_app": {"slug": "gammal"}},
             {"event": "reopened", "actor": {"login": "Carneteg"}, "performed_via_github_app": None},
             {"event": "closed", "actor": {"login": "annan"}, "performed_via_github_app": {"slug": "x"}},
             {"event": "closed", "actor": {"login": "Carneteg"}, "performed_via_github_app": {"slug": "Cursor"}}]
        self.assertEqual(kh.via_app_ur_handelser(h, "closed", "Carneteg"), "cursor")
        self.assertIsNone(kh.via_app_ur_handelser(h, "reopened", "Carneteg"))
        self.assertIsNone(kh.via_app_ur_handelser(h[:1], "closed", "annan"))


class GrenensUppdragsrad(unittest.TestCase):
    """Granskningen M2: reservens undantag också när uppdragsraden bara finns på grenen."""

    def test_grenens_rad_nar_main_saknar_den(self):
        gren = {"uppdrag": [{"gren": "codex/ny", "byggare": "codex", "reserv": "claude"}]}
        res = kh.med_grenens_rad(RES, gren, "codex/ny")
        self.assertEqual(kh.uppdrag_for_gren(res, "codex/ny"), ("codex", "claude"))
        self.assertEqual(kh.uppdrag_for_gren(RES, "codex/ny"), (None, None), "main:s fil ändras inte")

    def test_main_gar_fore_och_grenen_flyttar_aldrig_agarskap(self):
        gren = {"uppdrag": [{"gren": "codex/byggplan-jsonblock", "byggare": "codex", "reserv": "cursor"},
                            {"gren": "codex/ny", "byggare": "claude", "reserv": "claude"}]}
        self.assertEqual(kh.uppdrag_for_gren(kh.med_grenens_rad(RES, gren, "codex/byggplan-jsonblock"),
                                             "codex/byggplan-jsonblock"), ("codex", "claude"))
        self.assertEqual(kh.uppdrag_for_gren(kh.med_grenens_rad(RES, gren, "codex/ny"), "codex/ny"), (None, None))
        self.assertEqual(kh.uppdrag_for_gren(kh.med_grenens_rad(RES, None, "codex/ny"), "codex/ny"), (None, None))
        self.assertEqual(kh.uppdrag_for_gren(kh.med_grenens_rad(RES, "x", "codex/ny"), "codex/ny"), (None, None))

    def test_main_laser_grenens_fil_i_head_commiten(self):
        anrop = []
        gren = {"uppdrag": [{"gren": "claude/routning-skriva-353", "byggare": "claude", "reserv": "codex"}]}

        def falsk(url, method="GET", headers=None, body=None):
            anrop.append((url, method, body))
            if "/contents/docs/zeus/RESERVATIONER.json?ref=" + SHA in url:
                return 200, gren
            if "api.github.com" in url:
                return 200, []
            return 200, {"id": 1, "ny": True, "larm": []}
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
            json.dump(push_handelse(), f)
        miljo = {"GITHUB_EVENT_NAME": "workflow_run", "GITHUB_EVENT_PATH": f.name, "GITHUB_RUN_ID": "1",
                 "GITHUB_TOKEN": "t", "SUPABASE_URL": "https://x.supabase.co", "SUPABASE_SERVICE_ROLE_KEY": "k"}
        try:
            with mock.patch.dict(os.environ, miljo), mock.patch.object(kh, "_req", falsk), redirect_stdout(io.StringIO()):
                kh.main()
        finally:
            os.unlink(f.name)
        p = [a[2]["p"] for a in anrop if a[0].endswith("zeus_kodhandelse_registrera")][0]
        self.assertEqual((p["uppdrag_part"], p["uppdrag_reserv"]), ("claude", "codex"))
        self.assertTrue(all(a[1] == "GET" for a in anrop if "api.github.com" in a[0]), "GitHub läses bara")


class RadfilerPerUppdrag(unittest.TestCase):
    """En fil per ny uppdragsrad (docs/zeus/reservationer/uppdrag/<id>.json, Tobias 2026-11-29)."""

    def test_main_laser_katalogens_rader_lokalt(self):
        with tempfile.TemporaryDirectory() as tmp:
            rot = Path(tmp)
            (rot / kh.RADKATALOG).mkdir(parents=True)
            (rot / "docs/zeus/RESERVATIONER.json").write_text(json.dumps(RES), encoding="utf-8")
            (rot / kh.RADKATALOG / "ny.json").write_text(json.dumps(
                {"id": "ny", "gren": "cursor/ny", "byggare": "cursor", "reserv": "claude"}), encoding="utf-8")
            (rot / kh.RADKATALOG / "trasig.json").write_text("{ inte json", encoding="utf-8")
            data = kh.las_reservationer(rot)
            self.assertEqual(kh.uppdrag_for_gren(data, "cursor/ny"), ("cursor", "claude"))
            self.assertEqual(kh.uppdrag_for_gren(data, "codex/byggplan-jsonblock"), ("codex", "claude"))
            (rot / kh.RADKATALOG / "lank.json").symlink_to(rot / kh.RADKATALOG / "ny.json")
            self.assertEqual(kh.radfiler_pa_main(rot), ["ny.json", "trasig.json"], "länken läses inte")
            (rot / "docs/zeus/RESERVATIONER.json").unlink()
            self.assertIsNone(kh.las_reservationer(rot))
        # Repots egen katalog läses också (den här PR:ens rad är den första radfilen).
        self.assertEqual(kh.uppdrag_for_gren(kh.las_reservationer(), "claude/reservationer-per-fil"),
                         ("claude", "codex"))

    def test_grenens_nya_radfil_las_med_begransat_antal_anrop(self):
        anrop = []
        lista = [{"name": "kand.json", "type": "file"}, {"name": "undermapp", "type": "dir"},
                 {"name": "../x.json", "type": "file"}]
        lista += [{"name": "ny-%02d.json" % i, "type": "file"} for i in range(20)]

        def falsk(url, method="GET", headers=None, body=None):
            anrop.append(url)
            if "/contents/docs/zeus/RESERVATIONER.json?ref=" + SHA in url:
                return 200, {"uppdrag": []}
            if url.endswith("/contents/" + kh.RADKATALOG + "?ref=" + SHA):
                return 200, lista
            m = re.search(r"/(ny-\d\d)\.json\?ref=", url)
            if m:
                return 200, {"id": m.group(1), "gren": "claude/" + m.group(1), "byggare": "claude"}
            return 404, None
        ut = io.StringIO()
        with mock.patch.object(kh, "_req", falsk), redirect_stdout(ut):
            data = kh.hamta_reservationer("t", "Carneteg/Project-Zeus", SHA, ["kand.json"])
        self.assertIn("VARNING: 20 nya radfiler", ut.getvalue())
        self.assertEqual(len(anrop), 2 + kh.MAX_RADFILER)
        self.assertFalse(any("kand.json" in a or "undermapp" in a or "../" in a for a in anrop))
        self.assertEqual(kh.uppdrag_for_gren(data, "claude/ny-00"), ("claude", None))
        self.assertEqual(len(data["uppdrag"]), kh.MAX_RADFILER)

    def test_utan_huvudfil_och_radfiler_ar_det_none(self):
        with mock.patch.object(kh, "_req", lambda *a, **k: (404, None)):
            self.assertIsNone(kh.hamta_reservationer("t", "Carneteg/Project-Zeus", SHA))
        self.assertIsNone(kh.hamta_reservationer("", "Carneteg/Project-Zeus", SHA))


class FelForm(unittest.TestCase):
    """Gemini (c): fält som inte är objekt i GitHubs svar ger ingen krasch och ingen part."""

    def test_commit_utan_objekt_som_forfattare(self):
        for forfattare in ("Cursor Agent", ["x"], 3, None):
            self.assertIsNone(kh.part_ur_commit({"message": "x", "author": forfattare}))
        self.assertEqual(kh.part_ur_commit({"message": "x\n\nClaude-Session: y", "author": "sträng"}), "claude")

    def test_handelser_med_fel_form(self):
        h = [{"event": "closed", "actor": "Carneteg", "performed_via_github_app": {"slug": "x"}},
             {"event": "closed", "actor": None},
             {"event": "closed", "actor": {"login": "Carneteg"}, "performed_via_github_app": "cursor"}]
        self.assertIsNone(kh.via_app_ur_handelser(h, "closed", "Carneteg"))
        h.append({"event": "closed", "actor": {"login": "Carneteg"}, "performed_via_github_app": ["cursor"]})
        self.assertIsNone(kh.via_app_ur_handelser(h, "closed", "Carneteg"))


class Registrering(unittest.TestCase):
    def kor(self, handelse, namn, svar):
        anrop = []

        def falsk(url, method="GET", headers=None, body=None):
            anrop.append((url, method, headers, body))
            if "api.github.com" in url:
                return 200, []
            return svar
        with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False) as f:
            json.dump(handelse, f)
        miljo = {"GITHUB_EVENT_NAME": namn, "GITHUB_EVENT_PATH": f.name, "GITHUB_RUN_ID": "77",
                 "GITHUB_TOKEN": "ghs_hemlig", "SUPABASE_URL": "https://x.supabase.co", "SUPABASE_SERVICE_ROLE_KEY": "sb_secret_hemlig"}
        ut = io.StringIO()
        try:
            with mock.patch.dict(os.environ, miljo), mock.patch.object(kh, "_req", falsk), redirect_stdout(ut):
                kod = kh.main()
        finally:
            os.unlink(f.name)
        return kod, ut.getvalue(), anrop

    def test_registrerar_och_loggar_aldrig_nyckeln(self):
        kod, ut, anrop = self.kor(pr_handelse("closed"), "pull_request_target", (200, {"id": 1, "ny": True, "larm": []}))
        self.assertEqual(kod, 0)
        rpc = [a for a in anrop if a[0].endswith("/rest/v1/rpc/zeus_kodhandelse_registrera")]
        self.assertEqual(len(rpc), 1)
        self.assertEqual(rpc[0][3]["p"]["github_id"], "pr:77")
        self.assertNotIn("hemlig", ut)
        self.assertIn("Registrerad: pr:77 stangd", ut)

    def test_utan_361_i_drift_ar_det_inget_fel(self):
        kod, ut, _ = self.kor(push_handelse(), "workflow_run", (404, {"code": "PGRST202"}))
        self.assertEqual(kod, 0)
        self.assertIn("361 är inte i drift", ut)

    def test_fel_blir_rott_utan_nyckel_i_texten(self):
        with self.assertRaises(RuntimeError) as e:
            self.kor(push_handelse(), "workflow_run", (400, {"code": "P0001", "message": "sb_secret_hemlig"}))
        self.assertNotIn("hemlig", str(e.exception))
        self.assertIn("P0001", str(e.exception))

    def test_annan_handelse_registreras_inte(self):
        kod, ut, anrop = self.kor({}, "push", (200, {}))
        self.assertEqual((kod, anrop), (0, []))


class Workflowen(unittest.TestCase):
    def test_kor_fran_main_utan_pr_kod(self):
        self.assertIn("pull_request_target:", WF)
        self.assertIn("types: [opened, closed, reopened, synchronize]", WF)
        self.assertIn("workflows: ['Zeus kodhändelser push']", WF)
        self.assertIn(forkvakt.villkor("github.ref == 'refs/heads/main'"), WF)
        self.assertIn("ref: main", WF)
        self.assertIn("persist-credentials: false", WF)
        self.assertNotIn("github.event.pull_request.head", forkvakt.utan_vakt(WF))
        self.assertNotIn("head_sha", WF)
        self.assertEqual(re.findall(r"secrets\.(\w+)", WF), ["SUPABASE_SERVICE_ROLE_KEY"],
                         "bara den befintliga servicenyckeln")
        self.assertIn("environment: zeus-cloud", WF)

    def test_minimal_behorighet(self):
        self.assertIn("\npermissions: {}\n", WF)
        jobb = WF.split("permissions:\n", 1)[1].split("steps:", 1)[0]
        self.assertEqual(sorted(re.findall(r"^\s+([a-z-]+): (\w+)$", jobb, re.M)),
                         [("contents", "read"), ("issues", "read"), ("pull-requests", "read")])
        self.assertNotIn("write", WF)
        for rad in WF.splitlines():
            if "uses:" in rad:
                self.assertRegex(rad, r"@[0-9a-f]{40}$", "actions pinnas på sha")

    def test_push_workflowet_har_inget(self):
        self.assertIn("name: Zeus kodhändelser push", WF_PUSH)
        self.assertEqual(kh.PUSH_WORKFLOW, "Zeus kodhändelser push")
        self.assertIn("\npermissions: {}\n", WF_PUSH)
        self.assertNotIn("secrets", WF_PUSH)
        self.assertNotIn("uses:", WF_PUSH)
        self.assertIn("branches: ['**']", WF_PUSH)


if __name__ == "__main__":
    unittest.main()
