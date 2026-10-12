-- 044: Board OS tak och intäktstrappan som styrande inställningar (spec 0.10,
-- docs/PLAN.md B6). Tobias beslut 2026-10-12:
--   1. Taken ändras i Kommandobryggan, bara av ägaren, loggat och möjligt att
--      ångra (zeus_installningar har ägarspärr, ändringslogg och ångra).
--      Stadgans "i en migration" ersätts.
--   2. Intäktstrappan följer planens grindar: 5 000, 25 000, 50 000 och
--      75 000 kr/mån (steg 2-5). Steg 1 är fortfarande den första kronan.
--
-- Standardvärdena är dagens tak, så spärrarna svarar likadant som innan.
-- Agenterna kan inte ändra dem: zeus_styrning_guard släpper bara ägaren och SQL.

-- ================================================================ inställningar

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('boardos.platser_max', '10', '10', 'heltal', 1, 30, null, 'projekt',
   'Högst så många aktiva projekt i portföljen, hur många platser som än låsts upp.'),
  ('boardos.platser_fran_start', '3', '3', 'heltal', 1, 30, null, 'projekt',
   'Öppna platser från start. En till öppnas för varje projekt med en verifierad intäkt.'),
  ('boardos.max_kop_sek', '500', '500', 'heltal', 0, 100000, null, 'kr',
   'Ett enskilt köp över detta belopp nekas. Köp är alltid förslag som ägaren godkänner.'),
  ('boardos.manadstak_sek', '2000', '2000', 'heltal', 0, 1000000, null, 'kr per månad',
   'Månadstak för uppdragens API-kostnad och godkända köp tillsammans. När det nås stoppas köp och styrelsecykler till nästa månad.'),
  ('boardos.styrelseuppdrag_per_dygn', '12', '12', 'heltal', 0, 200, null, 'uppdrag',
   'Högst så många uppdrag kan styrelsen dela ut per dygn (svensk tid).'),
  ('trappa.steg2_sek', '5000', '5000', 'heltal', 1, 10000000, null, 'kr per månad',
   'Intäktstrappan steg 2: nettovinst en hel kalendermånad. Steg 1 är den första verifierade kronan.'),
  ('trappa.steg3_sek', '25000', '25000', 'heltal', 1, 10000000, null, 'kr per månad',
   'Intäktstrappan steg 3: nettovinst en hel kalendermånad.'),
  ('trappa.steg4_sek', '50000', '50000', 'heltal', 1, 10000000, null, 'kr per månad',
   'Intäktstrappan steg 4: nettovinst en hel kalendermånad.'),
  ('trappa.steg5_sek', '75000', '75000', 'heltal', 1, 10000000, null, 'kr per månad',
   'Intäktstrappan steg 5, planens mål: nettovinst en hel kalendermånad.');

-- Trappans steg ska öka strikt.
create or replace function zeus_trappa_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  forra numeric := null;
  v numeric;
  k text;
begin
  if new.nyckel not like 'trappa.steg%' then
    return new;
  end if;
  foreach k in array array['trappa.steg2_sek', 'trappa.steg3_sek', 'trappa.steg4_sek', 'trappa.steg5_sek'] loop
    if k = new.nyckel then
      v := (new.varde #>> '{}')::numeric;
    else
      select (varde #>> '{}')::numeric into v from zeus_installningar where nyckel = k;
    end if;
    if v is not null then
      if forra is not null and v <= forra then
        raise exception 'zeus_spärr: trappans steg måste öka (% är inte högre än steget före)', v;
      end if;
      forra := v;
    end if;
  end loop;
  return new;
end $$;

create trigger zeus_installningar_trappa before insert or update on zeus_installningar
  for each row execute function zeus_trappa_guard();

create or replace function zeus_boardos_tal(p_nyckel text)
returns numeric language sql stable security definer set search_path = public as $$
  select (zeus_installning(p_nyckel) #>> '{}')::numeric
$$;

-- ================================================================ spärrarna läser inställningarna

create or replace function public.board_budget_status()
returns table (api_sek numeric, purchases_sek numeric, total_sek numeric,
               cap_sek numeric, remaining_sek numeric, blocked boolean)
language sql stable security definer set search_path = public as $$
  with month_start as (
    select date_trunc('month', now() at time zone 'Europe/Stockholm') as m
  ),
  tak as (select zeus_boardos_tal('boardos.manadstak_sek') as sek),
  api as (
    select coalesce(sum(t.cost_sek), 0) as sek
    from agent_tasks t, month_start
    where t.cost_sek is not null
      and t.created_at at time zone 'Europe/Stockholm' >= month_start.m
  ),
  buys as (
    select coalesce(sum(l.amount_sek), 0) as sek
    from board_ledger l, month_start
    where l.kind = 'köp' and l.status in ('godkänd','bokförd')
      and l.created_at at time zone 'Europe/Stockholm' >= month_start.m
  )
  select api.sek, buys.sek, api.sek + buys.sek, tak.sek,
         greatest(tak.sek - (api.sek + buys.sek), 0),
         (api.sek + buys.sek) >= tak.sek
  from api, buys, tak;
$$;

create or replace function public.enforce_budget_caps()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  spent numeric;
  max_kop numeric := zeus_boardos_tal('boardos.max_kop_sek');
  tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
begin
  if new.kind = 'köp' then
    if new.amount_sek > max_kop then
      raise exception 'Enskilt köp över % kr kräver ägarens klick (taket ändras bara av ägaren, i Kommandobryggan).', max_kop;
    end if;
    if new.status in ('godkänd','bokförd') then
      select total_sek into spent from public.board_budget_status();
      if spent + new.amount_sek > tak then
        raise exception 'Månadstaket % kr skulle överskridas (förbrukat: % kr). Alla köp stoppas till nästa månad.', tak, round(spent);
      end if;
    end if;
  end if;
  return new;
end $$;

create or replace function public.enforce_board_dispatch_cap()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  today_count int;
  tak int := zeus_boardos_tal('boardos.styrelseuppdrag_per_dygn')::int;
begin
  if new.source = 'board' then
    select count(*) into today_count
    from agent_tasks
    where source = 'board'
      and created_at at time zone 'Europe/Stockholm'
          >= date_trunc('day', now() at time zone 'Europe/Stockholm');
    if today_count >= tak then
      raise exception 'Styrelsens dagliga uppdragstak (%) är nått.', tak;
    end if;
  end if;
  return new;
end $$;

create or replace function public.board_slot_cap()
returns int language sql stable security definer set search_path = public as $$
  select least(zeus_boardos_tal('boardos.platser_max'),
               zeus_boardos_tal('boardos.platser_fran_start') + (
    select count(distinct r.project_id)
    from board_revenue r
    where r.kind = 'verifierad' and r.amount_sek > 0
  ))::int;
$$;

create or replace function public.enforce_active_project_cap()
returns trigger language plpgsql security definer set search_path = public as $$
declare active_count int; cap int; maxtak int := zeus_boardos_tal('boardos.platser_max')::int;
begin
  if new.status = 'aktiv' then
    select count(*) into active_count from board_projects
    where status = 'aktiv' and id <> new.id;
    cap := public.board_slot_cap();
    if active_count >= cap then
      raise exception 'Platstaket är nått: % av % platser är öppna och alla är upptagna. En ny plats öppnas när ett projekt får sin första verifierade intäkt. Pausa eller döda ett projekt först.', cap, maxtak;
    end if;
  end if;
  new.updated_at := now();
  if new.status in ('dödad') and new.closed_at is null then
    new.closed_at := now();
  end if;
  return new;
end $$;

-- Steg 1 är den första kronan (inget belopp); steg 2-5 ur inställningarna.
create or replace function public.board_step_threshold(p_step int)
returns numeric language sql stable security definer set search_path = public as $$
  select case p_step
    when 2 then zeus_boardos_tal('trappa.steg2_sek')
    when 3 then zeus_boardos_tal('trappa.steg3_sek')
    when 4 then zeus_boardos_tal('trappa.steg4_sek')
    when 5 then zeus_boardos_tal('trappa.steg5_sek')
    else null end;
$$;

create or replace function public.board_ladder_status()
returns table (step int, step_since date, net_this_month numeric,
               verified_this_month numeric, next_step int,
               next_threshold numeric, distance_sek numeric,
               unlocks text, below_since date)
language sql stable security definer set search_path = public as $$
  with s as (select * from board_ladder_state where id = 1),
       n as (select * from public.board_month_net(null)),
       ever as (select coalesce(sum(amount_sek), 0) as sek
                from board_revenue where kind = 'verifierad')
  select s.step, s.step_since, n.net_sek, n.verified_sek,
         s.step + 1,
         public.board_step_threshold(s.step + 1),
         case
           when s.step = 0 then null          -- steg 1 är den första kronan, inget belopp
           else greatest(public.board_step_threshold(s.step + 1) - n.net_sek, 0)
         end,
         case s.step + 1
           when 1 then 'Plats 4 i portföljen öppnas'
           when 2 then 'Styrelsen får FÖRESLÅ mandatnivå 2 (publicera i godkända kanaler)'
           when 3 then 'Styrelsen får FÖRESLÅ mandatnivå 3 (återinvestering)'
           when 4 then 'Styrelsen får FÖRESLÅ omprövning av budgettaket'
           when 5 then 'Planens målnivå: styrelsen föreslår själv ett kvartalsmål, ägaren godkänner'
           else 'Målnivån är nådd; styrelsen föreslår kvartalsmål, ägaren godkänner'
         end,
         s.below_since
  from s, n, ever;
$$;

-- ================================================================ rättigheter

revoke execute on function zeus_trappa_guard() from public, anon, authenticated;
revoke execute on function zeus_boardos_tal(text) from public, anon;
revoke execute on function public.board_step_threshold(int) from public, anon;
revoke execute on function public.board_budget_status() from public, anon;
revoke execute on function public.board_slot_cap() from public, anon;
revoke execute on function public.board_ladder_status() from public, anon;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_boardos();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_boardos()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; n int; v numeric;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  test := 'standardvärdena är de tidigare taken och planens trappa';
  ok := (select string_agg(nyckel || '=' || (standard #>> '{}'), ',' order by nyckel) from zeus_installningar
         where nyckel like 'boardos.%' or nyckel like 'trappa.%')
        = 'boardos.manadstak_sek=2000,boardos.max_kop_sek=500,boardos.platser_fran_start=3,boardos.platser_max=10,'
          'boardos.styrelseuppdrag_per_dygn=12,trappa.steg2_sek=5000,trappa.steg3_sek=25000,trappa.steg4_sek=50000,trappa.steg5_sek=75000';
  detalj := case when ok then 'ok' else 'standardvärdena skiljer sig' end; return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '3000' where nyckel = 'boardos.manadstak_sek';
    update zeus_installningar set varde = '100' where nyckel = 'boardos.max_kop_sek';
    select cap_sek into v from board_budget_status();
    if v <> 3000 then msg := 'månadstaket följde inte med (' || v || ')'; end if;
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into board_ledger (kind, amount_sek, purpose) values ('köp', 150, 'selftest');
      if msg is null then msg := 'ett köp över det nya maxbeloppet släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%över 100 kr%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren ändrar taken och spärrarna följer med';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      update zeus_installningar set varde = '999999' where nyckel = 'boardos.manadstak_sek';
      msg := 'service_role fick höja månadstaket';
    exception when others then null;
    end;
    begin
      update zeus_installningar set varde = '1' where nyckel = 'trappa.steg5_sek';
      if msg is null then msg := 'service_role fick ändra trappan'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'agenter (service_role) kan inte ändra taken eller trappan';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '4000' where nyckel = 'trappa.steg3_sek';
    msg := 'en trappa som inte ökar släpptes igenom';
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm = 'zeus_selftest_rollback' then null;
    elsif sqlerrm not like '%trappans steg måste öka%' then msg := sqlerrm;
    end if;
  end;
  test := 'trappans steg måste öka';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '2' where nyckel = 'boardos.platser_fran_start';
    select count(distinct project_id) into n from board_revenue where kind = 'verifierad' and amount_sek > 0;
    if board_slot_cap() <> least(10, 2 + n) then msg := 'platstaket blev ' || board_slot_cap(); end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'platserna följer inställningarna';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    update zeus_installningar set varde = '0' where nyckel = 'boardos.styrelseuppdrag_per_dygn';
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, source, workspace_id) values ('selftest', 'board', ws_zeus);
    msg := 'ett styrelseuppdrag släpptes igenom med dygnstak 0';
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm = 'zeus_selftest_rollback' then null;
    elsif sqlerrm not like '%uppdragstak (0)%' then msg := sqlerrm;
    end if;
  end;
  test := 'styrelsens dygnstak följer inställningen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'trappans steg: 50 000 och 75 000 kr, inget steg 6';
  ok := board_step_threshold(2) = (select (varde #>> '{}')::numeric from zeus_installningar where nyckel = 'trappa.steg2_sek')
    and board_step_threshold(4) = (select (varde #>> '{}')::numeric from zeus_installningar where nyckel = 'trappa.steg4_sek')
    and board_step_threshold(5) = (select (varde #>> '{}')::numeric from zeus_installningar where nyckel = 'trappa.steg5_sek')
    and board_step_threshold(6) is null and board_step_threshold(1) is null;
  detalj := case when ok then 'ok' else 'trappans steg läses inte ur inställningarna' end; return next;

  test := 'spärren är stängd; trappan och budgeten är stängda för anon';
  ok := not has_function_privilege('anon', 'zeus_trappa_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_trappa_guard()', 'execute')
    and not has_function_privilege('anon', 'board_step_threshold(integer)', 'execute')
    and not has_function_privilege('anon', 'board_budget_status()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_boardos() from public, anon, authenticated;
