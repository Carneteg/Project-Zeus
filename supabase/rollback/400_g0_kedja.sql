-- Återställning av 400 (G0-kedjan). Ger 376:s, 356:s, 370:s, 388:s, 252:s och 332:s självtests och 227/250:s källor ordagrant
-- och tar bort 400:s funktioner, triggrar och pg_cron-jobb. Kvitton, webbläsarprov, ärenden, ägarfrågor och
-- budgethöjningar bevaras (ett kvitto med 400:s fakta bedöms som i 376: minst ett pris; en höjning i 133:s tabell står
-- kvar som ägarens beslut). Går att köra två gånger.
do $ater400$
declare
  fore text;
  efter text;
begin
  -- Kontroll: varje källa är 400:s eller redan den gamla; annars ändras ingenting.
  if md5(pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure)) not in ('ac95395d5ebd60121e4cf078e0b174e0', '350b477923b97dd789dc1d9e5b7b7f9b') then
    raise exception '400 återställning: oväntad källa för public.zeus_projekt_leveranskvitto_bedom(uuid); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) not in ('2c54584a06859209526e56fe1aa4f5ed', '506446cf6c4489d2fe4da3da5fd7a9e5') then
    raise exception '400 återställning: oväntad källa för public.zeus_byggplan_planera(); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) not in ('b58d65364e8d19f65960bb5f80698e3f', '0597fd89dfcf76e04550b84a147108d2') then
    raise exception '400 återställning: oväntad källa för public.zeus_plan_formatfel_356(uuid); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure)) not in ('0530a48b2a83a0a4dffb9762ceb924f3', '975fe98559d0707167b5cf18a92db6ec') then
    raise exception '400 återställning: oväntad källa för public.zeus_plan_omforsok_356(uuid); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure)) not in ('0d7d48fa129d2c6b98997deb57281a19', 'cc024fda5271b81be9742311bb2795cc') then
    raise exception '400 återställning: oväntad källa för public.zeus_byggplan_fran_beslutsko(); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_verkstall_plan_370()'::regprocedure)) not in ('c686dd0678ce38bc2980ae05c15e5ad3', 'b9d1fe052e69ef9d3942dac92ee3b886') then
    raise exception '400 återställning: oväntad källa för public.zeus_verkstall_plan_370(); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_byggorder_vantar(uuid)'::regprocedure)) not in ('0c53f802ac9402d8da704bd6621e5dbb', '6a8f539de1c65d9c7e633fe045ddf2e5') then
    raise exception '400 återställning: oväntad källa för public.zeus_byggorder_vantar(uuid); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_moln_begar_bygge_intern()'::regprocedure)) not in ('709ced2c7063f9fb1262b4a81cbc9a4a', '75e60203e61a6d814e42cb84bd79c05d') then
    raise exception '400 återställning: oväntad källa för public.zeus_moln_begar_bygge_intern(); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_projektbygge_klar_388(uuid)'::regprocedure)) not in ('2e7112ba3502a3bf79ec82388b6ea145', 'd0af9e1ade32cbb191e857372cf0f104') then
    raise exception '400 återställning: oväntad källa för public.zeus_projektbygge_klar_388(uuid); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_selftest_kort_startunderlag_332()'::regprocedure)) not in ('95f142edb86b6b7ee2e2fdde4c3df4e6', 'fc8e28f728be9e59e41c8c27d99e9af1') then
    raise exception '400 återställning: oväntad källa för public.zeus_selftest_kort_startunderlag_332(); ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_selftest_inga_smatak_252()'::regprocedure)) not in ('7dfc66dd10c8fd39b84b1753fb67aadd', '6f0ff1c4c1f6e6c975ac292eba3fa763') then
    raise exception '400 återställning: oväntad källa för public.zeus_selftest_inga_smatak_252(); ingenting ändrat';
  end if;
  fore := pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure);
  if md5(fore) <> '350b477923b97dd789dc1d9e5b7b7f9b' then
    efter := fore;
    efter := replace(efter, $n$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or not coalesce((zeus_leveranskvitto_innehall_400(k.webblasarprov) ->> 'ok')::boolean, false) then  -- 400$n$, $g$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1 then$g$);
    if md5(efter) <> '350b477923b97dd789dc1d9e5b7b7f9b' then raise exception '400 återställning: public.zeus_projekt_leveranskvitto_bedom(uuid) blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure);
  if md5(fore) <> '506446cf6c4489d2fe4da3da5fd7a9e5' then
    efter := fore;
    efter := replace(efter, $n$   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     -- 400: ett nytt projekt utan förståelserad, byggplan och projektbygge väntar på att baslinjen beställs.
     and not (p.created_at > now() - interval '1 hour'
              and not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p.id)
              and not exists (select 1 from zeus_byggplaner b0 where b0.project_id = p.id)
              and not exists (select 1 from zeus_projektbyggen pb where pb.project_id = p.id))$n$, $g$   where p.status = 'aktiv' and m.budget_bygge_sek > 0$g$);
    if md5(efter) <> '506446cf6c4489d2fe4da3da5fd7a9e5' then raise exception '400 återställning: public.zeus_byggplan_planera() blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure);
  if md5(fore) <> '975fe98559d0707167b5cf18a92db6ec' then
    efter := fore;
    efter := replace(efter, $n$    from agent_tasks t
    join lateral (select v.provider from zeus_vaxel_log v where v.task_id = t.id and v.status in ('klar', 'fel')  -- 400
                  union select e.data -> 'selected' ->> 'provider' from agent_events e
                   where e.task_id = t.id and e.event_type = 'modellval' and e.data -> 'selected' ->> 'provider' is not null) l on true$n$, $g$    from agent_tasks t join zeus_vaxel_log l on l.task_id = t.id and l.status = 'klar'$g$);
    efter := replace(efter, $n$
     and zeus_plan_formatfel_356(t.id) and not zeus_plan_verifierarfel_400(t.id);  -- 400$n$, $g$
     and zeus_plan_formatfel_356(t.id);$g$);
    efter := replace(efter, $n$when not v_belagt and exists (  -- 400: något nekat försök i fönstret är inte en verifierarkrasch
      select 1 from agent_tasks t where t.goal like v_mal and (t.id = v_senaste or t.created_at > now() - interval '24 hours')
         and zeus_plan_formatfel_356(t.id) and not zeus_plan_verifierarfel_400(t.id)) then$n$, $g$when not v_belagt then$g$);
    if md5(efter) <> '975fe98559d0707167b5cf18a92db6ec' then raise exception '400 återställning: public.zeus_plan_omforsok_356(uuid) blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure);
  if md5(fore) <> 'cc024fda5271b81be9742311bb2795cc' then
    efter := fore;
    efter := replace(efter, $n$  exception when sqlstate 'P0400' then  -- 400: projektets byggbudget räcker inte
    update zeus_agarbeslut set resultat = left('400: väntar på budgeten. ' || sqlerrm, 2000) where id = new.id;
    perform zeus_budgetfraga_400(pl.project_id, pl.id, zeus_plan_budgetbrist_400(pl.id));
  when sqlstate 'P0370' then$n$, $g$  exception when sqlstate 'P0370' then$g$);
    if md5(efter) <> 'cc024fda5271b81be9742311bb2795cc' then raise exception '400 återställning: public.zeus_byggplan_fran_beslutsko() blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_verkstall_plan_370()'::regprocedure);
  if md5(fore) <> 'b9d1fe052e69ef9d3942dac92ee3b886' then
    efter := fore;
    efter := replace(efter, $n$    exception
      when sqlstate 'P0370' then null;
      when sqlstate 'P0400' then  -- 400: projektets byggbudget räcker inte
        update zeus_agarbeslut set resultat = left('400: väntar på budgeten. ' || sqlerrm, 2000) where id = b.id;
        perform zeus_budgetfraga_400((select x.project_id from zeus_byggplaner x where x.id = b.byggplan_id),
                                     b.byggplan_id, zeus_plan_budgetbrist_400(b.byggplan_id));$n$, $g$    exception
      when sqlstate 'P0370' then null;$g$);
    if md5(efter) <> 'b9d1fe052e69ef9d3942dac92ee3b886' then raise exception '400 återställning: public.zeus_verkstall_plan_370() blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_byggorder_vantar(uuid)'::regprocedure);
  if md5(fore) <> '6a8f539de1c65d9c7e633fe045ddf2e5' then
    efter := fore;
    efter := replace(efter, $n$begin
  if zeus_order_budgetbrist_400(p_order) > 0 then  -- 400: projektets byggbudget räcker inte för ordern
    return true;
  end if;
  if zeus_byggorder_kallhinder(p_order) is not null then  -- 250$n$, $g$begin
  if zeus_byggorder_kallhinder(p_order) is not null then  -- 250$g$);
    if md5(efter) <> '6a8f539de1c65d9c7e633fe045ddf2e5' then raise exception '400 återställning: public.zeus_byggorder_vantar(uuid) blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_moln_begar_bygge_intern()'::regprocedure);
  if md5(fore) <> '75e60203e61a6d814e42cb84bd79c05d' then
    efter := fore;
    efter := replace(efter, $n$  perform zeus_budget_globalt_lasa();  -- 252
  if zeus_order_budgetbrist_400(o.id) > 0 then  -- 400: projektets byggbudget, prövad efter låset
    -- 400: en händelse per order och timme när starten nekas efter omprövningen.
    if not exists (select 1 from agent_events e where e.event_type = 'budget400_start_nekad'
                    and e.data ->> 'order_id' = o.id::text and e.created_at > now() - interval '1 hour') then
      insert into agent_events (event_type, data)
      values ('budget400_start_nekad', jsonb_build_object('project_id', o.project_id, 'order_id', o.id,
                                                          'del_nr', o.del_nr, 'brist_sek', zeus_order_budgetbrist_400(o.id),
                                                          'migration', '400'));
    end if;
    return null;
  end if;$n$, $g$  perform zeus_budget_globalt_lasa();  -- 252$g$);
    if md5(efter) <> '75e60203e61a6d814e42cb84bd79c05d' then raise exception '400 återställning: public.zeus_moln_begar_bygge_intern() blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_projektbygge_klar_388(uuid)'::regprocedure);
  if md5(fore) <> 'd0af9e1ade32cbb191e857372cf0f104' then
    efter := fore;
    efter := replace(efter, $n$ || pl.version || ' (388); sista merge-commit ' || v_sha || '.', 2000)) end$n$, $g$ || pl.version || ' (388); sista merge-commit ' || v_sha || '.', 2000))$g$);
    efter := replace(efter, $n$         sammanfattning = case when exists (  -- 400: generiskt prov ger klart med förbehåll
                                    select 1 from zeus_byggorder o4 join zeus_projekt_leveranskvitton q4 on q4.order_id = o4.id
                                     where o4.plan_id = pl.id and q4.status = 'klar'
                                       and coalesce((q4.webblasarprov ->> 'generiskt')::boolean, false))
                                then left('Klart med förbehåll (400): minst en del är prövad bara med det generiska provet; '
                                          || 'projektet saknar provbara kriterier. ' || coalesce(sammanfattning, ''), 2000)
                                else coalesce(sammanfattning, left('Leveranskvitton klara för alla ' || v_delar || ' delar i byggplan v'$n$, $g$         sammanfattning = coalesce(sammanfattning, left('Leveranskvitton klara för alla ' || v_delar || ' delar i byggplan v'$g$);
    if md5(efter) <> 'd0af9e1ade32cbb191e857372cf0f104' then raise exception '400 återställning: public.zeus_projektbygge_klar_388(uuid) blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_selftest_inga_smatak_252()'::regprocedure);
  if md5(fore) <> '6f0ff1c4c1f6e6c975ac292eba3fa763' then
    efter := fore;
    efter := replace(efter, $n$    perform set_config('zeus.smatak_prov', '', true);
    -- 400: projektets budget är planens tak (ägarbeslutet 2026-12-03); ägarens höjning med 40 kr före godkännandet.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into zeus_projekt_budgethojningar (project_id, belopp_sek, motivering)
    values (p, 40, 'Selftest 252 (400): ägarens höjning före godkännandet.');
    perform set_config('zeus.projekt_fn', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 252: en del, dyrare än mandatet.');$n$, $g$    perform set_config('zeus.smatak_prov', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 252: en del, dyrare än mandatet.');$g$);
    if md5(efter) <> '6f0ff1c4c1f6e6c975ac292eba3fa763' then raise exception '400 återställning: public.zeus_selftest_inga_smatak_252() blev inte den gamla'; end if;
    execute efter;
  end if;
  fore := pg_get_functiondef('public.zeus_selftest_kort_startunderlag_332()'::regprocedure);
  if md5(fore) <> 'fc8e28f728be9e59e41c8c27d99e9af1' then
    efter := fore;
    efter := replace(efter, $n$  perform set_config('zeus.projekt_fn','1',true);  -- 400: projektets budget är planens tak
  insert into zeus_projekt_budgethojningar(project_id,belopp_sek,motivering) values(p,1,'ZK332 (400): planens tak.');
  perform set_config('zeus.projekt_fn','',true);
  update zeus_byggplaner set status='godkand' where id=pl;$n$, $g$  update zeus_byggplaner set status='godkand' where id=pl;$g$);
    if md5(efter) <> 'fc8e28f728be9e59e41c8c27d99e9af1' then raise exception '400 återställning: public.zeus_selftest_kort_startunderlag_332() blev inte den gamla'; end if;
    execute efter;
  end if;
  execute $def$CREATE OR REPLACE FUNCTION public.zeus_plan_formatfel_356(p_task uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_task is not null
     and exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'byggplan_forslag_nekat')
     and exists (select 1 from zeus_vaxel_log l where l.task_id = p_task and l.status = 'klar')
     and not exists (select 1 from agent_events e where e.task_id = p_task and e.event_type = 'repo_lasning_vantar')
$function$$def$;
  if md5(pg_get_functiondef('public.zeus_plan_formatfel_356(uuid)'::regprocedure)) <> '0597fd89dfcf76e04550b84a147108d2' then
    raise exception '400 återställning: zeus_plan_formatfel_356 blev inte den gamla';
  end if;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-leveranskvitto-400') then
      perform cron.unschedule('zeus-leveranskvitto-400');
    end if;
    if exists (select 1 from cron.job where jobname = 'zeus-budget-400') then
      perform cron.unschedule('zeus-budget-400');
    end if;
  end if;
end $ater400$;

drop trigger if exists zeus_arende_projekt_400 on public.zeus_arende;
drop trigger if exists zeus_byggplaner_z_budget_400 on public.zeus_byggplaner;
drop trigger if exists zeus_budgetsvar_fore_400 on public.zeus_agarbeslut;
drop trigger if exists zeus_budgetsvar_400 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_g0_kedja_400();
drop function if exists public.zeus_arende_projekt_400();
drop function if exists public.zeus_budget_svep_400();
drop function if exists public.zeus_budgetsvar_400();
drop function if exists public.zeus_budgetsvar_fore_400();
drop function if exists public.zeus_projekt_restbrist_400(uuid);
drop function if exists public.zeus_budgetfraga_400(uuid,uuid,numeric);
drop function if exists public.zeus_byggplan_budget_guard_400();
drop function if exists public.zeus_order_budgetbrist_400(uuid);
drop function if exists public.zeus_plan_budgetbrist_400(uuid);
drop function if exists public.zeus_projekt_atagande_400(uuid);
drop function if exists public.zeus_budget_undantag_400(uuid);
drop function if exists public.zeus_projekt_budget_400(uuid);
drop function if exists public.zeus_plan_verifierarfel_400(uuid);
drop function if exists public.zeus_plan_tekniskt_fel_400(uuid);
drop function if exists public.zeus_leveranskvitto_svep_400();
drop function if exists public.zeus_projekt_leveranskvitto_arende_400(uuid);
drop function if exists public.zeus_leveranskvitto_arende_intern_400(uuid);
drop function if exists public.zeus_leveranskvitto_oppna_400(uuid);
drop function if exists public.zeus_leveranskvitto_ersatt_400(uuid);
drop function if exists public.zeus_projekt_innehallsprov_moln_400(uuid,text,jsonb);
drop function if exists public.zeus_provkrav_arende_400(uuid);
drop function if exists public.zeus_projekt_provkrav_moln_400(uuid);
drop function if exists public.zeus_leveranskvitto_innehall_400(jsonb);
drop function if exists public.zeus_order_provkrav_400(uuid);
drop function if exists public.zeus_webbprov_krav_400(text[]);
drop function if exists public.zeus_provkrav_texter_400(uuid);
drop function if exists public.zeus_provkrav_styrtext_400(text);
