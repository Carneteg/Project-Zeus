"""221: agentaktiviteten rapporterar byggagenternas PR:er (mappning, fönster, fel och workflowet).

304: därefter de väntande driftinstallationerna (STATUS.json och DRIFT_JA.json till zeus_drift_vantar_rapportera)."""
import datetime as dt
import importlib.util
import io
import hashlib
import json
import re
import tempfile
import unittest
import urllib.error
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest import mock

import sys  # noqa: E402
sys.path.insert(0, str(Path(__file__).resolve().parent))
import forkvakt  # noqa: E402

REPO = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("agent_aktivitet", REPO / "scripts" / "agent_aktivitet.py")
v = importlib.util.module_from_spec(spec)
spec.loader.exec_module(v)

NYCKEL = "hemlig-service-nyckel-221"
GH = "https://api.github.com/repos/Carneteg/Project-Zeus"
RPC = "https://zeus.example/rest/v1/rpc/zeus_agent_pr_rapportera"
RPC_DRIFT = "https://zeus.example/rest/v1/rpc/zeus_drift_vantar_rapportera"
RPC_KLAR = "https://zeus.example/rest/v1/rpc/zeus_agent_pr_rapport_klar"
LAGRADE = ("https://zeus.example/rest/v1/zeus_agent_pr?select=pr_nummer&tillstand=in.(oppen,utkast)"
           "&order=pr_nummer&limit=1000")
FRAGOR = ("https://zeus.example/rest/v1/zeus_agarbeslut?select=id,migration,status,svar,svar_av,fragat_av,detaljer"
          "&typ=eq.drift_migration&order=skapad_at.desc&limit=500")
FRAGA = "https://zeus.example/rest/v1/zeus_agarbeslut"
VERKSTALL = "https://zeus.example/rest/v1/rpc/zeus_agarbeslut_verkstall"
NU = dt.datetime(2026, 11, 5, 12, 0, tzinfo=dt.timezone.utc)


def lista(sida=1):
    return GH + "/pulls?state=all&sort=updated&direction=desc&per_page=100&page=%d" % sida


class Svar:
    def __init__(self, status, body):
        self.status, self._raw = status, json.dumps(body).encode("utf-8")

    def read(self):
        return self._raw

    def __enter__(self):
        return self

    def __exit__(self, *a):
        return False


class FalskHttp:
    def __init__(self, svar):
        self.svar, self.anrop = svar, []

    def __call__(self, req, timeout=None):
        body = json.loads(req.data) if req.data else None
        self.anrop.append((req.get_method(), req.full_url, dict(req.header_items()), body))
        status, data = self.svar[(req.get_method(), req.full_url)]
        if isinstance(status, list):  # en följd av svar, ett per anrop
            status, data = status.pop(0)
        if status >= 400:
            raise urllib.error.HTTPError(req.full_url, status, "fel", {}, io.BytesIO(json.dumps(data).encode()))
        return Svar(status, data)


def pr(nr, gren, uppd="2026-11-05T11:00:00Z", state="open", draft=False, merged_at=None, sha=None):
    return {"number": nr, "title": "PR %d" % nr, "state": state, "draft": draft, "merged_at": merged_at,
            "created_at": "2026-11-04T10:00:00Z", "updated_at": uppd,
            "head": {"ref": gren, "sha": sha or ("%040x" % nr)}}


def kor(svar, rot=None):
    # 304: de väntande installationerna rapporteras efter PR:erna; utan eget svar i provet godtar RPC:n listan.
    svar = {("POST", RPC_DRIFT): (200, {"antal": 0}), ("GET", LAGRADE): (200, []), ("GET", FRAGOR): (200, []),
            ("POST", FRAGA): (201, [{"status": "vantar"}]),
            ("POST", RPC): (200, {"nya": 0, "uppdaterade": 0}),
            ("POST", RPC_KLAR): (200, "2026-11-05T12:00:00+00:00"), **svar}
    http = FalskHttp(svar)
    ut, fel = io.StringIO(), io.StringIO()
    env = {"GITHUB_TOKEN": "gh-token", "SUPABASE_URL": "https://zeus.example", "SUPABASE_SERVICE_ROLE_KEY": NYCKEL}
    with mock.patch.dict("os.environ", env), mock.patch.object(v.urllib.request, "urlopen", http), \
            mock.patch.object(v.dt, "datetime", wraps=dt.datetime) as d, redirect_stdout(ut), redirect_stderr(fel), \
            mock.patch.object(v, "ROT", rot or v.ROT):
        d.now.return_value = NU
        d.strptime = dt.datetime.strptime
        kod = v.main()
    return kod, http, ut.getvalue() + fel.getvalue()


class Mappning(unittest.TestCase):
    def test_tillstand(self):
        self.assertEqual(v.tillstand(pr(1, "codex/a", draft=True)), "utkast")
        self.assertEqual(v.tillstand(pr(1, "codex/a", state="closed", merged_at="2026-11-05T10:00:00Z")), "mergad")
        self.assertEqual(v.tillstand(pr(1, "codex/a", state="closed")), "stangd")
        self.assertEqual(v.tillstand(pr(1, "codex/a")), "oppen")
        # Ett mergat utkast finns inte, men merged_at vinner alltid.
        self.assertEqual(v.tillstand(pr(1, "codex/a", draft=True, merged_at="2026-11-05T10:00:00Z")), "mergad")

    def test_raden_skickar_ingen_agent_och_kapar_titeln(self):
        p = pr(7, "claude/x")
        p["title"] = "t" * 300
        r = v.rad(p, "2026-11-05T09:00:00Z")
        self.assertNotIn("agent", r)
        self.assertEqual(len(r["titel"]), 200)
        self.assertEqual(r["gren"], "claude/x")
        self.assertEqual(r["senaste_commit_at"], "2026-11-05T09:00:00Z")
        self.assertEqual(set(r), {"pr_nummer", "gren", "titel", "tillstand", "head_sha", "skapad_at",
                                  "uppdaterad_at", "mergad_at", "senaste_commit_at"})


class Korning(unittest.TestCase):
    def test_fonstret_commitdatum_och_rapporten(self):
        prs = [pr(10, "codex/a", sha="b" * 40),
               pr(11, "koordinator/b", state="closed", merged_at="2026-11-05T10:00:00Z"),
               pr(12, "zeus/c", uppd="2026-11-01T00:00:00Z")]
        kod, http, logg = kor({
            ("GET", lista()): (200, prs),
            ("GET", GH + "/commits/" + "b" * 40): (200, {"commit": {"committer": {"date": "2026-11-05T10:30:00Z"}}}),
            ("POST", RPC): (200, {"nya": 2, "uppdaterade": 0}),
        })
        self.assertEqual(kod, 0, logg)
        rader = [a for a in http.anrop if a[0] == "POST"][0][3]["p_rader"]
        self.assertEqual([r["pr_nummer"] for r in rader], [10, 11])
        self.assertEqual(rader[0]["senaste_commit_at"], "2026-11-05T10:30:00Z")
        self.assertEqual(rader[1]["tillstand"], "mergad")
        self.assertIsNone(rader[1]["senaste_commit_at"])
        self.assertIn("2 nya", logg)
        self.assertNotIn(NYCKEL, logg)

    def test_commituppslag_som_faller_ger_null(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(20, "claude/a", sha="c" * 40)]),
            ("GET", GH + "/commits/" + "c" * 40): (404, {"message": "Not Found"}),
            ("POST", RPC): (200, {"nya": 1, "uppdaterade": 0}),
        })
        self.assertEqual(kod, 0, logg)
        self.assertIsNone([a for a in http.anrop if a[0] == "POST"][0][3]["p_rader"][0]["senaste_commit_at"])

    def test_omgangar_om_hogst_100(self):
        sida1 = [pr(1000 - i, "codex/x", state="closed") for i in range(100)]
        sida2 = [pr(800 - i, "codex/y", state="closed") for i in range(30)]
        kod, http, logg = kor({
            ("GET", lista(1)): (200, sida1),
            ("GET", lista(2)): (200, sida2),
            ("POST", RPC): (200, {"nya": 1, "uppdaterade": 1}),
        })
        self.assertEqual(kod, 0, logg)
        poster = [a[3]["p_rader"] for a in http.anrop if a[0] == "POST" and a[1] == RPC]
        self.assertEqual([len(p) for p in poster], [100, 30])

    def test_github_fel_ger_rod_korning_utan_rapport(self):
        kod, http, logg = kor({("GET", lista()): (500, {"message": "fel"})})
        self.assertEqual(kod, 1)
        self.assertFalse([a for a in http.anrop if a[0] == "POST"])
        self.assertNotIn("gh-token", logg)

    def test_rpc_fel_ger_rod_korning_utan_nyckel_i_loggen(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(30, "research/a", state="closed")]),
            ("POST", RPC): (400, {"message": "zeus_spärr: okänt tillstånd"}),
        })
        self.assertEqual(kod, 1)
        self.assertIn("HTTP 400", logg)
        self.assertNotIn(NYCKEL, logg)
        self.assertNotIn("gh-token", logg)


    def test_fore_drift_av_221_ar_korningen_gron_och_tyst(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(31, "codex/a", state="closed")]),
            ("POST", RPC): (404, {"code": "PGRST202", "message": "Could not find the function"}),
        })
        self.assertEqual(kod, 0)
        self.assertIn("221 inte i drift", logg)
        self.assertNotIn(NYCKEL, logg)

SQL303 = b"select 303;\n"
SHA303 = hashlib.sha256(SQL303).hexdigest()


def rot304(ej_i_drift, migrationer, filer=None):
    """En repo-rot med STATUS.json, DRIFT_JA.json och migrationsfiler (standard: 303_test.sql), som skriptet läser dem."""
    d = tempfile.TemporaryDirectory()
    mig = Path(d.name) / "supabase" / "migrations"
    mig.mkdir(parents=True)
    for namn, innehall in ({"303_test.sql": SQL303} if filer is None else filer).items():
        (mig / namn).write_bytes(innehall)
    (mig / "STATUS.json").write_text(json.dumps({"i_drift": ["221"], "ej_i_drift": ej_i_drift}), encoding="utf-8")
    (mig / "DRIFT_JA.json").write_text(json.dumps({"migrationer": migrationer}), encoding="utf-8")
    return d


class Vantande(unittest.TestCase):
    """304: väntande driftinstallationer ur STATUS.json och DRIFT_JA.json."""

    JA = {"221": {"datum": "2026-11-05", "citat": "ja"},
          "303": {"datum": "2026-11-12", "citat": "303 ja", "sql_sha256": SHA303}}

    def test_raderna_har_ja_och_sha_ur_drift_ja(self):
        with rot304(["131", "303", "304"], self.JA) as d:
            rader = v.vantande(Path(d))
        self.assertEqual(rader, [{"nummer": "131", "har_ja": False, "sql_sha256": None},
                                 {"nummer": "303", "har_ja": True, "sql_sha256": SHA303},
                                 {"nummer": "304", "har_ja": False, "sql_sha256": None}])

    def test_ja_utan_sha_ger_null(self):
        with rot304(["221"], self.JA) as d:
            self.assertEqual(v.vantande(Path(d)), [{"nummer": "221", "har_ja": True, "sql_sha256": None}])

    # Codex P2 på #777: bara en post som driftgrinden (las_drift_ja) skulle godta räknas som Tobias ja.
    def test_nyckel_utan_post_ar_inget_ja(self):
        with rot304(["303"], {"303": None}) as d:
            self.assertEqual(v.vantande(Path(d)), [{"nummer": "303", "har_ja": False, "sql_sha256": None}])

    def test_ja_med_fel_sql_hash_ar_inget_ja(self):
        ja = {"303": {"datum": "2026-11-12", "citat": "303 ja", "sql_sha256": "f" * 64}}
        with rot304(["303"], ja) as d:
            self.assertEqual(v.vantande(Path(d)), [{"nummer": "303", "har_ja": False, "sql_sha256": None}])

    def test_ja_for_andrad_sql_ar_inget_ja(self):
        with rot304(["303"], self.JA, {"303_test.sql": b"select 304;\n"}) as d:
            self.assertEqual(v.vantande(Path(d))[0]["har_ja"], False)

    def test_ja_med_tva_filer_ar_inget_ja(self):
        with rot304(["303"], self.JA, {"303_test.sql": SQL303, "303_annan.sql": SQL303}) as d:
            self.assertEqual(v.vantande(Path(d))[0]["har_ja"], False)

    def test_symlank_bredvid_filen_ar_inget_ja(self):
        # Codex P2 (4559725093): grinden räknar också en symlänk som matchar och stoppar då.
        with rot304(["303"], self.JA) as d:
            mig = Path(d) / "supabase" / "migrations"
            (mig / "303_lank.sql").symlink_to(mig / "303_test.sql")
            self.assertEqual(v.vantande(Path(d))[0]["har_ja"], False)

    def test_ensam_symlank_ar_inget_ja(self):
        with rot304(["303"], self.JA, {"annat.txt": SQL303}) as d:
            mig = Path(d) / "supabase" / "migrations"
            (mig / "303_test.sql").symlink_to(mig / "annat.txt")
            self.assertEqual(v.vantande(Path(d))[0]["har_ja"], False)

    def test_zeus_lagriskpost_ar_inte_tobias_ja(self):
        # Samma stavningar som grinden godtar (Qodo på #781): blanksteg, avslutande punkt, skiftläge.
        for citat in ("Zeus avgör lågrisk själv", "Zeus avgör lågrisk själv.", "  zeus  AVGÖR lågrisk själv  ",
                      "Zeus\tavgör lågrisk själv."):
            ja = {"303": {"datum": "2026-11-12", "citat": citat, "sql_sha256": SHA303}}
            with self.subTest(citat=citat), rot304(["303"], ja) as d:
                self.assertEqual(v.vantande(Path(d)), [{"nummer": "303", "har_ja": False, "sql_sha256": None}])

    def test_fel_form_pa_posten_ar_inget_ja(self):
        for post in ({"citat": "ja"}, {"datum": "12 nov", "citat": "ja"}, {"datum": "2026-11-12", "citat": " "},
                     {"datum": "2026-11-12", "citat": "ja", "sql_sha256": "F" * 64}, "ja", []):
            with self.subTest(post=post), rot304(["303"], {"303": post}) as d:
                self.assertEqual(v.vantande(Path(d))[0]["har_ja"], False)

    def test_giltigt_ja_med_exakt_hash(self):
        with rot304(["303"], self.JA) as d:
            self.assertEqual(v.vantande(Path(d)), [{"nummer": "303", "har_ja": True, "sql_sha256": SHA303}])

    def test_repots_filer_gar_att_lasa(self):
        rader = v.vantande()
        # Läget är STATUS.json plus vantar/NNN.json (#1455), så jämför med migrationsstatus.las().
        spec = importlib.util.spec_from_file_location("migrationsstatus", REPO / "scripts" / "migrationsstatus.py")
        ms = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ms)
        self.assertEqual([r["nummer"] for r in rader], ms.las()["ej_i_drift"])
        for r in rader:
            self.assertRegex(r["nummer"], r"^\d{3}$")
            if r["sql_sha256"] is not None:
                self.assertTrue(r["har_ja"])
                self.assertRegex(r["sql_sha256"], r"^[0-9a-f]{64}$")

    def test_hela_listan_skickas_efter_pr_rapporten(self):
        with rot304(["303", "304"], self.JA) as d:
            kod, http, logg = kor({
                ("GET", lista()): (200, [pr(40, "kimi/a", state="closed")]),
                ("POST", RPC): (200, {"nya": 1, "uppdaterade": 0}),
                ("POST", RPC_DRIFT): (200, {"antal": 2}),
            }, rot=Path(d))
        self.assertEqual(kod, 0, logg)
        poster = [(a[1], a[3]) for a in http.anrop if a[0] == "POST"]
        self.assertEqual([u for u, _ in poster], [RPC, RPC_KLAR, RPC_DRIFT])
        self.assertEqual(poster[2][1], {"p_rader": [{"nummer": "303", "har_ja": True, "sql_sha256": SHA303},
                                                    {"nummer": "304", "har_ja": False, "sql_sha256": None}]})
        self.assertEqual(http.anrop[-1][2].get("Authorization"), "Bearer " + NYCKEL)
        self.assertIn("2 väntande installationer rapporterade", logg)
        self.assertNotIn(NYCKEL, logg)

    def test_tom_lista_skickas_ocksa(self):
        with rot304([], self.JA) as d:
            kod, http, logg = kor({
                ("GET", lista()): (200, []),
                ("POST", RPC_DRIFT): (200, {"antal": 0}),
            }, rot=Path(d))
        self.assertEqual(kod, 0, logg)
        self.assertEqual([a[3] for a in http.anrop if a[1] == RPC_DRIFT], [{"p_rader": []}])

    def test_fore_drift_av_304_ar_korningen_gron_och_tyst(self):
        with rot304(["304"], self.JA) as d:
            kod, http, logg = kor({
                ("GET", lista()): (200, [pr(41, "codex/a", state="closed")]),
                ("POST", RPC): (200, {"nya": 1, "uppdaterade": 0}),
                ("POST", RPC_DRIFT): (404, {"code": "PGRST202", "message": "Could not find the function"}),
            }, rot=Path(d))
        self.assertEqual(kod, 0, logg)
        self.assertIn("304 inte i drift", logg)
        self.assertNotIn(NYCKEL, logg)

    def test_annat_rpc_fel_ger_rod_korning(self):
        for status, body in ((404, {"code": "PGRST205", "message": "annat"}), (400, {"message": "zeus_spärr: x"}),
                             (500, {"message": "fel"})):
            with self.subTest(status=status), rot304(["304"], self.JA) as d:
                kod, http, logg = kor({
                    ("GET", lista()): (200, []),
                    ("POST", RPC_DRIFT): (status, body),
                }, rot=Path(d))
                self.assertEqual(kod, 1)
                self.assertIn("HTTP %d" % status, logg)
                self.assertNotIn(NYCKEL, logg)

    def test_pr_fel_hoppar_over_driftsteget(self):
        with rot304(["304"], self.JA) as d:
            kod, http, logg = kor({
                ("GET", lista()): (200, [pr(42, "codex/a", state="closed")]),
                ("POST", RPC): (400, {"message": "zeus_spärr: okänt tillstånd"}),
            }, rot=Path(d))
        self.assertEqual(kod, 1)
        self.assertFalse([a for a in http.anrop if a[1] == RPC_DRIFT])

    def test_221_saknas_men_driftsteget_kors(self):
        with rot304(["304"], self.JA) as d:
            kod, http, logg = kor({
                ("GET", lista()): (200, [pr(43, "codex/a", state="closed")]),
                ("POST", RPC): (404, {"code": "PGRST202", "message": "Could not find the function"}),
                ("POST", RPC_DRIFT): (200, {"antal": 1}),
            }, rot=Path(d))
        self.assertEqual(kod, 0, logg)
        self.assertIn("1 väntande installationer rapporterade", logg)

    def test_trasiga_filer_ger_rod_korning_utan_anrop(self):
        with rot304(["304"], self.JA) as d:
            (Path(d) / "supabase" / "migrations" / "STATUS.json").write_text("{", encoding="utf-8")
            kod, http, logg = kor({("GET", lista()): (200, [])}, rot=Path(d))
        self.assertEqual(kod, 1)
        self.assertFalse([a for a in http.anrop if a[1] == RPC_DRIFT])

    def test_fler_an_50_nekas_fore_anropet(self):
        with rot304(["%03d" % i for i in range(100, 151)], self.JA) as d:
            kod, http, logg = kor({("GET", lista()): (200, [])}, rot=Path(d))
        self.assertEqual(kod, 1)
        self.assertIn("fler än 50", logg)
        self.assertFalse([a for a in http.anrop if a[1] == RPC_DRIFT])


class Driftfragor(unittest.TestCase):
    """Ja och Nej för databasändringar (Tobias 2026-12-25): frågan ställs per version och svaret styr listan."""

    TEXT = {"sql_sha256": SHA303, "fraga": "Ska provet visa en fråga?", "varfor": "Provet behöver en fråga att visa.",
            "ja": "Claude installerar ändringen.", "nej": "Inget ändras nu.", "rad": "Nej, inte nu."}

    def _kor(self, fragor=(), text=None, ej=("303",), ja=None, svar=None):
        with rot304(list(ej), ja or {}) as d:
            if text is not False:
                kat = Path(d) / "docs" / "zeus" / "driftfragor"
                kat.mkdir(parents=True)
                (kat / "303.json").write_text(json.dumps({**self.TEXT, **(text or {})}), encoding="utf-8")
            kod, http, logg = kor({("GET", lista()): (200, []), ("GET", FRAGOR): (200, list(fragor)),
                                   ("POST", FRAGA): (201, [{"status": "vantar"}]), ("POST", VERKSTALL): (200, None),
                                   **(svar or {})}, rot=Path(d))
        poster = {u: [a[3] for a in http.anrop if a[0] == "POST" and a[1] == u] for u in (RPC_DRIFT, FRAGA, VERKSTALL)}
        self.assertNotIn(NYCKEL, logg)
        return kod, logg, poster[RPC_DRIFT], poster[FRAGA], poster[VERKSTALL]

    @staticmethod
    def _fraga(status, svar=None, sha=SHA303, **x):
        return {"id": "f1", "migration": "303", "status": status, "svar": svar, "svar_av": "agare" if svar else None,
                "fragat_av": "driftfraga", "detaljer": "Text.\nSQL-filens sha256: " + sha, **x}

    RAD = {"nummer": "303", "har_ja": False, "sql_sha256": None}

    def test_fragan_stalls_en_gang_med_versionens_sha(self):
        kod, logg, rapport, nya, slut = self._kor()
        self.assertEqual(kod, 0, logg)
        self.assertEqual(rapport, [{"p_rader": [self.RAD]}])
        self.assertEqual(len(nya), 1)
        self.assertEqual(nya[0]["rubrik"], "Ändring 303: ska provet visa en fråga?")
        self.assertEqual((nya[0]["typ"], nya[0]["migration"], nya[0]["fragat_av"]), ("drift_migration", "303", "driftfraga"))
        self.assertEqual(v.fragans_sha(nya[0]), SHA303)
        self.assertFalse({"status", "svar", "svar_av"} & set(nya[0]), "skriptet svarar aldrig")
        self.assertEqual(slut, [])
        self.assertIn("1 nya driftfrågor", logg)
        kod, logg, _, nya, slut = self._kor([self._fraga("vantar")])
        self.assertEqual((kod, nya, slut), (0, [], []), logg)

    def test_ingen_fraga_utan_forklaring_eller_for_en_annan_version(self):
        for text in (False, {"sql_sha256": "a" * 64}):
            with self.subTest(text=text):
                kod, logg, rapport, nya, _ = self._kor(text=text)
                self.assertEqual((kod, nya), (0, []), logg)
                self.assertEqual(rapport, [{"p_rader": [self.RAD]}])

    def test_ja_rapporteras_som_godkant_och_nej_tas_bort(self):
        kod, logg, rapport, nya, slut = self._kor([self._fraga("ja", "ja")])
        self.assertEqual((kod, nya, slut), (0, [], []), logg)
        self.assertEqual(rapport, [{"p_rader": [{"nummer": "303", "har_ja": True, "sql_sha256": SHA303}]}])
        kod, logg, rapport, nya, slut = self._kor([self._fraga("nej", "nej")])
        self.assertEqual((kod, nya, slut), (0, [], []), logg)
        self.assertEqual(rapport, [{"p_rader": []}])

    def test_svar_som_inte_galler_versionen_eller_inte_ar_agarens_raknas_inte(self):
        for f in (self._fraga("ja", "ja", "b" * 64), self._fraga("nej", "nej", "b" * 64),
                  self._fraga("ja", "ja", svar_av=None), self._fraga("ja", "ja", fragat_av="annan"),
                  self._fraga("inaktuell", "ja"), self._fraga("ja", "nej"), self._fraga("nej", "ja")):
            with self.subTest(f=f):
                kod, logg, rapport, _, _ = self._kor([f])
                self.assertEqual(kod, 0, logg)
                self.assertEqual(rapport, [{"p_rader": [self.RAD]}])

    def test_ny_version_avslutar_den_gamla_fragan_och_staller_en_ny(self):
        for f in (self._fraga("vantar", sha="b" * 64), self._fraga("ja", "ja", "b" * 64)):
            with self.subTest(status=f["status"]):
                kod, logg, _, nya, slut = self._kor([f])
                self.assertEqual(kod, 0, logg)
                self.assertEqual([(s["p_id"], s["p_status"]) for s in slut], [("f1", "inaktuell")])
                self.assertEqual(len(nya), 1)

    def test_ja_i_listan_stanger_vantande_fraga_och_installerad_verkstaller(self):
        ja = {"303": {"datum": "2026-12-25", "citat": "ja", "sql_sha256": SHA303}}
        kod, logg, _, nya, slut = self._kor([self._fraga("vantar")], ja=ja)
        self.assertEqual((kod, nya, [s["p_status"] for s in slut]), (0, [], ["inaktuell"]), logg)
        kod, logg, _, nya, slut = self._kor([self._fraga("ja", "ja", migration="221")], ej=())
        self.assertEqual((kod, nya, [s["p_status"] for s in slut]), (0, [], ["verkstalld"]), logg)

        kod, logg, _, nya, slut = self._kor([self._fraga("vantar", migration="221")], ej=())
        self.assertEqual((kod, nya, [s["p_resultat"] for s in slut]), (0, [], ["Ändring 221 är redan installerad."]), logg)

    def test_fragan_stalls_igen_nar_filen_gar_tillbaka_till_en_tidigare_version(self):
        kod, logg, _, nya, slut = self._kor([self._fraga("inaktuell")])
        self.assertEqual((kod, len(nya), slut), (0, 1, []), logg)

    def test_oppen_fraga_fran_nagon_annan_dubbleras_inte(self):
        kod, logg, _, nya, slut = self._kor([self._fraga("vantar", fragat_av="annan", detaljer=None)])
        self.assertEqual((kod, nya, slut), (0, [], []), logg)

    def test_olasta_fragor_ger_listan_men_rod_korning(self):
        kod, logg, rapport, nya, slut = self._kor(svar={("GET", FRAGOR): (500, {"message": "fel"})})
        self.assertEqual((kod, nya, slut), (1, [], []))
        self.assertEqual(rapport, [{"p_rader": [self.RAD]}])
        self.assertIn("HTTP 500", logg)
        with mock.patch.object(v.Zeus, "driftfragor", side_effect=urllib.error.URLError("nätet")):
            kod, logg, rapport, nya, slut = self._kor()
        self.assertEqual((kod, nya, slut, rapport), (1, [], [], [{"p_rader": [self.RAD]}]), logg)

    def test_fraga_som_inte_blev_vantande_ger_rod_korning(self):
        for svar in ((201, []), (201, [{"status": "inaktuell"}]), (400, {"message": "zeus_spärr: x"})):
            with self.subTest(svar=svar):
                self.assertEqual(self._kor(svar={("POST", FRAGA): svar})[0], 1)

    def test_fel_form_pa_forklaringen_ger_rod_korning(self):
        for text in ({"rad": "kort"}, {"varfor": "x" * 1001}, {"extra": "nej"}):
            with self.subTest(text=text):
                kod, _, _, nya, _ = self._kor(text=text)
                self.assertEqual((kod, nya), (1, []))

    def test_repots_forklaringar_har_ratt_form(self):
        for p in sorted((REPO / v.FRAGOR).glob("*.json")):
            with self.subTest(p=p.name):
                self.assertRegex(p.name, r"^\d{3}\.json$")
                sha = json.loads(p.read_text(encoding="utf-8"))["sql_sha256"]
                rad = v.fragans_rad(p.stem, sha, v.fragetext(p.stem, sha, REPO))
                self.assertLessEqual(len(rad["rubrik"]), 200)
                self.assertEqual(v.fragans_sha(rad), sha)


class Arbetsflode(unittest.TestCase):
    text = (REPO / ".github" / "workflows" / "zeus-agentaktivitet.yml").read_text(encoding="utf-8")

    def test_schema_och_manuell_start_med_lasratt(self):
        on = re.search(r"^on:\n((?:  .*\n)+)", self.text, re.M).group(1)
        # Manuell start utan indata; jobbets villkor och utcheckningen håller den på main.
        # 304 (Tobias 2026-11-12, "Ja, samma härdning"): PR-händelser mot main och push till main startar också en
        # rapport, men bara som pull_request_target (workflowet från main), aldrig pull_request (PR:ens kod).
        self.assertEqual(on, "  schedule:\n    - cron: '*/10 * * * *'\n  workflow_dispatch:\n"
                             "  push:\n    branches: [main]\n"
                             "  pull_request_target:\n    branches: [main]\n"
                             "    types: [opened, reopened, synchronize, ready_for_review, converted_to_draft, closed]\n")
        perms = re.search(r"^permissions:\n((?:  .*\n)+)", self.text, re.M).group(1)
        self.assertEqual(perms, "  contents: read\n  pull-requests: read\n")
        self.assertIn("environment: zeus-cloud", self.text)
        self.assertIn(forkvakt.villkor("github.ref == 'refs/heads/main'"), self.text)
        kod = "\n".join(r for r in forkvakt.utan_vakt(self.text).splitlines() if not r.lstrip().startswith("#"))
        # Härdningen: aldrig pull_request, och PR:ens head checkas aldrig ut eller nämns.
        self.assertNotRegex(kod, r"(?m)^\s*pull_request\s*:")
        self.assertNotRegex(kod, r"github\.event\.pull_request|github\.head_ref|head\.sha|head\.ref")
        self.assertEqual(re.findall(r"^\s*ref:\s*(\S+)", kod, re.M), ["main"])
        # Varje checkout-steg har sitt eget persist-credentials: false, och varje jobb kräver main (Qodo på #777).
        steg = re.split(r"(?m)^\s*- ", kod)
        checkouts = [t for t in steg if re.search(r"uses: actions/checkout@", t)]
        self.assertTrue(checkouts)
        for t in checkouts:
            self.assertRegex(t, r"(?m)^\s*persist-credentials: false\s*$")
        jobb = re.search(r"(?ms)^jobs:\n(.*)", kod).group(1)
        namn = re.findall(r"(?m)^  ([A-Za-z0-9_-]+):\s*$", jobb)
        self.assertTrue(namn)
        for block in re.split(r"(?m)^  [A-Za-z0-9_-]+:\s*$", jobb)[1:]:
            self.assertIn("    if: >-\n      github.ref == 'refs/heads/main'\n", block)

    def test_actions_ar_lasta_som_mergevaktens(self):
        vakt = (REPO / ".github" / "workflows" / "zeus-merge-vakt.yml").read_text(encoding="utf-8")
        uses = re.findall(r"uses: (\S+)", self.text)
        self.assertTrue(uses)
        for u in uses:
            self.assertRegex(u, r"@[0-9a-f]{40}$")
            self.assertIn("uses: " + u, vakt)

    def test_inte_obligatorisk_kontroll(self):
        kontrakt = (REPO / ".github" / "workflows" / "kontrakt.yml").read_text(encoding="utf-8")
        self.assertNotIn("agentaktivitet", kontrakt)
        self.assertIn("python3 scripts/agent_aktivitet.py", self.text)



class SenasteRapport(unittest.TestCase):
    """Codex på #781: tiden för senaste rapport flyttas först när alla omgångar har lyckats."""

    def _tva_omgangar(self, andra):
        sida1 = [pr(1000 - i, "codex/x", state="closed") for i in range(100)]
        sida2 = [pr(800 - i, "codex/y", state="closed") for i in range(5)]
        return kor({
            ("GET", lista(1)): (200, sida1),
            ("GET", lista(2)): (200, sida2),
            ("POST", RPC): ([(200, {"nya": 100, "uppdaterade": 0}), andra], None),
        })

    def test_klar_efter_sista_omgangen(self):
        kod, http, logg = self._tva_omgangar((200, {"nya": 5, "uppdaterade": 0}))
        self.assertEqual(kod, 0, logg)
        posts = [a[1] for a in http.anrop if a[0] == "POST" and a[1] in (RPC, RPC_KLAR)]
        self.assertEqual(posts, [RPC, RPC, RPC_KLAR])

    def test_fel_i_senare_omgang_satter_inte_tiden(self):
        kod, http, logg = self._tva_omgangar((500, {"message": "fel"}))
        self.assertEqual(kod, 1, logg)
        self.assertEqual(len([a for a in http.anrop if a[1] == RPC]), 2)
        self.assertFalse([a for a in http.anrop if a[1] == RPC_KLAR])

    def test_tom_rapport_satter_tiden(self):
        kod, http, logg = kor({("GET", lista()): (200, [])})
        self.assertEqual(kod, 0, logg)
        self.assertEqual([a[1] for a in http.anrop if a[1] in (RPC, RPC_KLAR)], [RPC, RPC_KLAR])

    def test_fore_305_ar_korningen_gron(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, []),
            ("POST", RPC_KLAR): (404, {"code": "PGRST202", "message": "Could not find the function"}),
        })
        self.assertEqual(kod, 0, logg)

    def test_fel_i_klar_ger_rod_korning(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, []),
            ("POST", RPC_KLAR): (500, {"message": "fel"}),
        })
        self.assertEqual(kod, 1, logg)
        self.assertIn("tiden för senaste rapport", logg)
        self.assertNotIn(NYCKEL, logg)


class Efterkoll(unittest.TestCase):
    """Qodo på #777: en lagrad öppen PR som stängdes utanför fönstret slås upp och rapporteras som stängd."""

    def test_lagrad_oppen_utanfor_fonstret_rapporteras_stangd(self):
        gammal = pr(12, "codex/gammal", uppd="2026-11-01T10:00:00Z", state="closed")
        kod, http, logg = kor({
            ("GET", lista()): (200, [pr(31, "codex/a", state="closed")]),
            ("GET", LAGRADE): (200, [{"pr_nummer": 12}, {"pr_nummer": 31}]),
            ("GET", GH + "/pulls/12"): (200, gammal),
            ("POST", RPC): (200, {"nya": 0, "uppdaterade": 2}),
        })
        self.assertEqual(kod, 0, logg)
        skickat = [a[3] for a in http.anrop if a[1] == RPC][0]["p_rader"]
        self.assertEqual(sorted((r["pr_nummer"], r["tillstand"]) for r in skickat), [(12, "stangd"), (31, "stangd")])
        self.assertNotIn(("GET", GH + "/pulls/31"), [(a[0], a[1]) for a in http.anrop])

    def test_borttagen_pr_hoppas_over(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, []),
            ("GET", LAGRADE): (200, [{"pr_nummer": 12}]),
            ("GET", GH + "/pulls/12"): (404, {"message": "Not Found"}),
            ("POST", RPC): (200, {"nya": 0, "uppdaterade": 0}),
        })
        self.assertEqual(kod, 0, logg)
        self.assertEqual([a[3] for a in http.anrop if a[1] == RPC][0]["p_rader"], [])

    def test_fel_i_uppslaget_ger_rod_korning_utan_rapport(self):
        # Qodo på #781: ett misslyckat uppslag får inte flytta tiden för senaste rapport.
        kod, http, logg = kor({
            ("GET", lista()): (200, []),
            ("GET", LAGRADE): (200, [{"pr_nummer": 12}]),
            ("GET", GH + "/pulls/12"): (502, {"message": "Bad Gateway"}),
        })
        self.assertEqual(kod, 1, logg)
        self.assertIn("PR #12 kunde inte efterkollas", logg)
        self.assertFalse([a for a in http.anrop if a[1] == RPC])

    def test_varje_lagrad_oppen_pr_kan_valjas(self):
        # Qodo på #781: fler än MAX_EFTERKOLL stillastående PR:er får inte låsa urvalet till samma 30.
        lagrade = [{"pr_nummer": n} for n in range(1, 101)]
        valda = set()
        for _ in range(30):
            svar = {("GET", lista()): (200, []), ("GET", LAGRADE): (200, lagrade)}
            for n in range(1, 101):
                svar[("GET", GH + "/pulls/%d" % n)] = (200, pr(n, "codex/x", uppd="2026-11-01T10:00:00Z", state="closed"))
            kod, http, logg = kor(svar)
            self.assertEqual(kod, 0, logg)
            uppslag = [a[1] for a in http.anrop if a[1].startswith(GH + "/pulls/")]
            self.assertEqual(len(uppslag), v.MAX_EFTERKOLL)
            valda |= set(uppslag)
        self.assertGreater(len(valda), v.MAX_EFTERKOLL)

    def test_fore_221_ar_listan_tom(self):
        kod, http, logg = kor({
            ("GET", lista()): (200, []),
            ("GET", LAGRADE): (404, {"code": "PGRST205", "message": "Could not find the table"}),
            ("POST", RPC): (200, {"nya": 0, "uppdaterade": 0}),
        })
        self.assertEqual(kod, 0, logg)


if __name__ == "__main__":
    unittest.main()
