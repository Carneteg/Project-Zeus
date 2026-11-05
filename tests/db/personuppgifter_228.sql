-- 228: personuppgiftsspärren är borttagen för alla leverantörer (Tobias 2026-11-05); kunddata är fortfarande spärrat
-- för DeepSeek och MiMo (bara arbetsytan zeus). Självtestet
-- zeus_selftest_personuppgifter_228 ska vara grönt i alla fem delar och lämna routning, nycklar och leverantörer
-- oförändrade, och ingen leverantör får ha kvar personuppgifter_ok = false. Mutationsproven visar att det blir rött
-- när flaggan återställs för någon leverantör, när anteckningsfunktionen ändras, när DeepSeek och MiMo åter tillåts i
-- projekt, när 223:s las-stor-spärr tas bort och när beslutsraden saknas. En ägaredit av anteckningarna ger inte rött.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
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
  if n <> 6 then raise exception '228: självtestet gav % rader, väntade 6', n; end if;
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

-- E. Datakategorin prövad som de riktiga rollerna: ägaren (authenticated) och anon kan varken sätta intern_kod
--    direkt eller anropa zeus_uppdrag_intern_kod; service_role kan märka ett giltigt uppdrag men inte ett med projekt.
begin;
do $$
declare x uuid; y uuid; nekad boolean; p uuid;
begin
  insert into agent_tasks (goal, workspace_id) values ('acl 228', (select id from zeus_workspaces where slug = 'zeus')) returning id into x;
  insert into agent_tasks (goal, workspace_id) values ('acl 228 b', (select id from zeus_workspaces where slug = 'zeus')) returning id into y;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  execute 'set local role authenticated';
  nekad := false;
  begin
    update agent_tasks set datakategori = 'intern_kod' where id = x;
    if found then nekad := false; else nekad := true; end if;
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
    perform zeus_uppdrag_intern_kod(x, 'Carneteg/Project-Zeus');
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '228 ACL: ägaren fick anropa zeus_uppdrag_intern_kod'; end if;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  execute 'set local role anon';
  nekad := false;
  begin
    perform zeus_uppdrag_intern_kod(x, 'Carneteg/Project-Zeus');
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '228 ACL: anon fick anropa zeus_uppdrag_intern_kod'; end if;
  execute 'reset role';
  if (select datakategori from agent_tasks where id = x) <> 'kund' then raise exception '228 ACL: uppdraget är inte längre kund'; end if;

  -- service_role: ett giltigt uppdrag märks; ett med board_project_id nekas.
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  execute 'set local role service_role';
  perform zeus_uppdrag_intern_kod(x, 'Carneteg/Project-Zeus');
  execute 'reset role';
  if (select datakategori from agent_tasks where id = x) <> 'intern_kod' then raise exception '228 ACL: service_role märkte inte'; end if;
  select id into p from board_projects limit 1;
  if p is null then
    insert into board_projects (name) values ('acl 228') returning id into p;
  end if;
  update agent_tasks set board_project_id = p where id = y;
  execute 'set local role service_role';
  nekad := false;
  begin
    perform zeus_uppdrag_intern_kod(y, 'Carneteg/Project-Zeus');
  exception when others then nekad := sqlerrm like 'zeus_spärr: uppdraget kan inte vara intern kod: uppdraget har board_project_id%';
  end;
  execute 'reset role';
  if not nekad then raise exception '228 ACL: service_role märkte ett uppdrag med board_project_id'; end if;
end $$;
rollback;

