-- 403: beteendeprov för svepet som stänger tekniska kort och stämmer av små osäkra modellkostnader. Körs i en
-- transaktion som rullas tillbaka (tests/db/tekniska_kort_403.sh). Fixturer för andra tabeller läggs med
-- session_replication_role = replica så att deras egna vakter inte prövas här. Svepet körs som i drift: genom pulsen
-- (zeus_projektpuls_401) med tom roll, som pg_cron.
\set ON_ERROR_STOP 1
begin;
\o /dev/null
create temp table prov403 (nr int, namn text, ok boolean);
create temp table ws403 as select (select id from zeus_workspaces where slug = 'zeus') as zeus;
select set_config('request.jwt.claims', '', true);

-- ---------------------------------------------------------------- fixturer
set local session_replication_role = replica;
-- Uppdrag: två i felkön (stoppvaktens ärende U4 står kvar), ett som har lämnat felkön (U3).
insert into agent_tasks (id, goal, status, i_felko, felko_at, felko_orsak, created_at, completed_at, workspace_id,
                         styrkontrakt_version, styrkontrakt_sha256)
select x.*, (select zeus from ws403), 'zeus-governance-v2',
       '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd' from (values
  ('40300000-0000-4000-8000-0000000000a3'::uuid, 'prov 403 lämnat felkön', 'completed', false, null::timestamptz, null::text,
   now() - interval '40 hours', now() - interval '1 hour'),
  ('40300000-0000-4000-8000-0000000000a4', 'prov 403 kvar i felkön', 'failed', true, '2026-12-02 06:02:57+00', 'x',
   now() - interval '40 hours', now() - interval '30 hours')) x;
set local session_replication_role = origin;

-- Cockpits läsningar (som 272 sparar dem i ärendets underlag) och korten.
create temp table c403 (nr int, pr_lage text, head text, kort_head text, kallor_ok boolean, kort_status text);
insert into c403 values
  (990401, 'mergad', repeat('a', 40), repeat('a', 40), true, 'vantar'),   -- mergad (merge-CI kör ännu): stängs
  (990402, 'oppen', repeat('b', 40), repeat('b', 40), true, 'vantar'),    -- öppen på samma head: står kvar
  (990403, 'oppen', repeat('d', 40), repeat('c', 40), true, 'vantar'),    -- öppen med ny head: stängs
  (990404, 'stangd', repeat('e', 40), repeat('e', 40), true, 'vantar'),   -- stängd utan merge: stängs
  (990405, 'mergad', repeat('f', 40), repeat('f', 40), false, 'vantar'),  -- läsfel: står kvar
  (990406, 'mergad', repeat('1', 40), repeat('1', 40), true, 'ja');       -- besvarat ja: rörs inte
select zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:' || nr,
         'rubrik', 'Merge #' || nr || ': prov 403', 'ansvarig', 'zeus', 'pr_nummer', nr, 'head_sha', head,
         'underlag', jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'pr_lage', pr_lage, 'kallor_ok', kallor_ok,
                                        'merge_ci', 'kor', 'kontrollerad_at', now(), 'grupp', 'nu')))
  from c403;
set local session_replication_role = replica;
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet, status, svar, svar_av,
                             besvarad_at, kategori, bunt, pr_nummer, beslutsklass)
select 'ovrigt', 'Skyddad merge: #' || nr || ' prov 403', 'Exakt kodversion: ' || kort_head, 'Du mergar själv.',
       'Ingen merge.', 'cockpit_atgard', 'normal', kort_status, case when kort_status = 'ja' then 'ja' end,
       case when kort_status = 'ja' then 'prov 403' end, case when kort_status = 'ja' then now() end, 'mandat',
       'cockpit272:' || nr || ':' || kort_head, nr, 'agaratgard'
  from c403;
-- Ett kort vars bunt pekar på en annan PR än kortets pr_nummer: rörs inte.
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet, status, kategori, bunt,
                             pr_nummer, beslutsklass)
values ('ovrigt', 'Skyddad merge: #990407 fel bunt', 'Exakt kodversion: annan', 'Du mergar själv.', 'Ingen merge.',
        'cockpit_atgard', 'normal', 'vantar', 'mandat', 'cockpit272:990401:' || repeat('a', 40), 990407, 'agaratgard');
set local session_replication_role = origin;

-- Utredningarnas ärenden: U1 löst, U2 öppet, U3 stoppvakt med uppdraget utanför felkön, U4 stoppvakt med uppdraget kvar,
-- U5 beteendevakt med grön senaste kontroll, U6 pågår.
create temp table u403 (k text, id uuid);
insert into u403 select k, zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', kalla,
    'signatur', 'prov403:' || k, 'rubrik', 'Prov 403 ' || k, 'ansvarig', 'agaren', 'underlag', underlag))
  from (values ('U1', 'sjalvtest_larm', '{}'::jsonb), ('U2', 'sjalvtest_larm', '{}'), ('U3', 'stoppvakt', '{}'),
               ('U4', 'stoppvakt', '{}'), ('U5', 'beteendevakt', '{"kontroll": "st_fyrahundratre", "vakt": 262}'),
               ('U6', 'sjalvtest_larm', '{}')) x(k, kalla, underlag);
select zeus_arende_uppdatera((select id from u403 where k = 'U1'), 'lost', 'Prov 403: löst.');
select zeus_arende_uppdatera((select id from u403 where k = 'U6'), 'pagar', 'Prov 403: en ny utredning pågår.');
set local session_replication_role = replica;
insert into zeus_stoppvakt (typ, task_id, felko_at, arende_id) values
  ('felko', '40300000-0000-4000-8000-0000000000a3', '2026-12-02 05:00:00+00', (select id from u403 where k = 'U3')),
  ('felko', '40300000-0000-4000-8000-0000000000a4', '2026-12-02 06:02:57+00', (select id from u403 where k = 'U4'));
insert into zeus_beteendevakt_logg (kontroll, status, kord_at) values
  ('st_fyrahundratre', 'fel', now() - interval '2 hours'), ('st_fyrahundratre', 'ok', now() - interval '5 minutes');
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet, status, kategori, bunt,
                             beslutsklass)
select 'ovrigt', 'Utredning behöver ditt beslut: Prov 403 ' || k, 'Ärende ' || id || '. 0 misslyckade försök.',
       'Ditt prioriteringsbeslut sparas.', 'Ärendet står kvar.', 'zeus', 'hog', 'vantar', 'riktning',
       'utredning269:' || id, 'affar'
  from u403;

-- Osäkra modellkostnader: 0,18 kr (avstäms), 10 kr (fråga), 0,20 kr med saldofel (fråga), 0,25 kr där ägaren sagt nej
-- (rörs inte), 0,31 kr med en väntande fråga från 401 (avstäms, frågan inaktuell), 0,40 kr med credits på anslutningen.
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, fel, created_at) values
  ('40300000-0000-4000-8000-0000000000b1', (select zeus from ws403), 'skriva', 'prov403', 'prov403-a', 'osaker', 0.1805,
   '264: släppt som osaker efter 93 min utan avräkning; 0.1805 kr står kvar som osäker kostnad tills ägaren stämt av (zeus_vaxel_avstam)',
   now() - interval '7 days'),
  ('40300000-0000-4000-8000-0000000000b2', (select zeus from ws403), 'skriva', 'prov403', 'prov403-a', 'osaker', 10.0000,
   'prov403-a: leverantorssvar_osakert; reservation behålls; HTTP okänd', now() - interval '6 days'),
  ('40300000-0000-4000-8000-0000000000b3', (select zeus from ws403), 'skriva', 'prov403', 'prov403-a', 'osaker', 0.2000,
   'prov403-a: insufficient_balance; HTTP 402', now() - interval '5 days'),
  ('40300000-0000-4000-8000-0000000000b4', (select zeus from ws403), 'skriva', 'prov403', 'prov403-a', 'osaker', 0.2500,
   'prov403-a: leverantorssvar_osakert', now() - interval '4 days'),
  ('40300000-0000-4000-8000-0000000000b5', (select zeus from ws403), 'skriva', 'prov403', 'prov403-a', 'osaker', 0.3112,
   'prov403-a: leverantorssvar_osakert', now() - interval '3 days'),
  ('40300000-0000-4000-8000-0000000000b6', (select zeus from ws403), 'skriva', 'prov403', 'prov403-b', 'osaker', 0.4000,
   'prov403-b: leverantorssvar_osakert', now() - interval '2 days');
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, prioritet, status, svar,
                             svar_av, besvarad_at, bunt, kategori, beslutsklass)
values ('ovrigt', 'Osäker modellkostnad att stämma av: 0.25 kr', 'Prov 403: ägaren stämmer av själv.', 'Bokför.',
        'Jag stämmer av själv.', 0.25, 'projektpuls', 'hog', 'nej', 'nej', 'prov 403', now(),
        'projektpuls:avst:40300000-0000-4000-8000-0000000000b4', 'pengar_ut', 'affar'),
       ('ovrigt', 'Osäker modellkostnad att stämma av: 0.3112 kr', 'Prov 403: väntande fråga från 401.', 'Bokför.',
        'Jag stämmer av själv.', 0.3112, 'projektpuls', 'hog', 'vantar', null, null, null,
        'projektpuls:avst:40300000-0000-4000-8000-0000000000b5', 'pengar_ut', 'affar');
insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, status, reason)
values ((select zeus from ws403), 'prov403', 'prov403-b', 'vaxel', 'skriva', 'unavailable', 'credits');
set local session_replication_role = origin;

-- ---------------------------------------------------------------- förhandsprov
insert into prov403 select 1, 'svepet kan inte köras av service_role eller en klient',
  not has_function_privilege('service_role', 'public.zeus_tekniska_kort_403()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.zeus_avstamning_auto_403(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.zeus_cockpit_kort_403()', 'EXECUTE');
do $roll$
declare v text;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  begin
    perform zeus_avstamning_auto_403('40300000-0000-4000-8000-0000000000b1');
    v := 'gick igenom';
  exception when others then
    v := case when sqlerrm like '%bara av svepet (403)%' then 'nekad' else sqlerrm end;
  end;
  perform set_config('request.jwt.claims', '', true);
  insert into prov403 values (2, 'den automatiska avstämningen nekar service_role (bara svepet): ' || v, v = 'nekad');
end $roll$;
insert into prov403 select 3, 'hindren: 0,18 kr ok, 10 kr över tröskeln, saldofel, ägarens nej, credits på anslutningen',
  zeus_avstamning_hinder_403('40300000-0000-4000-8000-0000000000b1') is null
  and zeus_avstamning_hinder_403('40300000-0000-4000-8000-0000000000b2') like '%över ägartröskeln%'
  and zeus_avstamning_hinder_403('40300000-0000-4000-8000-0000000000b3') like '%felraden%'
  and zeus_avstamning_hinder_403('40300000-0000-4000-8000-0000000000b4') like '%nej%'
  and zeus_avstamning_hinder_403('40300000-0000-4000-8000-0000000000b6') like '%anslutning%';

-- ---------------------------------------------------------------- pulsen, som pg_cron
create temp table puls403 as select zeus_projektpuls_401() as r;

-- 1. Cockpits kort
insert into prov403 select 10, 'ett mergat PR-kort stängs (inaktuellt, med skäl)',
  (select status = 'inaktuell' and resultat like 'Inaktuell (403): PR #990401 är mergad%' and verkstalld_at is not null
     from zeus_agarbeslut where bunt = 'cockpit272:990401:' || repeat('a', 40) and pr_nummer = 990401);
insert into prov403 select 11, 'ett kort för en öppen PR på samma head står kvar',
  (select status = 'vantar' and resultat is null from zeus_agarbeslut where bunt = 'cockpit272:990402:' || repeat('b', 40));
insert into prov403 select 12, 'ett kort för en äldre head av en öppen PR stängs',
  (select status = 'inaktuell' and resultat like '%ny head ' || repeat('d', 40) || '%'
     from zeus_agarbeslut where bunt = 'cockpit272:990403:' || repeat('c', 40));
insert into prov403 select 13, 'ett kort för en stängd PR stängs',
  (select status = 'inaktuell' and resultat like '%stängd utan merge%' from zeus_agarbeslut
    where bunt = 'cockpit272:990404:' || repeat('e', 40));
insert into prov403 select 14, 'en läsning med läsfel stänger inget',
  (select status = 'vantar' from zeus_agarbeslut where bunt = 'cockpit272:990405:' || repeat('f', 40));
insert into prov403 select 15, 'ett besvarat ja och ett kort med en annan PR i bunten rörs inte',
  (select status = 'ja' from zeus_agarbeslut where bunt = 'cockpit272:990406:' || repeat('1', 40))
  and (select status = 'vantar' from zeus_agarbeslut where pr_nummer = 990407 and rubrik like '%fel bunt');

-- 2. Utredningskorten
insert into prov403 select 20, 'ett utredningskort vars ärende är löst stängs',
  (select b.status = 'inaktuell' and b.resultat like 'Inaktuell (403): ärendet är löst%' from zeus_agarbeslut b
    join u403 u on b.bunt = 'utredning269:' || u.id where u.k = 'U1');
insert into prov403 select 21, 'ett utredningskort med kvarstående orsak (öppet ärende) står kvar',
  (select b.status = 'vantar' from zeus_agarbeslut b join u403 u on b.bunt = 'utredning269:' || u.id where u.k = 'U2');
insert into prov403 select 22, 'stoppvakten: uppdraget har lämnat felkön, kortet stängs; ärendet ändras inte',
  (select b.status = 'inaktuell' and b.resultat like '%lämnat felkön%' from zeus_agarbeslut b
    join u403 u on b.bunt = 'utredning269:' || u.id where u.k = 'U3')
  and (select status = 'oppen' from zeus_arende where id = (select id from u403 where k = 'U3'));
insert into prov403 select 23, 'stoppvakten: uppdraget ligger kvar i felkön, kortet står kvar',
  (select b.status = 'vantar' from zeus_agarbeslut b join u403 u on b.bunt = 'utredning269:' || u.id where u.k = 'U4');
insert into prov403 select 24, 'beteendevakten: senaste kontrollen är grön (309), kortet stängs',
  (select b.status = 'inaktuell' and b.resultat like '%grön igen (309)%' from zeus_agarbeslut b
    join u403 u on b.bunt = 'utredning269:' || u.id where u.k = 'U5');
insert into prov403 select 25, 'ett ärende där en ny utredning pågår lämnar kortet orört',
  (select b.status = 'vantar' from zeus_agarbeslut b join u403 u on b.bunt = 'utredning269:' || u.id where u.k = 'U6');

-- 3. Avstämningen
insert into prov403 select 30, 'en avstämning på 0,18 kr avslutas utan fråga: hela reservationen bokförd',
  (select status = 'klar' and kostnad_sek = 0.1805 from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b1')
  and not exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b1');
insert into prov403 select 31, 'avstämningen loggas i zeus_sjalvandring och agent_events',
  exists (select 1 from zeus_sjalvandring where vad = 'reservation'
            and nyckel = 'avstamning:40300000-0000-4000-8000-0000000000b1' and fran = 'osaker' and till = '0.1805')
  and exists (select 1 from agent_events where event_type = 'avstamning_auto_403'
                and data ->> 'anrop_id' = '40300000-0000-4000-8000-0000000000b1')
  and exists (select 1 from agent_events where event_type = 'tekniska_kort_403' and (data ->> 'avstamda')::int = 2
                and (data ->> 'cockpit')::int = 3 and (data ->> 'utredning')::int = 3 and (data ->> 'fel')::int = 0);
insert into prov403 select 32, 'en avstämning på 10 kr blir en ägarfråga som förut',
  (select status = 'osaker' from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b2')
  and exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b2'
                and status = 'vantar' and kostnad_sek = 10.0000);
insert into prov403 select 33, 'under tröskeln med saldofel eller credits på anslutningen: ägarfråga, ingen avstämning',
  (select status = 'osaker' from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b3')
  and exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b3'
                and status = 'vantar')
  and (select status = 'osaker' from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b6')
  and exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b6'
                and status = 'vantar');
insert into prov403 select 34, 'ägarens nej körs aldrig över: anropet står osäkert, ingen ny fråga',
  (select status = 'osaker' from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b4')
  and (select count(*) = 1 and bool_and(status = 'nej') from zeus_agarbeslut
        where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b4');
insert into prov403 select 35, 'ett väntande avstämningskort under tröskeln stängs av samma svep, med skäl',
  (select status = 'klar' and kostnad_sek = 0.3112 from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b5')
  and (select count(*) = 1 and bool_and(status = 'inaktuell' and resultat like 'Avstämd av projektpulsen (403)%')
         from zeus_agarbeslut where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b5');
insert into prov403 select 36, 'pulsens svar räknar inga fel', (select (r ->> 'fel')::int = 0 from puls403);

-- En andra körning: inget nytt (ingen ny fråga, ingen ny avstämning, inget kort stängs igen).
create temp table fore403 as select count(*) as n from zeus_agarbeslut;
select zeus_projektpuls_401();
insert into prov403 select 40, 'en andra körning ändrar ingenting',
  (select n from fore403) = (select count(*) from zeus_agarbeslut)
  and (select count(*) from agent_events where event_type = 'avstamning_auto_403') = 2
  and (select count(*) from agent_events where event_type = 'tekniska_kort_403') = 1;

-- Tröskeln 0 stänger av: ett nytt osäkert anrop på 0,18 kr blir en ägarfråga.
update zeus_installningar set varde = '0' where nyckel = 'projektpuls.avst_agartroskel_sek';
set local session_replication_role = replica;
insert into zeus_vaxel_log (id, workspace_id, klass, provider, model, status, kostnad_sek, fel, created_at) values
  ('40300000-0000-4000-8000-0000000000b7', (select zeus from ws403), 'skriva', 'prov403', 'prov403-a', 'osaker', 0.1805,
   'prov403-a: leverantorssvar_osakert', now() - interval '1 day');
set local session_replication_role = origin;
select zeus_projektpuls_401();
insert into prov403 select 41, 'tröskeln 0 stänger av: 0,18 kr blir en ägarfråga',
  (select status = 'osaker' from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b7')
  and exists (select 1 from zeus_agarbeslut where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b7'
                and status = 'vantar');
-- Tröskeln tillbaka: samma kort stängs och anropet stäms av vid nästa körning.
update zeus_installningar set varde = '5' where nyckel = 'projektpuls.avst_agartroskel_sek';
select zeus_projektpuls_401();
insert into prov403 select 42, 'med tröskeln 5 kr stängs det väntande kortet och anropet stäms av',
  (select status = 'klar' from zeus_vaxel_log where id = '40300000-0000-4000-8000-0000000000b7')
  and (select bool_and(status = 'inaktuell') from zeus_agarbeslut
        where bunt = 'projektpuls:avst:40300000-0000-4000-8000-0000000000b7');

-- Ett fel i svepet stoppar inte pulsen: det blir en händelse och räknas i pulsens fel.
alter function zeus_cockpit_kort_403() rename to zeus_cockpit_kort_403_borta;
create temp table felpuls403 as select zeus_projektpuls_401() as r;
alter function zeus_cockpit_kort_403_borta() rename to zeus_cockpit_kort_403;
insert into prov403 select 43, 'ett fel i en del av svepet stoppar varken svepet eller pulsen',
  exists (select 1 from agent_events where event_type = 'tekniska_kort403_fel' and data ->> 'del' = 'cockpit')
  and (select (r ->> 'fel')::int = 0 from felpuls403);

\o
select nr, ok, namn from prov403 order by nr;
rollback;
