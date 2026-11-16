"""319: uppföljningen av 318 (Qodos fynd på #826)."""
import difflib
import itertools
import hashlib
import json
import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from scripts import zeus_drift_godkand as z  # noqa: E402

MIG = (ROOT / "supabase/migrations/319_rapport_uppfoljning.sql").read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback/319_rapport_uppfoljning.sql").read_text(encoding="utf-8")
M318 = (ROOT / "supabase/migrations/318_rapport_loppande.sql").read_text(encoding="utf-8")
M237 = (ROOT / "supabase/migrations/237_projektimport.sql").read_text(encoding="utf-8")
M265 = (ROOT / "supabase/migrations/265_agarens_avsikt.sql").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/rapport_uppfoljning_319.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
ERSATTA = ["zeus_projektanalys_begar", "zeus_projektanalys_ur_uppdrag", "zeus_projektanalys_avsnitt_skriv_318",
           "zeus_projektanalys_ur_misslyckat_318"]
NYA = ["zeus_projektanalys_fortsattning_guard_319", "zeus_projektanalys_nekad_orsak_319", "zeus_projektanalys_ur_omforsok_319",
       "zeus_projektanalys_fortsattning_319", "zeus_projektanalys_fortsatt_319"]
OVRIGA_318 = ["zeus_projektanalys_avsnitt_namn_318", "zeus_projektanalys_avsnitt_guard_318", "zeus_projektanalys_delar_318",
              "zeus_projektanalys_tvatta_318", "zeus_projektanalys_avsnitt_spara", "zeus_projektanalys_text_spara_318",
              "zeus_projektanalys_sparade_318", "zeus_projektanalys_fortsattning_318", "zeus_projektanalys_fortsatt_318"]
# Codex på #832: 318:s delsvar (uuid,text) ersätts av 319:s med workerns identitet, och 318:s självtest anropar den nya.
DELSVAR_318 = "256115b9445bf2be5340d866ac7b3480"
ST318 = ("5348e98b4fb20672e783a16c50e025e7", "d41d96d29dd9f70d6b0b9f36889fcae9")


def funktion(sql, namn):
    m = re.search(r"^create or replace function %s\(.*?^(?:end \$\$|\$\$);" % re.escape(namn), sql, re.S | re.M)
    return m.group(0) if m else None


def md5(fn):
    return hashlib.md5(fn[fn.index(" as $$") + 6:fn.rindex("$$")].encode("utf-8")).hexdigest()


class Migration319(unittest.TestCase):
    def test_sjalvtestet_hittas(self):
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_rapport_uppfoljning_319"])

    def test_inga_destruktiva_satser_och_ingen_transaktionskontroll(self):
        self.assertEqual([r for _, r in z.destruktiva_rader(MIG)], [
            "create or replace trigger zeus_projektanalys_fortsattning_guard before insert or update or delete on zeus_projektanalys_fortsattning",
            "create or replace trigger zeus_projektanalys_fortsattning_guard_truncate before truncate on zeus_projektanalys_fortsattning",
            "drop function if exists zeus_projektanalys_delsvar_spara(uuid, text);"])
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])

    def test_skapade_funktioner(self):
        skapade = re.findall(r"^create or replace function (\w+)\(", MIG, re.M)
        self.assertEqual(sorted(skapade), sorted(NYA + ERSATTA + ["zeus_selftest_rapport_uppfoljning_319", "zeus_projektanalys_delsvar_spara"]))

    def test_kallkontrollen_fore_all_ddl(self):
        forsta_ddl = min(MIG.index(s) for s in ("create table", "create or replace function", "create or replace trigger",
                                                "alter table", "create policy"))
        self.assertLess(MIG.index("do $kalla319$"), forsta_ddl)
        fore = MIG[:forsta_ddl]
        for namn in ERSATTA:
            self.assertRegex(fore, r"\('%s\([a-z,]*\)', '%s', '%s'\)" % (re.escape(namn), md5(funktion(M318, namn)),
                                                                        md5(funktion(MIG, namn))), namn)
        for namn in OVRIGA_318:
            self.assertRegex(fore, r"\('%s\([a-z,]*\)', '%s'\)" % (re.escape(namn), md5(funktion(M318, namn))), namn)
        for namn in NYA + ["zeus_selftest_rapport_uppfoljning_319"]:
            self.assertRegex(fore, r"\('%s\([a-z,]*\)', '%s'\)" % (re.escape(namn), md5(funktion(MIG, namn))), namn)
        delsvar = funktion(MIG, "zeus_projektanalys_delsvar_spara")
        self.assertEqual(md5(funktion(M318, "zeus_projektanalys_delsvar_spara")), DELSVAR_318)
        self.assertEqual(md5(funktion(M318, "zeus_selftest_rapport_loppande_318")), ST318[0])
        self.assertIn("v is distinct from '%s' then" % DELSVAR_318, fore)
        self.assertIn("v is distinct from '%s' then" % md5(delsvar), fore)
        self.assertIn("v not in ('%s', '%s')" % ST318, fore)
        # Qodo 4: båda triggrarna prövas med tgattr (UPDATE OF status).
        self.assertEqual(fore.count("t.tgattr::text = (select attnum::text from pg_attribute"), 2)
        self.assertIn("'e382486a46493fbab26002c463da3b6e'", fore)
        for text in ("har andra kolumner", "har andra regler", "saknar RLS", "har andra policyer", "har en okänd trigger",
                     "Ingenting ändrat."):
            self.assertIn(text, fore)
        self.assertNotRegex(fore, r"'TRIG319_OKAND'")

    def test_318s_funktioner_kopierade_i_sin_helhet(self):
        # Varje rad i 318:s version står kvar utom de rader som 319 byter; varje tillagd rad är märkt 319 eller en kommentar.
        byts = {"zeus_projektanalys_begar": 4, "zeus_projektanalys_ur_uppdrag": 2,
                "zeus_projektanalys_avsnitt_skriv_318": 2, "zeus_projektanalys_ur_misslyckat_318": 1}
        for namn, n in byts.items():
            gammal, ny = funktion(M318, namn).split("\n"), funktion(MIG, namn).split("\n")
            diff = list(difflib.ndiff(gammal, ny))
            borta = [r[2:] for r in diff if r.startswith("- ")]
            tillagda = [r[2:] for r in diff if r.startswith("+ ")]
            self.assertEqual(len(borta), n, (namn, borta))
            for rad in tillagda:
                self.assertTrue("319" in rad or rad.strip().startswith("--"), (namn, rad))
        begar = funktion(MIG, "zeus_projektanalys_begar")
        self.assertIn("least(16000, v_tak - length(v_fore) - length(v_efter))", begar)
        self.assertIn("insert into zeus_projektanalys_fortsattning (task_id, project_id, mall_version, avsnitt)", begar)
        self.assertNotIn("zeus_projektanalys_fortsattning_318", begar)
        ur = funktion(MIG, "zeus_projektanalys_ur_uppdrag")
        self.assertIn("j := zeus_projektanalys_fortsatt_319(p, new.id, j);", ur)
        self.assertNotIn("new.goal, j)", ur)
        self.assertNotIn("sqlerrm, 300", ur)
        self.assertIn("'kod', sqlstate,", ur)
        self.assertIn("zeus_projektanalys_nekad_orsak_319(p, v_omg, sqlstate, sqlerrm)", ur)
        self.assertLess(ur.index("zeus_projektanalys_fortsatt_319"), ur.index("zeus_baslinje_kontroll"))
        skriv = funktion(MIG, "zeus_projektanalys_avsnitt_skriv_318")
        # Qodo 3: låset före statuskontrollen.
        self.assertLess(skriv.index("where id = p_task for update;"), skriv.index("if p_kalla in ('lopande', 'delsvar') and t.status"))
        self.assertLess(skriv.index("where id = p_task for update;"), skriv.index("insert into zeus_projektanalys_avsnitt"))

    def test_fortsattningen_lasar_aldrig_malet(self):
        fortsatt = funktion(MIG, "zeus_projektanalys_fortsatt_319")
        self.assertNotIn("goal", fortsatt)
        self.assertIn("from zeus_projektanalys_fortsattning f where f.task_id = p_task and f.project_id = p", fortsatt)
        block = funktion(MIG, "zeus_projektanalys_fortsattning_319")
        self.assertIn("if length(v_text) <= p_budget then", block)
        self.assertIn("v_lage[k] := 'referens';", block)
        self.assertIn("e.data ? 'kod'", block)

    def test_mallarna_tacker_237_och_265(self):
        # Varje raise i prövningen (237, 265) och i ur_uppdrag har en mall; bara kodens egna värden fångas.
        orsak = funktion(MIG, "zeus_projektanalys_nekad_orsak_319")
        monster = re.findall(r"\(\d+, '(\^zeus_spärr: (?:[^']|'')*\$)',", orsak)
        self.assertGreater(len(monster), 40)
        kallor = [funktion(M237, n) for n in ("zeus_pastaende_kontroll", "zeus_pastaenden_kontroll", "zeus_framtid_kontroll",
                                               "zeus_baslinje_kontroll")] + [funktion(M265, "zeus_avsikt_kontroll"),
                                                                           funktion(M318, "zeus_projektanalys_ur_uppdrag")]
        for body in kallor:
            for m in re.finditer(r"raise exception '((?:[^']|'')*)'", body):
                fmt = m.group(1).replace("''", "'")
                delar = fmt.split("%")
                prov = [delar[0] + "".join(v + d for v, d in zip(val, delar[1:]))
                        for val in itertools.product(("risker", "1"), repeat=len(delar) - 1)]
                self.assertTrue(any(re.fullmatch(mm.replace("''", "'")[1:-1], p) for mm in monster for p in prov), fmt)
        for grupp in re.findall(r"\((\[[^)]*)\)", " ".join(monster)):
            self.assertRegex(grupp, r"^\[(a-z_|a-z_\]\[a-z_\.0-9|0-9)\]")

    def test_sokvagen_kortas_till_120_tecken_i_mallarna(self):
        # Gemini på #832: 237:s och 265:s mallar kortar sökvägen med left(..., 120); 319 godtar en sökväg i utdraget som
        # är exakt lika eller lika i de första 120 tecknen, och skriver då bara de 120 tecknen.
        self.assertIn("raise exception 'zeus_spärr: citatet \"%\" står inte i %', left(k ->> 'citat', 80), left(k ->> 'sokvag', 120);",
                      funktion(M237, "zeus_pastaende_kontroll") + M237)
        avsikt = funktion(M265, "zeus_avsikt_kontroll")
        self.assertIn("left(k ->> 'citat', 80), nk.nyckel, left(k ->> 'sokvag', 120);", avsikt)
        self.assertIn("nk.nyckel, left(k ->> 'sokvag', 120);", avsikt)
        orsak = funktion(MIG, "zeus_projektanalys_nekad_orsak_319")
        self.assertIn("and (u.sokvag = g[x.sokvag] or left(u.sokvag, 120) = left(g[x.sokvag], 120))", orsak)
        self.assertIn("case when u.sokvag = g[x.sokvag] then g[x.sokvag] else left(g[x.sokvag], 120) end", orsak)
        self.assertIn("en sökväg längre än 120 tecken prövas inte rätt", funktion(MIG, "zeus_selftest_rapport_uppfoljning_319"))

    def test_delsvaret_kraver_workern(self):
        # Codex på #832: claimed_by prövas under radlåset, nej med orsak och händelse; 318:s självtest anropar den nya.
        d = funktion(MIG, "zeus_projektanalys_delsvar_spara")
        self.assertIn("create or replace function zeus_projektanalys_delsvar_spara(p_task uuid, p_text text, p_worker uuid)", d)
        self.assertLess(d.index("for update;"), d.index("t.claimed_by is distinct from p_worker"))
        self.assertLess(d.index("t.claimed_by is distinct from p_worker"), d.index("zeus_projektanalys_text_spara_318("))
        self.assertIn("'projektanalys_delsvar_nekad'", d)
        self.assertNotIn("raise", d)
        self.assertIn("'p_worker': worker_id", (ROOT / "worker_v1_2.py").read_text(encoding="utf-8").replace('"', "'"))

    def test_237s_sjalvtest_far_den_fasta_orsaken(self):
        # Bara ett tillagt godtaget nej; den gamla texten godtas fortfarande, och återställningen tar bort tillägget.
        self.assertIn("'06dfeef071913a5948fdade040e33ee7', '0fe6ec57eab07715de86ba0a74a9d1aa'", MIG.split("$kalla319$")[1])
        self.assertIn("or data ->> 'orsak' = 'zeus_spärr: citatet \"…\" står inte i …'  -- 319: den fasta orsaken$n$);", MIG)
        self.assertIn("$g$or data ->> 'orsak' like '%citatet \"export function AdminPanel() påhittad\" står inte i src/App.tsx%'$g$);", ATER)
        self.assertIn("<> '06dfeef071913a5948fdade040e33ee7'", ATER.split("do $efter_ater319$", 1)[1])

    def test_rattigheter(self):
        self.assertEqual(re.findall(r"^grant execute.*$", MIG, re.M),
                         ["grant execute on function zeus_projektanalys_delsvar_spara(uuid, text, uuid) to service_role;"])
        self.assertIn("revoke all on function zeus_projektanalys_delsvar_spara(uuid, text, uuid) from public, anon, authenticated;", MIG)
        for namn in NYA + ERSATTA + ["zeus_selftest_rapport_uppfoljning_319"]:
            self.assertRegex(MIG, r"revoke all on function %s\([^)]*\) from public, anon, authenticated, service_role;" % namn)
        self.assertIn("alter table zeus_projektanalys_fortsattning enable row level security;", MIG)
        self.assertIn("using (public.is_admin())", MIG)
        self.assertIn("revoke all on zeus_projektanalys_fortsattning from public, anon, authenticated, service_role;", MIG)
        self.assertIn("grant select on zeus_projektanalys_fortsattning to authenticated;", MIG)

    def test_omforsoket(self):
        self.assertIn("create or replace trigger zeus_projektanalys_ur_uppdrag_z319 after update of status on agent_tasks", MIG)
        self.assertIn("for each row when (old.status in ('claimed', 'running', 'waiting_approval') and new.status = 'pending'", MIG)
        self.assertIn("'resultat', old.forsok);", funktion(MIG, "zeus_projektanalys_ur_omforsok_319"))
        self.assertIn("and not (p_forsok is not null and p_forsok < coalesce(t.forsok, 0)) then",
                      funktion(MIG, "zeus_projektanalys_avsnitt_skriv_318"))
        self.assertIn("case when old.status in ('pending', 'failed') then greatest(old.forsok - 1, 0)",
                      funktion(MIG, "zeus_projektanalys_ur_misslyckat_318"))

    def test_aterstallningen(self):
        for namn in ERSATTA:
            self.assertEqual(funktion(ATER, namn), funktion(M318, namn), namn)
        fore = ATER.split("do $ater319$", 1)[0]
        self.assertIn("okänd källtext", fore)
        for namn in ERSATTA:
            self.assertIn("'%s', '%s')" % (md5(funktion(M318, namn)), md5(funktion(MIG, namn))), fore)
        for namn in NYA + ["zeus_selftest_rapport_uppfoljning_319"]:
            self.assertRegex(fore, r"\('%s\([a-z,]*\)', '%s'\)" % (re.escape(namn), md5(funktion(MIG, namn))), namn)
        # Qodo 4: tgattr för båda triggrarna, och 319:s villkor som i migrationen.
        self.assertEqual(fore.count("t.tgattr::text = (select attnum::text from pg_attribute"), 2)
        trig = re.findall(r"EXECUTE '\), '\\s\+', '', 'g'\)\) = '([0-9a-f]{32})'", MIG)
        self.assertEqual(len(trig), 2)
        self.assertIn(trig[1], fore)
        rader = [r for _, r in z.destruktiva_rader(ATER)]
        self.assertEqual(len(rader), 6)
        # Uppföljningen av 319 (Qodo Medium på #832): workerns signatur står kvar ordagrant som i 319 (samma md5 och
        # rättigheter), så att en ny worker inte bryts av återställningen; efterkontrollen kräver 319:s md5.
        self.assertNotIn("drop function if exists zeus_projektanalys_delsvar_spara(uuid, text, uuid);", rader)
        ny = re.search(r"^create or replace function zeus_projektanalys_delsvar_spara\(p_task uuid, p_text text, p_worker uuid\).*?^end \$\$;",
                       MIG, re.S | re.M).group(0)
        self.assertEqual(hashlib.md5(ny[ny.index(" as $$") + 6:ny.rindex("$$")].encode("utf-8")).hexdigest(),
                         "8db0bd2ab500625526cd17c1ee7cab75")
        self.assertIn(ny, ATER)
        self.assertIn("grant execute on function zeus_projektanalys_delsvar_spara(uuid, text, uuid) to service_role;", ATER)
        self.assertIn("-- isolerat-prov: kvar funktion public.zeus_projektanalys_delsvar_spara\n", ATER)
        self.assertIn("'zeus_projektanalys_delsvar_spara(uuid,text,uuid)'::regprocedure) <> '8db0bd2ab500625526cd17c1ee7cab75'",
                      ATER.split("do $efter_ater319$", 1)[1])
        self.assertNotIn("to_regprocedure('zeus_projektanalys_delsvar_spara(uuid,text,uuid)') is not null\n",
                         ATER.split("do $efter_ater319$", 1)[1])
        self.assertIn('[ "$a319k" = "ater319:8db0bd2ab500625526cd17c1ee7cab75:nekad:1:1:delsvar|st319:11/11 sig:0 " ]', KEDJA)
        # 318:s delsvar ordagrant med samma rättigheter.
        self.assertIn(funktion(M318, "zeus_projektanalys_delsvar_spara"), ATER)
        self.assertIn("grant execute on function zeus_projektanalys_delsvar_spara(uuid, text) to service_role;", ATER)
        self.assertTrue(all(r.startswith("drop ") and " if exists " in r for r in rader))
        self.assertFalse(any("table" in r or "guard" in r for r in rader))
        efter = ATER.split("do $efter_ater319$", 1)[1]
        for namn in ERSATTA:
            self.assertIn("<> '%s'" % md5(funktion(M318, namn)), efter)

    def test_mutationsprov_och_kedjan(self):
        self.assertEqual(len(re.findall(r"^select pg_temp\.(mutera319|rott)\(", PROV, re.M)), 25)
        self.assertIn("rapport_uppfoljning_319.sql", KEDJA)
        self.assertIn('if [ "$(basename "$f")" = "319_rapport_uppfoljning.sql" ]; then m319="$f"; continue; fi', KEDJA)
        self.assertIn("st319:11/11", KEDJA)
        self.assertIn("st318:19/19", KEDJA)
        self.assertIn('[ "$k319" = "7" ]', KEDJA)
        # Codex på #832 (6899884913): ett självtest som kastar är rött, en lista som inte kan läsas stoppar provet, och
        # grinden har ett negativt prov.
        roda = KEDJA[KEDJA.index("roda319() {"):KEDJA.index("r319fore=$(roda319")]
        self.assertNotIn("2>&1); then", roda.split("nyroda319() {")[0].split("for t in")[1])
        self.assertIn('echo "!lista: kunde inte läsas', roda)
        self.assertIn('echo "!lista: tom"', roda)
        self.assertIn('if u319=$(psql -X -q -v ON_ERROR_STOP=1', roda)
        self.assertIn("kastade ett fel", roda)
        self.assertIn("raise exception 'kast319 efter migrationen'", KEDJA)
        self.assertIn("negativt prov 3/3", KEDJA)
        # Qodo Low på #832: listfrågans eget fel, inget nytt "select 1".
        self.assertNotIn('-c "select 1" 2>&1', roda)
        self.assertIn('2>&1 >"$lf319"); then', roda)
        self.assertNotIn('-c "select 1 from $t() where ok is not true limit 1" 2>/dev/null)" ]', KEDJA)
        self.assertIn('[ "$t319" = "3" ]', KEDJA)
        # Codex på #832: project_id-indexet krävs av källkontrollen och prövas med en egen körning och mutation.
        self.assertIn('[ "$iu" = "stannade" ] && [ "$ie" = "$6" ] && [ "$imu" = "gick igenom" ]', KEDJA)
        self.assertIn('"$idx319" "idx:false"', KEDJA)
        self.assertIn('alter column skapad_at drop default', KEDJA)
        self.assertIn("create index if not exists zeus_projektanalys_fortsattning_project_id_idx on zeus_projektanalys_fortsattning (project_id);", MIG)
        self.assertIn("'319: tabellen zeus_projektanalys_fortsattning har andra index (%) före ändringen. Ingenting ändrat.'", MIG)
        self.assertIn("drop index zeus_projektanalys_fortsattning_project_id_idx;", PROV)
        self.assertNotIn("drop index", ATER)
        self.assertIn('[ "$l319" = "ja:nekad:0" ] && [ "$l319m" = "nej:sparad:1" ]', KEDJA)
        self.assertIn("supabase/rollback/319_rapport_uppfoljning.sql", KEDJA)
        # 319 prövas efter 318:s prov.
        self.assertLess(KEDJA.index('[ "$t318" = "7" ]'), KEDJA.index("db319="))

    def test_status(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        # Före drift under ej_i_drift, efter kvittot under i_drift; aldrig båda listorna.
        self.assertNotEqual("319" in status["ej_i_drift"], "319" in status["i_drift"])
        ordning = status["driftordning"]["319"]
        self.assertTrue(ordning.startswith("Kräver 318, som är i drift."))
        self.assertIn("318", status["i_drift"])
        self.assertIn("C-listad", ordning)
        self.assertIn("Advisors väntas bli 20/0/160/1 från 20/0/160/1", ordning)
        self.assertEqual(set(z.forutsattningar("319", MIG, status)), {"318"})
        drift_ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))
        if "319" in drift_ja["migrationer"]:
            self.assertEqual(drift_ja["migrationer"]["319"]["sql_sha256"],
                             hashlib.sha256((ROOT / "supabase/migrations/319_rapport_uppfoljning.sql").read_bytes()).hexdigest())
        else:
            self.assertIn("319", status["ej_i_drift"])
            self.assertTrue(ordning.endswith("Ej i drift; drift-ja saknas i DRIFT_JA.json."))


if __name__ == "__main__":
    unittest.main()
