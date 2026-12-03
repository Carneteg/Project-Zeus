#!/bin/sh
# 399: ett osäkert anrop på en modell låser inte längre leverantörens alla modeller i arbetsytan för alltid
# (G0-körning 2, 2026-12-02: claude-opus-5-5 i reconcile stängde ute claude-sonnet-5-5). Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. $1 kedjans databas: bara namnet används som prefix.
# Provet bygger en egen driftlik bas som 386:s prov (scripts/isolerat_prov.bas_ordning till 386, med 382 och 384 sist):
# grindarna ändrades senast i 273 och 279, som båda ingår.
# 1. Stopp innan något ändras vid en okänd källa i grinden.
# 2. 399 installeras; självtestet 5/5; en andra installation stoppas (redan installerad).
# 3. Beteendet (tests/db/avstamning_399.sql, i en transaktion som rullas tillbaka): driftens läge återskapat (syskonet
#    spärras före 399 och släpps efter), modellen själv förblir spärrad, och varje gräns (under 60 minuter, pågående
#    uppdrag, reserverad rad, kreditorsak, prov i reconcile) spärrar som förut.
# 4. 273:s, 279:s och övriga självtester som var gröna före 399 är gröna efter.
# 5. Återställningen ger exakt före-lägets schema; en andra återställning går; 399 igen ger 5/5.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '399 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_bas399_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M399="$REPO/supabase/migrations/399_avstamning_klingar_av.sql"
A399="$REPO/supabase/rollback/399_avstamning_klingar_av.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "399 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }
mig() { sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
inst() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >"$TMP/inst" 2>&1 || { cat "$TMP/inst" >&2; fel "$3"; }; }
svit() { $Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from $2()" 2>/dev/null || echo fel; }
grona() {
  for s in $($Q -At -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.proname like 'zeus\_selftest\_%' and p.pronargs = 0 and p.proretset
        and p.proname <> 'zeus_selftest_avstamning_399' order by 1"); do
    r=$(svit "$1" "$s")
    case "$r" in fel|0/0) ;; *) [ "${r%/*}" = "${r#*/}" ] && printf '%s ' "$s" ;; esac
  done
}
kallor() {
  $Q -At -d "$1" -c "select string_agg(p.oid::regprocedure::text || ':' || md5(p.prosrc), ' ' order by 1)
                       from pg_proc p where p.proname in ('zeus_modellanslutning_gate', 'zeus_modellanslutning_gate_intern_279', 'zeus_baslinje_omforsok_hantera_386')"
}

# ---------------------------------------------------------------- driftlik bas
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
(cd "$REPO" && python3 -c "
import sys; sys.path.insert(0, 'scripts'); import isolerat_prov as ip
for f in ip.bas_ordning('.', 386): print(f or '-')") >"$TMP/ordning"
for n in 273 279 382 384; do
  grep -q "^supabase/migrations/${n}_" "$TMP/ordning" || fel "basen saknar $n"
done
while read -r f; do
  case "$f" in */382_*|*/384_*) continue ;; esac
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
for n in 382_planverifiering 384_styrstopp_omplanering 386_baslinje_omforsok; do
  inst "$DB" "$REPO/supabase/migrations/$n.sql" "$n gick inte att köra i basen"
done
echo "399: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer)"
schema "$DB" >"$TMP/fore.sql"
GRONA_FORE=$(grona "$DB")

# ---------------------------------------------------------------- 1. okänd källa stoppar
for f in 'zeus_modellanslutning_gate(uuid,text,text,uuid)' 'zeus_modellanslutning_gate_intern_279(uuid,text,text,uuid)' 'zeus_baslinje_omforsok_hantera_386(uuid)'; do
  kopia "$DB" "${DB}_kalla"
  $Q -d "${DB}_kalla" -c "do \$\$ begin execute replace(pg_get_functiondef('public.$f'::regprocedure), 'begin', 'begin /* prov 399 */'); end \$\$;" >/dev/null
  k=$(kallor "${DB}_kalla")
  if $Q -1 -d "${DB}_kalla" -f "$M399" >"$TMP/kalla" 2>&1; then fel "399 installerades över en okänd källa ($f)"; fi
  grep -q "oväntad källa för ${f%%(*}" "$TMP/kalla" || fel "fel orsak vid okänd källa: $(grep ERROR "$TMP/kalla" | head -1)"
  test "$(kallor "${DB}_kalla")" = "$k" || fel "en källa ändrades före stoppet ($f)"
  dropdb -- "${DB}_kalla"; KOPIOR=""
done
echo '399 OK: en okänd källa i grinden, rankningens grind eller 386:s hantering stoppar 399 innan något ändras (3/3)'

# ---------------------------------------------------------------- 3a. före 399: driftens läge spärrar syskonet
kopia "$DB" "${DB}_fore"
PGOPTIONS="-c client_min_messages=notice" $Q -v fore=1 -d "${DB}_fore" -f "$DIR/avstamning_399.sql" >"$TMP/prov_fore" 2>&1 || { cat "$TMP/prov_fore" >&2; fel 'beteendeprovet före 399'; }
grep -o '399 OK: .*' "$TMP/prov_fore" | sed 's/^/  /'
dropdb -- "${DB}_fore"; KOPIOR=""

# ---------------------------------------------------------------- 2. installation
inst "$DB" "$M399" '399 gick inte att installera'
r=$(svit "$DB" zeus_selftest_avstamning_399); test "$r" = 5/5 || fel "självtestet: $r"
# Som service_role (Kontroll-SELECT i drift): självtestet är security definer, så del 4 når den återkallade
# zeus_baslinje_tekniskt_fel_399 utan permission denied.
rs=$($Q -At -d "$DB" -c "set role service_role" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_avstamning_399()" 2>&1) || fel "självtestet som service_role: $rs"
test "$rs" = 5/5 || fel "självtestet som service_role: $rs"
for roll in anon authenticated; do
  if $Q -At -d "$DB" -c "set role $roll" -c "select * from zeus_selftest_avstamning_399()" >/dev/null 2>&1; then fel "$roll kan köra självtestet"; fi
done
if $Q -1 -d "$DB" -f "$M399" >"$TMP/igen" 2>&1; then fel 'en andra installation gick igenom'; fi
grep -q 'redan installerad' "$TMP/igen" || fel "fel orsak vid andra installationen: $(grep ERROR "$TMP/igen" | head -1)"
echo "399 OK: installationen, självtestet $r (som service_role $rs, nekat för anon och authenticated) och en andra installation som stoppas"

# ---------------------------------------------------------------- 3b. beteendet efter 399
PGOPTIONS="-c client_min_messages=notice" $Q -v fore=0 -d "$DB" -f "$DIR/avstamning_399.sql" >"$TMP/prov" 2>&1 || { cat "$TMP/prov" >&2; fel 'beteendeprovet'; }
grep -o '399 OK: .*' "$TMP/prov" | sed 's/^/  /'

# ---------------------------------------------------------------- 4. andra sviter
GRONA_EFTER=$(grona "$DB")
for s in $GRONA_FORE; do
  case " $GRONA_EFTER " in *" $s "*) ;; *) fel "$s var grön före 399 men inte efter ($(svit "$DB" "$s"))" ;; esac
done
echo "399 OK: $(echo $GRONA_FORE | wc -w) sviter gröna före 399 är gröna efter"

# ---------------------------------------------------------------- 5. återställning
inst "$DB" "$A399" 'återställningen gick inte att köra'
schema "$DB" >"$TMP/ater.sql"
diff "$TMP/fore.sql" "$TMP/ater.sql" >"$TMP/diff" || { head -40 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
inst "$DB" "$A399" 'den andra återställningen gick inte att köra'
inst "$DB" "$M399" '399 gick inte att installera efter återställningen'
r=$(svit "$DB" zeus_selftest_avstamning_399); test "$r" = 5/5 || fel "självtestet efter ny installation: $r"
echo '399 OK: alla prov gröna'
