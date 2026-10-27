-- 171: mätbart mål i projektets sidhuvud (Tobias 2026-10-27: "ja, skriv PR:en, börja med Stripe";
-- "ja, lägg in den i #280" om besöksräknaren som andra källa).
--
--   board_projects.goal_target   målvärdet som tal (fritexten goal_metric finns kvar).
--   board_projects.goal_unit     vad som räknas: betalda_kop, anvandare, besokare eller annat.
--   board_projects.goal_source   varifrån det aktuella värdet läses: stripe, besok eller null (okänt).
--   zeus_projektmal_satt         ägarens enda väg att sätta eller ta bort ett mätbart mål.
--   zeus_projekt_mal             vyn sidhuvudet läser: mål, enhet, källa och aktuellt värde.
--
-- Första källan är Stripe. Varje betald Checkout-session blir en verifierad intäkt i board_revenue med
-- källan stripe:<sessionens id> (083/089). Värdet är antalet sådana köp per projekt. Stripe-händelserna
-- sparar ingen kund, så måttet heter "betalda köp", inte "kunder", och återbetalningar dras inte av:
-- det är ett bruttotal.
--
-- Andra källan är besöksräknaren (091, i drift). Besökaren är en hash där datumet ingår, så samma person
-- räknas en gång per dag. Värdet är därför besök (unika per dag) de senaste 30 dagarna, inte unika
-- besökare. Har projektet aldrig fått ett enda besök är räknaren inte bevisat igång, och värdet är okänt.
--
-- Utan källa är värdet null och visas som okänt, aldrig som 0.
--
-- Bara ägaren sätter målet. Styrelsen och workern (service_role) kan inte ändra mål-kolumnerna.
-- Inga pengar, mandat eller flaggor; målet styr inget i Zeus. Inga data tas bort eller skrivs över.

alter table board_projects
  add column goal_target numeric check (goal_target is null or (goal_target > 0 and goal_target <= 100000000)),
  add column goal_unit text check (goal_unit is null or goal_unit in ('betalda_kop', 'anvandare', 'besokare', 'annat')),
  add column goal_source text check (goal_source is null or goal_source in ('stripe', 'besok'));
alter table board_projects
  add constraint board_projects_goal_helt check ((goal_target is null) = (goal_unit is null)),
  add constraint board_projects_goal_kalla check (goal_source is null
    or (goal_source = 'stripe' and goal_unit = 'betalda_kop' and goal_target is not null)
    or (goal_source = 'besok' and goal_unit = 'besokare' and goal_target is not null));

comment on column board_projects.goal_target is
  'Mätbart mål (171), till exempel 100. Sätts bara av ägaren via zeus_projektmal_satt.';
comment on column board_projects.goal_unit is
  'Vad målet räknar (171): betalda_kop, anvandare, besokare eller annat.';
comment on column board_projects.goal_source is
  'Varifrån aktuellt värde läses (171): stripe (betalda Checkout-köp), besok (besök unika per dag, 30 dagar) eller null (okänt).';

-- Mål-kolumnerna ändras bara av zeus_projektmal_satt (eller SQL utan inloggning).
create or replace function zeus_projektmal_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if (tg_op = 'INSERT' and (new.goal_target is not null or new.goal_unit is not null or new.goal_source is not null))
     or (tg_op = 'UPDATE' and (new.goal_target is distinct from old.goal_target
                               or new.goal_unit is distinct from old.goal_unit
                               or new.goal_source is distinct from old.goal_source)) then
    if coalesce(current_setting('zeus.projektmal_fn', true), '') <> '1' and zeus_request_role() <> '' then
      raise exception 'zeus_spärr: projektets mätbara mål sätts bara av ägaren (zeus_projektmal_satt)';
    end if;
  end if;
  return new;
end $$;
create trigger zeus_projektmal_guard before insert or update on board_projects
  for each row execute function zeus_projektmal_guard();

-- Ägaren sätter målet: värde och enhet; Stripe som källa bara för betalda köp och besöksräknaren bara
-- för besökare. p_mal null tar bort
-- det mätbara målet (fritexten goal_metric rörs inte).
create or replace function zeus_projektmal_satt(p_projekt uuid, p_mal numeric, p_enhet text, p_kalla text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_status text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren sätter ett projekts mål';
  end if;
  select status into v_status from board_projects where id = p_projekt;
  if v_status is null then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if v_status = 'dödad' then
    raise exception 'zeus_spärr: projektet är avslutat';
  end if;
  if p_mal is null then
    if p_enhet is not null or p_kalla is not null then
      raise exception 'zeus_spärr: ta bort målet utan enhet och källa';
    end if;
  else
    if p_mal <= 0 or p_mal > 100000000 then
      raise exception 'zeus_spärr: målet är ett tal större än 0';
    end if;
    if coalesce(p_enhet, '') not in ('betalda_kop', 'anvandare', 'besokare', 'annat') then
      raise exception 'zeus_spärr: okänd enhet';
    end if;
    if p_kalla is not null and not ((p_kalla = 'stripe' and p_enhet = 'betalda_kop')
                                    or (p_kalla = 'besok' and p_enhet = 'besokare')) then
      raise exception 'zeus_spärr: Stripe är källa bara för betalda köp och besöksräknaren bara för besökare';
    end if;
  end if;
  perform set_config('zeus.projektmal_fn', '1', true);
  update board_projects set goal_target = p_mal, goal_unit = p_enhet, goal_source = p_kalla where id = p_projekt;
  perform set_config('zeus.projektmal_fn', '', true);
  insert into agent_events (event_type, data)
  values ('projekt_mal_satt', jsonb_build_object('project_id', p_projekt, 'mal', p_mal, 'enhet', p_enhet, 'kalla', p_kalla));
  return jsonb_build_object('project_id', p_projekt, 'mal', p_mal, 'enhet', p_enhet, 'kalla', p_kalla);
end $$;

-- Ett betalt Stripe-köp: en verifierad intäkt från en betald Checkout-session (zeus_stripe_boka_session).
-- Återbetalningar och tvister har andra källor (stripe:aterbetalning:..., negativa belopp) och räknas inte.
-- Ett besök: en distinkt besökarhash i zeus_projekt_besok de senaste 30 dagarna (hashen byts varje dag).
-- Utan något besök någonsin är räknaren inte bevisat igång för projektet, och värdet är null.
create or replace view zeus_projekt_mal with (security_invoker = true) as
select p.id as project_id,
       p.name as projekt,
       p.goal_metric as mal_text,
       p.goal_deadline as deadline,
       p.goal_target as mal,
       p.goal_unit as enhet,
       p.goal_source as kalla,
       case when p.goal_source = 'stripe' then coalesce(k.antal, 0)
            when p.goal_source = 'besok' and b.nagonsin then b.antal end as varde,
       coalesce(p.goal_source = 'stripe' or (p.goal_source = 'besok' and b.nagonsin), false) as verifierad,
       case when p.goal_source = 'stripe' then k.senaste
            when p.goal_source = 'besok' and b.nagonsin then b.senaste end as senaste,
       now() as matt_at
from board_projects p
left join lateral (
  select count(*)::bigint as antal, max(r.created_at) as senaste
  from board_revenue r
  where r.project_id = p.id and r.kind = 'verifierad' and r.amount_sek > 0
    and r.source ~ '^stripe:cs_[A-Za-z0-9_]+$'
) k on p.goal_source = 'stripe'
left join lateral (
  select exists (select 1 from zeus_projekt_besok x where x.project_id = p.id) as nagonsin,
         (select count(distinct x.besokare)::bigint from zeus_projekt_besok x
           where x.project_id = p.id and x.created_at > now() - interval '30 days') as antal,
         (select max(x.created_at) from zeus_projekt_besok x where x.project_id = p.id) as senaste
) b on p.goal_source = 'besok'
where p.status <> 'dödad';

comment on view zeus_projekt_mal is
  'Projektets mätbara mål (171) med aktuellt värde. Stripe: antal betalda Checkout-köp (brutto). Besök: unika per dag, 30 dagar; null om projektet aldrig fått ett besök. Utan källa är varde null (okänt).';

revoke all on zeus_projekt_mal from public, anon, authenticated, service_role;
grant select on zeus_projekt_mal to authenticated;
revoke all on function zeus_projektmal_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_projektmal_satt(uuid, numeric, text, text) from public, anon, service_role;
grant execute on function zeus_projektmal_satt(uuid, numeric, text, text) to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_projektmal();  Allt rullas tillbaka.
-- Inte security definer: testet byter roll för att pröva RLS som en vanlig användare (som 147).
create or replace function zeus_selftest_projektmal()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  pid uuid;
  annan uuid;
  rad zeus_projekt_mal;
  msg text;
  n int;
begin
  -- Två projekt skapade som SQL utan inloggning (som ägarens egna projekt), och intäkter på dem.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('Självtest mål', 'selftest 171', 'pausad') returning id into pid;
    insert into board_projects (name, thesis, status) values ('Självtest annat', 'selftest 171', 'pausad') returning id into annan;
    insert into board_revenue (project_id, amount_sek, kind, source) values
      (pid, 99, 'verifierad', 'stripe:cs_test_selftest_1'),
      (pid, 149, 'verifierad', 'stripe:cs_live_selftest_2'),
      (pid, -99, 'verifierad', 'stripe:aterbetalning:ch_selftest:9900'),
      (pid, 500, 'verifierad', 'faktura 171-1'),
      (pid, 50, 'antagen', 'stripe:cs_test_selftest_3'),
      (annan, 99, 'verifierad', 'stripe:cs_test_selftest_4');

    -- Ägaren sätter ett mål med Stripe som källa.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projektmal_satt(pid, 100, 'betalda_kop', 'stripe');
    select * into rad from zeus_projekt_mal where project_id = pid;
    if rad.mal is distinct from 100 or rad.enhet is distinct from 'betalda_kop' or rad.kalla is distinct from 'stripe' then
      msg := 'målet sattes inte';
    elsif rad.varde is distinct from 2 then
      msg := 'två betalda köp skulle räknas (inte återbetalning, faktura, antagen eller annat projekt), fick ' || coalesce(rad.varde::text, 'null');
    elsif rad.verifierad is not true or rad.senaste is null then
      msg := 'ett Stripe-värde är verifierat och har en senaste tid';
    end if;

    -- Utan källa är värdet okänt (null), aldrig 0.
    if msg is null then
      perform zeus_projektmal_satt(pid, 100, 'anvandare', null);
      select * into rad from zeus_projekt_mal where project_id = pid;
      if rad.varde is not null or rad.verifierad is not false or rad.senaste is not null then
        msg := 'ett mål utan källa har okänt värde, fick ' || coalesce(rad.varde::text, 'null');
      end if;
    end if;
    -- Stripe utan köp är ett verifierat 0.
    if msg is null then
      perform zeus_projektmal_satt(annan, 10, 'betalda_kop', 'stripe');
      delete from board_revenue where project_id = annan;
      select * into rad from zeus_projekt_mal where project_id = annan;
      if rad.varde is distinct from 0 or rad.verifierad is not true then
        msg := 'Stripe utan köp är ett verifierat 0';
      end if;
    end if;
    -- p_mal null tar bort målet men inte fritexten.
    if msg is null then
      update board_projects set goal_metric = '100 betalda köp' where id = pid;
      perform zeus_projektmal_satt(pid, null, null, null);
      select * into rad from zeus_projekt_mal where project_id = pid;
      if rad.mal is not null or rad.enhet is not null or rad.kalla is not null or rad.mal_text is distinct from '100 betalda köp' then
        msg := 'borttaget mål ska lämna fritexten kvar';
      end if;
    end if;
  exception when others then
    msg := 'oväntat fel: ' || sqlerrm;
  end;
  test := 'ägaren sätter mål; Stripe räknar betalda köp; utan källa okänt'; ok := msg is null; detalj := msg; return next;

  -- Besöksräknaren: distinkta besökarhashar de senaste 30 dagarna; utan något besök någonsin okänt.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projektmal_satt(pid, 1000, 'besokare', 'besok');
    select * into rad from zeus_projekt_mal where project_id = pid;
    if rad.varde is not null or rad.verifierad is not false then
      msg := 'utan något besök är räknaren inte bevisad igång: värdet ska vara okänt, fick ' || coalesce(rad.varde::text, 'null');
    end if;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, besokare, created_at) values
      (pid, 'sidvisning', '/', repeat('a', 64), now() - interval '1 day'),
      (pid, 'sidvisning', '/om', repeat('a', 64), now() - interval '1 day'),
      (pid, 'sidvisning', '/', repeat('b', 64), now() - interval '2 hours'),
      (pid, 'sidvisning', '/', repeat('c', 64), now() - interval '40 days'),
      (annan, 'sidvisning', '/', repeat('d', 64), now() - interval '1 hour');
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    select * into rad from zeus_projekt_mal where project_id = pid;
    if msg is null and (rad.varde is distinct from 2 or rad.verifierad is not true or rad.senaste is null) then
      msg := 'två besök (unika per dag, 30 dagar, bara projektets) skulle räknas, fick ' || coalesce(rad.varde::text, 'null');
    end if;
  exception when others then
    msg := coalesce(msg || '; ', '') || 'oväntat fel: ' || sqlerrm;
  end;
  -- Bara besök äldre än 30 dagar: räknaren är bevisad igång, så 0 är ett mätt värde.
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, thesis, status) values ('Självtest besök', 'selftest 171', 'pausad') returning id into annan;
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, besokare, created_at)
    values (annan, 'sidvisning', '/', repeat('e', 64), now() - interval '45 days');
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projektmal_satt(annan, 50, 'besokare', 'besok');
    select * into rad from zeus_projekt_mal where project_id = annan;
    if rad.varde is distinct from 0 or rad.verifierad is not true then
      msg := coalesce(msg || '; ', '') || 'bara gamla besök ger ett mätt 0, fick ' || coalesce(rad.varde::text, 'null');
    end if;
  exception when others then
    msg := coalesce(msg || '; ', '') || 'oväntat fel: ' || sqlerrm;
  end;
  test := 'besöksräknaren: unika per dag i 30 dagar; inget besök någonsin är okänt'; ok := msg is null; detalj := msg; return next;

  -- Ogiltiga mål nekas.
  msg := null;
  for n in 1..8 loop
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      case n
        when 1 then perform zeus_projektmal_satt(pid, 0, 'betalda_kop', null);
        when 2 then perform zeus_projektmal_satt(pid, 10, 'kunder', null);
        when 3 then perform zeus_projektmal_satt(pid, 10, 'anvandare', 'stripe');
        when 4 then perform zeus_projektmal_satt(pid, 10, 'betalda_kop', 'vercel');
        when 5 then perform zeus_projektmal_satt(pid, null, 'betalda_kop', null);
        when 6 then perform zeus_projektmal_satt('99999999-9999-9999-9999-999999999999', 10, 'betalda_kop', null);
        when 7 then perform zeus_projektmal_satt(pid, 10, 'betalda_kop', 'besok');
        when 8 then perform zeus_projektmal_satt(pid, 10, 'besokare', 'stripe');
      end case;
      msg := coalesce(msg || '; ', '') || 'fall ' || n || ' släpptes igenom';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fall ' || n || ': ' || sqlerrm; end if;
    end;
  end loop;
  test := 'ogiltiga mål nekas'; ok := msg is null; detalj := msg; return next;

  -- Bara ägaren: en annan inloggad och workern (service_role) kan varken sätta målet eller skriva kolumnerna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    perform zeus_projektmal_satt(pid, 5, 'betalda_kop', null);
    msg := 'en annan användare satte målet';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'annan användare: ' || sqlerrm; end if;
  end;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    update board_projects set goal_target = 7, goal_unit = 'annat' where id = pid;
    msg := coalesce(msg || '; ', '') || 'workern skrev mål-kolumnerna direkt';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'workern: ' || sqlerrm; end if;
  end;
  begin
    -- Andra kolumner får workern fortfarande ändra (styrelsens vanliga uppdateringar).
    perform set_config('request.jwt.claims', agent_claims, true);
    update board_projects set waiting_on_owner = true where id = pid;
  exception when others then
    msg := coalesce(msg || '; ', '') || 'workern stoppades från en vanlig uppdatering: ' || sqlerrm;
  end;
  test := 'bara ägaren sätter målet; workern kan inte skriva mål-kolumnerna'; ok := msg is null; detalj := msg; return next;

  -- RLS: vyn är security_invoker, så en annan inloggad ser inga mål.
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_projekt_mal where project_id in (pid, annan);
    execute 'reset role';
    if n <> 0 then msg := 'en annan användare såg ' || n || ' mål'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_projekt_mal where project_id in (pid, annan);
    execute 'reset role';
    if n <> 2 then msg := coalesce(msg || '; ', '') || 'ägaren såg ' || n || ' av 2 mål'; end if;
  exception when others then
    execute 'reset role';
    msg := 'oväntat fel: ' || sqlerrm;
  end;
  test := 'bara ägaren ser målen (security_invoker)'; ok := msg is null; detalj := msg; return next;

  test := 'rättigheter: bara inloggade läser vyn och anropar zeus_projektmal_satt';
  ok := has_table_privilege('authenticated', 'zeus_projekt_mal', 'select')
    and not has_table_privilege('anon', 'zeus_projekt_mal', 'select')
    and not has_function_privilege('anon', 'zeus_projektmal_satt(uuid, numeric, text, text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projektmal_satt(uuid, numeric, text, text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_projektmal_satt(uuid, numeric, text, text)', 'execute');
  detalj := null; return next;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then
    test := 'självtestet avbröts'; ok := false; detalj := sqlerrm; return next;
  end if;
end $$;
revoke all on function zeus_selftest_projektmal() from public, anon, authenticated, service_role;
