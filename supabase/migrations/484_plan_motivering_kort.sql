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
-- En händelse plan_strandad_484 i agent_events bär kortet, planen och orsaken. Högst en plan per projekt och 7 dagar
-- släpps så: en spärr som nekar varje ny plan ska inte ge en ny betald planering varje dygn. Därefter står planen kvar
-- (händelsen plan_strandad_484_upprepad) och bara ägarens riktning går förbi. Ett fel i triggern loggas som
-- plan_strandad_484_fel och fäller aldrig ägarens svar.
--
-- Kräver 185 (zeus_byggplaner, zeus_byggorder_guard), 330/333 (zeus_byggplan_foresla) och zeus_agarbeslut.byggplan_id.
-- Nytt: zeus_motivering_kort_484(text), zeus_byggplan_motivering_484(), zeus_plan_strandad_484() och
-- zeus_selftest_plan_484() (security definer, ingen API-roll), triggrarna zeus_byggplan_a_motivering_484 och
-- zeus_agarbeslut_plan_strandad_484. Prov: zeus_selftest_plan_484 (9 delar, fixturerna rullas tillbaka).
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
  fore text;
begin
  -- Granskningen av #1653 (fynd 3): triggern körs inne i felhanterare (zeus_byggplan_fran_beslutsko m.fl.), så ett
  -- fel här får aldrig fälla ägarens svar. Det loggas i stället.
  begin
    if exists (select 1 from zeus_agarbeslut a
                where a.byggplan_id = new.byggplan_id and a.id <> new.id and a.status = 'vantar') then
      return null;
    end if;
    -- Granskningen av #1653 (fynd 1): en spärr som nekar varje ny plan (t.ex. 481 utan godkänd systemkarta) får inte
    -- ge en ny betald planering varje dygn. Har projektet redan fått en plan släppt av 484 de senaste 7 dagarna står
    -- planen kvar som forslag, och bara ägarens riktning (zeus_riktning_korrigera) går förbi.
    if exists (select 1 from agent_events e
                where e.event_type = 'plan_strandad_484' and e.created_at > now() - interval '7 days'
                  and e.data ->> 'projekt' = new.project_id::text) then
      insert into agent_events (task_id, event_type, data)
      values (null, 'plan_strandad_484_upprepad',
              jsonb_build_object('kort', new.id, 'plan', new.byggplan_id, 'projekt', new.project_id,
                                 'orsak', left(coalesce(new.resultat, ''), 500)));
      return null;
    end if;
    fore := current_setting('zeus.byggorder_fn', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
     where id = new.byggplan_id and status = 'forslag';
    get diagnostics n = row_count;
    perform set_config('zeus.byggorder_fn', coalesce(fore, ''), true);
    if n > 0 then
      insert into agent_events (task_id, event_type, data)
      values (null, 'plan_strandad_484',
              jsonb_build_object('kort', new.id, 'plan', new.byggplan_id, 'projekt', new.project_id,
                                 'orsak', left(coalesce(new.resultat, ''), 500)));
    end if;
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (null, 'plan_strandad_484_fel',
            jsonb_build_object('kort', new.id, 'plan', new.byggplan_id, 'fel', left(sqlerrm, 500)));
  end;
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
  pid uuid;
  pid2 uuid;
  pl uuid[] := '{}';
  kort uuid[] := '{}';
  st text[];
  ev integer;
  upp integer;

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
  begin
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 484', 'Fixtur för självtest 484. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 484.',
            'selftest-484-' || left(md5(random()::text), 6)) returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 484 b', 'Fixtur för självtest 484. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 484.',
            'selftest-484b-' || left(md5(random()::text), 6)) returning id into pid2;
    perform set_config('zeus.byggorder_fn', '1', true);
    -- Planer: 1 forslag (släpps), 2 forslag med två kort (det andra väntar), 3 godkand, 4 forslag i samma projekt
    -- som 1 (andra strandningen inom 7 dagar står kvar), 5 lång motivering.
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    select x.p, x.v, '[{"nr":1,"titel":"Del 1","mal":"m","klart_nar":["k"],"sokvagar":["index.html"],"uppskattad_sek":5,"klass":"koda-liten"}]',
           5, md5(x.p::text || x.v) || md5(x.v || x.p::text), x.s, x.m
      from (values (pid, 1, 'forslag', 'Självtest 484, plan 1.'), (pid2, 1, 'forslag', 'Självtest 484, plan 2.'),
                   (pid2, 2, 'godkand', 'Självtest 484, plan 3.'), (pid, 2, 'forslag', 'Självtest 484, plan 4.'),
                   (pid2, 3, 'forslag', lang)) x(p, v, s, m);
    select array_agg(b.id order by b.project_id = pid desc, b.version) into pl
      from zeus_byggplaner b where b.project_id in (pid, pid2);
    -- pl: [pid v1, pid v2, pid2 v1, pid2 v2, pid2 v3]
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, beslutsklass, kategori,
                                 status, byggplan_id)
    select 'ovrigt', 'Självtest 484: plankort', 'Självtest 484: ett plankort som rullas tillbaka.', 'Ja.', 'Nej.', 'prov',
           x.p, 'affar', 'riktning', 'vantar', x.b
      from (values (1, pid, pl[1]), (2, pid2, pl[3]), (3, pid2, pl[3]), (4, pid2, pl[4]), (5, pid, pl[2])) x(i, p, b)
     order by x.i;
    select array_agg(a.id order by array_position(array[pl[1], pl[3], pl[3], pl[4], pl[2]], a.byggplan_id), a.id) into kort
      from zeus_agarbeslut a where a.project_id in (pid, pid2);
    -- kort: [plan 1, plan 3 (a), plan 3 (b), plan 4 (godkand), plan 2]
    update zeus_agarbeslut set status = 'misslyckad', resultat = '481: självtest 484' where id = kort[1];
    update zeus_agarbeslut set status = 'misslyckad', resultat = '481: självtest 484' where id = kort[2];
    update zeus_agarbeslut set status = 'misslyckad', resultat = '481: självtest 484' where id = kort[4];
    update zeus_agarbeslut set status = 'misslyckad', resultat = '481: självtest 484' where id = kort[5];
    select array_agg(b.status order by x.i) into st
      from unnest(pl) with ordinality x(id, i) join zeus_byggplaner b on b.id = x.id;
    select count(*) into ev from agent_events e
     where e.event_type = 'plan_strandad_484' and e.data ->> 'projekt' in (pid::text, pid2::text);
    select count(*) into upp from agent_events e
     where e.event_type = 'plan_strandad_484_upprepad' and e.data ->> 'projekt' = pid::text;
    return query select '4. Plan med misslyckat kort och inget väntande kort blir ersatt, med händelse',
      st[1] = 'ersatt' and ev = 1, st[1] || '/' || ev;
    return query select '5. Plan med ett annat väntande kort står kvar som forslag', st[3] = 'forslag', st[3];
    return query select '6. Godkänd plan rörs inte', st[4] = 'godkand', st[4];
    return query select '7. Andra strandningen i samma projekt inom 7 dagar står kvar och loggas som upprepad',
      st[2] = 'forslag' and upp = 1, st[2] || '/' || upp;
    return query select '8. Planförslag med lång motivering sparas kortad, kortet behåller misslyckad',
      (select length(b.motivering) = 2000 from zeus_byggplaner b where b.id = pl[5])
        and (select a.status = 'misslyckad' from zeus_agarbeslut a where a.id = kort[1]),
      (select length(b.motivering)::text from zeus_byggplaner b where b.id = pl[5]);
    raise sqlstate 'Z0484' using message = 'Återställ självtest 484';
  exception when sqlstate 'Z0484' then null;
  end;
  return query select '9. Funktionerna saknar API-roll',
    not has_function_privilege('authenticated', 'public.zeus_plan_strandad_484()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_motivering_kort_484(text)', 'execute'),
    'ok';
end $prov484$;
revoke all on function public.zeus_selftest_plan_484() from public, anon, authenticated, service_role;
