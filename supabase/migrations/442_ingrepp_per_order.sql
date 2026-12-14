-- 442: ingrepp från Claude, Codex, Dot, Cursor eller ägaren kopplas till order, projekt eller plattform, så att måttet
-- "självständig leverans" (M1 i mätplanen för Zeus självständighet) inte räknar en order som självständig när en part
-- hjälpte den fram. Tobias 2026-12-12 i projekttråden: "Ja 1, 6 och 8" (gap 1 i mätplanen: "Ingrepp kopplas inte
-- till order, så M1 överskattas").
--
-- Läget i drift (läst med SELECT 2026-12-12): ett ingrepp syns bara när ett ärende med order_id ligger hos claude,
-- codex eller agaren. En plattformsrättning (till exempel kölåset, migration 411, PR #1357) eller en omkörning för hand
-- kopplas aldrig till någon order, och merges till Zeus main utanför Zeus egen verkställare (zeus_merge_rapport, 217,
-- via_verkstallare = false) är inte kopplade till något.
--
-- 442 gör, och inget annat:
--   1. Tabellen zeus_ingrepp: ett registrerat ingrepp (part, PR, repo, projekt, order, omfång, beskrivning). RLS på;
--      bara ägaren läser; ingen skriver direkt (inga policyer för insert/update/delete).
--   2. zeus_ingrepp_registrera(part, pr, repo, projekt, order, beskrivning) (security definer, service_role eller ägaren):
--      kontrollerar att ordern hör till projektet och sätter omfånget (order, projekt eller plattform). Läser inget
--      utifrån och ändrar ingen annan tabell.
--   3. Vyn zeus_sjalvstandig_leverans_vecka (security_invoker, bara ägaren läser genom RLS): de senaste 8 veckorna i
--      svensk tid. Godkända byggordrar (status godkand, veckan för uppdaterad_at), varav med ingrepp: ett registrerat
--      ingrepp på ordern; ett ingrepp på projektet eller plattformen registrerat medan ordern pågick (created_at till
--      uppdaterad_at); eller ett ärende med order_id hos claude, codex eller agaren. Plattformsmerges = merges till Zeus
--      main som inte kom från verkställaren (217); okopplade = de av dem vars PR inte är registrerad i zeus_ingrepp.
--   4. zeus_selftest_ingrepp_442() (7 delar; skriver bara i en undertransaktion som rullas tillbaka).
-- Inga ersatta funktioner, inga triggrar, inga ändringar i andra tabeller, inga inställningar, ägarkort eller cron-jobb.
-- Ingen driftdata ändras. Kostnad: ingen (inga modellanrop).
-- Kräver 185 (zeus_byggorder), 217 (zeus_merge_rapport) och 253 (zeus_arende).
-- Självtest: select * from zeus_selftest_ingrepp_442();
-- Återställning: supabase/rollback/442_ingrepp_per_order.sql. Prov: tests/test_migration_442.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll442$
begin
  if to_regprocedure('public.zeus_selftest_ingrepp_442()') is not null or to_regclass('public.zeus_ingrepp') is not null then
    raise exception '442: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_merge_rapport') is null
     or to_regclass('public.zeus_arende') is null or to_regclass('public.board_projects') is null
     or to_regprocedure('public.is_admin()') is null then
    raise exception '442 kräver 185, 217 och 253 (zeus_byggorder, zeus_merge_rapport, zeus_arende) och is_admin(). Ingenting ändrat.';
  end if;
end $kontroll442$;

-- ================================================================ 1. tabellen
create table public.zeus_ingrepp (
  id uuid primary key default gen_random_uuid(),
  skapad_at timestamptz not null default now(),
  part text not null check (part in ('claude', 'codex', 'dot', 'cursor', 'agaren')),
  omfang text not null check (omfang in ('order', 'projekt', 'plattform')),
  project_id uuid references public.board_projects(id) on delete restrict,
  order_id uuid references public.zeus_byggorder(id) on delete restrict,
  repo text check (repo is null or repo ~ '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$'),
  pr_nummer integer check (pr_nummer is null or pr_nummer > 0),
  beskrivning text not null check (length(btrim(beskrivning)) between 5 and 500),
  registrerad_av text not null default session_user,
  check ((omfang = 'order') = (order_id is not null)),
  check ((omfang = 'plattform') = (project_id is null)),
  check ((pr_nummer is null) = (repo is null))
);
comment on table public.zeus_ingrepp is '442: ingrepp från en part (Claude, Codex, Dot, Cursor eller ägaren) i en order, ett projekt eller plattformen. Skrivs bara genom zeus_ingrepp_registrera. Läses av zeus_sjalvstandig_leverans_vecka (M1 i mätplanen för Zeus självständighet).';
create index zeus_ingrepp_order_442 on public.zeus_ingrepp (order_id) where order_id is not null;
create index zeus_ingrepp_projekt_442 on public.zeus_ingrepp (project_id, skapad_at);
create index zeus_ingrepp_pr_442 on public.zeus_ingrepp (repo, pr_nummer) where pr_nummer is not null;
alter table public.zeus_ingrepp enable row level security;
create policy zeus_ingrepp_agaren_laser on public.zeus_ingrepp for select to authenticated using (public.is_admin());
revoke all on public.zeus_ingrepp from public, anon, authenticated, service_role;
grant select on public.zeus_ingrepp to authenticated;

-- ================================================================ 2. registreringen
create function public.zeus_ingrepp_registrera(p_part text, p_pr integer, p_repo text, p_project uuid, p_order uuid,
                                               p_beskrivning text)
returns uuid
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_projekt uuid;
  v_id uuid;
begin
  -- 442: genom PostgREST (session_user authenticator) bara service_role eller ägaren; direkt SQL (postgres) går.
  if session_user::text = 'authenticator'
     and coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role', '') <> 'service_role'
     and not coalesce(public.is_admin(), false) then
    raise exception '442: bara ägaren eller service_role registrerar ingrepp';
  end if;
  if p_order is not null then
    select o.project_id into v_projekt from zeus_byggorder o where o.id = p_order;
    if not found then
      raise exception '442: ordern % finns inte', p_order;
    end if;
    if p_project is not null and p_project is distinct from v_projekt then
      raise exception '442: ordern % hör inte till projektet %', p_order, p_project;
    end if;
  else
    v_projekt := p_project;
  end if;
  insert into zeus_ingrepp (part, omfang, project_id, order_id, repo, pr_nummer, beskrivning)
  values (lower(btrim(p_part)),
          case when p_order is not null then 'order' when v_projekt is not null then 'projekt' else 'plattform' end,
          v_projekt, p_order, nullif(btrim(p_repo), ''), p_pr, btrim(p_beskrivning))
  returning id into v_id;
  return v_id;
end
$fn$;
revoke all on function public.zeus_ingrepp_registrera(text, integer, text, uuid, uuid, text) from public, anon, authenticated, service_role;
grant execute on function public.zeus_ingrepp_registrera(text, integer, text, uuid, uuid, text) to authenticated, service_role;

-- ================================================================ 3. vyn
-- Veckor i svensk tid (måndag), de senaste 8. Varje tabell läses en gång för fönstret.
create view public.zeus_sjalvstandig_leverans_vecka with (security_invoker = true) as
with grans as (
  select (date_trunc('week', now() at time zone 'Europe/Stockholm'))::date - 49 as fran
), veckor as (
  select g.fran + 7 * i.n as vecka
    from grans g cross join generate_series(0, 7) i(n)
), ordrar as materialized (
  select o.id, o.project_id, o.created_at, o.uppdaterad_at,
         (date_trunc('week', o.uppdaterad_at at time zone 'Europe/Stockholm'))::date as vecka
    from public.zeus_byggorder o cross join grans g
   where o.status = 'godkand' and o.uppdaterad_at >= (g.fran::timestamp at time zone 'Europe/Stockholm')
), hjalp as (
  select o.id, o.vecka,
         (exists (select 1 from public.zeus_ingrepp i where i.order_id = o.id)
          or exists (select 1 from public.zeus_ingrepp i
                      where i.omfang in ('projekt', 'plattform')
                        and (i.project_id is null or i.project_id = o.project_id)
                        and i.skapad_at between o.created_at and o.uppdaterad_at)
          or exists (select 1 from public.zeus_arende a
                      where a.order_id = o.id and a.ansvarig in ('claude', 'codex', 'agaren'))) as med_ingrepp
    from ordrar o
), merges as (
  select (date_trunc('week', m.rapporterad_at at time zone 'Europe/Stockholm'))::date as vecka,
         count(*) as alla,
         count(*) filter (where not exists (select 1 from public.zeus_ingrepp i
                                             where i.pr_nummer = m.pr_nummer
                                               and lower(i.repo) = 'carneteg/project-zeus')) as okopplade
    from public.zeus_merge_rapport m cross join grans g
   where m.via_verkstallare is not true and m.rapporterad_at >= (g.fran::timestamp at time zone 'Europe/Stockholm')
   group by 1
)
select v.vecka,
       coalesce(count(h.id), 0)::int as godkanda,
       coalesce(count(h.id) filter (where h.med_ingrepp), 0)::int as med_ingrepp,
       coalesce(count(h.id) filter (where not h.med_ingrepp), 0)::int as utan_ingrepp,
       case when count(h.id) > 0
            then round(100.0 * count(h.id) filter (where not h.med_ingrepp) / count(h.id), 1) end as andel_utan_ingrepp,
       coalesce(max(m.alla), 0)::int as plattformsmerges,
       coalesce(max(m.okopplade), 0)::int as plattformsmerges_okopplade
  from veckor v
  left join hjalp h on h.vecka = v.vecka
  left join merges m on m.vecka = v.vecka
 group by v.vecka
 order by v.vecka;
comment on view public.zeus_sjalvstandig_leverans_vecka is '442: M1 i mätplanen för Zeus självständighet, per vecka i svensk tid, 8 veckor (RLS: bara ägaren). Godkända byggordrar efter veckan för uppdaterad_at. Med ingrepp = ett ingrepp i zeus_ingrepp på ordern, ett projekt- eller plattformsingrepp registrerat medan ordern pågick (created_at till uppdaterad_at), eller ett ärende med order_id hos claude, codex eller agaren. Plattformsmerges = merges till Zeus main utanför verkställaren (zeus_merge_rapport); okopplade = de vars PR inte är registrerad i zeus_ingrepp.';
revoke all on public.zeus_sjalvstandig_leverans_vecka from public, anon, authenticated, service_role;
grant select on public.zeus_sjalvstandig_leverans_vecka to authenticated;

-- ================================================================ 4. självtestet
create function public.zeus_selftest_ingrepp_442()
returns table (test text, ok boolean, detalj text)
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_projekt uuid;
  v_order uuid;
  v_annat uuid;
  v_id uuid;
  v_omfang text;
  v_fel text;
  r record;
begin
  test := 'tabellen har RLS och bara ägarens läspolicy';
  ok := (select c.relrowsecurity from pg_class c where c.oid = 'public.zeus_ingrepp'::regclass)
        and (select count(*) from pg_policies p where p.tablename = 'zeus_ingrepp') = 1
        and (select count(*) from pg_policies p where p.tablename = 'zeus_ingrepp' and p.cmd = 'SELECT') = 1;
  detalj := ''; return next;

  test := 'anon får inte läsa tabellen, vyn eller köra registreringen';
  ok := not has_table_privilege('anon', 'public.zeus_ingrepp', 'select')
        and not has_table_privilege('anon', 'public.zeus_sjalvstandig_leverans_vecka', 'select')
        and not has_function_privilege('anon', 'public.zeus_ingrepp_registrera(text,integer,text,uuid,uuid,text)', 'execute')
        and not has_table_privilege('authenticated', 'public.zeus_ingrepp', 'insert');
  detalj := ''; return next;

  test := 'vyn ger 8 veckor';
  ok := (select count(*) from zeus_sjalvstandig_leverans_vecka) = 8; detalj := ''; return next;

  -- Beteendet i en undertransaktion som alltid rullas tillbaka.
  begin
    select o.id, o.project_id into v_order, v_projekt from zeus_byggorder o where o.project_id is not null limit 1;
    select p.id into v_annat from board_projects p where p.id is distinct from v_projekt limit 1;

    test := 'en order som inte finns nekas';
    begin
      perform zeus_ingrepp_registrera('claude', null, null, null, gen_random_uuid(), 'prov 442 order saknas');
      ok := false; detalj := 'ingen nekan';
    exception when others then
      ok := sqlerrm like '442: ordern % finns inte'; detalj := sqlerrm;
    end;
    return next;

    test := 'en okänd part och en för kort beskrivning nekas';
    begin
      perform zeus_ingrepp_registrera('chatgpt', null, null, null, null, 'prov 442 okänd part');
      ok := false; detalj := 'okänd part gick igenom';
    exception when check_violation then
      begin
        perform zeus_ingrepp_registrera('claude', null, null, null, null, 'kort');
        ok := false; detalj := 'kort beskrivning gick igenom';
      exception when check_violation then
        ok := true; detalj := '';
      end;
    end;
    return next;

    test := 'omfånget sätts av order, projekt eller inget; en order i fel projekt nekas';
    v_id := zeus_ingrepp_registrera('codex', 1357, 'Carneteg/project-zeus', null, null, 'prov 442 plattform');
    select i.omfang into v_omfang from zeus_ingrepp i where i.id = v_id;
    ok := v_omfang = 'plattform';
    detalj := coalesce(v_omfang, 'null');
    if v_order is not null then
      v_id := zeus_ingrepp_registrera('claude', null, null, null, v_order, 'prov 442 order');
      select i.omfang into v_omfang from zeus_ingrepp i where i.id = v_id and i.project_id = v_projekt;
      ok := ok and v_omfang = 'order';
      detalj := detalj || ' ' || coalesce(v_omfang, 'null');
      if v_annat is not null then
        begin
          perform zeus_ingrepp_registrera('claude', null, null, v_annat, v_order, 'prov 442 fel projekt');
          ok := false; detalj := detalj || ' fel projekt gick igenom';
        exception when others then
          ok := ok and sqlerrm like '442: ordern % hör inte till projektet %';
        end;
      end if;
    end if;
    return next;

    test := 'en registrerad PR räknas inte som okopplad plattformsmerge';
    insert into zeus_merge_rapport (sha, pr_nummer, merged_by, via_verkstallare)
    values (repeat('4', 40), 990442, 'prov442', false);
    select coalesce(sum(plattformsmerges_okopplade), 0)::int as fore into r from zeus_sjalvstandig_leverans_vecka;
    perform zeus_ingrepp_registrera('claude', 990442, 'Carneteg/project-zeus', null, null, 'prov 442 koppling');
    ok := (select coalesce(sum(plattformsmerges_okopplade), 0)::int from zeus_sjalvstandig_leverans_vecka) = r.fore - 1;
    detalj := 'före ' || r.fore;
    return next;

    raise exception 'zeus_selftest_442_rulla_tillbaka';
  exception when others then
    if sqlerrm <> 'zeus_selftest_442_rulla_tillbaka' then
      v_fel := sqlerrm;
      test := 'beteendet kördes utan oväntat fel'; ok := false; detalj := v_fel; return next;
    end if;
  end;
end
$fn$;
revoke all on function public.zeus_selftest_ingrepp_442() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter442$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_ingrepp_442() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '442: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
  if exists (select 1 from public.zeus_ingrepp) then
    raise exception '442: självtestet lämnade rader i zeus_ingrepp';
  end if;
end $efter442$;
