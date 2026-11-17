#!/bin/sh
# 326: Fable 5.1 ur koda-stor. Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall), $2 303:s migration (kedjan har 303 och 325 bara i kastbara kopior; drift har dem).
# Kedjan: 303 och 325 som i drift, plus 325:s driftläge (Fables kort i projekt unavailable). Före 326 står Fable i
# koda-stor exakt en gång och 325:s modellval_uppgift är installerad. Utan 325 och med en okänd källa stoppar 326 innan
# något ändras. 326 två gånger: Fable borta, koda-stor tät med samma inbördes ordning, övriga klasser orörda, 326:s
# självtest 6/6 och inga nya röda sviter. Mutationer: Fable tillbaka i koda-stor gör 326:s självtest rött; 325:s
# modellval_uppgift utan 326:s test 1 blir röd när Fable saknas. Återställningen ger exakt före-läget (id, ordning,
# updated_at) och 325:s källa; en andra gång ändrar ingenting; en okänd källa stoppar den. 326 igen ger samma läge.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
M303=${2:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '326 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_fable326_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M325="$REPO/supabase/migrations/325_robusta_sjalvtester.sql"
M326="$REPO/supabase/migrations/326_fable_bort_koda_stor.sql"
A326="$REPO/supabase/rollback/326_fable_bort_koda_stor.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "326 FEL: $1" >&2; exit 1; }
[ -n "$M303" ] || fel '303 saknas'
createdb --template="$BASE" -- "$DB"
$Q -d "$DB" -f "$M303" >/dev/null 2>&1 || fel '303 gick inte att köra i kopian'
createdb --template="$DB" -- "${DB}_x"   # kopia med 303 men utan 325, för stoppet nedan
$Q -d "$DB" -f "$M325" >/dev/null || fel '325 gick inte att köra i kopian'
d=$($Q -At -d "$DB" -f "$DIR/robusta_sjalvtester_325_driftlage.sql")
case "$d" in driftlage:*) ;; *) fel "driftläget lades inte: $d" ;; esac

# Läget: koda-stor rad för rad (ordning, modell, id, updated_at), övriga klasser som md5, och självtesternas källor.
kodastor() { $Q -At -d "$1" -c "select string_agg(ordning || ':' || provider || '/' || model || ':' || id || ':' || extract(epoch from updated_at), ' ' order by ordning)
  from zeus_routing where klass = 'koda-stor'"; }
ovriga() { $Q -At -d "$1" -c "select md5(string_agg(klass || ':' || ordning || ':' || provider || '/' || model || ':' || id || ':' || updated_at, ',' order by klass, ordning))
  from zeus_routing where klass <> 'koda-stor'"; }
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('zeus_selftest_modellval_uppgift()'::regprocedure)) || ' '
  || coalesce((select p.proacl::text from pg_proc p where p.oid = 'zeus_selftest_modellval_uppgift()'::regprocedure), '') || ' '
  || (to_regprocedure('zeus_selftest_fable_koda_stor_326()') is not null)"; }
fable() { $Q -At -d "$1" -c "select count(*) from zeus_routing where provider = 'anthropic' and model = 'claude-fable-5-1'"; }
SVITER='modellval_uppgift leverantorsborttag_303 provbank_293 modellbudget trappan_227 kvitto_startvag_287 modellanslutning_273 installningar'
roda() {
  for s in $SVITER; do
    r=$($Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_$s()" 2>/dev/null) || r=fel
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
test1() { $Q -At -d "$1" -c "select ok from zeus_selftest_modellval_uppgift() limit 1"; }

# 1. Före-läget: Fable står i koda-stor exakt en gång, 325:s källa, och vilka sviter som redan är röda.
test "$(fable "$DB")" = 1 || fel "Fable står inte exakt en gång i routningen: $(fable "$DB")"
K0=$(kodastor "$DB"); O0=$(ovriga "$DB"); S0=$(kallor "$DB")
case "$S0" in "1ef1b060efb1240328e3abadb282ef25 {postgres=X/postgres,service_role=X/postgres} false") ;; *) fel "325:s källa saknas: $S0" ;; esac
case "$K0" in *anthropic/claude-fable-5-1*) ;; *) fel 'Fable saknas i koda-stor' ;; esac
test "$(test1 "$DB")" = t || fel '325:s test 1 är inte grönt före 326'
R0=$(roda "$DB")
echo "326 OK: före-läget: Fable i koda-stor, 325:s källa; röda sviter före 326: ${R0:-inga}"

# 2. Stopp innan något ändras: utan 325, och med en okänd källa.
stopp() {  # $1 databas, $2 fil, $3 väntad text
  k=$(kodastor "$1"); s=$(kallor "$1")
  if $Q -d "$1" -f "$2" >"$TMP/stopp" 2>&1; then fel "$(basename "$2") stoppade inte"; fi
  grep -q "$3" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1)"
  test "$(kodastor "$1")" = "$k" || fel 'routningen ändrades före stoppet'
  test "$(kallor "$1")" = "$s" || fel 'en källa ändrades före stoppet'
}
stopp "${DB}_x" "$M326" 'okänd källa för zeus_selftest_modellval_uppgift() (md5 d75fe8b07c1b88820078f99e6728724d); 325 ska vara installerad'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_modellval_uppgift()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$M326" 'okänd källa för zeus_selftest_modellval_uppgift()'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "insert into zeus_routing (klass, ordning, provider, model) select 'granska', max(ordning) + 1, 'anthropic', 'claude-fable-5-1' from zeus_routing where klass = 'granska'" >/dev/null
stopp "${DB}_x" "$M326" 'Fable 5.1 står i en annan klass än koda-stor'
dropdb -- "${DB}_x"
echo '326 OK: utan 325, med en okänd källa och med Fable i en annan klass stoppar 326 innan något ändras (3/3)'

# 3. Mutation före 326: 325:s modellval_uppgift (test 1) blir röd om Fable bara tas bort ur routningen.
m=$($Q -At -d "$DB" -c "begin" -c "delete from zeus_routing where klass = 'koda-stor' and model = 'claude-fable-5-1'" \
     -c "select ok from zeus_selftest_modellval_uppgift() limit 1" -c "rollback" 2>/dev/null)
test "$m" = f || fel "325:s test 1 såg inte att Fable saknas ($m)"
echo '326 OK: mutation: utan 326:s test 1 blir modellval_uppgift röd när Fable saknas'

# 4. 326 två gånger: Fable borta, koda-stor tät med samma inbördes ordning, övriga klasser orörda, självtesterna.
$Q -d "$DB" -f "$M326" >/dev/null
K1=$(kodastor "$DB")
$Q -d "$DB" -f "$M326" >/dev/null
test "$(kodastor "$DB")" = "$K1" || fel 'en andra körning av 326 ändrade koda-stor'
test "$(fable "$DB")" = 0 || fel 'Fable står kvar i routningen'
test "$(ovriga "$DB")" = "$O0" || fel 'en annan klass ändrades'
v0=$(printf '%s\n' $K0 | grep -v claude-fable-5-1 | cut -d: -f2-3 | tr '\n' ' ')
v1=$(printf '%s\n' $K1 | cut -d: -f2-3 | tr '\n' ' ')
test "$v0" = "$v1" || fel "koda-stors inbördes ordning ändrades: $v0 / $v1"
o1=$(printf '%s\n' $K1 | cut -d: -f1 | tr '\n' ' ')
n1=$(printf '%s\n' $K1 | wc -l)
test "$o1" = "$(seq 1 "$n1" | tr '\n' ' ')" || fel "koda-stor är inte tät: $o1"
test "$(kallor "$DB")" = '88ede4b694194c77024174db6efd86d0 {postgres=X/postgres,service_role=X/postgres} true' || fel "fel källor efter 326: $(kallor "$DB")"
r=$($Q -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_fable_koda_stor_326()")
test "$r" = 6/6 || fel "326:s självtest $r: $($Q -At -d "$DB" -c "select test || ': ' || detalj from zeus_selftest_fable_koda_stor_326() where not ok")"
k=$($Q -At -d "$DB" -c "select detalj from zeus_selftest_fable_koda_stor_326() offset 3 limit 1")
test "$k" = 'ok (1 kort i projekt)' || fel "kortdelen prövade inte Fables kort: $k"
test "$(test1 "$DB")" = t || fel '326:s test 1 i modellval_uppgift är inte grönt'
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "röda efter 326: ${R1:-inga} (före: ${R0:-inga})"
echo "326 OK: 326 två gånger: Fable borta, koda-stor tät (1..$n1) i samma inbördes ordning, övriga klasser orörda, 326:s självtest 6/6, inga nya röda"

# 5. Mutationer efter 326: Fable tillbaka i koda-stor, och ett Fable-lås i projekt, gör 326:s självtest rött.
m=$($Q -At -d "$DB" -c "begin" -c "insert into zeus_routing (klass, ordning, provider, model) select 'koda-stor', max(ordning) + 1, 'anthropic', 'claude-fable-5-1' from zeus_routing where klass = 'koda-stor'" \
     -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_fable_koda_stor_326()) x" -c "rollback" 2>/dev/null)
test "$m" = 010011 || fel "Fable tillbaka i koda-stor fångades inte av del 1, 3 och 4 ($m)"
m=$($Q -At -d "$DB" -c "begin" \
     -c "insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till) select id, 'koda-stor', 'anthropic', 'claude-fable-5-1', 'prov 326', now() + interval '1 hour' from zeus_workspaces where slug = 'projekt'" \
     -c "select count(*) filter (where not ok) from zeus_selftest_fable_koda_stor_326()" -c "rollback" 2>/dev/null)
test "$m" = 1 || fel "ett Fable-lås i projekt fångades inte ($m)"
echo '326 OK: mutationer: Fable tillbaka i koda-stor och ett Fable-lås i projekt gör 326:s självtest rött (2/2)'

# 6. Återställningen: en okänd källa stoppar; sedan exakt före-läget och 325:s källa; en andra gång ändrar ingenting.
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_modellval_uppgift()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A326" 'okänd källa för zeus_selftest_modellval_uppgift()'
dropdb -- "${DB}_x"
$Q -d "$DB" -f "$A326" >/dev/null
test "$(kodastor "$DB")" = "$K0" || fel "återställningen gav inte före-läget: $(kodastor "$DB")"
test "$(ovriga "$DB")" = "$O0" || fel 'återställningen ändrade en annan klass'
test "$(kallor "$DB")" = "$S0" || fel "återställningen gav fel källor: $(kallor "$DB")"
R2=$(roda "$DB")
test "$R2" = "$R0" || fel "röda efter återställningen: ${R2:-inga} (före: ${R0:-inga})"
$Q -d "$DB" -f "$A326" >/dev/null
test "$(kodastor "$DB")" = "$K0" || fel 'en andra återställning ändrade koda-stor'
test "$(kallor "$DB")" = "$S0" || fel 'en andra återställning ändrade källorna'
echo '326 OK: återställningen ger exakt före-läget (id, ordning, updated_at) och 325:s källa, en andra gång ingenting, en okänd källa stoppar den'

# 7. 326 igen efter återställningen.
$Q -d "$DB" -f "$M326" >/dev/null
test "$(kodastor "$DB")" = "$K1" || fel '326 efter återställningen gav ett annat koda-stor'
r=$($Q -At -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_fable_koda_stor_326()")
test "$r" = 6/6 || fel "326:s självtest efter ominstallationen: $r"
test "$(roda "$DB")" = "$R0" || fel 'röda efter ominstallationen'
echo '326 OK: 326 efter återställningen ger samma läge, självtestet 6/6'
echo 'antal 7'
