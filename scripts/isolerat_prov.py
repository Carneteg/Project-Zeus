"""Isolerat prov och rollbackbevis för en migration (etapp E1, docs: designen för bevisproducenten, #681).

Ägarbeslut Tobias 2026-11-15:
  1. Ett betrott PG16-prov med Supabase-stubbar får sätta isolerad_provning, men bara för SQL som inte rör
     Supabase-specifika ytor (RLS och policy, auth, storage, cron, extensions, default privileges, grants till anon
     eller authenticated, vault). Rör SQL:en sådana ytor, eller är klassningen osäker, säger kvittot att en
     Supabase-gren krävs och isolerad_provning är false.
  2. rollback sätts av provet när rollbacken är verifierad med schemajämförelse.

Kedjan, i ett eget kastbart kluster (initdb i en tmp-katalog, bara unix-socket, inget TCP):
  bas (alla tidigare migrationer i samma ordning och med samma stubbar som tests/db/selftest.sh) -> självtester i
  basen -> schemadump F0 -> migrationen -> dump F1 -> självtester -> rollbacken -> dump F2 (jämförs med F0) ->
  migrationen igen -> dump F3 (jämförs med F1) -> självtester.

PR:ens SQL läses som data. Den skickas till servern med protokollets enkla fråga (simple query) över en egen
klient i standardbiblioteket, aldrig genom psql, så ett psql-metakommando kan aldrig köras på löparen. En rad som
börjar med '\\' eller ett '\\' utanför strängar, kommentarer och dollar-kroppar nekas ändå före allt (som psql
skulle läsa filen). Hela filen körs som en implicit transaktion, som drifttorrkörningen (zeus_drift_godkand.py).
Processer får en rensad miljö (inga tokens eller nycklar) och stoppas med pg_ctl eller med PID ur postmaster.pid.

Repot ska vara en git-arbetskopia med HEAD = head_sha, och varje provad fil (migrationen, rollbacken, stubbarna,
basen och skriptet självt) ska vara byte-lik med blobben i head_sha; annars är kvittot failed.

Dynamisk SQL nekas före klustret (farlig_sql:dynamisk_sql): varje EXECUTE vars argument inte är en enda vanlig
strängliteral eller dollar-kropp (||, format(), quote_*, variabler, string_agg ...), i migrationen, i DO-block och i
funktionskroppar (också kroppar i vanliga strängar), samt frågor ur text (query_to_xml, ts_stat ...). Sådana
migrationer kräver en Supabase-gren för beviset.

Strängliteraler slås ihop enligt PostgreSQL:s fortsättningsregel (radbrytning mellan två literaler) innan de klassas;
två literaler i rad som inte följer regeln nekas (farlig_sql:fortsattning).

Försvar på djupet: som i Supabase är postgres inte superuser. Klustret har en egen bootstrap-superuser; basen byggs av
postgres medan den tillfälligt är superuser, sedan sänks postgres (PR_ROLL_SQL) och PR:ens SQL, omkörningen,
självtesterna och pg_dump körs som postgres utan superuser. Kräver SQL:en superuser faller den (kraver_superuser),
även om klassningen skulle missa något.

Kvittot (iso-681-v1) är JSON, högst 8000 byte, utan hemligheter och utan feltext: fel anges bara som fasta koder
(felkoder, FELKODER), aldrig med text från PG eller ur SQL:en. Schemadiffens nycklar (som kommer ur pg_dump av PR:ens
objekt) skrivs som 'TYP:sha256[:16]' (nyckel_hash) och antal, så de går att jämföra men inte bära innehåll;
självtestnamn skrivs bara om de finns i basen eller i källtexten, annars som hash.
Allt som inte är bevisat ger false (fail-closed).
Skriptet skriver inget utanför sin tmp-katalog och utdatafilen, och rör inga nätverkstjänster.

Användning:
  python3 scripts/isolerat_prov.py --repo . --head-sha <40 hex> --migration 318 [--ut kvitto.json]
  python3 scripts/isolerat_prov.py --repo . --head-sha <40 hex> --fil supabase/migrations/314_x.sql
"""
from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import pwd
import re
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time

VERSION = 1
POLICY = "iso-681-v1"
KALLA = "pg16-stubbar"
MAX_KVITTO = 8000
SHA = re.compile(r"^[0-9a-f]{40}$")
PG_BIN = "/usr/lib/postgresql/16/bin"
DB = "zeus_selftest_iso"
MIGRATIONER = "supabase/migrations"
ROLLBACK = "supabase/rollback"
STUBBAR = "tests/db/supabase_stubs.sql"

# Samma som tests/db/selftest.sh: de här skjuts upp ur nummerloopen och körs efter den, i den här ordningen
# (selftest.sh kör 299 och 303 bara i kastbara kopior; i drift är de installerade, så basen har dem).
# tests/test_isolerat_prov.py prövar att listan stämmer med selftest.sh.
SELFTEST_UPPSKJUTNA = (
    "276_granskare_valfri_fore_bygge.sql", "279_objektivt_modellval.sql", "280_providerparallelitet.sql",
    "281_scheduler_fallthrough.sql", "285_sjalvtest_budgetgrans.sql", "287_startvag_for_kvitton.sql",
    "294_startvag_287_pausad.sql", "295_startvag_las.sql", "297_sjalvtest_294_efter_295.sql",
    "299_molnet_pa.sql", "302_las_vantar_kort.sql", "303_leverantorsborttag_516.sql",
    "319_rapport_uppfoljning.sql", "320_cockpit_fraga_uppfoljning.sql", "322_natt_isolering.sql",
    "328_fortsattning_nekad.sql", "325_robusta_sjalvtester.sql", "326_fable_bort_koda_stor.sql",
    "332_kort_startunderlag.sql",
    "333_l_stadning.sql",
    "335_kontrollprov_skriva.sql",
    "336_routning_skriva_luna.sql",
    "338_nattprov_fixturer.sql",
    "339_stopp_aldrig_tyst.sql",
    "337_baslinjehinder_arende.sql",
    "340_utredning_markering.sql",
    "341_halsa_utan_modell.sql",
    "342_moln_lasordning.sql",
    "343_rokprov_natt.sql",
    "344_giltighet_text.sql",
    "345_startunderlag_gapkrav.sql",
    "346_validerade_startsteg.sql",
    "347_vaktarenden_belagg.sql",
    "348_nattprov_fixturer_335_261.sql",
    "349_moln_dispatch_timeout.sql",
    "350_rokprov_baslinje.sql",
    "352_underlag_godkand_ide.sql",
    "353_routning_skriva_fordelning.sql",
    "354_baslinje_tidigare_ja.sql",
    "355_sjalvtest_platstak.sql",
    "356_plan_omforsok.sql",
    "357_fasgrind_agaren_avgor.sql",
    "358_drift_dygn_billig.sql",
    "363_kritisk_planering.sql",
    "364_arbetsfordelare.sql",
    "365_rokprov_inlamning_sha.sql",
    "366_avsikt_tolka_punkt.sql",
    "367_stoppad_omplanering.sql",
    "373_granskarprov.sql",
    "375_rollhandelse.sql",
)
# Den driftlika basen har 364 installerad. Lägg 374 sist så att även
# 364:s självtest får rätt fixtur; den enklare CI-basen saknar 364.
# 370–372 bygger på 367 och rullas ut efter granskarprovet 373 och 374 (i drift),
# så de står efter 374 i driftens ordning.
DRIFTLIKA_SIST = (
    "374_mandat_utan_delat_repo.sql",
    "370_omplanering_utan_syskonlas.sql",
    "371_granskas_aterhamtning.sql",
    "372_tva_statusar_per_steg.sql",
)
# 370–372 bygger på 367 och rullas ut efter granskarprovet 373.
DRIFTLIKA_SIST = (
    "370_omplanering_utan_syskonlas.sql",
    "371_granskas_aterhamtning.sql",
    "372_tva_statusar_per_steg.sql",
)
KORS_EFTER = re.compile(r"^-- körs efter: ([0-9]{3})$")
# selftest.sh: pg_cron finns inte i en vanlig Postgres; stubben i supabase_stubs.sql räcker.
PG_CRON = re.compile(r"^create extension if not exists pg_cron;", re.M | re.I)
# selftest.sh efter loopen: driftens tak är 5000 (268).
FIXTUR_268 = ("do $f$ begin if to_regclass('public.zeus_installningar') is not null then "
              "update public.zeus_installningar set varde = '5000'::jsonb where nyckel = 'budget.manadstak_totalt_sek'; "
              "end if; end $f$")
# Roller i provklustret, som i Supabase: där är postgres INTE superuser. Klustret initieras med en egen
# bootstrap-superuser (SUPERUSER_ROLL), som bara skapar roller och databasen och sänker postgres. Basen byggs av
# postgres medan den tillfälligt är superuser (så att basens objekt, standardrättigheter och session_user = 'postgres'
# blir som i drift); sedan sänks postgres till NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS, och
# PR:ens SQL (migration, rollback, omkörning), alla självtester och pg_dump körs över en ny anslutning som postgres.
# session_user är då en roll utan superuser, så RESET ROLE eller SET ROLE når aldrig superuser. postgres får aldrig
# pg_execute_server_program, pg_read_server_files, pg_write_server_files eller pg_signal_backend, och inget
# medlemskap i en superuser-roll; till anon, authenticated och service_role får den bara växla (SET ROLE, utan
# INHERIT), som självtesterna gör. Allt i appens scheman som inte redan ägs av postgres (inte extensionernas objekt)
# tas över av postgres, så inga superuser-ägda objekt finns kvar där.
SUPERUSER_ROLL = "zeus_prov_superuser"
PR_ROLL = "postgres"
PR_ROLL_SKAPA = "create role postgres login superuser"
PR_ROLL_SQL = """
alter role postgres nosuperuser nocreaterole nocreatedb noreplication nobypassrls;
grant anon, authenticated, service_role to postgres with inherit false, set true;
grant connect, create, temporary on database %(db)s to postgres;
alter schema public owner to postgres;
do $o$
declare
  r record;
begin
  for r in select n.nspname from pg_catalog.pg_namespace n
           where n.nspname <> 'information_schema' and n.nspname !~ '^pg_' and n.nspowner <> 'postgres'::regrole
             and not exists (select 1 from pg_catalog.pg_depend d where d.classid = 'pg_catalog.pg_namespace'::regclass
                             and d.objid = n.oid and d.deptype = 'e') loop
    execute format('alter schema %%I owner to postgres', r.nspname);
  end loop;
  for r in select c.oid::regclass::text as obj, c.relkind from pg_catalog.pg_class c
           join pg_catalog.pg_namespace n on n.oid = c.relnamespace
           where n.nspname <> 'information_schema' and n.nspname !~ '^pg_' and c.relkind in ('r', 'p', 'v', 'm', 'f', 'S')
             and c.relowner <> 'postgres'::regrole
             and not exists (select 1 from pg_catalog.pg_depend d where d.classid = 'pg_catalog.pg_class'::regclass
                             and d.objid = c.oid and (d.deptype = 'e' or (c.relkind = 'S' and d.deptype in ('a', 'i'))))
           order by c.relkind = 'S' loop
    execute format('alter %%s %%s owner to postgres',
                   case r.relkind when 'v' then 'view' when 'm' then 'materialized view' when 'f' then 'foreign table'
                                  when 'S' then 'sequence' else 'table' end, r.obj);
  end loop;
  for r in select p.oid::regprocedure::text as obj, p.prokind from pg_catalog.pg_proc p
           join pg_catalog.pg_namespace n on n.oid = p.pronamespace
           where n.nspname <> 'information_schema' and n.nspname !~ '^pg_' and p.proowner <> 'postgres'::regrole
             and not exists (select 1 from pg_catalog.pg_depend d where d.classid = 'pg_catalog.pg_proc'::regclass
                             and d.objid = p.oid and d.deptype = 'e') loop
    execute format('alter %%s %%s owner to postgres',
                   case r.prokind when 'a' then 'aggregate' when 'p' then 'procedure' else 'function' end, r.obj);
  end loop;
  for r in select t.oid::regtype::text as obj, t.typtype from pg_catalog.pg_type t
           join pg_catalog.pg_namespace n on n.oid = t.typnamespace
           where n.nspname <> 'information_schema' and n.nspname !~ '^pg_' and t.typtype in ('c', 'd', 'e', 'r')
             and t.typowner <> 'postgres'::regrole
             and (t.typtype <> 'c' or (select c.relkind from pg_catalog.pg_class c where c.oid = t.typrelid) = 'c')
             and not exists (select 1 from pg_catalog.pg_depend d where d.classid = 'pg_catalog.pg_type'::regclass
                             and d.objid = t.oid and d.deptype = 'e') loop
    execute format('alter %%s %%s owner to postgres', case r.typtype when 'd' then 'domain' else 'type' end, r.obj);
  end loop;
end $o$;
"""
# Kontrollen på PR-anslutningen: inget av detta får vara sant.
PR_ROLL_KONTROLL = (
    "select current_setting('is_superuser') = 'on', r.rolsuper or r.rolcreaterole or r.rolcreatedb or r.rolreplication"
    " or r.rolbypassrls, exists (select 1 from pg_catalog.pg_roles s where (s.rolsuper or s.rolname in"
    " ('pg_execute_server_program', 'pg_read_server_files', 'pg_write_server_files', 'pg_signal_backend',"
    " 'pg_read_all_settings', 'pg_monitor')) and pg_catalog.pg_has_role(session_user, s.oid, 'MEMBER')),"
    " current_user <> session_user from pg_catalog.pg_roles r where r.rolname = session_user and session_user = 'postgres'")
ROLLER = ("do $r$ begin create role anon nologin; create role authenticated nologin; "
          "create role service_role nologin bypassrls; create role authenticator noinherit nologin; "
          "exception when duplicate_object then null; end $r$; grant anon, authenticated, service_role to authenticator")

# Markör i rollbackfilen för ett objekt som medvetet står kvar efter återställningen (binds av rollbackens sha256):
#   -- isolerat-prov: kvar tabell public.zeus_projektanalys_avsnitt
#   -- isolerat-prov: kvar funktion public.zeus_projektanalys_avsnitt_guard_318
# Den förklarar bara objekt som har tillkommit (finns efter rollbacken men inte före migrationen), aldrig ett ändrat
# eller borttaget objekt.
MARKOR = re.compile(r"^--[ \t]*isolerat-prov:[ \t]*kvar[ \t]+(tabell|funktion|vy|typ|sekvens)[ \t]+"
                    r"([a-z_][a-z0-9_]*)\.([a-z_][a-z0-9_]*)[ \t]*$", re.M)

_ICKE_ASCII = "\u0080-￿"
_ORD = re.compile(r"[A-Za-z_%s][A-Za-z0-9_$%s]*" % (_ICKE_ASCII, _ICKE_ASCII))
_TAL = re.compile(r"[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?")
_DOLLAR = re.compile(r"\$([A-Za-z_%s][A-Za-z0-9_%s]*)?\$" % (_ICKE_ASCII, _ICKE_ASCII))
_STRPREFIX = re.compile(r"(?:[eEbBxXnN]|[uU]&)'")
# PostgreSQL:s scan.l (quotecontinue): två strängliteraler är EN literal om bara blanktecken med minst en radbrytning
# står mellan dem: {horiz_space}*{newline}({space}+|--{non_newline}*{newline})* följt av '. Värdet slås ihop och
# behåller den första literalens slag (en E-sträng fortsätter som E-sträng). psql lexar likadant.
_FORTSATTNING = re.compile(r"[ \t\f]*[\n\r](?:[ \t\n\r\f\v]|--[^\n\r]*[\n\r])*'")  # ett tecken i taget: linjär
# Funktioner som kör en fråga ur en textparameter: lika med dynamisk SQL.
DYNAMISKA_FUNKTIONER = {"query_to_xml", "query_to_xmlschema", "query_to_xml_and_xmlschema", "ts_stat", "ts_rewrite"}
# PostgreSQL:s Unicode-escape (U&'...', U&"..." med valfri UESCAPE) ger ett annat värde än texten som klassas, så
# varje sådan token nekas före körning (lexa ger ('uescape', ...), klassa gör den farlig).
_UESCAPE_RA = re.compile(r"(?<![A-Za-z0-9_$%s])[uU]&['\"]|\buescape\b" % _ICKE_ASCII, re.I)


class Osaker(Exception):
    """SQL:en kan inte lexas säkert."""


class ProvFel(Exception):
    """Provet kan inte genomföras (indata, kluster eller databas). kod är en fast felkod (FELKODER); detaljen
    skrivs aldrig till kvittot (den kan bära text från PG eller från PR:ens SQL)."""

    def __init__(self, kod, detalj=""):
        assert kod in FELKODER, kod
        super().__init__(kod, detalj)
        self.kod = kod
        self.detalj = detalj


# Kvittot bär bara fasta felkoder, aldrig feltext från PG eller ur SQL:en. Koder med ':' har ett suffix ur en fast
# mängd (FARLIG_KATEGORI) eller ett självtestnamn ur källtexten/basen (annars en hash), se _sjalvtestnamn.
FELKODER = {"indata_fel", "git_fel", "kluster_fel", "selftest_fel", "metakommando", "andra_migrationer",
            "rollback_saknas", "sql_fel_bas", "sql_fel_migration", "sql_fel_rollback", "sql_fel_omkorning",
            "inget_eget_selftest", "schema_diff:rollback", "schema_diff:omkorning", "supabase_yta",
            "kraver_superuser"}
FARLIG_KATEGORI = {"copy_program", "copy_fil", "alter_system", "load", "create_language", "sprak", "foreign_data",
                   "extension", "unicode_escape", "dynamisk_sql", "lexning", "escape_strang", "ord", "nastling",
                   "fortsattning"}


# ---------------------------------------------------------------------------------------------------------------
# Lexning: skelett utan kommentarer och strängar
# ---------------------------------------------------------------------------------------------------------------

def lexa(text, rekursiv=True, djup=0):
    """Tokens (slag, värde): ord (gemener), namn (citerat), str (innehållet), tal, tecken, oklar.

    rekursiv=True: dollar-kroppar lexas som SQL (funktionskroppar är kod) och följs av ett ';'. Går en kropp inte att
    lexa blir den ('oklar', skäl), vilket klassas som osäker yta. rekursiv=False: dollar-kroppar är ogenomskinliga,
    som för psql (används för metakommandokontrollen)."""
    if djup > 8:
        raise Osaker("för djupt nästlade dollar-kroppar")
    ut, i, n = [], 0, len(text)
    while i < n:
        c = text[i]
        if c.isspace():
            i += 1
        elif text.startswith("--", i):
            j = text.find("\n", i)
            i = n if j < 0 else j + 1
        elif text.startswith("/*", i):
            niva, i = 1, i + 2
            while niva:
                if i >= n:
                    raise Osaker("oavslutad kommentar")
                if text.startswith("/*", i):
                    niva, i = niva + 1, i + 2
                elif text.startswith("*/", i):
                    niva, i = niva - 1, i + 2
                else:
                    i += 1
        elif c == "'" or _STRPREFIX.match(text, i):
            if c in "uU":
                ut.append(("uescape", "U&'"))
            e = c in "eE" and c != "'"
            i = text.index("'", i) + 1
            delar = []
            while True:
                if i >= n:
                    raise Osaker("oavslutad sträng")
                if e and text[i] == "\\":
                    delar.append(text[i:i + 2])
                    i += 2
                elif text[i] == "'":
                    if text.startswith("''", i):
                        delar.append("'")
                        i += 2
                    else:
                        i += 1
                        m = _FORTSATTNING.match(text, i)
                        if m:  # fortsättningsliteral: samma token, samma slag
                            i = m.end()
                            continue
                        break
                else:
                    delar.append(text[i])
                    i += 1
            # E-strängar: innehållet är oavkodat (backslash-escape står kvar); markeras med ett tredje fält.
            ut.append(("str", "".join(delar), "e") if e else ("str", "".join(delar)))
        elif c == '"' or text.startswith(('U&"', 'u&"'), i):
            if c != '"':
                ut.append(("uescape", 'U&"'))
            i = text.index('"', i) + 1
            delar = []
            while True:
                if i >= n:
                    raise Osaker("oavslutat citerat namn")
                if text.startswith('""', i):
                    delar.append('"')
                    i += 2
                elif text[i] == '"':
                    i += 1
                    break
                else:
                    delar.append(text[i])
                    i += 1
            ut.append(("namn", "".join(delar)))
        elif c == "$" and _DOLLAR.match(text, i):
            tagg = _DOLLAR.match(text, i).group(0)
            j = text.find(tagg, i + len(tagg))
            if j < 0:
                raise Osaker("oavslutad dollar-kropp")
            kropp = text[i + len(tagg):j]
            if rekursiv:
                try:
                    ut.append(("dollar_start", ""))
                    ut.extend(lexa(kropp, True, djup + 1))
                    ut.append(("dollar_slut", ""))
                except Osaker as fel:
                    ut.append(("oklar", str(fel), kropp))
                ut.append(("tecken", ";"))
            else:
                ut.append(("dollar", kropp))
            i = j + len(tagg)
        elif _ORD.match(text, i):
            m = _ORD.match(text, i)
            ut.append(("ord", m.group(0).lower()))
            i = m.end()
        elif _TAL.match(text, i):
            m = _TAL.match(text, i)
            ut.append(("tal", m.group(0)))
            i = m.end()
        else:
            ut.append(("tecken", c))
            i += 1
    return ut


def metakommandon(text):
    """Rader (1-baserade) där psql skulle läsa ett metakommando, eller ett skäl om filen inte går att lexa som psql.

    Nekas: varje rad som börjar med '\\' (efter blanktecken), och varje '\\' utanför strängar, citerade namn,
    kommentarer och dollar-kroppar (psql läser ett metakommando var som helst på raden)."""
    fynd = []
    for nr, rad in enumerate(text.split("\n"), 1):
        if rad.lstrip().startswith("\\"):
            fynd.append("rad %d" % nr)
    try:
        if any(t == ("tecken", "\\") for t in lexa(text, rekursiv=False)):
            fynd.append("'\\' utanför strängar")
    except Osaker as fel:
        fynd.append("går inte att lexa: %s" % fel)
    return fynd


def _ord(t):
    return t[1] if t[0] in ("ord", "namn") else None


# PL/pgSQL-ord som inleder en ny sats utan ';' före (DECLARE-sektion, BEGIN, IF/CASE ... THEN/ELSE, LOOP,
# EXCEPTION ... THEN). Satsdelningen bryter vid dem så att första kommandot i en kropp eller ett styrblock står först.
_BLOCKORD = {"begin", "declare", "then", "else", "loop", "exception"}


def _satser(tokens):
    """Dela på ';', på dollar-gränser och på PL/pgSQL:s blockord (_BLOCKORD)."""
    sats, ut = [], []
    for t in tokens:
        if t == ("tecken", ";") or t[0] in ("dollar_start", "dollar_slut") or (t[0] == "ord" and t[1] in _BLOCKORD):
            if sats:
                ut.append(sats)
            sats = []
        else:
            sats.append(t)
    if sats:
        ut.append(sats)
    return ut


# Schemanamn som bara finns i Supabase (eller bara som stubbe här), när de följs av '.'.
SUPABASE_SCHEMAN = {
    "auth": "auth", "storage": "storage", "cron": "cron", "vault": "vault", "extensions": "extensions",
    "net": "pg_net", "realtime": "realtime", "_realtime": "realtime", "graphql": "graphql",
    "graphql_public": "graphql", "pgsodium": "pgsodium", "supabase_functions": "supabase_intern",
    "supabase_migrations": "supabase_intern", "pgbouncer": "supabase_intern", "pgmq": "supabase_intern",
}
API_ROLLER = {"anon", "authenticated", "authenticator"}
TILLATNA_EXTENSIONS = {"pg_cron", "pgcrypto", "uuid-ossp", "pg_trgm", "citext", "btree_gist", "unaccent", "hstore"}
FARLIGA_ORD = {"lo_import", "lo_export", "pg_read_file", "pg_read_binary_file", "pg_ls_dir", "pg_stat_file",
               "pg_file_write", "pg_execute_server_program", "pg_read_server_files", "pg_write_server_files",
               "dblink", "dblink_connect", "dblink_exec", "file_fdw", "postgres_fdw", "adminpack",
               "session_preload_libraries", "local_preload_libraries", "shared_preload_libraries",
               "dynamic_library_path",
               # Ändrar hur strängar avkodas (backslash-escape i vanliga strängar), så klassningen inte längre gäller.
               "standard_conforming_strings", "backslash_quote"}


def _dynamisk(tokens):
    """Index för EXECUTE som kör dynamisk SQL (inte grant/revoke execute eller execute function i en trigger)."""
    ut = []
    for k, t in enumerate(tokens):
        if t != ("ord", "execute"):
            continue
        fore = tokens[k - 1] if k else ("tecken", ";")
        efter = tokens[k + 1] if k + 1 < len(tokens) else ("tecken", ";")
        if _ord(fore) in ("grant", "revoke") or fore == ("tecken", ","):
            continue
        if _ord(efter) in ("on", "function", "procedure"):
            continue
        ut.append(k)
    return ut


# Kodsträngar (EXECUTE-literaler och kroppar i vanliga strängar) klassas rekursivt; når en kodsträng detta djup
# nekas den (farlig_sql:nastling).
MAX_KODDJUP = 3


def _strang_som_kod(tok, farligt):
    """Innehållet i en strängliteral som är kod (dynamisk SQL eller en funktionskropp i en vanlig sträng), eller None."""
    if len(tok) > 2 and "\\" in tok[1]:
        # E'...'-escape avkodas inte här; texten som körs kan skilja sig från den som klassas.
        farligt.add("escape_strang")
        return None
    return tok[1]


def _kodstrangar(tokens, farligt):
    """Kod i vanliga strängar: do 'kropp' [language x] och create function ... as 'kropp' [, 'symbol']. Ett 'as'
    följt av en strängliteral är bara giltigt för funktionskroppar, så varje sådan räknas som kod."""
    ut = []
    for k, t in enumerate(tokens):
        if t[0] != "str" or not k:
            continue
        fore = [_ord(x) for x in tokens[max(0, k - 3):k]]
        if fore[-1:] in (["as"], ["do"]) or (len(fore) >= 3 and fore[-3] == "do" and fore[-2] == "language"):
            kod = _strang_som_kod(t, farligt)
            if kod is not None:
                ut.append(kod)
    return ut


def _execute_argument(tokens, k):
    """Argumentet till EXECUTE på index k: tokens fram till ';', USING, INTO eller LOOP; en dollar-kropp blir
    ett enda ('dollar', '') (';' som lexa sätter efter kroppen avslutar inte argumentet)."""
    arg = []
    j = k + 1
    while j < len(tokens) and tokens[j] != ("tecken", ";") and _ord(tokens[j]) not in ("using", "into", "loop"):
        if tokens[j][0] == "dollar_start":
            niva, j0 = 0, j
            while j < len(tokens):
                niva += {"dollar_start": 1, "dollar_slut": -1}.get(tokens[j][0], 0)
                j += 1
                if niva == 0:
                    break
            arg.append(("dollar", ""))
            if j < len(tokens) and tokens[j] == ("tecken", ";") and j > j0:
                j += 1
            continue
        arg.append(tokens[j])
        j += 1
    return arg


def _farliga_monster(tokens, farligt):
    """Farliga konstruktioner var de än står (första satsen i en kropp, i IF/LOOP/EXCEPTION, i en nästlad kropp):
    ett tokenflöde, inte satspositioner. Superuser i provklustret kan annars läsa filer eller starta program."""
    ord_ = [_ord(t) for t in tokens]
    n = len(tokens)
    for k, w in enumerate(ord_):
        if w is None:
            continue
        nasta = ord_[k + 1] if k + 1 < n else None
        nasta_t = tokens[k + 1] if k + 1 < n else None
        if w == "copy":
            niva = 0
            for j in range(k + 1, n):
                t = tokens[j]
                if t == ("tecken", ";") or t[0] in ("dollar_start", "dollar_slut"):
                    break
                if t == ("tecken", "("):
                    niva += 1
                elif t == ("tecken", ")"):
                    niva -= 1
                if ord_[j] == "program":
                    farligt.add("copy_program")
                if niva == 0 and ord_[j] in ("from", "to") and j + 1 < n and tokens[j + 1][0] == "str":
                    farligt.add("copy_fil")
        if w == "load" and nasta_t is not None and nasta_t[0] in ("str", "namn"):
            farligt.add("load")
        if w == "alter" and nasta == "system":
            farligt.add("alter_system")
        if w == "language" and nasta_t is not None:
            spr = nasta_t[1].lower() if nasta_t[0] in ("ord", "namn", "str") else None
            if k and ord_[k - 1] in ("create", "procedural", "trusted", "replace"):
                farligt.add("create_language")
            elif spr not in ("sql", "plpgsql"):
                farligt.add("sprak")
        if (w == "foreign" and nasta == "data") or (w == "create" and nasta == "server"):
            farligt.add("foreign_data")
        if w == "create" and nasta == "extension":
            rest = ord_[k + 2:k + 6]
            j = k + 5 if rest[:3] == ["if", "not", "exists"] else k + 2
            namn = None
            if j < n:
                namn = tokens[j][1] if tokens[j][0] in ("ord", "namn", "str") else None
            if namn not in TILLATNA_EXTENSIONS:
                farligt.add("extension")


def _klassa(text, djup, ytor, farligt):
    try:
        tokens = lexa(text, rekursiv=True)
    except Osaker:
        ytor.add("osaker:lexning")
        farligt.add("lexning")
        return
    koder = _kodstrangar(tokens, farligt)
    # Dynamisk SQL: bara en EXECUTE med en enda vanlig strängliteral (eller dollar-kropp) godtas; literalen klassas
    # rekursivt. Allt annat (||, format(), quote_*, variabler, string_agg ...) nekas: texten som körs syns inte här.
    for k in _dynamisk(tokens):
        arg = _execute_argument(tokens, k)
        if len(arg) == 1 and arg[0][0] == "str":
            kod = _strang_som_kod(arg[0], farligt)
            if kod is not None:
                koder.append(kod)
        elif arg != [("dollar", "")]:  # en enda dollar-kropp är redan lexad som en del av tokens
            farligt.add("dynamisk_sql")
    for k, t in enumerate(tokens):
        # Två strängliteraler direkt efter varandra (utan PG:s fortsättningsregel, t.ex. med /* */ eller utan
        # radbrytning emellan) går inte att modellera säkert: neka.
        if t[0] == "str" and k + 1 < len(tokens) and tokens[k + 1][0] == "str":
            farligt.add("fortsattning")
        if t[0] == "uescape":
            farligt.add("unicode_escape")
        if t[0] == "oklar":
            ytor.add("osaker:lexning")
            # Kroppen gick inte att lexa: sök i råtexten (strängar och kommentarer räknas här, fail-closed).
            if _UESCAPE_RA.search(t[2]):
                farligt.add("unicode_escape")
            for w in re.findall(r"[a-z_][a-z0-9_]*", t[2].lower()):
                if w in FARLIGA_ORD:
                    farligt.add("ord:" + w)
                if w in ("execute", "copy", "load") or w in DYNAMISKA_FUNKTIONER:
                    farligt.add("dynamisk_sql" if w not in ("copy", "load") else "lexning")
        if t[0] == "str" and "request.jwt" in t[1].lower():
            ytor.add("auth")
    for k, t in enumerate(tokens):
        w = _ord(t)
        if w is None:
            continue
        nasta = tokens[k + 1] if k + 1 < len(tokens) else None
        if w in SUPABASE_SCHEMAN and nasta == ("tecken", "."):
            ytor.add(SUPABASE_SCHEMAN[w])
        if "polic" in w or "rowsecurity" in w or w == "security_invoker":
            ytor.add("rls_policy")
        if w == "pg_cron":
            ytor.add("cron")
        if "vault" in w:
            ytor.add("vault")
        if w in ("extension", "pg_extension"):
            ytor.add("extensions")
        if w == "pg_default_acl":
            ytor.add("default_privileges")
        if w.startswith("supabase"):
            ytor.add("supabase_intern")
        if w in ("pgrst", "publication"):
            ytor.add("postgrest_realtime")
        if w in ("http_post", "http_get", "http_request"):
            ytor.add("pg_net")
        if w in FARLIGA_ORD:
            farligt.add("ord:" + w)
        if w in DYNAMISKA_FUNKTIONER:
            farligt.add("dynamisk_sql")
        if w == "uescape":
            farligt.add("unicode_escape")
    _farliga_monster(tokens, farligt)
    for sats in _satser(tokens):
        ord_ = [_ord(t) for t in sats]
        par = list(zip(ord_, ord_[1:]))
        tre = list(zip(ord_, ord_[1:], ord_[2:]))
        if ("row", "level", "security") in tre:
            ytor.add("rls_policy")
        if ("default", "privileges") in par:
            ytor.add("default_privileges")
        if ("event", "trigger") in par:
            ytor.add("event_trigger")
        if ord_ and ord_[0] in ("create", "alter", "drop") and len(ord_) > 1 and ord_[1] in ("role", "user", "group"):
            ytor.add("roller")
        if ord_ and ord_[0] == "grant" and "to" in ord_:
            mottagare = ord_[ord_.index("to") + 1:]
            if any(m in API_ROLLER or m == "public" for m in mottagare):
                ytor.add("grant_anon_authenticated")
        if ord_ and ord_[0] != "revoke" and any(m in API_ROLLER for m in ord_):
            ytor.add("api_roll")
        for k, w in enumerate(ord_):
            if w == "set_config" and k + 2 < len(sats) and sats[k + 2][0] == "str" and sats[k + 2][1].lower() == "role":
                ytor.add("api_roll")
            if w == "role" and k and ord_[k - 1] in ("set", "local", "session"):
                ytor.add("api_roll")
        # Satsposition som extra spärr (tokenflödet i _farliga_monster är huvudkontrollen).
        if ord_ and ord_[0] == "load":
            farligt.add("load")
    for kod in koder:
        if djup + 1 >= MAX_KODDJUP:
            farligt.add("nastling")
        else:
            _klassa(kod, djup + 1, ytor, farligt)


def klassa(text):
    """(ytor, farligt): sorterade listor med fasta kategorier. Statiskt, på skelettet (kommentarer och strängar räknas
    inte, men funktionskroppar är kod och räknas, också i vanliga strängar och i EXECUTE-literaler, rekursivt till
    MAX_KODDJUP). Okänt räknas som yta eller, när det kan dölja vad som körs, som farligt (fail-closed)."""
    ytor, farligt = set(), set()
    _klassa(text, 0, ytor, farligt)
    return sorted(ytor), sorted(farligt)


# ---------------------------------------------------------------------------------------------------------------
# Basordning som tests/db/selftest.sh
# ---------------------------------------------------------------------------------------------------------------

def _nr(namn):
    m = re.match(r"^([0-9]{3})_", namn)
    return int(m.group(1)) if m else None


def bas_ordning(repo, nr, mal_namn=None):
    """Migrationerna före nr, i den ordning selftest.sh och driften har dem. En fil med '-- körs efter: MMM' där
    MMM >= nr kördes efter målet i drift och ingår inte. Returnerar sökvägar relativt repo."""
    katalog = os.path.join(repo, MIGRATIONER)
    filer = sorted(f for f in os.listdir(katalog) if re.match(r"^[0-9]{3}_.*\.sql$", f))
    ordning, uppskjutna, specialer = [], [], {}
    sist = SELFTEST_UPPSKJUTNA + DRIFTLIKA_SIST
    for f in filer:
        n = _nr(f)
        if n >= nr or f == mal_namn:
            continue
        if f in sist:
            specialer[f] = True
            continue
        with open(os.path.join(katalog, f), encoding="utf-8") as fh:
            forsta = fh.readline().rstrip("\n")
        m = KORS_EFTER.match(forsta)
        if m:
            uppskjutna.append((int(m.group(1)), f))
            continue
        ordning.append(f)
        kvar = []
        for efter, u in uppskjutna:
            if efter == n:
                ordning.append(u)
            else:
                kvar.append((efter, u))
        uppskjutna = kvar
    saknas = [u for efter, u in uppskjutna if efter < nr]
    if saknas:
        raise ProvFel("indata_fel", "migrationen som ska köras efter saknas: %s" % ", ".join(saknas))
    ordning.append(None)  # plats för 268-fixturen, som i selftest.sh
    ordning.extend(f for f in sist if f in specialer)
    return [None if f is None else MIGRATIONER + "/" + f for f in ordning]


# ---------------------------------------------------------------------------------------------------------------
# Kluster och klient (bara standardbiblioteket)
# ---------------------------------------------------------------------------------------------------------------

def ren_miljo(hem):
    """Ingen token, nyckel eller proxy följer med till PG-processerna."""
    return {"PATH": "/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "C.UTF-8", "LC_ALL": "C.UTF-8", "TZ": "UTC", "HOME": hem}


class Pg:
    """Minimal klient för protokoll 3 över unix-socket med trust (bara i provklustret): enkel fråga."""

    def __init__(self, sockdir, db, port=5432, timeout=3600, anvandare=None):
        anvandare = anvandare or SUPERUSER_ROLL
        self.s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.s.settimeout(timeout)
        self.s.connect(os.path.join(sockdir, ".s.PGSQL.%d" % port))
        params = b"user\0" + anvandare.encode() + b"\0database\0" + db.encode() + b"\0application_name\0isolerat_prov\0\0"
        self.s.sendall(struct.pack("!ii", 8 + len(params), 196608) + params)
        while True:
            typ, data = self._las()
            if typ == b"R" and struct.unpack("!i", data[:4])[0] != 0:
                raise ProvFel("kluster_fel", "provklustret kräver lösenord; bara trust godtas")
            if typ == b"E":
                raise ProvFel("kluster_fel", "anslutning: %s" % self._fel(data).get("M", "?"))
            if typ == b"Z":
                return

    def _exakt(self, n):
        buf = b""
        while len(buf) < n:
            del_ = self.s.recv(n - len(buf))
            if not del_:
                raise ProvFel("kluster_fel", "anslutningen till provklustret stängdes")
            buf += del_
        return buf

    def _las(self):
        hdr = self._exakt(5)
        langd = struct.unpack("!i", hdr[1:])[0]
        return hdr[:1], self._exakt(langd - 4)

    @staticmethod
    def _fel(data):
        ut = {}
        for falt in data.split(b"\0"):
            if falt:
                ut[chr(falt[0])] = falt[1:].decode("utf-8", "replace")
        return ut

    def fraga(self, sql):
        """(rader, fel): rader är listor av str/None från alla satser; fel är None eller {'kod','meddelande'}."""
        if "\0" in sql:
            return [], {"kod": "nul", "meddelande": "NUL-tecken i SQL"}
        b = sql.encode("utf-8") + b"\0"
        self.s.sendall(b"Q" + struct.pack("!i", len(b) + 4) + b)
        rader, fel = [], None
        while True:
            typ, data = self._las()
            if typ == b"D":
                n = struct.unpack("!h", data[:2])[0]
                k, rad = 2, []
                for _ in range(n):
                    langd = struct.unpack("!i", data[k:k + 4])[0]
                    k += 4
                    if langd < 0:
                        rad.append(None)
                    else:
                        rad.append(data[k:k + langd].decode("utf-8", "replace"))
                        k += langd
                rader.append(rad)
            elif typ == b"E":
                f = self._fel(data)
                fel = {"kod": f.get("C", "?"), "meddelande": f.get("M", "?")[:300]}
            elif typ == b"G":  # COPY FROM STDIN: ingen data ges
                msg = b"COPY stods inte i provet\0"
                self.s.sendall(b"f" + struct.pack("!i", len(msg) + 4) + msg)
            elif typ == b"W":
                raise ProvFel("kluster_fel", "COPY BOTH stöds inte")
            elif typ == b"Z":
                return rader, fel

    def stang(self):
        try:
            self.s.sendall(b"X" + struct.pack("!i", 4))
        except OSError:
            pass
        self.s.close()


class Kluster:
    """Ett eget PG16-kluster i en tmp-katalog. Som root körs binärerna som användaren postgres (runuser)."""

    def __init__(self, pg_bin=PG_BIN, rot=None):
        self.pg_bin = pg_bin
        if rot is None:
            rot = "/dev/shm" if os.path.isdir("/dev/shm") and os.access("/dev/shm", os.W_OK) else None
        self.dir = tempfile.mkdtemp(prefix="zeus_isoprov_", dir=rot)
        self.data = os.path.join(self.dir, "data")
        self.sock = os.path.join(self.dir, "sock")
        os.mkdir(self.sock)
        self.som_root = os.geteuid() == 0
        self.runuser = None
        if self.som_root:
            self.runuser = shutil.which("runuser") or "/usr/sbin/runuser"
            try:
                pw = pwd.getpwnam("postgres")
            except KeyError:
                shutil.rmtree(self.dir, ignore_errors=True)
                raise ProvFel("kluster_fel", "användaren postgres saknas (krävs för att köra PG som root)")
            for p in (self.dir, self.sock):
                os.chown(p, pw.pw_uid, pw.pw_gid)
        os.chmod(self.sock, 0o755)
        self.env = ren_miljo(self.dir)
        self.startad = False

    def _kor(self, args, timeout=300):
        cmd = list(args)
        if self.som_root:
            cmd = [self.runuser, "-u", "postgres", "--"] + cmd
        r = subprocess.run(cmd, env=self.env, cwd=self.dir, stdin=subprocess.DEVNULL, capture_output=True,
                           timeout=timeout)
        return r

    def starta(self):
        r = self._kor([os.path.join(self.pg_bin, "initdb"), "-D", self.data, "-E", "UTF8", "--locale=C.UTF-8",
                       "-U", SUPERUSER_ROLL, "--auth=trust", "--no-sync"])
        if r.returncode:
            raise ProvFel("kluster_fel", "initdb: %s" % r.stderr.decode("utf-8", "replace")[-300:])
        konf = ("\nlisten_addresses = ''\nunix_socket_directories = '%s'\nport = 5432\nfsync = off\n"
                "synchronous_commit = off\nfull_page_writes = off\nmax_connections = 20\n"
                "timezone = 'UTC'\nlog_min_messages = warning\n" % self.sock)
        konffil = os.path.join(self.data, "postgresql.conf")
        with open(konffil, "a", encoding="utf-8") as fh:
            fh.write(konf)
        r = self._kor([os.path.join(self.pg_bin, "pg_ctl"), "-D", self.data, "-l", os.path.join(self.dir, "log"),
                       "-w", "-t", "120", "start"], timeout=180)
        if r.returncode:
            raise ProvFel("kluster_fel", "pg_ctl start: %s" % r.stderr.decode("utf-8", "replace")[-300:])
        self.startad = True

    def pid(self):
        try:
            with open(os.path.join(self.data, "postmaster.pid"), encoding="utf-8") as fh:
                return int(fh.readline().strip())
        except (OSError, ValueError):
            return None

    def stoppa(self):
        """pg_ctl stop; om det inte räcker: signal till postmasterns PID ur postmaster.pid (aldrig pkill -f)."""
        if self.startad:
            pid = self.pid()
            try:
                r = self._kor([os.path.join(self.pg_bin, "pg_ctl"), "-D", self.data, "-m", "fast", "-w", "-t", "60",
                               "stop"], timeout=90)
                ok = r.returncode == 0
            except subprocess.TimeoutExpired:
                ok = False
            if not ok and pid:
                for sig in (signal.SIGQUIT, signal.SIGKILL):
                    try:
                        os.kill(pid, sig)
                    except OSError:
                        break
                    time.sleep(2)
            self.startad = False
        shutil.rmtree(self.dir, ignore_errors=True)

    def anslut(self, db, anvandare=None):
        return Pg(self.sock, db, anvandare=anvandare)

    def dump(self, db, anvandare=PR_ROLL):
        r = self._kor([os.path.join(self.pg_bin, "pg_dump"), "-h", self.sock, "-p", "5432", "-U", anvandare,
                       "--schema-only", "--no-tablespaces", "-d", db], timeout=600)
        if r.returncode:
            raise ProvFel("kluster_fel", "pg_dump: %s" % r.stderr.decode("utf-8", "replace")[-300:])
        return r.stdout.decode("utf-8")


# ---------------------------------------------------------------------------------------------------------------
# Schemadump: normalisering och jämförelse
# ---------------------------------------------------------------------------------------------------------------

_RUBRIK = re.compile(r"^-- Name: (.*); Type: (.*); Schema: (.*); Owner: (.*)$")
# pg_dump 16.10 och senare skriver \restrict/\unrestrict med en slumpad nyckel per körning (CVE-2025-8714).
_RESTRICT = re.compile(r"^\\(un)?restrict [A-Za-z0-9]+$")


def _citatlage(rad, lage):
    """Läget efter raden: None (utanför citat) eller ett öppet citat: ("'",), ("e",) (E-sträng), ('"',) eller
    ("$", tagg). pg_dump skriver funktionskroppar och strängvärden ordagrant, så rader inne i dem får aldrig tolkas
    som pg_dumps egna kommentarer eller tas bort."""
    i, n = 0, len(rad)
    while i < n:
        if lage is None:
            c = rad[i]
            if c == "'" or (c in "eE" and rad.startswith("'", i + 1) and (i == 0 or not (rad[i - 1].isalnum()
                                                                                        or rad[i - 1] == "_"))):
                lage = ("e",) if c in "eE" else ("'",)
                i += 2 if c in "eE" else 1
            elif c == '"':
                lage, i = ('"',), i + 1
            elif c == "$" and _DOLLAR.match(rad, i) and (i == 0 or not (rad[i - 1].isalnum() or rad[i - 1] == "_")):
                tagg = _DOLLAR.match(rad, i).group(0)
                lage, i = ("$", tagg), i + len(tagg)
            elif rad.startswith("--", i):
                break  # kommentar utanför citat: resten av raden
            else:
                i += 1
        elif lage[0] == "$":
            j = rad.find(lage[1], i)
            if j < 0:
                return lage
            lage, i = None, j + len(lage[1])
        elif lage[0] == '"':
            j = rad.find('"', i)
            if j < 0:
                return lage
            if rad.startswith('""', j):
                i = j + 2
            else:
                lage, i = None, j + 1
        else:
            e = lage[0] == "e"
            while i < n:
                if e and rad[i] == "\\":
                    i += 2
                elif rad[i] == "'":
                    if rad.startswith("''", i):
                        i += 2
                    else:
                        lage, i = None, i + 1
                        break
                else:
                    i += 1
            else:
                return lage
    return lage


def schema_poster(dump):
    """{'TYP|schema|namn': normaliserad text} ur pg_dump --schema-only. Utanför citat tas pg_dumps kommentarsrader,
    tomrader och \\restrict bort (och raderna högertrimmas); inne i strängar, citerade namn och dollar-kroppar
    bevaras varje rad exakt, också tomrader och rader som börjar med '--'. En rubrik räknas bara utanför citat.
    Ägaren ingår. Flera poster med samma nyckel slås ihop sorterat."""
    poster, nyckel, kropp, lage = {}, None, [], None

    def spara():
        if nyckel is not None:
            poster.setdefault(nyckel, []).append("\n".join(kropp))

    for rad in dump.split("\n"):
        if lage is not None:
            if nyckel is not None:
                kropp.append(rad)  # inne i ett citat: ordagrant
            lage = _citatlage(rad, lage)
            continue
        m = _RUBRIK.match(rad)
        if m:
            spara()
            namn, typ, schema, agare = m.groups()
            nyckel = "%s|%s|%s" % (typ, schema, namn)
            kropp = ["owner=" + agare]
            continue
        if rad.startswith("--") or not rad.strip() or _RESTRICT.match(rad):
            continue
        lage = _citatlage(rad, None)
        if nyckel is not None:
            kropp.append(rad if lage is not None else rad.rstrip())
    spara()
    return {k: "\n".join(sorted(v)) for k, v in poster.items()}


def fingeravtryck(poster):
    h = hashlib.sha256()
    for k in sorted(poster):
        h.update(k.encode() + b"\0" + poster[k].encode() + b"\0")
    return h.hexdigest()


def markorer(rollback_text):
    return sorted(set(MARKOR.findall(rollback_text or "")))


def _forklarad(nyckel, kropp, mark, sekvenser):
    typ, schema, namn = nyckel.split("|", 2)
    for slag, s, objekt in mark:
        if s != schema:
            continue
        if slag == "tabell":
            q = "%s.%s" % (s, objekt)
            if typ == "TABLE" and namn == objekt:
                return True
            if typ in ("CONSTRAINT", "FK CONSTRAINT", "TRIGGER", "POLICY", "RULE", "DEFAULT") and namn.startswith(objekt + " "):
                return True
            if typ == "ROW SECURITY" and namn == objekt:
                return True
            if typ == "ACL" and namn == "TABLE " + objekt:
                return True
            if typ == "COMMENT" and (namn == "TABLE " + objekt or namn.startswith("COLUMN %s." % objekt)):
                return True
            if typ == "INDEX" and re.search(r" ON (ONLY )?%s USING " % re.escape(q), kropp):
                return True
            if typ in ("SEQUENCE", "SEQUENCE OWNED BY") and ("OWNED BY %s." % q in kropp or "ALTER TABLE %s " % q in kropp):
                sekvenser.add((s, namn))
                return True
        elif slag == "funktion":
            if typ in ("FUNCTION", "PROCEDURE") and namn.startswith(objekt + "("):
                return True
            if typ in ("ACL", "COMMENT") and (namn.startswith("FUNCTION %s(" % objekt) or namn.startswith("PROCEDURE %s(" % objekt)):
                return True
        elif slag == "vy":
            if typ in ("VIEW", "MATERIALIZED VIEW") and namn == objekt:
                return True
            if typ == "ACL" and namn == "TABLE " + objekt:
                return True
            if typ == "COMMENT" and namn in ("VIEW " + objekt, "MATERIALIZED VIEW " + objekt):
                return True
        elif slag == "typ":
            if typ in ("TYPE", "DOMAIN") and namn == objekt:
                return True
            if typ in ("ACL", "COMMENT") and namn in ("TYPE " + objekt, "DOMAIN " + objekt):
                return True
        elif slag == "sekvens":
            if typ in ("SEQUENCE", "SEQUENCE OWNED BY") and namn == objekt:
                return True
            if typ == "ACL" and namn == "SEQUENCE " + objekt:
                return True
    return False


# Typerna pg_dump skriver i rubriken; en okänd typ (t.ex. ur ett namn med '; Type: ') blir OKAND i kvittot.
DUMPTYPER = {"TABLE", "VIEW", "MATERIALIZED VIEW", "SEQUENCE", "SEQUENCE OWNED BY", "DEFAULT", "CONSTRAINT",
             "FK CONSTRAINT", "INDEX", "TRIGGER", "POLICY", "ROW SECURITY", "RULE", "ACL", "COMMENT", "FUNCTION",
             "PROCEDURE", "AGGREGATE", "TYPE", "DOMAIN", "SCHEMA", "EXTENSION", "CAST", "OPERATOR", "COLLATION",
             "TEXT SEARCH CONFIGURATION", "TEXT SEARCH DICTIONARY", "EVENT TRIGGER", "PUBLICATION",
             "PUBLICATION TABLE", "DEFAULT ACL", "SERVER", "FOREIGN TABLE", "USER MAPPING", "CONVERSION",
             "SHELL TYPE", "TABLE ATTACH", "INDEX ATTACH", "STATISTICS", "POLICY", "LARGE OBJECT"}


def nyckel_hash(nyckel):
    """Schemanyckeln i kvittot: 'TYP:sha256[:16]'. Nyckeln kommer ur pg_dump av PR:ens objekt och kan bära
    godtyckliga identifierare, så bara typen (ur en fast mängd) och en hash skrivs; hashen är jämförbar mellan
    kvitton och mot en lokal dump (--dumpar)."""
    typ = nyckel.split("|", 1)[0]
    return "%s:%s" % (typ if typ in DUMPTYPER else "OKAND", hashlib.sha256(nyckel.encode("utf-8")).hexdigest()[:16])


def jamfor(fore, efter, mark=()):
    """Skillnaden mellan två schemaposter. Bara tillkomna poster kan förklaras av en markör."""
    tillkomna = sorted(set(efter) - set(fore))
    borttagna = sorted(set(fore) - set(efter))
    andrade = sorted(k for k in set(fore) & set(efter) if fore[k] != efter[k])
    sekvenser = set()
    forklarade = [k for k in tillkomna if _forklarad(k, efter[k], mark, sekvenser)]
    # Sekvensen själv (serial: CREATE SEQUENCE nämner inte tabellen; det gör SEQUENCE OWNED BY) och dess ACL, för en
    # sekvens som hör till en kvarstående tabell.
    agda = {"SEQUENCE|%s|%s" % (s, n) for s, n in sekvenser} | {"ACL|%s|SEQUENCE %s" % (s, n) for s, n in sekvenser}
    forklarade += [k for k in tillkomna if k not in forklarade and k in agda]
    oforklarade = [k for k in tillkomna if k not in forklarade] + borttagna + andrade
    return {"tillkomna": tillkomna, "borttagna": borttagna, "andrade": andrade,
            "forklarade": sorted(forklarade), "oforklarade": len(oforklarade), "_oforklarade": sorted(oforklarade)}


def diff_i_kvitto(d):
    """Schemadiffen som den står i kvittot: antal och hashade nycklar (nyckel_hash), aldrig namnen."""
    ut = {"oforklarade": d["oforklarade"]}
    for f in ("tillkomna", "borttagna", "andrade", "forklarade"):
        ut["antal_" + f] = len(d[f])
        ut[f] = sorted(nyckel_hash(k) for k in d[f])
    return ut


# ---------------------------------------------------------------------------------------------------------------
# Självtester
# ---------------------------------------------------------------------------------------------------------------

_SJALVTEST = re.compile(r"^zeus_selftest_[a-z0-9_]+$")


def sjalvtester(pg):
    """{namn: {'md5', 'ok', 'antal', 'fel'}} för varje zeus_selftest_* i public utan argument (som selftest.sh)."""
    rader, fel = pg.fraga("select p.proname, md5(p.prosrc) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n "
                          "on n.oid = p.pronamespace where n.nspname = 'public' and p.proname like 'zeus\\_selftest\\_%' "
                          "and p.pronargs = 0 order by 1")
    if fel:
        raise ProvFel("selftest_fel", "självtestlistan: %s" % fel["meddelande"])
    ut = {}
    for namn, md5 in rader:
        if not _SJALVTEST.match(namn):
            ut[namn] = {"md5": md5, "ok": 0, "antal": 0, "fel": "otillatet_namn"}
            continue
        r, f = pg.fraga("select count(*) filter (where x.ok is true), count(*) from public.%s() x" % namn)
        if f:
            ut[namn] = {"md5": md5, "ok": 0, "antal": 0, "fel": "sql_fel"}  # aldrig PG:s text
        else:
            ok, antal = int(r[0][0]), int(r[0][1])
            ut[namn] = {"md5": md5, "ok": ok, "antal": antal, "fel": None}
    return ut


def _gron(r):
    return r is not None and r["fel"] is None and r["antal"] > 0 and r["ok"] == r["antal"]


def _sjalvtestnamn(namn, kanda):
    """Ett självtestnamn i kvittot: namnet om det är känt (finns i basen eller står i PR:ens källtext och har rätt
    form), annars 'okant:' och en sha256-prefix (namnet kan vara skapat dynamiskt med godtyckligt innehåll)."""
    if namn in kanda and _SJALVTEST.match(namn):
        return namn
    return "okant:" + hashlib.sha256(namn.encode("utf-8")).hexdigest()[:12]


def kanda_sjalvtester(*texter):
    return {m for t in texter if t for m in re.findall(r"\bzeus_selftest_[a-z0-9_]+", t)}


def bedom_sjalvtester(bas, efter, kanda=None):
    """Egna (nya eller ändrade) ska vara gröna och minst ett; inget som var grönt i basen får bli rött eller försvinna.
    Namnen i resultatet går genom _sjalvtestnamn (kanda: namn ur källtexten; basens namn är alltid kända)."""
    kanda = set(kanda or ()) | set(bas)
    egna = sorted(n for n in efter if n not in bas or bas[n]["md5"] != efter[n]["md5"])
    roda_egna = [n for n in egna if not _gron(efter[n])]
    regression = sorted(n for n in bas if _gron(bas[n]) and not _gron(efter.get(n)))
    roda_i_bas = sorted(n for n in bas if not _gron(bas[n]))
    ok_egna = sum(efter[n]["ok"] for n in egna)
    antal_egna = sum(efter[n]["antal"] for n in egna)
    ok_alla = sum(r["ok"] for r in efter.values())
    antal_alla = sum(r["antal"] for r in efter.values())
    n = lambda lista: sorted(_sjalvtestnamn(x, kanda) for x in lista)  # noqa: E731
    return {
        "ok": not roda_egna and not regression,
        "egna": n(egna), "egna_resultat": "%d/%d" % (ok_egna, antal_egna),
        "alla": "%d/%d" % (ok_alla, antal_alla), "funktioner": len(efter),
        "roda_egna": n(roda_egna), "regression": n(regression), "roda_redan_i_bas": n(roda_i_bas),
    }


# ---------------------------------------------------------------------------------------------------------------
# Kedjan och kvittot
# ---------------------------------------------------------------------------------------------------------------

def sha256_fil(sokvag):
    with open(sokvag, "rb") as fh:
        return hashlib.sha256(fh.read()).hexdigest()


def las(sokvag):
    with open(sokvag, encoding="utf-8") as fh:
        return fh.read()


def forbered(text):
    """Samma byte som selftest.sh:s sed för pg_cron (stubben räcker)."""
    return PG_CRON.sub("-- pg_cron (stubb)", text)


def los_migration(repo, migration=None, fil=None):
    katalog = os.path.join(repo, MIGRATIONER)
    if fil:
        rel = os.path.normpath(fil)
        if os.path.isabs(rel) or rel.startswith(".."):
            raise ProvFel("indata_fel", "filen ska anges relativt repots rot")
        if not re.match(r"^supabase/migrations/[0-9]{3}_[A-Za-z0-9_]+\.sql$", rel):
            raise ProvFel("indata_fel", "filen ska vara supabase/migrations/NNN_namn.sql")
        if not os.path.isfile(os.path.join(repo, rel)):
            raise ProvFel("indata_fel", "filen finns inte: %s" % rel)
        return rel
    if not re.match(r"^[0-9]{3}$", str(migration or "")):
        raise ProvFel("indata_fel", "migrationsnumret ska vara tre siffror")
    traffar = sorted(f for f in os.listdir(katalog) if f.startswith(migration + "_") and f.endswith(".sql"))
    if len(traffar) != 1:
        raise ProvFel("indata_fel", "migration %s: %d filer" % (migration, len(traffar)))
    return MIGRATIONER + "/" + traffar[0]


HARNESS = "scripts/isolerat_prov.py"


def _git(repo, args, indata=None, timeout=60):
    return subprocess.run(["git", "-C", repo] + args, input=indata, capture_output=True, env=ren_miljo(repo),
                          stdin=None if indata is not None else subprocess.DEVNULL, timeout=timeout)


def git_head(repo):
    """HEAD i repot, eller None om repo inte är roten i en git-arbetskopia."""
    r = _git(repo, ["rev-parse", "--show-toplevel", "HEAD"])
    if r.returncode:
        return None
    rader = r.stdout.decode("utf-8", "replace").split("\n")
    if len(rader) < 2 or os.path.realpath(rader[0]) != os.path.realpath(repo):
        return None
    return rader[1].strip()


def git_verifiera(repo, head_sha, filer):
    """Varje (relativ sökväg, lokal fil) ska vara byte-lika med blobben head_sha:sökväg. ProvFel annars."""
    r = _git(repo, ["cat-file", "-e", head_sha + "^{commit}"])
    if r.returncode:
        raise ProvFel("git_fel", "head_sha finns inte som commit i repot")
    filer = list(filer)
    r = _git(repo, ["cat-file", "--batch"], indata="".join("%s:%s\n" % (head_sha, rel) for rel, _ in filer).encode(),
             timeout=300)
    if r.returncode:
        raise ProvFel("git_fel", "git cat-file: %s" % r.stderr.decode("utf-8", "replace")[-200:])
    ut, k, avvikande = r.stdout, 0, []
    for rel, lokal in filer:
        nl = ut.index(b"\n", k)
        hdr = ut[k:nl].decode("utf-8", "replace").split()
        k = nl + 1
        blob = None
        if len(hdr) == 3 and hdr[1] == "blob":
            storlek = int(hdr[2])
            blob, k = ut[k:k + storlek], k + storlek + 1
        elif len(hdr) == 3:
            k += int(hdr[2]) + 1
        with open(lokal, "rb") as fh:
            if blob is None or fh.read() != blob:
                avvikande.append(rel)
    if avvikande:
        raise ProvFel("git_fel", "skiljer sig från head_sha: %s" % ", ".join(_kort(sorted(avvikande), 5)))


def git_migrationer_lika(repo, head_sha):
    """Migrationskatalogen lokalt ska ha samma NNN_*.sql som i head_sha (basen byggs ur katalogen)."""
    r = _git(repo, ["ls-tree", "-z", "--name-only", head_sha + ":" + MIGRATIONER])
    if r.returncode:
        raise ProvFel("git_fel", "%s saknas i head_sha" % MIGRATIONER)
    monster = re.compile(r"^[0-9]{3}_.*\.sql$")
    i_head = {f for f in r.stdout.decode("utf-8", "replace").split("\0") if monster.match(f)}
    katalog = os.path.join(repo, MIGRATIONER)
    lokalt = {f for f in os.listdir(katalog) if monster.match(f)}
    skillnad = sorted(i_head ^ lokalt)
    if skillnad:
        raise ProvFel("git_fel", "migrationskatalogen skiljer sig från head_sha: %s" % ", ".join(_kort(skillnad, 5)))


def _kort(lista, n):
    return lista[:n] + (["… %d till" % (len(lista) - n)] if len(lista) > n else [])


def bygg_kvitto(k, cap=20):
    """Kapa listor tills kvittot är högst MAX_KVITTO byte."""
    for n in (cap, 10, 5, 2, 0):
        ut = json.loads(json.dumps(k))
        for d in (ut.get("schema_diff") or {}).values():
            if isinstance(d, dict):
                for f in ("tillkomna", "borttagna", "andrade", "forklarade"):
                    if f in d:
                        d[f] = _kort(d[f], n)
                d.pop("_oforklarade", None)
        ut["felkoder"] = _kort(ut.get("felkoder", []), max(n, 5))
        for s in ut.get("steg", []):
            for f in ("egna", "regression", "roda_egna", "roda_redan_i_bas", "farligt"):
                if f in s:
                    s[f] = _kort(s[f], n)
        text = json.dumps(ut, ensure_ascii=False, separators=(",", ":"))
        if len(text.encode("utf-8")) <= MAX_KVITTO:
            return ut
    ut["steg"] = [{"namn": s["namn"], "ok": s["ok"]} for s in ut["steg"]]
    ut["schema_diff"] = {"trunkerad": True}
    return ut


def prova(repo, head_sha, migration=None, fil=None, pg_bin=PG_BIN, tmp=None, andrade=None, nu=None, dumpar=None):
    """Hela kedjan. Returnerar kvittot (dict). Kastar aldrig för ett misslyckat prov: allt blir false."""
    repo = os.path.abspath(repo)
    steg = []
    kvitto = {
        "version": VERSION, "policy": POLICY, "head_sha": head_sha, "kalla": KALLA,
        "harness": {"fil": HARNESS, "sha256": sha256_fil(os.path.abspath(__file__))},
        "migration": None, "bas": None, "steg": steg, "schema_diff": {}, "fingeravtryck": {},
        "ytor": [], "kraver_supabase_gren": True, "isolerad_provning": False, "rollback": False,
        "resultat": "failed", "skal": [], "felkoder": [],
        "tidsstampel": (nu or datetime.datetime.now(datetime.timezone.utc)).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    skal = kvitto["skal"]

    def kod(k):
        """Lägg till en fast felkod (aldrig fri text)."""
        bas_ = k.split(":", 1)[0]
        assert k in FELKODER or bas_ in ("farlig_sql", "selftest_rod"), k
        if k not in kvitto["felkoder"]:
            kvitto["felkoder"].append(k)

    def dump(kl, namn):
        """Schemaposterna vid ett steg; med dumpar sparas de också (för felsökning, utanför kvittot)."""
        poster = schema_poster(kl.dump(DB, PR_ROLL))
        if dumpar:
            with open(os.path.join(dumpar, namn + ".json"), "w", encoding="utf-8") as fh:
                json.dump(poster, fh, ensure_ascii=False, indent=0, sort_keys=True)
        return poster

    def steg_(namn, ok, **detalj):
        steg.append(dict({"namn": namn, "ok": bool(ok)}, **detalj))
        return ok

    # 1. Indata
    try:
        if not isinstance(head_sha, str) or not SHA.match(head_sha):
            raise ProvFel("indata_fel", "head_sha ska vara 40 hex")
        rel = los_migration(repo, migration, fil)
        g = git_head(repo)
        if g is None:
            raise ProvFel("git_fel", "repo ska vara roten i en git-arbetskopia")
        if g != head_sha:
            raise ProvFel("git_fel", "repots HEAD är inte head_sha")
        namn = os.path.basename(rel)
        nr = _nr(namn)
        sql = las(os.path.join(repo, rel))
        rb_rel = ROLLBACK + "/" + namn
        rb_finns = os.path.isfile(os.path.join(repo, rb_rel))
        rb = las(os.path.join(repo, rb_rel)) if rb_finns else None
        stub_sql = las(os.path.join(repo, STUBBAR))
        kvitto["migration"] = {"nr": "%03d" % nr, "fil": rel, "sha256": sha256_fil(os.path.join(repo, rel)),
                               "rollback": rb_rel if rb_finns else None,
                               "rollback_sha256": sha256_fil(os.path.join(repo, rb_rel)) if rb_finns else None,
                               "markorer": ["%s %s.%s" % m for m in markorer(rb)]}
        kvitto["stubbar_sha256"] = sha256_fil(os.path.join(repo, STUBBAR))
        ordning = bas_ordning(repo, nr, namn)
        bas_hash = hashlib.sha256()
        for f in ordning:
            if f is not None:
                bas_hash.update(("%s %s\n" % (f, sha256_fil(os.path.join(repo, f)))).encode())
        kvitto["bas"] = {"antal": sum(1 for f in ordning if f), "sha256": bas_hash.hexdigest()}
        # Varje provad byte ska finnas i head_sha: migrationen, rollbacken, stubbarna, basen och skriptet självt.
        provade = [rel] + ([rb_rel] if rb_finns else []) + [STUBBAR] + [f for f in ordning if f]
        git_migrationer_lika(repo, head_sha)
        git_verifiera(repo, head_sha, [(f, os.path.join(repo, f)) for f in provade]
                      + [(HARNESS, os.path.abspath(__file__))])
    except (ProvFel, OSError, UnicodeDecodeError, ValueError, subprocess.SubprocessError) as fel:
        k = fel.kod if isinstance(fel, ProvFel) else "indata_fel"
        steg_("indata", False, kod=k)
        skal.append("indata")
        kod(k)
        return bygg_kvitto(kvitto)
    kanda = kanda_sjalvtester(sql, rb)

    meta = {"migration": metakommandon(sql)}
    if rb is not None:
        meta["rollback"] = metakommandon(rb)
    ytor, farligt = klassa(sql)
    if rb is not None:
        y2, f2 = klassa(rb)
        ytor, farligt = sorted(set(ytor) | set(y2)), sorted(set(farligt) | set(f2))
    kvitto["ytor"] = ytor
    andra = sorted(p for p in (andrade or []) if p.startswith(("supabase/migrations/", "supabase/rollback/"))
                   and p.endswith(".sql") and p not in (rel, rb_rel))
    nekad = [k for k, v in meta.items() if v]
    steg_("indata", not nekad and not farligt and not andra,
          metakommandon={k: v[:5] for k, v in meta.items() if v}, farligt=farligt, andra_migrationer=len(andra))
    if nekad:
        skal.append("psql-metakommando i PR:ens SQL")
        kod("metakommando")
    if farligt:
        skal.append("farlig SQL (körs inte)")
        for f in farligt:
            kod("farlig_sql:" + f)
    if andra:
        skal.append("PR:en ändrar en annan migration eller rollback")
        kod("andra_migrationer")
    if nekad or farligt or andra:
        return bygg_kvitto(kvitto)
    if not rb_finns:
        skal.append("rollbackfil saknas")
        kod("rollback_saknas")

    kl = None
    pg = None
    try:
        kl = Kluster(pg_bin, tmp)
        kl.starta()
        pg = kl.anslut("postgres")  # databasen postgres, som bootstrap-superusern
        for q in (PR_ROLL_SKAPA, ROLLER, "create database %s" % DB):  # postgres först (lägst OID, som i drift)
            _, fel = pg.fraga(q)
            if fel:
                raise ProvFel("kluster_fel", "kluster: %s" % fel["meddelande"])
        pg.stang()
        pg = kl.anslut(DB, PR_ROLL)  # postgres, ännu superuser: bara basen byggs här
        _, fel = pg.fraga(stub_sql)
        if fel:
            raise ProvFel("kluster_fel", "stubbar: %s" % fel["meddelande"])
        steg_("kluster", True)

        # 2. Basen
        for f in ordning:
            q = FIXTUR_268 if f is None else forbered(las(os.path.join(repo, f)))
            _, fel = pg.fraga(q)
            if fel:
                steg_("bas", False, nr="268-fixtur" if f is None else "%03d" % _nr(os.path.basename(f)),
                      kod="sql_fel_bas")
                skal.append("basen gick inte att bygga")
                kod("sql_fel_bas")
                return bygg_kvitto(kvitto)
        # Från och med här: postgres utan superuser. Sänkningen görs av bootstrap-superusern i en egen anslutning.
        pg.stang()
        pg = kl.anslut(DB)
        _, fel = pg.fraga(PR_ROLL_SQL % {"db": DB})
        if fel:
            raise ProvFel("kluster_fel", "provroll: %s" % fel["meddelande"])
        pg.stang()
        pg = kl.anslut(DB, PR_ROLL)
        rader, fel = pg.fraga(PR_ROLL_KONTROLL)
        if fel or rader != [["f", "f", "f", "f"]]:
            raise ProvFel("kluster_fel", "provrollen har för stora rättigheter")
        st_bas = sjalvtester(pg)
        steg_("bas", True, roll=PR_ROLL, antal=kvitto["bas"]["antal"], sjalvtester=len(st_bas),
              roda_redan_i_bas=sorted(_sjalvtestnamn(n, st_bas) for n in st_bas if not _gron(st_bas[n])))
        f0 = dump(kl, "fore")
        kvitto["fingeravtryck"]["fore"] = fingeravtryck(f0)

        # 3. Migrationen och självtesterna
        _, fel = pg.fraga(forbered(sql))
        if not steg_("migration", fel is None, **({"kod": "sql_fel_migration"} if fel else {})):
            skal.append("migrationen föll")
            kod("sql_fel_migration")
            if fel["kod"] == "42501":
                kod("kraver_superuser")
            return bygg_kvitto(kvitto)
        f1 = dump(kl, "efter_migration")
        kvitto["fingeravtryck"]["efter_migration"] = fingeravtryck(f1)
        st1 = bedom_sjalvtester(st_bas, sjalvtester(pg), kanda)
        steg_("sjalvtest_efter", st1["ok"], **{k: v for k, v in st1.items() if k != "ok"})
        if not st1["ok"]:
            skal.append("självtester röda efter migrationen")
            for n in st1["roda_egna"] + st1["regression"]:
                kod("selftest_rod:" + n)
        if not st1["egna"]:
            skal.append("migrationen har inget eget självtest")
            kod("inget_eget_selftest")
        migration_ok = st1["ok"] and bool(st1["egna"])

        # 4. Rollback, jämförelse, omkörning
        rollback_ok = False
        omkorning_ok = None
        if rb_finns and st1["ok"]:
            _, fel = pg.fraga(forbered(rb))
            if steg_("rollback", fel is None, **({"kod": "sql_fel_rollback"} if fel else {})):
                f2 = dump(kl, "efter_rollback")
                kvitto["fingeravtryck"]["efter_rollback"] = fingeravtryck(f2)
                d = jamfor(f0, f2, markorer(rb))
                kvitto["schema_diff"]["rollback"] = diff_i_kvitto(d)
                lika = steg_("schema_efter_rollback", d["oforklarade"] == 0, oforklarade=d["oforklarade"],
                             forklarade=len(d["forklarade"]))
                if not lika:
                    skal.append("oförklarad schemaskillnad efter rollback")
                    kod("schema_diff:rollback")
                _, fel = pg.fraga(forbered(sql))
                if steg_("omkorning", fel is None, **({"kod": "sql_fel_omkorning"} if fel else {})):
                    f3 = dump(kl, "efter_omkorning")
                    kvitto["fingeravtryck"]["efter_omkorning"] = fingeravtryck(f3)
                    d3 = jamfor(f1, f3)
                    kvitto["schema_diff"]["omkorning"] = diff_i_kvitto(d3)
                    lika3 = steg_("schema_efter_omkorning", d3["oforklarade"] == 0, oforklarade=d3["oforklarade"])
                    if not lika3:
                        skal.append("omkörningen gav ett annat schema än första körningen")
                        kod("schema_diff:omkorning")
                    st3 = bedom_sjalvtester(st_bas, sjalvtester(pg), kanda)
                    steg_("sjalvtest_omkorning", st3["ok"], **{k: v for k, v in st3.items() if k != "ok"})
                    if not st3["ok"]:
                        skal.append("självtester röda efter omkörningen")
                        for n in st3["roda_egna"] + st3["regression"]:
                            kod("selftest_rod:" + n)
                    omkorning_ok = lika3 and st3["ok"]
                    rollback_ok = lika and omkorning_ok
                else:
                    omkorning_ok = False
                    skal.append("omkörningen efter rollback föll")
                    kod("sql_fel_omkorning")
            else:
                skal.append("rollbacken föll")
                kod("sql_fel_rollback")
                if fel["kod"] == "42501":
                    kod("kraver_superuser")
        kvitto["rollback"] = bool(rollback_ok)
        kvitto["kraver_supabase_gren"] = bool(ytor)
        if ytor:
            skal.append("Supabase-yta: %s; Supabase-gren krävs" % ", ".join(ytor))
            kod("supabase_yta")
        kvitto["isolerad_provning"] = bool(migration_ok and omkorning_ok is not False and not ytor)
        if rb_finns and rollback_ok and migration_ok:
            kvitto["resultat"] = "passed"
    except (ProvFel, OSError, subprocess.SubprocessError, UnicodeDecodeError, ValueError) as fel:
        k = fel.kod if isinstance(fel, ProvFel) else "kluster_fel"
        steg_("fel", False, kod=k)
        skal.append("provet avbröts")
        kod(k)
        kvitto["isolerad_provning"] = False
        kvitto["rollback"] = False
        kvitto["resultat"] = "failed"
    finally:
        if pg is not None:
            try:
                pg.stang()
            except OSError:
                pass
        if kl is not None:
            kl.stoppa()
    return bygg_kvitto(kvitto)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--repo", required=True, help="repots rot (läses som data)")
    ap.add_argument("--head-sha", required=True)
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--migration", help="tre siffror, t.ex. 314")
    g.add_argument("--fil", help="supabase/migrations/NNN_namn.sql")
    ap.add_argument("--pg-bin", default=PG_BIN)
    ap.add_argument("--tmp", default=None, help="katalog för det kastbara klustret (standard /dev/shm)")
    ap.add_argument("--andrade", action="append", default=[], help="PR:ens ändrade sökvägar (kan upprepas)")
    ap.add_argument("--ut", default=None, help="skriv kvittot hit")
    ap.add_argument("--dumpar", default=None, help="spara de normaliserade schemaposterna här (felsökning)")
    a = ap.parse_args(argv)
    start = time.monotonic()
    k = prova(a.repo, a.head_sha, a.migration, a.fil, a.pg_bin, a.tmp, a.andrade, dumpar=a.dumpar)
    text = json.dumps(k, ensure_ascii=False, indent=1)
    if a.ut:
        with open(a.ut, "w", encoding="utf-8") as fh:
            fh.write(text + "\n")
    print(text)
    print("isolerat_prov: %s på %.0f s" % (k["resultat"], time.monotonic() - start), file=sys.stderr)
    return 0 if k["resultat"] == "passed" else 1


if __name__ == "__main__":
    sys.exit(main())
