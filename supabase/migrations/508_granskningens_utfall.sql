-- 508: granskningens sakfel går till ägaren efter sista rundan, och övriga fynd blir ett ärende
-- (ägarbeslut 2026-12-24, ersätter regeln från 2026-11-28 om att granskningen bara är ett råd).
--
-- Molnet (cloud/projektpr.py) låter granskaren ange typ på varje invändning. Ett sakfel stoppar mergen och ordern
-- underkänns med "Granskaren: Sakfel: ...": en rättning läggs och granskas igen, högst bygge.max_rattningar (2)
-- rättningar, alltså tre rundor. "Bevis saknas" och "process" stoppar inte.
--
-- 508 gör två saker:
--   * Stoppas delen medan ett sakfel inte är rättat får ägaren 339:s fråga om den. Dess ja ger en ny planversion som ägaren
--     godkänner, dess nej låter delen stå stoppad (339 verkställer båda). Utan 508 skulle 339 ge delen till en annan
--     modellfamilj eller 367 planera om den utan ägaren (501). Därför loggar zeus_sakfel_stopp_508 424:s händelse direkt
--     vid ett sakfel i sista rundan: 339 gör då inget eget försök. zeus_sakfel_till_agaren_508 ställer frågan vid varje
--     sådan händelse, ett granskningshinder (365) och ett upprepat miljöfel (249), om delens senaste granskning var ett sakfel, och 367 planerar inte om en del som ägaren har fått
--     frågan om. zeus_sakfel_fraga_kvar_508 låter frågan vänta genom en projektpaus.
--     Kan frågan inte ställas (339: ett ja går inte att verkställa) får Claude ett ärende av typen sakfel, som varken 339
--     eller 367 tar över. Ett fel här stoppar aldrig orderns uppdatering; det loggas.
--   * zeus_granskning_uppfoljning_508: fynden som inte stoppade blir ett ärende hos Claude, ett per godkänd order (ett
--     per del i rökprovets sandlåda, så att natten inte ger ett nytt varje gång).
--
-- Ingen befintlig funktion ändras. Inga tabeller, policyer, inställningar eller cron-jobb. Kör i en transaktion.

do $sparr508$
begin
  if to_regprocedure('public.zeus_sakfel_till_agaren_508()') is not null then
    raise exception '508: redan installerad';
  end if;
  if to_regprocedure('public.zeus_stopp_fraga_339(uuid,text)') is null
     or to_regprocedure('public.zeus_stopp_bunt_339(uuid,integer)') is null
     or to_regprocedure('public.zeus_stopp_omplanera_svep_367()') is null
     or to_regprocedure('public.zeus_tekniskt_stopp_svep_424()') is null
     or to_regprocedure('public.zeus_stopp_ater_501(uuid,text)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_rokprov_projekt()') is null then
    raise exception '508 kräver 253, 339, 343, 367, 424 och 501';
  end if;
end $sparr508$;

-- Delens senaste genomförda granskning, om den var ett sakfel: utfallets text, annars null. Röd CI, miljöfel och
-- byggarens stopp är ingen granskning, så de visar inte att ett tidigare sakfel är rättat. K1 och mergen prövas först när
-- granskaren inte har funnit något sakfel.
create function public.zeus_sakfel_kvar_508(p_order uuid) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  select case when x.utfall like 'Granskaren: Sakfel: %' then x.utfall end
    from zeus_byggorder o join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok
   where o.id = p_order
     and (x.utfall like 'Granskaren: Sakfel: %' or x.utfall like 'K1 %' or x.utfall like 'Godkänd men %')
   order by x.forsok desc limit 1
$fn$;
revoke all on function public.zeus_sakfel_kvar_508(uuid) from public, anon, authenticated, service_role;

-- Ett sakfel i sista rundan: 424:s händelse, som är tecknet på att Zeus inte har något eget försök kvar.
create function public.zeus_sakfel_stopp_508() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  insert into agent_events (task_id, event_type, data)
  values (new.task_id, 'byggorder_tekniskt_stopp_424', jsonb_build_object('order', new.id, 'project_id', new.project_id,
          'plan_id', new.plan_id, 'del_nr', new.del_nr, 'forsok', new.forsok, 'via', 'sakfel508', 'skal', left(new.utfall, 1000)));
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('sakfel508_fel', jsonb_build_object('order', new.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$;
revoke all on function public.zeus_sakfel_stopp_508() from public, anon, authenticated, service_role;
create trigger zeus_sakfel_stopp_508 after update of status on public.zeus_byggorder
  for each row when (new.status = 'stoppad' and old.status is distinct from new.status and new.utfall like 'Granskaren: Sakfel: %')
  execute function public.zeus_sakfel_stopp_508();

-- Ett stopp för en del vars sakfel inte är rättat, också när försöket föll på något annat: röd CI eller byggarens stopp
-- (424), ingen modell kunde granska (365) eller miljön föll två gånger (249). De två sista loggar inte 424:s händelse. Ägaren får frågan innan 367 planerar om delen. En gång per stopp.
create function public.zeus_sakfel_till_agaren_508() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_sakfel text;
  v_fraga uuid;
  v_arende uuid;
  v_hinder text;
begin
  select * into o from zeus_byggorder x where x.id::text = new.data ->> 'order' and x.status = 'stoppad';
  v_sakfel := zeus_sakfel_kvar_508(o.id);
  -- Hämtas ordern igen drar 339 tillbaka frågan (inaktuell); stoppas den sedan på nytt ska ägaren få den igen.
  if v_sakfel is null or exists (
       select 1 from agent_events e
        where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'order' = o.id::text
          and (exists (select 1 from zeus_agarbeslut b where b.id::text = e.data ->> 'fraga' and b.status <> 'inaktuell')
               or exists (select 1 from zeus_arende a where a.id::text = e.data ->> 'arende' and a.status in ('oppen', 'pagar')))) then
    return null;
  end if;
  -- Utan 424:s händelse skulle 339 dra tillbaka frågan och bygga om delen med en annan modellfamilj. Den här triggern
  -- ställer frågan när händelsen loggas.
  if new.event_type <> 'byggorder_tekniskt_stopp_424' then
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'byggorder_tekniskt_stopp_424', jsonb_build_object('order', o.id, 'project_id', o.project_id,
            'plan_id', o.plan_id, 'del_nr', o.del_nr, 'forsok', o.forsok, 'via', 'sakfel508', 'skal', left(v_sakfel, 1000)));
    return null;
  end if;
  begin
    v_fraga := zeus_stopp_fraga_339(o.id, 'Granskaren fann ett sakfel som inte är rättat, och Zeus kan inte rätta det själv. '
      || 'Inget är mergat; du avgör hur delen går vidare.'
      || case when o.utfall is distinct from v_sakfel then ' Sakfelet: ' || substr(v_sakfel, 21) else '' end);
    if v_fraga is not null and not exists (select 1 from zeus_agarbeslut b where b.id = v_fraga and b.status = 'vantar') then
      v_hinder := 'ägaren har redan svarat på en tidigare fråga om delen (' || v_fraga || ').';
      v_fraga := null;
    end if;
  exception when others then
    v_hinder := left(sqlerrm, 500);
  end;
  if v_fraga is null then
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'stoppad_del', 'ansvarig', 'claude', 'project_id', o.project_id, 'order_id', o.id,
      'signatur', zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text,
      'rubrik', left('Sakfel stoppar del ' || o.del_nr || ' ' || o.titel, 200),
      'beskrivning', left('Granskaren fann ett sakfel som inte är rättat, och Zeus kan inte rätta det själv. ' || v_sakfel
                          || E'\n' || 'Ägaren har inte fått frågan: ' || coalesce(v_hinder, 'den blev ett ärende i stället för ett kort.'), 4000),
      'nasta_atgard', 'Claude: häv hindret och låt ägaren avgöra hur delen går vidare. Zeus gör inget eget försök och planerar inte om delen (508).',
      'underlag', jsonb_build_object('migration', '508', 'typ', 'sakfel', 'plan', o.plan_id, 'del_nr', o.del_nr, 'order', o.id,
                                     'hinder', v_hinder)));
  end if;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'sakfel_till_agaren_508', jsonb_build_object('order', o.id, 'project_id', o.project_id,
          'fraga', v_fraga, 'arende', v_arende, 'hinder', v_hinder));
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('sakfel508_fel', jsonb_build_object('order', new.data ->> 'order', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$;
revoke all on function public.zeus_sakfel_till_agaren_508() from public, anon, authenticated, service_role;
create trigger zeus_sakfel_till_agaren_508 after insert on public.agent_events
  for each row when (new.event_type in ('byggorder_tekniskt_stopp_424', 'granskningshinder', 'miljo_undersok'))
  execute function public.zeus_sakfel_till_agaren_508();

-- 339:s svep gör frågan inaktuell medan projektet är pausat, och efter pausen skulle 367 planera om delen utan ägaren. En
-- fråga om ett sakfel väntar därför kvar så länge delen är stoppad i den godkända planen och projektet inte är nedlagt.
create function public.zeus_sakfel_fraga_kvar_508() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  if exists (select 1 from agent_events e
               join zeus_byggorder o on o.id::text = e.data ->> 'order' and o.status = 'stoppad'
               join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
               join board_projects bp on bp.id = o.project_id and bp.status <> 'dödad' and bp.phase <> 'Avvecklat'
              where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'fraga' = old.id::text
                and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok)) then
    return null;
  end if;
  return new;
end $fn$;
revoke all on function public.zeus_sakfel_fraga_kvar_508() from public, anon, authenticated, service_role;
create trigger zeus_sakfel_fraga_kvar_508 before update of status on public.zeus_agarbeslut
  for each row when (old.bunt like 'stopp339:%' and old.status = 'vantar' and new.status = 'inaktuell')
  execute function public.zeus_sakfel_fraga_kvar_508();

-- Molnet anropar den efter mergen, med PR:en, den granskade committen och fynden [{typ, text}]. Ger ärendets id.
create function public.zeus_granskning_uppfoljning_508(p_order uuid, p_pr integer, p_head text, p_fynd jsonb) returns uuid
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_text text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning lägger ett uppföljningsärende';
  end if;
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'godkand' then
    raise exception 'zeus_spärr: 508: ordern är inte godkänd';
  end if;
  if coalesce(p_head, '') !~ '^[0-9a-f]{40}$' or jsonb_typeof(p_fynd) is distinct from 'array' or coalesce(p_pr, 0) < 1
     or jsonb_array_length(p_fynd) not between 1 and 20 then
    raise exception 'zeus_spärr: 508: PR:en, committen eller fynden saknas';
  end if;
  if exists (select 1 from jsonb_array_elements(p_fynd) f
              where coalesce(f ->> 'typ', '') not in ('bevis_saknas', 'process') or length(btrim(coalesce(f ->> 'text', ''))) < 10) then
    raise exception 'zeus_spärr: 508: bara fynd av typen bevis_saknas eller process följs upp här';
  end if;
  select string_agg('- ' || case f.v ->> 'typ' when 'process' then 'Process: ' else 'Bevis saknas: ' end || left(f.v ->> 'text', 600), E'\n' order by f.n)
    into v_text from jsonb_array_elements(p_fynd) with ordinality f(v, n);
  return zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'granskning_uppfoljning', 'ansvarig', 'claude', 'project_id', o.project_id, 'order_id', o.id,
    'signatur', 'granskning508:' || case when o.project_id = zeus_rokprov_projekt() then 'rokprov:' || o.del_nr else o.id::text end,
    'pr_nummer', p_pr, 'head_sha', p_head,
    'rubrik', left('Följ upp granskningen: del ' || o.del_nr || ' ' || o.titel, 200),
    'beskrivning', left('Granskaren fann inget sakfel, så delen är levererad. Det här ska följas upp:' || E'\n' || v_text, 4000),
    'nasta_atgard', 'Claude: ta fram beviset som saknas eller rätta processen, och stäng ärendet. Visar beviset ett fel i produkten: lägg det som underlag för nästa plan.',
    'underlag', jsonb_build_object('migration', '508', 'order', o.id, 'plan', o.plan_id, 'del_nr', o.del_nr, 'fynd', p_fynd)));
end $fn$;
revoke all on function public.zeus_granskning_uppfoljning_508(uuid, integer, text, jsonb) from public, anon, authenticated;
grant execute on function public.zeus_granskning_uppfoljning_508(uuid, integer, text, jsonb) to service_role;

create function public.zeus_selftest_granskningens_utfall_508()
returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov508$
declare
  prov boolean[] := array_fill(false, array[5]);
  o zeus_byggorder;
  v uuid;
  v_nekade int := 0;
  v_fel text;
  x record;
begin
  prov[1] := (select count(*) = 3 and bool_and(t.tgenabled = 'O') from pg_trigger t
               where (t.tgrelid, t.tgname::text) in (('public.zeus_byggorder'::regclass, 'zeus_sakfel_stopp_508'),
                 ('public.agent_events'::regclass, 'zeus_sakfel_till_agaren_508'), ('public.zeus_agarbeslut'::regclass, 'zeus_sakfel_fraga_kvar_508')));
  prov[2] := (select count(*) = 6 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_508$')
             and not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated']) r
                              where p.pronamespace = 'public'::regnamespace and p.proname ~ '_508$' and has_function_privilege(r, p.oid, 'execute'))
             and has_function_privilege('service_role', 'public.zeus_granskning_uppfoljning_508(uuid,integer,text,jsonb)', 'execute')
             and not has_function_privilege('service_role', 'public.zeus_sakfel_till_agaren_508()', 'execute');
  -- Rättningarna räcker till tre rundor, som ägaren beslutade.
  prov[3] := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2) <= 2;
  -- 339:s fråga går till ägaren (404) och 339 verkställer svaret.
  prov[4] := (select k.klass = 'affar' from zeus_agarko_klass k where k.bunt_prefix = 'stopp339')
             and exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass
                           and t.tgname = 'zeus_stopp_svar_339' and t.tgenabled = 'O');
  -- Uppföljningen på en godkänd order (rullas tillbaka); utan en sådan i databasen prövas bara nekandena.
  select * into o from zeus_byggorder b where b.status = 'godkand' order by b.created_at desc limit 1;
  begin
    for x in select * from (values
        (gen_random_uuid(), repeat('a', 40), '[{"typ": "process", "text": "Prov 508: ordern finns inte."}]'::jsonb),
        (o.id, 'kort', '[{"typ": "process", "text": "Prov 508: committen är fel."}]'::jsonb),
        (o.id, repeat('a', 40), '[]'::jsonb),
        (o.id, repeat('a', 40), '[{"typ": "sakfel", "text": "Prov 508: ett sakfel följs aldrig upp så här."}]'::jsonb)) y(ordern, head, fynd) loop
      begin
        perform zeus_granskning_uppfoljning_508(x.ordern, 1, x.head, x.fynd);
      exception when raise_exception then
        v_nekade := v_nekade + 1;
      end;
    end loop;
    if o.id is not null then
      v := zeus_granskning_uppfoljning_508(o.id, 1, repeat('a', 40), '[{"typ": "bevis_saknas", "text": "Prov 508: körningen visas inte."}]');
    end if;
    prov[5] := v_nekade = 4 and (o.id is null or exists (select 1 from zeus_arende a where a.id = v and a.status = 'oppen' and a.klass = 'arbete'
                 and a.ansvarig = 'claude' and a.kalla = 'granskning_uppfoljning' and a.beskrivning like '%Bevis saknas: Prov 508%'));
    raise exception using errcode = 'Z0508';
  exception
    when sqlstate 'Z0508' then null;
    when others then prov[5] := false; v_fel := sqlstate || ' ' || left(sqlerrm, 200);
  end;
  return query select u.i || '. ' || u.namn, coalesce(prov[u.i], false), case when u.i = 5 then v_fel end
    from unnest(array['triggrarna för sakfel är på', 'rättigheter', 'högst tre granskningsrundor', 'frågan går till ägaren och svaret verkställs',
      'övriga fynd blir ett ärende, felaktiga anrop nekas']) with ordinality u(namn, i);
end $prov508$;
revoke all on function public.zeus_selftest_granskningens_utfall_508() from public, anon, authenticated, service_role;

do $slut508$
declare r record;
begin
  for r in select * from public.zeus_selftest_granskningens_utfall_508() loop
    if r.ok is not true then
      raise exception '508: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut508$;
