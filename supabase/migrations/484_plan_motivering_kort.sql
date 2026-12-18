-- 484: två fel som stoppade Lokal pantinsamlings omplanering 2026-12-18 (projekttråden "Få Lokal pantinsamling att
-- röra sig"). Ingen befintlig funktion ersätts, inga rader raderas eller skrivs om vid installationen.
--
-- Fel 1, för lång motivering. Planeringsuppdraget acf2f115 (claude-sonnet-5-5) gav ett giltigt planförslag, men
-- zeus_byggplan_foresla nekades av CHECK zeus_byggplaner_motivering_check (10–2000 tecken): motiveringen var cirka
-- 2 030 tecken. 356 gjorde uppdraget failed ("Planeringsförslaget nekades (356): ... motivering_check") och en hel
-- planering (Opus-klass, ägarens riktning) gick förlorad på en längdgräns som planeraren aldrig får veta.
-- 484 lägger en BEFORE INSERT-trigger på zeus_byggplaner som kortar en motivering över 2000 tecken till exakt 2000
-- (de första 1984 tecknen och " [förkortad 484]"). Början, där [BASELINE <id>] står, behålls alltid. Planens
-- SHA-256 räknas på projekt, version och delar (zeus_byggplan_foresla), inte på motiveringen, så den påverkas inte.
-- Triggern heter zeus_byggplan_a_motivering_484 och går därför före alla andra BEFORE INSERT-triggrar på tabellen.
--
-- Fel 2, strandad plan. När ägarens ja på ett plankort nekas av en spärr (som 481:s byggstart utan godkänd
-- systemkarta) sätter zeus_byggplan_fran_beslutsko kortet till misslyckad, men planen står kvar som forslag utan
-- något kort. zeus_nasta_plan_hinder svarar då "vantar: en plan väntar på ja eller byggs" för alltid, så ingen
-- automatisk planering kan starta, och zeus_aterstall kan inte väcka planen (den återställer bara ersatta planer).
-- 484 lägger en AFTER UPDATE OF status-trigger på zeus_agarbeslut: när ett kort med byggplan_id blir misslyckad och
-- planen fortfarande är forslag utan något annat väntande kort, sätts planen till ersatt (samma övergång som
-- zeus_byggplan_foresla gör för en äldre version). Planen finns kvar och kan återställas med zeus_aterstall.
-- En händelse plan_strandad_484 i agent_events bär kortet, planen och orsaken.
--
-- Kräver 185 (zeus_byggplaner, zeus_byggorder_guard), 330/333 (zeus_byggplan_foresla) och zeus_agarbeslut.byggplan_id.
-- Nytt: zeus_motivering_kort_484(text), zeus_byggplan_motivering_484(), zeus_plan_strandad_484() och
-- zeus_selftest_plan_484() (security definer, ingen API-roll), triggrarna zeus_byggplan_a_motivering_484 och
-- zeus_agarbeslut_plan_strandad_484. Prov: zeus_selftest_plan_484 (5 delar, rullas tillbaka).
-- Återställning: supabase/rollback/484_plan_motivering_kort.sql.

do $sparr484$
begin
  if to_regclass('public.zeus_byggplaner') is null or to_regclass('public.zeus_agarbeslut') is null
     or to_regprocedure('public.zeus_byggorder_guard()') is null
     or to_regprocedure('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)') is null then
    raise exception '484 kräver 185 och 330/333 (zeus_byggplaner, zeus_byggorder_guard, zeus_byggplan_foresla)';
  end if;
  if not exists (select 1 from pg_constraint where conrelid = 'public.zeus_byggplaner'::regclass
                    and conname = 'zeus_byggplaner_motivering_check'
                    and pg_get_constraintdef(oid) like '%<= 2000%') then
    raise exception '484 förutsätter zeus_byggplaner_motivering_check med taket 2000 tecken';
  end if;
  if to_regprocedure('public.zeus_motivering_kort_484(text)') is not null then
    raise exception '484 är redan installerad';
  end if;
end $sparr484$;

create function public.zeus_motivering_kort_484(p text)
returns text
language sql immutable set search_path = public, pg_temp as $kort484$
  select case when p is null or length(p) <= 2000 then p
              else left(p, 1984) || ' [förkortad 484]' end
$kort484$;
revoke all on function public.zeus_motivering_kort_484(text) from public, anon, authenticated, service_role;

create function public.zeus_byggplan_motivering_484()
returns trigger
language plpgsql security definer set search_path = public, pg_temp as $trig484a$
begin
  new.motivering := zeus_motivering_kort_484(new.motivering);
  return new;
end $trig484a$;
revoke all on function public.zeus_byggplan_motivering_484() from public, anon, authenticated, service_role;

create trigger zeus_byggplan_a_motivering_484
  before insert on public.zeus_byggplaner
  for each row execute function public.zeus_byggplan_motivering_484();

create function public.zeus_plan_strandad_484()
returns trigger
language plpgsql security definer set search_path = public, pg_temp as $trig484b$
declare
  n integer;
begin
  if exists (select 1 from zeus_agarbeslut a
              where a.byggplan_id = new.byggplan_id and a.id <> new.id and a.status = 'vantar') then
    return null;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where id = new.byggplan_id and status = 'forslag';
  get diagnostics n = row_count;
  perform set_config('zeus.byggorder_fn', '', true);
  if n > 0 then
    insert into agent_events (task_id, event_type, data)
    values (null, 'plan_strandad_484',
            jsonb_build_object('kort', new.id, 'plan', new.byggplan_id, 'projekt', new.project_id,
                               'orsak', left(coalesce(new.resultat, ''), 500)));
  end if;
  return null;
end $trig484b$;
revoke all on function public.zeus_plan_strandad_484() from public, anon, authenticated, service_role;

create trigger zeus_agarbeslut_plan_strandad_484
  after update of status on public.zeus_agarbeslut
  for each row
  when (new.byggplan_id is not null and new.status = 'misslyckad' and old.status is distinct from 'misslyckad')
  execute function public.zeus_plan_strandad_484();

create function public.zeus_selftest_plan_484()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $prov484$
declare
  lang constant text := '[BASELINE 00000000-0000-0000-0000-000000000484] ' || repeat('x', 2100);
  k text;
  trig text[];
begin
  k := zeus_motivering_kort_484(lang);
  return query select '1. Över 2000 tecken kortas till exakt 2000 och början behålls',
    length(k) = 2000 and k like '[BASELINE 00000000-0000-0000-0000-000000000484] %' and k like '% [förkortad 484]',
    length(k)::text;
  return query select '2. Upp till 2000 tecken och null lämnas orörda',
    zeus_motivering_kort_484(repeat('y', 2000)) = repeat('y', 2000) and zeus_motivering_kort_484('kort motivering') = 'kort motivering'
      and zeus_motivering_kort_484(null) is null,
    'ok';
  select array_agg(t.tgname::text order by t.tgname) into trig
    from pg_trigger t
   where t.tgrelid = 'public.zeus_byggplaner'::regclass and not t.tgisinternal
     and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4;  -- BEFORE, INSERT
  return query select '3. Motiveringstriggern går först av BEFORE INSERT-triggrarna på zeus_byggplaner',
    trig[1] = 'zeus_byggplan_a_motivering_484', coalesce(trig[1], 'ingen');
  return query select '4. Strandad plan: triggern finns på zeus_agarbeslut och gäller bara misslyckade plankort',
    exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass
               and t.tgname = 'zeus_agarbeslut_plan_strandad_484'
               and pg_get_triggerdef(t.oid) like '%new.byggplan_id IS NOT NULL%'
               and pg_get_triggerdef(t.oid) like '%''misslyckad''%'),
    'zeus_agarbeslut_plan_strandad_484';
  return query select '5. Funktionerna saknar API-roll',
    not has_function_privilege('authenticated', 'public.zeus_plan_strandad_484()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_motivering_kort_484(text)', 'execute'),
    'ok';
end $prov484$;
revoke all on function public.zeus_selftest_plan_484() from public, anon, authenticated, service_role;
