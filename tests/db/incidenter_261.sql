-- 261: Zeus utreder sina egna tekniska fel (Tobias 2026-11-07). Självtestet zeus_selftest_incidenter_261 ska vara grönt
-- i alla sexton delar och lämna inget efter sig, migrationen ska gå att köra igen, och 251:s och 253:s självtester
-- (omslutna med 261:s provflagga) ska vara gröna. Mutationsproven tar bort varje regel: utredningen per ärende (annan
-- leverantör, taket, modellåset, dedupe, antalet försök, "Behöver ägaren" bara för nyckel, budget och riktning),
-- regel 2 i granskningen och förbedömningen, regel 3 (gränsen, spridningen, märkningen och betygen), stoppvaktens
-- felköfråga (regel 29), tillfälliga fel, svepet i stoppvakten, den billiga stängningen, sammanfattningen, ångra,
-- loggningen och rättigheterna. Varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet) och görs i en
-- egen transaktion som rullas tillbaka. Körs från tests/db (\ir är relativt filen).
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from zeus_arende), '') || coalesce((select count(*)::text from zeus_utredning), '')
          || coalesce((select count(*)::text from agent_tasks), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from zeus_sjalvandring), '') || coalesce((select count(*)::text from zeus_forsok), '')
          || coalesce((select string_agg(x.id::text || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into fore;
  for r in select * from zeus_selftest_incidenter_261() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_nasta_atgard_251', 'zeus_selftest_beslutsrouting_253'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select count(*)::text from zeus_arende), '') || coalesce((select count(*)::text from zeus_utredning), '')
          || coalesce((select count(*)::text from agent_tasks), '') || coalesce((select count(*)::text from zeus_agarbeslut), '')
          || coalesce((select count(*)::text from zeus_sjalvandring), '') || coalesce((select count(*)::text from zeus_forsok), '')
          || coalesce((select string_agg(x.id::text || x.status, '|' order by x.id) from zeus_byggorder x), ''))
    into efter;
  if fel <> '' then raise exception '261: självtestet är rött: %', fel; end if;
  if n <> 16 then raise exception '261: självtestet gav % rader, väntade 16', n; end if;
  if fore <> efter then raise exception '261: självtestet lämnade ärenden, utredningar, uppdrag, frågor, självändringar, försök eller ordrar efter sig'; end if;
  if (select aktiv from zeus_beslut_regel where prioritet = 29) is not true then raise exception '261: regel 29 är av efter självtesterna'; end if;
end $$;
rollback;

-- Migrationen går att köra igen: inget ändras i de kopierade funktionerna, reglerna eller inställningarna.
begin;
create temp table fore261 as
  select proname, md5(prosrc) as m from pg_proc p join pg_namespace s on s.oid = p.pronamespace
   where s.nspname = 'public' and (proname like 'zeus\_utredning%' or proname in ('zeus_byggorder_granskad', 'zeus_byggorder_forbedomning_spara',
                                   'zeus_stoppvakt', 'zeus_sjalvandring_angra', 'zeus_selftest_nasta_atgard_251', 'zeus_selftest_beslutsrouting_253'));
\ir ../../supabase/migrations/261_incidenter_utreds.sql
do $$
begin
  if exists (select 1 from fore261 f left join pg_proc p on p.proname = f.proname and md5(p.prosrc) = f.m where p.oid is null)
     or to_regprocedure('zeus_fore261_fore261_selftest_nasta_atgard_251()') is not null
     or (select count(*) from zeus_beslut_regel where prioritet = 29) <> 1 then
    raise exception '261: en andra körning ändrade funktionerna eller reglerna';
  end if;
  if exists (select 1 from zeus_selftest_incidenter_261() where ok is not true) then
    raise exception '261: självtestet är rött efter en andra körning';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_incidenter_261() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '261: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.byt(p_fn regprocedure, p_gammal text, p_ny text) returns void language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen hittar inte texten i %: %', p_fn, p_gammal; end if;
  execute replace(v_def, p_gammal, p_ny);
end $$;
create function pg_temp.mutera261(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
begin
  perform pg_temp.byt(p_fn, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Utredningen väljer en inblandad leverantör: prov 1 rött.
begin;
select pg_temp.mutera261('zeus_utredning_valj_modell(jsonb)', '     and not q.provider = any(v_lev)
', '', array[1], 'inblandad leverantör');
rollback;
-- B. Inget tak i växeln: prov 2 rött.
begin;
select pg_temp.mutera261('zeus_vaxel_zz_utredning_guard()', 'if v_spent + coalesce(new.kostnad_sek, 0) > u.tak_sek then', 'if false then',
  array[2], 'inget tak');
rollback;
-- C. Utredningen är inte låst till sin modell: prov 2 rött.
begin;
select pg_temp.mutera261('zeus_vaxel_zz_utredning_guard()', 'if (new.provider, new.model) is distinct from (u.leverantor, u.modell) then',
  'if false then', array[2], 'inget modellås');
rollback;
-- D. Ingen dedupe (en pågående utredning hindrar inte en ny): prov 1 rött.
begin;
select pg_temp.byt('zeus_utredning_starta(uuid,text)', 'u.status in (''pagar'', ''klar'', ''avbruten'')', 'u.status in (''klar'', ''avbruten'')');
select pg_temp.byt('zeus_utredning_starta(uuid,text)', 'a.status <> ''oppen''', 'a.status not in (''oppen'', ''pagar'')');
select pg_temp.byt('zeus_utredning_svep()', 'where a.status = ''oppen'' and a.klass in', 'where a.status in (''oppen'', ''pagar'') and a.klass in');
select pg_temp.mutera261('zeus_utredning_svep()', 'u.status in (''pagar'', ''klar'', ''avbruten''))', 'u.status in (''klar'', ''avbruten''))',
  array[1], 'ingen dedupe');
rollback;
-- E. Inget tak för antalet försök: prov 3 rött.
begin;
select pg_temp.byt('zeus_utredning_starta(uuid,text)', 'if v_n >= v_max then', 'if false then');
select pg_temp.mutera261('zeus_utredning_svep()', '(select count(*) from zeus_utredning u where u.arende_id = a.id)
           < least(', '0 < least(', array[3], 'obegränsade försök');
rollback;
-- F. ÄGAREN med en teknisk orsak går till ägaren: prov 4 rött.
begin;
select pg_temp.mutera261('zeus_utredning_avsluta(uuid,text,text,text,text)', 'if v_atgard = ''agaren'' and v_orsak = ''teknisk'' then',
  'if false then', array[4], 'teknisk orsak till ägaren');
rollback;
-- G. Regel 2 i granskningen borta (samma röda jobb ger en tredje rättning): prov 5 rött.
begin;
select pg_temp.mutera261('zeus_utredning_granskning(zeus_byggorder,text)', 'b.id <> o.id and b.status in (''underkand'', ''stoppad'')', 'false',
  array[5], 'regel 2 i granskningen');
rollback;
-- H. Kroken i granskningen borta: prov 5 och 7 röda.
begin;
select pg_temp.mutera261('zeus_byggorder_granskad(uuid,boolean,text)', '    v_261 := zeus_utredning_granskning(o, v_motiv);
', '', array[5, 7], 'kroken i granskningen');
rollback;
-- I. Kroken i förbedömningen borta (251:s utredningsorder med en ny byggare): prov 6 rött.
begin;
select pg_temp.mutera261('zeus_byggorder_forbedomning_spara(uuid,jsonb)', '  v_261 := zeus_utredning_forbedomning(o, p_task, b, v_agar);
', '', array[6], 'kroken i förbedömningen');
rollback;
-- J. En order som väntar på en utredning byggs ändå: prov 6 rött.
begin;
select pg_temp.mutera261('zeus_utredning_forbedomning(zeus_byggorder,uuid,jsonb,jsonb)', 'if v_hall.id is not null then', 'if false then',
  array[6], 'väntan byggs');
rollback;
-- K. Regel 3 redan vid två underkännanden: prov 8 rött.
begin;
select pg_temp.mutera261('zeus_utredning_system_ci(zeus_byggorder,text)', 'cardinality(v_ordrar) < v_antal', 'cardinality(v_ordrar) < 2',
  array[8], 'gränsen två');
rollback;
-- L. Regel 3 räcker med två delar hos en enda byggare (som före granskningen av #625): prov 8 rött.
begin;
select pg_temp.mutera261('zeus_utredning_system_ci(zeus_byggorder,text)', 'or coalesce(cardinality(v_lev), 0) < 2 then',
  'or (coalesce(cardinality(v_lev), 0) < 2 and v_delar < 2) then', array[8], 'två delar räcker');
rollback;
-- L2. Regel 3 kräver tre byggare: prov 7 rött.
begin;
select pg_temp.mutera261('zeus_utredning_system_ci(zeus_byggorder,text)', 'or coalesce(cardinality(v_lev), 0) < 2 then',
  'or coalesce(cardinality(v_lev), 0) < 3 then', array[7], 'spridningen');
rollback;
-- M. Försöken märks inte (räknas mot byggarna): prov 7 rött.
begin;
select pg_temp.mutera261('zeus_utredning_system_ci(zeus_byggorder,text)', 'where order_id = any(v_ordrar) and felsignatur = ''ci_rod''',
  'where false', array[7], 'ingen märkning');
rollback;
-- N. zeus_forsok_underkant räknar system_ci mot modellen: prov 7 rött.
begin;
select pg_temp.mutera261('zeus_forsok_underkant(text,text)', 'not in (''miljo'', ''system_ci''))  -- 261: system_ci', '<> ''miljo'')',
  array[7], 'betygen räknar system_ci');
rollback;
-- O. Nya försök för en väntande order märks inte: prov 7 rött.
begin;
select pg_temp.mutera261('zeus_forsok_systemfel()', 'if v_sig is not null then', 'if false then', array[7], 'nya försök märks inte');
rollback;
-- P. Regel 29 av (stoppvaktens felkö blir en fråga): prov 9 och 13 röda.
begin;
update zeus_beslut_regel set aktiv = false where prioritet = 29;
select pg_temp.rott('regel 29 av', array[9, 13]);
rollback;
-- Q. Tillfälliga fel känns inte igen: prov 9 rött.
begin;
select pg_temp.mutera261('zeus_utredning_tillfalligt_fel(text)', 'select coalesce(p_fel, '''') ~*', 'select false and coalesce(p_fel, '''') ~*',
  array[9], 'tillfälliga fel');
rollback;
-- R. Obegränsade omkörningar av tillfälliga fel: prov 9 rött.
begin;
select pg_temp.mutera261('zeus_utredning_tillfalligt_svep()', 'and e.event_type = ''tillfalligt_omforsok_261'') < v_max', 'and e.event_type = ''tillfalligt_omforsok_261'') < 99',
  array[9], 'obegränsade omkörningar');
rollback;
-- S. Stoppvakten kör inte svepet: prov 9 rött.
begin;
select pg_temp.mutera261('zeus_stoppvakt()', '    perform zeus_utredning_svep();
', '    null;
', array[9], 'inget svep i stoppvakten');
rollback;
-- T. Den billiga stängningen kräver inte grön CI: prov 10 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', 'and m.auto_bevis ->> ''ci'' = ''gron'' ', '', array[10], 'stängning utan grön CI');
rollback;
-- U. Dagens sammanfattning stängs av nästa svep: prov 11 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', 'and signatur <> ''sammanfattning:'' || v_dag loop', 'loop',
  array[11], 'dagens sammanfattning stängs');
rollback;
-- V. Ångra återställer inte försöken: prov 7 rött.
begin;
select pg_temp.mutera261('zeus_utredning_angra(zeus_sjalvandring)', 'update zeus_forsok set felsignatur = felsignatur_fore,',
  'update zeus_forsok set felsignatur = felsignatur,', array[7], 'ångra utan försöken');
rollback;
-- W. Kroken i ångra borta: prov 7 och 12 röda.
begin;
select pg_temp.mutera261('zeus_sjalvandring_angra(bigint)', '    return zeus_utredning_angra(s);
', '    null;
', array[7, 12], 'kroken i ångra');
rollback;
-- X. Utredningen loggas inte: prov 12 rött.
begin;
select pg_temp.mutera261('zeus_utredning_starta(uuid,text)', 'perform zeus_utredning_logga(''utredning'', a.project_id, ''utredning:'' || v_id,',
  'perform zeus_utredning_logga(''utredning'', a.project_id, ''x:'' || v_id,', array[12], 'ingen loggning');
rollback;
-- Y. En misslyckad utredning ger en fråga till ägaren: prov 13 rött.
begin;
select pg_temp.mutera261('zeus_utredning_avsluta(uuid,text,text,text,text)',
  '    -- Uppdraget lämnar felkön: svepet räknar försöket, stoppvakten frågar inte om det.
', '    perform zeus_agarbeslut_skapa_v2(jsonb_build_object(''typ'', ''ovrigt'', ''fragat_av'', ''zeus'', ''kategori'', ''nyckel'',
      ''rubrik'', ''Självtest 261: kör igen?'', ''prioritet'', ''normal'', ''forklaring'', ''En teknisk fråga om nyckeln.'',
      ''rekommendation'', ''Kör igen.'', ''risk'', ''Inget körs.'', ''alternativ'', jsonb_build_array(''Ja'', ''Nej''),
      ''vid_ja'', ''Kör igen.'', ''vid_nej'', ''Inget görs.''));
', array[13], 'teknisk fråga till ägaren');
rollback;
-- Z. Tjänsterollen når avslutet direkt: prov 16 rött.
begin;
grant execute on function zeus_utredning_avsluta(uuid, text, text, text, text) to service_role;
select pg_temp.rott('tjänsterollen når avslutet', array[16]);
rollback;
-- AA. KÖR_IGEN lägger en rättning över bygge.max_rattningar: prov 14 rött.
begin;
select pg_temp.mutera261('zeus_utredning_rattning(zeus_byggorder,uuid,text)', 'if not (o.forsok < v_max) then', 'if false then',
  array[14], 'rättning över max');
rollback;
-- AB. Bara ett öppet ärende återanvänds (ett löst inom fönstret ger en ny utredning): prov 14 rött.
begin;
select pg_temp.mutera261('zeus_utredning_system_ci(zeus_byggorder,text)',
  'and (status in (''oppen'', ''pagar'') or coalesce(stangd_at, now()) > now() - make_interval(hours => v_timmar))',
  'and status in (''oppen'', ''pagar'')', array[14], 'ingen dedupe inom fönstret');
rollback;
-- AC. Märkningen fortsätter efter ångra (släppt väntan, stängt ärende): prov 7 rött.
begin;
select pg_temp.mutera261('zeus_forsok_systemfel()', '     and h.slappt_at is null and a.status in (''oppen'', ''pagar'')
', '', array[7], 'märkning efter ångra');
rollback;
-- AD. Totaltaket i felkön går till regel 29 (ett ärende i stället för ägaren): prov 15 rött.
begin;
update zeus_beslut_regel set aktiv = false where prioritet = 26;
select pg_temp.rott('regel 26 av', array[15]);
rollback;
-- AE. En utredning som totaltaket stoppar försöker igen i stället för att gå till ägaren: prov 15 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', 'elsif coalesce(r.error, '''') ~* ''gemensamt månadstak'' then', 'elsif false then',
  array[15], 'taket till ägaren');
rollback;
-- AF. Trappan räknar inte systemfelen (skyddet mot loopar): prov 7 rött.
begin;
select pg_temp.mutera261('zeus_byggorder_trappsteg_aktuell(uuid,integer)', 'or (not zeus_incident_261_av() and felsignatur = ''system_ci''))',
  'or false)', array[7], 'trappan utan systemfel');
rollback;
-- AG. Arbetsytans lås nekar utredningens modell (Qodos fynd på #624): prov 2 rött.
begin;
select pg_temp.mutera261('zeus_vaxel_reserve_guard()', '
     and not zeus_vaxel_utredning_undantag(new.task_id, new.provider, new.model) then  -- 261', ' then', array[2], 'låset nekar utredningen');
rollback;
-- AI. Den billiga stängningen kräver inte 246:s godkända bedömning (Qodo på #625): prov 10 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', '       and m.auto_godkand is true  -- 246:s bedömning godkände mergen', '       -- 246:s bedömning godkände mergen',
  array[10], 'underkänd merge stängs');
rollback;
-- AJ. Gårdagens sammanfattning stängs bara när en ny läggs (Qodo på #625): prov 11 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', 'and signatur <> ''sammanfattning:'' || v_dag loop', 'and false loop',
  array[11], 'gammal sammanfattning står kvar');
rollback;
-- AK. Väntan släpps fast omstarten inte blev av (Qodo på #625): prov 6 rött.
begin;
select pg_temp.mutera261('zeus_utredning_slapp(bigint,text,text)', '    if not v_ok and exists (select 1 from agent_tasks t where t.id = h.task_id',
  '    if false and exists (select 1 from agent_tasks t where t.id = h.task_id', array[6], 'väntan släpps utan omstart');
rollback;
-- AL. En begärd släppning försöks bara igen när ärendet är löst (STÄNG lämnar ordern stoppad): prov 6 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', '
            or h.slapp_begard_at is not null)', ')', array[6], 'STÄNG släpps aldrig');
rollback;
-- AM. Svepet släpper med den allmänna orsaken i stället för den begärda (Qodo på #625): prov 6 rött.
begin;
select pg_temp.mutera261('zeus_utredning_svep()', 'coalesce((select x.slapp_begard_hur from zeus_utredning_hall x where x.id = r.id), ''ärendet är löst'')',
  '''ärendet är löst''', array[6], 'fel orsak vid släppningen');
rollback;
