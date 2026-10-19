-- 128: kostnadstak per idé och rond (BO-ZEUS-02 punkt 4, Tobias 2026-10-19: "tak 25" och
-- "jag vill ha möjligheten att kunna öka budgeten").
--
-- Analysen av en idé (rådets skills, Domaren, The board och omförsök) stoppas i växeln när
-- ronden har kostat taket. En ny rond börjar om från noll och kräver ägarens klick som förut.
--
--   rad.tak_per_ide_sek       standardtaket per rond, 25 kr. Ändras i Inställningar.
--   zeus_ide_tak              ägarens eget tak för en idé (högre eller lägre), med motivering.
--                             Bara nya rader; det senaste gäller och historiken står kvar.
--   zeus_ide_satt_tak(...)    ägarens knapp på idékortet.
--   zeus_vaxel_ide_tak_guard  växelns spärr: en reservation som skulle ta ronden över taket nekas.
--   zeus_ide_kostnad          vyn: rondens kostnad mot taket per idé.
--
-- Arbetsytans månadsbudget, Zeus 500 kr och uppdragets budget (055) gäller som förut.
-- Inga data tas bort eller skrivs över.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('rad.tak_per_ide_sek', '25', '25', 'heltal', 0, 500, null, 'kr',
   'Högsta kostnad för en rond i analysen av en idé (skills, Domaren, The board och omförsök). Ägaren kan sätta ett eget tak per idé på idékortet. En ny rond börjar om från noll.')
on conflict (nyckel) do nothing;

create table zeus_ide_tak (
  id uuid primary key default gen_random_uuid(),
  nr bigint generated always as identity,
  ide_id uuid not null,
  tak_sek numeric(10, 2) not null check (tak_sek >= 0 and tak_sek <= 500),
  motivering text not null check (length(btrim(motivering)) between 3 and 500),
  created_at timestamptz not null default now()
);
create index zeus_ide_tak_ide on zeus_ide_tak (ide_id, nr desc);
comment on table zeus_ide_tak is
  'Ägarens eget kostnadstak per rond för en idé (128). Bara nya rader; den senaste (högst nr) gäller. Ingen främmande nyckel: en raderad idé (122) lämnar historiken kvar.';
alter table zeus_ide_tak enable row level security;
create policy zeus_ide_tak_agare on zeus_ide_tak for select to authenticated using (public.is_admin());
revoke all on zeus_ide_tak from anon, authenticated, service_role;
grant select on zeus_ide_tak to authenticated;

create or replace function zeus_ide_tak_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: ett tak ändras eller tas aldrig bort; sätt ett nytt';
  end if;
  if coalesce(current_setting('zeus.ide_tak_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: ett tak sätts bara med zeus_ide_satt_tak';
  end if;
  return new;
end $$;
create trigger zeus_ide_tak_guard before insert or update or delete on zeus_ide_tak
  for each row execute function zeus_ide_tak_guard();

-- Taket för en idé: ägarens senaste, annars standardtaket.
create or replace function zeus_ide_tak_sek(p_ide uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select t.tak_sek from zeus_ide_tak t where t.ide_id = p_ide order by t.nr desc limit 1),
                  (zeus_installning('rad.tak_per_ide_sek') #>> '{}')::numeric)
$$;

-- Vad en rond har kostat: alla reservationer och anrop för rondens uppdrag, också omförsök.
create or replace function zeus_rad_kostnad_sek(p_rad uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(l.kostnad_sek), 0) from zeus_vaxel_log l join agent_tasks t on t.id = l.task_id
  where t.rad_id = p_rad and l.status in ('reserverad', 'klar', 'fel')
$$;

-- Ägarens knapp: sätt ett eget tak för idén.
create or replace function zeus_ide_satt_tak(p_ide uuid, p_tak_sek numeric, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_rad uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren sätter en idés tak';
  end if;
  if not exists (select 1 from zeus_ideer where id = p_ide) then
    raise exception 'zeus_spärr: idén finns inte';
  end if;
  if p_tak_sek is null or p_tak_sek < 0 or p_tak_sek > 500 then
    raise exception 'zeus_spärr: taket ska vara 0–500 kr';
  end if;
  perform set_config('zeus.ide_tak_fn', '1', true);
  insert into zeus_ide_tak (ide_id, tak_sek, motivering) values (p_ide, round(p_tak_sek, 2), btrim(coalesce(p_motivering, '')));
  perform set_config('zeus.ide_tak_fn', '', true);
  v_rad := (select r.id from zeus_rad r where r.ide_id = p_ide order by r.created_at desc, r.id desc limit 1);
  return jsonb_build_object('ide_id', p_ide, 'tak_sek', zeus_ide_tak_sek(p_ide),
                            'kostnad_sek', case when v_rad is null then 0 else zeus_rad_kostnad_sek(v_rad) end);
end $$;

-- Växelns spärr för idéns rond. Körs bredvid zeus_vaxel_reserve_guard; båda måste släppa igenom.
create or replace function zeus_vaxel_ide_tak_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  v_rad uuid;
  v_ide uuid;
  v_tak numeric;
  v_kostnad numeric;
begin
  if new.status <> 'reserverad' or new.task_id is null then
    return new;
  end if;
  select t.rad_id, r.ide_id into v_rad, v_ide from agent_tasks t join zeus_rad r on r.id = t.rad_id
   where t.id = new.task_id;
  if v_ide is null then
    return new;
  end if;
  v_tak := zeus_ide_tak_sek(v_ide);
  v_kostnad := zeus_rad_kostnad_sek(v_rad);
  if v_kostnad + new.kostnad_sek > v_tak then
    raise exception 'budget_spärr: analysen av idén har kostat % av % kr i den här ronden; anropet skulle kosta upp till % kr. Höj taket på idékortet eller starta en ny rond (rad.tak_per_ide_sek).',
      round(v_kostnad, 2), v_tak, round(new.kostnad_sek, 2);
  end if;
  return new;
end $$;
create trigger zeus_vaxel_ide_tak_guard before insert on zeus_vaxel_log
  for each row execute function zeus_vaxel_ide_tak_guard();

-- Rondens kostnad mot taket per idé. Bara ägaren ser raderna.
create or replace view zeus_ide_kostnad with (security_invoker = true) as
select i.id as ide_id, r.id as rad_id,
       case when r.id is null then 0 else zeus_rad_kostnad_sek(r.id) end as kostnad_sek,
       zeus_ide_tak_sek(i.id) as tak_sek,
       exists (select 1 from zeus_ide_tak t where t.ide_id = i.id) as eget_tak,
       (select t.motivering from zeus_ide_tak t where t.ide_id = i.id order by t.nr desc limit 1) as motivering
from zeus_ideer i
left join lateral (select x.id from zeus_rad x where x.ide_id = i.id order by x.created_at desc, x.id desc limit 1) r on true;

revoke all on function zeus_ide_tak_guard() from public, anon, authenticated;
revoke all on function zeus_vaxel_ide_tak_guard() from public, anon, authenticated;
revoke all on function zeus_ide_tak_sek(uuid) from public, anon;
revoke all on function zeus_rad_kostnad_sek(uuid) from public, anon;
grant execute on function zeus_ide_tak_sek(uuid) to authenticated, service_role;
grant execute on function zeus_rad_kostnad_sek(uuid) to authenticated, service_role;
revoke all on function zeus_ide_satt_tak(uuid, numeric, text) from public, anon, service_role;
grant execute on function zeus_ide_satt_tak(uuid, numeric, text) to authenticated;
revoke all on zeus_ide_kostnad from anon, service_role;
grant select on zeus_ide_kostnad to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_tak_per_ide();  Allt rullas tillbaka.
create or replace function zeus_selftest_tak_per_ide()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com"}';
  kort jsonb := jsonb_build_object('problem', 'Ett problem', 'malgrupp', 'En målgrupp', 'konkurrenter', 'Några',
                                   'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Några', 'stoppvillkor', 'Inga köp',
                                   'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Tråd', 'kalla', 'Forum', 'url', 'https://example.com')));
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  skill text := (select id from zeus_rad_skills where roll = 'expert' order by id limit 1);
  pr zeus_model_prices;
  v_ide uuid; v_rad uuid; v_rad2 uuid; t1 uuid; t2 uuid; t3 uuid;
  m1 text; m2 text; m3 text; m4 text;
begin
  select * into pr from zeus_model_prices p
  where p.aktiv and p.provider = 'anthropic' and p.tier <> 'abonnemang' order by p.model limit 1;

  -- 1. Standardtaket är 25 kr och gäller tills ägaren sätter ett eget.
  if (zeus_installning('rad.tak_per_ide_sek') #>> '{}')::numeric <> 25 then
    m1 := 'standardtaket är inte 25 kr';
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = zeus_workspace_month_spend(id) + 100 where id = ws;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla) values (ws, 'selftest-128', kort, 'tobias') returning id into v_ide;
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('zeus.rad_fn', '1', true);
    insert into zeus_rad (workspace_id, fraga, skills, mapp, ide_id)
    values (ws, 'IDÉ ATT BEDÖMA: selftest 128', array[skill], 'docs/rad/2026-10-19-00000128', v_ide) returning id into v_rad;
    perform set_config('zeus.rad_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.rad_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, status, budget_sek, rad_id, rad_roll, rad_skill)
    values ('[RÅD] selftest 128 a', ws, 'rad', 'cancelled', 50, v_rad, 'expert', skill) returning id into t1;
    insert into agent_tasks (goal, workspace_id, source, status, budget_sek, rad_id, rad_roll, rad_skill)
    values ('[RÅD] selftest 128 b', ws, 'rad', 'cancelled', 50, v_rad, 'expert', skill) returning id into t2;
    perform set_config('zeus.rad_fn', '', true);

    if m1 is null and zeus_ide_tak_sek(v_ide) <> 25 then
      m1 := 'idén utan eget tak fick inte standardtaket';
    end if;

    -- 2. Ägaren sätter ett eget tak (lägre för provet); växeln nekar över det och räknar alla rondens uppdrag.
    perform zeus_ide_satt_tak(v_ide, 1, 'Provtak i självtestet');
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, t1, 'klassa', pr.provider, pr.model, 'reserverad', 0.6, 'selftest-128:1');
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
      values (ws, t2, 'klassa', pr.provider, pr.model, 'reserverad', 0.5, 'selftest-128:2');
      m2 := 'en reservation över idéns tak släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr: analysen av idén har kostat%' then m2 := 'fel nej: ' || sqlerrm; end if;
    end;

    -- 3. Ägaren höjer taket och samma anrop går igenom; en annan användare kan inte ändra taket.
    perform set_config('request.jwt.claims', owner_claims, true);
    if (zeus_ide_satt_tak(v_ide, 2, 'Höjer för att analysen ska bli klar') ->> 'tak_sek')::numeric <> 2 then
      m3 := 'det höjda taket gäller inte';
    end if;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, t2, 'klassa', pr.provider, pr.model, 'reserverad', 0.5, 'selftest-128:3');
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_ide_satt_tak(v_ide, 500, 'Försöker höja');
      m3 := coalesce(m3, 'någon annan än ägaren satte taket');
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if m3 is null and ((select count(*) from zeus_ide_tak where ide_id = v_ide) <> 2
       or (select kostnad_sek from zeus_ide_kostnad where ide_id = v_ide) <> 1.1
       or (select tak_sek from zeus_ide_kostnad where ide_id = v_ide) <> 2
       or not (select eget_tak from zeus_ide_kostnad where ide_id = v_ide)) then
      m3 := 'historiken eller vyn stämmer inte';
    end if;

    -- 4. En ny rond börjar om från noll; uppdrag utanför idéer berörs inte.
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.rad_fn', '1', true);
    insert into zeus_rad (workspace_id, fraga, skills, mapp, ide_id, created_at)
    values (ws, 'IDÉ ATT BEDÖMA: selftest 128 rond 2', array[skill], 'docs/rad/2026-10-19-00001280', v_ide, now() + interval '1 second')
    returning id into v_rad2;
    perform set_config('zeus.rad_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform set_config('zeus.rad_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, status, budget_sek, rad_id, rad_roll, rad_skill)
    values ('[RÅD] selftest 128 c', ws, 'rad', 'cancelled', 50, v_rad2, 'expert', skill) returning id into t3;
    perform set_config('zeus.rad_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
    values (ws, t3, 'klassa', pr.provider, pr.model, 'reserverad', 1.9, 'selftest-128:4');
    perform set_config('request.jwt.claims', owner_claims, true);
    if (select rad_id from zeus_ide_kostnad where ide_id = v_ide) is distinct from v_rad2
       or (select kostnad_sek from zeus_ide_kostnad where ide_id = v_ide) <> 1.9 then
      m4 := 'vyn visar inte den nya ronden';
    end if;
    perform set_config('request.jwt.claims', '', true);
    begin
      update zeus_ide_tak set tak_sek = 500 where ide_id = v_ide;
      m4 := coalesce(m4, 'ett tak kunde skrivas om');
    exception when others then null;
    end;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      m1 := coalesce(m1, sqlerrm); m2 := coalesce(m2, sqlerrm); m3 := coalesce(m3, sqlerrm); m4 := coalesce(m4, sqlerrm);
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);

  test := 'standardtaket per rond är 25 kr och gäller tills ägaren sätter ett eget';
  ok := m1 is null; detalj := coalesce(m1, 'ok'); return next;
  test := 'växeln nekar ett anrop som tar idéns rond över taket och räknar alla rondens uppdrag';
  ok := m2 is null and pr.model is not null; detalj := coalesce(m2, case when pr.model is null then 'inget pris' else 'ok' end); return next;
  test := 'bara ägaren höjer taket; det höjda taket gäller direkt och historiken står kvar';
  ok := m3 is null; detalj := coalesce(m3, 'ok'); return next;
  test := 'en ny rond börjar om från noll, och ett tak skrivs aldrig om';
  ok := m4 is null; detalj := coalesce(m4, 'ok'); return next;

  test := 'rättigheterna: bara ägaren sätter tak, anonym och service_role ser inte vyn';
  ok := not has_function_privilege('anon', 'zeus_ide_satt_tak(uuid, numeric, text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_ide_satt_tak(uuid, numeric, text)', 'execute')
    and not has_table_privilege('anon', 'zeus_ide_kostnad', 'select')
    and not has_table_privilege('authenticated', 'zeus_ide_tak', 'insert')
    and position('public.is_admin()' in pg_get_functiondef('zeus_ide_satt_tak(uuid, numeric, text)'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else 'en funktion eller vyn är öppen för fel roll' end; return next;
end $$;

revoke all on function zeus_selftest_tak_per_ide() from public, anon, authenticated, service_role;
