-- Strukturerat avtryck på just A. Läsning medan A är radlåst ska också fungera.
select jsonb_build_object(
  'projekt', (select to_jsonb(p) from board_projects p where p.id = :'a'::uuid),
  'pilot', (select to_jsonb(p) from zeus_projektledare_arbete_390 p where p.project_id = :'a'::uuid),
  'arenden', (select jsonb_agg(to_jsonb(x) order by x.id) from zeus_arende x where x.project_id = :'a'::uuid),
  'agarkon', (select jsonb_agg(to_jsonb(x) order by x.id) from zeus_agarbeslut x where x.project_id = :'a'::uuid),
  'mandat', (select to_jsonb(m) from zeus_projektmandat m where m.project_id = :'a'::uuid),
  'ordrar', (select jsonb_agg(to_jsonb(x) order by x.id) from zeus_byggorder x where x.project_id = :'a'::uuid),
  'kvitton', (select jsonb_agg(to_jsonb(x) order by x.order_id) from zeus_projekt_leveranskvitton x where x.project_id = :'a'::uuid),
  'produkt', (select to_jsonb(x) from zeus_projektbyggen x where x.project_id = :'a'::uuid),
  'infrastruktur', (select to_jsonb(x) from zeus_projekt_infra x where x.project_id = :'a'::uuid),
  'publiceringsmal', (select to_jsonb(x) from zeus_moln_deployment_mal x where x.scope_key = :'a'),
  'handelser', (select jsonb_agg(to_jsonb(x) order by x.id) from agent_events x where x.data->>'project_id' = :'a'));
