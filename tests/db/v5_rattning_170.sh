#!/bin/sh
# Regression för migration 170 (rättning av 167). Körs efter 167-provet i
# tests/db/selftest.sh mot den isolerade CI-databasen.
set -eu
DB=${ZEUS_TEST_DB:-zeus_selftest}
Q="psql -X -A -t -q -v ON_ERROR_STOP=1 -d $DB"
OWNER='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}'
SERVICE='{"role":"service_role"}'
GH_REPO='Carneteg/Project-Zeus'
GH_WORKFLOW='.github/workflows/zeus-build-live.yml'
GH_REF='refs/heads/main'
GH_SHA='1111111111111111111111111111111111111111'
WORKER='17000000-0000-4000-8000-000000000001'
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FINNS=$($Q -c "select to_regprocedure('zeus_v5_pilot_avbryt(text)') is not null")
if [ "$FINNS" = f ]; then
  echo "v5 rättning 170: migrationen saknas; provet hoppas över"
  exit 0
fi

fail=0
ok() { echo "v5 rättning 170: $1: ok"; }
nej() { echo "v5 rättning 170: $1"; fail=1; }
# expect_error <namn> <mönster> <sql>
expect_error() {
  if printf '%s\n' "$3" | $Q >/dev/null 2>"$TMP/err"; then
    nej "$1 gick igenom"
  elif grep -q "$2" "$TMP/err"; then
    ok "$1"
  else
    nej "$1 nekades av fel orsak"; cat "$TMP/err"
  fi
}

WS=$($Q -c "select id from zeus_workspaces where slug='zeus'")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
update zeus_installningar set varde = '20'::jsonb where nyckel = 'rad.per_dygn';
update zeus_workspaces set monthly_budget_sek = 500 where slug = 'zeus';
update zeus_installningar set varde = '500'::jsonb where nyckel = 'budget.manadstak_totalt_sek';
update zeus_model_prices set kontrollerad_den=(now() at time zone 'Europe/Stockholm')::date
 where provider='anthropic' and model='claude-haiku-5-5';
insert into agent_workers (id, name, enabled) values ('$WORKER', 'zeus-cloud-v5-170', true)
  on conflict (id) do nothing;
SQL

# Rådets dygnstak (högst 20) och månadstaket (500 kr) gäller hela databasen.
# Provet skapar många kedjor efter 167-provet, så tidigare råd flyttas till
# gårdagen och tidigare, redan prövade pilotkedjors 39,80 frisläpps innan
# nästa kedja skapas. Bara i den isolerade testdatabasen; replikeringsläget
# går förbi produktionsgrindarna.
nytt_dygn() {
  $Q >/dev/null <<SQL
set session_replication_role = replica;
update zeus_rad set created_at = created_at - interval '1 day'
 where (created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date;
update zeus_v5_piloter set reservationslage = 'frislappt' where reservationslage <> 'frislappt';
set session_replication_role = origin;
SQL
}

# Godkänd kedja med startat men obundet bygge: samma ägarflöde som 167:s
# testhjälpare, utan den sista bindningen. Skriver "<pilot>|<task>".
obunden() {
  nytt_dygn
  $Q <<SQL | tail -n 1
select set_config('request.jwt.claims', '$OWNER', false);
with a as (
  select zeus_v5_pilot_skapa('$1', 'Rättning 170', 'Självtest 170: obundet bygge före bindning.',
                             'zeus-digital-product-storefront') x
), p as (select * from zeus_v5_piloter where id = (select (x->>'pilot_id')::uuid from a))
select 1 from p;
select set_config('zeus.bedomning_fn', '1', false);
insert into zeus_bedomningar (rad_id, domare_task_id, version, utlatande, sha, utlatande_kod, sakerhet)
select p.rad_id, t.id, 1, 'KÖR hög: 170.', encode(sha256(convert_to('KÖR hög: 170.', 'UTF8')), 'hex'), 'KÖR', 'hög'
  from zeus_v5_piloter p join agent_tasks t on t.rad_id = p.rad_id and t.rad_roll = 'domare'
 where p.markor = '$1';
select set_config('zeus.bedomning_fn', '', false);
select (select id from zeus_v5_piloter where markor='$1') || '|' ||
  (zeus_bygg_starta(
     (zeus_bygg_godkann(
        (select b.id from zeus_bedomningar b join zeus_v5_piloter p on p.rad_id=b.rad_id where p.markor='$1'),
        encode(sha256(convert_to('KÖR hög: 170.', 'UTF8')), 'hex'),
        'Exakt två nya versionsbundna molnprobfiler, ingen merge.', 11.00, null)->>'id')::uuid,
     'Bygg exakt de två godkända v5-molnprobfilerna.', 11.00)->>'task_id');
SQL
}

molnrad() { # <task> <run_id> <steg-vid-insert> <utgar-sql>
  $Q >/dev/null <<SQL
select set_config('zeus.moln_bygge_fn', '1', false);
insert into zeus_moln_bygglagen
  (task_id, steg, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt, agent_worker, utgar_at)
values ('$1', '$3', repeat('a',64), '$GH_SHA', repeat('c',40), $2, 1, '$WORKER', $4);
select set_config('zeus.moln_bygge_fn', '', false);
SQL
}

dispatcha() { # <markor> <run_id>
  $Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_dispatch_reservera('$1', (select bygg_task_id from zeus_v5_piloter where markor='$1'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', 0.078, 100,
  'https://docs.github.com/en/billing/reference/actions-minute-multipliers', repeat('c',64), now());
select zeus_v5_dispatch_bind('$1', (select dispatch_nonce from zeus_v5_piloter where markor='$1'),
  (select bygg_task_id from zeus_v5_piloter where markor='$1'),
  '$GH_REPO', '$GH_WORKFLOW', '$GH_REF', '$GH_SHA', $2, 1);
SQL
}

# 1a. En molnrad som skrevs före bindningen stoppar bindningen.
R=$(obunden ZEUS_CLOUD_AUTH_V5_20990301); TASK_A=${R#*|}
molnrad "$TASK_A" 91700001 parkerad "now()+interval '1 hour'"
expect_error "bindning med befintlig molnrad nekades" 'binds bara innan' "
select set_config('request.jwt.claims', '$OWNER', false);
select zeus_v5_pilot_bind_bygge('ZEUS_CLOUD_AUTH_V5_20990301', '$TASK_A');"

# 1b. En växelrad som skrevs före bindningen stoppar bindningen.
R=$(obunden ZEUS_CLOUD_AUTH_V5_20990302); TASK_B=${R#*|}
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
   idempotency_key, max_tokens, styrkontrakt_version, styrkontrakt_sha256)
values ('$WS', '$TASK_B', 'koda-liten', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 0.5000,
        'selftest-170', 'v5:170:pre-bind:1', 1000,
        (select styrkontrakt_version from agent_tasks where id='$TASK_B'),
        (select styrkontrakt_sha256 from agent_tasks where id='$TASK_B'));
SQL
expect_error "bindning med befintlig växelrad nekades" 'binds bara innan' "
select set_config('request.jwt.claims', '$OWNER', false);
select zeus_v5_pilot_bind_bygge('ZEUS_CLOUD_AUTH_V5_20990302', '$TASK_B');"

# 1c. Ett orört bygge binds som förut.
R=$(obunden ZEUS_CLOUD_AUTH_V5_20990303); TASK_C=${R#*|}
BIND=$($Q -c "select set_config('request.jwt.claims', '$OWNER', false); select zeus_v5_pilot_bind_bygge('ZEUS_CLOUD_AUTH_V5_20990303', '$TASK_C')->>'duplicate'" | tail -n 1)
if [ "$BIND" = false ]; then ok "orört bygge binds"; else nej "orört bygge bands inte ($BIND)"; fi

# 1d. Ett claimat bygge binds inte: det kan redan köras utan att ha skrivit
#     någon rad (Codex P1-1).
R=$(obunden ZEUS_CLOUD_AUTH_V5_20990309); TASK_H=${R#*|}
$Q >/dev/null <<SQL
set session_replication_role = replica;
update agent_tasks set status = 'claimed', claimed_by = '$WORKER', claimed_at = now() where id = '$TASK_H';
set session_replication_role = origin;
SQL
expect_error "bindning av claimat bygge nekades" 'binds bara innan' "
select set_config('request.jwt.claims', '$OWNER', false);
select zeus_v5_pilot_bind_bygge('ZEUS_CLOUD_AUTH_V5_20990309', '$TASK_H');"

# 2. Svepet fastnar inte på en v5-rad. Återskapa 167:s felläge (molnrad före
#    bindning) i den isolerade databasen genom att binda förbi portarna, och
#    låt en vanlig utgången rad för ett annat uppdrag ligga bakom den.
$Q >/dev/null <<SQL
set session_replication_role = replica;
update zeus_v5_piloter set bygg_task_id = '$TASK_A', lage = 'bygge'
 where markor = 'ZEUS_CLOUD_AUTH_V5_20990301';
set session_replication_role = origin;
select set_config('zeus.moln_bygge_fn', '1', false);
update zeus_moln_bygglagen set utgar_at = now() - interval '1 minute' where task_id = '$TASK_A';
select set_config('zeus.moln_bygge_fn', '', false);
SQL
R=$(obunden ZEUS_CLOUD_AUTH_V5_20990304); TASK_D=${R#*|}
molnrad "$TASK_D" 91700004 parkerad "now()+interval '1 hour'"
$Q >/dev/null <<SQL
select set_config('zeus.moln_bygge_fn', '1', false);
update zeus_moln_bygglagen set utgar_at = now() - interval '30 seconds' where task_id = '$TASK_D';
select set_config('zeus.moln_bygge_fn', '', false);
SQL
if $Q >"$TMP/svep.out" 2>"$TMP/svep.err" -c "select zeus_moln_bygge_svep()"; then
  STEG=$($Q -c "select string_agg(steg, ',' order by task_id = '$TASK_A' desc) from zeus_moln_bygglagen where task_id in ('$TASK_A', '$TASK_D')")
  if [ "$STEG" = "utgangen,utgangen" ]; then ok "svepet gick igenom och utgick båda raderna"
  else nej "svepet lämnade raderna i $STEG"; fi
else
  nej "svepet fastnade"; cat "$TMP/svep.err"
fi

# 3a. Misslyckad med känt runnerbelopp när körningen saknar molnrad.
nytt_dygn; $Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990305')" >/dev/null
dispatcha ZEUS_CLOUD_AUTH_V5_20990305 91700005
FORE=$($Q -c "select zeus_budget_reserverat()")
SLUT=$($Q -c "select set_config('request.jwt.claims', '$SERVICE', false); select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990305', 'misslyckad', 1.2345)->>'reservation'" | tail -n 1)
STATE=$($Q -c "select lage||'|'||reservationslage||'|'||runner_faktisk_sek from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990305'")
EFTER=$($Q -c "select zeus_budget_reserverat()")
if [ "$SLUT|$STATE" = "frislappt|misslyckad|frislappt|1.2345" ] && [ "$($Q -c "select $FORE - $EFTER = 39.8")" = t ]; then
  ok "misslyckad utan molnrad bokförde runnern och frisläppte 39,80"
else
  nej "misslyckad gav $SLUT / $STATE ($FORE -> $EFTER)"
fi
REPLAY=$($Q -c "select set_config('request.jwt.claims', '$SERVICE', false); select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990305', 'misslyckad', 1.2345)->>'duplicate'" | tail -n 1)
if [ "$REPLAY" = true ]; then ok "identisk misslyckad-replay är idempotent"; else nej "misslyckad-replay gav $REPLAY"; fi

# 3b. Misslyckad nekas medan den bundna körningen har en pågående molnrad.
nytt_dygn; $Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990306')" >/dev/null
dispatcha ZEUS_CLOUD_AUTH_V5_20990306 91700006
TASK_F=$($Q -c "select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990306'")
molnrad "$TASK_F" 91700006 parkerad "now()+interval '1 hour'"
expect_error "misslyckad med pågående molnrad nekades" 'saknar molnrad som pågår' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990306', 'misslyckad', 1.0000);"

# 3c. Klar kräver fortfarande grön publicerad preview.
expect_error "klar utan grön preview nekades" 'gröna tester' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990306', 'klar', 1.0000);"

# 3d. Misslyckad nekas när bygget redan har publicerats (Codex P1-3). Den
#     publicerade raden läggs in förbi 134:s kvittogrind i testdatabasen.
nytt_dygn; $Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990310')" >/dev/null
dispatcha ZEUS_CLOUD_AUTH_V5_20990310 91700010
TASK_P=$($Q -c "select bygg_task_id from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990310'")
$Q >/dev/null <<SQL
set session_replication_role = replica;
insert into zeus_moln_bygglagen
  (task_id, steg, paket_sha256, bas_sha, commit_sha, github_run_id, github_run_attempt, agent_worker, utgar_at)
values ('$TASK_P', 'publicerad', repeat('a',64), '$GH_SHA', repeat('c',40), 91700010, 1, '$WORKER', now()+interval '1 hour');
set session_replication_role = origin;
SQL
expect_error "misslyckad efter publicering nekades" 'har publicerats' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_slutfor('ZEUS_CLOUD_AUTH_V5_20990310', 'misslyckad', 1.0000);"
if [ "$($Q -c "select reservationslage from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990310'")" = aktiv ]; then
  ok "publicerat bygge behöll reservationen"
else
  nej "publicerat bygge frisläpptes"
fi

# 4a. Avbrott före dispatch frisläpper hela reservationen; modellkostnaden
#     ligger kvar i växelloggen och nästa betalsteg nekas.
nytt_dygn
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$OWNER', false);
select zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20990307', 'Avbrott 170',
  'Självtest 170: rådet sa nej, kedjan avbryts före dispatch.', 'zeus-digital-product-storefront');
SQL
TASK_G=$($Q -c "select t.id from agent_tasks t join zeus_v5_piloter p on p.rad_id=t.rad_id where p.markor='ZEUS_CLOUD_AUTH_V5_20990307' and t.rad_roll='expert'")
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990307', '$TASK_G', 'rad',
  'v5:170:avbryt:1', 'anthropic', 'claude-haiku-5-5', 1.0000);
insert into zeus_vaxel_log
  (workspace_id, task_id, klass, provider, model, steg, status, kostnad_sek, exekverare,
   idempotency_key, max_tokens, styrkontrakt_version, styrkontrakt_sha256)
values ('$WS', '$TASK_G', 'granska', 'anthropic', 'claude-haiku-5-5', 1, 'reserverad', 1.0000,
        'selftest-170', 'v5:170:avbryt:1', 1000,
        (select styrkontrakt_version from agent_tasks where id='$TASK_G'),
        (select styrkontrakt_sha256 from agent_tasks where id='$TASK_G'));
SQL
expect_error "avbrott med pågående modellanrop nekades" 'pågår eller har okänd kostnad' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990307');"
$Q >/dev/null <<SQL
select set_config('request.jwt.claims', '$SERVICE', false);
update zeus_vaxel_log set status='klar', kostnad_sek=0.6000, tokens_in=10, tokens_out=10
 where idempotency_key='v5:170:avbryt:1';
SQL
FORE=$($Q -c "select zeus_budget_reserverat()")
MANAD_FORE=$($Q -c "select zeus_manad_kostnad('$WS')")
AVB=$($Q -c "select set_config('request.jwt.claims', '$SERVICE', false); select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990307')->>'lage'" | tail -n 1)
STATE=$($Q -c "select lage||'|'||reservationslage||'|'||runner_faktisk_sek from zeus_v5_piloter where markor='ZEUS_CLOUD_AUTH_V5_20990307'")
EFTER=$($Q -c "select zeus_budget_reserverat()")
MANAD_EFTER=$($Q -c "select zeus_manad_kostnad('$WS')")
if [ "$AVB|$STATE" = "avbruten|avbruten|frislappt|0.0000" ] \
   && [ "$($Q -c "select $FORE - $EFTER = 39.8 and $MANAD_EFTER = $MANAD_FORE")" = t ]; then
  ok "avbrott frisläppte 39,80 och lät modellkostnaden ligga kvar"
else
  nej "avbrott gav $AVB / $STATE (reserverat $FORE -> $EFTER, månad $MANAD_FORE -> $MANAD_EFTER)"
fi
DUP=$($Q -c "select set_config('request.jwt.claims', '$SERVICE', false); select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990307')->>'duplicate'" | tail -n 1)
if [ "$DUP" = true ]; then ok "identiskt avbrott är idempotent"; else nej "avbrottsreplay gav $DUP"; fi
expect_error "nytt betalsteg efter avbrott nekades" 'stängd reservation' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_betalsteg_reservera('ZEUS_CLOUD_AUTH_V5_20990307', '$TASK_G', 'rad',
  'v5:170:avbryt:2', 'anthropic', 'claude-haiku-5-5', 1.0000);"

# 4b. En dispatchad kedja avbryts inte; den slutavräknas.
nytt_dygn; $Q -c "select zeus_v5_test_godkand_pilot('ZEUS_CLOUD_AUTH_V5_20990308')" >/dev/null
dispatcha ZEUS_CLOUD_AUTH_V5_20990308 91700008
expect_error "avbrott efter dispatch nekades" 'avslutas med zeus_v5_pilot_slutfor' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990308');"

# 4d. Avbrott med ett bundet bygge kräver att bygget stoppades innan det
#     claimades (Codex P1-2). Claimat, körande eller bara pending nekas.
R=$(obunden ZEUS_CLOUD_AUTH_V5_20990311); TASK_K=${R#*|}
$Q >/dev/null -c "select set_config('request.jwt.claims', '$OWNER', false); select zeus_v5_pilot_bind_bygge('ZEUS_CLOUD_AUTH_V5_20990311', '$TASK_K')"
for LAGE in pending claimed running; do
  $Q >/dev/null <<SQL
set session_replication_role = replica;
update agent_tasks set status = '$LAGE',
  claimed_by = case when '$LAGE' = 'pending' then null else '$WORKER'::uuid end,
  claimed_at = case when '$LAGE' = 'pending' then null else now() end
 where id = '$TASK_K';
set session_replication_role = origin;
SQL
  expect_error "avbrott med bundet bygge i läget $LAGE nekades" 'avbrutet innan det claimades' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990311');"
done
$Q >/dev/null <<SQL
set session_replication_role = replica;
update agent_tasks set status = 'cancelled', claimed_by = '$WORKER', claimed_at = now() where id = '$TASK_K';
set session_replication_role = origin;
SQL
expect_error "avbrott med ett avbrutet men tidigare claimat bygge nekades" 'avbrutet innan det claimades' "
select set_config('request.jwt.claims', '$SERVICE', false);
select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990311');"
$Q >/dev/null <<SQL
set session_replication_role = replica;
update agent_tasks set status = 'cancelled', claimed_by = null, claimed_at = null where id = '$TASK_K';
set session_replication_role = origin;
SQL
AVB=$($Q -c "select set_config('request.jwt.claims', '$SERVICE', false); select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990311')->>'lage'" | tail -n 1)
if [ "$AVB" = avbruten ]; then ok "bygge som stoppades före claim kan avbrytas"; else nej "avbrott av stoppat bygge gav $AVB"; fi

# 4c. Webbläsarens roller kan inte avbryta.
expect_error "avbrott som authenticated nekades" 'permission denied' "
set role authenticated;
select zeus_v5_pilot_avbryt('ZEUS_CLOUD_AUTH_V5_20990308');"

exit $fail
