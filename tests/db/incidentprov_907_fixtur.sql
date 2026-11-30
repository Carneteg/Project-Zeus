-- X7: gemensam fixtur för incidentprovets tre fall (tests/db/incidentprov_907.sh). Körs först i varje falls kastbara
-- kopia, i samma transaktion som fallet. Driftens inställningar för sandlådan (343): rökprovet på, målet pr, projektrepona
-- i zeus-projekt, inga nödstopp och ingen automatisk planering; platstak och månadstak höga, så att inget annat tak
-- avgör fallen.
select set_config('request.jwt.claims', '', false) is null;
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
create temp table ws as select id from zeus_workspaces where slug = 'zeus';
create temp table fore as select (select count(*) from zeus_agarbeslut where status = 'vantar') fragor,
  (select count(*) from zeus_moln_korningar) moln, (select count(*) from zeus_byggorder) ordrar,
  (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN %') planering;
