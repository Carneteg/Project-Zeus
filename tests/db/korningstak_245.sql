-- 245: körningstaket räcker för ett riktigt bygge, och Zeus kör om en gång själv när kostnadstaket stoppar (Tobias
-- 2026-11-06). Självtestet zeus_selftest_korningstak_245 ska vara grönt i alla elva delar, och 205:s självtest
-- (zeus_selftest_tak_golv) och 229:s (zeus_selftest_byggorder_budget_229) ska också vara gröna. Mutationsproven tar bort
-- det 245 lägger till (historikens golv, urvalet, den valda modellen, omstarten, frågan när den inte går, spärren mot en
-- andra omstart och mot en order utan budget, rättigheterna) eller rubbar det som ska gälla (taket högst det som är kvar,
-- äldre självtester); varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en
-- egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.id::text || x.kostnad_sek || x.skapad_at, '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select string_agg(x.id::text || x.budget_sek || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into fore;
  for r in select * from zeus_selftest_korningstak_245() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_tak_golv', 'zeus_selftest_byggorder_budget_229'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select string_agg(x.id::text || x.kostnad_sek || x.skapad_at, '|' order by x.id) from zeus_forsok x), '')
          || coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select string_agg(x.id::text || x.budget_sek || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into efter;
  if fel <> '' then raise exception '245: självtestet är rött: %', fel; end if;
  if n <> 11 then raise exception '245: självtestet gav % rader, väntade 11', n; end if;
  if fore <> efter then raise exception '245: självtestet lämnade försök, händelser, frågor eller ordrar efter sig'; end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_korningstak_245() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '245: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera245(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Golvet utan historiken (205:s regel ensam, som före 245): prov 1, 2 och 3 röda.
begin;
select pg_temp.mutera245('zeus_forsok_tak_golv(uuid,text,text,text)', 'coalesce(1.5 * zeus_forsok_snittkostnad(p_leverantor, p_modell, p_klass), 0)',
                         '0', array[1, 2, 3], 'golvet utan historik');
rollback;
-- B. Modellens snitt utan minsta urval (två försök räcker): prov 2 rött.
begin;
select pg_temp.mutera245('zeus_forsok_snittkostnad(text,text,text)', E'having count(*) >= 3),\n', E'having count(*) >= 1),\n',
                         array[2], 'modellen utan minsta urval');
rollback;
-- C. Provuppgifter räknas: prov 1 rött.
begin;
select pg_temp.mutera245('zeus_forsok_snittkostnad(text,text,text)',
                         'where f.provider = p_leverantor and f.model = p_modell and f.roll = ''bygg'' and f.uppgiftstyp = ''bygg'' and not f.testfall',
                         'where f.provider = p_leverantor and f.model = p_modell and f.roll = ''bygg'' and f.uppgiftstyp = ''bygg''',
                         array[1], 'provuppgifter räknas');
rollback;
-- D. Stoppade och felade försök räknas som avslutade: prov 1 rött.
begin;
select pg_temp.mutera245('zeus_forsok_snittkostnad(text,text,text)', 'and f.resultat in (''godkand'', ''underkand'') and f.kostnad_sek is not null and f.skapad_at > now() - interval ''14 days''
     having count(*) >= 3),
    (select',
                         'and f.resultat in (''godkand'', ''underkand'', ''fel'', ''stoppad'') and f.kostnad_sek is not null and f.skapad_at > now() - interval ''14 days''
     having count(*) >= 3),
    (select', array[1], 'stopp räknas');
rollback;
-- E. Inget fönster (gamla försök räknas): prov 1 rött.
begin;
select pg_temp.mutera245('zeus_forsok_snittkostnad(text,text,text)', 'and f.kostnad_sek is not null and f.skapad_at > now() - interval ''14 days''
     having count(*) >= 3),
    (select',
                         'and f.kostnad_sek is not null
     having count(*) >= 3),
    (select', array[1], 'inget fönster');
rollback;
-- F. Taket över det som är kvar: prov 1 rött.
begin;
select pg_temp.mutera245('zeus_forsok_tak(numeric,numeric,uuid,text,text,text)', E'p_kvar_sek)), 2),', E'1000000)), 2),',
                         array[1], 'taket över det som är kvar');
rollback;
-- G. Förbedömningen läser orderns sparade modell (207:s anrop): prov 3 rött.
begin;
select pg_temp.mutera245('zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass)',
                         'zeus_forsok_tak(k.prognos, v_kvar, o.id)', array[3], 'förbedömningen med den sparade modellen');
rollback;
-- H. Försöksloggen frågar alltid (som före 245): prov 4, 6 och 8 röda.
begin;
select pg_temp.mutera245('zeus_forsok_logga(uuid,jsonb)', 'zeus_korningstak_omforsok_tillatet(o.id, v_kost) then', 'false then',
                         array[4, 6, 8], 'ingen omstart');
rollback;
-- I. Ingen spärr mot en andra omstart: prov 7 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_tillatet(uuid,numeric)',
                         'and not exists (select 1 from agent_events e where e.event_type = ''korningstak_omforsok'' and e.data ->> ''order'' = p_order::text)',
                         '', array[7], 'omstart varje gång');
rollback;
-- J. Ingen budgetkontroll: prov 8 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_tillatet(uuid,numeric)', 'coalesce(zeus_byggorder_kvar_sek(p_order), 0) > coalesce(p_kostnad, 0)',
                         'true', array[8], 'omstart utan budget');
rollback;
-- K. Svepet kör inte omstarten: prov 5 och 6 röda.
begin;
select pg_temp.mutera245('zeus_byggorder_budget_svep()', 'v_n := v_n + zeus_korningstak_omforsok_svep();', 'null;',
                         array[5, 6], 'svepet utan omstart');
rollback;
-- L. Ingen fråga när Zeus inte kan köra om: prov 5 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()', 'perform zeus_korningstak_fraga(o, t.id, f);', 'null;',
                         array[5], 'ingen fråga när omstarten inte går');
rollback;
-- M. Omstart av en stoppad order: prov 5 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()', E'when o.status not in (''planerad'', ''byggs'') then ''ordern är '' || o.status\n', '',
                         array[5], 'stoppad order körs om');
rollback;
-- N. Svepet höjer budgeten i stället för att bara köra om: prov 6 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()', 'if zeus_byggorder_kor_igen(t.id, o.id, false, ''zeus'', ''korningstak_omforsok'') then',
                         'perform zeus_byggorder_budget_skriv(o.id, o.budget_sek + 1, ''mutation 245'', ''zeus'', ''korningstak_omforsok'', ''mutation'');
      if zeus_byggorder_kor_igen(t.id, o.id, false, ''zeus'', ''korningstak_omforsok'') then', array[6], 'omstart med höjning');
rollback;
-- O. Äldre självtester får historikens golv: prov 9 rött.
begin;
select pg_temp.mutera245('zeus_forsok_tak_golv(uuid,text,text,text)', 'case when coalesce(current_setting(''zeus.modellbudget_prov'', true), '''') = ''1'' then 0',
                         'case when false then 0', array[9], 'golvet i äldre självtester');
rollback;
-- P. Tjänsterollen når omstarten: prov 11 rött.
begin;
grant execute on function zeus_korningstak_omforsok_svep() to service_role;
select pg_temp.rott('tjänsterollen når omstarten', array[11]);
rollback;
-- Q. 229:s höjning hoppar inte över en order där omstarten är använd (granskningen P2: budgeten 30 → 45 och omstart
--    efter frågan): prov 5 och 7 röda.
begin;
select pg_temp.mutera245('zeus_byggorder_budget_svep()', 'and not zeus_korningstak_omforsok_anvand(o.id)', '',
                         array[5, 7], '229:s höjning efter använd omstart');
rollback;
-- R. Omstarten under nödstopp: prov 10 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()', E'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then',
                         'if false then', array[10], 'omstart under nödstopp');
rollback;
-- S. Omstart medan projektet pausar: prov 10 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()', E'and (zeus_projekt_pausar(o.project_id)\n', E'and (false\n',
                         array[10], 'omstart under paus');
rollback;
-- T. Omstart med en begärd körning: prov 10 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()',
                         'or exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in (''begard'', ''startad'')));',
                         'or false);', array[10], 'omstart med begärd körning');
rollback;
-- U. Omstart utan godkänd plan: prov 10 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()',
                         E'when not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = ''godkand'') then ''planen är inte godkänd''\n',
                         '', array[10], 'omstart utan godkänd plan');
rollback;
-- V. Omstart trots ett nyare försök: prov 10 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()',
                         E'when exists (select 1 from zeus_forsok g where g.order_id = o.id and g.id > v_forsok) then ''ett nyare försök finns''\n',
                         '', array[10], 'omstart trots nyare försök');
rollback;
-- W. Inget fel per stopp: ett trasigt stopp rullar tillbaka hela svepet: prov 10 rött.
begin;
select pg_temp.mutera245('zeus_korningstak_omforsok_svep()', E'    exception when others then\n      insert into agent_events (event_type, data) values (''korningstak_omforsok_fel'',',
                         E'    exception when division_by_zero then\n      insert into agent_events (event_type, data) values (''korningstak_omforsok_fel'',',
                         array[10], 'fel per stopp');
rollback;
