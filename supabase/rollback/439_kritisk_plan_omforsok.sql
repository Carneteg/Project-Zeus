-- Återställ 439: zeus_plan_omforsok_356 tillbaka till 409:s källa (exakt omvänd textändring), 400:s och 409:s
-- självtester tillbaka till sina md5-värden, och 439:s självtest bort.
-- Källan ska vara 439:s eller redan den gamla, annars stoppar återställningen. Kan köras igen. Ingen driftdata rörs.
-- Utan 439 väntar en [KRITISK] planering vars förslag nekades på en annan modellfamilj igen (356), som förut.
-- Ordning: återställ 439 före 409 (409:s återställning kräver 409:s md5 för zeus_plan_omforsok_356).
do $ater439$
declare
  k_bort constant text :=
       E'    when v_fam <> ''{}'' and v_fam <@ (select coalesce(array_agg(distinct r.provider), ''{}'') from zeus_routing r where r.klass = ''topp'')\n'
    || E'         and exists (select 1 from agent_tasks k where k.id = v_senaste and k.goal like ''[TEXTLÄGE] [BYGGPLAN '' || p_projekt || ''] [KLASS:skriva] [KRITISK]%'')\n'
    || E'         and (select count(*) from agent_tasks n where n.goal like v_mal\n'
    || E'                 and n.created_at > coalesce((select max(b.created_at) from zeus_byggplaner b where b.project_id = p_projekt), ''-infinity'')\n'
    || E'                 and zeus_plan_formatfel_356(n.id) and not zeus_plan_verifierarfel_400(n.id) and not zeus_plan_tekniskt_stopp_409(n.id)) = 1 then\n'
    || E'      null  -- 439: ett omtag efter ett nekat [KRITISK]-förslag; toppklassen (Opus först) väljs, inte Växelns fria val\n';
  f regprocedure;
  v_def text;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_planstopp_409()') is null then
    return;  -- kedjans bas utan 409: 439 ändrade inget här
  end if;
  f := 'public.zeus_plan_omforsok_356(uuid)'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, k_bort) > 0 then
    if (length(v_def) - length(replace(v_def, k_bort, ''))) / length(k_bort) <> 1 then
      raise exception 'återställning 439: 439:s insättning står mer än en gång i zeus_plan_omforsok_356. Ingenting ändrat.';
    end if;
    execute replace(v_def, k_bort, '');
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from 'aa78a356371fe2c50a39de2ef61488de' then
    raise exception 'återställning 439: zeus_plan_omforsok_356 har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;

  f := 'public.zeus_selftest_g0_kedja_400()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, '7891a90bd398668ae3f33db6e83d162a') > 0 then
    execute replace(v_def, '7891a90bd398668ae3f33db6e83d162a', 'aa78a356371fe2c50a39de2ef61488de');
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from 'b604d8a0f4eeadd46faddfe5462aa2dd' then
    raise exception 'återställning 439: zeus_selftest_g0_kedja_400 har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;

  f := 'public.zeus_selftest_planstopp_409()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, '7891a90bd398668ae3f33db6e83d162a') > 0 or strpos(v_def, 'ea21bce91da2ec8f073c28bfd8f77684') > 0 then
    execute replace(replace(v_def, '7891a90bd398668ae3f33db6e83d162a', 'aa78a356371fe2c50a39de2ef61488de'),
                    'ea21bce91da2ec8f073c28bfd8f77684', 'b604d8a0f4eeadd46faddfe5462aa2dd');
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from '79c7ce960fcf5ade9efe1063a5d47192' then
    raise exception 'återställning 439: zeus_selftest_planstopp_409 har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;
end $ater439$;
drop function if exists public.zeus_selftest_kritisk_omforsok_439();
