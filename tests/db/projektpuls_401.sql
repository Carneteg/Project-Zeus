-- 398: beteendeprov för projektpulsen och tjänsteregistret. Körs i en transaktion som rullas tillbaka
-- (tests/db/projektpuls_398.sh). Fixturer för andra tabeller läggs med session_replication_role = replica så att
-- deras egna vakter inte prövas här; 398:s egna rader skrivs bara genom 398:s funktioner.
\set ON_ERROR_STOP 1
begin;
create temp table prov398 (nr int, namn text, ok boolean);

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
insert into board_projects (id, name, status, phase) values
  ('40100000-0000-4000-8000-000000000001', 'Prov 398 butik', 'aktiv', 'Bygge'),
  ('40100000-0000-4000-8000-000000000002', 'Prov 398 tyst', 'aktiv', 'Validering'),
  ('40100000-0000-4000-8000-000000000003', 'Prov 398 pausad', 'pausad', 'Pausat');
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                kalla, acceptanskriterier)
values ('40100000-0000-4000-8000-000000000001', gen_random_uuid(), 300, 0, 0, '{salja}', 'import',
        '["Sidan har ett kontaktformulär som skickar e-post till ägaren", "Sidan visar tre produkter med pris", "Köpknappen leder till betalningen"]'::jsonb);
-- Felkön: ett uppdrag utan ärende och ett med ett öppet ärende som redan bär task_id.
insert into agent_tasks (id, goal, status, i_felko, felko_at, felko_orsak, projekt_id, created_at, completed_at, workspace_id,
                         styrkontrakt_version, styrkontrakt_sha256)
select x.*, (select id from zeus_workspaces where slug = 'zeus'), 'zeus-governance-v2',
       '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd' from (values
  ('40100000-0000-4000-8000-0000000000a1'::uuid, '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000002] prov 398 felkö', 'failed', true, now() - interval '3 hours',
   'Felet går inte att lösa genom att köra igen.', null::uuid, now() - interval '40 hours',
   now() - interval '30 hours'),
  ('40100000-0000-4000-8000-0000000000a2', '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000002] prov 398 felkö med ärende', 'failed', true,
   now() - interval '3 hours', 'x', null, now() - interval '40 hours',
   now() - interval '30 hours'),
  ('40100000-0000-4000-8000-0000000000a3', '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000002] prov 398 osäkert anrop', 'failed', false, null::timestamptz, null,
   null, now() - interval '40 hours', now() - interval '30 hours')) x;
set local session_replication_role = origin;
select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'stoppvakt', 'signatur', 'prov398:a2',
  'rubrik', 'Prov 398 befintligt ärende', 'ansvarig', 'zeus', 'task_id', '40100000-0000-4000-8000-0000000000a2'));
set local session_replication_role = replica;
-- Infrastruktur som väntat i tre timmar, och en klar rad med Vercel-projekt för butiken.
insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, created_at, vercel_project) values
  ('40100000-0000-4000-8000-000000000002', 'prov-398-tyst', 'zeus-projekt/prov-398-tyst', 'team_prov398', 'vantar',
   now() - interval '3 hours', null),
  ('40100000-0000-4000-8000-000000000001', 'prov-398-butik', 'zeus-projekt/prov-398-butik', 'team_prov398', 'klar',
   now() - interval '3 days', 'prj_prov398');
-- Ett osäkert anrop med reservation 4,4430 kr och en modellanslutning i reconcile.
insert into zeus_vaxel_log (id, workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, created_at)
values ('40100000-0000-4000-8000-0000000000b1', (select id from zeus_workspaces where slug = 'zeus'),
        '40100000-0000-4000-8000-0000000000a3', 'skriva', 'prov398', 'prov398-modell', 'osaker', 4.4430,
        'prov398-modell: bokforing_misslyckades; reservation behålls; HTTP 200', now() - interval '20 hours');
-- Ett ofullständigt senaste leveranskvitto (en timme gammalt) och ett klart kvitto som är äldre.
insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, mergad_sha, adress, status, saknas, created_at)
values (gen_random_uuid(), '40100000-0000-4000-8000-000000000001', 'lk-40100000000000a1', repeat('a', 40),
        'https://zeus-prov-398-butik.vercel.app', 'ofullstandig', '{webblasarprov}', now() - interval '1 hour');
-- En Stripe-nyckel i Vault (stubben) för ägarens koppling.
insert into zeus_secrets (id, grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, aktiv, nyckel_satt_den)
values ('40100000-0000-4000-8000-0000000000c1', gen_random_uuid(), (select id from zeus_workspaces where slug = 'zeus'),
        'stripe', 'prov 398', vault.create_secret('sk_test_PROV398_HEMLIGT_VARDE'), '_VARDE', 'fungerar', true,
        now() - interval '1 day');
set local session_replication_role = origin;

-- ---------------------------------------------------------------- 1. pulsen
select zeus_projektpuls_398();
insert into prov398 select 1, 'salja utan Stripe blir en ägarfråga med två val, inte ett stopp',
  exists (select 1 from zeus_projekt_tjanst t join zeus_agarbeslut b on b.id = t.agarbeslut_id
           where t.project_id = '40100000-0000-4000-8000-000000000001' and t.typ = 'stripe' and t.status = 'fragad'
             and t.kalla = 'mandat' and b.status = 'vantar' and b.kategori = 'konto'
             and b.beslutsklass = 'agaratgard' and jsonb_array_length(b.alternativ) = 2
             and b.bunt = 'projektpuls:tjanst:' || t.id);
insert into prov398 select 2, 'kontaktformuläret i kriterierna ger en e-posttjänst med fråga',
  exists (select 1 from zeus_projekt_tjanst t where t.project_id = '40100000-0000-4000-8000-000000000001'
            and t.typ = 'epost' and t.kalla = 'plan' and t.status = 'fragad' and t.env_namn = 'EPOST_API_KEY');
insert into prov398 select 3, 'ett projekt utan livstecken får ett ärende hos claude; butiken (väntande fråga) får inget',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:still:40100000-0000-4000-8000-000000000002'
            and ansvarig = 'claude' and status = 'oppen')
  and not exists (select 1 from zeus_arende where signatur = 'projektpuls:still:40100000-0000-4000-8000-000000000001')
  and not exists (select 1 from zeus_arende where signatur = 'projektpuls:still:40100000-0000-4000-8000-000000000003');
insert into prov398 select 4, 'felkö utan ärende ger ett ärende med task_id; ett befintligt ärende återanvänds',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a1'
            and task_id = '40100000-0000-4000-8000-0000000000a1' and project_id = '40100000-0000-4000-8000-000000000002')
  and not exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a2');
insert into prov398 select 5, 'infrastruktur som väntat över två timmar ger ett ärende',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:infra:40100000-0000-4000-8000-000000000002');
insert into prov398 select 6, 'osäker reservation ger en ägarfråga med belopp och RPC-väg',
  exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40100000-0000-4000-8000-0000000000b1'
            and status = 'vantar' and kostnad_sek = 4.4430 and kategori = 'pengar_ut'
            and forklaring like '%zeus_avstamning_agare_398%' and project_id = '40100000-0000-4000-8000-000000000002');
insert into prov398 select 7, 'ofullständigt kvitto utan uppföljning ger ett ärende',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:kvitto:40100000-0000-4000-8000-000000000001');

-- Ingen flod: en andra körning räknar upp i stället för att öppna nytt.
select zeus_projektpuls_398();
insert into prov398 select 8, 'samma orsak räknar upp samma ärende och samma fråga; stillheten stängs när andra ärenden finns',
  (select antal from zeus_arende where signatur = 'projektpuls:infra:40100000-0000-4000-8000-000000000002' and status = 'oppen') = 2
  and (select count(*) from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a1') = 1
  and exists (select 1 from zeus_arende where signatur = 'projektpuls:still:40100000-0000-4000-8000-000000000002'
                and status = 'lost')
  and (select count(*) from zeus_agarbeslut where bunt = 'projektpuls:avst:40100000-0000-4000-8000-0000000000b1') = 1
  and (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:tjanst:%'
         and project_id = '40100000-0000-4000-8000-000000000001') = 2;

-- ---------------------------------------------------------------- 2. rättigheter
select set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon.annan@example.com"}', true);
do $$ begin
  perform zeus_avstamning_agare_398('40100000-0000-4000-8000-0000000000b1', null);
  insert into prov398 values (9, 'någon annan än ägaren kan inte stämma av', false);
exception when others then
  insert into prov398 values (9, 'någon annan än ägaren kan inte stämma av', sqlerrm like '%bara ägaren%');
end $$;
do $$ begin
  set local session_replication_role = origin;
  insert into zeus_projekt_tjanst (project_id, typ, kalla, motivering)
  values ('40100000-0000-4000-8000-000000000002', 'stripe', 'agare', 'direkt insättning');
  insert into prov398 values (10, 'registret kan inte skrivas direkt', false);
exception when others then
  insert into prov398 values (10, 'registret kan inte skrivas direkt', sqlerrm like '%398:s funktioner%');
end $$;
insert into prov398 select 11, 'API-rollerna kan inte läsa en hemlighet eller köra pulsen',
  not has_function_privilege('authenticated', 'zeus_projekt_tjanst_varde_398(uuid,uuid,bigint)', 'EXECUTE')
  and not has_function_privilege('anon', 'zeus_projekt_tjanst_ta_398(bigint)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'zeus_projektpuls_398()', 'EXECUTE');

-- ---------------------------------------------------------------- 3. ägarens svar
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where bunt = 'projektpuls:avst:40100000-0000-4000-8000-0000000000b1';
insert into prov398 select 12, 'ja på avstämningen bokför hela reservationen och loggar knappens väg',
  (select status = 'klar' and kostnad_sek = 4.4430 from zeus_vaxel_log where id = '40100000-0000-4000-8000-0000000000b1')
  and exists (select 1 from agent_events where event_type = 'avstamning_agare_398'
                and data ->> 'anrop_id' = '40100000-0000-4000-8000-0000000000b1');
update zeus_agarbeslut set status = 'nej', besvarad_at = now()
 where bunt = (select 'projektpuls:tjanst:' || id from zeus_projekt_tjanst
                where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'epost');
insert into prov398 select 13, 'nej på en tjänst avböjer den och ger ett planeringsärende hos claude',
  exists (select 1 from zeus_projekt_tjanst t join zeus_arende a on a.signatur = 'projektpuls:avbojd:' || t.id
           where t.project_id = '40100000-0000-4000-8000-000000000001' and t.typ = 'epost' and t.status = 'avbojd'
             and a.ansvarig = 'claude');
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where bunt = (select 'projektpuls:tjanst:' || id from zeus_projekt_tjanst
                where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'stripe');
insert into prov398 select 14, 'ja på Stripe sätter vantar_agare',
  (select status from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'stripe')
  = 'vantar_agare';
do $$ begin
  perform zeus_projekt_tjanst_koppla_398((select id from zeus_projekt_tjanst
    where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'epost'), '40100000-0000-4000-8000-0000000000c1');
  insert into prov398 values (15, 'en nyckel av fel slag kopplas inte', false);
exception when others then
  insert into prov398 values (15, 'en nyckel av fel slag kopplas inte', sqlerrm like '%fel slag%');
end $$;
select zeus_projekt_tjanst_koppla_398((select id from zeus_projekt_tjanst
  where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'stripe'), '40100000-0000-4000-8000-0000000000c1');
insert into prov398 select 16, 'ägaren kopplar Stripe-nyckeln: klar med Vault-referens',
  exists (select 1 from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'stripe'
            and status = 'klar' and secret_id = '40100000-0000-4000-8000-0000000000c1');

-- ---------------------------------------------------------------- 4. Vercel-miljön med lease
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
create temp table jobb398 as select zeus_projekt_tjanst_ta_398(901) as j;
insert into prov398 select 17, 'molnet tar den kopplade tjänsten med lease',
  (select j ->> 'env_namn' = 'STRIPE_SECRET_KEY' and j ->> 'vercel_project' = 'prj_prov398'
          and j ->> 'team_id' = 'team_prov398' and not (j::text like '%PROV398_HEMLIGT%') from jobb398);
create temp table varde398 as
  select zeus_projekt_tjanst_varde_398((select (j ->> 'tjanst_id')::uuid from jobb398),
                                       (select (j ->> 'lease')::uuid from jobb398), 901) as v;
insert into prov398 select 18, 'hemligheten lämnas bara med rätt lease, och läsningen granskas utan värdet',
  (select v from varde398) = 'sk_test_PROV398_HEMLIGT_VARDE'
  and exists (select 1 from zeus_secret_audit where secret_id = '40100000-0000-4000-8000-0000000000c1'
                and handling = 'läst för projektets Vercel-miljö')
  and not exists (select 1 from zeus_secret_audit where coalesce(detalj, '') like '%HEMLIGT%')
  and not exists (select 1 from agent_events where data::text like '%HEMLIGT%');
do $$ begin
  perform zeus_projekt_tjanst_varde_398((select (j ->> 'tjanst_id')::uuid from jobb398), gen_random_uuid(), 901);
  insert into prov398 values (19, 'fel lease ger ingen hemlighet', false);
exception when others then
  insert into prov398 values (19, 'fel lease ger ingen hemlighet', sqlerrm like '%lease%');
end $$;
select zeus_projekt_tjanst_resultat_398((select (j ->> 'tjanst_id')::uuid from jobb398),
                                        (select (j ->> 'lease')::uuid from jobb398), 901, '{"ok": true}');
insert into prov398 select 20, 'satt miljö tas inte igen; en roterad nyckel sätts om',
  zeus_projekt_tjanst_ta_398(902) is null;
set local session_replication_role = replica;
update zeus_secrets set nyckel_satt_den = now() where id = '40100000-0000-4000-8000-0000000000c1';
set local session_replication_role = origin;
update prov398 set ok = ok and zeus_projekt_tjanst_ta_398(903) is not null where nr = 20;

-- ---------------------------------------------------------------- 5. stängning när orsaken är borta
select set_config('request.jwt.claims', '', true);
set local session_replication_role = replica;
update agent_tasks set i_felko = false where id = '40100000-0000-4000-8000-0000000000a1';
update zeus_projekt_infra set status = 'klar' where project_id = '40100000-0000-4000-8000-000000000002';
set local session_replication_role = origin;
select zeus_projektpuls_398();
insert into prov398 select 21, '398:s ärenden stängs (lost) när orsaken är borta',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a1' and status = 'lost')
  and exists (select 1 from zeus_arende where signatur = 'projektpuls:infra:40100000-0000-4000-8000-000000000002' and status = 'lost');

-- ---------------------------------------------------------------- utfall
select event_type, data from agent_events where event_type like 'projektpuls398%';
select nr, ok, namn from prov398 order by nr;
do $$ declare n int; begin
  select count(*) into n from prov398 where ok is not true;
  if n > 0 or (select count(*) from prov398) <> 21 then
    raise exception '398: % av % prov föll', n, (select count(*) from prov398);
  end if;
end $$;
rollback;
