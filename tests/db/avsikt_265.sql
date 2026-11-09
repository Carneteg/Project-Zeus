-- 265: ägarens avsikt. Självtestet zeus_selftest_avsikt_265 ska vara grönt i alla tretton delar och inte lämna något
-- efter sig, och en andra körning av migrationen ska inte ändra något. Mutationsproven tar bort det 265 lägger till
-- (prövningen av avsnittet, förbudet mot förslag, framtidsbilden, citat ur commitarna, en fråga per projekt, kategorin,
-- väntan, korten, motsägelserna, vakten, ägarens session, ägarens ord vid importen, den kända avsikten i uppdragen,
-- tolkningen av svaret, Proceed som aldrig sparar en avsikt, och granskningens rättelser); varje mutation ska ge rött i rätt prov (selftest.sh räknar raderna). Varje
-- mutation görs i en egen transaktion och rullas tillbaka. Körs med cd tests/db (\ir till migrationen).
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from agent_tasks), '')
          || coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_projekt_avsikt), '')
          || coalesce((select count(*)::text from zeus_avsikt_flagga), '') || coalesce((select count(*)::text from zeus_kanvas_kort), '')
          || coalesce((select count(*)::text from board_projects), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into fore;
  for r in select * from zeus_selftest_avsikt_265() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select count(*)::text from agent_events), '') || coalesce((select count(*)::text from agent_tasks), '')
          || coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_projekt_avsikt), '')
          || coalesce((select count(*)::text from zeus_avsikt_flagga), '') || coalesce((select count(*)::text from zeus_kanvas_kort), '')
          || coalesce((select count(*)::text from board_projects), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into efter;
  if fel <> '' then raise exception '265: självtestet är rött: %', fel; end if;
  if n <> 13 then raise exception '265: självtestet gav % rader, väntade 13', n; end if;
  if fore <> efter then raise exception '265: självtestet lämnade händelser, uppdrag, frågor, avsikter, flaggor, kort, projekt eller inställningar efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ger ingen ny mallrad, inget nytt frö och ingen ny fråga, och
-- självtesterna (265, 263 och 237) är gröna efteråt.
begin;
create temp table fore_265 as
  select (select md5(string_agg(namn || version || sha256 || kalla, '|' order by namn, version)) from zeus_promptmallar) as mall,
         (select count(*) from zeus_avsikt_fro) as fro, (select count(*) from zeus_agarbeslut) as fragor,
         (select count(*) from zeus_projekt_avsikt) as avsikt, (select count(*) from zeus_avsikt_motsagelse) as regler;
\ir ../../supabase/migrations/265_agarens_avsikt.sql
do $$
begin
  if (select mall from fore_265) <> (select md5(string_agg(namn || version || sha256 || kalla, '|' order by namn, version)) from zeus_promptmallar)
     or (select fro from fore_265) <> (select count(*) from zeus_avsikt_fro)
     or (select fragor from fore_265) <> (select count(*) from zeus_agarbeslut)
     or (select avsikt from fore_265) <> (select count(*) from zeus_projekt_avsikt)
     or (select regler from fore_265) <> (select count(*) from zeus_avsikt_motsagelse) then
    raise exception '265: en andra körning av migrationen ändrade mallarna, fröna, frågorna, avsikten eller reglerna';
  end if;
  if to_regprocedure('zeus_fore265_selftest_projektimport_237()') is null
     or exists (select 1 from pg_proc where proname = 'zeus_fore265_zeus_fore265_selftest_projektimport_237') then
    raise exception '265: 237:s självtest döptes inte om exakt en gång';
  end if;
  if exists (select 1 from zeus_selftest_avsikt_265() where ok is not true)
     or exists (select 1 from zeus_selftest_baslinje_263() where ok is not true)
     or exists (select 1 from zeus_selftest_projektimport_237() where ok is not true) then
    raise exception '265: ett självtest är rött efter en andra körning';
  end if;
end $$;
rollback;

-- p_agare: självtestet körs med ägarens session (session_user authenticator, som PostgREST); annars i direkt SQL.
create function pg_temp.rott(p_mutation text, p_fall int[], p_agare boolean default false) returns text language plpgsql as $$
declare v_rott int[];
begin
  if p_agare then
    grant execute on function zeus_selftest_avsikt_265() to authenticator;
    execute 'set local session authorization authenticator';
  end if;
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_avsikt_265() with ordinality t(test, ok, detalj, n) where ok is not true;
  if p_agare then
    execute 'reset session authorization';
  end if;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '265: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera265(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text,
                                  p_agare boolean default false) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen (%) hittar inte texten exakt en gång', p_namn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall, p_agare);
end $$;

-- A. Analysen prövar inte avsnittet: prov 3 och 4 röda.
begin;
select pg_temp.mutera265('zeus_projektanalys_ur_uppdrag()', 'if v_mall >= 3 then  -- 265', 'if false then', array[3, 4], 'ingen prövning av avsikten');
rollback;
-- B. Förslag godtas: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', 'if a::text ~* ''\mförslag'' then', 'if false then', array[4], 'förslag godtas');
rollback;
-- C. Framtidsbilden får en intäktsmodell fast avsikten är okänd: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', 'if v_okand_intakt and not', 'if false and not', array[4], 'ifylld intäktsmodell');
rollback;
-- D. Ett citat ur commitarna godtas som ägarens beslut: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', 'and u.kalla in (''repo'', ''agarfil'')', '', array[4], 'citat ur commitarna');
rollback;
-- E. Avsikten utan citat godtas: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', 'jsonb_array_length(v -> ''kallor'') not between 1 and 2', 'false',
                         array[4], 'avsikt utan citat');
rollback;
-- F. En ny fråga trots en öppen som täcker nycklarna: prov 5 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_fraga(uuid,text[])', 'if fo.agarbeslut_id is null or (v_okanda <@ fo.nycklar', 'if false and (v_okanda <@ fo.nycklar',
                         array[5], 'ingen spärr för en öppen fråga');
rollback;
-- G. Frågan utan kategorin riktning (253 klassar den då efter texten): prov 5 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_fraga(uuid,text[])', '''agarens_avsikt'', ''riktning'')', '''agarens_avsikt'', null)', array[5], 'ingen kategori');
rollback;
-- H. Frågan visar inte baslinjens läsning och citatet: prov 6 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_fragetext(text[],jsonb)', 'u := p_underlag -> n.nyckel;', 'u := null;', array[6], 'inget underlag i frågan');
rollback;
-- I. En plandel som beror på en okänd avsikt väntar inte: prov 7 rött.
begin;
select pg_temp.mutera265('zeus_byggdel_beroenden_klara(uuid,jsonb)', 'and zeus_byggdel_avsikt_hinder(p_plan, p_del) is null  -- 265', '',
                         array[7], 'ingen väntan på avsikten');
rollback;
-- J. Gapstegets beslutsklass prövas inte mot avsikten: prov 7 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_flagga_skriv(uuid,text,text,jsonb,jsonb,text)', 'if p_klass = ''A'' and b ->> ''klass'' = ''B'' then',
                         'if false then', array[7], 'ingen klassflagga');
rollback;
-- K. Ja till hemsida och adminsida ger inga kort: prov 8 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kort(zeus_projekt_avsikt)', 'if a.nyckel not in (''hemsida'', ''adminsida'') then',
                         'if true then', array[8], 'inga kort');
rollback;
-- L. Adminsidans kort skapas också när ägaren sa nej (ägarens väg): prov 12 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kort(zeus_projekt_avsikt)', 'if a.varde !~* ''^\s*ja\M'' then', 'if false then', array[12], 'kort vid nej', true);
rollback;
-- M. Motsägelserna prövas inte: prov 9 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_bedom(uuid,text,jsonb)', 'where a.varde ~* m.varde_monster and t ~* m.kort_monster', 'where false',
                         array[9], 'inga motsägelser');
rollback;
-- N. Ägarens ord gäller inte vid importen: prov 10 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_vid_import()', 'perform zeus_avsikt_fro_tillampa(new.project_id);', 'null;', array[10], 'inget frö vid importen');
rollback;
-- O. Vakten släpper en direkt skrivning: prov 11 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_guard()', E'  if coalesce(current_setting(''zeus.avsikt_fn'', true), '''') <> ''1'' then\n    raise exception ''zeus_spärr: % skrivs bara',
                         E'  if false then\n    raise exception ''zeus_spärr: % skrivs bara', array[11], 'direkt skrivning');
rollback;
-- P. zeus_avsikt_satt utan ägarens session: prov 11 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_satt(uuid,text,text,text)', 'if not zeus_agarens_session() then', 'if false then', array[11], 'satt utan session');
rollback;
-- Q. Svaret utan ägarens session: prov 12 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_svar()', 'if not zeus_agarens_session() then', 'if false then', array[12], 'svar utan session');
rollback;
-- R. Svaret tolkar inte bokstäverna (ägarens väg): prov 12 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_tolka(text[],text)', 'if m is not null and ascii(lower(m[1])) - 96', 'if false and ascii(lower(m[1])) - 96',
                         array[12], 'bokstäverna tolkas inte', true);
rollback;
-- T. Analysuppdraget och planeringen utan den kända avsikten: prov 2 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_prompt(uuid,boolean)', 'select case when zeus_avsikt_fore265() then null else', 'select case when true then null else',
                         array[2], 'ingen avsikt i uppdragen');
rollback;
-- U. Flaggan före 265 gäller alltid (omslutningarna släpper den inte): prov 1 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_fore265()', 'select coalesce(current_setting(''zeus.fore265_prov'', true), '''') = ''1''', 'select true',
                         array[1], 'flaggan alltid satt');
rollback;
-- V. Mall 3 är inte den aktiva (spärren för de äldre testerna gäller alla): prov 1 och 2 röda.
begin;
select pg_temp.mutera265('zeus_promptmall(text)', 'and (not zeus_avsikt_fore265() or namn', 'and (false or namn', array[1, 2], 'mall 3 inte aktiv');
rollback;
-- Granskningen av 265 (Qodo och Codex på PR 639), minst en mutation per rättelse:
-- W. Ett citat ur en fil som inte är ett ägar- eller grundarbeslut godtas: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', 'if not zeus_avsikt_agarkalla(p, p_omgang, k ->> ''sokvag'') then', 'if false then',
                         array[4], 'citat ur en fil som inte är ett ägarbeslut');
rollback;
-- X. Proceed befordrar baslinjens läsning till ägarens avsikt igen (den osäkra vägen före granskningen; ägarens väg): prov 13 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_ur_proceed()', 'perform zeus_avsikt_fraga(a.project_id);  -- 265: Proceed sparar aldrig en avsikt',
                         'perform zeus_avsikt_spara(a.project_id, e.k, e.v ->> ''text'', ''agaren'', left((e.v #>> ''{kallor,0,citat}'') || '' (Proceed)'', 1000)) from jsonb_each(a.rapport -> ''agarens_avsikt'') e(k, v) where jsonb_typeof(e.v) = ''object'' and not exists (select 1 from zeus_projekt_avsikt g where g.project_id = a.project_id and g.nyckel = e.k and g.status = ''gallande'');',
                         array[13], 'Proceed befordrar läsningen', true);
rollback;
-- X2. "bekräfta" tolkas inte (ordet sparas i stället för läsningen; ägarens väg): prov 12 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_svar()', 'if t.varde ~* ''^\s*bekräfta'' then', 'if false then', array[12], 'bekräfta tolkas inte', true);
rollback;
-- X3. En öppen fråga utan baslinjens underlag ersätts inte: prov 5 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_fraga(uuid,text[])', 'and zeus_avsikt_underlag(p, v_okanda) <@ fo.underlag) then', ') then',
                         array[5], 'öppen fråga utan underlag ersätts inte');
rollback;
-- Y. En ny plan med en väntande del och delar utan beror_pa godtas: prov 7 rött.
begin;
select pg_temp.mutera265('zeus_byggplan_avsikt_guard()', 'if v_utan is not null then', 'if false then', array[7], 'saknat beror_pa godtas');
rollback;
-- Z. Ett pris godtas fast intäktsmodellen är okänd: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', E'\n                             and zeus_avsikt_okand_markor(f #>> ''{intaktsmodell,pris_ungefar}'')) then',
                         ') then', array[4], 'pris när intäktsmodellen är okänd');
rollback;
-- Z2. Citatet får vara längre än mallens 150 tecken: prov 4 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kontroll(uuid,integer,jsonb,jsonb)', 'if length(c) not between 20 and 150', 'if length(c) not between 20 and 300',
                         array[4], 'citat över 150 tecken');
rollback;
-- AA. Baslinjerna prövas inte igen när avsikten ändras: prov 9 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_omvardera(uuid)', 'perform zeus_avsikt_baslinje_flaggor(a);', 'null;', array[9], 'baslinjen omvärderas inte');
rollback;
-- AB. Nej efter ja stoppar inte Zeus kort för sidan: prov 8 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_kort(zeus_projekt_avsikt)', 'and status = ''planerad'';', 'and false;', array[8], 'kortet stoppas inte vid nej');
rollback;
-- AC. Ingen paus på 7 dagar efter ägarens Nej (ägarens väg): prov 12 rött.
begin;
select pg_temp.mutera265('zeus_avsikt_fraga(uuid,text[])', E'besvarad_at > now() - interval ''7 days'') then\n    return null;', E'false) then\n    return null;',
                         array[12], 'ingen paus efter Nej', true);
rollback;

-- Regression: nio maximalt fyllda nycklar får inte kapas före bekräftelsen.
begin;
do $$
declare keys text[]; evidence jsonb; fulltext text; n record;
begin
  select array_agg(nyckel order by ordning), jsonb_object_agg(nyckel,
    jsonb_build_object('text', nyckel || repeat('t', 280), 'sokvag', 'docs/DECISIONS/' || repeat('s', 280),
                       'citat', nyckel || repeat('c', 130))) into keys, evidence from zeus_avsikt_nycklar();
  fulltext := zeus_avsikt_fragetext(keys, evidence);
  if length(fulltext) <= 4000 or length(fulltext) > 20000 then raise exception '265: maxfixturen provar inte fulltextgränsen'; end if;
  for n in select * from zeus_avsikt_nycklar() loop
    if position(n.ordning || '. ' || n.etikett || ' (' || n.nyckel || ')' in fulltext) = 0
       or position(evidence #>> array[n.nyckel, 'text'] in fulltext) = 0
       or position(evidence #>> array[n.nyckel, 'citat'] in fulltext) = 0
       or position(n.ordning || ': bekräfta' in fulltext) = 0 then
      raise exception '265: nyckel % eller dess underlag doldes', n.nyckel;
    end if;
  end loop;
end $$;
rollback;

-- Den nya servergrinden måste fånga bekräftelse av dolt underlag också genom ägarens session.
begin;
select pg_temp.mutera265('zeus_avsikt_svar()',
  $old$continue when u is null or coalesce(length(u ->> 'text'), 0) = 0
          or position(u ->> 'text' in coalesce(new.detaljer, '')) = 0;$old$,
  'continue when u is null;', array[12], 'dold tolkning kan bekräftas', true);
rollback;
