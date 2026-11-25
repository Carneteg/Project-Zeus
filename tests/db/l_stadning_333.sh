#!/bin/sh
# 333: L-städningen 2026-11-17 (rad 7-11 och 14-15) och E2E-fynd 1 (repots CHECK). Bara kastbara lokala databaser
# (zeus_selftest*). Inga nycklar, inga anrop utåt. Rad 12, 13 och 16 och grindens toppnycklar hör till Codex 332
# (baslinjeflödet: 318, 319, 328 och 237:s vakt); 333 rör ingen av dess funktioner.
# $1 kedjans databas (mall), $2 303:s, $3 319:s, $4 325:s, $5 326:s och $6 328:s migration (kedjan har dem bara i
# kastbara kopior; drift har dem). 330 hoppas också över i selftest.sh-loopen och läggs här. Kedjan i kopian: 303, 319,
# 325, 326, 328 och 330 som i drift. Finns Codex 332 (332_kort_startunderlag.sql) i kedjan läggs den efter 328 och
# före 330. 333:s nio källor är då oförändrade, eftersom mängderna är disjunkta (test_migration_333 jämför namnen), och
# steg 6 prövar den andra ordningen: 333 först och 332 sedan, och 333:s självtest efter båda.
# 1. Före 333: de nio källorna har driftens md5(pg_get_functiondef) (lästa med SELECT i drift 2026-11-17; 330:s två
#    uppmätta på PG16), kommentaren och villkoret är driftens, och 250:s villkor nekar Carneteg/Mingle.
# 2. Stopp innan något ändras: utan 330, med en okänd källa och ett okänt villkor.
# 3. 333 två gånger: självtestet 9/9 och de berörda sviterna (318-331, 237, 250, 269) gröna, inga nya röda.
# 4. Mutationer: driftens kropp för var och en av de nio funktionerna, 327:s kommentar och 250:s villkor gör var sin
#    del av självtestet röd.
# 5. Återställningen stannar när en rad bara uppfyller 333:s villkor; annars ger den exakt före-läget, en andra gång
#    ändrar ingenting, och 333 igen ger 9/9. Återställningen körs med psql -1, som i drift.
# 6. Bara med Codex 332 i kedjan: i en kopia utan 332 går 330 och 333 först och 332 sedan; båda installeras och 333:s
#    självtest är 9/9 efter båda.
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo '333 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_l333_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
M330="$REPO/supabase/migrations/330_kallrepo_import_las.sql"
M333="$REPO/supabase/migrations/333_l_stadning.sql"
A333="$REPO/supabase/rollback/333_l_stadning.sql"
C332="$REPO/supabase/migrations/332_kort_startunderlag.sql"   # Codex (PR #884); bara när den finns i kedjan
TMP=$(mktemp -d)
cleanup() { dropdb --if-exists -- "$DB" || true; dropdb --if-exists -- "${DB}_x" || true; dropdb --if-exists -- "${DB}_k" || true; dropdb --if-exists -- "${DB}_o" || true; rm -rf "$TMP"; }
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "333 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; }
for m in "${2:-}" "${3:-}" "${4:-}" "${5:-}" "${6:-}"; do [ -n "$m" ] || fel 'en av 303, 319, 325, 326 och 328 saknas'; done
kopia "$BASE" "$DB"
for m in "$2" "$3" "$4" "$5" "$6"; do $Q -d "$DB" -f "$m" >/dev/null 2>&1 || fel "$(basename "$m") gick inte att köra i kopian"; done
if [ -f "$C332" ]; then
  kopia "$DB" "${DB}_o"   # utan 332, för den andra ordningen i steg 6
  $Q -d "$DB" -f "$C332" >/dev/null 2>&1 || fel '332 (Codex) gick inte att köra i kopian'
  echo '333 OK: Codex 332 ligger i kopian före 330 och 333'
fi
kopia "$DB" "${DB}_x"   # utan 330, för stoppet nedan
$Q -d "$DB" -f "$M330" >/dev/null 2>&1 || fel '330 gick inte att köra i kopian'

# Källorna (signatur:md5) i fast ordning, och villkoret och kommentaren.
KALLOR="'zeus_selftest_incidenter_261()','zeus_fore261_selftest_beslutsrouting_253()','zeus_selftest_styrkontrakt()',
  'zeus_selftest_fable_koda_stor_326()','zeus_selftest_modellval_uppgift()',
  'zeus_byggplan_ur_uppdrag()','zeus_byggplan_kalla_327(jsonb)','zeus_selftest_byggplan_repo_327()',
  'zeus_selftest_kallrepo_import_330()'"
kallor() { $Q -At -d "$1" -c "select string_agg(split_part(s, '(', 1) || ':' || coalesce(md5(pg_get_functiondef(to_regprocedure(s))), 'saknas'), ' ' order by o)
  from unnest(array[$KALLOR]) with ordinality u(s, o)"; }
ovrigt() { $Q -At -d "$1" -c "select md5((select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_repo_lasningar_repo_check'))
  || ' ' || md5(col_description('zeus_byggplaner'::regclass, (select attnum from pg_attribute where attrelid = 'zeus_byggplaner'::regclass and attname = 'repo_orsak')))
  || ' ' || (to_regprocedure('zeus_selftest_l_stadning_333()') is not null)"; }
lage() { echo "$(kallor "$1") $(ovrigt "$1")"; }
DRIFT='zeus_selftest_incidenter_261:e9c7dd8e6f4b6b1ebdb9fac4326bdacb zeus_fore261_selftest_beslutsrouting_253:88d7fd091adb8c7ffc2b64a4e3c260c3 zeus_selftest_styrkontrakt:3d6f6c93b921a5c96eb712f38018e35d zeus_selftest_fable_koda_stor_326:94dc1c09a82a58cf32ec14a9fb242a2c zeus_selftest_modellval_uppgift:88ede4b694194c77024174db6efd86d0 zeus_byggplan_ur_uppdrag:ac7c51febdbd5e3c1392e09658250047 zeus_byggplan_kalla_327:5fd4c8e9997537df45d8f2e9fa06b3f5 zeus_selftest_byggplan_repo_327:b77779fb6b82d24c8b24c7b946340f73 zeus_selftest_kallrepo_import_330:84168eced5083ebc5e0ff7bee6d688dd'
OVRIGT_DRIFT='0873debdfba3656abd7ffa20fff13c07 7976ca4f30212bb858863f4b4ef75caf false'
SVITER='incidenter_261 beslutsrouting_253 styrkontrakt fable_koda_stor_326 modellval_uppgift fortsattning_nekad_328 byggplan_repo_327
  kallrepo_import_330 rapport_uppfoljning_319 baslinje_utfall_331 projektimport_237 kallatkomst_250 utredning_till_beslut_269'
roda() {
  for s in $SVITER; do
    r=$($Q -At -d "$1" -c "select count(*) filter (where ok is true) || '/' || count(*) from zeus_selftest_$s()" 2>/dev/null) || r=fel
    case "$r" in fel|0/0) printf '%s ' "$s" ;; *) [ "${r%/*}" = "${r#*/}" ] || printf '%s ' "$s" ;; esac
  done
}
sjalvtest() { $Q -At -d "$1" -c "select string_agg(case when ok then '.' else 'R' end, '' order by n)
  from (select ok, row_number() over () n from zeus_selftest_l_stadning_333()) x"; }

# 1. Före-läget: driftens källor; 250:s villkor nekar ett importerat repo med versaler.
test "$(kallor "$DB")" = "$DRIFT" || fel "källorna före 333 är inte driftens: $(kallor "$DB")"
test "$(ovrigt "$DB")" = "$OVRIGT_DRIFT" || fel "villkor eller kommentar före 333: $(ovrigt "$DB")"
test "$($Q -At -d "$DB" -c "select 'Carneteg/Mingle' ~ substring(pg_get_constraintdef(oid) from '''(.*)''') from pg_constraint where conname = 'zeus_repo_lasningar_repo_check'")" = f \
  || fel '250:s villkor godtar Carneteg/Mingle (provet prövar fel sak)'
FORE=$(lage "$DB")
R0=$(roda "$DB")
echo "333 OK: före-läget: driftens nio källor, villkor och kommentar; röda sviter före 333: ${R0:-inga}"

# 2. Stopp innan något ändras (psql -f utan -1: varje sats committas för sig, källkontrollen är den första).
stopp() { # $1 mall, $2 sql före, $3 väntad text
  kopia "$1" "${DB}_k"
  [ -z "$2" ] || $Q -d "${DB}_k" -c "$2" >/dev/null
  f=$(lage "${DB}_k")
  if u=$($Q -d "${DB}_k" -f "$M333" 2>&1); then dropdb -- "${DB}_k"; fel "333 gick igenom ($3)"; fi
  e=$(lage "${DB}_k"); dropdb -- "${DB}_k"
  case "$u" in *"$3"*) ;; *) fel "fel stopp (väntat $3): $(printf '%s' "$u" | grep -m1 ERROR)" ;; esac
  [ "$f" = "$e" ] || fel "läget ändrades vid stoppet ($3)"
}
stopp "${DB}_x" "" 'kräver 325, 326, 327 och 330 i drift (330 saknas)'
stopp "$DB" "do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_styrkontrakt()'::regprocedure), 'limit 1', 'limit  1'); end \$m\$" \
  'okänd källa för zeus_selftest_styrkontrakt()'
stopp "$DB" "alter table zeus_repo_lasningar drop constraint zeus_repo_lasningar_repo_check, add constraint zeus_repo_lasningar_repo_check check (repo ~ '^.+/.+\$')" \
  'okänt villkor zeus_repo_lasningar_repo_check'
dropdb -- "${DB}_x"
echo '333 OK: stopp utan 330, vid okänd källa och okänt villkor; läget oförändrat'

# 3. 333 två gånger.
$Q -d "$DB" -f "$M333" >/dev/null || fel '333 föll'
$Q -d "$DB" -f "$M333" >/dev/null || fel '333 föll den andra gången'
EFTER=$(lage "$DB")
test "$(sjalvtest "$DB")" = '.........' || fel "självtestet efter 333: $(sjalvtest "$DB")"
R1=$(roda "$DB")
for s in $R1; do case " $R0 " in *" $s "*) ;; *) fel "$s blev röd med 333" ;; esac; done
echo "333 OK: 333 två gånger, självtestet 9/9, inga nya röda sviter (${R1:-inga röda})"

# 4. Mutationer: driftens kropp (ur återställningen) för en funktion i taget, och 327:s kommentar och 250:s villkor, var och en i en transaktion som rullas tillbaka.
awk -v d="$TMP" '/^CREATE OR REPLACE FUNCTION public\./ { n++; f = d "/kropp" n ".sql" } f { print > f } /^end \$function\$$/ { close(f); f = "" }' "$A333"
test "$(ls "$TMP"/kropp*.sql | wc -l)" = 9 || fel "återställningen har inte nio kroppar"
mut() { printf '%s\n' 'begin;' "$1" "select string_agg(case when ok then '.' else 'R' end, '' order by n) from (select ok, row_number() over () n from zeus_selftest_l_stadning_333()) x;" 'rollback;' \
  | psql -X -q -At -v ON_ERROR_STOP=1 -d "$DB" 2>&1 | tail -1; }
n=0; v=0
for k in "$TMP"/kropp*.sql; do
  v=$((v + 1)); r=$(mut "$(cat "$k");")
  case "$r" in *R*) n=$((n + 1)) ;; *) echo "mutation $(head -1 "$k") fångades inte: $r" >&2 ;; esac
done
for sql in "comment on column zeus_byggplaner.repo_orsak is 'x';" \
           "alter table zeus_repo_lasningar drop constraint zeus_repo_lasningar_repo_check, add constraint zeus_repo_lasningar_repo_check check (repo ~ '^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[a-z0-9][a-z0-9-]{1,28}[a-z0-9]\$');"; do
  v=$((v + 1)); r=$(mut "$sql")
  case "$r" in *R*) n=$((n + 1)) ;; *) echo "mutation fångades inte: $sql -> $r" >&2 ;; esac
done
test "$n" = "$v" || fel "mutationsprov $n/$v"
test "$(lage "$DB")" = "$EFTER" || fel 'en mutation stod kvar'
echo "333 OK: mutationsprov $n/$v"

# 5. Återställningen: en läsning av Carneteg/Mingle (bara 333:s villkor) stoppar den; annars exakt före-läget.
$Q -d "$DB" -c "insert into board_projects (name, thesis, status) values ('Prov 333 återställning', 'x', 'aktiv')" \
  -c "insert into agent_tasks (goal, workspace_id, status) select '[TEXTLÄGE] Prov 333 återställning.', id, 'cancelled' from zeus_workspaces where slug = 'zeus'" \
  -c "insert into zeus_repo_lasningar (task_id, project_id, repo, status, felklass)
      select (select id from agent_tasks where goal = '[TEXTLÄGE] Prov 333 återställning.'),
             (select id from board_projects where name = 'Prov 333 återställning'), 'Carneteg/Mingle', 'fel', 'ovrigt'" >/dev/null
if u=$($Q -1 -d "$DB" -f "$A333" 2>&1); then fel 'återställningen gick igenom med en rad som bara 333 godtar'; fi
case "$u" in *'uppfyller inte 250:s villkor'*) ;; *) fel "fel stopp i återställningen: $(printf '%s' "$u" | grep -m1 ERROR)" ;; esac
test "$(lage "$DB")" = "$EFTER" || fel 'återställningen ändrade läget trots stoppet'
$Q -d "$DB" -c "delete from zeus_repo_lasningar where repo = 'Carneteg/Mingle'" >/dev/null
$Q -1 -d "$DB" -f "$A333" >/dev/null 2>&1 || fel 'återställningen föll'
test "$(lage "$DB")" = "$FORE" || fel "återställningen gav inte före-läget: $(lage "$DB")"
$Q -1 -d "$DB" -f "$A333" >/dev/null 2>&1 || fel 'återställningen föll den andra gången'
test "$(lage "$DB")" = "$FORE" || fel 'den andra återställningen ändrade läget'
$Q -d "$DB" -f "$M333" >/dev/null || fel '333 föll efter återställningen'
test "$(lage "$DB")" = "$EFTER" && test "$(sjalvtest "$DB")" = '.........' || fel '333 igen gav inte samma läge'
echo '333 OK: återställningen stannar med en rad som bara 333 godtar, ger annars före-läget, en andra gång ändrar ingenting, 333 igen 9/9'

# 6. Den andra ordningen (bara med Codex 332 i kedjan): 330 och 333 först, sedan 332; båda installeras.
if [ -f "$C332" ]; then
  $Q -d "${DB}_o" -f "$M330" >/dev/null 2>&1 || fel '330 gick inte att köra i kopian utan 332'
  $Q -d "${DB}_o" -f "$M333" >/dev/null || fel '333 föll före 332'
  test "$(sjalvtest "${DB}_o")" = '.........' || fel "självtestet efter 333 före 332: $(sjalvtest "${DB}_o")"
  u=$($Q -d "${DB}_o" -f "$C332" 2>&1) || fel "332 (Codex) föll efter 333: $(printf '%s' "$u" | grep -m1 ERROR)"
  test "$($Q -At -d "${DB}_o" -c "select to_regprocedure('zeus_selftest_kort_startunderlag_332()') is not null")" = t || fel '332 installerades inte efter 333'
  test "$(sjalvtest "${DB}_o")" = '.........' || fel "självtestet efter 333 och 332: $(sjalvtest "${DB}_o")"
  test "$(kallor "${DB}_o")" = "$(kallor "$DB")" || fel '333:s källor skiljer mellan ordningarna'
  if [ -f "$REPO/supabase/migrations/338_nattprov_fixturer.sql" ]; then
    $Q -d "${DB}_o" -f "$DIR/nattprov_338.sql" || fel '338:s nattprovsregression föll'
    echo '338 OK: tre driftlika fel reproducerades, rättades och återställdes'
  fi
  dropdb -- "${DB}_o"
  echo '333 OK: 333 före 332 går också: båda installerade, självtestet 9/9 och samma källor i båda ordningarna'
fi

# 353 prövas efter de historiska proven, med 338:s nattprov och 339:s lägeslogik.
$Q -d "$DB" -f "$REPO/supabase/migrations/338_nattprov_fixturer.sql" >/dev/null
$Q -d "$DB" -f "$REPO/supabase/migrations/339_stopp_aldrig_tyst.sql" >/dev/null
M353="$REPO/supabase/migrations/359_byggplan_jsonblock.sql"
A353="$REPO/supabase/rollback/359_byggplan_jsonblock.sql"
prov353() {
  $Q -d "$DB" -f "$M353"
  $Q -d "$DB" <<'SQL'
do $prov$
declare
  antal integer;
  fel text;
begin
  select count(*), string_agg(test || ': ' || detalj, ', ') filter (where ok is distinct from true)
    into antal, fel from zeus_selftest_byggplan_jsonblock_353();
  if antal <> 9 or fel is not null then
    raise exception '353: % fall, fel: %', antal, coalesce(fel, 'inga');
  end if;
  if exists (select 1 from zeus_selftest_byggplan_repo_327() where ok is distinct from true)
     or exists (select 1 from zeus_selftest_kallrepo_import_330() where ok is distinct from true)
     or exists (select 1 from zeus_selftest_l_stadning_333() where ok is distinct from true) then
    raise exception '353: ett tidigare byggplan- eller repoprov föll';
  end if;
end $prov$;
SQL
}
lage353() {
  local_mal=$($Q -At -d "$DB" -c "select md5(pg_get_functiondef('zeus_byggplan_planeringsmal(uuid)'::regprocedure))")
  echo "$(lage "$DB") $local_mal"
}
FORE353=$(lage353)
prov353
$Q -d "$DB" -f "$DIR/byggplan_jsonblock_353.sql"
$Q -d "$DB" -f "$DIR/byggplan_baslinje_kedja.sql"
prov353
$Q -1 -d "$DB" -f "$A353"
test "$(lage353)" = "$FORE353" || fel '353:s återställning gav inte före-läget'
test "$($Q -At -d "$DB" -c "select to_regprocedure('zeus_selftest_byggplan_jsonblock_353()') is null")" = t ||
  fel '353:s nya självtest finns kvar efter återställning'
prov353
echo '353 OK: privat parser, nio fall genom slutförandetriggern, två avslag i 339, äldre självtester, omkörning och återställning'
