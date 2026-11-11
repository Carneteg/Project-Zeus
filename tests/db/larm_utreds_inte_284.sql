-- 284: merge- och installationslarm utreds inte automatiskt (ägarbeslut Tobias 2026-11-11). Provet visar att
--   A. självtestet zeus_selftest_larm_utreds_inte_284 är grönt i alla sex delar,
--   B. engångsstädningen gjorde rätt sak med fixturerna som larm_fore_284.sql lade före migrationen
--      (larm_stadning_284.sql), och det som städningen lämnade avslutas av ordinarie svep,
--   C. svepets fönster på tio inte fylls: larmärenden blir loggrader och en annan källa når fram,
--   D. migrationen är idempotent och bara lägger till: utan tillägget är funktionen exakt som före 284,
--   E. återställningen (supabase/rollback/284_...) ger exakt samma text som före 284, och 284 går att lägga på igen,
--   F. varje försvagning av undantaget ger rött i rätt fall (mutationsprov; selftest.sh räknar raderna),
--   G. vägen som i drift: på 261:s definition (md5 5823a033...) ger 284 den väntade texten och grönt självtest.
-- Varje del körs i en egen transaktion och rullas tillbaka. Fixturerna från larm_fore_284.sql tas bort sist.
\set ON_ERROR_STOP on

-- A. Självtestet.
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_larm_utreds_inte_284() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '284: självtestet är rött: %', fel; end if;
  if n <> 6 then raise exception '284: självtestet gav % rader, väntade 6', n; end if;
end $$;
rollback;

-- B. Engångsstädningen: bara utredningar vars uppdrag inte har börjat avbryts, med sina uppdrag. Deras ärenden och
--    det öppna larmärendet stängs. Uppdrag som har tagits, körs, väntar på godkännande eller har slutat lämnas, med
--    sin utredning och sitt ärende.
\ir larm_stadning_284.sql
-- B2. Det städningen lämnade tar ordinarie svep (261) hand om, också efter 284. Ett klart resultat läses och
--     ärendet stängs av 261. Ett fallet eller avbrutet uppdrag räknas som ett misslyckat försök, och ärendet blir
--     sedan en loggrad i stället för att få en andra utredning. Uppdrag som körs lämnas också av svepet.
begin;
do $$
declare v_fel text; n int;
begin
  perform set_config('zeus.incident_261_prov', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  -- Svepet startar nya utredningar för de tio äldsta öppna ärendena; fixturerna ställs först.
  update zeus_arende set skapad_at = now() - interval '30 days'
   where signatur in ('prov284:ddl:fallet', 'prov284:merge:avbrutet');
  perform zeus_utredning_svep();
  with vantat(signatur, lage) as (values
    ('prov284:ddl:fallet',        'oppen/info/misslyckad/-/failed'),
    ('prov284:ddl:kors',          'pagar/incident/pagar/-/running'),
    ('prov284:merge:avbrutet',    'oppen/info/misslyckad/-/cancelled'),
    ('prov284:merge:godkannande', 'pagar/incident/pagar/-/waiting_approval'),
    ('prov284:merge:klart',       'stangd/incident/klar/stang/completed'),
    ('prov284:merge:tagen',       'pagar/incident/pagar/-/claimed')),
  nu as (
    select a.signatur, a.status || '/' || a.klass || '/' || u.status || '/' || coalesce(u.atgard, '-') || '/' || t.status as lage
      from zeus_arende a join zeus_utredning u on u.arende_id = a.id join agent_tasks t on t.id = u.task_id
     where a.signatur like 'prov284:%')
  select string_agg(v.signatur || ' är ' || coalesce(x.lage, 'borta') || ', väntat ' || v.lage, '; ' order by v.signatur)
    into v_fel
    from vantat v left join nu x on x.signatur = v.signatur
   where x.lage is distinct from v.lage;
  if v_fel is not null then
    raise exception '284: svepet efter städningen gav fel läge (ärende/klass/utredning/åtgärd/uppdrag): %', v_fel;
  end if;
  select count(*) into n from zeus_utredning u join zeus_arende a on a.id = u.arende_id
   where a.signatur in ('prov284:ddl:fallet', 'prov284:merge:avbrutet', 'prov284:merge:klart');
  if n <> 3 then raise exception '284: svepet lade en ny utredning på ett larmärende (% utredningar, väntade 3)', n; end if;
  select count(*) into n from zeus_arende a
   where a.signatur in ('prov284:ddl:fallet', 'prov284:merge:avbrutet') and a.underlag ? 'undantag_284'
     and a.utfall like 'Utredning 1 av % misslyckades (261)%';
  if n <> 2 then raise exception '284: % av 2 ärenden med misslyckad utredning blev loggrader med 261:s utfall', n; end if;
  if not exists (select 1 from zeus_arende a where a.signatur = 'prov284:merge:klart' and a.utfall like 'Utredd (261), stängd:%') then
    raise exception '284: det klara resultatet lästes inte av svepet';
  end if;
end $$;
rollback;

-- C. Svepet: elva gamla larmärenden och ett ärende från en annan källa. Efter två svep är alla elva loggrader
--    utan utredning, och det tolfte har nåtts (utredning startad, eller flyttat till ägaren för att ingen modell
--    kan anropas i provdatabasen).
begin;
do $$
declare i int; n int; a zeus_arende;
begin
  perform set_config('zeus.incident_261_prov', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  for i in 1..11 loop
    perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', case when i % 2 = 0 then 'ddl_vakt' else 'merge_vakt' end,
      'signatur', 'prov284:fonster:' || i, 'ansvarig', 'claude', 'rubrik', 'Prov 284: fönster ' || i,
      'beskrivning', 'Fixtur för prov 284.'));
  end loop;
  update zeus_arende set skapad_at = now() - interval '3 days' where signatur like 'prov284:fonster:%';
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov284:sist',
    'ansvarig', 'zeus', 'rubrik', 'Prov 284: annan källa efter larmen', 'beskrivning', 'Fixtur för prov 284.'));
  update zeus_arende set skapad_at = now() - interval '2 days' where signatur = 'prov284:sist';
  perform zeus_utredning_svep();
  select count(*) into n from zeus_arende where signatur like 'prov284:fonster:%' and klass = 'info';
  if n <> 10 then raise exception '284: första svepet gjorde % av 10 larmärenden till loggrader', n; end if;
  perform zeus_utredning_svep();
  select count(*) into n from zeus_arende
   where signatur like 'prov284:fonster:%' and klass = 'info' and status = 'oppen' and underlag ? 'undantag_284';
  if n <> 11 then raise exception '284: % av 11 larmärenden är öppna loggrader efter två svep', n; end if;
  if exists (select 1 from zeus_utredning u join zeus_arende x on x.id = u.arende_id where x.signatur like 'prov284:fonster:%') then
    raise exception '284: ett larmärende fick en utredning av svepet';
  end if;
  select * into a from zeus_arende where signatur = 'prov284:sist';
  if not (a.status = 'pagar' or (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%')) then
    raise exception '284: ärendet från en annan källa nåddes inte av svepet (%/%)', a.status, a.ansvarig;
  end if;
end $$;
rollback;

-- D. Idempotens: en andra körning ändrar ingen definition och stänger ingen loggrad. Ett larm som har kommit efter
--    284 och blivit en öppen loggrad ska stå kvar för köägaren, också om migreringen körs en gång till.
begin;
do $$
declare v_arende uuid;
begin
  perform set_config('zeus.incident_261_prov', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'ddl_vakt', 'signatur', 'prov284:loggrad',
    'ansvarig', 'claude', 'rubrik', 'Prov 284: loggrad före omkörning', 'beskrivning', 'Fixtur för prov 284.'));
  perform zeus_utredning_starta(v_arende, 'prov284');
  if (select klass || '/' || status from zeus_arende where id = v_arende) <> 'info/oppen' then
    raise exception '284: fixturen blev inte en öppen loggrad';
  end if;
end $$;
create temp table fore_284 as
  select md5(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure)
             || pg_get_functiondef('zeus_utredning_undantagen(text)'::regprocedure)
             || pg_get_functiondef('zeus_selftest_larm_utreds_inte_284()'::regprocedure)) as h;
\ir ../../supabase/migrations/284_larm_utreds_inte_automatiskt.sql
do $$
begin
  if (select h from fore_284) <> md5(pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure)
             || pg_get_functiondef('zeus_utredning_undantagen(text)'::regprocedure)
             || pg_get_functiondef('zeus_selftest_larm_utreds_inte_284()'::regprocedure)) then
    raise exception '284: en andra körning av migrationen ändrade något';
  end if;
  if (select klass || '/' || status from zeus_arende where signatur = 'prov284:loggrad') <> 'info/oppen' then
    raise exception '284: en andra körning av migrationen stängde en loggrad';
  end if;
end $$;
rollback;
-- 284 lägger bara till: installerad definition är längre än den sparade, nämner undantaget exakt en gång i ett
-- villkor, och allt som stod före 284 står kvar i samma ordning (den sparade texten delad vid insättningsraden).
do $$
declare
  v_nu text := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
  v_fore text := (select def from prov284_fore);
  v_ankare text := E'    return null;\n  end if;\n  -- 284 (ägarbeslut 2026-11-11)';
  v_pos int;
begin
  if v_fore is null then raise exception '284: den sparade definitionen saknas'; end if;
  if position('zeus_utredning_undantagen' in v_fore) > 0 then raise exception '284: den sparade definitionen har redan tillägget'; end if;
  if (length(v_nu) - length(replace(v_nu, 'if zeus_utredning_undantagen(a.kalla) then', ''))) / length('if zeus_utredning_undantagen(a.kalla) then') <> 1 then
    raise exception '284: villkoret finns inte exakt en gång i den installerade funktionen';
  end if;
  v_pos := position(v_ankare in v_nu);
  if v_pos = 0 then raise exception '284: tillägget står inte direkt efter den första kontrollen'; end if;
  if left(v_nu, v_pos + length(E'    return null;\n  end if;\n') - 1) <> left(v_fore, v_pos + length(E'    return null;\n  end if;\n') - 1) then
    raise exception '284: texten före tillägget har ändrats';
  end if;
  if right(v_nu, length(v_fore) - (v_pos + length(E'    return null;\n  end if;\n') - 1))
     <> right(v_fore, length(v_fore) - (v_pos + length(E'    return null;\n  end if;\n') - 1)) then
    raise exception '284: texten efter tillägget har ändrats';
  end if;
end $$;

-- E. Återställningen ger exakt den definition som fanns före 284, tar bort 284:s funktioner och gör
--    loggraderna till incidentärenden igen. Därefter går 284 att lägga på igen.
begin;
do $$
declare v_arende uuid;
begin
  perform set_config('zeus.incident_261_prov', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov284:aterstall',
    'ansvarig', 'claude', 'rubrik', 'Prov 284: loggrad före återställning', 'beskrivning', 'Fixtur för prov 284.'));
  perform zeus_utredning_starta(v_arende, 'prov284');
  if (select klass from zeus_arende where id = v_arende) <> 'info' then
    raise exception '284: fixturen blev inte en loggrad';
  end if;
end $$;
\ir ../../supabase/rollback/284_larm_utreds_inte_automatiskt.sql
do $$
begin
  if pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure) <> (select def from prov284_fore) then
    raise exception '284: återställningen gav inte exakt den definition som fanns före 284';
  end if;
  if to_regprocedure('zeus_utredning_undantagen(text)') is not null
     or to_regprocedure('zeus_selftest_larm_utreds_inte_284()') is not null then
    raise exception '284: återställningen lämnade kvar 284:s funktioner';
  end if;
  if (select klass || '/' || status || '/' || (underlag ? 'undantag_284')::text from zeus_arende where signatur = 'prov284:aterstall')
     <> 'incident/oppen/false' then
    raise exception '284: återställningen gjorde inte loggraden till ett incidentärende igen';
  end if;
end $$;
\ir ../../supabase/migrations/284_larm_utreds_inte_automatiskt.sql
do $$
declare r record; fel text := '';
begin
  for r in select * from zeus_selftest_larm_utreds_inte_284() loop
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '284: självtestet är rött efter återställning och ny körning: %', fel; end if;
end $$;
rollback;

-- G. Vägen som i drift. Produktionen har 261:s definition (md5 5823a0332eea202782cf62d09c11ecd0, läst 2026-11-11);
--    provdatabasen har 269:s, som skiljer sig med en enda rad. Här återskapas 261:s text, 284 körs på den, och
--    resultatet ska ha den md5 som räknats fram i förväg. Självtestet ska vara grönt också då.
begin;
\ir ../../supabase/rollback/284_larm_utreds_inte_automatiskt.sql
do $$
declare v_def text := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
begin
  if position(E'    perform zeus_utredning_agarfraga_269(a.id);\n' in v_def) > 0 then
    execute replace(v_def, E'    perform zeus_utredning_agarfraga_269(a.id);\n', '');
  end if;
  if (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_utredning_starta(uuid,text)'::regprocedure)
     <> '5823a0332eea202782cf62d09c11ecd0' then
    raise exception '284: kunde inte återskapa 261:s definition som den är i drift';
  end if;
end $$;
\ir ../../supabase/migrations/284_larm_utreds_inte_automatiskt.sql
do $$
declare r record; fel text := ''; v text;
begin
  select md5(p.prosrc) into v from pg_proc p where p.oid = 'zeus_utredning_starta(uuid,text)'::regprocedure;
  if v <> '6004b1d8ed8b322bd7e40af2b4cfa54b' then
    raise exception '284: på 261:s definition gav migreringen md5 %, väntade 6004b1d8ed8b322bd7e40af2b4cfa54b', v;
  end if;
  for r in select * from zeus_selftest_larm_utreds_inte_284() loop
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '284: självtestet är rött på 261:s definition: %', fel; end if;
end $$;
rollback;

-- F. Mutationsprov.
create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_larm_utreds_inte_284() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '284: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera284(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- F1. Undantaget avstängt: larmen utreds igen. Fall 1, 2 och 3 röda.
begin;
select pg_temp.mutera284('zeus_utredning_undantagen(text)', 'p_kalla in (''merge_vakt'', ''ddl_vakt'')', 'false',
                         array[1, 2, 3], 'undantaget avstängt');
rollback;
-- F2. Bara mergelarmet undantaget: fall 1 och 3 röda.
begin;
select pg_temp.mutera284('zeus_utredning_undantagen(text)', 'p_kalla in (''merge_vakt'', ''ddl_vakt'')', 'p_kalla in (''merge_vakt'')',
                         array[1, 3], 'installationslarmet inte undantaget');
rollback;
-- F3. Undantaget för brett (alla källor): fall 1 och 4 röda.
begin;
select pg_temp.mutera284('zeus_utredning_undantagen(text)', 'p_kalla in (''merge_vakt'', ''ddl_vakt'')', 'p_kalla is not null',
                         array[1, 4], 'undantaget gäller alla källor');
rollback;
-- F4. Tillägget i zeus_utredning_starta borttaget (261:s beteende): fall 2 och 3 röda.
begin;
select pg_temp.mutera284('zeus_utredning_starta(uuid,text)', 'if zeus_utredning_undantagen(a.kalla) then', 'if false then',
                         array[2, 3], 'tillägget i starta borttaget');
rollback;
-- F5. Loggraden blir inte klass info: svepet skulle välja ärendet igen. Fall 2 och 3 röda.
begin;
select pg_temp.mutera284('zeus_utredning_starta(uuid,text)', 'set klass = ''info'', uppdaterad_at = now(),', 'set uppdaterad_at = now(),',
                         array[2, 3], 'loggraden behåller klass incident');
rollback;
-- F6. Undantaget prövas före ägarkontrollen: ett ärende hos ägaren ändras. Fall 5 rött.
begin;
select pg_temp.mutera284('zeus_utredning_starta(uuid,text)',
  'if a.id is null or a.status <> ''oppen'' or a.klass = ''info'' or a.ansvarig = ''agaren''',
  'if a.id is not null and zeus_utredning_undantagen(a.kalla) then update zeus_arende set klass = ''info'', underlag = underlag || jsonb_build_object(''undantag_284'', ''x'') where id = a.id; return null; end if;
  if a.id is null or a.status <> ''oppen'' or a.klass = ''info'' or a.ansvarig = ''agaren''',
  array[5], 'undantaget före ägarkontrollen');
rollback;

-- Fixturerna från larm_fore_284.sql tas bort, så att senare prov i kedjan inte ser dem.
do $$
begin
  perform set_config('zeus.uppdrag_fn', '1', true);
  delete from agent_tasks t using zeus_utredning u, zeus_arende a
   where u.task_id = t.id and a.id = u.arende_id and a.signatur like 'prov284:%';
  perform set_config('zeus.uppdrag_fn', '', true);
  delete from zeus_arende where signatur like 'prov284:%';
  delete from zeus_sjalvandring where nyckel like 'arende:%:prov284:%';
end $$;
drop table if exists prov284_fore;
