#!/bin/sh
# 455: ägarläget (420) inom API:ts tidsgräns. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop
# utåt. $1 kedjans databas: bara namnet används som prefix. Kedjan saknar 341:s zeus_halsa och 420, så provet bygger
# samma driftlika bas som 420:s prov (tests/db/agarlage_420.sh) med 420 installerad, och lägger till cron.job och
# cron.job_run_details (stubben har bara schemat) med syntetiska körningar. ZEUS_455_BAS (bara lokalt): en redan byggd
# driftlik bas (zeus_selftest_*) med 420 kopieras.
# 1. 455 installeras; självtestet 3/3 och 420:s 5/5 utan kvarlämnade rader; en andra installation stoppas; utan
#    pg_cron:s tabeller (som i kedjan och G0) går installationen igenom med 3/3.
# 2. Samma svar: zeus_agarlage() som ägaren är lika före och efter 455 (utom genererad_at), och 420:s beteendeprov
#    (tests/db/agarlage_420.sql) är 7/7 efter 455. zeus_halsa är lika före och efter.
# 3. Återställningen ger exakt 420-lägets schema, en andra återställning går, och 455 igen ger 3/3.
# 4. Mutationsprov: tre ändringar i 455 (status utan filter, äldsta körningen i stället för senaste, en läsning av hälsan
#    som inte byts) fäller självtestet eller installationen.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '455 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_agarlage455_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M420="$REPO/supabase/migrations/420_agarlage_en_sanning.sql"
M455="$REPO/supabase/migrations/455_agarlage_inom_tidsgransen.sql"
A455="$REPO/supabase/rollback/455_agarlage_inom_tidsgransen.sql"
P420="$DIR/agarlage_420.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" ${DB}_m1 ${DB}_m2 ${DB}_m3 $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "455 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from zeus_agarbeslut) || ':' || (select count(*) from zeus_arende) || ':'
  || (select count(*) from zeus_arbetslage) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from cron.job_run_details)
  || ':' || (select count(*) from zeus_installningar)"; }
# Ägarens svar i en transaktion som rullas tillbaka: transaktionens nu() byts mot en fast text (hälsan och källan stämplar
# med nu()), och ddl-vaktens ärenden räknas inte (varje installation i provet ger ett nytt ärende "Schemaändring utanför
# driftflödet").
# Ägarens inloggning tas ur 420:s beteendeprov, så att adressen inte står i ännu en fil.
AGARE_CLAIMS=$(grep -o "set_config('request.jwt.claims', '{\"role\":\"authenticated\",\"email\":\"[^\"]*\"}'" "$P420" | tail -1 | sed "s/^set_config('request.jwt.claims', '//; s/'\$//")
agarsvar() { printf '%s\n' 'begin;' 'delete from zeus_arende where kalla = '"'ddl_vakt'"';' \
  "select set_config('request.jwt.claims', '$AGARE_CLAIMS', true) \\g /dev/null" \
  "select md5(replace((zeus_agarlage() - 'genererad_at')::text, to_jsonb(now())::text, '\"nu\"'));" 'rollback;' \
  | PGOPTIONS="-c client_min_messages=warning" $Q -At -d "$1"; }
halsa() { $Q -At -d "$1" -c "select md5(replace(coalesce(jsonb_agg(to_jsonb(h) order by h.ordning, h.regel)::text, ''), to_jsonb(now())::text, '\"nu\"')) from zeus_halsa h"; }
beteende() { PGOPTIONS="-c client_min_messages=notice" $Q -d "$1" -f "$P420" >"$2" 2>&1; }

for f in "$M420" "$M455" "$A455" "$P420"; do [ -f "$f" ] || fel "saknas: $f"; done
# ---------------------------------------------------------------- driftlik bas med 420 (som 420:s prov)
MALL="${DB}_bas"
if [ -n "${ZEUS_455_BAS:-}" ]; then
  case "$ZEUS_455_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_455_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_455_BAS" "$MALL"
  echo "455: driftlik bas kopierad från $ZEUS_455_BAS"
else
  $Q -d postgres -c "create database \"$MALL\""; KOPIOR="$KOPIOR $MALL"
  $Q -d "$MALL" -f "$DIR/supabase_stubs.sql" >/dev/null
  (cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 418): print(f or '-')") >"$TMP/ordning"
  mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
  while read -r f; do
    case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*|*/41[0-9]_*|*/42[0-9]_*) continue ;; esac
    if [ "$f" = - ]; then
      $Q -d "$MALL" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
      continue
    fi
    mig "$MALL" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
  done <"$TMP/ordning"
  for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
           388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
           403_tekniska_kort_auto 404_agarko_sparr 405_infra_start 408_ett_agarkort 409_planstopp_reserv \
           410_projektledare_fore_plan 418_plan_sparr 420_agarlage_en_sanning; do
    mig "$MALL" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
  done
  echo "455: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, och 382–420 i driftens ordning)"
  # pg_cron:s två tabeller (stubben har bara schemat) med syntetiska körningar: ett jobb med lyckade körningar och ett
  # senare fel, ett jobb med bara fel, ett jobb utan körningar, ett avstängt jobb, och en körning efter provets nu.
  # 9541:s senaste lyckade körning ligger 30 min bak (gränsen för */5 är 10 min), så hjärtslaget är rött oavsett
  # hur lång tid provet tar. Med 10 min bak låg den 2 s från gränsen och hälsan bytte svar mellan före och efter.
  $Q -d "$MALL" <<'SQL'
create table if not exists cron.job (jobid bigserial primary key, schedule text not null, command text not null default '',
  nodename text not null default 'localhost', nodeport int not null default 5432, database text not null default 'postgres',
  username text not null default 'postgres', active boolean not null default true, jobname text);
create table if not exists cron.job_run_details (jobid bigint, runid bigserial primary key, job_pid int, database text,
  username text, command text, status text, return_message text, start_time timestamptz, end_time timestamptz);
insert into cron.job (jobid, schedule, jobname, active) values
  (9541, '*/5 * * * *', 'prov455-lyckad-sedan-fel', true), (9542, '*/10 * * * *', 'prov455-bara-fel', true),
  (9543, '0 3 * * *', 'prov455-aldrig', true), (9544, '*/5 * * * *', 'prov455-av', false);
insert into cron.job_run_details (jobid, status, start_time, end_time)
select 9541, 'succeeded', now() - make_interval(mins => 5 * g), now() - make_interval(mins => 5 * g) + interval '2 seconds'
  from generate_series(6, 400) g
union all select 9541, 'failed', now() - interval '5 minutes', now() - interval '5 minutes' + interval '1 second'
union all select 9541, 'running', now() + interval '1 hour', null
union all select 9542, 'failed', now() - make_interval(mins => 10 * g), null from generate_series(1, 50) g
union all select 9544, 'succeeded', now() - interval '3 days', now() - interval '3 days' + interval '1 second';
SQL
fi
BASE="$MALL"
kopia "$BASE" "$DB"
test "$(svit "$DB" zeus_selftest_agarlage_420)" = 5/5 || fel "420:s självtest i basen: $(svit "$DB" zeus_selftest_agarlage_420)"
schema "$DB" >"$TMP/fore.sql"
FORE_SVAR=$(agarsvar "$DB")
FORE_HALSA=$(halsa "$DB")
test -n "$FORE_SVAR" || fel 'ägarläget gick inte att läsa i basen'

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M455" '455 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_agarlage_tid_455)
test "$r" = 3/3 || { $Q -d "$DB" -c "select * from zeus_selftest_agarlage_tid_455()" >&2; fel "självtestet: $r"; }
test "$(svit "$DB" zeus_selftest_agarlage_420)" = 5/5 || fel "420:s självtest efter 455: $(svit "$DB" zeus_selftest_agarlage_420)"
test "$(rader "$DB")" = "$FORE" || fel 'självtestet lämnade rader kvar'
if $Q -1 -d "$DB" -f "$M455" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '455: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '455 OK: installerad, självtestet 3/3 och 420:s 5/5 utan kvarlämnade rader, en andra installation stoppas'
# Utan pg_cron:s tabeller (som kedjans och G0:s provbaser med stubbar) går installationen igenom med 3/3.
kopia "$BASE" "${DB}_m1"
$Q -d "${DB}_m1" -c "drop table cron.job_run_details; drop table cron.job"
inst "${DB}_m1" "$M455" '455 gick inte att installera utan pg_cron:s tabeller'
test "$(svit "${DB}_m1" zeus_selftest_agarlage_tid_455)" = 3/3 || fel "självtestet utan pg_cron:s tabeller: $(svit "${DB}_m1" zeus_selftest_agarlage_tid_455)"
dropdb --if-exists -- "${DB}_m1" >/dev/null 2>&1 || true
echo '455 OK: utan pg_cron:s tabeller installeras 455 med 3/3 (jämförelsen kräver tabellerna, källkontrollen görs ändå)'

# ---------------------------------------------------------------- 2. samma svar
test "$(agarsvar "$DB")" = "$FORE_SVAR" || fel 'ägarläget svarar annorlunda efter 455'
test "$(halsa "$DB")" = "$FORE_HALSA" || fel 'hälsan svarar annorlunda efter 455'
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel '420:s beteendeprov föll efter 455'; }
test "$(grep -c '420 OK:' "$TMP/prov" || true)" = 7 || { cat "$TMP/prov" >&2; fel '420:s beteendeprov gav inte 7/7 efter 455'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo '455 OK: ägarläget och hälsan svarar likadant före och efter, 420:s beteende 7/7'

# ---------------------------------------------------------------- 3. återställningen
inst "$DB" "$A455" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -u "$TMP/fore.sql" "$TMP/efter.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte 420-lägets schema'; }
inst "$DB" "$A455" 'en andra återställning gick inte'
inst "$DB" "$M455" '455 gick inte att installera igen'
test "$(svit "$DB" zeus_selftest_agarlage_tid_455)" = 3/3 || fel "självtestet efter ny installation: $(svit "$DB" zeus_selftest_agarlage_tid_455)"
echo '455 OK: återställningen ger 420-lägets schema, en andra återställning går, 455 igen ger 3/3'

# ---------------------------------------------------------------- 4. mutationer
mutera() {  # nummer, gammal text, ny text
  m_db="${DB}_m$1"
  python3 - "$M455" "$TMP/m$1.sql" "$2" "$3" <<'PY'
import sys
src, ut, gammal, ny = sys.argv[1:5]
t = open(src, encoding="utf-8").read()
assert t.count(gammal) >= 1, gammal
open(ut, "w", encoding="utf-8").write(t.replace(gammal, ny))
PY
  kopia "$BASE" "$m_db"
  if PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$m_db" -f "$TMP/m$1.sql" >"$TMP/m$1.inst" 2>&1; then
    fel "mutation $1 fälls inte"
  fi
  grep -q 'zeus_spärr: 455' "$TMP/m$1.inst" || { cat "$TMP/m$1.inst" >&2; fel "mutation $1 föll av fel orsak"; }
  dropdb --if-exists -- "$m_db" >/dev/null 2>&1 || true
  echo "455 OK: mutation $1 fälls"
}
mutera 1 "                 where d.status = 'succeeded' and d.start_time <= \$1 group by d.jobid)," \
         "                 where d.start_time <= \$1 group by d.jobid),"
mutera 2 "order by d.jobid, d.start_time desc)" "order by d.jobid, d.start_time)"
mutera 3 "  g1 constant text := 'from zeus_halsa h';" "  g1 constant text := 'from zeus_halsa hh';"
echo '455 OK: tre mutationer fälls'
