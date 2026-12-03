-- 404: beteendeprov för spärren mot tekniska frågor i ägarens kö. Körs i en transaktion som rullas tillbaka
-- (tests/db/agarko_404.sh). Raderna läggs som producenterna lägger dem: direkt i zeus_agarbeslut (så att 253:s
-- routning och 404:s spärr körs som i drift) och genom projektpulsen (401). Kön är vyn zeus_beslutsko, som
-- Kommandobryggan läser; ett kort syns där bara med status vantar.
\set ON_ERROR_STOP 1
begin;
create temp table prov404 (nr int, namn text, ok boolean);
create temp table id404 (namn text primary key, id uuid);

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
-- Vattenbygget (samma id som i drift, mitt i G0) och ett projekt för projektpulsen.
insert into board_projects (id, name, status, phase, created_at) values
  ('6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'Dagens vattenstånd och badtemperatur (prov 404)', 'aktiv', 'Idé', now() - interval '2 days');
-- Utredningarnas ärenden: ett hos ägaren (nyckel) och ett hos claude.
insert into zeus_arende (id, klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard) values
  ('40400000-0000-4000-8000-0000000000a1', 'incident', 'stoppvakt', 'prov404:agaren', 'Prov 404 ägarens ärende',
   'Utredningen kräver en ägaråtgärd.', 'agaren', 'Behöver ägaren (261, nyckel)'),
  ('40400000-0000-4000-8000-0000000000a2', 'incident', 'stoppvakt', 'prov404:claude', 'Prov 404 tekniskt ärende',
   'Utredningen gav inget godkänt resultat.', 'claude', 'Utred felet');
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, created_at)
values ('40400000-0000-4000-8000-0000000000b1', (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov404',
        'prov404-modell', 'osaker', 0.1805, now() - interval '5 hours');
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

-- ---------------------------------------------------------------- 2. ett tekniskt prefix genom projektpulsen
select zeus_projektpuls_401() is not null as puls404;
insert into id404 select 'avst', id from zeus_agarbeslut where bunt = 'projektpuls:avst:40400000-0000-4000-8000-0000000000b1';
insert into prov404 select 2, 'projektpulsens avstämning är omklassificerad och syns inte i kön',
  (select status = 'omklassificerad' and beslutsklass = 'teknisk' and omklassificerad_at is not null
     from zeus_agarbeslut where id = (select id from id404 where namn = 'avst'))
  and not exists (select 1 from zeus_beslutsko where id = (select id from id404 where namn = 'avst'))
  and not exists (select 1 from zeus_agarbeslut where bunt like 'projektpuls:avst:%' and status = 'vantar');
insert into prov404 select 3, 'ärendet hos claude med källradens id, rubrik och bunt',
  exists (select 1 from zeus_arende a
           where a.kalla = 'agarko_sparr' and a.signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1'
             and a.ansvarig = 'claude' and a.status = 'oppen' and a.antal = 1
             and a.underlag ->> 'agarbeslut_id' = (select id::text from id404 where namn = 'avst')
             and a.underlag ->> 'bunt' = 'projektpuls:avst:40400000-0000-4000-8000-0000000000b1'
             and a.rubrik like 'Osäker modellkostnad att stämma av:%'
             and a.nasta_atgard like 'Stäm av anropet%');
-- Pulsen igen frågar inte igen (raden finns), och en andra likadan rad dubblerar inte ärendet.
select zeus_projektpuls_401() is not null as puls404;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt)
  values ('ovrigt', 'Osäker modellkostnad att stämma av: 0.1805 kr (prov404/prov404-modell)',
          'Samma anrop en gång till, som en producent utan dedupning.', 'Bokför', 'Vänta', 0.1805, 'projektpuls',
          'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000b1')
  returning id)
insert into id404 select 'avst2', id from x;
insert into prov404 select 4, 'en andra likadan rad: insert ... returning ger id, ett ärende med antal 2',
  (select id from id404 where namn = 'avst2') is not null
  and (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'avst2')) = 'omklassificerad'
  and (select count(*) from zeus_arende where kalla = 'agarko_sparr'
         and signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1') = 1
  and (select antal from zeus_arende where kalla = 'agarko_sparr'
         and signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1') = 2
  and (select count(*) from zeus_agarbeslut where bunt = 'projektpuls:avst:40400000-0000-4000-8000-0000000000b1') = 2;

-- ---------------------------------------------------------------- 3. ett okänt prefix
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt)
  values ('ovrigt', 'Prov 404 okänd producent', 'En ny väg till ägarens kö utan klass.', 'Gör det', 'Gör inte',
          'zeus', 'riktning', 'ny_producent404:1')
  returning id)
insert into id404 select 'okand', id from x;
insert into prov404 select 5, 'okänt prefix: ingen ägarfråga, ett ärende för frågan och ett om att klassen saknas',
  (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'okand')) = 'omklassificerad'
  and not exists (select 1 from zeus_beslutsko where id = (select id from id404 where namn = 'okand'))
  and exists (select 1 from zeus_arende where kalla = 'agarko_sparr' and signatur = 'agarko404:ny_producent404:1'
                and ansvarig = 'claude' and underlag ->> 'klass' = 'okand')
  and exists (select 1 from zeus_arende where kalla = 'agarko_sparr'
                and signatur = 'agarko404:saknar_klass:ny_producent404' and ansvarig = 'claude');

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
insert into prov404 select 6, 'vattenbyggets avsikt, baslinje och planens ja (utan bunt) väntar och syns i kön',
  (select count(*) from zeus_agarbeslut where id in (select id from id404 where namn in ('avsikt', 'baslinje', 'planja'))
     and status = 'vantar' and beslutsklass = 'affar') = 3
  and (select count(*) from zeus_beslutsko where project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
         and id in (select id from id404 where namn in ('avsikt', 'baslinje', 'planja'))) = 3
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr' and project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474');

-- ---------------------------------------------------------------- 5. undantagen: ett affärsbeslut försvinner aldrig
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt) values
  ('ovrigt', 'Utredning behöver ditt beslut: prov 404 ägaren', 'Ärendet står hos ägaren.', 'Rätta', 'Behåll stoppet',
   'zeus', 'riktning', 'utredning269:40400000-0000-4000-8000-0000000000a1'),
  ('ovrigt', 'Utredning behöver ditt beslut: prov 404 nyckel', 'Nyckeln avvisades.', 'Rätta nyckeln', 'Behåll stoppet',
   'zeus', 'nyckel', 'utredning269:40400000-0000-4000-8000-0000000000c1'),
  ('ovrigt', 'Utredning behöver ditt beslut: prov 404 budget', 'Taket nåddes.', 'Ta ställning', 'Behåll stoppet',
   'zeus', 'budget_over_mandat', 'utredning269:40400000-0000-4000-8000-0000000000c2')
  returning id, bunt)
insert into id404 select 'u_' || right(bunt, 2), id from x;
set local session_replication_role = replica;
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, created_at)
values ('40400000-0000-4000-8000-0000000000b2', (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov404',
        'prov404-modell', 'klar', 25, now());
set local session_replication_role = origin;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, kategori, bunt)
  values ('ovrigt', 'Osäker modellkostnad att stämma av: 25 kr', 'Ett större belopp.', 'Bokför', 'Vänta', 25,
          'projektpuls', 'pengar_ut', 'projektpuls:avst:40400000-0000-4000-8000-0000000000b2')
  returning id)
insert into id404 select 'avst_stor', id from x;
insert into prov404 select 7, 'utredning hos ägaren, nyckel, budget och en kostnad över taket väntar i kön',
  (select count(*) from zeus_beslutsko where id in (select id from id404 where namn in ('u_a1', 'u_c1', 'u_c2', 'avst_stor'))) = 4
  and (select count(*) from zeus_arende where kalla = 'agarko_sparr' and signatur like 'agarko404:utredning269:%') = 0;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt)
  values ('ovrigt', 'Utredning behöver ditt beslut: prov 404 tekniskt', 'Två misslyckade försök.',
          'Prioritera manuell rättning', 'Behåll stoppet', 'zeus', 'riktning', 'utredning269:40400000-0000-4000-8000-0000000000a2')
  returning id)
insert into id404 select 'u_a2', id from x;
insert into prov404 select 8, 'en teknisk utredning (riktning, ärendet hos claude) blir ett ärende, ingen fråga',
  (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'u_a2')) = 'omklassificerad'
  and exists (select 1 from zeus_arende where kalla = 'agarko_sparr'
                and signatur = 'agarko404:utredning269:40400000-0000-4000-8000-0000000000a2' and ansvarig = 'claude');

-- ---------------------------------------------------------------- 6. UPDATE till vantar och ett äldre självtest
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt, status)
  values ('ovrigt', 'Prov 404 inaktuell utredning', 'Raden läggs inaktuell och öppnas igen.', 'Rätta', 'Behåll',
          'zeus', 'riktning', 'utredning269:40400000-0000-4000-8000-0000000000d1', 'inaktuell')
  returning id)
insert into id404 select 'upd', id from x;
update zeus_agarbeslut set status = 'vantar' where id = (select id from id404 where namn = 'upd');
create function public.zeus_selftest_prov404_ram() returns uuid language plpgsql as $f$
declare v uuid;
begin
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, kategori, bunt)
  values ('ovrigt', 'Prov 404 i ett äldre självtest', 'Självtestet prövar sin producent.', 'Rätta', 'Behåll',
          'zeus', 'riktning', 'utredning269:40400000-0000-4000-8000-0000000000d2') returning id into v;
  return v;
end $f$;
insert into id404 select 'ram', zeus_selftest_prov404_ram();
insert into prov404 select 9, 'UPDATE till vantar spärras; en rad i ett äldre självtest väntar som förut',
  (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'upd')) = 'omklassificerad'
  and exists (select 1 from zeus_arende where kalla = 'agarko_sparr'
                and signatur = 'agarko404:utredning269:40400000-0000-4000-8000-0000000000d1')
  and (select status from zeus_agarbeslut where id = (select id from id404 where namn = 'ram')) = 'vantar';

-- ---------------------------------------------------------------- 7. svepet och vyn
update zeus_arende set skapad_at = now() - interval '30 hours'
 where kalla = 'agarko_sparr' and signatur = 'agarko404:utredning269:40400000-0000-4000-8000-0000000000d1';
set local session_replication_role = replica;
update zeus_vaxel_log set status = 'klar' where id = '40400000-0000-4000-8000-0000000000b1';
update zeus_arende set status = 'lost', stangd_at = now(), utfall = 'Rättad' where id = '40400000-0000-4000-8000-0000000000a2';
set local session_replication_role = origin;
create temp table svep404 as select 1 as varv, zeus_agarko_svep_404() as n;
insert into svep404 select 2, zeus_agarko_svep_404();
insert into prov404 select 10, 'svepet stänger avstämningen och den lösta utredningen som löst av Zeus, inget annat',
  (select n from svep404 where varv = 1) = 2 and (select n from svep404 where varv = 2) = 0
  and (select status = 'lost' and utfall like 'Zeus svep 404:%' from zeus_arende
        where signatur = 'agarko404:projektpuls:avst:40400000-0000-4000-8000-0000000000b1')
  and (select status = 'lost' from zeus_arende where signatur = 'agarko404:utredning269:40400000-0000-4000-8000-0000000000a2')
  and (select status = 'oppen' from zeus_arende where signatur = 'agarko404:utredning269:40400000-0000-4000-8000-0000000000d1');
-- Ett äldre självtest rullas alltid tillbaka; här blir dess rad inaktuell i stället.
update zeus_agarbeslut set status = 'inaktuell' where id = (select id from id404 where namn = 'ram');
insert into prov404 select 11, 'vyn: skapade, lösta av Zeus, öppna över 24 timmar, prefix utan klass, inga tekniska ägarfrågor',
  (select sum(skapade) = 4 and sum(losta_av_zeus) = 2 and sum(losta_av_claude) = 0 and sum(oppna) = 2
          and sum(oppna_over_24h) = 1 and sum(prefix_utan_klass) = 1 and sum(agarfragor_med_tekniskt_prefix) = 0
     from zeus_tekniska_arenden_lage where part = 'claude')
  and not exists (select 1 from zeus_tekniska_arenden_lage where part <> 'claude');
-- Ett ärende som claude löser räknas som claudes; inget ärende blir en ägarfråga.
select zeus_arende_uppdatera((select id from zeus_arende where signatur = 'agarko404:ny_producent404:1'), 'lost',
                             'Claude klassade prefixet.');
insert into prov404 select 12, 'ett ärende som claude löser räknas som claudes; ärendena gav inga nya ägarfrågor',
  (select sum(losta_av_claude) = 1 and sum(oppna) = 1 from zeus_tekniska_arenden_lage where part = 'claude')
  and not exists (select 1 from zeus_agarbeslut where bunt like 'agarko%' or rubrik like '%saknar klass%');

select nr, namn, ok from prov404 order by nr;
rollback;
