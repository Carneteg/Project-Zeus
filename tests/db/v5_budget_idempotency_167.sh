#!/bin/sh
# Verklig tvåsessions- och settlementregression för migration 167.
# Körs sist i tests/db/selftest.sh mot den isolerade CI-databasen.
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
OWNER='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
SERVICE='{"role":"service_role"}'
GH_REPO='Carneteg/Project-Zeus'
GH_WORKFLOW='.github/workflows/zeus-build-live.yml'
GH_REF='refs/heads/main'
GH_SHA='1111111111111111111111111111111111111111'
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FINNS=$($Q -c "select to_regprocedure('zeus_v5_dispatch_reservera(text,uuid,text,text,text,text,numeric,integer,text,text,timestamptz)') is not null")
if [ "$FINNS" = f ]; then
  echo "v5 samtidighet 167: migrationen saknas; provet hoppas över"
  exit 0
fi

fail=0

# Gott om rådplatser för markör-CAS och de senare integrationskedjorna.
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
update zeus_installningar set varde = '20'::jsonb where nyckel = 'rad.per_dygn';
update zeus_workspaces set monthly_budget_sek = 500 where slug = 'zeus';
update zeus_installningar set varde = '500'::jsonb
 where nyckel = 'budget.manadstak_totalt_sek';
SQL

markor_start() {
  if $Q >/dev/null 2>"$TMP/markor.$1.err" <<SQL
begin;
select set_config('request.jwt.claims', '$OWNER', true);
select zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990201', 'Samtidighet v5',
  'Samtidighetsprov: exakt en order och ett råd för samma markör.',
  'zeus-digital-product-storefront');
select pg_sleep($2);
commit;
SQL
  then echo ok; else echo nej; fi
}

markor_start a 2 >"$TMP/markor.a" &
sleep 0.5
markor_start b 0 >"$TMP/markor.b" &
wait
MCOUNT=$($Q -c "select count(*) from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990201'")
OCOUNT=$($Q -c "select count(*) from zeus_bestallningar b join zeus_v5_piloter p on p.bestallning_id=b.id where p.markor='ZEUS_CLOUD_AUTH_V5_20990201'")
RCOUNT=$($Q -c "select count(*) from zeus_rad r join zeus_v5_piloter p on p.rad_id=r.id where p.markor='ZEUS_CLOUD_AUTH_V5_20990201'")
if [ "$(cat "$TMP/markor.a")$(cat "$TMP/markor.b")" = "okok" ] && [ "$MCOUNT|$OCOUNT|$RCOUNT" = "1|1|1" ]; then
  echo "v5 samtidighet 167: markör-CAS gav exakt en pilot/order/råd: ok"
else
  echo "v5 samtidighet 167: markör-CAS fel ($(cat "$TMP/markor.a")/$(cat "$TMP/markor.b"), $MCOUNT/$OCOUNT/$RCOUNT)"
  cat "$TMP"/markor.*.err 2>/dev/null || true
  fail=1
fi

# Gemensamt dygnstak: manuell start tävlar med den verkliga idévägen.
WS=$($Q -c "select id from zeus_workspaces where slug='zeus'")
FORE=$($Q -c "select count(*) from zeus_rad where workspace_id='$WS' and (created_at at time zone 'Europe/Stockholm')::date=(now() at time zone 'Europe/Stockholm')::date")
TAK=$((FORE + 1))
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
update zeus_installningar set varde = to_jsonb($TAK) where nyckel = 'rad.per_dygn';
select set_config('zeus.ide_fn', '1', false);
insert into zeus_ideer (id, workspace_id, titel, kort, kalla)
values ('16700000-0000-4000-8000-000000000001', '$WS', 'Samtidig v5-idé',
        '{"problem":"Ett problem","malgrupp":"En grupp","efterfragan":[{"belagg":"Belägg","kalla":"Prov","url":"https://example.com"}],"konkurrenter":"Två","intaktsmodell":"Engångsköp","kostnad":"Låg","risker":"Få","stoppvillkor":"Ingen försäljning"}',
        'tobias');
SQL

rad_manual() {
  if $Q >/dev/null 2>"$TMP/rad.manual.err" <<SQL
begin;
select set_config('request.jwt.claims', '$OWNER', true);
select zeus_rad_starta('Samtidighetsprov av rådets globala dygnstak.', array['zeus-digital-product-storefront']);
select pg_sleep(2);
commit;
SQL
  then echo ok; else echo nej; fi
}
rad_ide() {
  if $Q >/dev/null 2>"$TMP/rad.ide.err" <<SQL
begin;
select set_config('request.jwt.claims', '$OWNER', true);
select zeus_ide_rad_starta('16700000-0000-4000-8000-000000000001', null);
commit;
SQL
  then echo ok; else echo nej; fi
}
rad_manual >"$TMP/rad.a" &
sleep 0.5
rad_ide >"$TMP/rad.b" &
wait
EFTER=$($Q -c "select count(*) from zeus_rad where workspace_id='$WS' and (created_at at time zone 'Europe/Stockholm')::date=(now() at time zone 'Europe/Stockholm')::date")
if [ "$(cat "$TMP/rad.a")$(cat "$TMP/rad.b")" = "oknej" ] && [ "$EFTER" -eq "$TAK" ] && grep -q 'rad.per_dygn' "$TMP/rad.ide.err"; then
  echo "v5 samtidighet 167: zeus_rad_starta och zeus_ide_rad_starta delade låst dygnstak: ok"
else
  echo "v5 samtidighet 167: dygnstaket fel ($(cat "$TMP/rad.a")/$(cat "$TMP/rad.b"), $FORE->$EFTER, tak $TAK)"
  cat "$TMP"/rad.*.err 2>/dev/null || true
  fail=1
fi

# Återställ bara den isolerade testdatabasens fixturetak innan nästa kedja.
$Q >/dev/null <<SQL
update zeus_installningar set varde = '20'::jsonb where nyckel = 'rad.per_dygn';
SQL

# Godkänd kedja och två samtidiga dispatchreservationer: exakt en ny nonce.
$Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990202')" >/dev/null
DISPATCH_PRICE_AT=$($Q -c "select now()")
dispatch() {
  $Q 2>"$TMP/dispatch.$1.err" <<SQL | grep -E '^(true|false)\|[0-9a-f-]{36}$'
begin;
select set_config('request.jwt.claims', '$SERVICE', true);
select (x->>'ny') || '|' || (x->>'dispatch_nonce')
from (select zeus_v5_dispatch_reservera('ZEUS_CLOUD_AUTH_V5_20990202',
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('c',64),
  '$DISPATCH_PRICE_AT'::timestamptz) x) q;
select pg_sleep($2);
commit;
SQL
}
dispatch a 2 >"$TMP/dispatch.a" &
sleep 0.5
dispatch b 0 >"$TMP/dispatch.b" &
wait
NY=$(cat "$TMP/dispatch.a" "$TMP/dispatch.b" | cut -d'|' -f1 | grep -c '^true$' || true)
N1=$(cut -d'|' -f2 "$TMP/dispatch.a")
N2=$(cut -d'|' -f2 "$TMP/dispatch.b")
if [ "$NY" = 1 ] && [ "$N1" = "$N2" ]; then
  echo "v5 samtidighet 167: dispatch-CAS gav exakt ett ny=true och samma nonce: ok"
else
  echo "v5 samtidighet 167: dispatch-CAS fel ($(cat "$TMP/dispatch.a") / $(cat "$TMP/dispatch.b"))"
  cat "$TMP"/dispatch.*.err 2>/dev/null || true
  fail=1
fi
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_bind('ZEUS_CLOUD_AUTH_V5_20990202', '$N1',
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 91670002, 1);
SQL

# Färskt pris -> reservation -> verklig växellogg -> känd kostnad -> grönt
# terminalt previewbevis -> frisläppt reservation.
TASK=$($Q -c "select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
update zeus_model_prices set kontrollerad_den=(now() at time zone 'Europe/Stockholm')::date
 where provider='anthropic' and model='claude-haiku-5-5';
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990202', '$TASK', 'bygge',
  'v5:167:known:1', 'anthropic', 'claude-haiku-5-5', 1.0000);
SQL
$Q >"$TMP/log-known.out" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
   exekverare, idempotency_key, max_tokens,
   styrkontrakt_version, styrkontrakt_sha256)
values ('$WS', '$TASK', 'koda-liten', 'anthropic', 'claude-haiku-5-5', 1,
        'reserverad', 1.0000, 'selftest-167', 'v5:167:known:1', 1000,
        (select styrkontrakt_version from agent_tasks where id='$TASK'),
        (select styrkontrakt_sha256 from agent_tasks where id='$TASK'))
returning id;
SQL
LOG=$(tail -n 1 "$TMP/log-known.out")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
update zeus_vaxel_log set status='klar', kostnad_sek=0.8000, tokens_in=10, tokens_out=10 where id='$LOG';
insert into agent_workers (id, name, enabled) values ('16700000-0000-4000-8000-000000000002', 'zeus-cloud-v5-selftest', true);
select set_config('zeus.moln_bygge_fn', '1', false);
insert into zeus_moln_bygglagen
  (task_id, steg, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt,
   agent_worker, utgar_at)
values ('$TASK', 'parkerad', repeat('a',64), '$GH_SHA', repeat('c',40), 91670002, 1,
        '16700000-0000-4000-8000-000000000002', now()+interval '1 hour');
update zeus_moln_bygglagen set steg='publicerar', publicerar_worker=agent_worker, publicerar_at=now()
 where task_id='$TASK' and github_run_id=91670002;
update zeus_moln_bygglagen set steg='pushar', test_ok=true,
 test_resultat=jsonb_build_object('schema',1,'ok',true,'commit',repeat('c',40),'antal',1,'misslyckade',0,'hoppade',0,'forvantade_fel',0,'fel_tester','[]'::jsonb),
 mal_ref='zeus/b-selftest-v5-167', pushar_at=now()
 where task_id='$TASK' and github_run_id=91670002;
update zeus_moln_bygglagen set steg='publicerad',
 kvitto=jsonb_build_object('commit',repeat('c',40),'ref','zeus/b-selftest-v5-167'), klar_at=now()
 where task_id='$TASK' and github_run_id=91670002;
select set_config('zeus.moln_bygge_fn', '', false);
SQL

# Runnerkostnaden hör till avstämningsmånaden, inte pilotens skapandemånad.
# Backdateringen sker bara i den isolerade CI-databasen och går förbi den
# oföränderliga produktionsgrinden med Postgres replikeringsläge.
RUNNER_MONTH_BEFORE=$($Q -c "select zeus_manad_kostnad('$WS')")
$Q >/dev/null <<SQL
set session_replication_role = replica;
update zeus_v5_piloter
   set skapad_at = date_trunc('month', now()) - interval '1 day'
 where markor = 'ZEUS_CLOUD_AUTH_V5_20990202';
set session_replication_role = origin;
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990202', 'klar', 0.5000);
SQL
KNOWN=$($Q -c "select lage||'|'||reservationslage||'|'||runner_faktisk_sek||'|'||(runner_avstamd_at is not null) from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'")
MONTH_OK=$($Q -c "select skapad_at < date_trunc('month', now()) and runner_avstamd_at >= date_trunc('month', now()) and zeus_manad_kostnad('$WS') - $RUNNER_MONTH_BEFORE = 0.5000 from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'")
if [ "$KNOWN" = "klar|frislappt|0.5000|true" ] && [ "$MONTH_OK" = "t" ]; then
  echo "v5 integration 167: färskt pris, faktisk settlement och verifierad preview frisläppte känd kedja i avstämningsmånaden: ok"
else
  echo "v5 integration 167: känd slutavräkning gav $KNOWN (månadstest $MONTH_OK)"
  fail=1
fi

# Identisk terminal replay är läs-idempotent; motstridigt sent kvitto nekas.
REPLAY=$($Q -c "select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990202', 'klar', 0.5000)->>'duplicate'")
if [ "$REPLAY" != "true" ]; then
  echo "v5 integration 167: identisk slutavräkningsreplay var inte idempotent ($REPLAY)"
  fail=1
elif $Q >/dev/null 2>"$TMP/final-late-unknown.err" -c \
  "select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990202', 'okand_kostnad', null)"; then
  echo "v5 integration 167: sent okänt kvitto återöppnade en frisläppt pilot"
  fail=1
elif ! grep -q 'redan slutavräknad' "$TMP/final-late-unknown.err"; then
  echo "v5 integration 167: sent okänt kvitto nekades av fel orsak"
  cat "$TMP/final-late-unknown.err"
  fail=1
elif [ "$($Q -c "select lage||'|'||reservationslage||'|'||runner_faktisk_sek from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'")" = "klar|frislappt|0.5000" ]; then
  echo "v5 integration 167: identisk replay var idempotent och sent okänt kvitto nekades: ok"
else
  echo "v5 integration 167: terminalt tillstånd ändrades efter nekad replay"
  fail=1
fi

# Verklig kostnad över den enskilda reservationen bokförs men gör kedjan
# fail-closed och behåller hela 39,80-reservationen.
$Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990203')" >/dev/null
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_reservera('ZEUS_CLOUD_AUTH_V5_20990203',
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('d',64), now());
select zeus_v5_dispatch_bind('ZEUS_CLOUD_AUTH_V5_20990203',
  (select dispatch_nonce from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'),
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 91670003, 1);
SQL
TASK2=$($Q -c "select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990203', '$TASK2', 'bygge',
  'v5:167:over:1', 'anthropic', 'claude-haiku-5-5', 1.0000);
SQL
$Q >"$TMP/log-over.out" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
   exekverare, idempotency_key, max_tokens,
   styrkontrakt_version, styrkontrakt_sha256)
values ('$WS', '$TASK2', 'koda-liten', 'anthropic', 'claude-haiku-5-5', 1,
        'reserverad', 1.0000, 'selftest-167', 'v5:167:over:1', 1000,
        (select styrkontrakt_version from agent_tasks where id='$TASK2'),
        (select styrkontrakt_sha256 from agent_tasks where id='$TASK2'))
returning id;
SQL
LOG2=$(tail -n 1 "$TMP/log-over.out")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
update zeus_vaxel_log set status='klar', kostnad_sek=2.0000, tokens_in=10, tokens_out=10 where id='$LOG2';
SQL
OVER=$($Q -c "select lage||'|'||reservationslage||'|'||zeus_budget_reserverat() from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'")
if echo "$OVER" | grep -q '^okand_kostnad|okand_kostnad|'; then
  echo "v5 integration 167: actual över reservation bokfördes men kedjan spärrades med reservation kvar: ok"
else
  echo "v5 integration 167: actual över reservation gav $OVER"
  fail=1
fi

# En okänd faktisk effekt stänger kedjan omedelbart även när den bevarade
# reservationen ligger under steg- och kedjetak. Nästa betalsteg måste nekas.
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
select zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990204', 'Okänd kostnad v5',
  'Integrationsprov: ett osäkert rådsanrop ska stänga hela kedjan omedelbart.',
  'zeus-digital-product-storefront');
SQL
TASK3=$($Q -c "select t.id from agent_tasks t join zeus_v5_piloter p on p.rad_id=t.rad_id where p.markor='ZEUS_CLOUD_AUTH_V5_20990204' and t.rad_roll='expert'")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990204', '$TASK3', 'rad',
  'v5:167:unknown:1', 'anthropic', 'claude-haiku-5-5', 1.0000);
SQL
$Q >"$TMP/log-unknown.out" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
   exekverare, idempotency_key, max_tokens,
   styrkontrakt_version, styrkontrakt_sha256)
values ('$WS', '$TASK3', 'granska', 'anthropic', 'claude-haiku-5-5', 1,
        'reserverad', 1.0000, 'selftest-167', 'v5:167:unknown:1', 1000,
        (select styrkontrakt_version from agent_tasks where id='$TASK3'),
        (select styrkontrakt_sha256 from agent_tasks where id='$TASK3'))
returning id;
SQL
LOG3=$(tail -n 1 "$TMP/log-unknown.out")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
update zeus_vaxel_log set status='osaker', fel='provider_outcome_unknown' where id='$LOG3';
SQL
UNKNOWN=$($Q -c "select lage||'|'||reservationslage from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990204'")
if [ "$UNKNOWN" != "okand_kostnad|okand_kostnad" ]; then
  echo "v5 integration 167: osaker under tak stängde inte kedjan ($UNKNOWN)"
  fail=1
elif $Q >/dev/null 2>"$TMP/osaker-next.err" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990204', '$TASK3', 'rad',
  'v5:167:unknown:2', 'anthropic', 'claude-haiku-5-5', 1.0000);
SQL
then
  echo "v5 integration 167: kedjan accepterade ett nytt betalsteg efter osaker"
  fail=1
elif grep -q 'stängd reservation' "$TMP/osaker-next.err"; then
  echo "v5 integration 167: osaker under tak stängde kedjan och nästa betalsteg: ok"
else
  echo "v5 integration 167: nästa betalsteg nekades av fel orsak"
  cat "$TMP/osaker-next.err"
  fail=1
fi

# Runnerutfall över reservationen blir sticky okänd kostnad. Ett senare lägre
# belopp får aldrig kunna återöppna den kända frisläppningsvägen.
$Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990205')" >/dev/null
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_reservera('ZEUS_CLOUD_AUTH_V5_20990205',
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990205'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('e',64), now());
select zeus_v5_dispatch_bind('ZEUS_CLOUD_AUTH_V5_20990205',
  (select dispatch_nonce from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990205'),
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990205'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 91670005, 1);
SQL
RUNNER_OVER_MONTH_BEFORE=$($Q -c "select zeus_manad_kostnad('$WS')")
RUNNER_OVER_RESERVED_BEFORE=$($Q -c "select zeus_budget_reserverat()")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990205', 'klar', 8.0000);
SQL
RUNNER_OVER=$($Q -c "select lage||'|'||reservationslage||'|'||runner_faktisk_sek||'|'||(runner_avstamd_at is not null) from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990205'")
RUNNER_OVER_ACCOUNTED=$($Q -c "select zeus_manad_kostnad('$WS') - $RUNNER_OVER_MONTH_BEFORE = 8.0000 and zeus_budget_reserverat() = $RUNNER_OVER_RESERVED_BEFORE")
if [ "$RUNNER_OVER" != "okand_kostnad|okand_kostnad|8.0000|true" ] || [ "$RUNNER_OVER_ACCOUNTED" != "t" ]; then
  echo "v5 integration 167: runner över reservation blev inte sticky okänd ($RUNNER_OVER)"
  fail=1
elif $Q >/dev/null 2>"$TMP/runner-lower-retry.err" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990205', 'klar', 0.5000);
SQL
then
  echo "v5 integration 167: lägre runner-retry frisläppte en okänd kedja"
  fail=1
elif grep -q 'får inte frisläppas' "$TMP/runner-lower-retry.err"; then
  echo "v5 integration 167: runner över reservation bokfördes, blev sticky och lägre retry nekades: ok"
else
  echo "v5 integration 167: lägre runner-retry nekades av fel orsak"
  cat "$TMP/runner-lower-retry.err"
  fail=1
fi

# Saknat, icke-finit och negativt runnerutfall är okänd effekt: kedjan blir
# sticky men något påhittat belopp eller avstämningstid får inte lagras.
invalid_runner_case() {
  SUFFIX=$1
  VALUE=$2
  RUN_ID=$3
  LABEL=$4
  MARKER="ZEUS_CLOUD_AUTH_V5_209902$SUFFIX"
  $Q -c "select zeus_v5_test_godkand_pilot('$MARKER')" >/dev/null
  $Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_reservera('$MARKER',
  (select bygg_task_id from zeus_v5_piloter where markor='$MARKER'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('f',64), now());
select zeus_v5_dispatch_bind('$MARKER',
  (select dispatch_nonce from zeus_v5_piloter where markor='$MARKER'),
  (select bygg_task_id from zeus_v5_piloter where markor='$MARKER'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', $RUN_ID, 1);
select zeus_v5_pilot_slutfor('$MARKER', 'klar', $VALUE);
SQL
  INVALID_STATE=$($Q -c "select lage||'|'||reservationslage||'|'||(runner_faktisk_sek is null)||'|'||(runner_avstamd_at is null) from zeus_v5_piloter where markor='$MARKER'")
  if [ "$INVALID_STATE" != "okand_kostnad|okand_kostnad|true|true" ]; then
    echo "v5 integration 167: ogiltig runner $LABEL lagrades eller blev inte sticky ($INVALID_STATE)"
    fail=1
  elif $Q >/dev/null 2>"$TMP/runner-invalid-$LABEL.err" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('$MARKER', 'klar', 0.5000);
SQL
  then
    echo "v5 integration 167: lägre retry frisläppte ogiltig runner $LABEL"
    fail=1
  elif ! grep -q 'får inte frisläppas' "$TMP/runner-invalid-$LABEL.err"; then
    echo "v5 integration 167: retry efter ogiltig runner $LABEL nekades av fel orsak"
    cat "$TMP/runner-invalid-$LABEL.err"
    fail=1
  fi
}

invalid_runner_case 06 null 91670006 null
invalid_runner_case 07 "'NaN'::numeric" 91670007 nan
invalid_runner_case 08 "'Infinity'::numeric" 91670008 infinity
invalid_runner_case 09 "-1.0000" 91670009 negativ
echo "v5 integration 167: null, NaN, Infinity och negativ runner blev sticky utan lagrat belopp: ok"

# Obunden numeric ska även kunna bokföra ett extremt men ändligt belopp utan
# overflow/rollback till aktiv kedja. Hela provet rullas tillbaka först efter
# assertionerna så att det extrema beloppet inte förgiftar senare DB-sviter.
if $Q >/dev/null 2>"$TMP/runner-extreme.err" <<SQL
begin;
select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990210');
select set_config('request.jwt.claims', '$SERVICE', true);
select zeus_v5_dispatch_reservera('ZEUS_CLOUD_AUTH_V5_20990210',
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990210'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('0',64), now());
select zeus_v5_dispatch_bind('ZEUS_CLOUD_AUTH_V5_20990210',
  (select dispatch_nonce from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990210'),
  (select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990210'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 91670010, 1);
create temporary table zeus_v5_extreme_before on commit drop as
select zeus_manad_kostnad('$WS') manad, zeus_budget_reserverat() reserverat;
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990210', 'klar', 100000000.0000);
do \$extreme\$
declare
  v_ok boolean;
begin
  select p.lage='okand_kostnad'
         and p.reservationslage='okand_kostnad'
         and p.runner_faktisk_sek=100000000.0000
         and p.runner_avstamd_at is not null
         and public.zeus_manad_kostnad('$WS')-b.manad=100000000.0000
         and public.zeus_budget_reserverat()=b.reserverat
    into v_ok
    from public.zeus_v5_piloter p cross join zeus_v5_extreme_before b
    where p.markor='ZEUS_CLOUD_AUTH_V5_20990210';
  if not coalesce(v_ok, false) then
    raise exception 'extrem ändlig runnerkostnad bokfördes inte sticky och fullständigt';
  end if;
  begin
    perform public.zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990210', 'klar', 0.5000);
    raise exception 'lägre retry frisläppte extrem runnerkostnad';
  exception when others then
    if sqlerrm = 'lägre retry frisläppte extrem runnerkostnad'
       or sqlerrm not like '%får inte frisläppas%' then
      raise;
    end if;
  end;
end \$extreme\$;
rollback;
SQL
then
  echo "v5 integration 167: extrem ändlig runnerkostnad bokfördes fullt, blev sticky och lägre retry nekades: ok"
else
  echo "v5 integration 167: isolerat extremprov misslyckades"
  cat "$TMP/runner-extreme.err"
  fail=1
fi

# Installationsgrinden provas mot båda ledgerformaten som förekommer i drift:
# Supabase CLI:s nummer/namn-par och Management API/MCP:s tidsstämplade version.
if $Q >/dev/null 2>"$TMP/ledger-format.err" <<SQL
begin;
create schema if not exists supabase_migrations;
create table supabase_migrations.schema_migrations (version text primary key, name text not null);
insert into supabase_migrations.schema_migrations(version, name) values
  ('163', 'zeus_styrkontrakt'), ('164', 'vaxel_osaker_alla_klasser'),
  ('165', 'moln_exakt_filpolicy'), ('166', 'kain_unknown_cost_null');
select public.zeus_v5_installationskrav();
rollback;

begin;
create schema if not exists supabase_migrations;
create table supabase_migrations.schema_migrations (version text primary key, name text not null);
insert into supabase_migrations.schema_migrations(version, name) values
  ('20261026000163', '163_zeus_styrkontrakt'),
  ('20261026000164', '164_vaxel_osaker_alla_klasser'),
  ('20261026000165', '165_moln_exakt_filpolicy'),
  ('20261026000166', '166_kain_unknown_cost_null');
select public.zeus_v5_installationskrav();
rollback;
SQL
then
  echo "v5 integration 167: CLI- och Management API/MCP-ledger godkändes: ok"
else
  echo "v5 integration 167: ledgerformatprovet misslyckades"
  cat "$TMP/ledger-format.err"
  fail=1
fi

# Installationskravet får inte godta ett index som bara har rätt namn och
# predikat. Prova isolerat både fel nyckel och avsaknad av UNIQUE.
if $Q >/dev/null 2>"$TMP/index-contract.err" <<SQL
begin;
drop index public.zeus_vaxel_log_idempotency;
create unique index zeus_vaxel_log_idempotency on public.zeus_vaxel_log (id)
  where idempotency_key is not null and status in ('reserverad', 'klar', 'osaker');
do \$wrong_key\$
begin
  begin
    perform public.zeus_v5_installationskrav();
    raise exception 'fel indexnyckel accepterades';
  exception when others then
    if sqlerrm = 'fel indexnyckel accepterades'
       or sqlerrm not like '169 kräver migration 164%' then
      raise;
    end if;
  end;
end \$wrong_key\$;
rollback;
begin;
drop index public.zeus_vaxel_log_idempotency;
create index zeus_vaxel_log_idempotency on public.zeus_vaxel_log (idempotency_key)
  where idempotency_key is not null and status in ('reserverad', 'klar', 'osaker');
do \$not_unique\$
begin
  begin
    perform public.zeus_v5_installationskrav();
    raise exception 'icke-unikt index accepterades';
  exception when others then
    if sqlerrm = 'icke-unikt index accepterades'
       or sqlerrm not like '169 kräver migration 164%' then
      raise;
    end if;
  end;
end \$not_unique\$;
rollback;
begin;
drop index public.zeus_vaxel_log_idempotency;
create unique index zeus_vaxel_log_idempotency on public.zeus_vaxel_log (idempotency_key)
  where idempotency_key is not null
    and status in ('reserverad', 'klar', 'osaker')
    and klass = 'research';
do \$narrow_predicate\$
begin
  begin
    perform public.zeus_v5_installationskrav();
    raise exception 'smalare partialindex accepterades';
  exception when others then
    if sqlerrm = 'smalare partialindex accepterades'
       or sqlerrm not like '169 kräver migration 164%' then raise; end if;
  end;
end \$narrow_predicate\$;
rollback;
SQL
then
  echo "v5 integration 167: 164-index med fel nyckel, utan UNIQUE eller med smalare predikat nekades: ok"
else
  echo "v5 integration 167: negativt 164-indexprov misslyckades"
  cat "$TMP/index-contract.err"
  fail=1
fi

exit $fail
