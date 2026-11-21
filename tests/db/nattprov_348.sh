#!/bin/sh
# 348: nattprovens fixturer för 335 och 261 (rött i drift 2026-11-21 02:15 UTC). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar utöver självtesternas påhittade, inga anrop utåt.
# $1 kedjans databas (mall, utan 348). selftest.sh-kedjan har 303, 319, 325, 326, 328, 330, 332, 333, 335, 336, 339 och 340
# bara i kastbara kopior; saknas 335:s självtest i mallen läggs de på provets kopia i driftens ordning.
# 1. Kopian har driftens två källor (md5(pg_get_functiondef), lästa med SELECT i drift 2026-11-21).
# 2. Driftens läge (nattprov_348_fixtur.sql): trafik utan kvitto på varje skrivväg i zeus och ett verkligt projekt utan
#    nästa steg vars fråga blev inaktuell. Före 348 är 335 röd i del 7-16 (del 17 hoppar över sig själv), 261 röd i del
#    13 och 269 röd i del 4, som i drift.
# 3. Stopp innan något ändras: okänd källa i 335:s och 261:s självtest, ändrad ACL på 261:s.
# 4. Torrkörningens mönster (begin, filen, självtesterna två gånger, rollback): grönt två gånger, ingenting kvar.
# 5. 348 två gånger: samma avtryck, 335 18/18, 261 16/16, 269 5/5; också utan driftens läge (mallens routning).
# 6. Mutationer: varje fixtur borttagen, flytten av driftens skrivvägar borttagen och pausen i 261 borttagen ger rött.
# 7. Återställningen ger exakt före-lägets schema och källor och samma röda delar, en andra gång ändrar ingenting, och
#    348 igen ger efter-läget och grönt.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '348 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_nattprov348_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M348="$REPO/supabase/migrations/348_nattprov_fixturer_335_261.sql"
A348="$REPO/supabase/rollback/348_nattprov_fixturer_335_261.sql"
TMP=$(mktemp -d)
cleanup() {
  for d in "$DB" "${DB}_fore" "${DB}_utan" "${DB}_x"; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "348 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
S335='zeus_selftest_kontrollprov_335()'
S261='zeus_selftest_incidenter_261()'
DRIFT='964ce76f9d3cbbdfbb069a908cf9c1ff a44c29dfad38cf7a4d5e0390321435f4'
NY='0d16e12c09235f71d305d3a69e3fc724 d977a75ab20fdd452de1a0df2d77df34'
kallor() { $Q -At -d "$1" -c "select md5(pg_get_functiondef(to_regprocedure('$S335'))) || ' ' || md5(pg_get_functiondef(to_regprocedure('$S261')))"; }
avtryck() { $Q -At -d "$1" -c "select string_agg(s || '=' || coalesce((select md5(pg_get_functiondef(p.oid)) || '|' || coalesce(p.proacl::text, '')
    || '|' || p.proowner::regrole::text || '|' || p.prosecdef || '|' || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.oid = to_regprocedure(s)), 'saknas'), chr(10) order by o)
  from unnest(array['$S335', '$S261', 'zeus_selftest_utredning_till_beslut_269()', 'zeus_stoppvakt()',
                    'zeus_utredning_kontrollprov_behovs_335(jsonb)', 'zeus_kvitto_startvag_kandidater_335(text)']) with ordinality u(s, o)"; }
monster() { $Q -At -d "$1" -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $2) x"; }
alla() { printf '%s %s %s' "$(monster "$1" "$S335")" "$(monster "$1" "$S261")" "$(monster "$1" 'zeus_selftest_utredning_till_beslut_269()')"; }
GRON='111111111111111111 1111111111111111 11111'
ROD='111111000000000011 1111111111110111 11101'
schema() { pg_dump --schema-only --no-owner -d "$1" | sed '/^\\restrict /d; /^\\unrestrict /d'; }

# 1. Kopian med driftens källor.
kopia "$BASE" "$DB"
if [ "$($Q -At -d "$DB" -c "select to_regprocedure('$S335') is null")" = t ]; then
  for n in 303 319 325 326 328 332 330 333 335 339 340 336; do
    for f in "$REPO"/supabase/migrations/${n}_*.sql; do
      test -f "$f" || fel "migration $n saknas i repot"
      sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$f" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$DB" -f - >/dev/null 2>"$TMP/kedja" \
        || { tail -5 "$TMP/kedja" >&2; fel "$(basename "$f") gick inte att köra i kopian"; }
    done
  done
  echo '348 mallen: 303, 319, 325, 326, 328, 332, 330, 333, 335, 339, 340 och 336 lades på provets kopia'
fi
test "$(kallor "$DB")" = "$DRIFT" || fel "källorna är inte driftens: $(kallor "$DB")"
echo "348 OK: kopian har driftens källor ($DRIFT)"
kopia "$DB" "${DB}_utan"   # mallens routning utan driftens läge

# 2. Driftens läge och före-läget.
$Q -d "$DB" -f "$DIR/nattprov_348_fixtur.sql" >/dev/null 2>"$TMP/fixtur" || { cat "$TMP/fixtur" >&2; fel 'fixturen gick inte att lägga'; }
r=$(alla "$DB")
test "$r" = "$ROD" || fel "före 348 väntades driftens röda delar ($ROD), fick $r"
d=$($Q -At -d "$DB" -c "select string_agg(detalj, ' | ' order by n) from (select detalj, ok, row_number() over () n from zeus_selftest_incidenter_261()) x where not ok")
case "$d" in *'1 nya frågor i proven'*) ;; *) fel "261 del 13 föll av annat skäl: $d" ;; esac
echo "348 OK: före 348 driftens läge: 335 del 7-16 röda, 261 del 13 ($d), 269 del 4"
kopia "$DB" "${DB}_fore"
schema "${DB}_fore" >"$TMP/fore.sql"
FORE=$(avtryck "$DB")

# 3. Stopp innan något ändras.
stopp() {
  # $1 ändring före 348, $2 text i felet. Allt i en transaktion som rullas tillbaka.
  if ut=$( { printf 'begin;\n%s\n' "$1"; cat "$M348"; printf '\nrollback;\n'; } | $Q -d "$DB" 2>&1); then
    fel "348 gick igenom trots: $2"
  fi
  case "$ut" in *"$2"*) ;; *) fel "348 stoppade av annat skäl än '$2': $ut" ;; esac
}
stopp "do \$m\$ begin execute replace(pg_get_functiondef(to_regprocedure('$S335')), 'prov 335 rullas tillbaka', 'prov 335 rullas tillbaka.'); end \$m\$;" \
  "zeus_spärr: 348: public.$S335 har en okänd definition"
stopp "do \$m\$ begin execute replace(pg_get_functiondef(to_regprocedure('$S261')), 'zeus_selftest_261_inre', 'zeus_selftest_261_inre '); end \$m\$;" \
  "zeus_spärr: 348: public.$S261 har en okänd definition"
stopp "grant execute on function $S261 to authenticated;" "zeus_spärr: 348: public.$S261 har en okänd definition eller behörighet"
test "$(avtryck "$DB")" = "$FORE" || fel 'något ändrades trots stoppen'
echo '348 OK: stopp vid okänd källa (335 och 261) och ändrad ACL (261) innan något ändras'

# 4. Torrkörningens mönster: begin, filen, självtesterna två gånger i samma transaktion, raise, rollback.
torr() {
  { printf 'begin;\n'; cat "$M348"
    printf '\n;\ndo $t$\ndeclare r text := %s;\nbegin\n' "''"
    for i in 1 2; do
      printf "  r := r || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_kontrollprov_335())\n"
      printf "       || ' ' || (select count(*) filter (where ok) || '/' || count(*) from public.zeus_selftest_incidenter_261());\n"
    done
    printf "  raise exception 'TORR348:%%', r;\nend \$t\$;\nrollback;\n"; } | $Q -d "$1" 2>&1 || true
}
t=$(torr "$DB" | sed -n 's/.*TORR348:\(.*\)/\1/p')
test "$t" = " 18/18 16/16 18/18 16/16" || fel "torrkörningen: '$t'"
test "$(avtryck "$DB")" = "$FORE" || fel 'torrkörningen lämnade något kvar'
t=$(torr "${DB}_utan" | sed -n 's/.*TORR348:\(.*\)/\1/p')
test "$t" = " 18/18 16/16 18/18 16/16" || fel "torrkörningen utan driftens läge: '$t'"
echo "348 OK: torrkörningens mönster grönt två gånger i samma transaktion ($t), ingenting kvar"

# 5. 348 två gånger.
$Q -1 -d "$DB" -f "$M348" >"$TMP/i1" 2>&1 || { cat "$TMP/i1" >&2; fel '348 gick inte att installera'; }
EFTER=$(avtryck "$DB")
test "$(kallor "$DB")" = "$NY" || fel "källorna efter 348: $(kallor "$DB")"
$Q -1 -d "$DB" -f "$M348" >"$TMP/i2" 2>&1 || { cat "$TMP/i2" >&2; fel '348 gick inte att installera en andra gång'; }
test "$(avtryck "$DB")" = "$EFTER" || fel 'den andra installationen ändrade avtrycket'
test "$(printf '%s\n' "$FORE" | sed -n '3,6p')" = "$(printf '%s\n' "$EFTER" | sed -n '3,6p')" \
  || fel 'en annan funktion än de två självtesterna ändrades'
test "$(printf '%s\n' "$FORE" | sed -n '1,2p' | cut -d'|' -f2-)" = "$(printf '%s\n' "$EFTER" | sed -n '1,2p' | cut -d'|' -f2-)" \
  || fel 'ACL, ägare, security, volatilitet eller search_path ändrades'
r=$(alla "$DB"); test "$r" = "$GRON" || fel "efter 348 med driftens läge: $r"
$Q -1 -d "${DB}_utan" -f "$M348" >/dev/null 2>&1 || fel '348 utan driftens läge'
r=$(alla "${DB}_utan"); test "$r" = "$GRON" || fel "efter 348 utan driftens läge: $r"
echo "348 OK: 348 två gånger (samma avtryck, bara de två självtesterna ändrade), 335 18/18, 261 16/16, 269 5/5, med och utan driftens läge"

# 6. Mutationer i efter-läget, var och en i en transaktion som rullas tillbaka. $1 självtestet, $2 gammal text,
#    $3 ny text, $4 radnummer som ska bli röd i självtestet.
mutera() {
  ut=$($Q -At -d "$DB" -c begin \
    -c "do \$m\$ declare d text := pg_get_functiondef(to_regprocedure('$1')); n text;
        begin n := replace(d, \$a\$$2\$a\$, \$b\$$3\$b\$); if n = d then raise exception 'mutationen ändrade inget'; end if; execute n; end \$m\$" \
    -c "select string_agg(case when ok then '1' else '0' end, '' order by n) from (select ok, row_number() over () n from $1) x" \
    -c rollback 2>&1) || fel "mutationen $5 gick inte att köra: $ut"
  case "$ut" in 1*) ;; *) fel "mutationen $5: $ut" ;; esac
  [ "$(printf '%s' "$ut" | cut -c"$4")" = 0 ] || fel "mutationen $5 fångades inte (rad $4): $ut"
  echo "348 OK: mutationen $5 fångas ($ut)"
}
mutera "$S335" "(1, 'mistral', 'ministral-3b-2512'), " "" 7 'utan ministral-3b (del 7)'
mutera "$S335" "(2, 'mistral', 'ministral-8b-2512'), " "" 8 'utan ministral-8b (del 8)'
mutera "$S335" "(3, 'openai', 'gpt-6.1-sol')," "" 17 'utan gpt-6.1-sol (del 17)'
mutera "$S335" "(3, 'openai', 'gpt-6.1-sol'),
                     (4, 'anthropic', 'claude-sonnet-5-5')) f(n, p, m)" "(3, 'openai', 'gpt-6.1-sol')) f(n, p, m)" 17 'utan claude-sonnet-5-5 (del 17)'
mutera "$S335" "      update zeus_routing set klass = 'research', ordning = ordning + 100000 where klass = 'skriva';
" "" 17 'utan att driftens skrivvägar flyttas undan (del 17)'
mutera "$S261" "      update board_projects set status = 'pausad' where id = any(v_riktiga325);
" "" 13 'utan pausen före stoppvakten (261 del 13)'

# 7. Återställningen.
$Q -1 -d "$DB" -f "$A348" >"$TMP/a1" 2>&1 || { cat "$TMP/a1" >&2; fel 'återställningen gick inte att köra'; }
test "$(avtryck "$DB")" = "$FORE" || fel "återställningen gav inte före-läget: $(avtryck "$DB")"
schema "$DB" | diff "$TMP/fore.sql" - >"$TMP/diff" || { head -20 "$TMP/diff" >&2; fel 'återställningen gav inte före-lägets schema'; }
r=$(alla "$DB"); test "$r" = "$ROD" || fel "efter återställningen väntades före-lägets röda delar, fick $r"
$Q -1 -d "$DB" -f "$A348" >/dev/null 2>&1 || fel 'återställningen en andra gång'
test "$(avtryck "$DB")" = "$FORE" || fel 'återställningen en andra gång ändrade något'
$Q -1 -d "$DB" -f "$M348" >/dev/null 2>&1 || fel '348 efter återställningen'
test "$(avtryck "$DB")" = "$EFTER" || fel '348 efter återställningen gav inte efter-läget'
r=$(alla "$DB"); test "$r" = "$GRON" || fel "348 efter återställningen: $r"
echo "348 OK: återställningen ger före-lägets schema, källor och röda delar, en andra gång ändrar ingenting, 348 igen ger grönt"
echo 'prov 348: ok'
