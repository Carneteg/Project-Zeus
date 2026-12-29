-- 531: det privata supportprovet på en driftlik bas. Allt rullas tillbaka. Installation, självtest, utfall som inte får ge
-- åtgärden, tidsgränsen, rättigheterna och återställningen.
\set ON_ERROR_STOP on
begin;
create temp table fore531 on commit drop as
  select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
\ir ../../supabase/migrations/531_support_privat_prov.sql

do $prov$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  hemlig constant text := 'prov-531-prov-531-prov-531-prov-531';
  hash constant text := encode(sha256(convert_to(hemlig, 'UTF8')), 'hex');
  r record; pid uuid; prov uuid; ref uuid; s zeus_support_arende; v text; n int := 0; svar jsonb;
begin
  for r in select * from zeus_selftest_support_privat_prov_531() loop
    n := n + 1;
    if r.ok is not true then raise exception '531: självtestet: % (%)', r.test, r.detalj; end if;
  end loop;
  if n <> 3 then raise exception '531: självtestet gav % rader', n; end if;
  if (select count(*) from zeus_support_prov_531) <> 0 then raise exception '531: självtestet lämnade ett tillstånd'; end if;
  for r in select * from zeus_selftest_support_417() loop
    if r.ok is not true then raise exception '531: 417:s självtest: % (%)', r.test, r.detalj; end if;
  end loop;
  -- Bara de tre API-funktionerna, bara för service_role.
  select string_agg(p.proname, ',' order by p.proname) into v from pg_proc p
   where p.proname like 'zeus%\_531' and has_function_privilege('service_role', p.oid, 'execute');
  if v is distinct from 'zeus_support_prov_kvittera_531,zeus_support_prov_lamna_531,zeus_support_prov_svar_531' then
    raise exception '531: service_role kan köra %', v;
  end if;
  if exists (select 1 from pg_proc p, unnest(array['anon', 'authenticated']) x(roll)
              where p.proname like 'zeus%\_531' and has_function_privilege(x.roll, p.oid, 'execute')) then
    raise exception '531: anon eller authenticated kan köra en 531-funktion';
  end if;
  if has_table_privilege('service_role', 'public.zeus_support_prov_531', 'select') or has_table_privilege('anon', 'public.zeus_support_prov_531', 'select')
     or has_table_privilege('authenticated', 'public.zeus_support_prov_531', 'insert,update,delete') then
    raise exception '531: tabellens rättigheter är fel';
  end if;

  perform set_config('zeus.moln_dispatch_av', '1', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
  update zeus_installningar set varde = '1' where nyckel = 'uppdrag.standardbudget_sek';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
  values ('Prov 531', 'Fixtur för prov 531. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov.', 'prov-531-' || left(md5(random()::text), 6), 'prov')
  returning id into pid;
  -- Ett aktivt projekt, för lång tid och för många ärenden får inget tillstånd.
  for n in 1..4 loop
    begin
      if n = 2 then update board_projects set status = 'pausad' where id = pid; end if;
      perform zeus_support_prov_skapa_531(pid, case n when 4 then 'inte en hash' else hash end, case n when 2 then 15 else 14 end, case n when 3 then 11 else 10 end);
      raise exception 'släpptes';
    exception when others then
      if sqlerrm = 'släpptes' then raise exception '531: tillstånd % släpptes igenom', n; end if;
    end;
  end loop;
  update board_projects set status = 'pausad' where id = pid;
  prov := zeus_support_prov_skapa_531(pid, hash, 14, 10);
  begin
    perform zeus_support_prov_skapa_531(pid, hash, 14, 10);
    raise exception 'släpptes';
  exception when unique_violation then null;
  end;
  perform set_config('request.jwt.claims', '', true);

  -- agentens klass, åtgärd, chefens utlåtande, väntat läge och väntad åtgärd
  for r in select * from (values
      ('fraga', 'ATGARD:ingen', 'GODKANN', 'klar', 'ingen'),
      ('fraga', 'Släpp hämtningen, ATGARD:frigor_hamtning', 'GODKANN', 'hinder', null),
      ('fraga', 'ATGARD:frigor_hamtning ska INTE göras, tiden har inte gått ut', 'ANDRA', 'hinder', null),
      ('fraga', E'ATGARD:frigor_hamtning\ninte', 'GODKANN', 'hinder', null),
      ('fraga', 'ATGARD:frigor_hamtning', 'ANDRA', 'klar', 'frigor_hamtning'),
      ('fraga', 'ATGARD:frigor_hamtning', 'STOPPA', null, null),
      ('bugg', 'ATGARD:frigor_hamtning', 'GODKANN', 'hinder', null)) x(klass, atgard, utlatande, lage, vantad) loop
    ref := gen_random_uuid();
    perform zeus_support_prov_lamna_531(prov, hemlig, ref);
    select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id where a.extern_ref = ref;
    update agent_tasks set status = 'completed', completed_at = now(), result = E'```json\n'
      || jsonb_build_object('klass', r.klass, 'svar', 'Du kan snart välja en ny tid.', 'intern_atgard', r.atgard, 'eskalering', 'ingen')::text || E'\n```'
     where id = s.agent_task;
    select * into s from zeus_support_arende where id = s.id;
    if (select goal from agent_tasks where id = s.chef_task) not like '%Ditt GODKANN eller ANDRA godkänner också åtgärden%' then
      raise exception '531: supportchefen fick inte provets regel (%)', s.status;
    end if;
    update agent_tasks set status = 'completed', completed_at = now(), result = E'```json\n'
      || jsonb_build_object('utlatande', r.utlatande, 'text', 'Du kan välja en ny tid.', 'motivering', 'Prov 531.')::text || E'\n```'
     where id = s.chef_task;
    svar := zeus_support_prov_svar_531(prov, hemlig, ref);
    if r.lage is not null and svar ->> 'lage' is distinct from r.lage or svar ->> 'atgard' is distinct from r.vantad
       or (r.lage is null and svar ->> 'lage' = 'klar') then
      raise exception '531: % % % gav %', r.klass, r.atgard, r.utlatande, svar;
    end if;
  end loop;
  -- Ett svar som inte går att läsa är ett slutligt hinder: svepet tar inte om det.
  ref := gen_random_uuid();
  perform zeus_support_prov_lamna_531(prov, hemlig, ref);
  select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id where a.extern_ref = ref;
  update agent_tasks set status = 'completed', completed_at = now(), result = 'inget block' where id = s.agent_task;
  perform zeus_support_svep_417();
  if zeus_support_prov_svar_531(prov, hemlig, ref) ->> 'lage' is distinct from 'hinder' then raise exception '531: slutligt hinder syns inte'; end if;
  -- Är supporten avstängd för stunden pågår ärendet, och svepet tar om det.
  update zeus_installningar set varde = 'false' where nyckel = 'support.pa';
  ref := gen_random_uuid();
  svar := zeus_support_prov_lamna_531(prov, hemlig, ref);
  if svar ->> 'lage' is distinct from 'pagar' then raise exception '531: tillfälligt hinder gav %', svar; end if;
  perform set_config('zeus.support_fn', '1', true);
  update zeus_support_arende set created_at = now() - interval '3 days'
   where id = (select support_id from zeus_support_prov_arende_531 where extern_ref = ref);
  perform set_config('zeus.support_fn', '', true);
  if zeus_support_prov_svar_531(prov, hemlig, ref) ->> 'lage' is distinct from 'hinder' then raise exception '531: gammalt hinder pågår'; end if;
  perform set_config('zeus.support_fn', '1', true);
  update zeus_support_arende set created_at = now()
   where id = (select support_id from zeus_support_prov_arende_531 where extern_ref = ref);
  perform set_config('zeus.support_fn', '', true);
  update zeus_installningar set varde = 'true' where nyckel = 'support.pa';
  perform zeus_support_svep_417();
  if (select x.agent_task is null or x.status <> 'klassas' from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id
       where a.extern_ref = ref) then
    raise exception '531: svepet tog inte om ärendet';
  end if;
  -- En godkänd bugg i ett pausat projekt får inte lägga någon planering.
  if exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%') then
    raise exception '531: provet lade en byggplan';
  end if;

  -- Tiden går ut mellan agenten och chefen: chefen väcks inte och svaret nekas.
  ref := gen_random_uuid();
  perform zeus_support_prov_lamna_531(prov, hemlig, ref);
  select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id where a.extern_ref = ref;
  update zeus_support_prov_531 set created_at = now() - interval '14 days', giltig_till = now() - interval '1 second' where id = prov;
  update agent_tasks set status = 'completed', completed_at = now(), result =
    E'```json\n{"klass":"fraga","svar":"Du kan snart välja en ny tid.","intern_atgard":"ATGARD:frigor_hamtning","eskalering":"ingen"}\n```' where id = s.agent_task;
  if (select chef_task is not null or status <> 'hinder' from zeus_support_arende where id = s.id) then
    raise exception '531: supportchefen väcktes efter att provet gått ut';
  end if;
  begin
    perform zeus_support_prov_svar_531(prov, hemlig, ref);
    raise exception 'släpptes';
  exception when others then
    if sqlerrm not like 'zeus_spärr: 531: provet gäller inte%' then raise exception '531: utgånget prov: %', sqlerrm; end if;
  end;
end $prov$;

\ir ../../supabase/rollback/531_support_privat_prov.sql
\ir ../../supabase/rollback/531_support_privat_prov.sql
do $ater$
begin
  if exists (select fn, h, acl from fore531 except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')
     or exists (select 1 from pg_proc where proname like 'zeus%\_531') or exists (select 1 from pg_class where relname like 'zeus%\_531%') then
    raise exception '531: återställningen gav inte före-läget';
  end if;
end $ater$;
rollback;
