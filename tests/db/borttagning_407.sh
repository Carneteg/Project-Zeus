#!/bin/sh
# 407: borttagningen av vakterna som bara öppnar ärenden och fasgrinden. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en
# egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 407, med 382, 384, 385, 386, 388, 395,
# 399, 400, 401, 403, 404, 405, 408, 409 och 410 sist som i drift; 383 och 391 är inte i drift och ingår inte) och lägger sedan pg_cron:s
# cron.job som i pg_cron 1.6 (unikt på namn och roll; schedule gör upsert, unschedule på id eller namn) med driftens 37
# jobb utom zeus-sjalvtester, med samma id, namn, schema och kommando som i drift 2026-12-05.
# 1. Före 407 går fasgrinden att nå från pg_cron. 407 installeras; självtestet 9/9; 37 jobb blir 35; en andra
#    installation stoppas (redan installerad).
# 2. Kontrollen överst: ett ändrat jobbkommando och en ändrad funktion stoppar med "; ingenting ändrat", och inget
#    ändras. En bas utan pg_cron (cron.job saknas, som i CI:s stubbar och scripts/g0_mandat.sh) installerar utan
#    cron-ändringar: en notice, självtestet 9/9, samma schemaändring som med pg_cron, och återställningen ger före-lägets
#    schema.
# 3. Beteendet (tests/db/borttagning_407.sql, en transaktion som rullas tillbaka), 11 prov: jobben, att fasgrinden och
#    vakterna inte går att nå från pg_cron i något led, nödstoppet, att reservationerna släpps och beslutskön städas som
#    förut, inga nya ärenden, frågor eller fasbyten, 262:s omskrivna prov 17 (grönt nu, rött om vakten eller fasgrinden
#    åter schemaläggs) och att funktionerna finns kvar.
# 4. Inga självtester som var gröna före 407 blir röda, och självtestet lämnar inga rader.
# 5. Återställningen ger exakt före-lägets schema och samma jobb (namn, schema, kommando, ägare, påslagna); en andra
#    återställning går; 407 igen ger 9/9.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '407 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_borttagning407_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M407="$REPO/supabase/migrations/407_borttagning_vakter.sql"
A407="$REPO/supabase/rollback/407_borttagning_vakter.sql"
TMP=$(mktemp -d)
cleanup() {
  for d in "$DB" "${DB}_k1" "${DB}_k2" "${DB}_k3"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "407 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_borttagning_407' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
jobb() {
  if [ "$($Q -At -d "$1" -c "select to_regclass('cron.job') is null")" = t ]; then echo 'utan cron.job'; return; fi
  $Q -At -d "$1" -c "select string_agg(jobname || '=' || schedule || '=' || command || '=' || username || '=' || active, ' | ' order by jobname) from cron.job"
}
rader() {
  $Q -At -d "$1" -c "select (select count(*) from zeus_arende) || ':' || (select count(*) from zeus_agarbeslut)
    || ':' || (select count(*) from zeus_vaxel_log) || ':' || (select count(*) from zeus_sjalvandring)
    || ':' || (select count(*) from agent_events) || ':' || (select count(*) from board_phase_log)
    || ':' || (select count(*) from board_projects) || ':' || (select count(*) from zeus_beteendevakt_logg)
    || ':' || (select count(*) from zeus_halsa_logg) || ':' || (select count(*) from cron.job)"
}
# Går fasgrinden (zeus_steg_auto) att nå från ett påslaget cron-jobb, i något led?
nar_fasen() {
  $Q -At -d "$1" -c "with recursive n(namn) as (
      select distinct m[1] collate \"C\" from cron.job j, regexp_matches(j.command, '\\m(zeus_[a-z0-9_]+)\\s*\\(', 'g') m where j.active
      union
      select m[1] collate \"C\" from n join pg_proc p on p.proname = n.namn and p.pronamespace = 'public'::regnamespace,
                       regexp_matches(p.prosrc, '\\m(zeus_[a-z0-9_]+)\\s*\\(', 'g') m)
    select exists (select 1 from n where namn = 'zeus_steg_auto')"
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 407): print(f or '-')") >"$TMP/ordning"
for n in 230 262 264 306 341 344 357 382 384 385 386 388 389 390 395 399 400 401 403 404; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/395_*|*/396_*|*/399_*|*/400_*|*/401_*|*/402_*|*/403_*|*/404_*|*/405_*|*/406_*|*/407_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv 410_projektledare_fore_plan; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
# pg_cron som i drift (1.6): cron.job, schedule med upsert på namn och roll, unschedule på id och på namn.
$Q -d "$DB" >/dev/null <<'SQL'
create table cron.job (jobid bigint generated always as identity primary key, schedule text not null, command text not null,
  nodename text not null default 'localhost', nodeport int not null default 5432, database text not null default current_database(),
  username text not null default current_user, active boolean not null default true, jobname text, unique (jobname, username));
drop function if exists cron.schedule(text, text, text);
create function cron.schedule(job_name text, schedule text, command text) returns bigint language sql as $f$
  insert into cron.job (jobname, schedule, command) values (job_name, schedule, command)
  on conflict (jobname, username) do update set schedule = excluded.schedule, command = excluded.command returning jobid $f$;
create function cron.unschedule(job_id bigint) returns boolean language plpgsql as $f$
begin
  delete from cron.job where jobid = job_id;
  if not found then raise exception 'could not find valid entry for job %', job_id; end if;
  return true;
end $f$;
create function cron.unschedule(job_name text) returns boolean language plpgsql as $f$
begin
  delete from cron.job where jobname = job_name and username = current_user;
  if not found then raise exception 'could not find valid entry for job %', job_name; end if;
  return true;
end $f$;
insert into cron.job (jobid, jobname, schedule, command) overriding system value values
  (1, 'zeus-dispatch-schedules', '*/15 * * * *', 'select public.dispatch_due_schedules()'),
  (4, 'zeus-stoppforslag', '30 2 * * *', 'select zeus_stoppforslag()'),
  (5, 'zeus-leveransrapport', '0 17 * * 0', 'select zeus_leveransrapport_veckan()'),
  (6, 'zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()'),
  (7, 'zeus-projektrapport', '30 17 * * 0', 'select zeus_projektrapport_veckan()'),
  (9, 'zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch() where zeus_projekt_exekverare_finns_364()'),
  (11, 'zeus-larande', '20 3 * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_larande_sammanstall()'),
  (15, 'zeus-moln-svep', '* * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_moln_svep()'),
  (17, 'zeus-byggplan-planera', '17 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_byggplan_planera()'),
  (19, 'zeus-byggorder-omval', '47 * * * *', 'select zeus_byggorder_omval()'),
  (20, 'zeus-stoppvakt', '*/10 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_stoppvakt()'),
  (22, 'zeus-start-reserv', '*/10 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_start_reserv()'),
  (23, 'zeus-parallelbygge-fyll', '* * * * *', 'select zeus_parallelbygge_fyll()'),
  (25, 'zeus-merge-vakt', '*/10 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_merge_vakt()'),
  (28, 'zeus-exekverare-prov', '*/10 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_exekverare_prova()'),
  (29, 'zeus-fasgrind-svep', '41 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()'),
  (33, 'zeus-miljo-omforsok', '7,17,27,37,47,57 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_miljo_omforsok_svep()'),
  (35, 'zeus-kallatkomst-svep', '23 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_kallatkomst_svep()'),
  (37, 'zeus-takt-larm', '*/10 * * * *', 'select zeus_takt_larm()'),
  (39, 'zeus-projektforstaelse', '41 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_projektforstaelse_svep()'),
  (43, 'zeus-modellanslutning-aterprov', '* * * * *', 'select public.zeus_modellanslutning_koa()'),
  (45, 'zeus-kvitto-startvag-287', '*/15 * * * *', 'select public.zeus_kvitto_startvag_schemalagd_295()'),
  (49, 'zeus-underlag-larm', '23 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_underlag_larm_306()'),
  (59, 'zeus-kvitto-startvag-skriva-335', '41 * * * *', 'select public.zeus_kvitto_startvag_skriva_335()'),
  (64, 'zeus-halsa-svep', '53 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_halsa_kor()'),
  (66, 'zeus-vaktarende-svep', '49 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_vaktarende_svep()'),
  (69, 'zeus-rokprov-start', '20 0 * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_rokprov_starta()'),
  (70, 'zeus-rokprov-svep', '*/5 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_rokprov_svep()'),
  (72, 'zeus-styrstopp-svep', '29 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_styrstopp_svep_384()'),
  (74, 'zeus-projektledare-verkstall-390', '4-59/5 * * * *', 'select public.zeus_projektledare_svep_390()'),
  (76, 'zeus-baslinje-omforsok', '53 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_baslinje_omforsok_svep_386()'),
  (78, 'zeus-avstamning-baslinje-399', '23 * * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_avstamning_baslinje_svep_399()'),
  (81, 'zeus-leveranskvitto-400', '11,31,51 0,3-23 * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_leveranskvitto_svep_400()'),
  (82, 'zeus-budget-400', '2,22,42 0,3-23 * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_budget_svep_400()'),
  (84, 'zeus-projektpuls', '13 0,3-23 * * *', 'select set_config(''request.jwt.claims'', '''', false); select zeus_projektpuls_401()'),
  (86, 'zeus-agarko-svep', '23 0,3-23 * * *', 'select zeus_agarko_svep_404()'),
  (88, 'zeus-infra-start-405', '*/5 * * * *', 'select public.zeus_infra_start_405(''cron'')');
select setval(pg_get_serial_sequence('cron.job', 'jobid'), 88);
SQL
echo "407: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, $($Q -At -d "$DB" -c 'select count(*) from cron.job') cron-jobb)"
schema "$DB" >"$TMP/fore.sql"
J0=$(jobb "$DB")
GRONA_FORE=$(grona "$DB")
for k in k1 k2 k3; do $Q -d postgres -c "create database \"${DB}_$k\" template \"$DB\""; done

# ---------------------------------------------------------------- 1. installation
test "$(nar_fasen "$DB")" = t || fel 'före 407 gick fasgrinden inte att nå från pg_cron (provet prövar inget)'
inst "$DB" "$M407" '407 gick inte att installera'
schema "$DB" >"$TMP/efter407.sql"
r=$(svit "$DB" zeus_selftest_borttagning_407)
test "$r" = 9/9 || { $Q -d "$DB" -c "select * from zeus_selftest_borttagning_407() where ok is not true" >&2; fel "självtestet: $r"; }
test "$($Q -At -d "$DB" -c 'select count(*) from cron.job')" = 35 || fel 'antalet cron-jobb efter 407 är inte 35 (37 - 4 + 2)'
test "$(nar_fasen "$DB")" = f || fel 'efter 407 går fasgrinden fortfarande att nå från pg_cron'
if $Q -1 -d "$DB" -f "$M407" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '407: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '407 OK: installerad, självtestet 9/9, 37 cron-jobb blev 35, fasgrinden nås inte från pg_cron, en andra installation stoppas'

# ---------------------------------------------------------------- 2. kontrollen överst
stopp() {  # $1 databas, $2 förväntad text i felet
  s0=$(schema "$1"); j0=$(jobb "$1")
  if PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$M407" >"$TMP/stopp" 2>&1; then fel "407 gick igenom: $2"; fi
  grep -q "$2" "$TMP/stopp" || { cat "$TMP/stopp" >&2; fel "fel orsak, väntat: $2"; }
  grep -q 'ingenting ändrat' "$TMP/stopp" || fel "stoppet säger inte 'ingenting ändrat': $2"
  test "$(schema "$1")" = "$s0" && test "$(jobb "$1")" = "$j0" || fel "något ändrades vid stoppet: $2"
}
$Q -d "${DB}_k1" -c "update cron.job set command = 'select zeus_takt_larm(); select 1' where jobname = 'zeus-takt-larm'"
stopp "${DB}_k1" '407: cron-jobbet zeus-takt-larm är inte påslaget med väntat schema, kommando och ägare'
$Q -d "${DB}_k2" -c "create or replace function public.zeus_fasgrind_svep() returns integer language sql as 'select 0'"
stopp "${DB}_k2" '407: public.zeus_fasgrind_svep() har ändrats sedan kartläggningen'
echo '407 OK: kontrollen överst stoppar vid ändrat jobb och ändrad funktion, och inget ändras'
# Utan pg_cron: cron.job och stubbens schedule/unschedule bort, som i basen före stubben.
$Q -d "${DB}_k3" -c "drop table cron.job" -c "drop function cron.unschedule(bigint)" -c "drop function cron.unschedule(text)"
schema "${DB}_k3" >"$TMP/k3_fore.sql"
PGOPTIONS="-c client_min_messages=notice" $Q -1 -d "${DB}_k3" -f "$M407" >"$TMP/k3" 2>&1 || { cat "$TMP/k3" >&2; fel '407 gick inte att installera utan pg_cron'; }
grep -q '407: ingen pg_cron i den här databasen' "$TMP/k3" || { cat "$TMP/k3" >&2; fel 'ingen notice utan pg_cron'; }
test "$($Q -At -d "${DB}_k3" -c "select to_regclass('cron.job') is null")" = t || fel 'en cron.job uppstod utan pg_cron'
r=$(svit "${DB}_k3" zeus_selftest_borttagning_407); test "$r" = 9/9 || { $Q -d "${DB}_k3" -c "select * from zeus_selftest_borttagning_407() where ok is not true" >&2; fel "självtestet utan pg_cron: $r"; }
test "$($Q -At -d "${DB}_k3" -c "select count(*) from zeus_selftest_borttagning_407() where detalj like 'ingen pg_cron%'")" = 3 \
  || fel 'utan pg_cron ska jobbproven 1, 3 och 5 ange orsaken'
schema "${DB}_k3" >"$TMP/k3_efter.sql"
inst "${DB}_k3" "$A407" 'återställningen gick inte utan pg_cron'
schema "${DB}_k3" >"$TMP/k3_ater.sql"
diff -q "$TMP/k3_fore.sql" "$TMP/k3_ater.sql" >/dev/null || { diff "$TMP/k3_fore.sql" "$TMP/k3_ater.sql" | head -20 >&2; fel 'återställningen utan pg_cron gav inte före-lägets schema'; }
# Samma schemaändring med och utan pg_cron: 262:s och 388:s självtester och 407:s självtest.
diff "$TMP/fore.sql" "$TMP/efter407.sql" | grep '^[<>]' >"$TMP/andring_cron" || true
diff "$TMP/k3_fore.sql" "$TMP/k3_efter.sql" | grep '^[<>]' >"$TMP/andring_utan" || true
cmp -s "$TMP/andring_cron" "$TMP/andring_utan" || { diff "$TMP/andring_cron" "$TMP/andring_utan" | head -20 >&2; fel 'schemaändringen utan pg_cron skiljer sig från den med pg_cron'; }
echo '407 OK: utan pg_cron installeras 407 utan cron-ändringar (notice, självtestet 9/9) och återställs till före-lägets schema'

# ---------------------------------------------------------------- 3. beteendet
R0=$(rader "$DB")
PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$DIR/borttagning_407.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -cE '^ +[0-9]+ \| .* \| t$' "$TMP/prov")" = 11 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 11/11'; }
test "$(rader "$DB")" = "$R0" || fel 'beteendeprovet lämnade rader kvar'
echo '407 OK: beteendet 11/11 (jobben, fasgrinden och vakterna nås inte, nödstoppet, reservationerna och beslutskön som förut, 262:s prov 17)'

# ---------------------------------------------------------------- 4. inga gröna sviter blir röda, inga rader kvar
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 407 och är $r efter"
done
R1=$(rader "$DB")
svit "$DB" zeus_selftest_borttagning_407 >/dev/null
test "$(rader "$DB")" = "$R1" || fel 'självtestet lämnade rader kvar'
echo "407 OK: inga självtester som var gröna före blev röda ($(echo $GRONA_FORE | wc -w) gröna), och självtestet lämnar inga rader"

# ---------------------------------------------------------------- 5. återställningen
inst "$DB" "$A407" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$(jobb "$DB")" = "$J0" || fel 'återställningen gav inte före-lägets cron-jobb'
inst "$DB" "$A407" 'en andra återställning gick inte'
test "$(jobb "$DB")" = "$J0" || fel 'den andra återställningen ändrade cron-jobben'
inst "$DB" "$M407" '407 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_borttagning_407); test "$r" = 9/9 || fel "självtestet efter ny installation: $r"
echo '407 OK: återställningen ger före-lägets schema och cron-jobb, kan köras igen, och 407 igen ger 9/9'
