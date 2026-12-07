-- Återställ 424: triggern och 424:s funktioner bort, och de fyra ersatta funktionerna tillbaka till sina källor före 424
-- med exakt omvänd textersättning: zeus_stopp_forsok_hinder_339 (md5 019a06460a6580de97ca8f146cab06c6),
-- zeus_selftest_flode_224 (681006b0c981aa70e9f887d9a30d2126), zeus_selftest_modellval_uppgift
-- (3ce5d50b65ffb5086c39889e66d02111) och zeus_selftest_rokprov_inlamning_365 (a4ff07ceb06ca5fd27be578d02bf9201).
-- Varje källa ska vara 424:s (45c85692a9d54129cf3a670482708066, 4cf0d513b4b615c442172ffee9cb4d80,
-- 41c45cd5fcd449af660028cdf9e9b305, 438cc695fcd8de1c22a4361de9ead706) eller redan den gamla, annars stoppar
-- återställningen. Kan köras igen.
-- Bevaras som historik: ordrar som 424 stoppade (de står kvar som stoppade, och 367 planerar om dem som andra stoppade
-- delar), uppdrag som 424 avfärdade ur felkön, och händelserna byggorder_tekniskt_stopp_424, felko_avfarda,
-- tekniskt_stopp424_fel och migration_424_installerad. Utan 424:s händelsehinder kan 339 göra sitt försök med en annan
-- modellfamilj för en sådan del, som före 424.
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
