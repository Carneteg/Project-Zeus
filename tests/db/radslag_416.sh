#!/bin/sh
# 416: rådslaget (C12). Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans
# databas: bara namnet används som prefix. Provet bygger en egen driftlik bas i driftens ordning (som 415:s prov, till
# 410 med 382–410 sist som i drift) och installerar 415 (rollernas väg) först.
# 1. 416 installeras; självtestet 6/6 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/radslag_416.sql, en transaktion som rullas tillbaka), 14 prov: två låsta uppdrag, samma
#    referens, enigt inom mandatet, oenigt med ägarkort, ägarens nej ger linje B, enig affärsfråga till ägaren, handling
#    utanför rollmandatet, nekat och misslyckat svar ger ärende, taket för båda uppdragen, nödstopp/pausat/av,
#    ogiltig indata, rättigheterna, ett falskt uppdrag och ett inaktuellt kort.
# 3. Inga självtester som var gröna före 416 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 416 igen ger 6/6.
# 5. Mutationsprov: sju ändringar i 416 fälls av beteendet.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '416 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_radslag416_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/416_radslag.sql"
A="$REPO/supabase/rollback/416_radslag.sql"
P="$DIR/radslag_416.sql"
ANTAL=14
TMP=$(mktemp -d)
MUT=""
cleanup() {
  for m in $MUT; do dropdb --if-exists -- "$m" >/dev/null 2>&1 || true; done
  dropdb --if-exists -- "${DB}_fore" >/dev/null 2>&1 || true
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "416 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from zeus_agarbeslut) || ':'
  || (select count(*) from agent_events) || ':' || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_byggorder)
  || ':' || (select count(*) from zeus_arende) || ':' || (select count(*) from zeus_rollhandelse) || ':' || (select count(*) from zeus_radslag)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
beteende() { PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f "$P" >"$2" 2>&1; }
antal_ok() { grep -cE '^ +[0-9]+ \| .* \| t$' "$1" || true; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_radslag_416' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
# ZEUS_416_BAS (bara lokalt): en redan byggd driftlik bas (zeus_selftest*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_416_BAS:-}" ]; then
  case "$ZEUS_416_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_416_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_416_BAS" "$DB"
  echo "416: driftlik bas kopierad från $ZEUS_416_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 410): print(f or '-')") >"$TMP/ordning"
for n in 357 377 390; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/394_*|*/395_*|*/396_*|*/397_*|*/398_*|*/399_*|*/40[0-9]_*) continue ;; esac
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
inst "$DB" "$REPO/supabase/migrations/415_qa_roll.sql" '415 gick inte att installera i basen'
echo "416: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist och 415)"
fi
test "$($Q -At -d "$DB" -c "select to_regprocedure('public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is not null")" = t || fel 'basen saknar 415'

schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M" '416 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_radslag_416)
test "$r" = 6/6 || { $Q -d "$DB" -c "select * from zeus_selftest_radslag_416()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '416: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '416 OK: installerad, självtestet 6/6 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
beteende "$DB" "$TMP/prov" || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(antal_ok "$TMP/prov")" = $ANTAL || { cat "$TMP/prov" >&2; fel "beteendeprovet gav inte $ANTAL/$ANTAL"; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
echo "416 OK: beteendet $ANTAL/$ANTAL"

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 416 och är $r efter"
done
echo '416 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
inst "$DB" "$M" '416 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_radslag_416); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '416 OK: återställningen ger före-lägets schema, kan köras igen, och 416 igen ger 6/6'

# ---------------------------------------------------------------- 5. mutationsprov
mutera() {  # namn, gammal text, ny text (exakt en förekomst)
  m="${DB}_$1"; MUT="$MUT $m"
  python3 - "$M" "$TMP/$1.sql" "$2" "$3" <<'PY'
import sys
src, dst, gammal, ny = sys.argv[1:5]
s = open(src, encoding="utf-8").read()
if s.count(gammal) != 1:
    sys.exit("mutationen hittar inte exakt en förekomst: " + gammal[:80])
s = s.replace(gammal, ny)
# Självtestet efter installationen hoppas över: mutationen ska fällas av beteendet, inte av självtestet.
s = s.replace("if st.alla <> 6 or st.gron <> 6 then", "if false then")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  if beteende "$m" "$TMP/$1.prov" && [ "$(antal_ok "$TMP/$1.prov")" = $ANTAL ]; then
    fel "mutationen $1 fälldes inte av beteendet"
  fi
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "416 OK: mutationen $1 fälls ($(antal_ok "$TMP/$1.prov")/$ANTAL)"
}
mutera m1 "  elsif ka ->> 'val' = kb ->> 'val' and not v_affar and v_mandat then" "  elsif ka ->> 'val' = kb ->> 'val' and v_mandat then"
mutera m2 "  v_mandat := r.handling is null or coalesce(zeus_rollmandat_tillater('projektledare', r.handling), false);" "  v_mandat := true;"
mutera m3 "    when v_budget is null or v_budget <= 0 or 2 * v_budget > coalesce((v_kvar ->> 'kvar')::numeric, 0) then" "    when v_budget is null or v_budget <= 0 or v_budget > coalesce((v_kvar ->> 'kvar')::numeric, 0) then"
mutera m4 "  ra := zeus_roll_vack_415(p_project, 'radslag', 'granska', array[v_fam[1]], v_text," "  ra := zeus_roll_vack_415(p_project, 'radslag', 'granska', array[v_fam[2]], v_text,"
mutera m5 "    v_res := case when new.status = 'ja' then r.val_a
                  when new.status = 'nej' and r.val_a is distinct from r.val_b then r.val_b end;" "    v_res := r.val_a;"
mutera m6 "  if not (ka ->> 'giltig')::boolean or not (kb ->> 'giltig')::boolean then" "  if not (ka ->> 'giltig')::boolean and not (kb ->> 'giltig')::boolean then"
mutera m7 "r.ref = p_ref and r.status in ('pagar', 'agare');" "r.ref = p_ref and r.status = 'pagar';"
echo '416 OK: sju mutationer fälls av beteendet'
