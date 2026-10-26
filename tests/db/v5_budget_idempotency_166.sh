#!/bin/sh
# Verklig tvåsessions- och settlementregression för migration 166.
# Körs sist i tests/db/selftest.sh mot den isolerade CI-databasen.
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
OWNER='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
SERVICE='{"role":"service_role"}'
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FINNS=$($Q -c "select to_regprocedure('zeus_v5_dispatch_reservera(text,numeric,integer,text,text,timestamptz)') is not null")
if [ "$FINNS" = f ]; then
  echo "v5 samtidighet 166: migrationen saknas; provet hoppas över"
  exit 0
fi

fail=0

# Gott om rådplatser för markör-CAS och de senare integrationskedjorna.
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
update zeus_installningar set varde = '20'::jsonb where nyckel = 'rad.per_dygn';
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
  echo "v5 samtidighet 166: markör-CAS gav exakt en pilot/order/råd: ok"
else
  echo "v5 samtidighet 166: markör-CAS fel ($(cat "$TMP/markor.a")/$(cat "$TMP/markor.b"), $MCOUNT/$OCOUNT/$RCOUNT)"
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
values ('16600000-0000-4000-8000-000000000001', '$WS', 'Samtidig v5-idé',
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
select zeus_ide_rad_starta('16600000-0000-4000-8000-000000000001', null);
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
  echo "v5 samtidighet 166: zeus_rad_starta och zeus_ide_rad_starta delade låst dygnstak: ok"
else
  echo "v5 samtidighet 166: dygnstaket fel ($(cat "$TMP/rad.a")/$(cat "$TMP/rad.b"), $FORE->$EFTER, tak $TAK)"
  cat "$TMP"/rad.*.err 2>/dev/null || true
  fail=1
fi

# Återställ bara den isolerade testdatabasens fixturetak innan nästa kedja.
$Q >/dev/null <<SQL
update zeus_installningar set varde = '20'::jsonb where nyckel = 'rad.per_dygn';
SQL

# Godkänd kedja och två samtidiga dispatchreservationer: exakt en ny nonce.
$Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990202')" >/dev/null
dispatch() {
  $Q 2>"$TMP/dispatch.$1.err" <<SQL | grep -E '^(true|false)\|[0-9a-f-]{36}$'
begin;
select set_config('request.jwt.claims', '$SERVICE', true);
select (x->>'ny') || '|' || (x->>'dispatch_nonce')
from (select zeus_v5_dispatch_reservera('ZEUS_CLOUD_AUTH_V5_20990202', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('c',64), now()) x) q;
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
  echo "v5 samtidighet 166: dispatch-CAS gav exakt ett ny=true och samma nonce: ok"
else
  echo "v5 samtidighet 166: dispatch-CAS fel ($(cat "$TMP/dispatch.a") / $(cat "$TMP/dispatch.b"))"
  cat "$TMP"/dispatch.*.err 2>/dev/null || true
  fail=1
fi
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_bind('ZEUS_CLOUD_AUTH_V5_20990202', '$N1', 91660002, 1);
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
  'v5:166:known:1', 'anthropic', 'claude-haiku-5-5', 1.0000);
SQL
$Q >"$TMP/log-known.out" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
   exekverare, idempotency_key, max_tokens)
values ('$WS', '$TASK', 'koda-liten', 'anthropic', 'claude-haiku-5-5', 1,
        'reserverad', 1.0000, 'selftest-166', 'v5:166:known:1', 1000)
returning id;
SQL
LOG=$(tail -n 1 "$TMP/log-known.out")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
update zeus_vaxel_log set status='klar', kostnad_sek=0.8000, tokens_in=10, tokens_out=10 where id='$LOG';
insert into agent_workers (id, name, enabled) values ('16600000-0000-4000-8000-000000000002', 'zeus-cloud-v5-selftest', true);
select set_config('zeus.moln_bygge_fn', '1', false);
insert into zeus_moln_bygglagen
  (task_id, steg, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt,
   agent_worker, utgar_at)
values ('$TASK', 'parkerad', repeat('a',64), repeat('b',40), repeat('c',40), 91660002, 1,
        '16600000-0000-4000-8000-000000000002', now()+interval '1 hour');
update zeus_moln_bygglagen set steg='publicerar', publicerar_worker=agent_worker, publicerar_at=now()
 where task_id='$TASK' and github_run_id=91660002;
update zeus_moln_bygglagen set steg='pushar', test_ok=true,
 test_resultat=jsonb_build_object('schema',1,'ok',true,'commit',repeat('c',40),'antal',1,'misslyckade',0,'hoppade',0,'forvantade_fel',0,'fel_tester','[]'::jsonb),
 mal_ref='zeus/b-selftest-v5-166', pushar_at=now()
 where task_id='$TASK' and github_run_id=91660002;
update zeus_moln_bygglagen set steg='publicerad',
 kvitto=jsonb_build_object('commit',repeat('c',40),'ref','zeus/b-selftest-v5-166'), klar_at=now()
 where task_id='$TASK' and github_run_id=91660002;
select set_config('zeus.moln_bygge_fn', '', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990202', 'klar', 0.5000);
SQL
KNOWN=$($Q -c "select lage||'|'||reservationslage||'|'||runner_faktisk_sek from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990202'")
if [ "$KNOWN" = "klar|frislappt|0.5000" ]; then
  echo "v5 integration 166: färskt pris, faktisk settlement och verifierad preview frisläppte känd kedja: ok"
else
  echo "v5 integration 166: känd slutavräkning gav $KNOWN"
  fail=1
fi

# Verklig kostnad över den enskilda reservationen bokförs men gör kedjan
# fail-closed och behåller hela 39,80-reservationen.
$Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990203')" >/dev/null
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_reservera('ZEUS_CLOUD_AUTH_V5_20990203', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('d',64), now());
select zeus_v5_dispatch_bind('ZEUS_CLOUD_AUTH_V5_20990203',
  (select dispatch_nonce from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'), 91660003, 1);
SQL
TASK2=$($Q -c "select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990203', '$TASK2', 'bygge',
  'v5:166:over:1', 'anthropic', 'claude-haiku-5-5', 1.0000);
SQL
$Q >"$TMP/log-over.out" <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek,
   exekverare, idempotency_key, max_tokens)
values ('$WS', '$TASK2', 'koda-liten', 'anthropic', 'claude-haiku-5-5', 1,
        'reserverad', 1.0000, 'selftest-166', 'v5:166:over:1', 1000)
returning id;
SQL
LOG2=$(tail -n 1 "$TMP/log-over.out")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
update zeus_vaxel_log set status='klar', kostnad_sek=2.0000, tokens_in=10, tokens_out=10 where id='$LOG2';
SQL
OVER=$($Q -c "select lage||'|'||reservationslage||'|'||zeus_budget_reserverat() from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990203'")
if echo "$OVER" | grep -q '^okand_kostnad|okand_kostnad|'; then
  echo "v5 integration 166: actual över reservation bokfördes men kedjan spärrades med reservation kvar: ok"
else
  echo "v5 integration 166: actual över reservation gav $OVER"
  fail=1
fi

exit $fail
