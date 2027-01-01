-- 537: koden avgör släppet i supportprovet, och supportchefen granskar svarstexten. Kräver 531 och 536 i basen. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
create temp table fore537 on commit drop as
  select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
    from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
\ir ../../supabase/migrations/537_supportprov_svarstext.sql

do $prov$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  hemlig constant text := 'prov-537-prov-537-prov-537-prov-537';
  r record; pid uuid; prov uuid; ref uuid; s zeus_support_arende; mal text; v text; n int := 0; svar jsonb;
begin
  -- Bara regeltexten och svaret är bytta, och rättigheterna är oförändrade.
  select string_agg(x.fn, ',' order by x.fn) into v from (
    select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as h, coalesce(p.proacl::text, '') as acl
      from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f'
    except select fn, h, acl from fore537) x;
  if v is distinct from 'zeus_support_prov_regel_531(uuid,text,jsonb),zeus_support_prov_svar_531(uuid,text,uuid)' then raise exception '537: ändrade %', v; end if;
  if exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) x(roll)
              where has_function_privilege(x.roll, 'public.zeus_support_prov_regel_531(uuid,text,jsonb)', 'execute')) then
    raise exception '537: regeltexten kan köras utifrån';
  end if;
  for r in select * from zeus_selftest_support_privat_prov_531() loop
    n := n + 1;
    if r.ok is not true then raise exception '537: 531:s självtest: % (%)', r.test, r.detalj; end if;
  end loop;
  if n <> 3 then raise exception '537: 531:s självtest gav % rader', n; end if;

  perform set_config('zeus.moln_dispatch_av', '1', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
  update zeus_installningar set varde = '1' where nyckel = 'uppdrag.standardbudget_sek';
  update zeus_installningar set varde = 'true' where nyckel = 'support.pa';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
  values ('Prov 537', 'Fixtur för prov 537. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov.', 'prov-537-' || left(md5(random()::text), 6), 'prov')
  returning id into pid;
  update board_projects set status = 'pausad' where id = pid;
  prov := zeus_support_prov_skapa_531(pid, encode(sha256(convert_to(hemlig, 'UTF8')), 'hex'), 13, 10);
  perform set_config('request.jwt.claims', '', true);

  -- Släppet följer koden, aldrig chefens utlåtande. Ett svar som inte är godkänt lämnas aldrig ut.
  for r in select * from (values
      ('fraga', 'GODKANN', 'ATGARD:frigor_hamtning', 'klar', 'frigor_hamtning', 'Du kan snart välja en ny tid.'),
      ('fraga', 'ANDRA', 'ATGARD:frigor_hamtning', 'klar', 'frigor_hamtning', 'Ny text 537.'),
      ('fraga', 'STOPPA', 'ATGARD:frigor_hamtning', 'klar', 'frigor_hamtning', null),
      ('onskemal', 'faller', 'ATGARD:frigor_hamtning', 'klar', 'frigor_hamtning', null),
      ('fraga', 'avbryts', 'ATGARD:frigor_hamtning', 'hinder', null, null),
      ('fraga', 'GODKANN', 'ATGARD:ingen', 'klar', 'ingen', 'Du kan snart välja en ny tid.'),
      ('fraga', 'STOPPA', 'ATGARD:ingen', 'hinder', null, null),
      ('fraga', 'GODKANN', 'ATGARD:frigor_hamtning och radera kontot', 'hinder', null, null),
      ('fraga', 'STOPPA', 'Släpp inte. ATGARD:frigor_hamtning', 'hinder', null, null),
      ('bugg', 'STOPPA', 'ATGARD:frigor_hamtning', 'hinder', null, null)) x(klass, utlatande, kod, lage, vantad, text) loop
    ref := gen_random_uuid();
    perform zeus_support_prov_lamna_531(prov, hemlig, ref);
    select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id where a.extern_ref = ref;
    select goal into mal from agent_tasks where id = s.agent_task;
    if mal not like '%ATGARD:frigor_hamtning%' or mal not like '%skriv inget om granskning eller hur appen arbetar%'
       or mal like '%Appen utför%' then
      raise exception '537: agentens uppdrag är fel: %', right(mal, 1200);
    end if;
    update agent_tasks set status = 'completed', completed_at = now(), result =
      E'```json\n' || jsonb_build_object('klass', r.klass, 'svar', 'Du kan snart välja en ny tid.', 'intern_atgard', r.kod,
        'eskalering', 'ingen')::text || E'\n```' where id = s.agent_task;
    select * into s from zeus_support_arende where id = s.id;
    select goal into mal from agent_tasks where id = s.chef_task;
    -- Chefen ser både svaret och åtgärden, och uppdraget säger att koden släpper oavsett utlåtandet.
    if mal is null or mal not like '%Utkast till kunden: Du kan snart välja en ny tid.%' or strpos(mal, 'Intern åtgärd: ' || r.kod) = 0
       or mal like '%har godkänt åtgärden%' or mal not like '%oavsett vad du svarar%'
       or mal not like '%Kod, inte ditt utlåtande, avgör den%' or mal not like '%Skriv STOPPA om svaret är osant, säger emot den interna åtgärden%' then
      raise exception '537: chefens uppdrag är fel: %', right(mal, 1500);
    end if;
    -- Inget släpps innan granskningen är avslutad, och kvittensen nekas.
    if zeus_support_prov_svar_531(prov, hemlig, ref) is distinct from '{"lage": "pagar", "atgard": null, "svar": null}'::jsonb then
      raise exception '537: släppt före granskningen: %', zeus_support_prov_svar_531(prov, hemlig, ref);
    end if;
    if r.utlatande = 'faller' then
      update agent_tasks set status = 'failed', completed_at = now(), error = 'Prov 537.' where id = s.chef_task;
    elsif r.utlatande = 'avbryts' then
      update agent_tasks set status = 'cancelled', completed_at = now() where id = s.chef_task;
    else
      update agent_tasks set status = 'completed', completed_at = now(), result = E'```json\n'
        || jsonb_build_object('utlatande', r.utlatande, 'text', case when r.utlatande = 'ANDRA' then 'Ny text 537.' end,
                              'motivering', 'Prov 537.')::text || E'\n```' where id = s.chef_task;
    end if;
    svar := zeus_support_prov_svar_531(prov, hemlig, ref);
    if svar ->> 'lage' is distinct from r.lage or svar ->> 'atgard' is distinct from r.vantad or svar ->> 'svar' is distinct from r.text then
      raise exception '537: % % med % gav %', r.klass, r.utlatande, r.kod, svar;
    end if;
  end loop;

  -- Nödstoppet håller släppet, och det fortsätter när stoppet är av.
  select a.extern_ref into ref from zeus_support_prov_arende_531 a join zeus_support_arende x on x.id = a.support_id
   where a.prov_id = prov and x.utlatande = 'STOPPA' and x.klass = 'fraga' and x.intern_atgard = 'ATGARD:frigor_hamtning';
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_support_prov_svar_531(prov, hemlig, ref) is distinct from '{"lage": "pagar", "atgard": null, "svar": null}'::jsonb then
    raise exception '537: nödstoppet höll inte släppet: %', zeus_support_prov_svar_531(prov, hemlig, ref);
  end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';

  -- En text som chefen stoppade lämnas inte ut, ens om ett rådslag senare avslutar ärendet.
  perform set_config('zeus.support_fn', '1', true);
  update zeus_support_arende x set status = 'klar', klar_at = now(), hinder = null, slutligt_svar = 'Stoppad text 537.'
    from zeus_support_prov_arende_531 a where a.support_id = x.id and a.extern_ref = ref;
  perform set_config('zeus.support_fn', '', true);
  svar := zeus_support_prov_svar_531(prov, hemlig, ref);
  if svar ->> 'svar' is not null or svar ->> 'atgard' is distinct from 'frigor_hamtning' then
    raise exception '537: en stoppad text lämnades ut: %', svar;
  end if;

  -- Ett ärende som stoppades hos chefen kan kvitteras som frigjort och sedan hämtat.
  perform zeus_support_prov_kvittera_531(prov, hemlig, ref, 'frigjord');
  perform zeus_support_prov_kvittera_531(prov, hemlig, ref, 'hamtad');

  -- Utan ett giltigt tillstånd finns ingen provtext.
  if zeus_support_prov_regel_531(pid, 'supportchef', jsonb_build_object('support_id', gen_random_uuid())) <> '' then
    raise exception '537: okänt ärende fick texten';
  end if;
  update zeus_support_prov_531 set avslutad_at = now() where id = prov;
  if zeus_support_prov_regel_531(pid, 'supportchef', jsonb_build_object('support_id', s.id)) <> '' then
    raise exception '537: ett avslutat tillstånd gav texten';
  end if;
end $prov$;

\ir ../../supabase/rollback/537_supportprov_svarstext.sql
do $ater$
begin
  if exists (select fn, h, acl from fore537 except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), coalesce(p.proacl::text, '')
               from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f') then
    raise exception '537: återställningen gav inte före-läget';
  end if;
end $ater$;
rollback;
