#!/bin/sh
# 376: leveranskvittot. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas, med 376 installerad i nummerloopen (tests/db/selftest.sh). Allt görs i egna kopior av den.
# $2 (valfri) schemaavtrycket före 376, som kedjan skrev i nummerloopen just före 376.
# 1. Självtestet 10/10 i kedjan.
# 2. Driftlikt: Elpriskollens form (adressen redan registrerad av 081, status vantar, äldre besök utan markör). Ett
#    lyckat webbläsarprov utan ny besöksrad ger inte klar; med sidvisningen som bär kvittots nyckel blir kvittot klart
#    (tests/db/leveranskvitto_376_driftlik.sql).
# 3. Torrkörningens mönster i en kopia före 376 (begin, filen, självtestet, rollback): 10/10 och ingenting kvar.
# 4. Mutationer: utan besöksradens krav, med adressen skriven utan Vercels klar, med ett prov utan priser som räknas och
#    utan slutgiltigheten för ett klart kvitto är självtestet inte 10/10.
# 5. Återställningen är en exakt invers: schemaavtrycket (pg_dump --schema-only) efter återställningen är lika med
#    avtrycket före 376 (i kedjan, $2), en andra återställning ändrar ingenting, 376 igen ger samma avtryck som
#    kedjan efter 376 och självtestet 10/10.
# Går med både sh och bash.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
FORE=${2:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '376 kräver en kastbar testdatabas' >&2; exit 1;; esac
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M376="$REPO/supabase/migrations/376_leveranskvitto.sql"
A376="$REPO/supabase/rollback/376_leveranskvitto.sql"
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "376 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
ST='zeus_selftest_leveranskvitto_376()'
mig() { PGOPTIONS="-c client_min_messages=warning" $Q -1 -d "$1" -f "$2" >/dev/null 2>"$TMP/mig.err"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $ST) x"; }
# Schemaavtrycket: pg_dump --schema-only utan kommentarsrader och pg_dumps slumpade \restrict-rader.
avtryck() { pg_dump --schema-only -d "$1" | grep -v -e '^--' -e '^\\restrict' -e '^\\unrestrict' -e '^$' > "$2"; }
ID=$$

# 387 bygger vidare på 376:s bedömning. Prova 376:s egen återställning och
# mutationer mot dess historiska bedömning, i en kopia utan den senare grinden.
if [ "$($Q -At -d "$BASE" -c "select to_regprocedure('public.zeus_selftest_funktionskvitto_387()') is not null")" = t ]; then
  HISTORISK="${BASE}_lk376h_$ID"
  kopia "$BASE" "$HISTORISK"
  mig "$HISTORISK" "$REPO/supabase/rollback/387_funktionskvitto.sql" \
    || { cat "$TMP/mig.err" >&2; fel "kunde inte förbereda 376:s historiska provbas"; }
  BASE="$HISTORISK"
fi

# 1
m=$(monster "$BASE")
[ "$m" = 1111111111 ] || fel "självtestet i kedjan är $m"
echo "376 ok: självtestet 10/10 i kedjan"

# 2
kopia "$BASE" "${BASE}_lk376d_$ID"
ut=$(PGOPTIONS="-c client_min_messages=notice" $Q -d "${BASE}_lk376d_$ID" -v klassificerat_urval=1 -f "$DIR/leveranskvitto_376_driftlik.sql" 2>&1) \
  || { printf '%s\n' "$ut" >&2; fel "det driftlika provet föll"; }
printf '%s\n' "$ut" | sed -n 's/^.*NOTICE:  //p'
printf '%s\n' "$ut" | grep -q 'driftlik 376: utan besöksrad: status ofullstandig korning gick saknas \["besoksrad"\]' \
  || fel "det driftlika provet visade inte ett ofullständigt kvitto utan besöksrad"
printf '%s\n' "$ut" | grep -q 'driftlik 376: med besöksraden: status klar och 10 av 10 värden' \
  || fel "det driftlika provet blev inte klart med besöksraden"
echo "376 ok: driftlikt prov (utan besöksrad ofullständigt, med besöksraden klart)"
PGDATABASE="${BASE}_lk376d_$ID" python3 "$DIR/projekt_besok_underlag_prov.py"

# 5 (först: kopian efter återställningen är basen för 3)
EFTER="$TMP/efter.sql"; avtryck "$BASE" "$EFTER"
kopia "$BASE" "${BASE}_lk376a_$ID"
A="${BASE}_lk376a_$ID"
mig "$A" "$A376" || { cat "$TMP/mig.err" >&2; fel "återställningen föll"; }
avtryck "$A" "$TMP/ater1.sql"
if [ -n "$FORE" ]; then
  [ -s "$FORE" ] || fel "avtrycket före 376 ($FORE) saknas"
  diff -u "$FORE" "$TMP/ater1.sql" >"$TMP/diff1" || { head -40 "$TMP/diff1" >&2; fel "avtrycket efter återställningen skiljer sig från avtrycket före 376"; }
  echo "376 ok: avtrycket efter återställningen är lika med avtrycket före 376 ($(wc -l < "$FORE") rader)"
fi
cmp -s "$EFTER" "$TMP/ater1.sql" && fel "återställningen ändrade ingenting"
mig "$A" "$A376" || { cat "$TMP/mig.err" >&2; fel "en andra återställning föll"; }
avtryck "$A" "$TMP/ater2.sql"
cmp -s "$TMP/ater1.sql" "$TMP/ater2.sql" || fel "en andra återställning ändrade schemat"
for t in zeus_projekt_leveranskvitton; do
  [ "$($Q -At -d "$A" -c "select to_regclass('public.$t') is null")" = t ] || fel "$t finns kvar efter återställningen"
done
[ "$($Q -At -d "$A" -c "select count(*) from pg_proc where proname in ('zeus_projekt_publicerad_moln', 'zeus_projekt_webblasarprov_moln',
    'zeus_projekt_leveranskvitto_prova', 'zeus_projekt_leveranskvitto_bedom', 'zeus_projekt_leveranskvitto_guard', 'zeus_selftest_leveranskvitto_376')")" = 0 ] \
  || fel "en av 376:s funktioner finns kvar efter återställningen"
echo "376 ok: återställningen tar bort 376:s objekt, och en andra gång ändrar ingenting"

# 3: torrkörningens mönster i en kopia före 376
kopia "$A" "${BASE}_lk376t_$ID"
T="${BASE}_lk376t_$ID"
avtryck "$T" "$TMP/torr_fore.sql"
{ echo 'begin;'; cat "$M376"; echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; \
  echo "select string_agg(case when ok then '1' else '0' end, '') from $ST;"; echo 'rollback;'; } > "$TMP/torr.sql"
torr=$(PGOPTIONS="-c client_min_messages=warning" $Q -At -d "$T" -f "$TMP/torr.sql" 2>"$TMP/torr.err") || { cat "$TMP/torr.err" >&2; fel "torrkörningen föll"; }
[ "$(printf '%s\n' "$torr" | grep -c '^1111111111$')" = 2 ] || fel "torrkörningen gav $torr"
avtryck "$T" "$TMP/torr_efter.sql"
cmp -s "$TMP/torr_fore.sql" "$TMP/torr_efter.sql" || fel "torrkörningen lämnade något kvar"
echo "376 ok: torrkörningen 10/10 två gånger, ingenting kvar"

# 5 (forts.): 376 igen på den återställda kopian
mig "$A" "$M376" || { cat "$TMP/mig.err" >&2; fel "376 igen efter återställningen föll"; }
avtryck "$A" "$TMP/igen.sql"
diff -u "$EFTER" "$TMP/igen.sql" >"$TMP/diff2" || { head -40 "$TMP/diff2" >&2; fel "376 igen gav ett annat avtryck än kedjan efter 376"; }
[ "$(monster "$A")" = 1111111111 ] || fel "självtestet efter 376 igen är $(monster "$A")"
echo "376 ok: 376 igen ger samma avtryck som kedjan och självtestet 10/10"

# 4: mutationer (i en kopia av kedjan; varje mutation ersätter en funktion med en försvagad källa och provar självtestet)
kopia "$BASE" "${BASE}_lk376m_$ID"
M="${BASE}_lk376m_$ID"
n=0; v=0
mutera() {
  # $1 namn, $2 funktion, $3 text som tas bort eller byts, $4 ersättning
  v=$((v + 1))
  ut=$($Q -At -d "$M" -v fn="$2" -v fran="$3" -v till="$4" <<'SQL'
begin;
select case when replace(d, :'fran', :'till') = d then 'select ''mutationen ändrade ingenting'''
            else replace(d, :'fran', :'till') end
  from (select pg_get_functiondef(:'fn'::regprocedure) d) s \gexec
select string_agg(case when ok then '1' else '0' end, '') from zeus_selftest_leveranskvitto_376();
rollback;
SQL
)
  if [ "$ut" = 1111111111 ] || printf '%s\n' "$ut" | grep -q 'mutationen ändrade ingenting'; then
    echo "  mutationen $1 fångas INTE ($ut)" >&2
  else
    n=$((n + 1)); echo "  mutationen $1 fångas av självtestet ($ut)"
  fi
}
mutera utan_besoksrad 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "if v_besok is null then v_saknas := array_append(v_saknas, 'besoksrad'); end if;" ''
mutera url_utan_vercel 'public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)' \
  "if p_vercel = 'klar' and b.url is null then" 'if b.url is null then'
mutera prov_utan_priser 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1" "coalesce((k.webblasarprov ->> 'priser')::int, 0) < 0"
mutera besok_utan_nyckel 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "and x.utm ->> 'content' = k.nyckel" ''
mutera klar_inte_slutgiltig 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "if k.status <> 'klar' then" 'if true then'
mutera annan_adress 'public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)' \
  "if p_adress is null or rtrim(p_adress, '/') <> v_adress then" 'if p_adress is null then'
mutera granskad_utan_godkand 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "case when o.status = 'godkand' and o.verifierad_sha = o.head_sha then" 'case when true then'
mutera besok_fore_provet 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "and x.created_at >= k.prov_start_at" ''
mutera besok_langt_efter 'public.zeus_projekt_leveranskvitto_bedom(uuid)' \
  "and x.created_at <= k.webblasarprov_at + interval '2 minutes'" ''
mutera vem_som_helst 'public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)' \
  "if zeus_request_role() not in ('service_role', '') then" 'if false then'
echo "mutationsprov 376: $n/$v"
[ "$n" = "$v" ] || fel "$n av $v mutationer fångades"
echo "376: alla prov gröna"
