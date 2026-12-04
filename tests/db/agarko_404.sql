-- 404: beteendeprov för spärren mot tekniska frågor i ägarens kö. Körs i en transaktion som rullas tillbaka
-- (tests/db/agarko_404.sh), på en bas med 401 och 403 som i drift. Raderna läggs som producenterna lägger dem: direkt i
-- zeus_agarbeslut (så att 253:s routning och 404:s spärr körs som i drift) och genom projektpulsen (401 med 403:s svep).
-- Kön är vyn zeus_beslutsko, som Kommandobryggan läser; ett kort syns där bara med status vantar.
\set ON_ERROR_STOP 1
begin;
create temp table prov404 (nr int, namn text, ok boolean);
create temp table id404 (namn text primary key, id uuid);

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
-- Vattenbygget (samma id som i drift, mitt i G0).
insert into board_projects (id, name, status, phase, created_at) values
  ('6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'Dagens vattenstånd och badtemperatur (prov 404)', 'aktiv', 'Idé', now() - interval '2 days');
-- Utredningarnas ärenden: ett hos ägaren och ett hos claude.
insert into zeus_arende (id, klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard) values
  ('40400000-0000-4000-8000-0000000000a1', 'incident', 'stoppvakt', 'prov404:agaren', 'Prov 404 ägarens ärende',
   'Utredningen kräver en ägaråtgärd.', 'agaren', 'Behöver ägaren (261, nyckel)'),
  ('40400000-0000-4000-8000-0000000000a2', 'incident', 'stoppvakt', 'prov404:claude', 'Prov 404 tekniskt ärende',
   'Utredningen gav inget godkänt resultat.', 'claude', 'Utred felet');
-- Osäkra anrop: b1 och b3 utan tecken (under tröskeln 5 kr), b2 med quota i felraden, b4 för självtestsramen.
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, fel, created_at)
select x.id::uuid, (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov404', 'prov404-modell', 'osaker',
       x.k, x.fel, now() - interval '5 hours'
  from (values ('40400000-0000-4000-8000-0000000000b1', 0.1805, null),
               ('40400000-0000-4000-8000-0000000000b2', 0.1801, 'HTTP 429 quota exceeded'),
               ('40400000-0000-4000-8000-0000000000b3', 0.3112, null),
               ('40400000-0000-4000-8000-0000000000b4', 0.2000, null)) x(id, k, fel);
set local session_replication_role = origin;

-- ---------------------------------------------------------------- 1. ett affärsprefix syns i kön
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, kategori, bunt)
  values ('ovrigt', 'Prov 404 tjänster', 'Projektet behöver en tjänst med kostnad per månad.', 'Skaffa kontot',
          'Planera om utan tjänsten', 'projektpuls', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'riktning',
          'projektpuls:tjanster:6d8f06ac-8bd8-49dc-9570-92fe20ff4474')
  returning id)
insert into id404 select 'tjanster', id from x;
insert into prov404 select 1, 'affärsprefixet (projektpuls:tjanster) väntar och syns i kön, inget ärende',
  (select status = 'vantar' from zeus_agarbeslut where id = (select id from id404 where namn = 'tjanster'))
  and exists (select 1 from zeus_beslutsko where id = (select id from id404 where namn = 'tjanster'))
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr');

-- ---------------------------------------------------------------- 2. ett tekniskt prefix: avstämning under tröskeln
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt)
  values ('ovrigt', 'Osäker modellkostnad att stämma av: 0.1805 kr (prov404/prov404-modell)',
          'Ett anrop utan säkert kvitto.', 'Bokför', 'Vänta', 0.1805, 'projektpuls', 'pengar_ut',
          'projektpuls:avst:40400000-0000-4000-8000-0000000000b1')
  returning id)
insert into id404 select 'avst', id from x;
insert into prov404 select 2, 'avstämningen under tröskeln: omklassificerad, inte i kön, ärende hos claude med källradens id',
  (select status = 'omklassificerad' and beslutsklass = 'teknisk' and omklassificerad_at is not null
     from zeus_agarbeslut where id = (select id from id404 where namn = 'avst'))
  and not exists (select 1 from zeus_beslutsko where id = (select id from id404 where namn = 'avst'))
  and exists (select 1 from zeus_arende a
               where a.kalla = 'agarko_sparr' and a.signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1'
                 and a.ansvarig = 'claude' and a.status = 'oppen' and a.antal = 1
                 and a.underlag ->> 'agarbeslut_id' = (select id::text from id404 where namn = 'avst')
                 and a.underlag ->> 'del' = '40400000-0000-4000-8000-0000000000b1'
                 and a.rubrik like 'Osäker modellkostnad att stämma av:%');
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt)
  values ('ovrigt', 'Osäker modellkostnad att stämma av: 0.1805 kr (prov404/prov404-modell)',
          'Samma anrop en gång till, som en producent utan dedupning.', 'Bokför', 'Vänta', 0.1805, 'projektpuls',
          'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000b1')
  returning id)
insert into id404 select 'avst2', id from x;
insert into prov404 select 3, 'en andra likadan rad: insert ... returning ger id, ett ärende med antal 2',
  (select id from id404 where namn = 'avst2') is not null
  and (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'avst2')) = 'omklassificerad'
  and (select count(*) from zeus_arende where kalla = 'agarko_sparr'
         and signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1') = 1
  and (select antal from zeus_arende where kalla = 'agarko_sparr'
         and signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1') = 2;

-- ---------------------------------------------------------------- 3. ett okänt prefix: kön och ett ärende
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt)
  values ('ovrigt', 'Prov 404 okänd producent', 'En ny väg till ägarens kö utan klass.', 'Gör det', 'Gör inte',
          'zeus', 'riktning', 'ny_producent404:1'),
         ('ovrigt', 'Prov 404 okänd producent igen', 'Samma prefix en gång till.', 'Gör det', 'Gör inte',
          'zeus', 'riktning', 'ny_producent404:2')
  returning id, bunt)
insert into id404 select 'okand' || right(bunt, 1), id from x;
insert into prov404 select 4, 'okänt prefix: väntar i kön, ett ärende om att klassen saknas (antal 2), inget frågeärende',
  (select count(*) from zeus_beslutsko where id in (select id from id404 where namn in ('okand1', 'okand2'))) = 2
  and (select antal from zeus_arende where kalla = 'agarko_sparr'
         and signatur = 'agarko404:saknar_klass:ny_producent404' and ansvarig = 'claude') = 2
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr' and signatur like 'agarko404:ny_producent404%');

-- ---------------------------------------------------------------- 4. vattenbyggets tre korttyper
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, kategori, bunt)
  values ('ovrigt', 'Dagens vattenstånd och badtemperatur: ägarens avsikt (9 frågor)', 'Nio frågor om avsikten.',
          'Svaren sparas', 'Ingenting sparas', 'zeus', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'riktning', 'agarens_avsikt')
  returning id)
insert into id404 select 'avsikt', id from x;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, bunt)
  values ('ovrigt', '⚡ Zeus Project Baseline Report: Dagens vattenstånd och badtemperatur', 'Baslinjen för projektet.',
          'Proceed', 'Adjust', 'zeus', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'baslinje')
  returning id)
insert into id404 select 'baslinje', id from x;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id)
  values ('ovrigt', 'Godkänn byggplanen för Dagens vattenstånd och badtemperatur (version 1)', 'Planen i tre delar.',
          'Planen godkänns', 'Planen görs om', 70, 'zeus', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474')
  returning id)
insert into id404 select 'planja', id from x;
insert into prov404 select 5, 'vattenbyggets avsikt, baslinje och planens ja (utan bunt) väntar och syns i kön',
  (select count(*) from zeus_agarbeslut where id in (select id from id404 where namn in ('avsikt', 'baslinje', 'planja'))
     and status = 'vantar' and beslutsklass = 'affar') = 3
  and (select count(*) from zeus_beslutsko where project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
         and id in (select id from id404 where namn in ('avsikt', 'baslinje', 'planja'))) = 3
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr' and project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474');

-- ---------------------------------------------------------------- 5. 253:s affärsbeslut och ägarens undantag
-- Ett tekniskt prefix som 253 har klassat affar (utredningens kategori riktning) passerar alltid.
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt)
  values ('ovrigt', 'Utredning behöver ditt beslut: prov 404 tekniskt', 'Två misslyckade försök.',
          'Prioritera manuell rättning', 'Behåll stoppet', 'zeus', 'riktning', 'utredning269:40400000-0000-4000-8000-0000000000a2')
  returning id)
insert into id404 select 'u_affar', id from x;
insert into prov404 select 6, 'tekniskt prefix med beslutsklass affar (253) väntar i kön, inget ärende',
  (select status = 'vantar' and beslutsklass = 'affar' from zeus_agarbeslut where id = (select id from id404 where namn = 'u_affar'))
  and exists (select 1 from zeus_beslutsko where id = (select id from id404 where namn = 'u_affar'))
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr' and signatur like 'agarko404:utredning269:%');
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt) values
  ('ovrigt', 'Osäker modellkostnad att stämma av: 5 kr', 'Lika med ägartröskeln.', 'Bokför', 'Vänta', 5,
   'projektpuls', 'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000c5'),
  ('ovrigt', 'Osäker modellkostnad att stämma av: 0.1 kr', 'Anropet finns inte i loggen.', 'Bokför', 'Vänta', 0.1,
   'projektpuls', 'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000c6'),
  ('ovrigt', 'Prov 404 nyckel för avstämningen', 'Nyckeln avvisades.', 'Rätta nyckeln', 'Vänta', null,
   'projektpuls', 'nyckel', 'projektpuls:avst:40400000-0000-4000-8000-0000000000c7')
  returning id, bunt)
insert into id404 select 'undantag_' || right(bunt, 2), id from x;
insert into prov404 select 7, 'kostnad lika med tröskeln, okänt anrop och nyckel väntar i kön; ägarens utredning är ett undantag',
  (select count(*) from zeus_beslutsko where id in (select id from id404 where namn like 'undantag\_%')) = 3
  and zeus_agarko_undantag_404('utredning269:40400000-0000-4000-8000-0000000000a1', 'pengar_ut', null)
  and not zeus_agarko_undantag_404('utredning269:40400000-0000-4000-8000-0000000000a2', 'pengar_ut', null);
-- Pulsen: 403 stämmer av b1, b3 och b4 under tröskeln utan fråga; b2 har quota i felraden, så 401 frågar ägaren.
select zeus_projektpuls_401() is not null as puls404;
insert into prov404 select 8, '403 stämde av anropen under tröskeln utan fråga; b2 med quota väntar i kön som i 403',
  (select status from zeus_agarbeslut where bunt = 'projektpuls:avst:40400000-0000-4000-8000-0000000000b2') = 'vantar'
  and exists (select 1 from zeus_beslutsko b join zeus_agarbeslut q on q.id = b.id
               where q.bunt = 'projektpuls:avst:40400000-0000-4000-8000-0000000000b2')
  and (select count(*) from zeus_vaxel_log where id in ('40400000-0000-4000-8000-0000000000b1',
     '40400000-0000-4000-8000-0000000000b3', '40400000-0000-4000-8000-0000000000b4') and status <> 'osaker') = 3
  and not exists (select 1 from zeus_agarbeslut where bunt in ('projektpuls:avst:40400000-0000-4000-8000-0000000000b3',
                                                              'projektpuls:avst:40400000-0000-4000-8000-0000000000b4'))
  and exists (select 1 from zeus_sjalvandring where vad = 'reservation'
                and nyckel = 'avstamning:40400000-0000-4000-8000-0000000000b1');

-- ---------------------------------------------------------------- 6. UPDATE till vantar och ett äldre självtest
set local session_replication_role = replica;
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, created_at)
select x.id::uuid, (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov404', 'prov404-modell', 'osaker',
       0.25, now() - interval '5 hours'
  from (values ('40400000-0000-4000-8000-0000000000d1'), ('40400000-0000-4000-8000-0000000000d2')) x(id);
set local session_replication_role = origin;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt, status)
  values ('ovrigt', 'Osäker modellkostnad att stämma av: 0.25 kr', 'Raden läggs inaktuell och öppnas igen.', 'Bokför',
          'Vänta', 0.25, 'projektpuls', 'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000d1', 'inaktuell')
  returning id)
insert into id404 select 'upd', id from x;
update zeus_agarbeslut set status = 'vantar' where id = (select id from id404 where namn = 'upd');
create function public.zeus_selftest_prov404_ram() returns uuid language plpgsql as $f$
declare v uuid;
begin
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt)
  values ('ovrigt', 'Prov 404 i ett äldre självtest', 'Självtestet prövar sin producent.', 'Bokför', 'Vänta', 0.25,
          'projektpuls', 'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000d2') returning id into v;
  return v;
end $f$;
insert into id404 select 'ram', zeus_selftest_prov404_ram();
insert into prov404 select 9, 'UPDATE till vantar spärras; en rad i ett äldre självtest väntar som förut',
  (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'upd')) = 'omklassificerad'
  and exists (select 1 from zeus_arende where kalla = 'agarko_sparr'
                and signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000d1')
  and (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'ram')) = 'vantar';

-- ---------------------------------------------------------------- 7. svepet, lost_av och vyn
-- d1 stäms av för hand (ingen självändring från 403), och ett avst-ärende vars anrop saknas i loggen.
set local session_replication_role = replica;
update zeus_vaxel_log set status = 'klar' where id = '40400000-0000-4000-8000-0000000000d1';
insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, underlag, skapad_at) values
  ('arbete', 'agarko_sparr', 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000e9', 'Prov 404 saknat anrop',
   'Anropet finns inte i loggen.', 'claude', 'Stäm av anropet',
   '{"prefix": "projektpuls:avst", "del": "40400000-0000-4000-8000-0000000000e9", "bunt": "projektpuls:avst:40400000-0000-4000-8000-0000000000e9"}',
   now() - interval '30 hours');
set local session_replication_role = origin;
-- Ett äldre självtest rullas alltid tillbaka; här blir dess rad inaktuell i stället.
update zeus_agarbeslut set status = 'inaktuell' where id = (select id from id404 where namn = 'ram');
create temp table svep404 as select 1 as varv, zeus_agarko_svep_404() as n;
insert into svep404 select 2, zeus_agarko_svep_404();
insert into prov404 select 10, 'svepet: b1 löst av zeus (403:s avstämning), d1 av claude, ärendet med saknat anrop står kvar',
  (select n from svep404 where varv = 1) = 2 and (select n from svep404 where varv = 2) = 0
  and (select status = 'lost' and lost_av = 'zeus' from zeus_arende
        where signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1')
  and (select status = 'lost' and lost_av = 'claude' from zeus_arende
        where signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000d1')
  and (select status = 'oppen' and lost_av is null from zeus_arende
        where signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000e9');
insert into prov404 select 11, 'vyn: skapade, lösta efter lost_av, öppna över 24 timmar, prefix utan klass, inga tekniska ägarfrågor',
  (select sum(skapade) = 3 and sum(losta_av_zeus) = 1 and sum(losta_av_claude) = 1 and sum(losta_av_codex) = 0
          and sum(losta_av_agaren) = 0 and sum(oppna) = 1 and sum(oppna_over_24h) = 1 and sum(prefix_utan_klass) = 1
          and sum(agarfragor_med_tekniskt_prefix) = 0
     from zeus_tekniska_arenden_lage where part = 'claude')
  and not exists (select 1 from zeus_tekniska_arenden_lage where part <> 'claude');
-- Ett ärende som codex stänger får lost_av codex av triggern, och ett öppnat ärende tömmer den.
select zeus_arende_uppdatera((select id from zeus_arende where signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000e9'),
                             'lost', 'Codex stämde av.', null, 'codex') is not null as uppdaterad;
insert into prov404 select 12, 'lost_av följer den som stänger; ärendena gav inga nya ägarfrågor',
  (select sum(losta_av_codex) = 1 and sum(oppna) = 0 from zeus_tekniska_arenden_lage where part = 'codex')
  and (select lost_av from zeus_arende where signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000e9') = 'codex'
  and not exists (select 1 from zeus_agarbeslut where bunt like 'agarko%' or rubrik like '%saknar klass%');

select nr, namn, ok from prov404 order by nr;
rollback;
