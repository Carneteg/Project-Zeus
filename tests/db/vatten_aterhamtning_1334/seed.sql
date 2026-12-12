\set ON_ERROR_STOP on
begin;
\ir pgfall/forvillkor.sql
select pg_temp.krav(current_database() = 'zeus_selftest_water1334' and to_regprocedure('vault.create_secret(text,text,text,uuid)') is not null and to_regclass('supabase_migrations.schema_migrations') is null and current_setting('server_version_num')::int/10000=16,'fel lokal testdatabas');
select pg_temp.projekt('integrerad') as p \gset
insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,mandat,kommentar,kalla)
select :'p',id,500,0,0,'{}','Lokalt fryst byggmandat i prov 1334.','import' from zeus_ideer where project_id=:'p';
update zeus_installningar set varde='6' where nyckel='kritisk.kr_per_dygn';
update zeus_installningar set varde='true' where nyckel in ('bygge.planera_auto','exekverare.via_vaxel');
update zeus_installningar set varde='"zeus-projekt-kvitto-prov"' where nyckel='projekt.github_org';
insert into zeus_projekt_infra(project_id,slug,repo,team_id,status,repo_id,repo_sha)
select id,slug,'zeus-projekt-kvitto-prov/'||slug,'lokal','klar','38301232',:'sha' from board_projects where id=:'p';
select set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
select zeus_secret_save('anthropic','lokal-test','synthetic-local-anthropic',array['zeus']);
select zeus_secret_save(k,'lokal-test','synthetic-local-'||k,array['zeus']) from unnest(array['deepseek','openai','mistral','xiaomi_mimo']) k;
update zeus_workspaces set tillatna_leverantorer=array_append(tillatna_leverantorer,'mistral') where slug='zeus' and not 'mistral'=any(tillatna_leverantorer);
select set_config('request.jwt.claims','',true);
insert into agent_workers(name,enabled,capabilities) values('vatten1334',true,array['board','cloud']) returning id as w \gset
select zeus_nasta_plan_lagg(:'p','planera') as task \gset
select pg_temp.krav(:'task' is not null,'ingen riktig planeringsuppgift');
commit;
select jsonb_build_object('project',:'p','worker',:'w','task',:'task','slug',slug,'owner_questions',(select count(*) from zeus_agarbeslut where project_id=:'p')) from board_projects where id=:'p';
