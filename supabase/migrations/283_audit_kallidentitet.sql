-- 283: veckopunkt 4, ägaruppdrag #143/6759058328 punkt 3.
-- Driftordning: kräver 194.
-- Externkontrollens betrodda ursprung kodas i vy-ID:t extern:<rå nyckel>.
-- Rå externpost/källa, åtta kolumner, security_invoker, owner och ACL bevaras.
-- Inget DISTINCT, ingen radering och ingen avslappning till minst fem kontroller.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $audit283$
declare
 before_metadata jsonb; after_metadata jsonb;
 view_hash text; test_hash text;
begin
 if to_regclass('public.zeus_audit') is null or to_regprocedure('public.zeus_selftest_roadmap_audit()') is null then
  raise exception '283 kräver befintlig auditvy och självtest från 194';
 end if;
 select md5(pg_get_viewdef('public.zeus_audit'::regclass,true)),
        (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_roadmap_audit()'::regprocedure)
 into view_hash,test_hash;
 if view_hash not in ('5c1bc430d3b6e82b1b3120c8fb736ece','f421558ca5a974fbc684b4d54fbb487f') or test_hash not in ('e6ccae6f8e78d168a963fc781e8c98b0','186ab69b72ac97243497f1bc7ccf1ac8') then
  raise exception '283: okänd före-version; inga senare vyer eller tester skrivs tillbaka';
 end if;
 select jsonb_build_array(c.relowner,c.relacl,c.reloptions,
   (select jsonb_agg(jsonb_build_array(a.attname,a.atttypid,a.atttypmod) order by a.attnum) from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped),
   (select jsonb_build_array(p.proowner,p.proacl,p.prosecdef,p.proconfig,p.prorettype,p.proargtypes::text) from pg_proc p where p.oid='public.zeus_selftest_roadmap_audit()'::regprocedure))
 into before_metadata from pg_class c where c.oid='public.zeus_audit'::regclass;
 if not (select reloptions @> array['security_invoker=true'] from pg_class where oid='public.zeus_audit'::regclass) then raise exception '283: security_invoker saknas'; end if;
 execute $view283$create or replace view zeus_audit with (security_invoker = true) as
with st as (
  select distinct on (funktion) funktion, ok, totalt, kord_at from zeus_selftest_logg order by funktion, kord_at desc
),
dygn as (select dag,sjalvtester_ok,exekverare_ok,vaxel_ok,budget_ok,felko_ok,stabil from zeus_drift_dygn order by dag desc limit 3),
moln as (select * from zeus_moln_korningar where begard_at > now() - interval '24 hours'),
cell as (select * from zeus_cell_ekonomi where niva = 'projekt'),
senaste as (
  select distinct on (o.project_id) o.project_id, o.status, o.del_nr, o.titel, o.utfall, o.uppdaterad_at
    from zeus_byggorder o where o.status in ('godkand', 'underkand', 'stoppad')
   order by o.project_id, o.uppdaterad_at desc
)
select 'zeus'::text as niva, null::uuid as project_id, 'sjalvtester'::text as kontroll, 'Självtester i databasen'::text as rubrik,
       case when count(*) = 0 then 'varning'
            when bool_or(ok < totalt) then 'fel'
            when max(kord_at) < now() - interval '26 hours' then 'varning'
            else 'ok' end as lage,
       count(*) filter (where ok = totalt) || ' av ' || count(*) || ' funktioner gröna' as bevis,
       'zeus_selftest_logg'::text as kalla, max(kord_at) as kontrollerad_at
  from st
union all
select 'zeus', null, 'stabil_drift', 'Stabil drift',
       case when count(*) filter (where stabil) = count(*) and count(*) > 0 then 'ok'
            when count(*) filter (where stabil) = 0 then 'fel' else 'varning' end,
       count(*) filter (where stabil) || ' av ' || count(*) || ' senaste dygnen stabila'
         || coalesce(' · senast rött: ' || nullif(concat_ws(', ',
              case when not (array_agg(sjalvtester_ok order by dag desc))[1] then 'självtester' end,
              case when not (array_agg(exekverare_ok order by dag desc))[1] then 'exekveraren' end,
              case when not (array_agg(vaxel_ok order by dag desc))[1] then 'växeln' end,
              case when not (array_agg(budget_ok order by dag desc))[1] then 'budget' end,
              case when not (array_agg(felko_ok order by dag desc))[1] then 'felkön' end), ''), ''),
       'zeus_drift_dygn', max(dag)::timestamptz
  from dygn
union all
select 'zeus', null, 'planens_grindar', 'Planens grindar',
       case when bool_and(uppfylld) then 'ok' else 'info' end,
       count(*) filter (where uppfylld) || ' av ' || count(*) || ' uppfyllda'
         || coalesce(' · nästa: ' || (array_agg(grind order by fas nulls last) filter (where not uppfylld))[1], ''),
       'zeus_plan_grindar', now()
  from zeus_plan_grindar
union all
select 'zeus', null, 'nycklar', 'Nycklar och leverantörer',
       case when count(*) filter (where aktiv) = 0 then 'varning'
            when count(*) filter (where aktiv and status = 'fel_nyckel') > 0 then 'fel'
            when count(*) filter (where aktiv and status <> 'fungerar') > 0 then 'varning' else 'ok' end,
       count(*) filter (where aktiv and status = 'fungerar') || ' av ' || count(*) filter (where aktiv) || ' aktiva fungerar'
         || case when count(*) filter (where aktiv and status = 'fel_nyckel') > 0
                 then ' · ' || count(*) filter (where aktiv and status = 'fel_nyckel') || ' med fel nyckel' else '' end,
       'zeus_secrets_oversikt', max(senast_kontrollerad)
  from zeus_secrets_oversikt
union all
select 'zeus', null, 'molnet', 'Molnkörningar senaste dygnet',
       case when count(*) = 0 then 'info'
            when count(*) filter (where status = 'misslyckad') = 0 then 'ok'
            when count(*) filter (where status = 'misslyckad') * 2 > count(*) then 'fel' else 'varning' end,
       count(*) filter (where status = 'klar') || ' klara, ' || count(*) filter (where status = 'misslyckad') || ' misslyckade',
       'zeus_moln_korningar', max(coalesce(klar_at, begard_at))
  from moln
union all
select 'zeus', null, 'extern:'::text || e.kontroll, e.rubrik,
       case when e.kontrollerad_at < now() - interval '48 hours' and e.lage = 'ok' then 'varning' else e.lage end,
       e.bevis || case when e.kontrollerad_at < now() - interval '48 hours' then ' · rapporten är äldre än 48 timmar' else '' end,
       'extern:'::text || e.kalla, e.kontrollerad_at
  from zeus_audit_extern e
union all
select 'projekt', c.project_id, 'budget', 'Budget',
       case when c.budget_sek is null then 'varning'
            when c.forbrukat_totalt_sek > c.budget_sek then 'fel'
            when c.forbrukat_totalt_sek > 0.8 * c.budget_sek then 'varning' else 'ok' end,
       round(c.forbrukat_totalt_sek, 2) || ' av ' || coalesce(round(c.budget_sek)::text, '–') || ' kr'
         || case when c.budget_sek > 0 then ' (' || round(100 * c.forbrukat_totalt_sek / c.budget_sek) || ' %)' else '' end,
       'zeus_cell_ekonomi', now()
  from cell c
union all
select 'projekt', s.project_id, 'senaste_bygge', 'Senaste bygge och granskning',
       case s.status when 'godkand' then 'ok' else 'fel' end,
       'Del ' || s.del_nr || ' ' || case s.status when 'godkand' then 'godkänd' when 'underkand' then 'underkänd' else 'stoppad' end
         || coalesce(': ' || left(s.utfall, 200), ''),
       'zeus_byggorder', s.uppdaterad_at
  from senaste s;$view283$;
 execute $selftest283$create or replace function zeus_selftest_roadmap_audit()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  p uuid;
  n int;
begin
  -- 1. Zeus poster: bara agenter skriver; posten syns och kan flyttas mellan kolumner.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_roadmap_satt('prov-194', 'byggt', 'Prov 194');
      msg := 'ägarens webbläsare kunde skriva roadmapen';
    exception when others then null;
    end;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_roadmap_satt('prov-194', 'pagar', 'Prov 194', 'Detalj', '#194');
      perform zeus_roadmap_satt('prov-194', 'byggt', 'Prov 194 klar', null, '#194');
      select count(*) into n from zeus_roadmap r where r.kalla = 'post' and r.rubrik = 'Prov 194 klar' and r.kolumn = 'byggt' and r.niva = 'zeus';
      if n <> 1 then msg := 'posten flyttades inte till byggt'; end if;
    end if;
    if msg is null then
      begin
        perform zeus_roadmap_satt('prov-194b', 'kanske', 'Fel kolumn');
        msg := 'en okänd kolumn godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null and not zeus_roadmap_ta_bort('prov-194') then msg := 'posten kunde inte tas bort'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Zeus roadmapposter: bara agenter skriver, kolumnen följer, posten kan tas bort';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Projektets roadmap räknas ur den godkända byggplanen, del för del.
  msg := null;
  begin
    insert into board_projects (name, thesis, status) values ('Självtest 194', 'Prov för roadmapen.', 'aktiv') returning id into p;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (p, 1, '[{"nr":1,"titel":"Första delen","uppskattad_sek":10},{"nr":2,"titel":"Andra delen","uppskattad_sek":20}]'::jsonb,
            30, repeat('d', 64), 'godkand', 'Självtest av roadmapen.');
    perform set_config('zeus.byggorder_fn', '', true);
    select count(*) into n from zeus_roadmap r where r.project_id = p and r.kalla = 'byggplan' and r.kolumn = 'planerat';
    if n <> 2 then msg := 'planens delar syns inte som planerade (' || n || ')'; end if;
    if msg is null and not exists (select 1 from zeus_roadmap r where r.project_id = p and r.rubrik = 'Del 2: Andra delen' and r.detalj like '%uppskattat 20 kr%') then
      msg := 'delens rubrik eller uppskattning saknas';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projektets roadmap räknas ur den godkända byggplanen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Audit: inbyggda kontroller finns; en extern rapport syns och blir gul när den är gammal.
  msg := null;
  begin
    select count(*) into n from zeus_audit a where a.niva = 'zeus' and a.kontroll in ('sjalvtester', 'stabil_drift', 'planens_grindar', 'nycklar', 'molnet');
    if n <> 5 then msg := 'de inbyggda kontrollerna saknas (' || n || ' av 5)'; end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_audit_rapportera('prov-194', 'Prov', 'ok', 'Allt grönt i provet', 'självtest');
      if (select a.lage from zeus_audit a where a.kontroll = 'extern:prov-194') <> 'ok' then msg := 'rapporten syns inte'; end if;
      update zeus_audit_extern set kontrollerad_at = now() - interval '3 days' where kontroll = 'prov-194';
      if msg is null and (select a.lage from zeus_audit a where a.kontroll = 'extern:prov-194') <> 'varning' then
        msg := 'en gammal rapport blev inte gul';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      begin
        perform zeus_audit_rapportera('prov-194', 'Prov', 'ok', 'Ägaren', 'webbläsaren');
        msg := 'ägarens webbläsare kunde rapportera';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'audit: inbyggda kontroller, extern rapport, gammal rapport blir gul, bara agenter rapporterar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: vyerna är security_invoker, ägaren läser, ingen skriver direkt';
  ok := (select bool_and(coalesce(c.reloptions @> array['security_invoker=true'], false)) from pg_class c
          where c.relname in ('zeus_roadmap', 'zeus_audit') and c.relnamespace = 'public'::regnamespace)
    and has_table_privilege('authenticated', 'zeus_roadmap', 'select')
    and has_table_privilege('authenticated', 'zeus_audit', 'select')
    and not has_table_privilege('anon', 'zeus_audit', 'select')
    and not has_table_privilege('authenticated', 'zeus_roadmap_poster', 'insert')
    and not has_table_privilege('authenticated', 'zeus_audit_extern', 'update')
    and not has_function_privilege('authenticated', 'zeus_roadmap_satt(text,text,text,text,text,text,int,uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_audit_rapportera(text,text,text,text,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;$selftest283$;
 select jsonb_build_array(c.relowner,c.relacl,c.reloptions,
   (select jsonb_agg(jsonb_build_array(a.attname,a.atttypid,a.atttypmod) order by a.attnum) from pg_attribute a where a.attrelid=c.oid and a.attnum>0 and not a.attisdropped),
   (select jsonb_build_array(p.proowner,p.proacl,p.prosecdef,p.proconfig,p.prorettype,p.proargtypes::text) from pg_proc p where p.oid='public.zeus_selftest_roadmap_audit()'::regprocedure))
 into after_metadata from pg_class c where c.oid='public.zeus_audit'::regclass;
 if after_metadata is distinct from before_metadata then raise exception '283: kolumner, säkerhet eller rättigheter ändrades'; end if;
 if md5(pg_get_viewdef('public.zeus_audit'::regclass,true))<>'f421558ca5a974fbc684b4d54fbb487f' or (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_roadmap_audit()'::regprocedure)<>'186ab69b72ac97243497f1bc7ccf1ac8' then raise exception '283: oväntad efter-definition'; end if;
end $audit283$;
