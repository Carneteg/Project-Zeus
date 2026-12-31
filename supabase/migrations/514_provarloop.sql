-- 514: provarloopen (Tobias 2026-12-24 "Ja, bara provarloopen", undantaget från frysningen; 2026-12-26 "ja" till att
-- bygga den nu; docs/zeus/KRAVPROV.md, avsnittet 514).
--
-- En modell använder den publicerade delen i en webbläsare och försöker ha sönder den (cloud/provare.py). Ett nej går
-- till zeus_byggorder_granskad, som redan lägger en rättning, högst bygge.max_rattningar. Kan provet inte göras används
-- zeus_byggorder_granskningshinder. Databasen behöver därför bara två saker:
--   1. Inställningen provarloop.aktiv (bool, av). Av: ingenting ändras i kedjan.
--   2. zeus_provarloop_underlag_514(order) (stable, bara service_role): null när spärren är av, annars om delen är planens
--      sista kvarvarande och vilka delar provet gäller. Urvalet är 509:s (zeus_provkrav_urval_509), så att provaren och
--      leveranskvittot prövar samma delar.
-- Inga tabeller, triggrar, policyer eller cron-jobb. En inställningsrad läggs till; inga andra rader ändras.
-- Självtest: select * from zeus_selftest_provarloop_514(); väntat 5/5. Beteendeprov: tests/db/provarloop_514.sql.
-- Återställning i en transaktion: supabase/rollback/514_provarloop.sql.

do $kontroll514$
begin
  if to_regprocedure('public.zeus_provkrav_urval_509(jsonb,integer,integer[])') is null
     or to_regprocedure('public.zeus_byggorder_granskningshinder(uuid,text,text)') is null then
    raise exception '514 kräver 365 och 509';
  end if;
  if to_regprocedure('public.zeus_provarloop_underlag_514(uuid)') is not null
     or exists (select 1 from public.zeus_installningar where nyckel = 'provarloop.aktiv') then
    raise exception '514: redan installerad';
  end if;
end $kontroll514$;

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('provarloop.aktiv', 'false', 'false', 'bool', null, null, null, null,
   'Provarloopen (514, Tobias 2026-12-24 "Ja, bara provarloopen"): när den är på använder en modell från en annan familj än byggaren varje publicerad del i en webbläsare och försöker ha sönder den, innan delen godkänns. Ett fel som Zeus kan återskapa stoppar delen och ger en rättning. Av: inget prov.');

create function public.zeus_provarloop_underlag_514(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_urval jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet läser provarens underlag (514)';
  end if;
  if zeus_installning('provarloop.aktiv') is distinct from 'true'::jsonb then
    return null;
  end if;
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte (514)';
  end if;
  select zeus_provkrav_urval_509(b.delar, o.del_nr, array(
           select a.del_nr from zeus_byggorder a where a.plan_id = o.plan_id and a.status = 'godkand'))
    into v_urval from zeus_byggplaner b where b.id = o.plan_id;
  return jsonb_build_object('hela', coalesce(v_urval -> 'hela', 'false'::jsonb), 'delar', coalesce((
    select jsonb_agg(jsonb_build_object('nr', d.value -> 'nr', 'titel', d.value -> 'titel',
                                        'klart_nar', case when jsonb_typeof(d.value -> 'klart_nar') = 'array'
                                                          then d.value -> 'klart_nar' else '[]'::jsonb end) order by d.ordinality)
      from jsonb_array_elements(v_urval -> 'delar') with ordinality d), '[]'::jsonb));
end $fn$;
revoke all on function public.zeus_provarloop_underlag_514(uuid) from public, anon, authenticated;
grant execute on function public.zeus_provarloop_underlag_514(uuid) to service_role;

create function public.zeus_selftest_provarloop_514()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov514$
declare
  v_order uuid := (select id from zeus_byggorder order by created_at desc limit 1);
  v_av jsonb := '{"rad": 1}';
  v_pa jsonb;
  v_okand text;
begin
  -- Spärren ställs om i en undertransaktion som rullas tillbaka, så att provet ger samma svar av och på.
  begin
    update zeus_installningar set varde = 'false' where nyckel = 'provarloop.aktiv';
    v_av := zeus_provarloop_underlag_514(v_order);
    update zeus_installningar set varde = 'true' where nyckel = 'provarloop.aktiv';
    if v_order is not null then
      v_pa := zeus_provarloop_underlag_514(v_order);
    end if;
    begin
      perform zeus_provarloop_underlag_514('00000000-0000-4000-8000-000000000514');
    exception when others then v_okand := sqlerrm;
    end;
    raise exception using errcode = 'Z0514';
  exception when sqlstate 'Z0514' then null;
  end;
  return query select '1. Spärren finns och är en av/på-inställning som är av från början',
    exists (select 1 from zeus_installningar where nyckel = 'provarloop.aktiv' and typ = 'bool' and standard = 'false'::jsonb), 'ok';
  return query select '2. Av: inget underlag', v_av is null, coalesce(v_av::text, 'null');
  return query select '3. På: underlaget säger om hela planen gäller och vilka delar',
    v_order is null or (jsonb_typeof(v_pa -> 'hela') = 'boolean' and jsonb_typeof(v_pa -> 'delar') = 'array'),
    case when v_order is null then 'ingen order att pröva' else 'ok' end;
  return query select '4. En okänd order stoppas', v_okand like '%ordern finns inte (514)%', coalesce(v_okand, 'inget fel');
  return query select '5. Bara molnet får läsa underlaget',
    has_function_privilege('service_role', 'public.zeus_provarloop_underlag_514(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_provarloop_underlag_514(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_provarloop_underlag_514(uuid)', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_selftest_provarloop_514()', 'execute'), 'ok';
end $prov514$;
revoke all on function public.zeus_selftest_provarloop_514() from public, anon, authenticated, service_role;
