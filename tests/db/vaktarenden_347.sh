#!/bin/sh
# 347: vaktärenden med belägg stängs av ett svep utan modell. Bara kastbara lokala databaser (zeus_selftest*). Inga
# nycklar, inga anrop utåt.
# $1 kedjans databas (mall, utan 347): selftest.sh-kedjan eller en driftlik bas (scripts/isolerat_prov.bas_ordning).
# $2-$5 (frivilliga) 299, 319, 320 och 322: selftest.sh-kedjan har 322 bara i kastbara kopior, så när mallen saknar
# zeus_natt läggs de fyra på en egen kopia först, som i drift (tests/db/halsa_341.sh gör likadant). Då prövas 347 också
# mot 320:s version av Cockpits rapport och i nattpasset.
# 1. 347 två gånger: samma avtryck, självtestet 9/9, och ingen befintlig funktion ändras.
# 2. Reproduktionen (driftens läge 2026-11-21): #811 (mergad, gröna kontroller på merge-commiten, fil i C-listan) och
#    migration 312 (markören från zeus-drift-godkand och posten i schema_migrations) stängs med orsak och belägg;
#    #901 (röda kontroller på merge-commiten), #955 (kontrollerna körs), en push utan PR och en session utan markör
#    står kvar; veckovyn räknar upp de två stängningarna (#811 som C-listad); inga ägarfrågor; när Cockpit sedan läser #955 som grön stänger nästa svep den; ett svep till stänger
#    ingenting. Före 347 finns inget svep.
# 3. Mutationer: varje försvagad variant (utan efterkontrollen) fångas av självtestet eller av reproduktionen.
# 4. Torrkörningens mönster: 347 och självtestet två gånger i samma transaktion, som rullas tillbaka.
# 5. Ett ärende som en annan session håller låst hoppas över (lock_timeout 1s), och nästa svep tar det.
# 6. Nattpasset (322, om det finns): sviten är med och grön.
# 7. Återställningen ger exakt före-läget, en andra gång ändrar ingenting, 347 igen ger efter-läget och 9/9.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '347 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_vakt347_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M347="$REPO/supabase/migrations/347_vaktarenden_belagg.sql"
A347="$REPO/supabase/rollback/347_vaktarenden_belagg.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR "${DB}_bas"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "347 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
slang() { dropdb --if-exists -- "$1" >/dev/null 2>&1 || true; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# Alla funktioner, vyer och tabeller i public (och zeus_natt), som ett avtryck.
avtryck() { $Q -At -d "$1" -c "select md5(coalesce((select string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid))
      || '|' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text)
    from pg_proc p where p.pronamespace in ('public'::regnamespace, coalesce(to_regnamespace('zeus_natt'), 'public'::regnamespace)) and p.prokind = 'f'), '')
  || coalesce((select string_agg(c.relname || ':' || c.relkind::text || ':' || coalesce(c.relacl::text, ''), ',' order by c.relname)
    from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v')), ''))"; }
# Befintliga funktioner (allt utom 347:s egna).
befintliga() { $Q -At -d "$1" -c "select md5(string_agg(p.oid::regprocedure::text || '=' || md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, ''), ',' order by p.oid::regprocedure::text))
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    and p.proname not in ('zeus_vaktarende_belagg_347', 'zeus_vaktarende_svep', 'zeus_selftest_vaktarenden_347')"; }
sjalvtest() { $Q -At -d "$1" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_vaktarenden_347()" 2>/dev/null || echo fel; }

for f in "$M347" "$A347"; do [ -f "$f" ] || fel "saknas: $f"; done
# Mallen utan 322: 299, 319, 320 och 322 på en egen kopia, som blir mallen för resten av provet.
if [ "$($Q -At -d "$BASE" -c "select to_regnamespace('zeus_natt') is null")" = t ] && [ "$#" -ge 5 ]; then
  kopia "$BASE" "${DB}_bas"
  for f in "$2" "$3" "$4" "$5"; do
    mig "${DB}_bas" "$f" || fel "$(basename "$f") på mallen: $(tail -3 "$TMP/mig.err")"
  done
  BASE="${DB}_bas"
  echo "347: mallen saknade 322; 299, 319, 320 och 322 lagda på en kopia"
fi
[ "$($Q -At -d "$BASE" -c "select count(*) from pg_proc where proname like 'zeus\_vaktarende\_%' or proname = 'zeus_selftest_vaktarenden_347'")" = 0 ] || fel "mallen har redan 347"
kopia "$BASE" "$DB"
fore=$(avtryck "$DB")
fore_bef=$(befintliga "$DB")

# ---------------------------------------------------------------- 1. 347 två gånger
mig "$DB" "$M347" || fel "347 gick inte att installera: $(tail -3 "$TMP/mig.err")"
efter=$(avtryck "$DB")
mig "$DB" "$M347" || fel "347 en andra gång: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$efter" ] || fel "en andra körning av 347 ändrade avtrycket"
[ "$(befintliga "$DB")" = "$fore_bef" ] || fel "347 ändrade en befintlig funktion"
[ "$(sjalvtest "$DB")" = "9/9" ] || fel "självtestet efter 347: $(sjalvtest "$DB") $($Q -At -d "$DB" -c "select test || ': ' || detalj from zeus_selftest_vaktarenden_347() where not ok" 2>&1 | head -5)"
[ "$($Q -At -d "$DB" -c "select count(*) from zeus_arende where kalla in ('merge_vakt', 'ddl_vakt') and utfall like 'Stängt med belägg (347%'")" = 0 ] || fel "installationen eller självtestet lämnade stängda ärenden"
echo "347: installerad två gånger, samma avtryck, inga befintliga funktioner ändrade, självtestet 9/9"

# ---------------------------------------------------------------- 2. reproduktionen
# Fixturen (driftens läge 2026-11-21), i databasen $1.
fixtur() {
  $Q -At -d "$1" <<'SQL'
select set_config('request.jwt.claims', '', false) \gset
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
do $f$
declare
  a uuid; c uuid;
  r record;
  marke text := '312 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 43599374521';
begin
  if to_regclass('supabase_migrations.schema_migrations') is null then
    create schema if not exists supabase_migrations;
    create table supabase_migrations.schema_migrations (version text primary key, statements text[], name text,
                                                        created_by text, idempotency_key text unique, rollback text[]);
  end if;
  -- Mergeärendena som mergevakten (316) öppnar dem, och Cockpits läsning som zeus_cockpit_rapportera_272 skriver den.
  for r in select * from (values
      (811, 'f1e2d3c4b5a69788796a5b4c3d2e1f0011223344', '0a1b2c3d4e5f60718293a4b5c6d7e8f900112233', 'Carneteg', true, 'gron', true),
      (901, 'ea079de691a49683c1367080783ad3bfdb293ad9', '1a1b2c3d4e5f60718293a4b5c6d7e8f900112233', 'Carneteg', true, 'rod', false),
      (955, 'a5f3916cc4169298bcbd093c79970cce0d68ee76', '96fd8ee3eac2e2c05c189e9ed4e176577eed3ab9', 'cursor[bot]', false, 'kor', false))
      t(pr, sha, head, av, c_lista, merge_ci, verifierat)
  loop
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || r.pr,
      'rubrik', 'Merge utan leveranskvitto: PR #' || r.pr,
      'beskrivning', 'PR #' || r.pr || ' mergades till main (' || left(r.sha, 7) || ') av ' || r.av || ' utan ett leveranskvitto.',
      'ansvarig', 'claude', 'pr_nummer', r.pr, 'head_sha', r.sha,
      'underlag', jsonb_build_object('merged_by', r.av, 'c_lista', r.c_lista, 'kvitto_motsagt', false)));
    -- 284: larmet blir en loggrad.
    update zeus_arende set klass = 'info', nasta_atgard = 'Loggat larm (284): utreds inte automatiskt. Köägaren går igenom det i sitt pass.'
     where id = a;
    insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
    values (r.sha, r.pr, r.av, now(), false, a);
    update zeus_arende set underlag = underlag || jsonb_build_object('merge_rapport', (select id from zeus_merge_rapport where sha = r.sha))
     where id = a;
    c := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:' || r.pr,
      'rubrik', 'Merge #' || r.pr || ': prov 347', 'ansvarig', 'zeus', 'pr_nummer', r.pr, 'head_sha', r.head,
      'underlag', jsonb_build_object('version', 1, 'pr', r.pr, 'head_sha', r.head, 'pr_lage', 'mergad', 'merge_sha', r.sha,
        'merge_ci', r.merge_ci, 'ci', 'okand', 'granskning', 'saknas', 'kallor_ok', true, 'resultat_verifierat', r.verifierat,
        'kontrollerad_at', '2026-11-21T03:40:28.568507+00:00',
        'merge_identity', jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', r.pr,
                                             'head_sha', r.head, 'merge_sha', r.sha, 'merged_at', '2026-11-21T03:02:20Z'))));
    if r.verifierat then
      perform zeus_arende_uppdatera(c, 'lost', 'Merge verifierad på ' || r.sha || '.');
    end if;
  end loop;
  -- En push utan PR.
  a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'merge_vakt',
    'signatur', 'merge:push:c3057234483e5a6b8570e3377340a7987c72a316', 'rubrik', 'Push till main utan PR: c305723',
    'ansvarig', 'claude', 'head_sha', 'c3057234483e5a6b8570e3377340a7987c72a316'));
  insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
  values ('c3057234483e5a6b8570e3377340a7987c72a316', null, 'Carneteg', now(), false, a);
  -- Migration 312 genom zeus-drift-godkand, före 314: ärendet, två rader i loggen och flödets post.
  a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'ddl_vakt', 'signatur', 'ddl:migration:312',
    'rubrik', 'Migration 312 kördes utan ägarens ja', 'ansvarig', 'claude', 'migration', '312',
    'underlag', jsonb_build_object('app', 'mgmt-api', 'pid', 613262, 'marke', marke, 'session', 'postgres',
      'kommando', 'CREATE FUNCTION', 'objekt', jsonb_build_array('public.zeus_selftest_paus_lasordning_312()'))));
  insert into zeus_ddl_logg (tid, roll, session_roll, app, kommando, objekt, utanfor_flodet, drift_marke, arende_id, pid)
  values ('2026-11-14 13:22:25.277205+00', 'postgres', 'postgres', 'mgmt-api', 'CREATE FUNCTION', array['public.zeus_projekt_paus_slut()'], true, marke, a, 613262),
         ('2026-11-14 13:22:25.277205+00', 'postgres', 'postgres', 'mgmt-api', 'CREATE FUNCTION', array['public.zeus_selftest_paus_lasordning_312()'], true, marke, a, 613262);
  insert into supabase_migrations.schema_migrations (version, statements, name, created_by, idempotency_key)
  values ('20261114132225', array[format('select set_config(''zeus.drift_ja'', %L, true);', marke) || E'\n-- 312: prov'],
          '312_paus_lasordning', 'tobias.carneteg@gmail.com', 'zeus-drift-godkand-312-43599374521');
  -- En session utan markör.
  a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'ddl_vakt', 'signatur', 'ddl:session:242884:1794858274',
    'rubrik', 'Schemaändring utanför driftflödet', 'ansvarig', 'claude',
    'underlag', jsonb_build_object('app', 'mgmt-api', 'pid', 242884, 'marke', null, 'session', 'postgres', 'kommando', 'CREATE TABLE')));
  insert into zeus_ddl_logg (tid, roll, session_roll, app, kommando, objekt, utanfor_flodet, drift_marke, arende_id, pid)
  values ('2026-11-16 19:44:34.385124+00', 'postgres', 'postgres', 'mgmt-api', 'CREATE TABLE', array['zeus_sim.natt_ut'], true, null, a, 242884);
end $f$;
SQL
}
# Kör i databasen $1. Skriver en rad per kontroll: "repro <namn> ok" eller "repro <namn> FEL <detalj>".
repro() {
  fixtur "$1" >/dev/null
  $Q -At -d "$1" <<'SQL'
create temp table fore as select (select count(*) from zeus_agarbeslut) as fragor, (select count(*) from agent_tasks) as uppdrag;
-- Som pg_cron kör jobbet.
create temp table r1 as select set_config('request.jwt.claims', '', false) as c, zeus_vaktarende_svep() as r;
select 'repro merge_811_stangs ' || case when (select status from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:811') = 'stangd'
  and (select utfall from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:811')
      like 'Stängt med belägg (347, utan modell): PR #811 är mergad (merge-commit f1e2d3c4b5a69788796a5b4c3d2e1f0011223344, 2026-11-21T03:02:20Z)%gröna på merge-commiten%Fil i C-listan enligt mergevakten: ja; granskning enligt Cockpit: saknas%'
  then 'ok' else 'FEL ' || coalesce((select status || ' ' || coalesce(utfall, '') from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:811'), 'saknas') || ' ' || (select r::text from r1) end;
select 'repro merge_901_rod_kvar ' || case when (select status || coalesce(utfall, '') from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:901') = 'oppen'
  then 'ok' else 'FEL stängd' end;
select 'repro merge_955_kor_kvar ' || case when (select status || coalesce(utfall, '') from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:955') = 'oppen'
  then 'ok' else 'FEL stängd' end;
select 'repro push_kvar ' || case when (select status || coalesce(utfall, '') from zeus_arende where kalla = 'merge_vakt' and signatur like 'merge:push:%') = 'oppen'
  then 'ok' else 'FEL stängd' end;
select 'repro ddl_312_stangs ' || case when (select status from zeus_arende where kalla = 'ddl_vakt' and signatur = 'ddl:migration:312') = 'stangd'
  and (select utfall from zeus_arende where kalla = 'ddl_vakt' and signatur = 'ddl:migration:312')
      like 'Stängt med belägg (347, utan modell): migration 312 kördes av zeus-drift-godkand (run 43599374521). Alla 2 rader%312_paus_lasordning (version 20261114132225, nyckel zeus-drift-godkand-312-43599374521)%'
  then 'ok' else 'FEL ' || coalesce((select status || ' ' || coalesce(utfall, '') from zeus_arende where kalla = 'ddl_vakt' and signatur = 'ddl:migration:312'), 'saknas') end;
select 'repro ddl_utan_markor_kvar ' || case when exists (select 1 from zeus_arende where kalla = 'ddl_vakt' and signatur = 'ddl:session:242884:1794858274' and status = 'oppen')
  then 'ok' else 'FEL stängd' end;
select 'repro loggat_med_belagg ' || case when (select count(*) from agent_events where event_type = 'vaktarende_stangt') = 2
  and exists (select 1 from agent_events where event_type = 'vaktarende_stangt' and data ->> 'signatur' = 'merge:pr:811'
                and data #>> '{belagg,merge_ci}' = 'gron' and data #>> '{belagg,merge_sha}' = 'f1e2d3c4b5a69788796a5b4c3d2e1f0011223344'
                and data #> '{belagg,c_lista}' = 'true'::jsonb and data ->> 'orsak' = 'belägg i databasen (347)')
  and exists (select 1 from agent_events where event_type = 'vaktarende_stangt' and data ->> 'signatur' = 'ddl:migration:312'
                and data #>> '{belagg,post,name}' = '312_paus_lasordning' and data #>> '{belagg,run}' = '43599374521')
  and (select r from r1) @> '{"stangda": 2, "per_kalla": {"merge_vakt": 1, "ddl_vakt": 1}, "fel": 0, "tak_natt": false}'::jsonb
  and not exists (select 1 from agent_events where event_type = 'vaktarende_fel')
  then 'ok' else 'FEL ' || (select r::text from r1) end;
select 'repro veckovyn ' || case when (select count(*) from zeus_vaktarende_stangda_vecka) = 2
  and exists (select 1 from zeus_vaktarende_stangda_vecka where pr = 811 and kalla = 'merge_vakt' and c_listad and not granskning_fynd
                and stangd_at is not null and belagg ->> 'merge_sha' = 'f1e2d3c4b5a69788796a5b4c3d2e1f0011223344')
  and exists (select 1 from zeus_vaktarende_stangda_vecka where pr is null and kalla = 'ddl_vakt' and signatur = 'ddl:migration:312'
                and not c_listad and not granskning_fynd and belagg #>> '{post,name}' = '312_paus_lasordning')
  then 'ok' else 'FEL ' || coalesce((select string_agg(signatur || ' ' || c_listad || ' ' || granskning_fynd, '; ') from zeus_vaktarende_stangda_vecka), 'tom') end;
select 'repro inga_agarfragor ' || case when (select count(*) from zeus_agarbeslut) = (select fragor from fore)
  and (select count(*) from agent_tasks) = (select uppdrag from fore) then 'ok' else 'FEL nya frågor eller uppdrag' end;
-- Cockpit läser #955 igen: kontrollerna på merge-commiten är gröna (som zeus_cockpit_rapportera_272 skriver ärendet).
update zeus_arende set status = 'lost', stangd_at = now(), uppdaterad_at = now(), utfall = 'Merge verifierad.',
       underlag = underlag || '{"merge_ci": "gron", "resultat_verifierat": true, "grupp": "lost"}'::jsonb
 where kalla = 'cockpit_arbetslage' and signatur = 'pr:955';
create temp table r2 as select zeus_vaktarende_svep() as r;
create temp table r3 as select zeus_vaktarende_svep() as r;
select 'repro merge_955_stangs_nar_gron ' || case when (select status from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:955') = 'stangd'
  and (select r from r2) @> '{"stangda": 1}'::jsonb and (select r from r3) @> '{"stangda": 0, "fel": 0}'::jsonb
  and (select count(*) from zeus_arende where kalla in ('merge_vakt', 'ddl_vakt') and status = 'oppen'
         and signatur in ('merge:pr:901', 'merge:push:c3057234483e5a6b8570e3377340a7987c72a316', 'ddl:session:242884:1794858274')) = 3
  then 'ok' else 'FEL ' || (select r::text from r2) || ' ' || (select r::text from r3) end;
SQL
}
REPRO=10
kopia "$DB" "${DB}_r"
repro "${DB}_r" > "$TMP/repro.txt" 2>&1 || true
slang "${DB}_r"
cat "$TMP/repro.txt"
[ "$(grep -c '^repro .* ok$' "$TMP/repro.txt")" = "$REPRO" ] || fel "reproduktionen är inte grön"
# Före 347 (samma fixtur): det finns inget svep, och ärendena står öppna.
kopia "$BASE" "${DB}_f"
fixtur "${DB}_f" >/dev/null || fel "fixturen före 347"
[ "$($Q -At -d "${DB}_f" -c "select count(*) from zeus_arende where kalla in ('merge_vakt', 'ddl_vakt') and ansvarig = 'claude' and status = 'oppen'
     and signatur in ('merge:pr:811', 'merge:pr:901', 'merge:pr:955', 'merge:push:c3057234483e5a6b8570e3377340a7987c72a316', 'ddl:migration:312', 'ddl:session:242884:1794858274')")" = 6 ] || fel "fixturen före 347: sex öppna ärenden väntades"
[ "$($Q -At -d "${DB}_f" -c "select to_regprocedure('public.zeus_vaktarende_svep(integer)') is null")" = t ] || fel "mallen har redan svepet"
slang "${DB}_f"
echo "347: reproduktionen $REPRO/$REPRO (före 347 finns inget svep, och de sex ärendena står öppna)"

# ---------------------------------------------------------------- 3. mutationer
# Varje rad: namn och ersättning (gammal text -> ny text). Efterkontrollen tas bort, så att varianten installeras.
cat > "$TMP/mut.py" <<'PY'
import sys
src, dst, namn = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src, encoding="utf-8").read()
s = s[:s.index("-- ================================================================ efterkontroll")]
M = {
 "merge_utan_grona_kontroller": ("       or c.underlag ->> 'merge_ci' is distinct from 'gron'\n", ""),
 "merge_utan_verifierat": ("       or c.underlag -> 'resultat_verifierat' is distinct from 'true'::jsonb\n", ""),
 "merge_utan_kallor_ok": ("       or c.underlag -> 'kallor_ok' is distinct from 'true'::jsonb\n", ""),
 "merge_utan_mergad": ("       or c.underlag ->> 'pr_lage' is distinct from 'mergad'\n", ""),
 "merge_oppet_cockpitarende": ("    if c.id is null or c.status <> 'lost'\n", "    if c.id is null\n"),
 "merge_annan_sha": ("       or c.underlag ->> 'merge_sha' is distinct from a.head_sha\n", ""),
 "merge_utan_identitet": ("       or not coalesce(zeus_merge_identitet_277(c.underlag -> 'merge_identity', a.pr_nummer, a.head_sha), false) then", "       then"),
 "merge_lastid_ogiltig": ("    if v_las is null\n       or v_las < (c.underlag", "    if v_las < (c.underlag"),
 "merge_lasning_fore_mergen": ("       or v_las < (c.underlag #>> '{merge_identity,merged_at}')::timestamptz\n", ""),
 "merge_lasning_i_framtiden": ("       or v_las > now() then", "       then"),
 "merge_aldsta_lasningen": ("     order by x.uppdaterad_at desc, x.skapad_at desc, x.id limit 1;", "     order by x.uppdaterad_at, x.skapad_at, x.id limit 1;"),
 "merge_utan_rapport": ("    if m.id is null\n       or exists (select 1 from zeus_merge_rapport x", "    if exists (select 1 from zeus_merge_rapport x"),
 "merge_rapport_annan_sha": ("    if m.id is null\n       or exists (select 1 from zeus_merge_rapport x\n                   where x.arende_id = a.id and (x.sha <> a.head_sha or x.pr_nummer is distinct from a.pr_nummer)) then", "    if m.id is null then"),
 "ddl_en_rad_racker": ("    if v_rader < 1 or v_ratt <> v_rader then", "    if v_rader < 1 or v_ratt < 1 then"),
 "ddl_utan_rader": ("    if v_rader < 1 or v_ratt <> v_rader then", "    if v_ratt <> v_rader then"),
 "ddl_flera_poster": ("      select case when count(*) = 1 and bool_and(coalesce(k.ok, false)) then jsonb_agg(k.post) end", "      select case when count(*) >= 1 and bool_or(coalesce(k.ok, false)) then jsonb_agg(k.post) end"),
 "ddl_utan_nyckel": ("                          and not (s.idempotency_key = 'zeus-drift-godkand-' || $2 || '-' || substring(l.drift_marke from $3)\n                                   and s.version", "                          and not (s.version"),
 "ddl_utan_version": ("                                   and s.version = to_char(l.tid at time zone 'UTC', 'YYYYMMDDHH24MISS')\n", ""),
 "ddl_utan_markorrad": ("                                   and left(s.statements[1], length(format('select set_config(''zeus.drift_ja'', %L, true);', l.drift_marke) || E'\\n'))\n                                       = format('select set_config(''zeus.drift_ja'', %L, true);', l.drift_marke) || E'\\n')) as ok", "                                   )) as ok"),
 "ddl_utan_namn": ("                     s.name ~ ('^' || $2 || '_[a-z0-9_]+$') and array_length(s.statements, 1) = 1", "                     array_length(s.statements, 1) = 1"),
 "ddl_trots_314_nej": ("       or a.underlag ? 'kvitto_314' or to_regclass", "       or to_regclass"),
 "ddl_utan_markor_i_underlaget": ("    if coalesce(a.underlag ->> 'marke', '') !~ v_form or a.underlag ->> 'app' is distinct from 'mgmt-api'", "    if a.underlag ->> 'app' is distinct from 'mgmt-api'"),
 "ddl_annat_program": ("count(*) filter (where l.app = 'mgmt-api' and l.session_roll = 'postgres' and coalesce(l.drift_marke, '') ~ v_form),", "count(*) filter (where coalesce(l.drift_marke, '') ~ v_form),"),
 "svep_stanger_utan_belagg": ("      if b is null then\n        utan := utan + 1;\n        continue;\n      end if;", "      b := coalesce(b, jsonb_build_object('slag', 'merge_vakt', 'pr', 0, 'merge_sha', '-', 'merged_at', '-', 'cockpit_arende', '-', 'merge_rapport', 0));"),
 "svep_utan_nodstopp": ("  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then\n    return jsonb_build_object('nodstopp', true);", "  if false then\n    return jsonb_build_object('nodstopp', true);"),
 "svep_utan_rollkontroll": ("  if zeus_request_role() not in ('service_role', '') then\n    raise exception 'zeus_spärr: bara Zeus kör vaktärendesvepet';", "  if false then\n    raise exception 'zeus_spärr: bara Zeus kör vaktärendesvepet';"),
 "svep_tar_agarens": ("            where x.status = 'oppen' and x.ansvarig = 'claude' and x.kalla in ('merge_vakt', 'ddl_vakt')", "            where x.status = 'oppen' and x.kalla in ('merge_vakt', 'ddl_vakt')"),
 "svep_tar_pagaende": ("            where x.status = 'oppen' and x.ansvarig = 'claude' and x.kalla in ('merge_vakt', 'ddl_vakt')", "            where x.status in ('oppen', 'pagar') and x.ansvarig = 'claude' and x.kalla in ('merge_vakt', 'ddl_vakt')"),
 "svep_trots_utredning": ("    if exists (select 1 from zeus_utredning u where u.arende_id = r.id and u.status = 'pagar')\n       or exists", "    if exists"),
 "svep_utan_tak": ("      if stangda >= v_max then", "      if false then"),
 "svep_utan_logg": [("      values ('vaktarende_stangt', jsonb_build_object('arende', r.id, 'kalla', r.kalla, 'signatur', r.signatur,", "      select 'vaktarende_stangt', x from (select jsonb_build_object('arende', r.id, 'kalla', r.kalla, 'signatur', r.signatur,"),
                    ("                                                      'orsak', 'belägg i databasen (347)', 'belagg', b, 'vakt', 347));", "                                                      'orsak', 'belägg i databasen (347)', 'belagg', b, 'vakt', 347) as x) y where false;")],
 "svep_utan_utfall": ("      perform zeus_arende_uppdatera(r.id, 'stangd', v_utfall, 'Ingen åtgärd: stängt med belägg av vaktärendesvepet (347).');", "      perform zeus_arende_uppdatera(r.id, 'stangd', 'Stängt (347).', 'Ingen åtgärd: stängt med belägg av vaktärendesvepet (347).');"),
 "svep_for_service_role": ("revoke all on function public.zeus_vaktarende_svep(int) from public, anon, authenticated, service_role;", "revoke all on function public.zeus_vaktarende_svep(int) from public, anon, authenticated; grant execute on function public.zeus_vaktarende_svep(int) to service_role;"),
 "vy_utan_sju_dygn": (" where e.event_type = 'vaktarende_stangt' and e.created_at > now() - interval '7 days'\n", " where e.event_type = 'vaktarende_stangt'\n"),
 "vy_utan_c_listad": ("       coalesce(e.data #> '{belagg,c_lista}' = 'true'::jsonb, false) as c_listad,", "       false as c_listad,"),
 "vy_utan_granskningsfynd": ("       coalesce(e.data #>> '{belagg,granskning}' = 'fynd', false) as granskning_fynd,", "       false as granskning_fynd,"),
 "vy_for_inloggade": ("grant select on public.zeus_vaktarende_stangda_vecka to service_role;", "grant select on public.zeus_vaktarende_stangda_vecka to service_role, authenticated;"),
 "belagg_for_inloggade": ("revoke all on function public.zeus_vaktarende_belagg_347(uuid) from public, anon, authenticated, service_role;", "revoke all on function public.zeus_vaktarende_belagg_347(uuid) from public, anon, service_role; grant execute on function public.zeus_vaktarende_belagg_347(uuid) to authenticated;"),
}
par = M[namn] if isinstance(M[namn], list) else [M[namn]]
for gammal, ny in par:
    assert s.count(gammal) == 1, (namn, s.count(gammal))
    s = s.replace(gammal, ny)
open(dst, "w", encoding="utf-8").write(s)
PY
MUTATIONER="merge_utan_grona_kontroller merge_utan_verifierat merge_utan_kallor_ok merge_utan_mergad merge_oppet_cockpitarende merge_annan_sha merge_utan_identitet merge_lastid_ogiltig merge_lasning_fore_mergen merge_lasning_i_framtiden merge_aldsta_lasningen merge_utan_rapport merge_rapport_annan_sha ddl_en_rad_racker ddl_utan_rader ddl_flera_poster ddl_utan_nyckel ddl_utan_version ddl_utan_markorrad ddl_utan_namn ddl_trots_314_nej ddl_utan_markor_i_underlaget ddl_annat_program svep_stanger_utan_belagg svep_utan_nodstopp svep_utan_rollkontroll svep_tar_agarens svep_tar_pagaende svep_trots_utredning svep_utan_tak svep_utan_logg svep_utan_utfall svep_for_service_role belagg_for_inloggade vy_utan_sju_dygn vy_utan_c_listad vy_utan_granskningsfynd vy_for_inloggade"
fangade=0; alla=0
for m in $MUTATIONER; do
  alla=$((alla + 1))
  python3 "$TMP/mut.py" "$M347" "$TMP/mut.sql" "$m" || fel "mutationen $m kunde inte göras"
  kopia "$BASE" "${DB}_m"
  if ! mig "${DB}_m" "$TMP/mut.sql"; then
    echo "mutation $m: installerades inte ($(tail -1 "$TMP/mig.err"))"; slang "${DB}_m"; fel "mutationen $m ska gå att installera"
  fi
  st=$(sjalvtest "${DB}_m")
  roda=$($Q -At -d "${DB}_m" -c "select coalesce(string_agg(split_part(test, '.', 1), ',' order by split_part(test, '.', 1)::int), '-') from zeus_selftest_vaktarenden_347() where not ok" 2>/dev/null || echo fel)
  rp=$(repro "${DB}_m" 2>&1 | grep -c '^repro .* ok$' || true)
  slang "${DB}_m"
  if [ "$st" != "9/9" ] || [ "$rp" != "$REPRO" ]; then
    fangade=$((fangade + 1)); echo "mutation $m: fångas (självtestet $st, röda delar $roda, reproduktionen $rp/$REPRO)"
  else
    echo "mutation $m: FÅNGAS INTE (självtestet $st, reproduktionen $rp/$REPRO)"
  fi
done
echo "347: mutationer $fangade/$alla"
[ "$fangade" = "$alla" ] || fel "alla mutationer fångades inte"

# ---------------------------------------------------------------- 4. torrkörningens mönster
# Som zeus-drift-godkand:s torrkörning: 347 och självtestet två gånger i samma transaktion, som rullas tillbaka.
kopia "$BASE" "${DB}_torr"
t=$( { echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M347";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_vaktarenden_347();";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_vaktarenden_347();";
       echo 'rollback;'; } | $Q -At -d "${DB}_torr" -f - 2>&1 | grep '^torr:' | tr '\n' ' ')
[ "$t" = "torr:9/9 torr:9/9 " ] || fel "torrkörningens mönster: självtestet två gånger i samma transaktion gav $t"
[ "$(avtryck "${DB}_torr")" = "$fore" ] || fel "torrkörningen lämnade spår"
# Samma sak med fixturen på plats (driftens läge): också då 9/9 två gånger, och inget ärende stängs av provet.
fixtur "${DB}_torr" >/dev/null || fel "fixturen i torrkörningen"
t=$( { echo 'begin;'; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$M347";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_vaktarenden_347();";
       echo "select 'torr:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_vaktarenden_347();";
       echo 'rollback;'; } | $Q -At -d "${DB}_torr" -f - 2>&1 | grep '^torr:' | tr '\n' ' ')
[ "$t" = "torr:9/9 torr:9/9 " ] || fel "torrkörningen med driftens läge gav $t"
[ "$($Q -At -d "${DB}_torr" -c "select count(*) from zeus_arende where kalla in ('merge_vakt', 'ddl_vakt') and utfall like 'Stängt med belägg (347%'")" = 0 ] || fel "torrkörningen stängde ett ärende"
slang "${DB}_torr"
echo "347: torrkörningens mönster (347 och självtestet två gånger i en transaktion som rullas tillbaka) ger 9/9 och 9/9, också med driftens läge"

# ---------------------------------------------------------------- 5. ett låst ärende
kopia "$DB" "${DB}_las"
fixtur "${DB}_las" >/dev/null || fel "fixturen för det låsta ärendet"
L=$($Q -At -d "${DB}_las" -c "select id from zeus_arende where kalla = 'merge_vakt' and signatur = 'merge:pr:811'")
PGAPPNAME=prov347las psql -X -q -d "${DB}_las" -c "begin; select 1 from zeus_arende where id = '$L' for update; select pg_sleep(60); commit;" >/dev/null 2>&1 &
LPID=$!
i=0
until [ "$($Q -At -d "${DB}_las" -c "select count(*) from pg_stat_activity where application_name = 'prov347las' and wait_event = 'PgSleep'")" -gt 0 ]; do
  i=$((i + 1)); [ "$i" -le 100 ] || fel "låst ärende: låset togs inte inom 20 sekunder"; sleep 0.2
done
s1=$($Q -At -d "${DB}_las" -c "set lock_timeout = '1s'" -c "select set_config('request.jwt.claims', '', false)" -c "select zeus_vaktarende_svep() ->> 'stangda'" 2>&1 | tail -1) || s1="fel: $s1"
s2=$($Q -At -d "${DB}_las" -c "set lock_timeout = '1s'" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_vaktarenden_347()" 2>&1 | tail -1) || s2="fel: $s2"
# Avsluta låsets session på servern (att döda klienten släpper inte låset under pg_sleep).
$Q -At -d "${DB}_las" -c "select count(pg_terminate_backend(pid)) from pg_stat_activity where application_name = 'prov347las'" >/dev/null
wait "$LPID" 2>/dev/null || true
s3=$($Q -At -d "${DB}_las" -c "select status from zeus_arende where id = '$L'")
s4=$($Q -At -d "${DB}_las" -c "select set_config('request.jwt.claims', '', false)" -c "select zeus_vaktarende_svep() ->> 'stangda'" -c "select status from zeus_arende where id = '$L'" | tail -2 | tr '\n' ' ')
slang "${DB}_las"
[ "$s1" = 1 ] || fel "låst ärende: svepet med lock_timeout 1s skulle stänga bara migration 312 ($s1)"
[ "$s2" = "9/9" ] || fel "låst ärende: självtestet med lock_timeout 1s gav $s2"
[ "$s3" = oppen ] || fel "låst ärende: det låsta ärendet ändrades ($s3)"
[ "$s4" = "1 stangd " ] || fel "låst ärende: nästa svep tog inte ärendet ($s4)"
echo "347: ett låst ärende hoppas över (svepet och självtestet 9/9 med lock_timeout 1s), nästa svep tar det"

# ---------------------------------------------------------------- 6. nattpasset (322): sviten är med och grön
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_natt.command()') is not null")" = t ]; then
  kopia "$DB" "${DB}_natt"
  $Q -d "${DB}_natt" -c "alter database \"${DB}_natt\" set cron.use_background_workers = 'off'"
  cmd=$($Q -At -d "${DB}_natt" -c "select zeus_natt.command()")
  psql -X -q -d "${DB}_natt" -c "$cmd" >/dev/null 2>&1 || true
  n=$($Q -At -d "${DB}_natt" -c "select count(*) from zeus_natt.result r where r.funktion = 'zeus_selftest_vaktarenden_347' and r.status = 'passed' and r.ok = 9 and r.totalt = 9")
  slang "${DB}_natt"
  [ "$n" = 1 ] || fel "nattpasset: 347:s svit är inte med och grön ($n)"
  echo "347: nattpasset har sviten med och grön (9/9)"
else
  echo "347: mallen saknar 322 (zeus_natt); nattpasset prövas inte här"
fi

# ---------------------------------------------------------------- 7. återställningen
mig "$DB" "$A347" || fel "återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$fore" ] || fel "återställningen gav inte före-läget"
mig "$DB" "$A347" || fel "återställningen en andra gång"
[ "$(avtryck "$DB")" = "$fore" ] || fel "en andra återställning ändrade läget"
mig "$DB" "$M347" || fel "347 efter återställningen: $(tail -3 "$TMP/mig.err")"
[ "$(avtryck "$DB")" = "$efter" ] || fel "347 efter återställningen gav inte efter-läget"
[ "$(sjalvtest "$DB")" = "9/9" ] || fel "självtestet efter återställning och 347 igen: $(sjalvtest "$DB")"
echo "347: återställningen ger före-läget, en andra gång ändrar ingenting, 347 igen ger efter-läget och 9/9"
echo "prov 347: ok"
