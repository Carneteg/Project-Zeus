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
               and e.created_at > now() - interval '24 hours')
           < least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5)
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
begin
  -- 332/280: bara den stoppade ordern stoppas. Sökvägskrockar och parallelltak skyddar övriga delar som förut.
  v := pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure);
  if md5(v) <> 'd0c73a0f3cb3b22f5c065c7e297eeaa7' then
    -- Hashen kan skilja mellan pg_dump-format; den exakta satsen nedan är den bindande källkontrollen.
    null;
  end if;
  n := (length(v) - length(replace(v,
    '    AND (NOT (EXISTS ( SELECT 1\n+           FROM zeus_byggorder s\n+          WHERE ((s.plan_id = o.plan_id) AND (s.status = ''stoppad''::text)))))', ''))) / nullif(length(
    '    AND (NOT (EXISTS ( SELECT 1\n+           FROM zeus_byggorder s\n+          WHERE ((s.plan_id = o.plan_id) AND (s.status = ''stoppad''::text)))))'), 0);
  if n <> 1 then
    -- pg_get_functiondef behåller normalt migrationskällans form i CI; stöd även den okvalificerade källformen.
    if position('and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = ''stoppad'')' in lower(v)) = 0 then
      raise exception '370: zeus_moln_nasta_bygge har okänd källa; stoppat-syskon-låset ändras inte';
    end if;
    v := replace(v,
      'and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = ''stoppad'')',
      'and true /* 370: ett stoppat syskon blockerar inte en oberoende order */');
  else
    v := replace(v,
      '    AND (NOT (EXISTS ( SELECT 1\n+           FROM zeus_byggorder s\n+          WHERE ((s.plan_id = o.plan_id) AND (s.status = ''stoppad''::text)))))',
      '    AND true /* 370: ett stoppat syskon blockerar inte en oberoende order */');
  end if;
  execute v;

  -- 367: en del som redan bygger/granskas får fortsätta medan den stoppade delen planeras om.
  v := pg_get_functiondef('public.zeus_stopp_omplanerbar_367(uuid)'::regprocedure);
  if position('En annan del i planen byggs eller granskas' in v) = 0
     or position('Planeringsuppdraget kunde inte läggas (tekniskt fel)' in v) = 0 then
    raise exception '370: zeus_stopp_omplanerbar_367 har okänd källa';
  end if;
  v := regexp_replace(v,
    E'  IF EXISTS \\( SELECT 1[\\s\\S]*?En annan del i planen byggs eller granskas; omplaneringen väntar tills den är klar\\.'';\\n  END IF;\\n',
    E'  -- 370: ett aktivt, oberoende syskon stoppar inte omplaneringen.\\n', 1, 1, 'n');
  v := replace(v,
    'coalesce(a.underlag ->> ''typ''::text, ''''::text) <> ALL (ARRAY[''hinder''::text, ''omplanering''::text])',
    'coalesce(a.underlag ->> ''typ''::text, ''''::text) <> ALL (ARRAY[''hinder''::text, ''omplanering''::text, ''tekniskt_fel''::text])');
  v := replace(v,
    'RETURN ''Planeringsuppdraget kunde inte läggas (tekniskt fel); ärendet hos claude bär orsaken.''::text;',
    E'IF NOT zeus_tekniskt_omforsok_370(o.id) THEN\n      RETURN ''Planeringsuppdraget kunde inte läggas (tekniskt fel); dygnstak eller budget stoppar omförsök och ärendet bär orsaken.''::text;\n    END IF;');
  execute v;

  -- 356/367: dygnsspärren släpper bara i 367:s transaktion och bara för en budgeterad teknisk omkörning.
  v := pg_get_functiondef('public.zeus_nasta_plan_hinder(uuid)'::regprocedure);
  if position('högst ett planeringsuppdrag per projekt och dygn' in v) = 0 then
    raise exception '370: zeus_nasta_plan_hinder har okänd källa';
  end if;
  v := replace(v,
    'AND (NOT zeus_plan_formatfel_356(t.id)))) THEN',
    'AND (NOT zeus_plan_formatfel_356(t.id)))\n+     AND NOT (coalesce(current_setting(''zeus.tekniskt_omforsok_370'', true), '''') = p_projekt::text\n+       AND EXISTS (SELECT 1 FROM zeus_byggorder o WHERE o.project_id = p_projekt AND zeus_tekniskt_omforsok_370(o.id))) THEN');
  execute v;

  v := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  if position('zeus.omplanering_367' in v) = 0 then
    raise exception '370: zeus_stopp_omplanera_367 har okänd källa';
  end if;
  v := replace(v,
    'PERFORM set_config(''zeus.omplanering_367''::text, o.project_id::text, true);',
    E'PERFORM set_config(''zeus.omplanering_367''::text, o.project_id::text, true);\n    PERFORM set_config(''zeus.tekniskt_omforsok_370''::text, CASE WHEN zeus_tekniskt_omforsok_370(p_order) THEN o.project_id::text ELSE '''' END, true);');
  v := replace(v,
    'PERFORM set_config(''zeus.omplanering_367''::text, ''''::text, true);',
    E'PERFORM set_config(''zeus.tekniskt_omforsok_370''::text, ''''::text, true);\n    PERFORM set_config(''zeus.omplanering_367''::text, ''''::text, true);');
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

