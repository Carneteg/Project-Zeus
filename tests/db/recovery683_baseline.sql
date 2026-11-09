-- #683: engångsåterställning ENDAST på datalös provgren, aldrig produktion.
-- Ingen migration i supabase/migrations och inga historikrader ändras.
-- Transaktionen kan torrköras med ROLLBACK i stället för COMMIT.
begin;
set local lock_timeout='5s';
set local statement_timeout='90s';
set local search_path=public,pg_catalog;
do $guard$
begin
  if (select count(*) from supabase_migrations.schema_migrations) <> 211
    or (select max(version) from supabase_migrations.schema_migrations) <> '20261104055728'
    or exists(select 1 from agent_tasks)
    or exists(select 1 from zeus_vaxel_log)
    or exists(select 1 from zeus_moln_korningar)
    or exists(select 1 from cron.job where active)
    or to_regprocedure('public.zeus_kvalitet_giltig(jsonb,text)') is not null then
    raise exception '683: kräver tom, cron-avstängd baslinje217; får aldrig köras i produktion';
  end if;
  if (select array_agg(attname::text order by attnum) from pg_attribute
      where attrelid='public.zeus_drift_dygn'::regclass and attnum>0 and not attisdropped)
    is distinct from array['dag','sjalvtester_ok','exekverare_ok','vaxel_ok','budget_ok','felko_ok','stabil','elpris_ok'] then
    raise exception '683: oväntad vykolumnordning';
  end if;
  if exists(select 1 from pg_depend d join pg_rewrite r on r.oid=d.objid
      where d.refobjid='public.zeus_drift_dygn'::regclass
      and r.ev_class not in ('public.zeus_drift_dygn'::regclass,'public.zeus_audit'::regclass)) then
    raise exception '683: okänt vyberoende; ingen CASCADE tillåts';
  end if;
end $guard$;
create temp table recovery683_views on commit drop as
select c.oid,c.relname,c.relowner,c.relacl,c.reloptions,pg_get_viewdef(c.oid,true) as definition
from pg_class c where c.oid in ('public.zeus_drift_dygn'::regclass,'public.zeus_audit'::regclass);
create temp table recovery683_history on commit drop as
select md5(jsonb_agg(to_jsonb(m) order by version)::text) as digest
from supabase_migrations.schema_migrations m;
alter view public.zeus_drift_dygn rename to recovery683_old_drift;
-- 071: allt med elpris bort ur databasen (Tobias beslut 2026-10-15: "ta bort allt med elpris").
--
-- Elpris raderades 2026-10-13 (docs/sql/2026-10-13-avsluta-elpris.sql), men
-- databasen bar kvar villkoret och publiceringstabellen från 043:
--   zeus_drift_dygn       elpris_ok krävdes för stabil, så inget dygn kunde
--                         bli stabilt efter att publiceringen stoppats. Vyn
--                         görs om utan publiceringen, i övrigt som 042.
--   zeus_publicering      tabellen, kvittofunktionen och självtestet tas bort.
--                         De tre raderna rapporterades in igen av en gammal
--                         worker 2026-10-13 15:12 och finns redan i
--                         docs/sql/2026-10-13-elpris-backup.json.
--   agent_reports         två researchrapporter om elprisjämförelsen (sökväg
--                         docs/research/elpris*), synkade in igen samma dag.
--   zeus_workspaces       syfte och regler för zeus nämner inte elpris.
--   zeus_rad_infor_schema exemplet om elprisprojektet stryks ur rådets fråga.
-- Allmän historik som bara nämner ordet (styrelsens händelser, loggen över
-- inställningar) ändras inte.

-- ================================================================ grind 0 utan publicering

-- Den gamla vyn behålls till dess att audit har bundits om.

create view zeus_drift_dygn with (security_invoker = true) as
with dagar as (
  select d::date as dag
  from generate_series((now() at time zone 'Europe/Stockholm')::date - 59,
                       (now() at time zone 'Europe/Stockholm')::date, interval '1 day') d),
st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
  from zeus_selftest_logg group by 1),
puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
  from zeus_exekverare_puls group by 1),
vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
  from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
  group by 1),
budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
  from dagar d cross join zeus_workspaces w
  left join lateral (
    select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
    where l.workspace_id = w.id
      and (l.created_at at time zone 'Europe/Stockholm')::date between date_trunc('month', d.dag)::date and d.dag) s on true
  group by d.dag),
felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
  from agent_tasks where felko_at is not null group by 1)
select d.dag,
       coalesce(st.ok, false) as sjalvtester_ok,
       coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                        then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end as exekverare_ok,
       coalesce(vax.klara, 0) >= 1 and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
       budget.ok as budget_ok,
       coalesce(felko.n, 0) = 0 as felko_ok,
       coalesce(st.ok, false)
         and coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                              then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end
         and coalesce(vax.klara, 0) >= 1
         and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05
         and coalesce(budget.ok, false)
         and coalesce(felko.n, 0) = 0 as stabil
from dagar d
left join st on st.dag = d.dag
left join puls on puls.dag = d.dag
left join vax on vax.dag = d.dag
left join budget on budget.dag = d.dag
left join felko on felko.dag = d.dag;


do $rebind$
declare def text; g record; v record;
begin
  select definition into strict def from recovery683_views where relname='zeus_audit';
  if (length(def)-length(replace(def,'zeus_drift_dygn.elpris_ok','')))/length('zeus_drift_dygn.elpris_ok') <> 1 then
    raise exception '683: audit måste ha exakt en intern elpriskolumn';
  end if;
  def:=regexp_replace(def, ',[[:space:]]*zeus_drift_dygn\.elpris_ok', '');
  if def like '%elpris_ok%' then raise exception '683: audit använder elpris utanför intern projektion'; end if;
  execute 'create or replace view public.zeus_audit with (security_invoker=true) as '||def;
  -- Återställ exakt ACL på den återskapade vyn, även ovanliga historiska grants.
  revoke all on public.zeus_drift_dygn from public,anon,authenticated,service_role;
  for g in select a.* from recovery683_views s cross join lateral aclexplode(s.relacl) a
           where s.relname='zeus_drift_dygn' loop
    execute format('grant %s on public.zeus_drift_dygn to %s%s',g.privilege_type,
       case when g.grantee=0 then 'PUBLIC' else quote_ident(g.grantee::regrole::text) end,
       case when g.is_grantable then ' with grant option' else '' end);
  end loop;
  select * into strict v from recovery683_views where relname='zeus_drift_dygn';
  execute format('alter view public.zeus_drift_dygn owner to %I',v.relowner::regrole::text);
end $rebind$;
-- RESTRICT är avsiktligt: varje oupptäckt beroende avbryter hela transaktionen.
drop view public.recovery683_old_drift restrict;
revoke all on zeus_drift_dygn from anon;

-- ================================================================ publiceringen

drop function zeus_selftest_publicering();
drop function zeus_publicering_kvitto(text, text, timestamptz);
drop table zeus_publicering;

-- ================================================================ rester i data

delete from agent_reports where path like 'docs/research/elpris%';

update zeus_workspaces
   set purpose = 'Board OS och egna projekt.',
       rules = 'Intäktstrappan och taken som databastriggers.'
 where slug = 'zeus';

create or replace function zeus_rad_infor_schema(p_schedule uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  sch agent_schedules;
  per_dygn int := (zeus_installning('rad.per_dygn') #>> '{}')::int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren startar ett råd';
  end if;
  select * into sch from agent_schedules where id = p_schedule;
  if not found then
    raise exception 'zeus_spärr: schemat finns inte';
  end if;
  if sch.rad_skills is null then
    raise exception 'zeus_spärr: schemat har inga skills för rådet (fältet schema.rad)';
  end if;
  if (select count(*) from zeus_rad
      where workspace_id = sch.workspace_id
        and created_at at time zone 'Europe/Stockholm'
            >= date_trunc('day', now() at time zone 'Europe/Stockholm')) >= per_dygn then
    raise exception 'zeus_spärr: dagens tak för råd (%) är nått (rad.per_dygn)', per_dygn;
  end if;
  return zeus_rad_skapa(sch.workspace_id,
    'Inför "' || sch.name || '": vad är portföljens viktigaste nästa åtgärd, och vad ska styrelsen väga in, sett från din roll? '
    || 'Portföljens läge följer nedan. Projektens egna regler går före din rolls.',
    sch.rad_skills, sch.id);
end $$;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_elpris_bort();
create or replace function zeus_selftest_elpris_bort()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test := 'grind 0: stabil kräver ingen publicering, och elpris finns inte kvar i databasen';
  ok := to_regclass('public.zeus_publicering') is null
    and not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = 'zeus_drift_dygn' and column_name = 'elpris_ok')
    and not exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                     where s.nspname = 'public' and p.proname <> 'zeus_selftest_elpris_bort'
                       and (p.prosrc ilike '%elpris%' or p.prosrc ilike '%zeus_publicering%'))
    and not exists (select 1 from zeus_workspaces where purpose ilike '%elpris%' or rules ilike '%elpris%')
    and not exists (select 1 from agent_reports where path ilike '%elpris%');
  detalj := case when ok then 'ok' else 'något om elpris finns kvar' end; return next;

  test := 'anon läser inte dygnen';
  ok := not has_table_privilege('anon', 'zeus_drift_dygn', 'select');
  detalj := case when ok then 'ok' else 'anon läser zeus_drift_dygn' end; return next;
end $$;

revoke execute on function zeus_selftest_elpris_bort() from public, anon, authenticated;
grant execute on function zeus_selftest_elpris_bort() to service_role;

do $verify$
declare h text;
begin
  if (select oid from pg_class where oid='public.zeus_audit'::regclass)
    <> (select oid from recovery683_views where relname='zeus_audit') then
    raise exception '683: audit-identiteten ändrades'; end if;
  if exists(select 1 from recovery683_views s join pg_class c on c.oid=to_regclass('public.'||s.relname)
    where c.relowner<>s.relowner or c.reloptions is distinct from s.reloptions
    or (select jsonb_agg(to_jsonb(a) order by a.grantor,a.grantee,a.privilege_type) from aclexplode(c.relacl) a)
      is distinct from
       (select jsonb_agg(to_jsonb(a) order by a.grantor,a.grantee,a.privilege_type) from aclexplode(s.relacl) a)) then
    raise exception '683: ägare/ACL/security_invoker ändrades'; end if;
  select md5(jsonb_agg(to_jsonb(m) order by version)::text) into h
    from supabase_migrations.schema_migrations m;
  if h<>(select digest from recovery683_history) then raise exception '683: migrationshistorik ändrades'; end if;
  if exists(select 1 from zeus_selftest_elpris_bort() where not ok)
    or exists(select 1 from cron.job where active) then
    raise exception '683:071-prov eller cronspärr underkänd'; end if;
end $verify$;
select jsonb_build_object('recovery683','passed','history_unchanged',true,
  'audit_oid_preserved',true,'acl_preserved',true,'security_invoker_preserved',true,
  'active_cron',0) as result;
commit;
