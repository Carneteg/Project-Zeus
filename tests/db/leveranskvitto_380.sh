#!/bin/sh
# 380: leveranskvittots besöksfönster (uppföljning av 376). Bara kastbara lokala databaser (zeus_selftest*). Inga
# nycklar, inga anrop utåt.
# $1 kedjans databas, med 376 men utan 380 (380 hoppas över i nummerloopen, tests/db/selftest.sh). Allt görs i egna
#    kopior av den.
# 1. Före-läget: 376:s bedömning (md5), inget självtest 380, 376:s självtest 10/10.
# 2. Stopp innan något ändras: en okänd källa för bedömningen och en ändrad ACL stoppar 380, och schemat är oförändrat.
# 3. Torrkörningens mönster (begin, filen, självtestet två gånger, rollback): 4/4 två gånger, ingenting kvar.
# 4. 380 två gånger: bara bedömningen och självtestet 380 skiljer sig från före-läget; självtestet 4/4 och 376:s 10/10.
# 5. Mutationer: varje mutation ersätter en funktion med en försvagad källa och provar 380:s självtest. W1 (fönstrets
#    övre gräns från det senaste provet, som i 376), W2 (undre gränsen tillbaka till kvittots created_at), W3 (provet
#    töms inte vid ett nytt klar) och W4 (prov_start_at behåller sitt gamla värde) fälls. W2-W4 prövas också mot 376:s
#    självtest i kedjan utan 380: där överlever de (10/10), vilket var granskningens fynd.
# 6. Återställningen är en exakt invers: schemaavtrycket (pg_dump --schema-only) efter återställningen är lika med
#    före-läget, en andra återställning ändrar ingenting, och 380 igen ger samma avtryck som efter 380.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '380 kräver en kastbar testdatabas' >&2; exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M380="$REPO/supabase/migrations/380_leveranskvitto_provfonster.sql"
A380="$REPO/supabase/rollback/380_leveranskvitto_provfonster.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "380 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
ST='zeus_selftest_leveranskvitto_380()'
ST376='zeus_selftest_leveranskvitto_376()'
BEDOM='public.zeus_projekt_leveranskvitto_bedom(uuid)'
PUBL='public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)'
FORE_MD5='350b477923b97dd789dc1d9e5b7b7f9b'
mig() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >/dev/null 2>"$TMP/mig.err"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $2) x"; }
kalla() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('$BEDOM'::regprocedure))"; }
# Schemaavtrycket: pg_dump --schema-only utan kommentarsrader och pg_dumps slumpade \restrict-rader.
avtryck() { pg_dump --schema-only -d "$1" | grep -v -e '^--' -e '^\\restrict' -e '^\\unrestrict' -e '^$' > "$2"; }
ID=$$

# 1
[ "$(kalla "$BASE")" = "$FORE_MD5" ] || fel "bedömningen i kedjan är inte 376:s ($(kalla "$BASE"))"
[ "$($Q -At -d "$BASE" -c "select to_regprocedure('public.$ST') is null")" = t ] || fel "självtest 380 finns redan i kedjan"
[ "$(monster "$BASE" "$ST376")" = 1111111111 ] || fel "376:s självtest i kedjan är $(monster "$BASE" "$ST376")"
FORE="$TMP/fore.sql"; avtryck "$BASE" "$FORE"
echo "380 ok: före-läget har 376:s bedömning och 376:s självtest 10/10"

# 2
kopia "$BASE" "${BASE}_lk380s_$ID"
S="${BASE}_lk380s_$ID"
$Q -d "$S" -c "do \$\$ begin execute replace(pg_get_functiondef('$BEDOM'::regprocedure), 'order by x.id limit 1;', 'order by x.id limit 1; -- annan'); end \$\$"
avtryck "$S" "$TMP/stopp_fore.sql"
if mig "$S" "$M380"; then fel "380 gick igenom med en okänd källa för bedömningen"; fi
grep -q "zeus_spärr: 380: zeus_projekt_leveranskvitto_bedom har inte 376:s eller 380:s källa" "$TMP/mig.err" || { cat "$TMP/mig.err" >&2; fel "fel stopp för en okänd källa"; }
avtryck "$S" "$TMP/stopp_efter.sql"
cmp -s "$TMP/stopp_fore.sql" "$TMP/stopp_efter.sql" || fel "stoppet för en okänd källa lämnade en ändring"
dropdb --if-exists -- "$S"
kopia "$BASE" "$S"
$Q -d "$S" -c "grant execute on function $BEDOM to service_role"
avtryck "$S" "$TMP/stopp_fore.sql"
if mig "$S" "$M380"; then fel "380 gick igenom med en ändrad ACL för bedömningen"; fi
grep -q "zeus_spärr: 380: zeus_projekt_leveranskvitto_bedom har inte 376:s ägare, ACL" "$TMP/mig.err" || { cat "$TMP/mig.err" >&2; fel "fel stopp för en ändrad ACL"; }
avtryck "$S" "$TMP/stopp_efter.sql"
cmp -s "$TMP/stopp_fore.sql" "$TMP/stopp_efter.sql" || fel "stoppet för en ändrad ACL lämnade en ändring"
echo "380 ok: en okänd källa och en ändrad ACL stoppar 380 innan något ändras"

# 3
kopia "$BASE" "${BASE}_lk380t_$ID"
T="${BASE}_lk380t_$ID"
{ echo 'begin;'; cat "$M380"; echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; \
  echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; echo 'rollback;'; } > "$TMP/torr.sql"
torr=$(PGOPTIONS="-c client_min_messages=warning" $Q -At -d "$T" -f "$TMP/torr.sql" 2>"$TMP/torr.err") || { cat "$TMP/torr.err" >&2; fel "torrkörningen föll"; }
[ "$(printf '%s\n' "$torr" | grep -c '^1111$')" = 2 ] || fel "torrkörningen gav $torr"
avtryck "$T" "$TMP/torr_efter.sql"
cmp -s "$FORE" "$TMP/torr_efter.sql" || fel "torrkörningen lämnade något kvar"
echo "380 ok: torrkörningen 4/4 två gånger, ingenting kvar"

# 4
kopia "$BASE" "${BASE}_lk380a_$ID"
A="${BASE}_lk380a_$ID"
mig "$A" "$M380" || { cat "$TMP/mig.err" >&2; fel "380 föll"; }
EFTER="$TMP/efter.sql"; avtryck "$A" "$EFTER"
mig "$A" "$M380" || { cat "$TMP/mig.err" >&2; fel "380 en andra gång föll"; }
avtryck "$A" "$TMP/efter2.sql"
cmp -s "$EFTER" "$TMP/efter2.sql" || fel "380 en andra gång ändrade schemat"
# Bara bedömningen och självtestet 380 skiljer: inga andra funktioner, tabeller, rättigheter eller policyer.
fn() { $Q -At -d "$1" -c "select p.oid::regprocedure::text || ' ' || md5(pg_get_functiondef(p.oid)) || ' ' || coalesce(p.proacl::text, '')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' order by 1"; }
fn "$BASE" > "$TMP/fn_fore"; fn "$A" > "$TMP/fn_efter"
andrade=$(diff "$TMP/fn_fore" "$TMP/fn_efter" | sed -n 's/^[<>] \([^ ]*\) .*/\1/p' | sort -u | tr '\n' ' ')
[ "$andrade" = "zeus_projekt_leveranskvitto_bedom(uuid) zeus_selftest_leveranskvitto_380() " ] || fel "380 ändrade andra funktioner: $andrade"
[ "$(monster "$A" "$ST")" = 1111 ] || fel "självtestet efter 380 är $(monster "$A" "$ST")"
[ "$(monster "$A" "$ST376")" = 1111111111 ] || fel "376:s självtest efter 380 är $(monster "$A" "$ST376")"
echo "380 ok: 380 två gånger ändrar bara bedömningen och självtest 380; 380:s självtest 4/4 och 376:s 10/10"

# 5
kopia "$A" "${BASE}_lk380m_$ID"
M="${BASE}_lk380m_$ID"
n=0; v=0
mutera() {
  # $1 databas, $2 självtest, $3 funktion, $4 text som byts, $5 ersättning; skriver självtestets mönster
  $Q -At -d "$1" -v fn="$3" -v fran="$4" -v till="$5" <<SQL
begin;
select case when replace(d, :'fran', :'till') = d then 'select ''mutationen ändrade ingenting'''
            else replace(d, :'fran', :'till') end
  from (select pg_get_functiondef(:'fn'::regprocedure) d) s \gexec
select string_agg(case when ok then '1' else '0' end, '') from $2;
rollback;
SQL
}
prova() {
  # $1 namn, $2 funktion, $3 text, $4 ersättning, $5 (valfri) 1 = pröva också mot 376:s självtest utan 380
  v=$((v + 1))
  ut=$(mutera "$M" "$ST" "$2" "$3" "$4")
  if [ "$ut" = 1111 ] || printf '%s\n' "$ut" | grep -q 'mutationen ändrade ingenting'; then
    echo "  mutationen $1 fångas INTE ($ut)" >&2
  else
    n=$((n + 1)); echo "  mutationen $1 fångas av 380:s självtest ($ut)"
  fi
  if [ "${5:-}" = 1 ]; then
    ut376=$(mutera "$BASE" "$ST376" "$2" "$3" "$4")
    case "$ut376" in
      1111111111) echo "    utan 380: 376:s självtest $ut376 (överlever)" ;;
      *) fel "mutationen $1 mot 376 utan 380 gav $ut376 (väntat: överlever med 1111111111)" ;;
    esac
  fi
}
prova W1_fonster_fran_senaste_provet "$BEDOM" \
  "least(k.webblasarprov_at, k.prov_start_at + interval '3 minutes') + interval '2 minutes'" \
  "k.webblasarprov_at + interval '2 minutes'"
prova W1b_fonster_utan_tak "$BEDOM" "k.prov_start_at + interval '3 minutes'" "k.prov_start_at + interval '30 minutes'"
prova W2_undre_grans_created_at "$BEDOM" "and x.created_at >= k.prov_start_at" "and x.created_at >= k.created_at" 1
prova W3_provet_toms_inte "$PUBL" "webblasarprov = null, webblasarprov_at = null" \
  "webblasarprov = webblasarprov, webblasarprov_at = webblasarprov_at" 1
prova W4_prov_start_behalls "$PUBL" "prov_start_at = case when p_vercel = 'klar' then now() end," \
  "prov_start_at = coalesce(prov_start_at, case when p_vercel = 'klar' then now() end)," 1
prova besok_utan_nyckel "$BEDOM" "and x.utm ->> 'content' = k.nyckel" ''
echo "mutationsprov 380: $n/$v"
[ "$n" = "$v" ] || fel "$n av $v mutationer fångades"

# 6
mig "$A" "$A380" || { cat "$TMP/mig.err" >&2; fel "återställningen föll"; }
avtryck "$A" "$TMP/ater1.sql"
diff -u "$FORE" "$TMP/ater1.sql" >"$TMP/diff1" || { head -40 "$TMP/diff1" >&2; fel "avtrycket efter återställningen skiljer sig från före-läget"; }
[ "$(kalla "$A")" = "$FORE_MD5" ] || fel "bedömningen efter återställningen är inte 376:s"
mig "$A" "$A380" || { cat "$TMP/mig.err" >&2; fel "en andra återställning föll"; }
avtryck "$A" "$TMP/ater2.sql"
cmp -s "$TMP/ater1.sql" "$TMP/ater2.sql" || fel "en andra återställning ändrade schemat"
[ "$(monster "$A" "$ST376")" = 1111111111 ] || fel "376:s självtest efter återställningen är $(monster "$A" "$ST376")"
mig "$A" "$M380" || { cat "$TMP/mig.err" >&2; fel "380 igen efter återställningen föll"; }
avtryck "$A" "$TMP/igen.sql"
diff -u "$EFTER" "$TMP/igen.sql" >"$TMP/diff2" || { head -40 "$TMP/diff2" >&2; fel "380 igen gav ett annat avtryck"; }
[ "$(monster "$A" "$ST")" = 1111 ] || fel "självtestet efter 380 igen är $(monster "$A" "$ST")"
echo "380 ok: återställningen ger före-lägets avtryck ($(wc -l < "$FORE") rader), en andra gång ändrar ingenting, 380 igen ger samma avtryck och 4/4"
echo "380: alla prov gröna"
