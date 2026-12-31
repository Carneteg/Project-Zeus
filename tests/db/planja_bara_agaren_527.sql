-- 527 på den driftlika basen: varje väg som i dag kan svara ja på ett plankort (408, 426 och 433) godkänner planen före 527
-- och låter den vänta på ägaren efter. Vägens egen bedömning ersätts med "inget hinder", så att provet gäller svaret och inte
-- reglerna; triggern på kortet, svaret, felfångsten och loggen är de riktiga. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims', '', true);
select set_config('zeus.moln_dispatch_av', '1', true);
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet', 'bygge.planera_auto', 'produktforslag.aktiv');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
-- Startgrinden (481) och läskvittot (383) prövas i egna prov.
alter table zeus_byggorder disable trigger a001_start_481;

create function pg_temp.prov527(p_vag text, p_svar text default null) returns text language plpgsql as $f$
declare
  pid uuid; pl uuid; k uuid; v_ide uuid; v text;
begin
  begin
    if p_vag = '408' then
      create or replace function public.zeus_agarkort_plan_hinder_408(p_kort uuid) returns text language sql as 'select null::text';
      create or replace function public.zeus_agarkort_ide_408(p uuid) returns jsonb language sql as
        $i$ select jsonb_build_object('ide_id', p, 'godkand_at', now(), 'kort', 'Prov 527') $i$;
    elsif p_vag = '426' then
      create or replace function public.zeus_teknisk_plan_jamfor_426(p_kort uuid) returns jsonb language sql as
        $i$ select '{"hinder":null,"omplanering":"0","version":2,"ersatt_version":1,"total_sek":1,"ersatt_kvar_sek":1}'::jsonb $i$;
    elsif p_vag = '433' then
      create or replace function public.zeus_produktforslag_plan_jamfor_433(p_kort uuid) returns jsonb language sql as
        $i$ select '{"hinder":null,"version":1,"forslag_version":1,"total_sek":1,"ram_kvar_sek":1}'::jsonb $i$;
    end if;
    insert into board_projects (name, thesis, status, phase, next_action) values ('Prov 527', 'Prov 527.', 'aktiv', 'Validering', 'Prov 527.') returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Prov 527', '{"problem": "Prov 527."}', 'import', 'godkand', pid) returning id into v_ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, godkand_at)
    values (pid, v_ide, 200, 0, 0, 0, '{}', 'Prov 527.', 'import', now());
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Sidan byggs.","klart_nar":["sidan svarar"],"sokvagar":["index.html"],"beror_pa":[],"klass":"koda-liten","uppskattad_sek":1}]',
            1, repeat('5', 64), 'forslag', 'Prov 527: en liten plan för provet.') returning id into pl;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, fragat_av, kategori, kostnad_sek)
    values ('ovrigt', 'Prov 527', 'Prov 527: ett plankort.', 'Ja.', 'Nej.', pid, 'zeus', 'riktning', 1) returning id into k;
    update zeus_agarbeslut set byggplan_id = pl where id = k;  -- här provar 408, 426 och 433 kortet
    if p_svar is not null then
      perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
      perform zeus_agarbeslut_svara(k, p_svar, null);
      perform set_config('request.jwt.claims', '', true);
    end if;
    select concat_ws('|', b.status, coalesce(b.svar, '-'), p.status, (select string_agg(e.data ->> 'utfall' || case when e.data ->> 'orsak' like '%527:%' then ' 527' when e.data ->> 'utfall' = 'fel' then ': ' || (e.data ->> 'orsak') else '' end, ',' order by e.id)
                        from agent_events e where e.data ->> 'agarbeslut_id' = k::text and e.data ->> 'utfall' in ('godkand', 'svarat', 'fel')),
                      case when b.status = 'misslyckad' then b.resultat end)
      into v from zeus_agarbeslut b join zeus_byggplaner p on p.id = b.byggplan_id where b.id = k;
    raise exception sqlstate 'P0527';
  exception when sqlstate 'P0527' then null;
  end;
  return v;
end $f$;
create function pg_temp.kolla(p_namn text, p_fick text, p_vantat text) returns void language plpgsql as $f$
begin
  if p_fick is distinct from p_vantat then raise exception '527: % gav %, väntat %', p_namn, p_fick, p_vantat; end if;
  raise notice '527 OK: %', p_namn;
end $f$;

select pg_temp.kolla('408 godkänner före 527', pg_temp.prov527('408'), 'verkstalld|ja|godkand|svarat');
select pg_temp.kolla('426 godkänner före 527', pg_temp.prov527('426'), 'verkstalld|ja|godkand|godkand');
select pg_temp.kolla('433 godkänner före 527', pg_temp.prov527('433'), 'verkstalld|ja|godkand|godkand');

\ir ../../supabase/migrations/527_planja_bara_agaren.sql

select pg_temp.kolla('408 väntar på ägaren', pg_temp.prov527('408'), 'vantar|-|forslag|fel 527');
select pg_temp.kolla('426 väntar på ägaren', pg_temp.prov527('426'), 'vantar|-|forslag|fel 527');
select pg_temp.kolla('433 väntar på ägaren', pg_temp.prov527('433'), 'vantar|-|forslag|fel 527');
select pg_temp.kolla('ägarens ja startar planen', pg_temp.prov527('ingen', 'ja'), 'verkstalld|ja|godkand');
select pg_temp.kolla('ägarens nej avslår planen', pg_temp.prov527('ingen', 'nej'), 'verkstalld|nej|avslagen');

create function pg_temp.svit(p_fn text) returns text language plpgsql as $f$
declare v text;
begin
  execute format('select count(*) filter (where ok is true) || ''/'' || count(*) from %I()', p_fn) into v;
  return v;
end $f$;
select pg_temp.kolla('självtestet', pg_temp.svit('zeus_selftest_planja_bara_agaren_527'), '2/2');
select pg_temp.kolla('408:s självtest', pg_temp.svit('zeus_selftest_agarkort_408'), '5/5');
select pg_temp.kolla('426:s självtest', pg_temp.svit('zeus_selftest_teknisk_plan_426'), '7/7');
select pg_temp.kolla('433:s självtest', pg_temp.svit('zeus_selftest_produktforslag_433'), '7/7');

-- Mutation: utan vakten fäller självtestet.
savepoint m;
alter table zeus_agarbeslut disable trigger zeus_agarbeslut_a527_vakt;
select pg_temp.kolla('mutation: utan vakten är självtestet rött', (pg_temp.svit('zeus_selftest_planja_bara_agaren_527') = '2/2')::text, 'false');
rollback to savepoint m;

-- Ingen API-roll kör funktionerna.
select pg_temp.kolla('inga API-rättigheter', (select count(*)::text from pg_proc p, unnest(array['anon', 'authenticated', 'service_role']) r
  where p.pronamespace = 'public'::regnamespace and p.proname like '%\_527' and has_function_privilege(r, p.oid, 'execute')), '0');

-- Återställningen: vägarna gäller igen och inget av 527 finns kvar.
\ir ../../supabase/rollback/527_planja_bara_agaren.sql
select pg_temp.kolla('efter återställningen godkänner 426 igen', pg_temp.prov527('426'), 'verkstalld|ja|godkand|godkand');
select pg_temp.kolla('inget kvar av 527', ((select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname like '%\_527')
  + (select count(*) from pg_trigger where not tgisinternal and tgname like '%527%'))::text, '0');
rollback;
