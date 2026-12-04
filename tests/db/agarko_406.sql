-- 406: beteendeprov för spärrättningen. Körs i en transaktion som rullas tillbaka (tests/db/agarko_406.sh), på en
-- driftlik bas med 403 och 404. Korten läggs som producenterna lägger dem: direkt i zeus_agarbeslut med 269:s och
-- stoppvaktens texter (så att 253:s routning och 404:s spärr körs som i drift) och genom 269:s egen funktion. Kön är
-- vyn zeus_beslutsko, som Kommandobryggan läser; ett kort syns där bara med status vantar.
\set ON_ERROR_STOP 1
begin;
create temp table prov406 (nr int, namn text, ok boolean);
create temp table id406 (namn text primary key, id uuid);
create temp table svep406 (varv int, n int);

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
-- Vattenbygget (samma id som i drift, mitt i G0).
insert into board_projects (id, name, status, phase, created_at) values
  ('6d8f06ac-8bd8-49dc-9570-92fe20ff4474', 'Dagens vattenstånd och badtemperatur (prov 406)', 'aktiv', 'Idé', now() - interval '2 days');
-- Utredningarnas ärenden, som i drift: en körning utan GitHub-kvitto (315) under och över tröskeln, ett stopp som
-- utredningen klassade som riktning (261), ett tekniskt stopp där två försök misslyckades och samma körning utan
-- kvitto sju gånger (antal 7, som 32fd1a20 i drift).
insert into zeus_arende (id, klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, underlag) values
  ('40600000-0000-4000-8000-0000000000a1', 'incident', 'moln_okvitterad', 'prov406:moln1',
   'Molnkörning utan GitHub-kvitto bokförd på sitt tak', 'Taket per körning, 2.40 kr, är bokfört.', 'agaren',
   'Kontrollera i GitHub Actions om körningen startade och vad den kostade.',
   '{"orsak": "start_uteblev", "kostnad_sek": 2.4}'),
  ('40600000-0000-4000-8000-0000000000a2', 'incident', 'moln_okvitterad', 'prov406:moln2',
   'Molnkörning utan GitHub-kvitto bokförd på sitt tak', 'Taket per körning, 6.00 kr, är bokfört.', 'agaren',
   'Kontrollera i GitHub Actions om körningen startade och vad den kostade.',
   '{"orsak": "start_uteblev", "kostnad_sek": 6.00}'),
  ('40600000-0000-4000-8000-0000000000a5', 'incident', 'moln_okvitterad', 'prov406:moln7',
   'Molnkörning utan GitHub-kvitto bokförd på sitt tak', 'Taket per körning, 2.40 kr, är bokfört (sju gånger, som 32fd1a20).',
   'agaren', 'Kontrollera i GitHub Actions om körningen startade och vad den kostade.',
   '{"orsak": "start_uteblev", "kostnad_sek": 2.4}'),
  ('40600000-0000-4000-8000-0000000000a3', 'incident', 'stoppvakt', 'prov406:riktning',
   'Zeus har stannat: prov 406 idé att bedöma', 'Felet ligger i uppdraget.', 'agaren',
   'Behöver ägaren (261, riktning): utredningen klassade stoppet som riktning.', '{}'),
  ('40600000-0000-4000-8000-0000000000a4', 'incident', 'stoppvakt', 'prov406:tekniskt',
   'Zeus har stannat: prov 406 tekniskt', 'Agenten blev inte godkänd i verifieringen.', 'zeus',
   'Zeus utreder stoppet (261): kör igen, avfärda eller rätta orsaken.', '{}');
update zeus_arende set antal = 7 where id = '40600000-0000-4000-8000-0000000000a5';
insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, atgard, orsak, utfall, avslutad_at) values
  ('40600000-0000-4000-8000-0000000000a3', 1, 'klar', 'prov406', 'prov406-modell', 5, 'agaren', 'riktning', 'Riktning.', now()),
  ('40600000-0000-4000-8000-0000000000a4', 1, 'misslyckad', 'prov406', 'prov406-modell', 5, null, null, 'Inget resultat.', now()),
  ('40600000-0000-4000-8000-0000000000a4', 2, 'misslyckad', 'prov406', 'prov406-modell', 5, null, null, 'Inget resultat.', now());
set local session_replication_role = origin;

-- 269:s kort i reservmallen (som 4ebb1233 och 50abc906 i drift; u5 är 50abc906:s efterbild).
with x as (
  insert into zeus_agarbeslut (typ, fragat_av, project_id, prioritet, kategori, bunt, rubrik, forklaring, rekommendation,
                               risk, alternativ, vid_ja, vid_nej)
  select 'ovrigt', 'zeus', null, 'hog', 'riktning', 'utredning269:' || a.id,
         'Utredning behöver ditt beslut: ' || left(a.rubrik, 160),
         'Ärende ' || a.id || '. 0 misslyckade försök. Utredningen kräver en ägaråtgärd; se ärendets verifierade underlag.',
         'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.',
         'Ärendet är olöst och beroende arbete står kvar stoppat.',
         jsonb_build_array('Prioritera manuell rättning', 'Behåll stoppet'),
         'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
         'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.'
    from zeus_arende a where a.id in ('40600000-0000-4000-8000-0000000000a1', '40600000-0000-4000-8000-0000000000a2',
                                      '40600000-0000-4000-8000-0000000000a3', '40600000-0000-4000-8000-0000000000a5')
  returning id, bunt)
insert into id406 select 'u' || right(bunt, 1), id from x;

-- Stoppvaktens kort (som 6ff40934 i drift): omförsök två gånger för vattenbygget, och de andra rekommendationerna.
create function pg_temp.stopp406(p_rubrik text, p_rek text, p_ja text, p_proj uuid) returns uuid language sql as $f$
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at,
                               rekommendation)
  values ('ovrigt', p_rubrik, 'Rekommendation: ' || p_rek || '.' || chr(10) || 'Varför: prov 406.', p_ja,
          'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.', 'stoppvakt', p_proj, 'hog',
          now() + interval '2 days', p_rek)
  returning id
$f$;
insert into id406 values
  ('s1', pg_temp.stopp406('Projektet står still: Dagens vattenstånd och badtemperatur', 'Ja – starta delen',
     'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
     '6d8f06ac-8bd8-49dc-9570-92fe20ff4474')),
  ('s2', pg_temp.stopp406('Projektet står still: Dagens vattenstånd och badtemperatur', 'Ja – starta delen',
     'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
     '6d8f06ac-8bd8-49dc-9570-92fe20ff4474')),
  ('s_moln', pg_temp.stopp406('Projektet står still: prov 406 molnbyggen', 'Nej – slå på molnbyggen först',
     'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.', null)),
  ('s_nod', pg_temp.stopp406('Projektet står still: prov 406 nödstopp', 'Nej – stäng av nödstoppet först',
     'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.', null)),
  ('s_budget', pg_temp.stopp406('Projektet står still: prov 406 budget', 'Nej – höj budgeten i Styrning först',
     'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.', null)),
  ('s_nasta', pg_temp.stopp406('Projektet har inget nästa steg: prov 406', 'Ja – låt Zeus föreslå nästa del',
     'Zeus lägger ett planeringsuppdrag som föreslår nästa del. Förslaget kommer som en ny fråga till dig.', null));

-- Cockpitens skyddade merge och planens ja.
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                               bunt, pr_nummer)
  values ('ovrigt', 'Skyddad merge: #1295 prov 406', 'Skyddad ändring i provet.', 'Läs underlaget och svara.',
          'Ditt ja sparas för denna head.', 'Ingen merge beställs.', 'cockpit_atgard', 'normal', 'mandat',
          'cockpit272:1295:' || repeat('f', 40), 1295)
  returning id)
insert into id406 select 'cockpit', id from x;
with x as (
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id)
  values ('ovrigt', 'Godkänn byggplanen för Dagens vattenstånd och badtemperatur (version 1)', 'Planen i tre delar.',
          'Planen godkänns', 'Planen görs om', 70, 'zeus', '6d8f06ac-8bd8-49dc-9570-92fe20ff4474')
  returning id)
insert into id406 select 'planja', id from x;

-- Före svepet väntar alla kort i kön (404 rör dem inte).
insert into prov406 select 1, 'före svepet: alla tolv kort väntar i kön och 404 gav inga ärenden',
  (select count(*) from zeus_beslutsko where id in (select id from id406)) = 12
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr')
  and (select count(*) from zeus_agarbeslut where id in (select id from id406 where namn like 'u%')
         and beslutsklass = 'affar' and kategori = 'riktning') = 4
  and (select kategori from zeus_agarbeslut where id = (select id from id406 where namn = 's1')) = 'aterupptagning';

insert into svep406 select 1, zeus_agarko_svep_406();
insert into svep406 select 2, zeus_agarko_svep_406();

-- ---------------------------------------------------------------- 1. utredningskorten
insert into prov406 select 2, 'en körning utan kvitto under tröskeln (antal 1, 2,40 kr): omklassificerad, ett ärende hos codex med 404:s signatur',
  (select status = 'omklassificerad' and beslutsklass = 'teknisk' and omklassificerad_skal like '%406%'
     from zeus_agarbeslut where id = (select id from id406 where namn = 'u1'))
  and not exists (select 1 from zeus_beslutsko where id = (select id from id406 where namn = 'u1'))
  and exists (select 1 from zeus_arende a where a.kalla = 'agarko_sparr'
                and a.signatur = 'agarko404:utredning269:40600000-0000-4000-8000-0000000000a1'
                and a.ansvarig = 'codex' and a.status = 'oppen' and a.antal = 1
                and a.underlag ->> 'prefix' = 'utredning269' and a.underlag ->> 'del' = '40600000-0000-4000-8000-0000000000a1'
                and a.underlag ->> 'agarbeslut_id' = (select id::text from id406 where namn = 'u1')
                and a.rubrik like 'Utredning behöver ditt beslut:%');
insert into prov406 select 3, 'ägarens riktning (som 4ebb1233), en körning på 6 kr och sju körningar à 2,40 kr (16,80 kr, som 50abc906) väntar kvar utan ärende',
  (select count(*) from zeus_beslutsko where id in (select id from id406 where namn in ('u2', 'u3', 'u5'))) = 3
  and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr'
                    and signatur in ('agarko404:utredning269:40600000-0000-4000-8000-0000000000a2',
                                     'agarko404:utredning269:40600000-0000-4000-8000-0000000000a3',
                                     'agarko404:utredning269:40600000-0000-4000-8000-0000000000a5'));

-- ---------------------------------------------------------------- 2. stoppvaktens kort
insert into prov406 select 4, 'stoppvaktens omförsök (som 6ff40934): omklassificerat, ett ärende hos claude för projektet',
  (select status = 'omklassificerad' and beslutsklass = 'teknisk' from zeus_agarbeslut where id = (select id from id406 where namn = 's1'))
  and not exists (select 1 from zeus_beslutsko where id = (select id from id406 where namn = 's1'))
  and exists (select 1 from zeus_arende a where a.kalla = 'agarko_sparr'
                and a.signatur = 'agarko406:stoppvakt:6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
                and a.ansvarig = 'claude' and a.status = 'oppen'
                and a.project_id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474'
                and a.underlag ->> 'prefix' = 'agarko406-stoppvakt');
insert into prov406 select 5, 'ett andra omförsök för samma projekt: omklassificerat, samma ärende med antal 2',
  (select status from zeus_agarbeslut where id = (select id from id406 where namn = 's2')) = 'omklassificerad'
  and (select count(*) from zeus_arende where kalla = 'agarko_sparr' and signatur like 'agarko406:stoppvakt:%') = 1
  and (select antal from zeus_arende where signatur = 'agarko406:stoppvakt:6d8f06ac-8bd8-49dc-9570-92fe20ff4474') = 2;
insert into prov406 select 6, 'molnbyggen, nödstoppet, budgeten och "inget nästa steg" väntar kvar i kön',
  (select count(*) from zeus_beslutsko where id in (select id from id406 where namn in ('s_moln', 's_nod', 's_budget', 's_nasta'))) = 4
  and (select kategori from zeus_agarbeslut where id = (select id from id406 where namn = 's_nod')) = 'nodstopp'
  and (select beslutsklass from zeus_agarbeslut where id = (select id from id406 where namn = 's_budget')) = 'affar';
insert into prov406 select 7, 'cockpit och planens ja väntar kvar; svepet gjorde tre kort till ärenden och sedan inget',
  (select count(*) from zeus_beslutsko where id in (select id from id406 where namn in ('cockpit', 'planja'))) = 2
  and (select n from svep406 where varv = 1) = 3 and (select n from svep406 where varv = 2) = 0
  and (select count(*) from zeus_arende where kalla = 'agarko_sparr') = 2;

-- ---------------------------------------------------------------- 3. 269:s egen väg
-- 269 verifierar att kortet väntar direkt efter sin insert; svepet gör det till ett ärende efteråt.
insert into id406 select 'u4', zeus_utredning_agarfraga_269('40600000-0000-4000-8000-0000000000a4');
create temp table fore269 as
  select status, beslutsklass, kategori from zeus_agarbeslut where id = (select id from id406 where namn = 'u4');
insert into svep406 select 269, zeus_agarko_svep_406();
insert into prov406 select 8, '269:s egen fråga väntar som affar när den läggs, och svepet gör den till ett ärende hos codex',
  (select id from id406 where namn = 'u4') is not null
  and (select status = 'vantar' and beslutsklass = 'affar' and kategori = 'riktning' from fore269)
  and (select n from svep406 where varv = 269) = 1
  and (select status from zeus_agarbeslut where id = (select id from id406 where namn = 'u4')) = 'omklassificerad'
  and exists (select 1 from zeus_arende where kalla = 'agarko_sparr' and ansvarig = 'codex'
                and signatur = 'agarko404:utredning269:40600000-0000-4000-8000-0000000000a4')
  and zeus_utredning_agarfraga_269('40600000-0000-4000-8000-0000000000a4') = (select id from id406 where namn = 'u4');

-- ---------------------------------------------------------------- 4. svepen stänger ärendena
select zeus_arende_uppdatera('40600000-0000-4000-8000-0000000000a1', 'lost', 'Codex kontrollerade körningen.', null, 'codex')
  is not null as uppdaterad;
insert into svep406 select 404, zeus_agarko_svep_404();
insert into prov406 select 9, '404:s svep stänger utredningens ärende när ärendet i bunten är löst (lost_av codex)',
  (select n from svep406 where varv = 404) = 1
  and (select status = 'lost' and lost_av = 'codex' from zeus_arende
        where signatur = 'agarko404:utredning269:40600000-0000-4000-8000-0000000000a1')
  and (select status from zeus_arende where signatur = 'agarko404:utredning269:40600000-0000-4000-8000-0000000000a4') = 'oppen';
set local session_replication_role = replica;
update board_projects set phase = 'Pausat' where id = '6d8f06ac-8bd8-49dc-9570-92fe20ff4474';
set local session_replication_role = origin;
insert into svep406 select 3, zeus_agarko_svep_406();
insert into prov406 select 10, '406:s svep stänger stoppvaktens ärende när projektet inte längre är aktivt (lost_av claude)',
  (select n from svep406 where varv = 3) = 0
  and (select status = 'lost' and lost_av = 'claude' and stangd_at is not null from zeus_arende
        where signatur = 'agarko406:stoppvakt:6d8f06ac-8bd8-49dc-9570-92fe20ff4474');
insert into prov406 select 11, 'vyn: codex två skapade och ett löst, claude ett skapat och löst, inga tekniska ägarfrågor',
  (select sum(skapade) = 2 and sum(losta_av_codex) = 1 and sum(oppna) = 1 and sum(agarfragor_med_tekniskt_prefix) = 0
     from zeus_tekniska_arenden_lage where part = 'codex')
  and (select sum(skapade) = 1 and sum(losta_av_claude) = 1 and sum(oppna) = 0
     from zeus_tekniska_arenden_lage where part = 'claude');

-- ---------------------------------------------------------------- 5. självtestet lämnar inga rader
create temp table fore406 as
  select (select count(*) from zeus_arende) as arenden, (select count(*) from zeus_agarbeslut) as kort,
         (select count(*) from zeus_sjalvandring) as sjalv;
create temp table test406 as select * from zeus_selftest_agarko_406();
insert into prov406 select 12, 'självtestet är grönt och lämnar inga ärenden, kort eller självändringar',
  (select count(*) = 8 and bool_and(ok) from test406)
  and (select arenden from fore406) = (select count(*) from zeus_arende)
  and (select kort from fore406) = (select count(*) from zeus_agarbeslut)
  and (select sjalv from fore406) = (select count(*) from zeus_sjalvandring);

select nr, namn, ok from prov406 order by nr;
rollback;
