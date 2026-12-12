"""366: ägarens svar om avsikten läses också med punkt eller blanksteg efter frågans nummer, ett oläst svar blir ett
ärende i stället för en ny fråga, och ägarens redan givna svar för Elpriskollen förs in (Tobias 2026-11-26 cirka 14:15
CET: "Denna har jag svarat på flera gånger Elpriskollens nio frågor i Beslutskön (en rad per fråga)."). Statiska prov av
migrationen, återställningen, kedjan, listorna, driftordningen, reservationen och ägarbeslutet; databasprovet är
tests/db/avsikt_tolka_366.sh.

Läget i drift 2026-11-26: frågan "Elpriskollen: ägarens avsikt (9 frågor)" besvarad fyra gånger sedan 23/11, varje gång
med resultatet "Inget svar kunde läsas", eftersom zeus_avsikt_tolka (265) krävde kolon, likhetstecken eller parentes
efter frågans nummer."""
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
import sys as _sys
from pathlib import Path as _Path
_sys.path.insert(0, str(_Path(__file__).resolve().parent))
import privat  # noqa: E402  ägarbesluten ligger i Carneteg/Zeus-private (Tobias 2026-12-10)

MIG_NAMN = "366_avsikt_tolka_punkt.sql"
MIG = (ROOT / "supabase/migrations" / MIG_NAMN).read_text(encoding="utf-8")
ATER = (ROOT / "supabase/rollback" / MIG_NAMN).read_text(encoding="utf-8")
M265 = (ROOT / "supabase/migrations/265_agarens_avsikt.sql").read_text(encoding="utf-8")
M332 = (ROOT / "supabase/migrations/332_kort_startunderlag.sql").read_text(encoding="utf-8")
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
PROV = (ROOT / "tests/db/avsikt_tolka_366.sh").read_text(encoding="utf-8")

# md5 av pg_get_functiondef i en PG16-kedja i driftens ordning (scripts/isolerat_prov.bas_ordning); driften är inte läst.
FORE = {"zeus_avsikt_tolka(text[],text)": "3adaf5592eefba457702a3ce7ac02377",
        "zeus_avsikt_svar()": "94241275eff241f73be7c07d20210167",
        "zeus_avsikt_fraga(uuid,text[])": "0dd87fa43d614a8c2b9dbe2ffa0a7c49",
        "zeus_selftest_avsikt_265()": "186d7759e21f38cc9e4db3ffe04ad900"}  # 332:s källa
EFTER = {"zeus_avsikt_tolka(text[],text)": "b5768a79d044911c29937a4ef163e208",
         "zeus_avsikt_svar()": "5085e4566b87739d8dde10a5da1e9231",
         "zeus_avsikt_fraga(uuid,text[])": "990f2d56b4b510ae3b6fe37ee3ab153d",
         "zeus_selftest_avsikt_265()": "9660b83b5e46d2f5212c95283dc35b87"}
NYA = ("zeus_avsikt_rader_366(text)", "zeus_avsikt_vilar_366(uuid)", "zeus_avsikt_olast_366(uuid,text[])", "zeus_avsikt_infor_366(uuid)",
       "zeus_selftest_avsikt_tolka_366()")
SVAR = "94915ccc-8f85-475f-9d6c-4a6c026c0eda"
PROJEKT = "34892b56-244f-4bb0-b2f0-b39827af8644"
# Ägarens svar 2026-11-25, rad för rad. Raderna får stå i självtestet och i provet, men aldrig i migrationens datasteg.
SVAR25 = ("1. Att pröva ända till ända, det vill säga från ide till produktion och sedan försäljning", "2. Privatkunder",
          "3. D", "4. A", "5. B", "6. A", "7. Att jag tjänar minst 1 krona på det", "8. Ja  - C", "9. Ja Admin A")


def funktion(namn, text=MIG):
    i = text.index("create or replace function " + namn + "(")
    return text[i:text.index("$$;", i) + 3]


def kropp265(namn):
    """Funktionens kropp i 265, utan huvudet."""
    f = funktion(namn, M265)
    return f[f.index("declare"):]


class Migration366(unittest.TestCase):
    def test_kallkontroll_fore_allt(self):
        forsta = MIG.index("do $kalla366$")
        self.assertLess(forsta, MIG.index("create or replace function"))
        kalla = MIG[forsta:MIG.index("end $kalla366$;")]
        for namn in FORE:
            self.assertIn("('public.%s', '%s', '%s'," % (namn, FORE[namn], EFTER[namn]), kalla)
        for namn in NYA:
            self.assertRegex(kalla, re.escape("('public.%s', '" % namn) + "[0-9a-f]{32}'")
        self.assertIn("okänd källa för % (md5 %); ingenting ändrat", kalla)
        self.assertIn("oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat", kalla)
        self.assertIn("265:s trigger zeus_avsikt_svar på zeus_agarbeslut saknas eller är avstängd; ingenting ändrat", kalla)
        self.assertIn("to_regprocedure('public.zeus_arende_oppna(jsonb)') is null", kalla)
        # Slutkontrollen: alla sju funktioner har 366:s källa och ingen API-roll.
        slut = MIG[MIG.index("do $slut366$"):MIG.index("end $slut366$;")]
        for namn in list(FORE) + list(NYA):
            self.assertIn("('public.%s', '" % namn, slut)
        for md5 in EFTER.values():
            self.assertIn(md5, slut)
        self.assertNotRegex(MIG, r"@[A-Z]+@")

    def test_inga_andra_funktioner_ersatts(self):
        namn = re.findall(r"^create or replace function (\w+)\(", MIG, re.M)
        self.assertEqual(namn, ["zeus_avsikt_rader_366", "zeus_avsikt_tolka", "zeus_avsikt_vilar_366", "zeus_avsikt_olast_366", "zeus_avsikt_fraga",
                                "zeus_avsikt_svar", "zeus_avsikt_infor_366", "zeus_selftest_avsikt_tolka_366"])
        for s in ("create table", "alter table", "create trigger", "drop trigger", "cron.", "insert into zeus_installningar",
                  "create or replace view", "create policy"):
            self.assertNotIn(s, MIG, s)
        # 265 är fortfarande den senaste källan för de tre funktionerna (ingen migration mellan 265 och 366 ersätter dem).
        for f in sorted((ROOT / "supabase/migrations").glob("[0-9][0-9][0-9]_*.sql")):
            if f.name in ("265_agarens_avsikt.sql", MIG_NAMN):
                continue
            t = f.read_text(encoding="utf-8")
            for n in ("zeus_avsikt_tolka", "zeus_avsikt_svar", "zeus_avsikt_fraga"):
                self.assertNotRegex(t, r"(?i)create or replace function (public\.)?%s\(" % n, f.name)

    def test_tolkningen(self):
        f = funktion("zeus_avsikt_tolka")
        self.assertIn(r"'^([0-9]{1,3})\s*[:=).–—-]+\s*(\S.*)$'", f)
        # Granskningen av 366 (B2): ett svar får aldrig hamna på fel fråga.
        self.assertIn("continue when v_bart and v_antal = 0;", f)
        self.assertIn("continue when v_bart and not v_traff and v !~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])';", f)
        # Runda fyra (M1): en vitlista. En numrerad rad läses som fritext bara när svaret börjar med en versal A–Ö;
        # ja och nej bara på en fråga med alternativ, och bekräfta bara ensamt.
        self.assertIn("continue when v_nr and not v_traff and v !~ '^[A-ZÅÄÖ]'\n"
                      "                  and not (v_antal > 0 and v ~* '^(ja|nej)(?![a-zåäöA-ZÅÄÖ0-9_-])')\n"
                      "                  and v !~* '^bekräfta\\s*[.!]?$';", f)
        self.assertNotIn("'^[0-9a-zåäö]'", f)
        # Runda tre (L1): bokstäver utanför frågans alternativ läses inte.
        self.assertIn("        elsif m is not null then\n          continue;", f)
        self.assertIn("        else\n          continue;  -- bokstäver som inte alla finns bland frågans alternativ", f)
        self.assertIn("continue when (select count(*) from unnest(ks) x where x = ks[i]) > 1;", f)  # en nyckel två gånger
        self.assertIn("for r in select x from zeus_avsikt_rader_366(p_text) x loop", f)
        rader = funktion("zeus_avsikt_rader_366")
        self.assertIn("regexp_split_to_table(replace(coalesce(p_text, ''), chr(160), ' '), E'[\\n;]')", rader)
        self.assertIn(r"'^([a-zåäö_]+)\s*[:=)]\s*(.+)$', 'i'", f)  # nyckelnamn som i 265
        self.assertIn("if i between 1 and cardinality(p_nycklar) then k := p_nycklar[i]; end if;", f)
        self.assertIn("if v_antal > 0 then", f)
        # Bokstäverna prövas bara inom frågans alternativ, och bara med avgränsare efter bokstaven.
        self.assertIn(r"'^([a-f])\s*(?:[),.:]\s*|\s+[–—-]\s+|$)(.*)$', 'i'", f)
        self.assertIn("if m is not null and ascii(lower(m[1])) - 96 <= v_antal then", f)
        self.assertIn("string_agg(n.alternativ[ascii(x) - 96], ' och ' order by o)", f)
        self.assertIn("bool_and(ascii(x) - 96 <= v_antal) and count(distinct x) = count(*)", f)
        self.assertIn("~* ('^' || m[1] || '(?![a-zåäöA-ZÅÄÖ0-9_])')", f)
        self.assertIn("lower(n.nyckel) like lower(m[2]) || '%' or lower(n.etikett) like lower(m[2]) || '%'", f)
        self.assertIn("language plpgsql stable set search_path = public", f)
        self.assertNotIn("security definer", f)

    def test_svaret_och_fragan_ar_265_med_markta_andringar(self):
        # Kopiorna är 265:s funktioner rad för rad; bara rader märkta 366 (och det som hör till dem) har tillkommit.
        for namn, nya in (("zeus_avsikt_fraga", 6), ("zeus_avsikt_svar", 20)):
            gammal = kropp265(namn).splitlines()
            ny = funktion(namn)
            ny = ny[ny.index("declare"):].splitlines()
            kvar = list(ny)
            saknas = []
            for rad in gammal:
                if rad in kvar:
                    kvar.remove(rad)
                else:
                    saknas.append(rad)
            self.assertLessEqual(len(kvar), nya, (namn, kvar))
            # 265:s rader finns kvar, utom dem som 366 skriver om (resultatets första gren i svaret).
            self.assertLessEqual(len(saknas), 2 if namn == "zeus_avsikt_svar" else 0, (namn, saknas))
        fraga = funktion("zeus_avsikt_fraga")
        self.assertIn("  if zeus_avsikt_vilar_366(p) then\n    return v_id;\n  end if;", fraga)
        self.assertLess(fraga.index("select id into v_id from zeus_agarbeslut"), fraga.index("if zeus_avsikt_vilar_366(p) then"))
        self.assertLess(fraga.index("if zeus_avsikt_vilar_366(p) then"), fraga.index("insert into zeus_agarbeslut"))
        svar = funktion("zeus_avsikt_svar")
        self.assertIn("if not zeus_agarens_session() then", svar)
        # M1: ärendet öppnas för olästa rader också när andra rader lästes; lästa rader räknas i slingan.
        self.assertIn("    v_arende := zeus_avsikt_olast_366(new.id, v_lasta);\n", svar)
        self.assertIn("      v_lasta := v_lasta || t.rad;  -- 366\n    end loop;", svar)
        self.assertIn("' Resten av ditt svar kunde inte läsas automatiskt och ligger ordagrant i ett ärende hos Claude", svar)
        # Ett tomt ja ger 265:s meddelande ordagrant.
        gammalt = "'Inget svar kunde läsas (skriv en rad per fråga, till exempel \"3: a\"). Frågan ställs igen när något beror på den.'"
        self.assertIn(gammalt, svar)
        self.assertIn(gammalt, M265)
        self.assertIn("'Inget svar kunde läsas automatiskt. Ditt svar ligger ordagrant i ett ärende hos Claude", svar)
        self.assertNotIn("drop trigger", MIG)

    def test_265s_sjalvtest_ersatts_med_exakta_textersattningar(self):
        block = MIG[MIG.index("do $st265$"):MIG.index("end $st265$;")]
        i = M332.rindex("CREATE OR REPLACE FUNCTION public.zeus_selftest_avsikt_265()")
        st332 = M332[i:M332.index("$function$;", i)]
        fore = re.findall(r"\$f\$(.*?)\$f\$", block, re.S)
        self.assertEqual(len(fore), 3)
        for f in fore:  # varje text finns exakt en gång i 332:s källa
            self.assertEqual(st332.count(f), 1, f[:60])
        self.assertIn("if n <> 1 then\n      raise exception 'zeus_spärr: 366: ersättning % i zeus_selftest_avsikt_265 träffar % ställen (väntat 1)'", block)
        self.assertIn("if md5(d) = '%s' then\n    return;" % EFTER["zeus_selftest_avsikt_265()"], block)
        for s in ("2: Vuxna i Stockholm; 8: a, med väntelista", """is distinct from '["4: bekräfta", "okänd: x"]'::jsonb""",
                  "perform zeus_arende_uppdatera(z.id, 'lost', 'Prov 265: raderna är lästa.') from zeus_arende z"):
            self.assertIn(s, block)
        self.assertNotIn("create or replace function zeus_selftest_avsikt_265", MIG.lower())
        self.assertNotIn("elpris", block.lower())

    def test_arendet(self):
        f = funktion("zeus_avsikt_olast_366")
        for s in ("'klass', 'arbete'", "'kalla', 'avsikt'", "'signatur', 'avsikt:olast:' || fr.project_id::text", "'ansvarig', 'claude'",
                  "zeus_arende_oppna(jsonb_build_object(", "'kommentar', b.kommentar", "'olasta', to_jsonb(v_olasta)", "Fråga inte ägaren igen.",
                  "from zeus_avsikt_rader_366(b.kommentar) with ordinality u(x, o)", "where not (x = any(coalesce(p_lasta, '{}'))) order by o",
                  "if cardinality(v_olasta) = 0 then\n    return null;", "Olästa rader, ordagrant:", "Hela svaret, ordagrant:",
                  # runda tre (L2): ett öppet ärende skrivs inte över; ett nytt svar läggs till sist med datum
                  "if a.id is not null then", "where s - 'tid' = v_svar) then\n      return a.id;", "'beskrivning', left(a.beskrivning || E'\\n\\nYtterligare ett svar ' || v_tid",
                  "coalesce(a.underlag -> 'svar', '[]'::jsonb) || (v_svar || jsonb_build_object('tid', v_tid))"):
            self.assertIn(s, f)
        v = funktion("zeus_avsikt_vilar_366")
        self.assertIn("a.kalla = 'avsikt' and a.signatur = 'avsikt:olast:' || p::text and a.status in ('oppen', 'pagar')", v)

    def test_inforandet_hardkodar_inte_svaret(self):
        f = funktion("zeus_avsikt_infor_366")
        for s in ("b.bunt is distinct from 'agarens_avsikt' or b.svar is distinct from 'ja' or b.besvarad_at is null",
                  "b.status is distinct from 'verkstalld'", "(coalesce(b.resultat, '') not like 'Inget svar kunde läsas%'", "b.project_id is distinct from fr.project_id",
                  "if v_olost and not zeus_avsikt_vilar_366(fr.project_id) then\n    v_arende := zeus_avsikt_olast_366(p_svar, v_lasta);", "if not v_olost then",
                  "for t in select * from zeus_avsikt_tolka(fr.nycklar, b.kommentar) loop",
                  "continue when t.varde ~* '^\\s*bekräfta';", "continue when not (t.nyckel = any(v_okanda));",
                  "perform zeus_avsikt_spara(fr.project_id, t.nyckel, t.varde, 'agaren',",
                  "Infört av migration 366 '", "'efter rättad tolkning, med ägarens drift-ja.]', null, p_svar);",
                  "set status = 'inaktuell'", "Du behöver inte svara igen.", "perform zeus_arende_uppdatera(v_arende, 'lost',"):
            self.assertIn(s, f)
        # Inga claims och ingen ägarsession i införandet eller i migrationens datasteg.
        steg = MIG[MIG.index("do $infor366$"):MIG.index("end $infor366$;")]
        for text in (f, steg):
            for s in ("request.jwt", "set_config(", "session authorization", "svar_backfill", "session_replication_role"):
                self.assertNotIn(s, text, s)
        self.assertIn("c_svar constant uuid := '%s';" % SVAR, steg)
        self.assertEqual(steg.count("j := zeus_avsikt_infor_366(c_svar);"), 1)
        self.assertIn("raise notice '366: ägarens svar 2026-11-25 infört som ägarens avsikt (%): %.", steg)
        # Runda fyra (M2): grön drift betyder att svaret är infört. Bara en saknad rad och ett redan infört svar går vidare.
        self.assertLess(steg.index("if not exists (select 1 from zeus_agarbeslut where id = c_svar) then"), steg.index("j := zeus_avsikt_infor_366(c_svar);"))
        self.assertIn("finns inte i den här databasen', c_svar;\n    return;", steg)
        for s in ("if j ->> 'status' = 'hoppad' then\n    raise exception 'zeus_spärr: 366: ägarens svar (%) kan inte föras in: %.",
                  "if cardinality(v_kvar) > 0 and v_arende is null then\n    raise exception 'zeus_spärr: 366: ägarens svar (%) gav inte alla frågans nycklar:",
                  "if v_vantar is not null and v_arende is null then\n    raise exception 'zeus_spärr: 366: avsiktsfrågan % väntar fortfarande på ägaren efter införandet, utan öppet ärende.",
                  "DELVIS infört: % nycklar införda nu (%), saknas: %. Resten av svaret ligger i ärende % hos claude",
                  "redan infört; alla frågans nycklar gäller"):
            self.assertIn(s, steg)
        self.assertEqual(steg.count("raise exception"), 3)
        # Svaret står bara i självtestet (som provfall), aldrig i datasteget eller i de funktioner som skriver.
        utan_st = MIG.replace(funktion("zeus_selftest_avsikt_tolka_366"), "")
        for rad in SVAR25:
            if len(rad) > 6:
                self.assertNotIn(rad, utan_st, rad)
        self.assertNotIn(PROJEKT, MIG)  # den väntande frågan hittas på projektet i raden, inte på ett id i filen
        self.assertNotIn("4f531837-9794-4090-94e3-576d36532ce9", utan_st.split("-- ====", 1)[1])

    def test_sjalvtestet_och_rattigheter(self):
        st = funktion("zeus_selftest_avsikt_tolka_366")
        self.assertEqual(st.count("raise exception 'zeus_selftest_rollback';"), 1)
        self.assertIn("exception when others then\n    if sqlerrm <> 'zeus_selftest_rollback' then", st)
        self.assertEqual(len(re.findall(r"^    '\d+\. ", st, re.M)), 10)
        for rad in SVAR25:
            self.assertIn(rad, st, rad)
        for rad in ("3. A och D", "8 Ja, för att se el' || E'priserna och reklamföring", "9 A", "2026 ska vi vara klara", "10 kronor per månad",
                    "1. Att pröva ända till ända", "3. e-handel med provision", "99999999999: långt tal",
                    # granskarens indata (B2, M1 och punkt 1)
                    r"2. Privatkunder\n7. Att jag tjänar pengar inom\n2 år", "7. minst 100 kr; 2 år", r"1. ett\n1. två", "1.5 miljoner användare",
                    "2 personer i varje hushåll", r"1. Syfte är att testa\nMålgrupp är privatpersoner\n3. D", "6. A la carte", "3. a, b, z", "3. A/D",
                    "'3.' || chr(160) || 'D'", "perform zeus_arende_uppdatera(ar, 'pagar', null);",
                    # runda tre: granskarens motexempel (B1, L1) och två olästa svar i rad (L2)
                    r"1. Vi lanserar under\n2. kvartalet nästa år\n3. D", r"1. Vi lanserar under\n2.kvartalet nästa år", "1. 5 miljoner", "(5, E'9 D', '')",
                    "(5, E'4 A la carte', '')", "(5, E'9. D', '')", "(6, E'2: vuxna i Stockholm', '')", "'{svar,1,olasta}'",
                    # runda fyra: granskarens motexempel mot svartlistan (M1) och luckorna i självtestet (L1)
                    '2. "kvartalet" nästa år', "2. (kvartalet nästa år)", "2. [kvartalet]", "2. «kvartalet»", "2. ’kvartalet’", "2. …kvartalet",
                    "2. – kvartalet nästa år", "2. 🙂 kvartalet", r"2. \u200Bkvartalet", "2. émigranter", "2. nej till reklam", "2. ja tack",
                    "2. bekräfta senare", "2. åldersgruppen 20-30", "2. ö-bor", "2. även företag", "(6, E'2. Kvartalet nästa år', 'malgrupp=Kvartalet nästa år')",
                    "3. a och där", r"1. Ett syfte\n3. D\n4: bekräfta\nresten vet jag inte"):
            self.assertIn(rad, st, rad)
        # Granskningen av 366 (B1): zeus_selftest_elpris_bort (071) kräver att ingen funktions källa nämner ordet.
        for namn in [n for n in FORE if n != "zeus_selftest_avsikt_265()"] + list(NYA):
            self.assertNotIn("elpris", funktion(namn.split("(")[0]).lower(), namn)
        # Egna rader: provets projekt skapas i självtestet, och ingen fråga, avsikt eller ärende läses utan projektets id.
        self.assertEqual(st.count("insert into board_projects (name, thesis, status) values ('Avsikt 366 "), 9)
        for m in re.finditer(r"from (zeus_arende|zeus_projekt_avsikt)\b[^;]*?;", st):
            self.assertRegex(m.group(0), r"project_id = p[a-i]\b|project_id in \(pi, pc\)|\bid = (ar|q)\b", m.group(0)[:120])
        for namn in [n for n in FORE if n != "zeus_selftest_avsikt_265()"] + list(NYA):
            self.assertIn("revoke all on function %s from public, anon, authenticated, service_role;"
                          % namn.replace(",", ", "), MIG)
        self.assertNotRegex(MIG, r"(?m)^grant ")
        r = klassa.klassa_text(MIG, MIG_NAMN)
        self.assertEqual(r.klass, "BK-C")
        self.assertEqual(z.transaktionskontroll(MIG), [])
        self.assertEqual(z.transaktionskontroll(ATER), [])
        self.assertEqual(z.sjalvtester(MIG), ["zeus_selftest_avsikt_tolka_366"])

    def test_aterstallningen(self):
        for md5 in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(md5, ATER)
        self.assertIn("har en okänd källa (md5 %). Ingenting ändrat.", ATER)
        self.assertLess(ATER.index("do $kalla366$"), ATER.index("CREATE OR REPLACE FUNCTION public.zeus_avsikt_tolka("))
        for namn in NYA:
            self.assertIn("drop function if exists public.%s;" % namn, ATER)
        # 265:s kroppar ordagrant.
        for namn in ("zeus_avsikt_tolka", "zeus_avsikt_svar", "zeus_avsikt_fraga"):
            self.assertIn("CREATE OR REPLACE FUNCTION public.%s(" % namn, ATER)
            k = kropp265(namn)
            self.assertIn(k[:k.rindex("end $$;")], ATER, namn)
        # 332:s källa för 265:s självtest ordagrant (M1), och inget annat än funktioner rörs.
        i = M332.rindex("CREATE OR REPLACE FUNCTION public.zeus_selftest_avsikt_265()")
        st332 = M332[i:M332.index("$function$;", i)]
        self.assertIn(st332, ATER)
        utan = ATER.replace(st332, "")
        for s in ("delete from", "update zeus_", "insert into", "drop trigger", "truncate", "drop table"):
            self.assertNotIn(s, utan.split("-- 265:s källor, ordagrant.")[0].split("end $kalla366$;")[1] + utan.split("drop function if exists")[1], s)
        self.assertIn("ligger kvar som ägarens avsikt", ATER)

    def test_kedjan_och_listorna(self):
        u = ip.SELFTEST_UPPSKJUTNA
        self.assertEqual([f for f in u if f <= "366_~"][-1], MIG_NAMN)
        self.assertIn('if [ "$(basename "$f")" = "366_avsikt_tolka_punkt.sql" ]; then m366="$f"; continue; fi', KEDJA)
        self.assertIn('elif ! sh "$DIR/avsikt_tolka_366.sh" "$DB"; then echo "prov 366 misslyckades" >&2; fail=1; fi', KEDJA)
        self.assertTrue(KEDJA.endswith("\nexit $fail\n"))
        self.assertFalse(MIG.startswith("-- körs efter:"))
        bas = [f for f in ip.bas_ordning(str(ROOT), 366) if f]
        self.assertIn("supabase/migrations/253_beslutsrouting.sql", bas)
        self.assertIn("supabase/migrations/265_agarens_avsikt.sql", bas)
        self.assertNotIn("supabase/migrations/" + MIG_NAMN, bas)
        self.assertIn("ip.bas_ordning('.', 366)", PROV)
        for f in ("legacy_pass_probe.py", "real_suite_probe.py"):
            t = (ROOT / "docs/reviews/nightly-isolation-2026-11-15" / f).read_text(encoding="utf-8")
            self.assertRegex(t, r"364, ?(?:365, ?)?366(?:, ?3[6-9][0-9])*[)}]", f)

    def test_dbprovet(self):
        self.assertGreaterEqual(len(re.findall(r"^stopp ", PROV, re.M)) + len(re.findall(r"^  stopp ", PROV, re.M)), 5)
        self.assertGreaterEqual(len(re.findall(r"^mut '", PROV, re.M)), 45)
        for rad in SVAR25:
            self.assertIn(rad + "\n", PROV, rad)
        for t in ('test "$t" = " 10/10 10/10"', "'^zeus_selftest_avsikt_tolka_366|passed|10|10$'", "set session authorization authenticator;",
                  "hemsida=Ja, för information", "adminsida=Ja, för att styra och följa projektet", "intaktsmodell=Annonser",
                  "exit_agande=Sälja till ett bolag när det har vuxit", "test \"$r\" = '9 9'", "fel '366 ställde en ny fråga'",
                  "avsikt_agare_265.sql", "ägarens väg 265: 13/13", "(inget_nytt)",
                  # runda fyra (M2): datastegets grenar
                  "finns inte i den här databasen", "kan inte föras in: raden är inte ägarens olästa ja med text på en avsiktsfråga",
                  "gav inte alla frågans nycklar: hemsida, adminsida saknar gällande avsikt", "DELVIS infört: 8 nycklar införda nu (",
                  """'LAGE 8 inaktuell ["2. privatkunder"] ingen'""",
                  # nattpasset med alla sviter före och efter (B1), och skriptet går med bash (L2: ingen $[ i dubbla citattecken)
                  'natt "${DB}_nf" "$TMP/natt.fore" &', 'natt "${DB}_ne" "$TMP/natt.efter" &', "fel \"sviter som var gröna före 366 är röda efter:$RODA\"",
                  "'^zeus_selftest_elpris_bort|passed|'", "fel 'återställningen ändrade rader (de införda avsikterna ska ligga kvar)'",
                  FORE["zeus_avsikt_tolka(text[],text)"], EFTER["zeus_avsikt_tolka(text[],text)"], SVAR, PROJEKT):
            self.assertIn(t, PROV)
        self.assertNotIn("$[", PROV)
        self.assertNotIn("1111111111100", PROV)  # 265:s självtest är 13/13 också i ägarens session (M1)
        self.assertNotIn("filter (where ok is true) from public.$s()", PROV)  # L3: ingen omkörning ursäktar en röd svit
        self.assertNotIn("drop function ' || r.f", PROV)  # inga sviter tas bort före nattpasset

    def test_status_reservation_och_agarbeslut(self):
        status = json.loads((ROOT / "supabase/migrations/STATUS.json").read_text(encoding="utf-8"))
        self.assertNotEqual("366" in status["ej_i_drift"], "366" in status["i_drift"])
        text = status["driftordning"]["366"]
        for ord_ in ("Kräver 253, 265 och 332 (i drift)", SVAR, PROJEKT, "tests/db/avsikt_tolka_366.sh", "supabase/rollback/366_avsikt_tolka_punkt.sql",
                     "zeus_selftest_avsikt_tolka_366 10/10", "Kontroll-SELECT före drift-ja", "Inga claims sätts", "status pagar", "en nyckel som förekommer mer än en gång", "13/13 både i direkt SQL och i ägarens session",
                     "bara när svaret börjar med en versal A–Ö", "Den enda kvarvarande gränsen", "PG17", "45 mutationer",
                     "9074ce1c00e4d7d1d45b0215cd9671d1", "Efterkontroll-SELECT", "torrkörningen i drift (PG17) är första riktiga provet",
                     "hemsida = Ja, för information", "adminsida = Ja, för att styra och följa projektet", "ingen post i DRIFT_JA.json",
                     "Denna har jag svarat på flera gånger Elpriskollens nio frågor i Beslutskön (en rad per fråga)."):
            self.assertIn(ord_, text)
        for d in list(FORE.values()) + list(EFTER.values()):
            self.assertIn(d, text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest(), text)
        self.assertIn(hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest(), text)
        # 366 beror inte på något som inte är i drift (inte 363, 364 eller 365).
        krav = z.forutsattningar("366", MIG, status)
        self.assertEqual(krav, ["253", "265", "332"])
        for nr in krav:
            self.assertIn(nr, status["i_drift"])
        for nr in ("363", "364", "365"):
            self.assertNotRegex(text, r"(?i)(kräver|körs? efter|kör efter)[^.]*\b%s\b" % nr)
        ja = json.loads((ROOT / "supabase/migrations/DRIFT_JA.json").read_text(encoding="utf-8"))["migrationer"]
        if "366" in ja:  # drift-ja:t är bundet till exakt SQL-filen och återställningen
            self.assertEqual(ja["366"]["sql_sha256"], hashlib.sha256((ROOT / "supabase/migrations" / MIG_NAMN).read_bytes()).hexdigest())
            self.assertEqual(ja["366"]["rollback_sha256"], hashlib.sha256((ROOT / "supabase/rollback" / MIG_NAMN).read_bytes()).hexdigest())
        res = json.loads((ROOT / "docs/zeus/RESERVATIONER.json").read_text(encoding="utf-8"))
        rad = [m for m in res["migrationer"] if m["nummer"] == 366]
        self.assertEqual(len(rad), 1)
        self.assertEqual((rad[0]["agare"], rad[0]["gren"]), ("claude", "claude/avsikt-tolka-punkt"))
        agar = privat.agarbeslut()
        self.assertIn('| 14:15 CET | "Denna har jag svarat på flera gånger Elpriskollens nio frågor i Beslutskön (en rad per fråga)." |', agar)


if __name__ == "__main__":
    unittest.main()
