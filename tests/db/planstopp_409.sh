#!/bin/sh
# 409: ett tekniskt planstopp stannar hos Zeus, och ett kvotstopp är inget nekat planförslag (#1334 punkt 1–2). Bara
# kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används
# som prefix. Provet bygger en egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 409, med
# 382, 384, 385, 386, 388, 395, 399, 400, 401, 403, 404 och 405 sist). Den historiska provbasen saknar
# 383, 391, 392, 393, 396 och 408. Efter 409:s ordinarie prov installeras och återställs 396 separat.
# 1. 409 installeras; självtestet 4/4 utan kvarlämnade rader; en andra installation stoppas (redan installerad).
# 2. Beteendet (tests/db/planstopp_409.sql, en transaktion som rullas tillbaka), 13 delar: vattenstoppet (kvot utan
#    reserv, vänteläge till nästa dygn, en annan cells färskare rankning styr inte, ingen ny uppgift), samma ärende hos
#    zeus utan utredning eller fråga (underlaget hålls aktuellt utan händelse), omtaget efter dygnsskiftet i samma
#    projekt och ärende, en behörig reserv och dess villkor, ett faktiskt nekat planformat, policyspärr/otillgänglighet/
#    429/verifieraren, taket, det ägarreserverade (budget, nödstopp, inga frågor, godkännanden, höjningar eller ändrade
#    tak), ett nekat svar på omtaget (ärendet tillbaka hos claude med 356:s texter), ett upprepat kvotstopp (utreds,
#    med omprövningstid), ett pausat projekts ärende (rörs inte), upprepad otillgänglighet och "i rad" (ett nekat
#    förslag emellan nollställer), och 409:s kännetecken (händelsen, inte rubriken).
# 3. Inga självtester som var gröna före 409 blir röda (356:s och 400:s inräknade).
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 409 igen ger 4/4.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '409 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_planstopp409_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M409="$REPO/supabase/migrations/409_planstopp_reserv.sql"
A409="$REPO/supabase/rollback/409_planstopp_reserv.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "409 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from zeus_arende) || ':' || (select count(*) from agent_events) || ':'
  || (select count(*) from agent_tasks) || ':' || (select count(*) from zeus_vaxel_log) || ':' || (select count(*) from zeus_agarbeslut)
  || ':' || (select count(*) from zeus_modell_godkannande)"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_planstopp_409' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 409): print(f or '-')") >"$TMP/ordning"
for n in 253 261 273 356 363 367 382 384 385 386 388 395 399 400 401 403 404 405; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/383_*|*/384_*|*/385_*|*/386_*|*/388_*|*/391_*|*/392_*|*/393_*|*/395_*|*/396_*|*/399_*|*/400_*|*/401_*|*/402_*|*/403_*|*/404_*|*/405_*|*/406_*|*/407_*|*/408_*|*/409_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 385_agaruppdrag_utan_belagg 386_baslinje_omforsok \
         388_g0_intag_och_status 395_agarkort_godkann 399_avstamning_klingar_av 400_g0_kedja 401_projekt_tjanster_puls \
         403_tekniska_kort_auto 404_agarko_sparr 405_infra_start; do
  mig "$DB" "$REPO/supabase/migrations/$n.sql" || { tail -5 "$TMP/mig.err" >&2; fel "$n gick inte att köra i basen"; }
done
echo "409: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. installation och självtest
inst "$DB" "$M409" '409 gick inte att installera'
FORE=$(rader "$DB")
r=$(svit "$DB" zeus_selftest_planstopp_409)
test "$r" = 4/4 || { $Q -d "$DB" -c "select * from zeus_selftest_planstopp_409()" >&2; fel "självtestet: $r"; }
test "$(rader "$DB")" = "$FORE" || fel "självtestet lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M409" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '409: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '409 OK: installerad, självtestet 4/4 utan rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. beteendet
PGOPTIONS="-c client_min_messages=notice" $Q -d "$DB" -f "$DIR/planstopp_409.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
test "$(grep -c '409 OK:' "$TMP/prov")" = 13 || { cat "$TMP/prov" >&2; fel 'beteendeprovet gav inte 13/13'; }
test "$(rader "$DB")" = "$FORE" || fel 'beteendeprovet lämnade rader kvar'
sed -n 's/^.*NOTICE:  //p' "$TMP/prov"
echo '409 OK: beteendet 13/13 (vattenstoppet, ärendet, omtaget, reserven, nekat format, policy/otillgänglig/429/verifierare, taket, ägarreserverat, nekat omtag, upprepat kvotstopp, pausat projekt, i rad, kännetecken)'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 409 och är $r efter"
done
echo "409 OK: inga självtester som var gröna före blev röda ($(printf '%s\n' $GRONA_FORE | grep -c .) gröna)"

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A409" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A409" 'en andra återställning gick inte'
inst "$DB" "$M409" '409 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_planstopp_409); test "$r" = 4/4 || fel "självtestet efter ny installation: $r"
echo '409 OK: återställningen ger före-lägets schema, kan köras igen, och 409 igen ger 4/4'

# Ordningen för en framtida installation av 396 hos en användare som redan har 409.
$Q -d "$DB" -f "$DIR/agarvy_396_realtime_stub.sql" >/dev/null
schema "$DB" >"$TMP/med409.sql"
# 396:s CREATE TRIGGER uppdaterar DDL-vaktens ärende i samma session. Installationens COMMIT
# gör dess privata signal synlig innan 409:s prov börjar. Spara alla ID:n som rollback ska bevara.
signal_idn="select coalesce(array_agg(id order by id), '{}'::uuid[]) from realtime.messages"
INSTALLERADE=$($Q -At -d "$DB" -f "$REPO/supabase/migrations/396_agarvy_realtid.sql" -c "$signal_idn
  having bool_and(private and topic = 'zeus-agarvy' and extension = 'broadcast' and event = 'underlag_andrat'
                  and payload is not distinct from jsonb_build_object('id', id))
     and exists (select 1 from public.zeus_arende where kalla = 'ddl_vakt'
                 and underlag->>'pid' = pg_backend_pid()::text and underlag->>'kommando' = 'CREATE TRIGGER')")
test -n "$INSTALLERADE" || fel '396:s installation saknar DDL-vaktens ärende eller dess privata signal'
echo "396: installationens committade signal-ID:n $INSTALLERADE"
test "$($Q -At -d "$DB" -c "select count(*) from pg_trigger where tgfoid = 'public.zeus_agarvy_signal_396()'::regprocedure
  and tgname = 'zeus_agarvy_396' and tgenabled = 'O'")" = 19 || fel '396 saknar källtriggers efter 409'
test "$(svit "$DB" zeus_selftest_planstopp_409)" = 4/4 || fel '409:s självtest med 396 installerad'
# Lägg en läsning precis före beteendeprovets egen rollback. Alla tretton fall och rollback-satsen körs ordagrant.
awk -v matning="select '396 före rollback ' || id from realtime.messages where id <> all (:'installerade'::uuid[]);" \
  '/^rollback;$/ { print matning } { print }' "$DIR/planstopp_409.sql" >"$TMP/prov396.sql"
PGOPTIONS="-c client_min_messages=notice" $Q -At -d "$DB" -v "installerade=$INSTALLERADE" -f "$TMP/prov396.sql" >"$TMP/med396" 2>&1 \
  || { cat "$TMP/med396" >&2; fel '409:s beteendeprov med 396 installerad'; }
test "$(grep -c '409 OK:' "$TMP/med396")" = 13 || fel '409 gav inte 13/13 med 396 installerad'
test "$(grep -c '^396 före rollback ' "$TMP/med396")" = 1 || { cat "$TMP/med396" >&2; fel '409:s transaktion ska skapa exakt en ny signal'; }
sed -n '/^396 före rollback /p' "$TMP/med396"
EFTER_ROLLBACK=$($Q -At -d "$DB" -c "$signal_idn")
test "$EFTER_ROLLBACK" = "$INSTALLERADE" || fel "409:s rollback ändrade signalerna ($INSTALLERADE före, $EFTER_ROLLBACK efter)"
echo "396: signal-ID:n efter 409:s rollback $EFTER_ROLLBACK"
$Q -d "$DB" -f "$REPO/supabase/rollback/396_agarvy_realtid.sql" >/dev/null
schema "$DB" >"$TMP/utan396.sql"
diff -u "$TMP/med409.sql" "$TMP/utan396.sql" || fel '396:s återställning ändrade 409:s schema'
echo '396 och 409 OK: 19 signaltriggers, 409 gav 4/4 och 13/13, provets nya signal försvann vid rollback och återställningen av 396 gav tillbaka hela föregående schema'
