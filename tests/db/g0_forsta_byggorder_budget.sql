-- Körs enbart i första orderns nätlösa databas. Lämna 10 kr till samma order.
begin;
select zeus_projekt_budget_400(:'p'::uuid) - zeus_projekt_atagande_400(:'p'::uuid) - 10 as kostnad \gset
set local zeus.projekt_fn = '1';
set local zeus.moln_bygge_uppdrag = '1';
insert into agent_tasks (goal, status, workspace_id, projekt_id, projekt_typ)
values ('[TEXTLÄGE] [PROJEKT] Simulerad tidigare byggkostnad', 'pending',
        (select id from zeus_workspaces where slug = 'projekt'), :'p'::uuid, 'bygg')
returning id as arbete \gset
set local zeus.moln_bygge_uppdrag = '';
set local zeus.projekt_fn = '';
update agent_tasks set status = 'completed', cost_sek = :'kostnad'::numeric where id = :'arbete'::uuid;

select zeus_budget_svep_400() as forsta_svep \gset
select zeus_budget_svep_400() as andra_svep \gset
select jsonb_build_object(
    'brist', zeus_order_budgetbrist_400(o.id),
    'vantar', zeus_byggorder_vantar(o.id),
    'order_vald', zeus_moln_nasta_bygge() is not distinct from o.id,
    'fragor', (select count(*) from zeus_agarbeslut where project_id = o.project_id and bunt = 'budget400'),
    'efterfragat_belopp', (select kostnad_sek from zeus_agarbeslut
                          where project_id = o.project_id and bunt = 'budget400' and status = 'vantar'))
from zeus_byggorder o where o.id = :'o'::uuid and o.project_id = :'p'::uuid;
rollback;
