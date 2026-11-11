-- 253: beslutskön bara för affärsbeslut och ägaråtgärder (Tobias 2026-11-06). Självtestet
-- zeus_selftest_beslutsrouting_253 ska vara grönt i alla 19 delar, och de ersatta självtesten för 217
-- (zeus_selftest_larm_217) och 246 (zeus_selftest_merge_auto_246) ska också vara gröna. Migrationen är idempotent.
-- Mutationsproven tar bort det 253 lägger till eller försvagar spärrarna (routningen, klassen, reglerna, ärendets
-- dubblettskydd, kvittot och dess oberoende, ersatta head, vakterna, mandatet och ägarens session, svaret,
-- rättigheterna); varje mutation ska ge rött i rätt prov (selftest.sh skriver ut antalet). Varje mutation görs i en egen
-- transaktion och rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; t text; fore text; efter text;
begin
  select md5(coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_arende), '')
          || coalesce((select count(*)::text from zeus_leveranskvitto), '') || coalesce((select count(*)::text from zeus_mandat), '')
          || coalesce((select string_agg(x.id::text || x.status || coalesce(x.svar, '-'), '|' order by x.id) from zeus_agarbeslut x), ''))
    into fore;
  for r in select * from zeus_selftest_beslutsrouting_253() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  foreach t in array array['zeus_selftest_larm_217', 'zeus_selftest_merge_auto_246'] loop
    for r in execute format('select * from %I()', t) loop
      if r.ok is not true then fel := fel || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
  end loop;
  select md5(coalesce((select count(*)::text from zeus_agarbeslut), '') || coalesce((select count(*)::text from zeus_arende), '')
          || coalesce((select count(*)::text from zeus_leveranskvitto), '') || coalesce((select count(*)::text from zeus_mandat), '')
          || coalesce((select string_agg(x.id::text || x.status || coalesce(x.svar, '-'), '|' order by x.id) from zeus_agarbeslut x), ''))
    into efter;
  if fel <> '' then raise exception '253: självtestet är rött: %', fel; end if;
  if n <> 19 then raise exception '253: självtestet gav % rader, väntade 19', n; end if;
  if fore <> efter then raise exception '253: självtestet lämnade frågor, ärenden, kvitton eller mandat efter sig'; end if;
end $$;
rollback;

-- Migrationen är idempotent: en andra körning ändrar inte reglerna, mandatet, definitionerna eller svaren.
begin;
create temp table fore_253 as
  select md5((select string_agg(to_jsonb(g)::text, '|' order by g.prioritet) from zeus_beslut_regel g)
             || (select count(*)::text from zeus_mandat) || (select count(*)::text from zeus_mandat_logg)
             || pg_get_functiondef('zeus_merge_vakt()'::regprocedure) || pg_get_functiondef('zeus_ddl_vakt()'::regprocedure)
             || pg_get_functiondef('zeus_agarbeslut_routning()'::regprocedure)
             || (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check')
             || coalesce((select string_agg(x.id::text || coalesce(x.svar, '-') || x.status, '|' order by x.id) from zeus_agarbeslut x), '')) as h;
\ir ../../supabase/migrations/253_beslutsrouting.sql
do $$
begin
  if (select h from fore_253) <> md5((select string_agg(to_jsonb(g)::text, '|' order by g.prioritet) from zeus_beslut_regel g)
             || (select count(*)::text from zeus_mandat) || (select count(*)::text from zeus_mandat_logg)
             || pg_get_functiondef('zeus_merge_vakt()'::regprocedure) || pg_get_functiondef('zeus_ddl_vakt()'::regprocedure)
             || pg_get_functiondef('zeus_agarbeslut_routning()'::regprocedure)
             || (select pg_get_constraintdef(oid) from pg_constraint where conname = 'zeus_sjalvandring_vad_check')
             || coalesce((select string_agg(x.id::text || coalesce(x.svar, '-') || x.status, '|' order by x.id) from zeus_agarbeslut x), '')) then
    raise exception '253: en andra körning av migrationen ändrade något';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_beslutsrouting_253() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '253: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera253(p_fn regprocedure, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- A. Routningen släpper igenom tekniska frågor (som före 253): prov 2, 3, 4 och 5 röda.
begin;
select pg_temp.mutera253('zeus_agarbeslut_routning()', 'if new.beslutsklass in (''affar'', ''agaratgard'') then', 'if true then',
                         array[2, 3, 4, 5], 'routningen av');
rollback;
-- B. Okänd klass blir en fråga: prov 2 rött.
begin;
select pg_temp.mutera253('zeus_beslut_klass(text,text,jsonb)',
                         'return jsonb_build_object(''klass'', ''teknisk'', ''arende_klass'', ''arbete'', ''kategori'', v_kat, ''regel_id'', null,',
                         'return jsonb_build_object(''klass'', ''affar'', ''arende_klass'', null, ''kategori'', v_kat, ''regel_id'', null,',
                         array[2], 'okänd klass blir en fråga');
rollback;
-- C. Stoppvaktens fråga om ett projekt utan byggbudget i mandatet (startknappen, kvar efter 252) blir teknisk: prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 31;
select pg_temp.rott('projektstarten leds om', array[5]);
rollback;
-- C2. 252:s takt-larm blir ett ärende: prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'info', ny_kategori = null where prioritet = 25;
select pg_temp.rott('takt-larmet leds om', array[5]);
rollback;
-- C3. Fri text om månadstaket (det enda penningtaket efter 252) blir teknisk: prov 17 rött.
begin;
update zeus_beslut_regel set monster = replace(monster, 'månadstak(et)?|', '') where prioritet = 91;
select pg_temp.rott('månadstaket i fri text', array[17]);
rollback;
-- D. Modellbudgeten blir teknisk: prov 6 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 30;
select pg_temp.rott('modellbudgeten leds om', array[6]);
rollback;
-- E. Fasgrinden blir teknisk: prov 7 rött (steg_begar kan inte spara begäran utan frågans id).
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 40;
select pg_temp.rott('fasgrinden leds om', array[7]);
rollback;
-- F. Ägarens egen åtgärd blir teknisk: prov 9 rött. Frågan heter "Godkänn byggplanen …" och har en kostnad, så
--    regel 43 och regel 92 skyddar den också; de stängs av här så att regel 41 prövas ensam.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 41;
update zeus_beslut_regel set aktiv = false where prioritet in (43, 92);
select pg_temp.rott('ägarens återställning leds om', array[9]);
rollback;
-- G. Stoppvaktens fel i felkön blir ett ärende som ingen kör igen (granskningen av #593, P1-2): prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 33;
select pg_temp.rott('felkön till ett ärende utan verkställare', array[5]);
rollback;
-- G2. Förbedömningens stopp blir ett ärende: prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 53;
select pg_temp.rott('förbedömningen till ett ärende', array[5]);
rollback;
-- G3. Granskningens "Byggorder stoppad" blir ett ärende: prov 5 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 44;
select pg_temp.rott('granskningens stopp till ett ärende', array[5]);
rollback;
-- H. Ingen arende_id i zeus_stoppvakt: prov 5 rött.
begin;
alter table zeus_stoppvakt disable trigger zeus_stoppvakt_arende;
select pg_temp.rott('stoppvakten utan ärende', array[5]);
rollback;
-- I. Samma incident ger ett nytt ärende varje gång: prov 4 rött.
begin;
select pg_temp.mutera253('zeus_beslut_arende_ur_fraga(jsonb,jsonb)', '|| coalesce(p_rad ->> ''project_id'', '''') || ''|'' || (p_rad ->> ''rubrik'')),',
                         '|| coalesce(p_rad ->> ''project_id'', '''') || ''|'' || (p_rad ->> ''rubrik'') || clock_timestamp()::text),',
                         array[4], 'dubbletten ger ett nytt ärende');
rollback;
-- J. skapa_v2 tappar kategorin: prov 3 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_skapa_v2(jsonb)', 'p ->> ''kategori'')  -- 253', 'null)  -- 253', array[3], 'kategorin tappas');
rollback;
-- K. Mergevakten ser inte kvittot: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_merge_vakt()', 'v_kvitto := zeus_leveranskvitto_for_merge(r.sha, r.pr_nummer);', 'v_kvitto := null;',
                         array[10], 'mergevakten utan kvitto');
rollback;
-- L. Ett kvitto med en fil i C-listan räcker: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_for_merge(text,int)', 'and cardinality(k.c_lista) = 0 and k.ersatt_at is null',
                         'and k.ersatt_at is null', array[10], 'C-listan prövas inte');
rollback;
-- M. Mergevakten ställer frågan som i 217 i stället för ärendet: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_merge_vakt()', E'      n_arenden := n_arenden + 1;\n',
                         E'      v_fraga := zeus_agarbeslut_skapa(''merge_pr'', ''Merge utanför verkställaren: PR #'' || r.pr_nummer, ''Mutation: frågan som förut.'', ''Känt i efterhand.'', ''Claude utreder.'', r.pr_nummer, null, null, ''merge_vakt'');\n      n_arenden := n_arenden + 1;\n',
                         array[10], 'frågan som förut');
rollback;
-- N. Samma leverantör för byggare och granskare godtas: prov 11 rött.
begin;
alter table zeus_leveranskvitto drop constraint zeus_leveranskvitto_oberoende;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)',
                         'if coalesce(p ->> ''byggare_leverantor'', '''') = coalesce(p ->> ''granskare_leverantor'', '''') then',
                         'if false then', array[11], 'oberoendet prövas inte');
rollback;
-- O. CI på en annan sha godtas: prov 11 rött.
begin;
alter table zeus_leveranskvitto drop constraint zeus_leveranskvitto_samma_sha;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)',
                         'if lower(coalesce(p ->> ''ci_sha'', '''')) <> v_head or lower(coalesce(p ->> ''granskning_sha'', '''')) <> v_head then',
                         'if false then', array[11], 'CI på annan sha');
rollback;
-- P. Mandatet prövas inte för kvittot: prov 11 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)', 'if not zeus_mandat_giltigt((p ->> ''mandat_id'')::bigint, ''merge'', null) then',
                         'if false then', array[11], 'mandatet prövas inte');
rollback;
-- Q. Vem som helst registrerar ett kvitto: prov 11 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)', 'if zeus_request_role() <> ''service_role'' then', 'if false then',
                         array[11], 'rollspärren för kvittot borta');
rollback;
-- R. En ny head ersätter inte det äldre kvittot: prov 12 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)',
                         'where repo = v_repo and pr_nummer = v_pr and head_sha <> v_head and merge_sha is null and ersatt_at is null;',
                         'where false;', array[12], 'ingen ersatt head');
rollback;
-- S. DDL-vakten godtar ett ja som blivit inaktuellt (granskningen av #593, P2-2): prov 13 rött.
begin;
select pg_temp.mutera253('zeus_ddl_vakt()', 'and a.svar = ''ja'' and a.status = ''ja''', 'and a.svar = ''ja''',
                         array[13], 'ett inaktuellt ja godtas');
rollback;
-- T. DDL-vakten godtar ett ja i 7 dagar som förut: prov 13 rött.
begin;
select pg_temp.mutera253('zeus_ddl_vakt()', 'interval ''24 hours''', 'interval ''7 days''', array[13], 'fönstret 7 dagar');
rollback;
-- U. Ett ärende per sats i stället för per migration: prov 13 rött.
begin;
select pg_temp.mutera253('zeus_ddl_vakt()', 'v_signatur := coalesce(''ddl:migration:'' || v_nr,', 'v_signatur := coalesce(''ddl:sats:'' || clock_timestamp() || v_nr,',
                         array[13], 'ett ärende per sats');
rollback;
-- V. Mandatet ändras utan ägarens session: prov 14 rött.
begin;
select pg_temp.mutera253('zeus_mandat_satt(jsonb)', 'if not zeus_agarens_session() then', 'if false then', array[14], 'mandatet utan ägaren');
rollback;
-- W. Ägarens claims i direkt SQL räknas som ägarens session (session_user prövas inte): prov 14 rött.
begin;
select pg_temp.mutera253('zeus_agarens_session()', 'select session_user::text = ''authenticator'' and zeus_request_role()',
                         'select zeus_request_role()', array[14], 'falska ägarclaims i direkt SQL');
rollback;
-- X. Mandatet ändras direkt i tabellen: prov 14 rött.
begin;
alter table zeus_mandat disable trigger zeus_mandat_guard;
select pg_temp.rott('mandatets spärr av', array[14]);
rollback;
-- Y. Svaret kan ändras: prov 15 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_svar_spara()', 'if old.svar is not null and (new.svar is distinct from old.svar',
                         'if false and (new.svar is distinct from old.svar', array[15], 'svaret ändras');
rollback;
-- Z. Ett svar sparas utan ägaren: prov 15 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_svar_spara()', 'and new.status in (''ja'', ''nej'') and public.is_admin() then',
                         'and new.status in (''ja'', ''nej'') then', array[15], 'svar utan ägaren');
rollback;
-- AA. Ett svar som skrivs in vid insert behålls: prov 15 rött.
begin;
select pg_temp.mutera253('zeus_agarbeslut_svar_spara()', E'    new.svar := null; new.svar_av := null;\n', '', array[15], 'påhittat svar vid insert');
rollback;
-- AB. authenticated registrerar kvitton: prov 16 rött.
begin;
grant execute on function zeus_leveranskvitto_registrera(jsonb) to authenticated;
select pg_temp.rott('authenticated registrerar kvitton', array[16]);
rollback;
-- AC. service_role skriver ärenden direkt: prov 16 rött.
begin;
grant insert on zeus_arende to service_role;
select pg_temp.rott('service_role skriver ärenden', array[16]);
rollback;
-- AD. service_role ändrar mandatet: prov 16 rött.
begin;
grant execute on function zeus_mandat_satt(jsonb) to service_role;
select pg_temp.rott('service_role kör zeus_mandat_satt', array[16]);
rollback;
-- AE. Kvittot godtas fast 246:s bedömning från GitHub motsäger det (Qodos 5): prov 10 rött.
begin;
select pg_temp.mutera253('zeus_merge_vakt()', E'if v_motsagd then\n        v_kvitto := null;', E'if false then\n        v_kvitto := null;',
                         array[10], 'motsagt kvitto godtas');
rollback;
-- AF. Ett motsagt kvitto loggas som BK-A-merge genom 246:s väg: prov 10 rött.
begin;
select pg_temp.mutera253('zeus_merge_vakt()', 'and not v_motsagd then  -- 253', 'then  -- 253', array[10], 'motsagt kvitto via 246');
rollback;
-- AG. Ett kvitto för ett annat repo godtas vid registreringen (Qodos 3): prov 11 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)', 'if v_repo <> ''Carneteg/Project-Zeus'' then', 'if false then',
                         array[11], 'annat repo');
rollback;
-- AH. Ett migrationskvitto registreras (P2-1: vägen är borttagen): prov 11 rött.
begin;
select pg_temp.mutera253('zeus_leveranskvitto_registrera(jsonb)', 'if v_atgard <> ''merge'' then', 'if false then',
                         array[11], 'migrationskvitto');
rollback;
-- AI. Ett mandat med omfånget lista godtas (Qodos 2): prov 14 rött.
begin;
select pg_temp.mutera253('zeus_mandat_satt(jsonb)',
                         'and (coalesce(p ->> ''omfang'', ''alla'') <> ''alla'' or jsonb_array_length(coalesce(p -> ''projekt_ids'', ''[]'')) > 0) then',
                         'and false then', array[14], 'omfånget lista');
rollback;
-- AJ. Regel 43 förankrad som före granskningen (P1-1): prov 17 rött.
begin;
update zeus_beslut_regel set monster = '^Godkänn (byggplanen|planen)' where prioritet = 43;
select pg_temp.rott('förankrat mönster för byggplanen', array[17]);
rollback;
-- AK. En teknisk regel gäller också en fråga med kostnad: prov 17 rött.
begin;
select pg_temp.mutera253('zeus_beslut_klass(text,text,jsonb)', 'continue when g.klass = ''teknisk'' and v_kostnad;', '',
                         array[17], 'kostnaden hoppar inte över tekniska regler');
rollback;
-- AL. Regel 92 (kostnad) av: prov 17 rött.
begin;
update zeus_beslut_regel set aktiv = false where prioritet = 92;
select pg_temp.rott('kostnadsregeln av', array[17]);
rollback;
-- AM. Historiken länkar inte stoppvaktsraden till ärendet: prov 18 rött.
begin;
select pg_temp.mutera253('zeus_beslut_historik_253()',
                         'update zeus_stoppvakt set arende_id = v_arende where agarbeslut_id = q.id and arende_id is null;', 'null;',
                         array[18], 'stoppvaktsraden utan ärende');
rollback;
-- AN. Historiken omklassificerar återupptagningsfrågor (körningstaket teknisk och undantaget borta): prov 18 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 54;
select pg_temp.mutera253('zeus_beslut_aterupptas(text,text)', 'p_fragat_av in (''stoppvakt'', ''forbedomning'', ''korningstak'')',
                         'false', array[18], 'återupptagningsfrågor omklassificeras');
rollback;
-- AO. 237:s baslinje blir ett ärende: prov 19 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 45;
select pg_temp.rott('baslinjen leds om', array[19]);
rollback;
-- AP. 237:s importhinder blir ett ärende: prov 19 rött.
begin;
update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 47;
select pg_temp.rott('importhindret leds om', array[19]);
rollback;
-- AQ. Bunten prövas inte (regel 45 tar varje fråga från zeus): prov 19 rött.
begin;
select pg_temp.mutera253('zeus_beslut_klass(text,text,jsonb)', 'continue when g.bunt is not null and g.bunt is distinct from p_payload ->> ''bunt'';', '',
                         array[19], 'bunten prövas inte');
rollback;
