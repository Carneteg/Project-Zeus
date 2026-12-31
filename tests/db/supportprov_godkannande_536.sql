-- 536: supportprovets uppdrag säger vem som har godkänt åtgärden. Kräver 531 i basen. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
create temp table fore536 on commit drop as
  select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
\ir ../../supabase/migrations/536_supportprov_godkannande.sql

do $prov$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  hemlig constant text := 'prov-536-prov-536-prov-536-prov-536';
  r record; pid uuid; prov uuid; ref uuid; s zeus_support_arende; mal text; v text; n int := 0; svar jsonb;
begin
  -- Bara regeltexten är bytt, och rättigheterna är oförändrade.
  select string_agg(x.fn, ',') into v from (
    select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    except select fn, h, acl from fore536) x;
  if v is distinct from 'zeus_support_prov_regel_531(uuid,text,jsonb)' then raise exception '536: ändrade %', v; end if;
  if exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) x(roll)
              where has_function_privilege(x.roll, 'public.zeus_support_prov_regel_531(uuid,text,jsonb)', 'execute')) then
    raise exception '536: regeltexten kan köras utifrån';
  end if;
  for r in select * from zeus_selftest_support_privat_prov_531() loop
    n := n + 1;
    if r.ok is not true then raise exception '536: 531:s självtest: % (%)', r.test, r.detalj; end if;
  end loop;
  if n <> 3 then raise exception '536: 531:s självtest gav % rader', n; end if;

  perform set_config('zeus.moln_dispatch_av', '1', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
  update zeus_installningar set varde = '1' where nyckel = 'uppdrag.standardbudget_sek';
  update zeus_installningar set varde = 'true' where nyckel = 'support.pa';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
  values ('Prov 536', 'Fixtur för prov 536. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov.', 'prov-536-' || left(md5(random()::text), 6), 'prov')
  returning id into pid;
  update board_projects set status = 'pausad' where id = pid;
  prov := zeus_support_prov_skapa_531(pid, encode(sha256(convert_to(hemlig, 'UTF8')), 'hex'), 13, 7);
  perform set_config('request.jwt.claims', '', true);

  for r in select * from (values ('GODKANN', 'klar', 'frigor_hamtning'), ('STOPPA', 'hinder', null)) x(utlatande, lage, vantad) loop
    ref := gen_random_uuid();
    perform zeus_support_prov_lamna_531(prov, hemlig, ref);
    select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id where a.extern_ref = ref;
    select goal into mal from agent_tasks where id = s.agent_task;
    if mal not like '%först när svaret är granskat%' or mal like '%supportchefen har godkänt den%' or mal like '%provtillståndet%' then
      raise exception '536: agentens uppdrag är fel';
    end if;
    update agent_tasks set status = 'completed', completed_at = now(), result =
      E'```json\n{"klass":"fraga","svar":"Du kan snart välja en ny tid.","intern_atgard":"ATGARD:frigor_hamtning","eskalering":"ingen"}\n```' where id = s.agent_task;
    select * into s from zeus_support_arende where id = s.id;
    select goal into mal from agent_tasks where id = s.chef_task;
    -- Id, tid och tak kommer ur tillståndet, och chefen utses inte längre till den som godkänner åtgärden.
    if mal is null or strpos(mal, 'ägaren, en människa, i provtillståndet ' || prov || ' från '
         || to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD') || '. Det gäller till '
         || to_char((now() + interval '13 days') at time zone 'Europe/Stockholm', 'YYYY-MM-DD') || ', för högst 7 ärenden') = 0
       or mal not like '%Du godkänner alltså inte åtgärden.%' or mal like '%godkänner också åtgärden%'
       or mal not like '%Skriv STOPPA om åtgärden är fel, saknas eller säger emot svaret till kunden.%' then
      raise exception '536: chefens uppdrag är fel: %', right(mal, 1200);
    end if;
    update agent_tasks set status = 'completed', completed_at = now(), result = E'```json\n'
      || jsonb_build_object('utlatande', r.utlatande, 'motivering', 'Prov 536.')::text || E'\n```' where id = s.chef_task;
    svar := zeus_support_prov_svar_531(prov, hemlig, ref);
    if svar ->> 'lage' is distinct from r.lage or svar ->> 'atgard' is distinct from r.vantad then
      raise exception '536: % gav %', r.utlatande, svar;
    end if;
  end loop;

  -- Utan ett giltigt tillstånd finns ingen text om godkännande.
  if zeus_support_prov_regel_531(pid, 'supportchef', jsonb_build_object('support_id', gen_random_uuid())) <> '' then
    raise exception '536: okänt ärende fick texten';
  end if;
  update zeus_support_prov_531 set avslutad_at = now() where id = prov;
  if zeus_support_prov_regel_531(pid, 'supportchef', jsonb_build_object('support_id', s.id)) <> '' then
    raise exception '536: ett avslutat tillstånd gav texten';
  end if;
end $prov$;

\ir ../../supabase/rollback/536_supportprov_godkannande.sql
do $ater$
begin
  if exists (select fn, h, acl from fore536 except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f') then
    raise exception '536: återställningen gav inte före-läget';
  end if;
end $ater$;
rollback;
