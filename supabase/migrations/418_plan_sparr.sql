-- 418: ägaren kan spärra en godkänd byggplan och häva spärren (Pant, Tobias 2026-12-05 cirka 13:20 CET: "Dots väg:
-- spärra planen, smalare första leverans (Recommended)". Pant pausas inte; omtag av planen på 440 kr spärras, och Zeus
-- tar fram en smalare, verifierbar första leverans).
--
-- Läget i drift (läst med SELECT 2026-12-05, inget skrivet): Lokal pantinsamling (88e3febe) har plan be274edd v1,
-- status godkand, 440 kr, och en order bbc31134 (del 1, planerad, 80 kr, ingen task). Ordern hålls i dag bara av ett
-- källhinder (repo_olast). Det finns ingen ägarfunktion som stänger en godkänd plan: zeus_byggplan_avsla gäller bara
-- forslag, och check-villkoret på zeus_byggplaner.status har forslag, godkand, ersatt, avslagen och klar.
--
-- 418 gör, och inget annat:
--   1. Planstatusen sparrad (check-villkoret zeus_byggplaner_status_check får ett värde till). En spärrad plan är inte
--      godkand, så varje väg som väljer eller lägger ordrar ur en godkänd plan hoppar över den utan ändrad källa:
--        zeus_moln_nasta_bygge   (join pl.status = 'godkand')           molnets urval, via zeus_moln_begar_bygge_intern
--        zeus_byggorder_fyll_ko  (status = 'godkand')                    orderkön varje minut
--        zeus_byggorder_nasta    (status = 'godkand' for update)          nästa order, också 390/410:s bestall_byggorder
--        zeus_projekt_fore_plan  (b.status = 'godkand')                   237:s undantag för planen före baslinjen
--      och planeringen behandlar planen som avslutad: zeus_byggplan_planera och zeus_nasta_plan_hinder spärrar bara
--      för en plan i forslag eller godkand, så projektet kan få en ny, smalare plan (granskningens R2).
--   2. zeus_byggorder_starta får en vakt (granskningens R1): en order i en spärrad plan startar inte. Och
--      zeus_moln_bygge_start avbryter en körning som står som begard när planen har spärrats efter begäran, rent som
--      sina andra kontroller (status avbruten, orsak stoppad_fore_start:plan_sparrad, händelsen
--      moln_stoppad_fore_start), i stället för att vakten i starten kastar och lämnar körningen som begard (F2).
--      Den spärrade planens ordrar ändras inte. De står kvar som planerade och kan byggas igen när spärren hävs. När en
--      ny plan godkänns stoppar zeus_byggplan_godkann_intern projektets planerade ordrar som förut (utfall "Planen
--      ersattes av version N."), också den spärrade planens; den spärrade planen står kvar som sparrad tills ägaren
--      häver spärren eller 418 återställs: då blir den ersatt (F1, se 3).
--   3. Ägarfunktionerna zeus_byggplan_sparra(plan, orsak) och zeus_byggplan_hav_sparr(plan), bara ägaren (is_admin()),
--      execute för authenticated och service_role som zeus_byggplan_avsla. Spärren gäller bara en godkänd plan och är
--      idempotent; orsaken (3–500 tecken) sparas i händelsen byggplan_sparrad_418. Hävningen gäller bara en spärrad plan
--      utan senare version i projektet och utan annan plan i forslag eller godkand; planen blir godkand igen genom samma
--      triggrar som ett godkännande (400:s budgetvakt prövar budgeten, källsvepet körs) och händelsen
--      byggplan_sparr_havd_418 skrivs. Har projektet en senare version som godkänts (godkand, klar eller ersatt) blir
--      den spärrade planen i stället ersatt (händelsen byggplan_sparr_ersatt_418); den blir aldrig godkänd igen. Med
--      en senare version som bara är forslag eller avslagen, eller en annan aktuell plan, vägrar hävningen.
--      En order som redan byggs eller granskas stoppas inte; antalet redovisas i svaret.
-- Inte ändrat: zeus_byggplan_planera, zeus_nasta_plan_hinder, zeus_byggorder_nasta, zeus_byggorder_fyll_ko,
-- zeus_byggorder_vilar, zeus_moln_nasta_bygge, zeus_byggplan_godkann_intern, 390/410, Kommandobryggan (ingen knapp ännu:
-- ägaren anropar RPC:n), källhindret, kostnadstak, mandat och budget. Inga rader skrivs vid installationen.
--
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-05 och med den driftlika kedjan):
--   zeus_byggorder_starta(uuid,uuid)    d1086a11509e6359962df49545b30c12 -> 949cee94f13cce25e6a8dc758c59ae64
--   zeus_moln_bygge_start(uuid,bigint)  d0ac55676134deb05a7a6b7f552ec208 -> 8a813ae1d8cd4f7c0fb494b3e0b2d78e
-- Nya: zeus_byggplan_sparra(uuid,text), zeus_byggplan_hav_sparr(uuid) (security definer, execute för authenticated
-- och service_role) och zeus_selftest_plan_sparr_418() (5 delar, ingen API-roll). Ägare, ACL, security och search_path
-- för den ersatta är oförändrade. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Återställning: supabase/rollback/418_plan_sparr.sql (en spärrad plan med en senare godkänd version blir ersatt;
-- återställningen vägrar bara för en spärrad plan utan en sådan). Prov:
-- tests/db/plan_sparr_418.sh och .sql (slutprov 418 i tests/db/selftest.sh) och tests/test_migration_418.py.
-- Självtest: select * from zeus_selftest_plan_sparr_418();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll418$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_plan_sparr_418()') is not null then
    raise exception '418: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.is_admin()') is null or to_regclass('public.zeus_byggplaner') is null
     or to_regclass('public.zeus_byggorder') is null or to_regclass('public.agent_events') is null then
    raise exception '418 kräver is_admin, zeus_byggplaner, zeus_byggorder och agent_events. Ingenting ändrat.';
  end if;
  if (select pg_get_constraintdef(c.oid) from pg_constraint c
       where c.conrelid = 'public.zeus_byggplaner'::regclass and c.conname = 'zeus_byggplaner_status_check')
     is distinct from $c$CHECK ((status = ANY (ARRAY['forslag'::text, 'godkand'::text, 'ersatt'::text, 'avslagen'::text, 'klar'::text])))$c$ then
    raise exception '418: oväntat check-villkor för zeus_byggplaner.status. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_byggorder_starta(uuid,uuid)', 'd1086a11509e6359962df49545b30c12', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_moln_bygge_start(uuid,bigint)', 'd0ac55676134deb05a7a6b7f552ec208', '{postgres=X/postgres,service_role=X/postgres}'))
      x(fn, fore, acl) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '418: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from r.acl || '|postgres|true' then
      raise exception '418: oväntad ägare, ACL eller security för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values ('public.zeus_byggplan_sparra(uuid,text)'), ('public.zeus_byggplan_hav_sparr(uuid)')) x(fn) loop
    if to_regprocedure(r.fn) is not null then
      raise exception '418: % finns redan. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kontroll418$;

-- ================================================================ 1. planstatusen sparrad
alter table public.zeus_byggplaner drop constraint zeus_byggplaner_status_check;
alter table public.zeus_byggplaner add constraint zeus_byggplaner_status_check
  check (status = any (array['forslag'::text, 'godkand'::text, 'ersatt'::text, 'avslagen'::text, 'klar'::text, 'sparrad'::text]));

-- ================================================================ 2. vakten i starten
do $ersatt418$
declare
  f regprocedure;
  fore text;
  s_gammal constant text := $g$    raise exception 'zeus_spärr: bara Zeus startar en byggorder';
  end if;
$g$;
  s_ny constant text := $n$    raise exception 'zeus_spärr: bara Zeus startar en byggorder';
  end if;
  -- 418: en order i en plan som ägaren har spärrat startar inte.
  if exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id
              where o.id = p_order and pl.status = 'sparrad') then
    raise exception 'zeus_spärr: planen är spärrad av ägaren (418)';
  end if;
$n$;
begin
  f := 'public.zeus_byggorder_starta(uuid,uuid)'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '418: startens rollvakt finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
  if md5(pg_get_functiondef(f)) is distinct from '949cee94f13cce25e6a8dc758c59ae64' then
    raise exception '418: oväntad zeus_byggorder_starta efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $ersatt418$;

-- F2: en körning som begärdes före spärren avbryts rent vid starten, som molnets andra kontroller.
do $moln418$
declare
  f regprocedure;
  fore text;
  s_gammal constant text := $g$  -- 226: urvalet godkände ordern med den effektiva byggaren (zeus_byggorder_byggare). Går den inte längre att
$g$;
  s_ny constant text := $n$  -- 418: ägaren har spärrat planen sedan begäran: körningen avbryts innan något byggs.
  if k.status = 'begard' and o.status = 'planerad'
     and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'sparrad') then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:plan_sparrad'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'plan_sparrad'));
    return null;
  end if;
  -- 226: urvalet godkände ordern med den effektiva byggaren (zeus_byggorder_byggare). Går den inte längre att
$n$;
begin
  f := 'public.zeus_moln_bygge_start(uuid,bigint)'::regprocedure;
  fore := pg_get_functiondef(f);
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '418: molnstartens kontroll 226 finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
  if md5(pg_get_functiondef(f)) is distinct from '8a813ae1d8cd4f7c0fb494b3e0b2d78e' then
    raise exception '418: oväntad zeus_moln_bygge_start efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $moln418$;

-- ================================================================ 3. ägarfunktionerna
-- Spärra en godkänd plan. Idempotent: en redan spärrad plan ger samma svar utan ny händelse.
create function public.zeus_byggplan_sparra(p_plan uuid, p_orsak text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  pl zeus_byggplaner;
  v_orsak text := btrim(coalesce(p_orsak, ''));
  v_planerade int;
  v_pagar int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren spärrar en byggplan (418)';
  end if;
  if length(v_orsak) < 3 or length(v_orsak) > 500 then
    raise exception 'zeus_spärr: ange en orsak på 3–500 tecken (418)';
  end if;
  select * into pl from zeus_byggplaner where id = p_plan for update;
  if pl.id is null then
    raise exception 'zeus_spärr: byggplanen finns inte (418)';
  end if;
  if pl.status not in ('godkand', 'sparrad') then
    raise exception 'zeus_spärr: bara en godkänd plan kan spärras; planen är % (418)', pl.status;
  end if;
  select count(*) filter (where o.status = 'planerad'), count(*) filter (where o.status in ('byggs', 'granskas'))
    into v_planerade, v_pagar from zeus_byggorder o where o.plan_id = pl.id;
  if pl.status = 'godkand' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'sparrad' where id = pl.id and status = 'godkand';
    perform set_config('zeus.byggorder_fn', '', true);
    insert into agent_events (event_type, data)
    values ('byggplan_sparrad_418', jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'version', pl.version,
            'orsak', v_orsak, 'ordrar_planerade', v_planerade, 'ordrar_pagar', v_pagar));
  end if;
  return jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'status', 'sparrad',
                            'redan_sparrad', pl.status = 'sparrad', 'ordrar_planerade', v_planerade, 'ordrar_pagar', v_pagar,
                            'not', 'Ordrar som redan byggs eller granskas stoppas inte. Ångra med zeus_byggplan_hav_sparr.');
end $$;

-- Häv spärren: planen blir godkänd igen, om ingen senare eller annan aktuell plan finns i projektet. Har en senare
-- version godkänts blir planen ersatt i stället (F1).
create function public.zeus_byggplan_hav_sparr(p_plan uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  pl zeus_byggplaner;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren häver en spärr (418)';
  end if;
  -- 229:s ordning: budgetlåset för projektet före planens rad.
  perform zeus_byggorder_budget_las_projekt((select x.project_id from zeus_byggplaner x where x.id = p_plan));
  select * into pl from zeus_byggplaner where id = p_plan for update;
  if pl.id is null then
    raise exception 'zeus_spärr: byggplanen finns inte (418)';
  end if;
  if pl.status <> 'sparrad' then
    raise exception 'zeus_spärr: planen är inte spärrad; den är % (418)', pl.status;
  end if;
  -- F1: en senare version har godkänts. Den spärrade planen blir ersatt, som en godkänd plan när en ny godkänns.
  if exists (select 1 from zeus_byggplaner b where b.project_id = pl.project_id and b.id <> pl.id
               and b.version > pl.version and b.status in ('godkand', 'klar', 'ersatt')) then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt' where id = pl.id and status = 'sparrad';
    perform set_config('zeus.byggorder_fn', '', true);
    insert into agent_events (event_type, data)
    values ('byggplan_sparr_ersatt_418', jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'version', pl.version));
    return jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'status', 'ersatt');
  end if;
  if exists (select 1 from zeus_byggplaner b where b.project_id = pl.project_id and b.id <> pl.id
               and (b.version > pl.version or b.status in ('forslag', 'godkand'))) then
    raise exception 'zeus_spärr: projektet har en senare eller annan aktuell plan; spärren står kvar (418)';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggplaner set status = 'godkand' where id = pl.id and status = 'sparrad';
  perform set_config('zeus.byggorder_fn', '', true);
  insert into agent_events (event_type, data)
  values ('byggplan_sparr_havd_418', jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'version', pl.version));
  return jsonb_build_object('plan_id', pl.id, 'project_id', pl.project_id, 'status', 'godkand');
end $$;

-- ================================================================ självtestet (läser bara schemat; inga rader)
create function public.zeus_selftest_plan_sparr_418()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_ok boolean;
begin
  return query select '1. källor'::text,
    md5(pg_get_functiondef('public.zeus_byggorder_starta(uuid,uuid)'::regprocedure)) = '949cee94f13cce25e6a8dc758c59ae64'
    and md5(pg_get_functiondef('public.zeus_moln_bygge_start(uuid,bigint)'::regprocedure)) = '8a813ae1d8cd4f7c0fb494b3e0b2d78e',
    'starten och molnstarten har 418:s källa';
  return query select '2. planstatus'::text,
    (select pg_get_constraintdef(c.oid) from pg_constraint c
      where c.conrelid = 'public.zeus_byggplaner'::regclass and c.conname = 'zeus_byggplaner_status_check') like '%''sparrad''::text%',
    'check-villkoret har sparrad';
  return query select '3. rättigheter'::text,
    (select bool_and(coalesce(p.proacl::text, '') = '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'
                     and p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres'
                     and array_to_string(p.proconfig, ',') = 'search_path=public, pg_temp')
       from pg_proc p where p.oid in ('public.zeus_byggplan_sparra(uuid,text)'::regprocedure,
                                      'public.zeus_byggplan_hav_sparr(uuid)'::regprocedure))
    and (select coalesce(p.proacl::text, '') = '{postgres=X/postgres}' and p.prosecdef
           from pg_proc p where p.oid = 'public.zeus_selftest_plan_sparr_418()'::regprocedure),
    'ägarfunktionerna för authenticated och service_role, självtestet utan API-roll';
  begin
    perform zeus_byggplan_sparra('00000000-0000-0000-0000-000000000418'::uuid, 'självtest 418');
    v_ok := false;
  exception when others then
    v_ok := sqlerrm like 'zeus_spärr: bara ägaren%' or (public.is_admin() and sqlerrm like 'zeus_spärr: byggplanen finns inte%');
  end;
  return query select '4. ägarvakt'::text, v_ok, 'spärren kräver ägaren och skriver inget utan en plan';
  begin
    perform zeus_byggplan_hav_sparr('00000000-0000-0000-0000-000000000418'::uuid);
    v_ok := false;
  exception when others then
    v_ok := sqlerrm like 'zeus_spärr: bara ägaren%' or (public.is_admin() and sqlerrm like 'zeus_spärr: byggplanen finns inte%');
  end;
  return query select '5. hävning'::text, v_ok, 'hävningen kräver ägaren och en spärrad plan';
end $$;

do $ratt418$
begin
  revoke all on function public.zeus_byggplan_sparra(uuid, text) from public, anon, authenticated, service_role;
  revoke all on function public.zeus_byggplan_hav_sparr(uuid) from public, anon, authenticated, service_role;
  revoke all on function public.zeus_selftest_plan_sparr_418() from public, anon, authenticated, service_role;
  grant execute on function public.zeus_byggplan_sparra(uuid, text) to authenticated, service_role;
  grant execute on function public.zeus_byggplan_hav_sparr(uuid) to authenticated, service_role;
end $ratt418$;
