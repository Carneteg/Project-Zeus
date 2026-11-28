-- 370: tekniska omplaneringsfel provas om budgeterat; ett stoppat syskon fryser inte planen.
-- #1140, etapp 2 punkt 1. Endast exakta, källkontrollerade ändringar av 280/367.

create or replace function public.zeus_tekniskt_omforsok_370(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1
      from zeus_byggorder o
     where o.id = p_order and o.status = 'stoppad'
       and zeus_byggplan_kvar(o.project_id) >= greatest(o.budget_sek, 5)
       and (select count(*) from agent_events e
             where e.event_type = 'stopp367_fel'
               and e.data ->> 'order' = o.id::text
               and e.data ->> 'del' = 'lagg'
               and e.created_at > now() - interval '24 hours')
           between 1 and (least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5) - 1)
       and not exists (
         select 1 from agent_tasks t
          where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'
            and t.status in ('pending','claimed','running','waiting_approval'))
  )
$$;
revoke all on function public.zeus_tekniskt_omforsok_370(uuid) from public, anon, authenticated, service_role;

do $migration370$
declare
  v text;
  n integer;
  original text;
begin
  -- 332/280: bara den stoppade ordern stoppas. Sökvägskrockar och parallelltak skyddar övriga delar som förut.
  v := pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure);
  n := (length(v) - length(replace(v,
    E'    AND (NOT (EXISTS ( SELECT 1\n           FROM zeus_byggorder s\n          WHERE ((s.plan_id = o.plan_id) AND (s.status = ''stoppad''::text)))))', ''))) / nullif(length(
    E'    AND (NOT (EXISTS ( SELECT 1\n           FROM zeus_byggorder s\n          WHERE ((s.plan_id = o.plan_id) AND (s.status = ''stoppad''::text)))))'), 0);
  if n <> 1 then
    -- pg_get_functiondef behåller normalt migrationskällans form i CI; stöd även den okvalificerade källformen.
    if position('and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = ''stoppad'')' in v) = 0 then
      raise exception '370: zeus_moln_nasta_bygge har okänd källa; stoppat-syskon-låset ändras inte';
    end if;
    v := replace(v,
      'and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = ''stoppad'')',
      'and true /* 370: ett stoppat syskon blockerar inte en oberoende order */');
  else
    v := replace(v,
      E'    AND (NOT (EXISTS ( SELECT 1\n           FROM zeus_byggorder s\n          WHERE ((s.plan_id = o.plan_id) AND (s.status = ''stoppad''::text)))))',
      '    AND true /* 370: ett stoppat syskon blockerar inte en oberoende order */');
  end if;
  execute v;

  -- 367: en del som redan bygger/granskas får fortsätta medan den stoppade delen planeras om.
  v := pg_get_functiondef('public.zeus_stopp_omplanerbar_367(uuid)'::regprocedure);
  original := $anchor$  if exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.status in ('byggs', 'granskas')) then
    return 'En annan del i planen byggs eller granskas; omplaneringen väntar tills den är klar.';
  end if;
$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$$anchor$);
  original := $anchor$coalesce(a.underlag ->> 'typ', '') not in ('hinder', 'omplanering')$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$coalesce(a.underlag ->> 'typ', '') not in ('hinder', 'omplanering', 'tekniskt_fel')$anchor$);
  original := $anchor$>= 2 then
    return 'Planeringsuppdraget kunde inte läggas (tekniskt fel); ärendet hos claude bär orsaken.';$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$>= 1 and not zeus_tekniskt_omforsok_370(o.id) then
    return 'Planeringsuppdraget kunde inte läggas (tekniskt fel); ärendet hos claude bär orsaken.';$anchor$);
  execute v;

  -- 356/367: dygnsspärren släpper bara i 367:s transaktion och bara för en budgeterad teknisk omkörning.
  v := pg_get_functiondef('public.zeus_nasta_plan_hinder(uuid)'::regprocedure);
  original := $anchor$and not zeus_plan_formatfel_356(t.id)) then$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$and not zeus_plan_formatfel_356(t.id))
     and not (coalesce(current_setting('zeus.tekniskt_omforsok_370', true), '') = p_projekt::text
       and exists (select 1 from zeus_byggorder o where o.project_id = p_projekt and zeus_tekniskt_omforsok_370(o.id))) then$anchor$);
  execute v;

  v := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  original := $anchor$perform set_config('zeus.omplanering_367', o.project_id::text, true);$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$perform set_config('zeus.omplanering_367', o.project_id::text, true);
    perform set_config('zeus.tekniskt_omforsok_370', case when zeus_tekniskt_omforsok_370(p_order) then o.project_id::text else '' end, true);$anchor$);
  original := $anchor$perform set_config('zeus.omplanering_367', '', true);$anchor$;
  if length(v) - length(replace(v, original, '')) <> length(original) then
    raise exception '370: funktionen har okänd källa';
  end if;
  v := replace(v, original, $anchor$perform set_config('zeus.tekniskt_omforsok_370', '', true);
    perform set_config('zeus.omplanering_367', '', true);$anchor$);
  execute v;
end
$migration370$;

create or replace function public.zeus_selftest_omplanering_utan_syskonlas_370()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare v text;
begin
  v := pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure);
  test := 'stoppat syskon är inte ett planlås'; ok := position('s.status = ''stoppad''' in v) = 0; detalj := null; return next;
  v := pg_get_functiondef('public.zeus_stopp_omplanerbar_367(uuid)'::regprocedure);
  test := 'aktivt syskon fryser inte omplaneringen'; ok := position('En annan del i planen byggs eller granskas' in v) = 0; detalj := null; return next;
  v := pg_get_functiondef('public.zeus_nasta_plan_hinder(uuid)'::regprocedure);
  test := 'tekniskt omförsök är avgränsat till 367-transaktionen'; ok := position('zeus.tekniskt_omforsok_370' in v) > 0; detalj := null; return next;
  test := 'omförsöket har budget- och dygnstak';
  ok := position('zeus_byggplan_kvar' in pg_get_functiondef('public.zeus_tekniskt_omforsok_370(uuid)'::regprocedure)) > 0
    and position('24 hours' in pg_get_functiondef('public.zeus_tekniskt_omforsok_370(uuid)'::regprocedure)) > 0;
  detalj := null; return next;
end $$;
revoke all on function public.zeus_selftest_omplanering_utan_syskonlas_370() from public, anon, authenticated, service_role;
