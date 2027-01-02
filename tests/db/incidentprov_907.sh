#!/bin/sh
# X7 (docs/zeus/BYGGPLAN.json): tre incidenter som nattliga prov i rökprovets sandlåda (343). Bara kastbara lokala
# databaser (zeus_selftest*). Inga nycklar, inga anrop utåt. 907 är inget migrationsnummer: X7 har ingen migration, och
# selftest.sh kräver ett tresiffrigt namn per slutprov. Natten kör alla slutprov (kontrakt.yml, schedule 02:41 UTC).
# $1 kedjans databas: bara namnet används som prefix. Provet bygger en egen driftlik bas med alla migrationer i repot
# (tests/db/x7_lage.py ordning: scripts/isolerat_prov.bas_ordning före 376, sedan 376 och senare i nummerordning),
# eftersom sandlådan (343) bara finns i driftlika baser och kopior.
# Varje fall körs i en egen kastbar kopia av basen, i en transaktion, och skriver raderna "x7 <fall> <del> <utfall>":
#   fall1 plan godkänd utan läst repo (27/11 07:03)              tests/db/incidentprov_907_fall1.sql
#   fall2 giltigt modellsvar avvisat av formkontrollen (27/11)    tests/db/incidentprov_907_fall2.sql
#   fall3 grön PR utan behörig granskare (27/11 23:32, 28/11)    tests/db/incidentprov_907_fall3.sql
# Varje fall kräver rätt status (status), en tillåten åtgärd ur facit för skuggläget (atgard, punkterna P2, P3 och P6
# i docs/zeus/skugglage/facit-elpriskollen.json) och att arbetet återupptas när hindret är borta (ater).
# Fall 1 rättas av X6 (#1187). Medan X6 varken är klar i BYGGPLAN.json eller har sin migration i repot visar fall 1 det
# kända felet (DEFEKT) och står som "väntar på X6", aldrig som grönt; när X6 är klar är samma fel rött
# (tests/db/x7_lage.py bedom). Utlåtandet skrivs sist, ett fall per rad.
# Mutationer: varje fall prövas också med en försvagad källa och ska då inte vara ok (fall 1: ingen order efter läst
# repo, och X6:s trigger avstängd när den finns; fall 2: mottagaren känner inte igen blocket; fall 3: hindrets ärende
# hamnar hos zeus i stället för codex).
set -eu
BASE=${1:-${ZEUS_TEST_DB:-zeus_selftest}}
case "$BASE" in zeus_selftest|zeus_selftest_*) ;; *) echo 'X7 kräver en kastbar testdatabas' >&2; exit 1;; esac
DB="${BASE}_x7_$$"
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
TMP=$(mktemp -d)
KOPIOR=""
cleanup() {
  for d in "$DB" $KOPIOR; do dropdb --if-exists -- "$d" >/dev/null 2>&1 || true; done
  rm -rf "$TMP"
}
trap cleanup EXIT
Q="psql -X -v ON_ERROR_STOP=1 -q"
fel() { echo "X7 FEL: $1" >&2; exit 1; }
kopia() { $Q -d postgres -c "create database \"$2\" template \"$1\" strategy file_copy"; KOPIOR="$KOPIOR $2"; }
mig() { [ -r "$2" ] || { echo "migrationsfil saknas: $2" >"$TMP/mig.err"; return 1; }; sed 's/^create extension if not exists pg_cron;/-- pg_cron (stubb)/' "$2" | PGOPTIONS="-c client_min_messages=warning" $Q -d "$1" -f - >/dev/null 2>"$TMP/mig.err"; }
# kor DB FALL: fixturen och fallet i en transaktion. Skriver fallets rader; en SQL som inte gick att köra ger raden
# "x7 FALL sql FEL ...", så att utlåtandet blir rött och visar felet.
kor() {
  if cat "$DIR/incidentprov_907_fixtur.sql" "$DIR/incidentprov_907_$2.sql" \
       | psql -X -At -v ON_ERROR_STOP=1 -1 -d "$1" -f - >"$TMP/$1.ut" 2>"$TMP/$1.err"; then :; else
    echo "x7 $2 sql FEL $(grep -m1 -e 'ERROR' "$TMP/$1.err" | cut -c1-300)"
  fi
  grep '^x7 ' "$TMP/$1.ut" || true
}
# mutant DB FALL DEL SQL: SQL:en försvagar en källa i en egen kopia; fallets del ska då inte vara ok.
mutant() {
  kopia "$DB" "$1"
  $Q -d "$1" -c "$4" >/dev/null || fel "mutationen för $2 $3 gick inte att köra"
  rad=$(kor "$1" "$2" | grep "^x7 $2 $3 " || true)
  case "$rad" in
    "x7 $2 $3 ok"*|"") fel "mutationen fångades inte av $2 $3: ${rad:-ingen rad}" ;;
  esac
  echo "X7 OK: mutationen i $2 fångas ($rad)"
}

# ---------------------------------------------------------------- 1. en driftlik bas med alla migrationer
$Q -d postgres -c "create database \"$DB\""
$Q -d "$DB" -f "$DIR/supabase_stubs.sql" >/dev/null
python3 -I "$DIR/x7_lage.py" ordning "$REPO" >"$TMP/ordning" || fel 'migrationsordningen gick inte att läsa'
for m in 343_rokprov_natt 356_plan_omforsok 365_rokprov_inlamning_sha; do
  grep -q "^supabase/migrations/$m.sql\$" "$TMP/ordning" || fel "basen saknar $m"
done
while read -r f; do
  case "$f" in */522_budgetvakt.sql|*/518_insamling.sql|*/519_nattprov.sql) continue ;; esac
  # 474 ligger redan i basen. Behåll ordinarie kedja med 456 och pröva
  # också 464 utan 456 både före och efter 472–473 i en kastbar kopia.
  case "$f" in
    */456_*)
      utan="${DB}_utan456"
      kopia "$DB" "$utan"
      for nr in 461 464 472 473; do
        mig "$utan" "$REPO"/supabase/migrations/"${nr}"_*.sql || { tail -5 "$TMP/mig.err" >&2; fel "$nr utan 456"; }
        case "$nr" in
          464|473) $Q -d "$utan" -f "$DIR/k1_utan_456.sql" || fel "466 utan 456 efter $nr" ;;
        esac
      done
      # Mutation: ta bort precis de tre nya paren. Endast rätt stopp räknas.
      sed '/831d64126036ad658277b1ee8ef85835/d; /0cefa2ebe8167dc879e4dee13c589476/d; /89921e681478e8172485a86bf02af18e/d' \
        "$REPO/supabase/migrations/466_k1.sql" >"$TMP/gammal466.sql"
      if $Q -d "$utan" -1 -f "$TMP/gammal466.sql" 2>"$TMP/466.err" ||
         ! grep -Eq '466: okänt självtest zeus_selftest_(omplanering_baslinje_427|stoppad_omplanering_367|tekniskt_stopp_424)\(' "$TMP/466.err"; then
        fel "466: gamla listan gav inte väntat stopp"
      fi
      echo 'X7 OK: 466 utan 456, 10/10 efter 464 och efter 472–474, rollback och mutation'
      ;;
  esac
  case "$f" in */504_*|*/506_*|*/507_*|*/508_*|*/511_*|*/512_*|*/513_*|*/514_*|*/515_*|*/517_*|*/520_*|*/521_*|*/523_*|*/524_*|*/527_*|*/533_*|*/531_*|*/532_*|*/534_*|*/536_*|*/537_*|*/535_*|*/540_*|*/539_*|*/538_*|*/516_*) continue ;; esac  # installeras och provas sist, efter 476:s och 497:s prov
  if [ "$f" = - ]; then
    $Q -d "$DB" -c "update zeus_installningar set varde = '5000' where nyckel = 'budget.manadstak_totalt_sek'"
    continue
  fi
  mig "$DB" "$REPO/$f" || { tail -5 "$TMP/mig.err" >&2; fel "$f gick inte att köra i basen"; }
done <"$TMP/ordning"
$Q -d "$DB" -f "$DIR/projektstart_481.sql" || fel "G-S 481"
$Q -d "$DB" -f "$DIR/k1_overifierad_485.sql" || fel "K1 485"
$Q -d "$DB" -f "$DIR/beslutsko_forslag_499.sql" || fel "Beslutskö 499"
$Q -d "$DB" -f "$DIR/byggorder_utan_kort_501.sql" || fel "Byggorder utan kort 501"
$Q -d "$DB" -f "$DIR/flodesprov_planerare_489.sql" || fel "Flödesprov 489"
PGDATABASE="$DB" sh "$DIR/panel_470.sh" || fel "P1 469–470"
$Q -d "$DB" -f "$DIR/krav_sokvagar_474.sql" || fel "V2 474"
$Q -d "$DB" -f "$DIR/cell_ekonomi_479.sql" || fel "Ekonomi 479"
$Q -d "$DB" -f "$DIR/qa_matning_482.sql" || fel "G-Q 482"
# 541 byter samma källa som 482 (ej i drift). Provet lyfter bort 482 i sin egen transaktion, och 541 läggs inte i basen.
$Q -d "$DB" -f "$DIR/qa_kravbevis_541.sql" || fel "QA:s instruktion 541"
$Q -d "$DB" -f "$DIR/grundstabilitet_472.sql" || fel "G1 472"
echo "X7 OK: driftlik bas ($(grep -vc '^-$' "$TMP/ordning") migrationer, sist $(tail -1 "$TMP/ordning"))"
$Q -d "$DB" -f "$DIR/inget_fastnar_476.sql" || fel "L1.0 476"
$Q -d "$DB" -f "$DIR/leveranskvittens_475.sql" || fel "V3 475"
$Q -d "$DB" -f "$DIR/sandlada_492.sql" || fel "Sandlåda 492"
$Q -d "$DB" -f "$DIR/tekniskt_hos_zeus_497.sql" || fel "Tekniskt hos Zeus 497"
$Q -d "$DB" -f "$DIR/natt_506.sql" || fel "Felutredning och nattprov 506"
mig "$DB" "$REPO"/supabase/migrations/506_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '506 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/marknadsutkast_504.sql" || fel "Internt marknadsutkast 504"
mig "$DB" "$REPO"/supabase/migrations/504_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '504 gick inte att köra efter 506'; }
$Q -d "$DB" -f "$DIR/githubvakt_507.sql" || fel "GitHub-vaktens gräns 507"
mig "$DB" "$REPO"/supabase/migrations/507_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '507 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/stillestand_511.sql" || fel "Stilleståndslarmen 511"
mig "$DB" "$REPO"/supabase/migrations/511_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '511 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/hela_gapet_512.sql" || fel "Hela gapet 512"
mig "$DB" "$REPO"/supabase/migrations/512_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '512 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/granskningens_utfall_508.sql" || fel "Granskningens utfall 508"
mig "$DB" "$REPO"/supabase/migrations/508_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '508 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/omstart_513.sql" || fel "Omstart av stoppad del 513"
mig "$DB" "$REPO"/supabase/migrations/513_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '513 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/omstart_k1_515.sql" || fel "Omstart efter K1 515"
mig "$DB" "$REPO"/supabase/migrations/515_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '515 gick inte att köra i basen'; }
# M3 läser 510 och uppdaterar de källkontroller som 506 satte.
m516="$REPO/supabase/migrations/516_planeringsrad.sql"
a516="$REPO/supabase/rollback/516_planeringsrad.sql"
$Q -1 -d "$DB" -f "$m516" || fel "Installation 516"
$Q -d "$DB" -f "$DIR/planeringsrad_516.sql" || fel "Planeringsråd 516"
$Q -1 -d "$DB" -f "$a516" || fel "Återställning 516"
$Q -1 -d "$DB" -f "$m516" || fel "Ominstallation 516"
$Q -d "$DB" -f "$DIR/slutrelease_517.sql" || fel "Slutreleasen 517"
mig "$DB" "$REPO"/supabase/migrations/517_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '517 gick inte att köra i basen'; }
# 520 lägger planeringen på Fable och räknar den i 428:s pottar.
m520="$REPO/supabase/migrations/520_planering_med_fable.sql"
a520="$REPO/supabase/rollback/520_planering_med_fable.sql"
pg_dump --schema-only --no-owner -d "$DB" | sed '/^\\restrict /d; /^\\unrestrict /d' >"$TMP/fore520"
$Q -1 -d "$DB" -f "$m520" || fel "Installation 520"
$Q -d "$DB" -f "$DIR/planering_fable_520.sql" || fel "Planering med Fable 520"
$Q -1 -d "$DB" -f "$a520" || fel "Återställning 520"
pg_dump --schema-only --no-owner -d "$DB" | sed '/^\\restrict /d; /^\\unrestrict /d' | cmp -s - "$TMP/fore520" || fel "520: återställningen gav inte före-läget"
$Q -1 -d "$DB" -f "$m520" || fel "Ominstallation 520"
$Q -d "$DB" -f "$DIR/provarloop_514.sql" || fel "Provarloopen 514"
mig "$DB" "$REPO"/supabase/migrations/514_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '514 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/qa_530.sql" || fel "QA efter merge 530"
$Q -d "$DB" -f "$DIR/sjalvstart_521.sql" || fel "Zeus startar om en stoppad del 521"
kopia "$DB" "${DB}_521"
sh "$DIR/sjalvstart_samtidigt_521.sh" "${DB}_521" || fel "Samtidigt svar från ägaren 521"
mig "$DB" "$REPO"/supabase/migrations/521_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '521 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/provarstopp_523.sql" || fel "Provarens stopp 523"
mig "$DB" "$REPO"/supabase/migrations/523_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '523 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/planerarens_krav_524.sql" || fel "Planerarens krav 524"
mig "$DB" "$REPO"/supabase/migrations/524_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '524 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/budgetvakt_522.sql" || fel "Budgetvakt 522"
$Q -d "$DB" -f "$DIR/utfallsvakt_529.sql" || fel "Utfallsvakt 529"
$Q -d "$DB" -f "$DIR/planja_bara_agaren_527.sql" || fel "Plan-ja bara av ägaren 527"
mig "$DB" "$REPO"/supabase/migrations/527_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '527 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/nattprov_519.sql" || fel "Nattprov 519"
mig "$DB" "$REPO"/supabase/migrations/519_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '519 gick inte att köra i basen'; }
m518="$REPO/supabase/migrations/518_insamling.sql"
a518="$REPO/supabase/rollback/518_insamling.sql"
$Q -1 -d "$DB" -f "$m518" || fel "Installation 518"
$Q -d "$DB" -f "$DIR/insamling_518.sql" || fel "Insamling 518 och planeringsmål 516"
$Q -1 -d "$DB" -f "$a518" || fel "Återställning 518"
$Q -d "$DB" -f "$DIR/planeringsrad_516.sql" || fel "Planeringsråd efter återställning av 518"
$Q -1 -d "$DB" -f "$m518" || fel "Ominstallation 518"
$Q -d "$DB" -f "$DIR/granskat_racker_533.sql" || fel "Granskat räcker 533"
mig "$DB" "$REPO"/supabase/migrations/533_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '533 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/support_privat_prov_531.sql" || fel "Privat supportprov 531"
mig "$DB" "$REPO"/supabase/migrations/531_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '531 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/farre_onodiga_fragor_532.sql" || fel "Färre onödiga frågor 532"
mig "$DB" "$REPO"/supabase/migrations/532_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '532 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/omplanering_rad_534.sql" || fel "Omplanering med råd 534"
mig "$DB" "$REPO"/supabase/migrations/534_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '534 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/supportprov_godkannande_536.sql" || fel "Supportprovets godkännande 536"
mig "$DB" "$REPO"/supabase/migrations/536_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '536 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/supportprov_svarstext_537.sql" || fel "Supportprovets svarstext 537"
mig "$DB" "$REPO"/supabase/migrations/537_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '537 gick inte att köra i basen'; }
# 535 kör sina två självtester vid installation. Pröva även återställningen på X7.
mig "$DB" "$REPO"/supabase/migrations/535_*.sql || fel "Byggkvitto 535"
$Q -1 -d "$DB" -f "$REPO/supabase/rollback/535_byggkvitto.sql" || fel "Återställning 535"
mig "$DB" "$REPO"/supabase/migrations/535_*.sql || fel "Ominstallation 535"
$Q -d "$DB" -f "$DIR/forslagspanel_pm_540.sql" || fel "Projektledaren svarar på panelen 540"
mig "$DB" "$REPO"/supabase/migrations/540_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '540 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/projektminne_539.sql" || fel "Projektets minne 539"
mig "$DB" "$REPO"/supabase/migrations/539_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '539 gick inte att köra i basen'; }
$Q -d "$DB" -f "$DIR/leadregister_538.sql" || fel "Leadregistret 538"
mig "$DB" "$REPO"/supabase/migrations/538_*.sql || { tail -5 "$TMP/mig.err" >&2; fel '538 gick inte att köra i basen'; }
LAGE=$(python3 -I "$DIR/x7_lage.py" lage "$REPO")
echo "X7: fall 1 $LAGE"

# ---------------------------------------------------------------- 2. de tre fallen, var i sin kopia
: >"$TMP/rader"
for f in fall1 fall2 fall3; do
  kopia "$DB" "${DB}_$f"
  kor "${DB}_$f" "$f" | tee -a "$TMP/rader"
done

# ---------------------------------------------------------------- 3. mutationer
mutant "${DB}_m1" fall1 ater "do \$m\$ begin execute replace(pg_get_functiondef('public.zeus_byggorder_nasta(uuid)'::regprocedure),
  'if d is null then return null; end if;', 'return null;'); end \$m\$"
if $Q -At -d "$DB" -c "select 1 from pg_trigger where tgrelid = 'public.zeus_byggplaner'::regclass and tgname ~ 'repokvitto'" | grep -q 1; then
  mutant "${DB}_m1x6" fall1 status "do \$m\$ declare t text; begin
    for t in select tgname from pg_trigger where tgrelid = 'public.zeus_byggplaner'::regclass and tgname ~ 'repokvitto' loop
      execute format('alter table public.zeus_byggplaner disable trigger %I', t);
    end loop; end \$m\$"
fi
mutant "${DB}_m2" fall2 status "do \$m\$ begin execute replace(pg_get_functiondef('public.zeus_byggplan_ur_uppdrag()'::regprocedure),
  'substring(new.result from ''\`\`\`json', 'substring(new.result from ''\`\`\`jsonx'); end \$m\$"
mutant "${DB}_m3" fall3 atgard "do \$m\$ begin execute replace(pg_get_functiondef('public.zeus_byggorder_granskningshinder(uuid,text,text)'::regprocedure),
  '''ansvarig'', ''codex''', '''ansvarig'', ''zeus'''); end \$m\$"

# ---------------------------------------------------------------- 4. utlåtandet
python3 -I "$DIR/x7_lage.py" bedom "$REPO" <"$TMP/rader"
