-- Driftlik fixtur för tests/db/kritisk_planering_363.sh (steg 4b), efter granskarens fixtur i granskningen av 8bbe5be4.
-- Den lokala basen saknar driftdata (inga nycklar, kvitton, utredningar, modellås eller anslutningskort), så grenar i
-- självtesterna som rör driftens rader körs annars aldrig. Fixturen committas i en kastbar kopia av basen FÖRE 363:
--   - nycklar (30 dygn gamla) för alla leverantörer i zeus och projekt, och färska skriva-kvitton i zeus för flera
--     modellfamiljer (sonnet, deepseek, mimo, luna; luna också i granska);
--   - Opus-rader i skriva i zeus: tre i dag (två kritiska toppvägar à 5 kr och en vanlig à 1 kr) och en äldre (B4);
--     Opus i en annan arbetsyta (projekt) och i en annan klass (granska i zeus), som inte ska räknas;
--   - en pågående utredning låst till Opus i zeus, tak 20 kr (M5);
--   - tre projektbyggen i skriva med 600 000/40 000 tokens, så att Opus prognos blir över 20 kr (M6, hög);
--   - anslutningskort: available för sonnet, deepseek och Opus i zeus, ett kort utan krediter för mistral i zeus (L14)
--     och ett för anthropic i projekt;
--   - ägarens modellås på skriva i zeus (L16);
--   - elva avslutade utredningar de senaste sju dygnen, öppna ärenden från stoppvakten, godkännanderader;
--   - ett uppdrag i kö i projekt och ett i felkön i zeus.
-- Bara kastbara lokala databaser (zeus_selftest*). Inga nycklar är riktiga.
update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
select set_config('zeus.secret_fn', '1', false);
insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
select gen_random_uuid(), w.id, p.id, 'drift', gen_random_uuid(), 'abcd', 'fungerar', now() - interval '30 days'
  from zeus_workspaces w cross join zeus_providers p where w.slug in ('zeus', 'projekt');
select set_config('zeus.secret_fn', '', false);
select set_config('zeus.moln_dispatch_av', '1', false);
select set_config('zeus.modellbudget_prov', '1', false);
do $$
declare gv record; l uuid; r record; wz uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  for r in select * from (values ('anthropic','claude-sonnet-5-5',false,false,0.3),
      ('deepseek','deepseek-flash',false,false,0.01),('xiaomi_mimo','mimo-v2.6-pro',false,false,0.02),('openai','gpt-6-luna',false,false,0.02)) f(p,m,kr,tp,k) loop
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key, exekverare,
                                styrkontrakt_version, styrkontrakt_sha256)
    values (wz, 'skriva', r.p, r.m, r.kr, r.tp, 'reserverad', r.k, gen_random_uuid()::text, 'worker', gv.version, gv.sha256) returning id into l;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = r.k, tokens_in = 5000, tokens_out = 3000 where id = l;
  end loop;
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare, styrkontrakt_version, styrkontrakt_sha256)
  values (wz, 'granska', 'openai', 'gpt-6-luna', 'reserverad', 0.01, gen_random_uuid()::text, 'worker', gv.version, gv.sha256) returning id into l;
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.01, tokens_in = 100, tokens_out = 100 where id = l;
end $$;
insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason, assumption, secret_id, secret_group, secret_set_at)
select w.id, x.p, x.m, 'vaxel', 'skriva', 'tools', 'available', 'unknown', 'drift', s.id, s.grupp_id, s.nyckel_satt_den
  from zeus_workspaces w cross join (values ('anthropic','claude-sonnet-5-5'),('deepseek','deepseek-flash'),('anthropic','claude-opus-5-5')) x(p,m)
  join zeus_secrets s on s.workspace_id = w.id and s.kind = x.p
 where w.slug = 'zeus';
do $$
declare a uuid; r record; i int;
begin
  for r in select * from (values ('deepseek','deepseek-flash',5),('mistral','mistral-small-2603',1),('anthropic','claude-sonnet-5-5',3),('xiaomi_mimo','mimo-v2.6-pro',2)) f(p,m,n) loop
    for i in 1..r.n loop
      a := zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','stoppvakt','signatur','drift:'||r.p||i,'ansvarig','zeus',
             'rubrik','Driftärende '||r.p||i,'beskrivning','Driftlik fixtur.'));
      insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, skapad_at, avslutad_at)
      values (a, 1, 'klar', r.p, r.m, 20, now() - interval '2 days', now() - interval '2 days');
    end loop;
  end loop;
  perform zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','stoppvakt','signatur','drift:oppet1','ansvarig','zeus',
             'rubrik','Zeus har stannat: driftfixtur','beskrivning','Ett uppdrag ligger i felkön.'));
end $$;
insert into agent_tasks (goal, workspace_id, status, styrkontrakt_version, styrkontrakt_sha256)
select '[TEXTLÄGE] ägarens uppdrag i kö (driftfixtur)', w.id, 'pending', gv.version, gv.sha256
  from zeus_workspaces w, zeus_styrkontrakt_aktiv() gv where w.slug = 'projekt';
insert into agent_tasks (goal, workspace_id, status, styrkontrakt_version, styrkontrakt_sha256)
select '[TEXTLÄGE] felkön (driftfixtur)', w.id, 'failed', gv.version, gv.sha256
  from zeus_workspaces w, zeus_styrkontrakt_aktiv() gv where w.slug = 'zeus';
select set_config('zeus.moln_dispatch_av', '', false);
select set_config('zeus.modellbudget_prov', '', false);
-- Opus i skriva i zeus i dag: två kritiska toppvägar och en vanlig.
select set_config('zeus.moln_dispatch_av', '1', false); select set_config('zeus.modellbudget_prov', '1', false);
do $$ declare gv record; l uuid; r record; wz uuid := (select id from zeus_workspaces where slug = 'zeus'); begin
  select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  for r in select * from (values (true,true,5.0),(true,true,5.0),(false,false,1.0)) f(kr,tp,k) loop
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key, exekverare, styrkontrakt_version, styrkontrakt_sha256)
    values (wz, 'skriva', 'anthropic', 'claude-opus-5-5', r.kr, r.tp, 'reserverad', r.k, gen_random_uuid()::text, 'worker', gv.version, gv.sha256) returning id into l;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = r.k, tokens_in = 5000, tokens_out = 3000 where id = l;
  end loop; end $$;
select set_config('zeus.moln_dispatch_av', '', false); select set_config('zeus.modellbudget_prov', '', false);
-- En äldre Opus-rad i skriva i zeus (tre dygn).
select set_config('zeus.moln_dispatch_av', '1', false); select set_config('zeus.modellbudget_prov', '1', false);
do $$ declare gv record; l uuid; begin select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key, exekverare, styrkontrakt_version, styrkontrakt_sha256, created_at)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'anthropic', 'claude-opus-5-5', true, true, 'reserverad', 4, 'driftfixtur-aldre', 'worker', gv.version, gv.sha256, now() - interval '3 days') returning id into l;
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 4, tokens_in = 5000, tokens_out = 3000 where id = l; end $$;
-- Loggen sätter själv created_at; den äldre raden får sin tid med triggrarna avstängda (bara i den kastbara kopian).
set session_replication_role = replica;
update zeus_vaxel_log set created_at = now() - interval '3 days' where idempotency_key = 'driftfixtur-aldre';
set session_replication_role = origin;
select set_config('zeus.moln_dispatch_av', '', false); select set_config('zeus.modellbudget_prov', '', false);
-- Opus i en annan arbetsyta och i en annan klass.
select set_config('zeus.moln_dispatch_av', '1', false); select set_config('zeus.modellbudget_prov', '1', false);
do $$ declare gv record; l uuid; begin select version, sha256 into gv from zeus_styrkontrakt_aktiv();
insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare, styrkontrakt_version, styrkontrakt_sha256)
values ((select id from zeus_workspaces where slug='projekt'), 'skriva', 'anthropic', 'claude-opus-5-5', 'reserverad', 1, gen_random_uuid()::text, 'worker', gv.version, gv.sha256) returning id into l;
update zeus_vaxel_log set status='klar', kostnad_sek=1, tokens_in=10, tokens_out=10 where id=l;
insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare, styrkontrakt_version, styrkontrakt_sha256)
values ((select id from zeus_workspaces where slug='zeus'), 'granska', 'anthropic', 'claude-opus-5-5', 'reserverad', 1, gen_random_uuid()::text, 'worker', gv.version, gv.sha256) returning id into l;
update zeus_vaxel_log set status='klar', kostnad_sek=1, tokens_in=10, tokens_out=10 where id=l; end $$;
select set_config('zeus.moln_dispatch_av', '', false); select set_config('zeus.modellbudget_prov', '', false);
-- En pågående utredning låst till Opus i zeus.
insert into agent_tasks (id, goal, workspace_id, status, styrkontrakt_version, styrkontrakt_sha256)
select 'aaaaaaaa-0000-4000-8000-000000000001', '[TEXTLÄGE] [KLASS:skriva] [UTREDNING x] [KRITISK] pågående', w.id, 'running', gv.version, gv.sha256
  from zeus_workspaces w, zeus_styrkontrakt_aktiv() gv where w.slug = 'zeus';
insert into zeus_utredning (arende_id, forsok, status, task_id, leverantor, modell, tak_sek)
select zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','stoppvakt','signatur','drift:opus','ansvarig','zeus','rubrik','Driftärende opus','beskrivning','Driftlik fixtur.')),
       1, 'pagar', 'aaaaaaaa-0000-4000-8000-000000000001', 'anthropic', 'claude-opus-5-5', 20;
-- Projektbyggen i skriva: underlaget blir loggens (600 000/40 000 tokens), Opus prognos över 20 kr.
select set_config('zeus.moln_dispatch_av', '1', false); select set_config('zeus.modellbudget_prov', '1', false);
do $$ declare gv record; l uuid; i int; begin select version, sha256 into gv from zeus_styrkontrakt_aktiv();
for i in 1..3 loop
insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare, prompt_version, styrkontrakt_version, styrkontrakt_sha256)
values ((select id from zeus_workspaces where slug='projekt'), 'skriva', 'deepseek', 'deepseek-flash', 'reserverad', 0.5, 'a:b:c:' || i || ':' || gen_random_uuid(), 'worker', 'zeus_projektbygge_v1', gv.version, gv.sha256) returning id into l;
update zeus_vaxel_log set status='klar', kostnad_sek=0.5, tokens_in=600000, tokens_out=40000 where id=l;
end loop; end $$;
select set_config('zeus.moln_dispatch_av', '', false); select set_config('zeus.modellbudget_prov', '', false);
-- Ett kort utan krediter för mistral i zeus och ett för anthropic i projekt.
insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason, assumption, secret_id, secret_group, secret_set_at)
select w.id, 'mistral', 'mistral-small-2603', 'vaxel', 'skriva', 'tools', 'unavailable', 'credits', 'drift', s.id, s.grupp_id, s.nyckel_satt_den
  from zeus_workspaces w join zeus_secrets s on s.workspace_id = w.id and s.kind = 'mistral' where w.slug = 'zeus';
insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason, assumption, secret_id, secret_group, secret_set_at)
select w.id, 'anthropic', 'claude-haiku-4-5', 'vaxel', 'skriva', 'tools', 'unavailable', 'credits', 'drift', s.id, s.grupp_id, s.nyckel_satt_den
  from zeus_workspaces w join zeus_secrets s on s.workspace_id = w.id and s.kind = 'anthropic' where w.slug = 'projekt';
-- Ägarens modellås på skriva i zeus.
insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
select id, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'Ägarens lås', now() + interval '1 day' from zeus_workspaces where slug = 'zeus';
-- Godkännanderader.
insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt) values
 ('skriva','deepseek','deepseek-flash', false, 1, 5), ('skriva','anthropic','claude-opus-5-5', true, 5, 5),
 ('skriva','xiaomi_mimo','mimo-v2.6-pro', true, 5, 5), ('skriva','anthropic','claude-sonnet-5-5', true, 5, 5);
