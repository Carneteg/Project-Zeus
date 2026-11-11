-- 228: personuppgiftsspärren är borttagen för alla leverantörer (Tobias 2026-11-05); kunddata är fortfarande spärrat:
-- DeepSeek och MiMo bara för Zeus egen cell (självbyggets väg, aldrig arbetaren). Självtestet
-- zeus_selftest_personuppgifter_228 ska vara grönt i alla nio delar och lämna routning, nycklar och leverantörer
-- oförändrade. Mutationsproven tar bort varje villkor för intern kod, Zeus egen cell, cellundantaget, arbetarens
-- hämtning, cellradens lås, cellens slug (project-zeus), kravet på pending och anteckningsfunktionen, återställer flaggan och återinför DeepSeek och MiMo i projekt;
-- varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). En ägaredit av anteckningarna ger inte
-- rött. Rollprovet (E) prövar datakategorin och växelns uppslag av cellen som de riktiga rollerna.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh direkt efter migration 228,
-- före 241, som tar bort kunddataspärren (Tobias 2026-11-06; prövas i tests/db/utan_sparr_241.sql).
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.id || x.personuppgifter_ok::text || x.anteckning, '|' order by x.id) from zeus_providers x), ''))
    into fore;
  for r in select * from zeus_selftest_personuppgifter_228() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.id::text || x.aktiv::text, '|' order by x.id) from zeus_secrets x), '')
          || coalesce((select string_agg(x.id || x.personuppgifter_ok::text || x.anteckning, '|' order by x.id) from zeus_providers x), ''))
    into efter;
  if fel <> '' then raise exception '228: självtestet är rött: %', fel; end if;
  if n <> 9 then raise exception '228: självtestet gav % rader, väntade 9', n; end if;
  if fore <> efter then raise exception '228: självtestet lämnade ändrad routning, nyckel eller leverantör efter sig'; end if;
  -- Tobias beslut gäller alla leverantörer: ingen rad utom DeepSeek och MiMo (false för den driftsatta växeln) har false.
  if exists (select 1 from zeus_providers where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo')) then
    raise exception '228: personuppgifter_ok är false för %', (select string_agg(id, ', ' order by id) from zeus_providers
                                                              where not personuppgifter_ok and id not in ('deepseek', 'xiaomi_mimo'));
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_personuppgifter_228() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '228: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;

-- A. Flaggan false för en leverantör utom de två, eller true för DeepSeek eller MiMo (öppnar den driftsatta växeln):
--    prov 1 rött.
begin;
update zeus_providers set personuppgifter_ok = true where id = 'xiaomi_mimo';
select pg_temp.rott('personuppgifter_ok = true för xiaomi_mimo', array[1]);
rollback;
begin;
update zeus_providers set personuppgifter_ok = false where id = 'moonshot';
select pg_temp.rott('personuppgifter_ok = false för moonshot', array[1]);
rollback;
-- A4. Funktionen tappar kravet för en redigerad anteckning (den gamla replace-raden): prov 5 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  'if p_id = ''moonshot'' and position(', 'if false and position(');
  if pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure) not like '%if false and position(%' then
    raise exception 'mutationen hittade inte texten';
  end if;
end $$;
select pg_temp.rott('kravet läggs inte till efter en ägaredit', array[5]);
rollback;

-- A5. Den exakta ursprungliga meningen byts inte längre (gemini_aistudio): prov 5 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  'replace(a, ''Inte för personuppgifter (0.8).'', beslut)', 'a');
  if pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure) like '%Inte för personuppgifter (0.8)%' then
    raise exception 'mutationen hittade inte texten';
  end if;
end $$;
select pg_temp.rott('den exakta spärrmeningen byts inte', array[5]);
rollback;
-- A6. En mening som inte är exakt den ursprungliga tas bort (som med 5079405:s mönster): prov 5 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  '  if p_id = ''moonshot'' and position(',
                  '  a := replace(a, ''Personuppgifter kräver kryptering. '', '''');' || chr(10) || '  if p_id = ''moonshot'' and position(');
end $$;
select pg_temp.rott('en redigerad mening tas bort', array[5]);
rollback;

-- A8. Funktionen lägger inte till kunddatakravet efter en ägaredit: prov 5 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure),
                  'if p_id in (''deepseek'', ''xiaomi_mimo'') and position(', 'if false and position(');
  if pg_get_functiondef('zeus_personuppgifter_anteckning_228(text,text)'::regprocedure) not like '%if false and position(''aldrig kunddata''%' then
    raise exception 'mutationen hittade inte texten';
  end if;
end $$;
select pg_temp.rott('kunddatakravet läggs inte till', array[5]);
rollback;

-- B. DeepSeek och MiMo tillbaka i arbetsytan projekt (225:s läge): proven 3 och 4 röda (kunddata).
begin;
alter table zeus_workspaces drop constraint zeus_workspaces_kunddata_check;
update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['deepseek', 'xiaomi_mimo'] where slug = 'projekt';
select pg_temp.rott('deepseek och xiaomi_mimo tillåtna i projekt', array[3, 4, 6]);
rollback;

-- Positivt: en ägaredit av anteckningarna (spärrmeningen tillbaka, kraven borttagna) ger inte rött.
do $$
declare n int;
begin
  update zeus_providers set anteckning = anteckning || ' Inte för personuppgifter (0.8).' where id = 'gemini_aistudio';
  update zeus_providers set anteckning = replace(anteckning, 'Aldrig kunddata eller nycklar', 'Ägarens text') where id = 'deepseek';
  update zeus_providers set anteckning = replace(anteckning, '0.6: inget opublicerat material utan Tobias uttryckliga tillstånd.', '') where id = 'moonshot';
  select count(*) into n from zeus_selftest_personuppgifter_228() where ok is not true;
  if n <> 0 then raise exception '228: en redigerad anteckning gav % röda prov', n; end if;
  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then raise; end if;
end $$;

-- F. Datakategorin: hindret för board_project_id borttaget, triggern avstängd, eller arbetsytespärren borttagen:
--    prov 6 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_datakategori_hinder(agent_tasks)'::regprocedure),
                  'when t.board_project_id is not null then', 'when false then');
end $$;
select pg_temp.rott('hindret för board_project_id borttaget', array[6]);
rollback;
begin;
alter table agent_tasks disable trigger zeus_datakategori_guard;
select pg_temp.rott('datakategoritriggern avstängd', array[6]);
rollback;
begin;
alter table zeus_workspaces drop constraint zeus_workspaces_kunddata_check;
select pg_temp.rott('arbetsytespärren borttagen', array[6]);
rollback;

-- G. Varje villkor i zeus_datakategori_hinder och zeus_ar_egen_cell: tas det bort blir prov 6 eller 7 rött.
create function pg_temp.mutera228(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when t.projekt_id is null then', 'when false then', array[7], 'inget projekt');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when not zeus_ar_egen_cell(t.projekt_id) then', 'when false then', array[7], 'annat projekt än cellen');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when not exists (select 1 from zeus_byggorder o', 'when false and not exists (select 1 from zeus_byggorder o', array[6,7], 'ingen cellorder pekar på uppdraget');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'not in (''zeus'', ''projekt'')', 'not in (''zeus'', ''projekt'', ''mingle'', ''aurefold'')', array[6], 'cellen bara i zeus eller projekt');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when t.projekt_typ is distinct from ''bygg'' then', 'when false then', array[6], 'bara bygguppdrag');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when t.schedule_id is not null then', 'when false then', array[6], 'schedule_id');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when t.rad_id is not null then', 'when false then', array[6], 'rad_id');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', 'when t.source is distinct from ''projekt'' then', 'when false then', array[6], 'källan bara projekt (vitlista)');
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_hinder(agent_tasks)', '\[(UTSKICK|IDÉBEVAKNING|', '\[(IDÉBEVAKNING|', array[6], 'markören UTSKICK');
rollback;
begin;
select pg_temp.mutera228('zeus_ar_egen_cell(uuid)', 'and i.sjalv and', 'and', array[7], 'cellen kräver sjalv');
rollback;
begin;
select pg_temp.mutera228('zeus_order_cellundantag(uuid)', 'where o.id = p_order and zeus_ar_egen_cell(o.project_id)', 'where o.id = p_order', array[8], 'cellundantaget gäller alla projekt');
rollback;
begin;
select pg_temp.mutera228('zeus_order_cellundantag(uuid)', 'and t.datakategori = ''intern_kod''', 'and true', array[8], 'cellundantaget utan intern märkning');
rollback;
begin;
select pg_temp.mutera228('claim_specific_task_ws(uuid,text[],uuid)', 'and t.datakategori <> ''intern_kod''', 'and true', array[8], 'arbetaren hämtar intern kod');
rollback;
begin;
alter table zeus_projekt_infra disable trigger zeus_projekt_infra_sjalv_guard;
select pg_temp.rott('cellens rad olåst', array[8]);
rollback;
begin;
select pg_temp.mutera228('zeus_datakategori_markera_cellorder()', 'update agent_tasks set datakategori = ''kund''', 'update agent_tasks set datakategori = datakategori', array[8], 'omkopplad order lämnar intern kod');
rollback;
begin;
select pg_temp.mutera228('zeus_byggorder_byggare(uuid)', 'zeus_modell_valbar_cell(o.id, v_klass, v_lev, v_mod)', 'zeus_modell_valbar(v_klass, v_lev, v_mod)', array[8], 'ägarvalet utan cellundantag');
rollback;
begin;
alter table zeus_byggorder disable trigger zeus_datakategori_markera_cellorder;
select pg_temp.rott('självbyggets märkning avstängd', array[6]);
rollback;

-- H. Cellen bunden till slugen project-zeus (granskningen av #546, P2-1) och bara pending märks (P3): prov 9 och 8.
begin;
select pg_temp.mutera228('zeus_ar_egen_cell(uuid)', 'and exists (select 1 from board_projects p where p.id = p_projekt and p.slug = ''project-zeus'')', '', array[9], 'zeus_ar_egen_cell utan slugkravet');
rollback;
begin;
alter table board_projects disable trigger zeus_board_projects_cell_slug_guard;
select pg_temp.rott('slugtriggern avstängd', array[9]);
rollback;
begin;
select pg_temp.mutera228('zeus_board_projects_cell_slug_guard()', 'if new.slug is distinct from old.slug then', 'if false then', array[9], 'cellens slug får döpas om');
rollback;
begin;
select pg_temp.mutera228('zeus_board_projects_cell_slug_guard()', 'and exists (select 1 from zeus_projekt_infra i where i.sjalv and i.project_id is distinct from new.id)', 'and false', array[9], 'ett annat projekt får slugen project-zeus');
rollback;
begin;
select pg_temp.mutera228('zeus_board_projects_cell_slug_guard()', 'if tg_op = ''DELETE'' then', 'if false then', array[9], 'cellens projekt får tas bort');
rollback;
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_markera_intern_kod(uuid)'::regprocedure),
                  'if t.status is distinct from ''pending'' and', 'if false and');
  execute replace(pg_get_functiondef('zeus_datakategori_guard()'::regprocedure),
                  'and new.status is distinct from ''pending'' then', 'and false then');
end $$;
select pg_temp.rott('icke-pending märks som intern kod', array[8]);
rollback;

-- C. 223:s las-stor-spärr borttagen: prov 2 rött.
begin;
do $$ begin
  execute replace(pg_get_functiondef('zeus_las_stor_guard()'::regprocedure),
                  'raise exception ''zeus_spärr: las-stor går bara till gemini_vertex_eu (223)'';', 'null;');
end $$;
select pg_temp.rott('las-stor-spärren borttagen', array[2]);
rollback;

-- D. Anteckningen utan ägarens beslut: prov 1 rött.
begin;
update zeus_providers set anteckning = replace(anteckning, 'Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).', 'x') where id = 'deepseek';
select pg_temp.rott('anteckningen saknar beslutet', array[1]);
rollback;

-- E. Datakategorin prövad som de riktiga rollerna: ägaren (authenticated) och anon kan varken sätta intern_kod direkt
--    eller anropa zeus_uppdrag_intern_kod; service_role kan inte märka ett uppdrag utan självbyggets ursprung, och
--    funktionen tar inget repo från anroparen.
begin;
do $$
declare x uuid; nekad boolean;
begin
  if exists (select 1 from pg_proc where proname = 'zeus_uppdrag_intern_kod' and pronargs <> 1) then
    raise exception '228 ACL: zeus_uppdrag_intern_kod tar fortfarande ett repo';
  end if;
  insert into agent_tasks (goal, workspace_id) values ('acl 228: Ring kunden Anna på 070-1234567', (select id from zeus_workspaces where slug = 'zeus')) returning id into x;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  execute 'set local role authenticated';
  nekad := false;
  begin
    update agent_tasks set datakategori = 'intern_kod' where id = x;
    if not found then nekad := true; end if;
  exception when others then nekad := true;
  end;
  if not nekad then raise exception '228 ACL: ägaren satte intern_kod direkt'; end if;
  nekad := false;
  begin
    perform set_config('zeus.datakategori_fn', '1', true);
    update agent_tasks set datakategori = 'intern_kod' where id = x;
    if not found then nekad := true; end if;
  exception when others then nekad := true;
  end;
  perform set_config('zeus.datakategori_fn', '', true);
  if not nekad then raise exception '228 ACL: ägaren satte intern_kod med flaggan'; end if;
  nekad := false;
  begin
    perform zeus_uppdrag_intern_kod(x);
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '228 ACL: ägaren fick anropa zeus_uppdrag_intern_kod'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  nekad := false;
  begin
    perform zeus_uppdrag_intern_kod(x);
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '228 ACL: anon fick anropa zeus_uppdrag_intern_kod'; end if;
  execute 'reset role';
  -- service_role: ett uppdrag utan självbyggets ursprung (kundtext, inga markörer) nekas.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  execute 'set local role service_role';
  nekad := false;
  begin
    perform zeus_uppdrag_intern_kod(x);
  exception when others then nekad := sqlerrm like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget har inget självbyggets ursprung%';
  end;
  execute 'reset role';
  if not nekad then raise exception '228 ACL: service_role märkte ett uppdrag utan självbyggets ursprung'; end if;
  if (select datakategori from agent_tasks where id = x) <> 'kund' then raise exception '228 ACL: uppdraget är inte längre kund'; end if;
  -- Växelns uppslag av cellen (granskningen P2): service_role läser inte zeus_projekt_infra (139), men får
  -- anropa zeus_vaxel_egen_cell, som växeln gör (rpc/zeus_vaxel_egen_cell).
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  execute 'set local role service_role';
  nekad := false;
  begin
    perform 1 from zeus_projekt_infra limit 1;
  exception when insufficient_privilege then nekad := true;
  end;
  if zeus_vaxel_egen_cell(gen_random_uuid()) then raise exception '228 ACL: ett okänt projekt var cellen'; end if;
  execute 'reset role';
  if not nekad then raise exception '228 ACL: service_role läser zeus_projekt_infra direkt'; end if;
  x := (select project_id from zeus_projekt_infra where sjalv);
  execute 'set local role service_role';
  if not zeus_vaxel_egen_cell(x) then raise exception '228 ACL: service_role känner inte igen Zeus egen cell'; end if;
  execute 'reset role';
end $$;
rollback;
