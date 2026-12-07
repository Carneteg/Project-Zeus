-- Återställ 424: triggern och 424:s funktioner bort, och de nio ersatta funktionerna tillbaka till sina källor före 424
-- med exakt omvänd textersättning (md5 före -> efter i migrationens huvud): zeus_stopp_forsok_hinder_339,
-- zeus_nasta_plan_hinder, zeus_stoppvakt, zeus_selftest_flode_224, zeus_selftest_modellval_uppgift,
-- zeus_selftest_rokprov_inlamning_365 och vaktkedjans självtester zeus_selftest_rokprov_343, zeus_selftest_platstak_355,
-- zeus_selftest_stoppad_omplanering_367 och zeus_selftest_borttagning_407. Varje källa ska vara 424:s eller redan den
-- gamla, annars stoppar återställningen. Kan köras igen.
-- Bevaras som historik: ordrar som 424 stoppade (de står kvar som stoppade, och 367 planerar om dem som andra stoppade
-- delar), uppdrag som 424 avfärdade ur felkön, stoppvaktsärenden och frågor som 424 stängde, och händelserna
-- byggorder_tekniskt_stopp_424, felko_avfarda, tekniskt_stopp424_fel och migration_424_installerad. Utan 424:s
-- händelsehinder kan 339 göra sitt försök med en annan modellfamilj för en sådan del, som före 424.
do $hinder_ater424$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_nasta_plan_hinder(uuid)', $g1$  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id)) then
    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';
$g1$, $n1$  -- 424: en order som byggaren stoppade (byggorder_tekniskt_stopp_424) planeras om direkt i 367:s eget anrop, utan
  -- dygnsspärren, en gång per stopphändelse: när 367 har lagt omplaneringsuppdraget för ordern efter händelsen
  -- (stopp367_omplanering) gäller spärren igen. Ett nytt stopp kräver en ny order, alltså att ägaren godkänt en ny plan.
  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))
     and not (coalesce(current_setting('zeus.omplanering_367', true), '') = p_projekt::text
              and exists (select 1 from agent_events e
                            join zeus_byggorder o on o.id::text = e.data ->> 'order'
                           where e.event_type = 'byggorder_tekniskt_stopp_424' and o.project_id = p_projekt
                             and o.status = 'stoppad'
                             and o.id = any(coalesce(zeus_stopp_omplanera_ordrar_367(p_projekt), '{}'::uuid[]))
                             and not exists (select 1 from agent_events x where x.event_type = 'stopp367_omplanering'
                                               and x.data -> 'ordrar' ? o.id::text and x.id > e.id))) then
    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';
$n1$, 'e12dcd94d2f84d4fdb13c8cef348a8ec', '3d187ee74c1fbe2d0ff2c0ddff64fbd4'),
      ('public.zeus_stoppvakt()', $g2$  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
$g2$, $n2$  -- 424: byggarens stopp utan 419-krav som triggern inte hann hantera (ett fel i triggern) stoppas här, före 339:s och
  -- 367:s svep, så att delen planeras om i samma varv. Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_tekniskt_stopp_svep_424();
  exception when others then
    insert into agent_events (event_type, data) values ('tekniskt_stopp424_fel', jsonb_build_object('del', 'stoppvakt', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
$n2$, 'cd973731b8a5c8764e331cbdbd6d86c9', '492b9bacf373aa68572c578bcef9072b'))
      x(fn, gammal, ny, efter, fore) loop
    v := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(v) not in (r.efter, r.fore) then
      raise exception '424 återställning: oväntad källa för % (md5 %); ingenting ändrat', r.fn, md5(v);
    end if;
    if md5(v) = r.efter then
      execute replace(v, r.ny, r.gammal);
    end if;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception '424 återställning: oväntad % efter återställning (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $hinder_ater424$;

-- Vaktkedjan: varje ny md5 tillbaka till den gamla i 343:s, 355:s, 367:s och 407:s självtester.
do $vakt_ater424$
declare
  r record;
  p record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_selftest_rokprov_343()', '72cb5860ebe3c187bb8b777443a454f5', 'b2f974fb91ed95bdbf7235b6039c2756'),
      ('public.zeus_selftest_platstak_355()', '6ee4e2baddc4dcc7a425d0b94139f40d', '42a0890641bf131fe8c44dc256a8213f'),
      ('public.zeus_selftest_stoppad_omplanering_367()', 'e4186ae216070cc06242686f42309530', 'e445ad5cccfae1d81d1728d44c04a505'),
      ('public.zeus_selftest_borttagning_407()', 'eb6786d316fc6883aed4fbbb92d06607', '792c52be14852f176c65d49c635d371d'))
      x(fn, efter, fore) loop
    v := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(v) not in (r.efter, r.fore) then
      raise exception '424 återställning: oväntad källa för % (md5 %); ingenting ändrat', r.fn, md5(v);
    end if;
    if md5(v) = r.efter then
      for p in select * from (values
          ('e12dcd94d2f84d4fdb13c8cef348a8ec', '3d187ee74c1fbe2d0ff2c0ddff64fbd4'), ('cd973731b8a5c8764e331cbdbd6d86c9', '492b9bacf373aa68572c578bcef9072b'),
          ('72cb5860ebe3c187bb8b777443a454f5', 'b2f974fb91ed95bdbf7235b6039c2756'), ('6ee4e2baddc4dcc7a425d0b94139f40d', '42a0890641bf131fe8c44dc256a8213f'),
          ('a430df336581ce807c173f3c318d1e70', 'c601626ac1d52d469d89fe53012044b4')) y(n, g) loop
        v := replace(v, p.n, p.g);
      end loop;
      execute v;
    end if;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception '424 återställning: oväntad % efter återställning (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $vakt_ater424$;

do $ater424$
declare
  f regprocedure := to_regprocedure('public.zeus_stopp_forsok_hinder_339(uuid)');
  v text;
  s_gammal constant text := $g$  if o.id is null or o.status <> 'stoppad' then
    return 'Ordern är inte stoppad.';
  end if;
$g$;
  s_ny constant text := $n$  if o.id is null or o.status <> 'stoppad' then
    return 'Ordern är inte stoppad.';
  end if;
  -- 424: byggaren stoppade för att ordern inte går att bygga som den står. En annan modell bygger samma order.
  if exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
               and e.data ->> 'order' = o.id::text) then
    return 'Ordern går inte att bygga som den står (byggarens stopp, 424); en annan modell bygger samma order, så delen planeras om.';
  end if;
$n$;
begin
  if f is null then
    raise exception '424 återställning: zeus_stopp_forsok_hinder_339 saknas; ingenting ändrat';
  end if;
  v := pg_get_functiondef(f);
  if md5(v) not in ('45c85692a9d54129cf3a670482708066', '019a06460a6580de97ca8f146cab06c6') then
    raise exception '424 återställning: oväntad källa för zeus_stopp_forsok_hinder_339 (md5 %); ingenting ändrat', md5(v);
  end if;
  if md5(v) = '45c85692a9d54129cf3a670482708066' then
    execute replace(v, s_ny, s_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '019a06460a6580de97ca8f146cab06c6' then
    raise exception '424 återställning: oväntad zeus_stopp_forsok_hinder_339 efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $ater424$;

do $flode_ater424$
declare
  f regprocedure := to_regprocedure('public.zeus_selftest_flode_224()');
  v text;
  s_gammal constant text := $g$    res := res || (case when not (select status = 'failed' and i_felko from agent_tasks where id = tk1)
                          or exists (select 1 from agent_events where task_id = tk1 and event_type = 'sjalv_omforsok')
                          or zeus_sjalv_fel(stopp) or zeus_modell_fel(stopp)
                        then 'stoppet kördes igen av Zeus själv eller lämnade felkön'
                        when not zeus_byggorder_vilar(o1) then 'stoppet räknades inte som vilande'
                        else 'ok' end);
$g$;
  s_ny constant text := $n$    -- 424: byggarens stopp utan 419-krav stoppar ordern och tar uppdraget ur felkön; delen planeras om (367).
    res := res || (case when exists (select 1 from agent_events where task_id = tk1 and event_type = 'sjalv_omforsok')
                          or zeus_sjalv_fel(stopp) or zeus_modell_fel(stopp)
                        then 'stoppet kördes igen av Zeus själv'
                        when not coalesce((select o.status = 'stoppad' and t.status = 'cancelled' and not t.i_felko
                                             from zeus_byggorder o join agent_tasks t on t.id = o.task_id where o.id = o1), false)
                          or not exists (select 1 from agent_events where task_id = tk1
                                           and event_type = 'byggorder_tekniskt_stopp_424')
                        then 'stoppet stoppade inte ordern för omplanering (424)'
                        else 'ok' end);
$n$;
  t_gammal constant text := $g$'vilande: byggarens stopp körs inte igen av Zeus och ordern vilar'$g$;
  t_ny constant text := $n$'vilande: byggarens stopp körs inte igen av Zeus; ordern stoppas för omplanering (424)'$n$;
begin
  if f is null then
    raise exception '424 återställning: zeus_selftest_flode_224 saknas; ingenting ändrat';
  end if;
  v := pg_get_functiondef(f);
  if md5(v) not in ('4cf0d513b4b615c442172ffee9cb4d80', '681006b0c981aa70e9f887d9a30d2126') then
    raise exception '424 återställning: oväntad källa för zeus_selftest_flode_224 (md5 %); ingenting ändrat', md5(v);
  end if;
  if md5(v) = '4cf0d513b4b615c442172ffee9cb4d80' then
    execute replace(replace(v, s_ny, s_gammal), t_ny, t_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '681006b0c981aa70e9f887d9a30d2126' then
    raise exception '424 återställning: oväntad zeus_selftest_flode_224 efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $flode_ater424$;

do $sjalvtest_ater424$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_selftest_modellval_uppgift()', $g1$    elsif not (select i_felko from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön';
$g1$, $n1$    elsif not (select i_felko or (status = 'cancelled'
                                  and exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'task_to_felko')
                                  and exists (select 1 from agent_events e where e.task_id = tk
                                                and e.event_type = 'byggorder_tekniskt_stopp_424'))
                 from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön och stoppades inte för omplanering (424)';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön (424: ordern stoppas för omplanering)';
$n1$, '41c45cd5fcd449af660028cdf9e9b305', '3ce5d50b65ffb5086c39889e66d02111'),
      ('public.zeus_selftest_rokprov_inlamning_365()', $g2$  akta constant text := 'Bygget stoppades: ordern går inte att bygga (självtest 365)';
$g2$, $n2$  akta constant text := 'Bygget stoppades: byggaren ändrade inga filer (självtest 365)';  -- 424: inte byggarens stopp
$n2$, '438cc695fcd8de1c22a4361de9ead706', 'a4ff07ceb06ca5fd27be578d02bf9201'))
      x(fn, gammal, ny, efter, fore) loop
    if to_regprocedure(r.fn) is null then
      raise exception '424 återställning: % saknas; ingenting ändrat', r.fn;
    end if;
    v := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(v) not in (r.efter, r.fore) then
      raise exception '424 återställning: oväntad källa för % (md5 %); ingenting ändrat', r.fn, md5(v);
    end if;
    if md5(v) = r.efter then
      execute replace(v, r.ny, r.gammal);
    end if;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception '424 återställning: oväntad % efter återställning (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $sjalvtest_ater424$;

drop trigger if exists zeus_z_felko_tekniskt_stopp_424 on public.agent_tasks;
drop function if exists public.zeus_selftest_tekniskt_stopp_424();
drop function if exists public.zeus_tekniskt_stopp_svep_424();
drop function if exists public.zeus_felko_tekniskt_stopp_424();
drop function if exists public.zeus_tekniskt_stopp_hantera_424(uuid, text);
drop function if exists public.zeus_tekniskt_stopp_kandidater_424();
drop function if exists public.zeus_tekniskt_stopp_skal_424(text);
drop function if exists public.zeus_tekniskt_stopp_ar_424(text);
