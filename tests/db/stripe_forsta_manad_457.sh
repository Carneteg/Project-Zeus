#!/bin/sh
# 457: en återbetald eller bestridd första abonnemangsmånad dras av. Bara kastbara lokala databaser (zeus_selftest*).
# Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix. Driftlik bas till 410 som 453:s prov
# (382–410 sist som i drift), sedan 453; zeus_stripe_handelse har där 453:s källa.
# 1. 457 installeras; självtestet 4/4 (Tobias tre testfall och rättigheterna), 453:s 4/4 och 089:s och 083:s 2/2 gröna,
#    inga kvarlämnade rader; en andra installation stoppas.
# 2. En oväntad källa för zeus_stripe_handelse stoppar installationen utan ändring.
# 3. Inga självtester som var gröna före 457 blir röda.
# 4. Återställningen ger exakt före-lägets schema; en andra återställning går; 457 igen ger 4/4.
# 5. Mutationsprov: fem ändringar i 457 fälls av självtestet (kontrollen efteråt avstängd i mutanten).
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '457 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_stripe457_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M="$REPO/supabase/migrations/457_stripe_forsta_manad.sql"
A="$REPO/supabase/rollback/457_stripe_forsta_manad.sql"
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
fel() { echo "457 FEL: $1" >&2; exit 1; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
rader() { $Q -At -d "$1" -c "select (select count(*) from board_projects) || ':' || (select count(*) from board_revenue) || ':'
  || (select count(*) from zeus_projekt_erbjudanden) || ':' || (select count(*) from vault.secrets) || ':'
  || (select count(*) from zeus_stripe_lage) || ':' || (select count(*) from zeus_stripe_kopklick)"; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_stripe_forsta_manad_457' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}

# ---------------------------------------------------------------- driftlik bas
# ZEUS_457_BAS (bara lokalt): en redan byggd bas (zeus_selftest_*) kopieras i stället för att byggas om.
if [ -n "${ZEUS_457_BAS:-}" ]; then
  case "$ZEUS_457_BAS" in zeus_selftest_*) ;; *) fel 'ZEUS_457_BAS ska vara en kastbar zeus_selftest_-databas';; esac
  kopia "$ZEUS_457_BAS" "$DB"
  echo "457: driftlik bas kopierad från $ZEUS_457_BAS"
else
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 410): print(f or '-')") >"$TMP/ordning"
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
echo "457: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, 15 sist)"
fi
inst "$DB" "$REPO/supabase/migrations/453_stripe_abonnemang.sql" '453 gick inte att installera i basen'
test "$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('public.zeus_stripe_handelse(text,text)'::regprocedure))")" = 0a071af0cb7a6460b1edc2457067decd \
  || fel 'basens zeus_stripe_handelse har inte 453:s källa'
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")
kopia "$DB" "${DB}_fore"

# ---------------------------------------------------------------- 1. installation och självtest
FORE=$(rader "$DB")
inst "$DB" "$M" '457 gick inte att installera'
r=$(svit "$DB" zeus_selftest_stripe_forsta_manad_457)
test "$r" = 4/4 || { $Q -d "$DB" -c "select * from zeus_selftest_stripe_forsta_manad_457()" >&2; fel "självtestet: $r"; }
for s in zeus_selftest_stripe_rattelser zeus_selftest_forsaljning; do
  r=$(svit "$DB" "$s"); test "$r" = 2/2 || fel "$s efter 457: $r"
done
r=$(svit "$DB" zeus_selftest_stripe_abonnemang_453); test "$r" = 4/4 || fel "453:s självtest efter 457: $r"
test "$($Q -At -d "$DB" -c "select count(*) from zeus_stripe_forsta_manad_457")" = 0 || fel 'självtestet lämnade länkar kvar'
test "$(rader "$DB")" = "$FORE" || fel "självtesten lämnade rader kvar ($FORE före, $(rader "$DB") efter)"
if $Q -1 -d "$DB" -f "$M" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q '457: redan installerad' "$TMP/igen" || fel 'fel orsak vid en andra installation'
echo '457 OK: installerad, självtestet 4/4, 453:s 4/4 och 089:s och 083:s 2/2 utan kvarlämnade rader, en andra installation stoppas'

# ---------------------------------------------------------------- 2. oväntad källa
m="${DB}_kalla"; MUT="$MUT $m"
kopia "${DB}_fore" "$m"
$Q -d "$m" -c "create or replace function public.zeus_stripe_handelse(p_signatur text, p_payload text)
  returns jsonb language plpgsql security definer set search_path = public as \$\$ begin return '{}'::jsonb; end \$\$" >/dev/null
if $Q -1 -d "$m" -f "$M" >"$TMP/kalla" 2>&1; then fel 'en oväntad källa stoppade inte installationen'; fi
grep -q '457: oväntad källa' "$TMP/kalla" || fel 'fel orsak vid oväntad källa'
test "$($Q -At -d "$m" -c "select to_regclass('public.zeus_stripe_forsta_manad_457') is null")" = t || fel 'något installerades trots stoppet'
dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
echo '457 OK: en oväntad källa stoppar installationen utan ändring'

# ---------------------------------------------------------------- 3. inga gröna sviter blir röda
for s in $GRONA_FORE; do
  r=$(svit "$DB" "$s")
  [ "${r%/*}" = "${r#*/}" ] || fel "självtestet $s var grönt före 457 och är $r efter"
done
echo '457 OK: inga självtester som var gröna före blev röda'

# ---------------------------------------------------------------- 4. återställningen
inst "$DB" "$A" 'återställningen gick inte'
schema "$DB" >"$TMP/efter.sql"
diff -q "$TMP/fore.sql" "$TMP/efter.sql" >/dev/null || { diff "$TMP/fore.sql" "$TMP/efter.sql" | head -20 >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A" 'en andra återställning gick inte'
r=$(svit "$DB" zeus_selftest_stripe_abonnemang_453); test "$r" = 4/4 || fel "453:s självtest efter återställningen: $r"
inst "$DB" "$M" '457 gick inte att installera igen'
r=$(svit "$DB" zeus_selftest_stripe_forsta_manad_457); test "$r" = 4/4 || fel "självtestet efter ny installation: $r"
echo '457 OK: återställningen ger före-lägets schema, kan köras igen, och 457 igen ger 4/4'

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
s = s.replace("    if not r.ok then\n      raise exception 'zeus_spärr: 457: självtestet föll", "    if false then\n      raise exception 'zeus_spärr: 457: självtestet föll")
open(dst, "w", encoding="utf-8").write(s)
PY
  kopia "${DB}_fore" "$m"
  inst "$m" "$TMP/$1.sql" "mutationen $1 gick inte att installera"
  r=$(svit "$m" zeus_selftest_stripe_forsta_manad_457)
  test "$r" != 4/4 || fel "mutationen $1 fälldes inte av självtestet"
  dropdb --if-exists -- "$m" >/dev/null 2>&1 || true
  echo "457 OK: mutationen $1 fälls ($r)"
}
mutera m1 "    update board_revenue set stripe_object_id = l.payment_intent
     where source = l.kalla and stripe_object_id is distinct from l.payment_intent;" "    null;"
mutera m2 "      perform zeus_stripe_forsta_manad_457(o ->> 'subscription', 'stripe:' || (o ->> 'id'), null);" "      null;"
mutera m3 "      perform zeus_stripe_forsta_manad_457(o ->> 'subscription', null, o ->> 'payment_intent');" "      null;"
mutera m4 "revoke all on table public.zeus_stripe_forsta_manad_457 from public, anon, authenticated, service_role;" "revoke all on table public.zeus_stripe_forsta_manad_457 from public, anon;"
mutera m5 "and o ->> 'mode' = 'subscription'" "and o ->> 'mode' = 'payment'"
echo '457 OK: fem mutationer fälls av självtestet'
