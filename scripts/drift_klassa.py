"""Statisk klassning av en migration före drift (#555, i zeus-drift-godkand sedan 2026-11-11).

Driftflödet zeus-drift-godkand godtar byggarens lågriskpost i DRIFT_JA.json bara när klassaren säger BK-A.
Det här skriptet läser filen och svarar BK-A eller BK-C. BK-C betyder att flödet stannar före körningen;
då krävs Tobias eget ja i DRIFT_JA.json.

Princip (granskningen av #555, 2026-11-05): en migration är BK-A bara om varje sats har en form som klassaren
känner igen som säker. Allt okänt är BK-C.

Standardnej (koordinatorn 2026-11-06, efter granskningens fjärde omgång av 7c2aecf): BK-A bara för en snäv vitlista
av satsformer och mål, allt annat BK-C. Tobias lättnad från 2026-11-05 ("update av rader vid installationen") gäller
inte tabeller och inställningar som rör tak, budget, kostnad, nödstopp, ägarbeslut, utskick, spärrlista eller
rättigheter; C-listan i AUTONOMI går före. Vitlistan:
- insert och update vid installationen bara i nya tabeller som filen skapar (nya_tabeller), och i
  zeus_installningar bara en ny nyckel som ensam literal (insert ... values) och update av en sådan nyckel;
- create trigger bara på en ny tabell i filen, med en triggerfunktion som filen skapar;
- alter table på en befintlig tabell bara add column, add constraint, set not null, validate och RLS;
  create unique index bara på en ny tabell; drop index är BK-C;
- skrivningar i funktionskroppar bara i tabeller som inte är skyddade (_skyddad_tabell), aldrig i zeus_agarbeslut
  (på någon nivå), aldrig genom en vy och aldrig i kolumner för kostnad, budget eller tak;
- revoke från authenticated bara på egna objekt (revoke från service_role, anon och public är BK-A);
- set_config av en befintlig flagga bara för TILLATNA_FLAGGOR (i dag zeus.arbetslage_fn);
- anrop vid installationen bara till LASFUNKTIONER (som ingen egen eller tidigare funktion skuggar), självtester
  och egna funktioner. Allt som körs vid installationen prövas som installationskod: egna funktioner, triggers på
  tabeller som filen skriver i, policyer på tabeller med force row level security och vyer som läses.

BK-C (stopp):
1. Destruktiv SQL vid installationen (utanför den återrullade delen av ett självtest): drop av allt utom
   funktion, trigger och index; truncate; delete; merge; alter-åtgärder utanför den kända listan (bland annat
   drop column, type och rename).
2. Nycklar och konton: vault, secret, auth, zeus_tokens, nyckelformat och zeus_save_workspace_secret, var som
   helst i koden.
3. Nödstoppet, totaltaket och Zeus egna gränser (bygge.order_max_sek, bygge.zeus_samma_fel_max,
   zeus.takt_larm_sek_per_timme): skrivning av inställningen.
4. Skyddade objekt (Tobias 2026-11-05, andra lättnaden). Hård C: listan SKYDDADE (057, 059, 061, 217, F36,
   zeus_byggorder_guard, taket per körning, totaltaket, nödstoppets vakter, is_admin, zeus_request_role och
   zeus_save_workspace_secret), namn med _guard, _vakt, _spärr, nodstopp, secret eller vault, och funktioner vars
   tidigare kropp rör nycklar. Andra befintliga funktioner, även security definer, får ersättas när samma fil
   stänger dem för public och anon, de har fast search_path, kroppen klarar klassningen, rättigheterna behålls
   eller minskar och en funktion som authenticated kan anropa börjar med en ägarkontroll. Grant execute till
   authenticated kräver en ägarkontroll som första sats (formerna ur historiken, se _agarkontroll_forst). Grant
   på tabeller och vyer till authenticated, grant till anon eller public och alter function är BK-C. Revoke
   från service_role är BK-A.
5. Triggers på befintliga tabeller (standardnej; uttryckligen zeus_agarbeslut, zeus_installningar, board_projects,
   zeus_providers, zeus_workspaces, auth och vault). En ensam drop policy är BK-C; drop och create av samma policy på
   samma tabell i filen är BK-A när den nya policyn inte vidgar åtkomsten.
6. Farligt var som helst: cron och pg_cron, dblink, lo_*, copy, pg_read*, net.*, http, pg_stat_activity,
   current_query, set role och set session authorization, och set_config. Undantag: en egen ny inställning i en
   funktionskropp; en befintlig inställning (zeus.byggorder_fn, zeus.ide_fn ...) i en funktion som inte är
   anropbar för anon eller authenticated och som återställer den till ''; set_config(..., true) för zeus.* i ett
   självtests återrullade del. zeus.drift_ja, zeus.angra och request.jwt.claims är BK-C överallt. I den
   återrullade delen får rollen sänkas med set local role till anon, authenticated eller service_role.
7. execute är tillåtet bara med en enda strängliteral, utan ||, concat, format, variabler eller using. Literalen
   klassas med samma regler. Allt annat är BK-C.
8. En sats i kod (do-block och funktionskroppar) måste börja med ett känt ord: raise, perform, select, insert,
   update, delete (bara i funktionskroppar), return, if, case, loop och liknande, eller en tilldelning. DDL i kod
   är BK-C.
9. Anrop vid installationen (toppnivån, do-block, defaults, index och självtester utanför den återrullade
   delen) får bara gå till kända läsfunktioner, självtester och filens egna funktioner, vars kroppar då prövas
   som installationskod. En befintlig vy som läses vid installationen är BK-C.
10. Allt som inte går att tolka.

Granskningens andra omgång (542c6ba): revoke räknas per signatur och bara efter create function, och överlagring
är BK-C. Ägarkontrollen ska stå som eget konjunkt och aldrig i ett or. set <inställning> i ett funktionshuvud
är BK-C för befintliga inställningar. update av zeus_installningar kräver where nyckel = '<literal>'. delete i
funktionskroppar och update i triggerfunktioner är BK-C. En revoke i historiken gör ett objekt skyddat. Vyer
kräver security_invoker = true. search_path ska vara tom eller sluta med pg_temp; en ersatt funktion får behålla
samma public-search_path som historiken har för signaturen. request.jwt.claims är tillåtet bara i den återrullade
delen av ett självtest som är stängt för alla API-roller, saknar grant och inte anropas av migrationen.

Granskningens tredje omgång (d847635): drop function och drop trigger av befintliga objekt är BK-C. Varje befintlig
triggerfunktion och varje funktion ur taken i 025, 028, 044 och 146 är hård (räknas fram ur historiken), och en ny
trigger på en tabell med tak är BK-C. Lättnaden för en befintlig inställning kräver en uttrycklig revoke från
public, anon och authenticated i filen, gäller inte triggerfunktioner och kräver att sättningen och återställningen
står i kroppens yttersta block utan return mellan dem. Självtester anropas bara av driftflödet och andra
självtester, och läser inte främmande tabelldata in i variabler eller utdata.

Ett självtests återrullade del är ett block som slutar med `raise exception 'zeus_selftest_rollback'` direkt
före blockets exception-avsnitt. Delen får inte innehålla exit, continue, return, commit, rollback, etiketter
eller externa anrop.

Kör: python3 scripts/drift_klassa.py supabase/migrations/225_nya_leverantorer.sql
     python3 scripts/drift_klassa.py --alla        (alla filer i supabase/migrations, en rad per fil)
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONER = ROOT / "supabase" / "migrations"
FILNAMN = re.compile(r"^([0-9]{3})_([a-z0-9_]+)\.sql$")


def satt_rot(rot):
    """Läser migrationerna (historiken) ur rot/supabase/migrations i stället för skriptets eget repo. drift-lint
    kör klassaren från bas-sha i en tempkatalog och pekar den på PR:ens utcheckning (granskningen av d847635, P3-7)."""
    global ROOT, MIGRATIONER
    ROOT = Path(rot).resolve()
    MIGRATIONER = ROOT / "supabase" / "migrations"
    _HISTORIK.clear()
    _TEXTER.clear()
    _HARDA.clear()
    _SKYDDS_FLAGGOR.clear()
    _FORE.clear()
    _FINNS.clear()
    _AGARBESLUT_SKRIVARE.clear()


class Oklar(Exception):
    """Filen går inte att tolka säkert. Klassas alltid som BK-C."""


# ---------------------------------------------------------------- lexer

ID_START = re.compile(r"[A-Za-z_\u0080-￿]")
ID_CHAR = re.compile(r"[A-Za-z0-9_$\u0080-￿]")
DOLLAR_TAG = re.compile(r"\$([A-Za-z_\u0080-￿][A-Za-z0-9_\u0080-￿]*)?\$")


class Tok:
    __slots__ = ("kind", "val", "pos")

    def __init__(self, kind, val, pos):
        self.kind, self.val, self.pos = kind, val, pos

    def __repr__(self):
        return "%s:%r" % (self.kind, self.val)

    def ar(self, *ord_):
        return self.kind == "ord" and self.val in ord_


def lexa(text):
    """Delar SQL i ord (gemener), citerade namn, strängar, dollar-citat, tal och tecken. Kommentarer hoppas
    över. Allt som inte är avslutat ger Oklar."""
    toks = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c.isspace():
            i += 1
            continue
        if text.startswith("--", i):
            j = text.find("\n", i)
            i = n if j < 0 else j + 1
            continue
        if text.startswith("/*", i):
            djup, j = 1, i + 2
            while djup:
                if j >= n:
                    raise Oklar("oavslutad kommentar")
                if text.startswith("/*", j):
                    djup, j = djup + 1, j + 2
                elif text.startswith("*/", j):
                    djup, j = djup - 1, j + 2
                else:
                    j += 1
            i = j
            continue
        if c == "'" or (c in "eEbBxXnN" and i + 1 < n and text[i + 1] == "'"
                        and not (toks and toks[-1].kind == "ord" and i > 0 and ID_CHAR.match(text[i - 1]))):
            esc = c in "eE"
            j = i + 1 if c == "'" else i + 2
            buf = []
            while True:
                if j >= n:
                    raise Oklar("oavslutad sträng")
                ch = text[j]
                if esc and ch == "\\":
                    if j + 1 >= n:
                        raise Oklar("oavslutad sträng")
                    buf.append(text[j:j + 2])
                    j += 2
                    continue
                if ch == "'":
                    if j + 1 < n and text[j + 1] == "'":
                        buf.append("'")
                        j += 2
                        continue
                    j += 1
                    break
                buf.append(ch)
                j += 1
            toks.append(Tok("str", "".join(buf), i))
            i = j
            continue
        if c in "uU" and text.startswith("&'", i + 1):
            raise Oklar("U&-sträng")
        if c == '"':
            j = text.find('"', i + 1)
            while j >= 0 and j + 1 < n and text[j + 1] == '"':
                j = text.find('"', j + 2)
            if j < 0:
                raise Oklar("oavslutat citerat namn")
            toks.append(Tok("ord", text[i + 1:j].replace('""', '"').lower(), i))  # citerat namn: samma som ett ord
            i = j + 1
            continue
        if c == "$":
            m = DOLLAR_TAG.match(text, i)
            if m:
                tag = m.group(0)
                j = text.find(tag, m.end())
                if j < 0:
                    raise Oklar("oavslutat dollar-citat %s" % tag)
                toks.append(Tok("dollar", text[m.end():j], i))
                i = j + len(tag)
                continue
            if i + 1 < n and text[i + 1].isdigit():
                j = i + 1
                while j < n and text[j].isdigit():
                    j += 1
                toks.append(Tok("param", text[i:j], i))
                i = j
                continue
            raise Oklar("ensamt $")
        if ID_START.match(c):
            j = i + 1
            while j < n and ID_CHAR.match(text[j]):
                j += 1
            toks.append(Tok("ord", text[i:j].lower(), i))
            i = j
            continue
        if c.isdigit():
            j = i + 1
            while j < n and (text[j].isalnum() or text[j] == "."):
                j += 1
            toks.append(Tok("tal", text[i:j], i))
            i = j
            continue
        toks.append(Tok("tecken", c, i))
        i += 1
    return toks


def satser(toks):
    """Delar tokens vid semikolon på översta nivån (dollar-citat är redan en token)."""
    ut, cur = [], []
    for t in toks:
        if t.kind == "tecken" and t.val == ";":
            if cur:
                ut.append(cur)
            cur = []
        else:
            cur.append(t)
    if cur:
        ut.append(cur)
    return ut


def namn_efter(toks, i):
    """Läser ett (eventuellt schemakvalificerat) namn från toks[i]. Ger (namn, nästa index)."""
    delar = []
    while i < len(toks) and toks[i].kind in ("ord", "namn"):
        delar.append(toks[i].val)
        if i + 1 < len(toks) and toks[i + 1].kind == "tecken" and toks[i + 1].val == ".":
            i += 2
            continue
        i += 1
        break
    return ".".join(delar), i


def kort_namn(namn):
    return namn.split(".")[-1]




# ---------------------------------------------------------------- listor

# Uttryckligt skyddade (utöver mängden som räknas fram ur historiken). tests/test_drift_klassa.py kontrollerar
# att listan täcker alla funktioner och triggers som 057, 059, 061 och 217 skapar.
SKYDDADE = frozenset({
    # 057: bygggodkännandet (ägarspärrar)
    "zeus_bedomning_guard", "zeus_bygg_aterkalla", "zeus_bygg_godkann", "zeus_bygg_guard", "zeus_bygg_starta",
    "zeus_frys_utlatande", "zeus_projekt_bygg_guard", "zeus_uppdrag_bygg_guard", "zeus_utlatande_kod",
    # 059: bara ägaren startar projekt, styrelsens uppdrag
    "zeus_projekt_start_guard", "zeus_styrelse_uppdrag_guard", "zeus_uppdrag_styrelse_guard",
    # 061: beställningar och eskaleringstrappan (skyddet mot loopar)
    "zeus_bestallning_andra", "zeus_bestallning_eskalera", "zeus_bestallning_folj_bygge",
    "zeus_bestallning_folj_godkannande", "zeus_bestallning_folj_utlatande", "zeus_bestallning_guard",
    "zeus_bestallning_overga", "zeus_bestallning_skapa", "zeus_bestallning_stoppa", "zeus_bestallning_tillaten",
    "zeus_eskalera", "zeus_eskalering_svara", "zeus_godkannande_bestallning", "zeus_leverans_kvittera",
    "zeus_rad_guard", "zeus_uppdrag_bestallning", "zeus_uppdrag_bestallning_guard",
    # 217: larmen utanför flödet
    "zeus_ddl_vakt", "zeus_ddl_logg", "zeus_merge_vakt", "zeus_merge_rapport", "zeus_merge_rapportera",
    "zeus_larm_fraga",
    # F36 (203): skyddsreglerna
    "zeus_skyddsregler", "zeus_skyddsbrott", "zeus_skyddsregel_satt", "zeus_skyddsbrott_logga",
    # 185: vakten för zeus.byggorder_fn
    "zeus_byggorder_guard",
    # taket per körning (203, 205) och totaltaket (146)
    "zeus_forsok_tak", "zeus_forsok_tak_golv", "zeus_budget_globalt_tak",
    # taken i 025, 028 och 044 och totaltakets prövning i 146 (granskningen av d847635)
    "enforce_budget_caps", "enforce_active_project_cap", "enforce_board_dispatch_cap", "zeus_budget_globalt_prova",
    # nödstoppet: läsningen och vakterna på inställningstabellen
    "zeus_installning", "zeus_installningar_validera", "zeus_styrning_guard", "zeus_installning_logga",
    "zeus_trappa_guard", "zeus_vaxel_reserve_guard",
    # ägar- och rollkontrollerna och nyckelsparandet
    "is_admin", "zeus_require_owner", "zeus_request_role", "zeus_is_owner_or_sql", "zeus_owner_actor",
    "zeus_save_workspace_secret",
})
# Hård C vid ersättning: namn eller tidigare kropp som rör vakter, nycklar eller nödstoppet.
HARDA_MARKORER_NAMN = ("_guard", "_spärr", "_sparr", "nodstopp", "secret", "vault", "_vakt")
HARDA_MARKORER_KROPP = ("vault.", "secret", "zeus_tokens", "nyckelformat")
# Granskningen av d847635 (P1-2): taken och budgetspärrarna. Filerna som skapar dem, och namnformerna.
TAK_FILER = frozenset({"025", "028", "044", "146"})
TAK_NAMN = re.compile(r"^enforce_|^zeus_budget_|^board_.*cap|_caps?$|(^|_)tak($|_)")
# Codex NACK på c633969 (#555, P1): dagens grindar (kvalitet 274, mandat och leveranskvitto 253, merge, ägarbeslut,
# drift, självändring, nödstopp). Ersättning eller drop av en befintlig funktion med ett sådant namn är hård C, även
# när den nya kroppen börjar med en rollkontroll.
GRIND_NAMN = re.compile(r"kvalitet|mandat|leverans|merge|agarbeslut|drift|grind|sjalvandring|nodstopp|godkann|"
                        r"granskning|(^|_)ack($|_)")
# set_config som är BK-C överallt, även i interna funktioner.
ALLTID_FORBJUDNA_GUC = frozenset({"zeus.drift_ja", "zeus.angra", "request.jwt.claims"})
# Namn eller kropp som gör ett befintligt objekt skyddat.
MARKORER = ("auth.", "vault.", "secret", "is_admin", "zeus_request_role", "_guard", "_spärr", "_sparr",
            "nodstopp", "zeus_agarbeslut", "zeus_installningar")
# Nycklar och konton: får inte röras alls.
NYCKEL_ORD = ("secret", "vault", "zeus_tokens", "zeus_token_", "nyckelformat")
NYCKEL_SCHEMAN = ("auth.", "vault.")
NODSTOPP = "nodstopp"
TOTALTAK = "budget.manadstak_totalt_sek"
SKYDDADE_INSTALLNINGAR = frozenset({NODSTOPP, TOTALTAK, "bygge.order_max_sek", "bygge.zeus_samma_fel_max",
                                    "zeus.takt_larm_sek_per_timme"})
# Tabeller där en ny eller ändrad trigger är BK-C, och tabeller som bara får nya kolumner.
TRIGGER_TABELLER = frozenset({"zeus_agarbeslut", "zeus_installningar", "board_projects", "zeus_providers",
                              "zeus_workspaces"})
SKYDDADE_TABELLER = TRIGGER_TABELLER | frozenset({"zeus_ddl_logg", "zeus_merge_rapport", "zeus_skyddsregler",
                                                  "zeus_skyddsbrott", "zeus_sjalvandring", "zeus_installning_logg"})
AGARKONTROLL = frozenset({"is_admin", "public.is_admin", "zeus_require_owner", "zeus_is_owner_or_sql"})
# Farligt var som helst (även i funktionskroppar och självtester).
FARLIGA_PREFIX = ("cron.", "pg_cron", "dblink", "lo_", "pg_read", "net.", "http", "extensions.http",
                  "pg_terminate_backend", "pg_cancel_backend", "pg_reload_conf", "pg_ls_", "pg_file", "pg_stat_file",
                  "pg_stat_activity", "current_query", "pg_advisory_lock", "pg_try_advisory_lock",
                  "pg_logical", "pg_replication", "pg_switch_wal", "pg_promote")
# set_config: inställningar som aldrig får sättas av en migration (markören, vakterna, ångringen).
FORBJUDNA_GUC = frozenset({"zeus.drift_ja", "zeus.byggorder_fn", "zeus.angra"})
EGEN_GUC = re.compile(r"^[a-z][a-z0-9_]*\.[a-z0-9_.]+$")
# set_config: nycklar som är tillåtna i ett självtests återrullade del (med is_local true).
REGION_SET_CONFIG = re.compile(r"^(request\.jwt\.claims|request\.jwt\.claim\.[a-z_]+|zeus\.[a-z0-9_.]+)$")
# Ord som får börja en sats i kod (plpgsql och SQL-funktioner).
KOD_START = frozenset({"raise", "perform", "select", "insert", "update", "delete", "return", "null", "if",
                       "elsif", "else", "end", "case", "when", "then", "loop", "for", "foreach", "while", "exit",
                       "continue", "begin", "exception", "open", "fetch", "close", "move", "get", "assert",
                       "with", "values", "execute", "declare", "table"})
TILLATEN_EXTENSION = frozenset({"pgcrypto", "uuid-ossp", "pg_trgm", "citext"})
# Kända läsfunktioner (inbyggda, utan sidoeffekter) och nyckelord som står före en parentes.
LASFUNKTIONER = frozenset({
    "current_setting", "now", "clock_timestamp", "statement_timestamp", "transaction_timestamp", "current_date",
    "coalesce", "nullif", "greatest", "least", "count", "sum", "min", "max", "avg", "bool_and", "bool_or",
    "array_agg", "string_agg", "jsonb_agg", "json_agg", "jsonb_object_agg", "jsonb_build_object",
    "jsonb_build_array", "json_build_object", "json_build_array", "to_jsonb", "to_json", "jsonb_typeof",
    "jsonb_array_length", "jsonb_array_elements", "jsonb_array_elements_text", "jsonb_each", "jsonb_each_text",
    "jsonb_set", "jsonb_insert", "jsonb_strip_nulls", "jsonb_object_keys", "jsonb_extract_path_text",
    "jsonb_path_query", "jsonb_pretty", "concat", "concat_ws", "lower", "upper", "length", "btrim", "ltrim",
    "rtrim", "trim", "left", "right", "substr", "substring", "replace", "split_part", "regexp_replace",
    "regexp_match", "regexp_matches", "starts_with", "md5", "sha256", "encode", "decode", "convert_to",
    "convert_from", "gen_random_uuid", "array_length", "array_position", "array_positions", "array_fill",
    "array_append", "array_prepend", "array_remove", "array_to_string", "string_to_array", "cardinality",
    "unnest", "generate_series", "row_number", "rank", "dense_rank", "lag", "lead", "first_value",
    "last_value", "round", "abs", "ceil", "ceiling", "floor", "trunc", "mod", "power", "sqrt", "random",
    "extract", "date_trunc", "date_part", "age", "make_interval", "to_char", "to_timestamp", "to_date",
    "to_number", "octet_length", "char_length", "lpad", "rpad", "reverse", "translate", "position", "repeat",
    "num_nonnulls", "num_nulls", "has_table_privilege", "has_function_privilege", "has_schema_privilege",
    "has_column_privilege", "has_sequence_privilege", "to_regclass", "to_regprocedure", "to_regproc",
    "to_regtype", "pg_typeof", "format_type", "obj_description", "col_description", "pg_get_functiondef",
    "pg_get_function_identity_arguments", "pg_get_indexdef", "pg_get_expr", "pg_get_constraintdef",
    "pg_get_triggerdef", "pg_get_viewdef", "quote_ident", "quote_literal", "quote_nullable", "row_to_json",
    "array_to_json", "json_typeof", "jsonb_populate_record", "jsonb_to_record", "jsonb_to_recordset",
    "isfinite", "justify_interval", "uuid_generate_v4", "digest", "hmac", "crypt", "gen_salt",
    "exists", "any", "all", "array", "row", "cast", "values", "in", "not", "and", "or", "elsif", "if", "when",
    "then", "else", "where", "using", "select", "returning", "on", "as", "check", "filter", "over", "case",
    "return", "with", "from", "join", "set", "into", "by", "having", "limit", "offset", "between", "like",
    "ilike", "similar", "is", "distinct", "lateral", "union", "except", "intersect", "default", "references",
    "key", "unique", "primary", "table", "returns", "numeric", "varchar", "char", "character", "decimal",
    "timestamp", "timestamptz", "time", "interval", "bit", "varbit", "partition", "include", "within", "group",
    "order", "rows", "range", "nulls", "only", "function", "procedure", "trigger", "execute", "language",
    "generated", "stored", "identity", "always", "constraint", "foreign", "index", "view", "type", "enum",
    "domain", "conflict", "do", "nothing", "update", "insert", "delete", "for", "each", "statement", "loop",
    "while", "foreach", "perform", "raise", "notice", "exception", "query", "next", "format",
    "btree", "gin", "gist", "hash", "brin", "spgist", "text", "int", "integer", "bigint", "uuid", "jsonb",
    "json", "boolean", "bool", "date", "smallint", "real", "double", "bytea",
})


class Resultat:
    def __init__(self, fil):
        self.fil = fil
        self.orsaker = []
        self.sjalvtester = []
        self.dataandringar = []
        self.funktioner = set()
        # Objekt som klassaren räknar som nya (granskningen av 98e8aeb, P1-1). Driftflödet prövar dem mot det levande
        # katalogläget i torrkörningen: finns ett av dem redan i drift stoppar flödet.
        self.nya_objekt = {"relationer": [], "funktioner": []}

    def stopp(self, orsak):
        if orsak not in self.orsaker:
            self.orsaker.append(orsak)

    def data(self, text):
        if text not in self.dataandringar:
            self.dataandringar.append(text)

    @property
    def klass(self):
        return "BK-C" if self.orsaker else "BK-A"

    def som_dict(self):
        m = FILNAMN.match(Path(self.fil).name)
        return {"fil": Path(self.fil).name, "nummer": m.group(1) if m else None, "klass": self.klass,
                "orsaker": self.orsaker, "sjalvtester": self.sjalvtester, "dataandringar": self.dataandringar}


# ---------------------------------------------------------------- anrop och block

def _anrop(toks, start=0, slut=None):
    """Funktionsanrop name( i kod. Ger lista med (index, namn)."""
    slut = len(toks) if slut is None else slut
    ut = []
    i = start
    while i < slut:
        t = toks[i]
        if t.kind in ("ord", "namn"):
            namn, j = namn_efter(toks, i)
            fore = toks[i - 1] if i > 0 else None
            tabell = fore is not None and (fore.ar("into", "references", "on", "table", "exists", "update", "as")
                                           or (fore.kind == "tecken" and fore.val == ")"))
            if j < slut and toks[j].kind == "tecken" and toks[j].val == "(" and not tabell:
                ut.append((i, namn))
            i = max(j, i + 1)
            continue
        i += 1
    return ut



# ---------------------------------------------------------------- plpgsql-block i självtest

def _block_analys(toks):
    """Bygger blockstrukturen i en plpgsql-kropp. Ger lista med block: dict(begin, exception, end, djup)
    och för varje token stacken av öppna strukturer (för raise-kontrollen)."""
    stack = []        # element: [typ, startindex, exceptionindex]
    block = []
    stack_vid = [None] * len(toks)
    sats_start = True
    for i, t in enumerate(toks):
        stack_vid[i] = tuple((s[0], s[1]) for s in stack)
        if t.kind == "tecken" and t.val == ";":
            sats_start = True
            continue
        if t.kind != "ord":
            if not (t.kind == "tecken" and t.val in "<>"):
                sats_start = False
            continue
        v = t.val
        fore = toks[i - 1] if i > 0 else None
        if v == "end":
            nasta = toks[i + 1] if i + 1 < len(toks) else None
            if nasta is not None and nasta.ar("if", "loop", "case"):
                typ = {"if": "IF", "loop": "LOOP", "case": "CASE"}[nasta.val]
                if not stack or stack[-1][0] != typ:
                    raise Oklar("självtestet har en obalanserad end %s" % nasta.val)
                stack.pop()
            else:
                if not stack or stack[-1][0] not in ("BLOCK", "CASE"):
                    raise Oklar("självtestet har en obalanserad end")
                s = stack.pop()
                if s[0] == "BLOCK":
                    block.append({"begin": s[1], "exception": s[2], "end": i, "djup": len(stack)})
            sats_start = False
            continue
        if fore is not None and fore.ar("end"):
            sats_start = False
            continue
        if v == "begin":
            stack.append(["BLOCK", i, None])
            sats_start = True
            continue
        if v == "exception" and sats_start and stack and stack[-1][0] == "BLOCK":
            stack[-1][2] = i
            sats_start = True
            continue
        if v == "if" and sats_start:
            stack.append(["IF", i, None])
        elif v == "loop":
            stack.append(["LOOP", i, None])
        elif v == "case":
            stack.append(["CASE", i, None])
        sats_start = v in ("then", "else", "loop", "begin", "declare")
    if stack:
        raise Oklar("självtestet har ett oavslutat block")
    return block, stack_vid




def _forsta_ord(sats):
    return sats[0].val if sats and sats[0].kind == "ord" else None


def _har_ord(sats, *ord_):
    return any(t.ar(*ord_) for t in sats)


def _ord_lista(sats):
    return [t.val if t.kind in ("ord", "tecken") else "" for t in sats]


def _ar(t, kind, val=None):
    return t is not None and t.kind == kind and (val is None or t.val == val)


# ---------------------------------------------------------------- historiken (tidigare migrationsfiler)

_HISTORIK = []      # (nr, typ, namn, data)


def _historik():
    """Händelser ur alla migrationsfiler: funktioner, vyer, triggers, grants och policyer."""
    if _HISTORIK:
        return _HISTORIK
    for f in sorted(MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql")):
        nr = f.name[:3]
        try:
            alla = satser(lexa(f.read_text(encoding="utf-8")))
        except Oklar:
            continue
        for s in alla:
            ord_ = _ord_lista(s)
            try:
                info = _funktionsinfo(s)
            except Oklar:
                info = None
            if info:
                _HISTORIK.append((nr, "funktion", info["namn"], {
                    "definer": info["definer"], "text": info["kropp_text"], "signatur": info["signatur"],
                    "sp": _search_path(info["huvud"]), "trigger": info["trigger"],
                    "las": any(t.ar("stable", "immutable") for t in info["huvud"])}))
                continue
            if ord_[:1] == ["revoke"] and "on" in ord_ and "from" in ord_:
                try:
                    for n, _sig in _objekt_med_signatur(s, ord_.index("on") + 1, ord_.index("from")):
                        _HISTORIK.append((nr, "revoke", n, {}))
                except (Oklar, IndexError):
                    pass
            if ord_[:1] == ["grant"] and "to" in ord_:
                till = ord_[ord_.index("to") + 1:]
                roller = [r for r in ("anon", "authenticated", "public") if r in till]
                if roller:
                    for n in _namn_i(s[1:ord_.index("to")]):
                        _HISTORIK.append((nr, "grant", kort_namn(n), {"roller": roller}))
            elif ord_[:1] == ["create"] and "table" in ord_[1:4] and not _har_ord(s[:4], "function", "procedure"):
                k = ord_.index("table") + 1
                while k < len(s) and s[k].ar("if", "not", "exists"):
                    k += 1
                if k < len(s) and s[k].kind == "ord":
                    _HISTORIK.append((nr, "tabell", kort_namn(namn_efter(s, k)[0]), {}))
            elif ord_[:2] == ["create", "policy"] or ord_[:2] == ["alter", "policy"]:
                for n in _namn_i(s[2:]):
                    _HISTORIK.append((nr, "policy", kort_namn(n), {}))
            elif "view" in ord_[:5] and ord_[0] == "create":
                namn = [t.val for t in s[1:] if t.kind == "ord" and not t.ar(
                    "or", "replace", "view", "materialized", "recursive", "temp", "temporary", "if", "not", "exists")]
                if namn:
                    _HISTORIK.append((nr, "vy", kort_namn(namn[0]), {"text": " ".join(t.val for t in s).lower()}))
            elif ord_[:2] == ["create", "trigger"] or ord_[:4] == ["create", "or", "replace", "trigger"]:
                namn = ord_[ord_.index("trigger") + 1]
                _HISTORIK.append((nr, "trigger", namn, {"text": " ".join(t.val for t in s).lower(),
                                                         "fn": _trigger_funktion(s, ord_),
                                                         "tabell": _trigger_tabell(s, ord_)}))
    return _HISTORIK


def _trigger_funktion(s, ord_):
    """Funktionen som en create trigger kör (execute function|procedure <namn>), eller None."""
    for k in range(len(ord_) - 2):
        if ord_[k] == "execute" and ord_[k + 1] in ("function", "procedure"):
            return kort_namn(namn_efter(s, k + 2)[0])
    return None


def _trigger_tabell(s, ord_):
    if "on" not in ord_:
        return None
    return kort_namn(namn_efter(s, ord_.index("on") + 1)[0])


_TEXTER = {}


def _ny_guc(nyckel, nummer):
    """Sant om nyckeln är en egen inställning som ingen tidigare migration använder (och inte förbjuden)."""
    if nyckel in FORBJUDNA_GUC or not EGEN_GUC.match(nyckel) or nyckel.startswith(
            ("request.", "pgrst.", "pg_", "role", "session", "search_path", "app.settings", "supabase")):
        return False
    return not _namnd_fore(nyckel, nummer)


def _namnd_fore(nyckel, nummer):
    """Sant om '<nyckel>' står som strängliteral i någon tidigare migrationsfil."""
    if not _TEXTER:
        for f in sorted(MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql")):
            _TEXTER[f.name[:3]] = f.read_text(encoding="utf-8").lower()
    return any("'%s'" % nyckel.lower() in text for nr, text in _TEXTER.items() if nummer is None or nr < nummer)


_FORE = {}


def _fore(nummer):
    if nummer not in _FORE:
        _FORE[nummer] = [h for h in _historik() if nummer is None or h[0] < nummer]
    return _FORE[nummer]


def _skyddad(namn, nummer):
    """Sant om namn är skyddat enligt tidigare filer (eller listan SKYDDADE)."""
    k = kort_namn(namn)
    if k in SKYDDADE or k in SKYDDADE_TABELLER or any(m in k for m in MARKORER):
        return True
    for nr, typ, n, data in _fore(nummer):
        if n != k:
            continue
        if typ in ("grant", "policy", "revoke"):
            return True
        if typ == "funktion" and (data["definer"] or any(m in data["text"] for m in MARKORER)):
            return True
        if typ in ("vy", "trigger") and any(m in data["text"] for m in MARKORER):
            return True
    return False


def _hard(namn, nummer):
    """Hård C vid ersättning (Tobias 2026-11-05): listan SKYDDADE, vakt- och nyckelnamn och tidigare kroppar som
    rör nycklar."""
    k = kort_namn(namn)
    if k in SKYDDADE or any(m in k for m in HARDA_MARKORER_NAMN) or TAK_NAMN.search(k) or GRIND_NAMN.search(k):
        return True
    return k in _harda_ur_historiken(nummer) or any(
        t == "funktion" and n == k and any(m in d["text"] for m in HARDA_MARKORER_KROPP)
        for _, t, n, d in _fore(nummer))


_HARDA = {}


def _harda_ur_historiken(nummer):
    """Granskningen av d847635 (P1-2): hårda funktioner som räknas fram ur migrationerna. Varje befintlig
    triggerfunktion (returns trigger, eller körd av en create trigger), och varje funktion som taken och
    budgetspärrarna i 025, 028, 044 och 146 skapar. En ersättning (create or replace) eller drop är då BK-C."""
    if nummer not in _HARDA:
        harda = set()
        for nr, t, n, d in _fore(nummer):
            if t == "funktion" and (d.get("trigger") or nr in TAK_FILER):
                harda.add(n)
            elif t == "trigger" and d.get("fn"):
                harda.add(d["fn"])
        _HARDA[nummer] = frozenset(harda)
    return _HARDA[nummer]


def _tak_tabeller(nummer):
    """Tabeller där en befintlig trigger kör en tak- eller budgetfunktion (025/028/044/146 eller takens namn).
    En ny trigger på dem kan ändra raden före taket och är BK-C."""
    ut = set()
    for nr, t, n, d in _fore(nummer):
        if t == "trigger" and d.get("tabell") and (nr in TAK_FILER or (d.get("fn") and (
                TAK_NAMN.search(d["fn"]) or d["fn"] in _tak_funktioner(nummer)))):
            ut.add(d["tabell"])
    return ut


# Koordinatorn 2026-11-05 (beslut om 516, mellanväg): en flagga (zeus.*_fn) som läses av en vakt som skyddar något
# i C-listan eller B får aldrig sättas av en migration. Tabellerna och namnen som räknas som sådant skydd (budget och
# tak, 059 projektstart, ägarbeslut och mandat, nycklar, utskick, publicering och deploy, Stripe, nödstoppet, drift):
SKYDD_TABELLER = frozenset({"zeus_agarbeslut", "board_projects", "zeus_installningar"})
SKYDD_TABELL_NAMN = re.compile(r"utskick|sparrlista|publicer|stripe|betal|secret|token|vault|budget|tak($|_)|"
                               r"forsaljning|annons|erbjudand|bygggodkann|agarbeslut|nodstopp|reservation|mandat|"
                               r"overstyrning|beslut|paus|deploy|preview|drift|migration")
SKYDD_VAKT_NAMN = re.compile(r"budget|(^|_)tak($|_)|cap|nodstopp|secret|vault|utskick|publicer|stripe|forsaljning|"
                             r"agarbeslut|projekt_start|reservation|kostnad|mandat|overstyrning|beslut|paus|sjalv|"
                             r"deploy|preview|drift|migration")
_SKYDDS_FLAGGOR = {}

# Standardnej (koordinatorn efter granskningens fjärde omgång, 7c2aecf): vitlistor i stället för fler hål att täppa.
# Befintliga flaggor (zeus.*) som en intern funktion får sätta och återställa. Alla andra befintliga flaggor är BK-C.
# zeus.arbetslage_fn: tabellen zeus_arbetslage (147) styr inget i Zeus ("Ingen pengar, inga mandat, inga flaggor").
TILLATNA_FLAGGOR = frozenset({"zeus.arbetslage_fn"})
# Befintliga tabeller som rör tak, budget, kostnad, nödstopp, ägarbeslut, utskick, spärrlista eller rättigheter.
# Skrivning i dem från en funktionskropp är BK-C (C-listan i AUTONOMI går före Tobias lättnad).
SKYDDAD_TABELL_NAMN = re.compile(SKYDD_TABELL_NAMN.pattern + r"|kostnad|cost|ledger|sparr|(^|_)ratt|(^|_)roll|grant|"
                                 r"behorig|(^|_)agar|owner|admin|auth|kampanj|mejl|epost|mail|(^|_)kop|pris|faktur|"
                                 r"invoice|payment|refund|abonnemang|subscription|kvitto|installning|skydd|ddl|merge|"
                                 r"sjalvandring|larm")
# Kolumner som rör kostnad, budget och tak. update av dem i en befintlig tabell är BK-C.
KOSTNAD_KOLUMN = re.compile(r"cost|kostnad|budget|(^|_)tak($|_)|pris|belopp|amount|_sek($|_)|_usd($|_)|limit|max|cap")
# Inställningsnycklar som aldrig får läggas in eller ändras av en BK-A-migration (utöver SKYDDADE_INSTALLNINGAR).
SKYDD_INSTALLNING_NAMN = re.compile(r"nodstopp|tak|budget|kostnad|cost|sek|max|cap|limit|utskick|sparr|agar|ratt|"
                                    r"roll|mandat|stripe|betal|drift|paus|skydd|larm|secret|token|vault|auth")


def _skyddande_flaggor(nummer):
    """Flaggorna som läses (current_setting) av en vakt som skyddar C- eller B-saker: en funktion i SKYDDADE (057,
    059, 061 ...), en funktion vars namn rör budget, tak, nödstopp, nycklar, utskick, publicering, Stripe eller
    ägarbeslut, eller en triggerfunktion på en tabell med tak, zeus_agarbeslut, board_projects, zeus_installningar
    eller en tabell för utskick, publicering, Stripe, nycklar eller budget. Härleds ur migrationerna."""
    if nummer not in _SKYDDS_FLAGGOR:
        tabeller = {}
        for nr, t, n, d in _fore(nummer):
            if t == "trigger" and d.get("fn") and d.get("tabell"):
                tabeller.setdefault(d["fn"], set()).add(d["tabell"])
        skydd = SKYDD_TABELLER | _tak_tabeller(nummer)
        ut = set()
        for nr, t, n, d in _fore(nummer):
            if t != "funktion":
                continue
            flaggor = re.findall(r"current_setting\(\s*'([a-z0-9_.]+)'", d["text"])
            if not flaggor:
                continue
            tab = tabeller.get(n, set())
            if (n in SKYDDADE or SKYDD_VAKT_NAMN.search(n) or tab & skydd
                    or any(SKYDD_TABELL_NAMN.search(x) for x in tab)):
                ut.update(flaggor)
        _SKYDDS_FLAGGOR[nummer] = frozenset(ut)
    return _SKYDDS_FLAGGOR[nummer]


_AGARBESLUT_SKRIVARE = {}
AGARBESLUT_SKRIVNING = re.compile(r"(insert\s+into|update|delete\s+from)\s+(only\s+)?(public\.)?\"?zeus_agarbeslut\b")


def _agarbeslut_skrivare(nummer):
    """Befintliga funktioner vars kropp skriver i zeus_agarbeslut (härlett ur migrationerna)."""
    if nummer not in _AGARBESLUT_SKRIVARE:
        _AGARBESLUT_SKRIVARE[nummer] = frozenset(
            n for nr, t, n, d in _fore(nummer) if t == "funktion" and AGARBESLUT_SKRIVNING.search(d["text"]))
    return _AGARBESLUT_SKRIVARE[nummer]


def _tak_funktioner(nummer):
    return {n for nr, t, n, d in _fore(nummer) if t == "funktion" and nr in TAK_FILER}


def _tidigare_grants(namn, nummer):
    """Rollerna (anon, authenticated, public) som funktionen eller tabellen fått grant till i tidigare filer."""
    roller = set()
    for nr, t, n, d in _fore(nummer):
        if t == "grant" and n == kort_namn(namn):
            roller |= set(d.get("roller", ()))
    return roller


def _senaste_kropp(namn, nummer):
    defs = [(nr, d["text"]) for nr, t, n, d in _fore(nummer) if t == "funktion" and n == kort_namn(namn)]
    return max(defs)[1] if defs else None


def _tidigare_markor(namn, nummer, markor):
    return any(t == "funktion" and n == kort_namn(namn) and markor in d["text"] for nr, t, n, d in _fore(nummer))


_FINNS = {}


def _finns(namn, nummer, typ="funktion"):
    if nummer not in _FINNS:
        _FINNS[nummer] = {(t, n) for _, t, n, _ in _fore(nummer)}
    return (typ, kort_namn(namn)) in _FINNS[nummer]


def _finns_annan(namn, nummer, typ="funktion"):
    """Sant om någon annan migrationsfil än nummer, även en senare, har objektet (granskningen av 98e8aeb, P1-1: en
    fil med ett lågt eller ledigt nummer får inte kalla en tabell ny som en senare fil skapar)."""
    k = kort_namn(namn)
    return any(t == typ and n == k and nr != nummer for nr, t, n, _ in _historik())


# ---------------------------------------------------------------- små delar

def _funktionsinfo(s):
    if _forsta_ord(s) != "create":
        return None
    i = 1
    if i < len(s) and s[i].ar("or"):
        i += 2
    if i >= len(s) or not s[i].ar("function", "procedure"):
        return None
    namn, jn = namn_efter(s, i + 1)
    signatur = _signatur(s, jn)
    if _har_ord(s, "atomic"):
        raise Oklar("funktionen %s har en begin atomic-kropp" % kort_namn(namn))
    kroppar = [t for k, t in enumerate(s) if t.kind in ("dollar", "str") and k > 0 and s[k - 1].ar("as")]
    if len(kroppar) != 1:
        raise Oklar("funktionen %s: kroppen hittas inte" % kort_namn(namn))
    huvud = [t for t in s if t is not kroppar[0]]
    sprak = [huvud[k + 1].val for k in range(len(huvud) - 1) if huvud[k].ar("language")]
    if not sprak or sprak[0] not in ("plpgsql", "sql"):
        raise Oklar("funktionen %s har språket %s" % (kort_namn(namn), sprak[0] if sprak else "?"))
    return {"namn": kort_namn(namn), "fullt": namn, "typ": s[i].val, "kropp": lexa(kroppar[0].val),
            "kropp_text": kroppar[0].val.lower(), "huvud": huvud, "sprak": sprak[0],
            "definer": any(huvud[k].ar("security") and huvud[k + 1].ar("definer") for k in range(len(huvud) - 1)),
            "argument": _har_argument(s), "trigger": _returnerar(huvud, "trigger", "event_trigger"),
            "las": any(t.ar("stable", "immutable") for t in huvud), "signatur": signatur}


TYPORD = frozenset({"double", "character", "timestamp", "time", "bit", "national", "char", "varchar", "interval"})
TYPALIAS = {"int": "integer", "int4": "integer", "int8": "bigint", "int2": "smallint", "bool": "boolean",
            "float8": "double precision", "float4": "real", "varchar": "character varying",
            "timestamptz": "timestamp with time zone", "timetz": "time with time zone", "decimal": "numeric"}


def _signatur(s, j):
    """Argumenttyperna för en funktion vars '(' står på index j (namn, lägen och defaults tas bort)."""
    if not (j < len(s) and _ar(s[j], "tecken", "(")):
        return None
    args, _ = _argument(s, j)
    typer = []
    for a in args:
        a = list(a)
        if not a:
            continue
        lage = "in"
        if a[0].ar("in", "out", "inout", "variadic"):
            lage = a[0].val
            a = a[1:]
        if lage == "out":
            continue
        for k, t in enumerate(a):
            if t.ar("default") or _ar(t, "tecken", "="):
                a = a[:k]
                break
        if len(a) >= 2 and a[0].kind == "ord" and a[0].val not in TYPORD and not _ar(a[1], "tecken", "."):
            a = a[1:]
        text = " ".join(t.val for t in a)
        text = re.sub(r"\(\s*[0-9 ,]+\)", "", text).replace(" [ ]", "[]").replace("public . ", "").strip()
        typer.append(TYPALIAS.get(text, text))
    return tuple(typer)


def _returnerar(huvud, *typ):
    return any(huvud[i].ar("returns") and huvud[i + 1].ar(*typ) for i in range(len(huvud) - 1))


def _har_argument(sats):
    for i, t in enumerate(sats):
        if t.kind == "tecken" and t.val == "(":
            return not (i + 1 < len(sats) and sats[i + 1].kind == "tecken" and sats[i + 1].val == ")")
    return True


def _ar_tabellform(sats):
    s = " ".join(_ord_lista(sats))
    return re.search(r"returns table \((?:[^)]*,)? ok boolean", s.replace(" ,", ",")) is not None


def _namn_i(toks):
    ut = set()
    i = 0
    while i < len(toks):
        if toks[i].kind == "ord":
            namn, j = namn_efter(toks, i)
            ut.add(namn)
            ut.add(kort_namn(namn))
            i = max(j, i + 1)
        else:
            i += 1
    return ut


def _agarkontroll(toks):
    return bool(_namn_i(toks) & AGARKONTROLL)


def _argument(toks, i):
    """Argumenten till anropet vars '(' står på index i. Ger (lista med token-listor, index efter ')')."""
    args, cur, djup, j = [], [], 0, i
    while j < len(toks):
        t = toks[j]
        if t.kind == "tecken" and t.val == "(":
            djup += 1
            if djup == 1:
                j += 1
                continue
        elif t.kind == "tecken" and t.val == ")":
            djup -= 1
            if djup == 0:
                args.append(cur)
                return args, j + 1
        elif t.kind == "tecken" and t.val == "," and djup == 1:
            args.append(cur)
            cur = []
            j += 1
            continue
        cur.append(t)
        j += 1
    raise Oklar("oavslutad parentes")


# ---------------------------------------------------------------- koden

class Niva:
    INSTALL = "vid installationen"
    RUNTIME = "i funktionskroppen"
    REGION = "i självtestets återrullade del"
    UTE = "i självtestet utanför den återrullade delen"


def _kod(res, toks, var, niva, ctx, djup=0, former=True):
    """Prövar kod (do-block, funktionskropp, del av självtest eller toppnivåns uttryck) mot regel 2, 3, 6-9."""
    if djup > 5:
        res.stopp("%s: för djup nästling av execute eller anrop" % var)
        return
    # 2. nycklar och konton
    for t in toks:
        if t.kind == "ord" and (any(o in t.val for o in NYCKEL_ORD) or t.val.startswith(NYCKEL_SCHEMAN)):
            res.stopp("nycklar och konton: %s rör %s" % (var, t.val))
        if t.kind in ("str", "dollar") and re.search(r"vault|secret|auth\.|zeus_tokens|nyckelformat", t.val, re.I):
            res.stopp("nycklar och konton: %s nämner vault, hemligheter eller auth i en sträng" % var)
    for i in range(len(toks) - 1):
        if toks[i].kind == "ord" and toks[i].val in ("auth", "vault") and _ar(toks[i + 1], "tecken", "."):
            res.stopp("nycklar och konton: %s rör schemat %s" % (var, toks[i].val))
    # 6. farligt
    for i, t in enumerate(toks):
        if t.kind != "ord":
            continue
        if t.val.startswith(FARLIGA_PREFIX) or (t.val in ("cron", "net", "extensions") and _ar(
                toks[i + 1] if i + 1 < len(toks) else None, "tecken", ".")):
            res.stopp("farligt: %s använder %s" % (var, t.val))
        nasta = toks[i + 1] if i + 1 < len(toks) else None
        nasta2 = toks[i + 2] if i + 2 < len(toks) else None
        nasta3 = toks[i + 3] if i + 3 < len(toks) else None
        if t.val in ("set", "reset") and nasta is not None and (nasta.ar("role", "session") or (
                nasta.ar("local") and nasta2 is not None and nasta2.ar("role", "session"))):
            sankt = t.val == "reset" or (nasta.ar("local") and nasta2.ar("role") and nasta3 is not None
                                         and nasta3.ar("anon", "authenticated", "service_role"))
            if not (sankt and niva == Niva.REGION):
                res.stopp("farligt: %s byter roll" % var)
        if t.val == "set_config" and _ar(nasta, "tecken", "("):
            args, _ = _argument(toks, i + 1)
            nyckel = args[0][0].val if args and len(args[0]) == 1 and args[0][0].kind == "str" else None
            lokal = len(args) == 3 and len(args[2]) == 1 and args[2][0].ar("true")
            if nyckel == "request.jwt.claims" and niva == Niva.REGION and lokal and ctx.fn \
                    and ctx.fn.startswith("zeus_selftest_"):
                ctx.claims_sjalvtester.add(ctx.fn)   # villkoren prövas i slutkontrollen
                continue
            if nyckel in ALLTID_FORBJUDNA_GUC:
                res.stopp("farligt: %s använder set_config(%s)" % (var, nyckel))
                continue
            if niva == Niva.REGION and nyckel and REGION_SET_CONFIG.match(nyckel) and lokal \
                    and nyckel not in FORBJUDNA_GUC:
                continue
            if niva == Niva.RUNTIME and nyckel and lokal and _ny_guc(nyckel, ctx.nummer):
                continue   # en transaktionslokal inställning som filen själv inför
            if niva == Niva.RUNTIME and nyckel and lokal and nyckel not in ALLTID_FORBJUDNA_GUC \
                    and EGEN_GUC.match(nyckel) and ctx.fn is not None and _intern_och_aterstalld(ctx, ctx.fn, nyckel):
                continue   # befintlig inställning i en intern funktion som sätter och återställer den
            res.stopp("farligt: %s använder set_config(%s)" % (var, nyckel or "okänd nyckel"))
        if t.val == "copy" and (i == 0 or _ar(toks[i - 1], "tecken", ";")):
            res.stopp("farligt: %s använder copy" % var)
    # Standardnej (granskningen av 7c2aecf, P1-1): ett anrop till en funktion som skriver i zeus_agarbeslut räknas som
    # en skrivning där, på alla nivåer utom ett självtests återrullade del. Undantag: zeus_agarbeslut_skapa*. En grant
    # på en sådan funktion räknas också (revoke minskar bara rättigheter).
    if niva != Niva.REGION and not (toks and toks[0].ar("revoke")):
        for _, a in _anrop(toks):
            n = kort_namn(a)
            if (n in _agarbeslut_skrivare(ctx.nummer) or n.startswith("zeus_agarbeslut_")) \
                    and not n.startswith("zeus_agarbeslut_skapa") and not n.startswith("zeus_selftest_"):
                res.stopp("ägarbeslut: %s anropar %s, som skriver i zeus_agarbeslut" % (var, n))
    # 7. execute
    for i, t in enumerate(toks):
        if not t.ar("execute"):
            continue
        fore = toks[i - 1] if i > 0 else None
        nasta = toks[i + 1] if i + 1 < len(toks) else None
        if (nasta is not None and nasta.ar("function", "procedure")) or (fore is not None and fore.ar("grant", "revoke", ",")):
            continue   # execute function i en trigger, grant execute
        efter = toks[i + 1:i + 3]
        enkel = len(efter) >= 1 and efter[0].kind in ("str", "dollar") and (
            len(efter) == 1 or _ar(efter[1], "tecken", ";") or efter[1].ar("into"))
        if enkel:
            j = i + 2
            while j < len(toks) and not _ar(toks[j], "tecken", ";"):
                if toks[j].ar("using") or (toks[j].kind == "tecken" and toks[j].val in "|"):
                    enkel = False
                j += 1
        if not enkel:
            res.stopp("dynamisk SQL: %s använder execute med något annat än en enda strängliteral" % var)
            continue
        inre = klassa_text(efter[0].val, "execute", nummer=ctx.nummer, djup=djup + 1)
        for o in inre.orsaker:
            res.stopp("%s: execute-literalen: %s" % (var, o))
        for d in inre.dataandringar:
            res.data("%s: execute: %s" % (var, d))
    # 8. satsernas form (bara i kod, inte i uttryck i en create- eller alter-sats)
    if former:
        _satsformer(res, toks, var, niva)
    # 3. skyddade inställningar via *_satt-anrop
    for s in satser(toks):
        if any(t.kind == "ord" and t.val.endswith("_satt") for t in s) and \
                {t.val for t in s if t.kind == "str"} & SKYDDADE_INSTALLNINGAR:
            res.stopp("skyddad inställning: %s ändrar en skyddad inställning via ett *_satt-anrop" % var)
    # 1 och 3. skrivningar (i kod och i toppnivåns insert, update och select)
    if former:
        for s in satser(toks):
            _skrivning(res, s, var, niva, ctx, djup)
    # 9. anrop, och vyer som läses (vyns funktioner körs då)
    if niva in (Niva.INSTALL, Niva.UTE):
        _anropskontroll(res, toks, var, niva, ctx, djup)
        _vyer_som_lases(res, toks, var, ctx, djup)


def _ar_rollsankning(toks, i):
    return (i + 3 < len(toks) and toks[i].ar("set") and toks[i + 1].ar("local") and toks[i + 2].ar("role")
            and toks[i + 3].ar("anon", "authenticated", "service_role"))


KOD_PREFIX = frozenset({"begin", "else", "loop", "exception"})
KOD_KONTROLL = frozenset({"if", "elsif", "when", "case", "for", "foreach", "while"})


def _satsformer(res, toks, var, niva):
    """Varje sats i kod måste börja med ett känt ord eller vara en tilldelning."""
    huvud, kontroll, djup, i, deklarationer = True, False, 0, 0, False
    while i < len(toks):
        t = toks[i]
        if deklarationer:
            if t.ar("begin"):
                deklarationer = False
                huvud = True
            i += 1
            continue
        if t.kind == "tecken" and t.val == "(":
            djup += 1
        elif t.kind == "tecken" and t.val == ")":
            djup -= 1
        if t.kind == "tecken" and t.val == ";":
            huvud, kontroll, djup = True, False, 0
            i += 1
            continue
        if huvud:
            huvud = False
            if t.kind == "tecken" and t.val == "<":
                res.stopp("%s: etiketter (<<namn>>) godtas inte" % var)
            elif t.kind != "ord":
                res.stopp("%s: en sats börjar med %r" % (var, t.val))
            elif t.val == "declare":
                deklarationer = True
            elif t.val in KOD_PREFIX:
                huvud = True
            elif t.val in KOD_KONTROLL:
                kontroll = True
            elif niva == Niva.REGION and (_ar_rollsankning(toks, i) or (t.ar("reset") and _ar(
                    toks[i + 1] if i + 1 < len(toks) else None, "ord", "role"))):
                pass   # set local role anon/authenticated/service_role eller reset role i den återrullade delen
            elif t.val not in KOD_START:
                nasta = toks[i + 1] if i + 1 < len(toks) else None
                if not (nasta is not None and nasta.kind == "tecken" and nasta.val in (":", "=", ".", "[")):
                    res.stopp("%s: satsen %s godtas inte i kod" % (var, t.val.upper()))
            i += 1
            continue
        if kontroll and djup == 0 and t.ar("then", "loop"):
            huvud, kontroll = True, False
        i += 1


def _mal_tabell(s, i):
    return kort_namn(_mal_fullt(s, i))


def _mal_fullt(s, i):
    while i < len(s) and s[i].ar("only", "if", "not", "exists"):
        i += 1
    return namn_efter(s, i)[0]


def _skrivning(res, s, var, niva, ctx, djup=0):
    f = _forsta_ord(s)
    if f is None:
        return
    # satsen kan börja med kontrollord (if ... then update ...); leta upp skrivande ord på satsens toppnivå
    for i, t in enumerate(s):
        if t.kind != "ord" or t.val not in ("insert", "update", "delete", "truncate", "merge"):
            continue
        fore = s[i - 1] if i else None
        if fore is not None and fore.ar("on", "for", "key", "before", "after", "of", "or", "do", "instead"):
            if t.val == "update" and fore.ar("do"):
                if niva == Niva.INSTALL:
                    res.data("%s: insert ... on conflict do update" % var)
            continue
        if t.val in ("truncate", "merge"):
            if niva != Niva.REGION:
                res.stopp("destruktiv SQL: %s %s" % (var, t.val))
            continue
        try:
            fullt = _mal_fullt(s, i + (2 if t.val in ("insert", "delete") else 1))
            tabell = kort_namn(fullt)
        except IndexError:
            fullt = tabell = "?"
        # Standardnej, alla nivåer: zeus_agarbeslut skrivs bara genom zeus_agarbeslut_skapa* (ett anrop, inte en
        # skrivning här). Ett förfalskat ägar-ja vid installationen eller i en funktion är annars möjligt.
        if tabell == "zeus_agarbeslut":
            res.stopp("ägarbeslut: %s %s i zeus_agarbeslut (bara zeus_agarbeslut_skapa* får skapa frågor)"
                      % (var, t.val))
            continue
        if niva == Niva.REGION:
            continue
        if niva == Niva.UTE:
            res.stopp("%s: %s skriver utanför den återrullade delen" % (var, t.val))
            continue
        if fullt != tabell and not fullt.startswith("public."):
            # Standardnej: andra scheman (storage, supabase_migrations, cron, net, pg_temp ...) skrivs aldrig.
            res.stopp("standardnej: %s %s i schemat %s" % (var, t.val, fullt.split(".")[0]))
            continue
        if _ar_vy(tabell, ctx):
            res.stopp("standardnej: %s %s genom vyn %s (en vy kan skriva i tabellen under den)" % (var, t.val, tabell))
            continue
        nycklar = {x.val for x in s if x.kind == "str"}
        if nycklar & SKYDDADE_INSTALLNINGAR and (tabell == "zeus_installningar" or t.val == "update"):
            res.stopp("skyddad inställning: %s %s %s" % (var, t.val, ", ".join(sorted(nycklar & SKYDDADE_INSTALLNINGAR))))
        if niva == Niva.INSTALL:
            # Standardnej vid installationen: skrivning bara i tabeller som filen själv skapar, och nya inställningar.
            if t.val == "delete":
                res.stopp("destruktiv SQL vid installationen: %s delete" % var)
            elif tabell == "zeus_installningar":
                orsak = _installning_form(s, i, t.val, ctx)
                if orsak:
                    res.stopp("skyddad tabell: %s: %s" % (var, orsak))
                else:
                    res.data("%s: %s av en ny inställning i zeus_installningar" % (var, t.val))
            elif tabell not in ctx.nya_tabeller:
                res.stopp("standardnej: %s: %s i den befintliga tabellen %s vid installationen (bara tabeller som "
                          "filen skapar och nya inställningar)" % (var, t.val, tabell))
            else:
                if t.val == "update":
                    res.data("%s: update av rader i %s" % (var, tabell))
                _skrivning_i_egen_tabell(res, ctx, tabell, djup)
            continue
        # i funktionskroppen
        if t.val == "delete":
            res.stopp("destruktiv SQL: %s delete (AUTONOMI: delete i en funktionskropp är BK-C)" % var)
        elif t.val == "update" and _ar_triggerfunktion(var):
            res.stopp("destruktiv SQL: %s update i en triggerfunktion" % var)
        if _skyddad_tabell(tabell, ctx):
            res.stopp("skyddad tabell: %s %s %s (tak, budget, kostnad, nödstopp, ägarbeslut, utskick, spärrlista "
                      "eller rättigheter)" % (var, t.val, tabell))
        elif t.val == "update" and tabell not in ctx.nya_tabeller:
            kol = [c for c in _satta_kolumner(s, i) if c == "?" or KOSTNAD_KOLUMN.search(c)]
            if kol:
                res.stopp("skyddad kolumn: %s update av %s.%s (kostnad, budget eller tak)" % (var, tabell, kol[0]))


def _satta_kolumner(s, i):
    """Kolumnerna i update ... set a = ..., b = ... (toppnivån av set-listan)."""
    try:
        j = next(k for k in range(i, len(s)) if s[k].ar("set"))
    except StopIteration:
        return ["?"]
    ut, djup, forvantar = [], 0, True
    for t in s[j + 1:]:
        if _ar(t, "tecken", "("):
            djup += 1
            if forvantar:
                return ["?"]   # set (a, b) = (...): godtas inte som känd form
        elif _ar(t, "tecken", ")"):
            djup -= 1
        elif djup == 0 and t.ar("from", "where", "returning"):
            break
        elif djup == 0 and _ar(t, "tecken", ","):
            forvantar = True
            continue
        if forvantar and t.kind == "ord":
            ut.append(t.val)
        forvantar = False
    return ut or ["?"]


def _skyddad_tabell(tabell, ctx):
    if tabell in ctx.nya_tabeller:
        return False
    return (tabell in SKYDDADE_TABELLER or tabell in SKYDD_TABELLER or tabell in _tak_tabeller(ctx.nummer)
            or bool(SKYDDAD_TABELL_NAMN.search(tabell)) or tabell == "?")


def _ar_vy(namn, ctx):
    return namn in ctx.egna_vyer or _finns(namn, ctx.nummer, "vy")


def _installning_form(s, i, op, ctx):
    """None om satsen är en tillåten skrivning i zeus_installningar vid installationen, annars orsaken. Tillåtet:
    insert ... values med en ensam strängliteral som nyckel i varje rad, nyckeln ny (ingen tidigare migration nämner
    den) och inte skyddad, eventuellt med on conflict (nyckel) do nothing eller do update; och update ... where
    nyckel = '<literal>' för en nyckel som samma fil lägger in."""
    if op == "insert":
        return _installning_insert(s, i, ctx.nummer)[1]
    o = s[i:]
    w = [j for j, x in enumerate(o) if x.ar("where")]
    villkor = o[w[0] + 1:] if w else []
    if not (len(villkor) == 3 and villkor[0].ar("nyckel") and _ar(villkor[1], "tecken", "=")
            and villkor[2].kind == "str"):
        return "update av zeus_installningar utan where nyckel = '<literal>'"
    if villkor[2].val not in ctx.nya_installningar:
        return ("update av den befintliga inställningen %s (bara inställningar som samma fil lägger in)"
                % villkor[2].val)
    return None


def _installning_insert(s, i, nummer):
    """(nycklar, orsak) för insert i zeus_installningar som börjar på index i."""
    t = s[i:]
    try:
        _namn, j = namn_efter(t, 2)
        if not _ar(t[j], "tecken", "("):
            return [], "insert i zeus_installningar utan kolumnlista"
        kol_args, j = _argument(t, j)
        kol = [a[0].val if len(a) == 1 and a[0].kind == "ord" else None for a in kol_args]
        if "nyckel" not in kol:
            return [], "insert i zeus_installningar utan kolumnen nyckel"
        pos = kol.index("nyckel")
        if not t[j].ar("values"):
            return [], "insert i zeus_installningar som inte är values med literaler (till exempel select)"
        j += 1
        nycklar = []
        while True:
            if not _ar(t[j], "tecken", "("):
                return [], "insert i zeus_installningar med en okänd values-form"
            rad, j = _argument(t, j)
            if len(rad) != len(kol):
                return [], "insert i zeus_installningar där raden inte matchar kolumnlistan"
            k = rad[pos]
            if not (len(k) == 1 and k[0].kind == "str"):
                return [], "insert i zeus_installningar där nyckeln inte är en ensam strängliteral"
            nycklar.append(k[0].val)
            if j < len(t) and _ar(t[j], "tecken", ","):
                j += 1
                continue
            break
    except (IndexError, Oklar):
        return [], "insert i zeus_installningar som inte går att tolka"
    rest = [x.val if x.kind in ("ord", "tecken") else "" for x in t[j:]]
    if rest and not (rest == ["on", "conflict", "(", "nyckel", ")", "do", "nothing"]
                     or rest[:8] == ["on", "conflict", "(", "nyckel", ")", "do", "update", "set"]):
        return [], "insert i zeus_installningar med något annat än on conflict (nyckel) do nothing eller do update"
    for n in nycklar:
        if n in SKYDDADE_INSTALLNINGAR or SKYDD_INSTALLNING_NAMN.search(n.lower()):
            return [], "insert av den skyddade inställningen %s" % n
        if _namnd_fore(n, nummer):
            return [], "insert av den befintliga inställningen %s (bara nya nycklar)" % n
    return nycklar, None


def _skrivning_i_egen_tabell(res, ctx, tabell, djup):
    """Vid installationen körs triggers på tabellen (och policyer om filen tvingar RLS) med raden. De prövas då
    som installationskod: triggerns funktion och villkor, och policyernas uttryck."""
    nyckel = "tabell:" + tabell
    if nyckel in ctx.besokta:
        return
    ctx.besokta.add(nyckel)
    for st in ctx.triggers_pa.get(tabell, []):
        _kod(res, st, "triggern på %s (körs vid installationen)" % tabell, Niva.INSTALL, ctx, djup + 1, former=False)
    if tabell in ctx.tvingad_rls:
        for st in ctx.policyer_pa.get(tabell, []):
            _kod(res, st, "policyn på %s (prövas vid installationen)" % tabell, Niva.INSTALL, ctx, djup + 1,
                 former=False)


def _vyer_som_lases(res, toks, var, ctx, djup):
    """En vy som läses vid installationen kör vyns funktioner. Filens egna vyer prövas som installationskod; en
    befintlig vy är BK-C (standardnej). Policyer på filens egna tabeller prövas om filen tvingar RLS."""
    for i, t in enumerate(toks):
        if t.kind != "ord":
            continue
        n = t.val
        if n in ctx.egna_vyer:
            if "vy:" + n in ctx.besokta:
                continue
            ctx.besokta.add("vy:" + n)
            _kod(res, ctx.egna_vyer[n], "vyn %s (läses vid installationen)" % n, Niva.INSTALL, ctx, djup + 1,
                 former=False)
        elif _finns(n, ctx.nummer, "vy") and not (i and toks[i - 1].ar("as")):
            res.stopp("standardnej: %s läser den befintliga vyn %s vid installationen" % (var, n))
        elif n in ctx.tvingad_rls and n in ctx.policyer_pa and "rls:" + n not in ctx.besokta:
            ctx.besokta.add("rls:" + n)
            for st in ctx.policyer_pa[n]:
                _kod(res, st, "policyn på %s (prövas vid installationen)" % n, Niva.INSTALL, ctx, djup + 1,
                     former=False)


_TRIGGERFUNKTIONER = set()


def _ar_triggerfunktion(var):
    return any(var == "funktionen %s" % n for n in _TRIGGERFUNKTIONER)


def _anropskontroll(res, toks, var, niva, ctx, djup):
    for _, a in _anrop(toks):
        k = kort_namn(a)
        if k.startswith("zeus_selftest_") and niva == Niva.INSTALL:
            ctx.toppanrop.add(k)
        if k.startswith("zeus_selftest_") or a == "set_config":
            continue
        # Filens egna funktioner prövas först: en egen funktion med ett namn ur LASFUNKTIONER (public.lower(text,
        # int)) är BK-C redan när den skapas, och anropet prövas här som installationskod.
        egen = ctx.egna.get(k) if a.replace("public.", "") == k else None
        if egen is None and a in LASFUNKTIONER and not _finns(k, ctx.nummer):
            continue
        if egen is not None:
            if k in ctx.besokta:
                continue
            ctx.besokta.add(k)
            if egen["definer"]:
                res.stopp("%s anropar security definer-funktionen %s" % (var, k))
            _kod(res, egen["kropp"], "funktionen %s (körs %s)" % (k, Niva.INSTALL), Niva.INSTALL, ctx, djup + 1)
            continue
        # Standardnej: en befintlig funktion godtas inte längre som läsfunktion vid installationen, även om den är
        # stable eller immutable (en stable plpgsql-funktion kan anropa en volatile som skriver).
        res.stopp("%s anropar %s, som inte är en känd läsfunktion" % (var, a))


# ---------------------------------------------------------------- självtest

def _agarkontroll_forst(kropp, sprak="plpgsql"):
    """Sant om kroppens första körbara sats är en ägarkontroll. Formerna kommer ur historiken (de 93 vanligaste):
    `perform zeus_require_owner();`, och `if <villkor> then raise ...; end if;` där villkoret är
    `not is_admin()`, `not zeus_is_owner_or_sql()`, `not (is_admin() or ...)`, `not is_admin() and ...` eller
    `zeus_request_role() not in ('service_role', ...)` utan authenticated."""
    t = [x for x in kropp]
    i = 0
    if sprak != "plpgsql":
        return False
    if t and t[0].ar("declare"):
        while i < len(t) and not t[i].ar("begin"):
            i += 1
    if i < len(t) and t[i].ar("begin"):
        i += 1
    rest = t[i:]

    def ar_namn(j, *namn):
        if j < len(rest) and rest[j].ar("public") and j + 2 < len(rest) and _ar(rest[j + 1], "tecken", "."):
            j += 2
        return (j < len(rest) and rest[j].ar(*namn) and j + 2 < len(rest) and _ar(rest[j + 1], "tecken", "(")
                and _ar(rest[j + 2], "tecken", ")"), j + 3)

    if rest and rest[0].ar("perform"):
        ok, j = ar_namn(1, "zeus_require_owner")
        return ok and j < len(rest) and _ar(rest[j], "tecken", ";")
    if not rest or not rest[0].ar("if"):
        return False
    try:
        then = next(j for j in range(len(rest)) if rest[j].ar("then"))
    except StopIteration:
        return False
    villkor = rest[1:then]
    if not _agarvillkor(villkor):
        return False
    # then: bara raise ...; end if
    j = then + 1
    if not (j < len(rest) and rest[j].ar("raise")):
        return False
    while j < len(rest) and not _ar(rest[j], "tecken", ";"):
        j += 1
    return j + 2 < len(rest) and rest[j + 1].ar("end") and rest[j + 2].ar("if")


def _agarvillkor(villkor):
    """Villkoret i `if <villkor> then raise`. Godtagna former (ur historiken), utan or som kan släppa igenom:
    `not is_admin()`, `not zeus_is_owner_or_sql()`, `not is_admin() and <rollvillkor>` och `<rollvillkor>`, där
    rollvillkoret är `zeus_request_role() <> 'service_role'` eller `zeus_request_role() not in (...)` utan
    authenticated. `not (is_admin() or zeus_request_role() = 'service_role')` godtas också."""
    def roll(t):
        t = _utan_parenteser(t)
        if len(t) >= 2 and t[0].ar("public") and _ar(t[1], "tecken", "."):
            t = t[2:]
        text = " ".join(x.val if x.kind != "str" else "'%s'" % x.val for x in t)
        if re.match(r"^zeus_request_role \( \) (<>|! =|!=) 'service_role'$", text.replace("< >", "<>")):
            return True
        m = re.match(r"^zeus_request_role \( \) not in \( ('[a-z_]*'( , '[a-z_]*')*) \)$", text)
        return bool(m) and "authenticated" not in m.group(1) and "anon" not in m.group(1)

    def ar_admin(t):
        return _ar_anrop(t, "is_admin", "zeus_is_owner_or_sql")

    v = _utan_parenteser(villkor)
    if not v:
        return False
    if v[0].ar("not"):
        efter = v[1:]
        ands = _toppniva(efter, "and")
        if any(t.ar("or") for t in efter):
            inre = _utan_parenteser(efter)
            ors = _toppniva(inre, "or")
            if len(ors) != 1 or ands:
                return False
            vanster, hoger = inre[:ors[0]], inre[ors[0] + 1:]
            hoger_text = " ".join(x.val if x.kind != "str" else "'%s'" % x.val for x in _utan_parenteser(hoger))
            return ar_admin(vanster) and bool(re.match(r"^(public \. )?zeus_request_role \( \) = 'service_role'$",
                                                       hoger_text))
        if not ands:
            return ar_admin(efter)
        if len(ands) != 1:
            return False
        return ar_admin(efter[:ands[0]]) and roll(efter[ands[0] + 1:])
    return roll(v)


def _sjalvtest_regioner(toks):
    """Regionerna: block vars sista sats före exception är raise exception 'zeus_selftest_rollback'. Ger
    (lista, None) eller (None, orsak)."""
    rader = [i for i in range(len(toks) - 2)
             if toks[i].ar("raise") and toks[i + 1].ar("exception")
             and toks[i + 2].kind == "str" and toks[i + 2].val == "zeus_selftest_rollback"]
    if not rader:
        return None, "självtestet har inget raise exception 'zeus_selftest_rollback'"
    block, stack_vid = _block_analys(toks)
    regioner = []
    for r in rader:
        if not (r + 3 < len(toks) and _ar(toks[r + 3], "tecken", ";")):
            return None, "raise 'zeus_selftest_rollback' har fler argument"
        oppna = stack_vid[r]
        if not oppna or oppna[-1][0] != "BLOCK":
            return None, "raise 'zeus_selftest_rollback' står inte direkt i ett block (if, loop eller case)"
        b = next((b for b in block if b["begin"] == oppna[-1][1]), None)
        if b is None or b["exception"] is None:
            return None, "blocket med raise 'zeus_selftest_rollback' saknar exception-avsnitt"
        if b["exception"] != r + 4:
            return None, "raise 'zeus_selftest_rollback' är inte sista satsen före exception"
        regioner.append((b["begin"], b["exception"]))
    for start, slut in regioner:
        for i in range(start, slut):
            t = toks[i]
            if t.ar("exit", "continue", "return", "commit", "rollback", "goto"):
                return None, "den återrullade delen har %s" % t.val
            if t.kind == "tecken" and t.val == "<" and i + 1 < slut and _ar(toks[i + 1], "tecken", "<"):
                return None, "den återrullade delen har en etikett"
    return regioner, None


def _utanfor(regioner, n):
    ut, pos = [], 0
    for s, e in sorted(regioner):
        if s > pos:
            ut.append((pos, s))
        pos = max(pos, e)
    if pos < n:
        ut.append((pos, n))
    return ut


# ---------------------------------------------------------------- satser på toppnivån

class _Fil:
    def __init__(self, nummer):
        self.nummer = nummer
        self.egna = {}
        self.besokta = set()
        self.revoke_api = {}     # funktion -> roller som stängs
        self.triggers = set()
        self.nya_definer = set()
        self.ersatta = {}          # ersatt funktion -> roller i historiken
        self.grants = {}           # objekt -> roller som filen ger grant till
        self.revoke_alla_api = set()
        self.fn = None             # funktionen vars kropp prövas just nu
        self.invoker_vyer = set()
        self.index = 0
        self.claims_sjalvtester = set()
        self.alla_grants = {}       # objekt -> alla roller med grant i filen
        self.toppanrop = set()      # självtester som filen själv anropar vid installationen
        self.policy_drop = []      # (namn, tabell) för drop policy
        self.policy_create = []    # (namn, tabell, index)
        self.trigger_fn = set()     # funktioner som en create trigger i filen kör
        self.egna_tabeller = set()  # tabeller som filen skapar
        self.nya_tabeller = set()   # ... och som ingen tidigare migration skapar (create table if not exists)
        self.egna_vyer = {}         # vy -> satsen som skapar den
        self.triggers_pa = {}       # tabell -> create trigger-satser i filen
        self.policyer_pa = {}       # tabell -> create policy-satser i filen
        self.tvingad_rls = set()    # tabeller med force row level security i filen
        self.nya_installningar = set()   # nycklar som filen lägger in i zeus_installningar (tillåten form)
        self.rls_tabeller = set()   # tabeller med enable row level security i filen
        self.nya_kolumner = set()   # (tabell, kolumn) som filen lägger till med add column
        self.namnda = {}            # funktion -> satser (index) utanför dess egen create, revoke och comment


def _funktion(res, s, ctx):
    info = _funktionsinfo(s)
    k, kropp = info["namn"], info["kropp"]
    var = "funktionen %s" % k
    if info["typ"] == "procedure":
        res.stopp("%s: procedurer körs inte automatiskt" % var)
    if k in LASFUNKTIONER:
        # Granskningen av 7c2aecf (P1-1): public.lower(text, int) skuggar en läsfunktion i anropskontrollen.
        res.stopp("standardnej: %s har samma namn som en inbyggd läsfunktion" % var)
    if info["fullt"] != k and not info["fullt"].startswith("public."):
        res.stopp("%s skapas i schemat %s" % (var, info["fullt"].split(".")[0]))
    finns = _finns(k, ctx.nummer)
    sjalvtest = k.startswith("zeus_selftest_")
    if finns and not sjalvtest and _hard(k, ctx.nummer):
        res.stopp("skyddat objekt: filen ersätter %s (hård C)" % k)
    elif not finns and (k in SKYDDADE or any(m in k for m in ("auth.", "vault.", "secret"))):
        res.stopp("skyddat objekt: filen skapar %s med ett skyddat namn" % k)
    if finns and not sjalvtest:
        if _tidigare_markor(k, ctx.nummer, NODSTOPP) and NODSTOPP not in info["kropp_text"]:
            res.stopp("nödstoppet: %s kontrollerade nödstoppet förut men gör det inte längre" % var)
        ctx.ersatta[k] = _tidigare_grants(k, ctx.nummer)
        tidigare_sig = {d.get("signatur") for _, t, n, d in _fore(ctx.nummer) if t == "funktion" and n == k}
        if info["signatur"] not in tidigare_sig:
            res.stopp("överlagring: %s finns redan med en annan signatur" % var)
        if _skyddad(k, ctx.nummer):
            # En skyddad funktion (security definer, grant, policy, revoke eller markörer i historiken) ersätts
            # bara med samma villkor som en security definer-funktion.
            ctx.nya_definer.add(k)
    # 3. set <inställning> i huvudet: bara search_path och nya egna inställningar.
    huvud = info["huvud"]
    for j in range(len(huvud) - 1):
        if huvud[j].ar("set") and huvud[j + 1].kind == "ord" and not huvud[j + 1].ar("search_path"):
            nyckel, _ = namn_efter(huvud, j + 1)
            if not _ny_guc(nyckel, ctx.nummer):
                res.stopp("farligt: %s sätter %s i huvudet" % (var, nyckel))
        if huvud[j].ar("from") and huvud[j + 1].ar("current"):
            res.stopp("farligt: %s använder set ... from current" % var)
    if (info["definer"] or k in ctx.nya_definer) and not sjalvtest:
        # Prövas i slutkontrollen: stängd för public och anon (och för authenticated om den inte börjar med en
        # ägarkontroll), och kroppen klarar hela klassningen. search_path ska vara tom eller sluta med pg_temp.
        ctx.nya_definer.add(k)
        sp = _search_path(huvud)
        if sp is None:
            res.stopp("security definer: %s saknar set search_path" % var)
        elif sp[:1] == ["from"] or any(v.startswith("$") for v in sp):
            res.stopp("security definer: %s har en search_path som inte är fast" % var)
        elif sp and sp[-1] != "pg_temp" and not _samma_sp_som_fore(k, info["signatur"], sp, ctx.nummer):
            # Koordinatorn 2026-11-05: en ersatt funktion får behålla search_path = public (eller public, pg_temp
            # eller tom) från historiken. Nya funktioner och de som byter search_path ska ha pg_temp sist.
            res.stopp("security definer: %s har en search_path där pg_temp inte står sist (tom eller ..., pg_temp)"
                      % var)
    _kod(res, info["huvud"], var + " (huvudet)", Niva.RUNTIME, ctx, former=False)
    if not sjalvtest and _namner_sjalvtest(kropp):
        # Granskningen av d847635 (P3-6): bara självtester och driftflödet anropar självtester. Ett anrop från en
        # trigger eller en annan funktion kör testets kod (och dess set_config) utanför flödets kontroll.
        res.stopp("självtest: %s anropar eller nämner ett självtest" % var)
    if not sjalvtest:
        ctx.fn = k
        if info["trigger"]:
            _TRIGGERFUNKTIONER.add(k)
        try:
            _kod(res, kropp, var, Niva.RUNTIME, ctx)
        finally:
            _TRIGGERFUNKTIONER.discard(k)
            ctx.fn = None
        return
    if not _ar_tabellform(s):
        res.stopp("%s: självtestet returnerar inte en tabell med ok boolean" % var)
    elif k not in res.sjalvtester and not info["argument"]:
        res.sjalvtester.append(k)
    ctx.fn = k
    try:
        _sjalvtest_kropp(res, kropp, var, ctx)
    finally:
        ctx.fn = None


def _namner_sjalvtest(toks):
    return any((t.kind == "ord" and t.val.startswith("zeus_selftest_"))
               or (t.kind in ("str", "dollar") and "zeus_selftest_" in t.val.lower()) for t in toks)


KATALOG = ("pg_", "information_schema")


def _frammande_lasning(res, kropp, var, ctx):
    """Granskningen av d847635 (P3-6): ett självtest får inte läsa data ur tabeller som filen inte själv skapar in
    i en variabel eller i sin utdata (select ... into, :=, return query, for ... in select). Testets text kan annars
    bära tabelldata till loggen eller BK-C-frågan. Villkor (if exists, if (select ...)) är tillåtna."""
    delar, cur = [], []
    for t in kropp:
        # satser, och villkoren i if, elsif, when och while för sig (then, else och loop avslutar ett villkor)
        if _ar(t, "tecken", ";") or t.ar("then", "else", "loop"):
            if cur:
                delar.append(cur)
            cur = []
            continue
        cur.append(t)
    if cur:
        delar.append(cur)
    for st in delar:
        if st and st[0].ar("if", "elsif", "when", "while", "case"):
            continue
        tilldelar = False
        for j, t in enumerate(st):
            if t.ar("into") and not (j and st[j - 1].ar("insert")):
                tilldelar = True
            if _ar(t, "tecken", ":") and j + 1 < len(st) and _ar(st[j + 1], "tecken", "="):
                tilldelar = True
            if t.ar("return", "for", "foreach") or (t.ar("query") and j and st[j - 1].ar("return")):
                tilldelar = True
        if not tilldelar:
            continue
        for j, t in enumerate(st):
            if t.ar("from", "join") and j + 1 < len(st) and st[j + 1].kind == "ord":
                namn, _ = namn_efter(st, j + 1)
                if st[j + 1].ar("lateral", "unnest", "generate_series", "jsonb_array_elements",
                                "jsonb_array_elements_text", "jsonb_each", "jsonb_each_text", "jsonb_to_recordset",
                                "jsonb_object_keys", "public"):
                    if not st[j + 1].ar("public"):
                        continue
                nasta = namn_efter(st, j + 1)[1]
                if nasta < len(st) and _ar(st[nasta], "tecken", "("):
                    kn = kort_namn(namn)
                    if kn in LASFUNKTIONER or kn in ctx.egna:
                        continue
                kn = kort_namn(namn)
                if kn.startswith(KATALOG) or namn.startswith(("pg_catalog.", "information_schema.")):
                    continue
                if kn in ctx.egna_tabeller:
                    continue
                res.stopp("självtest: %s läser %s, som filen inte skapar, in i en variabel eller i utdata" % (var, kn))
                return


def _sjalvtest_kropp(res, kropp, var, ctx):
    _frammande_lasning(res, kropp, var, ctx)
    regioner, fel = _sjalvtest_regioner(kropp)
    if regioner is None:
        if any(t.kind == "str" and t.val == "zeus_selftest_rollback" for t in kropp):
            res.stopp("%s: %s" % (var, fel))
        # Utan återrullad del får självtestet bara läsa (prövas som kod utanför den återrullade delen).
        _kod(res, kropp, var, Niva.UTE, ctx)
        return
    for a, b in _utanfor(regioner, len(kropp)):
        _kod(res, kropp[a:b], var + " (utanför den återrullade delen)", Niva.UTE, ctx)
    for a, b in regioner:
        _kod(res, kropp[a:b], var + " (återrullad del)", Niva.REGION, ctx)


def _sats(res, s, ctx):
    f = _forsta_ord(s)
    ord_ = _ord_lista(s)
    if f is None:
        raise Oklar("sats som inte börjar med ett ord")
    if f == "comment":
        _comment(res, s, ord_, ctx)
        return
    if f in ("notify", "analyze"):
        return
    if f == "create":
        _create(res, s, ord_, ctx)
        return
    if f == "alter":
        _alter(res, s, ord_, ctx)
        return
    if f == "drop":
        _drop(res, s, ord_, ctx)
        return
    if f in ("delete", "truncate", "merge"):
        res.stopp("destruktiv SQL vid installationen: %s" % f)
        return
    if f in ("insert", "update", "select", "with", "values"):
        if f in ("select", "with", "values") and _har_ord(s, "into"):
            res.stopp("select into skapar en tabell")
        if f == "with" and _har_ord(s, "insert", "update", "delete"):
            res.stopp("with med en skrivande del vid installationen")
        # Målet prövas i _skrivning: bara tabeller som filen skapar och nya inställningar (standardnej).
        _kod(res, s, f, Niva.INSTALL, ctx)
        return
    if f == "grant":
        _grant(res, s, ord_, ctx)
        return
    if f == "revoke":
        _revoke(res, s, ord_, ctx)
        return
    if f == "do":
        kroppar = [t for t in s if t.kind in ("dollar", "str")]
        if len(kroppar) != 1 or (len(s) > 2 and not s[-1] is kroppar[0] and not s[1].ar("language")):
            raise Oklar("do-block med okänd form")
        if _har_ord(s, "language") and not _har_ord(s, "plpgsql"):
            res.stopp("do-block i ett annat språk än plpgsql")
        _kod(res, lexa(kroppar[0].val), "do-blocket", Niva.INSTALL, ctx)
        return
    res.stopp("satsen %s körs aldrig automatiskt" % f.upper())


def _create(res, s, ord_, ctx):
    i = 2 if s[1].ar("or") else 0
    objekt = s[1 + i]
    if objekt.ar("function", "procedure"):
        _funktion(res, s, ctx)
        return
    if objekt.ar("temp", "temporary", "unlogged"):
        objekt = s[2 + i]
        i += 1
    namn = None
    if objekt.ar("table"):
        namn = _mal_tabell(s, 2 + i)
        fullt = _mal_fullt(s, 2 + i)
        if fullt != namn and not fullt.startswith("public."):
            res.stopp("standardnej: create table i schemat %s" % fullt.split(".")[0])
        if _har_ord(s, "as") and _har_ord(s, "select", "with", "values", "execute"):
            res.stopp("create table ... as kör en fråga vid installationen")
        if any(t.ar("like", "inherits", "partition") for t in s):
            res.stopp("create table med like, inherits eller partition")
        _referenser(res, s, "create table %s" % namn, ctx)
        _kod(res, s, "create table %s" % namn, Niva.INSTALL, ctx, former=False)
    elif objekt.ar("unique", "index"):
        if _har_ord(s, "concurrently"):
            res.stopp("create index concurrently kan inte köras i en transaktion")
        if "on" in ord_:
            mal = _mal_tabell(s, ord_.index("on") + 1)
            if mal not in ctx.nya_tabeller:
                if objekt.ar("unique"):
                    # Standardnej: ett unikt index på en befintlig tabell kan stoppa skrivningar (beslutskön, kvitton).
                    res.stopp("standardnej: create unique index på den befintliga tabellen %s" % mal)
                if _skyddad_tabell(mal, ctx):
                    res.stopp("standardnej: create index på den skyddade tabellen %s" % mal)
                # Granskningen av 98e8aeb (P1-2): uttryck och predikat i ett index på en befintlig tabell körs vid
                # varje skrivning i tabellen. Bara läsfunktioner, kolumner och literaler.
                _bara_lasfunktioner(res, s[ord_.index("on"):], "create index på %s" % mal, ctx)
        _kod(res, s, "create index", Niva.INSTALL, ctx, former=False)
    elif objekt.ar("view", "materialized", "recursive"):
        k = next(j for j in range(1, len(s)) if s[j].kind == "ord" and not s[j].ar(
            "or", "replace", "view", "materialized", "recursive", "temp", "temporary", "if", "not", "exists"))
        fullt_v = namn_efter(s, k)[0]
        namn = kort_namn(fullt_v)
        if fullt_v != namn and not fullt_v.startswith("public."):
            # Granskningen av 98e8aeb (P3): en vy i pg_temp eller ett annat schema skuggar en tabell i public.
            res.stopp("standardnej: vyn %s skapas i schemat %s" % (namn, fullt_v.split(".")[0]))
        ord_v = " ".join(ord_)
        if re.search(r"\bwith \( security_invoker( = (true|on|1))? \)", ord_v):
            ctx.invoker_vyer.add(namn)
        else:
            # 7. En vy utan security_invoker går förbi RLS på tabellerna under den.
            res.stopp("försvagad säkerhet: vyn %s saknar security_invoker = true" % namn)
        if i and _finns(namn, ctx.nummer, "vy") and _skyddad(namn, ctx.nummer):
            res.stopp("skyddat objekt: filen ersätter vyn %s" % kort_namn(namn))
        if objekt.ar("materialized"):
            res.stopp("create materialized view kör en fråga vid installationen")
        _kod(res, s, "vyn %s" % kort_namn(namn), Niva.RUNTIME, ctx, former=False)
    elif objekt.ar("trigger") or (objekt.ar("constraint") and _har_ord(s, "trigger")):
        tnamn = ord_[ord_.index("trigger") + 1]
        on = ord_.index("on")
        tabell = namn_efter(s, on + 1)[0]
        if kort_namn(tabell) in TRIGGER_TABELLER or tabell.startswith(("auth.", "vault.")) or (
                tabell != kort_namn(tabell) and not tabell.startswith("public.")):
            res.stopp("trigger på en skyddad tabell: %s på %s" % (tnamn, tabell))
        if _finns(tnamn, ctx.nummer, "trigger") and (i or _skyddad(tnamn, ctx.nummer)):
            res.stopp("skyddat objekt: filen ersätter triggern %s" % tnamn)
        if kort_namn(tabell) in _tak_tabeller(ctx.nummer):
            res.stopp("trigger på en tabell med tak: %s på %s körs före eller efter taket" % (tnamn, kort_namn(tabell)))
        tfn = _trigger_funktion(s, ord_)
        if tfn and tfn.startswith("zeus_selftest_"):
            res.stopp("självtest: triggern %s kör självtestet %s" % (tnamn, tfn))
        # Standardnej (granskningen av 7c2aecf, P1-3): en ny trigger bara på en tabell som filen själv skapar, och
        # bara med en funktion som filen själv skapar. Triggers på befintliga tabeller (spärrlistan, utskick,
        # kostnader, tak) är BK-C.
        if kort_namn(tabell) not in ctx.nya_tabeller:
            res.stopp("standardnej: triggern %s på den befintliga tabellen %s" % (tnamn, kort_namn(tabell)))
        if not tfn or tfn not in ctx.egna:
            res.stopp("standardnej: triggern %s kör %s, som filen inte skapar" % (tnamn, tfn or "?"))
        _kod(res, s, "triggern %s" % tnamn, Niva.RUNTIME, ctx, former=False)
    elif objekt.ar("policy"):
        _policy(res, s, ord_, ctx)
    elif objekt.ar("type", "sequence", "domain"):
        k = 2 + i
        while k < len(s) and s[k].ar("if", "not", "exists"):
            k += 1
        fullt_t = namn_efter(s, k)[0]
        if fullt_t != kort_namn(fullt_t) and not fullt_t.startswith("public."):
            res.stopp("standardnej: create %s i schemat %s" % (objekt.val, fullt_t.split(".")[0]))
        _kod(res, s, "create %s" % objekt.val, Niva.INSTALL, ctx, former=False)
    elif objekt.ar("extension"):
        namn = [t.val for t in s[2 + i:] if t.kind in ("ord", "str") and not t.ar("if", "not", "exists")]
        if not namn or namn[0] not in TILLATEN_EXTENSION or _har_ord(s, "schema", "cascade"):
            res.stopp("create extension %s" % (namn[0] if namn else "?"))
    else:
        res.stopp("create %s körs aldrig automatiskt" % objekt.val)
    if namn and any(o in namn for o in NYCKEL_ORD):
        res.stopp("nycklar och konton: create %s" % namn)


def _policy(res, s, ord_, ctx):
    if "on" not in ord_:
        raise Oklar("policy utan tabell")
    tabell = namn_efter(s, ord_.index("on") + 1)[0]
    if ord_[0] == "create":
        ctx.policy_create.append((ord_[2], kort_namn(tabell), ctx.index))
    if tabell.startswith(("auth.", "vault.")) or kort_namn(tabell) in SKYDDADE_TABELLER:
        res.stopp("policy på en skyddad tabell: %s" % tabell)
    if "restrictive" in ord_:
        return
    roller = []
    if "to" in ord_:
        k = ord_.index("to") + 1
        while k < len(ord_) and ord_[k] not in ("using", "with"):
            if ord_[k] != ",":
                roller.append(ord_[k])
            k += 1
    else:
        roller = ["public"]
    if any(r not in ("authenticated", "service_role") for r in roller):
        res.stopp("försvagad säkerhet: policyn gäller %s" % ", ".join(roller))
        return
    if roller == ["service_role"]:
        return
    for nyckel in ("using", "check"):
        if nyckel in ord_:
            j = ord_.index(nyckel) + 1
            if j < len(s) and _ar(s[j], "tecken", "("):
                uttr, _ = _argument(s, j)
                inne = [t for a in uttr for t in a if t.kind != "tecken"]
                if not inne or all(t.ar("true") for t in inne):
                    res.stopp("försvagad säkerhet: policyn har %s (true)" % ("using" if nyckel == "using" else
                                                                             "with check"))
    uttryck = []
    hittad = False
    for nyckel in ("using", "check"):
        if nyckel in ord_:
            j = ord_.index(nyckel) + 1
            if j < len(s) and _ar(s[j], "tecken", "("):
                uttr, _ = _argument(s, j)
                inne = [t for a in uttr for t in a]
                uttryck += inne
                hittad = True
                if not _agarkonjunkt(inne):
                    res.stopp("försvagad säkerhet: policyns %s har ingen ägarkontroll som eget konjunkt (och inget "
                              "or)" % ("using" if nyckel == "using" else "with check"))
    if not hittad:
        res.stopp("försvagad säkerhet: policyn saknar ägarkontroll (is_admin eller motsvarande)")
    _kod(res, uttryck, "policyn", Niva.RUNTIME, ctx, former=False)


def _toppniva(toks, ord_):
    """Index för ord_ på parentesnivå 0."""
    ut, djup = [], 0
    for i, t in enumerate(toks):
        if _ar(t, "tecken", "("):
            djup += 1
        elif _ar(t, "tecken", ")"):
            djup -= 1
        elif djup == 0 and t.ar(ord_):
            ut.append(i)
    return ut


def _utan_parenteser(toks):
    while len(toks) >= 2 and _ar(toks[0], "tecken", "(") and _ar(toks[-1], "tecken", ")"):
        inre, slut = _argument(toks, 0)
        if slut != len(toks) or len(inre) != 1:
            break
        toks = inre[0]
    return toks


def _ar_anrop(toks, *namn):
    t = _utan_parenteser(toks)
    if len(t) >= 2 and t[0].ar("public") and _ar(t[1], "tecken", "."):
        t = t[2:]
    return len(t) == 3 and t[0].ar(*namn) and _ar(t[1], "tecken", "(") and _ar(t[2], "tecken", ")")


def _agarkonjunkt(toks):
    """2 (granskningen 2026-11-05): ägarkontrollen ska vara ett eget konjunkt i ett AND, och uttrycket får inte
    innehålla or på någon nivå."""
    toks = _utan_parenteser(toks)
    if any(t.ar("or") for t in toks):
        return False
    delar, start = [], 0
    for i in _toppniva(toks, "and") + [len(toks)]:
        delar.append(toks[start:i])
        start = i + 1
    return any(_ar_anrop(d, "is_admin", "zeus_is_owner_or_sql") for d in delar)


ALTER_TABLE_OK = re.compile(
    r"^(add (column )?(if not exists )?[a-z_0-9]+ .*"
    r"|add (constraint [a-z_0-9]+ )?(check|unique|primary key|foreign key) .*"
    r"|alter (column )?[a-z_0-9]+ (set default .*|drop default|set not null|drop not null)"
    r"|drop constraint (if exists )?[a-z_0-9]+"
    r"|validate constraint [a-z_0-9]+"
    r"|(enable|force) row level security"
    r"|enable trigger [a-z_0-9]+)$")
# Standardnej: på en befintlig tabell bara åtgärder som lägger till eller stramar åt (inte drop constraint, drop not
# null, set default, drop default eller enable trigger).
BEFINTLIG_ALTER_OK = re.compile(r"^add (column )?(if not exists )?[a-z_0-9]+ .*$")
# Granskningen av 98e8aeb (P1-2): ord som gör add column till ett villkor eller en beräkning på befintliga rader.
BEFINTLIG_FORBJUDNA_ORD = ("constraint", "check", "references", "generated", "unique", "primary", "not", "collate",
                           "identity", "exclude", "foreign")


def _alter(res, s, ord_, ctx):
    mal = ord_[1] if len(ord_) > 1 else ""
    if mal == "type" and "add" in ord_ and "value" in ord_:
        return
    if mal != "table":
        res.stopp("alter %s körs aldrig automatiskt" % mal)
        return
    k = 2
    while k < len(s) and s[k].ar("if", "exists", "only"):
        k += 1
    tabell, j = namn_efter(s, k)
    kort = kort_namn(tabell)
    if tabell != kort and not tabell.startswith("public."):
        res.stopp("alter table i schemat %s" % tabell.split(".")[0])
    if any(o in kort for o in NYCKEL_ORD):
        res.stopp("nycklar och konton: alter table %s" % kort)
    # Åtgärderna, delade vid komman på översta nivån.
    atgarder, cur, djup = [], [], 0
    for t in s[j:]:
        if t.kind == "tecken" and t.val == "(":
            djup += 1
        elif t.kind == "tecken" and t.val == ")":
            djup -= 1
        if t.kind == "tecken" and t.val == "," and djup == 0:
            atgarder.append(cur)
            cur = []
            continue
        cur.append(t)
    atgarder.append(cur)
    for a in atgarder:
        text = " ".join(t.val if t.kind != "str" else "'s'" for t in a)
        text = re.sub(r" ([(),.:]) ", r"\1", " %s " % text).strip()
        text_ord = " ".join(t.val for t in a if t.kind == "ord")
        if not ALTER_TABLE_OK.match(" ".join(t.val if t.kind == "ord" else ("x" if t.kind != "tecken" else t.val)
                                             for t in a)):
            res.stopp("alter table %s: åtgärden %r känns inte igen som säker" % (kort, text_ord[:60]))
            continue
        form = " ".join(t.val if t.kind == "ord" else ("x" if t.kind != "tecken" else t.val) for t in a)
        if kort not in ctx.nya_tabeller:
            # Granskningen av 98e8aeb (P1-2): ingen alter alls på skyddade tabeller, och på andra befintliga tabeller
            # bara add column utan villkor, med en default av läsfunktioner och literaler.
            if _skyddad_tabell(kort, ctx):
                res.stopp("skyddad tabell: alter table %s %s" % (kort, text_ord[:40]))
            elif not BEFINTLIG_ALTER_OK.match(form) or _har_ord(_utan_if_not_exists(a), *BEFINTLIG_FORBJUDNA_ORD):
                res.stopp("standardnej: alter table %s %s på en befintlig tabell (bara add column utan check, "
                          "references, generated, not null eller constraint)" % (kort, text_ord[:40]))
            _bara_lasfunktioner(res, a, "alter table %s" % kort, ctx)
        _referenser(res, a, "alter table %s" % kort, ctx)
        if re.search(r"\bon (delete|update) set\b", form):
            res.stopp("alter table %s: on delete/update set null eller set default ändrar befintliga rader" % kort)
        if _har_ord(a, "cascade"):
            res.stopp("alter table %s: cascade" % kort)
        _kod(res, a, "alter table %s" % kort, Niva.INSTALL, ctx, former=False)


def _utan_if_not_exists(a):
    ut, i = [], 0
    while i < len(a):
        if a[i].ar("if") and i + 2 < len(a) and a[i + 1].ar("not") and a[i + 2].ar("exists"):
            i += 3
            continue
        ut.append(a[i])
        i += 1
    return ut


def _bara_lasfunktioner(res, toks, var, ctx):
    """Granskningen av 98e8aeb (P1-2): i uttryck på befintliga tabeller (default, index) bara LASFUNKTIONER, och
    aldrig en egen funktion med samma namn."""
    for _, a in _anrop(toks):
        k = kort_namn(a)
        if a not in LASFUNKTIONER or k in ctx.egna or _finns(k, ctx.nummer):
            res.stopp("standardnej: %s anropar %s (bara läsfunktioner på befintliga tabeller)" % (var, a))


def _referenser(res, toks, var, ctx):
    """Granskningen av 98e8aeb (P1-2, P3): en främmande nyckel mot en befintlig tabell. BK-C mot skyddade tabeller och
    med on delete eller on update (restrict, cascade, set null, set default); bara no action godtas."""
    for i, t in enumerate(toks):
        if not t.ar("references"):
            continue
        mal = _mal_tabell(toks, i + 1)
        if mal in ctx.nya_tabeller:
            continue
        if _skyddad_tabell(mal, ctx):
            res.stopp("standardnej: %s har en främmande nyckel mot den skyddade tabellen %s" % (var, mal))
        j, djup = i + 1, 0
        while j < len(toks):
            x = toks[j]
            if _ar(x, "tecken", "("):
                djup += 1
            elif _ar(x, "tecken", ")"):
                if djup == 0:
                    break
                djup -= 1
            elif djup == 0 and _ar(x, "tecken", ","):
                break
            if x.ar("on") and j + 1 < len(toks) and toks[j + 1].ar("delete", "update"):
                if not (j + 3 < len(toks) and toks[j + 2].ar("no") and toks[j + 3].ar("action")):
                    res.stopp("standardnej: %s har en främmande nyckel mot %s med on %s %s" % (
                        var, mal, toks[j + 1].val, toks[j + 2].val if j + 2 < len(toks) else "?"))
            j += 1


def _comment(res, s, ord_, ctx):
    """Granskningen av 98e8aeb: comment bara på objekt som filen skapar (tabell, vy, funktion, kolumn i en ny tabell
    eller en kolumn som filen lägger till)."""
    typ = ord_[2] if len(ord_) > 2 else ""
    if typ in ("table", "view", "function"):
        n = kort_namn(namn_efter(s, 3)[0])
        if _nytt_eget_objekt(n, ctx):
            return
    elif typ == "column":
        namn, _ = namn_efter(s, 3)
        delar = namn.split(".")
        if delar[0] == "public":
            delar = delar[1:]
        if len(delar) == 2 and (delar[0] in ctx.nya_tabeller or tuple(delar) in ctx.nya_kolumner):
            return
    res.stopp("standardnej: comment on %s på ett objekt som filen inte skapar" % typ)


def _drop(res, s, ord_, ctx):
    typ = ord_[1] if len(ord_) > 1 else ""
    if typ == "policy" and "on" in ord_ and not _har_ord(s, "cascade"):
        k = 2
        while k < len(s) and s[k].ar("if", "exists"):
            k += 1
        tabell = namn_efter(s, ord_.index("on") + 1)[0]
        if tabell.startswith(("auth.", "vault.")) or kort_namn(tabell) in SKYDDADE_TABELLER:
            res.stopp("drop policy på en skyddad tabell: %s" % tabell)
        ctx.policy_drop.append((s[k].val, kort_namn(tabell), ctx.index))   # prövas i slutkontrollen
        return
    if typ not in ("function", "trigger", "index"):
        res.stopp("destruktiv SQL vid installationen: drop %s" % typ)
        return
    if _har_ord(s, "cascade"):
        res.stopp("drop ... cascade kan ta bort mer än objektet")
    k = 2
    while k < len(s) and s[k].ar("if", "exists"):
        k += 1
    namn = kort_namn(namn_efter(s, k)[0])
    if typ == "function" and _hard(namn, ctx.nummer):
        res.stopp("skyddat objekt: drop function %s" % namn)
    if typ == "function" and _finns(namn, ctx.nummer):
        # Granskningen av d847635 (P2-5): drop av en befintlig funktion tar bort dess rättigheter och kan följas av
        # en ny definition med andra (eller en lucka där en trigger eller vy saknar funktionen).
        res.stopp("drop function av den befintliga funktionen %s" % namn)
    if typ == "trigger" and _finns(namn, ctx.nummer, "trigger"):
        # Granskningen av d847635 (P1-1): drop av en befintlig trigger stänger av det den vaktar (taken i 025).
        res.stopp("drop trigger av den befintliga triggern %s" % namn)
    if typ == "trigger":
        on = ord_.index("on") if "on" in ord_ else None
        tabell = namn_efter(s, on + 1)[0] if on is not None else ""
        if kort_namn(tabell) in TRIGGER_TABELLER or tabell.startswith(("auth.", "vault.")):
            res.stopp("drop trigger på en skyddad tabell: %s" % tabell)
        if _skyddad(namn, ctx.nummer) or namn.endswith("_vakt"):
            res.stopp("skyddat objekt: drop trigger %s" % namn)
    if typ == "index":
        # Standardnej: drop index kan ta bort ett unikt index som skyddar mot dubbletter (kvitton, beslutskön).
        res.stopp("standardnej: drop index %s" % namn)


def _grant(res, s, ord_, ctx):
    if "to" not in ord_ or "on" not in ord_:
        res.stopp("grant av en roll")
        return
    till = [o for o in ord_[ord_.index("to") + 1:] if o not in (",", "with", "grant", "option")]
    andra = [r for r in till if r not in ("service_role", "authenticated")]
    if andra:
        res.stopp("försvagad säkerhet: grant till %s" % ", ".join(andra))
    on = ord_.index("on")
    objekt = ord_[on + 1] if on + 1 < len(ord_) else ""
    namn = _objektnamn(s, on + 1, ord_.index("to"))
    if "authenticated" in till:
        if objekt in ("function", "procedure", "routine") and ord_[:2] == ["grant", "execute"]:
            for n in namn:
                ctx.grants.setdefault(n, set()).add("authenticated")   # prövas i slutkontrollen
        elif objekt in ("function", "procedure", "routine", "all", "schema", "sequence", "database", "large"):
            res.stopp("försvagad säkerhet: grant till authenticated på %s" % objekt)
        else:
            for n in namn:
                if n not in ctx.invoker_vyer:
                    res.stopp("försvagad säkerhet: grant till authenticated på %s (bara vyer med security_invoker)" % n)
    _kod(res, s, "grant", Niva.RUNTIME, ctx, former=False)


def _objekt_med_signatur(s, start, slut):
    """(namn, signatur eller None) för objekten i en grant eller revoke."""
    ut, k = [], start
    while k < slut:
        t = s[k]
        if t.kind == "ord" and t.val not in ("function", "functions", "table", "tables", "procedure", "routine",
                                             "sequence", "all", "in", "schema", "view"):
            n, j = namn_efter(s, k)
            sig = None
            if j < slut and _ar(s[j], "tecken", "("):
                sig = _signatur(s, j)
                _, j = _argument(s, j)
            ut.append((kort_namn(n), sig))
            k = j
            continue
        k += 1
    return ut


def _objektnamn(s, start, slut):
    """Namnen på objekten i en grant eller revoke (argumentlistor hoppas över)."""
    ut, k = [], start
    while k < slut:
        t = s[k]
        if t.kind == "ord" and t.val not in ("function", "functions", "table", "tables", "procedure", "routine",
                                             "sequence", "all", "in", "schema", "view"):
            n, j = namn_efter(s, k)
            ut.append(kort_namn(n))
            if j < slut and _ar(s[j], "tecken", "("):
                _, j = _argument(s, j)
            k = j
            continue
        k += 1
    return ut


def _revoke(res, s, ord_, ctx):
    if "on" not in ord_ or "from" not in ord_:
        res.stopp("revoke av en roll")
        return
    fran = ord_[ord_.index("from") + 1:]
    namn = _objektnamn(s, ord_.index("on") + 1, ord_.index("from"))
    if "authenticated" in fran:
        # Granskningen av 7c2aecf (P1-5): revoke från authenticated tar ägarens åtkomst (beslutskön, nödstoppet).
        # Bara på objekt som filen själv skapar; revoke från service_role, anon och public är BK-A.
        for n in namn:
            if not _nytt_eget_objekt(n, ctx):
                res.stopp("rättigheter: revoke från authenticated på det befintliga objektet %s" % n)
    # 4. revoke från service_role minskar rättigheter och är BK-A (Tobias 2026-11-05). Rättigheterna räknas i
    # förväg i klassa_text, per signatur och bara efter create function.
    _kod(res, s, "revoke", Niva.RUNTIME, ctx, former=False)


def _nytt_eget_objekt(n, ctx):
    """Sant om filen skapar objektet och ingen tidigare migration har det (självtester får ersättas)."""
    if n in ctx.egna:
        return n.startswith("zeus_selftest_") or not _finns_annan(n, ctx.nummer)
    if n in ctx.egna_vyer:
        return not _finns_annan(n, ctx.nummer, "vy")
    return n in ctx.nya_tabeller


def _intern_och_aterstalld(ctx, fn, nyckel):
    """Lättnaden för en befintlig inställning (zeus.*_fn) i en intern funktion. Granskningen av d847635 (P1-3):
    - samma fil stänger funktionen uttryckligen med revoke ... from public, anon, authenticated (samma signatur,
      efter create), eftersom EXECUTE ges till PUBLIC som standard och till anon och authenticated i Supabase;
    - ingen grant till anon, authenticated eller public, i historiken eller i filen;
    - inte en triggerfunktion, och ingen trigger i filen kör den;
    - kroppen sätter nyckeln exakt två gånger: först till en literal som inte är tom, sist till '', båda som egna
      satser i kroppens yttersta block (inte i if, loop, case eller ett inre block), och utan return, exit,
      continue eller goto mellan dem. Ett fel mellan dem rullar tillbaka set_config med transaktionen."""
    info = ctx.egna.get(fn)
    if info is None or info["trigger"] or fn in ctx.trigger_fn or fn in _TRIGGERFUNKTIONER:
        return False
    if nyckel not in TILLATNA_FLAGGOR or nyckel in _skyddande_flaggor(ctx.nummer):
        return False   # standardnej: bara flaggorna i vitlistan (och aldrig en som en vakt för C- eller B-saker läser)
    if not ({"public", "anon", "authenticated"} <= ctx.revoke_api.get(fn, set())):
        return False
    if (_tidigare_grants(fn, ctx.nummer) | ctx.grants.get(fn, set())) & {"anon", "authenticated", "public"}:
        return False
    if info["sprak"] != "plpgsql":
        return False
    toks = info["kropp"]
    try:
        _block, stack_vid = _block_analys(toks)
    except Oklar:
        return False
    traffar = []
    for i, t in enumerate(toks):
        if t.ar("set_config") and i + 1 < len(toks) and _ar(toks[i + 1], "tecken", "("):
            args, _ = _argument(toks, i + 1)
            if not (args and len(args[0]) == 1 and args[0][0].kind == "str"):
                return False   # en nyckel som inte är en literal
            if args[0][0].val != nyckel:
                continue
            varde = args[1][0].val if len(args) > 1 and len(args[1]) == 1 and args[1][0].kind == "str" else None
            # satsen: perform set_config(...) direkt i det yttersta blocket
            yttersta = len(stack_vid[i]) == 1 and stack_vid[i][0][0] == "BLOCK"
            egen_sats = i >= 1 and toks[i - 1].ar("perform") and (i < 2 or _ar(toks[i - 2], "tecken", ";")
                                                                   or toks[i - 2].ar("begin"))
            traffar.append((i, varde, yttersta and egen_sats))
    if len(traffar) != 2:
        return False
    (a, forsta, ok_a), (b, sista, ok_b) = traffar
    if not (ok_a and ok_b and forsta not in (None, "") and sista == ""):
        return False
    if any(t.ar("return", "exit", "continue", "goto") for t in toks[a:b]):
        return False
    return True


def _samma_sp_som_fore(namn, signatur, sp, nummer):
    """Sant om den senaste tidigare definitionen med samma signatur hade exakt samma search_path, och den är
    public, public, pg_temp eller tom."""
    defs = [(nr, d.get("sp")) for nr, t, n, d in _fore(nummer)
            if t == "funktion" and n == kort_namn(namn) and d.get("signatur") == signatur]
    if not defs:
        return False
    fore = max(defs, key=lambda x: x[0])[1]
    return fore == sp and sp in (["public"], ["public", "pg_temp"], [])


def _search_path(huvud):
    """Värdena i set search_path (= eller to) i funktionshuvudet, eller None om det saknas."""
    for i in range(len(huvud) - 2):
        if huvud[i].ar("set") and huvud[i + 1].ar("search_path"):
            j = i + 2
            if huvud[j].ar("to") or _ar(huvud[j], "tecken", "="):
                j += 1
            ut = []
            while j < len(huvud) and (huvud[j].kind in ("str", "ord") or _ar(huvud[j], "tecken", ",")):
                t = huvud[j]
                if t.kind == "ord" and t.val in ("as", "language", "security", "set", "stable", "immutable",
                                                 "volatile", "returns", "cost", "rows", "strict", "leakproof",
                                                 "parallel", "begin"):
                    break
                if t.kind == "str":
                    ut += [v.strip().strip('"') for v in t.val.split(",") if v.strip()]
                elif t.kind == "ord":
                    ut.append(t.val)
                j += 1
            return ut
    return None


def _slutkontroll(res, ctx):
    # Granskningen av 98e8aeb (P2): en ny tabell utan enable row level security i samma fil är öppen för API-rollerna.
    for tab in sorted(ctx.nya_tabeller - ctx.rls_tabeller):
        res.stopp("försvagad säkerhet: den nya tabellen %s får inte enable row level security i samma fil" % tab)
    _slutkontroll_resten(res, ctx)


def _slutkontroll_resten(res, ctx):
    """En ny security definer-funktion ska stängas för public, anon och authenticated i samma fil, och ett
    självtest som är security definer för anon och authenticated."""
    for n in ctx.nya_definer:
        stangd = ctx.revoke_api.get(n, set())
        info = ctx.egna[n]
        agare = _agarkontroll_forst(info["kropp"], info["sprak"])
        kraver = {"public", "anon"} | (set() if agare else {"authenticated"})
        if not (kraver <= stangd):
            res.stopp("security definer: %s stängs inte för %s i samma fil" % (n, ", ".join(sorted(kraver - stangd))))
    for n, roller in ctx.grants.items():
        if "authenticated" in roller:
            info = ctx.egna.get(n)
            kropp = info["kropp"] if info else (lexa(_senaste_kropp(n, ctx.nummer)) if _senaste_kropp(n, ctx.nummer)
                                                 else None)
            sprak = info["sprak"] if info else "plpgsql"
            if kropp is None or not _agarkontroll_forst(kropp, sprak):
                res.stopp("försvagad säkerhet: grant till authenticated på %s, som inte börjar med en ägarkontroll" % n)
            elif n in ctx.ersatta and "authenticated" not in ctx.ersatta[n]:
                res.stopp("försvagad säkerhet: den ersatta funktionen %s får en ny grant till authenticated" % n)
    # 1. En ersatt funktion behåller sina rättigheter (create or replace): är den anropbar för anon, authenticated
    # eller public enligt historiken, och stängs inte i filen, måste den börja med en ägarkontroll.
    for n, tidigare in ctx.ersatta.items():
        info = ctx.egna[n]
        oppen = (tidigare & {"anon", "authenticated", "public"}) - ctx.revoke_api.get(n, set())
        if oppen and not _agarkontroll_forst(info["kropp"], info["sprak"]):
            res.stopp("skyddat objekt: den ersatta funktionen %s kan anropas av %s och börjar inte med en "
                      "ägarkontroll" % (n, ", ".join(sorted(oppen))))
    # 2 (koordinatorn 2026-11-05): request.jwt.claims i ett självtest kräver att självtestet är stängt för alla
    # API-roller inklusive service_role, saknar grant och inte anropas av migrationen själv.
    for n in ctx.claims_sjalvtester:
        stangd = ctx.revoke_api.get(n, set())
        if not ({"public", "anon", "authenticated", "service_role"} <= stangd):
            res.stopp("självtestet %s sätter request.jwt.claims men stängs inte för public, anon, authenticated "
                      "och service_role" % n)
        if ctx.alla_grants.get(n):
            res.stopp("självtestet %s sätter request.jwt.claims men har grant till %s" % (
                n, ", ".join(sorted(ctx.alla_grants[n]))))
        if n in ctx.toppanrop:
            res.stopp("självtestet %s sätter request.jwt.claims och anropas av migrationen själv" % n)
        if ctx.namnda.get(n):
            # Granskningen av d847635 (P3-6): ett claims-självtest får inte nämnas av någon annan sats i filen (en
            # funktion, en trigger, ett do-block eller en execute-literal som anropar det).
            res.stopp("självtestet %s sätter request.jwt.claims och nämns av en annan sats i filen" % n)
    # 5. drop policy är BK-A bara om samma fil skapar samma policy på samma tabell efteråt.
    for namn, tabell, i in ctx.policy_drop:
        if not any(n == namn and t == tabell and j > i for n, t, j in ctx.policy_create):
            res.stopp("försvagad säkerhet: drop policy %s utan en ny create policy %s på %s" % (namn, namn, tabell))
    for n, info in ctx.egna.items():
        if info["definer"] and n.startswith("zeus_selftest_"):
            stangd = ctx.revoke_api.get(n, set())
            if not ({"anon", "authenticated"} <= stangd):
                res.stopp("självtestet %s är security definer men stängs inte för anon och authenticated" % n)


def klassa_text(text, fil="<text>", nummer=None, djup=0):
    res = Resultat(fil)
    m = FILNAMN.match(Path(fil).name)
    ctx = _Fil(nummer if nummer is not None else (m.group(1) if m else None))
    try:
        toks = lexa(text)
        alla = satser(toks)
        for i, s in enumerate(alla):
            fi = _funktionsinfo(s)
            if fi:
                fi["index"] = i
                if fi["namn"] in ctx.egna and ctx.egna[fi["namn"]]["signatur"] != fi["signatur"]:
                    res.stopp("överlagring: filen skapar %s med två olika signaturer" % fi["namn"])
                ctx.egna[fi["namn"]] = fi
    except Oklar as e:
        res.stopp("filen går inte att tolka säkert: %s" % e)
        return res
    res.funktioner = set(ctx.egna)
    for i_sats, s in enumerate(alla):
        o = _ord_lista(s)
        try:
            if o[:1] == ["create"] and "trigger" in o[:4] and "on" in o:
                tfn = _trigger_funktion(s, o)
                if tfn:
                    ctx.trigger_fn.add(tfn)
            if o[:1] == ["create"] and "table" in o[:4]:
                k = o.index("table") + 1
                while k < len(s) and s[k].ar("if", "not", "exists"):
                    k += 1
                fullt = namn_efter(s, k)[0]
                if fullt == kort_namn(fullt) or fullt.startswith("public."):
                    ctx.egna_tabeller.add(kort_namn(fullt))
            if o[:1] == ["create"] and "view" in o[:5]:
                k = next(j for j in range(1, len(s)) if s[j].kind == "ord" and not s[j].ar(
                    "or", "replace", "view", "materialized", "recursive", "temp", "temporary", "if", "not", "exists"))
                ctx.egna_vyer[kort_namn(namn_efter(s, k)[0])] = s
            if o[:1] == ["create"] and "trigger" in o[:4] and "on" in o:
                ctx.triggers_pa.setdefault(kort_namn(namn_efter(s, o.index("on") + 1)[0]), []).append(s)
            if o[:2] == ["create", "policy"] and "on" in o:
                ctx.policyer_pa.setdefault(kort_namn(namn_efter(s, o.index("on") + 1)[0]), []).append(s)
            if o[:2] == ["alter", "table"]:
                k = 2
                while k < len(s) and s[k].ar("if", "exists", "only"):
                    k += 1
                tab = kort_namn(namn_efter(s, k)[0])
                if "enable" in o and "row" in o and "security" in o:
                    ctx.rls_tabeller.add(tab)
                for j in range(len(o) - 1):
                    if o[j] == "add":
                        m = j + 1
                        if o[m:m + 1] == ["column"]:
                            m += 1
                        if o[m:m + 3] == ["if", "not", "exists"]:
                            m += 3
                        if m < len(o) and o[m] not in ("constraint", "check", "unique", "primary", "foreign", ""):
                            ctx.nya_kolumner.add((tab, o[m]))
            if o[:2] == ["alter", "table"] and "force" in o:
                k = 2
                while k < len(s) and s[k].ar("if", "exists", "only"):
                    k += 1
                ctx.tvingad_rls.add(kort_namn(namn_efter(s, k)[0]))
            if o[:1] == ["insert"] and len(s) > 2 and _mal_tabell(s, 2) == "zeus_installningar":
                nycklar, orsak = _installning_insert(s, 0, ctx.nummer)
                if orsak is None:
                    ctx.nya_installningar.update(nycklar)
            egen_create = (_funktionsinfo(s) or {}).get("namn")
            if o[:1] not in (["revoke"], ["comment"]):
                for n in ctx.egna:
                    if n == egen_create or not n.startswith("zeus_selftest_"):
                        continue
                    if any((t.kind == "ord" and t.val == n) or (t.kind in ("str", "dollar") and n in t.val.lower())
                           for t in s):
                        ctx.namnda.setdefault(n, set()).add(i_sats)
            if o[:1] == ["grant"] and "to" in o and "on" in o:
                for n in _objektnamn(s, o.index("on") + 1, o.index("to")):
                    ctx.alla_grants.setdefault(n, set()).update(
                        r for r in o[o.index("to") + 1:] if r not in (",", "with", "grant", "option"))
            if o[:1] == ["grant"] and "to" in o and "on" in o and o[o.index("on") + 1] in (
                    "function", "procedure", "routine"):
                till = set(o[o.index("to") + 1:]) & {"anon", "authenticated", "public"}
                for n in _objektnamn(s, o.index("on") + 1, o.index("to")):
                    if till:
                        ctx.grants.setdefault(n, set()).update(till)
            if o[:1] == ["revoke"] and "from" in o and "on" in o:
                for n, sig in _objekt_med_signatur(s, o.index("on") + 1, o.index("from")):
                    egen = ctx.egna.get(n)
                    if egen is not None:
                        # 1. Revoke räknas bara för samma signatur och bara efter create function.
                        if sig is not None and sig != egen["signatur"]:
                            continue
                        if i_sats <= egen["index"]:
                            continue
                    ctx.revoke_api.setdefault(n, set()).update(o[o.index("from") + 1:])
        except (Oklar, IndexError, ValueError):
            pass
    ctx.nya_tabeller = {t for t in ctx.egna_tabeller if not _finns_annan(t, ctx.nummer, "tabell")}
    res.nya_objekt = {
        "relationer": sorted(ctx.nya_tabeller | {v for v in ctx.egna_vyer if not _finns_annan(v, ctx.nummer, "vy")}),
        "funktioner": sorted(n for n in ctx.egna if not n.startswith("zeus_selftest_")
                             and not _finns_annan(n, ctx.nummer))}
    for n, r in ctx.revoke_api.items():
        if {"anon", "authenticated"} <= r:
            ctx.revoke_alla_api.add(n)
    for ctx.index, s in enumerate(alla):
        try:
            _sats(res, s, ctx)
        except (Oklar, IndexError, ValueError) as e:
            res.stopp("filen går inte att tolka säkert: %s" % (e or "oväntad sats"))
    _slutkontroll(res, ctx)
    return res


def klassa_fil(path):
    path = Path(path)
    res = klassa_text(path.read_text(encoding="utf-8"), str(path))
    if not FILNAMN.match(path.name):
        res.stopp("filnamnet följer inte NNN_namn.sql")
    return res


def main(argv):
    if argv[1:2] == ["--alla"]:
        filer = sorted(p for p in MIGRATIONER.glob("*.sql"))
        stopp = 0
        for p in filer:
            r = klassa_fil(p)
            stopp += r.klass == "BK-C"
            print("%s %s %s%s" % (r.klass, p.name, "; ".join(r.orsaker[:3]),
                                  (" [data: %s]" % "; ".join(r.dataandringar[:2])) if r.dataandringar else ""))
        print("%d av %d filer skulle stoppas" % (stopp, len(filer)))
        return 0
    ut = [klassa_fil(a).som_dict() for a in argv[1:]]
    print(json.dumps(ut, ensure_ascii=False, indent=2))
    return 0 if all(r["klass"] == "BK-A" for r in ut) else 3


if __name__ == "__main__":
    sys.exit(main(sys.argv))
