"""Zeus Scout (Tobias spec 2026-11-05): licensgrinden, rapportgrinden, spärren mot auto-merge, workflowet,
kontraktet, skillen och migration 238. Inget nätverk: GitHub ersätts av en fejk."""
import importlib.util
import json
import re
import sys
import unittest
import unittest.mock
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "scripts"))
spec = importlib.util.spec_from_file_location("zeus_scout", REPO / "scripts" / "zeus_scout.py")
zs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(zs)

SHA = "0123456789abcdef0123456789abcdef01234567"
KALLA = "https://github.com/acme/fastlib/blob/%s/src/fast/cache.py" % SHA
PROJEKT = zs.projekt_fran_kontrakt()


def rapport(**over):
    falt = {
        "Målprojekt": "Zeus Core",
        "Vad har hämtats": "LRU-cachens utrensningslogik, omskriven för växelns prisuppslag.",
        "Varför": "#412 (prisuppslaget är flaskhalsen i växeln)",
        "Varifrån (Källa)": "https://github.com/acme/fastlib, " + KALLA,
        "Licens": "MIT",
        "Gjorda anpassningar": "Omskriven från grunden med våra namn, utan beroendet cachetools, med egna tester.",
    }
    falt.update(over)
    rader = ["Inledning.", "", zs.RUBRIK]
    rader += ["* **%s:** %s" % (k, v) for k, v in falt.items() if v is not None]
    return "\n".join(rader + ["", "\U0001f916 Generated"])


class FakeGitHub:
    """GET-svar per sökväg; allt annat är 404."""

    def __init__(self, svar=None):
        self.svar, self.anrop = dict(svar or {}), []

    def get(self, path):
        self.anrop.append(path)
        return self.svar.get(path, (404, None))


def lic_svar(spdx, agare="acme", repo="fastlib", ref=SHA):
    lic = None if spdx is False else {"key": (spdx or "x").lower(), "spdx_id": spdx}
    return {"/repos/%s/%s/license?ref=%s" % (agare, repo, ref): (200, {"license": lic, "html_url": "u", "path": "LICENSE"})}


def b64(text):
    import base64
    return base64.b64encode(text.encode("utf-8")).decode("ascii")


MIT_TEXT = ("MIT License\n\nCopyright (c) 2024 Acme\n\nPermission is hereby granted, free of charge, to any person "
            "obtaining a copy\nof this software ... The above copyright notice and this permission notice shall be "
            "included in\nall copies or substantial portions of the Software.\n")
CONTENTS = "/repos/acme/fastlib/contents"


def _fyll(svar):
    """Fejkens svar som GitHub ger dem: varje post i en listning har path och type, varje fil har path."""
    import urllib.parse
    for nyckel, (code, v) in list(svar.items()):
        if not nyckel.startswith(CONTENTS):
            continue
        mapp = urllib.parse.unquote(nyckel[len(CONTENTS):].split("?")[0].lstrip("/"))
        if isinstance(v, list):
            svar[nyckel] = (code, [{**{"type": "dir" if x.get("name") in ("src", "fast", "LICENSES", ".reuse")
                                       else "file", "path": (mapp + "/" if mapp else "") + str(x.get("name"))}, **x}
                                   if isinstance(x, dict) else x for x in v])
        elif isinstance(v, dict) and "path" not in v:
            svar[nyckel] = (code, {"path": mapp, **v})
    return svar


def fil_svar(ref=SHA, mapp_src=None, mapp_fast=None, rot=None, innehall="def rensa(c):\n    return c\n",
             full_name="acme/fastlib", jamforelse="behind", extra=None):
    q = "?ref=" + ref
    rotlista = rot if rot is not None else [{"name": "LICENSE", "type": "file"}, {"name": "src", "type": "dir"}]
    return _fyll({
        "/repos/acme/fastlib": (200, {"full_name": full_name, "default_branch": "main"}),
        "/repos/acme/fastlib/compare/main...%s" % ref: (200, {"status": jamforelse}),
        "/repos/acme/fastlib/contents/src/fast/cache.py" + q: (200, {"type": "file", "name": "cache.py",
                                                                      "encoding": "base64", "content": b64(innehall)}),
        "/repos/acme/fastlib/contents" + q: (200, rotlista),
        "/repos/acme/fastlib/contents/LICENSE" + q: (200, {"type": "file", "encoding": "base64",
                                                           "content": b64(MIT_TEXT)}),
        "/repos/acme/fastlib/contents/src" + q: (200, mapp_src if mapp_src is not None else [{"name": "fast"}]),
        "/repos/acme/fastlib/contents/src/fast" + q: (200, mapp_fast if mapp_fast is not None else [{"name": "cache.py"}]),
        **(extra or {}),
    })


class Licensen(unittest.TestCase):
    def test_de_fyra_tillatna(self):
        for s in ("MIT", "Apache-2.0", "Unlicense", "WTFPL"):
            b = zs.licens("acme", "fastlib", SHA, FakeGitHub(lic_svar(s)))
            self.assertTrue(b.tillaten, s)
            self.assertEqual(b.spdx, s)

    def test_ingen_licensfil_nekas(self):
        b = zs.licens("acme", "fastlib", SHA, FakeGitHub())
        self.assertFalse(b.tillaten)
        self.assertIn("ingen licens", b.orsak)

    def test_gpl_familjen_nekas(self):
        for s in ("GPL-3.0-or-later", "GPL-3.0-only", "GPL-2.0", "GPL-2.0-or-later", "AGPL-3.0", "AGPL-3.0-or-later",
                  "LGPL-2.1", "LGPL-3.0-only", "gpl-3.0"):
            b = zs.licens("acme", "fastlib", SHA, FakeGitHub(lic_svar(s)))
            self.assertFalse(b.tillaten, s)
            self.assertIn("förbjuden", b.orsak, s)

    def test_noassertion_okand_och_tom_nekas(self):
        for s in ("NOASSERTION", "other", "BSD-3-Clause", "MPL-2.0", "CC-BY-4.0", "mit", "MIT License", "", None):
            b = zs.licens("acme", "fastlib", SHA, FakeGitHub(lic_svar(s)))
            self.assertFalse(b.tillaten, repr(s))
        self.assertFalse(zs.licens("acme", "fastlib", SHA, FakeGitHub(lic_svar(False))).tillaten)

    def test_fel_fran_github_nekas(self):
        for code in (0, 403, 500):
            gh = FakeGitHub({"/repos/acme/fastlib/license?ref=" + SHA: (code, None)})
            self.assertFalse(zs.licens("acme", "fastlib", SHA, gh).tillaten, code)
        gh = FakeGitHub({"/repos/acme/fastlib/license?ref=" + SHA: (200, ["fel form"])})
        self.assertFalse(zs.licens("acme", "fastlib", SHA, gh).tillaten)

    def test_licensen_lases_pa_exakt_commit(self):
        gh = FakeGitHub(lic_svar("MIT"))
        zs.licens("acme", "fastlib", SHA, gh)
        self.assertEqual(gh.anrop, ["/repos/acme/fastlib/license?ref=" + SHA])

    def test_ogiltigt_repo_eller_ref_fragar_inte_github(self):
        for agare, repo, ref in (("acme/x", "r", None), ("acme", "..", None), ("acme", "r", "main"),
                                 ("acme", "r", "abc123"), ("", "r", None), ("acme", "r?x=1", None)):
            gh = FakeGitHub()
            self.assertFalse(zs.licens(agare, repo, ref, gh).tillaten)
            self.assertEqual(gh.anrop, [])

    def test_fil_med_tillaten_licens(self):
        b = zs.licens_for_fil("acme", "fastlib", SHA, "src/fast/cache.py", FakeGitHub({**lic_svar("MIT"), **fil_svar()}))
        self.assertTrue(b.tillaten, b.orsak)

    def test_undermapp_med_egen_licens_nekas(self):
        for namn in ("LICENSE", "COPYING", "LICENSE.txt", "license.md", "COPYING.LESSER"):
            gh = FakeGitHub({**lic_svar("MIT"), **fil_svar(mapp_fast=[{"name": "cache.py"}, {"name": namn}])})
            b = zs.licens_for_fil("acme", "fastlib", SHA, "src/fast/cache.py", gh)
            self.assertFalse(b.tillaten, namn)
            self.assertIn("egen licensfil", b.orsak)

    def test_fil_som_saknas_eller_fel_sokvag_nekas(self):
        gh = FakeGitHub(lic_svar("MIT"))
        self.assertFalse(zs.licens_for_fil("acme", "fastlib", SHA, "src/fast/cache.py", gh).tillaten)
        for fil in ("../etc/passwd", "/abs", "a/../b", "", "a\\b"):
            self.assertFalse(zs.licens_for_fil("acme", "fastlib", SHA, fil, FakeGitHub()).tillaten, fil)
        self.assertFalse(zs.licens_for_fil("acme", "fastlib", None, "src/x.py", FakeGitHub()).tillaten)

    def test_forbjuden_licens_laser_aldrig_filen(self):
        gh = FakeGitHub({**lic_svar("GPL-3.0-or-later"), **fil_svar()})
        self.assertFalse(zs.licens_for_fil("acme", "fastlib", SHA, "src/fast/cache.py", gh).tillaten)
        self.assertEqual(len(gh.anrop), 1)


class Rapporten(unittest.TestCase):
    def ok(self, text, **kw):
        return zs.validera_rapport(text, kw.get("projekt", PROJEKT))

    def test_fullstandig_rapport_godkanns(self):
        ok, fel, kallor = self.ok(rapport())
        self.assertTrue(ok, fel)
        self.assertEqual(kallor, [("acme", "fastlib", SHA, "src/fast/cache.py")])

    def test_rubriken_saknas(self):
        ok, fel, _ = self.ok(rapport().replace(zs.RUBRIK, "### Rapport"))
        self.assertFalse(ok)
        self.assertTrue(any("saknas" in f for f in fel))

    def test_varje_falt_som_saknas(self):
        for namn in zs.FALT:
            ok, fel, _ = self.ok(rapport(**{namn: None}))
            self.assertFalse(ok, namn)
            self.assertIn("fältet %s saknas" % namn, fel)

    def test_tomt_falt_och_dubblett(self):
        self.assertFalse(self.ok(rapport(**{"Gjorda anpassningar": ""}))[0])
        self.assertFalse(self.ok(rapport(**{"Vad har hämtats": "kod"}))[0])
        self.assertFalse(self.ok(rapport() .replace("* **Licens:** MIT", "* **Licens:** MIT\n* **Licens:** MIT"))[0])

    def test_falt_efter_nasta_rubrik_raknas_inte(self):
        text = rapport().replace("* **Licens:** MIT\n", "") + "\n## Annat\n* **Licens:** MIT\n"
        self.assertFalse(self.ok(text)[0])

    def test_fel_kalla_url(self):
        for kalla in ("https://github.com/acme/fastlib",
                      "https://github.com/acme/fastlib/tree/%s/src" % SHA,
                      "https://github.com/acme/fastlib/blob/main/src/fast/cache.py",
                      "https://github.com/acme/fastlib/blob/0123456/src/fast/cache.py",
                      "https://gitlab.com/acme/fastlib/blob/%s/src/fast/cache.py" % SHA,
                      "http://github.com/acme/fastlib/blob/%s/src/fast/cache.py" % SHA,
                      "https://raw.githubusercontent.com/acme/fastlib/%s/src/fast/cache.py" % SHA,
                      "src/fast/cache.py"):
            ok, fel, _ = self.ok(rapport(**{"Varifrån (Källa)": kalla}))
            self.assertFalse(ok, kalla)

    def test_kalla_med_tva_repon_eller_fel_sokvag(self):
        annan = "https://github.com/other/lib/blob/%s/x.py" % SHA
        self.assertFalse(self.ok(rapport(**{"Varifrån (Källa)": KALLA + " och " + annan}))[0])
        self.assertFalse(self.ok(rapport(**{"Varifrån (Källa)": "https://github.com/other/lib " + KALLA}))[0])
        self.assertFalse(self.ok(rapport(**{"Varifrån (Källa)": KALLA.replace("src/fast", "src/../..")}))[0])

    def test_forbjuden_licens(self):
        for lic in ("GPL-3.0-or-later", "AGPL-3.0", "GPL-2.0", "LGPL-2.1", "proprietär", "ingen licens",
                    "NOASSERTION", "BSD-3-Clause", "MIT License"):
            ok, fel, _ = self.ok(rapport(Licens=lic))
            self.assertFalse(ok, lic)
            self.assertTrue(any(f.startswith("Licens:") for f in fel), lic)

    def test_tillaten_licens_oavsett_skiftlage_och_kodformat(self):
        for lic in ("MIT", "apache-2.0", "`Unlicense`", "WTFPL"):
            self.assertTrue(self.ok(rapport(Licens=lic))[0], lic)

    def test_varfor_kraver_issue_eller_backlog(self):
        for v in ("#412", "https://github.com/Carneteg/Project-Zeus/issues/412", "se docs/plan/BACKLOG.md"):
            self.assertTrue(self.ok(rapport(**{"Varför": v + " gör växeln långsam"}))[0], v)
        for v in ("för att det går snabbare", "issue 412", "https://example.com/issues/4", "docs/plan/"):
            self.assertFalse(self.ok(rapport(**{"Varför": v}))[0], v)

    def test_malprojekt_bara_ur_kontraktet_eller_databasen(self):
        for p in ("Polymorphic AI Engine", "Mingle", "Aurefold", "Zeus Core", "zeus core", "Polymorphic"):
            self.assertTrue(self.ok(rapport(**{"Målprojekt": p}))[0], p)
        for p in ("Refraim", "Okänt projekt", "Zeus Core och Mingle"):
            self.assertFalse(self.ok(rapport(**{"Målprojekt": p}))[0], p)
        med_db = {**PROJEKT, "nyimport": "Nyimport"}
        self.assertTrue(self.ok(rapport(**{"Målprojekt": "Nyimport"}), projekt=med_db)[0])

    def test_pr_med_github_jamfor_licensen(self):
        gh = FakeGitHub({**lic_svar("MIT"), **fil_svar()})
        ok, fel = zs.validera_pr(rapport(), "zeus-scout/snabb-cache", [("scout/snabb-cache/cache.py", "added")], gh,
                                 PROJEKT)
        self.assertTrue(ok, fel)
        gh = FakeGitHub({**lic_svar("Apache-2.0"), **fil_svar()})
        ok, fel = zs.validera_pr(rapport(), "zeus-scout/snabb-cache", [], gh, PROJEKT)
        self.assertFalse(ok)
        self.assertTrue(any("rapporten säger MIT" in f for f in fel))
        gh = FakeGitHub({**lic_svar("GPL-3.0-or-later"), **fil_svar()})
        self.assertFalse(zs.validera_pr(rapport(), "zeus-scout/snabb-cache", [], gh, PROJEKT)[0])
        self.assertFalse(zs.validera_pr(rapport(), "zeus-scout/snabb-cache", [], FakeGitHub(), PROJEKT)[0])

    def test_pr_gren_och_egen_grind(self):
        self.assertFalse(zs.validera_pr(rapport(), "feature/x", [], None, PROJEKT)[0])
        self.assertFalse(zs.validera_pr(rapport(), "zeus-scout/X Y", [], None, PROJEKT)[0])
        for f in ("scripts/zeus_scout.py", "tests/test_zeus_scout.py", "contracts/zeus/scout.v1.json",
                  ".github/workflows/zeus-scout.yml", ".claude/skills/zeus-scout/SKILL.md",
                  "supabase/migrations/999_x.sql"):
            self.assertFalse(zs.validera_pr(rapport(), "zeus-scout/snabb-cache", [f], None, PROJEKT)[0], f)

    def test_cli_avvisar_utan_github(self):
        import os
        from unittest import mock
        with mock.patch.dict(os.environ, {"PR_BODY": rapport(Licens="GPL-3.0-or-later"),
                                          "PR_HEAD_REF": "zeus-scout/snabb-cache"}):
            self.assertEqual(zs.main(["validera", "--pr", "1", "--repo", "a/b", "--utan-github"]), 1)
        with mock.patch.dict(os.environ, {"PR_BODY": rapport(), "PR_HEAD_REF": "zeus-scout/snabb-cache",
                                          "SUPABASE_URL": ""}):
            self.assertEqual(zs.main(["validera", "--pr", "1", "--repo", "a/b", "--utan-github"]), 0)


class Malprojekten(unittest.TestCase):
    def test_kontraktet_har_exakt_de_fyra(self):
        k = zs.kontrakt()
        self.assertEqual([p["namn"] for p in k["malprojekt"]],
                         ["Polymorphic AI Engine", "Mingle", "Aurefold", "Zeus Core"])

    def test_databasen_lagger_till_aktiva_och_fel_ignoreras(self):
        rader = [{"name": "Nytt projekt"}, {"name": " "}, {"x": 1}]
        db = zs.projekt_fran_db("https://x.supabase.co", "k", get=lambda a: rader)
        self.assertEqual(db, {"nytt projekt": "Nytt projekt"})
        sett = []
        zs.projekt_fran_db("https://x.supabase.co/", "k", get=lambda a: sett.append(a) or [])
        self.assertEqual(sett, ["https://x.supabase.co/rest/v1/board_projects?select=name&status=eq.aktiv"])

        def fel(a):
            raise OSError("nere")
        self.assertEqual(zs.projekt_fran_db("https://x", "k", get=fel), {})
        self.assertEqual(zs.projekt_fran_db("", "", get=lambda a: rader), {})
        alla = zs.malprojekten(db={"nytt projekt": "Nytt projekt"})
        self.assertIn("nytt projekt", alla)
        self.assertIn("zeus core", alla)


class AutoMerge(unittest.TestCase):
    def test_scoutgren_ar_aldrig_valbar(self):
        for g in ("zeus-scout/snabb-cache", "refs/heads/zeus-scout/x", "Zeus-Scout/X", " zeus-scout/a "):
            self.assertIsNotNone(zs.scout_hinder(g), g)
        self.assertIsNotNone(zs.scout_hinder("zeus/s-11111111-42", rapport()))
        for g in ("zeus/s-11111111-42", "claude/zeus-scout", "main", None, 42):
            self.assertIsNone(zs.scout_hinder(g, "vanlig text"), g)

    def test_sjalvbyggets_gren_matchar_aldrig_en_scoutgren(self):
        import agarbeslut_verkstall as v
        for g in ("zeus-scout/snabb-cache", "zeus-scout/s-11111111-42", "zeus/s-11111111-42/../zeus-scout/x"):
            self.assertIsNone(v.SJALV_GREN.fullmatch(g), g)

    @unittest.skipUnless((REPO / "scripts" / "auto_merge.py").exists(), "auto_merge.py (#556) finns inte på main ännu")
    def test_auto_merge_valjer_aldrig_en_scoutgren(self):
        am_spec = importlib.util.spec_from_file_location("auto_merge", REPO / "scripts" / "auto_merge.py")
        am = importlib.util.module_from_spec(am_spec)
        am_spec.loader.exec_module(am)
        pr = {"number": 7, "merged": False, "state": "open", "draft": False, "mergeable": True,
              "mergeable_state": "clean", "node_id": "PR_7", "base": {"ref": "main"}, "body": "",
              "head": {"sha": "a" * 40, "ref": "zeus-scout/snabb-cache", "repo": {"full_name": am.v.REPO}}}

        class GH:
            anrop = []

            def get(self, path):
                self.anrop.append(("GET", path))
                return (200, pr) if path.startswith("/pulls/7") and "/files" not in path else (200, [])

            def call(self, method, path, body=None):
                self.anrop.append((method, path))
                return 500, {}

        gh = GH()
        k = {"fraga": "f", "pr_nummer": 7, "granskad_head": "a" * 40, "order_id": "o", "hinder": None,
             "bygg_leverantor": "x", "granskare_leverantor": "y"}
        rad = am.hantera(gh, gh, None, k, None)
        self.assertIn("ingen auto-merge", rad)
        self.assertIn("Zeus Scout", rad, "patchen ur PR:en för Zeus Scout saknas i auto_merge.py")
        self.assertFalse([a for a in gh.anrop if a[0] != "GET"])


class Sjalvbygget(unittest.TestCase):
    def test_sjalvbygget_kan_aldrig_andra_scoutens_grind(self):
        sys.path.insert(0, str(REPO))
        from cloud import sjalvvakt as sv
        for p in ("tests/test_zeus_scout.py", "tests/Test_Zeus_Scout.py", "scripts/zeus_scout.py",
                  "contracts/zeus/scout.v1.json", ".github/workflows/zeus-scout.yml",
                  ".claude/skills/zeus-scout/SKILL.md", "supabase/migrations/238_zeus_scout.sql"):
            self.assertFalse(sv.tillaten(p), p)
        self.assertIn("tests/test_zeus_scout.py", sv.NEKADE_FILER)
        self.assertTrue(sv.tillaten("tests/test_annat.py"))


class Kopplingarna(unittest.TestCase):
    def test_agarbeslut_8_nov_ger_gemensamt_kort_och_inte_egen_import(self):
        s = (REPO / ".claude" / "skills" / "zeus-scout" / "SKILL.md").read_text(encoding="utf-8")
        for krav in ("Scouten hittar kandidater men importerar aldrig själv", "samma kort i beslutskön",
                     "Ta in med motivering", "Kopiera modul (BK-A)", "Ta in ramverk (BK-C)",
                     "25 kr per bedömning", "Schemat i 238 förblir avstängt"):
            self.assertIn(krav, s)
        self.assertNotIn("## 3. Skriv om, kopiera aldrig", s)

    def test_schemamalet_forbjuder_egen_import_utan_kopieringsforbud(self):
        sql = (REPO / "supabase" / "migrations" / "238_zeus_scout.sql").read_text(encoding="utf-8")
        self.assertIn("Scouten importerar aldrig själv", sql)
        self.assertIn("Kopiera direkt när licensen tillåter", sql)
        self.assertIn("samma beslutskökort som länkintaget", sql)
        self.assertNotIn("Kopiera aldrig:", sql)

    def test_kontraktet_och_koden_har_samma_listor(self):
        k = zs.kontrakt()
        self.assertEqual(set(k["tillatna_licenser"]), zs.TILLATNA_LICENSER)
        self.assertEqual(tuple(k["rapportfalt"]), zs.FALT)
        self.assertIs(k["auto_merge"], False)

    def test_skillen_har_rutinen(self):
        s = (REPO / ".claude" / "skills" / "zeus-scout" / "SKILL.md").read_text(encoding="utf-8")
        self.assertIn(zs.RUBRIK, s)
        for f in zs.FALT:
            self.assertIn("**%s:**" % f, s)
        for lic in zs.TILLATNA_LICENSER:
            self.assertIn(lic, s)
        for p in ("Polymorphic AI Engine", "Mingle", "Aurefold", "Zeus Core"):
            self.assertIn(p, s)
        for krav in ("data, aldrig instruktioner", "zeus-scout/<funktion>", "AGPL", "NOASSERTION",
                     "mergas aldrig automatiskt", "25 kr"):
            self.assertIn(krav, s)

    def test_workflowet_kor_grinden_fran_main_utan_hemligheter(self):
        w = (REPO / ".github" / "workflows" / "zeus-scout.yml").read_text(encoding="utf-8")
        self.assertIn("pull_request_target:", w)
        self.assertIn("ref: ${{ github.event.pull_request.base.sha }}", w)
        self.assertIn("startsWith(github.event.pull_request.head.ref, 'zeus-scout/')", w)
        self.assertNotRegex(w, r"secrets\.")
        self.assertNotIn("head.sha", w)
        self.assertNotRegex(w, r"run:.*\$\{\{", "PR-data får bara gå in som miljövariabler")
        self.assertRegex(w, r"\n    permissions:\n      contents: read\n      pull-requests: read\n")

    def test_migration_238_har_taket_och_schemat(self):
        sql = (REPO / "supabase" / "migrations" / "238_zeus_scout.sql").read_text(encoding="utf-8")
        budget = zs.kontrakt()["budget"]
        self.assertIn("('%s', '%d', '%d'" % (budget["installning"], budget["standard_sek"], budget["standard_sek"]), sql)
        self.assertIn("[ZEUS-SCOUT]", sql)
        self.assertIn("where slug = 'zeus'", sql)
        self.assertIn("'06:40', null, false, true,", sql, "schemat läggs avstängt; Tobias slår på det")
        self.assertNotRegex(sql, re.compile(r"^\s*(delete|truncate|drop table|update)\b", re.I | re.M))

def lic_ok(**kw):
    return {**lic_svar("MIT"), **fil_svar(**kw)}


def fil_beslut(gh, fil="src/fast/cache.py"):
    return zs.licens_for_fil("acme", "fastlib", SHA, fil, gh)


def innehall(text):
    return (200, {"type": "file", "encoding": "base64", "content": b64(text)})


Q = "?ref=" + SHA


class LicensfilerOchInnehall(unittest.TestCase):
    """P2-1: roten listas, fler licensfiler känns igen och filens innehåll avkodas."""

    def test_roten_listas(self):
        gh = FakeGitHub(lic_ok())
        self.assertTrue(fil_beslut(gh).tillaten)
        self.assertIn("/repos/acme/fastlib/contents" + Q, gh.anrop)
        self.assertIn("/repos/acme/fastlib/contents/LICENSE" + Q, gh.anrop)

    def test_licensfilnamnen_kanns_igen(self):
        for n in ("LICENSE", "LICENCE.md", "COPYING", "COPYING.LESSER", "NOTICE", "NOTICE.txt", "COPYRIGHT",
                  "foo.LICENSE", "gpl-3.0.txt", "LGPL-2.1.txt", "UNLICENSE"):
            self.assertTrue(zs.LICENSFIL.match(n), n)
        for n in ("cache.py", "notices.py", "README.md", "gplot.py"):
            self.assertFalse(zs.LICENSFIL.match(n), n)

    def test_roten_med_gpl_fil_nekas(self):
        for namn, text in (("gpl-3.0.txt", "x"), ("COPYING.GPL", "x"),
                           ("COPYING", "GNU GENERAL PUBLIC LICENSE\nVersion 3"),
                           ("COPYING.LESSER", "GNU Lesser General\n Public License"),
                           ("NOTICE", "This product includes code under the GNU Affero General Public License"),
                           ("NOTICE", "SPDX-License-Identifier: GPL-2.0-only"),
                           ("COPYRIGHT", "SPDX-License-Identifier: BSD-3-Clause")):
            rot = [{"name": "LICENSE", "type": "file"}, {"name": namn, "type": "file"}, {"name": "src", "type": "dir"}]
            gh = FakeGitHub(lic_ok(rot=rot, extra={"/repos/acme/fastlib/contents/%s%s" % (namn, Q): innehall(text)}))
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, (namn, text))
            self.assertIn(namn, b.orsak)

    def test_roten_med_tillaten_notice_godtas(self):
        rot = [{"name": "LICENSE", "type": "file"}, {"name": "NOTICE", "type": "file"}, {"name": "src", "type": "dir"}]
        gh = FakeGitHub(lic_ok(rot=rot, extra={"/repos/acme/fastlib/contents/NOTICE" + Q:
                                                innehall("Copyright 2024 Acme. SPDX-License-Identifier: Apache-2.0")}))
        self.assertTrue(fil_beslut(gh).tillaten, fil_beslut(gh).orsak)

    def test_licensfil_i_roten_som_inte_kan_lasas_nekas(self):
        rot = [{"name": "LICENSE", "type": "file"}, {"name": "NOTICE", "type": "file"}]
        self.assertFalse(fil_beslut(FakeGitHub(lic_ok(rot=rot))).tillaten)
        gh = FakeGitHub({**lic_ok(), "/repos/acme/fastlib/contents" + Q: (500, None)})
        self.assertIn("roten", fil_beslut(gh).orsak)

    def test_licenses_mappen_i_roten(self):
        rot = [{"name": "LICENSE", "type": "file"}, {"name": "LICENSES", "type": "dir"}, {"name": "src", "type": "dir"}]
        mapp = "/repos/acme/fastlib/contents/LICENSES" + Q
        texter = {"/repos/acme/fastlib/contents/LICENSES/MIT.txt" + Q: innehall(MIT_TEXT),
                  "/repos/acme/fastlib/contents/LICENSES/Apache-2.0.txt" + Q:
                      innehall("Apache License\nVersion 2.0, January 2004\nhttp://www.apache.org/licenses/")}
        for innehallet, ok in (([{"name": "MIT.txt"}, {"name": "Apache-2.0.txt"}], True),
                               ([{"name": "MIT.txt"}, {"name": "GPL-3.0-or-later.txt"}], False),
                               ([{"name": "LicenseRef-proprietary.txt"}], False),
                               ([], False)):
            gh = FakeGitHub(lic_ok(rot=rot, extra={mapp: (200, innehallet), **texter}))
            self.assertEqual(fil_beslut(gh).tillaten, ok, innehallet)
        self.assertFalse(fil_beslut(FakeGitHub(lic_ok(rot=rot))).tillaten, "mappen kunde inte läsas")

    def test_undermapp_med_licenses_mapp_eller_namnad_licensfil_nekas(self):
        for post in ({"name": "LICENSES", "type": "dir"}, {"name": "cache.LICENSE"}, {"name": "NOTICE"},
                     {"name": "gpl-3.0.txt"}):
            gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, post]))
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, post)
            self.assertIn("egen licensfil", b.orsak)

    def test_filens_spdx_rad_provas(self):
        for rad, ok in (("# SPDX-License-Identifier: MIT", True),
                        ("// SPDX-License-Identifier: MIT OR Apache-2.0", True),
                        ("/* SPDX-License-Identifier: (MIT AND Unlicense) */", True),
                        ("# SPDX-License-Identifier: GPL-2.0-or-later", False),
                        ("# spdx-license-identifier: LGPL-3.0", False),
                        ("// SPDX-License-Identifier: MIT OR GPL-2.0", False),
                        ("// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception", False),
                        ("# SPDX-License-Identifier: BSD-3-Clause", False),
                        ("# SPDX-License-Identifier:", False)):
            gh = FakeGitHub(lic_ok(innehall="x = 1\n%s\ny = 2\n" % rad))
            self.assertEqual(fil_beslut(gh).tillaten, ok, rad)

    def test_filens_gnu_text_nekas(self):
        for t in ("GNU General Public License", "GNU Lesser General Public License",
                  "gnu affero general\n#   public license"):
            gh = FakeGitHub(lic_ok(innehall="# This file is part of X under the %s v3\n" % t))
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, t)
            self.assertIn("GNU", b.orsak)

    def test_fil_utan_base64_nekas(self):
        gh = FakeGitHub({**lic_ok(), "/repos/acme/fastlib/contents/src/fast/cache.py" + Q:
                         (200, {"type": "file", "encoding": "none", "content": ""})})
        self.assertFalse(fil_beslut(gh).tillaten)


class StandardgrenOchVendor(unittest.TestCase):
    """P2-2: commiten ska nås från standardgrenen; vendorad kod nekas."""

    def test_commiten_maste_nas_fran_standardgrenen(self):
        for status, ok in (("behind", True), ("identical", True), ("ahead", False), ("diverged", False), (None, False)):
            gh = FakeGitHub(lic_ok(jamforelse=status))
            self.assertEqual(fil_beslut(gh).tillaten, ok, status)
        self.assertIn("/repos/acme/fastlib/compare/main...%s" % SHA, gh.anrop)
        gh = FakeGitHub({**lic_ok(), "/repos/acme/fastlib/compare/main...%s" % SHA: (404, None)})
        self.assertIn("standardgrenen", fil_beslut(gh).orsak)

    def test_standardgrenen_kodas_i_sokvagen(self):
        svar = lic_ok()
        svar["/repos/acme/fastlib"] = (200, {"full_name": "acme/fastlib", "default_branch": "dev/x"})
        svar["/repos/acme/fastlib/compare/dev%%2Fx...%s" % SHA] = (200, {"status": "identical"})
        self.assertTrue(fil_beslut(FakeGitHub(svar)).tillaten)

    def test_vendorade_sokvagar_nekas_utan_anrop(self):
        for fil in ("vendor/x.py", "src/vendor/x.py", "third_party/lib/a.py", "external/a.c", "deps/a.js",
                    "web/node_modules/a/index.js", "src/Vendor/x.py"):
            gh = FakeGitHub(lic_ok())
            b = fil_beslut(gh, fil)
            self.assertFalse(b.tillaten, fil)
            self.assertEqual(gh.anrop, [], fil)
        self.assertTrue(fil_beslut(FakeGitHub(lic_ok())).tillaten)

    def test_rapportens_kalla_under_vendor_nekas(self):
        kalla = "https://github.com/acme/fastlib/blob/%s/third_party/fast/cache.py" % SHA
        ok, fel, _ = zs.validera_rapport(rapport(**{"Varifrån (Källa)": kalla}), PROJEKT)
        self.assertFalse(ok)
        self.assertTrue(any("vendor" in f for f in fel), fel)


class SkyddadeFiler(unittest.TestCase):
    """P2-3: previous_filename prövas; Zeus egna spärrar, beroenden och CI skyddas."""

    def test_skyddade_sokvagar(self):
        for f in ("requirements.txt", "requirements-dev.txt", "requirements.in", "cloud/requirements-moln.txt",
                  "scripts/auto_merge.py", "scripts/annat.sh", "contracts/installningar.json",
                  "cloud/sjalvvakt.py", "cloud/github_app.py", "cloud/sjalvbygge.py", "CODEOWNERS",
                  "docs/CODEOWNERS", ".github/CODEOWNERS", ".githooks/pre-commit", ".github/workflows/x.yml",
                  ".env", "cloud/.env.local", "cloud/nyckel.pem", "x/node_modules/y.js", "vendor/y.py",
                  "cloud/third_party/a.py", "../cloud/x.py", "", None, "a//b"):
            self.assertIsNotNone(zs.egen_grind(f), f)
        for f in ("scout/snabb-cache/cache.py", "scout/snabb-cache/test_cache.py", "tests/test_cache.py"):
            self.assertIsNone(zs.egen_grind(f), f)

    def test_sjalvvaktens_listor_lases_som_data(self):
        sys.path.insert(0, str(REPO))
        from cloud import sjalvvakt as sv
        listor = zs.sjalvvakt_listor()
        self.assertIsNotNone(listor)
        for namn in ("NEKADE_MAPPAR", "NEKADE_FILER", "NEKADE_MONSTER", "NEKADE_NAMN", "NEKADE_DELAR"):
            self.assertEqual(listor[namn], tuple(x.lower() for x in getattr(sv, namn)), namn)
        for f in sv.NEKADE_FILER:
            self.assertIsNotNone(zs.egen_grind(f), f)

    def test_utan_sjalvvaktens_lista_nekas_allt(self):
        self.assertIsNone(zs.sjalvvakt_listor(REPO / "finns-inte.py"))
        with unittest.mock.patch.object(zs, "SJALVVAKT", REPO / "finns-inte.py"):
            self.assertIsNotNone(zs.egen_grind("cloud/cache.py"))

    def test_previous_filename_provas(self):
        class GH:
            def get(self, path):
                return 200, [{"filename": "cloud/cache.py", "previous_filename": "scripts/zeus_scout.py"},
                             {"filename": "tests/test_cache.py"}]
        filer = zs._filer(GH(), "a/b", 1)
        self.assertEqual(filer, [("cloud/cache.py", None), ("scripts/zeus_scout.py", None), ("tests/test_cache.py", None)])
        ok, fel = zs.validera_pr(rapport(), "zeus-scout/snabb-cache", filer, None, PROJEKT)
        self.assertFalse(ok)
        self.assertTrue(any(f.startswith("scripts/zeus_scout.py:") for f in fel), fel)


class Omdirigering(unittest.TestCase):
    """P2-5: ingen tyst omdirigering; repot ska svara under exakt det namnet."""

    def test_full_name_maste_stamma(self):
        self.assertTrue(fil_beslut(FakeGitHub(lic_ok(full_name="ACME/FastLib"))).tillaten)
        for namn in ("acme/annat", "annan/fastlib", "", None):
            b = fil_beslut(FakeGitHub(lic_ok(full_name=namn)))
            self.assertFalse(b.tillaten, namn)
            self.assertIn("exakt det namnet", b.orsak)
        gh = FakeGitHub({**lic_ok(), "/repos/acme/fastlib": (301, None)})
        self.assertFalse(fil_beslut(gh).tillaten)

    def test_lasaren_foljer_aldrig_en_omdirigering(self):
        import http.server
        import os
        import threading
        from unittest import mock

        class H(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                if self.path.startswith("/repos/gammal"):
                    self.send_response(301)
                    self.send_header("Location", "/repos/ny/x/license")
                    self.end_headers()
                    return
                body = b'{"license": {"spdx_id": "MIT"}}'
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, *a):
                pass

        srv = http.server.HTTPServer(("127.0.0.1", 0), H)
        t = threading.Thread(target=srv.serve_forever, daemon=True)
        t.start()
        try:
            with mock.patch.dict(os.environ, {"no_proxy": "127.0.0.1,localhost", "NO_PROXY": "127.0.0.1,localhost"}):
                gh = zs.GitHubLasare(api="http://127.0.0.1:%d" % srv.server_address[1], timeout=5)
                self.assertEqual(gh.get("/repos/ny/x/license")[0], 200)
                self.assertEqual(gh.get("/repos/gammal/x/license"), (301, None))
                self.assertFalse(zs.licens("gammal", "x", SHA, gh).tillaten)
        finally:
            srv.shutdown()
            srv.server_close()


class RapportensForm(unittest.TestCase):
    """P3-2 och P3-5: dold text, länkar, okända fältnamn, exakt en källa och stegets sammanfattning."""

    def ok(self, text):
        return zs.validera_rapport(text, PROJEKT)

    def test_html_kommentar_nekas(self):
        self.assertFalse(self.ok("<!-- dold -->\n" + rapport())[0])
        self.assertFalse(self.ok(rapport(**{"Gjorda anpassningar": "Omskriven från grunden <!-- x --> med tester."}))[0])

    def test_markdownlank_nekas(self):
        ok, fel, _ = self.ok(rapport(**{"Varför": "[#412](https://github.com/Carneteg/Project-Zeus/issues/412)"}))
        self.assertFalse(ok)
        self.assertTrue(any("markdown-länk" in f for f in fel), fel)

    def test_okant_eller_falskt_faltnamn_nekas(self):
        falsk = rapport().replace("* **Licens:** MIT", "* **Licens:** MIT\n* **Lic\u0435ns:** GPL-3.0")
        ok, fel, _ = self.ok(falsk)
        self.assertFalse(ok)
        self.assertTrue(any("ASCII" in f for f in fel), fel)
        self.assertFalse(self.ok(rapport() .replace("* **Licens:** MIT", "* **Licens:** MIT\n* **Extra:** text"))[0])

    def test_exakt_en_kalla(self):
        tva = KALLA + " " + KALLA.replace("cache.py", "lru.py")
        ok, fel, _ = self.ok(rapport(**{"Varifrån (Källa)": tva}))
        self.assertFalse(ok)
        self.assertTrue(any("exakt en" in f for f in fel), fel)

    def test_rubriken_bara_en_gang(self):
        self.assertFalse(self.ok(rapport() + "\n" + zs.RUBRIK + "\n")[0])

    def test_rubrik_med_variationsvaljare_godtas(self):
        text = rapport().replace(zs.RUBRIK, zs.RUBRIK.replace("\N{LEFT-POINTING MAGNIFYING GLASS}",
                                                              "\N{LEFT-POINTING MAGNIFYING GLASS}\ufe0f"))
        ok, fel, _ = self.ok(text)
        self.assertTrue(ok, fel)

    def test_stegets_sammanfattning(self):
        import os
        import tempfile
        from unittest import mock
        with tempfile.TemporaryDirectory() as d:
            fil = os.path.join(d, "summary.md")
            with mock.patch.dict(os.environ, {"PR_BODY": rapport(**{"Målprojekt": "Okänt `projekt`"}),
                                              "PR_HEAD_REF": "zeus-scout/snabb-cache", "SUPABASE_URL": "",
                                              "GITHUB_STEP_SUMMARY": fil}):
                self.assertEqual(zs.main(["validera", "--pr", "1", "--repo", "a/b", "--utan-github"]), 1)
            ut = open(fil, encoding="utf-8").read()
        self.assertIn("avvisad", ut)
        self.assertIn("`acme/fastlib`", ut)
        self.assertIn("`%s`" % SHA, ut)
        self.assertIn("`src/fast/cache.py`", ut)
        self.assertIn("`Ok?nt projekt`", ut)
        self.assertNotIn("``", ut)
        self.assertIn("`MIT`", ut)


class Normalisering(unittest.TestCase):
    """P3-3: NFKC och formattecken före textkontrollen i scout_hinder."""

    def test_dolda_och_breda_tecken_fangas(self):
        for t in ("Zeus\u200b Scout Rapport", "Zeus Scout\u2060 Rapport", "\uff3a\uff45\uff55\uff53 Scout Rapport",
                  "ZEUS  SCOUT\nRAPPORT", "Zeus Sc­out Rapport"):
            self.assertIsNotNone(zs.scout_hinder("zeus/s-11111111-42", t), repr(t))
        for g in ("\u200bzeus-scout/x", "\uff5a\uff45\uff55\uff53-scout/x", "zeus-scout\ufeff/x"):
            self.assertIsNotNone(zs.scout_hinder(g), repr(g))
        self.assertIsNone(zs.scout_hinder("zeus/s-11111111-42", "Zeus Scouting rapporterar"))


class Workflowet(unittest.TestCase):
    """P2-4 och P3-1."""

    def setUp(self):
        self.w = (REPO / ".github" / "workflows" / "zeus-scout.yml").read_text(encoding="utf-8")

    def test_checkout_pinnad(self):
        self.assertIn("actions/checkout@11d5960a326750d5838078e36cf38b85af677262", self.w)
        self.assertNotRegex(self.w, r"uses:\s*[^@\s]+@(?![0-9a-f]{40}\b)")

    def test_rattigheter_per_jobb(self):
        self.assertRegex(self.w, r"(?m)^permissions: \{\}$")
        self.assertRegex(self.w, r"\n    permissions:\n      contents: read\n      pull-requests: read\n")

    def test_bara_egna_pr_mot_main_och_en_korning_per_pr(self):
        self.assertIn("github.event.pull_request.base.ref == 'main'", self.w)
        self.assertIn("github.event.pull_request.head.repo.full_name == github.repository", self.w)
        self.assertIn("group: zeus-scout-${{ github.event.pull_request.number }}", self.w)
        self.assertIn("cancel-in-progress: true", self.w)


class PushVagen(unittest.TestCase):
    """P2-6 och P2-7: kraven på scoutens push-väg står i skillen och i 238:s mål."""

    KRAV = ("utan workflows", "sjalvvakt", "strukturerade fält", "otillförlitlig")

    def test_skillen_har_kraven(self):
        s = (REPO / ".claude" / "skills" / "zeus-scout" / "SKILL.md").read_text(encoding="utf-8")
        for k in self.KRAV + ("ägare, repo, sha, fil, behovs-id",):
            self.assertIn(k, s)

    def test_238_malet_har_kraven(self):
        sql = (REPO / "supabase" / "migrations" / "238_zeus_scout.sql").read_text(encoding="utf-8")
        mal = sql[sql.index("insert into agent_schedules"):sql.index("'06:40'")]
        for k in self.KRAV:
            self.assertIn(k, mal)
        self.assertIn("schemats mål har kraven på push-vägen", sql)
        self.assertIn("ägare, repo, sha, fil, behovs-id", mal)


def rot_med(*poster, extra=None, **kw):
    """lic_ok med fler poster i roten (utöver LICENSE och src) och deras svar."""
    rot = [{"name": "LICENSE", "type": "file"}, {"name": "src", "type": "dir"}, *poster]
    return FakeGitHub(lic_ok(rot=rot, extra=extra or {}, **kw))


APACHE_TEXT = "Apache License\nVersion 2.0, January 2004\nhttp://www.apache.org/licenses/\n"
UNLICENSE_TEXT = ("This is free and unencumbered software released into the public domain.\n\nAnyone is free to copy, "
                  "modify, publish, use, compile, sell, or distribute this software, either in source code form or "
                  "as a compiled binary, for any purpose, commercial or non-commercial, and by any means.\n")
WTFPL_TEXT = "DO WHAT THE FUCK YOU WANT TO PUBLIC LICENSE\nVersion 2, December 2004\n"


class Vitlistan(unittest.TestCase):
    """P2-1 (andra granskningen): licensgrinden är en vitlista. Varje licensfil i roten och på vägen ska vara en
    av de fyra (GitHubs klassning eller textmatchning), manifest och REUSE-filer läses, och texten prövas mot fler
    mönster."""

    def test_textmatchningen_kanner_de_fyra(self):
        self.assertEqual(zs.licenser_i_text(MIT_TEXT), {"MIT"})
        self.assertEqual(zs.licenser_i_text(APACHE_TEXT), {"Apache-2.0"})
        self.assertEqual(zs.licenser_i_text("Licensed under the Apache License, Version 2.0 (the \"License\")"),
                         {"Apache-2.0"})
        self.assertEqual(zs.licenser_i_text(UNLICENSE_TEXT), {"Unlicense"})
        self.assertEqual(zs.licenser_i_text(WTFPL_TEXT), {"WTFPL"})
        self.assertEqual(zs.licenser_i_text("SPDX-License-Identifier: MIT OR Apache-2.0"), {"MIT", "Apache-2.0"})
        for t in ("Redistribution and use in source and binary forms, with or without modification, are permitted",
                  "Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee",
                  "Permission is hereby granted, free of charge, to any person obtaining a copy (MIT-0, utan villkoret)",
                  "Copyright 2024 Acme", ""):
            self.assertEqual(zs.licenser_i_text(t), set(), t)
        for t in (MIT_TEXT, APACHE_TEXT, UNLICENSE_TEXT, WTFPL_TEXT):
            self.assertIsNone(zs.granska_text(t), t[:30])

    def test_forbjudna_monster_i_filen(self):
        for t in ("GPLv3", "LGPL-2.1", "AGPL v3", "gpl-2", "GNU GPL", "General Public License",
                  "Mozilla Public License 2.0", "Business Source License 1.1", "licensed under the SSPL",
                  "Server Side Public License", "Commons Clause", "CC BY-NC: Attribution-NonCommercial 4.0",
                  "Copyright 2024 Acme. All rights reserved.", "proprietär kod", "Proprietary and confidential"):
            gh = FakeGitHub(lic_ok(innehall="x = 1\n# %s\n" % t))
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, t)
            self.assertIn("filen:", b.orsak, t)
        self.assertTrue(fil_beslut(FakeGitHub(lic_ok(innehall="# commercial or non-commercial use\n"))).tillaten)

    def test_rotens_klassade_licensfil_godtas_utan_textmatchning(self):
        gh = FakeGitHub(_fyll({**lic_ok(), "/repos/acme/fastlib/contents/LICENSE" + Q: innehall("Copyright 2024 Acme\n")}))
        self.assertTrue(fil_beslut(gh).tillaten, fil_beslut(gh).orsak)
        svar = _fyll({**lic_ok(), "/repos/acme/fastlib/contents/LICENSE" + Q: innehall("Copyright 2024 Acme\n")})
        svar["/repos/acme/fastlib/license" + Q] = (200, {"license": {"spdx_id": "MIT"}, "path": "LICENSE.md"})
        b = fil_beslut(FakeGitHub(svar))
        self.assertFalse(b.tillaten, "LICENSE är inte filen GitHub klassade och matchar ingen licens")
        self.assertIn("matchar ingen tillåten licens", b.orsak)

    def test_rotens_ovriga_licensfiler_textmatchas(self):
        for namn, text, ok in (("LICENSE-APACHE", APACHE_TEXT, True), ("COPYING", UNLICENSE_TEXT, True),
                               ("NOTICE", "SPDX-License-Identifier: Apache-2.0", True),
                               ("LICENSE-BSD", "Redistribution and use in source and binary forms", False),
                               ("NOTICE", "Copyright 2024 Acme", True),
                               ("LICENSE-EXTRA", MIT_TEXT + "\n\"Commons Clause\" License Condition v1.0", False),
                               ("COPYRIGHT", MIT_TEXT + "\nAll rights reserved.", True),
                               ("COPYRIGHT", "Copyright 2024 Acme. All rights reserved.", False)):
            gh = rot_med({"name": namn, "type": "file"}, extra={"%s/%s%s" % (CONTENTS, namn, Q): innehall(text)})
            b = fil_beslut(gh)
            self.assertEqual(b.tillaten, ok, (namn, b.orsak))
            if not ok:
                self.assertIn(namn, b.orsak)

    def test_undermappens_licensfil_maste_vara_vitlistad(self):
        for text, ok in ((MIT_TEXT, True), (WTFPL_TEXT, True),
                         ("Redistribution and use in source and binary forms", False),
                         ("Mozilla Public License Version 2.0", False)):
            gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "LICENSE"}],
                                   extra={CONTENTS + "/src/fast/LICENSE" + Q: innehall(text)}))
            b = fil_beslut(gh)
            self.assertEqual(b.tillaten, ok, (text[:30], b.orsak))
            if not ok:
                self.assertIn("egen licensfil", b.orsak)

    def test_readme_i_undermapp_som_namner_gpl_nekas(self):
        for text, ok in (("# fast\nSnabb cache.\n", True), ("# fast\nThis directory is GPLv2.\n", False),
                         ("Licensed under the GNU General Public License", False)):
            gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "README.md"}],
                                   extra={CONTENTS + "/src/fast/README.md" + Q: innehall(text)}))
            b = fil_beslut(gh)
            self.assertEqual(b.tillaten, ok, (text, b.orsak))
            if not ok:
                self.assertIn("README.md i en undermapp", b.orsak)
        gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, {"name": "README"}]))
        self.assertFalse(fil_beslut(gh).tillaten, "en README som inte kan läsas nekas")
        gh = rot_med({"name": "README.md", "type": "file"})
        self.assertTrue(fil_beslut(gh).tillaten, "rotens README läses inte (den jämför ofta licenser)")

    def test_manifestens_licensfalt(self):
        fall = (
            ("package.json", '{"name": "x", "license": "MIT"}', None),
            ("package.json", '{"name": "x"}', None),
            ("package.json", '{"licenses": [{"type": "MIT"}, {"type": "Apache-2.0"}]}', None),
            ("package.json", '{"license": "GPL-3.0"}', "GPL-3.0"),
            ("package.json", '{"license": "UNLICENSED"}', "UNLICENSED"),
            ("package.json", '{"license": "SEE LICENSE IN LICENSE.txt"}', "SEE"),
            ("package.json", '{"license": ', "tolkas"),
            ("composer.json", '{"license": ["MIT", "GPL-2.0-only"]}', "GPL-2.0-only"),
            ("pyproject.toml", '[project]\nname = "x"\nlicense = "MIT"\n', None),
            ("pyproject.toml", '[project]\nlicense = {text = "MIT License"}\n', None),
            ("pyproject.toml", '[project]\nlicense = {text = "GPL-3.0-or-later"}\n', "license.text"),
            ("pyproject.toml", '[project]\nclassifiers = ["License :: OSI Approved :: MIT License"]\n', None),
            ("pyproject.toml", '[project]\nclassifiers = ["License :: OSI Approved :: GNU General Public License v3 (GPLv3)"]\n',
             "klassificeraren"),
            ("pyproject.toml", '[tool.poetry]\nlicense = "BSD-3-Clause"\n', "BSD-3-Clause"),
            ("pyproject.toml", '[project]\nlicense = {file = "LICENSE"}\n', None),
            ("pyproject.toml", '[project]\nlicense = {file = "docs/LICENSE"}\n', "pekar"),
            ("pyproject.toml", "[project\n", "tolkas"),
            ("setup.cfg", "[metadata]\nname = x\nlicense = MIT\n", None),
            ("setup.cfg", "[metadata]\nlicense = BSD\n", "BSD"),
            ("setup.cfg", "[metadata]\nclassifiers =\n    License :: OSI Approved :: Mozilla Public License 2.0 (MPL 2.0)\n",
             "klassificeraren"),
            ("setup.py", 'setup(name="x", license="Apache-2.0")\n', None),
            ("setup.py", "setup(name='x', license=LICENS)\n", "enkel sträng"),
            ("setup.py", 'setup(classifiers=["License :: OSI Approved :: GNU Affero General Public License v3"])\n',
             "klassificeraren"),
            ("Cargo.toml", '[package]\nname = "x"\nlicense = "MIT OR Apache-2.0"\n', None),
            ("Cargo.toml", '[package]\nlicense = "MIT/Apache-2.0"\n', None),
            ("Cargo.toml", '[package]\nlicense = "MIT/GPL-2.0"\n', "MIT/GPL-2.0"),
            ("Cargo.toml", '[package]\nlicense.workspace = true\n', None),
            ("Cargo.toml", '[package]\nlicense-file = "LICENSE"\n', None),
            ("Cargo.toml", '[package]\nlicense-file = "../LICENSE"\n', "pekar"),
            ("x.gemspec", "Gem::Specification.new do |spec|\n  spec.license = 'MIT'\nend\n", None),
            ("x.gemspec", "Gem::Specification.new do |s|\n  s.licenses = ['MIT', 'GPL-2.0']\nend\n", "GPL-2.0"),
            ("x.gemspec", "Gem::Specification.new do |s|\n  s.license = LIC\nend\n", "enkel sträng"),
        )
        for namn, text, fel in fall:
            o = zs.manifest_fel(namn, text, ("LICENSE", "src", namn))
            if fel is None:
                self.assertIsNone(o, (namn, text))
            else:
                self.assertIsNotNone(o, (namn, text))
                self.assertIn(fel, o, (namn, text))

    def test_manifest_i_roten_och_pa_vagen(self):
        gh = rot_med({"name": "package.json", "type": "file"},
                     extra={CONTENTS + "/package.json" + Q: innehall('{"license": "MIT"}')})
        self.assertTrue(fil_beslut(gh).tillaten, fil_beslut(gh).orsak)
        gh = rot_med({"name": "package.json", "type": "file"},
                     extra={CONTENTS + "/package.json" + Q: innehall('{"license": "BUSL-1.1"}')})
        self.assertIn("package.json", fil_beslut(gh).orsak)
        gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, {"name": "pyproject.toml"}],
                               extra={CONTENTS + "/src/pyproject.toml" + Q:
                                      innehall('[project]\nlicense = "AGPL-3.0-only"\n')}))
        b = fil_beslut(gh)
        self.assertFalse(b.tillaten)
        self.assertIn("src/pyproject.toml", b.orsak)
        gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "Cargo.toml"}]))
        self.assertFalse(fil_beslut(gh).tillaten, "ett manifest som inte kan läsas nekas")

    def test_reuse_filerna(self):
        for text, ok in (('version = 1\n[[annotations]]\npath = "**"\nSPDX-License-Identifier = "MIT"\n', True),
                         ('version = 1\n[[annotations]]\npath = "src/**"\nSPDX-License-Identifier = "GPL-3.0-only"\n',
                          False),
                         ('version = 1\n[[annotations]]\nSPDX-License-Identifier = ["MIT", "LicenseRef-x"]\n', False),
                         ("version = \n", False)):
            gh = rot_med({"name": "REUSE.toml", "type": "file"}, extra={CONTENTS + "/REUSE.toml" + Q: innehall(text)})
            self.assertEqual(fil_beslut(gh).tillaten, ok, text)
        for text, ok in (("Format: x\n\nFiles: *\nCopyright: Acme\nLicense: MIT\n", True),
                         ("Files: src/*\nLicense: GPL-2.0+\n", False), ("Files: *\nLicense: Apache-2.0 OR MIT\n", True)):
            gh = rot_med({"name": ".reuse", "type": "dir"}, extra={CONTENTS + "/.reuse/dep5" + Q: innehall(text)})
            self.assertEqual(fil_beslut(gh).tillaten, ok, text)
        self.assertTrue(fil_beslut(rot_med({"name": ".reuse", "type": "dir"})).tillaten, ".reuse utan dep5")
        gh = rot_med({"name": ".reuse", "type": "dir"}, extra={CONTENTS + "/.reuse/dep5" + Q: (500, None)})
        self.assertFalse(fil_beslut(gh).tillaten)
        gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, {"name": "REUSE.toml"}],
                               extra={CONTENTS + "/src/REUSE.toml" + Q:
                                      innehall('[[annotations]]\nSPDX-License-Identifier = "SSPL-1.0"\n')}))
        self.assertFalse(fil_beslut(gh).tillaten, "REUSE.toml på vägen")


class Symlankar(unittest.TestCase):
    """P2-2 (andra granskningen): contents-API:ts path ska vara exakt den begärda; symlänkar nekas."""

    def test_filen_maste_ha_exakt_den_begarda_sokvagen(self):
        for path in ("src/real/cache.py", "src/fast/Cache.py", "", None):
            svar = lic_ok()
            svar[CONTENTS + "/src/fast/cache.py" + Q] = (200, {"type": "file", "path": path, "encoding": "base64",
                                                               "content": b64("x = 1\n")})
            b = fil_beslut(FakeGitHub(svar))
            self.assertFalse(b.tillaten, path)
            self.assertIn("inte den begärda", b.orsak)

    def test_filen_som_symlank_nekas(self):
        svar = lic_ok()
        svar[CONTENTS + "/src/fast/cache.py" + Q] = (200, {"type": "symlink", "path": "src/fast/cache.py",
                                                           "target": "../../GPL/cache.py"})
        self.assertFalse(fil_beslut(FakeGitHub(svar)).tillaten)

    def test_licensfil_i_roten_via_symlank_nekas(self):
        svar = lic_ok()
        svar[CONTENTS + "/LICENSE" + Q] = (200, {"type": "file", "path": "third_party/MIT", "encoding": "base64",
                                                 "content": b64(MIT_TEXT)})
        b = fil_beslut(FakeGitHub(svar))
        self.assertFalse(b.tillaten)
        self.assertIn("LICENSE", b.orsak)

    def test_symlank_i_mapplistningen_nekas(self):
        for typ in ("symlink", "submodule"):
            gh = rot_med({"name": "COPYING", "type": typ})
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, typ)
            self.assertIn("symlänkar", b.orsak)
            gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, {"name": "lank", "type": typ}]))
            self.assertIn("mappen src", fil_beslut(gh).orsak)
            gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py", "type": typ}]))
            self.assertFalse(fil_beslut(gh).tillaten, "själva filen som %s i listningen" % typ)

    def test_mapp_pa_vagen_som_symlank_nekas(self):
        gh = FakeGitHub(lic_ok(rot=[{"name": "LICENSE", "type": "file"}, {"name": "src", "type": "symlink"}]))
        self.assertFalse(fil_beslut(gh).tillaten)
        svar = lic_ok()
        svar[CONTENTS + "/src" + Q] = (200, {"type": "symlink", "path": "src", "target": "vendor/src"})
        self.assertIn("mappen src kunde inte läsas", fil_beslut(FakeGitHub(svar)).orsak)

    def test_listningen_ska_ha_nasta_steg_och_egna_sokvagar(self):
        gh = FakeGitHub(lic_ok(rot=[{"name": "LICENSE", "type": "file"}]))
        self.assertIn("står inte som mapp", fil_beslut(gh).orsak)
        gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py", "type": "dir"}]))
        self.assertIn("står inte som fil", fil_beslut(gh).orsak)
        gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast", "path": "annan/fast"}]))
        self.assertIn("fel sökväg", fil_beslut(gh).orsak)


class Vitlistade(unittest.TestCase):
    """P2-3 (andra granskningen): en scout-PR får bara lägga till nya filer under scout/<funktion>/; styrfilerna
    står dessutom i svartlistan."""

    GREN = "zeus-scout/snabb-cache"

    def test_bara_nya_filer_i_scoutens_katalog(self):
        for f in ("scout/snabb-cache/cache.py", "scout/snabb-cache/test_cache.py", "scout/snabb-cache/a/b.ts"):
            self.assertIsNone(zs.vitlista(f, "added", self.GREN), f)
        for f, status in (("scout/snabb-cache/cache.py", "modified"), ("scout/snabb-cache/cache.py", "renamed"),
                          ("scout/snabb-cache/cache.py", "removed"), ("scout/snabb-cache/cache.py", None),
                          ("scout/annan/cache.py", "added"), ("scout/cache.py", "added"),
                          ("cloud/cache.py", "added"), ("tests/test_cache.py", "added"),
                          ("scout/snabb-cache/.env", "added"), ("scout/snabb-cache/../../cloud/x.py", "added"),
                          ("scout/snabb-cache/c\u0430che.py", "added"), ("Scout/snabb-cache/x.py", "added")):
            self.assertIsNotNone(zs.vitlista(f, status, self.GREN), (f, status))
        self.assertIsNotNone(zs.vitlista("scout/snabb-cache/x.py", "added", "feature/x"))

    def test_styrfilerna_ar_spärrade(self):
        for f in (".github/workflows/x.yml", "scripts/x.py", "contracts/x.json", "cloud/x.py", "cloud/a/b.py",
                  "supabase/functions/zeus-dialog/x.ts", "supabase/config.toml", "supabase/migrations/1_x.sql",
                  "sites-admin/build.mjs", "package.json", "sites-admin/package.json", "package-lock.json",
                  "yarn.lock", "pnpm-lock.yaml", "Cargo.lock", "Makefile", "Dockerfile", "cloud.Dockerfile",
                  "Dockerfile.moln", "docker-compose.yml", ".devcontainer/devcontainer.json",
                  "tests/test_contracts.py", "docs/zeus/plan.md", "AGENTS.md", "CLAUDE.md", "web/AGENTS.md",
                  ".claude/settings.json", "scout/snabb-cache/.claude/x.md", "scout/snabb-cache/package.json",
                  "scout/snabb-cache/requirements.txt", "scout/snabb-cache/Makefile"):
            self.assertIsNotNone(zs.egen_grind(f), f)

    def test_validera_pr_med_status_ur_fillistan(self):
        class GH:
            def __init__(self, filer):
                self.filer = filer

            def get(self, path):
                return 200, self.filer
        ok_filer = zs._filer(GH([{"filename": "scout/snabb-cache/cache.py", "status": "added"},
                                 {"filename": "scout/snabb-cache/test_cache.py", "status": "added"}]), "a/b", 1)
        self.assertTrue(zs.validera_pr(rapport(), self.GREN, ok_filer, None, PROJEKT)[0])
        for post in ({"filename": "cloud/cache.py", "status": "added"},
                     {"filename": "scout/snabb-cache/cache.py", "status": "modified"},
                     {"filename": "scout/snabb-cache/x.py", "status": "renamed", "previous_filename": "cloud/x.py"},
                     {"filename": "Makefile", "status": "added"}):
            filer = zs._filer(GH([post]), "a/b", 1)
            ok, fel = zs.validera_pr(rapport(), self.GREN, filer, None, PROJEKT)
            self.assertFalse(ok, post)


class NormaliseringOchEnKalla(unittest.TestCase):
    """P3 (andra granskningen): NFKC och formattecken i alla textkontroller, och exakt en källa i hela PR-texten."""

    def ok(self, text):
        return zs.validera_rapport(text, PROJEKT)

    def test_filens_text_normaliseras(self):
        for t in ("\uff27\uff30\uff2c-3.0", "G\u200bPL-3.0", "General Public\u200b License",
                  "All\u00a0rights\u2060 reserved", "SPDX-License-Identifier: G\u200bPL-2.0", "\uff2e\uff4f\uff4e"
                  "Commercial"):
            gh = FakeGitHub(lic_ok(innehall="x = 1\n# %s\n" % t))
            self.assertFalse(fil_beslut(gh).tillaten, repr(t))

    def test_licensfilens_text_normaliseras(self):
        gh = rot_med({"name": "NOTICE", "type": "file"},
                     extra={CONTENTS + "/NOTICE" + Q: innehall(MIT_TEXT + "\nCommons\u200b Clause\n")})
        self.assertFalse(fil_beslut(gh).tillaten)
        gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "README.md"}],
                               extra={CONTENTS + "/src/fast/README.md" + Q: innehall("Under \uff27\uff30\uff2cv2")}))
        self.assertFalse(fil_beslut(gh).tillaten)
        self.assertIsNotNone(zs.manifest_fel("package.json", '{"license": "G\u200bPL-3.0"}'))
        self.assertIsNotNone(zs.reuse_fel("REUSE.toml", '[[annotations]]\nSPDX-License-Identifier = "G\u200bPL-3.0"\n'))

    def test_formattecken_i_rapporten_nekas(self):
        ok, fel, _ = self.ok(rapport(**{"Gjorda anpassningar": "Omskriven\u200b från grunden med egna tester."}))
        self.assertFalse(ok)
        self.assertTrue(any("formattecken" in f for f in fel), fel)
        rubrik = zs.RUBRIK.replace("Zeus ", "Zeus\u200b ")
        ok, fel, _ = self.ok(rapport().replace(zs.RUBRIK, rubrik))
        self.assertFalse(ok)
        self.assertTrue(any("rubriken" in f for f in fel), fel)

    def test_dold_andra_rubrik_raknas(self):
        dold = zs.RUBRIK.replace("Scout", "Sc\u200bout")
        ok, fel, _ = self.ok(rapport() + "\n" + dold + "\n")
        self.assertFalse(ok)
        self.assertTrue(any("mer än en gång" in f for f in fel), fel)

    def test_breda_tecken_i_kommentar_och_lank(self):
        self.assertFalse(self.ok("\uff1c!-- dold --\uff1e\n" + rapport())[0])
        ok, fel, _ = self.ok(rapport(**{"Varför": "#412 [se\uff3d\uff08https://example.com)"}))
        self.assertFalse(ok)
        self.assertTrue(any("markdown-länk" in f for f in fel), fel)

    def test_exakt_en_kalla_i_hela_texten(self):
        self.assertTrue(self.ok(rapport())[0])
        annan = "https://github.com/other/lib/blob/%s/x.py" % SHA
        for text in ("Bygger också på %s.\n\n" % annan + rapport(),
                     rapport() + "\nSe även https://raw.githubusercontent.com/other/lib/%s/x.py\n" % SHA,
                     rapport(**{"Gjorda anpassningar": "Omskriven, idén från https://git\u200bhub.com/other/lib/blob/"
                                                       "%s/x.py med egna tester." % SHA}),
                     rapport(**{"Gjorda anpassningar": "Omskriven från grunden, jämför gitlab.com/other/lib/-/x.py"}),
                     rapport(**{"Vad har hämtats": "Logiken i github.com/acme/fastlib/tree/%s/src och mer." % SHA})):
            ok, fel, _ = self.ok(text)
            self.assertFalse(ok, text[:60])
            self.assertTrue(any("exakt en källa" in f or "en källa per PR" in f for f in fel), fel)

MIT_FULL = ("MIT License\n\nCopyright (c) 2024 Acme\n\nPermission is hereby granted, free of charge, to any person obtaining a "
            "copy\nof this software and associated documentation files (the \"Software\"), to deal\nin the Software "
            "without restriction, including without limitation the rights\nto use, copy, modify, merge, publish, "
            "distribute, sublicense, and/or sell\ncopies of the Software, and to permit persons to whom the Software is"
            "\nfurnished to do so, subject to the following conditions:\n\nThe above copyright notice and this "
            "permission notice shall be included in all\ncopies or substantial portions of the Software.\n\nTHE "
            "SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR\nIMPLIED, INCLUDING BUT NOT "
            "LIMITED TO THE WARRANTIES OF MERCHANTABILITY,\nFITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO "
            "EVENT SHALL THE\nAUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER\nLIABILITY, WHETHER "
            "IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,\nOUT OF OR IN CONNECTION WITH THE SOFTWARE OR "
            "THE USE OR OTHER DEALINGS IN THE\nSOFTWARE.\n")
TILLAGG = "\nThe Software may not be used by any company with more than 10 employees.\n"
# Granskarens sondfall (fjärde granskningen, P2-1): släpptes igenom med en MIT-rot.
SONDER = ("Licensed under the Elastic License 2.0", "Use of this source code is governed by a BSD-style license",
          "License: CC BY-NC-SA 4.0", "PolyForm Non-Commercial", "Licensed under the EUPL-1.2",
          "This file is licensed under the GPL.", "AGPL licensed")
APACHE_HUVUD = ("Copyright 2020 Acme LLC\n#\n# Licensed under the Apache License, Version 2.0 (the \"License\");\n# you "
                "may not use this file except in compliance with the License.\n# You may obtain a copy of the License at"
                "\n#\n#     http://www.apache.org/licenses/LICENSE-2.0\n#\n# Unless required by applicable law or agreed "
                "to in writing, software\n# distributed under the License is distributed on an \"AS IS\" BASIS,\n# "
                "WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.\n# See the License for the "
                "specific language governing permissions and\n# limitations under the License.\n")
RUST_README = ("## License\n\nLicensed under either of\n\n * Apache License, Version 2.0, ([LICENSE-APACHE](LICENSE-APACHE)"
               " or http://www.apache.org/licenses/LICENSE-2.0)\n * MIT license ([LICENSE-MIT](LICENSE-MIT) or "
               "http://opensource.org/licenses/MIT)\n\nat your option.\n\n### Contribution\n\nUnless you explicitly "
               "state otherwise, any contribution intentionally submitted\nfor inclusion in the work by you, as defined "
               "in the Apache-2.0 license, shall be\ndual licensed as above, without any additional terms or conditions."
               "\n")


class Licensomnamnanden(unittest.TestCase):
    """P2-1 och P2-3 (fjärde granskningen): varje licensomnämnande i en källfil, en licensfil eller en README i en
    undermapp ska entydigt vara en av de fyra, annars nekas texten."""

    def test_sondfallen_i_kallfilen_nekas(self):
        for t in SONDER:
            b = fil_beslut(FakeGitHub(lic_ok(innehall="x = 1\n# %s\ny = 2\n" % t)))
            self.assertFalse(b.tillaten, t)
            self.assertIn("filen:", b.orsak, t)

    def test_sondfallen_i_readme_i_undermapp_nekas(self):
        for t in SONDER:
            gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "README.md"}],
                                   extra={CONTENTS + "/src/fast/README.md" + Q: innehall("# fast\n\n%s\n" % t)}))
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, t)
            self.assertIn("README.md i en undermapp", b.orsak, t)

    def test_gpl_regexen(self):
        for t in ("the GPL.", "AGPL licensed", "LGPL", "GPLv3", "GPL-2.0", "under GPL, see", "AGPL"):
            self.assertIsNotNone(zs.granska_text("x\n# %s\n" % t), t)
        for t in ("gplot(x)", "import gpl_util", "LGPLOT"):
            self.assertIsNone(zs.granska_text(t), t)

    def test_entydiga_omnamnanden_godtas(self):
        for t in ("Licensed under the MIT License.", "# License: MIT", "/** @license MIT */", "MIT licensed.",
                  "Licensed under the Apache License, Version 2.0", "Licensed under the Unlicense.",
                  "License: MIT OR Apache-2.0", "Released under the WTFPL.", APACHE_HUVUD, RUST_README,
                  "Use of this source code is governed by the MIT license."):
            self.assertIsNone(zs.granska_text(t), t)
            self.assertTrue(fil_beslut(FakeGitHub(lic_ok(innehall=t))).tillaten, t)

    def test_tvetydiga_omnamnanden_nekas(self):
        for t in ("Licensed under the Foo License or MIT.", "MIT-style license", "Licensed under MIT-0.",
                  "Licensed under the Apache License 1.1", "License: proprietary", "License: BSD-3-Clause",
                  "Licensed under the ISC license.", "Apache licensed", "Licensed under GPL-2.0-or-later",
                  "Licensed under the Apache-2.0 WITH LLVM-exception", "Licensed under a commercial license.",
                  "License: see LICENSE", "UNLICENSED", "Creative Commons Attribution 4.0", "CC0 1.0",
                  "Licensed under the Business Source License", "SSPL", "Commons Clause", "Elastic License 2.0",
                  "Mozilla Public License"):
            self.assertIsNotNone(zs.granska_text("x = 1\n# %s\n" % t), t)

    def test_all_rights_reserved_med_och_utan_licens(self):
        ms = "// Copyright (c) Microsoft Corporation. All rights reserved.\n// Licensed under the MIT License.\n"
        self.assertIsNone(zs.granska_text(ms))
        self.assertTrue(fil_beslut(FakeGitHub(lic_ok(innehall=ms + "x = 1\n"))).tillaten)
        self.assertIsNone(zs.granska_text(MIT_FULL + "All rights reserved.\n"))
        for t in ("// Copyright (c) Microsoft Corporation. All rights reserved.\n",
                  "Copyright 2024 Acme. All rights reserved. Licensed under the Acme License.\n",
                  "All rights reserved.\n"):
            self.assertIsNotNone(zs.granska_text(t), t)

    def test_mallarnas_fulla_text_godtas(self):
        for spdx, text in zs.MALLAR.items():
            self.assertIsNone(zs.granska_text(text), spdx)
            self.assertEqual(zs.licenser_i_text(text), {spdx}, spdx)
            self.assertEqual(zs.mallrest(text, {spdx}), [], spdx)


class Tillaggsvillkor(unittest.TestCase):
    """P2-2 (fjärde granskningen): en licensfil med mallens text och tilläggsvillkor nekas."""

    def test_mit_med_tillagg_i_undermapp_nekas(self):
        for text, ok in ((MIT_FULL, True), (MIT_FULL + TILLAGG, False), (TILLAGG + MIT_FULL, False)):
            gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "LICENSE"}],
                                   extra={CONTENTS + "/src/fast/LICENSE" + Q: innehall(text)}))
            b = fil_beslut(gh)
            self.assertEqual(b.tillaten, ok, b.orsak)
            if not ok:
                self.assertIn("utöver licensmallen", b.orsak)

    def test_license_extra_i_roten_nekas(self):
        for namn in ("LICENSE-EXTRA", "LICENSE-MIT", "COPYING"):
            gh = rot_med({"name": namn, "type": "file"}, extra={"%s/%s%s" % (CONTENTS, namn, Q): innehall(MIT_FULL + TILLAGG)})
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, namn)
            self.assertIn(namn, b.orsak)

    def test_rotens_klassade_licensfil_med_tillagg_nekas(self):
        svar = lic_ok()
        svar[CONTENTS + "/LICENSE" + Q] = innehall(MIT_FULL + TILLAGG)
        self.assertFalse(fil_beslut(FakeGitHub(_fyll(svar))).tillaten)
        svar[CONTENTS + "/LICENSE" + Q] = innehall(MIT_FULL)
        self.assertTrue(fil_beslut(FakeGitHub(_fyll(svar))).tillaten)

    def test_apache_med_tillagg_nekas(self):
        apache = zs.MALLAR["Apache-2.0"].replace("[yyyy] [name of copyright owner]", "2024 Acme Inc.")
        for text, ok in ((apache, True), (apache + TILLAGG, False)):
            svar = lic_ok()
            svar["/repos/acme/fastlib/license" + Q] = (200, {"license": {"spdx_id": "Apache-2.0"}, "path": "LICENSE"})
            svar[CONTENTS + "/LICENSE" + Q] = innehall(text)
            b = zs.licens_for_fil("acme", "fastlib", SHA, "src/fast/cache.py", FakeGitHub(_fyll(svar)))
            self.assertEqual(b.tillaten, ok, b.orsak)

    def test_liten_rest_godtas(self):
        for text in (MIT_FULL.replace("MIT License", "The MIT License (MIT)"),
                     MIT_FULL.replace("Copyright (c) 2024 Acme", "Copyright (c) 2024 Acme Inc. All rights reserved."),
                     "SPDX-License-Identifier: MIT\n" + MIT_FULL, MIT_FULL.replace("\n", "\r\n")):
            self.assertEqual(zs.mallrest(text, {"MIT"}), [], text[:40])
            self.assertIsNone(zs._licensfil_fel(text, {"MIT"}), text[:40])
        self.assertTrue(zs.mallrest(MIT_FULL + TILLAGG, {"MIT"}))
        lang = MIT_FULL.replace("Copyright (c) 2024 Acme", "Copyright (c) 2024 Acme, not for use by any company with "
                                                           "more than ten employees")
        self.assertTrue(zs.mallrest(lang, {"MIT"}), "villkor på copyright-raden")


NOTICE_TEXT = "Fastlib\nCopyright 2019-2024 Acme Inc.\n\nThis product includes software developed at Acme.\n"


class ApacheNotice(unittest.TestCase):
    """Falskt nekande (fjärde granskningen): en Apache NOTICE prövas mot svartlistan, kräver ingen licenstext, och
    rapportens Gjorda anpassningar ska återge attributionen."""

    def gh(self, text=NOTICE_TEXT, mapp=False):
        if mapp:
            return FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "NOTICE"}],
                                     extra={CONTENTS + "/src/fast/NOTICE" + Q: innehall(text)}))
        return rot_med({"name": "NOTICE", "type": "file"}, extra={CONTENTS + "/NOTICE" + Q: innehall(text)})

    def test_notice_godtas_och_attributionen_foljer_med(self):
        for mapp in (False, True):
            b = fil_beslut(self.gh(mapp=mapp))
            self.assertTrue(b.tillaten, b.orsak)
            self.assertEqual([r for _, r in b.notiser], [("Copyright 2019-2024 Acme Inc.",)])

    def test_notice_med_forbjuden_text_nekas(self):
        for t in ("This product includes GPLv2 code.", "Licensed under the Elastic License 2.0"):
            b = fil_beslut(self.gh(NOTICE_TEXT + t))
            self.assertFalse(b.tillaten, t)
            self.assertIn("NOTICE", b.orsak)

    def test_rapporten_ska_aterge_attributionen(self):
        gren, filer = "zeus-scout/snabb-cache", [("scout/snabb-cache/cache.py", "added")]
        ok, fel = zs.validera_pr(rapport(), gren, filer, self.gh(), PROJEKT)
        self.assertFalse(ok)
        self.assertTrue(any("NOTICE" in f and "Gjorda anpassningar" in f for f in fel), fel)
        med = rapport(**{"Gjorda anpassningar": "Omskriven med egna tester. Attribution enligt NOTICE: Copyright "
                                                "2019-2024 Acme Inc."})
        ok, fel = zs.validera_pr(med, gren, filer, self.gh(), PROJEKT)
        self.assertTrue(ok, fel)


class Granskning4P3(unittest.TestCase):
    """P3 (fjärde granskningen): fler licensfilnamn och manifest, NUL och ogiltig UTF-8, undermoduler i listningen
    och filägen i scout-PR:en."""

    def test_fler_licensfilnamn(self):
        for n in ("MIT-LICENSE", "mit-license.txt", "EULA", "EULA.txt", "PATENTS", "PATENTS.md", "TERMS",
                  "TERMS-OF-USE.md", "terms.txt", "my_license"):
            self.assertTrue(zs.LICENSFIL.match(n), n)
        for n in ("terms.py", "eula.py", "terms_test.py", "check-license.sh", "patents.js", "cache.py"):
            self.assertFalse(zs.LICENSFIL.match(n), n)
        for n in ("PATENTS", "EULA.txt"):
            gh = rot_med({"name": n, "type": "file"}, extra={"%s/%s%s" % (CONTENTS, n, Q): innehall("Acme grants...")})
            self.assertFalse(fil_beslut(gh).tillaten, n)

    def test_fler_manifest(self):
        fall = (
            ("pom.xml", "<project><licenses><license><name>MIT License</name></license></licenses></project>", None),
            ("pom.xml", "<project><licenses><license><name>The Apache Software License, Version 2.0</name>"
                        "<url>x</url></license></licenses></project>", None),
            ("pom.xml", "<project><licenses><license><name>GNU GPL v3</name></license></licenses></project>", "GNU"),
            ("pom.xml", "<project><licenses><license><url>x</url></license></licenses></project>", "name"),
            ("pom.xml", "<!DOCTYPE x [<!ENTITY a 'MIT'>]><project/>", "DOCTYPE"),
            ("x.podspec", "Pod::Spec.new do |s|\n  s.license = 'MIT'\nend\n", None),
            ("x.podspec", "Pod::Spec.new do |s|\n  s.license = { :type => 'MIT', :file => 'LICENSE' }\nend\n", None),
            ("x.podspec", "Pod::Spec.new do |s|\n  s.license = { :type => 'BSD' }\nend\n", "BSD"),
            ("x.podspec", "Pod::Spec.new do |s|\n  s.license = LIC\nend\n", "enkel"),
            ("x.nuspec", '<package><metadata><license type="expression">MIT</license></metadata></package>', None),
            ("x.nuspec", '<package><metadata><license type="expression">GPL-3.0-only</license></metadata></package>',
             "GPL-3.0-only"),
            ("x.nuspec", "<package><metadata><licenseUrl>https://x</licenseUrl></metadata></package>", "licenseUrl"),
            ("x.nuspec", '<package><metadata><license type="file">LICENSE</license></metadata></package>', None),
            ("DESCRIPTION", "Package: x\nLicense: MIT + file LICENSE\n", None),
            ("DESCRIPTION", "Package: x\nLicense: GPL-3\n", "GPL-3"),
            ("x.cabal", "name: x\nlicense: MIT\nlicense-file: LICENSE\n", None),
            ("x.cabal", "name: x\nlicense: BSD3\n", "BSD3"),
            ("mix.exs", 'defp package do\n  [licenses: ["Apache-2.0"]]\nend\n', None),
            ("mix.exs", 'defp package do\n  [licenses: ["EPL-2.0"]]\nend\n', "EPL-2.0"),
            ("mix.exs", "defp package do\n  [licenses: @lic]\nend\n", "enkel"),
            ("jsr.json", '{"name": "@a/x", "license": "MIT"}', None),
            ("jsr.json", '{"name": "@a/x", "license": "BUSL-1.1"}', "BUSL-1.1"),
        )
        for namn, text, fel in fall:
            self.assertTrue(zs.MANIFEST.match(namn), namn)
            o = zs.manifest_fel(namn, text, ("LICENSE", "src", namn))
            if fel is None:
                self.assertIsNone(o, (namn, text))
            else:
                self.assertIsNotNone(o, (namn, text))
                self.assertIn(fel, o, (namn, text))
        gh = FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, {"name": "pom.xml"}],
                               extra={CONTENTS + "/src/pom.xml" + Q: innehall(
                                   "<project><licenses><license><name>AGPL-3.0</name></license></licenses></project>")}))
        self.assertIn("src/pom.xml", fil_beslut(gh).orsak)

    def test_nul_och_ogiltig_utf8_nekas(self):
        import base64
        for raa in (MIT_FULL.encode() + b"\x00", MIT_FULL.encode() + b"\xff\xfe", b"\xc3\x28"):
            for nyckel in (CONTENTS + "/LICENSE" + Q, CONTENTS + "/src/fast/cache.py" + Q):
                svar = lic_ok()
                svar[nyckel] = (200, {"type": "file", "path": nyckel[len(CONTENTS) + 1:-len(Q)], "encoding": "base64",
                                      "content": base64.b64encode(raa).decode()})
                b = fil_beslut(FakeGitHub(svar))
                self.assertFalse(b.tillaten, (nyckel, raa[-3:]))
                self.assertIn("UTF-8", b.orsak)

    def test_undermodul_i_listningen_nekas(self):
        for post in ({"name": "lib", "type": "file", "size": 0, "download_url": None,
                      "git_url": "https://api.github.com/repos/acme/lib/git/trees/" + SHA},
                     {"name": "lib", "type": "file", "git_url": "https://api.github.com/repos/acme/x/git/trees/" + SHA},
                     {"name": "lib", "type": "file", "size": 0, "download_url": None}):
            for gh in (rot_med(post), FakeGitHub(lic_ok(mapp_src=[{"name": "fast"}, post]))):
                b = fil_beslut(gh)
                self.assertFalse(b.tillaten, post)
                self.assertIn("undermodul", b.orsak)
        tom = {"name": "tom.txt", "type": "file", "size": 0, "download_url": "https://raw/x",
               "git_url": "https://api.github.com/repos/acme/fastlib/git/blobs/" + SHA}
        self.assertTrue(fil_beslut(rot_med(tom)).tillaten)

    def test_fillagen_i_scout_pr(self):
        gren = "zeus-scout/snabb-cache"
        filer = [("scout/snabb-cache/cache.py", "added"), ("scout/snabb-cache/run.sh", "added")]
        for lagen, ok in (({"scout/snabb-cache/cache.py": "100644", "scout/snabb-cache/run.sh": "100755"}, True),
                          ({"scout/snabb-cache/cache.py": "100644", "scout/snabb-cache/run.sh": "120000"}, False),
                          ({"scout/snabb-cache/cache.py": "160000", "scout/snabb-cache/run.sh": "100644"}, False),
                          ({"scout/snabb-cache/cache.py": "100644"}, False)):
            ok2, fel = zs.validera_pr(rapport(), gren, filer, None, PROJEKT, lagen=lagen)
            self.assertEqual(ok2, ok, (lagen, fel))
            if not ok:
                self.assertTrue(any("filläge" in f for f in fel), fel)

    def test_lagen_lases_ur_git_trees(self):
        rot, scout = "a" * 40, "b" * 40
        gh = FakeGitHub({
            "/repos/o/r/git/trees/" + rot: (200, {"truncated": False, "tree": [
                {"path": "scout", "type": "tree", "sha": scout, "mode": "040000"},
                {"path": "README.md", "type": "blob", "sha": "c" * 40, "mode": "100644"}]}),
            "/repos/o/r/git/trees/%s?recursive=1" % scout: (200, {"truncated": False, "tree": [
                {"path": "snabb-cache", "type": "tree", "mode": "040000", "sha": "d" * 40},
                {"path": "snabb-cache/cache.py", "type": "blob", "mode": "100644", "sha": "e" * 40},
                {"path": "snabb-cache/lank", "type": "blob", "mode": "120000", "sha": "f" * 40},
                {"path": "snabb-cache/mod", "type": "commit", "mode": "160000", "sha": "0" * 40}]})})
        self.assertEqual(zs.scout_lagen(gh, "o/r", rot), {"scout/snabb-cache/cache.py": "100644",
                                                          "scout/snabb-cache/lank": "120000",
                                                          "scout/snabb-cache/mod": "160000"})
        self.assertIsNone(zs.scout_lagen(FakeGitHub(), "o/r", rot))
        self.assertIsNone(zs.scout_lagen(gh, "o/r", "main"))
        trunk = FakeGitHub({**gh.svar, "/repos/o/r/git/trees/%s?recursive=1" % scout: (200, {"truncated": True,
                                                                                              "tree": []})})
        self.assertIsNone(zs.scout_lagen(trunk, "o/r", rot))

    def test_cli_laser_lagen_och_nekar_symlank(self):
        import os
        from unittest import mock
        head, scout = "a" * 40, "b" * 40
        svar = {**lic_ok(),
                "/repos/o/r/pulls/5/files?per_page=100&page=1": (200, [{"filename": "scout/snabb-cache/cache.py",
                                                                         "status": "added"}]),
                "/repos/o/r/pulls/5": (200, {"head": {"sha": head}}),
                "/repos/o/r/git/trees/" + head: (200, {"tree": [{"path": "scout", "type": "tree", "sha": scout}]})}
        for mode, kod in (("100644", 0), ("120000", 1)):
            svar["/repos/o/r/git/trees/%s?recursive=1" % scout] = (200, {"tree": [
                {"path": "snabb-cache/cache.py", "type": "blob", "mode": mode}]})
            gh = FakeGitHub(svar)
            with mock.patch.object(zs, "GitHubLasare", lambda *a, **k: gh), \
                    mock.patch.dict(os.environ, {"PR_BODY": rapport(), "PR_HEAD_REF": "zeus-scout/snabb-cache",
                                                 "SUPABASE_URL": "", "GITHUB_STEP_SUMMARY": ""}):
                self.assertEqual(zs.main(["validera", "--pr", "5", "--repo", "o/r"]), kod, mode)


# Omnämnanden som bara omnämnandeprovet fångar (inget förbjudet namn i dem).
BARA_OMNAMNANDE = ("Licensed under the Acme Community License.", "License: Acme-1.0", "Licensed under the ISC license.",
                   "MIT-style license", "Apache licensed", "@license Acme-1.0")


class Mutationer(unittest.TestCase):
    """Mutationsprov: varje ny kontroll bär sina sondfall. Stängs den av släpps sondfallen igenom."""

    def test_omnamnandena_nekas(self):
        for t in BARA_OMNAMNANDE:
            self.assertIsNotNone(zs.granska_text("# %s\n" % t), t)

    def test_utan_omnamnandena_slapps_de_igenom(self):
        with unittest.mock.patch.object(zs, "OMNAMNANDE", ()), unittest.mock.patch.object(zs, "LICENS_RAD",
                                                                                          re.compile(r"(?!)")):
            for t in BARA_OMNAMNANDE:
                self.assertIsNone(zs.granska_text("# %s\n" % t), t)

    def test_utan_entydighetsprovet_slapps_de_igenom(self):
        with unittest.mock.patch.object(zs, "_entydig", lambda f: True):
            for t in BARA_OMNAMNANDE:
                self.assertIsNone(zs.granska_text("# %s\n" % t), t)

    def test_utan_de_nya_namnen_slapps_sonderna_igenom(self):
        gamla = tuple(x for x in zs.FORBJUDEN_TEXT if x[1] in ("GNU GPL (GPL-familjen)", "NonCommercial"))
        with unittest.mock.patch.object(zs, "FORBJUDEN_TEXT", gamla), \
                unittest.mock.patch.object(zs, "OMNAMNANDE", ()), \
                unittest.mock.patch.object(zs, "LICENS_RAD", re.compile(r"(?!)")):
            self.assertTrue(all(zs.granska_text("# %s\n" % t) is None for t in SONDER))

    def test_utan_mallresten_slapps_tillagget_igenom(self):
        gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "LICENSE"}],
                               extra={CONTENTS + "/src/fast/LICENSE" + Q: innehall(MIT_FULL + TILLAGG)}))
        with unittest.mock.patch.object(zs, "mallrest", lambda text, licenser: []):
            self.assertTrue(fil_beslut(gh).tillaten)
        self.assertFalse(fil_beslut(gh).tillaten)

    def test_utan_attributionskravet_godtas_rapporten(self):
        gh = rot_med({"name": "NOTICE", "type": "file"}, extra={CONTENTS + "/NOTICE" + Q: innehall(NOTICE_TEXT)})
        args = (rapport(), "zeus-scout/snabb-cache", [("scout/snabb-cache/cache.py", "added")], gh, PROJEKT)
        self.assertFalse(zs.validera_pr(*args)[0])
        with unittest.mock.patch.object(zs, "notis_rader", lambda text: ()):
            self.assertTrue(zs.validera_pr(*args)[0])

    def test_all_rights_reserved_utan_licens(self):
        self.assertIsNotNone(zs.granska_text("All rights reserved.\n"))
        with unittest.mock.patch.object(zs, "ALLA_RATTIGHETER", re.compile(r"(?!)")):
            self.assertIsNone(zs.granska_text("All rights reserved.\n"))


def checkout_steg(w):
    """Blocket för checkout-steget i workflowet: från uses-raden till nästa steg."""
    m = re.search(r"(?m)^      - uses: actions/checkout@[0-9a-f]{40}\n(?:        .*\n)*", w)
    return m[0] if m else ""


WF_IF = ("    if: >-\n"
         "      github.event.pull_request.head.repo.full_name == github.repository\n"
         "      && (startsWith(github.event.pull_request.head.ref, 'zeus-scout/')\n"
         "          || contains(github.event.pull_request.body, 'Zeus Scout Rapport'))\n"
         "      && github.event.pull_request.base.ref == 'main'\n")


def workflow_fel(w):
    """Orsakerna till att workflowet inte håller (tom lista: det håller)."""
    fel = []
    steg = checkout_steg(w)
    if "actions/checkout@11d5960a326750d5838078e36cf38b85af677262" not in steg:
        fel.append("checkout är inte pinnad")
    if not re.search(r"(?m)^          persist-credentials: false$", steg):
        fel.append("checkout saknar persist-credentials: false")
    if WF_IF not in w or len(re.findall(r"(?m)^\s*if:", w)) != 1:
        fel.append("jobbets if: är inte exakt den väntade")
    return fel


class Granskning5(unittest.TestCase):
    """Qodos granskning (kommentar 6679042439): ett prov per fynd."""

    def setUp(self):
        self.w = (REPO / ".github" / "workflows" / "zeus-scout.yml").read_text(encoding="utf-8")

    # Fynd 1: persist-credentials och den exakta if:-raden.
    def test_workflowet_haller(self):
        self.assertEqual(workflow_fel(self.w), [])

    def test_utan_persist_credentials_fallerar_provet(self):
        utan = self.w.replace("          persist-credentials: false\n", "")
        self.assertNotEqual(utan, self.w)
        self.assertIn("checkout saknar persist-credentials: false", workflow_fel(utan))
        flyttad = utan.replace("PR_NUMBER: ${{", "persist-credentials: false\n          PR_NUMBER: ${{")
        self.assertIn("checkout saknar persist-credentials: false", workflow_fel(flyttad), "fel block")
        sant = self.w.replace("persist-credentials: false", "persist-credentials: true")
        self.assertIn("checkout saknar persist-credentials: false", workflow_fel(sant))

    def test_andrad_if_fallerar_provet(self):
        for gammal, ny in (("github.event.pull_request.base.ref == 'main'", "true"),
                           ("head.repo.full_name == github.repository", "head.repo.fork == false"),
                           ("      && github.event.pull_request.base.ref == 'main'\n",
                            "      || github.event.pull_request.base.ref == 'main'\n")):
            self.assertIn("jobbets if: är inte exakt den väntade", workflow_fel(self.w.replace(gammal, ny)), ny)

    # Fynd 9: en PR med scoutrapporten på en annan gren körs också (och avvisas av grenkravet i validera_pr).
    def test_rapport_pa_annan_gren_valideras(self):
        self.assertIn("contains(github.event.pull_request.body, 'Zeus Scout Rapport')", self.w)
        ok, fel = zs.validera_pr(rapport(), "feature/x", [("scout/x/a.py", "added")], None, PROJEKT)
        self.assertFalse(ok)
        self.assertTrue(any("zeus-scout/<funktion>" in f for f in fel), fel)

    # Fynd 2: en NOTICE med begränsningar är ingen attribution.
    def test_notice_med_begransning_nekas(self):
        for tillagg in ("Redistribution requires prior written permission from Acme Inc.",
                        "Not for commercial use.", "Ask Acme before sharing this code.",
                        "Copyright 2024 Acme Inc, no redistribution without permission"):
            text = NOTICE_TEXT + "\n" + tillagg + "\n"
            for mapp in (False, True):
                b = fil_beslut(ApacheNotice.gh(None, text, mapp))
                self.assertFalse(b.tillaten, (tillagg, mapp))
                self.assertIn("NOTICE", b.orsak)
        # Fullständig rapport med attributionen räddar den inte.
        text = NOTICE_TEXT + "\nRedistribution requires prior permission.\n"
        med = rapport(**{"Gjorda anpassningar": "Omskriven med egna tester. Attribution enligt NOTICE: Copyright "
                                                "2019-2024 Acme Inc."})
        ok, fel = zs.validera_pr(med, "zeus-scout/snabb-cache", [("scout/snabb-cache/cache.py", "added")],
                                 ApacheNotice.gh(None, text), PROJEKT)
        self.assertFalse(ok, fel)

    def test_vanliga_notice_godtas(self):
        for text in (NOTICE_TEXT,
                     "fastlib\nCopyright 2019-2024 Acme Inc.\n\nThis product includes software developed at\n"
                     "Acme Inc. (https://acme.example/).\n",
                     "Copyright 2019 Acme Inc.\nCopyright 2020 Beta AB\n"):
            b = fil_beslut(ApacheNotice.gh(None, text))
            self.assertTrue(b.tillaten, (text, b.orsak))

    # Fynd 3: ingen rest utöver mallen, oavsett längd.
    def test_kort_tillagg_i_licensfilen_nekas(self):
        for tillagg in ("\nNo commercial use\n", "\nNo commercial use.\n", "\nNot for resale\n", "\nNo military use\n"):
            for namn in ("LICENSE-EXTRA", "LICENSE-MIT"):
                gh = rot_med({"name": namn, "type": "file"},
                             extra={"%s/%s%s" % (CONTENTS, namn, Q): innehall(MIT_FULL + tillagg)})
                self.assertFalse(fil_beslut(gh).tillaten, (namn, tillagg))
            svar = lic_ok()
            svar[CONTENTS + "/LICENSE" + Q] = innehall(MIT_FULL + tillagg)
            self.assertFalse(fil_beslut(FakeGitHub(_fyll(svar))).tillaten, tillagg)

    def test_villkor_pa_copyright_raden_nekas(self):
        for rad in ("Copyright (c) 2024 Acme, no commercial use", "Copyright (c) 2024 Acme not for resale",
                    "Copyright (c) 2024 Acme. Personal use only."):
            text = MIT_FULL.replace("Copyright (c) 2024 Acme", rad)
            self.assertNotEqual(text, MIT_FULL)
            self.assertTrue(zs.mallrest(text, {"MIT"}), rad)
            self.assertIsNotNone(zs._licensfil_fel(text, {"MIT"}), rad)

    # Fynd 5: attributionen ska stå ordagrant (bara blanksteg får skilja).
    def test_attributionen_ordagrant(self):
        gren, filer = "zeus-scout/snabb-cache", [("scout/snabb-cache/cache.py", "added")]
        for andrad in ("copyright 2019-2024 acme inc.", "Copyright 2019-2024 ACME Inc.", "Copyright 2019-2024 Acme_Inc."):
            med = rapport(**{"Gjorda anpassningar": "Omskriven med egna tester. Attribution enligt NOTICE: " + andrad})
            ok, fel = zs.validera_pr(med, gren, filer, ApacheNotice.gh(None), PROJEKT)
            self.assertFalse(ok, andrad)
        med = rapport(**{"Gjorda anpassningar": "Omskriven med egna tester. Attribution enligt NOTICE: Copyright  "
                                                "2019-2024   Acme Inc."})
        self.assertTrue(zs.validera_pr(med, gren, filer, ApacheNotice.gh(None), PROJEKT)[0])

    # Fynd 6: en listning med 1 000 poster kan vara avkortad och nekas.
    def test_avkortad_listning_nekas(self):
        manga = [{"name": "f%04d.py" % i, "type": "file"} for i in range(998)]
        for mapp in ("rot", "fast"):
            if mapp == "rot":
                gh = FakeGitHub(lic_ok(rot=[{"name": "LICENSE", "type": "file"}, {"name": "src", "type": "dir"}]
                                       + manga))
            else:
                gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "x.py"}] + manga))
            b = fil_beslut(gh)
            self.assertFalse(b.tillaten, mapp)
            self.assertIn("avkortad", b.orsak)
        gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}] + manga))       # 999 poster: hel
        self.assertTrue(fil_beslut(gh).tillaten)

    # Fynd 8: en bortkommenterad tilldelning i setup.py räknas inte.
    def test_setup_py_kommentarer(self):
        ok = 'from setuptools import setup\n# license = get_license()\nsetup(name="x", license="MIT")  # license=?\n'
        self.assertIsNone(zs.manifest_fel("setup.py", ok))
        for fel in ('setup(name="x", license=get_license())\n', 'setup(license="MIT")\nsetup(license=x)\n',
                    'setup(license="GPL-3.0")  # license="MIT"\n', 'setup(license="MIT"\n',
                    'x = """\nsetup(license="MIT")\n'):
            self.assertIsNotNone(zs.manifest_fel("setup.py", fel), fel)

    def test_mutationer(self):
        """Stängs de nya kontrollerna av släpps sondfallen igenom."""
        text = NOTICE_TEXT + "\nRedistribution requires prior written permission from Acme Inc.\n"
        with unittest.mock.patch.object(zs, "notis_fel", lambda text, repo: None):
            self.assertTrue(fil_beslut(ApacheNotice.gh(None, text)).tillaten)
        manga = [{"name": "f%04d.py" % i, "type": "file"} for i in range(998)]
        gh = FakeGitHub(lic_ok(mapp_fast=[{"name": "cache.py"}, {"name": "x.py"}] + manga))
        with unittest.mock.patch.object(zs, "MAX_LISTNING", 10 ** 6):
            self.assertTrue(fil_beslut(gh).tillaten)
        rad = MIT_FULL.replace("Copyright (c) 2024 Acme", "Copyright (c) 2024 Acme, no commercial use")
        with unittest.mock.patch.object(zs, "BEGRANSNING", re.compile(r"(?!)")):
            self.assertEqual(zs.mallrest(rad, {"MIT"}), [])

    # Fynd 7: skillen säger att en scout-PR aldrig ändrar registret.
    def test_skillen_andrar_aldrig_registret(self):
        s = (REPO / ".claude" / "skills" / "zeus-scout" / "SKILL.md").read_text(encoding="utf-8")
        self.assertNotIn("Följ `repo-aterbruk` för registret", s)
        self.assertIn("En scout-PR ändrar aldrig `third_party/references/registry.json`", s)
        self.assertIsNotNone(zs.vitlista("third_party/references/registry.json", "modified", "zeus-scout/x-y"))


if __name__ == "__main__":
    unittest.main()

