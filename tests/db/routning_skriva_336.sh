#!/bin/sh
# 336: routningsdata i klassen skriva (M1): gpt-6.1-sol ut, gpt-6-luna sist. Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt.
# $1 kedjans databas (mall), $2 303:s migration, $3 335:s migration (kedjan har 303 och 335 bara i kastbara kopior; drift
# har dem). Före 336 står sol i skriva exakt en gång och luna inte alls, och 225:s, 244:s och 241:s självtester är driftens. Utan
# 335, med en okänd källa (225, 244 eller 241), med sol två gånger och med luna redan i skriva stoppar 336 innan något ändras. Mutation före
# 336: driftens 225-, 244- och 241-självtester blir röda när luna står sist i skriva. 336 två gånger: sol borta, luna sist, skriva tät med
# samma inbördes ordning, övriga klasser orörda, 336:s självtest 6/6 och inga nya röda sviter. Mutationer: sol tillbaka,
# luna borta och lunas pris inaktivt gör 336:s självtest rött. Återställningen ger exakt före-läget (id, ordning,
# updated_at) och driftens källor; en andra gång ändrar ingenting; en okänd källa stoppar den. 336 igen ger samma läge.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
M303=${2:-}
M335=${3:-}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '336 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_skriva336_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M336="$REPO/supabase/migrations/336_routning_skriva_luna.sql"
A336="$REPO/supabase/rollback/336_routning_skriva_luna.sql"
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "336 FEL: $1" >&2; exit 1; }
[ -n "$M303" ] || fel '303 saknas'
[ -n "$M335" ] || fel '335 saknas'
createdb --template="$BASE" -- "$DB"
$Q -d "$DB" -f "$M303" >/dev/null 2>&1 || fel '303 gick inte att köra i kopian'
createdb --template="$DB" -- "${DB}_x"   # kopia med 303 men utan 335, för stoppet nedan
$Q -d "$DB" -f "$M335" >/dev/null 2>&1 || fel '335 gick inte att köra i kopian'

# Läget: skriva rad för rad (ordning, modell, id, updated_at), övriga klasser som md5, och självtesternas källor.
skriva() { $Q -At -d "$1" -c "select string_agg(ordning || ':' || provider || '/' || model || ':' || id || ':' || extract(epoch from updated_at), ' ' order by ordning)
  from zeus_routing where klass = 'skriva'"; }
# Samma utan lunas id och updated_at (en ny körning efter återställningen lägger en ny rad).
skriva_utan_luna_id() { $Q -At -d "$1" -c "select string_agg(case when model = 'gpt-6-luna' then ordning || ':' || provider || '/' || model
  else ordning || ':' || provider || '/' || model || ':' || id || ':' || extract(epoch from updated_at) end, ' ' order by ordning)
  from zeus_routing where klass = 'skriva'"; }
ovriga() { $Q -At -d "$1" -c "select md5(string_agg(klass || ':' || ordning || ':' || provider || '/' || model || ':' || id || ':' || updated_at, ',' order by klass, ordning))
  from zeus_routing where klass <> 'skriva'"; }
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure)) || ' '
  || coalesce((select p.proacl::text from pg_proc p where p.oid = 'zeus_selftest_nya_leverantorer_225()'::regprocedure), '') || ' '
  || md5(pg_get_functiondef('zeus_selftest_openai_aistudio_244()'::regprocedure)) || ' '
  || coalesce((select p.proacl::text from pg_proc p where p.oid = 'zeus_selftest_openai_aistudio_244()'::regprocedure), '') || ' '
  || md5(pg_get_functiondef('zeus_selftest_utan_sparr_241()'::regprocedure)) || ' '
  || coalesce((select p.proacl::text from pg_proc p where p.oid = 'zeus_selftest_utan_sparr_241()'::regprocedure), '') || ' '
  || (to_regprocedure('zeus_selftest_routning_skriva_336()') is not null)"; }
antal() { $Q -At -d "$1" -c "select count(*) filter (where model = 'gpt-6.1-sol') || '/' || count(*) filter (where model = 'gpt-6-luna')
  from zeus_routing where klass = 'skriva' and provider = 'openai'"; }
SVITER='nya_leverantorer_225 utan_sparr_241 leverantorsborttag_303 kontrollprov_335 incidentverktyg_266 openai_aistudio_244 skriva_tak incidenter_261 provbank_293 modellbudget trappan_227 kvitto_startvag_287 modellanslutning_273 installningar'
roda() {
  for s in $SVITER; do
    r=$($Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_$s()" 2>/dev/null) || r=fel
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
t225() { $Q -At -d "$1" -c "select ok from zeus_selftest_nya_leverantorer_225() offset 1 limit 1"; }
t244() { $Q -At -d "$1" -c "select ok from zeus_selftest_openai_aistudio_244() offset 2 limit 1"; }
t241() { $Q -At -d "$1" -c "select ok from zeus_selftest_utan_sparr_241() offset 2 limit 1"; }
sjalv() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_routning_skriva_336()) x"; }

# 1. Före-läget: sol i skriva en gång, luna inte, driftens 225-, 244- och 241-källor, och vilka sviter som redan är röda.
test "$(antal "$DB")" = 1/0 || fel "skriva har inte sol en gång och luna noll gånger: $(antal "$DB")"
K0=$(skriva "$DB"); O0=$(ovriga "$DB"); S0=$(kallor "$DB")
case "$S0" in "c75db63e6d1c349f0f4abd1838519775 {postgres=X/postgres} 8d0cea0b8d0fa5d673aaeb3fc6545b94 {postgres=X/postgres} 3901606676b8c8d1a8ef20a5cc3e3efd {postgres=X/postgres} false") ;; *) fel "driftens källor saknas: $S0" ;; esac
test "$(t225 "$DB")" = t || fel '225:s test 2 är inte grönt före 336'
test "$(t244 "$DB")" = t || fel '244:s test 3 är inte grönt före 336'
test "$(t241 "$DB")" = t || fel '241:s test 3 är inte grönt före 336'
R0=$(roda "$DB")
echo "336 OK: före-läget: sol i skriva, luna inte, driftens 225-, 244- och 241-källor; röda sviter före 336: ${R0:-inga}"

# 2. Stopp innan något ändras: utan 335, med en okänd källa, med sol två gånger och med luna redan i skriva.
stopp() {  # $1 databas, $2 fil, $3 väntad text
  k=$(skriva "$1"); o=$(ovriga "$1"); s=$(kallor "$1")
  if $Q -d "$1" -f "$2" >"$TMP/stopp" 2>&1; then fel "$(basename "$2") stoppade inte"; fi
  grep -qF "$3" "$TMP/stopp" || fel "fel stopp: $(grep ERROR "$TMP/stopp" | head -1)"
  test "$(skriva "$1")" = "$k" || fel 'skriva ändrades före stoppet'
  test "$(ovriga "$1")" = "$o" || fel 'en annan klass ändrades före stoppet'
  test "$(kallor "$1")" = "$s" || fel 'en källa ändrades före stoppet'
}
stopp "${DB}_x" "$M336" '336 kräver 225, 241, 244, 266, 273, 279, 303 och 335; ingenting ändrat'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$M336" 'okänd källa för zeus_selftest_nya_leverantorer_225()'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_openai_aistudio_244()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$M336" 'okänd källa för zeus_selftest_openai_aistudio_244()'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_utan_sparr_241()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$M336" 'okänd källa för zeus_selftest_utan_sparr_241()'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "insert into zeus_routing (klass, ordning, provider, model) select 'skriva', max(ordning) + 1, 'openai', 'gpt-6.1-sol' from zeus_routing where klass = 'skriva'" >/dev/null
stopp "${DB}_x" "$M336" 'sol står 2 och luna 0 gånger i skriva'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "insert into zeus_routing (klass, ordning, provider, model) select 'skriva', max(ordning) + 1, 'openai', 'gpt-6-luna' from zeus_routing where klass = 'skriva'" >/dev/null
stopp "${DB}_x" "$M336" 'skriva ska ha sol en gång och luna inte alls före 336 (sol 1, luna 1)'
dropdb -- "${DB}_x"
echo '336 OK: utan 335, med en okänd källa, med sol två gånger och med luna redan i skriva stoppar 336 innan något ändras (6/6)'

# 3. Mutation före 336: driftens 225-självtest (test 2), 244-självtest (test 3) och 241-självtest (test 3) blir röda om luna bara läggs sist i skriva.
m=$($Q -At -d "$DB" -c "begin" -c "insert into zeus_routing (klass, ordning, provider, model) select 'skriva', max(ordning) + 1, 'openai', 'gpt-6-luna' from zeus_routing where klass = 'skriva'" \
     -c "select (select ok from zeus_selftest_nya_leverantorer_225() offset 1 limit 1) || '/' || (select ok from zeus_selftest_openai_aistudio_244() offset 2 limit 1) || '/' || (select ok from zeus_selftest_utan_sparr_241() offset 2 limit 1)" -c "rollback" 2>/dev/null)
test "$m" = false/false/false || fel "225:s, 244:s eller 241:s självtest såg inte att deepseek inte längre står sist ($m)"
echo '336 OK: mutation: utan 336:s ändringar blir 225:s, 244:s och 241:s självtester röda när luna står sist i skriva'

# 4. 336 två gånger: sol borta, luna sist, skriva tät med samma inbördes ordning, övriga klasser orörda, självtesterna.
$Q -d "$DB" -f "$M336" >/dev/null
K1=$(skriva "$DB")
$Q -d "$DB" -f "$M336" >/dev/null
test "$(skriva "$DB")" = "$K1" || fel 'en andra körning av 336 ändrade skriva'
test "$(antal "$DB")" = 0/1 || fel "fel antal sol/luna i skriva efter 336: $(antal "$DB")"
test "$(ovriga "$DB")" = "$O0" || fel 'en annan klass ändrades'
v0=$(printf '%s\n' $K0 | grep -v 'openai/gpt-6.1-sol' | cut -d: -f2-3 | tr '\n' ' ')
v1=$(printf '%s\n' $K1 | grep -v 'openai/gpt-6-luna' | cut -d: -f2-3 | tr '\n' ' ')
test "$v0" = "$v1" || fel "skrivas inbördes ordning ändrades: $v0 / $v1"
n1=$(printf '%s\n' $K1 | wc -l)
o1=$(printf '%s\n' $K1 | cut -d: -f1 | tr '\n' ' ')
test "$o1" = "$(seq 1 "$n1" | tr '\n' ' ')" || fel "skriva är inte tät: $o1"
test "$(printf '%s\n' $K1 | tail -1 | cut -d: -f2)" = openai/gpt-6-luna || fel "luna står inte sist: $K1"
S1=$(kallor "$DB")
test "$S1" = 'bba5ed7c425043ad5693cd8a874e6a36 {postgres=X/postgres} 7a71a81a73b0e0dd15ce9d442e13d211 {postgres=X/postgres} 4553b1388d5e32aa406a69ee4cdb2d91 {postgres=X/postgres} true' || fel "fel källor efter 336: $S1"
test "$(sjalv "$DB")" = 111111 || fel "336:s självtest $(sjalv "$DB"): $($Q -At -d "$DB" -c "select test || ': ' || detalj from zeus_selftest_routning_skriva_336() where not ok")"
test "$(t225 "$DB")" = t || fel '225:s test 2 är inte grönt efter 336'
test "$(t244 "$DB")" = t || fel '244:s test 3 är inte grönt efter 336'
test "$(t241 "$DB")" = t || fel '241:s test 3 är inte grönt efter 336'
R1=$(roda "$DB")
test "$R1" = "$R0" || fel "röda efter 336: ${R1:-inga} (före: ${R0:-inga})"
echo "336 OK: 336 två gånger: sol borta, luna sist, skriva tät (1..$n1) i samma inbördes ordning, övriga klasser orörda, 336:s självtest 6/6, inga nya röda"

# 5. Mutationer efter 336: sol tillbaka i skriva, luna borta och lunas pris inaktivt gör 336:s självtest rött.
mut() {  # $1 SQL, $2 väntat mönster, $3 namn
  m=$($Q -At -d "$DB" -c "begin" -c "$1" \
       -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_routning_skriva_336()) x" -c "rollback" 2>/dev/null | tail -1)
  test "$m" = "$2" || fel "$3 fångades inte som väntat ($m, väntat $2)"
}
mut "insert into zeus_routing (klass, ordning, provider, model) select 'skriva', max(ordning) + 1, 'openai', 'gpt-6.1-sol' from zeus_routing where klass = 'skriva'" 001011 'sol tillbaka i skriva'
mut "delete from zeus_routing where klass = 'skriva' and model = 'gpt-6-luna'" 101001 'luna borta ur skriva'
mut "update zeus_model_prices set aktiv = false where provider = 'openai' and model = 'gpt-6-luna'" 111001 'lunas pris inaktivt'
echo '336 OK: mutationer: sol tillbaka, luna borta och lunas pris inaktivt gör 336:s självtest rött (3/3)'

# 6. Återställningen: en okänd källa stoppar; sedan exakt före-läget och driftens källor; en andra gång ändrar ingenting.
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_openai_aistudio_244()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A336" 'okänd källa för zeus_selftest_openai_aistudio_244()'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_utan_sparr_241()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A336" 'okänd källa för zeus_selftest_utan_sparr_241()'
dropdb -- "${DB}_x"
createdb --template="$DB" -- "${DB}_x"
$Q -d "${DB}_x" -c "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_nya_leverantorer_225()'::regprocedure), 'msg text;', 'msg text; '); end \$m\$" >/dev/null
stopp "${DB}_x" "$A336" 'okänd källa för zeus_selftest_nya_leverantorer_225()'
dropdb -- "${DB}_x"
$Q -d "$DB" -f "$A336" >/dev/null
test "$(skriva "$DB")" = "$K0" || fel "återställningen gav inte före-läget: $(skriva "$DB") / $K0"
test "$(ovriga "$DB")" = "$O0" || fel 'återställningen ändrade en annan klass'
test "$(kallor "$DB")" = "$S0" || fel "återställningen gav fel källor: $(kallor "$DB")"
R2=$(roda "$DB")
test "$R2" = "$R0" || fel "röda efter återställningen: ${R2:-inga} (före: ${R0:-inga})"
$Q -d "$DB" -f "$A336" >/dev/null
test "$(skriva "$DB")" = "$K0" || fel 'en andra återställning ändrade skriva'
test "$(kallor "$DB")" = "$S0" || fel 'en andra återställning ändrade källorna'
echo '336 OK: återställningen ger exakt före-läget (id, ordning, updated_at) och driftens källor, en andra gång ingenting, en okänd källa stoppar den'

# 7. 336 igen efter återställningen (luna får en ny rad sist; allt annat som efter första körningen).
U1=$(printf '%s\n' $K1 | sed 's/^\([0-9]*:openai\/gpt-6-luna\):.*/\1/' | tr '\n' ' ' | sed 's/ $//')
$Q -d "$DB" -f "$M336" >/dev/null
test "$(skriva_utan_luna_id "$DB")" = "$U1" || fel "336 efter återställningen gav ett annat skriva: $(skriva_utan_luna_id "$DB") / $U1"
test "$(sjalv "$DB")" = 111111 || fel "336:s självtest efter ominstallationen: $(sjalv "$DB")"
test "$(roda "$DB")" = "$R0" || fel 'röda efter ominstallationen'
echo '336 OK: 336 efter återställningen ger samma läge, självtestet 6/6'
echo 'antal 7'
