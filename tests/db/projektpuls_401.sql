-- 401: beteendeprov för projektpulsen och tjänsteregistret. Körs i en transaktion som rullas tillbaka
-- (tests/db/projektpuls_401.sh). Fixturer för andra tabeller läggs med session_replication_role = replica så att
-- deras egna vakter inte prövas här; 401:s egna rader skrivs bara genom 401:s funktioner.
\set ON_ERROR_STOP 1
begin;
create temp table prov401 (nr int, namn text, ok boolean);
create temp table ws401 as select (select id from zeus_workspaces where slug = 'zeus') as zeus,
                                  (select id from zeus_workspaces where slug = 'projekt') as projekt;

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
-- P1 butik (mandat salja, godkänd plan med kontaktformulär), P2 tyst, P3 pausad, P4 förslag, P5 negationer, P6 fält.
insert into board_projects (id, name, status, phase, created_at) values
  ('40100000-0000-4000-8000-000000000001', 'Prov 401 butik', 'aktiv', 'Bygge', now() - interval '30 days'),
  ('40100000-0000-4000-8000-000000000002', 'Prov 401 tyst', 'aktiv', 'Validering', now() - interval '30 days'),
  ('40100000-0000-4000-8000-000000000003', 'Prov 401 pausad', 'pausad', 'Pausat', now() - interval '30 days'),
  ('40100000-0000-4000-8000-000000000004', 'Prov 401 förslag', 'aktiv', 'Validering', now() - interval '30 days'),
  ('40100000-0000-4000-8000-000000000005', 'Prov 401 negationer', 'aktiv', 'Validering', now() - interval '30 days'),
  ('40100000-0000-4000-8000-000000000006', 'Prov 401 fält', 'aktiv', 'Validering', now() - interval '30 days');
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                kalla, acceptanskriterier)
values ('40100000-0000-4000-8000-000000000001', gen_random_uuid(), 300, 0, 0, '{salja}', 'import',
        '["Sidan har ett kontaktformulär som skickar e-post till ägaren", "Sidan visar tre produkter med pris", "Köpknappen leder till betalningen"]'::jsonb);
insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering) values
  ('40100000-0000-4000-8000-000000000001', 1, '[{"titel": "Butiken", "mal": "Produkter och köp"}]', 100, repeat('1', 64), 'godkand', 'prov 401 planfixtur'),
  ('40100000-0000-4000-8000-000000000004', 1, '[{"titel": "Kontaktformulär med e-post och inloggning"}]', 100, repeat('4', 64), 'forslag', 'prov 401 planfixtur'),
  ('40100000-0000-4000-8000-000000000005', 1,
   '[{"titel": "Statisk sida", "epost_inloggning_databas_api-nyckel": "Visa vattenstånd",
      "krav": ["Sidan kräver ingen inloggning och ingen databas", "Ingen e-post samlas in",
               "Använd inte någon API-nyckel", "Ingen egen domän behövs"]}]', 100, repeat('5', 64), 'godkand', 'prov 401 planfixtur'),
  ('40100000-0000-4000-8000-000000000006', 1,
   '[{"titel": "Medlemssida", "tjanster": ["supabase"], "mal": "Nyhetsbrev via e-post och egen domän"}]', 100,
   repeat('6', 64), 'klar', 'prov 401 planfixtur');
-- Felkön: ett uppdrag utan ärende, ett med ett öppet ärende som redan bär task_id, och ett i det pausade projektet.
insert into agent_tasks (id, goal, status, i_felko, felko_at, felko_orsak, projekt_id, created_at, completed_at, workspace_id,
                         styrkontrakt_version, styrkontrakt_sha256)
select x.*, (select zeus from ws401), 'zeus-governance-v2',
       '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd' from (values
  ('40100000-0000-4000-8000-0000000000a1'::uuid, '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000002] prov 401 felkö',
   'failed', true, now() - interval '3 hours', 'Felet går inte att lösa genom att köra igen.', null::uuid,
   now() - interval '40 hours', now() - interval '30 hours'),
  ('40100000-0000-4000-8000-0000000000a2', '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000002] prov 401 felkö med ärende',
   'failed', true, now() - interval '3 hours', 'x', null, now() - interval '40 hours', now() - interval '30 hours'),
  ('40100000-0000-4000-8000-0000000000a3', '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000002] prov 401 osäkert anrop',
   'failed', false, null::timestamptz, null, null, now() - interval '40 hours', now() - interval '30 hours'),
  ('40100000-0000-4000-8000-0000000000a4', '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-000000000003] prov 401 pausad felkö',
   'failed', true, now() - interval '3 hours', 'x', null, now() - interval '40 hours', now() - interval '30 hours')) x;
set local session_replication_role = origin;
select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'stoppvakt', 'signatur', 'prov401:a2',
  'rubrik', 'Prov 401 befintligt ärende', 'ansvarig', 'zeus', 'task_id', '40100000-0000-4000-8000-0000000000a2'));
set local session_replication_role = replica;
-- Infrastruktur som väntat i tre timmar (tyst och pausat projekt), och en klar rad med Vercel-projekt för butiken.
insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, created_at, vercel_project) values
  ('40100000-0000-4000-8000-000000000002', 'prov-401-tyst', 'zeus-projekt/prov-401-tyst', 'team_prov401', 'vantar',
   now() - interval '3 hours', null),
  ('40100000-0000-4000-8000-000000000003', 'prov-401-pausad', 'zeus-projekt/prov-401-pausad', 'team_prov401', 'vantar',
   now() - interval '3 hours', null),
  ('40100000-0000-4000-8000-000000000001', 'prov-401-butik', 'zeus-projekt/prov-401-butik', 'team_prov401', 'klar',
   now() - interval '3 days', 'prj_prov401');
-- Ett osäkert anrop med reservation 4,4430 kr.
insert into zeus_vaxel_log (id, workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, created_at)
values ('40100000-0000-4000-8000-0000000000b1', (select zeus from ws401),
        '40100000-0000-4000-8000-0000000000a3', 'skriva', 'prov401', 'prov401-modell', 'osaker', 4.4430,
        'prov401-modell: bokforing_misslyckades; reservation behålls; HTTP 200', now() - interval '20 hours'),
       ('40100000-0000-4000-8000-0000000000b2', (select zeus from ws401), null, 'skriva', 'prov401', 'prov401-modell',
        'osaker', 1.0000, 'prov401-modell: leverantorssvar_osakert', now() - interval '19 hours');
-- Ett ofullständigt senaste leveranskvitto (en timme gammalt) för butiken.
insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, mergad_sha, adress, status, saknas, created_at)
values (gen_random_uuid(), '40100000-0000-4000-8000-000000000001', 'lk-40100000000000a1', repeat('a', 40),
        'https://zeus-prov-401-butik.vercel.app', 'ofullstandig', '{webblasarprov}', now() - interval '1 hour');
-- Nycklar (Vault-stubben): Zeus egen Stripe-nyckel, en projektnyckel med fel etikett och två projektbundna nycklar.
insert into zeus_secrets (id, grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, aktiv, nyckel_satt_den)
values ('40100000-0000-4000-8000-0000000000c0', gen_random_uuid(), (select zeus from ws401), 'stripe',
        'projekt:40100000-0000-4000-8000-000000000001:stripe', vault.create_secret('sk_test_ZEUS_EGEN_401'), '_401', 'fungerar',
        true, now() - interval '2 days'),
       ('40100000-0000-4000-8000-0000000000c9', gen_random_uuid(), (select projekt from ws401), 'stripe',
        'projekt:40100000-0000-4000-8000-000000000002:stripe', vault.create_secret('sk_test_ANNAT_PROJEKT_401'), '_401',
        'fungerar', true, now() - interval '2 days'),
       ('40100000-0000-4000-8000-0000000000c1', gen_random_uuid(), (select projekt from ws401), 'stripe',
        'projekt:40100000-0000-4000-8000-000000000001:stripe', vault.create_secret('sk_test_PROV401_HEMLIGT_VARDE'), '_VARDE',
        'fungerar', true, now() - interval '1 day'),
       ('40100000-0000-4000-8000-0000000000c2', gen_random_uuid(), (select projekt from ws401), 'stripe',
        'projekt:40100000-0000-4000-8000-000000000001:stripe', vault.create_secret('sk_test_PROV401_NY_NYCKEL'), '_NYCK',
        'fungerar', true, now() - interval '1 hour'),
       ('40100000-0000-4000-8000-0000000000c3', gen_random_uuid(), (select zeus from ws401), 'vercel', 'Zeus Vercel',
        vault.create_secret('vercel_PROV401_TOKEN'), 'OKEN', 'fungerar', true, now() - interval '1 day');
set local session_replication_role = origin;

-- ---------------------------------------------------------------- 1. pulsen
select zeus_projektpuls_401();
insert into prov401 select 1, 'salja och kontaktformuläret i den godkända planens kriterier blir EN samlad ägarfråga',
  (select count(*) from zeus_agarbeslut where bunt = 'projektpuls:tjanster:40100000-0000-4000-8000-000000000001') = 1
  and exists (select 1 from zeus_agarbeslut b where b.bunt = 'projektpuls:tjanster:40100000-0000-4000-8000-000000000001'
                and b.status = 'vantar' and b.kategori = 'konto' and b.beslutsklass = 'agaratgard'
                and jsonb_array_length(b.alternativ) = 2)
  and (select array_agg(t.typ order by t.typ) from zeus_projekt_tjanst t join zeus_agarbeslut b on b.id = t.agarbeslut_id
        where t.project_id = '40100000-0000-4000-8000-000000000001' and t.status = 'fragad') = '{epost,stripe}';
insert into prov401 select 2, 'ett planförslag och fyra negationer ger 0 tjänster; JSON-nycklar räknas inte',
  not exists (select 1 from zeus_projekt_tjanst where project_id in ('40100000-0000-4000-8000-000000000004',
                                                                     '40100000-0000-4000-8000-000000000005'))
  and not exists (select 1 from zeus_agarbeslut where bunt in ('projektpuls:tjanster:40100000-0000-4000-8000-000000000004',
                                                               'projektpuls:tjanster:40100000-0000-4000-8000-000000000005'));
insert into prov401 select 3, 'planens strukturerade fält tjanster går före fritexten',
  (select array_agg(typ) from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-000000000006') = '{supabase}';
insert into prov401 select 4, 'felkö utan ärende ger ett ärende med task_id; ett befintligt ärende återanvänds',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a1'
            and task_id = '40100000-0000-4000-8000-0000000000a1' and project_id = '40100000-0000-4000-8000-000000000002')
  and not exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a2');
insert into prov401 select 5, 'infrastruktur som väntat över två timmar ger ett ärende',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:infra:40100000-0000-4000-8000-000000000002');
insert into prov401 select 6, 'ett pausat projekt med felkö och infrastruktur som väntar ger 0 ärenden',
  not exists (select 1 from zeus_arende where project_id = '40100000-0000-4000-8000-000000000003')
  and not exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a4');
insert into prov401 select 7, 'osäker reservation ger en ägarfråga med belopp och RPC-väg (också utan projekt)',
  exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40100000-0000-4000-8000-0000000000b1'
            and status = 'vantar' and kostnad_sek = 4.4430 and kategori = 'pengar_ut'
            and forklaring like '%zeus_avstamning_agare_401%' and project_id = '40100000-0000-4000-8000-000000000002')
  and exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40100000-0000-4000-8000-0000000000b2'
                and project_id is null);
insert into prov401 select 8, 'ofullständigt kvitto utan uppföljning ger ett ärende',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:kvitto:40100000-0000-4000-8000-000000000001');
insert into prov401 select 9, 'tysta projekt utan något annat får ett stillhetsärende; butiken (väntande fråga) inget',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:still:40100000-0000-4000-8000-000000000005'
            and ansvarig = 'claude' and status = 'oppen')
  and not exists (select 1 from zeus_arende where signatur = 'projektpuls:still:40100000-0000-4000-8000-000000000001');

-- Ingen flod: en andra körning öppnar inget nytt och ställer ingen ny fråga.
create temp table fore401 as select (select count(*) from zeus_arende where kalla = 'projektpuls') a,
                                    (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:%') b;
create temp table korning401 as select zeus_projektpuls_401() as r;
insert into prov401 select 10, 'en andra körning öppnar inget nytt (nya = 0) och samma orsak ger aldrig två öppna ärenden',
  (select (r ->> 'nya')::int from korning401) = 0
  and (select count(*) from zeus_arende where kalla = 'projektpuls') = (select a from fore401)
  and (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:%') = (select b from fore401)
  and not exists (select 1 from zeus_arende where kalla = 'projektpuls' and status in ('oppen', 'pagar')
                   group by signatur having count(*) > 1);

-- ---------------------------------------------------------------- 2. rättigheter
select set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon.annan@example.com"}', true);
do $$ begin
  perform zeus_avstamning_agare_401('40100000-0000-4000-8000-0000000000b1', null, false);
  insert into prov401 values (11, 'någon annan än ägaren kan inte stämma av', false);
exception when others then
  insert into prov401 values (11, 'någon annan än ägaren kan inte stämma av', sqlerrm like '%bara ägaren%');
end $$;
do $$ begin
  set local session_replication_role = origin;
  insert into zeus_projekt_tjanst (project_id, typ, kalla, motivering)
  values ('40100000-0000-4000-8000-000000000002', 'stripe', 'agare', 'direkt insättning');
  insert into prov401 values (12, 'registret kan inte skrivas direkt', false);
exception when others then
  insert into prov401 values (12, 'registret kan inte skrivas direkt', sqlerrm like '%401:s funktioner%');
end $$;
insert into prov401 select 13, 'API-rollerna kan inte läsa en hemlighet eller köra pulsen',
  not has_function_privilege('authenticated', 'zeus_projekt_tjanst_varde_401(uuid,uuid,bigint)', 'EXECUTE')
  and not has_function_privilege('anon', 'zeus_projekt_tjanst_ta_401(bigint)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'zeus_projektpuls_401()', 'EXECUTE');

-- ---------------------------------------------------------------- 3. ägarens svar och koppling
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
do $$ begin
  perform zeus_avstamning_agare_401('40100000-0000-4000-8000-0000000000b2', 5.00, false);
  insert into prov401 values (14, 'ett belopp över reservationen kräver den uttryckliga flaggan', false);
exception when others then
  insert into prov401 values (14, 'ett belopp över reservationen kräver den uttryckliga flaggan',
                              sqlerrm like '%över reservationen%');
end $$;
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where bunt = 'projektpuls:avst:40100000-0000-4000-8000-0000000000b1';
insert into prov401 select 15, 'ja på avstämningen bokför hela reservationen och loggar knappens väg',
  (select status = 'klar' and kostnad_sek = 4.4430 from zeus_vaxel_log where id = '40100000-0000-4000-8000-0000000000b1')
  and exists (select 1 from agent_events where event_type = 'avstamning_agare_401'
                and data ->> 'anrop_id' = '40100000-0000-4000-8000-0000000000b1');
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where bunt = 'projektpuls:tjanster:40100000-0000-4000-8000-000000000001' and status = 'vantar';
insert into prov401 select 16, 'ja på den samlade frågan sätter vantar_agare för alla dess tjänster',
  (select array_agg(distinct status) from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-000000000001')
  = '{vantar_agare}';
update zeus_agarbeslut set status = 'nej', besvarad_at = now()
 where bunt = 'projektpuls:tjanster:40100000-0000-4000-8000-000000000006' and status = 'vantar';
insert into prov401 select 17, 'nej avböjer tjänsterna och ger ett planeringsärende hos claude',
  exists (select 1 from zeus_projekt_tjanst t join zeus_arende a on a.signatur = 'projektpuls:avbojd:' || t.agarbeslut_id
           where t.project_id = '40100000-0000-4000-8000-000000000006' and t.typ = 'supabase' and t.status = 'avbojd'
             and a.ansvarig = 'claude');
create temp table stripe401 as select id from zeus_projekt_tjanst
 where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'stripe';
do $$ declare n int := 0; f text; begin
  foreach f in array array['40100000-0000-4000-8000-0000000000c0', '40100000-0000-4000-8000-0000000000c9'] loop
    begin
      perform zeus_projekt_tjanst_koppla_401((select id from stripe401), f::uuid);
    exception when others then
      if sqlerrm like '%inte bunden till projektet%' then n := n + 1; end if;
    end;
  end loop;
  insert into prov401 values (18, 'Zeus egen nyckel och ett annat projekts nyckel kan inte kopplas', n = 2);
end $$;
do $$ begin
  perform zeus_projekt_tjanst_koppla_401((select id from zeus_projekt_tjanst
    where project_id = '40100000-0000-4000-8000-000000000001' and typ = 'epost'), '40100000-0000-4000-8000-0000000000c1');
  insert into prov401 values (19, 'en nyckel av fel slag kopplas inte', false);
exception when others then
  insert into prov401 values (19, 'en nyckel av fel slag kopplas inte', sqlerrm like '%fel slag%');
end $$;
select zeus_projekt_tjanst_koppla_401((select id from stripe401), '40100000-0000-4000-8000-0000000000c1');
insert into prov401 select 20, 'ägaren kopplar den projektbundna Stripe-nyckeln: klar med Vault-referens',
  exists (select 1 from zeus_projekt_tjanst where id = (select id from stripe401)
            and status = 'klar' and secret_id = '40100000-0000-4000-8000-0000000000c1');

-- ---------------------------------------------------------------- 4. Vercel-miljön med lease
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
create temp table jobb401 as select zeus_projekt_tjanst_ta_401(901) as j;
insert into prov401 select 21, 'molnet tar den kopplade tjänsten med lease',
  (select j ->> 'env_namn' = 'STRIPE_SECRET_KEY' and j ->> 'vercel_project' = 'prj_prov401'
          and j ->> 'team_id' = 'team_prov401' and not (j::text like '%PROV401_HEMLIGT%') from jobb401);
create temp table varde401 as
  select zeus_projekt_tjanst_varde_401((select (j ->> 'tjanst_id')::uuid from jobb401),
                                       (select (j ->> 'lease')::uuid from jobb401), 901) as v,
         zeus_projekt_tjanst_nyckel_401((select (j ->> 'tjanst_id')::uuid from jobb401),
                                        (select (j ->> 'lease')::uuid from jobb401), 901) as n;
insert into prov401 select 22, 'hemligheten och Vercel-nyckeln lämnas med rätt lease; båda läsningarna granskas utan värde',
  (select v from varde401) = 'sk_test_PROV401_HEMLIGT_VARDE' and (select n from varde401) = 'vercel_PROV401_TOKEN'
  and exists (select 1 from zeus_secret_audit where secret_id = '40100000-0000-4000-8000-0000000000c1'
                and handling = 'läst för projektets Vercel-miljö')
  and exists (select 1 from zeus_secret_audit where secret_id = '40100000-0000-4000-8000-0000000000c3'
                and aktor = 'molnet (provision, 401)')
  and not exists (select 1 from zeus_secret_audit where coalesce(detalj, '') ~ '(HEMLIGT|TOKEN)')
  and not exists (select 1 from agent_events where data::text ~ '(HEMLIGT|PROV401_TOKEN)');
do $$ begin
  perform zeus_projekt_tjanst_varde_401((select (j ->> 'tjanst_id')::uuid from jobb401), gen_random_uuid(), 901);
  insert into prov401 values (23, 'fel lease ger ingen hemlighet', false);
exception when others then
  insert into prov401 values (23, 'fel lease ger ingen hemlighet', sqlerrm like '%lease%');
end $$;
select zeus_projekt_tjanst_resultat_401((select (j ->> 'tjanst_id')::uuid from jobb401),
                                        (select (j ->> 'lease')::uuid from jobb401), 901, '{"ok": true}');
insert into prov401 select 24, 'satt miljö tas inte igen; en roterad nyckel sätts om',
  zeus_projekt_tjanst_ta_401(902) is null;
set local session_replication_role = replica;
update zeus_secrets set nyckel_satt_den = now() where id = '40100000-0000-4000-8000-0000000000c1';
set local session_replication_role = origin;
create temp table jobb401b as select zeus_projekt_tjanst_ta_401(903) as j;
update prov401 set ok = ok and (select j from jobb401b) is not null where nr = 24;
-- En ny koppling under en pågående lease gör leasen ogiltig.
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
select zeus_projekt_tjanst_koppla_401((select id from stripe401), '40100000-0000-4000-8000-0000000000c2');
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
do $$ begin
  perform zeus_projekt_tjanst_varde_401((select (j ->> 'tjanst_id')::uuid from jobb401b),
                                        (select (j ->> 'lease')::uuid from jobb401b), 903);
  insert into prov401 values (25, 'en ny koppling avslutar den pågående leasen', false);
exception when others then
  insert into prov401 values (25, 'en ny koppling avslutar den pågående leasen', sqlerrm like '%lease%');
end $$;

-- ---------------------------------------------------------------- 5. stängning när orsaken är borta
select set_config('request.jwt.claims', '', true);
set local session_replication_role = replica;
update agent_tasks set i_felko = false where id = '40100000-0000-4000-8000-0000000000a1';
update zeus_projekt_infra set status = 'klar' where project_id = '40100000-0000-4000-8000-000000000002';
set local session_replication_role = origin;
select zeus_projektpuls_401();
insert into prov401 select 26, '401:s ärenden stängs (lost) när orsaken är borta',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-0000000000a1' and status = 'lost')
  and exists (select 1 from zeus_arende where signatur = 'projektpuls:infra:40100000-0000-4000-8000-000000000002' and status = 'lost');

-- ---------------------------------------------------------------- 6. negationsfiltret och frågans text
insert into prov401 select 27, 'negationer, satsgränser, efterföljande "behövs ej" och engelska nyckelord',
  not zeus_projekt_tjanst_traff_401('behöver ej databas', 'databas|database|inloggning|login')
  and not zeus_projekt_tjanst_traff_401('saknar databas', 'databas|database|inloggning|login')
  and not zeus_projekt_tjanst_traff_401('inloggning behövs ej', 'databas|database|inloggning|login')
  and not zeus_projekt_tjanst_traff_401('no login', 'databas|database|inloggning|login')
  and zeus_projekt_tjanst_traff_401('login required', 'inloggning|logga in|användarkonto|databas|supabase|login|log in|sign in|user account|database')
  and zeus_projekt_tjanst_traff_401('ingen betalning, men e-post till ägaren', 'kontaktformulär|formulär|e-post|epost|mejl|e-?mail')
  and not zeus_projekt_tjanst_traff_401('ingen betalning, men e-post till ägaren', 'betalning|betallänk|kassa|payment|checkout|stripe')
  and zeus_projekt_tjanst_traff_401('ingen inloggning. kontaktformulär finns', 'kontaktformulär|formulär|e-post|epost|mejl|e-?mail')
  and not zeus_projekt_tjanst_traff_401('a database is not required', 'databas|database');
insert into prov401 select 29, 'hela ord, sex ords fönster, don''t/nobody: inga falska träffar',
  not zeus_projekt_tjanst_traff_401('betalning via swish', 'betallänk(?:en|ar)?|kassa(?:n)?|checkout|stripe|payment links?')
  and not zeus_projekt_tjanst_traff_401('betalningsvillkor', 'betallänk(?:en|ar)?|kassa(?:n)?|checkout|stripe|payment links?')
  and not zeus_projekt_tjanst_traff_401('kassaflöde', 'betallänk(?:en|ar)?|kassa(?:n)?|checkout|stripe|payment links?')
  and zeus_projekt_tjanst_traff_401('köp via betallänken', 'betallänk(?:en|ar)?|kassa(?:n)?|checkout|stripe|payment links?')
  and not zeus_projekt_tjanst_traff_401('utan några som helst krav på inloggning', 'inloggning(?:en|ar)?|login|databas(?:en|er)?')
  and not zeus_projekt_tjanst_traff_401('nobody needs login', 'inloggning(?:en|ar)?|login|databas(?:en|er)?')
  and not zeus_projekt_tjanst_traff_401('don''t need login', 'inloggning(?:en|ar)?|login|databas(?:en|er)?')
  and zeus_projekt_tjanst_traff_401('data sparas i databasen', 'inloggning(?:en|ar)?|login|databas(?:en|er)?')
  and not zeus_projekt_tjanst_traff_401('e-postadress visas för kontakt', 'e-post(?:en)?|epost(?:en)?|mejl(?:et|en)?|e-?mails?')
  -- "notifications by email" är en riktig träff: aviseringar per e-post kräver en e-postleverantör.
  and zeus_projekt_tjanst_traff_401('notifications by email', 'e-post(?:en)?|epost(?:en)?|mejl(?:et|en)?|e-?mails?')
  -- Ett mönster med grupper följt av "behövs ej" (den efterföljande kontexten är alltid sista gruppen).
  and not zeus_projekt_tjanst_traff_401('databasen behövs ej', 'inloggning(?:en|ar)?|logga in|databas(?:en|er)?|login')
  and not zeus_projekt_tjanst_traff_401('kräver inte inloggning och databas behövs ej',
        'inloggning(?:en|ar)?|logga in|databas(?:en|er)?|login')
  and not zeus_projekt_tjanst_traff_401('databasen behövs ej', 'inloggning(en|ar)?|logga in|databas(en|er)?|login')
  and not zeus_projekt_tjanst_traff_401('dont need login', 'inloggning(?:en|ar)?|login|databas(?:en|er)?')
  -- Granskarens fyra meningar: konjunktionen avslutar fönstret, och "inte bara ... utan" är ingen negation.
  and zeus_projekt_tjanst_traff_401('inte bara en landningssida utan också inloggning för kunder',
        'inloggning(?:en|ar)?|logga in|användarkonto(?:t|n)?|databas(?:en|er)?|login')
  and zeus_projekt_tjanst_traff_401('sidan ska inte vara långsam och ha ett kontaktformulär',
        'kontaktformulär(?:et|en)?|formulär(?:et|en)?|nyhetsbrev(?:et)?|e-post(?:en)?')
  and zeus_projekt_tjanst_traff_401('ingen reklam på sidan men ett nyhetsbrev',
        'kontaktformulär(?:et|en)?|formulär(?:et|en)?|nyhetsbrev(?:et)?|e-post(?:en)?')
  and zeus_projekt_tjanst_traff_401('kunden kan inte logga in men får nyhetsbrev',
        'kontaktformulär(?:et|en)?|formulär(?:et|en)?|nyhetsbrev(?:et)?|e-post(?:en)?')
  and not zeus_projekt_tjanst_traff_401('kunden kan inte logga in men får nyhetsbrev',
        'inloggning(?:en|ar)?|logga in|användarkonto(?:t|n)?|databas(?:en|er)?|login')
  and not zeus_projekt_tjanst_traff_401('kräver ingen inloggning och ingen databas',
        'inloggning(?:en|ar)?|logga in|användarkonto(?:t|n)?|databas(?:en|er)?|login');
insert into prov401 select 28, 'frågan säger exakt vad ägaren gör: slaget, etiketten och att Zeus kopplar själv inom en timme',
  exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:tjanster:40100000-0000-4000-8000-000000000001'
            and vid_ja like '%etiketten projekt:40100000-0000-4000-8000-000000000001%' and vid_ja like '%slaget stripe%'
            and vid_ja like '%slaget annan%' and vid_ja like '%inom en timme%' and vid_ja like '%Ingen SQL%');

-- ---------------------------------------------------------------- utfall
select nr, ok, namn from prov401 order by nr;
do $$ declare n int; begin
  select count(*) into n from prov401 where ok is not true;
  if n > 0 or (select count(*) from prov401) <> 29 then
    raise exception '401: % av % prov föll', n, (select count(*) from prov401);
  end if;
end $$;
rollback;

-- ================================================================ kvoten: 25 stillastående projekt
-- Kvoten (20 per del) får inte svälta felkö-, infrastruktur- eller avstämningsdelen, och projekt 21–25 får sina
-- ärenden i nästa körning eftersom en uppräkning aldrig räknas mot kvoten.
begin;
create temp table kvot401 (nr int, namn text, ok boolean);
set local session_replication_role = replica;
insert into board_projects (id, name, status, phase, created_at)
select ('40100000-0000-4000-8000-1000000000' || lpad(g::text, 2, '0'))::uuid, 'Prov 401 still ' || g, 'aktiv',
       'Validering', now() - interval '60 days' + make_interval(secs => g)
  from generate_series(1, 25) g;
insert into agent_tasks (id, goal, status, i_felko, felko_at, felko_orsak, created_at, completed_at, workspace_id,
                         styrkontrakt_version, styrkontrakt_sha256)
values ('40100000-0000-4000-8000-1000000000f1', '[TEXTLÄGE] [BYGGPLAN 40100000-0000-4000-8000-100000000025] prov 401 kvot felkö',
        'failed', true, now() - interval '3 hours', 'x', now() - interval '40 hours', now() - interval '30 hours',
        (select id from zeus_workspaces where slug = 'zeus'), 'zeus-governance-v2',
        '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd');
insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, created_at)
values ('40100000-0000-4000-8000-100000000024', 'prov-401-kvot', 'zeus-projekt/prov-401-kvot', 'team_prov401', 'vantar',
        now() - interval '3 hours');
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, created_at)
values ('40100000-0000-4000-8000-1000000000b1', (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov401',
        'prov401-modell', 'osaker', 2.0, now() - interval '5 hours');
set local session_replication_role = origin;
select zeus_projektpuls_401();
insert into kvot401 select 1, 'första körningen: felkö, infrastruktur och avstämning trots 25 stillastående projekt',
  exists (select 1 from zeus_arende where signatur = 'projektpuls:felko:40100000-0000-4000-8000-1000000000f1')
  and exists (select 1 from zeus_arende where signatur = 'projektpuls:infra:40100000-0000-4000-8000-100000000024')
  and exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40100000-0000-4000-8000-1000000000b1');
insert into kvot401 select 2, 'första körningen: högst 20 nya stillhetsärenden',
  (select count(*) from zeus_arende where signatur like 'projektpuls:still:%') <= 20
  and (select count(*) from zeus_arende where signatur like 'projektpuls:still:40100000-0000-4000-8000-1000000000%') >= 1;
select zeus_projektpuls_401();
insert into kvot401 select 3, 'andra körningen: alla 25 projekt har ett öppet ärende',
  (select count(*) from board_projects b where b.id::text like '40100000-0000-4000-8000-1000000000%'
     and exists (select 1 from zeus_arende a where a.project_id = b.id and a.status in ('oppen', 'pagar'))) = 25;
select nr, ok, namn from kvot401 order by nr;
do $$ declare n int; begin
  select count(*) into n from kvot401 where ok is not true;
  if n > 0 or (select count(*) from kvot401) <> 3 then
    raise exception '401 kvot: % av % prov föll', n, (select count(*) from kvot401);
  end if;
end $$;
rollback;

-- ================================================================ automatisk koppling efter ägarens ja
-- A: exakt en projektbunden nyckel ger koppling. B: två kandidater ger ingen koppling men en fråga. C: bara en nyckel i
-- Zeus arbetsyta (med rätt etikett) ger ingen koppling.
begin;
create temp table auto401 (nr int, namn text, ok boolean);
set local session_replication_role = replica;
insert into board_projects (id, name, status, phase, created_at)
select ('40100000-0000-4000-8000-2000000000' || x)::uuid, 'Prov 401 auto ' || x, 'aktiv', 'Bygge', now() - interval '10 days'
  from unnest(array['0a', '0b', '0c']) x;
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kalla)
select ('40100000-0000-4000-8000-2000000000' || x)::uuid, gen_random_uuid(), 300, 0, 0, '{salja}', 'import'
  from unnest(array['0a', '0b', '0c']) x;
insert into zeus_secrets (id, grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, aktiv, nyckel_satt_den)
select ('40100000-0000-4000-8000-2000000000' || k)::uuid, gen_random_uuid(),
       (select id from zeus_workspaces where slug = w), 'stripe', 'projekt:40100000-0000-4000-8000-2000000000' || p || ':stripe',
       vault.create_secret('sk_test_AUTO401_' || k), right(k, 4), 'fungerar', true, now() - interval '1 hour'
  from (values ('a1', '0a', 'projekt'), ('b1', '0b', 'projekt'), ('b2', '0b', 'projekt'), ('c1', '0c', 'zeus')) v(k, p, w);
set local session_replication_role = origin;
select zeus_projektpuls_401();
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where bunt like 'projektpuls:tjanster:40100000-0000-4000-8000-2000000000%' and status = 'vantar';
select set_config('request.jwt.claims', '', true);
select zeus_projektpuls_401();
insert into auto401 select 1, 'en kandidat: pulsen kopplar den projektbundna nyckeln utan SQL från ägaren',
  exists (select 1 from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000a' and typ = 'stripe'
            and status = 'klar' and secret_id = '40100000-0000-4000-8000-2000000000a1');
insert into auto401 select 2, 'två kandidater: ingen koppling men en fråga om vilken nyckel som gäller',
  exists (select 1 from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000b' and typ = 'stripe'
            and status = 'vantar_agare' and secret_id is null)
  and exists (select 1 from zeus_agarbeslut b join zeus_projekt_tjanst t on b.bunt = 'projektpuls:nyckelval:' || t.id
               where t.project_id = '40100000-0000-4000-8000-20000000000b' and b.status = 'vantar' and b.kategori = 'nyckel');
insert into auto401 select 3, 'en nyckel i Zeus arbetsyta kopplas aldrig',
  exists (select 1 from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000c' and typ = 'stripe'
            and status = 'vantar_agare' and secret_id is null);
-- En tredje körning ställer ingen ny nyckelfråga.
select zeus_projektpuls_401();
insert into auto401 select 4, 'nyckelfrågan ställs bara en gång',
  (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:nyckelval:%') = 1;
-- Efter ägarens svar ställs den inte om så länge kandidaterna är desamma; en ny kandidat ger en ny fråga.
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
update zeus_agarbeslut set status = 'nej', besvarad_at = now() where bunt like 'projektpuls:nyckelval:%' and status = 'vantar';
select set_config('request.jwt.claims', '', true);
select zeus_projektpuls_401();
insert into auto401 select 5, 'efter ett svar ställs nyckelfrågan inte om med samma kandidater',
  (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:nyckelval:%') = 1;
set local session_replication_role = replica;
insert into zeus_secrets (id, grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, aktiv, nyckel_satt_den)
values ('40100000-0000-4000-8000-2000000000b3', gen_random_uuid(), (select id from zeus_workspaces where slug = 'projekt'),
        'stripe', 'projekt:40100000-0000-4000-8000-20000000000b:stripe', vault.create_secret('sk_test_AUTO401_b3'), '0_b3',
        'fungerar', true, now());
set local session_replication_role = origin;
select zeus_projektpuls_401();
insert into auto401 select 6, 'en ändrad kandidatmängd ger en ny fråga',
  (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:nyckelval:%' and status = 'vantar') = 1
  and (select count(*) from zeus_agarbeslut where bunt like 'projektpuls:nyckelval:%') = 2;
-- Slaget annan: e-post och en extern nyckel kopplas var och en till sin egen tjänst via etiketten; en nyckel i en grupp
-- med en aktiv rad i Zeus arbetsyta kopplas aldrig.
set local session_replication_role = replica;
insert into board_projects (id, name, status, phase, created_at) values
  ('40100000-0000-4000-8000-20000000000d', 'Prov 401 annan', 'aktiv', 'Bygge', now() - interval '10 days'),
  ('40100000-0000-4000-8000-20000000000e', 'Prov 401 zeusgrupp', 'aktiv', 'Bygge', now() - interval '10 days');
insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kalla,
                                budget_utskick_sek)
values ('40100000-0000-4000-8000-20000000000d', gen_random_uuid(), 300, 0, 0, '{utskick}', 'import', 100),
       ('40100000-0000-4000-8000-20000000000e', gen_random_uuid(), 300, 0, 0, '{salja}', 'import', 0);
insert into zeus_secrets (id, grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, aktiv, nyckel_satt_den)
values ('40100000-0000-4000-8000-2000000000d1', gen_random_uuid(), (select id from zeus_workspaces where slug = 'projekt'),
        'annan', 'projekt:40100000-0000-4000-8000-20000000000d:epost', vault.create_secret('epost_AUTO401_d1'), '0_d1',
        'fungerar', true, now()),
       ('40100000-0000-4000-8000-2000000000d2', gen_random_uuid(), (select id from zeus_workspaces where slug = 'projekt'),
        'annan', 'projekt:40100000-0000-4000-8000-20000000000d:api:karta', vault.create_secret('karta_AUTO401_d2'), '0_d2',
        'fungerar', true, now()),
       ('40100000-0000-4000-8000-2000000000e1', '40100000-0000-4000-8000-2000000000e9', (select id from zeus_workspaces where slug = 'projekt'),
        'stripe', 'projekt:40100000-0000-4000-8000-20000000000e:stripe', vault.create_secret('sk_test_AUTO401_e1'), '0_e1',
        'fungerar', true, now()),
       ('40100000-0000-4000-8000-2000000000e0', '40100000-0000-4000-8000-2000000000e9', (select id from zeus_workspaces where slug = 'zeus'),
        'stripe', 'Zeus Stripe', vault.create_secret('sk_test_AUTO401_e0'), '0_e0', 'fungerar', true, now());
set local session_replication_role = origin;
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select zeus_projekt_tjanst_begar_401('40100000-0000-4000-8000-20000000000d', 'extern_api_nyckel', 'karta', 'Kartan kräver en API-nyckel.');
select set_config('request.jwt.claims', '', true);
select zeus_projektpuls_401();
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
insert into auto401 select 7, 'frågan visar den exakta etiketten för varje tjänst',
  exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:tjanster:40100000-0000-4000-8000-20000000000d'
            and status = 'vantar' and vid_ja like '%projekt:40100000-0000-4000-8000-20000000000d:epost%'
            and vid_ja like '%projekt:40100000-0000-4000-8000-20000000000d:api:karta%');
update zeus_agarbeslut set status = 'ja', besvarad_at = now()
 where bunt in ('projektpuls:tjanster:40100000-0000-4000-8000-20000000000d',
                'projektpuls:tjanster:40100000-0000-4000-8000-20000000000e') and status = 'vantar';
select set_config('request.jwt.claims', '', true);
select zeus_projektpuls_401();
insert into auto401 select 8, 'e-postnyckeln kopplas bara till e-post och kartnyckeln bara till den externa tjänsten',
  (select secret_id from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000d' and typ = 'epost')
    = '40100000-0000-4000-8000-2000000000d1'
  and (select secret_id from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000d'
         and typ = 'extern_api_nyckel' and namn = 'karta') = '40100000-0000-4000-8000-2000000000d2'
  and (select env_namn from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000d'
         and typ = 'extern_api_nyckel') = 'KARTA_API_KEY';
insert into auto401 select 9, 'en nyckelgrupp med en aktiv rad i Zeus arbetsyta kopplas aldrig',
  exists (select 1 from zeus_projekt_tjanst where project_id = '40100000-0000-4000-8000-20000000000e' and typ = 'stripe'
            and status = 'vantar_agare' and secret_id is null);
do $$ begin
  perform zeus_projekt_tjanst_koppla_401((select id from zeus_projekt_tjanst
    where project_id = '40100000-0000-4000-8000-20000000000e' and typ = 'stripe'), '40100000-0000-4000-8000-2000000000e1');
  update auto401 set ok = false where nr = 9;
exception when others then
  update auto401 set ok = ok and sqlerrm like '%inte bunden%' where nr = 9;
end $$;
-- Beslutsköns detaljer är ofta fri text: pulsen får inte krascha på dem, oavsett plan.
set local session_replication_role = replica;
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, detaljer)
values ('ovrigt', 'Prov 401 fri text', 'Detaljerna är inte JSON.', 'Prov ja', 'Prov nej', 'zeus', 'vantar', null, 'fri text, inte json'),
       ('ovrigt', 'Prov 401 trasig', 'Detaljerna ser ut som JSON men är trasiga.', 'Prov ja', 'Prov nej', 'zeus', 'nej',
        (select 'projektpuls:nyckelval:' || id from zeus_projekt_tjanst
          where project_id = '40100000-0000-4000-8000-20000000000b' and typ = 'stripe'), '{trasig'),
       ('ovrigt', 'Prov 401 fri text 2', 'Detaljerna är inte JSON.', 'Prov ja', 'Prov nej', 'zeus', 'vantar',
        (select 'projektpuls:nyckelval:' || id from zeus_projekt_tjanst
          where project_id = '40100000-0000-4000-8000-20000000000b' and typ = 'stripe'), 'Kandidaterna: tre nycklar');
set local session_replication_role = origin;
set local enable_indexscan = off;
set local enable_bitmapscan = off;
set local enable_seqscan = on;
create temp table json401 as select zeus_projektpuls_401() as r;
reset enable_indexscan;
reset enable_bitmapscan;
insert into auto401 select 10, 'detaljer som inte är JSON kraschar inte pulsen, också med en annan plan',
  (select (r ->> 'fel')::int from json401) = 0
  and zeus_projekt_tjanst_json_401('fri text') is null and zeus_projekt_tjanst_json_401('{trasig') is null
  and zeus_projekt_tjanst_json_401('{"a": 1}') = '{"a": 1}'::jsonb
  -- Ett mål med projektets id i versaler hittar projektet.
  and zeus_projektpuls_projekt_401(null, null, '[TEXTLÄGE] prov ' || upper('40100000-0000-4000-8000-20000000000a'))
      = '40100000-0000-4000-8000-20000000000a';
select nr, ok, namn from auto401 order by nr;
do $$ declare n int; begin
  select count(*) into n from auto401 where ok is not true;
  if n > 0 or (select count(*) from auto401) <> 10 then
    raise exception '401 auto: % av % prov föll', n, (select count(*) from auto401);
  end if;
end $$;
rollback;
