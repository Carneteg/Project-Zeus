#!/bin/sh
# Granskningen av #546 (P2, ordningen 228/230): 230 kräver slugen project-zeus i zeus_ar_egen_cell, så 230 måste
# själv installera slugspärren. Provet bygger kedjan utan 228 och 230 (226 -> 227 -> 229), kör 230 före 228 och
# prövar att omdöpningen av cellprojektet nekas, att 228 efteråt går in och att båda självtesten är gröna. Det
# prövar också installationskontrollen överst i båda: pekar Zeus egen cell på ett projekt utan slugen avbryts
# migrationen innan något ändras. Mutationsprov: varje del tas bort i en kopia av migrationen och ska fångas.
set -eu

DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations"
BAS=${ZEUS_TEST_DB:-zeus_selftest}_o228
Q="psql -v ON_ERROR_STOP=1 -q -X"
PGOPTIONS="${PGOPTIONS:-} -c client_min_messages=warning"; export PGOPTIONS
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

$Q -d postgres -c "drop database if exists $BAS" -c "create database $BAS"
$Q -d postgres -c "do \$\$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end \$\$"
$Q -d "$BAS" -f "$DIR/supabase_stubs.sql"

pg_cron_stubb() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$1"; }
applicera() { pg_cron_stubb "$2" | $Q -d "$1" -f - >/dev/null; }

# Samma uppskjutna ordning som selftest.sh, men utan 228, 230 och allt efter 230.
uppskjutna=""
for f in "$M"/[0-9][0-9][0-9]_*.sql; do
  nr=$(basename "$f" | cut -c1-3)
  if [ "$nr" = 228 ] || [ "$nr" -ge 230 ]; then continue; fi
  efter=$(sed -n '1s/^-- körs efter: \([0-9][0-9][0-9]\)$/\1/p' "$f")
  if [ -n "$efter" ]; then uppskjutna="$uppskjutna $efter:$f"; continue; fi
  applicera "$BAS" "$f"
  kvar=""
  for u in $uppskjutna; do
    if [ "${u%%:*}" = "$nr" ]; then applicera "$BAS" "${u#*:}"; else kvar="$kvar $u"; fi
  done
  uppskjutna=$kvar
done
if [ -n "$uppskjutna" ]; then echo "ordning 228/230: migrationen som ska köras efter saknas:$uppskjutna" >&2; exit 1; fi

# Mutationerna: varje del tas bort i en kopia.
pg_cron_stubb "$M/230_nasta_steg.sql" >"$T/230.sql"
pg_cron_stubb "$M/228_personuppgifter_nya_leverantorer.sql" >"$T/228.sql"
sed '/^create or replace function zeus_board_projects_cell_slug_guard()$/,/^  for each row execute function zeus_board_projects_cell_slug_guard();$/d' \
  "$T/230.sql" >"$T/230_utan_sparr.sql"
sed '/^drop trigger if exists zeus_board_projects_cell_slug_guard on board_projects;$/,/^  for each row execute function zeus_board_projects_cell_slug_guard();$/d' \
  "$T/230.sql" >"$T/230_utan_trigger.sql"
sed '/^  if exists (select 1 from zeus_projekt_infra i$/,/^  end if;$/d' "$T/230.sql" >"$T/230_utan_kontroll.sql"
sed '/^revoke truncate on board_projects, agent_tasks from anon, authenticated, service_role;/d' "$T/230.sql" >"$T/230_utan_truncate.sql"
sed '/^  if exists (select 1 from zeus_projekt_infra i$/,/^  end if;$/d' "$T/228.sql" >"$T/228_utan_kontroll.sql"
for f in 230_utan_sparr 230_utan_trigger 230_utan_kontroll 230_utan_truncate 228_utan_kontroll; do
  if cmp -s "$T/${f%%_*}.sql" "$T/$f.sql"; then echo "ordning 228/230: mutationen $f ändrade inget" >&2; exit 1; fi
done

n=0; ok=0; fel=0
ny() { n=$((n + 1)); D="${BAS}_$n"; $Q -d postgres -c "drop database if exists $D" -c "create database $D template $BAS"; }
sql() { psql -X -A -t -q -d "$D" -c "$1"; }
# Försöker döpa om cellprojektet; skriver nekad eller godtogs.
dop_om() {
  if out=$(psql -X -q -v ON_ERROR_STOP=1 -d "$D" -c "update board_projects set slug = 'kundprojekt' where slug = 'project-zeus'" 2>&1); then
    echo godtogs
  else
    case "$out" in *"zeus_spärr: slugen för Zeus egen cell (project-zeus) ändras aldrig"*) echo nekad ;; *) echo "fel: $out" ;; esac
  fi
}
prov() { if [ "$2" = "$3" ]; then ok=$((ok + 1)); echo "  ok: $1"; else fel=1; echo "  FEL: $1 (väntat $3, fick $2)" >&2; fi; }
# mutation namn utfall väntat_med_mutationen: mutationen fångas bara om provet ger just det utfall som mutationen
# orsakar (inte ett annat fel).
mutation() { if [ "$2" = "$3" ]; then ok=$((ok + 1)); echo "  mutationen $1 fångas av provet ($2)"; else echo "  FEL: mutationen $1 gav $2, väntat $3" >&2; fel=1; fi; }
gron() { sql "select count(*) filter (where ok is not true) = 0 and count(*) > 0 from $1()"; }

echo "ordning 228/230: 230 före 228"
# 1. 230 utan 228: omdöpning och borttagning nekas, truncate är borttaget, 230:s självtest grönt.
ny
applicera "$D" "$T/230.sql"
prov "zeus_ar_egen_cell känner igen cellen" "$(sql "select zeus_ar_egen_cell((select project_id from zeus_projekt_infra where sjalv))")" t
prov "omdöpningen nekas utan 228" "$(dop_om)" nekad
prov "borttagningen nekas utan 228" "$(psql -X -q -d "$D" -c "delete from board_projects where slug = 'project-zeus'" 2>&1 | grep -c 'tas aldrig bort' || true)" 1
truncate_kvar="select bool_or(has_table_privilege(r, t, 'truncate')) from unnest(array['anon','authenticated','service_role']) r, unnest(array['board_projects','agent_tasks']) t"
prov "ingen app-roll har truncate" "$(sql "$truncate_kvar")" f
prov "zeus_selftest_nasta_steg_230 grönt utan 228" "$(gron zeus_selftest_nasta_steg_230)" t
# 228 efteråt: går in, båda självtesten gröna, omdöpningen nekas fortfarande.
applicera "$D" "$T/228.sql"
prov "zeus_selftest_personuppgifter_228 grönt efter 230" "$(gron zeus_selftest_personuppgifter_228)" t
prov "zeus_selftest_nasta_steg_230 grönt efter 228" "$(gron zeus_selftest_nasta_steg_230)" t
prov "omdöpningen nekas efter 228" "$(dop_om)" nekad
# Mutationer: 230 utan slugspärrens funktion och trigger, och utan bara triggern.
for f in 230_utan_sparr 230_utan_trigger; do
  ny
  applicera "$D" "$T/$f.sql"
  mutation "$f" "$(dop_om)" godtogs
done
ny
applicera "$D" "$T/230_utan_truncate.sql"
mutation 230_utan_truncate "$(sql "$truncate_kvar")" t

echo "ordning 228/230: installationskontrollen (cellen med fel slug)"
# Cellprojektet döps om innan någon av 228 och 230 har körts (ingen spärr finns ännu).
avbryts() {
  # $1 fil, $2 väntat felprefix, $3 objekt som inte får finnas efteråt
  if out=$(psql -X -q -v ON_ERROR_STOP=1 -d "$D" -f "$1" 2>&1 >/dev/null); then echo gick_in; return; fi
  case "$out" in *"$2: Zeus egen cell (zeus_projekt_infra.sjalv) pekar på ett projekt utan slugen project-zeus"*) ;; *) echo "annat fel: $out"; return ;; esac
  if [ "$(sql "select $3 is null")" = t ]; then echo avbruten; else echo "avbruten men ändrad"; fi
}
for v in 230 228; do
  ny
  sql "update board_projects set slug = 'kundprojekt' where slug = 'project-zeus'" >/dev/null
  if [ $v = 230 ]; then obj="coalesce(to_regprocedure('zeus_selftest_nasta_steg_230()')::text, to_regprocedure('zeus_board_projects_cell_slug_guard()')::text, to_regprocedure('zeus_byggplan_gallande(uuid)')::text)"
  else obj="coalesce(to_regprocedure('zeus_selftest_personuppgifter_228()')::text, to_regprocedure('zeus_board_projects_cell_slug_guard()')::text, (select attname::text from pg_attribute where attrelid = 'agent_tasks'::regclass and attname = 'datakategori'))"; fi
  prov "$v avbryts innan något ändras när cellen saknar slugen" "$(avbryts "$T/$v.sql" "$v" "$obj")" avbruten
  ny
  sql "update board_projects set slug = 'kundprojekt' where slug = 'project-zeus'" >/dev/null
  mutation "${v}_utan_kontroll" "$(avbryts "$T/${v}_utan_kontroll.sql" "$v" "$obj")" gick_in
done

i=1; while [ $i -le $n ]; do $Q -d postgres -c "drop database if exists ${BAS}_$i"; i=$((i + 1)); done
$Q -d postgres -c "drop database if exists $BAS"
echo "ordning 228/230: $ok/15"
if [ "$fel" != 0 ] || [ "$ok" != 15 ]; then exit 1; fi
