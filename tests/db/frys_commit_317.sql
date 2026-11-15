-- 317: frysningen vid en riktig commit (bara i en kastbar kopia av självtestdatabasen; tests/db/selftest.sh).
-- Varje sats körs i en egen transaktion (autocommit). Ägaren svarar ja; sedan ska en ändring av bunt, av besvarad_at,
-- av fragat_av och av vart och ett av textfälten (kategori, rubrik, forklaring, rekommendation, risk, alternativ, vid_ja
-- och vid_nej; Tobias: "Ja, frys även de fälten") och av frågans grund (detaljer, kostnad_sek, lank och byggplan_id;
-- Codex P1 på #828) och av projektet falla vid commit och lämna frågan som den var, medan ja -> verkstalld går igenom
-- och committas. En andra besvarad fråga visar att ett projekt fortfarande går att ta bort: främmande nyckeln (on
-- delete set null) nollar frågans project_id vid commit, och svaret står kvar. En tredje fråga, besvarad nej, visar
-- att status inte går från nej till ja vid commit (Codex P1 på #828), också när verkställandet följer i samma
-- transaktion, och att ett verkställt nej inte blir ja.
-- selftest.sh räknar felen och läser raderna commit317:.
\set ON_ERROR_STOP off
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
  'pr_nummer', 990318001, 'bunt', 'cockpit272:990318001:' || repeat('7', 40), 'rubrik', 'Prov 317: commit',
  'forklaring', 'Syntetisk fråga i en kastbar provdatabas.', 'rekommendation', 'Endast ett syntetiskt prov.',
  'risk', 'Ingen extern effekt; provdatabasen tas bort.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
  'vid_ja', 'Inget händer.', 'vid_nej', 'Inget händer.')) as q317 \gset
update zeus_agarbeslut set detaljer = 'Prov 317: hela frågan och den citerade grunden.', kostnad_sek = 10,
  lank = 'https://github.com/Carneteg/Project-Zeus/pull/990318001' where id = :'q317';
-- En plan för främmande nyckeln på byggplan_id, lagd direkt som 185:s egna funktioner gör (projektet som SQL utan
-- inloggning; 059: bara ägaren eller SQL startar ett projekt).
select set_config('request.jwt.claims', '', false);
insert into board_projects (name, thesis, status) values ('Prov 317 plan', 'Prov för frysningen av byggplan_id.', 'aktiv')
  returning id as p317 \gset
select set_config('zeus.byggorder_fn', '1', false);
insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
  values (:'p317', 1, '[]'::jsonb, 10, repeat('a', 64), 'Prov 317: planen som ett ja godkänner.') returning id as plan317 \gset
select set_config('zeus.byggorder_fn', '', false);
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select zeus_agarbeslut_svara(:'q317', 'ja', null) is not null as svarat;
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select 'commit317_fore:' || md5(concat_ws('|', bunt, pr_nummer, typ, fragat_av, skapad_at, besvarad_at, svar, svar_av, coalesce(kategori, '-'),
  rubrik, forklaring, coalesce(rekommendation, '-'), coalesce(risk, '-'), coalesce(alternativ::text, '-'), vid_ja, vid_nej,
  coalesce(detaljer, '-'), coalesce(kostnad_sek::text, '-'), coalesce(lank, '-'), coalesce(byggplan_id::text, '-'),
  coalesce(project_id::text, '-')))
  from zeus_agarbeslut where id = :'q317';
update zeus_agarbeslut set bunt = 'cockpit272:990318001:' || repeat('8', 40) where id = :'q317';
update zeus_agarbeslut set besvarad_at = besvarad_at - interval '1 hour' where id = :'q317';
update zeus_agarbeslut set status = 'inaktuell', fragat_av = 'codex' where id = :'q317';
update zeus_agarbeslut set kategori = 'kostnad' where id = :'q317';
update zeus_agarbeslut set rubrik = rubrik || ' (ändrad)' where id = :'q317';
update zeus_agarbeslut set forklaring = forklaring || ' Ändrad efter svaret.' where id = :'q317';
update zeus_agarbeslut set rekommendation = null where id = :'q317';
update zeus_agarbeslut set risk = 'Ändrad efter svaret.' where id = :'q317';
update zeus_agarbeslut set alternativ = jsonb_build_array('Ja') where id = :'q317';
update zeus_agarbeslut set vid_ja = 'Ändrad efter svaret.' where id = :'q317';
update zeus_agarbeslut set vid_nej = 'Ändrad efter svaret.' where id = :'q317';
update zeus_agarbeslut set detaljer = 'Prov 317: omskriven grund.' where id = :'q317';
update zeus_agarbeslut set kostnad_sek = null where id = :'q317';
update zeus_agarbeslut set lank = 'https://github.com/Carneteg/Project-Zeus/pull/1' where id = :'q317';
update zeus_agarbeslut set byggplan_id = :'plan317' where id = :'q317';
update zeus_agarbeslut set project_id = :'p317' where id = :'q317';
select 'commit317_efter:' || md5(concat_ws('|', bunt, pr_nummer, typ, fragat_av, skapad_at, besvarad_at, svar, svar_av, coalesce(kategori, '-'),
  rubrik, forklaring, coalesce(rekommendation, '-'), coalesce(risk, '-'), coalesce(alternativ::text, '-'), vid_ja, vid_nej,
  coalesce(detaljer, '-'), coalesce(kostnad_sek::text, '-'), coalesce(lank, '-'), coalesce(byggplan_id::text, '-'),
  coalesce(project_id::text, '-')))
  || ':' || status from zeus_agarbeslut where id = :'q317';
select zeus_agarbeslut_verkstall(:'q317', 'verkstalld', 'Prov 317: verkställd') is not null as verkstallt;
select 'commit317_verkstalld:' || status || ':' || (verkstalld_at is not null) || ':' || resultat
  from zeus_agarbeslut where id = :'q317';
select 'commit317_vat1:' || verkstalld_at::text from zeus_agarbeslut where id = :'q317';
update zeus_agarbeslut set verkstalld_at = verkstalld_at + interval '1 second' where id = :'q317';
select 'commit317_vat2:' || verkstalld_at::text from zeus_agarbeslut where id = :'q317';
-- Projektet tas bort: frågans project_id nollas av främmande nyckeln, borttagningen committas och svaret står kvar.
select set_config('request.jwt.claims', '', false);
insert into board_projects (name, thesis, status) values ('Prov 317 borttaget', 'Prov för on delete set null.', 'aktiv')
  returning id as pb317 \gset
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
  'pr_nummer', 990318002, 'bunt', 'cockpit272:990318002:' || repeat('7', 40), 'rubrik', 'Prov 317: borttaget projekt',
  'project_id', :'pb317', 'forklaring', 'Syntetisk fråga i en kastbar provdatabas.', 'rekommendation', 'Endast ett syntetiskt prov.',
  'risk', 'Ingen extern effekt; provdatabasen tas bort.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
  'vid_ja', 'Inget händer.', 'vid_nej', 'Inget händer.')) as qb317 \gset
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select zeus_agarbeslut_svara(:'qb317', 'ja', null) is not null as svarat;
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select 'commit317_projekt_fore:' || (project_id = :'pb317') || ':' || svar from zeus_agarbeslut where id = :'qb317';
update zeus_agarbeslut set project_id = null where id = :'qb317';
select set_config('request.jwt.claims', '', false);
delete from board_projects where id = :'pb317';
select 'commit317_borttaget:' || coalesce(project_id::text, 'null') || ':' || svar || ':' || status
  || ':' || (select count(*) from board_projects where id = :'pb317') from zeus_agarbeslut where id = :'qb317';
-- Status efter ett nej (Codex P1 på #828): nej -> ja faller vid commit, både ensam och följd av verkställandet i
-- samma transaktion (nej -> ja -> verkstalld). Ett nej verkställs (nej -> verkstalld) och committas, och sedan
-- faller verkstalld -> ja. Svaret står kvar.
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
select zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
  'pr_nummer', 990318003, 'bunt', 'cockpit272:990318003:' || repeat('7', 40), 'rubrik', 'Prov 317: nej',
  'forklaring', 'Syntetisk fråga i en kastbar provdatabas.', 'rekommendation', 'Endast ett syntetiskt prov.',
  'risk', 'Ingen extern effekt; provdatabasen tas bort.', 'alternativ', jsonb_build_array('Ja', 'Nej'),
  'vid_ja', 'Inget händer.', 'vid_nej', 'Inget händer.')) as qn317 \gset
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', false);
select zeus_agarbeslut_svara(:'qn317', 'nej', null) is not null as svarat;
select set_config('request.jwt.claims', '{"role":"service_role"}', false);
update zeus_agarbeslut set status = 'ja' where id = :'qn317';
select 'commit317_nej1:' || status || ':' || svar || ':' || (verkstalld_at is null) from zeus_agarbeslut where id = :'qn317';
begin;
update zeus_agarbeslut set status = 'ja' where id = :'qn317';
select zeus_agarbeslut_verkstall(:'qn317', 'verkstalld', 'Prov 317: ett nej som verkställs som ja') is not null as verkstallt;
commit;
select 'commit317_nej2:' || status || ':' || svar || ':' || (verkstalld_at is null) from zeus_agarbeslut where id = :'qn317';
update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(), resultat = 'Prov 317: nej verkställt' where id = :'qn317';
update zeus_agarbeslut set status = 'ja' where id = :'qn317';
select 'commit317_nej3:' || status || ':' || svar || ':' || resultat from zeus_agarbeslut where id = :'qn317';
