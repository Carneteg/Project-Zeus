-- 212: säkra parallella projekt-/självbyggen och ägarens budgetbeslut 2026-11-03.
--
-- Beslut:
--   * separat global modellbudget: 2 000 kr/månad (hela Zeus gemensamma tak 2 500 kr lämnas orört),
--   * första självbyggpiloten: 250 kr,
--   * självbygge efter första godkända piloten: 500 kr,
--   * högst 100 kr per order som körs parallellt; större order körs seriellt,
--   * två samtidiga byggen per projekt och fyra i hela portföljen.
--
-- Parallellitet ges bara till delar vars explicita beroenden är godkända och vars sökvägar inte
-- överlappar en öppen order. Saknas beror_pa behålls den gamla sekventiella ordningen. Den vanliga
-- molnexekveraren för Zeus-uppdrag är fortfarande ensam; bara körningar med byggorder_id får vara flera.

-- ================================================================ inställningar och budget

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('vaxel.manadstak_sek', '2000', '2000', 'heltal', 0, 100000, null, 'kr',
   'Separat globalt månadstak för all modelltrafik genom Växeln. Underordnat hela Zeus gemensamma tak.'),
  ('sjalvbygge.pilot_budget_sek', '250', '250', 'heltal', 0, 5000, null, 'kr',
   'Byggbudget för Zeus egen cell tills den första självbyggda ordern är verifierad och godkänd.'),
  ('bygge.order_max_sek', '100', '100', 'heltal', 1, 1000, null, 'kr',
   'Högsta budget för en order som körs parallellt. En större order får bara köras ensam i projektet.'),
  ('bygge.max_parallel_per_project', '2', '2', 'heltal', 1, 8, null, null,
   'Högsta antal samtidiga byggkörningar per projekt. Sökvägar och beroenden måste också vara fria.'),
  ('bygge.max_parallel_globalt', '4', '4', 'heltal', 1, 20, null, null,
   'Högsta antal samtidiga byggkörningar i hela portföljen. Vanliga Zeus-uppdrag är fortsatt ensamma.')
on conflict (nyckel) do update set
  varde = excluded.varde, standard = excluded.standard, min = excluded.min, max = excluded.max,
  enhet = excluded.enhet, beskrivning = excluded.beskrivning;

-- 211 skapade denna med 500. Beslutet bevaras uttryckligen efter pilot.
update zeus_installningar set varde = '500'::jsonb, standard = '500'::jsonb
 where nyckel = 'sjalvbygge.budget_sek';

create or replace function zeus_vaxel_manad_total()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(kostnad_sek), 0)
    from zeus_vaxel_log
   where status in ('reserverad', 'klar', 'fel', 'osaker')
     and created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm')
                       at time zone 'Europe/Stockholm')
$$;
revoke all on function zeus_vaxel_manad_total() from public, anon, authenticated, service_role;

-- Körs alfabetiskt efter zeus_vaxel_reserve_guard, så researchens värsta-fall-reservation är redan satt.
create or replace function zeus_vaxel_z_modelbudget_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_tak numeric := coalesce((zeus_installning('vaxel.manadstak_sek') #>> '{}')::numeric, 0);
  v_total numeric;
begin
  if new.status = 'hoppad' then return new; end if;
  perform zeus_budget_globalt_lasa();
  v_total := zeus_vaxel_manad_total();
  if v_tak <= 0 or v_total + coalesce(new.kostnad_sek, 0) > v_tak then
    raise exception 'budget_spärr: global modellbudget % kr; reserverat/förbrukat % kr, nytt anrop upp till % kr',
      v_tak, round(v_total, 4), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;
revoke all on function zeus_vaxel_z_modelbudget_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_vaxel_z_modelbudget_guard on zeus_vaxel_log;
create trigger zeus_vaxel_z_modelbudget_guard before insert on zeus_vaxel_log
  for each row execute function zeus_vaxel_z_modelbudget_guard();

create or replace function zeus_sjalvbygge_effektiv_budget()
returns numeric language sql stable security definer set search_path = public as $$
  select case when exists (
    select 1 from zeus_byggorder o
    join zeus_projekt_infra i on i.project_id = o.project_id and i.sjalv
    where o.status = 'godkand' and o.verifierad_sha is not null
  ) then coalesce((zeus_installning('sjalvbygge.budget_sek') #>> '{}')::numeric, 500)
    else coalesce((zeus_installning('sjalvbygge.pilot_budget_sek') #>> '{}')::numeric, 250) end
$$;
revoke all on function zeus_sjalvbygge_effektiv_budget() from public, anon, authenticated, service_role;

-- Behåll 211:s synliga cellbudget 500 kr för bakåtkompatibilitet. Den faktiska kvarvarande budgeten
-- använder däremot 250 kr tills den första piloten har verifierad SHA; därmed stoppas även rättningsförsök.
create or replace function zeus_byggplan_kvar(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as '
  select coalesce(
           case when exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv)
                then zeus_sjalvbygge_effektiv_budget()
                else zeus_projekt_bygg_budget(p_projekt) end,
           0)
       - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt)
';

-- Planen och all faktisk reservation/förbrukning använder samma effektiva tak.
create or replace function zeus_sjalvbygge_plan_budget_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_budget numeric; v_summa numeric;
begin
  if exists (select 1 from zeus_projekt_infra i where i.project_id = new.project_id and i.sjalv) then
    v_budget := zeus_sjalvbygge_effektiv_budget();
    select coalesce(sum((d ->> 'uppskattad_sek')::numeric), 0) into v_summa
      from jsonb_array_elements(new.delar) d;
    if v_summa > v_budget then
      raise exception 'budget_spärr: självbyggplanen är % kr; pilotens/cellens tak är % kr', v_summa, v_budget;
    end if;
  end if;
  return new;
end $$;
revoke all on function zeus_sjalvbygge_plan_budget_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggplaner_z_sjalvbudget on zeus_byggplaner;
create trigger zeus_byggplaner_z_sjalvbudget before insert or update of delar, project_id on zeus_byggplaner
  for each row execute function zeus_sjalvbygge_plan_budget_guard();

-- ================================================================ beroenden och sökvägslås

create or replace function zeus_byggsokvag_prefix(p text)
returns text language sql immutable set search_path = public as $$
  select left(coalesce(p, ''), least(
    coalesce(nullif(position('*' in coalesce(p, '')), 0), length(coalesce(p, '')) + 1),
    coalesce(nullif(position('?' in coalesce(p, '')), 0), length(coalesce(p, '')) + 1),
    coalesce(nullif(position('[' in coalesce(p, '')), 0), length(coalesce(p, '')) + 1)
  ) - 1)
$$;

create or replace function zeus_byggsokvagar_krock(p_a text[], p_b text[])
returns boolean language sql immutable set search_path = public as $$
  select exists (
    select 1 from unnest(coalesce(p_a, array[]::text[])) a
    cross join unnest(coalesce(p_b, array[]::text[])) b
    cross join lateral (select zeus_byggsokvag_prefix(a) ap, zeus_byggsokvag_prefix(b) bp) p
    where a = b
       or (right(p.ap, 1) = '/' and p.bp like p.ap || '%')
       or (right(p.bp, 1) = '/' and p.ap like p.bp || '%')
       or ((position('*' in a) > 0 or position('?' in a) > 0 or position('[' in a) > 0)
           and p.bp like p.ap || '%')
       or ((position('*' in b) > 0 or position('?' in b) > 0 or position('[' in b) > 0)
           and p.ap like p.bp || '%')
  )
$$;

create or replace function zeus_byggplan_parallell_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare d jsonb; dep jsonb; n int; v int;
begin
  for d in select value from jsonb_array_elements(new.delar) loop
    n := (d ->> 'nr')::int;
    dep := d -> 'beror_pa';
    if dep is not null then
      if jsonb_typeof(dep) <> 'array' then
        raise exception 'zeus_spärr: del % beror_pa ska vara en lista', n;
      end if;
      if (select count(*) from jsonb_array_elements(dep))
         <> (select count(distinct value::text) from jsonb_array_elements(dep)) then
        raise exception 'zeus_spärr: del % har dubbla beroenden', n;
      end if;
      for v in select value::text::int from jsonb_array_elements(dep) loop
        if v < 1 or v >= n then
          raise exception 'zeus_spärr: del % får bara bero på tidigare delar (fick %)', n, v;
        end if;
      end loop;
    end if;
  end loop;
  return new;
end $$;
revoke all on function zeus_byggplan_parallell_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_byggplaner_z_parallell_guard on zeus_byggplaner;
create trigger zeus_byggplaner_z_parallell_guard before insert or update of delar on zeus_byggplaner
  for each row execute function zeus_byggplan_parallell_guard();

create or replace function zeus_byggdel_beroenden_klara(p_plan uuid, p_del jsonb)
returns boolean language sql stable security definer set search_path = public as $$
  select case
    when p_del ? 'beror_pa' then not exists (
      select 1 from jsonb_array_elements_text(p_del -> 'beror_pa') x
       where not exists (select 1 from zeus_byggorder o
                          where o.plan_id = p_plan and o.del_nr = x::int and o.status = 'godkand'))
    when (p_del ->> 'nr')::int = 1 then true
    else exists (select 1 from zeus_byggorder o
                  where o.plan_id = p_plan and o.del_nr = (p_del ->> 'nr')::int - 1 and o.status = 'godkand')
  end
$$;
revoke all on function zeus_byggdel_beroenden_klara(uuid, jsonb) from public, anon, authenticated, service_role;

-- 185:s enda öppna order ersätts av högst N öppna ordrar, men bara med fria sökvägar och klara beroenden.
drop index if exists zeus_byggorder_en_oppen;
create index if not exists zeus_byggorder_oppna_per_projekt on zeus_byggorder(project_id, status)
  where status in ('planerad', 'byggs', 'granskas');

create or replace function zeus_byggorder_nasta(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_id uuid;
  v_max int := coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2);
  v_order_max numeric := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  v_oppna int;
begin
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand' for update;
  if pl.id is null then return null; end if;
  if zeus_projekt_pausar(p_projekt) then return null; end if;
  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;
  select count(*) into v_oppna from zeus_byggorder where project_id = p_projekt
   and status in ('planerad', 'byggs', 'granskas');
  if v_oppna >= v_max then return null; end if;
  -- En större order är tillåten, men kör alltid ensam i projektet.
  if exists (select 1 from zeus_byggorder where project_id = p_projekt
              and status in ('planerad', 'byggs', 'granskas') and budget_sek > v_order_max) then
    return null;
  end if;

  select x into d from jsonb_array_elements(pl.delar) x
   where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
                      and o.del_nr = (x ->> 'nr')::int
                      and o.status in ('planerad', 'byggs', 'granskas', 'godkand', 'stoppad'))
     and zeus_byggdel_beroenden_klara(pl.id, x)
     and (x ->> 'uppskattad_sek')::numeric <= zeus_byggplan_kvar(p_projekt)
     and (v_oppna = 0 or (x ->> 'uppskattad_sek')::numeric <= v_order_max)
     and not exists (
       select 1 from zeus_byggorder o
        where o.project_id = p_projekt and o.status in ('planerad', 'byggs', 'granskas')
          and zeus_byggsokvagar_krock(o.sokvagar,
              array(select jsonb_array_elements_text(x -> 'sokvagar'))))
   order by (x ->> 'nr')::int limit 1;
  if d is null then return null; end if;
  v_nr := (d ->> 'nr')::int;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
  values (pl.id, p_projekt, v_nr, d ->> 'titel', d ->> 'mal',
          array(select jsonb_array_elements_text(d -> 'klart_nar')),
          array(select jsonb_array_elements_text(d -> 'sokvagar')),
          (d ->> 'uppskattad_sek')::numeric)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return v_id;
end $$;

create or replace function zeus_byggorder_fyll_ko()
returns int language plpgsql security definer set search_path = public as $$
declare p uuid; v uuid; n int := 0; i int;
begin
  for p in select project_id from zeus_byggplaner where status = 'godkand' order by created_at loop
    for i in 1..coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2) loop
      v := zeus_byggorder_nasta(p);
      exit when v is null;
      n := n + 1;
    end loop;
  end loop;
  return n;
end $$;
revoke all on function zeus_byggorder_fyll_ko() from public, anon, authenticated, service_role;

-- ================================================================ flera byggkörningar, fortsatt ensam kontrollplans-exekverare

drop index if exists zeus_moln_korningar_en_aktiv;
create unique index zeus_moln_korningar_en_aktiv_kontrollplan on zeus_moln_korningar ((true))
  where status in ('begard', 'startad') and byggorder_id is null;
create unique index if not exists zeus_moln_korningar_en_aktiv_per_order on zeus_moln_korningar (byggorder_id)
  where status in ('begard', 'startad') and byggorder_id is not null;

create or replace function zeus_moln_z_parallel_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_project uuid;
  v_per int := coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2);
  v_global int := coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4);
begin
  if new.byggorder_id is null then return new; end if;
  perform zeus_budget_globalt_lasa();
  select project_id into v_project from zeus_byggorder where id = new.byggorder_id;
  if v_project is null then raise exception 'zeus_spärr: byggkörningen saknar giltig order'; end if;
  if (select count(*) from zeus_moln_korningar k where k.status in ('begard', 'startad')
       and k.byggorder_id is not null) >= v_global then
    raise exception 'zeus_spärr: högst % samtidiga byggkörningar globalt', v_global;
  end if;
  if (select count(*) from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
       where k.status in ('begard', 'startad') and o.project_id = v_project) >= v_per then
    raise exception 'zeus_spärr: högst % samtidiga byggkörningar per projekt', v_per;
  end if;
  return new;
end $$;
revoke all on function zeus_moln_z_parallel_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_moln_z_parallel_guard on zeus_moln_korningar;
create trigger zeus_moln_z_parallel_guard before insert on zeus_moln_korningar
  for each row execute function zeus_moln_z_parallel_guard();

-- Byggspecifik hinderkontroll: samma säkerhetsgrindar som 172, men andra byggkörningar är tillåtna.
-- Budgeten reserverar värsta fall för varje aktiv byggkörning plus den som nu ska begäras/startas.
create or replace function zeus_moln_bygghinder(p_egen uuid default null)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_tak numeric := coalesce((zeus_installning('moln.tak_sek_per_manad') #>> '{}')::numeric, 0);
  v_ore numeric := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::numeric, 0);
  v_manad numeric;
  v_aktiva int;
begin
  if coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false) is not true then return 'molnet_av'; end if;
  if coalesce((zeus_installning('exekverare.via_vaxel') #>> '{}')::boolean, false) is not true then return 'vaxeln_av'; end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then return 'nodstopp'; end if;
  if not exists (select 1 from agent_workers where name = 'zeus-cloud' and enabled) then
    return 'molnexekveraren_avstangd';
  end if;
  if exists (select 1 from agent_workers where name <> 'zeus-cloud' and enabled) then return 'annan_exekverare_pa'; end if;
  if exists (select 1 from zeus_moln_korningar
              where status in ('begard', 'startad') and id is distinct from p_egen and byggorder_id is null) then
    return 'korning_pagar';
  end if;
  if (select count(*) from zeus_moln_korningar
       where zeus_moln_omforsokbar(orsak) and klar_at > now() - interval '1 hour') >= 3 then
    return 'starter_uteblir';
  end if;
  select coalesce(sum(kostnad_sek), 0) into v_manad from zeus_moln_korningar
   where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  select count(*) into v_aktiva from zeus_moln_korningar
   where status in ('begard', 'startad') and byggorder_id is not null and id is distinct from p_egen;
  if v_tak <= 0 or v_manad + (v_aktiva + 1) * zeus_moln_timeout_min() * v_ore / 100 > v_tak then
    return 'manadstak';
  end if;
  return null;
end $$;
revoke all on function zeus_moln_bygghinder(uuid) from public, anon, authenticated, service_role;

-- 188:s byggbegäran, men en pågående byggkörning blockerar inte en annan byggkörning.
-- Ett vanligt Zeus-uppdrag blockerar fortfarande hela byggplanet. Insert-triggern ovan gör
-- gränserna atomiska även när två scheduler-sessioner möts.
create or replace function zeus_moln_begar_bygge_intern()
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_hinder text;
  v_task uuid;
  v_id uuid;
begin
  select * into o from zeus_byggorder where id = zeus_moln_nasta_bygge() for update;
  if not found then return null; end if;
  v_hinder := zeus_moln_bygghinder();
  if v_hinder is not null then
    if v_hinder not in ('molnet_av', 'korning_pagar') then
      perform zeus_moln_logga('moln_begaran_nekad', jsonb_build_object('orsak', v_hinder, 'byggorder', true));
    end if;
    return null;
  end if;
  v_task := zeus_byggorder_uppdrag(o.id);
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
  values (v_task, (select forsok from agent_tasks where id = v_task), o.id)
  returning id into v_id;
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'moln_begard', jsonb_build_object('korning_id', v_id, 'byggorder', o.id));
  perform zeus_moln_dispatch(v_id);
  return v_id;
end $$;
revoke all on function zeus_moln_begar_bygge_intern() from public, anon, authenticated, service_role;

-- 172:s startgrind med samma undantag för en byggkörning: andra byggen är tillåtna,
-- men aldrig samtidigt med kontrollplanets vanliga Zeus-körning.
create or replace function zeus_moln_start(p_korning uuid, p_github_run_id bigint)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  v_hinder text;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet startar en molnkörning';
  end if;
  if p_github_run_id is null or p_github_run_id <= 0 then
    raise exception 'zeus_spärr: run_id krävs';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then raise exception 'zeus_spärr: okänd molnkörning'; end if;
  if k.status = 'startad' and k.github_run_id = p_github_run_id then return k.task_id; end if;
  if k.status <> 'begard' then raise exception 'zeus_spärr: molnkörningen är redan %', k.status; end if;
  v_hinder := case when k.byggorder_id is null then zeus_moln_hinder(p_korning)
                    else zeus_moln_bygghinder(p_korning) end;
  if v_hinder is not null then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:' || v_hinder
     where id = p_korning;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', p_korning, 'orsak', v_hinder));
    return null;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set status = 'startad', github_run_id = p_github_run_id, startad_at = now()
   where id = p_korning;
  perform set_config('zeus.moln_korning_fn', '', true);
  return k.task_id;
end $$;
revoke all on function zeus_moln_start(uuid, bigint) from public, anon, authenticated;

-- 211:s urval med leverantörsspridning: samma byggleverantör kör inte två aktiva ordrar i samma projekt.
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    and o.bygg_modell is not null and o.granskare_modell is not null
    and zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
    and zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and a.bygg_leverantor = o.bygg_leverantor
         and (a.status in ('byggs', 'granskas') or k.id is not null))
    and case when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
             else t.status = 'pending' and not coalesce(t.i_felko, false)
              and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
              and not exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                               and not zeus_moln_omforsokbar(k.orsak)
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  order by o.created_at limit 1
$$;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;

-- Fyll lediga platser. Första varvet bevarar kontrollplansprioriteten i zeus_moln_begar_intern;
-- om ett sådant uppdrag startas stoppar dess ensamhetsgrind resten av varven.
create or replace function zeus_parallelbygge_fyll()
returns int language plpgsql security definer set search_path = public as $$
declare v uuid; n int := 0; i int;
begin
  perform zeus_byggorder_fyll_ko();
  for i in 1..coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4) loop
    v := zeus_moln_begar_intern();
    exit when v is null;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function zeus_parallelbygge_fyll() from public, anon, authenticated, service_role;

do $$ begin
  perform cron.unschedule('zeus-parallelbygge-fyll');
exception when others then null; end $$;
select cron.schedule('zeus-parallelbygge-fyll', '* * * * *', 'select zeus_parallelbygge_fyll()');

-- ================================================================ självtest

create or replace function zeus_selftest_parallelbygge()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test := 'ägarens fyra budgetgränser';
  ok := (zeus_installning('vaxel.manadstak_sek') #>> '{}')::int = 2000
    and (zeus_installning('sjalvbygge.pilot_budget_sek') #>> '{}')::int = 250
    and (zeus_installning('sjalvbygge.budget_sek') #>> '{}')::int = 500
    and (zeus_installning('bygge.order_max_sek') #>> '{}')::int = 100;
  detalj := null; return next;

  test := 'överlappande sökvägar krockar';
  ok := zeus_byggsokvagar_krock(array['sites-admin/'], array['sites-admin/v3/a.js'])
    and zeus_byggsokvagar_krock(array['docs/*.md'], array['docs/plan/a.md']);
  detalj := null; return next;

  test := 'oberoende sökvägar kan gå parallellt';
  ok := not zeus_byggsokvagar_krock(array['sites-admin/v3/'], array['cloud/'])
    and not zeus_byggsokvagar_krock(array['docs/a.md'], array['docs/b.md']);
  detalj := null; return next;

  test := 'kontrollplanet är fortfarande ensamt';
  ok := exists (select 1 from pg_indexes where schemaname = 'public'
                 and indexname = 'zeus_moln_korningar_en_aktiv_kontrollplan'
                 and indexdef ilike '%byggorder_id IS NULL%');
  detalj := null; return next;

  test := 'parallellgrindar finns och är privata';
  ok := not has_function_privilege('service_role', 'zeus_moln_z_parallel_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_vaxel_z_modelbudget_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_bygghinder(uuid)', 'execute');
  detalj := null; return next;

  test := 'pilotbudgeten är faktiskt förbrukningstak';
  ok := not exists (
    select 1 from zeus_projekt_infra i
     where i.sjalv
       and zeus_byggplan_kvar(i.project_id) + zeus_projekt_forbrukat(i.project_id)
           + zeus_projekt_reserverat(i.project_id) is distinct from zeus_sjalvbygge_effektiv_budget()
  );
  detalj := null; return next;

  test := 'stoppad del blockerar hela planen före order och körning';
  ok := pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure)
          ilike '%status = ''stoppad''%then return null%'
    and pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure)
          ilike '%s.plan_id = o.plan_id%s.status = ''stoppad''%';
  detalj := null; return next;

  test := 'molnbudgeten reserverar varje aktiv byggkörning';
  ok := pg_get_functiondef('zeus_moln_bygghinder(uuid)'::regprocedure)
        ilike '%(v_aktiva + 1) * zeus_moln_timeout_min()%';
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_parallelbygge() from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_parallelbygge(); -- 8/8
