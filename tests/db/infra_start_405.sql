-- 405: beteendeprov för infrastarten. Körs i en transaktion som rullas tillbaka (tests/db/infra_start_405.sh), på en
-- driftlik bas med 262, 332 och 404 som i drift. Inga riktiga starter: zeus.moln_dispatch_av = 1, så
-- zeus_workflow_dispatch loggar läget av i zeus_start_logg utan HTTP. Strypningen prövas här som i drift, utan provets
-- flagga (zeus.infra_start_prov_405).
\set ON_ERROR_STOP 1
begin;
create temp table prov405 (nr int, namn text, ok boolean);
create temp table svar405 (namn text primary key, r jsonb);
select set_config('zeus.moln_dispatch_av', '1', true) is not null as av;
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');

-- ---------------------------------------------------------------- 1. tom kö
insert into svar405 values ('tom', zeus_infra_start_405('prov'));
insert into prov405 select 1, 'utan väntande projekt: tom_ko, ingen start',
  (select r from svar405 where namn = 'tom') = jsonb_build_object('start', false, 'orsak', 'tom_ko')
  and not exists (select 1 from zeus_start_logg where orsak = 'infra_405');

-- ---------------------------------------------------------------- fixturer
-- Vattenbygget (samma id som i drift) med mandat att publicera och en infrarad som väntar, inte importerad. Ett andra
-- projekt (b, äldst) utan mandat och ett tredje (c, nyast) med ett importerat repo, som infra_ta tar efter vattenbygget.
select set_config('request.jwt.claims',
  '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true) is not null as agare;
insert into board_projects (id, name, thesis, status) values
  ('6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'Dagens vattenstånd och badtemperatur (prov 405)', 'Prov för 405.', 'aktiv'),
  ('40500000-0000-4000-8000-0000000000b1', 'Prov 405 utan mandat', 'Prov för 405.', 'aktiv'),
  ('40500000-0000-4000-8000-0000000000c1', 'Prov 405 importerat', 'Prov för 405.', 'aktiv');
select set_config('zeus.ide_fn', '1', true) is not null as ide;
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id) values
  ('40500000-0000-4000-8000-0000000000a1', (select id from zeus_workspaces where slug = 'zeus'), 'Prov 405 vatten',
   '{"problem":"Prov för 405."}'::jsonb, 'import', 'godkand', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474');
insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
values ('6d8f06ac-8bd8-49dc-9570-92fe20ff4474', '40500000-0000-4000-8000-0000000000a1', null, null, 0, 0, 0, 0,
        array['publicera'], 'Prov för 405.', 'import');
select set_config('zeus.ide_fn', '', true) is not null as ide;
select set_config('request.jwt.claims', '', true) is not null as tom;
insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad, created_at, retry_at) values
  ('6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'dagens-vattenstand-och-bad', 'zeus-projekt/dagens-vattenstand-och-bad',
   'team_prov', 'vantar', false, now() - interval '3 hours', now() - interval '3 hours'),
  ('40500000-0000-4000-8000-0000000000b1', 'prov-405-b', 'zeus-projekt/prov-405-b', '', 'vantar', false,
   now() - interval '5 hours', now() - interval '5 hours'),
  ('40500000-0000-4000-8000-0000000000c1', 'prov-405-c', 'Carneteg/prov-405-c', '', 'vantar', true,
   now() - interval '1 hour', now() - interval '1 hour');

-- ---------------------------------------------------------------- 2. valet
insert into prov405 select 2, 'vattenbygget väljs; projektet utan mandat och det importerade repot väljs inte',
  zeus_infra_start_vantar_405() = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
  and zeus_projekt_bygg_tillatet('6d8f06ac-8bd8-49dc-9570-92fe20ff4474')
  and zeus_startklar_332('6d8f06ac-8bd8-49dc-9570-92fe20ff4474')
  and not zeus_projekt_bygg_tillatet('40500000-0000-4000-8000-0000000000b1');

-- ---------------------------------------------------------------- 3. samma projekt som zeus_projekt_infra_ta
-- infra_ta tar raden (som provisioneringen gör, med service_role) och väljer samma projekt; sedan rullas det tillbaka.
savepoint ta405;
select set_config('request.jwt.claims', '{"role":"service_role"}', true) is not null as sr;
select coalesce(zeus_projekt_infra_ta(405) ->> 'project_id', 'inget') as ta_projekt \gset
rollback to savepoint ta405;
insert into prov405 select 3, 'zeus_projekt_infra_ta tar samma projekt som 405 väljer',
  :'ta_projekt' = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
  and (select attempts from zeus_projekt_infra where project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474') = 0;

-- ---------------------------------------------------------------- 4. starten
insert into svar405 values ('start', zeus_infra_start_405('prov'));
insert into prov405 select 4, 'starten: dispatch av zeus-project-infrastructure.yml med orsak infra_405 och projektet som ref',
  (select r from svar405 where namn = 'start')
    = jsonb_build_object('start', true, 'skickad', false, 'project_id', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'::uuid)
  and (select count(*) from zeus_start_logg where workflow = 'zeus-project-infrastructure.yml' and orsak = 'infra_405'
         and ref = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474' and lage = 'av') = 1;

-- ---------------------------------------------------------------- 5. strypningen
insert into svar405 values ('igen', zeus_infra_start_405('prov'));
update zeus_start_logg set skapad_at = now() - interval '16 minutes' where orsak = 'infra_405';
insert into svar405 values ('efter16', zeus_infra_start_405('prov'));
insert into prov405 select 5, 'strypningen: ingen ny start inom 15 minuter, en ny efter',
  (select r ->> 'orsak' from svar405 where namn = 'igen') = 'nyligen'
  and (select (r ->> 'start')::boolean from svar405 where namn = 'efter16')
  and (select count(*) from zeus_start_logg where orsak = 'infra_405') = 2;

-- ---------------------------------------------------------------- 6. alla orsaker stryper, intervallet minst 5
update zeus_start_logg set skapad_at = now() - interval '1 hour' where orsak = 'infra_405';
select zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'underlag', 'annat-projekt') is not null as underlag;
insert into svar405 values ('underlag', zeus_infra_start_405('prov'));
update zeus_start_logg set skapad_at = now() - interval '4 minutes' where orsak = 'underlag';
insert into zeus_installningar (nyckel, varde, standard, typ, beskrivning)
values ('infra.start_intervall_min', '1'::jsonb, '15'::jsonb, 'heltal', 'Prov 405.');
insert into svar405 values ('minst5', zeus_infra_start_405('prov'));
update zeus_start_logg set skapad_at = now() - interval '6 minutes' where orsak = 'underlag';
insert into svar405 values ('efter6', zeus_infra_start_405('prov'));
insert into prov405 select 6, 'en start med orsak underlag (262) stryper också; inställningen gäller men aldrig under 5 minuter',
  (select r ->> 'orsak' from svar405 where namn = 'underlag') = 'nyligen'
  and (select r ->> 'orsak' from svar405 where namn = 'minst5') = 'nyligen'
  and (select (r ->> 'start')::boolean from svar405 where namn = 'efter6');

-- ---------------------------------------------------------------- 7. ordningen
-- Ett tidigare kontrollerat projekt kommer efter ett som aldrig har kontrollerats (checked_at nulls first).
update zeus_start_logg set skapad_at = now() - interval '1 hour';
update zeus_projekt_infra set checked_at = now() - interval '1 minute' where project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474';
update zeus_projekt_infra set importerad = false, created_at = now() where project_id = '40500000-0000-4000-8000-0000000000c1';
select set_config('request.jwt.claims',
  '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true) is not null as agare;
select set_config('zeus.ide_fn', '1', true) is not null as ide;
insert into zeus_ideer (id, workspace_id, titel, kort, kalla, status, project_id) values
  ('40500000-0000-4000-8000-0000000000a3', (select id from zeus_workspaces where slug = 'zeus'), 'Prov 405 c',
   '{"problem":"Prov för 405."}'::jsonb, 'import', 'godkand', '40500000-0000-4000-8000-0000000000c1');
insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
values ('40500000-0000-4000-8000-0000000000c1', '40500000-0000-4000-8000-0000000000a3', null, null, 0, 0, 0, 0,
        array['publicera'], 'Prov för 405.', 'import');
select set_config('zeus.ide_fn', '', true) is not null as ide;
select set_config('request.jwt.claims', '', true) is not null as tom;
insert into prov405 select 7, 'ordningen: checked_at nulls first, som zeus_projekt_infra_ta',
  zeus_infra_start_vantar_405() = '40500000-0000-4000-8000-0000000000c1';
update zeus_projekt_infra set status = 'klar' where project_id = '40500000-0000-4000-8000-0000000000c1';

-- ---------------------------------------------------------------- 8. nödstoppet
update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
insert into svar405 values ('nodstopp', zeus_infra_start_405('prov'));
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
insert into prov405 select 8, 'nödstoppet: ingen start',
  (select r from svar405 where namn = 'nodstopp') = jsonb_build_object('start', false, 'orsak', 'nodstopp');

-- ---------------------------------------------------------------- 9. taket
update zeus_projekt_infra set attempts = 6 where project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474';
create temp table logg405 as select count(*) as n from zeus_start_logg;
insert into svar405 values ('tak1', zeus_infra_start_405('cron'));
insert into svar405 values ('tak2', zeus_infra_start_405('cron'));
insert into prov405 select 9, 'taket: tak, ingen start, ett ärende hos claude som inte räknas upp',
  (select r ->> 'orsak' from svar405 where namn = 'tak1') = 'tak'
  and (select (r ->> 'arende_nytt')::boolean from svar405 where namn = 'tak1')
  and (select r ->> 'orsak' from svar405 where namn = 'tak2') = 'tak'
  and not (select (r ->> 'arende_nytt')::boolean from svar405 where namn = 'tak2')
  and (select count(*) from zeus_start_logg) = (select n from logg405)
  and (select count(*) from zeus_arende where kalla = 'infra_start') = 1
  and exists (select 1 from zeus_arende where kalla = 'infra_start' and ansvarig = 'claude' and antal = 1
                and status = 'oppen' and klass = 'incident' and migration = '405'
                and project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
                and signatur = 'infra405:tak:6d8f06ac-8bd8-49dc-9570-92fe20ff4474:6');

-- ---------------------------------------------------------------- 10. taket via inställningen
-- Ett stängt ärende för samma tak öppnas inte igen; en höjd gräns startar igen.
update zeus_arende set status = 'stangd', stangd_at = now() where kalla = 'infra_start';
insert into svar405 values ('tak3', zeus_infra_start_405('cron'));
insert into zeus_installningar (nyckel, varde, standard, typ, beskrivning)
values ('infra.start_max_forsok', '7'::jsonb, '6'::jsonb, 'heltal', 'Prov 405.');
insert into svar405 values ('hojd', zeus_infra_start_405('cron'));
insert into prov405 select 10, 'samma tak ger aldrig ett andra ärende; infra.start_max_forsok höjd ger en start',
  (select r ->> 'orsak' from svar405 where namn = 'tak3') = 'tak'
  and (select count(*) from zeus_arende where kalla = 'infra_start') = 1
  and (select (r ->> 'start')::boolean from svar405 where namn = 'hojd');

-- ---------------------------------------------------------------- 11. rättigheterna
insert into prov405 select 11, 'ingen API-roll kör starten eller valet',
  not has_function_privilege('anon', 'zeus_infra_start_405(text)', 'execute')
  and not has_function_privilege('authenticated', 'zeus_infra_start_405(text)', 'execute')
  and not has_function_privilege('service_role', 'zeus_infra_start_405(text)', 'execute')
  and not has_function_privilege('authenticated', 'zeus_infra_start_vantar_405()', 'execute')
  and not has_function_privilege('service_role', 'zeus_selftest_infra_start_405()', 'execute');

select nr, namn, ok from prov405 order by nr;
rollback;
