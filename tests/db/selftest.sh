#!/bin/sh
# Kör alla migrationer mot en tom Postgres med stubbar för Supabase och kör
# sedan varje självtest (zeus_selftest_*). Används i GitHub Actions
# (kontrakt.yml, jobbet databas) och lokalt:
#   PGHOST=... PGPORT=... PGUSER=postgres sh tests/db/selftest.sh
# Ersätter inte en Supabase-branch (spec 0.7) men stoppar en trasig migration
# innan den når en branch eller drift.
set -eu
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -v ON_ERROR_STOP=1 -q -X"
# Actions-kostnad 4b (Tobias 2026-11-16): de fristående slutblocken (271:s kopia, 300–318, 319, 320, 315 och 322)
# arbetar bara i egna kastbara kopior av den färdiga kedjan och körs därför parallellt, i fyra grupper (se "4b" nedan).
# Varje grupp är ett underskal med egen fail. Dess utskrift går till en egen fil, som skrivs ut i fast ordning när alla
# grupper är klara. En grupp som slutar med annan status än 0 (fail=1, exit 1 eller ett fel under set -e) ger raden
# "parallellt block NAMN föll (exit N)" på stderr och exit 1 för hela skriptet. Under den parallella delen ansluter
# ingen till $DB: createdb --template kräver att mallen saknar andra sessioner.
# 4b: varje kastbar kopia (createdb --template=MALL -- NAMN) görs med STRATEGY FILE_COPY, en kopia av filerna i stället
# för sida för sida genom WAL (kedjans databas är cirka 60 MB och kopieras ett femtiotal gånger). Som SQL, så att det inte
# beror på klientens version av createdb. Andra former går till createdb som förut.
createdb() {
  if [ "$#" = 3 ] && [ "${1#--template=}" != "$1" ] && [ "$2" = "--" ]; then
    psql -X -q -v ON_ERROR_STOP=1 -d postgres -c "create database \"$3\" template \"${1#--template=}\" strategy file_copy"
  else
    command createdb "$@"
  fi
}
# Delning (2026-11-26, kedjan nådde tidsgränsen 120 minuter utan att något prov föll): SELFTEST_DEL väljer vilken del av
# kedjan som körs. Varje del bygger samma bas (alla migrationer med proven i nummerloopen och självtesterna, fram till "4b").
#   alla (standard, och lokalt): allt, som förut.
#   bas: basen, de parallella blocken (4b) och inget slutprov. De tre samtidighetsproven efter selftest.sh körs mot den.
#   slut-N: basen utan de parallella blocken, och sedan de slutprov som står med N i SLUTPROV.
#   slut-Na, slut-Nb: hälften av slut-N, de prov som dessutom står med bokstaven i UNDERDEL. CI kör dessa åtta.
#   grund: bara basen, och sedan sparas den som basbild i katalogen SELFTEST_BASBILD (se "Basbilden" nedan).
# Basbilden (Tobias 2026-12-08, "Ja, bygg basbilden"): med SELFTEST_BASBILD satt bygger delarna bas och slut-N inte basen
# själva, utan återställer den som jobbet grund byggde från tom databas i samma körning (kontrakt.yml, databasgrund). En
# återställd bas godtas bara om avtrycket för varje databas (roller, katalog och rader, basbild_avtryck) är lika med den byggda;
# annars rött. Delen alla bygger alltid själv, och ingen del läser en bas från en annan körning.
# Slutproven är blocken efter parallella_klara. Vart och ett arbetar bara i egna kastbara kopior av kedjan eller på en egen
# bas, så de är oberoende av varandra och av de parallella blocken. kontrakt.yml kör en del per jobb (matrisen
# databasdel); tests/test_ci_databas_behovs.py håller matrisen, SLUTPROV och blocken lika.
# SLUTPROV: "prov:del". Ett nytt slutprov läggs i den del som har minst att göra (tiderna står i docs/zeus/CI.md) och får
# "if hoppa NNN; then :; elif ..." som de andra. Ett prov som saknas här, står två gånger eller saknar block ger rött.
SLUTPROV="332:4 337:4 339:2 340:4 336:4 341:2 342:4 343:3 344:3 347:4 348:3 349:4 350:3 352:2 420:2 353:3 354:4 355:4 356:2 357:1 358:3 361:1 363:1 364:4 419:4 365:4 366:4 367:1 373:2 375:3 376:3 377:1 412:2 907:2 384:2 385:2 386:4 418:4 389:3 388:4 390:3 395:3 403:3 404:4 405:3 392:3 408:1 399:1 400:1 407:1 383:1 409:2 410:2 415:4 416:2 417:3 421:3 424:3 427:3 423:3 439:3 437:2 428:4 426:4 430:4 440:4 433:1 444:1 449:1 450:1 452:2 453:3 457:3 455:1 487:2 488:3 490:3 434:2 425:4 411:2 401:2"
# UNDERDEL (2026-12-30): "prov:bokstav", vilken halva (a eller b) av sin del i SLUTPROV provet körs i. Varje prov i
# SLUTPROV står här exakt en gång; saknas det, står det två gånger eller har det en annan bokstav stoppar skriptet före databasen,
# i varje del. Ett nytt prov läggs i den lättaste halvan av sin del (tiderna står i docs/zeus/CI.md).
UNDERDEL="332:a 337:a 339:b 340:a 336:b 341:a 342:b 343:b 344:b 347:b 348:a 349:b 350:a 352:a 420:b 353:b 354:a 355:a 356:b 357:b 358:a 361:a 363:a 364:b 419:b 365:b 366:b 367:b 373:b 375:b 376:a 377:b 412:a 907:a 384:a 385:a 386:b 418:b 389:b 388:a 390:a 395:b 403:a 404:a 405:a 392:a 408:a 399:a 400:b 407:b 383:a 409:b 410:b 415:a 416:a 417:b 421:a 424:a 427:b 423:a 439:b 437:a 428:a 426:b 430:b 440:a 433:a 444:b 449:b 450:a 452:a 453:b 457:b 455:b 487:b 488:b 490:b 434:b 425:a 411:b 401:b"
DEL=${SELFTEST_DEL:-alla}
slutdelar=$(printf '%s\n' $SLUTPROV | sed 's/^.*://' | sort -u | tr '\n' ' ')
dubbla=$(printf '%s\n' $SLUTPROV | sed 's/:.*$//' | sort | uniq -d | tr '\n' ' ')
if [ -n "$dubbla" ]; then echo "SLUTPROV: står i mer än en del: $dubbla" >&2; exit 2; fi
underfel=$(printf '%s\n' $UNDERDEL | grep -v -x '[0-9][0-9][0-9]:[ab]' | tr '\n' ' ') || true
if [ -n "$underfel" ]; then echo "UNDERDEL: ska vara prov:a eller prov:b: $underfel" >&2; exit 2; fi
# Varje nummer ska finnas en gång i SLUTPROV (s) och en gång i UNDERDEL (u).
underfel=$({ printf 's %s\n' $SLUTPROV; printf 'u %s\n' $UNDERDEL; } | sed 's/:.*$//' | awk '{ n[$2] = n[$2] $1 } END { for (p in n) if (n[p] != "su") print p }' | sort | tr '\n' ' ')
if [ -n "$underfel" ]; then echo "UNDERDEL och SLUTPROV ska ha samma prov, en gång var: $underfel" >&2; exit 2; fi
case "$DEL" in
  alla|bas|grund) ;;
  slut-[0-9]|slut-[0-9][ab])
    slutdel=${DEL#slut-}
    case " $slutdelar" in *" ${slutdel%[ab]} "*) ;; *) echo "SELFTEST_DEL=$DEL: okänd del (slutdelarna är: $slutdelar, var och en med a och b)" >&2; exit 2 ;; esac ;;
  *) echo "SELFTEST_DEL=$DEL: okänd del (alla, bas, grund, slut-N eller slut-N med a eller b)" >&2; exit 2 ;;
esac
echo "selftest.sh: del $DEL (slutprov: $SLUTPROV)"
slutsedda=""
slutkorda=""
# hoppa NNN: sant när slutprovet NNN hör till en annan del än den som körs. Ett prov som inte står i SLUTPROV körs och ger rött.
hoppa() {
  hoppa_del=""
  for hoppa_p in $SLUTPROV; do
    if [ "${hoppa_p%%:*}" = "$1" ]; then hoppa_del=${hoppa_p#*:}; fi
  done
  hoppa_under=""
  for hoppa_p in $UNDERDEL; do
    if [ "${hoppa_p%%:*}" = "$1" ]; then hoppa_under=${hoppa_p#*:}; fi
  done
  slutsedda="$slutsedda $1"
  if [ -z "$hoppa_del" ]; then
    echo "slutprov $1 står inte i SLUTPROV (tests/db/selftest.sh): lägg det i en del" >&2; fail=1
  elif [ "$DEL" != alla ] && [ "$DEL" != "slut-$hoppa_del" ] && [ "$DEL" != "slut-$hoppa_del$hoppa_under" ]; then
    return 0
  fi
  slutkorda="$slutkorda $1"
  echo "== slutprov $1 (del ${hoppa_del:+slut-}${hoppa_del:-saknas}$hoppa_under) =="
  return 1
}
parallella=""
parallella_klara() {
  for blk in $parallella; do
    if wait "${blk#*:}"; then st_blk=0; else st_blk=$?; fi
    echo "== parallellt block ${blk%%:*} (exit $st_blk) =="
    cat "$PAR/${blk%%:*}.log"
    if [ "$st_blk" != 0 ]; then echo "parallellt block ${blk%%:*} föll (exit $st_blk)" >&2; fail=1; fi
  done
  rm -rf "$PAR"
}

# Basbilden: avtrycket är md5 per databas (utom mallarna och postgres) av det som tests/db/basbild_avtryck.sql
# räknar ut: roller, katalog och varje tabells rader. Det är stabilt genom pg_dumpall och återställning.
basbild_avtryck() {
  # Varje steg kontrolleras för sig: ett fel i en kommandosubstitution eller en pipeline stoppar inte sh av sig självt.
  basbild_dbs=$(psql -X -A -t -v ON_ERROR_STOP=1 -d postgres -c "select datname from pg_database where not datistemplate and datname <> 'postgres' order by 1") || { echo "basbild_avtryck: databaserna gick inte att läsa" >&2; return 1; }
  if [ -z "$basbild_dbs" ]; then echo "basbild_avtryck: inga databaser" >&2; return 1; fi
  basbild_tmp=$(mktemp) || return 1
  for basbild_d in $basbild_dbs; do
    if ! psql -X -A -t -q -v ON_ERROR_STOP=1 -d "$basbild_d" -f tests/db/basbild_avtryck.sql > "$basbild_tmp"; then
      echo "basbild_avtryck: avtrycket för $basbild_d gick inte att räkna" >&2; rm -f "$basbild_tmp"; return 1
    fi
    printf '%s %s\n' "$basbild_d" "$(md5sum < "$basbild_tmp" | cut -d' ' -f1)"
  done
  rm -f "$basbild_tmp"
}
BILD=${SELFTEST_BASBILD:-}
if [ "$DEL" = alla ]; then BILD=""; fi
if [ "$DEL" = grund ] && [ -z "$BILD" ]; then echo "SELFTEST_DEL=grund kräver SELFTEST_BASBILD (katalog för basbilden)" >&2; exit 2; fi
aterstalld=""
if [ -n "$BILD" ] && [ "$DEL" != grund ]; then
  for basbild_fil in kluster.sql variabler.sh avtryck.txt; do
    if [ ! -s "$BILD/$basbild_fil" ]; then echo "basbilden saknar $basbild_fil i $BILD" >&2; exit 1; fi
  done
  # Den som kör (postgres) finns redan i den nya klustret; allt annat skapas av dumpen, och varje fel stoppar.
  # Löparens pg_dumpall kan vara nyare än servern (17 eller senare skriver SET transaction_timeout, som Postgres 16
  # inte känner till; CI-körning 48023485297). Inställningen gäller bara återställningens session och tas bort.
  grep -v -x -e 'CREATE ROLE postgres;' -e 'SET transaction_timeout = 0;' "$BILD/kluster.sql" | psql -X -q -v ON_ERROR_STOP=1 -d postgres -f - >/dev/null
  basbild_nu=$(basbild_avtryck) || { echo "basbilden: avtrycket för den återställda basen gick inte att räkna" >&2; exit 1; }
  if [ "$basbild_nu" != "$(cat "$BILD/avtryck.txt")" ]; then
    echo "basbilden: den återställda basen är inte lika med den byggda" >&2
    printf 'byggd:\n%s\nåterställd:\n%s\n' "$(cat "$BILD/avtryck.txt")" "$basbild_nu" >&2
    exit 1
  fi
  # pg_dumpall tar inte med planerarens statistik; utan den kan proven efter återställningen gå långsammare
  # (granskningen av f870f6f6: slut-4 100 min mot 65–78 med egen bas).
  vacuumdb --all --analyze-only --quiet || { echo "basbilden: analyze efter återställningen misslyckades" >&2; exit 1; }
  . "$BILD/variabler.sh"
  fail=0
  aterstalld=1
  echo "selftest.sh: basen återställd från basbilden ($(grep -c . "$BILD/avtryck.txt") avtryck lika med den byggda)"
fi
if [ -z "$aterstalld" ]; then
if [ "$DEL" = alla ] || [ "$DEL" = bas ] || [ "$DEL" = grund ]; then
  sh "$DIR/baslinje_lageskontroll.sh"
fi
$Q -d postgres -c "drop database if exists $DB" -c "create database $DB"
$Q -d postgres -c "do \$\$ begin
  create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
exception when duplicate_object then null; end \$\$"
# PostgREST:s inloggningsroll som i Supabase (239 prövar ägarens väg med session_user authenticator).
$Q -d postgres -c "do \$\$ begin create role authenticator noinherit nologin;
exception when duplicate_object then null; end \$\$" -c "grant anon, authenticated, service_role to authenticator"
$Q -d "$DB" -f "$DIR/supabase_stubs.sql"

applicera() {
  # pg_cron finns inte i en vanlig Postgres; stubben i supabase_stubs.sql räcker.
  sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$1" | $Q -d "$DB" -f - >/dev/null
  echo "migration ok: $(basename "$1")"
}
# 376: schemaavtrycket (pg_dump --schema-only utan kommentarsrader och pg_dumps slumpade \restrict-rader).
avtryck376() { pg_dump --schema-only -d "$1" | grep -v -e '^--' -e '^\\restrict' -e '^\\unrestrict' -e '^$'; }
# 376: återställningen är en exakt invers. I en kastbar kopia direkt efter 376: avtrycket efter
# supabase/rollback/376_leveranskvitto.sql är lika med avtrycket före 376, och 376 igen ger avtrycket efter 376.
prov376_ater() {
  db376="${DB}_376_ater_$$"
  createdb --template="$DB" -- "$db376"
  efter376="$(mktemp)"; ater376="$(mktemp)"; igen376="$(mktemp)"
  avtryck376 "$DB" > "$efter376"
  st376=0
  if $Q -1 -d "$db376" -f "$REPO/supabase/rollback/376_leveranskvitto.sql" >/dev/null \
     && avtryck376 "$db376" > "$ater376" && diff -u "$fore376" "$ater376" >&2 \
     && $Q -1 -d "$db376" -f "$REPO/supabase/migrations/376_leveranskvitto.sql" >/dev/null \
     && avtryck376 "$db376" > "$igen376" && diff -u "$efter376" "$igen376" >&2; then
    echo "prov 376: återställningen ger avtrycket före 376 ($(wc -l < "$fore376") rader), och 376 igen avtrycket efter"
  else
    st376=1
  fi
  dropdb --if-exists -- "$db376"
  rm -f "$fore376" "$efter376" "$ater376" "$igen376"
  if [ "$st376" != 0 ]; then echo "prov 376: återställningen är inte en exakt invers" >&2; exit 1; fi
}
# 377: samma prov för projektledaren (supabase/rollback/377_projektledare.sql), direkt efter 377 i nummerloopen.
prov377_ater() {
  db377="${DB}_377_ater_$$"
  createdb --template="$DB" -- "$db377"
  efter377="$(mktemp)"; ater377="$(mktemp)"; igen377="$(mktemp)"
  avtryck376 "$DB" > "$efter377"
  st377=0
  if $Q -1 -d "$db377" -f "$REPO/supabase/rollback/377_projektledare.sql" >/dev/null \
     && avtryck376 "$db377" > "$ater377" && diff -u "$fore377" "$ater377" >&2 \
     && $Q -1 -d "$db377" -f "$REPO/supabase/migrations/377_projektledare.sql" >/dev/null \
     && avtryck376 "$db377" > "$igen377" && diff -u "$efter377" "$igen377" >&2; then
    echo "prov 377: återställningen ger avtrycket före 377 ($(wc -l < "$fore377") rader), och 377 igen avtrycket efter"
  else
    st377=1
  fi
  dropdb --if-exists -- "$db377"
  rm -f "$fore377" "$efter377" "$ater377" "$igen377"
  if [ "$st377" != 0 ]; then echo "prov 377: återställningen är inte en exakt invers" >&2; exit 1; fi
}
# 228: personuppgiftsspärren borttagen för alla leverantörer (Tobias 2026-11-05), med mutationsprov. Körs direkt efter
# migration 228, innan 241 (Tobias 2026-11-06) tar bort kunddataspärren som provet visar: det prövar 228 som den skrevs.
prov228() {
  m228=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/personuppgifter_228.sql") || { echo "mutationsprov 228 misslyckades" >&2; exit 1; }
  n228=$(printf '%s\n' "$m228" | grep -c ' fångas av ' || true)
  v228=$(grep -cE '^select pg_temp\.(rott|mutera228)\(' "$DIR/personuppgifter_228.sql")
  echo "mutationsprov 228: $n228/$v228"
  if [ "$n228" != "$v228" ]; then echo "mutationsprov 228: $n228 av $v228 mutationer fångades" >&2; exit 1; fi
}
# 246: mergevakten frågar inte om en BK-A-merge (Tobias 2026-11-06), zeus_selftest_merge_auto_246, idempotens och mutationsprov.
# Körs direkt efter migration 246, innan 253 ersätter mergevakten och 246:s självtest: det prövar 246 som den skrevs.
prov246() {
  m246=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/mergevakt_246.sql") || { echo "mutationsprov 246 misslyckades" >&2; exit 1; }
  n246=$(printf '%s\n' "$m246" | grep -c ' fångas av ' || true)
  v246=$(grep -cE '^select pg_temp\.(rott|mutera246)\(' "$DIR/mergevakt_246.sql")
  echo "mutationsprov 246: $n246/$v246"
  if [ "$n246" != "$v246" ]; then echo "mutationsprov 246: $n246 av $v246 mutationer fångades" >&2; exit 1; fi
}
# 249: en orders kostnad är summan av alla försök, och miljöfel räknas inte mot modellen (idempotens och mutationsprov).
# Körs direkt efter migration 249, före 251: idempotensprovet kör 249 en gång till, och 249:s spärr överst avbryter
# när 251:s granskning (zeus_nasta_atgard) redan finns. 251:s prov körs efter 249:s, längre ned.
prov249() {
  m249=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/kostnad_miljo_249.sql") || { echo "mutationsprov 249 misslyckades" >&2; exit 1; }
  n249=$(printf '%s\n' "$m249" | grep -c ' fångas av ' || true)
  v249=$(grep -cE '^select pg_temp\.(rott|mutera249)\(' "$DIR/kostnad_miljo_249.sql")
  echo "mutationsprov 249: $n249/$v249"
  if [ "$n249" != "$v249" ]; then echo "mutationsprov 249: $n249 av $v249 mutationer fångades" >&2; exit 1; fi
}
# 261:s idempotens återställer dess gamla anropbarhetsfunktion. Pröva den
# historiska versionen före 266; det slutliga självtestet körs även efter 266.
prov261() {
  m261=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/incidenter_261.sql") || { echo "mutationsprov 261 misslyckades" >&2; exit 1; }
  n261=$(printf '%s\n' "$m261" | grep -c ' fångas av ' || true)
  v261=$(grep -cE '^select pg_temp\.(rott|mutera261)\(' "$DIR/incidenter_261.sql")
  echo "mutationsprov 261: $n261/$v261"
  if [ "$n261" != "$v261" ]; then echo "mutationsprov 261: $n261 av $v261 mutationer fångades" >&2; exit 1; fi
}
prov253() {
# 253: beslutskön bara för affärsbeslut (Tobias 2026-11-06): routningen, mandatet, ärendena, leveranskvittot och
# vakterna, med mutationsprov. 246:s prov körs direkt efter migration 246 (prov246 ovan).
m253=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/beslutsrouting_253.sql") || { echo "mutationsprov 253 misslyckades" >&2; exit 1; }
n253=$(printf '%s\n' "$m253" | grep -c ' fångas av ' || true)
v253=$(grep -cE '^select pg_temp\.(rott|mutera253)\(' "$DIR/beslutsrouting_253.sql")
echo "mutationsprov 253: $n253/$v253"
if [ "$n253" != "$v253" ]; then echo "mutationsprov 253: $n253 av $v253 mutationer fångades" >&2; exit 1; fi
# 253: spärren överst kräver 252 (granskningen av #593), och omkörningen.
ZEUS_TEST_DB="$DB" sh "$DIR/ordning_253.sh" || { echo "ordning_253 misslyckades" >&2; exit 1; }
# 253: ägarens riktiga väg till mandatet (session_user authenticator), som 237:s projektimport_agare_237.sql.
a253=$(psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/mandat_agare_253.sql" 2>&1) || { echo "ägarens väg 253 misslyckades: $a253" >&2; exit 1; }
r253=$(printf '%s\n' "$a253" | sed -n 's/.*ägarens väg 253: \([0-9]*\/[0-9]*\).*/\1/p' | tail -1)
echo "ägarens väg 253: ${r253:-okänt}"
if [ "$r253" != "4/4" ]; then echo "ägarens väg 253: fel antal ($r253)" >&2; exit 1; fi
}
# 284: engångsstädningen i försvagade varianter, var och en i en kastbar kopia som har fixturerna från
# larm_fore_284.sql men inte 284. Provet av städningen (larm_stadning_284.sql) ska bli rött på varje variant, med
# just det läge (ärende/utredning/uppdrag) som varianten ger. Körs direkt före migration 284.
varianter284() {
m284="$REPO/supabase/migrations/284_larm_utreds_inte_automatiskt.sql"
variant284() {
  # $1 = namn, $2 = sed-skript som försvagar migrationen (får vara tomt), $3 = SQL som körs före migrationen
  # (får vara tom), $4 = läget som provet ska rapportera
  dbv284="${DB}_284v_$$"
  fil284="${TMPDIR:-/tmp}/prov284_variant_$$.sql"
  createdb --template="$DB" -- "$dbv284"
  if [ -n "$2" ]; then sed "$2" "$m284" > "$fil284"; else cp "$m284" "$fil284"; fi
  if [ -n "$2" ] && cmp -s "$m284" "$fil284"; then
    rm -f "$fil284"; dropdb --if-exists -- "$dbv284" || true
    echo "variant 284 ($1): försvagningen ändrade inte migrationen" >&2; exit 1
  fi
  if [ -n "$3" ]; then $Q -d "$dbv284" -c "$3"; fi
  if ! utv284=$(psql -X -v ON_ERROR_STOP=1 -q -d "$dbv284" -f "$fil284" 2>&1); then
    rm -f "$fil284"; dropdb --if-exists -- "$dbv284" || true
    echo "variant 284 ($1): den försvagade migrationen gick inte att köra: $utv284" >&2; exit 1
  fi
  rm -f "$fil284"
  if utv284=$(psql -X -v ON_ERROR_STOP=1 -q -d "$dbv284" -f "$DIR/larm_stadning_284.sql" 2>&1); then
    dropdb --if-exists -- "$dbv284" || true
    echo "variant 284 ($1): provet av städningen blev grönt på en försvagad städning" >&2; exit 1
  fi
  dropdb --if-exists -- "$dbv284" || true
  case "$utv284" in
    *"$4"*) ;;
    *) echo "variant 284 ($1): provet föll av annat skäl än väntat ($4): $utv284" >&2; exit 1 ;;
  esac
}
# De tre raderna i städningen som avgör vad som avbryts: urvalet av uppdrag, radlåsen och hjälparens svar.
bredare284="s/^       and (t\.status = 'pending' or .*\$/       and t.status not in ('claimed', 'running', 'waiting_approval')/"
utanlas284="s/^     for update of t, u, x skip locked\$/     for update of u/"
utansvar284="s/^    if zeus_utredning_avbryt_uppdrag(r\.task_id, \(.*\)) then\$/    if zeus_utredning_avbryt_uppdrag(r.task_id, \1) is not null then/"
vagrar284="create or replace function zeus_utredning_avbryt_uppdrag(p_task uuid, p_orsak text) returns boolean language sql security definer set search_path = public as \$f\$ select false \$f\$"
# 1. Städningens första steg som det var före rättningen: brett urval, inget lås på uppdraget, hjälparens svar
#    ignoreras. Ett klart uppdrags utredning märks då som avbruten innan svepet har läst resultatet, och ärendet stängs.
variant284 "urval, lås och svar som före rättningen" "$bredare284
$utanlas284
$utansvar284" "" "prov284:merge:klart är stangd/avbruten/completed"
# 2. Bara urvalet breddat: hjälparen avbryter också ett uppdrag som har fallit för gott, så svepet räknar aldrig försöket.
variant284 "urvalet för brett" "$bredare284" "" "prov284:ddl:fallet är stangd/avbruten/cancelled"
# 3. Hjälparen avbryter inget och svarar nej: då får ingen utredning märkas som avbruten och inget av de ärendena stängas.
variant284 "hjälparen svarar nej" "" "$vagrar284" "prov284:merge:koad är pagar/pagar/pending"
# 4. Samma, men hjälparens svar ignoreras: utredningen märks som avbruten fast uppdraget väntar kvar.
variant284 "hjälparens svar ignoreras" "$utansvar284" "$vagrar284" "prov284:merge:koad är stangd/avbruten/pending"
echo "varianter 284: 4/4"
}
prov284() {
# 284: merge- och installationslarm utreds inte automatiskt (ägarbeslut Tobias 2026-11-11). Självtest, engångsstädning,
# svepets fönster, idempotens, återställning, vägen som i drift (261:s definition) och mutationsprov.
m284=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/larm_utreds_inte_284.sql") || { echo "prov 284 misslyckades" >&2; exit 1; }
n284=$(printf '%s\n' "$m284" | grep -c ' fångas av ' || true)
v284=$(grep -cE '^select pg_temp\.mutera284\(' "$DIR/larm_utreds_inte_284.sql")
echo "mutationsprov 284: $n284/$v284"
if [ "$n284" != "$v284" ]; then echo "mutationsprov 284: $n284 av $v284 mutationer fångades" >&2; exit 1; fi
# Kapplöpningen och spärrarna provas i en kastbar kopia.
db284="${DB}_284_$$"
createdb --template="$DB" -- "$db284"
m284="$REPO/supabase/migrations/284_larm_utreds_inte_automatiskt.sql"
# Kapplöpning: medan städningen körs håller en annan session ett uppdrag som den just har tagit och ett ärende som
# den just lägger en utredning på (som zeus_utredning_starta före 284). Städningen får inte vänta på låsen och inte
# röra något av dem. När den andra sessionen är klar står uppdraget som taget med sin utredning pågående och sitt
# ärende öppet, och den nya utredningen står kvar tills städningen körs igen.
fifo284="${TMPDIR:-/tmp}/prov284_$$.fifo"
pid284=""
fel284() {
  echo "kapplöpning 284: $1" >&2
  exec 3>&- || true
  if [ -n "$pid284" ]; then kill "$pid284" 2>/dev/null || true; fi
  rm -f "$fifo284" "$fifo284.ut"
  dropdb --if-exists -- "$db284" || true
  exit 1
}
lage284() {
  psql -X -q -A -t -d "$db284" -c "select coalesce(string_agg(a.signatur || '=' || a.status || '/' || coalesce(u.status, '-') || '/' || coalesce(t.status, '-'), ' ' order by a.signatur), '') from zeus_arende a left join zeus_utredning u on u.arende_id = a.id left join agent_tasks t on t.id = u.task_id where a.signatur like 'prov284:kapp:%'"
}
haller284() {
  psql -X -q -A -t -d "$db284" -c "select count(*) from pg_locks l join pg_stat_activity s on s.pid = l.pid where l.locktype = 'advisory' and l.objid = 284284 and l.granted and s.application_name = 'prov284_a' and s.datname = current_database()"
}
$Q -d "$db284" <<'SQL'
do $$
declare ws uuid := (select id from zeus_workspaces where slug = 'zeus'); a uuid; t uuid;
begin
  a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov284:kapp:tas',
    'ansvarig', 'claude', 'rubrik', 'Prov 284: uppdraget tas under städningen', 'beskrivning', 'Fixtur för prov 284.'));
  insert into agent_tasks (goal, workspace_id)
  values ('[TEXTLÄGE] [KLASS:skriva] Prov 284: kapplöpning (fixtur, körs aldrig).', ws) returning id into t;
  insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek) values (a, 1, t, 'prov', 'prov-modell', 20);
  update zeus_arende set status = 'pagar', forsok = 1, uppdaterad_at = now() where id = a;
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'ddl_vakt', 'signatur', 'prov284:kapp:start',
    'ansvarig', 'claude', 'rubrik', 'Prov 284: en utredning läggs under städningen', 'beskrivning', 'Fixtur för prov 284.'));
end $$;
SQL
l284=$(lage284)
if [ "$l284" != "prov284:kapp:start=oppen/-/- prov284:kapp:tas=pagar/pagar/pending" ]; then fel284 "fixturerna har fel läge: $l284"; fi
mkfifo "$fifo284"
PGAPPNAME=prov284_a psql -X -q -v ON_ERROR_STOP=1 -d "$db284" <"$fifo284" >"$fifo284.ut" 2>&1 &
pid284=$!
exec 3>"$fifo284"
cat >&3 <<'SQL'
begin;
select set_config('zeus.uppdrag_fn', '1', true);
update agent_tasks set status = 'claimed', claimed_at = now()
 where id = (select u.task_id from zeus_utredning u join zeus_arende a on a.id = u.arende_id where a.signatur = 'prov284:kapp:tas');
select set_config('zeus.uppdrag_fn', '', true);
do $$
declare ws uuid := (select id from zeus_workspaces where slug = 'zeus'); a uuid; t uuid;
begin
  select id into a from zeus_arende where signatur = 'prov284:kapp:start' for update;
  insert into agent_tasks (goal, workspace_id)
  values ('[TEXTLÄGE] [KLASS:skriva] Prov 284: kapplöpning (fixtur, körs aldrig).', ws) returning id into t;
  insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek) values (a, 1, t, 'prov', 'prov-modell', 20);
  update zeus_arende set status = 'pagar', forsok = 1, uppdaterad_at = now() where id = a;
end $$;
select pg_advisory_xact_lock(284284);
SQL
i284=0
until [ "$(haller284)" = "1" ]; do
  i284=$((i284 + 1))
  if [ "$i284" -gt 30 ]; then fel284 "den andra sessionen kom inte fram till sina lås: $(cat "$fifo284.ut" 2>/dev/null || true)"; fi
  sleep 1
done
# Städningen (hela 284 en gång till) medan den andra sessionen håller sina lås. Väntar den på ett lås avbryts den.
if ! ut284=$(PGOPTIONS="-c lock_timeout=5000" psql -X -v ON_ERROR_STOP=1 -q -d "$db284" -f "$m284" 2>&1); then
  fel284 "städningen väntade på ett lås eller föll: $ut284"
fi
if [ "$(haller284)" != "1" ]; then fel284 "den andra sessionen höll inte sina lås medan städningen kördes"; fi
l284=$(lage284)
if [ "$l284" != "prov284:kapp:start=oppen/-/- prov284:kapp:tas=pagar/pagar/pending" ]; then fel284 "städningen rörde det den andra sessionen höll: $l284"; fi
printf 'commit;\n' >&3
exec 3>&-
if ! wait "$pid284"; then pid284=""; fel284 "den andra sessionen föll: $(cat "$fifo284.ut" 2>/dev/null || true)"; fi
pid284=""
l284=$(lage284)
if [ "$l284" != "prov284:kapp:start=pagar/pagar/pending prov284:kapp:tas=pagar/pagar/claimed" ]; then fel284 "fel läge efter den andra sessionen: $l284"; fi
# En andra körning tar den utredning som lades under den första. Det tagna uppdraget lämnas fortfarande.
if ! ut284=$(psql -X -v ON_ERROR_STOP=1 -q -d "$db284" -f "$m284" 2>&1); then fel284 "den andra körningen föll: $ut284"; fi
l284=$(lage284)
if [ "$l284" != "prov284:kapp:start=stangd/avbruten/cancelled prov284:kapp:tas=pagar/pagar/claimed" ]; then fel284 "fel läge efter den andra körningen: $l284"; fi
rm -f "$fifo284" "$fifo284.ut"
echo "kapplöpning 284: ok"
# Spärrarna: 269 behåller 284:s tillägg när 284 är installerad, och 284 ska stanna på okänd källtext.
vakt284() {
  # $1 = SQL som förbereder kopian (får vara tom), $2 = filen som ska stanna, $3 = text som felet ska innehålla
  if [ -n "$1" ]; then $Q -d "$db284" -c "$1"; fi
  if ut284=$(psql -X -v ON_ERROR_STOP=1 -q -d "$db284" -f "$2" 2>&1); then
    dropdb --if-exists -- "$db284" || true
    echo "284: $(basename "$2") gick igenom trots att den skulle stanna ($3)" >&2; exit 1
  fi
  case "$ut284" in
    *"$3"*) ;;
    *) dropdb --if-exists -- "$db284" || true; echo "284: $(basename "$2") föll av annat skäl än väntat ($3): $ut284" >&2; exit 1 ;;
  esac
}
# 269 skriver om zeus_utredning_starta. Sedan omskrivningen (Tobias 2026-11-13) stannar den inte när 284 är
# installerad utan lägger tillbaka 284:s tillägg: efter 269 ska tillägget finnas exakt en gång.
if ! ut284=$(psql -X -v ON_ERROR_STOP=1 -q -d "$db284" -f "$REPO/supabase/migrations/269_utredning_till_beslut.sql" 2>&1); then
  dropdb --if-exists -- "$db284" || true; echo "284: 269 föll med 284 installerad: $ut284" >&2; exit 1
fi
if ! psql -X -q -A -t -d "$db284" -c "select (length(d) - length(replace(d, 'if zeus_utredning_undantagen(a.kalla) then', ''))) / length('if zeus_utredning_undantagen(a.kalla) then') = 1 from pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure) d" | grep -qx t; then
  dropdb --if-exists -- "$db284" || true; echo "284: tillägget finns inte exakt en gång efter 269" >&2; exit 1
fi
vakt284 "do \$\$ begin execute replace(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure), 'if zeus_utredning_undantagen(a.kalla) then', 'if zeus_utredning_undantagen(a.kalla) and true then'); end \$\$" \
  "$m284" "nämner undantaget men har inte tilläggets exakta text"
$Q -d "$db284" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure), 'if zeus_utredning_undantagen(a.kalla) and true then', 'if zeus_utredning_undantagen(a.kalla) then'); end \$\$"
$Q -d "$db284" -f "$REPO/supabase/rollback/284_larm_utreds_inte_automatiskt.sql" >/dev/null
vakt284 "do \$\$ begin execute replace(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure), 'or a.ansvarig = ''agaren''', 'or a.ansvarig = ''agaren'' or false'); end \$\$" \
  "$m284" "har en okänd källtext"
dropdb --if-exists -- "$db284"
echo "spärrar 284: 3/3"
}
# Samma ordning som i drift: en migration vars första rad är "-- körs efter: NNN" körs direkt efter
# migration NNN (143 kom efter 145, som redan låg i drift). Övriga i nummerordning.
uppskjutna=""
m276=""
m279=""
m280=""
m281=""
m285=""
m287=""
m294=""
m295=""
m297=""
m299=""
m302=""
m303=""
m319=""
m320=""
m322=""
m325=""
m326=""
m328=""
m332=""
m333=""
m337=""
m335=""
m336=""
m338=""
m339=""
m340=""
m341=""
m342=""
m343=""
m344=""
m345=""
m346=""
m347=""
m348=""
m349=""
m350=""
m352=""
m353=""
m354=""
m355=""
m356=""
m357=""
m358=""
m363=""
m364=""
m365=""
m366=""
m367=""
m370plus=""
m373=""
m375=""
m388=""
m400=""
m345=""
fore304=""
for f in "$REPO"/supabase/migrations/[0-9][0-9][0-9]_*.sql; do
  if [ "$(basename "$f")" = "487_besok_utan_prov.sql" ]; then continue; fi  # eget rapportprov
  # Preserve historical source mutations; verify the new accounting contract at the end.
  if [ "$(basename "$f")" = "315_github_slutavrakning.sql" ]; then continue; fi
  # 460 kräver driftbasen i beslut_utfall_440.sh som kör nattprov_460_moln.sh.
  if [ "$(basename "$f")" = "460_natt_moln.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "474_krav_sokvagar.sql" ]; then continue; fi  # X7
  # 364:s fristående prov kräver 042:s ursprungliga uppdragsvakt. Prova 382 i en transaktion.
  # 384 (styrstopp) kräver 382 som i drift och prövas på en egen driftlik bas (tests/db/styrstopp_384.sh, slutprov 384).
  if [ "$(basename "$f")" = "384_styrstopp_omplanering.sql" ]; then continue; fi
  # 386 (omförsök av en nekad baslinjeanalys) kräver 382 och 384 som i drift och prövas på en egen driftlik bas
  # (tests/db/baslinje_386.sh, slutprov 386).
  if [ "$(basename "$f")" = "386_baslinje_omforsok.sql" ]; then continue; fi
  # 389 provar före, efter och den exakta återställningen i en transaktion i slutprovet.
  if [ "$(basename "$f")" = "389_projektstyrning_rapportgrindar.sql" ]; then continue; fi
  # 390 ändrar 377:s måltext. Slutprov 390 installerar den i en egen kopia så att 377:s återställningsprov möter 377.
  if [ "$(basename "$f")" = "390_projektledare_verkstall.sql" ]; then continue; fi
  # 395 (gränsen för ägarkortet) ersätter 320:s rapport, 316:s vakt och två självtester, som de parallella blocken för
  # 316, 317 och 320 läser i kastbara kopior; den prövas i slutprovet, i en transaktion (tests/db/agarkort_395.sh).
  if [ "$(basename "$f")" = "395_agarkort_godkann.sql" ]; then continue; fi
  # 401 (projektpulsen och tjänsteregistret) prövas på en egen driftlik bas i slutprovet (tests/db/projektpuls_401.sh).
  if [ "$(basename "$f")" = "401_projekt_tjanster_puls.sql" ]; then continue; fi
  # 403 (tekniska kort och små avstämningar) ändrar 401:s puls och prövas på en egen driftlik bas i slutprovet
  # (tests/db/tekniska_kort_403.sh).
  if [ "$(basename "$f")" = "403_tekniska_kort_auto.sql" ]; then continue; fi
  # 404 (spärren mot tekniska frågor i ägarens kö) kräver 401 och 403 som i drift och prövas på en egen driftlik bas i slutprovet
  # (tests/db/agarko_404.sh).
  if [ "$(basename "$f")" = "404_agarko_sparr.sql" ]; then continue; fi
  # 407 (borttagningen av vakterna som bara öppnar ärenden och fasgrinden) kräver pg_cron:s cron.job som i drift och
  # prövas på en egen driftlik bas i slutprovet (tests/db/borttagning_407.sh).
  if [ "$(basename "$f")" = "407_borttagning_vakter.sql" ]; then continue; fi
  # 408 (ett ägarkort per projekt) ersätter 237:s zeus_agarens_session och prövas på en egen driftlik bas i slutprovet
  # (tests/db/agarkort_408.sh).
  if [ "$(basename "$f")" = "408_ett_agarkort.sql" ]; then continue; fi
  # 405 (infrastarten för ett nytt projekt) bygger på 332:s zeus_projekt_infra_ta och prövas på en egen driftlik bas i
  # slutprovet (tests/db/infra_start_405.sh).
  if [ "$(basename "$f")" = "405_infra_start.sql" ]; then continue; fi
  # 409 (ett tekniskt planstopp stannar hos Zeus; ett kvotstopp är inget nekat planförslag) ersätter 356:s och 400:s
  # planeringsfunktioner och prövas på en egen driftlik bas i slutprovet (tests/db/planstopp_409.sh).
  if [ "$(basename "$f")" = "409_planstopp_reserv.sql" ]; then continue; fi
  # 410 (projektledaren före första planen, ägargrinden per åtgärdsklass, produktbevis före lansering) ersätter 390:s steg,
  # 357:s vy och fyra självtester med md5-kontroll och prövas på en egen driftlik bas i slutprovet
  # (tests/db/projektledare_fore_plan_410.sh).
  if [ "$(basename "$f")" = "410_projektledare_fore_plan.sql" ]; then continue; fi
  # 418 (ägarens planspärr: planstatus sparrad och en vakt i zeus_byggorder_starta) prövas på en egen driftlik bas med
  # 408, 409 och 410 i slutprovet (tests/db/plan_sparr_418.sh).
  if [ "$(basename "$f")" = "418_plan_sparr.sql" ]; then continue; fi
  # 419 (felkön körs om när det blockerade försökets saknade filer finns på main) kräver 418 och prövas på en egen driftlik bas med
  # 408–412, 407 och 418 i slutprovet (tests/db/felko_omkorning_419.sh).
  if [ "$(basename "$f")" = "419_felko_kor_om_vid_ny_main.sql" ]; then continue; fi
  # 411 (en byggorder utan granskare räknar inte fram granskarkandidaterna) ersätter 279:s zeus_granskare_valbar, som
  # skjuts upp ovan; den prövas på en egen driftlik bas i slutprovet (tests/db/granskarval_411.sh).
  if [ "$(basename "$f")" = "411_granskarval_utan_granskare.sql" ]; then continue; fi
  # 420 (en sanning för ägarens tal: läs-RPC:n zeus_agarlage och dess hjälpfunktioner, inga ändrade funktioner) kräver
  # 341:s zeus_halsa och andra slutprovs vyer och prövas på en egen driftlik bas i slutprovet (tests/db/agarlage_420.sh).
  if [ "$(basename "$f")" = "420_agarlage_en_sanning.sql" ]; then continue; fi
  # 415 (QA-rollen och rollernas väg till Växeln) bygger på 377, 400 och 410 som i drift och prövas på en egen driftlik
  # bas i slutprovet (tests/db/qa_415.sh).
  if [ "$(basename "$f")" = "415_qa_roll.sql" ]; then continue; fi
  # 412 (en avstämd modellanslutning går vidare till kontrollprov från pulsen) har ett eget cron-jobb och rör inte 403:s zeus_tekniska_kort_403; den installeras med
  # md5-kontroll och kräver 403 som i drift; den prövas på en egen driftlik bas i slutprovet
  # (tests/db/avstamd_anslutning_412.sh).
  if [ "$(basename "$f")" = "412_avstamd_anslutning_provas.sql" ]; then continue; fi
  # 416 (rådslaget) bygger på 415 och prövas på en egen driftlik bas med 415 i slutprovet (tests/db/radslag_416.sh).
  if [ "$(basename "$f")" = "416_radslag.sql" ]; then continue; fi
  # 417 (supporten) bygger på 415 och 416 och prövas på en egen driftlik bas i slutprovet (tests/db/support_417.sh).
  if [ "$(basename "$f")" = "417_support.sql" ]; then continue; fi
  # 421 (rådslagets oenighet utanför affärsfrågor till projekt-vd) bygger på 415, 416 och 417 och prövas på en egen
  # driftlik bas i slutprovet (tests/db/radslag_teknik_421.sh).
  if [ "$(basename "$f")" = "421_radslag_teknik_till_projektvd.sql" ]; then continue; fi
  # 424 (byggarens stopp utan 419-krav stoppar ordern och tar uppdraget ur felkön; 367 planerar om) kräver 419 och prövas
  # på en egen driftlik bas med 419 i slutprovet (tests/db/tekniskt_stopp_424.sh).
  if [ "$(basename "$f")" = "424_tekniskt_stopp_omplanering.sql" ]; then continue; fi
  # 464 kräver driftbasen i produktforslag_433.sh som kör nattprov_464_stoppvakt.sh.
  if [ "$(basename "$f")" = "464_natt_stoppvakt.sql" ]; then continue; fi
  # P1 prövas i X7 efter 324:s egna återställningsprov i basen.
  case "$(basename "$f")" in 469_panel_fynd.sql|470_panel_rad.sql) continue ;; esac
  # 472 prövas på X7:s fulla bas i incidentprov_907.sh.
  if [ "$(basename "$f")" = "472_grundstabilitet.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "473_reservgrind.sql" ]; then continue; fi  # X7
  # 427 (omplaneringen efter byggarens stopp för projekt med baslinje; ingen fråga till ägaren om byggarens stopp) kräver
  # 424 och prövas på en egen driftlik bas med 419 och 424 i slutprovet (tests/db/omplanering_baslinje_427.sh).
  if [ "$(basename "$f")" = "427_omplanering_baslinje.sql" ]; then continue; fi
  # 447 förutsätter 427 och provas efter den i omplanering_baslinje_427.sh.
  if [ "$(basename "$f")" = "447_baslinje_nekad.sql" ]; then continue; fi
  # 428 (dygnstaket delat i byggplanernas och looparnas pott) ersätter 363:s zeus_kritisk_kvar och spärr, och 363 finns
  # inte i basen; prövas på en egen driftlik bas med 363 i slutprovet (tests/db/kritisk_pottar_428.sh).
  if [ "$(basename "$f")" = "428_kritisk_pottar.sql" ]; then continue; fi
  # 439 (en [KRITISK] planering får omförsök efter ett nekat förslag i toppklassens familj) ändrar 409:s
  # zeus_plan_omforsok_356 och 400:s och 409:s självtester; 356, 400 och 409 finns inte i basen. Prövas på 409:s driftlika
  # bas i slutprovet (tests/db/kritisk_omforsok_439.sh).
  if [ "$(basename "$f")" = "439_kritisk_plan_omforsok.sql" ]; then continue; fi
  # 437 (flödesprov bakom spärren) kontrollerar md5 för tre av 400:s funktioner och kräver 400, som prövas sist; den
  # prövas på 400:s driftlika bas i slutprovet (tests/db/flodesprov_437.sh).
  if [ "$(basename "$f")" = "437_flodesprov.sql" ]; then continue; fi
  # 509 kräver 445 och provas direkt efter den i flodesprov_437.sh.
  if [ "$(basename "$f")" = "509_provkrav_per_del.sql" ]; then continue; fi
  # 502 kräver 509 och provas i flodesprov_437.sh på samma bas.
  if [ "$(basename "$f")" = "502_betalningskrav.sql" ]; then continue; fi
  # 445 kräver 437 och provas direkt efter den i flodesprov_437.sh.
  if [ "$(basename "$f")" = "445_bevarandekrav.sql" ]; then continue; fi
  # 423 (supportens bugg till verifierad rättning) bygger på 415 och 417 och prövas på en egen driftlik bas i slutprovet
  # (tests/db/support_rattning_423.sh).
  if [ "$(basename "$f")" = "423_support_rattning.sql" ]; then continue; fi
  # 426 (Zeus godkänner en teknisk omplanering; tekniska utredningar till projektledaren) kräver 419 och 424 och prövas på
  # en egen driftlik bas med dem i slutprovet (tests/db/teknisk_omplanering_426.sh).
  if [ "$(basename "$f")" = "426_teknisk_omplanering_auto.sql" ]; then continue; fi
  # 433 (produktförslaget före nästa plan; Zeus godkänner en plan som följer förslaget) kräver 415, 426 och 431 och
  # prövas på en egen driftlik bas med dem i slutprovet (tests/db/produktforslag_433.sh).
  if [ "$(basename "$f")" = "433_produktforslag_fore_plan.sql" ]; then continue; fi
  # 466 kräver 433 och provas i samma isolerade databas efter 448.
  if [ "$(basename "$f")" = "466_k1.sql" ]; then continue; fi
  # 500 ersätter 433:s ramfunktion och provas efter 433 i produktforslag_433.sh.
  if [ "$(basename "$f")" = "500_planregler.sql" ]; then continue; fi
  # 448 förutsätter 433 och provas efter den i produktforslag_433.sh.
  if [ "$(basename "$f")" = "448_forslagsstopp.sql" ]; then continue; fi
  # 498 ersätter 433:s planeringsmål och provas efter 448 i produktforslag_433.sh.
  if [ "$(basename "$f")" = "498_planram_text.sql" ]; then continue; fi
  # 430 (rolluppdrag i klassen granska får en behörig modell) bygger på 415 och prövas på en egen driftlik bas i
  # slutprovet (tests/db/granska_roller_430.sh).
  if [ "$(basename "$f")" = "430_granska_roller.sql" ]; then continue; fi
  # 425 (projektledaren väcks av stopp, felkö och tystnad, agerar på tekniska åtgärder och planeringen får projektets
  # byggstopp) ersätter 390:s steg och svep, 377:s spärr och beslutstrigger, 363:s planeringsmål och tre självtesters
  # källkontroller med md5-kontroll och prövas på en egen driftlik bas i slutprovet (tests/db/projektledare_agerar_425.sh).
  if [ "$(basename "$f")" = "425_projektledare_agerar.sql" ]; then continue; fi
  # 434 (självdiagnos vid stillestånd) läser 390:s arbetsrad, som basen inte har (390 prövas i slutprovet), och prövas
  # på en egen driftlik bas med 424 och 425 som i drift i slutprovet (tests/db/stillestand_434.sh).
  if [ "$(basename "$f")" = "434_stillestand.sql" ]; then continue; fi
  # 440 (projektledaren ser om ett tidigare beslut blev utfört; en omkörning som nattfönstret nekade prövas igen efter
  # fönstret) ändrar 377:s mål, 390:s steg och 410:s och 425:s självtester med md5-kontroll, och prövas på 434:s
  # driftlika bas i slutprovet (tests/db/beslut_utfall_440.sh).
  if [ "$(basename "$f")" = "440_beslut_utfall.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "481_projektstart.sql" ]; then continue; fi  # X7
  if [ "$(basename "$f")" = "485_k1_overifierad.sql" ]; then continue; fi  # X7, kräver 466
  if [ "$(basename "$f")" = "489_flodesprov_planerare.sql" ]; then continue; fi  # X7, kräver 437 och 466
  # 461 kräver driftbasen i beslut_utfall_440.sh som kör nattprov_461_fonster.sh.
  if [ "$(basename "$f")" = "461_natt_fonster.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "480_fordelning_grind.sql" ]; then continue; fi  # X7
  # 444 (klassprovet för förslagspanelen) lägger sina uppdrag via 415:s rollväg, som basen inte har (415 prövas i
  # slutprovet), och prövas på 416:s driftlika bas med 415 i slutprovet (tests/db/forslagsprov_444.sh).
  if [ "$(basename "$f")" = "444_forslagsprov.sql" ]; then continue; fi
  # 449 (klassprovet väljer granska bara för en godkänd modell) ändrar 444:s funktioner med md5-kontroll och kräver 444
  # (som kräver 415), och prövas på samma driftlika bas i slutprovet (tests/db/forslagsprov_449.sh).
  if [ "$(basename "$f")" = "449_forslagsprov_klass.sql" ]; then continue; fi
  # 450 (förslagspanelen i skuggläge) kräver 415, 431, 444 och 449 och prövas på samma driftlika bas i slutprovet
  # (tests/db/forslagspanel_450.sh).
  if [ "$(basename "$f")" = "450_forslagspanel_skugga.sql" ]; then continue; fi
  # 456 kräver 425–427 och 440. Provas i slutprovet rolltexter_452.sh.
  if [ "$(basename "$f")" = "456_projektlardomar.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "516_planeringsrad.sql" ]; then continue; fi  # X7 efter 506 och 510
  if [ "$(basename "$f")" = "518_insamling.sql" ]; then continue; fi  # X7 efter 516
  if [ "$(basename "$f")" = "522_budgetvakt.sql" ]; then continue; fi  # X7
  if [ "$(basename "$f")" = "519_nattprov.sql" ]; then continue; fi  # X7 efter 513
  if [ "$(basename "$f")" = "533_granskat_racker.sql" ]; then continue; fi  # X7 efter 518
  if [ "$(basename "$f")" = "520_planering_med_fable.sql" ]; then continue; fi  # X7: kräver 363 och 428
  # 510 kräver 456 och provas i samma slutprov (rolltexter_452.sh).
  if [ "$(basename "$f")" = "510_gemensamma_lardomar.sql" ]; then continue; fi
  # 452 (rolltexterna, H5) byter källor i 415, 416 och 433, som basen inte har, och prövas på 433:s driftlika bas i
  # slutprovet (tests/db/rolltexter_452.sh).
  if [ "$(basename "$f")" = "452_rolltexter.sql" ]; then continue; fi
  # 486 ersätter 458 och provas mot de stödda källorna från 452, 466 och 485 i ett eget lokalt kluster.
  if [ "$(basename "$f")" = "486_kommersiell_analys.sql" ]; then continue; fi
  # 493 (meningen om kostnad och tid i rollpaketet) kräver 485 och provas i rolltexter_452.sh och X7.
  if [ "$(basename "$f")" = "493_forslag_estimat.sql" ]; then continue; fi
  # 494 (förslagets underlag och rollpaket) kräver 493 och provas i rolltexter_452.sh och X7.
  if [ "$(basename "$f")" = "494_forslag_underlag.sql" ]; then continue; fi
  # 495 (gränserna i rollpaketet) kräver 494 och provas i rolltexter_452.sh och X7.
  if [ "$(basename "$f")" = "495_forslag_granser.sql" ]; then continue; fi
  # 505 (nytt förslag när det gamla är färdigbyggt) kräver 494 och provas i rolltexter_452.sh och X7.
  if [ "$(basename "$f")" = "505_nytt_forslag_efter_byggt.sql" ]; then continue; fi
  # 453 (månadsabonnemang i Stripe) ersätter 089:s zeus_stripe_handelse med md5-kontroll och prövas på en driftlik bas i
  # slutprovet (tests/db/stripe_abonnemang_453.sh).
  if [ "$(basename "$f")" = "453_stripe_abonnemang.sql" ]; then continue; fi
  # 457 (första abonnemangsmånadens återbetalning) kräver 453, som kedjan hoppar över, och prövas på 453:s driftlika bas i
  # slutprovet (tests/db/stripe_forsta_manad_457.sh).
  if [ "$(basename "$f")" = "457_stripe_forsta_manad.sql" ]; then continue; fi
  # S1 kräver 389 och 401. Körs sist i projektpuls_401.sh på dess isolerade bas.
  if [ "$(basename "$f")" = "465_s1.sql" ]; then continue; fi
  # 455 (ägarläget inom API:ts tidsgräns) ändrar 341:s zeus_halsa_cron_jobb och 420:s zeus_agarlage med md5-kontroll och
  # kräver 420, som kedjan inte har, och prövas på 420:s driftlika bas i slutprovet (tests/db/agarlage_tid_455.sh).
  if [ "$(basename "$f")" = "455_agarlage_inom_tidsgransen.sql" ]; then continue; fi
  # 399 (reconcile spärrar bara den berörda modellen; ett tekniskt fel förbrukar inget baslinjeförsök) ersätter 273:s
  # grind, 279:s interna grind och 386:s hantering; den kräver 386 som i drift och prövas på en egen driftlik bas
  # (tests/db/avstamning_399.sh, slutprov 399).
  if [ "$(basename "$f")" = "399_avstamning_klingar_av.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "382_planverifiering.sql" ]; then
    $Q -d "$DB" -c 'begin' -f "$f" -f "$DIR/planverifiering_382.sql" -c 'rollback'
    echo '382: planverifiering och ärende OK'
    continue
  fi
  # 323 (prisraden för GitHub Actions) kräver 315 och prövas med 315 i en kastbar kopia (tests/db/github_prisrad_323.sh).
  if [ "$(basename "$f")" = "323_github_prisrad.sql" ]; then continue; fi
  # 329 (avräkningen över en prisgräns) kräver 315 och 323 och prövas med dem i en kastbar kopia
  # (tests/db/github_avrakning_grans_329.sh).
  if [ "$(basename "$f")" = "329_github_avrakning_grans.sql" ]; then continue; fi
  # 330 (läsrätt för importerade Carneteg-repon) ersätter 250:s zeus_projekt_kallrepo, som 327:s prov ovan kräver i
  # nummerordning; den prövas i en kastbar kopia efter 327:s prov (tests/db/kallrepo_import_330.sh).
  if [ "$(basename "$f")" = "330_kallrepo_import_las.sql" ]; then continue; fi
  # 276 changes the historical reviewer assertions. Run all retained legacy
  # tests against275 first; apply276 before the final nightly chain below.
  if [ "$(basename "$f")" = "276_granskare_valfri_fore_bygge.sql" ]; then m276="$f"; continue; fi
  if [ "$(basename "$f")" = "279_objektivt_modellval.sql" ]; then m279="$f"; continue; fi
  if [ "$(basename "$f")" = "280_providerparallelitet.sql" ]; then m280="$f"; continue; fi
  if [ "$(basename "$f")" = "281_scheduler_fallthrough.sql" ]; then m281="$f"; continue; fi
  if [ "$(basename "$f")" = "285_sjalvtest_budgetgrans.sql" ]; then m285="$f"; continue; fi
  if [ "$(basename "$f")" = "287_startvag_for_kvitton.sql" ]; then m287="$f"; continue; fi
  if [ "$(basename "$f")" = "294_startvag_287_pausad.sql" ]; then m294="$f"; continue; fi
  if [ "$(basename "$f")" = "295_startvag_las.sql" ]; then m295="$f"; continue; fi
  if [ "$(basename "$f")" = "297_sjalvtest_294_efter_295.sql" ]; then m297="$f"; continue; fi
  if [ "$(basename "$f")" = "299_molnet_pa.sql" ]; then m299="$f"; continue; fi
  if [ "$(basename "$f")" = "302_las_vantar_kort.sql" ]; then m302="$f"; continue; fi
  # 303 (leverantörsborttaget, #516) lappar 276:s zeus_selftest_modellval_anropbar och körs i drift efter 301;
  # den prövas därför sist, efter 276 och efter 301:s prov (se slutet).
  if [ "$(basename "$f")" = "303_leverantorsborttag_516.sql" ]; then m303="$f"; continue; fi
  # 319 ersätter fyra av 318:s funktioner, och 318:s återställning kräver 318:s källor; 319 prövas därför sist, efter
  # 318:s prov, i kastbara kopior (se slutet). Självtesterna ovan körs med 318 som i drift i dag.
  if [ "$(basename "$f")" = "319_rapport_uppfoljning.sql" ]; then m319="$f"; continue; fi
  # 320 ersätter 316:s rapport och 316:s självtest, och 316:s prov ovan (återställningen till 277) kräver 316:s källor;
  # 320 prövas därför sist, i kastbara kopior (se slutet).
  if [ "$(basename "$f")" = "320_cockpit_fraga_uppfoljning.sql" ]; then m320="$f"; continue; fi
  # 322 (nattkörningens isolering) tar in hela självtestkatalogen och kräver 319; den prövas allra sist (se slutet).
  if [ "$(basename "$f")" = "322_natt_isolering.sql" ]; then m322="$f"; continue; fi
  # 328 (förra nekandet utan sparade avsnitt) ersätter två av 319:s funktioner och kräver 319, som prövas sist; den
  # prövas därför också sist, i en kastbar kopia med 319 (tests/db/fortsattning_nekad_328.sh).
  if [ "$(basename "$f")" = "328_fortsattning_nekad.sql" ]; then m328="$f"; continue; fi
  # 325 (robusta självtester) ersätter självtester som 276, 279 och 303 har lappat och kräver driftens källor; den
  # prövas sist, i en kastbar kopia med 303 (tests/db/robusta_sjalvtester_325.sh).
  if [ "$(basename "$f")" = "325_robusta_sjalvtester.sql" ]; then m325="$f"; continue; fi
  # 326 (Fable ur koda-stor) kräver 325:s modellval_uppgift och 303; den prövas sist, i en kastbar kopia med 303 och 325
  # (tests/db/fable_326.sh).
  if [ "$(basename "$f")" = "326_fable_bort_koda_stor.sql" ]; then m326="$f"; continue; fi
  # 332 ändrar baslinjens kontrakt; äldre tester körs först, sedan ett eget isolerat prov med 319/328.
  if [ "$(basename "$f")" = "332_kort_startunderlag.sql" ]; then m332="$f"; continue; fi
  # 333 (L-städningen och repots CHECK) ersätter funktioner ur 325, 326, 327 och 330 och kräver dem; den prövas därför
  # sist, i en kastbar kopia med 303, 319, 325, 326, 328 och 330 som i drift (tests/db/l_stadning_333.sh).
  if [ "$(basename "$f")" = "333_l_stadning.sql" ]; then m333="$f"; continue; fi
  # 335 (kontrollprov i stället för ägarfrågor om nyckel) läser 279:s rankning och 295:s startväg och lås, som skjuts
  # upp ovan; den prövas sist, i en kastbar kopia av den färdiga kedjan (tests/db/kontrollprov_335.sh).
  if [ "$(basename "$f")" = "335_kontrollprov_skriva.sql" ]; then m335="$f"; continue; fi
  # 336 (routningsdata i skriva: sol ut, luna sist) kräver 303:s version av 225:s självtest och 335:s startväg, som skjuts
  # upp ovan; den prövas sist, i en kastbar kopia av den färdiga kedjan med 303 och 335 (tests/db/routning_skriva_336.sh).
  if [ "$(basename "$f")" = "336_routning_skriva_luna.sql" ]; then m336="$f"; continue; fi
  # 338 prövas efter 333 och 332 i 333:s kastbara kopia.
  if [ "$(basename "$f")" = "338_nattprov_fixturer.sql" ]; then m338="$f"; continue; fi
  # 339 (en stoppad del stoppar aldrig ett projekt tyst) ersätter 332:s zeus_moln_nasta_bygge och kräver 333; den prövas
  # sist, i en kastbar kopia med 303, 319, 325, 326, 328, 330, 332 och 333 som i drift (tests/db/stopp_339.sh).
  if [ "$(basename "$f")" = "339_stopp_aldrig_tyst.sql" ]; then m339="$f"; continue; fi
  # 337 provas separat efter 270:s historiska självtester.
  if [ "$(basename "$f")" = "337_baslinjehinder_arende.sql" ]; then m337="$f"; continue; fi
  # 340 (utredningens mål utan hakparentesmärkningar och svepets felhantering per ärende) ersätter 261:s mål och 269:s
  # svep, och dess självtest kör 306:s; den prövas sist, i en kastbar kopia av den färdiga kedjan, med 335 före och efter
  # (tests/db/utredning_markering_340.sh).
  if [ "$(basename "$f")" = "340_utredning_markering.sql" ]; then m340="$f"; continue; fi
  # 341 (hälsa utan modell) läser 279:s rankning och 322:s nattpass, som skjuts upp ovan; den prövas sist, i en kastbar
  # kopia av den färdiga kedjan (tests/db/halsa_341.sh).
  if [ "$(basename "$f")" = "341_halsa_utan_modell.sql" ]; then m341="$f"; continue; fi
  # 342 (molnets låsordning) ersätter 315:s svep och avslut. 315 hoppas över ovan och finns bara i kastbara kopior, så
  # 342 prövas sist, i en kastbar kopia av den färdiga kedjan där provet först lägger 315
  # (tests/db/moln_lasordning_342.sh).
  if [ "$(basename "$f")" = "342_moln_lasordning.sql" ]; then m342="$f"; continue; fi
  # 343 (nattligt rökprov) ersätter 339:s zeus_stoppvakt och tre av 341:s funktioner, som bara finns i kastbara kopior;
  # den prövas sist, i en kastbar kopia av den färdiga kedjan där provet först lägger driftens migrationer
  # (tests/db/rokprov_343.sh).
  if [ "$(basename "$f")" = "530_qa.sql" ]; then continue; fi  # Kräver rökprovet i X7
  if [ "$(basename "$f")" = "343_rokprov_natt.sql" ]; then m343="$f"; continue; fi
  # 344 (registrets kolumner som text) kräver 341 och prövas med den i en kastbar kopia (tests/db/giltighet_344.sh).
  if [ "$(basename "$f")" = "344_giltighet_text.sql" ]; then m344="$f"; continue; fi
  # 345 kräver 332 och provas i samma kastbara kopia, efter 332:s historiska prov.
  if [ "$(basename "$f")" = "345_startunderlag_gapkrav.sql" ]; then m345="$f"; continue; fi
  if [ "$(basename "$f")" = "346_validerade_startsteg.sql" ]; then m346="$f"; continue; fi
  # 347 (vaktärenden med belägg) läser Cockpits ärenden och nattpasset prövar sviten; 320 och 322 skjuts upp ovan, så 347
  # prövas sist, i en kastbar kopia av den färdiga kedjan (tests/db/vaktarenden_347.sh).
  if [ "$(basename "$f")" = "347_vaktarenden_belagg.sql" ]; then m347="$f"; continue; fi
  # 348 (nattprovens fixturer för 335 och 261) ersätter 333:s och 335:s självtester, som skjuts upp ovan; den prövas sist,
  # i en kastbar kopia av den färdiga kedjan där provet lägger driftens migrationer (tests/db/nattprov_348.sh).
  if [ "$(basename "$f")" = "348_nattprov_fixturer_335_261.sql" ]; then m348="$f"; continue; fi
  # 349 (dispatchens timeout_min) ersätter 188:s zeus_moln_dispatch; den prövas sist, i en kastbar kopia av den färdiga
  # kedjan (tests/db/moln_dispatch_timeout_349.sh).
  if [ "$(basename "$f")" = "349_moln_dispatch_timeout.sql" ]; then m349="$f"; continue; fi
  # 350 (rökprovets sandlåda utanför baslinjen) ersätter 237:s och 332:s grindar och kräver 343, som bara finns i kastbara
  # kopior; den prövas sist, på en egen driftlik bas i driftens ordning (tests/db/rokprov_baslinje_350.sh).
  if [ "$(basename "$f")" = "350_rokprov_baslinje.sql" ]; then m350="$f"; continue; fi
  # 352 (underlag från godkänd idé) ersätter 350:s zeus_underlag_finns och 237:s svep och kräver 350; den prövas sist, på
  # en egen driftlik bas i driftens ordning (tests/db/underlag_ide_352.sh).
  if [ "$(basename "$f")" = "352_underlag_godkand_ide.sql" ]; then m352="$f"; continue; fi
  # 353 (fler familjer i skriva) ersätter 335:s startväg och självtest (348:s version), 279:s val och 225:s och 241:s
  # självtester, som bara finns i kastbara kopior; den prövas sist, på en egen driftlik bas i driftens ordning
  # (tests/db/routning_skriva_353.sh).
  if [ "$(basename "$f")" = "353_routning_skriva_fordelning.sql" ]; then m353="$f"; continue; fi
  # 354 (Tobias tidigare ja räcker) ersätter 332:s rapportgrind, 337:s ärende och 270:s svep och kräver 337–346, som bara
  # finns i kastbara kopior; den prövas sist, på en egen driftlik bas i driftens ordning (tests/db/baslinje_omprov_354.sh).
  if [ "$(basename "$f")" = "354_baslinje_tidigare_ja.sql" ]; then m354="$f"; continue; fi
  # 355 (självtesternas fixturer oberoende av driftens platstak) ersätter 044:s grind och 343:s självtest och körs i drift
  # före 352; den prövas sist, på en egen driftlik bas i driftens ordning utan 352 (tests/db/sjalvtest_platstak_355.sh).
  if [ "$(basename "$f")" = "355_sjalvtest_platstak.sql" ]; then m355="$f"; continue; fi
  # 356 (ett nekat planförslag stannar aldrig tyst) ersätter 343:s hinder och självtest och 230:s läggning och timplanering;
  # 343 finns bara i kastbara kopior, så 356 prövas sist, på en egen driftlik bas i driftens ordning
  # (tests/db/plan_omforsok_356.sh).
  if [ "$(basename "$f")" = "356_plan_omforsok.sql" ]; then m356="$f"; continue; fi
  # 463 kräver driftbasen i produktforslag_433.sh som kör nattprov_463_agarfragor.sh.
  if [ "$(basename "$f")" = "463_natt_agarfragor.sql" ]; then continue; fi
  # 357 (fasgrinden utan standardkraven efterfragebevis och milstolpe_satt, zeus_steg_auto_max 1, stoppförslagen utan
  # efterfrågebevis) ersätter två vyer, två funktioner och fyra självtester och ändrar rader; den prövas sist, på en egen
  # driftlik bas i driftens ordning (tests/db/fasgrind_357.sh).
  if [ "$(basename "$f")" = "357_fasgrind_agaren_avgor.sql" ]; then m357="$f"; continue; fi
  # 358 (zeus_drift_dygn billig: samma rader, dagarna ur en konstant generate_series och zeus_vaxel_log läst en gång) ersätter
  # 218:s vy och lägger ett självtest; den prövas sist, på en egen driftlik bas i driftens ordning med driftlika data och rader
  # på gränserna (tests/db/drift_dygn_358.sh).
  if [ "$(basename "$f")" = "358_drift_dygn_billig.sql" ]; then m358="$f"; continue; fi
  # 363 (kritisk planering) ersätter 353:s val och 335:s självtest (353:s version), 327:s planeringsmål, 250:s
  # omplaneringsmål, 340:s utredningsmål och fyra följdkällor, som bara finns i kastbara kopior; den prövas sist, på en
  # egen driftlik bas i driftens ordning (tests/db/kritisk_planering_363.sh).
  if [ "$(basename "$f")" = "363_kritisk_planering.sql" ]; then m363="$f"; continue; fi
  # 364 (arbetsfördelaren och självständighetsmåttet) ersätter 212:s fyllning, ändrar 081:s cron-kommando och kräver
  # 339-357 som i drift; den prövas sist, på en egen driftlik bas i driftens ordning (tests/db/arbetsfordelare_364.sh).
  if [ "$(basename "$f")" = "364_arbetsfordelare.sql" ]; then m364="$f"; continue; fi
  # 365 (rökprovets inlämning binder PR och SHA; ett tekniskt granskningshinder stoppar ordern med ett ärende) skriver i
  # 343:s zeus_rokprov och prövar 339:s stoppvakt och 273:s kandidatgrind; 343 finns bara i kastbara kopior, så 365 prövas
  # sist, på en egen driftlik bas i driftens ordning (tests/db/rokprov_inlamning_365.sh).
  if [ "$(basename "$f")" = "365_rokprov_inlamning_sha.sql" ]; then m365="$f"; continue; fi
  # 366 (ägarens svar om avsikten läses med punkt eller blanksteg efter numret, ett oläst svar blir ett ärende) ersätter
  # 265:s zeus_avsikt_tolka, zeus_avsikt_svar och zeus_avsikt_fraga, som 265:s och 332:s prov i kedjan muterar i sin
  # ursprungliga form; den prövas sist, på en egen driftlik bas i driftens ordning (tests/db/avsikt_tolka_366.sh).
  if [ "$(basename "$f")" = "366_avsikt_tolka_punkt.sql" ]; then m366="$f"; continue; fi
  # 367 (en stoppad del planeras om) ersätter 356:s planhinder, 339:s svep, 313:s projektläge, 230:s puls och källvakterna i
  # 343:s, 355:s och 308:s självtest; den prövas sist, på en egen driftlik bas i driftens ordning
  # (tests/db/stoppad_omplanering_367.sh).
  if [ "$(basename "$f")" = "367_stoppad_omplanering.sql" ]; then m367="$f"; continue; fi
  # 370–372 provas i samma driftlika kedja som 367.
  case "$(basename "$f")" in 370_*.sql|371_*.sql|372_*.sql|383_*.sql) m370plus="$m370plus $f"; continue;; esac
  # 373 (granskarprov i återprovskedjan; ersätter den strukna 368) ersätter 273:s zeus_modellanslutning_slutfor och
  # zeus_modellanslutning_kandidat, som 365:s prov kräver i 273:s form; den prövas sist, på en egen driftlik bas i driftens
  # ordning (tests/db/granskarprov_373.sh).
  if [ "$(basename "$f")" = "373_granskarprov.sql" ]; then m373="$f"; continue; fi
  # 462 kräver driftbasen i beslut_utfall_440.sh som kör nattprov_462_granskarprov.sh.
  if [ "$(basename "$f")" = "462_natt_granskarprov.sql" ]; then continue; fi
  if [ "$(basename "$f")" = "475_leveranskvittens.sql" ]; then continue; fi  # X7
  if [ "$(basename "$f")" = "492_sandlada.sql" ]; then continue; fi  # X7
  if [ "$(basename "$f")" = "476_inget_fastnar.sql" ]; then continue; fi  # X7
  if [ "$(basename "$f")" = "482_qa_matning.sql" ]; then continue; fi  # X7
  if [ "$(basename "$f")" = "497_tekniskt_hos_zeus.sql" ]; then continue; fi  # X7, kräver 426 och 472–476
  # 496 byter 313:s projektläge och de låsta summorna i 367:s, 424:s och 427:s självtester; 313:s återställningsprov i
  # kedjan kräver 313:s källa. 496 prövas i X7:s driftlika bas (tests/db/x7_lage.py, EFTER["496"]).
  if [ "$(basename "$f")" = "496_lage_k1_fraga.sql" ]; then continue; fi  # X7
  # 499 låter beslutskön läsa 431:s förslag; den prövas i X7:s driftlika bas (EFTER["499"]).
  if [ "$(basename "$f")" = "499_beslutsko_forslag.sql" ]; then continue; fi  # X7
  # 501 kräver 339:s och 367:s källor och byter självtesterna 185 och 251; den prövas i X7 (EFTER["501"]).
  if [ "$(basename "$f")" = "501_byggorder_utan_kort.sql" ]; then continue; fi  # X7
  # 504 kräver rollsvepet 415 och mandatkontrollen 466 som saknas här. X7 prövar installation och återställning.
  if [ "$(basename "$f")" = "504_marknadsutkast.sql" ]; then continue; fi  # X7
  # 506 kräver 383, 466, 476, 488, 489 och 497; den prövas sist i X7:s driftlika bas (tests/db/natt_506.sql).
  if [ "$(basename "$f")" = "506_felutredning_och_nattprov.sql" ]; then continue; fi  # X7
  # 507 (GitHub-vaktens larmgräns) kräver 476 och provas i X7:s driftlika bas (tests/db/githubvakt_507.sql).
  if [ "$(basename "$f")" = "507_githubvakt_tolv_timmar.sql" ]; then continue; fi  # X7
  # 511 (morgonvaktens larm blir akuta) kräver 476 och 507 och provas i X7 (tests/db/stillestand_511.sql).
  if [ "$(basename "$f")" = "511_stillestand_larmar.sql" ]; then continue; fi  # X7
  # 512 (hela gapet i planeringens underlag) provas på den driftlika basen i X7 (tests/db/hela_gapet_512.sql).
  if [ "$(basename "$f")" = "512_hela_gapet.sql" ]; then continue; fi  # X7
  # 508 kräver 339, 343, 367, 424 och 501; den prövas sist i X7:s driftlika bas (tests/db/granskningens_utfall_508.sql).
  if [ "$(basename "$f")" = "508_granskningens_utfall.sql" ]; then continue; fi  # X7
  # 513 (omstart av en stoppad del) kräver 508 och provas efter den i X7 (tests/db/omstart_513.sql).
  if [ "$(basename "$f")" = "513_omstart_av_stoppad_del.sql" ]; then continue; fi  # X7
  # 514 (provarloopen) kräver 509, som saknas här, och provas sist i X7 (tests/db/provarloop_514.sql).
  if [ "$(basename "$f")" = "514_provarloop.sql" ]; then continue; fi  # X7
  # 515 (omstart efter publiceringskontrollen) kräver 513 och provas efter den i X7 (tests/db/omstart_k1_515.sql).
  if [ "$(basename "$f")" = "515_omstart_efter_k1.sql" ]; then continue; fi  # X7
  # 517 (slutreleasen bär leveransen) kräver 466 och provas i X7 (tests/db/slutrelease_517.sql).
  if [ "$(basename "$f")" = "517_slutrelease.sql" ]; then continue; fi  # X7
  # 521 (Zeus startar själv om en stoppad del) kräver 515 och provas i X7 (tests/db/sjalvstart_521.sql).
  if [ "$(basename "$f")" = "521_sjalvstart.sql" ]; then continue; fi  # X7
  # 523 (provarens stopp i 508, 513, 515 och 521) kräver 521 och provas efter den i X7 (tests/db/provarstopp_523.sql).
  if [ "$(basename "$f")" = "523_provarstopp.sql" ]; then continue; fi  # X7
  # 524 (planerarens krav) kräver 498 och 500 och provas i X7 (tests/db/planerarens_krav_524.sql).
  if [ "$(basename "$f")" = "524_planerarens_krav.sql" ]; then continue; fi  # X7
  # 527 (plan-ja bara av ägaren) provas mot de tre vägarna i X7 (tests/db/planja_bara_agaren_527.sql).
  if [ "$(basename "$f")" = "527_planja_bara_agaren.sql" ]; then continue; fi  # X7
  # 531 (privat supportprov) byter 415:s väckning och provas i X7 (tests/db/support_privat_prov_531.sql).
  if [ "$(basename "$f")" = "531_support_privat_prov.sql" ]; then continue; fi  # X7
  # 534 kräver 532 och provas i X7 (tests/db/omplanering_rad_534.sql).
  if [ "$(basename "$f")" = "534_omplanering_rad.sql" ]; then continue; fi  # X7
  # 536 kräver 531 och provas i X7 (tests/db/supportprov_godkannande_536.sql).
  if [ "$(basename "$f")" = "536_supportprov_godkannande.sql" ]; then continue; fi  # X7
  # 535 kräver 516 och 518. Installation och återställning provas i X7.
  if [ "$(basename "$f")" = "535_byggkvitto.sql" ]; then continue; fi  # X7
  # 537 kräver 536 och provas i X7 (tests/db/supportprov_svarstext_537.sql).
  if [ "$(basename "$f")" = "537_supportprov_svarstext.sql" ]; then continue; fi  # X7
  # 540 kräver 450, 485 och 499 och provas i X7 (tests/db/forslagspanel_pm_540.sql).
  if [ "$(basename "$f")" = "540_forslagspanel_pm.sql" ]; then continue; fi  # X7
  # 539 kräver 456 och 534 och provas i X7 (tests/db/projektminne_539.sql).
  if [ "$(basename "$f")" = "539_projektminne.sql" ]; then continue; fi  # X7
  # 541 kräver 452 och provas i X7 (tests/db/qa_kravbevis_541.sql).
  if [ "$(basename "$f")" = "541_qa_kravbevis.sql" ]; then continue; fi  # X7
  # 538 (leadregistret) kräver 476:s notiser och provas i X7 (tests/db/leadregister_538.sql).
  if [ "$(basename "$f")" = "538_leadregister.sql" ]; then continue; fi  # X7
  # 532 (färre onödiga frågor) kräver 519 och 524 och provas i X7 (tests/db/farre_onodiga_fragor_532.sql).
  if [ "$(basename "$f")" = "532_farre_onodiga_fragor.sql" ]; then continue; fi  # X7
  # 375 (roll-loggen) lägger triggrar på 343:s zeus_rokprov, som bara finns i kastbara kopior och i driftlika baser; den
  # prövas sist, på en egen driftlik bas i driftens ordning, med nattpasset för alla sviter före och efter
  # (tests/db/rollogg_375.sh).
  if [ "$(basename "$f")" = "529_utfallsvakt.sql" ]; then continue; fi  # Kräver 343 och 375 i X7
  if [ "$(basename "$f")" = "375_rollhandelse.sql" ]; then m375="$f"; continue; fi
  # 388 (G0: intaget och statusen) ersätter 357:s zeus_steg_auto_max och tre självtester, som 357 (ovan uppskjuten) först
  # lägger, och 385:s zeus_ide_underlag_skicka; den prövas sist, på en egen driftlik bas i driftens ordning med 385 före 388
  # (tests/db/g0_388.sh).
  if [ "$(basename "$f")" = "388_g0_intag_och_status.sql" ]; then m388="$f"; continue; fi
  # 400 (G0-kedjan: innehållsprovet, kvittots ärende, planeringen, planbudgeten, stoppvaktens ärenden) ersätter 376:s
  # bedömning, 356:s planering, beslutskön, 370, 227:s väntan och 388 med md5-kontroll mot driftens källor; den prövas sist, på en egen
  # driftlik bas i driftens ordning (tests/db/g0_kedja_400.sh).
  if [ "$(basename "$f")" = "400_g0_kedja.sql" ]; then m400="$f"; continue; fi
  efter=$(sed -n '1s/^-- körs efter: \([0-9][0-9][0-9]\)$/\1/p' "$f")
  if [ -n "$efter" ]; then uppskjutna="$uppskjutna $efter:$f"; continue; fi
  if [ "$(basename "$f")" = "266_incidentverktyg.sql" ]; then prov261; fi
  if [ "$(basename "$f")" = "273_modellanslutning_aterprov.sql" ]; then
    $Q -d "$DB" -f "$DIR/advisor_delta_273_276.sql"
  fi
  if [ "$(basename "$f")" = "271_sjalvtester_isolerade_fixturer.sql" ]; then
    $Q -d "$DB" -f "$DIR/sjalvtest_katalog_271.sql"
  fi
  if [ "$(basename "$f")" = "284_larm_utreds_inte_automatiskt.sql" ]; then
    # 284: fixturerna som engångsstädningen ska hantera läggs före migrationen, och städningen provas först i
    # försvagade varianter.
    $Q -d "$DB" -f "$DIR/larm_fore_284.sql"
    varianter284
  fi
  if [ "$(basename "$f")" = "304_pagar_nu.sql" ]; then
    # 304 ersätter 221:s rapportering och spärren på agent. Fingeravtrycket före 304 läses här för
    # återställningsprovet sist (tests/db/pagar_nu_304.sql räknar samma uttryck).
    fore304=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -c "select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text)
        || ':' || (select string_agg(c.conname || '=' || pg_get_constraintdef(c.oid), '|' order by c.conname) from pg_constraint c
                    where c.conrelid = 'zeus_agent_pr'::regclass and c.contype = 'c' and pg_get_constraintdef(c.oid) like '%agent%')
        from pg_proc p where p.oid = 'zeus_agent_pr_rapportera(jsonb)'::regprocedure")
  fi
  if [ "$(basename "$f")" = "376_leveranskvitto.sql" ]; then
    # 376 (leveranskvittot) går i nummerloopen. Schemaavtrycket före 376 läses här, och direkt efter 376 prövas
    # återställningen mot det i en kastbar kopia, innan en senare migration ändrar schemat (prov376_ater nedan).
    fore376="$(mktemp)"
    avtryck376 "$DB" > "$fore376"
  fi
  if [ "$(basename "$f")" = "377_projektledare.sql" ]; then fore377="$(mktemp)"; avtryck376 "$DB" > "$fore377"; fi
  applicera "$f"
  if [ "$(basename "$f")" = "376_leveranskvitto.sql" ]; then prov376_ater; fi
  if [ "$(basename "$f")" = "377_projektledare.sql" ]; then prov377_ater; fi
  # 451 (kostnad per godkänt resultat, H6): vyn räknar rätt på egna rader, i en transaktion som rullas tillbaka.
  if [ "$(basename "$f")" = "451_kostnad_per_godkand.sql" ]; then
    $Q -d "$DB" -c 'begin' -f "$DIR/kostnad_451.sql" -c 'rollback'
  fi
  # 525 (idékö 21): tre modellval som aldrig kan köras (claude-code, codex, jules) tas bort ur koda-stor. Provet rullas tillbaka.
  if [ "$(basename "$f")" = "525_routning_utan_agentrader.sql" ]; then
    $Q -d "$DB" -f "$DIR/routning_525.sql"
  fi
  if [ "$(basename "$f")" = "528_provbudget.sql" ]; then
    $Q -d "$DB" -f "$DIR/provbudget_528.sql"
  fi
  # 526 (idékö 19): det dagliga utskicksuppdraget skapas bara när en kampanj väntar på arbete. Provet rullas tillbaka.
  if [ "$(basename "$f")" = "526_utskick_bara_med_kampanj.sql" ]; then
    $Q -d "$DB" -f "$DIR/utskick_bara_med_kampanj_526.sql"
  fi
  if [ "$(basename "$f")" = "274_riskbaserad_kvalitet.sql" ]; then
    $Q -d "$DB" -f "$DIR/kvitto_motsagt_274.sql"
  fi
  if [ "$(basename "$f")" = "277_cockpit_mergebevis.sql" ]; then
    $Q -d "$DB" -f "$DIR/cockpit_mergebevis_277.sql"
  fi
  if [ "$(basename "$f")" = "275_intern_verifiering.sql" ]; then
    $Q -d "$DB" -f "$DIR/intern_verifiering_275.sql"
  fi
  if [ "$(basename "$f")" = "163_zeus_styrkontrakt.sql" ]; then
    # Bevisa 163:s egen mellanversion före 164:s CREATE OR REPLACE.
    $Q -d "$DB" -f "$DIR/vaxel_avstam_acl_163.sql"
  fi
  if [ "$(basename "$f")" = "266_incidentverktyg.sql" ]; then
    # Samma261/266 som i drift, före269:s senare kontrakt:271 provas bara i en kastbar kopia.
    db271fore="${DB}_271_fore269_$$"
    createdb --template="$DB" -- "$db271fore"
    if $Q -d "$db271fore" -f "$REPO/supabase/migrations/271_sjalvtester_isolerade_fixturer.sql" \
       && $Q -d "$db271fore" -f "$DIR/incident_populationer_271.sql"; then
      dropdb --if-exists -- "$db271fore"
    else
      status271fore=$?
      dropdb --if-exists -- "$db271fore" || true
      exit "$status271fore"
    fi
  fi
  if [ "$(basename "$f")" = "228_personuppgifter_nya_leverantorer.sql" ]; then prov228; fi
  if [ "$(basename "$f")" = "246_mergevakt_bk_a.sql" ]; then prov246; fi
  if [ "$(basename "$f")" = "249_kostnad_och_miljofel.sql" ]; then prov249; fi
  if [ "$(basename "$f")" = "253_beslutsrouting.sql" ]; then prov253; fi
  if [ "$(basename "$f")" = "284_larm_utreds_inte_automatiskt.sql" ]; then prov284; fi
  nr=$(basename "$f" | cut -c1-3)
  kvar=""
  for u in $uppskjutna; do
    if [ "${u%%:*}" = "$nr" ]; then applicera "${u#*:}"; else kvar="$kvar $u"; fi
  done
  uppskjutna=$kvar
done
if [ -n "$uppskjutna" ]; then echo "migrationen som ska köras efter saknas:$uppskjutna" >&2; exit 1; fi

# Prova återställning och återinstallation utan att ta bort 374 från basen
# som används av de historiska självtesterna och de parallella proven.
m374="$REPO/supabase/migrations/374_mandat_utan_delat_repo.sql"
if [ -f "$m374" ]; then
  $Q -d "$DB" -c 'begin' -f "$REPO/supabase/rollback/374_mandat_utan_delat_repo.sql" -f "$m374" -c "do \$prov\$ begin
    if (select count(*) = 4 and bool_and(ok is true) from public.zeus_selftest_mandat_utan_delat_repo_374()) is not true
    then raise exception '374: självtestet gav inte 4/4'; end if;
  end \$prov\$" -c 'rollback'
  echo '374: återställning, återinstallation och självtest 4/4 OK'
fi

# 268: driftens tak är 5000 (ägarbeslut); replayen av 255 lämnar 10000 i testdatabasen,
# så värdet pinnas direkt efter replayen före alla självtester.
$Q -d "$DB" -c "update public.zeus_installningar set varde='5000'::jsonb where nyckel='budget.manadstak_totalt_sek'"

# 273: run the focused direct/owner cases before the broader regression suite.
# This transaction rolls all fixtures back; nightly tests still exercise it too.
$Q -d "$DB" -f "$DIR/modellanslutning_273.sql"

# Regression 159: exercise the real trigger as the same role used by the Edge Function.
$Q -d "$DB" -f "$DIR/vaxel_budget_trigger_acl_159.sql"
$Q -d "$DB" -f "$DIR/governance_acl_163.sql"
$Q -d "$DB" -f "$DIR/vaxel_avstam_acl_163.sql"
$Q -d "$DB" -f "$DIR/vaxel_osaker_164.sql"
# 218 (Codex R1): ingen app-roll skriver exekverarens bytesdag, prov eller dygnslogg.
$Q -d "$DB" -f "$DIR/exekverare_acl_218.sql"
# 218 (Codex R6): självtestet med verklig historik och en pågående molnkörning.
$Q -d "$DB" -f "$DIR/exekverare_historik_218.sql"
$Q -d "$DB" -f "$DIR/paritet_acl_219.sql"
# 220: självtesterna med full portfölj (platstaket).
$Q -d "$DB" -f "$DIR/platstak_220.sql"
# 221: agentaktiviteten prövad som de riktiga rollerna.
$Q -d "$DB" -f "$DIR/agentaktivitet_acl_221.sql"
# 223: klassen las-stor går bara till Vertex AI i EU.
$Q -d "$DB" -f "$DIR/las_stor_223.sql"
# 224: tiden ingår i planens ja, vilande order och genererade filer.
$Q -d "$DB" -f "$DIR/flode_224.sql"
# 225: DeepSeek och Xiaomi MiMo i växeln, Qodo som nyckeltyp (las-stor oförändrad; självtestet ersatt av 241).
$Q -d "$DB" -f "$DIR/nya_leverantorer_225.sql"
# 226: förbedömningen utforskar, och molnets urval använder ägarens modellval.
$Q -d "$DB" -f "$DIR/utforska_226.sql"
# 227: trappans billigaste val ser på syskon som bygger.
$Q -d "$DB" -f "$DIR/trappan_227.sql"
# 241: DeepSeek och MiMo utan kunddataspärr (Tobias 2026-11-06), med mutationsprov. 228:s prov körs direkt efter 228 ovan.
m241=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/utan_sparr_241.sql") || { echo "mutationsprov 241 misslyckades" >&2; exit 1; }
n241=$(printf '%s\n' "$m241" | grep -c ' fångas av ' || true)
v241=$(grep -cE '^select pg_temp\.(rott|mutera241)\(' "$DIR/utan_sparr_241.sql")
echo "mutationsprov 241: $n241/$v241"
if [ "$n241" != "$v241" ]; then echo "mutationsprov 241: $n241 av $v241 mutationer fångades" >&2; exit 1; fi
# 244: OpenAI och Gemini via AI Studio som byggare (Tobias 2026-11-06), idempotens och mutationsprov.
m244=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/openai_aistudio_244.sql") || { echo "mutationsprov 244 misslyckades" >&2; exit 1; }
n244=$(printf '%s\n' "$m244" | grep -c ' fångas av ' || true)
v244=$(grep -cE '^select pg_temp\.(rott|mutera244)\(' "$DIR/openai_aistudio_244.sql")
echo "mutationsprov 244: $n244/$v244"
if [ "$n244" != "$v244" ]; then echo "mutationsprov 244: $n244 av $v244 mutationer fångades" >&2; exit 1; fi
# 245: körningstaket ur modellens historik och en omstart vid kostnadstaket (Tobias 2026-11-06), med mutationsprov.
m245=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/korningstak_245.sql") || { echo "mutationsprov 245 misslyckades" >&2; exit 1; }
n245=$(printf '%s\n' "$m245" | grep -c ' fångas av ' || true)
v245=$(grep -cE '^select pg_temp\.(rott|mutera245)\(' "$DIR/korningstak_245.sql")
echo "mutationsprov 245: $n245/$v245"
if [ "$n245" != "$v245" ]; then echo "mutationsprov 245: $n245 av $v245 mutationer fångades" >&2; exit 1; fi
# 247: Jev bara i klassen typat_beslut (Tobias 2026-11-06), idempotens och mutationsprov.
m247=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/jev_typat_beslut_247.sql") || { echo "mutationsprov 247 misslyckades" >&2; exit 1; }
n247=$(printf '%s\n' "$m247" | grep -c ' fångas av ' || true)
v247=$(grep -cE '^select pg_temp\.(rott|mutera247)\(' "$DIR/jev_typat_beslut_247.sql")
echo "mutationsprov 247: $n247/$v247"
if [ "$n247" != "$v247" ]; then echo "mutationsprov 247: $n247 av $v247 mutationer fångades" >&2; exit 1; fi
# 248: kopiera en nyckel till en annan arbetsyta (Tobias 2026-11-06: "copy key to workspace"), samma Vault-post,
# idempotens och mutationsprov.
m248=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/nyckel_till_arbetsyta_248.sql") || { echo "mutationsprov 248 misslyckades" >&2; exit 1; }
n248=$(printf '%s\n' "$m248" | grep -c ' fångas av ' || true)
v248=$(grep -cE '^select pg_temp\.(rott|mutera248)\(' "$DIR/nyckel_till_arbetsyta_248.sql")
echo "mutationsprov 248: $n248/$v248"
if [ "$n248" != "$v248" ]; then echo "mutationsprov 248: $n248 av $v248 mutationer fångades" >&2; exit 1; fi
# 252: inga småtak; bara det gemensamma månadstaket stoppar pengar (Tobias 2026-11-06), med mutationsprov.
m252=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/inga_smatak_252.sql") || { echo "mutationsprov 252 misslyckades" >&2; exit 1; }
n252=$(printf '%s\n' "$m252" | grep -c ' fångas av ' || true)
v252=$(grep -cE '^select pg_temp\.(rott|mutera252)\(' "$DIR/inga_smatak_252.sql")
echo "mutationsprov 252: $n252/$v252"
if [ "$n252" != "$v252" ]; then echo "mutationsprov 252: $n252 av $v252 mutationer fångades" >&2; exit 1; fi
# 251: nästa åtgärd efter fel (Tobias 2026-11-06): utredningsorder i stället för stopp, CI-bevis och backfill, med mutationsprov.
m251=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/nasta_atgard_251.sql") || { echo "mutationsprov 251 misslyckades" >&2; exit 1; }
n251=$(printf '%s\n' "$m251" | grep -c ' fångas av ' || true)
v251=$(grep -cE '^select pg_temp\.(rott|mutera251)\(' "$DIR/nasta_atgard_251.sql")
echo "mutationsprov 251: $n251/$v251"
if [ "$n251" != "$v251" ]; then echo "mutationsprov 251: $n251 av $v251 mutationer fångades" >&2; exit 1; fi
# 250: planeraren läser projektets repo; saknad källa blir ett uppdrag, inte ett avslag (Tobias 2026-11-06), med mutationsprov.
m250=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/kallatkomst_250.sql") || { echo "mutationsprov 250 misslyckades" >&2; exit 1; }
n250=$(printf '%s\n' "$m250" | grep -c ' fångas av ' || true)
v250=$(grep -cE '^select pg_temp\.(rott|mutera250)\(' "$DIR/kallatkomst_250.sql")
echo "mutationsprov 250: $n250/$v250"
if [ "$n250" != "$v250" ]; then echo "mutationsprov 250: $n250 av $v250 mutationer fångades" >&2; exit 1; fi
# 262: Zeus beter sig som det är beslutat (beteendegranskningen 2026-11-07): baslinjens körare, fasgrinden, lärandet och
# beteendevakten, med idempotens och mutationsprov.
m262=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/beteende_262.sql") || { echo "mutationsprov 262 misslyckades" >&2; exit 1; }
n262=$(printf '%s\n' "$m262" | grep -c ' fångas av ' || true)
v262=$(grep -cE '^select pg_temp\.(rott|mutera262)\(' "$DIR/beteende_262.sql")
echo "mutationsprov 262: $n262/$v262"
if [ "$n262" != "$v262" ]; then echo "mutationsprov 262: $n262 av $v262 mutationer fångades" >&2; exit 1; fi
# 264: stillastående reservationer i växeln släpps som osaker med värsta fallet kvar i taket, med idempotens och
# mutationsprov. Låset (två sessioner) prövas sist, i reservation_las_264.sh.
m264=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/reservation_264.sql") || { echo "mutationsprov 264 misslyckades" >&2; exit 1; }
n264=$(printf '%s\n' "$m264" | grep -c ' fångas av ' || true)
v264=$(grep -cE '^select pg_temp\.(rott|mutera264)\(' "$DIR/reservation_264.sql")
echo "mutationsprov 264: $n264/$v264"
if [ "$n264" != "$v264" ]; then echo "mutationsprov 264: $n264 av $v264 mutationer fångades" >&2; exit 1; fi
# 229: ägaren och Zeus höjer en byggorders budget, golv när ordern skapas (självtest och mutationsprov).
$Q -d "$DB" -f "$DIR/byggorder_budget_229.sql" >/dev/null
echo "byggorder_budget_229: självtest 26/26, mutationsprov 81/81"
# 226–230: självtesten med en driftlik historik (avslutade byggförsök, klar plan v3, stoppade ordrar, uppdrag).
dd=$($Q -d "$DB" -f "$DIR/driftdata_226_230.sql" 2>&1) || { printf '%s\n' "$dd" >&2; echo "driftdata 226–230 misslyckades" >&2; exit 1; }
printf '%s\n' "$dd" | sed -n 's/^.*NOTICE:  //p'
# 237: självtestet med molnexekveraren på och en textkörning som redan pågår, som i drift (torrkörningen 2026-11-07 gav 21/22).
d237=$($Q -d "$DB" -f "$DIR/driftdata_237.sql" 2>&1) || { printf '%s\n' "$d237" >&2; echo "driftdata 237 misslyckades" >&2; exit 1; }
printf '%s\n' "$d237" | sed -n 's/^.*NOTICE:  //p'
# 248: självtestet med Vault som i drift (chiffertext i vault.secrets) och driftens nycklar (torrkörningen 2026-11-07 gav 16/17).
d248=$($Q -d "$DB" -f "$DIR/driftdata_248.sql" 2>&1) || { printf '%s\n' "$d248" >&2; echo "driftdata 248 misslyckades" >&2; exit 1; }
printf '%s\n' "$d248" | sed -n 's/^.*NOTICE:  //p'
# 249: självtestet med en verklig order som väntar på omkörningen efter bakåtfyllnaden, som i drift (torrkörningen 2026-11-07 gav 11/13).
d249=$($Q -d "$DB" -f "$DIR/driftdata_249.sql" 2>&1) || { printf '%s\n' "$d249" >&2; echo "driftdata 249 misslyckades" >&2; exit 1; }
printf '%s\n' "$d249" | sed -n 's/^.*NOTICE:  //p'
# 252: självtesterna med molnexekveraren på och en textkörning som redan pågår, som i drift (provkörningen av kedjan 2026-11-07).
d252=$($Q -d "$DB" -f "$DIR/driftdata_252.sql" 2>&1) || { printf '%s\n' "$d252" >&2; echo "driftdata 252 misslyckades" >&2; exit 1; }
printf '%s\n' "$d252" | sed -n 's/^.*NOTICE:  //p'

fail=0
if ! $Q -d "$DB" -f "$DIR/baslinjehinder_270.sql"; then fail=1; fi
if ! $Q -d "$DB" -f "$DIR/driftdata_270.sql"; then fail=1; fi
# 269: terminal utredning måste synas i beslutskön, utan nya modellförsök.
if ! $Q -d "$DB" -f "$DIR/utredning_beslut_269.sql"; then fail=1; fi
for t in $(psql -X -A -t -d "$DB" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                      where n.nspname = 'public' and proname like 'zeus\_selftest\_%' order by 1"); do
  res=$(psql -X -A -t -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from $t()")
  bad=$(psql -X -A -t -F ' | ' -d "$DB" -c "select * from $t() where ok is not true")
  echo "$t: $res"
  if [ -n "$bad" ]; then echo "$bad"; fail=1; fi
done
# 210: mutationsprov för ägarens kontroller (pausvillkoren, ägarvalet, append-only).
if ! $Q -d "$DB" -f "$DIR/styrkontroller_mutation_210.sql" >/dev/null; then echo "mutationsprov 210 misslyckades" >&2; fail=1; else echo "mutationsprov 210: 6/6"; fi
# 226: mutationsprov för utforskningen och ägarvalet i molnets urval.
if ! $Q -d "$DB" -f "$DIR/utforska_mutation_226.sql" >/dev/null; then echo "mutationsprov 226 misslyckades" >&2; fail=1; else echo "mutationsprov 226: 49/49"; fi
# 227: mutationsprov för trappan, väntan, taket, budgeten, urvalet och platserna.
if ! $Q -d "$DB" -f "$DIR/trappan_mutation_227.sql" >/dev/null; then echo "mutationsprov 227 misslyckades" >&2; fail=1; else echo "mutationsprov 227: 40/40"; fi
# 230: mutationsprov för nästa steg (klar plan, backfill, hindret, stoppvakten, Zeus fassteg och 057, egen cell, ångra).
if ! $Q -d "$DB" -f "$DIR/nasta_steg_230.sql" >/dev/null; then echo "mutationsprov 230 misslyckades" >&2; fail=1; else echo "mutationsprov 230: 33/33"; fi
# 228/230 (#546): 230 före 228 (slugspärren finns ändå) och installationskontrollen, med mutationsprov.
if ! sh "$DIR/ordning_228_230.sh"; then fail=1; fi
# 243: mutationsprov för projektkanvasen (versionen, ägarspärren, avbrotten, loggen och ångra, frågan, förslaget).
if m243=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/kanvas_mutation_243.sql"); then
  n243=$(printf '%s\n' "$m243" | grep -c ' fångas av ' || true)
  v243=$(grep -cE '^select pg_temp\.mutera243(_vy)?\(' "$DIR/kanvas_mutation_243.sql")
  echo "mutationsprov 243: $n243/$v243"
  if [ "$n243" != "$v243" ]; then echo "mutationsprov 243: $n243 av $v243 mutationer fångades" >&2; fail=1; fi
else
  echo "mutationsprov 243 misslyckades" >&2; fail=1
fi
# 243: spärren överst (kräver 230) och omkörningen.
if ! ZEUS_TEST_DB="$DB" sh "$DIR/kanvas_ordning_243.sh"; then fail=1; fi
# 237: den gemensamma provtabellen för skyddade sökvägar (samma som tests/test_skydd_237.py kör mot path_allowed).
if ! $Q -d "$DB" -v tabell="$(cat "$REPO/tests/fixtures/skyddade_sokvagar_237.json")" -f "$DIR/skydd_237.sql" >/dev/null; then echo "skyddade sökvägar 237 misslyckades" >&2; fail=1; else echo "skyddade sökvägar 237: ok"; fi
# 237: ägarens riktiga väg (session_user authenticator), som 239:s edge_agare_239.sql.
# Antalet räknas: filen skriver "ägarens väg 237: n/n" och nekar själv om något prov är rött eller saknas.
if ! a237=$(psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/projektimport_agare_237.sql" 2>&1); then echo "ägarens väg 237 misslyckades: $a237" >&2; fail=1
else
  r237=$(printf '%s\n' "$a237" | sed -n 's/.*ägarens väg 237: \([0-9]*\/[0-9]*\).*/\1/p' | tail -1)
  t237=$(psql -X -A -t -q -d "$DB" -c "select count(*) from pg_proc where proname = 'zeus_selftest_projektimport_237'")
  echo "ägarens väg 237: ${r237:-okänt}"
  if [ -z "$r237" ] || [ "${r237%/*}" != "${r237#*/}" ] || [ "$t237" != "1" ]; then echo "ägarens väg 237: fel antal ($r237)" >&2; fail=1; fi
fi
# 237: mutationsprov för importen, baslinjen och grindarna före Proceed.
# Antalet räknas: varje fångad mutation skriver en rad "... fångas av ...", och det ska vara lika många som anropen i filen.
if ! m237=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/projektimport_mutation_237.sql"); then echo "mutationsprov 237 misslyckades" >&2; fail=1
else
  n237=$(printf '%s\n' "$m237" | grep -c ' fångas av ' || true)
  v237=$(grep -c '^select pg_temp\.mutera(' "$DIR/projektimport_mutation_237.sql")
  echo "mutationsprov 237: $n237/$v237, tömning nekas i 7 tabeller (2 mutationer)"
  if [ "$n237" != "$v237" ]; then echo "mutationsprov 237: $n237 av $v237 mutationer fångades" >&2; fail=1; fi
fi
# 237 (Qodo #560, fynd 7): två samtidiga importer prövar totaltaket en i taget (rullas tillbaka).
if ! sh "$DIR/projektimport_samtidig_237.sh"; then fail=1; fi
# 263: baslinjen ryms (mallen projekt_baseline v2: svaret i finish_task.summary), idempotens och mutationsprov.
# Antalet räknas som för 237: varje fångad mutation skriver en rad "... fångas av ...".
if ! m263=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/baslinje_263.sql"); then echo "mutationsprov 263 misslyckades" >&2; fail=1
else
  n263=$(printf '%s\n' "$m263" | grep -c ' fångas av ' || true)
  v263=$(grep -cE '^select pg_temp\.(rott|mutera263|mutera237)\(' "$DIR/baslinje_263.sql")
  echo "mutationsprov 263: $n263/$v263"
  if [ "$n263" != "$v263" ]; then echo "mutationsprov 263: $n263 av $v263 mutationer fångades" >&2; fail=1; fi
fi
# 265: ägarens avsikt (Tobias 2026-11-07: fråga i stället för att gissa), idempotens och mutationsprov, och ägarens
# riktiga väg (session_user authenticator) för svaret, zeus_avsikt_satt och Proceed. Antalen räknas som för 237 och 263.
if ! m265=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/avsikt_265.sql" 2>&1); then echo "mutationsprov 265 misslyckades: $m265" >&2; fail=1
else
  n265=$(printf '%s\n' "$m265" | grep -c ' fångas av ' || true)
  v265=$(grep -cE '^select pg_temp\.(rott|mutera265)\(' "$DIR/avsikt_265.sql")
  echo "mutationsprov 265: $n265/$v265"
  if [ "$n265" != "$v265" ]; then echo "mutationsprov 265: $n265 av $v265 mutationer fångades" >&2; fail=1; fi
fi
if ! a265=$(psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/avsikt_agare_265.sql" 2>&1); then echo "ägarens väg 265 misslyckades: $a265" >&2; fail=1
else
  r265=$(printf '%s\n' "$a265" | sed -n 's/.*ägarens väg 265: \([0-9]*\/[0-9]*\).*/\1/p' | tail -1)
  echo "ägarens väg 265: ${r265:-okänt}"
  if [ "$r265" != "13/13" ]; then echo "ägarens väg 265: fel antal ($r265)" >&2; fail=1; fi
fi
# 266: incidentutredaren väljer bara verktygskompatibel modell; verkligt urval, idempotens och fyra mutationsprov.
if ! m266=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/incidentverktyg_266.sql"); then
  echo "mutationsprov 266 misslyckades" >&2; fail=1
else
  n266=$(printf '%s\n' "$m266" | grep -c ' fångas av ' || true)
  echo "mutationsprov 266: $n266/4"
  if [ "$n266" != "4" ]; then echo "mutationsprov 266: $n266 av 4 mutationer fångades" >&2; fail=1; fi
fi
# 240: byggvägen för ett importerat repo. Omkörningen (idempotens), ägarens riktiga väg (session_user authenticator)
# och mutationsprov; antalen räknas som för 237.
if ! $Q -d "$DB" -f "$REPO/supabase/migrations/240_bygg_importerat_repo.sql" >/dev/null 2>&1; then echo "240 gick inte att köra igen" >&2; fail=1; else echo "omkörning 240: ok"; fi
if ! a240=$(psql -X -v ON_ERROR_STOP=1 -q -d "$DB" -f "$DIR/importbygge_agare_240.sql" 2>&1); then echo "ägarens väg 240 misslyckades: $a240" >&2; fail=1
else
  r240=$(printf '%s\n' "$a240" | sed -n 's/.*ägarens väg 240: \([0-9]*\/[0-9]*\).*/\1/p' | tail -1)
  echo "ägarens väg 240: ${r240:-okänt}"
  if [ "$r240" != "15/15" ]; then echo "ägarens väg 240: fel antal ($r240)" >&2; fail=1; fi
fi
if ! m240=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/importbygge_mutation_240.sql" 2>&1); then echo "mutationsprov 240 misslyckades: $m240" >&2; fail=1
else
  n240=$(printf '%s\n' "$m240" | grep -c ' fångas av ' || true)
  v240=$(grep -cE '^select pg_temp\.(mutera240|kor240)\(' "$DIR/importbygge_mutation_240.sql")
  echo "mutationsprov 240: $n240/$v240"
  if [ "$n240" != "$v240" ]; then echo "mutationsprov 240: $n240 av $v240 mutationer fångades" >&2; fail=1; fi
fi
# Exercise the actual cron entrypoint, including role switching and a populated portfolio.
if [ -n "$m276" ]; then
  applicera "$m276"
  $Q -d "$DB" -f "$DIR/granskare_valfri_276.sql"
fi
#278: preserve the canonical matrix and concurrent lock/budget cases before281.
$Q -d "$DB" -f "$DIR/m3m4_scheduler.sql"
if [ -n "${ZEUS_M4A_CI_CONTAINER:-}" ]; then
  ZEUS_M4A_BASE_DB="$DB" python3 "$REPO/tests/test_m3m4_scheduler_contract.py" --postgres-container "$ZEUS_M4A_CI_CONTAINER"
fi
#279 replaces candidate sorting after all retained historical tests.
if [ -n "$m279" ]; then
  applicera "$m279"
  $Q -d "$DB" -f "$DIR/modellval_279.sql"
  $Q -d "$DB" -f "$DIR/fixture_population_279.sql"
  sh "$DIR/locks_279.sh" "$DB"
  $Q -d "$DB" -f "$DIR/checkpoint_279.sql"
fi
#280 replaces provider-only exclusion after retained279 behavior tests.
if [ -n "$m280" ]; then
  applicera "$m280"
  $Q -d "$DB" -f "$DIR/providerparallelitet_280.sql"
  $Q -d "$DB" -f "$DIR/fixture_population_279.sql"
  sh "$DIR/locks_279.sh" "$DB"
  # Provider preference changes must preserve checkpoint and money behavior.
  $Q -d "$DB" -f "$DIR/checkpoint_279.sql"
fi
#281 adds bounded idle fairness after all retained279/280 fixtures.
if [ -n "$m281" ]; then
  applicera "$m281"
  $Q -d "$DB" -f "$DIR/scheduler_fallthrough_281.sql"
  $Q -d "$DB" -f "$DIR/m3m4_scheduler.sql"

fi
# 285 körs efter de bevarade historiska 279/280/281-proven; katalog, populationer och mutanter rullas tillbaka.
if [ -n "$m285" ]; then
  $Q -d "$DB" -f "$DIR/budgetfixtur_katalog_285.sql"
  $Q -d "$DB" -f "$DIR/budgetfixtur_populationer_285.sql"
  applicera "$m285"
fi
#287 (startväg för kvittona) kräver 279:s rankning och körs därför efter 279–281, som i drift.
if [ -n "$m287" ]; then
  applicera "$m287"
  # Självtest, tidsgränser med riktig klocka, idempotens, återställning och mutationsprov.
  u287=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/startvag_287.sql") || { echo "prov 287 misslyckades" >&2; exit 1; }
  n287=$(printf '%s\n' "$u287" | grep -c ' fångas av fall ' || true)
  v287=$(grep -cE '^select pg_temp\.mutera287\(' "$DIR/startvag_287.sql")
  echo "mutationsprov 287: $n287/$v287"
  if [ "$n287" != "$v287" ]; then echo "mutationsprov 287: $n287 av $v287 mutationer fångades" >&2; exit 1; fi
fi
#294 (pausen av 287) kräver 287 och körs därför direkt efter den. Provet lägger riktiga startkort med 287 och visar
#att bara de orörda tas bort.
if [ -n "$m294" ]; then
  u294=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/paus_294.sql") || { echo "prov 294 misslyckades" >&2; exit 1; }
  printf '%s\n' "$u294" | grep -q '294: prov klart' || { echo "prov 294 gav inget slutbesked" >&2; exit 1; }
  echo "prov 294: ok"
  applicera "$m294"
fi
#295 (rättningen av 287) körs efter 294. Samtidigheten prövas med verkliga sessioner i en kastbar kopia, eftersom
#provet committar sina fixturer.
if [ -n "$m295" ]; then
  # Definitionerna före 295, för återställningsprovet nedan.
  fore295() { psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -c "select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text) from pg_proc p where p.oid = '$1'::regprocedure"; }
  fore_vakt=$(fore295 'zeus_modellanslutning_reserve_guard()')
  fore_start=$(fore295 'zeus_kvitto_startvag_287(text,timestamptz)')
  applicera "$m295"
  # Självtestsvepet ovan körs före 287, 294 och 295. Efter 295 prövas därför dess eget självtest, och 273:s, 287:s
  # och 294:s en gång till mot de ändrade funktionerna.
  for st in zeus_selftest_startvag_las_295:4 zeus_selftest_kvitto_startvag_287:7 zeus_selftest_startvag_paus_294:3 zeus_selftest_modellanslutning_273:12; do
    fn=${st%%:*}; vantat=${st##*:}
    utfall=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -c "select count(*) filter (where ok) || '/' || count(*) from $fn()")
    echo "$fn efter 295: $utfall"
    if [ "$utfall" != "$vantat/$vantat" ]; then echo "$fn efter 295: $utfall, väntade $vantat/$vantat" >&2; exit 1; fi
  done
  db295="${DB}_295_$$"
  createdb --template="$DB" -- "$db295"
  if PGDATABASE="$db295" python3 "$DIR/startvag_295_samtidighet.py" >/dev/null; then
    dropdb -- "$db295"; echo "samtidighetsprov 295: ok"
  else
    dropdb -- "$db295"; echo "samtidighetsprov 295 misslyckades" >&2; exit 1
  fi
  # Återställningspaketet: i en kastbar kopia, två gånger, mot definitionerna före 295.
  createdb --template="$DB" -- "$db295"
  if a295=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db295" -v paket="$REPO/supabase/rollback/295_startvag_las.sql" \
       -v fore_vakt="$fore_vakt" -v fore_start="$fore_start" -f "$DIR/aterstallning_295.sql" 2>&1); then
    dropdb -- "$db295"
  else
    dropdb -- "$db295"; echo "återställning 295 misslyckades: $a295" >&2; exit 1
  fi
  for rad in '295 åter: 7/7' '273 åter: 12/12' '295 åter: prov klart'; do
    printf '%s\n' "$a295" | grep -qx "$rad" || { echo "återställning 295: saknar \"$rad\": $a295" >&2; exit 1; }
  done
  echo "återställning 295: ok"
fi
#297 (självtestet för 294 efter 295) kräver båda och körs sist av de tre. Provet låtsas en cron.job.
if [ -n "$m297" ]; then
  applicera "$m297"
  u297=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -f "$DIR/sjalvtest_297.sql") || { echo "prov 297 misslyckades" >&2; exit 1; }
  printf '%s\n' "$u297" | grep -q '297: prov klart' || { echo "prov 297 gav inget slutbesked" >&2; exit 1; }
  echo "prov 297: ok"
fi
#299 slår på molnet (ägarbeslut). Den kräver 295 och prövas sist, i en transaktion som rullas tillbaka, så att
#flaggan inte ändrar senare prov i kedjan. Självtestet ska ge 2/2 och en andra körning ska inte ändra något.
if [ -n "$m299" ]; then
  u299=$({ echo "begin;"; cat "$m299"; echo; cat "$m299"; echo;
           echo "select 'st299:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_molnet_299();";
           echo "rollback;"; } | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB") || { echo "prov 299 misslyckades" >&2; exit 1; }
  printf '%s\n' "$u299" | grep -q '^st299:2/2$' || { echo "prov 299: $u299" >&2; exit 1; }
  echo "prov 299: 2/2"
fi
#302 (tabellåsen i 226:s självtest och i den bundna nyckelläsningen väntar högst 3 s) ändrar 279:s och 280:s
#funktioner och körs därför efter dem, som i drift. Definitionerna före 302 läses av för återställningsprovet nedan.
#279:s låsprov körs igen mot den ändrade funktionen: aktiveringsspärren och 36/36 ska stå sig.
if [ -n "$m302" ]; then
  fore302() { psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$DB" -c "select md5(pg_get_functiondef(p.oid) || coalesce(p.proacl::text, '') || p.proowner::regrole::text) from pg_proc p where p.oid = '$1'::regprocedure"; }
  fore302_226=$(fore302 'zeus_selftest_utforska_226()')
  fore302_key=$(fore302 'zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)')
  applicera "$m302"
  sh "$DIR/locks_279.sh" "$DB"
  # Väntan på tabellåsen med en annan session som håller autovacuums låsläge, återställningen och spärren, i en
  # kastbar kopia. Här, innan 167/170 lägger beständiga fixturer (aktiva workers, ett taget uppdrag) som gör att
  # 226:s självtest vägrar köra utanför ett lugnt underhållsfönster.
  ZEUS_TEST_DB="$DB" FORE302_226="$fore302_226" FORE302_KEY="$fore302_key" sh "$DIR/las_vantar_kort_302.sh"
fi
# Veckopunkt 4: tio ursprungliga sviter plus261, oförändrade orelaterade data.
# Den committed uppställningen stannar i en separat kopia och påverkar inga senare prov. Kopian tas här, före
# nattsviterna; proven i den körs i den parallella delen (4b, block 271-318).
db271="${DB}_271_$$"
if [ "$DEL" = alla ] || [ "$DEL" = bas ] || [ "$DEL" = grund ]; then createdb --template="$DB" -- "$db271"; fi

$Q -d "$DB" -f "$DIR/nightly_selftests.sql"
# 282: samma22fall i olika verkliga budgetpopulationer, båda sessionstyper,
# gammal-fixtur-reproduktion, summaspärrmutation och katalog-/rollbackparitet.
$Q -d "$DB" -f "$DIR/projektimport_migration_282.sql"
ZEUS_TEST_DB="$DB" sh "$DIR/projektimport_populationer_282.sh"
# 283: bevara extern historik, entydig källa/identitet och strikt fyra-falls självtest.
$Q -d "$DB" -f "$DIR/audit_kallidentitet_283.sql"
# 167 behöver flera verkliga databassessioner och körs sist så dess beständiga
# testfixturer inte påverkar nattens rollback-självtester.
if ! sh "$DIR/v5_budget_idempotency_167.sh"; then fail=1; fi
# 170 rättar 167 (bindning före körning, svep, misslyckad, avbrott före dispatch).
if ! sh "$DIR/v5_rattning_170.sh"; then fail=1; fi
# Produktionsdriften ligger på 159. Bevisa separat att 169 inte råkar kräva
# någon av de ännu ej installerade migrationerna 160--168.
if ! sh "$DIR/retire_kain_159.sh"; then fail=1; fi
# 264: släppet hoppar över en rad som en annan session håller (for update skip locked), med mutationsprov. Körs sist:
# fixturen måste sparas för att den andra sessionen ska se den.
if ! ZEUS_TEST_DB="$DB" sh "$DIR/reservation_las_264.sh"; then fail=1; fi
# 267: actual owner/server/anon identities, no receipt writes.
$Q -d "$DB" -f "$DIR/kontrollkvitto_267.sql"
# 274: riskbaserade kvalitetsbevis, ägarspärr, fynd, versionsbindning och återspelning.
$Q -d "$DB" -f "$DIR/riskbaserad_kvalitet_274.sql"
# Prova 275:s beteende med senare ändringar installerade. Återinstallation
# av 275:s originaldefinitioner provas vid 275 i nummerloopen.
$Q -v enbart_beteende_275=1 -d "$DB" -f "$DIR/intern_verifiering_275.sql"
# 268 skriver bara en testdefinition; inget budgetvärde ändras av migrationsfilen. Körs sist så
# takvärdet inte påverkar senare prov.
$Q -d "$DB" -c "update public.zeus_installningar set varde='5000'::jsonb where nyckel='budget.manadstak_totalt_sek'"
$Q -d "$DB" -f "$DIR/totaltak_5000_268.sql"
#310: actual ordering/scope/owner behaviour and a late-epoch mutation. Körs före den parallella delen
# (4b), eftersom den ansluter till $DB; allt i den rullas tillbaka.
if [ -f "$REPO/supabase/migrations/310_felko_textlage_omtagning.sql" ]; then
  $Q -d "$DB" -f "$DIR/felko_textlage_310.sql"
fi
# Projektmallen supabase-app (byggare 4): mallens migrationer med RLS i en egen databas (aldrig $DB), med mutationsprov.
# Några sekunder; körs i varje del som resten av basen (ingen ny DEL-gren).
if ! ZEUS_RLS_DB="${DB}_rls" sh "$DIR/projektmall_rls.sh"; then echo "prov projektmall_rls misslyckades" >&2; fail=1; fi
fi
# Basbilden sparas: hela klustret (pg_dumpall), skalets variabler med gemena namn som proven efter basen läser (m332 och
# de andra sökvägarna, db271, fore304 ...) och avtrycket. Bara när basen är grön; annars blir jobbet grund rött och
# delarna körs inte.
if [ "$DEL" = grund ]; then
  if [ "$fail" != 0 ]; then echo "selftest.sh: basen är röd; ingen basbild sparas" >&2; exit 1; fi
  mkdir -p "$BILD"
  echo "selftest.sh: basbilden med $(pg_dumpall --version) mot servern $(psql -X -A -t -d postgres -c 'show server_version')"
  pg_dumpall --no-role-passwords >"$BILD/kluster.sql" || { echo "basbilden: pg_dumpall misslyckades" >&2; exit 1; }
  : >"$BILD/variabler.sh"
  for basbild_n in $(set | sed -n 's/^\([a-z_][a-z0-9_]*\)=.*/\1/p' | sort -u); do
    case "$basbild_n" in fail|aterstalld|basbild_*) continue ;; esac
    eval "basbild_v=\${$basbild_n-}"
    printf "%s='%s'\n" "$basbild_n" "$(printf '%s' "$basbild_v" | sed "s/'/'\\\\''/g")" >>"$BILD/variabler.sh"
  done
  basbild_avtryck >"$BILD/avtryck.txt" || { echo "basbilden: avtrycket gick inte att räkna" >&2; exit 1; }
  echo "selftest.sh: del grund klar; basbilden sparad i $BILD ($(wc -c <"$BILD/kluster.sql") byte, $(grep -c . "$BILD/variabler.sh") variabler, $(grep -c . "$BILD/avtryck.txt") avtryck)"
  exit 0
fi
# 4b: härifrån till slutet arbetar varje block bara i egna kastbara kopior. Fyra grupper körs parallellt: 271-318
# (271:s kopia ovan och 300–318), 319, 320 och 315-322; parallella_klara (överst) väntar in dem sist. 328 är en femte
# grupp av samma slag (en egen kastbar kopia med 319).
# Delning: blocken körs i delarna alla och bas, inte i slut-N (if-satsen slutar efter parallella_klara).
if [ "$DEL" = alla ] || [ "$DEL" = bas ]; then
PAR=$(mktemp -d)
( fail=0
if $Q -d "$db271" -f "$DIR/sjalvtest_isolering_271.sql" && $Q -d "$db271" -f "$DIR/larande_populationer_271.sql" \
   && $Q -d "$db271" -f "$DIR/incident_populationer_271.sql"; then
  dropdb --if-exists -- "$db271"
else
  status271=$?
  dropdb --if-exists -- "$db271" || true
  exit "$status271"
fi
# 300: arkivet för underlag. Återställningen och en ny körning av 300 i en kastbar kopia: vyn och vakten ska
# fungera efter båda, och självtestet ska ge 4/4 igen.
db300="${DB}_300_$$"
createdb --template="$DB" -- "$db300"
if a300=$({ cat "$REPO/supabase/rollback/300_underlag_arkiv.sql"; echo;
            echo "select 'efter_ater:' || count(*) from zeus_ide_underlag_status;";
            cat "$REPO/supabase/migrations/300_underlag_arkiv.sql"; echo;
            echo "select 'st300:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_underlag_arkiv_300();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db300" 2>&1); then
  dropdb -- "$db300"
else
  dropdb -- "$db300"; echo "300 återställning och omkörning misslyckades: $a300" >&2; fail=1
fi
if printf '%s\n' "$a300" | grep -qx 'st300:4/4'; then echo "300: återställning och omkörning ok"; else echo "300: $a300" >&2; fail=1; fi
# 301: provbänken delar zeus nycklar. Proven i en kastbar kopia (nycklar läggs in där), sedan återställningen och
# en ny körning av 301: återställningen inaktiverar bara 301:s delningar, och självtestet ska ge 3/3 igen.
db301="${DB}_301_$$"
createdb --template="$DB" -- "$db301"
if a301=$({ cat "$DIR/provbank_nycklar_301.sql"; echo;
            cat "$REPO/supabase/rollback/301_provbank_nycklar.sql"; echo;
            echo "select 'efter_ater:' || count(*) from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id where w.slug = 'provbank' and s.aktiv;";
            cat "$REPO/supabase/migrations/301_provbank_nycklar.sql"; echo;
            echo "select 'st301:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_provbank_nycklar_301();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db301" 2>&1); then
  dropdb -- "$db301"
else
  dropdb -- "$db301"; echo "301 prov, återställning och omkörning misslyckades: $a301" >&2; fail=1
fi
if printf '%s\n' "$a301" | grep -q '^FEL'; then echo "301: $a301" >&2; fail=1
elif printf '%s\n' "$a301" | grep -qx 'antal 11' && printf '%s\n' "$a301" | grep -qx 'efter_ater:1' \
     && printf '%s\n' "$a301" | grep -qx 'st301:3/3'; then echo "301: 11 prov, återställning och omkörning ok"
else echo "301: $a301" >&2; fail=1; fi
# 303: leverantörsborttaget (#516) körs i drift efter 301 och prövas därför sist, i en kastbar kopia. Först det
# driftlika underlaget (aktiva nycklar med loggrader, modellbudget, historik), sedan migrationen, en omkörning,
# rollbacken (exakt återställning) och en ny körning. En migration som raderar nyckelrader stoppas av underlaget.
if [ -n "$m303" ]; then
  db303="${DB}_303_$$"
  createdb --template="$DB" -- "$db303"
  if a303=$(cd "$DIR" && { cat "$DIR/leverantorsborttag_fore_303.sql"; echo; cat "$DIR/leverantorsborttag_303.sql"; } \
            | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db303" 2>&1); then
    dropdb -- "$db303"
  else
    dropdb -- "$db303"; echo "303 prov misslyckades: $a303" >&2; fail=1
  fi
  if printf '%s\n' "$a303" | grep -q '^FEL'; then echo "303: $a303" >&2; fail=1
  elif printf '%s\n' "$a303" | grep -qx 'antal 13'; then echo "303: 13 prov (driftlikt underlag, omkörning, rollback, ny körning) ok"
  else echo "303: $a303" >&2; fail=1; fi
fi
# 304: källan för "Pågår nu" körs i kedjan i nummerordning (bara 221 krävs) och dess självtest ingår ovan. Här, i en
# kastbar kopia: omklassningen vid omkörning, filtret mot installerade migrationer (supabase_migrations som stubbe
# bara i kopian), vyn som ägaren, rollbacken mot fingeravtrycket före 304, en andra rollback och en ny körning.
if [ -n "$fore304" ]; then
  db304="${DB}_304_$$"
  createdb --template="$DB" -- "$db304"
  if a304=$(cd "$DIR" && psql -X -v ON_ERROR_STOP=1 -q -A -t -v fore304="$fore304" -d "$db304" -f "$DIR/pagar_nu_304.sql" 2>&1); then
    dropdb -- "$db304"
  else
    dropdb -- "$db304"; echo "304 prov misslyckades: $a304" >&2; fail=1
  fi
  if printf '%s\n' "$a304" | grep -q '^FEL'; then echo "304: $a304" >&2; fail=1
  elif printf '%s\n' "$a304" | grep -qx 'antal 13'; then echo "304: 13 prov (omklassning, filter, vy, rollback, ny körning) ok"
  else echo "304: $a304" >&2; fail=1; fi
else
  echo "304: fingeravtrycket före 304 lästes inte" >&2; fail=1
fi
# 269 (omskrivning Tobias 2026-11-13): i drift är 284 installerad före 269. I en kastbar kopia av den färdiga kedjan:
# en ny körning av 269 (då med 284 på plats) ska ge exakt samma zeus_utredning_starta som kedjan (269 före 284),
# rollbacken ska ta bort 269 och låta 261:s och 284:s självtester vara gröna, och en ny körning efter rollbacken ska
# ge samma starta igen med alla tre självtester gröna.
db269="${DB}_269_$$"
createdb --template="$DB" -- "$db269"
m269="$REPO/supabase/migrations/269_utredning_till_beslut.sql"
s269="select 'starta:' || md5(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure));"
t269="select 'st261:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_incidenter_261();
select 'st284:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_larm_utreds_inte_284();"
u269="select 'st269:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_utredning_till_beslut_269();"
if a269=$({ echo "$s269"; cat "$m269"; echo; echo "$s269"; echo "$t269"; echo "$u269";
            cat "$REPO/supabase/rollback/269_utredning_till_beslut.sql"; echo;
            echo "select 'efter_ater:' || count(*) from pg_proc where proname like 'zeus_utredning_agarfraga%269';"; echo "$t269";
            cat "$m269"; echo; echo "$s269"; echo "$t269"; echo "$u269"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db269" 2>&1); then
  dropdb -- "$db269"
else
  dropdb -- "$db269"; echo "269 omkörning, återställning och ny körning misslyckades: $a269" >&2; fail=1
fi
n269=$(printf '%s\n' "$a269" | grep '^starta:' | sort -u | wc -l)
if [ "$n269" = 1 ] && [ "$(printf '%s\n' "$a269" | grep -c '^starta:')" = 3 ] \
   && printf '%s\n' "$a269" | grep -qx 'efter_ater:0' \
   && [ "$(printf '%s\n' "$a269" | grep -E '^st(261|284|269):' | awk -F'[:/]' '$2!=$3 || $3==0' | wc -l)" = 0 ] \
   && [ "$(printf '%s\n' "$a269" | grep -cE '^st(261|284):')" = 6 ] \
   && [ "$(printf '%s\n' "$a269" | grep -cx 'st269:5/5')" = 2 ]; then
  echo "269: omkörning med 284, återställning och ny körning ok"
else echo "269: $a269" >&2; fail=1; fi
# 269 utan 284 (Codex på #786): rollbacken av 284 och sedan av 269 i en kastbar kopia. Den återställda
# zeus_utredning_starta får inte nämna 284:s funktion, och ett riktigt anrop på ett öppet incidentärende får inte falla
# på att den saknas.
db269u="${DB}_269u_$$"
createdb --template="$DB" -- "$db269u"
if a269u=$({ cat "$REPO/supabase/rollback/284_larm_utreds_inte_automatiskt.sql"; echo;
             cat "$REPO/supabase/rollback/269_utredning_till_beslut.sql"; echo;
             cat <<'SQL'
select 'utan284:' || (to_regprocedure('zeus_utredning_undantagen(text)') is null);
select 'namner284:' || (position('zeus_utredning_undantagen' in pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure)) > 0);
begin;
select set_config('zeus.moln_dispatch_av','1',true);
do $starta269u$
declare a uuid; r uuid;
begin
  a := zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','selftest',
    'signatur',gen_random_uuid()::text,'rubrik','Självtest: starta efter rollback utan 284',
    'beskrivning','Syntetiskt underlag utan modelltrafik.'));
  begin
    r := zeus_utredning_starta(a, 'svep');
    raise notice 'starta:ok';
  exception when undefined_function then
    raise exception 'starta föll på en funktion som saknas: %', sqlerrm;
  end;
end $starta269u$;
rollback;
SQL
           } | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db269u" 2>&1); then
  dropdb -- "$db269u"
else
  dropdb -- "$db269u"; echo "269 utan 284: $a269u" >&2; fail=1
fi
if printf '%s\n' "$a269u" | grep -qx 'utan284:true' && printf '%s\n' "$a269u" | grep -qx 'namner284:false' \
   && printf '%s\n' "$a269u" | grep -q 'starta:ok'; then
  echo "269: rollback utan 284 och anrop av starta ok"
else echo "269 utan 284: $a269u" >&2; fail=1; fi
# 306: läshindret i underlagskön (Tobias 2026-11-13). I en kastbar kopia: självtestet, återställningen (tilläggen
# borta, inställningen och larmfunktionen borttagna), en ny körning av 306, en andra körning (idempotent) och
# självtestet igen. Båda gångerna ska alla rader vara ok.
db306="${DB}_306_$$"
createdb --template="$DB" -- "$db306"
if a306=$({ echo "select 'st306:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_underlagshinder_306();";
            # Ett öppet larm före återställningen ska vara stängt efteråt (Codex på #791).
            echo "select 'larm_id:' || zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'underlag_vakt', 'signatur', 'underlag306:prov', 'ansvarig', 'agaren', 'rubrik', 'Prov 306', 'beskrivning', 'Prov 306'));"
            echo "select 'larm_fore:' || count(*) from zeus_arende where kalla = 'underlag_vakt' and signatur = 'underlag306:prov' and status = 'oppen';"
            cat "$REPO/supabase/rollback/306_underlagshinder_larm.sql"; echo;
            echo "select 'larm_efter:' || count(*) from zeus_arende where kalla = 'underlag_vakt' and status in ('oppen', 'pagar');";
            echo "select 'efter_ater:' || (position('306 (Tobias' in pg_get_functiondef('zeus_nasta_plan_hinder(uuid)'::regprocedure)) + position('306 (Tobias' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)))
                  || ':' || (select count(*) from zeus_installningar where nyckel = 'underlag.larm_forsok')
                  || ':' || coalesce(to_regprocedure('zeus_underlag_larm_306()')::text, 'borta');";
            cat "$REPO/supabase/migrations/306_underlagshinder_larm.sql"; echo;
            cat "$REPO/supabase/migrations/306_underlagshinder_larm.sql"; echo;
            echo "select 'st306:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_underlagshinder_306();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db306" 2>&1); then
  dropdb -- "$db306"
else
  dropdb -- "$db306"; echo "306 återställning och omkörning misslyckades: $a306" >&2; fail=1
fi
if [ "$(printf '%s\n' "$a306" | grep -cx 'st306:10/10')" = "2" ] && printf '%s\n' "$a306" | grep -qx 'efter_ater:0:0:borta' \
   && printf '%s\n' "$a306" | grep -qx 'larm_fore:1' && printf '%s\n' "$a306" | grep -qx 'larm_efter:0'; then
  echo "306: självtest 10/10, öppet larm stängt av återställningen, omkörning och självtest 10/10 igen ok"
else
  echo "306: $a306" >&2; fail=1
fi
# 308: ett läge per projekt (Tobias 2026-11-13, projektresan etapp 1). I en kastbar kopia: självtestet, återställningen
# (funktionen och självtestet borta), en ny körning av 308, en andra körning (idempotent) och självtestet igen.
db308="${DB}_308_$$"
createdb --template="$DB" -- "$db308"
if a308=$({ echo "select 'st308:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_projekt_lage_308();";
            cat "$REPO/supabase/rollback/308_projekt_lage.sql"; echo;
            echo "select 'efter_ater:' || count(*) from pg_proc where proname in ('zeus_projektens_lage', 'zeus_projekt_planhinder_308', 'zeus_selftest_projekt_lage_308');";
            cat "$REPO/supabase/migrations/308_projekt_lage.sql"; echo;
            cat "$REPO/supabase/migrations/308_projekt_lage.sql"; echo;
            echo "select 'st308:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_projekt_lage_308();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db308" 2>&1); then
  dropdb -- "$db308"
else
  dropdb -- "$db308"; echo "308 återställning och omkörning misslyckades: $a308" >&2; fail=1
fi
if [ "$(printf '%s\n' "$a308" | grep -cx 'st308:11/11')" = "2" ] && printf '%s\n' "$a308" | grep -qx 'efter_ater:0'; then
  echo "308: självtest 11/11, återställning, omkörning och självtest 11/11 igen ok"
else
  echo "308: $a308" >&2; fail=1
fi
# 334: mandattillägg (K3). 334 körs i nummerordningen ovan; här: självtest 10/10, återställning till 073:s
# tillater, idempotent andra återställning, 334 två gånger och självtest igen (tests/db/mandat_tillagg_334.sh).
if [ -f "$REPO/supabase/migrations/334_mandat_tillagg.sql" ]; then
  if ! sh "$DIR/mandat_tillagg_334.sh" "$DB"; then echo "prov 334 misslyckades" >&2; fail=1; fi
fi
# 309: gamla tekniska larm blir inga ägarfrågor (Tobias 2026-11-13: "Yes to build point 2"). I en kastbar kopia:
# självtestet, återställningen (309:s text borta ur båda funktionerna, hjälpfunktionen borttagen), en ny körning av
# 309, en andra körning (idempotent) och självtestet igen. Båda gångerna ska alla rader vara ok.
db309="${DB}_309_$$"
createdb --template="$DB" -- "$db309"
if a309=$({ echo "select 'st309:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_gamla_larm_309();";
            cat "$REPO/supabase/rollback/309_gamla_larm_fragas_inte.sql"; echo;
            echo "select 'efter_ater:' || (position('309' in pg_get_functiondef('zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure)) + position('309' in pg_get_functiondef('zeus_utredning_agarfraga_269(uuid)'::regprocedure)))
                  || ':' || (position('x.forsok = 0 loop' in pg_get_functiondef('zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure)) > 0)
                  || ':' || coalesce(to_regprocedure('zeus_beteende_fraga_inaktuell_309(uuid)')::text, 'borta');";
            cat "$REPO/supabase/migrations/309_gamla_larm_fragas_inte.sql"; echo;
            cat "$REPO/supabase/migrations/309_gamla_larm_fragas_inte.sql"; echo;
            echo "select 'st309:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_gamla_larm_309();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db309" 2>&1); then
  dropdb -- "$db309"
else
  dropdb -- "$db309"; echo "309 återställning och omkörning misslyckades: $a309" >&2; fail=1
fi
if [ "$(printf '%s\n' "$a309" | grep -cx 'st309:6/6')" = "2" ] && printf '%s\n' "$a309" | grep -qx 'efter_ater:0:true:borta'; then
  echo "309: självtest 6/6, återställning till 264 och 269, omkörning och självtest 6/6 igen ok"
else
  echo "309: $a309" >&2; fail=1
fi
# 310: i en kastbar kopia återställning (042:s funktion och 192:s vy ordagrant, index och självtest bort), en andra
# återställning, två nya körningar av 310 och självtestet igen (granskningen av 6b1525a9).
db310="${DB}_310_$$"
createdb --template="$DB" -- "$db310"
if a310=$({ echo "begin;"; cat "$REPO/supabase/rollback/310_felko_textlage_omtagning.sql"; echo; echo "commit;";
            echo "select 'efter_ater:' || md5(prosrc) || ':' || md5(pg_get_viewdef('zeus_handelselogg'::regclass, true)) || ':'
                  || (to_regclass('agent_events_moln_begaran_310') is null and to_regprocedure('zeus_selftest_felko_omtagning_725()') is null)
                  from pg_proc where oid = 'zeus_felko_atgard(uuid,text)'::regprocedure;";
            echo "begin;"; cat "$REPO/supabase/rollback/310_felko_textlage_omtagning.sql"; echo; echo "commit;";
            for i in 1 2; do echo "begin;"; cat "$REPO/supabase/migrations/310_felko_textlage_omtagning.sql"; echo; echo "commit;"; done
            echo "select set_config('zeus.moln_dispatch_av', '1', false);";
            echo "select 'st310:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_felko_omtagning_725();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db310" 2>&1); then
  dropdb -- "$db310"
else
  dropdb -- "$db310"; echo "310 återställning och omkörning misslyckades: $a310" >&2; fail=1
fi
if printf '%s\n' "$a310" | grep -qx 'efter_ater:feb0e20cc204e73c77f65d8a4ccb753c:b3ac8e2f22ea313b98b40c355aba8e23:true' \
   && printf '%s\n' "$a310" | grep -qx 'st310:13/13'; then
  echo "310: återställning till 042 och 192, omkörning två gånger och självtest 13/13 ok"
else
  echo "310: $a310" >&2; fail=1
fi
# 307: återstart lägger tillbaka fasen (Tobias 2026-11-13). I en kastbar kopia: självtestet, återställningen (081:s
# funktion ordagrant, md5 och rättigheter), en ny körning av 307, en andra körning (idempotent) och självtestet igen.
db307="${DB}_307_$$"
createdb --template="$DB" -- "$db307"
if a307=$({ echo "select 'st307:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_aterstart_fas_307();";
            cat "$REPO/supabase/rollback/307_aterstart_aterstaller_fas.sql"; echo;
            echo "select 'efter_ater:' || md5(prosrc) || ':' || proacl::text || ':' || (select count(*) from pg_proc where proname = 'zeus_selftest_aterstart_fas_307') from pg_proc where oid = 'zeus_projekt_pausa(uuid,boolean)'::regprocedure;";
            cat "$REPO/supabase/migrations/307_aterstart_aterstaller_fas.sql"; echo;
            cat "$REPO/supabase/migrations/307_aterstart_aterstaller_fas.sql"; echo;
            echo "select 'st307:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_aterstart_fas_307();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db307" 2>&1); then
  dropdb -- "$db307"
else
  dropdb -- "$db307"; echo "307 återställning och omkörning misslyckades: $a307" >&2; fail=1
fi
if [ "$(printf '%s\n' "$a307" | grep -cx 'st307:6/6')" = "2" ] \
   && printf '%s\n' "$a307" | grep -qx 'efter_ater:b50e1af9a1a4bbf80d859f90403ea813:{postgres=X/postgres,authenticated=X/postgres}:0'; then
  echo "307: självtest 6/6, återställning till 081, omkörning och självtest 6/6 igen ok"
else
  echo "307: $a307" >&2; fail=1
fi
# 324: atomic attempt receipts and a real two-session replay race.
if ! sh "$DIR/payment_adapter_324.sh"; then fail=1; fi
# 312: zeus_projekt_paus_slutfor låser projektets rad före pausraden (Qodo på #802). Samtidighetsprovet (två sessioner,
# tests/db/paus_lasordning_312.sh) committar en fixtur och körs därför i två egna kastbara kopior: med 210:s version
# (återställningen av 312) ska det visa fel ordning och deadlock, med 312 ska slutförandet vänta och bli klart.
db312l="${DB}_312l_$$"
createdb --template="$DB" -- "$db312l"
if ! $Q -d "$db312l" -f "$REPO/supabase/rollback/312_paus_lasordning.sql" >/dev/null \
   || ! ZEUS_TEST_DB="$db312l" sh "$DIR/paus_lasordning_312.sh" las; then
  echo "312: samtidighetsprovet visade inte felet med 210:s version" >&2; fail=1
fi
dropdb -- "$db312l"
db312o="${DB}_312o_$$"
createdb --template="$DB" -- "$db312o"
if ! ZEUS_TEST_DB="$db312o" sh "$DIR/paus_lasordning_312.sh" ok; then
  echo "312: samtidighetsprovet föll med 312" >&2; fail=1
fi
dropdb -- "$db312o"
# I en kastbar kopia: självtestet, 210:s, 215:s och 307:s självtester, återställningen (210:s funktion ordagrant, md5
# och rättigheter), återställningen en gång till (källan är redan 210:s: ingen ersättning), en ny körning av 312, en
# andra körning (idempotent) och självtesterna igen. Sist återställningen mot en okänd källtext: den ska stanna utan
# att något ändras (Codex på #811).
db312="${DB}_312_$$"
createdb --template="$DB" -- "$db312"
st312="select 'st312:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_paus_lasordning_312();
select 'st210:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_styrkontroller();
select 'st215:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_stanna_efter_del();
select 'st307:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_aterstart_fas_307();"
lage312="md5(prosrc) || ':' || proacl::text || ':' || (select count(*) from pg_proc where proname = 'zeus_selftest_paus_lasordning_312') from pg_proc where oid = 'zeus_projekt_paus_slutfor(uuid)'::regprocedure"
if ! a312=$({ echo "$st312";
            cat "$REPO/supabase/rollback/312_paus_lasordning.sql"; echo;
            echo "select 'efter_ater:' || $lage312;";
            cat "$REPO/supabase/rollback/312_paus_lasordning.sql"; echo;
            echo "select 'efter_ater2:' || $lage312;";
            cat "$REPO/supabase/migrations/312_paus_lasordning.sql"; echo;
            cat "$REPO/supabase/migrations/312_paus_lasordning.sql"; echo;
            echo "select 'efter_om:' || $lage312;";
            echo "$st312"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db312" 2>&1); then
  echo "312 återställning och omkörning misslyckades: $a312" >&2; fail=1
fi
# Okänd källtext: en ändrad kommentar i 312:s funktion. Återställningen ska falla och lämna funktionen och självtestet.
$Q -d "$db312" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_projekt_paus_slutfor(uuid)'::regprocedure), '-- 312 (Qodo på #802)', '-- 312 (ändrad)'); end \$\$"
o312f=$(psql -X -q -A -t -d "$db312" -c "select $lage312")
if o312=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db312" -f "$REPO/supabase/rollback/312_paus_lasordning.sql" 2>&1); then
  okand312="gick igenom"
else
  case "$o312" in
    *"okänd källtext"*) okand312="stannade" ;;
    *) okand312="föll av annat skäl: $o312" ;;
  esac
fi
o312e=$(psql -X -q -A -t -d "$db312" -c "select $lage312")
dropdb -- "$db312"
if [ "$(printf '%s\n' "$a312" | grep -cx 'st312:7/7')" = "2" ] \
   && [ "$(printf '%s\n' "$a312" | grep -E '^st(210|215|307):' | awk -F'[:/]' '$2==$3 && $3>0' | wc -l)" = "6" ] \
   && printf '%s\n' "$a312" | grep -qx 'efter_ater:803feaaccdd5060e7895ff85ea20fefc:{postgres=X/postgres}:0' \
   && printf '%s\n' "$a312" | grep -qx 'efter_ater2:803feaaccdd5060e7895ff85ea20fefc:{postgres=X/postgres}:0' \
   && printf '%s\n' "$a312" | grep -q 'redan 210:s version' \
   && printf '%s\n' "$a312" | grep -qx 'efter_om:dadd07a1cf6940b5ff8e4e6f5cc0f75a:{postgres=X/postgres}:1' \
   && printf '%s\n' "$a312" | grep -q 'redan 312:s låsordning' \
   && [ "$okand312" = "stannade" ] && [ -n "$o312f" ] && [ "$o312f" = "$o312e" ] \
   && [ "${o312e%%:*}" != "dadd07a1cf6940b5ff8e4e6f5cc0f75a" ] && [ "${o312e##*:}" = "1" ]; then
  echo "312: självtest 7/7 (210, 215 och 307 gröna), återställning till 210, återställning igen utan ersättning, omkörning och självtest 7/7 igen, okänd källa stoppar återställningen ok"
else
  echo "312: $a312; okänd källa: $okand312 ($o312f -> $o312e)" >&2; fail=1
fi
# 313: tre kantfall i 308:s läsfunktion (Qodo på #797; Tobias: "Merga nu + uppföljning"). I en kastbar kopia:
# självtestet, mutationsproven (varje fall fångas), återställningen (308:s funktion ordagrant, md5 och rättigheter,
# självtestet borta, 308:s självtest grönt), en ny körning av 313, en andra körning (idempotent) och självtestet igen.
db313="${DB}_313_$$"
createdb --template="$DB" -- "$db313"
if a313=$({ echo "select 'st313:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_projekt_lage_313();";
            cat "$DIR/projekt_lage_313.sql"; echo;
            cat "$REPO/supabase/rollback/313_projektlage_kantfall.sql"; echo;
            echo "select 'efter_ater:' || md5(prosrc) || ':' || proacl::text || ':' || (select count(*) from pg_proc where proname = 'zeus_selftest_projekt_lage_313') from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure;";
            cat "$REPO/supabase/rollback/313_projektlage_kantfall.sql"; echo;
            echo "select 'efter_ater2:' || md5(prosrc) || ':' || proacl::text || ':' || (select count(*) from pg_proc where proname = 'zeus_selftest_projekt_lage_313') from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure;";
            echo "select 'st308:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_projekt_lage_308();";
            cat "$REPO/supabase/migrations/313_projektlage_kantfall.sql"; echo;
            cat "$REPO/supabase/migrations/313_projektlage_kantfall.sql"; echo;
            echo "select 'st313:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_projekt_lage_313();"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db313" 2>&1); then
  dropdb -- "$db313"
else
  dropdb -- "$db313"; echo "313 mutationsprov, återställning och omkörning misslyckades: $a313" >&2; fail=1
fi
n313=$(printf '%s\n' "$a313" | grep -c ' fångas av ' || true)
v313=$(grep -cE '^select pg_temp\.mutera313\(' "$DIR/projekt_lage_313.sql")
if [ "$(printf '%s\n' "$a313" | grep -cx 'st313:5/5')" = "2" ] && [ "$n313" = "$v313" ] \
   && printf '%s\n' "$a313" | grep -qx 'st308:11/11' \
   && printf '%s\n' "$a313" | grep -qx 'efter_ater:b52fc1bc9b03a778164e63a5174f84f9:{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}:0' \
   && printf '%s\n' "$a313" | grep -qx 'efter_ater2:b52fc1bc9b03a778164e63a5174f84f9:{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}:0' \
   && printf '%s\n' "$a313" | grep -q 'redan 308:s version'; then
  echo "313: självtest 5/5, mutationsprov $n313/$v313, återställning till 308 (308:s självtest 11/11), återställning igen utan ersättning, omkörning och självtest 5/5 igen ok"
else
  echo "313 (mutationsprov $n313/$v313): $a313" >&2; fail=1
fi
# Qodo på #810: en ändrad 313-källa som behåller 313:s kommentar är okänd; migrationen stannar och ändrar ingenting.
db313k="${DB}_313k_$$"
createdb --template="$DB" -- "$db313k"
$Q -d "$db313k" -c "do \$k\$ begin execute replace(pg_get_functiondef('zeus_projektens_lage()'::regprocedure), 'Nästa del har ingen byggorder', 'Nästa del har ingen byggorder ännu'); end \$k\$;" >/dev/null
k313f=$(psql -X -q -A -t -d "$db313k" -c "select md5(prosrc) || ':' || (position('313 (Qodo på #797)' in prosrc) > 0) from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure")
if k313=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db313k" -f "$REPO/supabase/migrations/313_projektlage_kantfall.sql" 2>&1); then
  okand313="gick igenom"
else
  case "$k313" in *"okänd källtext"*) okand313="stannade" ;; *) okand313="föll av annat skäl: $k313" ;; esac
fi
# Codex på #810: återställningen stannar också vid en okänd källa.
if k313r=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db313k" -f "$REPO/supabase/rollback/313_projektlage_kantfall.sql" 2>&1); then
  okand313r="gick igenom"
else
  case "$k313r" in *"okänd källtext"*) okand313r="stannade" ;; *) okand313r="föll av annat skäl: $k313r" ;; esac
fi
k313e=$(psql -X -q -A -t -d "$db313k" -c "select md5(prosrc) || ':' || (position('313 (Qodo på #797)' in prosrc) > 0) from pg_proc where oid = 'zeus_projektens_lage()'::regprocedure")
dropdb -- "$db313k"
if [ "$okand313" = "stannade" ] && [ "$okand313r" = "stannade" ] && [ -n "$k313f" ] && [ "$k313f" = "$k313e" ] && [ "${k313e##*:}" = "true" ] \
   && [ "${k313e%%:*}" != "976a6b52a4daf89cfa18da7b81b1060a" ]; then
  echo "313: en ändrad källa med 313:s kommentar stoppar migrationen och återställningen ok"
else
  echo "313: okänd källa: migrationen $okand313, återställningen $okand313r ($k313f -> $k313e)" >&2; fail=1
fi
# 314: DDL-vakten godtar en körning från zeus-drift-godkand (Tobias 2026-11-14: "Stäng historiska + rätta vakten"). I en
# kastbar kopia: självtestet, mutationsproven (varje skyddat fall fångas; självtestet också inne i en transaktion med
# väntande kontroller, som torrkörningen; en post som en annan transaktion committat under samma sekund ger ärende), återställningen (253:s vakt ordagrant, md5 och rättigheter, kontrollen,
# kontrolltriggern och självtestet borta, 217:s prov grönt), återställningen igen (ingen ersättning), en ny körning av
# 314, en andra körning (idempotent) och självtestet igen. Sist: en okänd källtext i vakten stoppar återställningen.
db314="${DB}_314_$$"
createdb --template="$DB" -- "$db314"
st314="select 'st314:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_larmvakt_314();"
lage314="md5(prosrc) || ':' || proacl::text || ':' || (select count(*) from pg_proc where proname in ('zeus_selftest_larmvakt_314', 'zeus_ddl_drift_kvitto_314', 'zeus_ddl_egen_rad_314')) || ':' || (select count(*) from pg_trigger where tgname = 'zeus_ddl_drift_kvitto_314') from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure"
if ! a314=$({ echo "$st314";
            cat "$DIR/larmvakt_314.sql"; echo;
            cat "$REPO/supabase/rollback/314_larmvakt_driftflode.sql"; echo;
            echo "select 'efter_ater:' || $lage314;";
            echo "select 'st217:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_larm_217();";
            cat "$REPO/supabase/rollback/314_larmvakt_driftflode.sql"; echo;
            echo "select 'efter_ater2:' || $lage314;";
            cat "$REPO/supabase/migrations/314_larmvakt_driftflode.sql"; echo;
            cat "$REPO/supabase/migrations/314_larmvakt_driftflode.sql"; echo;
            echo "select 'efter_om:' || $lage314;";
            echo "$st314"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db314" 2>&1); then
  echo "314 mutationsprov, återställning och omkörning misslyckades: $a314" >&2; fail=1
fi
# Okänd källtext: en ändrad kommentar i 314:s vakt. Återställningen ska falla och lämna vakten, kontrollen och självtestet.
$Q -d "$db314" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_ddl_vakt()'::regprocedure), '-- 314 (Tobias 2026-11-14', '-- 314 (ändrad'); end \$\$"
o314f=$(psql -X -q -A -t -d "$db314" -c "select $lage314")
if o314=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db314" -f "$REPO/supabase/rollback/314_larmvakt_driftflode.sql" 2>&1); then
  okand314="gick igenom"
else
  case "$o314" in
    *"okänd källtext"*) okand314="stannade" ;;
    *) okand314="föll av annat skäl: $o314" ;;
  esac
fi
o314e=$(psql -X -q -A -t -d "$db314" -c "select $lage314")
dropdb -- "$db314"
n314=$(printf '%s\n' "$a314" | grep -c ' fångas av ' || true)
v314=$(grep -cE '^select pg_temp\.(mutera314|rott|rott_lanad)\(' "$DIR/larmvakt_314.sql")
if [ "$(printf '%s\n' "$a314" | grep -cx 'st314:15/15')" = "2" ] && [ "$n314" = "$v314" ] \
   && printf '%s\n' "$a314" | grep -q 'lånad post ger ärende' \
   && printf '%s\n' "$a314" | grep -qx 'efter_ater:5799e0980585bc952648b25442762f36:{postgres=X/postgres}:0:0' \
   && printf '%s\n' "$a314" | grep -qx 'efter_ater2:5799e0980585bc952648b25442762f36:{postgres=X/postgres}:0:0' \
   && printf '%s\n' "$a314" | grep -q 'redan 253:s version' \
   && [ "$(printf '%s\n' "$a314" | grep -E '^st217:' | awk -F'[:/]' '$2==$3 && $3>0' | wc -l)" = "1" ] \
   && printf '%s\n' "$a314" | grep -qx 'efter_om:909cff8e867a0ec8a318a84631e88409:{postgres=X/postgres}:3:1' \
   && printf '%s\n' "$a314" | grep -q 'redan 314:s tillägg' \
   && [ "$okand314" = "stannade" ] && [ -n "$o314f" ] && [ "$o314f" = "$o314e" ] \
   && [ "${o314e%%:*}" != "909cff8e867a0ec8a318a84631e88409" ] && [ "${o314e##*:}" = "1" ]; then
  echo "314: självtest 15/15, mutationsprov $n314/$v314 (lånad post från en annan transaktion ger ärende), återställning till 253 (217:s prov grönt), återställning igen utan ersättning, omkörning och självtest 15/15 igen, okänd källa stoppar återställningen ok"
else
  echo "314 (mutationsprov $n314/$v314): $a314; okänd källa: $okand314 ($o314f -> $o314e)" >&2; fail=1
fi
# Qodo på #814: källkontrollen ligger före allt som skapas eller ersätts. Mot en okänd vaktkälla (253:s vakt med en
# ändrad kommentar, efter återställningen av 314) stannar migrationen, körd med psql -f utan -1 (varje sats committas
# för sig), utan att lämna något 314-objekt: funktionerna, självtestet och kontrolltriggern saknas och vakten är orörd.
# Mutationsprov: med den tidiga kontrollen avstängd (raise blir notice) stannar migrationen först vid vaktbytet, och då
# finns 314:s funktioner och trigger kvar; provet ska se det.
db314k="${DB}_314k_$$"
createdb --template="$DB" -- "$db314k"
$Q -d "$db314k" -f "$REPO/supabase/rollback/314_larmvakt_driftflode.sql" >/dev/null
$Q -d "$db314k" -c "do \$k\$ begin execute replace(pg_get_functiondef('zeus_ddl_vakt()'::regprocedure), '-- 253: ägarens ja för migrationen i markören', '-- 253 (ändrad): ägarens ja för migrationen i markören'); end \$k\$;" >/dev/null
objekt314="select coalesce(to_regprocedure('zeus_ddl_egen_rad_314(xid)')::text, '-') || ':' || coalesce(to_regprocedure('zeus_ddl_drift_kvitto_314()')::text, '-') || ':' || coalesce(to_regprocedure('zeus_selftest_larmvakt_314()')::text, '-') || ':' || (select count(*) from pg_trigger where tgname = 'zeus_ddl_drift_kvitto_314') || ':' || (select md5(prosrc) from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure)"
k314f=$(psql -X -q -A -t -d "$db314k" -c "$objekt314")
if k314=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db314k" -f "$REPO/supabase/migrations/314_larmvakt_driftflode.sql" 2>&1); then
  okand314k="gick igenom"
else
  case "$k314" in *"okänd källtext"*"före ändringen"*) okand314k="stannade" ;; *) okand314k="föll av annat skäl: $k314" ;; esac
fi
k314e=$(psql -X -q -A -t -d "$db314k" -c "$objekt314")
m314k=$(mktemp)
sed "s/raise exception '314: zeus_ddl_vakt har en okänd källtext (md5 %) före ändringen/raise notice '314: zeus_ddl_vakt har en okänd källtext (md5 %) före ändringen/" \
  "$REPO/supabase/migrations/314_larmvakt_driftflode.sql" > "$m314k"
psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db314k" -f "$m314k" >/dev/null 2>&1 || true
rm -f "$m314k"
k314m=$(psql -X -q -A -t -d "$db314k" -c "$objekt314")
dropdb -- "$db314k"
if [ "$okand314k" = "stannade" ] && [ -n "$k314f" ] && [ "$k314f" = "$k314e" ] \
   && [ "${k314e%:*}" = "-:-:-:0" ] && [ "${k314e##*:}" != "5799e0980585bc952648b25442762f36" ] \
   && [ "${k314m%:*}" != "-:-:-:0" ]; then
  echo "314: okänd vaktkälla stoppar migrationen före allt (inga 314-objekt kvar), mutationsprov 1/1 (sen kontroll lämnar $k314m)"
else
  echo "314 okänd vaktkälla: $okand314k ($k314f -> $k314e), mutation: $k314m" >&2; fail=1
fi
# Qodo på #814: en okänd källa i självtestet (efter återställningen av 314, utan 314:s övriga objekt) stoppar migrationen
# före allt: inga 314-objekt skapas och självtestet är orört. Mutationsprov: med självtestets kontroll som notice går
# migrationen vidare och skapar 314:s objekt; provet ska se det.
db314s="${DB}_314s_$$"
createdb --template="$DB" -- "$db314s"
$Q -d "$db314s" -f "$REPO/supabase/rollback/314_larmvakt_driftflode.sql" >/dev/null
$Q -d "$db314s" -c "create function zeus_selftest_larmvakt_314() returns table (test text, ok boolean, detalj text) language sql as \$s\$ select 'okänd'::text, true, ''::text \$s\$;" >/dev/null
objekt314s="$objekt314 || ':' || coalesce((select md5(prosrc) from pg_proc where oid = to_regprocedure('zeus_selftest_larmvakt_314()')), '-')"
s314f=$(psql -X -q -A -t -d "$db314s" -c "$objekt314s")
if s314=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db314s" -f "$REPO/supabase/migrations/314_larmvakt_driftflode.sql" 2>&1); then
  okand314s="gick igenom"
else
  case "$s314" in *"zeus_selftest_larmvakt_314 har en okänd källtext"*"före ändringen"*) okand314s="stannade" ;; *) okand314s="föll av annat skäl: $s314" ;; esac
fi
s314e=$(psql -X -q -A -t -d "$db314s" -c "$objekt314s")
m314s=$(mktemp)
sed "s/raise exception '314: zeus_selftest_larmvakt_314 har en okänd källtext/raise notice '314: zeus_selftest_larmvakt_314 har en okänd källtext/" \
  "$REPO/supabase/migrations/314_larmvakt_driftflode.sql" > "$m314s"
psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db314s" -f "$m314s" >/dev/null 2>&1 || true
rm -f "$m314s"
s314m=$(psql -X -q -A -t -d "$db314s" -c "$objekt314s")
dropdb -- "$db314s"
case "$s314e" in "-:-:zeus_selftest_larmvakt_314():0:5799e0980585bc952648b25442762f36:"*) s314ror="ja" ;; *) s314ror="nej" ;; esac
if [ "$okand314s" = "stannade" ] && [ -n "$s314f" ] && [ "$s314f" = "$s314e" ] && [ "$s314ror" = "ja" ] \
   && [ "${s314e##*:}" != "0354ad92912141407bf233827505583d" ] && [ "${s314m%%:*}" != "-" ]; then
  echo "314: okänd källa i självtestet stoppar migrationen före allt (inga 314-objekt skapade), mutationsprov 1/1 (utan kontrollen: $s314m)"
else
  echo "314 okänd självtestkälla: $okand314s ($s314f -> $s314e), mutation: $s314m" >&2; fail=1
fi
# Qodo på #814: återställningen kontrollerar alla befintliga 314-objekt (zeus_ddl_egen_rad_314, zeus_ddl_drift_kvitto_314,
# självtestet och kontrolltriggern) innan vakten ändras eller något tas bort. En ändrad kvittofunktion respektive en
# ändrad kontrolltrigger stoppar återställningen och lämnar allt orört (vakten 314:s, funktionerna och triggern kvar).
# Mutationsprov: med respektive kontroll som notice går återställningen vidare och tar bort 314; provet ska se det.
lage314a="select md5(prosrc) || ':' || coalesce((select string_agg(p.proname || '=' || md5(p.prosrc), ',' order by p.proname) from pg_proc p where p.proname in ('zeus_ddl_egen_rad_314', 'zeus_ddl_drift_kvitto_314', 'zeus_selftest_larmvakt_314')), '-') || ':' || coalesce((select pg_get_triggerdef(t.oid) from pg_trigger t where t.tgname = 'zeus_ddl_drift_kvitto_314'), '-') from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure"
ater314_okand() {
  # $1 namn, $2 ändring (sql), $3 felets text, $4 kontrollens raise-rad (inledning) som mutationen gör till notice
  dba="${DB}_314a_$1_$$"
  createdb --template="$DB" -- "$dba"
  $Q -d "$dba" -c "$2" >/dev/null
  af=$(psql -X -q -A -t -d "$dba" -c "$lage314a")
  if ao=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dba" -f "$REPO/supabase/rollback/314_larmvakt_driftflode.sql" 2>&1); then
    au="gick igenom"
  else
    case "$ao" in *"$3"*) au="stannade" ;; *) au="föll av annat skäl: $ao" ;; esac
  fi
  ae=$(psql -X -q -A -t -d "$dba" -c "$lage314a")
  am=$(mktemp)
  sed "s/raise exception '$4/raise notice '$4/" "$REPO/supabase/rollback/314_larmvakt_driftflode.sql" > "$am"
  psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dba" -f "$am" >/dev/null 2>&1 || true
  rm -f "$am"
  amu=$(psql -X -q -A -t -d "$dba" -c "$lage314a")
  dropdb -- "$dba"
  if [ "$au" = "stannade" ] && [ -n "$af" ] && [ "$af" = "$ae" ] && [ "${ae%%:*}" = "909cff8e867a0ec8a318a84631e88409" ] \
     && [ "$amu" != "$ae" ] && [ "${amu%%:*}" = "5799e0980585bc952648b25442762f36" ]; then
    echo "314: återställningen med $1 stannar utan att ändra något, mutationsprov 1/1"
  else
    echo "314 återställning med $1: $au ($af -> $ae), mutation: $amu" >&2; fail=1
  fi
}
ater314_okand "ändrad kvittofunktion" \
  "do \$a\$ begin execute replace(pg_get_functiondef('zeus_ddl_drift_kvitto_314()'::regprocedure), '-- Markörraden som flödet skriver först', '-- Markörraden (ändrad) som flödet skriver först'); end \$a\$;" \
  "zeus_ddl_drift_kvitto_314 har en okänd källtext (md5" \
  "återställning 314: zeus_ddl_drift_kvitto_314 har en okänd källtext"
ater314_okand "ändrad kontrolltrigger" \
  "drop trigger zeus_ddl_drift_kvitto_314 on zeus_ddl_logg; create constraint trigger zeus_ddl_drift_kvitto_314 after insert on zeus_ddl_logg deferrable initially deferred for each row when (new.utanfor_flodet and new.arende_id is null) execute function zeus_ddl_drift_kvitto_314();" \
  "triggern zeus_ddl_drift_kvitto_314 har en okänd källtext" \
  "återställning 314: triggern zeus_ddl_drift_kvitto_314 har en okänd källtext"
# 316: ägarens Cockpit-ja för en skyddad merge (Tobias 2026-11-14: "Ja i Cockpit + följdmigration" och "Bygg ihop
# allt i 316"; 2026-11-15: "Följ Codex"): Cockpit (272) frågar ägaren om en C-listad PR med grön CI före det
# fullständiga kvalitetsbeviset, en äldre heads fråga blir inaktuell, och mergevakten verkställer ägarens headbundna ja
# bara med grön CI och giltig kvalitet (isolerad_provning och rollback true); ja:et ersätter aldrig beviset. I en kastbar
# kopia: självtestet, mutationsproven (varje skyddat fall fångas), återställningen (277:s vakt, rapport och 272:s
# självtest ordagrant, md5 och rättigheter, hjälpfunktionen och självtestet borta, 272:s självtest och 277:s prov
# gröna), återställningen igen (ingen ersättning), en ny körning av 316, en andra körning (idempotent), självtestet
# och 272:s självtest igen. Sist: en okänd källtext i vakten stoppar återställningen, och en okänd källtext i 277:s
# vakt stoppar 316 innan något skapas.
db316="${DB}_316_$$"
createdb --template="$DB" -- "$db316"
st316="select 'st316:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_mergevakt_cockpit_ja_316();"
lage316="md5(prosrc) || ':' || proacl::text || ':' || (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) || ':' || (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_atgarder_272()'::regprocedure) || ':' || (select proacl::text from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) || ':' || (select count(*) from pg_proc where proname in ('zeus_selftest_mergevakt_cockpit_ja_316', 'zeus_cockpit_agarja_316')) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure"
st272="select 'st272:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_cockpit_atgarder_272();"
if ! a316=$({ echo "$st316";
            cat "$DIR/mergevakt_cockpit_ja_316.sql"; echo;
            cat "$REPO/supabase/rollback/316_mergevakt_cockpit_ja.sql"; echo;
            echo "select 'efter_ater:' || $lage316;";
            echo "$st272";
            cat "$DIR/cockpit_mergebevis_277.sql"; echo;
            echo "select 'prov277:ok';";
            cat "$REPO/supabase/rollback/316_mergevakt_cockpit_ja.sql"; echo;
            echo "select 'efter_ater2:' || $lage316;";
            cat "$REPO/supabase/migrations/316_mergevakt_cockpit_ja.sql"; echo;
            cat "$REPO/supabase/migrations/316_mergevakt_cockpit_ja.sql"; echo;
            echo "select 'efter_om:' || $lage316;";
            echo "$st316";
            echo "$st272"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db316" 2>&1); then
  echo "316 mutationsprov, återställning och omkörning misslyckades: $a316" >&2; fail=1
fi
# Okänd källtext: en ändrad kommentar i 316:s vakt. Återställningen ska falla och lämna allt som det var.
$Q -d "$db316" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_merge_vakt()'::regprocedure), '-- 316 (Tobias 2026-11-14', '-- 316 (ändrad'); end \$\$"
o316f=$(psql -X -q -A -t -d "$db316" -c "select $lage316")
if o316=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db316" -f "$REPO/supabase/rollback/316_mergevakt_cockpit_ja.sql" 2>&1); then
  okand316="gick igenom"
else
  case "$o316" in
    *"okänd källtext"*) okand316="stannade" ;;
    *) okand316="föll av annat skäl: $o316" ;;
  esac
fi
o316e=$(psql -X -q -A -t -d "$db316" -c "select $lage316")
dropdb -- "$db316"
# Okänd källtext före 316: en ändrad kommentar i 277:s vakt. 316 ska stanna överst, innan något skapas.
db316f="${DB}_316f_$$"
createdb --template="$DB" -- "$db316f"
$Q -d "$db316f" -f "$REPO/supabase/rollback/316_mergevakt_cockpit_ja.sql" >/dev/null 2>&1
$Q -d "$db316f" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_merge_vakt()'::regprocedure), '-- 277: manual merge', '-- 277: ändrad'); end \$\$"
f316f=$(psql -X -q -A -t -d "$db316f" -c "select $lage316")
if f316=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db316f" -f "$REPO/supabase/migrations/316_mergevakt_cockpit_ja.sql" 2>&1); then
  fore316="gick igenom"
else
  case "$f316" in
    *"okänd källtext"*) fore316="stannade" ;;
    *) fore316="föll av annat skäl: $f316" ;;
  esac
fi
f316e=$(psql -X -q -A -t -d "$db316f" -c "select $lage316")
dropdb -- "$db316f"
n316=$(printf '%s\n' "$a316" | grep -c ' fångas av ' || true)
v316=$(grep -cE '^select pg_temp\.(mutera316|rott)\(' "$DIR/mergevakt_cockpit_ja_316.sql")
fore316lage='fda35687a0849e1e4a1745b1a4347e50:{postgres=X/postgres}:1863c2c6cb1d36b06ff1af4881cbdeb5:2d12f3409377b9c2e1dd8962470fcfe3:{postgres=X/postgres,service_role=X/postgres}'
ny316lage='f766d5de6f6984acbdcd848ae7e52f29:{postgres=X/postgres}:ec16b816d863d0c880bd8ee116a9e63c:943027b2413229c07efc5729a4b8fd8b:{postgres=X/postgres,service_role=X/postgres}'
if [ "$(printf '%s\n' "$a316" | grep -cx 'st316:25/25')" = "2" ] && [ "$n316" = "$v316" ] \
   && printf '%s\n' "$a316" | grep -qx "efter_ater:$fore316lage:0" \
   && [ "$(printf '%s\n' "$a316" | grep -E '^st272:' | awk -F'[:/]' '$2==$3 && $3>0' | wc -l)" = "2" ] \
   && printf '%s\n' "$a316" | grep -qx 'prov277:ok' \
   && printf '%s\n' "$a316" | grep -qx "efter_ater2:$fore316lage:0" \
   && printf '%s\n' "$a316" | grep -q 'redan 277:s version' \
   && printf '%s\n' "$a316" | grep -qx "efter_om:$ny316lage:2" \
   && printf '%s\n' "$a316" | grep -q 'redan 316:s version' \
   && [ "$okand316" = "stannade" ] && [ -n "$o316f" ] && [ "$o316f" = "$o316e" ] \
   && [ "${o316e%%:*}" != "f766d5de6f6984acbdcd848ae7e52f29" ] && [ "${o316e##*:}" = "2" ] \
   && [ "$fore316" = "stannade" ] && [ -n "$f316f" ] && [ "$f316f" = "$f316e" ] \
   && [ "${f316e%%:*}" != "fda35687a0849e1e4a1745b1a4347e50" ] && [ "${f316e##*:}" = "0" ]; then
  echo "316: självtest 25/25, mutationsprov $n316/$v316, återställning till 277 (272:s självtest och 277:s prov gröna), återställning igen utan ersättning, omkörning, självtest 25/25 och 272:s självtest igen, okänd källa stoppar återställningen och 316 ok"
else
  echo "316 (mutationsprov $n316/$v316): $a316; okänd källa: $okand316 ($o316f -> $o316e); före 316: $fore316 ($f316f -> $f316e)" >&2; fail=1
fi
# 316:s egna objekt (Qodo): en ändrad hjälpfunktion eller ett ändrat självtest stoppar både en ny körning av 316 och
# återställningen innan något ändras. Mutation: utan just den kontrollen (raden "-- egen316:<objekt>" blir "if false")
# skrivs objektet över eller tas bort, och då ändras läget.
egen316lage="coalesce((select md5(prosrc) from pg_proc where oid = to_regprocedure('zeus_cockpit_agarja_316(integer,text,jsonb)')), 'ingen') || ':' || coalesce((select md5(prosrc) from pg_proc where oid = to_regprocedure('zeus_selftest_mergevakt_cockpit_ja_316()')), 'ingen') || ':' || $lage316"
egen316=""
for variant in agarja sjalvtest; do
  case $variant in
    agarja) fn='zeus_cockpit_agarja_316(integer,text,jsonb)'; andra='-- 277:s exakta GitHub-identitet'; ratt='c205dbbaaf73f66565885cd6f6f62967'; pos=1 ;;
    *) fn='zeus_selftest_mergevakt_cockpit_ja_316()'; andra='-- 1: källorna och ägaradressen.'; ratt='7fe0565892f30002815faf0c1e3b16db'; pos=2 ;;
  esac
  for fil in migrations rollback; do
    for mut in utan med; do
      dbe="${DB}_316e_$$"
      createdb --template="$DB" -- "$dbe"
      $Q -d "$dbe" -c "do \$\$ begin execute replace(pg_get_functiondef('$fn'::regprocedure), '$andra', '-- ändrad'); end \$\$"
      ef=$(psql -X -q -A -t -d "$dbe" -c "select $egen316lage")
      if [ "$mut" = med ]; then
        kalla=$(sed "s/^\( *\)if .* then  -- egen316:$variant\$/\1if false then/" "$REPO/supabase/$fil/316_mergevakt_cockpit_ja.sql")
        [ "$(printf '%s\n' "$kalla" | grep -c -- "-- egen316:$variant\$")" = "0" ] || kalla="mutationen hittade ingen rad"
      else
        kalla=$(cat "$REPO/supabase/$fil/316_mergevakt_cockpit_ja.sql")
      fi
      if eo=$(printf '%s\n' "$kalla" | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbe" 2>&1); then utfall="gick igenom"; else
        case "$eo" in *"$fn har en okänd källtext"*) utfall="stannade" ;; *) utfall="föll: $eo" ;; esac
      fi
      ee=$(psql -X -q -A -t -d "$dbe" -c "select $egen316lage")
      dropdb -- "$dbe"
      cur=$(printf '%s' "$ef" | cut -d: -f$pos)
      if [ "$cur" = "$ratt" ] || [ "$cur" = "ingen" ]; then
        egen316="$egen316 $variant/$fil/$mut:ändringen gjordes inte ($ef)"
      elif [ "$mut" = utan ] && [ "$utfall" = "stannade" ] && [ -n "$ef" ] && [ "$ef" = "$ee" ]; then
        egen316="$egen316 $variant/$fil:ok"
      elif [ "$mut" = med ] && [ "$utfall" != "stannade" ] && [ -n "$ee" ] && [ "$ef" != "$ee" ]; then
        egen316="$egen316 $variant/$fil/mutation:fångas"
      else
        egen316="$egen316 $variant/$fil/$mut:$utfall ($ef -> $ee)"
      fi
    done
  done
done
if [ "$egen316" = " agarja/migrations:ok agarja/migrations/mutation:fångas agarja/rollback:ok agarja/rollback/mutation:fångas sjalvtest/migrations:ok sjalvtest/migrations/mutation:fångas sjalvtest/rollback:ok sjalvtest/rollback/mutation:fångas" ]; then
  echo "316: en ändrad hjälpfunktion eller ett ändrat självtest stoppar 316 och återställningen utan ändring, mutationsprov 4/4"
else
  echo "316 egna objekt:$egen316" >&2; fail=1
fi
# 317: ägarens beslut fryses efter svaret (Tobias: "Ja, frys i 316" och "Ja, frys även de fälten"). I en kastbar
# kopia: självtestet, mutationsproven (varje skyddat fall fångas), 316:s och 272:s självtester gröna med frysningen, en riktig commit (en ändring av ett
# fryst fält faller vid commit, nej -> ja faller vid commit, ja -> verkstalld committas), återställningen (triggern, triggerfunktionen och
# självtestet borta, 272:s och 316:s självtester orörda och gröna), återställningen igen (ingen ändring), en ny körning
# av 317, en andra körning (idempotent) och självtesterna igen. Sist: en okänd källtext i triggerfunktionen, i
# självtestet eller i triggern stoppar återställningen utan ändring, och en okänd 316-vakt eller ett befintligt
# 317-objekt med en annan källa stoppar 317 innan något skapas.
db317="${DB}_317_$$"
createdb --template="$DB" -- "$db317"
st317="select 'st317:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_frys_agarbeslut_317();"
st316b="select 'st316:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_mergevakt_cockpit_ja_316();"
st272b="select 'st272:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_cockpit_atgarder_272();"
lage317="coalesce((select md5(prosrc) from pg_proc where oid = to_regprocedure('zeus_agarbeslut_frys_317()')), 'ingen')
  || ':' || (select count(*) from pg_trigger where tgrelid = 'zeus_agarbeslut'::regclass and tgname = 'zeus_agarbeslut_frys_317')
  || ':' || coalesce((select md5(prosrc) from pg_proc where oid = to_regprocedure('zeus_selftest_frys_agarbeslut_317()')), 'ingen')
  || ':' || (select md5(prosrc) || proacl::text from pg_proc where oid = 'zeus_selftest_cockpit_atgarder_272()'::regprocedure)
  || ':' || (select md5(prosrc) || proacl::text from pg_proc where oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure)"
if ! a317=$({ echo "$st317"; echo "$st316b"; echo "$st272b";
            cat "$DIR/frys_agarbeslut_317.sql"; echo;
            cat "$REPO/supabase/rollback/317_frys_agarbeslut.sql"; echo;
            echo "select 'efter_ater:' || $lage317;";
            echo "$st316b"; echo "$st272b";
            cat "$REPO/supabase/rollback/317_frys_agarbeslut.sql"; echo;
            echo "select 'efter_ater2:' || $lage317;";
            cat "$REPO/supabase/migrations/317_frys_agarbeslut.sql"; echo;
            cat "$REPO/supabase/migrations/317_frys_agarbeslut.sql"; echo;
            echo "select 'efter_om:' || $lage317;";
            echo "$st317"; echo "$st316b"; echo "$st272b"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db317" 2>&1); then
  echo "317 mutationsprov, återställning och omkörning misslyckades: $a317" >&2; fail=1
fi
# En riktig commit, i samma kopia med 317 installerad igen.
c317=$(psql -X -q -A -t -d "$db317" -f "$DIR/frys_commit_317.sql" 2>&1)
dropdb -- "$db317"
c317fore=$(printf '%s\n' "$c317" | sed -n 's/^commit317_fore://p')
c317efter=$(printf '%s\n' "$c317" | sed -n 's/^commit317_efter://p')
c317v1=$(printf '%s\n' "$c317" | sed -n 's/^commit317_vat1://p')
c317v2=$(printf '%s\n' "$c317" | sed -n 's/^commit317_vat2://p')
if [ -n "$c317fore" ] && [ "$c317efter" = "$c317fore:ja" ] \
   && [ "$(printf '%s\n' "$c317" | grep -c 'ändras inte efter ägarens svar (317, fråga ')" = "18" ] \
   && printf '%s\n' "$c317" | grep -q 'besvarad_at ändras inte efter ägarens svar (317, fråga ' \
   && printf '%s\n' "$c317" | grep -q 'fragat_av ändras inte efter ägarens svar (317, fråga ' \
   && [ "$(for f in kategori rubrik forklaring rekommendation risk alternativ vid_ja vid_nej detaljer kostnad_sek lank byggplan_id project_id; do
             printf '%s\n' "$c317" | grep -q "zeus_spärr: $f ändras inte efter ägarens svar (317, fråga " && echo "$f"; done | wc -l)" = "13" ] \
   && printf '%s\n' "$c317" | grep -qx 'commit317_projekt_fore:true:ja' \
   && printf '%s\n' "$c317" | grep -qx 'commit317_borttaget:null:ja:ja:0' \
   && printf '%s\n' "$c317" | grep -qx 'commit317_verkstalld:verkstalld:true:Prov 317: verkställd' \
   && printf '%s\n' "$c317" | grep -qx 'commit317_nej1:nej:nej:true' \
   && printf '%s\n' "$c317" | grep -qx 'commit317_nej2:nej:nej:true' \
   && printf '%s\n' "$c317" | grep -qx 'commit317_nej3:verkstalld:nej:Prov 317: nej verkställt' \
   && [ "$(printf '%s\n' "$c317" | grep -c 'status går inte från nej till ja efter ägarens svar nej (317, fråga ')" = "2" ] \
   && [ "$(printf '%s\n' "$c317" | grep -c 'status går inte från verkstalld till ja efter ägarens svar nej (317, fråga ')" = "1" ] \
   && [ -n "$c317v1" ] && [ "$c317v1" = "$c317v2" ]; then
  commit317="ok"
else
  commit317="fel: $c317"
fi
# Okänd källtext före återställningen: tre varianter, var och en i en egen kopia. Återställningen ska falla och
# lämna allt som det var.
okand317=""
for variant in funktion sjalvtest trigger; do
  db317o="${DB}_317o_$$"
  createdb --template="$DB" -- "$db317o"
  case "$variant" in
    funktion) $Q -d "$db317o" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_agarbeslut_frys_317()'::regprocedure), '-- 317 (Tobias:', '-- 317 (ändrad:'); end \$\$" ;;
    sjalvtest) $Q -d "$db317o" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_selftest_frys_agarbeslut_317()'::regprocedure), '-- 1: installationen.', '-- 1: ändrad.'); end \$\$" ;;
    trigger) $Q -d "$db317o" -c "drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut" \
               -c "create constraint trigger zeus_agarbeslut_frys_317 after update of bunt on zeus_agarbeslut deferrable initially deferred for each row when (old.svar is not null) execute function zeus_agarbeslut_frys_317()" ;;
  esac
  dlage="$lage317 || ':' || coalesce((select pg_get_triggerdef(oid) from pg_trigger where tgrelid = 'zeus_agarbeslut'::regclass and tgname = 'zeus_agarbeslut_frys_317'), 'ingen')"
  o317f=$(psql -X -q -A -t -d "$db317o" -c "select $dlage")
  if o317=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db317o" -f "$REPO/supabase/rollback/317_frys_agarbeslut.sql" 2>&1); then
    utfall="gick igenom"
  else
    case "$o317" in
      *"okänd källtext"*|*"har en annan definition"*) utfall="stannade" ;;
      *) utfall="föll av annat skäl: $o317" ;;
    esac
  fi
  o317e=$(psql -X -q -A -t -d "$db317o" -c "select $dlage")
  dropdb -- "$db317o"
  if [ "$utfall" = "stannade" ] && [ -n "$o317f" ] && [ "$o317f" = "$o317e" ] && [ "$(printf '%s' "$o317e" | cut -d: -f2)" = "1" ]; then
    okand317="$okand317 $variant:ok"
  else
    okand317="$okand317 $variant:$utfall ($o317f -> $o317e)"
  fi
done
# Okänd källtext före 317, körd med psql -f utan -1 (varje sats committas för sig): en ändrad kommentar i 316:s vakt,
# och ett befintligt 317-objekt med en annan källa (triggerfunktionen, eller en trigger med 317:s namn och en annan
# definition). 317 ska stanna överst, innan något skapas eller ersätts.
fore317=""
for variant in vakt316 frys trigger; do
  db317f="${DB}_317f_$$"
  createdb --template="$DB" -- "$db317f"
  $Q -d "$db317f" -f "$REPO/supabase/rollback/317_frys_agarbeslut.sql" >/dev/null 2>&1
  case "$variant" in
    vakt316) $Q -d "$db317f" -c "do \$\$ begin execute replace(pg_get_functiondef('zeus_merge_vakt()'::regprocedure), '-- 316 (Tobias 2026-11-14', '-- 316 (ändrad'); end \$\$" ;;
    frys) $Q -d "$db317f" -c "create function zeus_agarbeslut_frys_317() returns trigger language plpgsql set search_path = public as \$\$ begin return null; end \$\$" ;;
    trigger) $Q -d "$db317f" -c "create function zeus_prov317_trigger() returns trigger language plpgsql as \$\$ begin return null; end \$\$" \
               -c "create trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut for each row execute function zeus_prov317_trigger()" ;;
  esac
  dlage="$lage317 || ':' || coalesce((select pg_get_triggerdef(oid) from pg_trigger where tgrelid = 'zeus_agarbeslut'::regclass and tgname = 'zeus_agarbeslut_frys_317'), 'ingen') || ':' || (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure)"
  f317f=$(psql -X -q -A -t -d "$db317f" -c "select $dlage")
  if f317=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db317f" -f "$REPO/supabase/migrations/317_frys_agarbeslut.sql" 2>&1); then
    utfall="gick igenom"
  else
    case "$f317" in
      *"okänd källtext"*|*"är inte 316:s"*|*"har en annan definition"*) utfall="stannade" ;;
      *) utfall="föll av annat skäl: $f317" ;;
    esac
  fi
  f317e=$(psql -X -q -A -t -d "$db317f" -c "select $dlage")
  dropdb -- "$db317f"
  # Allt som före körningen, och inget självtest skapat.
  if [ "$utfall" = "stannade" ] && [ -n "$f317f" ] && [ "$f317f" = "$f317e" ] && [ "$(printf '%s' "$f317e" | cut -d: -f3)" = "ingen" ]; then
    fore317="$fore317 $variant:ok"
  else
    fore317="$fore317 $variant:$utfall ($f317f -> $f317e)"
  fi
done
n317=$(printf '%s\n' "$a317" | grep -c ' fångas av ' || true)
v317=$(grep -cE '^select pg_temp\.(mutera317|trigger317)\(' "$DIR/frys_agarbeslut_317.sql")
fore317lage='ingen:0:ingen:943027b2413229c07efc5729a4b8fd8b{postgres=X/postgres,service_role=X/postgres}:7fe0565892f30002815faf0c1e3b16db{postgres=X/postgres}'
ny317lage='01dc8c40d848d38dac8c77b80e4ad54d:1:06cc58d0044e870d31a979f7edcf10cf:943027b2413229c07efc5729a4b8fd8b{postgres=X/postgres,service_role=X/postgres}:7fe0565892f30002815faf0c1e3b16db{postgres=X/postgres}'
if [ "$(printf '%s\n' "$a317" | grep -cx 'st317:21/21')" = "2" ] && [ "$n317" = "$v317" ] \
   && [ "$(printf '%s\n' "$a317" | grep -cx 'st316:25/25')" = "3" ] \
   && [ "$(printf '%s\n' "$a317" | grep -E '^st272:' | awk -F'[:/]' '$2==$3 && $3>0' | wc -l)" = "3" ] \
   && printf '%s\n' "$a317" | grep -qx "efter_ater:$fore317lage" \
   && printf '%s\n' "$a317" | grep -qx "efter_ater2:$fore317lage" \
   && printf '%s\n' "$a317" | grep -q 'inga 317-objekt finns' \
   && printf '%s\n' "$a317" | grep -qx "efter_om:$ny317lage" \
   && printf '%s\n' "$a317" | grep -q 'finns redan med 317:s definition' \
   && [ "$commit317" = "ok" ] \
   && [ "$okand317" = " funktion:ok sjalvtest:ok trigger:ok" ] && [ "$fore317" = " vakt316:ok frys:ok trigger:ok" ]; then
  echo "317: självtest 21/21, mutationsprov $n317/$v317, 316:s och 272:s självtester gröna med frysningen, riktig commit (frysta fält, också frågans text och grund, faller vid commit, nej -> ja faller vid commit också med verkställandet i samma transaktion, nej -> verkstalld committas och verkstalld -> ja faller, ja -> verkstalld committas), återställning (självtesterna orörda och gröna), återställning igen utan ändring, omkörning och självtest 21/21 igen, ett projekt går fortfarande att ta bort (on delete set null), okänd källa stoppar återställningen (triggerfunktion, självtest, trigger) och 317 (316:s vakt, befintlig triggerfunktion, befintlig trigger) ok"
else
  echo "317 (mutationsprov $n317/$v317): $a317; commit: $commit317; okänd källa:$okand317; före 317:$fore317" >&2; fail=1
fi
# 318: Projektresan del 1, "Rapporten kan inte dö tyst" (Tobias: "Påbörja sen 318"). I en kastbar kopia: självtestet
# 19/19, mutationsprovet (tests/db/rapport_loppande_318.sql), återställningen (265:s två funktioner ordagrant, 318:s
# funktioner, trigger och vy bort, tabellen kvar), återställningen igen utan ersättning, två körningar av 318 och
# självtestet igen.
db318="${DB}_318_$$"
createdb --template="$DB" -- "$db318"
st318="select 'st318:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rapport_loppande_318();"
lage318="(select md5(prosrc) from pg_proc where oid = 'zeus_projektanalys_begar(uuid,text)'::regprocedure) || ':' || (select md5(prosrc) from pg_proc where oid = 'zeus_projektanalys_ur_uppdrag()'::regprocedure) || ':' || (select count(*) from pg_proc where proname like 'zeus\_projektanalys\_%' and (proname like '%\_318' or proname in ('zeus_projektanalys_avsnitt_spara', 'zeus_projektanalys_delsvar_spara'))) || ':' || (select count(*) from pg_trigger where tgname = 'zeus_projektanalys_ur_uppdrag_z318') || ':' || (to_regclass('zeus_projektanalys_delrapport') is not null) || ':' || (to_regclass('zeus_projektanalys_avsnitt') is not null)"
if ! a318=$({ echo "$st318";
            cat "$DIR/rapport_loppande_318.sql"; echo;
            cat "$REPO/supabase/rollback/318_rapport_loppande.sql"; echo;
            echo "select 'efter_ater:' || $lage318;";
            echo "select 'st237:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_projektimport_237();";
            echo "select 'st265:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_avsikt_265();";
            cat "$REPO/supabase/rollback/318_rapport_loppande.sql"; echo;
            echo "select 'efter_ater2:' || $lage318;";
            cat "$REPO/supabase/migrations/318_rapport_loppande.sql"; echo;
            cat "$REPO/supabase/migrations/318_rapport_loppande.sql"; echo;
            echo "select 'efter_om:' || $lage318;";
            echo "$st318"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db318" 2>&1); then
  echo "318 mutationsprov, återställning och omkörning misslyckades: $a318" >&2; fail=1
fi
dropdb -- "$db318"
n318=$(printf '%s\n' "$a318" | grep -c ' fångas av ' || true)
v318=$(grep -cE '^select pg_temp\.(mutera318|mutera318_vy|rott)\(' "$DIR/rapport_loppande_318.sql")
f265="0e827d4e5594c5c12c42706255fff5c1:04955e2d7a84a9b406e491269765aa68"
if [ "$(printf '%s\n' "$a318" | grep -cx 'st318:19/19')" = "2" ] && [ "$n318" = "$v318" ] \
   && printf '%s\n' "$a318" | grep -qx "efter_ater:$f265:1:0:false:true" \
   && printf '%s\n' "$a318" | grep -qx "efter_ater2:$f265:1:0:false:true" \
   && [ "$(printf '%s\n' "$a318" | grep -E '^st(237|265):' | awk -F'[:/]' '$2==$3 && $3>0' | wc -l)" = "2" ] \
   && printf '%s\n' "$a318" | grep -q 'zeus_projektanalys_begar är redan 265:s version' \
   && printf '%s\n' "$a318" | grep -qE '^efter_om:[0-9a-f]{32}:[0-9a-f]{32}:12:1:true:true$' \
   && ! printf '%s\n' "$a318" | grep -qE "^efter_om:$f265:"; then
  echo "318: självtest 19/19, mutationsprov $n318/$v318, återställning till 265 (237:s och 265:s självtest gröna, tabellen kvar), återställning igen utan ersättning, två körningar och självtest 19/19 igen ok"
else
  echo "318 (mutationsprov $n318/$v318): $a318" >&2; fail=1
fi
# Okänd källa före allt: efter återställningen (tabellen och dess vakt står kvar) ändras en kommentar i 265:s
# zeus_projektanalys_begar. Migrationen, körd med psql -f utan -1, stannar då utan att skapa något 318-objekt, och
# begar är orörd. Mutationsprov: med kontrollen som notice går migrationen vidare och skapar 318:s objekt.
db318k="${DB}_318k_$$"
createdb --template="$DB" -- "$db318k"
$Q -d "$db318k" -f "$REPO/supabase/rollback/318_rapport_loppande.sql" >/dev/null 2>&1
$Q -d "$db318k" -c "do \$k\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_begar(uuid,text)'::regprocedure), '-- 263: svaret lämnas i finish_task.summary', '-- 263 (ändrad): svaret lämnas i finish_task.summary'); end \$k\$;" >/dev/null
k318f=$(psql -X -q -A -t -d "$db318k" -c "select $lage318")
if k318=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db318k" -f "$REPO/supabase/migrations/318_rapport_loppande.sql" 2>&1); then
  okand318="gick igenom"
else
  case "$k318" in *"zeus_projektanalys_begar har en okänd källtext"*"före ändringen"*) okand318="stannade" ;; *) okand318="föll av annat skäl: $k318" ;; esac
fi
k318e=$(psql -X -q -A -t -d "$db318k" -c "select $lage318")
m318k=$(mktemp)
sed "s/raise exception '318: zeus_projektanalys_begar har en okänd källtext/raise notice '318: zeus_projektanalys_begar har en okänd källtext/" \
  "$REPO/supabase/migrations/318_rapport_loppande.sql" > "$m318k"
psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db318k" -f "$m318k" >/dev/null 2>&1 || true
rm -f "$m318k"
k318m=$(psql -X -q -A -t -d "$db318k" -c "select $lage318")
dropdb -- "$db318k"
case "$k318e" in *":04955e2d7a84a9b406e491269765aa68:1:0:false:true") k318ror="ja" ;; *) k318ror="nej" ;; esac
if [ "$okand318" = "stannade" ] && [ -n "$k318f" ] && [ "$k318f" = "$k318e" ] && [ "$k318ror" = "ja" ] \
   && [ "${k318e%%:*}" != "0e827d4e5594c5c12c42706255fff5c1" ] && [ "$k318m" != "$k318e" ]; then
  echo "318: okänd källa i zeus_projektanalys_begar stoppar migrationen före allt (inga 318-objekt skapade), mutationsprov 1/1 (utan kontrollen: $k318m)"
else
  echo "318 okänd källa: $okand318 ($k318f -> $k318e), mutation: $k318m" >&2; fail=1
fi
# Okänd källa i en 318-funktion (zeus_projektanalys_avsnitt_skriv_318 med en ändrad kommentar): återställningen stannar
# innan något ändras (begar och ur_uppdrag förblir 318:s, triggern och vyn kvar). Mutationsprov: med kontrollen som
# notice går återställningen vidare.
db318a="${DB}_318a_$$"
createdb --template="$DB" -- "$db318a"
$Q -d "$db318a" -c "do \$a\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)'::regprocedure), '-- Ingen hemlighet sparas', '-- Ingen hemlighet (ändrad) sparas'); end \$a\$;" >/dev/null
a318f=$(psql -X -q -A -t -d "$db318a" -c "select $lage318")
if a318o=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db318a" -f "$REPO/supabase/rollback/318_rapport_loppande.sql" 2>&1); then
  okand318a="gick igenom"
else
  case "$a318o" in *"zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer) har en okänd källtext"*) okand318a="stannade" ;; *) okand318a="föll av annat skäl: $a318o" ;; esac
fi
a318e=$(psql -X -q -A -t -d "$db318a" -c "select $lage318")
m318a=$(mktemp)
sed "s/raise exception 'återställning 318: % har en okänd källtext/raise notice 'återställning 318: % har en okänd källtext/" \
  "$REPO/supabase/rollback/318_rapport_loppande.sql" > "$m318a"
psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db318a" -f "$m318a" >/dev/null 2>&1 || true
rm -f "$m318a"
a318m=$(psql -X -q -A -t -d "$db318a" -c "select $lage318")
dropdb -- "$db318a"
if [ "$okand318a" = "stannade" ] && [ -n "$a318f" ] && [ "$a318f" = "$a318e" ] && [ "${a318e#*:*:}" = "12:1:true:true" ] \
   && [ "$a318m" = "$f265:1:0:false:true" ]; then
  echo "318: en ändrad 318-funktion stoppar återställningen utan att något ändras, mutationsprov 1/1"
else
  echo "318 återställning med okänd källa: $okand318a ($a318f -> $a318e), mutation: $a318m" >&2; fail=1
fi
# En befintlig tabell zeus_projektanalys_avsnitt med andra regler: efter återställningen (tabellen och vakten står kvar)
# tas en regel bort (unik, check, främmande nyckel), identity tas bort, RLS stängs av, 318:s policy ändras till
# USING (true) eller en extra permissiv policy läggs till. Migrationen stannar då före allt utan att skapa något
# 318-objekt. Mutationsprov: med var och en av de fem kontrollerna som notice går migrationen vidare och skapar 318:s objekt.
prov318t() {
  dbt="${DB}_318t_$$"
  createdb --template="$DB" -- "$dbt"
  $Q -d "$dbt" -f "$REPO/supabase/rollback/318_rapport_loppande.sql" >/dev/null 2>&1
  $Q -d "$dbt" -c "$2" >/dev/null
  tf=$(psql -X -q -A -t -d "$dbt" -c "select $lage318")
  if to=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbt" -f "$REPO/supabase/migrations/318_rapport_loppande.sql" 2>&1); then
    tu="gick igenom"
  else
    case "$to" in *"$3"*"före ändringen. Ingenting ändrat."*) tu="stannade" ;; *) tu="föll av annat skäl: $to" ;; esac
  fi
  te=$(psql -X -q -A -t -d "$dbt" -c "select $lage318")
  tm=$(mktemp)
  sed "s/raise exception '318: tabellen zeus_projektanalys_avsnitt $4/raise notice '318: tabellen zeus_projektanalys_avsnitt $4/" \
    "$REPO/supabase/migrations/318_rapport_loppande.sql" > "$tm"
  psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbt" -f "$tm" >/dev/null 2>&1 || true
  rm -f "$tm"
  tmu=$(psql -X -q -A -t -d "$dbt" -c "select $lage318")
  dropdb -- "$dbt"
  if [ "$tu" = "stannade" ] && [ "$tf" = "$f265:1:0:false:true" ] && [ "$te" = "$tf" ] \
     && printf '%s\n' "$tmu" | grep -qE '^[0-9a-f]{32}:[0-9a-f]{32}:12:1:true:true$' && [ "${tmu%%:*}" != "${f265%%:*}" ]; then
    echo "318: en befintlig tabell med $1 stoppar migrationen före allt (inga 318-objekt skapade); utan kontrollen går den igenom"
    t318=$((t318 + 1))
  else
    echo "318 befintlig tabell med $1: $tu ($tf -> $te), mutation: $tmu" >&2; fail=1
  fi
}
t318=0
prov318t "en borttagen unik regel" "alter table zeus_projektanalys_avsnitt drop constraint zeus_projektanalys_avsnitt_ett_per_forsok" \
  "har andra regler" "har andra regler"
prov318t "en borttagen check-regel" "alter table zeus_projektanalys_avsnitt drop constraint zeus_projektanalys_avsnitt_md5" \
  "har andra regler" "har andra regler"
prov318t "en borttagen främmande nyckel" "alter table zeus_projektanalys_avsnitt drop constraint zeus_projektanalys_avsnitt_task_id_fkey" \
  "har andra regler" "har andra regler"
prov318t "en borttagen identity" "alter table zeus_projektanalys_avsnitt alter column id drop identity" \
  "har en annan identity eller not null" "har en annan identity"
prov318t "RLS avstängd" "alter table zeus_projektanalys_avsnitt disable row level security" \
  "saknar RLS" "saknar RLS"
prov318t "318:s policy ändrad till USING (true)" "alter policy zeus_projektanalys_avsnitt_agaren_laser on zeus_projektanalys_avsnitt using (true)" \
  "har en ändrad policy" "har en ändrad policy"
prov318t "en extra permissiv policy" "create policy zeus_prov_318_extra on zeus_projektanalys_avsnitt for select to authenticated using (true)" \
  "har andra policyer" "har andra policyer"
[ "$t318" = "7" ] || { echo "318 befintlig tabell: $t318 av 7 prov gröna" >&2; fail=1; }
exit $fail ) >"$PAR/271-318.log" 2>&1 &
parallella="$parallella 271-318:$!"
# 319: uppföljningen av 318 (Qodos fynd på #826; Tobias: "påbörja 1 och 2"). Körs sist, på kedjan med 318 som i
# drift. I en kastbar kopia: 319, självtestet 11/11, 318:s självtest 19/19 med 319, varje självtest i kedjan med 319
# (som nattkörningen), mutationsprovet (tests/db/rapport_uppfoljning_319.sql), återställningen (318:s fyra funktioner
# ordagrant, 319:s trigger och funktioner bort, manifestets tabell kvar, 318:s självtest 19/19), återställningen igen
# utan ersättning, två körningar av 319 och självtestet igen.
if [ -z "$m319" ]; then echo "319 saknas i kedjan" >&2; fail=1; fi
db319="${DB}_319_$$"
createdb --template="$DB" -- "$db319"
st319="select 'st319:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rapport_uppfoljning_319();"
st318b="select 'st318:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_rapport_loppande_318();"
lage319="(select string_agg(md5(prosrc), ':' order by proname) from pg_proc where oid in ('zeus_projektanalys_begar(uuid,text)'::regprocedure, 'zeus_projektanalys_ur_uppdrag()'::regprocedure, 'zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)'::regprocedure, 'zeus_projektanalys_ur_misslyckat_318()'::regprocedure)) || ':' || (select count(*) from pg_proc where proname like 'zeus\_%\_319') || ':' || (select count(*) from pg_trigger where tgname = 'zeus_projektanalys_ur_uppdrag_z319') || ':' || (to_regclass('zeus_projektanalys_fortsattning') is not null)"
# 318:s fyra källor i namnordning (avsnitt_skriv_318, begar, ur_misslyckat_318, ur_uppdrag).
f318="a463d79da6199cfad69ba3a199fce63f:44733474b04c06a8898be726860b6eb0:08150720fef2d4ee87e8f1e5a93d212f:ebb167d02c5c9358c5bffcc2e05887bf"
# Självtesterna i kedjan före 319 (de som redan är röda i den här kopian, till exempel de som kräver ett lugnt
# underhållsfönster efter 167:s fixturer, räknas inte mot 319).
# Codex på #832 (6899884913): en tom stdout från psql bevisar aldrig att ett självtest är grönt. Ett självtest som kastar
# ett fel räknas som rött (psql:s slutstatus prövas för sig), och en lista som inte kan läsas eller är tom ger raden
# "!lista: ..." som stoppar provet. $1 databas, $2 namnmönster (standard alla zeus_selftest_*).
roda319() {
  # Qodo Low på #832: listfrågan körs en gång; stdout till en temporär fil och stderr i felet, så att "!lista" visar
  # listfrågans eget fel (inte ett nytt "select 1").
  lf319=$(mktemp)
  if ! le319=$(psql -X -q -v ON_ERROR_STOP=1 -A -t -d "$1" -c "select proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                                           where n.nspname = 'public' and proname like '${2:-zeus\_selftest\_%}' order by 1" 2>&1 >"$lf319"); then
    rm -f "$lf319"
    echo "!lista: kunde inte läsas: $(printf '%s' "$le319" | tr '\n' ' ')"; return 0
  fi
  lista319=$(cat "$lf319"); rm -f "$lf319"
  if [ -z "$lista319" ]; then echo "!lista: tom"; return 0; fi
  for t in $lista319; do
    # Bara stdout räknas som utfall (en NOTICE på stderr är inget rött); slutstatusen prövas för sig.
    if u319=$(psql -X -q -v ON_ERROR_STOP=1 -A -t -d "$1" -c "select 1 from $t() where ok is not true limit 1" 2>/dev/null); then
      if [ -n "$u319" ]; then echo "$t"; fi
    else
      echo "$t"
    fi
  done
}
# Självtesten som är röda efter (rader i $2) men inte var det före ($1), med detalj eller felet; en "!lista"-rad på
# någon sida följer med som ett eget fynd. $3 databas.
nyroda319() {
  printf '%s\n' "$2" | while IFS= read -r t; do
    [ -n "$t" ] || continue
    case "$t" in "!lista"*) echo "efter $t"; continue ;; esac
    if ! printf '%s\n' "$1" | grep -qx "$t"; then
      if d319=$(psql -X -q -v ON_ERROR_STOP=1 -A -t -F ' | ' -d "$3" -c "select test, detalj from $t() where ok is not true" 2>/dev/null); then
        echo "$t: $(printf '%s' "$d319" | tr '\n' ' ')"
      else
        echo "$t: kastade ett fel: $(psql -X -q -A -t -d "$3" -c "select 1 from $t()" 2>&1 >/dev/null | grep -m1 'ERROR' | tr '\n' ' ')"
      fi
    fi
  done
  if printf '%s\n' "$1" | grep -q '^!lista'; then echo "före $(printf '%s\n' "$1" | grep '^!lista' | head -1)"; fi
}
( fail=0
r319fore=$(roda319 "$db319")
f318s=$(psql -X -q -A -t -d "$db319" -c "select string_agg(md5(prosrc), ':' order by proname) from pg_proc where oid in ('zeus_projektanalys_begar(uuid,text)'::regprocedure, 'zeus_projektanalys_ur_uppdrag()'::regprocedure, 'zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)'::regprocedure, 'zeus_projektanalys_ur_misslyckat_318()'::regprocedure)")
if ! a319=$({ echo "select 'fore:' || $lage319;";
            cat "$m319"; echo;
            echo "$st319"; echo "$st318b";
            cat "$DIR/rapport_uppfoljning_319.sql"; echo;
            cat "$REPO/supabase/rollback/319_rapport_uppfoljning.sql"; echo;
            echo "select 'efter_ater:' || $lage319;"; echo "$st318b";
            cat "$REPO/supabase/rollback/319_rapport_uppfoljning.sql"; echo;
            echo "select 'efter_ater2:' || $lage319;";
            cat "$m319"; echo; cat "$m319"; echo;
            echo "select 'efter_om:' || $lage319;";
            echo "$st319"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db319" 2>&1); then
  echo "319 mutationsprov, återställning och omkörning misslyckades: $a319" >&2; fail=1
fi
# Varje självtest i kedjan med 319 installerad (som nattkörningen i drift): inget som var grönt före 319 blir rött.
r319=$(nyroda319 "$r319fore" "$(roda319 "$db319")" "$db319" | tr '\n' ';')
dropdb -- "$db319"
# Negativt prov för grinden (Codex på #832): i en kastbar kopia är zeus_selftest_kast319_prov() grönt före och kastar
# efter; grinden ska då visa det som nytt rött ("kastade ett fel"). Ett självtest som redan var rött före räknas inte
# som nytt, och en lista som inte kan läsas (en databas som inte finns) ger "!lista" i stället för en tom lista.
dbg="${DB}_319g_$$"
createdb --template="$DB" -- "$dbg"
$Q -d "$dbg" -c "create function zeus_selftest_kast319_prov() returns table (test text, ok boolean, detalj text) language sql as \$f\$ select 'grön före', true, 'ok' \$f\$;
                 create function zeus_selftest_kast319_rod() returns table (test text, ok boolean, detalj text) language sql as \$f\$ select 'röd före', false, 'röd' \$f\$;" >/dev/null
g319fore=$(roda319 "$dbg" 'zeus\_selftest\_kast319\_%')
$Q -d "$dbg" -c "create or replace function zeus_selftest_kast319_prov() returns table (test text, ok boolean, detalj text) language plpgsql as \$f\$ begin raise exception 'kast319 efter migrationen'; end \$f\$;" >/dev/null
g319=$(nyroda319 "$g319fore" "$(roda319 "$dbg" 'zeus\_selftest\_kast319\_%')" "$dbg")
g319l=$(roda319 "${dbg}_finns_inte")
# Qodo Low på #832: en listfråga som faller på ett SQL-fel i en nåbar databas visar listfrågans eget fel.
g319s=$(roda319 "$dbg" "x'")
dropdb -- "$dbg"
if [ "$g319fore" = "zeus_selftest_kast319_rod" ] \
   && printf '%s\n' "$g319" | grep -q '^zeus_selftest_kast319_prov: kastade ett fel: .*kast319 efter migrationen' \
   && ! printf '%s\n' "$g319" | grep -q 'kast319_rod' \
   && printf '%s\n' "$g319l" | grep -q '^!lista: kunde inte läsas: .*_finns_inte' \
   && printf '%s\n' "$g319s" | grep -q '^!lista: kunde inte läsas: .*ERROR: .*unterminated quoted string'; then
  echo "319: grinden för självtesten i kedjan fångar ett självtest som kastar efter migrationen och en lista som inte kan läsas (med listfrågans eget fel), negativt prov 3/3"
else
  echo "319 grindens negativa prov: före '$g319fore', efter '$g319', lista '$g319l', sql-fel '$g319s'" >&2; fail=1
fi
n319=$(printf '%s\n' "$a319" | grep -c ' fångas av ' || true)
v319=$(grep -cE '^select pg_temp\.(mutera319|rott)\(' "$DIR/rapport_uppfoljning_319.sql")
if [ "$f318s" = "$f318" ] && [ "$(printf '%s\n' "$a319" | grep -cx 'st319:11/11')" = "2" ] && [ "$n319" = "$v319" ] \
   && [ "$(printf '%s\n' "$a319" | grep -cx 'st318:19/19')" = "2" ] && [ -z "$r319" ] \
   && printf '%s\n' "$a319" | grep -qx "fore:$f318:0:0:false" \
   && printf '%s\n' "$a319" | grep -qx "efter_ater:$f318:1:0:true" \
   && printf '%s\n' "$a319" | grep -qx "efter_ater2:$f318:1:0:true" \
   && printf '%s\n' "$a319" | grep -q 'zeus_projektanalys_begar är redan 318:s version' \
   && printf '%s\n' "$a319" | grep -qE '^efter_om:([0-9a-f]{32}:){4}6:1:true$' \
   && ! printf '%s\n' "$a319" | grep -qE "^efter_om:$f318:"; then
  echo "319: självtest 11/11, 318:s självtest 19/19 med 319, inget självtest i kedjan rött med 319 som var grönt utan (röda redan före i kopian: $(printf '%s' "$r319fore" | tr '\n' ' ')), mutationsprov $n319/$v319, återställning till 318 (tabellen kvar), återställning igen utan ersättning, två körningar och självtest 11/11 igen ok"
else
  echo "319 (mutationsprov $n319/$v319, röda självtest:${r319:- inga}): $a319" >&2; fail=1
fi
# Okänd källa före allt (Qodo 4 på #826): 318:s trigger återskapad som AFTER UPDATE utan OF status (samma funktion och
# villkor) stoppar 319 före allt, utan att något 319-objekt skapas. Samma trigger stoppar 319:s återställning, och en
# ändrad 319-trigger (utan OF status) eller en ändrad 319-funktion stoppar också återställningen, innan något ändras.
# Mutationsprov: med respektive kontroll som notice går migrationen eller återställningen vidare.
utan_of318="drop trigger zeus_projektanalys_ur_uppdrag_z318 on agent_tasks; create trigger zeus_projektanalys_ur_uppdrag_z318 after update on agent_tasks for each row when (new.status in ('completed', 'failed', 'cancelled') and old.status is distinct from new.status and new.goal like '[TEXTLÄGE] [PROJEKTANALYS %') execute function zeus_projektanalys_ur_misslyckat_318();"
utan_of319="drop trigger zeus_projektanalys_ur_uppdrag_z319 on agent_tasks; create trigger zeus_projektanalys_ur_uppdrag_z319 after update on agent_tasks for each row when (old.status in ('claimed', 'running', 'waiting_approval') and new.status = 'pending' and new.forsok > old.forsok and new.goal like '[TEXTLÄGE] [PROJEKTANALYS %') execute function zeus_projektanalys_ur_omforsok_319();"
prov319k() {
  # $1 namn, $2 fil (migration eller återställning), $3 sql före (efter 319 om $4 = ja), $4 installera 319 först,
  # $5 felets text, $6 kontrollens raise-rad (inledning) som mutationen gör till notice
  dbk="${DB}_319k_$$"
  createdb --template="$DB" -- "$dbk"
  if [ "$4" = "ja" ]; then $Q -d "$dbk" -f "$m319" >/dev/null; fi
  $Q -d "$dbk" -c "$3" >/dev/null
  kf=$(psql -X -q -A -t -d "$dbk" -c "select $lage319 || ':' || (select tgattr::text from pg_trigger where tgname = 'zeus_projektanalys_ur_uppdrag_z318')")
  if ko=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbk" -f "$2" 2>&1); then
    ku="gick igenom"
  else
    case "$ko" in *"$5"*"Ingenting ändrat."*) ku="stannade" ;; *) ku="föll av annat skäl: $ko" ;; esac
  fi
  ke=$(psql -X -q -A -t -d "$dbk" -c "select $lage319 || ':' || (select tgattr::text from pg_trigger where tgname = 'zeus_projektanalys_ur_uppdrag_z318')")
  km=$(mktemp)
  sed "s/raise exception '$6/raise notice '$6/" "$2" > "$km"
  if cmp -s "$2" "$km"; then ku="mutationen ändrade inget"; fi
  psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbk" -f "$km" >/dev/null 2>&1 || true
  rm -f "$km"
  kmu=$(psql -X -q -A -t -d "$dbk" -c "select $lage319 || ':' || (select tgattr::text from pg_trigger where tgname = 'zeus_projektanalys_ur_uppdrag_z318')")
  dropdb -- "$dbk"
  if [ "$ku" = "stannade" ] && [ -n "$kf" ] && [ "$kf" = "$ke" ] && [ "$kmu" != "$ke" ]; then
    echo "319: $1 stoppar före allt utan att något ändras, mutationsprov 1/1"
    k319=$((k319 + 1))
  else
    echo "319 $1: $ku ($kf -> $ke), mutation: $kmu" >&2; fail=1
  fi
}
k319=0
prov319k "318:s trigger utan OF status (migrationen)" "$m319" "$utan_of318" nej \
  "triggern zeus_projektanalys_ur_uppdrag_z318 saknas eller har en okänd källtext" "319: triggern zeus_projektanalys_ur_uppdrag_z318"
prov319k "318:s trigger utan OF status (återställningen)" "$REPO/supabase/rollback/319_rapport_uppfoljning.sql" "$utan_of318" ja \
  "triggern zeus_projektanalys_ur_uppdrag_z318 har en okänd källtext" "återställning 319: triggern zeus_projektanalys_ur_uppdrag_z318"
prov319k "319:s trigger utan OF status (återställningen)" "$REPO/supabase/rollback/319_rapport_uppfoljning.sql" "$utan_of319" ja \
  "triggern zeus_projektanalys_ur_uppdrag_z319 har en okänd källtext" "återställning 319: triggern zeus_projektanalys_ur_uppdrag_z319"
prov319k "en ändrad 319-funktion (återställningen)" "$REPO/supabase/rollback/319_rapport_uppfoljning.sql" \
  "do \$a\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_fortsatt_319(uuid,uuid,jsonb)'::regprocedure), 'r.avsnitt = any (v_tagna)', 'r.avsnitt = any (v_tagna) /* ändrad */'); end \$a\$;" ja \
  "zeus_projektanalys_fortsatt_319(uuid,uuid,jsonb) har en okänd källtext" "återställning 319: % har en okänd källtext"
prov319k "en ändrad 318-funktion som 319 ersätter (migrationen)" "$m319" \
  "do \$a\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)'::regprocedure), '-- Ingen hemlighet sparas', '-- Ingen hemlighet (ändrad) sparas'); end \$a\$;" nej \
  "zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer) har en okänd källtext" "319: % har en okänd källtext"
# Manifestets tabell (Codex på #832): med 319 installerad och tabellen ändrad (project_id-indexet borttaget, skapad_at
# utan default eller med ett annat default) stannar en ny körning av 319 vid källkontrollen (Ingenting ändrat) och
# ändringen står kvar. Mutationsprov: med kontrollen som notice går körningen igenom.
prov319t() {
  # $1 namn, $2 sql efter 319, $3 felets text, $4 kontrollens raise-text, $5 mätning, $6 väntat efter stoppet
  dbi="${DB}_319t_$$"
  createdb --template="$DB" -- "$dbi"
  $Q -d "$dbi" -f "$m319" >/dev/null
  $Q -d "$dbi" -c "$2" >/dev/null
  if io=$(psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbi" -f "$m319" 2>&1); then
    iu="gick igenom"
  else
    case "$io" in *"$3"*"Ingenting ändrat."*) iu="stannade" ;; *) iu="föll av annat skäl: $io" ;; esac
  fi
  ie=$(psql -X -q -A -t -d "$dbi" -c "$5")
  im=$(mktemp)
  sed "s/raise exception '$4/raise notice '$4/" "$m319" > "$im"
  if cmp -s "$m319" "$im"; then iu="mutationen ändrade inget"; fi
  if psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbi" -f "$im" >/dev/null 2>&1; then imu="gick igenom"; else imu="stannade"; fi
  rm -f "$im"
  dropdb -- "$dbi"
  if [ "$iu" = "stannade" ] && [ "$ie" = "$6" ] && [ "$imu" = "gick igenom" ]; then
    echo "319: $1 stoppar migrationen före allt, mutationsprov 1/1"
    t319=$((t319 + 1))
  else
    echo "319 $1: $iu ($ie), mutation: $imu" >&2; fail=1
  fi
}
t319=0
idx319="select 'idx:' || (to_regclass('zeus_projektanalys_fortsattning_project_id_idx') is not null)"
def319="select 'def:' || coalesce((select pg_get_expr(d.adbin, d.adrelid) from pg_attrdef d join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum where d.adrelid = 'zeus_projektanalys_fortsattning'::regclass and a.attname = 'skapad_at'), '-')"
prov319t "manifestets tabell utan project_id-index" "drop index zeus_projektanalys_fortsattning_project_id_idx" \
  "tabellen zeus_projektanalys_fortsattning har andra index" "319: tabellen zeus_projektanalys_fortsattning har andra index" "$idx319" "idx:false"
prov319t "manifestets skapad_at utan default" "alter table zeus_projektanalys_fortsattning alter column skapad_at drop default" \
  "tabellen zeus_projektanalys_fortsattning har andra kolumner" "319: tabellen zeus_projektanalys_fortsattning har andra kolumner" "$def319" "def:-"
prov319t "manifestets skapad_at med ett annat default" "alter table zeus_projektanalys_fortsattning alter column skapad_at set default now() - interval '1 day'" \
  "tabellen zeus_projektanalys_fortsattning har andra kolumner" "319: tabellen zeus_projektanalys_fortsattning har andra kolumner" "$def319" "def:(now() - '1 day'::interval)"
[ "$t319" = "3" ] || { echo "319 manifestets tabell: $t319 av 3 prov gröna" >&2; fail=1; }
# Delsvarets signatur (Codex på #832): en ändrad zeus_projektanalys_delsvar_spara(uuid,text,uuid) stoppar 319:s
# återställning, och 318:s gamla signatur med en ändrad källtext stoppar migrationen, innan något ändras.
prov319k "en ändrad delsvarsfunktion med worker (återställningen)" "$REPO/supabase/rollback/319_rapport_uppfoljning.sql" \
  "do \$a\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_delsvar_spara(uuid,text,uuid)'::regprocedure), 'for update;', 'for update; -- ändrad'); end \$a\$;" ja \
  "zeus_projektanalys_delsvar_spara(uuid,text,uuid) har en okänd källtext" "återställning 319: zeus_projektanalys_delsvar_spara(uuid,text,uuid) har en okänd källtext"
prov319k "en ändrad gammal delsvarsfunktion (migrationen)" "$m319" \
  "do \$a\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_delsvar_spara(uuid,text)'::regprocedure), '''delsvar'');', '''delsvar''); -- ändrad'); end \$a\$;" nej \
  "zeus_projektanalys_delsvar_spara(uuid,text) har en okänd källtext" "319: zeus_projektanalys_delsvar_spara(uuid,text) har en okänd källtext"
[ "$k319" = "7" ] || { echo "319 okänd källa: $k319 av 7 prov gröna" >&2; fail=1; }
# Låset (Qodo 3 på #826): medan en annan session har satt uppdraget till cancelled (inte committat) väntar
# zeus_projektanalys_avsnitt_spara på uppdragets rad och nekar sedan ("kör inte (status cancelled)"); inget sparas.
# Mutationsprov: utan for update läser anropet den gamla statusen running och sparar avsnittet medan ändringen pågår.
prov319las() {
  # $1 namn, $2 sql som körs först (mutationen; får vara tom); skriver "väntade:<status>:<rader>" eller "väntade inte:..."
  dbl="${DB}_319l_$$"
  createdb --template="$DB" -- "$dbl"
  $Q -d "$dbl" -f "$m319" >/dev/null
  if [ -n "$2" ]; then $Q -d "$dbl" -c "$2" >/dev/null; fi
  tl=$(psql -X -q -A -t -d "$dbl" <<'SQL'
do $$
declare p uuid; t uuid;
begin
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet');
  insert into board_projects (name, thesis, status) values ('Lås 319', 'Prov för 319.', 'aktiv') returning id into p;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep');
  insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) values (p, false, 1, now() + interval '1 day');
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values (p, 1, 'repo', 'README.md', repeat('a', 40), 'Lås 319.', true);
  perform set_config('zeus.forstaelse_fn', '', true);
  t := zeus_projektanalys_begar(p, null);
  update agent_tasks set status = 'running', started_at = now() where id = t;
end $$;
select id from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS %' and status = 'running' and goal like '%Lås 319%';
SQL
)
  fifo="${TMPDIR:-/tmp}/prov319_$$.fifo"
  rm -f "$fifo"; mkfifo "$fifo"
  PGAPPNAME=prov319_a psql -X -q -v ON_ERROR_STOP=1 -d "$dbl" <"$fifo" >/dev/null 2>&1 &
  pida=$!
  exec 4>"$fifo"
  printf '%s\n' "begin;" "update agent_tasks set status = 'cancelled' where id = '$tl';" "select pg_advisory_lock(319319);" >&4
  i=0
  until [ "$(psql -X -q -A -t -d "$dbl" -c "select count(*) from pg_locks where locktype = 'advisory' and objid = 319319 and granted")" = "1" ] || [ $i -ge 100 ]; do
    sleep 0.1; i=$((i + 1))
  done
  ut="${TMPDIR:-/tmp}/prov319_$$.ut"
  PGAPPNAME=prov319_b psql -X -q -A -t -d "$dbl" -c "select zeus_projektanalys_avsnitt_spara('$tl', 'risker', '[{\"text\": \"Lås 319.\"}]'::jsonb) ->> 'status'" >"$ut" 2>&1 &
  pidb=$!
  i=0; vantar="nej"
  while [ $i -lt 50 ]; do
    if [ "$(psql -X -q -A -t -d "$dbl" -c "select count(*) from pg_stat_activity where application_name = 'prov319_b' and wait_event_type = 'Lock'")" = "1" ]; then vantar="ja"; break; fi
    if ! kill -0 "$pidb" 2>/dev/null; then break; fi
    sleep 0.1; i=$((i + 1))
  done
  printf '%s\n' "commit;" "select pg_advisory_unlock(319319);" >&4
  exec 4>&-
  wait "$pidb" || true
  wait "$pida" || true
  rm -f "$fifo"
  rader=$(psql -X -q -A -t -d "$dbl" -c "select count(*) from zeus_projektanalys_avsnitt where task_id = '$tl' and kalla = 'lopande'")
  status=$(tr -d '\n' <"$ut"); rm -f "$ut"
  dropdb -- "$dbl"
  echo "$vantar:$status:$rader"
}
l319=$(prov319las "med låset" "")
l319m=$(prov319las "utan låset" "do \$m\$ begin execute replace(pg_get_functiondef('zeus_projektanalys_avsnitt_skriv_318(uuid,text,jsonb,text,integer)'::regprocedure), 'where id = p_task for update;  -- 319', 'where id = p_task;  -- 319'); end \$m\$;")
if [ "$l319" = "ja:nekad:0" ] && [ "$l319m" = "nej:sparad:1" ]; then
  echo "319: avsnitt_skriv väntar på uppdragets rad och nekar efter en samtidig statusändring ($l319), mutationsprov 1/1 (utan låset: $l319m)"
else
  echo "319 låset: $l319, mutation: $l319m" >&2; fail=1
fi
# Uppföljningen av 319 (Qodo Medium på #832): efter 319:s återställning finns workerns signatur
# zeus_projektanalys_delsvar_spara(uuid,text,uuid) kvar (exakt 319:s md5) och fungerar mot 318:s funktioner: fel worker
# nekas, workern som håller uppdraget sparar avsnittet (kalla delsvar). 318:s gamla signatur fungerar också, 319 kan
# köras igen (självtest 11/11) och 318:s återställning tar bort båda signaturerna. Mutationsprov: utan funktionen (som
# den gamla återställningen) faller anropet.
prov319ater() {
  # $1 sql efter återställningen (mutationen; får vara tom); skriver "<md5>:<fel worker>:<rätt worker>:<rader>:<gammal>"
  # (gammal = kalla ur 318:s signatur; avsnittet finns redan, så den sparar inget nytt)
  dba="${DB}_319a_$$"
  createdb --template="$DB" -- "$dba"
  $Q -d "$dba" -f "$m319" >/dev/null
  $Q -d "$dba" -f "$REPO/supabase/rollback/319_rapport_uppfoljning.sql" >/dev/null
  if [ -n "$1" ]; then $Q -d "$dba" -c "$1" >/dev/null; fi
  ta=$(psql -X -q -A -t -d "$dba" 2>&1 <<'SQL'
do $$
declare p uuid; t uuid; t2 uuid; w1 uuid; w2 uuid; r jsonb; r2 jsonb; r3 jsonb; n int; v text;
begin
  update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
  update zeus_installningar set varde = 'false'::jsonb where nyckel in ('nodstopp', 'exekverare.molnet');
  insert into board_projects (name, thesis, status) values ('Återställning 319', 'Prov för 319.', 'aktiv') returning id into p;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep');
  insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) values (p, false, 1, now() + interval '1 day');
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values (p, 1, 'repo', 'README.md', repeat('b', 40), 'Återställning 319.', true);
  perform set_config('zeus.forstaelse_fn', '', true);
  insert into agent_workers (name, enabled, last_seen_at) values ('prov-319a-egen', true, now()) returning id into w1;
  insert into agent_workers (name, enabled, last_seen_at) values ('prov-319a-andra', true, now()) returning id into w2;
  t := zeus_projektanalys_begar(p, null);
  update agent_tasks set status = 'running', started_at = now(), claimed_by = w1 where id = t;
  v := E'```json\n' || jsonb_build_object('rapport', jsonb_build_object('projektets_namn', 'Återställning 319'))::text || E'\n```';
  r := zeus_projektanalys_delsvar_spara(t, v, w2);
  r2 := zeus_projektanalys_delsvar_spara(t, v, w1);
  select count(*) into n from zeus_projektanalys_avsnitt where task_id = t and avsnitt = 'projektets_namn' and kalla = 'delsvar';
  r3 := zeus_projektanalys_delsvar_spara(t, v);
  raise notice 'ater319:%:%:%:%:%', (select md5(prosrc) from pg_proc where oid = 'zeus_projektanalys_delsvar_spara(uuid,text,uuid)'::regprocedure),
    r ->> 'status', coalesce(r2 ->> 'status', (r2 ->> 'sparade')), n, r3 ->> 'kalla';
  raise exception 'prov319ater_rollback';
end $$;
SQL
)
  ta=$(printf '%s\n' "$ta" | sed -n 's/.*NOTICE:  \(ater319:.*\)$/\1/p; s/.*ERROR:  \(.*\)$/fel:\1/p' | grep -v 'prov319ater_rollback' | head -1)
  if [ -z "$1" ]; then
    # 319 igen (två körningar) och självtestet, sedan 319:s och 318:s återställning: båda signaturerna borta.
    to=$({ cat "$m319"; echo; cat "$m319"; echo; echo "$st319";
           cat "$REPO/supabase/rollback/319_rapport_uppfoljning.sql"; echo;
           cat "$REPO/supabase/rollback/318_rapport_loppande.sql"; echo;
           echo "select 'sig:' || count(*) from pg_proc where proname = 'zeus_projektanalys_delsvar_spara';"; } \
         | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dba" 2>&1 | grep -E '^(st319|sig):' | tr '\n' ' ')
    ta="$ta|$to"
  fi
  dropdb -- "$dba"
  echo "$ta"
}
a319k=$(prov319ater "")
a319km=$(prov319ater "drop function zeus_projektanalys_delsvar_spara(uuid, text, uuid);")
if [ "$a319k" = "ater319:8db0bd2ab500625526cd17c1ee7cab75:nekad:1:1:delsvar|st319:11/11 sig:0 " ] \
   && printf '%s\n' "$a319km" | grep -q '^fel:function zeus_projektanalys_delsvar_spara(uuid, text, uuid) does not exist'; then
  echo "319: efter återställningen sparar workerns signatur (319:s md5) mot 318:s funktioner, fel worker nekas, 318:s signatur fungerar, 319 igen 11/11 och 318:s återställning tar bort båda, mutationsprov 1/1"
else
  echo "319 återställningen och workerns signatur: $a319k, mutation: $a319km" >&2; fail=1
fi
exit $fail ) >"$PAR/319.log" 2>&1 &
parallella="$parallella 319:$!"
( fail=0
# 320: uppföljningen av 316 (Qodos fynd på #827 och #828): Cockpits ägarfråga visar aldrig fel rekommendation och
# skapas aldrig dold. Körs sist, på kedjan med 316 och 317 som i drift. I en kastbar kopia: 320, självtestet 9/9,
# 316:s självtest 25/25 med 320, mutationsprovet (tests/db/cockpit_fraga_320.sql), återställningen (316:s rapport och
# självtest ordagrant, 316:s självtest 25/25), återställningen igen utan ersättning, två körningar av 320, självtestet
# igen och varje självtest i kedjan med 320 (som nattkörningen: inget som var grönt utan 320 blir rött).
if [ -z "$m320" ]; then echo "320 saknas i kedjan" >&2; fail=1; fi
db320="${DB}_320_$$"
createdb --template="$DB" -- "$db320"
st320="select 'st320:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_cockpit_fraga_320();"
st316c="select 'st316:' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_mergevakt_cockpit_ja_316();"
lage320="(select md5(prosrc) || ':' || proacl::text from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) || ':' || (select md5(prosrc) || ':' || proacl::text from pg_proc where oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure) || ':' || (to_regprocedure('zeus_selftest_cockpit_fraga_320()') is not null)::text"
r320fore=$(roda319 "$db320")
f320=$(psql -X -q -A -t -d "$db320" -c "select $lage320")
if ! a320=$({ cat "$m320"; echo;
            echo "$st320"; echo "$st316c";
            cat "$DIR/cockpit_fraga_320.sql"; echo;
            cat "$REPO/supabase/rollback/320_cockpit_fraga_uppfoljning.sql"; echo;
            echo "select 'efter_ater:' || $lage320;"; echo "$st316c";
            cat "$REPO/supabase/rollback/320_cockpit_fraga_uppfoljning.sql"; echo;
            echo "select 'efter_ater2:' || $lage320;";
            cat "$m320"; echo; cat "$m320"; echo;
            echo "select 'efter_om:' || $lage320;";
            echo "$st320"; } \
          | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$db320" 2>&1); then
  echo "320 mutationsprov, återställning och omkörning misslyckades: $a320" >&2; fail=1
fi
r320=$(nyroda319 "$r320fore" "$(roda319 "$db320")" "$db320" | tr '\n' ';')
dropdb -- "$db320"
n320=$(printf '%s\n' "$a320" | grep -c ' fångas av ' || true)
v320=$(grep -cE '^select pg_temp\.(mutera320|rott)\(' "$DIR/cockpit_fraga_320.sql")
ny320=$(printf '%s' "$f320" | sed 's/^ec16b816d863d0c880bd8ee116a9e63c:/d54dac9330b83520a51bae459411aa4e:/; s/:7fe0565892f30002815faf0c1e3b16db:/:e4371a03e8b22d8d3e8d3d49431efe32:/; s/:false$/:true/')
if [ "${f320%%:*}" = "ec16b816d863d0c880bd8ee116a9e63c" ] && [ "${f320##*:}" = "false" ] \
   && [ "$(printf '%s\n' "$a320" | grep -cx 'st320:9/9')" = "2" ] && [ "$n320" = "$v320" ] \
   && [ "$(printf '%s\n' "$a320" | grep -cx 'st316:25/25')" = "2" ] && [ -z "$r320" ] \
   && printf '%s\n' "$a320" | grep -qxF "efter_ater:$f320" \
   && printf '%s\n' "$a320" | grep -qxF "efter_ater2:$f320" \
   && printf '%s\n' "$a320" | grep -qxF "efter_om:$ny320"; then
  echo "320: självtest 9/9, 316:s självtest 25/25 med 320, mutationsprov $n320/$v320, återställning till 316 (316:s självtest 25/25), återställning igen, omkörning x2, självtest 9/9, inget självtest i kedjan rött med 320 som var grönt utan (röda redan före i kopian: $(printf '%s' "$r320fore" | tr '\n' ' '))"
else
  echo "320 (mutationsprov $n320/$v320, före $f320, väntat efter $ny320, röda självtest:${r320:- inga}): $a320" >&2; fail=1
fi
# Okänd källa: en ändrad kommentar i 316:s rapport stoppar 320 före allt; en ändrad 320-rapport stoppar återställningen;
# ett ändrat 320-självtest stoppar både en ny körning och återställningen. Läget är oförändrat efteråt. Mutation: utan
# kontrollen av självtestet (raden "-- egen320:sjalvtest" blir "if false") går körningen igenom.
prov320k() {
  # $1 fil, $2 sql som ändrar en källa, $3 installera 320 först (ja/nej), $4 mutation (ja/nej)
  dbk="${DB}_320k_$$"
  createdb --template="$DB" -- "$dbk"
  if [ "$3" = "ja" ]; then $Q -d "$dbk" -f "$m320" >/dev/null; fi
  $Q -d "$dbk" -c "$2" >/dev/null
  kf=$(psql -X -q -A -t -d "$dbk" -c "select $lage320")
  if [ "$4" = "ja" ]; then
    kalla=$(sed 's/^\( *\)if .* then  -- egen320:sjalvtest$/\1if false then/' "$1")
    [ "$(printf '%s\n' "$kalla" | grep -c -- '-- egen320:sjalvtest$')" = "0" ] || kalla="select 'mutationen hittade ingen rad' / 0;"
  else
    kalla=$(cat "$1")
  fi
  if ku=$(printf '%s\n' "$kalla" | psql -X -v ON_ERROR_STOP=1 -q -A -t -d "$dbk" 2>&1); then
    utf="gick igenom"
  else
    case "$ku" in *"okänd källtext"*) utf="stannade" ;; *) utf="föll av annat skäl: $ku" ;; esac
  fi
  ke=$(psql -X -q -A -t -d "$dbk" -c "select $lage320")
  dropdb -- "$dbk"
  if [ "$utf" = "stannade" ] && { [ -z "$kf" ] || [ "$kf" != "$ke" ]; }; then utf="stannade men läget ändrades ($kf -> $ke)"; fi
  echo "$utf"
}
andra316r="do \$m\$ begin execute replace(pg_get_functiondef('zeus_cockpit_rapportera_272(jsonb)'::regprocedure), '-- 316 (Codex/Qodo på #827)', '-- 316 (ändrad)'); end \$m\$"
andra320r="do \$m\$ begin execute replace(pg_get_functiondef('zeus_cockpit_rapportera_272(jsonb)'::regprocedure), '-- 320 (Qodo Medium på #827)', '-- 320 (ändrad)'); end \$m\$"
andra320s="do \$m\$ begin execute replace(pg_get_functiondef('zeus_selftest_cockpit_fraga_320()'::regprocedure), '-- 1: källorna.', '-- 1: ändrad.'); end \$m\$"
ater320="$REPO/supabase/rollback/320_cockpit_fraga_uppfoljning.sql"
k320="$(prov320k "$m320" "$andra316r" nej nej)|$(prov320k "$ater320" "$andra320r" ja nej)|$(prov320k "$m320" "$andra320s" ja nej)|$(prov320k "$ater320" "$andra320s" ja nej)|$(prov320k "$m320" "$andra320s" ja ja)|$(prov320k "$ater320" "$andra320s" ja ja)"
if [ "$k320" = "stannade|stannade|stannade|stannade|gick igenom|gick igenom" ]; then
  echo "320: en okänd källa stoppar 320 och återställningen före allt utan att något ändras (4/4), mutationsprov 2/2"
else
  echo "320 okänd källa: $k320" >&2; fail=1
fi
exit $fail ) >"$PAR/320.log" 2>&1 &
parallella="$parallella 320:$!"
( fail=0
#315: pending accounting, full GitHub receipt, exact prices and rollback retention.
if ! sh "$DIR/github_slutavrakning_315.sh"; then fail=1; fi
# 323: prisraden för GitHub Actions ovanpå 315: självtest 5/5 (utgångsvarning och kolumnrättigheter), ingen dubblett vid omkörning, spärrar, mutationer,
# återställning och ominstallation, en slutavräkning med 323:s pris och vägrad återställning efter trafik.
if ! sh "$DIR/github_prisrad_323.sh"; then echo "prov 323 misslyckades" >&2; fail=1; fi
# 329: avräkningen över en prisgräns och 323:s dubbelkontroll (Qodo på #860) ovanpå 315 och 323: negativa fall före 329,
# självtest 3/3, spärrar, slutavräkningar över gränsen, mutationer, återställning, återställning igen och ominstallation.
if ! sh "$DIR/github_avrakning_grans_329.sh"; then echo "prov 329 misslyckades" >&2; fail=1; fi
# 322: nattkörningens isolering (veckopunkt 4; Codex kandidat 5e93b40c, numrerad av Claude). Sist, i en kastbar kopia
# med 319 som i drift: självtestet 10/10, inställningstestet 19/19, ett riktigt pass med underhållskommandot, spärren
# mot en andra körning, återställningen och en ny körning (tests/db/natt_isolering_322.sh).
if [ -z "$m322" ]; then echo "322 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/natt_isolering_322.sh" "$DB" "$m322" "$REPO" "$m319" "$m299" "$m320"; then echo "prov 322 misslyckades" >&2; fail=1; fi
# 325: robusta självtester. I en kastbar kopia med 303 som i drift: driftens tolv källor, okänd källa och ändrad ACL
# stoppar, driftläget 2026-11-16/17 gör femton sviter röda, 325 två gånger gör dem gröna, mutationer i test 16,
# återställningen, återställningen igen och 325 igen (tests/db/robusta_sjalvtester_325.sh).
if [ -z "$m325" ] || [ -z "$m303" ]; then echo "325 eller 303 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/robusta_sjalvtester_325.sh" "$DB" "$m303"; then echo "prov 325 misslyckades" >&2; fail=1; fi
# 326: Fable ur koda-stor. I en kastbar kopia med 303 och 325 som i drift: stopp utan 325, vid okänd källa och med Fable i
# en annan klass; 326 två gånger, mutationer, återställningen, återställningen igen och 326 igen (tests/db/fable_326.sh).
if [ -z "$m326" ] || [ -z "$m303" ]; then echo "326 eller 303 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/fable_326.sh" "$DB" "$m303"; then echo "prov 326 misslyckades" >&2; fail=1; fi
# 327: planeringsmålet med 250:s repovillkor (körs i nummerordning ovan; inte uppskjuten). I en kastbar kopia:
# återställningen, återställningen igen, stopp vid okänd källa, ominstallationen med samma mål för ett giltigt repo och
# markeringen för Zeus egen cell, mutationer (tests/db/byggplan_repo_327.sh).
if ! sh "$DIR/byggplan_repo_327.sh" "$DB"; then echo "prov 327 misslyckades" >&2; fail=1; fi
# 330: läsrätt för importerade Carneteg-repon (Mingle), aldrig Project-Zeus. I en kastbar kopia efter 327:s prov: före
# 330 och felet, stopp vid okänd källa, 330 två gånger med självtestet 5/5 och de närmaste självtesterna, Project-Zeus utan
# tabellspärrarna, återställningen, återställningen igen, 330 igen och mutationer (tests/db/kallrepo_import_330.sh).
if ! sh "$DIR/kallrepo_import_330.sh" "$DB"; then echo "prov 330 misslyckades" >&2; fail=1; fi
# 331: en nekad baslinje är underkänd i 292:s utfallsvy (körs i nummerordning ovan; inte uppskjuten). I en kastbar kopia:
# självtestet 5/5 och 292:s 7/7, 331 igen, stopp vid okänd klassning, vy och ACL, mutationer, återställningen,
# återställningen igen och 331 igen (tests/db/baslinje_utfall_331.sh).
if ! sh "$DIR/baslinje_utfall_331.sh" "$DB"; then echo "prov 331 misslyckades" >&2; fail=1; fi
# 335: kontrollprov för skriva i arbetsytan zeus och ingen ägarfråga om nyckel när en nyckel fungerar. I en kastbar kopia
# av den färdiga kedjan (279, 287 och 295 installerade): berörda sviter före, stopp vid okända källor och ändrad ACL, 335 två
# gånger med självtestet 18/18 och 269, 261, 284, 306, 309, 287, 295 och 273 gröna, ett driftlikt läge (fungerande nycklar i
# zeus), mutationer, nattpasset om 322 finns, återställningen, återställningen igen och 335 igen (tests/db/kontrollprov_335.sh).
if [ -z "$m335" ]; then echo "335 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/kontrollprov_335.sh" "$DB"; then echo "prov 335 misslyckades" >&2; fail=1; fi
exit $fail ) >"$PAR/315-322.log" 2>&1 &
parallella="$parallella 315-322:$!"
( fail=0
# 328: nästa omgång får alltid förra nekandet, också utan sparade avsnitt (Qodo M3 på #864). I en kastbar kopia med 319
# som i drift: stopp utan 319, vid okänd källa och med ändrad ACL; samma fixtur före och efter 328 (oförändrat med
# sparade avsnitt och utan nekande, nekandet med felkod utan sparade avsnitt); 328 två gånger, självtestet 3/3, 319:s
# 11/11 och inga nya röda; mutationer; återställningen, återställningen igen och 328 igen.
if [ -z "$m328" ] || [ -z "$m319" ]; then echo "328 eller 319 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/fortsattning_nekad_328.sh" "$DB" "$m319"; then echo "prov 328 misslyckades" >&2; fail=1; fi
# Projektanalysens grind (granskningen av projektanalysen, L5): 319:s trigger med en giltig rapport, ogiltig JSON och
# versala hexsiffror, och workerns läsning av händelserna, i en kastbar kopia med 319 (tests/db/projektanalys_grind_319.sh).
if [ -z "$m319" ]; then echo "319 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/projektanalys_grind_319.sh" "$DB" "$m319"; then echo "prov projektanalysens grind misslyckades" >&2; fail=1; fi
# 333: L-städningen 2026-11-17 (rad 7-11 och 14-15) och repots CHECK (E2E fynd 1). I en kastbar kopia med 303, 319, 325,
# 326, 328 och 330 som i drift (och Codex 332, när den finns i kedjan, i båda ordningarna): driftens källor, stopp utan
# 330 och vid okänd källa och villkor, 333 två gånger med självtestet 9/9 och inga nya röda sviter, mutationer,
# återställningen med psql -1 (stopp med en rad som bara 333 godtar), återställningen igen och 333 igen
# (tests/db/l_stadning_333.sh).
if [ -z "$m333" ] || [ -z "$m303" ] || [ -z "$m319" ] || [ -z "$m325" ] || [ -z "$m326" ] || [ -z "$m328" ]; then
  echo "333, 303, 319, 325, 326 eller 328 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/l_stadning_333.sh" "$DB" "$m303" "$m319" "$m325" "$m326" "$m328"; then echo "prov 333 misslyckades" >&2; fail=1; fi
exit $fail ) >"$PAR/328.log" 2>&1 &
parallella="$parallella 328:$!"
parallella_klara
fi
if [ "$DEL" = bas ]; then echo "selftest.sh: del bas klar (slutproven körs i delarna slut-Na och slut-Nb)"; exit $fail; fi
if hoppa 332; then :; elif [ -z "$m332" ]; then echo "332 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/kort_startunderlag_332.sh" "$DB" "$m345" "$m346"; then echo "prov 332 misslyckades" >&2; fail=1; fi
if hoppa 337; then :; elif [ -z "$m337" ]; then echo "337 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/baslinjehinder_337.sh" "$DB"; then echo "prov 337 misslyckades" >&2; fail=1; fi
# 339: en stoppad del stoppar aldrig ett projekt tyst. I en kastbar kopia med 303, 319, 325, 326, 328, 330, 332 och 333 som i
# drift: driftens fyra källor, en fixtur som efterliknar driftens stopp (före 339: ingen order och ingen ny fråga), stopp
# vid en okänd källa, 339 två gånger (självtestet 11/11, inga nya röda i de berörda sviterna), efter-provet (utdelningen och
# projektläget, hinder, tillfälligt hinder, ärendevägen, ägarens svar, tekniskt fel, försök med en annan modellfamilj,
# frågor, idempotens, oberoende del, stillastående och nödstopp), två svep samtidigt, mutationer (fyra åt gången, med de
# berörda sviterna), återställningen med psql -1 på data, återställningen igen och 339 igen (tests/db/stopp_339.sh).
if hoppa 339; then :; elif [ -z "$m339" ] || [ -z "$m303" ] || [ -z "$m319" ] || [ -z "$m325" ] || [ -z "$m326" ] || [ -z "$m328" ] || [ -z "$m333" ]; then
  echo "339, 303, 319, 325, 326, 328 eller 333 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/stopp_339.sh" "$DB" "$m303" "$m319" "$m325" "$m326" "$m328" "$m333"; then echo "prov 339 misslyckades" >&2; fail=1; fi
# 340: utredningens mål citerar ärendet utan hakparentesmärkningar, och ett ärende som felar stoppar inte svepet (rött i
# drift 2026-11-20: 306 1/10). I en kastbar kopia av den färdiga kedjan: driftens källor, reproduktionen före 340 (svepet
# faller på [RÅD och [SYSTEMKARTA], 306 1/10), stopp vid okänd källa och ändrad ACL, 340 två gånger med självtestet 6/6
# och inga nya röda bland de berörda sviterna, reproduktionen efter 340 (306 10/10), målen före och efter, ordningen,
# mutationer, 335 före och efter 340 (och 339 när den finns i kedjan), nattpasset om 322 finns, återställningen,
# återställningen igen och 340 igen (tests/db/utredning_markering_340.sh).
if hoppa 340; then :; elif [ -z "$m340" ]; then echo "340 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/utredning_markering_340.sh" "$DB"; then echo "prov 340 misslyckades" >&2; fail=1; fi
# 336: routningsdata i skriva (M1, utredningen 2026-11-20): gpt-6.1-sol ut (tar inte verktyg i Chat Completions), gpt-6-luna
# sist. I en kastbar kopia av den färdiga kedjan med 303 och 335 som i drift: stopp utan 335, vid okänd källa, med sol två
# gånger och med luna redan i skriva; mutation före 336 (225:s självtest); 336 två gånger med självtestet 6/6 och inga nya
# röda bland de berörda sviterna, mutationer, återställningen, återställningen igen och 336 igen
# (tests/db/routning_skriva_336.sh).
if hoppa 336; then :; elif [ -z "$m336" ] || [ -z "$m303" ] || [ -z "$m335" ]; then echo "336, 303 eller 335 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/routning_skriva_336.sh" "$DB" "$m303" "$m335"; then echo "prov 336 misslyckades" >&2; fail=1; fi
# 341: hälsa utan modell (planens steg 1, 2026-11-20). I en kastbar kopia av den färdiga kedjan: 341 två gånger med
# självtestet 15/15 och inga befintliga funktioner ändrade, reproduktionen (152 deadlock ger ett ärende som stängs när de
# upphör, ett jobb som slutat köra ger rött, Cockpits fråga för en mergad PR blir inaktuell, inga ägarfrågor),
# mutationer, 339 och 340 före och efter när de finns, nattpasset om 322 finns, återställningen, återställningen igen och
# 341 igen (tests/db/halsa_341.sh). Kedjans databas har 322 bara i kopior, så 299, 319, 320 och 322 läggs på provets kopia.
if hoppa 341; then :; elif [ -z "$m341" ]; then echo "341 saknas i kedjan" >&2; fail=1
elif [ -z "$m299" ] || [ -z "$m319" ] || [ -z "$m320" ] || [ -z "$m322" ]; then echo "299, 319, 320 eller 322 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/halsa_341.sh" "$DB" "$m299" "$m319" "$m320" "$m322"; then echo "prov 341 misslyckades" >&2; fail=1; fi
# 342: molnsvepet och avslutet tar begäranslåset före budgetlåset (planens steg 3b, 2026-11-20; deadlock 40P01 i drift
# sedan 315). I en kastbar kopia av den färdiga kedjan, med 315 lagd först: driftens källor, reproduktionen före 342 med två samtidiga
# sessioner (deadlock), stopp vid okänd källa och ändrad ACL, 342 två gånger med självtestet 5/5 och inga nya röda bland
# de berörda sviterna, två sessioner efter 342 (A före B på alla vägar, ingen deadlock), ett driftlikt läge, mutationer,
# nattpasset om 322 finns, återställningen, återställningen igen och 342 igen (tests/db/moln_lasordning_342.sh).
if hoppa 342; then :; elif [ -z "$m342" ]; then echo "342 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/moln_lasordning_342.sh" "$DB"; then echo "prov 342 misslyckades" >&2; fail=1; fi
# 343: nattligt rökprov R1 (Tobias 2026-11-20: sandlåda, 20 kr per natt). I en kastbar kopia av den färdiga kedjan, med
# driftens 299, 303, 319, 320, 322, 328, 325, 326, 330, 332, 333, 339 och 341 lagda först: fixturen (Mingle, ett
# kontrollprojekt), stopp vid okänd källa, 343 två gånger med självtestet 10/10 och 341:s 15/15, det driftlika provet (en
# natt, provisioneringen, molnet, inga ägarfrågor och ingen köpt plan, taket, sluttiden, hälsans ärende), självtestet mot
# en pågående natt, torrkörningens mönster, mutationer, nattpasset, och återställningen av en använd och en oanvänd
# sandlåda (tests/db/rokprov_343.sh).
if hoppa 343; then :; elif [ -z "$m343" ]; then echo "343 saknas i kedjan" >&2; fail=1
elif [ -z "$m299" ] || [ -z "$m303" ] || [ -z "$m319" ] || [ -z "$m320" ] || [ -z "$m322" ] || [ -z "$m325" ] || [ -z "$m326" ] \
     || [ -z "$m328" ] || [ -z "$m332" ] || [ -z "$m333" ] || [ -z "$m339" ] || [ -z "$m341" ]; then
  echo "299, 303, 319, 320, 322, 325, 326, 328, 332, 333, 339 eller 341 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/rokprov_343.sh" "$DB" "$m299" "$m303" "$m319" "$m320" "$m322" "$m328" "$m325" "$m326" \
       "$REPO/supabase/migrations/330_kallrepo_import_las.sql" "$m332" "$m333" "$m339" "$m341"; then
  echo "prov 343 misslyckades" >&2; fail=1; fi
# 344: registret zeus_fraga_giltighet med text i stället för regprocedure (advisors unsupported_reg_types efter 341). I
# en kastbar kopia med 341: självtesten 5/5 och 15/15, inga reg*-kolumner, 344 två gånger, svepet, torrkörningens
# mönster, mutationer, nattpasset och återställningen till exakt 341:s läge (tests/db/giltighet_344.sh).
if hoppa 344; then :; elif [ -z "$m344" ]; then echo "344 saknas i kedjan" >&2; fail=1
elif [ -z "$m299" ] || [ -z "$m319" ] || [ -z "$m320" ] || [ -z "$m322" ]; then echo "299, 319, 320 eller 322 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/giltighet_344.sh" "$DB" "$m299" "$m319" "$m320" "$m322"; then echo "prov 344 misslyckades" >&2; fail=1; fi
# 347: vaktärenden med belägg stängs av ett svep utan modell (följd av 341, 2026-11-21). I en kastbar kopia av den färdiga
# kedjan, med 299, 319, 320 och 322 lagda först: 347 två gånger med självtestet 9/9 och inga befintliga funktioner
# ändrade, reproduktionen av driftens läge (#811 och migration 312 stängs med belägg; #901, #955, en push och en session
# utan markör står kvar), mutationer, torrkörningens mönster, ett låst ärende, nattpasset, återställningen,
# återställningen igen och 347 igen (tests/db/vaktarenden_347.sh).
if hoppa 347; then :; elif [ -z "$m347" ]; then echo "347 saknas i kedjan" >&2; fail=1
elif [ -z "$m299" ] || [ -z "$m319" ] || [ -z "$m320" ] || [ -z "$m322" ]; then echo "347 kräver 299, 319, 320 och 322 i kedjan" >&2; fail=1
elif ! sh "$DIR/vaktarenden_347.sh" "$DB" "$m299" "$m319" "$m320" "$m322"; then echo "prov 347 misslyckades" >&2; fail=1; fi
# 348: nattprovens fixturer för 335 och 261 (rött i drift 2026-11-21). I en kastbar kopia av den färdiga kedjan med 303,
# 319, 325, 326, 328, 330, 332, 333, 335, 336, 339 och 340: driftens källor, driftens läge (335 del 7-16, 261 del 13 och 269
# röda före 348), stopp vid okänd källa och ändrad ACL, torrkörningens mönster två gånger, 348 två gånger med 335 18/18,
# 261 16/16 och 269 5/5 med och utan driftens läge, mutationer, återställningen, återställningen igen och 348 igen
# (tests/db/nattprov_348.sh).
if hoppa 348; then :; elif [ -z "$m348" ]; then echo "348 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/nattprov_348.sh" "$DB"; then echo "prov 348 misslyckades" >&2; fail=1; fi
# 349: molnets dispatch skickar körningens tidsgräns (timeout_min) till zeus-project-build.yml (uppföljning av #1002). I en
# kastbar kopia av den färdiga kedjan: 188:s källa, stopp vid okänd källa och ändrad ACL, torrkörningens mönster två
# gånger, 349 två gånger med självtestet 5/5, hela vägen genom dispatch med en stubb av net.http_post (projektbygget får
# korning_id och timeout_min, zeus-cloud-run.yml bara korning_id), mutationer, återställningen, återställningen igen och
# 349 igen (tests/db/moln_dispatch_timeout_349.sh).
if hoppa 349; then :; elif [ -z "$m349" ]; then echo "349 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/moln_dispatch_timeout_349.sh" "$DB"; then echo "prov 349 misslyckades" >&2; fail=1; fi
# 350: rökprovets sandlåda (343) utanför baslinjen (rött i drift 2026-11-22: drivaren nekades av 332:s byggplansgrind). På
# en egen driftlik bas i driftens ordning (scripts/isolerat_prov.bas_ordning): driftens fel återskapat, stopp vid okänd
# källa och ändrad ACL, torrkörningens mönster två gånger, 350 två gånger med självtestet 5/5 och inga nya röda bland de
# berörda sviterna, det driftlika provet (natten når molnet, inget underlag och inga frågor, ett vanligt projekt nekas),
# mutationer, nattpasset, återställningen, återställningen igen och 350 igen (tests/db/rokprov_baslinje_350.sh).
if hoppa 350; then :; elif [ -z "$m350" ]; then echo "350 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/rokprov_baslinje_350.sh" "$DB"; then echo "prov 350 misslyckades" >&2; fail=1; fi
# 352: underlag från godkänd idé (ett idéprojekt utan repo och filer fastnade på frågan om ägarfil). På en egen driftlik
# bas i driftens ordning: driftens läge återskapat, stopp vid okänd källa, ACL och kontroll, torrkörningens mönster två
# gånger, 352 två gånger med självtestet 7/7 och inga nya röda bland de berörda sviterna, det driftlika provet (omgången
# ide/kort och analysen, ingen fråga, molnet tar aldrig idéprojektet), mutationer, nattpasset, återställningen (också med
# idéutdrag kvar) och 352 igen (tests/db/underlag_ide_352.sh).
if hoppa 352; then :; elif [ -z "$m352" ]; then echo "352 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/underlag_ide_352.sh" "$DB"; then echo "prov 352 misslyckades" >&2; fail=1; fi
# 353: fler modellfamiljer i skriva (Tobias 2026-11-24). På en egen driftlik bas i driftens ordning: driftens källor och
# skriva, före 353 (225 och 241 röda med mimo i skriva; driftens val och startväg ger röda delar), stopp vid okänd källa,
# ändrad ACL och fel läge i skriva, torrkörningens mönster två gånger, 353 två gånger med självtestet 7/7 och inga nya röda
# i hela självtestkatalogen, mutationer, återställningen, återställningen igen och 353 igen (tests/db/routning_skriva_353.sh).
if hoppa 353; then :; elif [ -z "$m353" ]; then echo "353 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/routning_skriva_353.sh" "$DB"; then echo "prov 353 misslyckades" >&2; fail=1; fi
# 354: Tobias tidigare ja räcker (Mingle stod still på baslinjen trots ägarens ja). På en egen driftlik bas i driftens
# ordning: driftens läge återskapat med ägarens verkliga ja, stopp vid okänd källa och ACL, torrkörningens mönster två
# gånger, 354 två gånger med självtestet 8/8, det driftlika provet (ett nytt försök en gång, ingen ny fråga, nekat
# försök blir ärende hos Claude, Proceed ges inte), mutationer, nattpasset, återställningen och 354 igen
# (tests/db/baslinje_omprov_354.sh).
if hoppa 354; then :; elif [ -z "$m354" ]; then echo "354 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/baslinje_omprov_354.sh" "$DB"; then echo "prov 354 misslyckades" >&2; fail=1; fi
# 355: självtesternas fixturer oberoende av driftens platstak (rött i drift 2026-11-24: 7 av 8 platser upptagna, 350:s
# självtest 2/5 och 352 stoppat av sin installationsvakt). På en egen driftlik bas i driftens ordning utan 352: driftens
# fel med riktiga projekt, stopp vid okänd källa, torrkörningens mönster, 355 två gånger med självtestet 5/5 och 350 5/5,
# riktiga projekt nekas fortfarande (också vid commit), 352 efter 355, mutationer, nattpasset, återställningen och 355
# igen (tests/db/sjalvtest_platstak_355.sh).
if hoppa 355; then :; elif [ -z "$m355" ]; then echo "355 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/sjalvtest_platstak_355.sh" "$DB"; then echo "prov 355 misslyckades" >&2; fail=1; fi
# 356: ett nekat planförslag stannar aldrig tyst (Elpriskollen 24/11: förslaget nekades, uppdraget stod som completed och
# dygnsspärren höll nästa försök ett dygn). På en egen driftlik bas i driftens ordning: driftens läge återskapat, stopp vid
# okänd källa, ACL, hjälpare och trigger, torrkörningens mönster två gånger, 356 två gånger med självtestet 11/11 och inga
# nya röda bland de berörda sviterna, det driftlika provet och Elpriskollens läge (nekat före 356), mutationer,
# nattpasset, återställningen, återställningen igen och 356 igen (tests/db/plan_omforsok_356.sh).
if hoppa 356; then :; elif [ -z "$m356" ]; then echo "356 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/plan_omforsok_356.sh" "$DB"; then echo "prov 356 misslyckades" >&2; fail=1; fi
# 357: fasgrinden utan standardkraven efterfragebevis och milstolpe_satt (Tobias 2026-11-24: ägaren avgör, inte Zeus), Zeus
# höjer själv bara Idé -> Validering och stoppförslagen frågar inte om efterfrågebevis (Tobias 2026-11-25). På en egen driftlik
# bas i driftens ordning (med 352 och 355): driftens grind återskapad, stopp vid okänd källa, torrkörningens mönster, 357 två
# gånger med självtestet 11/11 och 195:s, 262:s, 230:s och 045:s självtester gröna, första svepet rör inte sandlådan, det
# driftlika provet (begäran och Bygge ger en fråga och höjer inget före ägarens ja, köpspärren nekar), väntande stoppförslag
# inaktuella, mutationer, nattpasset, återställningen och 357 igen (tests/db/fasgrind_357.sh).
if hoppa 357; then :; elif [ -z "$m357" ]; then echo "357 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/fasgrind_357.sh" "$DB"; then echo "prov 357 misslyckades" >&2; fail=1; fi
# 358: zeus_drift_dygn billig (CPU 96 % i drift 2026-11-25). På en egen driftlik bas i driftens ordning med driftlika data och
# rader på gränserna: stopp vid okänd källa, torrkörningens mönster, 358 två gånger med självtestet 5/5, samma rader som 218:s
# (tre tidszoner) och samma svar från läsarna, EXPLAIN före och efter, mutationer, nattpasset, återställningen och 358 igen
# (tests/db/drift_dygn_358.sh).
if hoppa 358; then :; elif [ -z "$m358" ]; then echo "358 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/drift_dygn_358.sh" "$DB"; then echo "prov 358 misslyckades" >&2; fail=1; fi
# 361: händelser i koden (Tobias 2026-11-25: "ja händelseloggen"). 361 körs i nummerloopen och dess självtest med de andra;
# här på en egen driftlik bas i driftens ordning: källorna, stopp vid okänd källa och främmande objekt, torrkörningens
# mönster, 361 två gånger med självtestet 8/8 och inget befintligt ändrat, det driftlika provet som de riktiga rollerna
# (13 stängningar på 5 sekunder, push till en annan parts gren, reserven), mutationer av RLS, rättigheter och larmen,
# nattpasset och återställningen, också med händelser kvar (tests/db/kodhandelser_361.sh).
if hoppa 361; then :; elif ! sh "$DIR/kodhandelser_361.sh" "$DB"; then echo "prov 361 misslyckades" >&2; fail=1; fi
# 363: planering och beslut går till den starkaste modellen (Tobias 2026-11-25: "ja enig, kör på detta men glöm inte det
# andra du skall göra"). På en egen driftlik bas i driftens ordning (med 353, 356 och 358): driftens källor, före 363
# (driftens mål, val, startväg och reservbyte ger röda delar), stopp vid okänd källa i var och en av de fjorton, ACL,
# skriva, topp, pris, inställningen, en främmande zeus_kritisk_kvar, spärrfunktion eller trigger, torrkörningens mönster
# två gånger, det driftlika läget före installationen (committade Opus-rader, en pågående Opus-utredning, hög och låg
# prognos, ett kort utan krediter, ägarlås: alla sex självtester gröna, fyra mutationer), 363 två gånger med självtestet
# 17/17 och inga nya röda i hela självtestkatalogen, det driftlika provet (databasens mål är kritiska enligt arbetarens
# regel, en ogiltig inställning ger kvar 0), två samtidiga starter (en Opus), låsordningen, 54 mutationer, nattpasset,
# återställningen, återställningen igen och 363 igen, och ordningen mot 364 åt båda håll (363 före 364 och 364 före 363:
# samma avtryck, 363 17/17 och 364 grön, återställningen ger före-läget med 364) (tests/db/kritisk_planering_363.sh).
if hoppa 363; then :; elif [ -z "$m363" ]; then echo "363 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/kritisk_planering_363.sh" "$DB"; then echo "prov 363 misslyckades" >&2; fail=1; fi
# 364: arbetsfördelaren och självständighetsmåttet (Tobias 2026-11-25: "ja enig, kör på detta men glöm inte det andra du
# skall göra"). På en egen driftlik bas i driftens ordning: källorna före 364, driftens läge (ett [PROJEKT]-uppdrag i
# arbetsytan projekt ligger kvar i kö), stopp vid okänd källa och okänt cron-kommando, torrkörningens mönster, 364 två
# gånger med självtestet 8/8 och inga nya röda, dispatchens cron-jobb med cron.job som i drift, det driftlika provet
# (första svepet avbryter uppdraget och öppnar ärendet hos zeus, familjebytet och det andra misslyckandet), mutationer,
# nattpasset, återställningen och 364 igen (tests/db/arbetsfordelare_364.sh).
if hoppa 364; then :; elif [ -z "$m364" ]; then echo "364 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/arbetsfordelare_364.sh" "$DB"; then echo "prov 364 misslyckades" >&2; fail=1; fi
# 365: rökprovets inlämning binder PR och SHA (Codex PR #1104: 273:s kandidatgrind kräver orderns SHA, som 249:s inlämning
# inte sparade, så rökprovet stod i granskas utan granskare 23-26/11), och ett tekniskt granskningshinder stoppar ordern med
# ett ärende hos codex utan underkänt bygge och utan rättning. På en egen driftlik bas i driftens ordning: driftens läge i
# den riktiga sandlådan, stopp vid okänd källa, ACL, tabell och befintlig funktion, torrkörningens mönster två gånger, 365
# två gånger med självtestet 8/8 och inga nya röda bland de berörda sviterna, det driftlika provet (inlämnad, granskare,
# granskad, natten mergad) och hindret (stoppad, ärende, felkön, natten avslutad med hindret, nästa natt samma ärende), i
# två vanliga projekt i molnets ordning och i omvänd ordning, det negativa provet (andra uppdrag och försök orörda), en
# del som 339 redan har tagit upp (ingen väg till 339:s betalda försök), självtestet med ägarens inställning för
# tillfälliga fel ändrad, mutationer (också de breddande c1 och c2), felblocket, nattpasset, återställningen,
# återställningen igen och 365 igen
# (tests/db/rokprov_inlamning_365.sh).
if hoppa 365; then :; elif [ -z "$m365" ]; then echo "365 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/rokprov_inlamning_365.sh" "$DB"; then echo "prov 365 misslyckades" >&2; fail=1; fi
# 366: ägarens svar om avsikten (Tobias 2026-11-26: "Denna har jag svarat på flera gånger Elpriskollens nio frågor i
# Beslutskön (en rad per fråga)."). På en egen driftlik bas i driftens ordning: 265:s källor, driftens läge (ägarens svar
# 2026-11-25 i ägarens session ger "Inget svar kunde läsas" och frågan ställs igen), stopp vid okänd källa, torrkörningens
# mönster, 366 två gånger (de nio svaren införda ordagrant, den väntande frågan inaktuell, andra gången inget nytt),
# självtestet 10/10 i direkt SQL och i ägarens session, mutationer, nattpassets körning och återställningen
# (tests/db/avsikt_tolka_366.sh).
if hoppa 366; then :; elif [ -z "$m366" ]; then echo "366 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/avsikt_tolka_366.sh" "$DB"; then echo "prov 366 misslyckades" >&2; fail=1; fi
# 367: en stoppad del planeras om (Tobias 2026-11-26: "återigen fastnar zeus", "Ersätt v5, Zeus planerar om (Rekommenderas)").
# På en egen driftlik bas i driftens ordning: källorna före 367, driftens läge lagt före installationen (Polymorphic-läget:
# godkänd plan, del 1 stoppad efter tre underkända, en utredning och ett avfärdat försök, 339:s öppna hinderärende, baslinjen
# godkänd; andra projekt med egna stopp och frågor), stopp vid okänd källa, torrkörningens mönster, 367 två gånger med
# självtestet 8/8 i direkt SQL och i ägarens session och inga nya röda, det driftlika provet (före 367 inget
# planeringsuppdrag, efter exakt ett, andra svepet inget nytt, de andra projekten orörda, förslaget till ägaren och ägarens
# ja), mutationer, nattpasset före och efter, återställningen och 367 igen (tests/db/stoppad_omplanering_367.sh).
if hoppa 367; then :; elif [ -z "$m367" ]; then echo "367 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/stoppad_omplanering_367.sh" "$DB" $m370plus; then echo "prov 367/370–372 misslyckades" >&2; fail=1; fi
# 373: granskarprov i återprovskedjan (ägaren har sagt ja till ett kontrollprov; ersätter den strukna 368). På en egen
# driftlik bas i driftens ordning: 273:s källor före 373, stopp vid okänd källa, driftens form (en anslutning med prov för
# klassa-modellen hos granskarens leverantör), torrkörningens mönster, 373 två gånger med självtestet 9/9, ägarens väg
# (beställningen i ägarens session), mutationer, nattpasset före och efter, återställningen och 373 igen
# (tests/db/granskarprov_373.sh).
if hoppa 373; then :; elif [ -z "$m373" ]; then echo "373 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/granskarprov_373.sh" "$DB"; then echo "prov 373 misslyckades" >&2; fail=1; fi
# 375: roll-loggen (byggplanen C11). På en egen driftlik bas i driftens ordning, med driftens form (Elpriskollen med
# historik, alla platser upptagna) och en tom bas: stopp vid okänd källa, torrkörningens mönster, 375 två gånger med
# självtestet 7/7 och bara 375:s objekt nya, klart när (en byggorder och ett rökprov för Elpriskollen ger raderna utan
# modellanrop, ägarens session läser dem), ett fel i loggen fäller aldrig ändringen, mutationer, nattpasset före och
# efter, återställningen och 375 igen (tests/db/rollogg_375.sh).
if hoppa 375; then :; elif [ -z "$m375" ]; then echo "375 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/rollogg_375.sh" "$DB"; then echo "prov 375 misslyckades" >&2; fail=1; fi
# 376: leveranskvittot (byggplanen C3). I nummerloopen med självtestet 10/10 och återställningsprovet direkt efter 376 (ovan).
# Här, i kastbara kopior av den färdiga kedjan: självtestet, det driftlika provet i Elpriskollens form (ett lyckat
# webbläsarprov utan ny besöksrad ger inte klar), torrkörningens mönster, mutationer och återställningen igen
# (tests/db/leveranskvitto_376.sh).
if hoppa 376; then :; elif ! $Q -d "$DB" -At -c "select to_regprocedure('public.zeus_selftest_leveranskvitto_376()') is not null" | grep -qx t; then
  echo "376 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/leveranskvitto_376.sh" "$DB"; then echo "prov 376 misslyckades" >&2; fail=1; fi
# 377: projektledaren i skuggläge (byggplanen C7). I nummerloopen med självtestet 9/9 och återställningsprovet direkt
# efter 377 (ovan). Här, i kastbara kopior av den färdiga kedjan: självtestet, det driftlika provet i Elpriskollens form,
# facitpunkterna som skuggprov, torrkörningens mönster, mutationer och återställningen igen (tests/db/projektledare_377.sh).
if hoppa 377; then :; elif ! $Q -d "$DB" -At -c "select to_regprocedure('public.zeus_selftest_projektledare_377()') is not null" | grep -qx t; then
  echo "377 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/projektledare_377.sh" "$DB"; then echo "prov 377 misslyckades" >&2; fail=1; fi
# 907: X7 i byggplanen, tre incidenter som nattliga prov i rökprovets sandlåda (343). 907 är inget migrationsnummer (X7
# har ingen migration). På en egen driftlik bas med alla migrationer i repot, varje fall i en kastbar kopia: rätt status,
# en tillåten åtgärd ur facit för skuggläget och att arbetet återupptas när hindret är borta, för en plan godkänd utan
# läst repo (27/11 07:03), ett giltigt modellsvar avvisat av formkontrollen (27/11) och en grön PR utan behörig
# granskare (27/11 23:32 och rökprovet 28/11), med mutationer. Fall 1 står som "väntar på X6", aldrig grönt, medan X6
# inte är klar; därefter är samma fel rött (tests/db/incidentprov_907.sh, tests/db/x7_lage.py).
if hoppa 907; then :; elif ! sh "$DIR/incidentprov_907.sh" "$DB"; then echo "prov 907 (X7) misslyckades" >&2; fail=1; fi
# 384: ett bygge som stoppas av en styrregel om orderns krav planeras om (Tobias 2026-11-30). På en egen driftlik bas i
# driftens ordning (382 sist): stopp vid okänd källa, 384 och en andra installation, ett stopp från före installationen
# som förblir orört, Elpriskollens stopp som får ett nytt bygge utan ägarfråga, ett andra stopp som blir ett ärende, en
# flagga om koden som inte rör ordern, svepet, 382/367/370 gröna efter 384 och återställningen (tests/db/styrstopp_384.sh).
if hoppa 384; then :; elif ! sh "$DIR/styrstopp_384.sh" "$DB"; then echo "prov 384 misslyckades" >&2; fail=1; fi
# 385: ett ägaruppdrag på en mening blir ett idékort utan kundbevis (G0, Tobias 2026-12-01). 385 körs i nummerloopen som
# andra migrationer; slutprovet bygger en egen driftlik bas (382 och 384 sist): stopp vid okänd källa, installation och
# en andra installation, ägarens underlag med tom efterfrågan blir ett idékort med Zeus antagande och hamnar i
# beslutskön, bevakningen och ägarens formulär nekas som förut, gröna sviter förblir gröna och återställningen ger
# före-lägets schema (tests/db/agaruppdrag_385.sh).
if hoppa 385; then :; elif ! sh "$DIR/agaruppdrag_385.sh" "$DB"; then echo "prov 385 misslyckades" >&2; fail=1; fi
# 388: G0, intaget och statusen (Codex G0-simulering 2026-12-01: B13, B15, B10). 388 skjuts upp ur nummerloopen (357
# finns där bara i kastbara kopior); slutprovet bygger en egen driftlik bas (382, 384 och 385 sist): provet fångar G0:s dubblett utan 388, stopp
# utan 385 och vid okänd källa, installation utan skrivna rader och en andra installation, samma innehåll eller samma
# begärande-ID ger samma underlag, ett projektbygge blir klart när den aktiva planens kvitton är klara, Zeus höjer
# Validering -> Bygge själv medan Lansering är en fråga, gröna sviter förblir gröna och återställningen ger före-lägets
# schema (tests/db/g0_388.sh).
if hoppa 388; then :; elif [ -z "$m388" ]; then echo "388 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/g0_388.sh" "$DB"; then echo "prov 388 misslyckades" >&2; fail=1; fi
# 386: en nekad baslinjeanalys görs om med nejets skäl som underlag, högst två gånger, och blir sedan ett ärende hos claude
# (Tobias 2026-12-01). På en egen driftlik bas i driftens ordning (382 och 384 sist): stopp vid okänd källa, 386 och en
# andra installation, pantinsamlingens svar nekat före och sparat efter, omförsöken, ärendet utan ägarfråga, svepet,
# failed, nödstoppet, felskyddet, ett nej från före installationen som förblir orört, de berörda sviterna gröna efter
# 386 och återställningen (tests/db/baslinje_386.sh).
if hoppa 386; then :; elif ! sh "$DIR/baslinje_386.sh" "$DB"; then echo "prov 386 misslyckades" >&2; fail=1; fi
if hoppa 389; then :; elif ! sh "$DIR/rapportgrindar_389.sh" "$DB"; then echo "prov 389 misslyckades" >&2; fail=1; fi
# 395: gränsen för ägarkortet, del 2 (Tobias 2026-12-01 "Bygg hela lösningen nu"): stopp vid okänd källa (eget självtest,
# läst funktion, vakten), installation och en andra installation, 395:s självtest 7/7 och 316:s, 320:s, 272:s, 246:s och
# 317:s självtester gröna efteråt, inga kvarlämnade rader, rättigheter som förut, och återställningen ger före-läget; allt
# i en transaktion som rullas tillbaka (tests/db/agarkort_395.sh).
if hoppa 395; then :; elif ! sh "$DIR/agarkort_395.sh" "$DB"; then echo "prov 395 misslyckades" >&2; fail=1; fi
# 400: G0-kedjan efter idébeslutet (testrapport scenario A 2026-12-03; ägarkravet att olika affärsprojekt inte får
# blockeras). På en egen driftlik bas (382, 384, 385, 386 och 388 sist): stopp vid okänd källa, installation utan skrivna
# rader och en andra installation, sju projekttyper med en väg till klart var, trasig sida, ärendet och ett nytt prov,
# det generiska provet med ärende, 376:s gamla väg, svepet, kapplöpningen och tekniska fel i planeringen, planbudgeten, stoppvaktens
# ärenden, gröna sviter före och efter och återställningen (tests/db/g0_kedja_400.sh).
if hoppa 400; then :; elif [ -z "$m400" ]; then echo "400 saknas i kedjan" >&2; fail=1
elif ! sh "$DIR/g0_kedja_400.sh" "$DB"; then echo "prov 400 misslyckades" >&2; fail=1; fi
# 399: G0-körning 2 (2026-12-02). På en egen driftlik bas som 386:s (382, 384 och 386 sist): stopp vid okänd källa, driftens
# läge före 399 (Opus i reconcile stänger ute Sonnet), installation och en andra installation, självtestet 5/5 (också som service_role), syskonet
# släppt och modellen själv spärrad, varje gräns, ärendet för reconcile äldre än en timme, två projekt parallellt där det
# ena faller tekniskt och det andra går vidare, takt och tak för omförsöken, gröna sviter och återställningen
# (tests/db/avstamning_399.sh).
if hoppa 399; then :; elif ! sh "$DIR/avstamning_399.sh" "$DB"; then echo "prov 399 misslyckades" >&2; fail=1; fi
# 390: verkställ nästa handling per projekt och följ upp kvitton och hinder i en kastbar kopia.
if hoppa 390; then :; elif ! sh "$DIR/projektledare_verkstall_390.sh" "$DB"; then echo "prov 390 misslyckades" >&2; fail=1; fi
if hoppa 392; then :; elif ! sh "$DIR/projektslut_verifierare_392.sh" "$DB"; then echo "prov 392 misslyckades" >&2; fail=1; fi
# 401: projektpulsen och tjänsteregistret per projekt (scenario C). På en egen driftlik bas: installation, självtest 7/7,
# en andra installation stoppas, beteendet 29/29 (en samlad fråga med belopp och val, negationer och planförslag ger
# inga frågor, ärenden per orsak utan flod, pausade projekt ger inga ärenden, projektbundna nycklar, avstämningens knapp
# och tak, lease och Vault för Vercel-miljön, stängning, negationsfiltret, frågans text), kvoten 3/3 (25 stillastående
# projekt) och den automatiska kopplingen 10/10, gröna sviter förblir gröna
# och återställningen ger före-lägets schema (tests/db/projektpuls_401.sh).
if hoppa 401; then :; elif ! sh "$DIR/projektpuls_401.sh" "$DB"; then echo "prov 401 misslyckades" >&2; fail=1; fi
# 403: tekniska kort i ägarens beslutskö stängs av svepet och små osäkra modellkostnader stäms av utan fråga. På en egen
# driftlik bas (382, 384, 386, 400 och 401 sist): stopp vid okänd källa, installation utan ändrade rader, självtestet 6/6,
# beteendet (mergat PR-kort stängs men öppen PR på samma head står kvar; utredningskort med löst orsak stängs men
# kvarstående står kvar; 0,18 kr avstäms utan fråga men 10 kr blir fråga), gröna sviter och återställningen
# (tests/db/tekniska_kort_403.sh).
if hoppa 403; then :; elif ! sh "$DIR/tekniska_kort_403.sh" "$DB"; then echo "prov 403 misslyckades" >&2; fail=1; fi
# 404: spärren mot tekniska frågor i ägarens kö (Tobias 2026-12-03). På en egen driftlik bas med 403: installation,
# självtest 7/7, en andra installation stoppas, beteendet 13/13 (ett affärsprefix syns i kön, ett tekniskt prefix syns
# inte men får ett ärende utan dubblett, ett okänt prefix väntar i kön och ger ett ärende, vattenbyggets tre korttyper
# syns i kön, 253:s affärsbeslut och undantagen, svepet med lost_av och vyn), gröna sviter förblir gröna och återställningen ger före-lägets schema
# (tests/db/agarko_404.sh).
if hoppa 404; then :; elif ! sh "$DIR/agarko_404.sh" "$DB"; then echo "prov 404 misslyckades" >&2; fail=1; fi
# 407: borttagningen av vakterna som bara öppnar ärenden och fasgrinden (Tobias 2026-12-04, "kör borttagning 1–4"). På
# en egen driftlik bas med 404–410 i drift och driftens cron-jobb i en cron.job som i pg_cron: installation, självtest 9/9, 37 jobb
# blir 35, kontrollen överst stoppar utan att ändra något, beteendet 11/11 (fasgrinden och vakterna nås inte från
# pg_cron, reservationerna och beslutskön som förut, nödstoppet, 262:s prov 17), gröna sviter förblir gröna, självtestet
# lämnar inga rader och återställningen ger före-lägets schema och jobb (tests/db/borttagning_407.sh).
if hoppa 407; then :; elif ! sh "$DIR/borttagning_407.sh" "$DB"; then echo "prov 407 misslyckades" >&2; fail=1; fi
if hoppa 383; then :; elif ! sh "$DIR/installationsordning_383.sh" "$DB"; then echo "prov 383 misslyckades" >&2; fail=1; fi
# 408: ett ägarkort per projekt (Tobias 2026-12-04, "kör borttagning 1–4"). På en egen driftlik bas med 404:
# installation, självtest 5/5 utan kvarlämnade rader, en andra installation stoppas, beteendet 16/16 (vattenbyggets väg
# utan kort till ägaren, plan över budget, nej, ny målgrupp, ägarsteg, avsikt som väntar, tekniskt kort, falskt ja,
# plan före Proceed och före Adjust, Adjust → v2 → Proceed, ramen),
# gröna sviter förblir gröna och återställningen ger före-lägets schema (tests/db/agarkort_408.sh).
if hoppa 408; then :; elif ! sh "$DIR/agarkort_408.sh" "$DB"; then echo "prov 408 misslyckades" >&2; fail=1; fi
# 405: databasen startar provisioneringen för ett nytt projekt vars infrastruktur väntar (Tobias 2026-12-04). På en egen
# driftlik bas med 404: installation, självtest 9/9, en andra installation stoppas, beteendet 11/11 (tom kö, vattenbygget
# väljs som av zeus_projekt_infra_ta, start med orsak infra_405, strypning, ordning, nödstopp, tak med ett ärende,
# rättigheter), gröna sviter förblir gröna, självtestet lämnar inga rader och återställningen ger före-lägets schema
# (tests/db/infra_start_405.sh).
if hoppa 405; then :; elif ! sh "$DIR/infra_start_405.sh" "$DB"; then echo "prov 405 misslyckades" >&2; fail=1; fi
# 409: ett tekniskt planstopp stannar hos Zeus, och ett kvotstopp är inget nekat planförslag (#1334 punkt 1–2). På en egen
# driftlik bas med 405: självtestet 4/4 utan rader, beteendet 13/13 (vattenstoppet, ärendet hos zeus, omtaget efter
# dygnsskiftet, behörig reserv, nekat format, policy/otillgänglig/429/verifierare, taket, ägarreserverat, nekat omtag,
# upprepat kvotstopp, pausat projekt, i rad, kännetecken), gröna sviter
# förblir gröna och återställningen ger före-lägets schema (tests/db/planstopp_409.sh).
if hoppa 409; then :; elif ! sh "$DIR/planstopp_409.sh" "$DB"; then echo "prov 409 misslyckades" >&2; fail=1; fi
# 410: projektledaren (390) före första planen, ägargrinden per åtgärdsklass, produktbevis före lansering och hinder med
# ägare, nästa försök och klart-kriterium (vd-provet 2026-12-04, #1334). På en egen driftlik bas med 405, 408 och 409:
# självtestet 5/5 utan rader, beteendet 23/23 (Pant, Vatten, Elpris, plankort, start, kortets svar, taktlarm, V1→V2,
# annan plan), gröna sviter förblir gröna, återställningen ger före-lägets schema och tio mutationer fälls
# (tests/db/projektledare_fore_plan_410.sh).
if hoppa 410; then :; elif ! sh "$DIR/projektledare_fore_plan_410.sh" "$DB"; then echo "prov 410 misslyckades" >&2; fail=1; fi
# 418: ägaren spärrar en godkänd byggplan och häver spärren (Pant, Tobias 2026-12-05). På en egen driftlik bas med 408,
# 409 och 410: självtestet 5/5 utan rader, beteendet 19/19 (molnets urval, orderkön, nästa order och starten hoppar
# över en spärrad plan, bara ägaren spärrar och häver, planeringen lägger en ny plan), gröna sviter förblir gröna,
# återställningen vägrar med en spärrad plan och ger annars före-lägets schema, och tre mutationer fälls
# (tests/db/plan_sparr_418.sh).
if hoppa 418; then :; elif ! sh "$DIR/plan_sparr_418.sh" "$DB"; then echo "prov 418 misslyckades" >&2; fail=1; fi
# 411: en byggorder utan granskare räknar inte fram granskarkandidaterna (zeus_granskare_valbar svarar false direkt för
# null). Självtestet 6/6 utan rader, beteendet 3/3, gröna sviter förblir gröna, återställningen ger före-lägets schema och
# en mutation utan null-vägen fälls (tests/db/granskarval_411.sh).
if hoppa 411; then :; elif ! sh "$DIR/granskarval_411.sh" "$DB"; then echo "prov 411 misslyckades" >&2; fail=1; fi
# 420: en sanning för ägarens tal (Tobias 2026-12-06, fas 1). På en egen driftlik bas (382–418 i driftens ordning, som
# 418:s): självtestet 5/5 utan rader,
# beteendet 7/7 (bara ägaren, väntande beslut med en klassning, felkön som count(*), pulsen 1970 som okänd, två tak med
# var sitt namn, station och fas, en ogiltig tid fäller inte källan), återställningen ger före-lägets schema och fem
# mutationer fälls
# (tests/db/agarlage_420.sh).
if hoppa 420; then :; elif ! sh "$DIR/agarlage_420.sh" "$DB"; then echo "prov 420 misslyckades" >&2; fail=1; fi
# 415: QA-rollen (C13) och rollernas väg till Växeln. På en egen driftlik bas med 410: självtestet 6/6 utan rader,
# beteendet 13/13 (väckning ur klart kvitto, godkänt, underkänt med ärende, nekat med alla orsaker och högst två försök,
# taket med projektledarens anrop, nödstopp, rättigheter, isolering, qa.automatisk), gröna sviter förblir gröna,
# återställningen ger före-lägets schema och sex mutationer fälls (tests/db/qa_415.sh).
if hoppa 415; then :; elif ! sh "$DIR/qa_415.sh" "$DB"; then echo "prov 415 misslyckades" >&2; fail=1; fi
# 412: en avstämd modellanslutning går vidare till kontrollprov från pulsen (eget cron-jobb, 403:s svep orört).
# Självtestet 5/5 utan rader, beteendet 3/3, gröna sviter förblir gröna, återställningen ger före-lägets schema och 403:s
# svep utan 412 fälls (tests/db/avstamd_anslutning_412.sh).
if hoppa 412; then :; elif ! sh "$DIR/avstamd_anslutning_412.sh" "$DB"; then echo "prov 412 misslyckades" >&2; fail=1; fi
# 419: ett byggs uppdrag i felkön körs om när filerna som det blockerade försöket saknade finns på projektrepots main
# i en annan revision än den försöket läste (Tobias 2026-12-06; granskningen på PR #1387). På en egen driftlik bas med
# 408–412, 407 och 418: självtestet 6/6 utan rader, beteendet 29/29 (kandidater och rättigheter, kravet bara för en
# startad körning, okänt hinder och krav från före omstarten körs aldrig om, en rättning under bygget körs om, två
# orelaterade commits förbrukar inte taket, nödstopp, nattfönstret, plan, order, månadstak, orderns och cellens budget,
# kanvas, paus, pågående körning och CI-fel ger ingen omkörning, taket två), gröna sviter förblir gröna, återställningen
# ger före-lägets schema och tretton mutationer fälls (tests/db/felko_omkorning_419.sh).
if hoppa 419; then :; elif ! sh "$DIR/felko_omkorning_419.sh" "$DB"; then echo "prov 419 misslyckades" >&2; fail=1; fi
# 416: rådslaget (C12). På en egen driftlik bas med 410 och 415: självtestet 6/6 utan rader, beteendet 14/14, gröna
# sviter förblir gröna, återställningen ger före-lägets schema och sju mutationer fälls (tests/db/radslag_416.sh).
if hoppa 416; then :; elif ! sh "$DIR/radslag_416.sh" "$DB"; then echo "prov 416 misslyckades" >&2; fail=1; fi
# 417: supporten (testpersoner). På en egen driftlik bas med 410, 415 och 416: självtestet 6/6 utan rader, beteendet
# 14/14, gröna sviter förblir gröna, återställningen ger före-lägets schema och nio mutationer fälls (tests/db/support_417.sh).
if hoppa 417; then :; elif ! sh "$DIR/support_417.sh" "$DB"; then echo "prov 417 misslyckades" >&2; fail=1; fi
# 421: en oenighet i rådslaget utanför affärsfrågorna går till projekt-vd. På en egen driftlik bas med 410, 415, 416 och
# 417: självtestet 3/3 utan rader, beteendet 8/8, gröna sviter förblir gröna, återställningen ger före-lägets schema och
# fyra mutationer fälls (tests/db/radslag_teknik_421.sh).
if hoppa 421; then :; elif ! sh "$DIR/radslag_teknik_421.sh" "$DB"; then echo "prov 421 misslyckades" >&2; fail=1; fi
# 424: ett tekniskt byggstopp som inte löses av en omkörning leder till omplanering (ägaren 2026-12-07). På en egen
# driftlik bas med 418 och 419: självtestet 6/6 utan rader, beteendet 13/13 (byggarens stopp stoppar ordern med skälet
# och tar uppdraget ur felkön, 367 lägger ett planeringsuppdrag med skälet i målet, 419:s krav, CI-fel och en spärrad
# plan rörs inte, engångsdelen, ett fel i hanteringen stoppar aldrig statusen, stoppvaktens ärende och utredningsfrågan
# stängs, stoppvakten kör svepet, ett skäl med en annan felklass fångas, dygnsspärren släpps en gång per stopphändelse),
# gröna sviter förblir gröna, återställningen ger före-lägets schema och nio mutationer fälls (tests/db/tekniskt_stopp_424.sh).
if hoppa 424; then :; elif ! sh "$DIR/tekniskt_stopp_424.sh" "$DB"; then echo "prov 424 misslyckades" >&2; fail=1; fi
# 427: omplaneringen efter byggarens stopp (424) fungerar för projekt med baslinje, och 339 frågar aldrig ägaren om
# byggarens stopp (Vatten och pantinsamlingen 2026-12-07). På en egen driftlik bas med 419 och 424: självtestet 6/6 utan
# rader, beteendet 8/8 (svepet planerar om två projekt med baslinje, med och utan 356:s 409-stycke, och ett utan; blocket
# före 367:s stycke och baslinjens krav sist; ingen slinga; ett tekniskt fel ger ett ärende, aldrig en fråga), engångsdelen
# (driftens två frågor inaktuella, en annan orörd, nästa svep planerar om), gröna sviter förblir gröna, återställningen ger
# före-lägets schema och sex mutationer fälls (tests/db/omplanering_baslinje_427.sh).
if hoppa 427; then :; elif ! sh "$DIR/omplanering_baslinje_427.sh" "$DB"; then echo "prov 427 misslyckades" >&2; fail=1; fi
# 428: dygnstaket för Opus i skriva delat i byggplanernas pott (kritisk.bygg_kr_per_dygn, 500 kr) och looparnas
# (kritisk.kr_per_dygn, 30 kr) (Tobias 2026-12-07). På en egen driftlik bas med 363: självtestet 5/5 och 363:s 17/17,
# inga gröna sviter blir röda, återställningen ger före-lägets schema och 363:s källor, och fyra mutationer fälls
# (tests/db/kritisk_pottar_428.sh).
if hoppa 428; then :; elif ! sh "$DIR/kritisk_pottar_428.sh" "$DB"; then echo "prov 428 misslyckades" >&2; fail=1; fi

# 423: supportens bugg till verifierad rättning. På en egen driftlik bas med 410, 415, 416 och 417: självtestet 5/5 utan
# rader, beteendet 13/13, gröna sviter förblir gröna, återställningen ger före-lägets schema och nio mutationer fälls
# (tests/db/support_rattning_423.sh).
if hoppa 423; then :; elif ! sh "$DIR/support_rattning_423.sh" "$DB"; then echo "prov 423 misslyckades" >&2; fail=1; fi
# 439: ett nekat planförslag i en [KRITISK] planering får ett nytt försök inom 356:s tak, fast toppklassens familj nekades
# (pantinsamlingen 2026-12-08). På samma driftlika bas som 409:s slutprov, med 409: självtestet 4/4 utan rader, en andra
# installation stoppas, beteendet 5/5 (samma familj ger omförsök via omforsok_356 med orsaken i målet, inget färskt val
# krävs, utan [KRITISK] eller med en familj utanför toppen som förut, taket, inget ägarreserverat), gröna sviter förblir
# gröna och återställningen ger före-lägets schema (tests/db/kritisk_omforsok_439.sh).
if hoppa 439; then :; elif ! sh "$DIR/kritisk_omforsok_439.sh" "$DB"; then echo "prov 439 misslyckades" >&2; fail=1; fi
# 437: flödesprov mot den publicerade adressen bakom spärren; 7/7, inga gröna sviter blir röda, återställningen ger
# före-lägets schema (tests/db/flodesprov_437.sh).
if hoppa 437; then :; elif ! sh "$DIR/flodesprov_437.sh" "$DB"; then echo "prov 437 misslyckades" >&2; fail=1; fi

# 426: en plan som bara läggs om av tekniska skäl godkänns av Zeus själv inom samma mål, krav och budget, och tekniska
# utredningar går till projektledaren (ägaren 2026-12-07). På en egen driftlik bas med 419 och 424: självtestet 6/6 utan
# rader, beteendet 18/18 (Zeus godkänner genom 189:s väg; kostnad, gapsteg, tappade krav, gammal del utan gapsteg, värd,
# kanal, sökväg, ägarens riktning och kedjetaket går till ägaren; utredningen till projektledaren och som teknisk reserv
# till Claude, aldrig till ägaren utom för nyckel och saldo), gröna sviter förblir gröna, återställningen ger
# före-lägets schema och tretton mutationer fälls (tests/db/teknisk_omplanering_426.sh).
if hoppa 426; then :; elif ! sh "$DIR/teknisk_omplanering_426.sh" "$DB"; then echo "prov 426 misslyckades" >&2; fail=1; fi
# 430: rolluppdrag i klassen granska (QA, rådslaget, supportchefen) får en behörig modell i kandidatgrinden. På en egen
# driftlik bas med 410, 415, 416 och 417: självtestet 4/4 utan rader, beteendet 10/10, gröna sviter förblir gröna,
# återställningen ger före-lägets schema, fyra mutationer och basen utan 430 fälls (tests/db/granska_roller_430.sh).
if hoppa 430; then :; elif ! sh "$DIR/granska_roller_430.sh" "$DB"; then echo "prov 430 misslyckades" >&2; fail=1; fi
# 425: projektledaren förstår sin roll, väcks av stopp, felkö och tystnad och agerar på tekniska åtgärder inom mandatet
# (ägaren 2026-12-07). På en egen driftlik bas (382–418 som 420:s med 411, 412 och 407 före 418, och 420, 415, 419, 416, 421, 417 som i drift):
# självtestet 8/8 utan rader, beteendet 14/14 (väckning genom 390:s svep, rollen i instruktionen, lagg_om_plan genom 367
# före och efter 424, starta_om_korning en gång, fraga_agaren och brytaren av ger skugga, nödstopp och dygnstak, minnet),
# gröna sviter förblir gröna, återställningen ger före-lägets schema, åtta mutationer fälls, och samma prov med 424
# installerat först när 424:s SQL finns (driftordning 424, 425) (tests/db/projektledare_agerar_425.sh).
if hoppa 425; then :; elif ! sh "$DIR/projektledare_agerar_425.sh" "$DB"; then echo "prov 425 misslyckades" >&2; fail=1; fi
# 434: självdiagnos vid stillestånd (Tobias 2026-12-08 "Godkänner 1-4"). På en egen driftlik bas som 425:s, med 424 och
# 425 som i drift: självtestet 7/7 utan rader, beteendet 17/17 (diagnosen för väntan på en part, kvot, kallhinder, alla
# delar beställda, okänd orsak och nödstopp; svepets episoder, info-ärendet i projektledarens mål, väntan till midnatt,
# inga dubbletter, veckosiffran, slut vid rörelse, vakten och brytaren), gröna sviter förblir gröna, återställningen ger
# före-lägets schema och tio mutationer fälls (tests/db/stillestand_434.sh).
if hoppa 434; then :; elif ! sh "$DIR/stillestand_434.sh" "$DB"; then echo "prov 434 misslyckades" >&2; fail=1; fi
# 440: projektledaren ser om ett tidigare beslut blev utfört (Elpriskollen 2026-12-09: en omkörning nekades i
# nattfönstret och nästa beslut trodde att den var förbrukad), och en omkörning som nattfönstret nekade prövas igen 03:46.
# På 434:s driftlika bas med 424 och 425 som i drift: självtestet 5/5 utan rader, beteendet 9/9 (prov 1, 2, 4, 8 och 9 faller
# utan 440), gröna sviter förblir gröna, återställningen ger före-lägets schema och nio mutationer fälls både vid
# installationen och av beteendet (tests/db/beslut_utfall_440.sh).
if hoppa 440; then :; elif ! sh "$DIR/beslut_utfall_440.sh" "$DB"; then echo "prov 440 misslyckades" >&2; fail=1; fi
# 444: klassprovet för förslagspanelen. På 416:s driftlika bas med 415: självtestet 6/6 utan rader, gröna sviter förblir
# gröna, återställningen ger före-lägets schema och sex mutationer fälls (tests/db/forslagsprov_444.sh).
if hoppa 444; then :; elif ! sh "$DIR/forslagsprov_444.sh" "$DB"; then echo "prov 444 misslyckades" >&2; fail=1; fi
# 449: klassprovet väljer granska bara för en godkänd modell, annars skriva. På samma bas med 415 och 444: självtestet 3/3
# och 444:s 6/6 utan rader, gröna sviter förblir gröna, återställningen ger 444:s källor och tre mutationer fälls
# (tests/db/forslagsprov_449.sh).
if hoppa 449; then :; elif ! sh "$DIR/forslagsprov_449.sh" "$DB"; then echo "prov 449 misslyckades" >&2; fail=1; fi
# 450: förslagspanelen i skuggläge. På samma bas med 415, 431, 444 och 449: självtestet 6/6 utan rader, gröna sviter
# förblir gröna, återställningen ger före-lägets schema och sex mutationer fälls (tests/db/forslagspanel_450.sh).
if hoppa 450; then :; elif ! sh "$DIR/forslagspanel_450.sh" "$DB"; then echo "prov 450 misslyckades" >&2; fail=1; fi
# 452: rolltexterna säger vad mekanismen gör (H5). På 433:s driftlika bas med 433: självtestet 5/5 utan rader, gröna
# sviter förblir gröna, återställningen ger före-lägets schema, en okänd källa stoppar före allt och fyra mutationer
# fälls (tests/db/rolltexter_452.sh).
if hoppa 452; then :; elif ! sh "$DIR/rolltexter_452.sh" "$DB"; then echo "prov 452 misslyckades" >&2; fail=1; fi
# 453: månadsabonnemang i Stripe. På driftlik bas med 089:s källa: självtestet 4/4 utan rader, en oväntad källa stoppar,
# gröna sviter förblir gröna, återställningen ger före-lägets schema och fyra mutationer fälls (tests/db/stripe_abonnemang_453.sh).
if hoppa 453; then :; elif ! sh "$DIR/stripe_abonnemang_453.sh" "$DB"; then echo "prov 453 misslyckades" >&2; fail=1; fi
# 457: första abonnemangsmånadens återbetalning och tvist. På 453:s driftlika bas med 453 installerad: Tobias tre testfall
# (självtestet 4/4 utan rader), en oväntad källa stoppar, gröna sviter förblir gröna, återställningen ger 453-lägets schema
# och fem mutationer fälls (tests/db/stripe_forsta_manad_457.sh).
if hoppa 457; then :; elif ! sh "$DIR/stripe_forsta_manad_457.sh" "$DB"; then echo "prov 457 misslyckades" >&2; fail=1; fi
# 455: ägarläget inom API:ts tidsgräns (cron-loggen läses en gång för alla jobb, hälsan en gång per anrop). På 420:s
# driftlika bas med syntetiska cron-körningar: självtestet 3/3 och 420:s 5/5 utan rader, ägarläget och hälsan svarar
# likadant före och efter, 420:s beteende 7/7, återställningen ger 420-lägets schema och tre mutationer fälls
# (tests/db/agarlage_tid_455.sh).
if hoppa 455; then :; elif ! sh "$DIR/agarlage_tid_455.sh" "$DB"; then echo "prov 455 misslyckades" >&2; fail=1; fi
# 433: produktförslaget före nästa plan och förslagets ja i stället för 408:s plan-ja (Tobias 2026-12-08). På en egen
# driftlik bas med 415, 424, 426 och 431 i driftordningen: självtestet 7/7 utan rader, beteendet 20/20 (förslag före
# plan, ändra och nej, kraven i planeringens mål, Zeus godkänner en plan som följer förslaget, saknat krav, kostnad,
# baslinje, värd och kanal till ägaren, omplanering lämnas till 426, 408:s plan-ja nekas i fasen men inte med spärren av,
# rökprovet, svepet, notisen), gröna sviter förblir gröna med spärren av och på, återställningen ger före-lägets schema
# och tolv mutationer fälls
# (tests/db/produktforslag_433.sh).
if hoppa 433; then :; elif ! sh "$DIR/produktforslag_433.sh" "$DB"; then echo "prov 433 misslyckades" >&2; fail=1; fi
# 487: syntetiska trafik- och betalningsrader; inga externa anrop.
if hoppa 487; then :; elif ! sh "$DIR/kommersiell_rapport_487.sh" "$DB"; then echo "prov 487 misslyckades" >&2; fail=1; fi
# 488: isolerad global budget, capability, unknown retention och exakt återställning.
if hoppa 488; then :; elif ! sh "$DIR/extern_provbudget_488.sh" "$DB"; then echo "prov 488 misslyckades" >&2; fail=1; fi
# 490: separat månadspott, samma globala liggare, ingen automatisk förnyelse.
if hoppa 490; then :; elif ! sh "$DIR/extern_manadsbudget_490.sh" "$DB"; then echo "prov 490 misslyckades" >&2; fail=1; fi
# Delning: varje slutprov i SLUTPROV ska ha ett block ovan, och delen redovisar vad den körde.
for slut_p in $SLUTPROV; do
  case " $slutsedda " in *" ${slut_p%%:*} "*) ;; *) echo "slutprov ${slut_p%%:*} står i SLUTPROV men har inget block i selftest.sh" >&2; fail=1 ;; esac
done
echo "selftest.sh: del $DEL körde slutproven:$slutkorda ($(printf '%s\n' $slutkorda | grep -c .) av $(printf '%s\n' $SLUTPROV | grep -c .))"
exit $fail
