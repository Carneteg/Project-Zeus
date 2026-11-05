"""Statisk klassning av en migration före drift (fas 2, steg 6: zeus-drift.yml).

Driftflödet kör en mergad migration utan människa bara när den är BK-A enligt docs/zeus/AUTONOMI.md.
Det här skriptet läser filen och svarar BK-A eller BK-C. BK-C betyder att flödet stannar och lägger en
fråga i beslutskön i stället för att köra.

Princip (granskningen av #555, 2026-11-05): en migration är BK-A bara om varje sats har en form som klassaren
känner igen som säker. Allt okänt är BK-C. Tobias lättnad samma dag gäller ("nej jag vill inte behålla den
stränga spärren"): update, insert och delete i vanliga funktionskroppar, update av rader vid installationen
(redovisas som dataändring), orden budget och tak, nya objekt och drop av funktioner, triggers och index som inte
är skyddade.

BK-C (stopp):
1. Destruktiv SQL vid installationen (utanför den återrullade delen av ett självtest): drop av allt utom
   funktion, trigger och index; truncate; delete; merge; alter-åtgärder utanför den kända listan (bland annat
   drop column, type och rename).
2. Nycklar och konton: vault, secret, auth, zeus_tokens, nyckelformat och zeus_save_workspace_secret, var som
   helst i koden.
3. Nödstoppet, totaltaket och Zeus egna gränser (bygge.order_max_sek, bygge.zeus_samma_fel_max,
   zeus.takt_larm_sek_per_timme): skrivning av inställningen.
4. Skyddade objekt. Mängden räknas fram ur alla tidigare migrationsfiler. Ett objekt är skyddat om det är
   security definer, har fått grant till anon eller authenticated, nämns i en policy, eller om namnet eller
   kroppen rör auth., vault., secret, is_admin, zeus_request_role, _guard, _spärr, nodstopp, zeus_agarbeslut eller
   zeus_installningar. Därtill finns en uttrycklig lista (057, 059, 061, 217, F36, zeus_byggorder_guard och
   taket per körning). Att ersätta, ändra eller ta bort ett skyddat objekt är BK-C. En ny security
   definer-funktion är BK-A bara om samma fil stänger den för public, anon och authenticated, den inte får grant
   till någon annan än service_role, den har set search_path (aldrig med pg_temp först) och kroppen klarar hela
   klassningen; ett självtest räcker att stänga för anon och authenticated. Grant till anon, authenticated eller
   public, `alter function` och `revoke ... from service_role` på något som redan finns är BK-C.
5. Triggers på zeus_agarbeslut, zeus_installningar, board_projects, zeus_providers, zeus_workspaces eller i
   auth och vault.
6. Farligt var som helst: cron och pg_cron, dblink, lo_*, copy, pg_read*, net.*, http, pg_stat_activity,
   current_query, set role och set session authorization, och set_config. Undantag: en funktionskropp får sätta
   en egen inställning som ingen tidigare migration använder, och i ett självtests återrullade del tillåts
   set_config(..., true) för request.jwt.* och zeus.*, och att sänka rollen med set local role till anon,
   authenticated eller service_role. zeus.byggorder_fn, zeus.drift_ja och zeus.angra är alltid BK-C.
7. execute är tillåtet bara med en enda strängliteral, utan ||, concat, format, variabler eller using. Literalen
   klassas med samma regler. Allt annat är BK-C.
8. En sats i kod (do-block och funktionskroppar) måste börja med ett känt ord: raise, perform, select, insert,
   update, delete (bara i funktionskroppar), return, if, case, loop och liknande, eller en tilldelning. DDL i kod
   är BK-C.
9. Anrop vid installationen (toppnivån, do-block, defaults, index och självtester utanför den återrullade
   delen) får bara gå till kända läsfunktioner, självtester, befintliga funktioner som är stable eller
   immutable och inte skyddade, och filens egna funktioner, vars kroppar då prövas som installationskod.
10. Allt som inte går att tolka.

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
    # nödstoppet: läsningen och vakterna på inställningstabellen
    "zeus_installning", "zeus_installningar_validera", "zeus_styrning_guard", "zeus_installning_logga",
    "zeus_trappa_guard", "zeus_vaxel_reserve_guard",
    # ägar- och rollkontrollerna
    "is_admin", "zeus_require_owner", "zeus_request_role", "zeus_is_owner_or_sql", "zeus_owner_actor",
})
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
                    "definer": info["definer"], "text": info["kropp_text"],
                    "las": any(t.ar("stable", "immutable") for t in info["huvud"])}))
                continue
            if ord_[:1] == ["grant"] and "to" in ord_:
                till = ord_[ord_.index("to") + 1:]
                if any(r in till for r in ("anon", "authenticated", "public")):
                    for n in _namn_i(s[1:ord_.index("to")]):
                        _HISTORIK.append((nr, "grant", kort_namn(n), {}))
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
                _HISTORIK.append((nr, "trigger", namn, {"text": " ".join(t.val for t in s).lower()}))
    return _HISTORIK


_TEXTER = {}


def _ny_guc(nyckel, nummer):
    """Sant om nyckeln är en egen inställning som ingen tidigare migration använder (och inte förbjuden)."""
    if nyckel in FORBJUDNA_GUC or not EGEN_GUC.match(nyckel) or nyckel.startswith(
            ("request.", "pgrst.", "pg_", "role", "session", "search_path", "app.settings", "supabase")):
        return False
    if not _TEXTER:
        for f in sorted(MIGRATIONER.glob("[0-9][0-9][0-9]_*.sql")):
            _TEXTER[f.name[:3]] = f.read_text(encoding="utf-8").lower()
    return not any("'%s'" % nyckel in text for nr, text in _TEXTER.items() if nummer is None or nr < nummer)


def _fore(nummer):
    return [h for h in _historik() if nummer is None or h[0] < nummer]


def _skyddad(namn, nummer):
    """Sant om namn är skyddat enligt tidigare filer (eller listan SKYDDADE)."""
    k = kort_namn(namn)
    if k in SKYDDADE or k in SKYDDADE_TABELLER or any(m in k for m in MARKORER):
        return True
    for nr, typ, n, data in _fore(nummer):
        if n != k:
            continue
        if typ in ("grant", "policy"):
            return True
        if typ == "funktion" and (data["definer"] or any(m in data["text"] for m in MARKORER)):
            return True
        if typ in ("vy", "trigger") and any(m in data["text"] for m in MARKORER):
            return True
    return False


def _finns(namn, nummer, typ="funktion"):
    return any(t == typ and n == kort_namn(namn) for _, t, n, _ in _fore(nummer))


def _las_befintlig(namn, nummer):
    """Befintlig funktion vars senaste definition är stable eller immutable och som inte är skyddad."""
    defs = [(nr, d["las"]) for nr, t, n, d in _fore(nummer) if t == "funktion" and n == kort_namn(namn)]
    return bool(defs) and max(defs)[1] and not _skyddad(namn, nummer)


# ---------------------------------------------------------------- små delar

def _funktionsinfo(s):
    if _forsta_ord(s) != "create":
        return None
    i = 1
    if i < len(s) and s[i].ar("or"):
        i += 2
    if i >= len(s) or not s[i].ar("function", "procedure"):
        return None
    namn, _ = namn_efter(s, i + 1)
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
            "las": any(t.ar("stable", "immutable") for t in huvud)}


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
            if niva == Niva.REGION and nyckel and REGION_SET_CONFIG.match(nyckel) and lokal \
                    and nyckel not in FORBJUDNA_GUC:
                continue
            if niva == Niva.RUNTIME and nyckel and _ny_guc(nyckel, ctx.nummer):
                continue   # en funktionslokal inställning som filen själv inför
            res.stopp("farligt: %s använder set_config(%s)" % (var, nyckel or "okänd nyckel"))
        if t.val == "copy" and (i == 0 or _ar(toks[i - 1], "tecken", ";")):
            res.stopp("farligt: %s använder copy" % var)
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
            _skrivning(res, s, var, niva)
    # 9. anrop
    if niva in (Niva.INSTALL, Niva.UTE):
        _anropskontroll(res, toks, var, niva, ctx, djup)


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
    return kort_namn(namn_efter([t for t in s[i:] if not t.ar("only", "if", "exists")], 0)[0])


def _skrivning(res, s, var, niva):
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
            tabell = _mal_tabell(s, i + (2 if t.val in ("insert", "delete") else 1))
        except IndexError:
            tabell = "?"
        nycklar = {x.val for x in s if x.kind == "str"}
        if niva == Niva.REGION:
            continue
        if niva == Niva.UTE:
            res.stopp("%s: %s skriver utanför den återrullade delen" % (var, t.val))
            continue
        if nycklar & SKYDDADE_INSTALLNINGAR and (tabell == "zeus_installningar" or t.val == "update"):
            res.stopp("skyddad inställning: %s %s %s" % (var, t.val, ", ".join(sorted(nycklar & SKYDDADE_INSTALLNINGAR))))
        if tabell in ("zeus_agarbeslut", "zeus_sjalvandring", "zeus_ddl_logg", "zeus_merge_rapport") and t.val != "insert":
            res.stopp("skyddad tabell: %s %s %s" % (var, t.val, tabell))
        if tabell == "zeus_agarbeslut" and t.val == "insert" and niva == Niva.INSTALL:
            res.stopp("skyddad tabell: %s insert i zeus_agarbeslut vid installationen" % var)
        if tabell == "zeus_installningar" and t.val == "delete":
            res.stopp("skyddad tabell: %s tar bort inställningar" % var)
        if niva == Niva.INSTALL:
            if t.val == "delete":
                res.stopp("destruktiv SQL vid installationen: %s delete" % var)
            elif t.val == "update":
                res.data("%s: update av befintliga rader i %s" % (var, tabell))


def _anropskontroll(res, toks, var, niva, ctx, djup):
    for _, a in _anrop(toks):
        k = kort_namn(a)
        if a in LASFUNKTIONER or k.startswith("zeus_selftest_") or a == "set_config":
            continue
        egen = ctx.egna.get(k) if a.replace("public.", "") == k else None
        if egen is not None:
            if k in ctx.besokta:
                continue
            ctx.besokta.add(k)
            if egen["definer"] and not k.startswith("zeus_selftest_"):
                res.stopp("%s anropar security definer-funktionen %s" % (var, k))
            _kod(res, egen["kropp"], "funktionen %s (körs %s)" % (k, Niva.INSTALL), Niva.INSTALL, ctx, djup + 1)
            continue
        if a.replace("public.", "") == k and _las_befintlig(k, ctx.nummer):
            continue
        res.stopp("%s anropar %s, som inte är en känd läsfunktion" % (var, a))


# ---------------------------------------------------------------- självtest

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


def _funktion(res, s, ctx):
    info = _funktionsinfo(s)
    k, kropp = info["namn"], info["kropp"]
    var = "funktionen %s" % k
    if info["typ"] == "procedure":
        res.stopp("%s: procedurer körs inte automatiskt" % var)
    if info["fullt"] != k and not info["fullt"].startswith("public."):
        res.stopp("%s skapas i schemat %s" % (var, info["fullt"].split(".")[0]))
    finns = _finns(k, ctx.nummer)
    sjalvtest = k.startswith("zeus_selftest_")
    if finns and not sjalvtest and _skyddad(k, ctx.nummer):
        res.stopp("skyddat objekt: filen ersätter %s" % k)
    elif not finns and (k in SKYDDADE or any(m in k for m in ("auth.", "vault.", "secret"))):
        res.stopp("skyddat objekt: filen skapar %s med ett skyddat namn" % k)
    if info["definer"] and not sjalvtest:
        if finns:
            res.stopp("skyddat objekt: %s är security definer och finns redan" % var)
        else:
            # Prövas i slutkontrollen: stängd för public, anon och authenticated, ingen grant utom service_role,
            # fast search_path och en kropp som klarar hela klassningen.
            ctx.nya_definer.add(k)
            sp = _search_path(info["huvud"])
            if sp is None:
                res.stopp("security definer: %s saknar set search_path" % var)
            elif sp[:1] == ["pg_temp"] or any(v.startswith("$") for v in sp):
                res.stopp("security definer: %s har en search_path som börjar med pg_temp" % var)
    _kod(res, info["huvud"], var + " (huvudet)", Niva.RUNTIME, ctx, former=False)
    if not sjalvtest:
        _kod(res, kropp, var, Niva.RUNTIME, ctx)
        return
    if not _ar_tabellform(s):
        res.stopp("%s: självtestet returnerar inte en tabell med ok boolean" % var)
    elif k not in res.sjalvtester and not info["argument"]:
        res.sjalvtester.append(k)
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
        _kod(res, s, f, Niva.INSTALL, ctx)
        if f in ("insert", "update"):
            tabell = _mal_tabell(s, 2 if f == "insert" else 1)
            if f == "update" and tabell == "zeus_installningar" and not _har_ord(s, "where"):
                res.stopp("skyddad tabell: update av alla inställningar")
            if tabell in SKYDDADE_TABELLER - {"zeus_installningar", "zeus_workspaces", "zeus_providers",
                                              "board_projects"}:
                res.stopp("skyddad tabell: %s %s vid installationen" % (f, tabell))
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
        if _har_ord(s, "as") and _har_ord(s, "select", "with", "values", "execute"):
            res.stopp("create table ... as kör en fråga vid installationen")
        if any(t.ar("like", "inherits", "partition") for t in s):
            res.stopp("create table med like, inherits eller partition")
        _kod(res, s, "create table %s" % namn, Niva.INSTALL, ctx, former=False)
    elif objekt.ar("unique", "index"):
        if _har_ord(s, "concurrently"):
            res.stopp("create index concurrently kan inte köras i en transaktion")
        _kod(res, s, "create index", Niva.INSTALL, ctx, former=False)
    elif objekt.ar("view", "materialized", "recursive"):
        k = next(j for j in range(1, len(s)) if s[j].kind == "ord" and not s[j].ar(
            "or", "replace", "view", "materialized", "recursive", "temp", "temporary", "if", "not", "exists"))
        namn = kort_namn(namn_efter(s, k)[0])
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
        _kod(res, s, "triggern %s" % tnamn, Niva.RUNTIME, ctx, former=False)
    elif objekt.ar("policy"):
        _policy(res, s, ord_, ctx)
    elif objekt.ar("type", "sequence", "domain"):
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
    if tabell.startswith(("auth.", "vault.")) or kort_namn(tabell) in SKYDDADE_TABELLER - {"zeus_agarbeslut"}:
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
    if "using" in ord_:
        uttryck = s[ord_.index("using"):]
    elif "with" in ord_:
        uttryck = s[ord_.index("with"):]
    else:
        uttryck = []
    if not _agarkontroll(uttryck):
        res.stopp("försvagad säkerhet: policyn saknar ägarkontroll (is_admin eller motsvarande)")
    _kod(res, uttryck, "policyn", Niva.RUNTIME, ctx, former=False)


ALTER_TABLE_OK = re.compile(
    r"^(add (column )?(if not exists )?[a-z_0-9]+ .*"
    r"|add (constraint [a-z_0-9]+ )?(check|unique|primary key|foreign key) .*"
    r"|alter (column )?[a-z_0-9]+ (set default .*|drop default|set not null|drop not null)"
    r"|drop constraint (if exists )?[a-z_0-9]+"
    r"|validate constraint [a-z_0-9]+"
    r"|(enable|force) row level security"
    r"|enable trigger [a-z_0-9]+)$")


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
        if kort in SKYDDADE_TABELLER and not (a and a[0].ar("add") and not _har_ord(a, "constraint", "check")) \
                and not (a and a[0].ar("enable", "force") and _har_ord(a, "security")):
            res.stopp("skyddad tabell: alter table %s %s" % (kort, text_ord[:40]))
        if _har_ord(a, "cascade"):
            res.stopp("alter table %s: cascade" % kort)
        _kod(res, a, "alter table %s" % kort, Niva.INSTALL, ctx, former=False)


def _drop(res, s, ord_, ctx):
    typ = ord_[1] if len(ord_) > 1 else ""
    if typ not in ("function", "trigger", "index"):
        res.stopp("destruktiv SQL vid installationen: drop %s" % typ)
        return
    if _har_ord(s, "cascade"):
        res.stopp("drop ... cascade kan ta bort mer än objektet")
    k = 2
    while k < len(s) and s[k].ar("if", "exists"):
        k += 1
    namn = kort_namn(namn_efter(s, k)[0])
    if typ == "function" and _skyddad(namn, ctx.nummer):
        res.stopp("skyddat objekt: drop function %s" % namn)
    if typ == "trigger":
        on = ord_.index("on") if "on" in ord_ else None
        tabell = namn_efter(s, on + 1)[0] if on is not None else ""
        if kort_namn(tabell) in TRIGGER_TABELLER or tabell.startswith(("auth.", "vault.")):
            res.stopp("drop trigger på en skyddad tabell: %s" % tabell)
        if _skyddad(namn, ctx.nummer) or namn.endswith("_vakt"):
            res.stopp("skyddat objekt: drop trigger %s" % namn)
    if typ == "index" and any(o in namn for o in ("_pkey", "_guard")):
        res.stopp("drop index %s" % namn)


def _grant(res, s, ord_, ctx):
    if "to" not in ord_ or "on" not in ord_:
        res.stopp("grant av en roll")
        return
    till = [o for o in ord_[ord_.index("to") + 1:] if o not in (",", "with", "grant", "option")]
    if any(r != "service_role" for r in till):
        res.stopp("försvagad säkerhet: grant till %s" % ", ".join(r for r in till if r != "service_role"))
    _kod(res, s, "grant", Niva.RUNTIME, ctx, former=False)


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
    if "service_role" in fran and (not namn or any(n not in ctx.egna or _finns(n, ctx.nummer) for n in namn)):
        # Undantag: en funktion som filen skapar för första gången har inga rättigheter att ta bort.
        res.stopp("försvagad säkerhet: revoke från service_role på något som redan finns")
    for n in namn:
        if n in ctx.egna:
            ctx.revoke_api.setdefault(n, set()).update(fran)
    _kod(res, s, "revoke", Niva.RUNTIME, ctx, former=False)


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
    """En ny security definer-funktion ska stängas för public, anon och authenticated i samma fil, och ett
    självtest som är security definer för anon och authenticated."""
    for n in ctx.nya_definer:
        stangd = ctx.revoke_api.get(n, set())
        if not ({"public", "anon", "authenticated"} <= stangd):
            res.stopp("security definer: %s stängs inte för public, anon och authenticated i samma fil" % n)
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
        for s in alla:
            fi = _funktionsinfo(s)
            if fi:
                ctx.egna[fi["namn"]] = fi
    except Oklar as e:
        res.stopp("filen går inte att tolka säkert: %s" % e)
        return res
    res.funktioner = set(ctx.egna)
    for s in alla:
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
