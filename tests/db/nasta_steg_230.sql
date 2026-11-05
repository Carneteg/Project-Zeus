-- Mutationsprov för 230: tas statusen klar, backfillen, spärren mot loopar, stoppvaktens planering, gränsen för
-- Zeus egna fassteg eller ångra bort ska zeus_selftest_nasta_steg_230() bli rött i rätt fall. Varje mutation görs
-- i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna.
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

-- Triggern markerar inte planen klar.
begin;
select pg_temp.mutera('zeus_byggorder_plan_klar()',
  'perform zeus_byggplan_markera_klar(new.plan_id);', 'null;', '1.');
rollback;
-- Planen blir klar redan när en del är godkänd.
begin;
select pg_temp.mutera('zeus_byggplan_ar_klar(uuid)',
  'where o.plan_id = pl.id and o.status = ''godkand'') >= jsonb_array_length(pl.delar)',
  'where o.plan_id = pl.id and o.status = ''godkand'') >= 1', '1.');
rollback;
-- Backfillen gör ingenting.
begin;
select pg_temp.mutera('zeus_byggplan_klar_backfill()',
  'where pl.status = ''godkand'' and zeus_byggplan_ar_klar(pl.id);', 'where false;', '2.');
rollback;
-- Spärren för en nyss klar plan utan ny information är borta.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if pl.status = ''klar'' and coalesce(pl.klar_at, pl.created_at) > now() - make_interval(hours => v_min)',
  'if false', '3.');
rollback;
-- Timspärren räknas från när planen skapades i stället för när den blev klar.
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'if pl.status = ''klar'' and coalesce(pl.klar_at, pl.created_at) > now() - make_interval(hours => v_min)',
  'if pl.status = ''klar'' and pl.created_at > now() - make_interval(hours => v_min)', '3.');
rollback;
-- Ett projekt utan mandat men med godkänd plan spärras igen (mandatet krävs).
begin;
select pg_temp.mutera('zeus_nasta_plan_budget_hinder(boolean,boolean,numeric)',
  'when not coalesce(p_mandat, false) and not coalesce(p_godkand_plan, false)', 'when not coalesce(p_mandat, false)', '6.');
rollback;
-- Planförslaget kräver mandat igen.
begin;
select pg_temp.mutera('zeus_byggplan_foresla(uuid,jsonb,text,uuid)',
  'where p.id = p_projekt and p.status = ''aktiv''
                       and not exists (select 1 from zeus_projekt_infra i where i.project_id = p.id and i.sjalv)',
  'where false', '6.');
rollback;
-- Högst ett planeringsuppdrag per dygn är borta (stoppvakten lägger då ett till).
begin;
select pg_temp.mutera('zeus_nasta_plan_hinder(uuid)',
  'and t.created_at > now() - interval ''24 hours'') then', 'and false) then', '3.');
rollback;
-- Stoppvakten planerar inte själv när planen är klar.
begin;
select pg_temp.mutera('zeus_stoppvakt()',
  'v_uppdrag := zeus_nasta_plan_lagg(p.id, ''stoppvakt'');', 'v_uppdrag := null;', '4.');
rollback;
-- Zeus höjer också Lansering själv (klass B blir A).
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if v_till <= zeus_steg_auto_max() then', 'if true then', '5.');
rollback;
-- Zeus höjer inte Idé till Validering själv.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if v_till <= zeus_steg_auto_max() then', 'if false then', '5.');
rollback;
-- Ett ångrat fassteg tas om automatiskt.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'and s.till = zeus_steg_fas(v_till) and s.angrad_at is not null) then', 'and false) then', '5.');
rollback;
-- Ägaren kan köra Zeus automatiska fassteg.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if zeus_request_role() not in (''service_role'', '''') then', 'if false then', '5.');
rollback;
-- Ångra återställer inte fasen.
begin;
select pg_temp.mutera('zeus_sjalvandring_angra(bigint)',
  'update board_projects set phase = s.fran where id = s.project_id;', 'null;', '5.');
rollback;
-- Zeus egen cell byter fas automatiskt.
begin;
select pg_temp.mutera('zeus_steg_auto(uuid)',
  'if zeus_ar_egen_cell(p_project_id) then', 'if false then', '7.');
rollback;
-- Ägaren kan begära Lansering för Zeus egen cell.
begin;
select pg_temp.mutera('zeus_steg_begar(uuid)',
  'if v_steg + 1 >= 3 and zeus_ar_egen_cell(p_project_id) then', 'if false then', '7.');
rollback;
-- Ägaren kan höja Zeus egen cell till Lansering.
begin;
select pg_temp.mutera('zeus_steg_verkstall(uuid)',
  'if s.till_steg >= 3 and zeus_ar_egen_cell(s.project_id) then', 'if false then', '7.');
rollback;
