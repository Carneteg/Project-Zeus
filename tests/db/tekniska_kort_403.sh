#!/bin/sh
# 403: tekniska kort stängs av svepet och små osäkra modellkostnader stäms av utan fråga. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Provet bygger en
# egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning till 403, med 382, 384, 386, 400 och 401 sist,
# som i drift).
# 1. Stopp vid okänd källa (pulsen, 401:s avstämning) utan att något ändras.
# 2. 403 installeras utan att någon rad i en befintlig tabell ändras (bara inställningens nya rad); självtestet 6/6;
#    en andra installation stoppas.
# 3. Beteendet (tests/db/tekniska_kort_403.sql, i en transaktion som rullas tillbaka): ett mergat PR-kort stängs men ett
#    kort för en öppen PR på samma head står kvar; ett utredningskort med löst orsak stängs men ett med kvarstående orsak
#    står kvar; en avstämning på 0,18 kr avslutas utan fråga men en på 10 kr blir fråga; med flera gränsfall.
# 4. Inga självtester som var gröna före 403 blir röda.
# 5. Återställningen ger exakt före-lägets schema och pulsens källa; en andra återställning går; 403 igen ger 6/6.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '403 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_bas403_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M403="$REPO/supabase/migrations/403_tekniska_kort_auto.sql"
A403="$REPO/supabase/rollback/403_tekniska_kort_auto.sql"
TMP=$(mktemp -d)
cleanup() {
  dropdb --if-exists -- "$DB" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "403 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_tekniska_kort_403' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
# Alla rader i de tabeller 403 läser eller skriver, i en bestämd ordning (provet att installationen inte ändrar dem).
# DDL-vaktens eget ärende (253: en schemaändring utan ägarens drift-ja i provet) och dess loggrad räknas inte; i drift
# bär driftflödet markören och ägarens ja.
rader() {
  $Q -At -d "$1" -c "select 'b', md5(coalesce(string_agg(t::text, '|' order by t.id), '')) from zeus_agarbeslut t
    union all select 'a', md5(coalesce(string_agg(t::text, '|' order by t.id), '')) from zeus_arende t
      where t.kalla <> 'ddl_vakt'
    union all select 'v', md5(coalesce(string_agg(t::text, '|' order by t.id), '')) from zeus_vaxel_log t
    union all select 's', md5(coalesce(string_agg(t::text, '|' order by t.id), '')) from zeus_sjalvandring t
      where t.nyckel not like 'arende:ddl\_vakt:%'
    union all select 'e', md5(coalesce(string_agg(t::text, '|' order by t.id), '')) from agent_events t
    union all select 'i', md5(coalesce(string_agg(t::text, '|' order by t.nyckel), '')) from zeus_installningar t
      where t.nyckel <> 'projektpuls.avst_agartroskel_sek'"
}
puls() { $Q -At -d "$1" -c "select md5(prosrc) from pg_proc where oid = 'public.zeus_projektpuls_401()'::regprocedure"; }

# ---------------------------------------------------------------- driftlik bas i driftens ordning
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 403): print(f or '-')") >"$TMP/ordning"
for n in 253 269 272 309 382 384 386 400 401; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/384_*|*/386_*|*/395_*|*/396_*|*/399_*|*/400_*|*/401_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
# 396 behöver Supabase Realtime och de roll- och projektledartabeller som nu finns i basen.
inst "$DB" "$DIR/agarvy_396_realtime_stub.sql" 'Realtime-fixturen gick inte att installera'
for n in 382_planverifiering 384_styrstopp_omplanering 386_baslinje_omforsok 396_agarvy_realtid 400_g0_kedja 401_projekt_tjanster_puls; do
  inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att köra i basen"
done
echo "403: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
PULS_FORE=$(puls "$DB")
test "$PULS_FORE" = 84b31b79d951ec5814edc6614e998c70 || fel "pulsen i basen är inte driftens (md5 $PULS_FORE)"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. stopp vid okänd källa
for mut in \
  "create or replace function zeus_projektpuls_401() returns jsonb language plpgsql security definer set search_path = public as 'begin return null; end'" \
  "create or replace function zeus_avstamning_agare_401(p_anrop uuid, p_kostnad_sek numeric default null, p_over_reservation boolean default false) returns jsonb language plpgsql security definer set search_path = public as 'begin return null; end'"; do
  if ut=$($Q -d "$DB" -c 'begin' -c "$mut" -f "$M403" 2>&1); then fel 'installationen gick igenom trots okänd källa'; fi
  case "$ut" in *"okänd källtext"*) ;; *) echo "$ut" >&2; fel 'fel orsak vid okänd källa' ;; esac
done
test "$(puls "$DB")" = "$PULS_FORE" || fel 'pulsen ändrades vid ett stopp'
echo '403 OK: okänd källa stoppar innan något ändras'

# ---------------------------------------------------------------- 2. installation
rader "$DB" >"$TMP/rader_fore"
inst "$DB" "$M403" '403 gick inte att installera'
rader "$DB" >"$TMP/rader_efter"
diff -q "$TMP/rader_fore" "$TMP/rader_efter" >/dev/null || fel 'installationen ändrade rader i befintliga tabeller'
test "$($Q -At -d "$DB" -c "select varde::text from zeus_installningar where nyckel = 'projektpuls.avst_agartroskel_sek'")" = 5 \
  || fel 'inställningen saknas eller är inte 5'
r=$(svit "$DB" zeus_selftest_tekniska_kort_403); test "$r" = 6/6 || fel "självtestet: $r"
r=$(svit "$DB" zeus_selftest_projektpuls_401); test "$r" = 7/7 || fel "401:s självtest efter 403: $r"
if $Q -1 -d "$DB" -f "$M403" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '403: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '403 OK: installerad utan ändrade rader, självtestet 6/6 (401:s 7/7), en andra installation stoppas'

# ---------------------------------------------------------------- 3. beteendet
PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f "$DIR/tekniska_kort_403.sql" >"$TMP/prov" 2>&1 \
  || { cat "$TMP/prov" >&2; fel 'beteendeprovet föll'; }
N=$(grep -cE '^ +[0-9]+ \| ' "$TMP/prov" || true)
OK=$(grep -cE '^ +[0-9]+ \| t +\|' "$TMP/prov" || true)
test "$N" -gt 0 && test "$OK" = "$N" || { cat "$TMP/prov" >&2; fel "beteendeprovet gav $OK/$N"; }
echo "403 OK: beteendet $OK/$N"

# ---------------------------------------------------------------- 4. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 403 och är $r efter"
done
echo '403 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 5. återställningen
inst "$DB" "$A403" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
test "$(puls "$DB")" = "$PULS_FORE" || fel 'pulsen fick inte tillbaka 401:s källtext'
test "$($Q -At -d "$DB" -c "select count(*) from zeus_installningar where nyckel = 'projektpuls.avst_agartroskel_sek'")" = 0 \
  || fel 'inställningen står kvar efter återställningen'
inst "$DB" "$A403" 'en andra återställning gick inte'
inst "$DB" "$M403" '403 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_tekniska_kort_403); test "$r" = 6/6 || fel "självtestet efter ny installation: $r"
echo '403 OK: återställningen ger före-lägets schema och pulsens källa, kan köras igen, och 403 igen ger 6/6'
