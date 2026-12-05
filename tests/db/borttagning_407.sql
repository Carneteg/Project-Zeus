-- 407: beteendeprov för borttagningen av vakterna som bara öppnar ärenden och fasgrinden. Körs i en transaktion som
-- rullas tillbaka (tests/db/borttagning_407.sh), på en driftlik bas med pg_cron:s cron.job som i drift och 407
-- installerad. Jobbens kommandon körs som pg_cron kör dem (execute av kommandot i cron.job).
\set ON_ERROR_STOP 1
begin;
create temp table prov407 (nr int, namn text, ok boolean);
-- Funktioner som går att nå från ett påslaget cron-jobb: namnen i kommandot och sedan, i flera led, varje
-- zeus_-funktion som nämns i källan till en funktion som redan går att nå.
create temp view nas407 as
  with recursive n(namn) as (
    select distinct m[1] collate "C" from cron.job j, regexp_matches(j.command, '\m(zeus_[a-z0-9_]+)\s*\(', 'g') m where j.active
    union
    select m[1] collate "C" from n join pg_proc p on p.proname = n.namn and p.pronamespace = 'public'::regnamespace,
                     regexp_matches(p.prosrc, '\m(zeus_[a-z0-9_]+)\s*\(', 'g') m)
  select namn from n;

-- ---------------------------------------------------------------- 1. jobben
insert into prov407 select 1, 'de fyra jobben är borta och de två som kör vidare finns exakt en gång, påslagna',
  not exists (select 1 from cron.job where jobname in ('zeus-takt-larm', 'zeus-underlag-larm', 'zeus-halsa-svep', 'zeus-fasgrind-svep'))
  and (select count(*) from cron.job where jobname = 'zeus-reservation-slapp-407' and schedule = '41 * * * *' and active) = 1
  and (select count(*) from cron.job where jobname = 'zeus-fraga-stada-407' and schedule = '53 * * * *' and active) = 1;

-- ---------------------------------------------------------------- 2. fasgrinden och vakterna går inte att nå från pg_cron
insert into prov407 select 2, 'fasgrinden (zeus_steg_auto) och vakterna går inte att nå från något cron-jobb, i något led',
  not exists (select 1 from nas407 where namn in ('zeus_steg_auto', 'zeus_fasgrind_svep', 'zeus_beteendevakt_kor',
                                                   'zeus_halsa_kor', 'zeus_takt_larm', 'zeus_underlag_larm_306'))
  and exists (select 1 from nas407 where namn = 'zeus_reservation_slapp')
  and exists (select 1 from nas407 where namn = 'zeus_fraga_stada')
  and exists (select 1 from nas407 where namn = 'zeus_budget_svep_400');

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
-- En reservation i växeln som aldrig avräknades (två timmar gammal, inget uppdrag): 264 släpper den som osäker.
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, created_at)
values ('40700000-0000-4000-8000-0000000000b1', (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'prov407',
        'prov407-modell', 'reserverad', 0.25, now() - interval '2 hours');
-- En väntande utredningsfråga (269) vars ärende inte finns: 341:s städning gör den inaktuell.
insert into zeus_agarbeslut (id, typ, rubrik, forklaring, vid_ja, vid_nej, status, bunt, skapad_at)
values ('40700000-0000-4000-8000-0000000000c1', 'ovrigt', 'Prov 407: utredningen', 'Prov 407: utredningens fråga.', 'Prov 407.', 'Prov 407.', 'vantar',
        'utredning269:40700000-0000-4000-8000-0000000000a9', now() - interval '1 day');
set local session_replication_role = origin;
create temp table rader407 as select (select count(*) from zeus_arende) as arenden,
                                     (select count(*) from zeus_agarbeslut) as fragor,
                                     (select count(*) from board_phase_log) as faser;

-- ---------------------------------------------------------------- 3–4. nödstoppet stoppar båda som förut
update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
do $$ begin
  execute (select command from cron.job where jobname = 'zeus-reservation-slapp-407');
  execute (select command from cron.job where jobname = 'zeus-fraga-stada-407');
end $$;
insert into prov407 select 3, 'vid nödstopp släpps ingen reservation (som i beteendevakten)',
  (select status from zeus_vaxel_log where id = '40700000-0000-4000-8000-0000000000b1') = 'reserverad';
insert into prov407 select 4, 'vid nödstopp städas inte beslutskön (som i hälsosvepet)',
  (select status from zeus_agarbeslut where id = '40700000-0000-4000-8000-0000000000c1') = 'vantar';
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';

-- ---------------------------------------------------------------- 5–6. utan nödstopp går de som förut
do $$ begin
  execute (select command from cron.job where jobname = 'zeus-reservation-slapp-407');
  execute (select command from cron.job where jobname = 'zeus-fraga-stada-407');
end $$;
insert into prov407 select 5, 'jobbet på minut 41 släpper den stillastående reservationen som osäker (264) med självändringen',
  (select status from zeus_vaxel_log where id = '40700000-0000-4000-8000-0000000000b1') = 'osaker'
  and exists (select 1 from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:40700000-0000-4000-8000-0000000000b1');
insert into prov407 select 6, 'jobbet på minut 53 gör den inaktuella utredningsfrågan inaktuell (341)',
  (select status || ':' || resultat from zeus_agarbeslut where id = '40700000-0000-4000-8000-0000000000c1')
  like 'inaktuell:Inaktuell (341, utredning269): %';

-- ---------------------------------------------------------------- 7. inga nya ärenden, frågor eller fasbyten
insert into prov407 select 7, 'jobben öppnar inga ärenden, ställer inga frågor och byter ingen fas',
  (select count(*) from zeus_arende) = arenden and (select count(*) from zeus_agarbeslut) = fragor
  and (select count(*) from board_phase_log) = faser
  from rader407;

-- ---------------------------------------------------------------- 8. 262:s omskrivna prov 17 låser borttagningen
insert into prov407 select 8, '262:s prov 17 är grönt utan vakten i pg_cron',
  (select ok from zeus_selftest_beteende_262() where test like '17.%');
select cron.schedule('prov-407-vakten', '41 * * * *', 'select zeus_beteendevakt_kor()');
insert into prov407 select 9, '262:s prov 17 blir rött om ett cron-jobb åter kör vakten',
  (select not ok and detalj like '%(407)' from zeus_selftest_beteende_262() where test like '17.%');
select cron.unschedule('prov-407-vakten');
select cron.schedule('prov-407-fasen', '41 * * * *', 'select zeus_fasgrind_svep()');
insert into prov407 select 10, '262:s prov 17 blir rött om ett cron-jobb åter kör fasgrinden, och 407:s självtest likaså',
  (select not ok from zeus_selftest_beteende_262() where test like '17.%')
  and (select not ok from zeus_selftest_borttagning_407() where test like '2.%');
select cron.unschedule('prov-407-fasen');

-- ---------------------------------------------------------------- 11. funktionerna finns kvar och går att köra direkt
insert into prov407 select 11, 'de avstängda funktionerna finns kvar: takten under gränsen ger inget larm, och fasgrinden kan köras',
  zeus_takt_larm() is null and zeus_fasgrind_svep() >= 0;

select nr, namn, ok from prov407 order by nr;
rollback;
