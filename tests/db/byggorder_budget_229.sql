-- 229: ägaren och Zeus höjer en byggorders budget, golv när ordern skapas. Självtestet ska ge 26 av 26 gröna och
-- rättigheterna stämma; sedan mutationsprov: tas en spärr, loggningen, återstarten, Zeus egen höjning eller golvet bort
-- ska rätt prov i zeus_selftest_byggorder_budget_229() bli rött. Varje mutation rullas tillbaka.
-- Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_byggorder_budget_229() loop
    n := n + 1;
    if not r.ok then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if n <> 26 then raise exception '229: väntade 26 prov, fick %: %', n, fel; end if;
  if fel <> '' then raise exception '229: självtest rött: %', fel; end if;
  if has_function_privilege('anon', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute')
     or has_function_privilege('anon', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
     or has_function_privilege('authenticated', 'zeus_byggorder_budget_zeus(uuid, numeric, text)', 'execute')
     or has_function_privilege('service_role', 'zeus_byggorder_hoj_budget(uuid, numeric, text)', 'execute') then
    raise exception '229: fel rättigheter på höjningens funktioner';
  end if;
  if (zeus_installning('bygge.order_budget_min_liten_sek') #>> '{}')::int <> 15
     or (zeus_installning('bygge.order_budget_min_stor_sek') #>> '{}')::int <> 50 then
    raise exception '229: golven är inte 15 och 50 kr';
  end if;
end $$;
rollback;

create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i %', p_fn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(left(test, 3), ',') into v_fall from zeus_selftest_byggorder_budget_229() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % fångades inte av %: röda fall %', p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'if not public.is_admin() then', 'if false then', '(a)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_hinder(uuid,numeric)',
  'if p_budget is null or p_budget <= o.budget_sek then', 'if p_budget is null then', '(b)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'if o.status not in (''planerad'', ''stoppad'') then', 'if false then', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'if t.status in (''claimed'', ''running'', ''waiting_approval'')', 'if false', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_hinder(uuid,numeric)',
  'if p_budget > 500 then', 'if false then', '(d)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_hinder(uuid,numeric)',
  'if v_extra > v_kvar then', 'if false then', '(d)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'if length(v_mot) not between 3 and 300 then', 'if false then', '(e)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_skriv(uuid,numeric,text,text,text,text)',
  '''byggorder_budget_hojd'',', '''byggorder_budget_x'',', '(f)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_skriv(uuid,numeric,text,text,text,text)',
  '(a.fragat_av = ''modellbudget''', '(false', '(f)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_skriv(uuid,numeric,text,text,text,text)',
  'update agent_tasks set budget_sek = budget_sek where id = o.task_id;', 'null;', '(g)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  '((t.status = ''failed'' and t.i_felko) or', '(false or', '(g)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'or (v_stoppad and t.status = ''cancelled'')', '', '(h)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)',
  'values (p_task, ''felko_kor_igen'',', 'values (p_task, ''felko_x'',', '(g)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'not zeus_byggorder_budgetstopp(o.id)', 'false', '(h)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'update zeus_byggorder set status = ''planerad'', uppdaterad_at = now(),', 'update zeus_byggorder set uppdaterad_at = now(),', '(h)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)',
  'values (''budget'', o.project_id', 'values (''prognos'', o.project_id', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_sjalvandring_angra(bigint)',
  'update zeus_byggorder set budget_sek = s.fran::numeric', 'update zeus_byggorder set budget_sek = budget_sek', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak', 'if false and zeus_modell_inom_tak', '(j)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_valj_auto(uuid)',
  'if v_min_prognos > v_kvar then', 'if false then', '(k)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_nasta(uuid)',
  'greatest(v_budget, v_golv))  -- 229', 'v_budget)  -- 229', '(l)');
rollback;
begin;
select pg_temp.mutera('zeus_byggdel_stor(jsonb)',
  'coalesce(p_del ->> ''klass'', '''') = ''koda-stor''', 'false', '(l)');
rollback;
-- Granskningen av #549: taken, rollerna, statusen, planen, körningen, ångra, triggern, provflaggan och golvet.
begin;
select pg_temp.mutera('zeus_byggorder_budget_hinder(uuid,numeric)',
  'if v_extra > v_tak then
    return ''höjningen ryms inte i växelns', 'if false then
    return ''höjningen ryms inte i växelns', '(d)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_hinder(uuid,numeric)',
  'if v_extra > v_tak then
    return ''höjningen ryms inte i Zeus', 'if false then
    return ''höjningen ryms inte i Zeus', '(d)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_hinder(uuid,numeric)',
  'v_extra := p_budget - case', 'v_extra := 0 - case', '(d)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_zeus(uuid,numeric,text)',
  'if zeus_request_role() not in (''service_role'', '''') then', 'if false then', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)',
  'elsif o.status not in (''planerad'', ''byggs'') then', 'elsif false then', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'or not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = ''godkand'')', 'or false', '(h)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in (''begard'', ''startad''))', '', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_sjalvandring_angra(bigint)', 'or o.budget_sek <> s.till::numeric', '', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_sjalvandring_angra(bigint)',
  'or exists (select 1 from agent_tasks t where t.id = o.task_id and t.status in (''claimed'', ''running'', ''waiting_approval''))', '', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_uppdrag_byggorder_budget()', '= new.id::text then', '<> ''x'' then', '(h)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'and coalesce(current_setting(''zeus.modellbudget_prov'', true), '''') <> ''1'' then
      v_hoj', 'then
      v_hoj', '(j)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_nasta(uuid)',
  'least(zeus_byggdel_budget_golv(d), zeus_byggplan_kvar(p_projekt), v_order_max, 500)',
  'least(zeus_byggdel_budget_golv(d), zeus_byggplan_kvar(p_projekt), 500)', '(l)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budgetstopp(uuid)',
  '(Budgeten räcker inte|budget_spärr: uppdraget har förbrukat|budget tog slut|Stoppad vid kostnadstak|ingen modell ryms)', '.', '(h)');
rollback;
-- 229 efter granskningen: felkön, svepet och låset.
begin;
select pg_temp.mutera('zeus_stoppvakt()', 'perform zeus_byggorder_budget_svep();', 'null;', '(n)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'when t.id is null or not (t.status = ''failed'' and coalesce(t.i_felko, false)) then', 'when false then', '(p)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'when not zeus_byggorder_budgetstopp(o.id) then', 'when false then', '(n)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'v_hinder := coalesce(zeus_byggorder_budget_sjalv_tak(o.id, true, p_via), zeus_byggorder_budget_hinder(o.id, p_budget));',
  'v_hinder := zeus_byggorder_budget_sjalv_tak(o.id, true, p_via);', '(n)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'values (''budget'', o.project_id', 'values (''prognos'', o.project_id', '(n)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_behov(uuid)', 'v_brist := m[1]::numeric - v_kvar;', 'v_brist := 0;', '(n)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_svep()', 'if zeus_byggorder_valj_auto(x.id) is not null then', 'if false then', '(o)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_zeus(uuid,numeric,text)', 'if v_felko or', 'if false and', '(p)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)', 'perform zeus_byggorder_budget_las(p_order);', 'null;', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)', 'perform zeus_byggorder_budget_las(p_order);', 'null;', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_las_projekt(uuid)', 'pg_advisory_xact_lock(', 'pg_advisory_xact_lock_shared(', '(q)');
rollback;
-- Andra granskningen av #549 (3d5c7e6): taket, svepets händelser, låset i förbedömningen, behovet och vakterna.
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv(uuid,numeric,text,text,jsonb)',
  'coalesce(zeus_byggorder_budget_sjalv_tak(o.id, false, p_via), ', 'coalesce(null, ', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'coalesce(zeus_byggorder_budget_sjalv_tak(o.id, true, p_via), ', 'coalesce(null, ', '(r)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)',
  'and coalesce((bevis ->> ''kor_igen'')::boolean, false) and skapad_at > now() - interval ''1 day''', 'and false', '(r)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)', 'and angrad_at > now() - interval ''1 day''', 'and false', '(i)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)', 'if not p_omstart then', 'if true then', '(r)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)',
  'and not exists (select 1 from zeus_forsok f where f.order_id = p_order and f.skapad_at >= s.skapad_at)',
  'and false and not exists (select 1 from zeus_forsok f where f.order_id = p_order and f.skapad_at >= s.skapad_at)', '(r)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_svep()',
  'and not exists (select 1 from agent_events m where m.event_type', 'and not exists (select 1 from agent_events m where false and m.event_type', '(r)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_modellval_saknas_logga(jsonb)', 'if not exists (select 1 from agent_events e', 'if true or not exists (select 1 from agent_events e', '(r)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_nasta(uuid)', 'perform zeus_byggorder_budget_las_projekt(p_projekt);', 'null;', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'perform zeus_byggorder_budget_las((select x.id', 'perform ((select x.id', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_behov(uuid)', '''uppdraget har förbrukat (', '''förbrukat (', '(u)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_behov(uuid)', 'v_brist := m[1]::numeric + m[3]::numeric - m[2]::numeric;', 'v_brist := 400;', '(u)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_behov(uuid)', 'return ceil(o.budget_sek * 1.5);', 'return 499;', '(u)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)',
  'and ((status = ''failed'' and i_felko) or (p_avfardat and status = ''cancelled''))', '', '(u)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_hoj_budget(uuid,numeric,text)',
  'if t.id is not null and zeus_projekt_pausar(o.project_id) then', 'if false then', '(s)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'when zeus_projekt_pausar(o.project_id) then ''projektet pausar''', 'when false then ''x''', '(s)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_svep()', 'and not zeus_projekt_pausar(o.project_id)
     order by o.created_at limit 20', '
     order by o.created_at limit 20', '(s)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'then ''ordern har en begärd eller startad körning''', 'and false then ''x''', '(t)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_felko(uuid,numeric,text,text,jsonb)',
  'when not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = ''godkand'') then ''planen är inte godkänd''',
  'when false then ''x''', '(t)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_svep()',
  'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then', 'if false then', '(n)');
rollback;
-- 229 på 227 (95e0865): väntan för budgetens skull löses med höjningen.
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if (v_vanta is not null or v_vanta_av) and coalesce(current_setting(''zeus.modellbudget_prov'', true), '''') <> ''1'' then',
  'if false then', '(v)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if (v_vanta is not null or v_vanta_av) and', 'if (v_vanta is not null) and', '(x)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_vanta_av := false;  -- 229', 'null;  -- 229', '(x)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)', '          v_vanta := null;
', '', '(v)');
rollback;
-- 227:s granskning (P3) och 229: urvalets väntan prövar orderns eget val mot budgeten och släpps när Zeus kan höja.
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  E'u,\n                                    zeus_byggorder_kvar_sek(p_order)) is null;',
  E'u,\n                                    null) is null;', '(y)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'if w is not null and coalesce(current_setting(''zeus.modellbudget_prov'', true), '''') <> ''1''',
  'if false and coalesce(current_setting(''zeus.modellbudget_prov'', true), '''') <> ''1''', '(y)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'and zeus_byggorder_budget_hinder(p_order,', 'and true or zeus_byggorder_budget_hinder(p_order,', '(y)');
rollback;
-- Uppföljning efter granskningen av 229: kedjans tak mellan två försök, låset i godkännandet och granskningen, och
-- månadstaket i urvalets väntan.
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)', 'if v_slag is not null and exists (', 'if false and exists (', '(z)');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_godkann_intern(uuid,text)',
  'perform zeus_byggorder_budget_las_projekt((select x.project_id from zeus_byggplaner x where x.id = p_plan));', 'null;', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_granskad(uuid,boolean,text)', 'perform zeus_byggorder_budget_las(p_order);', 'null;', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'and zeus_modell_inom_tak(w ->> ''provider'', w ->> ''model'', (w ->> ''prognos'')::numeric)', '', '(y)');
rollback;
-- Andra granskningen av #561: självbyggets merge och svar tar låset först, ett stoppat försök släpper inte taket, och
-- modellvalets gren i taket.
begin;
select pg_temp.mutera('zeus_sjalv_mergad(uuid,text)', 'perform zeus_byggorder_budget_las(p_order);  -- 229', 'null;  -- 229', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_sjalv_svar()', 'perform zeus_byggorder_budget_las(s.order_id);  -- 229', 'null;  -- 229', '(q)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)',
  'where f.order_id = p_order and f.resultat <> ''stoppad'');', 'where f.order_id = p_order);', '(z)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)',
  'v_slag text := case when p_via = ''modellval'' then ''modellval''', 'v_slag text := case when false then ''modellval''', '(z)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_budget_sjalv_tak(uuid,boolean,text)',
  'and case when x.bevis ->> ''via'' = ''modellval'' then ''modellval''', 'and case when false then ''modellval''', '(z)');
rollback;

