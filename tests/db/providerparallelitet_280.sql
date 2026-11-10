-- Real dispatch/start/resource/capacity transitions; all fixtures roll back.
-- API success observations are synthetic, not paid provider or M6 evidence.
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
select set_config('zeus.smatak_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde='true' where nyckel='bygge.modellval_auto';
-- Fixture-only headroom derives from branch history; every change rolls back.
update zeus_installningar set varde=to_jsonb(greatest(20,(select count(*)::int+3 from zeus_rad
 where workspace_id=(select id from zeus_workspaces where slug='zeus')
 and created_at at time zone 'Europe/Stockholm'>=date_trunc('day',now() at time zone 'Europe/Stockholm'))))
 where nyckel='rad.per_dygn';
update zeus_installningar set varde='30'
 where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde=to_jsonb(max) where nyckel in
 ('budget.manadstak_totalt_sek','vaxel.manadstak_sek','moln.tak_sek_per_manad');
delete from zeus_modell_budget;
-- Existing branch runs must not occupy this isolated experiment's four slots.
-- Preserve all guards; use their existing private fixture path, never triggers off.
select set_config('zeus.moln_korning_fn','1',true);
update zeus_moln_korningar set status='avbruten',klar_at=now()-interval '2 hours',
 sekunder=0,kostnad_sek=0,orsak='provider280_fixture_inventory' where status in ('begard','startad');
update zeus_moln_korningar set klar_at=now()-interval '2 hours'
 where zeus_moln_omforsokbar(orsak) and klar_at>now()-interval '1 hour';
select set_config('zeus.moln_korning_fn','',true);
update agent_tasks set status='cancelled' where status='pending' and projekt_id is null;
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
update zeus_installningar set varde='8' where nyckel='bygge.max_parallel_per_project';
update zeus_installningar set varde='100' where nyckel='bygge.order_max_sek';
select zeus_testhjalp_projekt_nycklar();
select set_config('zeus.secret_fn','1',true);
update zeus_secrets set aktiv=false where workspace_id=(select id from zeus_workspaces where slug='projekt')
 and kind not in ('anthropic','moonshot') and kind in (select distinct provider from zeus_modell_formaga where vag='api');
select set_config('zeus.secret_fn','',true);
create temporary table provider280_results(label text primary key);
create function pg_temp.check280(p_ok boolean,p_label text) returns void language plpgsql as $$begin
 if p_ok is not true then raise exception 'provider280: %',p_label;end if;
 insert into pg_temp.provider280_results values(p_label);
 raise notice 'provider280 PASS: %',p_label;
end $$;
create function pg_temp.project280(p_name text) returns jsonb language plpgsql as $$
declare r jsonb;ide uuid;p uuid;pl uuid;o uuid;t uuid;orders uuid[]:='{}';i int;parts jsonb:='[]';
 owner_claims text:='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
 perform set_config('request.jwt.claims',owner_claims,true);
 r:=zeus_ide_skapa(p_name,jsonb_build_object('problem','Team bygger interna appar långsamt.','malgrupp','Tekniska team',
  'efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/280')),
  'konkurrenter','Retool','intaktsmodell','Abonnemang','kostnad','Låg','risker','Okänd efterfrågan',
  'stoppvillkor','Färre än3 av10 beskriver problemet'),null);
 ide:=(r->>'ide_id')::uuid;perform set_config('request.jwt.claims','',true);
 update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(r->>'rad_id')::uuid;
 perform set_config('request.jwt.claims',owner_claims,true);
 r:=zeus_ide_godkann(ide,(select b.sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1),1000,0,0,array[]::text[],null,0);
 p:=(r->>'project_id')::uuid;perform set_config('request.jwt.claims','',true);
 for i in 1..4 loop
  parts:=parts||jsonb_build_array(jsonb_build_object('nr',i,'titel','Vy '||i,'mal','Bygg en avgränsad vy i appen.',
    'klart_nar',jsonb_build_array('Kravet verifierat'),'sokvagar',jsonb_build_array('web/'||i||'.js'),
    'beror_pa','[]'::jsonb,'uppskattad_sek',5));
 end loop;
 r:=zeus_byggplan_foresla(p,parts,'Isolerat providerparallelitetsprov280.');pl:=(r->>'plan_id')::uuid;
 perform set_config('request.jwt.claims',owner_claims,true);
 o:=((zeus_byggplan_godkann(pl,r->>'sha256'))->>'forsta_order')::uuid;
 perform set_config('request.jwt.claims','',true);
 for i in 1..3 loop perform zeus_byggorder_nasta(p);end loop;
 update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
 update zeus_projekt_infra set status='klar',lease=null,lease_until=null where project_id=p;
 for o in select id from zeus_byggorder where project_id=p order by del_nr loop
  perform set_config('zeus.projekt_fn','1',true);
  insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status)
    values('[BYGGORDER '||o||'] Isolerat providerparallelitetsprov',
      (select id from zeus_workspaces where slug='projekt'),'projekt',5,p,'bygg','pending') returning id into t;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set task_id=t,status='planerad',budget_sek=5,klass='koda-liten',
    bygg_leverantor='anthropic',bygg_modell='claude-sonnet-5-5',granskare_leverantor=null,granskare_modell=null where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  orders:=array_append(orders,o);
 end loop;
 return jsonb_build_object('project',p,'plan',pl,'orders',to_jsonb(orders));
end $$;
create temporary table provider280_fixture as select pg_temp.project280('Provider280 A') a,
 pg_temp.project280('Provider280 B') b,pg_temp.project280('Provider280 hög nivå') c;
-- Orders were queued under an earlier higher project limit. Current execution
-- policy is exactly the owner's2/project and4global; insert/start gates enforce it.
update zeus_installningar set varde='2' where nyckel='bygge.max_parallel_per_project';
update zeus_installningar set varde='4' where nyckel='bygge.max_parallel_globalt';
insert into agent_workers(name,enabled,capabilities) values('zeus-cloud',true,array['board','cloud']) on conflict(name) do update set enabled=true;
update agent_workers set enabled=(name='zeus-cloud');
update zeus_installningar set varde='true' where nyckel in ('exekverare.molnet','exekverare.via_vaxel','bygge.molnet');
select zeus_testhjalp_modellbevis_279('projekt');
create function pg_temp.request280(p_order uuid) returns uuid language plpgsql as $$
declare t uuid;k uuid;n int;
begin
 select task_id into t from zeus_byggorder where id=p_order;
 select forsok into n from agent_tasks where id=t;
 perform set_config('zeus.moln_korning_fn','1',true);
 insert into zeus_moln_korningar(task_id,forsok,byggorder_id) values(t,n,p_order) returning id into k;
 perform set_config('zeus.moln_korning_fn','',true);
 return k;
end $$;
create function pg_temp.start280(p_run uuid,p_gha bigint) returns jsonb language plpgsql as $$declare r jsonb;begin
 perform set_config('request.jwt.claims','{"role":"service_role"}',true);
 r:=zeus_moln_bygge_start(p_run,p_gha);
 perform set_config('request.jwt.claims','',true);return r;
end $$;
do $cases$
declare f record;a uuid[];b uuid[];c uuid[];pa uuid;pb uuid;pc uuid;ka uuid;kb uuid;kc uuid;kd uuid;tmp uuid;
 r jsonb;s jsonb;denied boolean;t uuid;son text:='claude-sonnet-5-5';level3 text;cp jsonb;
 bed jsonb:='{"typ":"kod","svarighet":"hog","min_niva":3,"tokens_in":1000,"tokens_out":100,"minuter":5,"risk_tid":"lag","dela":false,"motivering":"Isolerat prov med ett verifierat högt kapacitetskrav.","delningsforslag":[]}'::jsonb;
begin
 select * into f from pg_temp.provider280_fixture;
 a:=array(select jsonb_array_elements_text(f.a->'orders')::uuid);b:=array(select jsonb_array_elements_text(f.b->'orders')::uuid);
 c:=array(select jsonb_array_elements_text(f.c->'orders')::uuid);
 pa:=(f.a->>'project')::uuid;pb:=(f.b->>'project')::uuid;pc:=(f.c->>'project')::uuid;
 perform pg_temp.check280(cardinality(a)=4 and cardinality(b)=4 and cardinality(c)=4,'fixture has independent queued orders');
 ka:=pg_temp.request280(a[1]);r:=pg_temp.start280(ka,280001);
 perform pg_temp.check280(r->>'order_id'=a[1]::text and exists(select 1 from agent_tasks where id=(r->>'task_id')::uuid and status='running'),
   'first verified API order starts through actual start RPC');
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set created_at='2000-01-01' where id=a[2];
 perform set_config('zeus.byggorder_fn','',true);
 perform pg_temp.check280(zeus_moln_nasta_bygge()=a[2],'same provider path-disjoint sibling is eligible for dispatch');
 kb:=pg_temp.request280(a[2]);s:=pg_temp.start280(kb,280002);
 perform pg_temp.check280(s->>'order_id'=a[2]::text and s->'bygg'->>'leverantor'='anthropic'
   and r->'bygg'->>'leverantor'='anthropic'
   and exists(select 1 from zeus_moln_korningar where id=ka and status='startad')
   and exists(select 1 from zeus_moln_korningar where id=kb and status='startad')
   and r->>'task_id'<>s->>'task_id','two independent same-provider orders actually start with distinct task/run IDs');
 denied:=false;begin perform pg_temp.request280(a[3]);exception when others then
   if position('samtidiga byggkörningar per projekt' in sqlerrm)=0 then raise;end if;denied:=true;end;
 perform pg_temp.check280(denied,'third same-project request is denied by actual2-slot insert guard');
 kc:=pg_temp.request280(b[1]);r:=pg_temp.start280(kc,280003);
 kd:=pg_temp.request280(b[2]);s:=pg_temp.start280(kd,280004);
 perform pg_temp.check280(r is not null and s is not null and (select count(*) from zeus_moln_korningar where status='startad')=4,
   'another independent project uses remaining global slots');
 denied:=false;begin perform pg_temp.request280(c[1]);exception when others then
   if position('samtidiga byggkörningar globalt' in sqlerrm)=0 then raise;end if;denied:=true;end;
 perform pg_temp.check280(denied,'fifth request is denied by actual4-slot global guard');
 -- Close only the secondA slot. A queued scope that changes to an active path
 -- must still fail even though another provider or free capacity could exist.
 perform set_config('zeus.moln_korning_fn','1',true);
 update zeus_moln_korningar set status='klar',klar_at=now(),sekunder=0,ore_per_minut=0,kostnad_sek=0 where id=kb;
 perform set_config('zeus.moln_korning_fn','',true);
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set status='godkand' where id=a[2];
 update zeus_byggorder set sokvagar=(select sokvagar from zeus_byggorder where id=a[1]),
   bygg_leverantor='moonshot',bygg_modell='kimi-k3' where id=a[3];
 perform set_config('zeus.byggorder_fn','',true);
 perform pg_temp.check280(zeus_byggorder_resurshinder_280(a[3])='exclusive_resource'
    and zeus_moln_nasta_bygge() is distinct from a[3],'same file remains blocked even with a different provider');
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set created_at='1990-01-01' where id=a[3];
 update zeus_byggorder set sokvagar=(select sokvagar from zeus_byggorder where id=a[1]),created_at='1991-01-01' where id=a[4];
 update zeus_byggorder set created_at='2001-01-01' where id=c[1];
 perform set_config('zeus.byggorder_fn','',true);
 perform pg_temp.check280(zeus_moln_nasta_bygge()=c[1],'blocked older orders do not starve another independent project');
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set sokvagar=array['web/new-disjoint.js'] where id=a[3];
 perform set_config('zeus.byggorder_fn','',true);
 tmp:=pg_temp.request280(a[3]);
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set sokvagar=(select sokvagar from zeus_byggorder where id=a[1]) where id=a[3];
 perform set_config('zeus.byggorder_fn','',true);
 r:=pg_temp.start280(tmp,280005);
 perform pg_temp.check280(r is null and (select status='avbruten' and orsak='stoppad_fore_start:resurs' from zeus_moln_korningar where id=tmp)
   and (select status='pending' from agent_tasks where id=(select task_id from zeus_byggorder where id=a[3])),
   'scope changed to conflicting path after dispatch is rejected before claim/start');
 -- Free remaining run slots for isolated saved-level admission checks.
 perform set_config('zeus.moln_korning_fn','1',true);
 update zeus_moln_korningar set status='klar',klar_at=now(),sekunder=0,ore_per_minut=0,kostnad_sek=0 where status in ('begard','startad');
 perform set_config('zeus.moln_korning_fn','',true);
 select task_id into t from zeus_byggorder where id=c[1];
 perform set_config('zeus.secret_fn','1',true);
 update zeus_secrets set aktiv=false where workspace_id=(select id from zeus_workspaces where slug='projekt') and kind='anthropic';
 perform set_config('zeus.secret_fn','',true);
 r:=zeus_byggorder_formaga_vanta_279(c[1],t,bed);cp:=r->'checkpoint';
 perform pg_temp.check280(zeus_byggorder_krav_niva_280(c[1])=3 and not zeus_byggorder_niva_ok_280(c[1],'moonshot','kimi-k3'),
   'scope-bound saved level3 excludes a fresh level2 candidate');
 perform zeus_byggorder_valj_auto(c[1]);
 perform pg_temp.check280((select bygg_modell is null from zeus_byggorder where id=c[1])
   and zeus_moln_nasta_bygge() is distinct from c[1],
   'no level3 proof means no incompatible assignment or running slot');
 perform set_config('zeus.secret_fn','1',true);
 update zeus_secrets set aktiv=true where workspace_id=(select id from zeus_workspaces where slug='projekt') and kind='anthropic';
 perform set_config('zeus.secret_fn','',true);
 perform zeus_testhjalp_modellbevis_279('projekt');
 r:=zeus_byggorder_valj_auto(c[1]);
 perform pg_temp.check280(r is not null and exists(select 1 from zeus_byggorder o join zeus_modell_formaga mf
   on mf.provider=o.bygg_leverantor and mf.model=o.bygg_modell where o.id=c[1] and mf.vag='api' and mf.niva>=3),
   'fresh compatible level3 can be assigned without another assessment');
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set bygg_leverantor='anthropic',bygg_modell=son,klass='koda-liten' where id=c[1];
 perform set_config('zeus.byggorder_fn','',true);
 tmp:=pg_temp.request280(c[1]);r:=pg_temp.start280(tmp,280006);
 perform pg_temp.check280(r is null and (select status='avbruten' and orsak='stoppad_fore_start:byggare' from zeus_moln_korningar where id=tmp),
   'startup repeats saved level admission against stale assignment');
 perform set_config('zeus.byggorder_fn','1',true);
 update zeus_byggorder set mal=mal||' revised scope' where id=c[1];
 perform set_config('zeus.byggorder_fn','',true);
 perform pg_temp.check280(zeus_byggorder_krav_niva_280(c[1])=0,'old scope cannot impose a saved requirement on revised work');
 perform pg_temp.check280(not has_function_privilege('service_role','zeus_byggorder_resurshinder_280(uuid,uuid)','execute')
   and not has_function_privilege('authenticated','zeus_byggorder_krav_niva_280(uuid)','execute'),
   'new internal resource and scope helpers are not public RPCs');
end $cases$;
select count(*) as provider280_passed from provider280_results;
rollback;
