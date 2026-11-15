-- 317: frysningen vid en riktig commit (bara i en kastbar kopia av självtestdatabasen; tests/db/selftest.sh).
-- Varje sats körs i en egen transaktion (autocommit). Ägaren svarar ja; sedan ska en ändring av bunt, av besvarad_at,
-- av fragat_av och av vart och ett av textfälten (kategori, rubrik, forklaring, rekommendation, risk, alternativ, vid_ja
-- och vid_nej; Tobias: "Ja, frys även de fälten") och av frågans grund (detaljer, kostnad_sek, lank och byggplan_id;
-- Codex P1 på #828) falla vid commit och lämna frågan som den var, medan ja -> verkstalld går igenom och committas.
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
  coalesce(detaljer, '-'), coalesce(kostnad_sek::text, '-'), coalesce(lank, '-'), coalesce(byggplan_id::text, '-')))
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
select 'commit317_efter:' || md5(concat_ws('|', bunt, pr_nummer, typ, fragat_av, skapad_at, besvarad_at, svar, svar_av, coalesce(kategori, '-'),
  rubrik, forklaring, coalesce(rekommendation, '-'), coalesce(risk, '-'), coalesce(alternativ::text, '-'), vid_ja, vid_nej,
  coalesce(detaljer, '-'), coalesce(kostnad_sek::text, '-'), coalesce(lank, '-'), coalesce(byggplan_id::text, '-')))
  || ':' || status from zeus_agarbeslut where id = :'q317';
select zeus_agarbeslut_verkstall(:'q317', 'verkstalld', 'Prov 317: verkställd') is not null as verkstallt;
select 'commit317_verkstalld:' || status || ':' || (verkstalld_at is not null) || ':' || resultat
  from zeus_agarbeslut where id = :'q317';
select 'commit317_vat1:' || verkstalld_at::text from zeus_agarbeslut where id = :'q317';
update zeus_agarbeslut set verkstalld_at = verkstalld_at + interval '1 second' where id = :'q317';
select 'commit317_vat2:' || verkstalld_at::text from zeus_agarbeslut where id = :'q317';
