-- 252: inga småtak (Tobias 2026-11-06). Självtestet zeus_selftest_inga_smatak_252 ska vara grönt i alla elva delar och
-- inte lämna något efter sig. Mutationsproven sätter tillbaka ett småtak (orderns, planens, körningens, uppdragets,
-- arbetsytans, växelns, molnets eller modellens), tar bort omstarten utan höjning eller att budgetfrågan blir inaktuell,
-- eller tar bort det som ska stå kvar (det gemensamma månadstaket, loop-skyddet, nödstoppet, takt-larmet och
-- rättigheterna); varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen
-- transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.id::text || x.kostnad_sek || x.skapad_at, '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from zeus_vaxel_log), '')
          || coalesce((select string_agg(x.id::text || x.budget_sek || x.status, '|' order by x.id) from zeus_byggorder x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into fore;
  for r in select * from zeus_selftest_inga_smatak_252() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select string_agg(x.id::text || x.kostnad_sek || x.skapad_at, '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from zeus_vaxel_log), '')
          || coalesce((select string_agg(x.id::text || x.budget_sek || x.status, '|' order by x.id) from zeus_byggorder x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into efter;
  if fel <> '' then raise exception '252: självtestet är rött: %', fel; end if;
  if n <> 11 then raise exception '252: självtestet gav % rader, väntade 11', n; end if;
  if fore <> efter then raise exception '252: självtestet lämnade försök, händelser, frågor, anrop, ordrar eller inställningar efter sig'; end if;
  if coalesce(current_setting('zeus.smatak_prov', true), '') <> '' then raise exception '252: provflaggan står kvar efter självtestet'; end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_inga_smatak_252() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '252: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera252(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Planens och cellens återstod som förut (mandatets byggbudget är ett tak): prov 1 rött.
begin;
select pg_temp.mutera252('zeus_byggplan_kvar(uuid)', 'case when not zeus_smatak_prov() then zeus_obegransad_sek()',
                         'case when false then zeus_obegransad_sek()', array[1], 'planens tak');
rollback;
-- B. Orderns återstod som förut: prov 3 rött.
begin;
select pg_temp.mutera252('zeus_byggorder_kvar_sek(uuid)', 'case when not zeus_smatak_prov() then zeus_obegransad_sek()',
                         'case when false then zeus_obegransad_sek()', array[3], 'orderns tak');
rollback;
-- C. Taket per körning som i 245: prov 3 rött.
begin;
select pg_temp.mutera252('zeus_forsok_tak(numeric,numeric,uuid,text,text,text)', 'select case when not zeus_smatak_prov()',
                         'select case when false', array[3], 'taket per körning');
rollback;
-- D. Arbetsytans månadsbudget stoppar: prov 2 rött.
begin;
select pg_temp.mutera252('zeus_vaxel_reserve_guard()', E'if zeus_smatak_prov() then\n    if ws.monthly_budget_sek <= 0 then',
                         E'if true then\n    if ws.monthly_budget_sek <= 0 then', array[2], 'arbetsytans budget');
rollback;
-- E. Uppdragets budget stoppar: prov 2 rött.
begin;
select pg_temp.mutera252('zeus_vaxel_reserve_guard()', 'if new.task_id is not null and zeus_smatak_prov() then',
                         'if new.task_id is not null then', array[2], 'uppdragets budget');
rollback;
-- F. Växelns månadstak stoppar: prov 2 rött.
begin;
select pg_temp.mutera252('zeus_vaxel_z_modelbudget_guard()', 'if not zeus_smatak_prov() then return new; end if;',
                         '', array[2], 'växelns månadstak');
rollback;
-- G. Modellens månadstak och orderns återstod i modellvalet: prov 4 rött.
begin;
select pg_temp.mutera252('zeus_modell_ryms(text,text,text,numeric)', 'select not zeus_smatak_prov()', 'select false',
                         array[4], 'modellen ryms inte');
rollback;
-- H. Utan omstarten i svepet ligger ordern kvar i felkön: prov 5 rött.
begin;
select pg_temp.mutera252('zeus_byggorder_budget_svep()', E'if not zeus_smatak_prov() then\n    for x in',
                         E'if false then\n    for x in', array[5], 'ingen omstart');
rollback;
-- I. Omstarten med 229:s höjning: prov 5 rött (budgeten höjs).
begin;
select pg_temp.mutera252('zeus_byggorder_budget_svep()', 'where zeus_smatak_prov()  -- 252: 229:s höjning bara i prov', 'where true',
                         array[5], 'höjningen kvar');
rollback;
-- J. Budgetfrågan blir inte inaktuell: prov 5 rött.
begin;
select pg_temp.mutera252('zeus_inga_smatak_kor_igen(uuid)', 'where a.status = ''vantar'' and position(o.id::text',
                         'where false and a.status = ''vantar'' and position(o.id::text', array[5], 'frågan står kvar');
rollback;
-- K. Utan det gemensamma månadstaket i växeln: prov 6 rött.
begin;
select pg_temp.mutera252('zeus_vaxel_reserve_guard()', E'perform zeus_budget_globalt_prova(new.kostnad_sek);\n',
                         E'\n', array[6], 'växeln utan månadstak');
rollback;
-- L. Molnet utan det gemensamma månadstaket: prov 6 rött.
begin;
select pg_temp.mutera252('zeus_moln_manadstak_nat(numeric,numeric,uuid)',
                         'else zeus_budget_global_total()', 'else 0 * zeus_budget_global_total()', array[6], 'molnet utan månadstak');
rollback;
-- L2. Det gemensamma taket utan molnets kostnad (anropet släpps igenom fast molnet har förbrukat): prov 6 rött.
begin;
select pg_temp.mutera252('zeus_budget_global_total()', ' + zeus_moln_manad_kostnad()', '', array[6], 'taket utan molnet');
rollback;
-- L3. En startad körning räknas inte med sitt värsta fall: prov 6 rött.
begin;
select pg_temp.mutera252('zeus_moln_manad_kostnad()', 'then greatest(coalesce(k.kostnad_sek, 0),', 'then least(coalesce(k.kostnad_sek, 0),',
                         array[6], 'startad körning utan värsta fall');
rollback;
-- M. Molnets byggkörning utan hindret för månadstaket: prov 6 rött.
begin;
select pg_temp.mutera252('zeus_moln_bygghinder(uuid)', 'if zeus_moln_manadstak_nat(v_manad, (v_aktiva + 1) * zeus_moln_timeout_min() * v_ore / 100, p_egen) then',
                         'if false then', array[6], 'molnets byggkörning utan månadstak');
rollback;
-- M2. Den egna körningen räknas två gånger när den startas (granskning av #590, P2): prov 10 rött.
begin;
select pg_temp.mutera252('zeus_moln_manadstak_nat(numeric,numeric,uuid)', 'where k.id = p_egen and k.status in (''begard'', ''startad''))',
                         'where false)', array[10], 'egna körningen två gånger');
rollback;
-- M3. Molnets hinder prövar utan den egna körningen: prov 10 rött.
begin;
select pg_temp.mutera252('zeus_moln_hinder(uuid)', 'v_ore / 100, p_egen) then  -- 252', 'v_ore / 100, null) then  -- 252',
                         array[10], 'hindret utan den egna körningen');
rollback;
-- M4. Byggets hinder prövar utan den egna körningen: prov 10 rött.
begin;
select pg_temp.mutera252('zeus_moln_bygghinder(uuid)', 'v_ore / 100, p_egen) then  -- 252', 'v_ore / 100, null) then  -- 252',
                         array[10], 'byggets hinder utan den egna körningen');
rollback;
-- M5. Starten utan det globala låset (P3): prov 10 rött.
begin;
select pg_temp.mutera252('zeus_moln_start(uuid,bigint)', E'perform zeus_budget_globalt_lasa();  -- 252\n', '',
                         array[10], 'starten utan låset');
rollback;
-- M6. Begäran utan det globala låset (P3): prov 10 rött.
begin;
select pg_temp.mutera252('zeus_moln_begar_intern()', E'perform zeus_budget_globalt_lasa();  -- 252\n', '',
                         array[10], 'begäran utan låset');
rollback;
-- M7. Byggbegäran utan det globala låset (P3): prov 10 rött.
begin;
select pg_temp.mutera252('zeus_moln_begar_bygge_intern()', E'perform zeus_budget_globalt_lasa();  -- 252\n', '',
                         array[10], 'byggbegäran utan låset');
rollback;
-- M8. Leveransrapportens månadskostnad utan molnet (P3): prov 6 rött.
begin;
select pg_temp.mutera252('zeus_leveransrapport(date,date)', 'round(zeus_manad_kostnad(null) + zeus_moln_manad_kostnad(), 2)',
                         'round(zeus_manad_kostnad(null), 2)', array[6], 'rapporten utan molnet');
rollback;
-- N. Loop-skyddet borta (203:s samma fel på olika nivåer): prov 7 rött.
begin;
select pg_temp.mutera252('zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'and v_senaste[1].felsignatur = v_senaste[2].felsignatur',
                         'and false', array[7], 'inget loop-skydd');
rollback;
-- O. Växeln utan nödstopp: prov 8 rött.
begin;
select pg_temp.mutera252('zeus_vaxel_reserve_guard()', E'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then\n    raise exception ''vaxel_spärr: nödstoppet',
                         E'if false then\n    raise exception ''vaxel_spärr: nödstoppet', array[8], 'växeln utan nödstopp');
rollback;
-- P. Molnets byggkörning utan nödstopp: prov 8 rött.
begin;
select pg_temp.mutera252('zeus_moln_bygghinder(uuid)', E'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then return ''nodstopp''; end if;',
                         '', array[8], 'molnet utan nödstopp');
rollback;
-- Q. Svepet utan nödstopp: prov 8 rött.
begin;
select pg_temp.mutera252('zeus_byggorder_budget_svep()', E'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then\n    return 0;',
                         E'if false then\n    return 0;', array[8], 'svepet utan nödstopp');
rollback;
-- R. Takt-larmet larmar aldrig: prov 9 rött.
begin;
select pg_temp.mutera252('zeus_takt_larm()', 'if v_sek <= v_grans then', 'if true then', array[9], 'inget larm');
rollback;
-- S. Takt-larmet utan spärren på 6 timmar: prov 9 rött.
begin;
select pg_temp.mutera252('zeus_takt_larm()', 'a.skapad_at > now() - interval ''6 hours''', 'false', array[9], 'larm varje gång');
rollback;
-- T. Takt-larmet räknar inte växeln: prov 9 rött.
begin;
select pg_temp.mutera252('zeus_takt_sek_timme()', 'where v.status in (''reserverad'', ''klar'', ''fel'', ''osaker'') and v.created_at > now() - interval ''1 hour''',
                         'where false', array[9], 'larmet utan växeln');
rollback;
-- U. Larmet når en API-roll: prov 11 rött.
begin;
grant execute on function zeus_takt_larm() to authenticated;
select pg_temp.rott('larmet för authenticated', array[11]);
rollback;
-- V. Reservationsgrinden utan SECURITY DEFINER (159): prov 11 rött.
begin;
alter function zeus_vaxel_reserve_guard() security invoker;
select pg_temp.rott('grinden utan security definer', array[11]);
rollback;
