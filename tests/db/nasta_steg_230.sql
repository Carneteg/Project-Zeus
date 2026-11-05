-- Mutationsprov för 230: tas statusen klar, backfillen, spärrarna i hindret, stoppvaktens planering, gränsen för
-- Zeus egna fassteg, 057:s undantag, Zeus egen cell eller ångra bort ska zeus_selftest_nasta_steg_230() bli rött
-- i rätt fall. Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter
-- självtesterna.
\set ON_ERROR_STOP 1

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
  select string_agg(left(test, 2), ',') into v_fall from zeus_selftest_nasta_steg_230() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % fångades inte av %: röda fall %', p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

-- 1. Triggern markerar inte planen klar.
begin;
select pg_temp.mutera('zeus_byggorder_plan_klar()',
  'perform zeus_byggplan_markera_klar(new.plan_id);', 'null;', '1.');
rollback;
-- 1. Planen blir klar redan när en del är godkänd.
begin;
select pg_temp.mutera('zeus_byggplan_ar_klar(uuid)',
  'and o.del_nr between 1 and jsonb_array_length(pl.delar)) >= jsonb_array_length(pl.delar)',
  'and o.del_nr between 1 and jsonb_array_length(pl.delar)) >= 1', '1.');
rollback;
-- 1. Ett del_nr utanför planen räknas.
begin;
select pg_temp.mutera('zeus_byggplan_ar_klar(uuid)',
  'and o.del_nr between 1 and jsonb_array_length(pl.delar))', 'and true)', '1.');
rollback;
-- 2. Backfillen gör ingenting.
begin;
select pg_temp.mutera('zeus_byggplan_klar_backfill()',
  'where pl.status = ''godkand'' and zeus_byggplan_ar_klar(pl.id);', 'where false;', '2.');
rollback;
-- 3. Spärren för en nyss klar plan utan ny information är borta.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if pl.status = ''klar'' and coalesce(pl.klar_at, pl.created_at) > now() - make_interval(hours => v_min)',
  'if false', '3.');
rollback;
-- 3. Timspärren räknas från när planen skapades i stället för när den blev klar.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if pl.status = ''klar'' and coalesce(pl.klar_at, pl.created_at) > now() - make_interval(hours => v_min)',
  'if pl.status = ''klar'' and pl.created_at > now() - make_interval(hours => v_min)', '3.');
rollback;
-- 3. Högst ett planeringsuppdrag per dygn är borta (stoppvakten lägger då ett till).
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'and t.created_at > now() - interval ''24 hours'') then', 'and false) then', '3.');
rollback;
-- 4. Stoppvakten planerar inte själv när planen är klar.
begin;
select pg_temp.mutera('zeus_stoppvakt()',
  'v_uppdrag := zeus_nasta_plan_lagg(p.id, ''stoppvakt'');', 'v_uppdrag := null;', '4.');
rollback;
-- 5. Zeus höjer också Lansering själv (klass B blir A).
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if v_till <= zeus_steg_auto_max() then', 'if true then', '5.');
rollback;
-- 5. Zeus höjer inte själv.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if v_till <= zeus_steg_auto_max() then', 'if false then', '5.');
rollback;
-- 5. Flaggan sätts inte i zeus_steg_auto: Validering -> Bygge nekas av 057.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'perform set_config(''zeus.steg_auto_fn'', ''1'', true);', 'null;', '5.');
rollback;
-- 5. Flaggan återställs inte efter fassteget.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'perform set_config(''zeus.steg_auto_fn'', '''', true);', 'null;', '5.');
rollback;
-- 5. Ett ångrat fassteg tas om automatiskt.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'and s.till = zeus_steg_fas(v_till) and s.angrad_at is not null) then', 'and false) then', '5.');
rollback;
-- 5. Ägaren kan köra Zeus automatiska fassteg.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if zeus_request_role() not in (''service_role'', '''') then', 'if false then', '5.');
rollback;
-- 5. Zeus frågar om Lansering igen direkt efter ett nej.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  '> now() - interval ''7 days'') then', '> now() + interval ''1 day'') then', '5.');
rollback;
-- 5. Ångra återställer inte fasen.
begin;
select pg_temp.mutera('zeus_sjalvandring_angra(bigint)',
  'update board_projects set phase = s.fran where id = s.project_id;', 'null;', '5.');
rollback;
-- 6. Zeus egen cell byter fas automatiskt.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if zeus_ar_egen_cell(p_project_id) then', 'if false then', '6.');
rollback;
-- 6. Ägaren kan begära Lansering för Zeus egen cell.
begin;
select pg_temp.mutera('zeus_steg_begar(uuid)',
  'if v_steg + 1 >= 3 and zeus_ar_egen_cell(p_project_id) then', 'if false then', '6.');
rollback;
-- 6. Ägaren kan höja Zeus egen cell till Lansering.
begin;
select pg_temp.mutera('zeus_steg_verkstall(uuid)',
  'if s.till_steg >= 3 and zeus_ar_egen_cell(s.project_id) then', 'if false then', '6.');
rollback;
-- 7. Nödstoppet saknas i hindret.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then', 'if false then', '7.');
rollback;
-- 7. bygge.planera_auto saknas i hindret.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if not coalesce((zeus_installning(''bygge.planera_auto'') #>> ''{}'')::boolean, false) then', 'if false then', '7.');
rollback;
-- 7. Pausen saknas i hindret.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  ' or bp.phase in (''Pausat'', ''Avvecklat'') or zeus_projekt_pausar(p_projekt) then', ' then', '7.');
rollback;
-- 7. Ägarens nej till ett planförslag hindrar inte ett nytt inom sju dagar.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'and b.beslutad_at > now() - interval ''7 days''', 'and false', '7.');
rollback;
-- 7. zeus_nasta_plan_lagg prövar inte hindret själv.
begin;
select pg_temp.mutera('zeus_nasta_plan_lagg(uuid,text)',
  'if zeus_nasta_plan_hinder(p_projekt) is not null then', 'if false then', '7.');
rollback;
-- 7. Stoppvakten frågar ägaren när Zeus väntar själv.
begin;
select pg_temp.mutera('zeus_stoppvakt()',
  'continue when v_hinder not like ''budget:%'';', 'null;', '7.');
rollback;
-- 8. 057 utan flaggan: tom jwt släpps igenom.
begin;
select pg_temp.mutera('zeus_projekt_bygg_guard()',
  'and coalesce(current_setting(''zeus.steg_auto_fn'', true), '''') = ''1''', '', '8.');
rollback;
-- 8. 057: undantaget gäller också andra steg än Validering -> Bygge.
begin;
select pg_temp.mutera('zeus_projekt_bygg_guard()',
  'and old.phase = ''Validering''', '', '8.');
rollback;
-- 8. 057: undantaget gäller också Zeus egen cell.
begin;
select pg_temp.mutera('zeus_projekt_bygg_guard()',
  'and not exists (select 1 from zeus_projekt_infra i where i.project_id = new.id and i.sjalv)', '', '8.');
rollback;
-- 8. 057: undantaget gäller också under nödstoppet.
begin;
select pg_temp.mutera('zeus_projekt_bygg_guard()',
  'and not coalesce((select (i.varde #>> ''{}'')::boolean from zeus_installningar i where i.nyckel = ''nodstopp''), false)', '', '8.');
rollback;
-- 7. Ett nej med kommentar släpper inte sju dagars spärren.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'and not exists (select 1 from zeus_agarbeslut a where a.byggplan_id = b.id', 'and not exists (select 1 from zeus_agarbeslut a where false', '7.');
rollback;
-- 7. Texten vid nej säger inte att Zeus väntar 7 dagar utan kommentar.
begin;
select pg_temp.mutera('zeus_byggplan_ur_uppdrag()',
  'utan kommentar väntar Zeus 7 dagar.', 'Zeus föreslår en ny inom ett dygn.', '7.');
rollback;
-- 8. 057: flaggan räcker utan loggat fassteg.
begin;
select pg_temp.mutera('zeus_projekt_bygg_guard()',
  'and s.fran = ''Validering'' and s.till = ''Bygge'' and s.angrad_at is null and s.skapad_at = now())', 'or true)', '8.');
rollback;
-- 8. 057: undantaget gäller också under paus.
begin;
select pg_temp.mutera('zeus_projekt_bygg_guard()',
  'and not zeus_projekt_pausar(new.id)', '', '8.');
rollback;
