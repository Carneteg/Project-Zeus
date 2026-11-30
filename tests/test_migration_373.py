"""373: granskarprov i återprovskedjan (ersätter den strukna 368). Statiska prov av migrationen, återställningen,
Växelns provversion, kedjan, listorna, driftordningen, strykningen av 368 och reservationen; databasprovet är
tests/db/granskarprov_373.sh och Växelns prov är supabase/functions/vaxel/granskarprov_test.ts.

Läget i drift (belagt i repot, inte läst i drift): zeus_modell_godkannande är tom, så 273:s kandidatgrind släpper ingen
granskare i en annan familj än anthropic."""
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "scripts"))
from scripts import zeus_drift_godkand as z  # noqa: E402
import drift_klassa as klassa  # noqa: E402
import isolerat_prov as ip  # noqa: E402

MIG_NAMN = "373_granskarprov.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
STRUKEN = (ROOT / "supabase/migrations/strukna/368_granskarprov.sql").read_text(encoding="utf-8")
M273 = (ROOT / "supabase/migrations/273_modellanslutning_aterprov.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/granskarprov_373.sh").read_text(encoding="utf-8")
RECOVERY = (ROOT / "supabase/functions/vaxel/recovery.ts").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); driften är inte läst.
FORE = {"zeus_modellanslutning_slutfor(uuid,uuid,boolean)": "918de89c4bc3ea5635dc53da4cb6249f",
        "zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)": "7709f06b2742c69a8803afca9792adbc"}
EFTER = {"zeus_modellanslutning_slutfor(uuid,uuid,boolean)": "a6e715dcecf86d8e011b9e34770890cb",
         "zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)": "31099423ff07119f5320d3477c9a141e"}
NYA = ("zeus_granskarprov_version(text,text)", "zeus_granskarprov_bestall(text,text)", "zeus_selftest_granskarprov_368()")


def funktion(text, namn, prefix="create or replace function "):
    i = text.index(prefix + namn + "(")
    return text[i:text.index("end $$;", i) + 7]


class Migration373(unittest.TestCase):
    def test_kallkontroll_fore_allt(self):
        forsta = MIG.index("do $kalla373$")
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla373$;")]
        for namn, md5 in FORE.items():
            self.assertIn("('public.%s', '%s')" % (namn, md5), kalla)
        for md5 in EFTER.values():
            self.assertIn(md5, kalla)
        for namn in NYA:
            self.assertRegex(kalla, re.escape("('public.%s', '" % namn) + "[0-9a-f]{32}'")
        efter = MIG[MIG.index("do $efter373$"):MIG.index("end $efter373$;")]
        for namn in list(FORE) + list(NYA):
            self.assertIn("('public.%s', '" % namn, efter)
        for md5 in EFTER.values():
            self.assertIn(md5, efter)
        self.assertIn("st.alla <> 9 or st.gron <> 9", efter)
        self.assertNotRegex(MIG + ATER, r"EFTER_[A-Z]")  # inga platshållare för md5 kvar

    def test_slutfor_ar_273_med_tillagg(self):
        gammal = funktion(M273, "zeus_modellanslutning_slutfor")
        ny = funktion(MIG, "public.zeus_modellanslutning_slutfor")
        # Varje rad i 273:s källa finns kvar, i samma ordning (utom huvudet, som fått schemat).
        rader = gammal.splitlines()[1:]
        pos = 0
        for rad in rader:
            pos = ny.index(rad, pos) + len(rad)
        self.assertIn("granskarprov:=c.klass='granska' and l.prompt_version is not distinct from 'granskarprov-v1';", ny)
        self.assertIn("if granskarprov and good then", ny)
        self.assertIn("insert into zeus_modell_godkannande as g", ny)

    def test_kandidat_ar_273_med_versionen_for_granska(self):
        gammal = funktion(M273, "zeus_modellanslutning_kandidat")
        ny = funktion(MIG, "public.zeus_modellanslutning_kandidat")
        tillagg = ("      -- 368: ett godkännande från granskarprovet gäller bara för provets version och modellens pris i dag.\n"
                   "      and (p_klass<>'granska' or g.promptversion is null or g.promptversion=zeus_granskarprov_version(g.provider,g.model))\n")
        self.assertEqual(ny.replace(tillagg, "").splitlines()[1:], gammal.splitlines()[1:])

    def test_vaxelns_version_ar_densamma(self):
        self.assertIn('export const GRANSKARPROV_VERSION = "granskarprov-v1";', RECOVERY)
        self.assertIn('if (claim.klass === "granska") return granskarprovRequest(claim);', RECOVERY)
        self.assertIn('if (claim.klass === "granska") return granskarprovOK(claim, svar);', RECOVERY)
        self.assertIn("'granskarprov-v1 pris '", MIG)

    def test_rattigheter_och_klass(self):
        self.assertIn("revoke all on function public.zeus_granskarprov_version(text, text) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("revoke all on function public.zeus_granskarprov_bestall(text, text) from public, anon, authenticated, service_role;", MIG)
        self.assertIn("grant execute on function public.zeus_granskarprov_bestall(text, text) to authenticated, service_role;", MIG)
        self.assertIn("revoke all on function public.zeus_selftest_granskarprov_368() from public, anon, authenticated, service_role;", MIG)
        self.assertEqual(len(re.findall(r"(?m)^grant ", MIG)), 1)
        best = funktion(MIG, "public.zeus_granskarprov_bestall")
        self.assertIn("perform zeus_require_owner();", best)
        self.assertIn("if not zeus_agarens_session() then raise exception", best)
        self.assertEqual(klassa.klassa_text(MIG, MIG_NAMN).klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_granskarprov_368"])
        for s in ("drop table", "truncate"):
            self.assertNotIn(s, MIG.split("create or replace function public.zeus_selftest_granskarprov_368()")[0], s)

    def test_aterstallningen(self):
        for md5 in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(md5, ATER)
        self.assertLess(ATER.index("do $kalla373r$"), ATER.index("create or replace function"))
        for namn in ("zeus_modellanslutning_slutfor", "zeus_modellanslutning_kandidat"):
            self.assertIn(funktion(M273, namn), ATER, namn)
        for namn in NYA:
            self.assertIn("drop function if exists public.%s;" % namn.replace(",", ", "), ATER)
        # Utanför 273:s ordagranna källa rörs inga rader.
        utan = ATER
        for namn in ("zeus_modellanslutning_slutfor", "zeus_modellanslutning_kandidat"):
            utan = utan.replace(funktion(M273, namn), "")
        for s in ("delete from", "update zeus_", "insert into", "truncate", "drop table"):
            self.assertNotIn(s, utan, s)

    def test_kedjan_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertEqual([f for f in u if f <= "373_~"][-1], MIG_NAMN)
        self.assertNotIn("368_granskarprov.sql", u)
        self.assertIn('if [ "$(basename "$f")" = "373_granskarprov.sql" ]; then m373="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/granskarprov_373.sh" "$DB"; then echo "prov 373 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]* 373:2(?: [0-9]{3}:[0-9])*"$')
        self.assertRegex(KEDJA, r'(?m)^SLUTPROV="[^"]*\b373:2\b')
        self.assertNotRegex(KEDJA, r"\b368:[0-9]|granskarprov_368\.sh|368_granskarprov")
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 370) if f]
        self.assertIn("supabase/migrations/273_modellanslutning_aterprov.sql", bas)
        self.assertFalse(any(Path(f).name.startswith("37") for f in bas))
        self.assertIn("ip.bas_ordning('.', 370)", PROV)
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            text = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            self.assertRegex(text, r"367, ?373(?:, ?3[7-9][0-9])*[)}]")

    def test_status_och_reservation(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("373" in status["ej_i_drift"], "373" in status["i_drift"])
        text = status["driftordning"]["373"]
        for ord_ in ("Kräver 038 och 273 (i drift)", "tests/db/granskarprov_373.sh", "supabase/rollback/373_granskarprov.sql",
                     "zeus_selftest_granskarprov_368 9/9", "Kontroll-SELECT före drift-ja", "Växeln"):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        krav = z.forutsattningar("373", MIG, status)
        self.assertEqual(krav, ["038", "273"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "373" in ja:
            self.assertEqual(ja["373"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["373"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 373]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/granskarprov-373"))
        gammal = [m for m in res["migrationer"] if m["nummer"] == 368]
        self.assertEqual([(m["agare"], m["status"]) for m in gammal], [("claude", "struken")])

    def test_368_ar_struken(self):
        """368 kördes aldrig i drift (driftens torrkörning: självtestet 7/9) och ligger kvar som historik under strukna/."""
        self.assertFalse(list((ROOT / "supabase/migrations").glob("368_*.sql")))
        self.assertFalse(list((ROOT / "supabase/rollback").glob("368_*.sql")))
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotIn("368", status["i_drift"])
        self.assertNotIn("368", status["ej_i_drift"])
        self.assertTrue(status["driftordning"]["368"].startswith("Struken "))
        self.assertIn("373", status["driftordning"]["368"])
        readme = (ROOT / "supabase/migrations/strukna/README.md").read_text(encoding="utf-8")
        self.assertIn("**368_granskarprov.sql:**", readme)
        # Funktionerna i 373 är 368:s ordagrant, utom självtestets del 6.
        for namn in ("public.zeus_modellanslutning_slutfor", "public.zeus_modellanslutning_kandidat",
                     "public.zeus_granskarprov_version", "public.zeus_granskarprov_bestall"):
            self.assertEqual(funktion(MIG, namn), funktion(STRUKEN, namn), namn)
        ny = funktion(MIG, "public.zeus_selftest_granskarprov_368")
        self.assertEqual(ny.count("and not exists (select 1 from zeus_modellanslutningar x join zeus_modellanslutning_prov y"), 2)
        utan = re.sub(r"\n *and not exists \(select 1 from zeus_modellanslutningar x join zeus_modellanslutning_prov y on "
                      r"y\.connection_id = x\.id\n *where x\.workspace_id = ws and x\.provider = gl and x\.model = q\.model\)\n *", " ", ny)
        utan = re.sub(r"(?m)^    -- 373:.*\n^    --.*\n", "", utan)
        self.assertEqual(utan, funktion(STRUKEN, "public.zeus_selftest_granskarprov_368"))


if __name__ == "__main__":
    unittest.main()
