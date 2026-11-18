-- 334: Mandattillägg (K3 i planen ända till ända 2026-11-17).
--
-- Problemet: zeus_projektmandat tar bara INSERT (073, spärr 122). Ett projekt med tomt mandat
-- (t.ex. Mingle efter import) kan inte få nya handlingar utan en ny mekanism.
--
-- Lösning: ny tabell zeus_projektmandat_tillagg (bara INSERT). zeus_projekt_mandat_tillater läser
-- basmandat och tillägg. Ägaren lägger tillägg via zeus_projektmandat_tillagg_lagg (is_admin).
-- Migrationen skapar mekanismen; den för inte in Mingles mandat (det sker efter drift-ja och
-- ägarens klick). Inga befintliga rader tas bort eller skrivs över.
--
-- Ordning:
--   1. Källkontroll: 073:s tillater (md5 pg_get_functiondef) eller redan 334:s.
--   2. Tabell, guard, trigger, RLS.
--   3. zeus_projektmandat_tillagg_lagg.
--   4. zeus_projekt_mandat_tillater läser båda.
--   5. Självtest zeus_selftest_mandat_tillagg_334 (10 delar; rullas tillbaka).
--   6. Efterkontroll.
-- Kräver 073 och 122 (i drift). Återställning: supabase/rollback/334_mandat_tillagg.sql.
-- Prov: tests/db/mandat_tillagg_334.sh (i tests/db/selftest.sh) och tests/test_migration_334.py.
-- Drift-ja: ägarspärr / Tobias, bundet till filens sha256 i DRIFT_JA.json (inte i den här PR:en).
-- Tobias bygg-ja: "bygg 334 så du har mitt godkännande" (docs/zeus/AGARBESLUT.md).

-- ================================================================ 1. källkontroll
do $kalla334$
declare
  v text;
  -- 073:s kropp, md5(pg_get_functiondef) uppmätt på PG16 (samma som CI).
  drift_tillater constant text := '247292fd253b5a30caa72033d2a55659';
  -- 334:s kropp (samma mätning efter create or replace nedan).
  ny_tillater constant text := '0f43f497cf11adbd699c7eb7c62714d0';
begin
  if to_regclass('public.zeus_projektmandat') is null
     or to_regprocedure('public.zeus_projekt_mandat_tillater(uuid,text)') is null then
    raise exception 'zeus_spärr: 334 kräver 073 i drift (zeus_projektmandat och zeus_projekt_mandat_tillater). Ingenting ändrat.';
  end if;
  if to_regclass('public.board_projects') is null then
    raise exception 'zeus_spärr: 334 kräver board_projects. Ingenting ändrat.';
  end if;
  select md5(pg_get_functiondef(oid)) into v
    from pg_proc where oid = 'public.zeus_projekt_mandat_tillater(uuid,text)'::regprocedure;
  if v is distinct from drift_tillater and v is distinct from ny_tillater then
    raise exception 'zeus_spärr: 334: zeus_projekt_mandat_tillater har en okänd definition (md5 %). Ingenting ändrat.', v;
  end if;
end $kalla334$;

-- ================================================================ 2. tabell, guard, RLS
create table if not exists public.zeus_projektmandat_tillagg (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.board_projects (id),
  mandat text[] not null
    check (mandat <> '{}'::text[]
           and array_position(mandat, null) is null
           and mandat <@ array['publicera', 'organiskt', 'annonser', 'salja']::text[]),
  budget_bygge_sek numeric(10,2) check (budget_bygge_sek is null or budget_bygge_sek >= 0),
  budget_verktyg_sek numeric(10,2) check (budget_verktyg_sek is null or budget_verktyg_sek >= 0),
  budget_annonser_sek numeric(10,2) check (budget_annonser_sek is null or budget_annonser_sek >= 0),
  kommentar text check (kommentar is null or length(kommentar) between 1 and 2000),
  skapad_av text not null default 'agaren',
  godkand_at timestamptz not null default now(),
  check (not ('annonser' = any(mandat)) or coalesce(budget_annonser_sek, 0) > 0)
);
create index if not exists zeus_projektmandat_tillagg_projekt
  on public.zeus_projektmandat_tillagg (project_id, godkand_at desc);
comment on table public.zeus_projektmandat_tillagg is
  'Ägarens tillägg till ett projekts mandat (334, K3): nya handlingar och valfria budgetpåslag. Bara INSERT via zeus_projektmandat_tillagg_lagg; ändras eller tas aldrig bort.';

create or replace function public.zeus_projektmandat_tillagg_guard()
returns trigger language plpgsql set search_path = public, pg_temp as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: zeus_projektmandat_tillagg ändras eller tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.mandat_tillagg_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: mandattillägg skrivs bara av databasens funktion zeus_projektmandat_tillagg_lagg';
  end if;
  return new;
end $$;
revoke all on function public.zeus_projektmandat_tillagg_guard() from public, anon, authenticated, service_role;

drop trigger if exists zeus_projektmandat_tillagg_guard on public.zeus_projektmandat_tillagg;
create trigger zeus_projektmandat_tillagg_guard
  before insert or update or delete on public.zeus_projektmandat_tillagg
  for each row execute function public.zeus_projektmandat_tillagg_guard();

alter table public.zeus_projektmandat_tillagg enable row level security;
drop policy if exists zeus_projektmandat_tillagg_agare on public.zeus_projektmandat_tillagg;
create policy zeus_projektmandat_tillagg_agare on public.zeus_projektmandat_tillagg
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projektmandat_tillagg from anon, authenticated, service_role;
grant select on public.zeus_projektmandat_tillagg to authenticated, service_role;

-- ================================================================ 3. ägarens tillägg
create or replace function public.zeus_projektmandat_tillagg_lagg(
  p_projekt uuid,
  p_mandat text[],
  p_budget_bygge_sek numeric default null,
  p_budget_verktyg_sek numeric default null,
  p_budget_annonser_sek numeric default null,
  p_kommentar text default null
) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_id uuid;
  v_kommentar text := nullif(trim(p_kommentar), '');
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger till ett mandattillägg';
  end if;
  if p_projekt is null then
    raise exception 'zeus_spärr: ange projektet';
  end if;
  if not exists (select 1 from public.board_projects p where p.id = p_projekt) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  if not exists (select 1 from public.zeus_projektmandat m where m.project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet har inget basmandat; tillägg kräver att basmandatet finns';
  end if;
  -- array_position fångar NULL-element; <@ ensam kan bli NULL/oklar på vissa PG-versioner.
  if p_mandat is null or p_mandat = '{}'::text[]
     or array_position(p_mandat, null) is not null
     or not (p_mandat <@ array['publicera', 'organiskt', 'annonser', 'salja']::text[]) then
    raise exception 'zeus_spärr: mandatet får bara innehålla publicera, organiskt, annonser och salja';
  end if;
  if 'annonser' = any(p_mandat) and coalesce(p_budget_annonser_sek, 0) <= 0 then
    raise exception 'zeus_spärr: annonser kräver en annonsbudget över 0 kr i tillägget';
  end if;
  if (p_budget_bygge_sek is not null and p_budget_bygge_sek < 0)
     or (p_budget_verktyg_sek is not null and p_budget_verktyg_sek < 0)
     or (p_budget_annonser_sek is not null and p_budget_annonser_sek < 0) then
    raise exception 'zeus_spärr: budgetpåslag får inte vara negativa';
  end if;
  if v_kommentar is not null and length(v_kommentar) > 2000 then
    raise exception 'zeus_spärr: kommentaren får vara högst 2000 tecken';
  end if;
  perform set_config('zeus.mandat_tillagg_fn', '1', true);
  insert into public.zeus_projektmandat_tillagg
    (project_id, mandat, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, kommentar, skapad_av)
  values (p_projekt, p_mandat, p_budget_bygge_sek, p_budget_verktyg_sek, p_budget_annonser_sek,
          v_kommentar, 'agaren')
  returning id into v_id;
  perform set_config('zeus.mandat_tillagg_fn', '', true);
  return jsonb_build_object('id', v_id, 'project_id', p_projekt, 'mandat', to_jsonb(p_mandat));
end $$;
revoke all on function public.zeus_projektmandat_tillagg_lagg(uuid, text[], numeric, numeric, numeric, text)
  from public, anon, service_role;
grant execute on function public.zeus_projektmandat_tillagg_lagg(uuid, text[], numeric, numeric, numeric, text)
  to authenticated;

-- ================================================================ 4. tillater läser båda
create or replace function public.zeus_projekt_mandat_tillater(p_projekt uuid, p_handling text)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  -- 334: basmandat eller tillägg; pausat/dödat projekt får ingenting.
  select exists (
    select 1 from board_projects p
     where p.id = p_projekt and p.status = 'aktiv'
       and (
         exists (select 1 from zeus_projektmandat m
                  where m.project_id = p_projekt and p_handling = any(m.mandat))
         or exists (select 1 from zeus_projektmandat_tillagg t
                     where t.project_id = p_projekt and p_handling = any(t.mandat))
       )
  )
$$;
revoke execute on function public.zeus_projekt_mandat_tillater(uuid, text) from public, anon;
grant execute on function public.zeus_projekt_mandat_tillater(uuid, text) to authenticated, service_role;

-- ================================================================ 5. självtest
create or replace function public.zeus_selftest_mandat_tillagg_334()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  msg text;
  pid uuid;
  pid2 uuid;
  ide uuid;
  svar jsonb;
  n int;
begin
  -- 1. Tomt basmandat: tillater false; ägaren lägger tillägg; tillater true för de handlingarna.
  msg := null;
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 A', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 A',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    if zeus_projekt_mandat_tillater(pid, 'publicera')
       or zeus_projekt_mandat_tillater(pid, 'organiskt')
       or zeus_projekt_mandat_tillater(pid, 'salja') then
      msg := 'tomt basmandat tillät handling';
    end if;
    if msg is null then
      svar := zeus_projektmandat_tillagg_lagg(pid, array['publicera', 'organiskt', 'salja'], null, null, null, 'Självtest 334');
      if svar ->> 'id' is null then msg := 'tillägget saknade id'; end if;
    end if;
    if msg is null then
      if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'publicera nekades efter tillägg';
      elsif not zeus_projekt_mandat_tillater(pid, 'organiskt') then msg := 'organiskt nekades efter tillägg';
      elsif not zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja nekades efter tillägg';
      elsif zeus_projekt_mandat_tillater(pid, 'annonser') then msg := 'annonser tilläts utan tillägg';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '1. tomt basmandat nekas; ägarens tillägg öppnar publicera, organiskt och salja';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Basmandat med handling: tillater true utan tillägg; tillägg lägger till fler.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 B', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 B',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, array['publicera']::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'basmandat publicera nekades'; end if;
    if msg is null and zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja tilläts utan tillägg'; end if;
    if msg is null then
      perform zeus_projektmandat_tillagg_lagg(pid, array['salja'], null, null, null, 'Självtest 334 B');
      if not zeus_projekt_mandat_tillater(pid, 'salja') then msg := 'salja nekades efter tillägg'; end if;
      if not zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'bas publicera försvann'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '2. basmandat gäller kvar; tillägg lägger till handling utan att skriva över';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Bara ägaren får lägga tillägg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 C', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 C',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', annan, true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], null, null, null, 'ska nekas');
      msg := 'annan inloggad fick lägga tillägg';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], null, null, null, 'ska nekas');
      msg := coalesce(msg, 'utan session fick lägga tillägg');
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '3. bara ägaren lägger tillägg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Tabellen är INSERT-only; direkt INSERT utan flagga nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 D', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 D',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    svar := zeus_projektmandat_tillagg_lagg(pid, array['publicera'], null, null, null, 'D');
    begin
      update zeus_projektmandat_tillagg set kommentar = 'ändrad' where id = (svar ->> 'id')::uuid;
      msg := 'UPDATE av tillägg gick igenom';
    exception when others then null;
    end;
    if msg is null then
      begin
        delete from zeus_projektmandat_tillagg where id = (svar ->> 'id')::uuid;
        msg := 'DELETE av tillägg gick igenom';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        insert into zeus_projektmandat_tillagg (project_id, mandat) values (pid, array['salja']);
        msg := 'direkt INSERT utan flagga gick igenom';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '4. tilläggstabellen tar bara INSERT via lagg-funktionen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Pausat projekt: tillater false trots tillägg.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 E', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 E',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], null, null, null, 'E');
    update board_projects set status = 'pausad' where id = pid;
    if zeus_projekt_mandat_tillater(pid, 'publicera') then msg := 'pausat projekt fick publicera'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '5. pausat projekt får ingenting trots tillägg';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Utan basmandat: lagg nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 F', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], null, null, null, 'F');
      msg := 'tillägg utan basmandat godtogs';
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '6. tillägg utan basmandat nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Ogiltigt mandat och annonser utan budget nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 G', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 G',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    begin
      perform zeus_projektmandat_tillagg_lagg(pid, array['skicka_pengar'], null, null, null, 'G');
      msg := 'okänt mandat godtogs';
    exception when others then null;
    end;
    if msg is null then
      begin
        perform zeus_projektmandat_tillagg_lagg(pid, array['publicera', null], null, null, null, 'G');
        msg := 'mandat med NULL-element godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_projektmandat_tillagg_lagg(pid, array['annonser'], null, null, 0, 'G');
        msg := 'annonser utan budget godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_projektmandat_tillagg_lagg(pid, array['annonser'], null, null, 10, 'G ok');
      if not zeus_projekt_mandat_tillater(pid, 'annonser') then msg := 'annonser med budget nekades'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '7. ogiltigt mandat och NULL-element nekas; annonser kräver budget i tillägget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Flera tillägg staplas (union av handlingar).
  msg := null;
  begin
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status)
    values ('Självtest 334 H', 'Fixtur för mandattillägg 334. Rullas tillbaka.', 'aktiv')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 334 H',
            '{"problem":"Prov för 334."}'::jsonb, 'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek,
                                    budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 0, 0, 0, 0, '{}'::text[], 'Prov för 334.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform zeus_projektmandat_tillagg_lagg(pid, array['publicera'], null, null, null, 'H1');
    perform zeus_projektmandat_tillagg_lagg(pid, array['salja'], null, null, null, 'H2');
    select count(*) into n from zeus_projektmandat_tillagg where project_id = pid;
    if n <> 2 then msg := 'förväntade 2 tilläggsrader, fick ' || n; end if;
    if msg is null then
      if not zeus_projekt_mandat_tillater(pid, 'publicera')
         or not zeus_projekt_mandat_tillater(pid, 'salja') then
        msg := 'staplade tillägg lästes inte';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. flera tillägg staplas och läses som union';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. ACL: tillater öppen för authenticated/service_role; lagg bara authenticated; guard stängd.
  msg := null;
  begin
    if not has_function_privilege('authenticated', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute')
       or not has_function_privilege('service_role', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute') then
      msg := 'tillater saknar execute';
    elsif has_function_privilege('anon', 'zeus_projekt_mandat_tillater(uuid,text)', 'execute') then
      msg := 'anon har tillater';
    elsif not has_function_privilege('authenticated',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],numeric,numeric,numeric,text)', 'execute') then
      msg := 'authenticated saknar lagg';
    elsif has_function_privilege('anon',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],numeric,numeric,numeric,text)', 'execute')
       or has_function_privilege('service_role',
              'zeus_projektmandat_tillagg_lagg(uuid,text[],numeric,numeric,numeric,text)', 'execute') then
      msg := 'lagg öppen för fel roll';
    elsif has_function_privilege('authenticated', 'zeus_projektmandat_tillagg_guard()', 'execute') then
      msg := 'guard är anropbar';
    elsif not has_table_privilege('authenticated', 'zeus_projektmandat_tillagg', 'select')
       or has_table_privilege('authenticated', 'zeus_projektmandat_tillagg', 'insert') then
      msg := 'tabellrättigheter fel';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '9. ACL för tillater, lagg, guard och tabellen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 10. Definitionen av tillater är 334:s (md5) och tabellen finns.
  msg := null;
  begin
    if md5(pg_get_functiondef('zeus_projekt_mandat_tillater(uuid,text)'::regprocedure))
         is distinct from '0f43f497cf11adbd699c7eb7c62714d0' then
      msg := 'tillater har fel md5';
    elsif to_regclass('public.zeus_projektmandat_tillagg') is null then
      msg := 'tabellen saknas';
    elsif to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],numeric,numeric,numeric,text)') is null then
      msg := 'lagg saknas';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '10. tillater, tabell och lagg är 334:s';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function public.zeus_selftest_mandat_tillagg_334()
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_selftest_mandat_tillagg_334() to service_role;

-- ================================================================ 6. efterkontroll
do $efter334$
declare
  v text;
  n int;
  g int;
begin
  select md5(pg_get_functiondef(oid)) into v
    from pg_proc where oid = 'public.zeus_projekt_mandat_tillater(uuid,text)'::regprocedure;
  if v is distinct from '0f43f497cf11adbd699c7eb7c62714d0' then
    raise exception 'zeus_spärr: 334 efterkontroll: tillater har md5 %, väntat 85fa219f…', v;
  end if;
  if to_regclass('public.zeus_projektmandat_tillagg') is null then
    raise exception 'zeus_spärr: 334 efterkontroll: tabellen saknas';
  end if;
  if to_regprocedure('public.zeus_projektmandat_tillagg_lagg(uuid,text[],numeric,numeric,numeric,text)') is null then
    raise exception 'zeus_spärr: 334 efterkontroll: lagg saknas';
  end if;
  select count(*) filter (where ok is true), count(*) into g, n from zeus_selftest_mandat_tillagg_334();
  if n is distinct from 10 or g is distinct from 10 then
    raise exception 'zeus_spärr: 334 efterkontroll: självtest %/% (väntat 10/10)', g, n;
  end if;
end $efter334$;
