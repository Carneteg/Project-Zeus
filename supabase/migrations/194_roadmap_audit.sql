-- 194: Roadmap och audit (Tobias 2026-11-01: "bygg roadmap och audit efter prototypen").
--
-- Roadmap: vad som är byggt, pågår, väntar på ägaren och är planerat. Projektets roadmap räknas fram
-- ur den godkända byggplanen och byggordrarna; Zeus roadmap är poster som Claude håller aktuella
-- (zeus_roadmap_satt) plus det som väntar i beslutskön.
-- Audit: fungerar det som är byggt? Varje rad har läge, bevis, källa och när det kontrollerades.
-- Det databasen själv vet räknas fram (självtester, stabil drift, planens grindar, nycklar, molnet,
-- projektets budget och senaste bygge). Det som bara finns utanför (säkerhetsrapporten, CI på main,
-- paritet) rapporteras in med zeus_audit_rapportera och blir gult när rapporten är äldre än 48 timmar.
-- Inga befintliga data eller värden ändras.
--
--   zeus_roadmap_poster, zeus_roadmap_satt(...), zeus_roadmap_ta_bort(...)   Zeus egna roadmapposter
--   zeus_audit_extern, zeus_audit_rapportera(...)                           kontroller utifrån
--   zeus_roadmap, zeus_audit                                                vyerna (security_invoker)
--   zeus_selftest_roadmap_audit()                                           prov, allt rullas tillbaka

create table if not exists zeus_roadmap_poster (
  nyckel text primary key check (nyckel ~ '^[a-z0-9._-]{2,60}$'),
  niva text not null check (niva in ('zeus', 'projekt')),
  project_id uuid references board_projects(id) on delete cascade,
  kolumn text not null check (kolumn in ('byggt', 'pagar', 'vantar', 'planerat')),
  rubrik text not null check (length(rubrik) between 3 and 200),
  detalj text check (detalj is null or length(detalj) <= 500),
  ref text check (ref is null or length(ref) <= 100),
  lank text check (lank is null or lank ~ '^https://github\.com/'),
  ordning int not null default 100,
  uppdaterad_at timestamptz not null default now(),
  check ((niva = 'projekt') = (project_id is not null))
);

create table if not exists zeus_audit_extern (
  kontroll text primary key check (kontroll ~ '^[a-z0-9._-]{2,60}$'),
  rubrik text not null check (length(rubrik) between 3 and 120),
  lage text not null check (lage in ('ok', 'varning', 'fel', 'info')),
  bevis text not null check (length(bevis) between 3 and 500),
  kalla text not null check (length(kalla) between 2 and 200),
  kontrollerad_at timestamptz not null default now()
);

alter table zeus_roadmap_poster enable row level security;
alter table zeus_audit_extern enable row level security;
drop policy if exists zeus_roadmap_poster_agaren_laser on zeus_roadmap_poster;
create policy zeus_roadmap_poster_agaren_laser on zeus_roadmap_poster for select to authenticated using (public.is_admin());
drop policy if exists zeus_audit_extern_agaren_laser on zeus_audit_extern;
create policy zeus_audit_extern_agaren_laser on zeus_audit_extern for select to authenticated using (public.is_admin());
revoke all on zeus_roadmap_poster, zeus_audit_extern from public, anon, authenticated;
grant select on zeus_roadmap_poster, zeus_audit_extern to authenticated;

create or replace function zeus_roadmap_satt(
  p_nyckel text, p_kolumn text, p_rubrik text, p_detalj text default null, p_ref text default null,
  p_lank text default null, p_ordning int default 100, p_project_id uuid default null
)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Claude eller en agent skriver roadmapen';
  end if;
  insert into zeus_roadmap_poster (nyckel, niva, project_id, kolumn, rubrik, detalj, ref, lank, ordning, uppdaterad_at)
  values (p_nyckel, case when p_project_id is null then 'zeus' else 'projekt' end, p_project_id, p_kolumn,
          btrim(p_rubrik), nullif(btrim(coalesce(p_detalj, '')), ''), p_ref, p_lank, coalesce(p_ordning, 100), now())
  on conflict (nyckel) do update
    set niva = excluded.niva, project_id = excluded.project_id, kolumn = excluded.kolumn, rubrik = excluded.rubrik,
        detalj = excluded.detalj, ref = excluded.ref, lank = excluded.lank, ordning = excluded.ordning,
        uppdaterad_at = now();
  return jsonb_build_object('nyckel', p_nyckel, 'kolumn', p_kolumn);
end $$;

create or replace function zeus_roadmap_ta_bort(p_nyckel text)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Claude eller en agent skriver roadmapen';
  end if;
  delete from zeus_roadmap_poster where nyckel = p_nyckel;
  return found;
end $$;

create or replace function zeus_audit_rapportera(p_kontroll text, p_rubrik text, p_lage text, p_bevis text, p_kalla text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Claude eller en agent rapporterar en kontroll';
  end if;
  insert into zeus_audit_extern (kontroll, rubrik, lage, bevis, kalla, kontrollerad_at)
  values (p_kontroll, btrim(p_rubrik), p_lage, btrim(p_bevis), btrim(p_kalla), now())
  on conflict (kontroll) do update
    set rubrik = excluded.rubrik, lage = excluded.lage, bevis = excluded.bevis, kalla = excluded.kalla,
        kontrollerad_at = now();
  return jsonb_build_object('kontroll', p_kontroll, 'lage', p_lage);
end $$;

revoke all on function zeus_roadmap_satt(text, text, text, text, text, text, int, uuid) from public, anon, authenticated;
revoke all on function zeus_roadmap_ta_bort(text) from public, anon, authenticated;
revoke all on function zeus_audit_rapportera(text, text, text, text, text) from public, anon, authenticated;
grant execute on function zeus_roadmap_satt(text, text, text, text, text, text, int, uuid) to service_role;
grant execute on function zeus_roadmap_ta_bort(text) to service_role;
grant execute on function zeus_audit_rapportera(text, text, text, text, text) to service_role;

-- Roadmapen: Zeus poster, projektets byggplan del för del och det som väntar i beslutskön.
create or replace view zeus_roadmap with (security_invoker = true) as
select p.niva, p.project_id, p.kolumn, p.rubrik, p.detalj, p.ref, p.lank, p.ordning,
       'post'::text as kalla, p.uppdaterad_at as tid
  from zeus_roadmap_poster p
union all
select 'projekt', pl.project_id,
       case o.status when 'godkand' then 'byggt'
                     when 'byggs' then 'pagar' when 'granskas' then 'pagar'
                     when 'underkand' then 'vantar' when 'stoppad' then 'vantar'
                     else 'planerat' end,
       'Del ' || (d.del ->> 'nr') || ': ' || (d.del ->> 'titel'),
       case o.status when 'godkand' then 'Godkänd'
                     when 'byggs' then 'Byggs nu' when 'granskas' then 'Granskas'
                     when 'underkand' then 'Underkänd, väntar på rättning eller beslut'
                     when 'stoppad' then 'Stoppad'
                     else 'Planerad' end
         || coalesce(' · ' || round(o.kostnad_sek, 2) || ' kr', ' · uppskattat ' || (d.del ->> 'uppskattad_sek') || ' kr'),
       'plan v' || pl.version, null::text, (d.del ->> 'nr')::int,
       'byggplan', coalesce(o.uppdaterad_at, pl.beslutad_at, pl.created_at)
  from zeus_byggplaner pl
  cross join lateral jsonb_array_elements(pl.delar) as d(del)
  left join lateral (select o.status, o.kostnad_sek, o.uppdaterad_at from zeus_byggorder o
                      where o.plan_id = pl.id and o.del_nr = (d.del ->> 'nr')::int
                      order by o.created_at desc limit 1) o on true
 where pl.status = 'godkand'
union all
select case when a.project_id is null then 'zeus' else 'projekt' end, a.project_id, 'vantar', a.rubrik,
       'Väntar på ditt svar i beslutskön', case when a.pr_nummer is not null then '#' || a.pr_nummer end,
       a.lank, 0, 'beslut', a.skapad_at
  from zeus_agarbeslut a
 where a.status = 'vantar';

-- Audit: en rad per kontroll. lage: ok, varning, fel eller info (mål som inte är fel, t.ex. grindar).
create or replace view zeus_audit with (security_invoker = true) as
with st as (
  select distinct on (funktion) funktion, ok, totalt, kord_at from zeus_selftest_logg order by funktion, kord_at desc
),
dygn as (select * from zeus_drift_dygn order by dag desc limit 3),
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
select 'zeus', null, e.kontroll, e.rubrik,
       case when e.kontrollerad_at < now() - interval '48 hours' and e.lage = 'ok' then 'varning' else e.lage end,
       e.bevis || case when e.kontrollerad_at < now() - interval '48 hours' then ' · rapporten är äldre än 48 timmar' else '' end,
       e.kalla, e.kontrollerad_at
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
  from senaste s;

revoke all on zeus_roadmap, zeus_audit from public, anon, authenticated;
grant select on zeus_roadmap, zeus_audit to authenticated;

-- Kör: select * from zeus_selftest_roadmap_audit();  Allt rullas tillbaka.
create or replace function zeus_selftest_roadmap_audit()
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
      if (select a.lage from zeus_audit a where a.kontroll = 'prov-194') <> 'ok' then msg := 'rapporten syns inte'; end if;
      update zeus_audit_extern set kontrollerad_at = now() - interval '3 days' where kontroll = 'prov-194';
      if msg is null and (select a.lage from zeus_audit a where a.kontroll = 'prov-194') <> 'varning' then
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
end $$;

revoke all on function zeus_selftest_roadmap_audit() from public, anon, authenticated;
grant execute on function zeus_selftest_roadmap_audit() to service_role;
