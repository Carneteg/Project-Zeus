"""404: spärren mot tekniska frågor i ägarens kö (Tobias 2026-12-03, "kör, bygg spärren direkt MEN det är ju otroligt
viktigt att zeus klarar av att lösa de tekniska problemen själv").

Beteendet prövas i databasen (tests/db/agarko_404.sh och .sql, slutprov 404 i tests/db/selftest.sh). Här prövas:
- CI-vakten: varje bunt-prefix som en migrationsfil skriver till zeus_agarbeslut, i dag och i framtiden, har en rad i
  klasstabellen. Ett statiskt sök i supabase/migrations/*.sql hittar bunten i insert-satser mot zeus_agarbeslut, i
  nyckeln 'bunt' i jsonb_build_object, i tilldelningar till en variabel med bunt i namnet och i producenternas
  genvägar (zeus_larm_fraga, zeus_byggorder_paus). En ny väg till ägarens kö utan klass ger rött i PR:en, och en ny
  form som sökningen inte kan läsa ger också rött (den läggs då till här).
- att filerna gör det de säger: inga ersatta funktioner, kontrollen överst, rättigheterna, triggerns plats efter 253:s
  routning, återställningen och listorna (STATUS, SLUTPROV, CI.md, reservationen).
"""
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase/migrations"
NAMN = "404_agarko_sparr.sql"
SQL = (MIGRATIONER / NAMN).read_text(encoding="utf-8")
ROLLBACK = (ROOT / "supabase/rollback" / NAMN).read_text(encoding="utf-8")
STATUS = json.loads((MIGRATIONER / "STATUS.json").read_text(encoding="utf-8"))
KEDJA = (ROOT / "tests/db/selftest.sh").read_text(encoding="utf-8")
CI = (ROOT / "docs/zeus/CI.md").read_text(encoding="utf-8")
PROV_SH = (ROOT / "tests/db/agarko_404.sh").read_text(encoding="utf-8")
PROV_SQL = (ROOT / "tests/db/agarko_404.sql").read_text(encoding="utf-8")
RESERVATION = json.loads((ROOT / "docs/zeus/reservationer/migrationer/404.json").read_text(encoding="utf-8"))

FUNKTIONER = re.findall(r"(?m)^create function public\.(\w+)\(", SQL)
KLASSER = dict(re.findall(r"\(\s*'([a-z0-9_:-]+)',\s*'(affar|agarundantag|teknisk)'", SQL))
# Senare migrationer lägger egna rader i klasstabellen (413: radslag) med samma insert-form.
for _f in sorted(MIGRATIONER.glob("4[1-9][0-9]_*.sql")):
    _t = _f.read_text(encoding="utf-8")
    for _m in re.finditer(r"insert into public\.zeus_agarko_klass \(bunt_prefix[^)]*\) values(.*?);", _t, re.S):
        KLASSER.update(re.findall(r"\(\s*'([a-z0-9_:-]+)',\s*'(affar|agarundantag|teknisk)'", _m.group(1)))

# Producenternas genvägar: funktion -> argumentet (0-baserat) som blir buntens första del.
GENVAGAR = {"zeus_larm_fraga": 3, "zeus_byggorder_paus": 2}
# Uttryck som bygger bunten ur ett argument till en genväg; prefixen hittas vid anropen av genvägen.
DYNAMISKA = {"p_fragat_av || ':' || o.project_id": "zeus_byggorder_paus"}
# Ett uttryck som bara för vidare en bunt som redan finns (en kolumn, en variabel, ett fält ur jsonb). Var bunten
# kommer ifrån hittas där den skrivs som literal.
VIDARE = re.compile(r"^(?:[a-z_][a-z0-9_]*\.)?[a-z_][a-z0-9_]*(?:\s*->>\s*'[a-z_]+')?$")


# ---------------------------------------------------------------- en liten SQL-läsare
def _strang_slut(s, i):
    j = i + 1
    while j < len(s):
        if s[j] == "'":
            if j + 1 < len(s) and s[j + 1] == "'":
                j += 2
                continue
            return j
        j += 1
    return len(s) - 1


def utan_kommentarer(sql):
    ut, i = [], 0
    while i < len(sql):
        if sql[i] == "'":
            j = _strang_slut(sql, i)
            ut.append(sql[i:j + 1])
            i = j + 1
        elif sql.startswith("--", i):
            j = sql.find("\n", i)
            i = len(sql) if j < 0 else j
        else:
            ut.append(sql[i])
            i += 1
    return "".join(ut)


def argument(s, start):
    """Delar texten efter en öppnande parentes (s[start:]) i argument på översta nivån, till den stängande."""
    delar, djup, cur, i = [], 0, [], start
    while i < len(s):
        c = s[i]
        if c == "'":
            j = _strang_slut(s, i)
            cur.append(s[i:j + 1])
            i = j + 1
            continue
        if c == "(":
            djup += 1
        elif c == ")":
            if djup == 0:
                delar.append("".join(cur).strip())
                return delar, i
            djup -= 1
        elif c == "," and djup == 0:
            delar.append("".join(cur).strip())
            cur = []
            i += 1
            continue
        cur.append(c)
        i += 1
    delar.append("".join(cur).strip())
    return delar, len(s)


def omslutande_funktion(s, pos):
    """Namnet före den parentes som omsluter pos, eller ''."""
    djup, i = 0, pos - 1
    while i >= 0:
        c = s[i]
        if c == "'":
            # hoppa bakåt över en sträng
            j = i - 1
            while j >= 0 and s[j] != "'":
                j -= 1
            i = j - 1
            continue
        if c == ")":
            djup += 1
        elif c == "(":
            if djup == 0:
                m = re.search(r"([a-z_][a-z0-9_]*)\s*$", s[:i])
                return m.group(1) if m else ""
            djup -= 1
        i -= 1
    return ""


LITERAL = re.compile(r"^\s*(?:coalesce\s*\(\s*)?'([^']*)'")


def literaler_i(uttryck, fil, funktionskallor):
    """(prefix-literaler, okänd form) för ett uttryck i buntens plats."""
    u = uttryck.strip()
    m = LITERAL.match(u)
    if m:
        return ([m.group(1)] if m.group(1) else []), None
    if re.match(r"(?is)^case\b", u):
        return [x for x in re.findall(r"(?i)\b(?:then|else)\s+'([^']*)'", u) if x], None
    m = re.match(r"^([a-z_][a-z0-9_]*)\s*\(", u)
    if m and m.group(1) in funktionskallor:
        return [funktionskallor[m.group(1)]], None
    if u in DYNAMISKA:
        return [], None
    if VIDARE.match(u):
        return [], None
    return [], "%s: %s" % (fil, u[:80])


def funktionskallor(texter):
    """Funktioner vars kropp börjar med select '<literal>' || ... (till exempel zeus_stopp_bunt_339)."""
    ut = {}
    for text in texter.values():
        for m in re.finditer(r"(?is)create\s+(?:or\s+replace\s+)?function\s+(?:public\.)?([a-z0-9_]+)\s*\([^)]*\)\s*"
                             r"returns\s+text\b.*?\$\$\s*select\s+'([a-z0-9_:-]+)'\s*\|\|", text):
            ut[m.group(1)] = m.group(2)
    return ut


def bunt_uttryck(fil, s):
    """Varje uttryck som skrivs som bunt i filen."""
    ut = []
    for m in re.finditer(r"(?i)insert\s+into\s+(?:public\.)?zeus_agarbeslut\s*\(", s):
        kol, slut = argument(s, m.end())
        kol = [k.strip().lower() for k in kol]
        if "bunt" not in kol:
            continue
        k = kol.index("bunt")
        rest = s[slut + 1:]
        mv = re.match(r"(?is)\s*(values|select)\b", rest)
        if not mv:
            ut.append(("okand", "insert utan values eller select"))
            continue
        if mv.group(1).lower() == "values":
            pos = mv.end()
            while True:
                p = re.match(r"\s*\(", rest[pos:])
                if not p:
                    break
                varden, stopp = argument(rest, pos + p.end())
                if k < len(varden):
                    ut.append(("uttryck", varden[k]))
                pos = stopp + 1
                if not re.match(r"\s*,", rest[pos:]):
                    break
                pos = rest.index(",", pos) + 1
        else:
            kropp = rest[mv.end():]
            stopp = re.search(r"(?is)\b(from|where|on\s+conflict|returning|union)\b|;", kropp)
            varden, _ = argument(kropp[:stopp.start() if stopp else len(kropp)] + ")", 0)
            if k < len(varden):
                ut.append(("uttryck", varden[k]))
    for m in re.finditer(r"'bunt'\s*,\s*", s):
        if omslutande_funktion(s, m.start()) not in ("jsonb_build_object", "json_build_object"):
            continue
        varden, _ = argument(s, m.end())
        ut.append(("uttryck", varden[0]))
    for m in re.finditer(r"(?i)\b([a-z_]*bunt[a-z_]*)\s+(?:text\s*)?:=\s*", s):
        slut = s.find(";", m.end())
        ut.append(("uttryck", s[m.end():slut]))
    for namn, nr in GENVAGAR.items():
        for m in re.finditer(r"\b%s\s*\(" % namn, s):
            if re.search(r"(?i)function\s+(?:public\.)?$", s[:m.start()]) or re.search(r"to_regprocedure\('?\s*(?:public\.)?$", s[:m.start()]):
                continue
            varden, _ = argument(s, m.end())
            if len(varden) > nr and not re.match(r"^[a-z_]+\s+[a-z_]+", varden[nr]):  # inte en parameterlista
                ut.append(("uttryck", varden[nr]))
    return ut


def alla_prefix():
    texter = {f.name: utan_kommentarer(f.read_text(encoding="utf-8")) for f in sorted(MIGRATIONER.glob("*.sql"))}
    kallor = funktionskallor(texter)
    prefix, okanda = {}, []
    for fil, s in texter.items():
        for typ, u in bunt_uttryck(fil, s):
            if typ == "okand":
                okanda.append("%s: %s" % (fil, u))
                continue
            lit, okand = literaler_i(u, fil, kallor)
            if okand:
                okanda.append(okand)
            for x in lit:
                prefix.setdefault(x, set()).add(fil)
    return prefix, okanda


def har_klass(literal):
    delar = literal.split(":")
    if len(delar) > 1 and delar[1] and "%s:%s" % (delar[0], delar[1]) in KLASSER:
        return True
    return delar[0] in KLASSER


# ---------------------------------------------------------------- proven
class VarjePrefixHarKlass(unittest.TestCase):
    def test_varje_bunt_prefix_i_migrationerna_har_en_klass(self):
        prefix, _ = alla_prefix()
        saknas = sorted("%s (%s)" % (p, ", ".join(sorted(f))) for p, f in prefix.items() if not har_klass(p))
        self.assertEqual(saknas, [], "bunt-prefix utan rad i zeus_agarko_klass (404): lägg till en rad med klass och "
                                     "motivering i en ny migration och i klasstabellen")

    def test_varje_bunt_uttryck_gar_att_lasa(self):
        _, okanda = alla_prefix()
        self.assertEqual(okanda, [], "en ny form för bunten som vakten inte kan läsa; lägg till den i "
                                     "tests/test_migration_404.py (DYNAMISKA eller GENVAGAR)")

    def test_sokningen_hittar_de_kanda_producenterna(self):
        prefix, _ = alla_prefix()
        for p in ("baslinje", "agarens_avsikt", "gapsteg", "projekt_las_hinder", "utredning269:", "cockpit272:",
                  "baslinjehinder270:", "projektpuls:avst:", "projektpuls:tjanster:", "projektpuls:nyckelval:",
                  "ddl_vakt:", "merge_vakt:", "merge_vakt:push", "stopp339:", "takt_larm", "budget400", "planera:",
                  "import_merge", "import_merge_forsta", "forbedomning", "korningstak", "tidsestimat", "skyddsregel"):
            self.assertIn(p, prefix)
        self.assertNotIn("pr_nummer", prefix)

    def test_vakten_faller_for_en_ny_vag(self):
        s = utan_kommentarer("insert into zeus_agarbeslut (typ, rubrik, bunt) values ('ovrigt', 'x', 'ny_vag:' || id);\n"
                             "select zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'bunt', 'annan_vag'));\n"
                             "v_bunt := 'tredje_vag:' || x;")
        lit = [literaler_i(u, "prov", {})[0] for _, u in bunt_uttryck("prov", s)]
        self.assertEqual(sorted(x for l in lit for x in l), ["annan_vag", "ny_vag:", "tredje_vag:"])
        self.assertFalse(har_klass("ny_vag:"))
        self.assertTrue(har_klass("projektpuls:avst:"))
        self.assertTrue(har_klass("projektpuls:okand:"))
        self.assertEqual(literaler_i("p_x || 'y'", "prov", {})[1], "prov: p_x || 'y'")

    def test_klasserna(self):
        self.assertEqual(KLASSER["projektpuls:avst"], "teknisk")
        self.assertEqual(KLASSER["utredning269"], "teknisk")
        for affar in ("baslinje", "agarens_avsikt", "projektpuls:tjanster", "budget400", "planera", "tidsestimat"):
            self.assertEqual(KLASSER[affar], "affar", affar)
        for undantag in ("cockpit272", "projekt_las_hinder", "projektpuls:nyckelval", "takt_larm", "gapsteg"):
            self.assertEqual(KLASSER[undantag], "agarundantag", undantag)
        # Klasstabellen och självtestets lista över driftens prefix stämmer.
        test = SQL[SQL.index("create function public.zeus_selftest_agarko_404"):]
        lista = re.search(r"unnest\(array\[(.*?)\]\)", test, re.S).group(1)
        for p in re.findall(r"'([a-z0-9_-]+)'", lista):
            self.assertIn(p, KLASSER, p)


class Kallor(unittest.TestCase):
    def test_ingen_befintlig_funktion_ersatts(self):
        ren = utan_kommentarer(SQL)
        self.assertNotRegex(ren, r"(?i)create\s+or\s+replace")
        self.assertNotRegex(ren, r"(?i)\b(drop|alter)\s+(function|trigger|view)")
        self.assertEqual(sorted(FUNKTIONER), sorted([
            "zeus_agarko_prefix_404", "zeus_agarko_i_sjalvtest_404", "zeus_agarko_undantag_404", "zeus_agarko_del_404",
            "zeus_agarko_sparr_404", "zeus_arende_lost_av_404", "zeus_agarko_svep_404", "zeus_selftest_agarko_404"]))

    def test_kontrollen_overst_stoppar_innan_nagot_andras(self):
        kontroll = SQL[SQL.index("do $kontroll404$"):SQL.index("$kontroll404$;")]
        self.assertLess(SQL.index("$kontroll404$;"), SQL.index("create table public.zeus_agarko_klass"))
        self.assertIn("404: redan installerad", kontroll)
        self.assertIn("'5420bd72df9e139a8c6d9820d4ca0c5d'", kontroll)  # zeus_agarbeslut_routning (253)
        self.assertIn("'76969530552bfdca8846fd3af2d2e343'", kontroll)  # zeus_arende_oppna (253)
        self.assertIn("omklassificerad", kontroll)
        self.assertIn("'f4fbf63752b37d95927b2f3f5630fa17'", kontroll)  # zeus_avstamning_troskel_403
        self.assertIn("'77f34ebbd6514fdbea12c983040dd1dc'", kontroll)  # zeus_avstamning_hinder_403
        self.assertIn("public.zeus_tekniska_kort_403()", kontroll)

    def test_inga_befintliga_rader_skrivs_vid_installationen(self):
        toppniva = re.sub(r"(?s)\$\$.*?\$\$|\$(\w+)\$.*?\$\1\$", "", utan_kommentarer(SQL))
        satser = re.findall(r"(?im)^\s*(insert\s+into\s+\S+|update\s+\S+|delete\b)", toppniva)
        self.assertEqual(satser, ["insert into public.zeus_agarko_klass"])
        self.assertNotRegex(utan_kommentarer(SQL), r"(?i)update\s+(public\.)?zeus_agarbeslut\b")

    def test_spärren_efter_routningen_och_raden_far_ett_id(self):
        self.assertIn("create trigger zeus_agarbeslut_s_agarko_404 before insert on public.zeus_agarbeslut", SQL)
        self.assertIn("for each row when (new.status = 'vantar' and old.status is distinct from 'vantar')", SQL)
        self.assertLess("zeus_agarbeslut_routning", "zeus_agarbeslut_s_agarko_404")
        self.assertLess("zeus_agarbeslut_s_agarko_404", "zeus_agarbeslut_svar_spara")
        start = SQL.index("create function public.zeus_agarko_sparr_404()")
        kropp = SQL[start:SQL.index("end $$;", start)]
        self.assertNotIn("return null", kropp)
        self.assertIn("new.status := 'omklassificerad'", kropp)
        self.assertIn("'agarko404:' || new.bunt", kropp)
        self.assertIn("'agarko404:saknar_klass:' || v_forsta", kropp)
        self.assertLess(kropp.index("new.bunt is null"), kropp.index("zeus_agarko_prefix_404"))
        # Ett okänt prefix döljs aldrig, och bara ett uttryckligen tekniskt prefix utan 253:s affar.
        okand = kropp[kropp.index("if v_prefix is null then"):kropp.index("select * into k")]
        self.assertIn("return new;", okand)
        self.assertNotIn("omklassificerad", okand)
        self.assertIn("if k.klass is distinct from 'teknisk' or new.beslutsklass = 'affar' then", kropp)
        self.assertLess(kropp.index("new.beslutsklass = 'affar'"), kropp.index("new.status := 'omklassificerad'"))

    def test_undantagen_for_agaren(self):
        start = SQL.index("create function public.zeus_agarko_undantag_404(")
        kropp = SQL[start:SQL.index("$$;", SQL.index("$$", start) + 2)]
        for kategori in ("nyckel", "konto", "mandat", "nodstopp", "budget_over_mandat", "c_lista", "destruktiv_sql",
                         "takt_larm", "publicering", "pengar_in", "juridik"):
            self.assertIn("'%s'" % kategori, kropp)
        self.assertIn("p_kostnad_sek >= zeus_avstamning_troskel_403()", kropp)
        self.assertIn("zeus_avstamning_hinder_403(v_del::uuid)", kropp)
        self.assertNotIn("kostnad_tak", SQL)
        self.assertIn("a.ansvarig = 'agaren'", kropp)

    def test_lost_av_och_svepet(self):
        self.assertIn("alter table public.zeus_arende add column lost_av text", SQL)
        self.assertIn("lost_av in ('zeus', 'claude', 'codex', 'agaren')", SQL)
        svep = SQL[SQL.index("create function public.zeus_agarko_svep_404()"):]
        svep = svep[:svep.index("end $$;")]
        self.assertIn("s.vad = 'reservation' and s.nyckel = 'avstamning:'", svep)
        self.assertIn("l.status <> 'osaker'", svep)  # ett anrop som saknas står kvar
        self.assertNotIn("substring(", svep)
        self.assertIn("alter table public.zeus_arende drop column if exists lost_av;", ROLLBACK)
        self.assertIn("a.lost_av = 'zeus'", SQL)


class Rattigheter(unittest.TestCase):
    def test_inget_nytt_for_anon_eller_authenticated(self):
        for namn in FUNKTIONER:
            self.assertRegex(SQL, r"revoke all on function public\.%s\([^)]*\) from public, anon, authenticated" % namn,
                             namn)
        grants = re.findall(r"(?m)^grant (\w+) on (?:function )?public\.(\w+)(?:\([^)]*\))? to (\w+);", SQL)
        self.assertTrue(all(r == "service_role" for _, _, r in grants), grants)
        self.assertNotIn(" to anon", SQL)
        self.assertIn("revoke all on public.zeus_agarko_klass from public, anon, authenticated, service_role;", SQL)
        self.assertIn("revoke all on public.zeus_tekniska_arenden_lage from public, anon, authenticated, service_role;", SQL)
        self.assertIn("with (security_invoker = true)", SQL)
        self.assertIn("alter table public.zeus_agarko_klass enable row level security;", SQL)

    def test_alla_funktioner_har_fast_search_path(self):
        for m in re.finditer(r"(?s)create function public\.(\w+)\(.*?\bas \$(\w*)\$", SQL):
            self.assertIn("set search_path = public, pg_temp", m.group(0), m.group(1))


class AterstallningOchListor(unittest.TestCase):
    def test_aterstallningen_tar_bort_allt_404_lade(self):
        for namn in FUNKTIONER:
            self.assertRegex(ROLLBACK, r"drop function if exists public\.%s\(" % namn, namn)
        for rad in ("drop table if exists public.zeus_agarko_klass;", "drop view if exists public.zeus_tekniska_arenden_lage;",
                    "drop trigger if exists zeus_agarbeslut_s_agarko_404 on public.zeus_agarbeslut;",
                    "drop trigger if exists zeus_agarbeslut_s_agarko_upd_404 on public.zeus_agarbeslut;",
                    "cron.unschedule('zeus-agarko-svep')"):
            self.assertIn(rad, ROLLBACK)
        self.assertNotRegex(utan_kommentarer(ROLLBACK), r"(?i)\b(update|delete|insert)\b")

    def test_slutprovet_kedjan_och_ci(self):
        self.assertRegex(KEDJA, r'SLUTPROV="[^"]*\b404:[1-4] ')
        self.assertIn('if [ "$(basename "$f")" = "404_agarko_sparr.sql" ]; then continue; fi', KEDJA)
        self.assertIn('sh "$DIR/agarko_404.sh" "$DB"', KEDJA)
        self.assertIn("388, 404 |", CI)
        self.assertIn("agarko_404.sql", PROV_SH)
        self.assertIn("= 12", PROV_SH)
        self.assertIn("6d8f06ac-8bd8-49dc-9570-92fe20ff4474", PROV_SQL)
        self.assertEqual(len(re.findall(r"(?m)^insert into prov404 select \d+,", PROV_SQL)), 12)

    def test_status(self):
        # 404 är i drift sedan 2026-12-04 (zeus-drift-godkand run 47256698434, version 20261204030735).
        self.assertNotIn("404", STATUS["ej_i_drift"])
        self.assertIn("404", STATUS["i_drift"])
        self.assertIn("Advisors väntas bli 26/0/165/1 från 26/0/165/1.", STATUS["driftordning"]["404"])
        self.assertIn("Kräver 253, 269, 401 och 403 i drift", STATUS["driftordning"]["404"])
        ordning = list(STATUS["driftordning"])
        self.assertLess(ordning.index("403"), ordning.index("404"))

    def test_reservationen(self):
        self.assertEqual(RESERVATION["nummer"], 404)
        self.assertEqual(RESERVATION["agare"], "claude")
        self.assertEqual(RESERVATION["gren"], "claude/agarko-sparr")


if __name__ == "__main__":
    unittest.main()
