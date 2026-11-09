-- Routing tests run after276/279 on the same isolated database. Everything,
-- including fixture prices, keys and route positions, rolls back.
begin;
create or replace function pg_temp.assert279(p_ok boolean,p_label text)
returns void language plpgsql as $$begin
  if p_ok is not true then raise exception '279: %',p_label;end if;
  raise notice '279 PASS: %',p_label;
end $$;
select pg_temp.assert279(not has_function_privilege('anon','zeus_modell_ranking(text,text,boolean)','execute')
  and not has_function_privilege('authenticated','zeus_modell_ranking(text,text,boolean)','execute')
  and not has_function_privilege('service_role','zeus_modell_ranking(text,text,boolean)','execute'),'internal ranking not exposed');
select zeus_testhjalp_projekt_nycklar();
select set_config('request.jwt.claims','',true);
-- Make the two known implemented fixtures equal in capability and distinct in
-- price. No ordning-derived assertion is used to identify either candidate.
update zeus_workspaces set status='aktiv',vaxel_pa=true,
  tillatna_leverantorer=array(select distinct x from unnest(tillatna_leverantorer||array['anthropic','moonshot']) x)
  where slug='projekt';
update zeus_providers set aktiv=true where id in ('anthropic','moonshot');
update zeus_model_prices set aktiv=true,sek_per_mtok_in=1000,sek_per_mtok_out=1000
  where provider='anthropic';
update zeus_model_prices set aktiv=true,sek_per_mtok_in=1,sek_per_mtok_out=1
  where provider='moonshot';
-- Synthetic capability observations follow the real reservation/settlement
-- guards and are rolled back with this fixture. They are not live evidence.
do $$
declare q record;l uuid;gv record;
begin
  select version,sha256 into gv from zeus_styrkontrakt_aktiv();
  for q in select distinct w.id as ws,r.provider,r.model,r.klass
    from zeus_workspaces w join zeus_routing r on r.provider=any(w.tillatna_leverantorer)
    where w.slug='projekt' and r.klass='koda-liten' and zeus_modell_anropbar(r.provider,r.model)
  loop
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
      exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values(q.ws,q.klass,q.provider,q.model,'reserverad',0.01,gen_random_uuid()::text,'selftest279',gv.version,gv.sha256)
    returning id into l;
    update zeus_vaxel_log set status='klar',kostnad_sek=0.001,tokens_in=2,tokens_out=2 where id=l;
  end loop;
end $$;
create temporary table original_279 as select * from zeus_modell_ranking('projekt','koda-liten',true);
select pg_temp.assert279(exists(select 1 from original_279 where provider='moonshot' and eligible),'fixture has compatible inexpensive candidate');
create temporary table selection_279 as select zeus_modell_forslag('koda-liten') as original;
-- Swap by shifting all existing ordinals out of the way first, preserving
-- uniqueness during the operation. Model eligibility and prices stay fixed.
update zeus_routing set ordning=ordning+1000 where klass='koda-liten';
update zeus_routing set ordning=2000-ordning where klass='koda-liten';
select pg_temp.assert279((select original->'kandidater'->0->>'leverantor' from selection_279)
  =zeus_modell_forslag('koda-liten')->'kandidater'->0->>'leverantor'
  and (select original->'kandidater'->0->>'modell' from selection_279)
  =zeus_modell_forslag('koda-liten')->'kandidater'->0->>'modell','changing ordning cannot promote a provider');
select pg_temp.assert279(not exists(select 1 from zeus_modell_ranking('projekt','koda-liten',true) r
  where r.eligible and not zeus_utredning_verktygskompatibel(r.provider,r.model)),'incompatible tool model excluded');
update zeus_providers set aktiv=false where id='moonshot';
select pg_temp.assert279(not exists(select 1 from zeus_modell_ranking('projekt','koda-liten',true) where provider='moonshot' and eligible)
  and exists(select 1 from zeus_modell_ranking('projekt','koda-liten',true) where provider='moonshot' and reason='provider_unavailable'),
  'unavailable provider has explicit exclusion');
select pg_temp.assert279(not exists(select 1 from zeus_modell_ranking('projekt','koda-liten',true)
  where receipt_id is null and reason='metadata_and_fresh_role_receipt'),'catalogue or key is never reported as fresh proof');
select pg_temp.assert279(pg_get_functiondef('zeus_modellanslutning_reserv(uuid,text,uuid)'::regprocedure)
  not like '%order by q.ordning%' and
  pg_get_functiondef('zeus_utredning_valj_modell(jsonb)'::regprocedure) not like '%q.ordning%' and
  pg_get_functiondef('zeus_byggorder_valj_auto(uuid)'::regprocedure) not like '%v_tal < v_utforska%',
  'all three selectors remove ordinal/exploration preference');
select pg_temp.assert279(pg_get_functiondef('zeus_modellanslutning_reserv(uuid,text,uuid)'::regprocedure)
  like '%score.receipt_id is not null%' and
  pg_get_functiondef('zeus_modellanslutning_reserv(uuid,text,uuid)'::regprocedure)
  like '%zeus_modellanslutning_opgate%' and
  pg_get_functiondef('zeus_modellanslutning_reserv(uuid,text,uuid)'::regprocedure)
  like '%äldre reservbeslut gäller inte nuvarande uppdragsläge%',
  'recovery keeps operation/idempotency checks and requires fresh role proof');
-- The optimized single-candidate guard must match the complete assessment,
-- including fresh role proof, key epoch, shared connection and tool support.
select pg_temp.assert279(not exists(select 1 from unnest(array['koda-liten','koda-stor']) k
  cross join lateral zeus_modell_ranking('projekt',k,true) r
  where zeus_modell_valbar(k,r.provider,r.model) is distinct from r.eligible),
  'targeted eligibility agrees with complete routing assessment');
select pg_temp.assert279(has_function_privilege('service_role','zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)','execute')
  and not has_function_privilege('authenticated','zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)','execute')
  and not has_function_privilege('anon','zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)','execute'),
  'bound key read retains server-only access');
select pg_temp.assert279(lower(pg_get_functiondef('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure))
  like '%lock table public.zeus_secrets in share mode nowait%'
  and lower(pg_get_functiondef('zeus_edge_read_secret_bunden(text,text,uuid,timestamptz)'::regprocedure))
    not like '%from vault.secrets%',
  'bound key read fences atomic metadata writers without managed Vault mutation privileges');
do $epoch279$
declare ws uuid;k zeus_secrets;vid uuid;value text;audits int;gv record;lid uuid;r jsonb;
  old_claims text:=current_setting('request.jwt.claims',true);before_epoch timestamptz;
  test_model text:='selftest-role-proof-279';zw uuid;
begin
  select id into ws from zeus_workspaces where slug='projekt';
  select * into k from zeus_secrets where workspace_id=ws and kind='anthropic' and aktiv
    order by nyckel_satt_den desc,id limit 1;
  if k.id is null then raise exception '279 epoch fixture requires existing private key fixture';end if;
  select version,sha256 into gv from zeus_styrkontrakt_aktiv();
  -- Synthetic Vault value only. Never print it or call an external provider.
  vid:=vault.create_secret('selftest279-bound-value','selftest279-bound','temporary test data');
  perform set_config('zeus.secret_fn','1',true);
  update zeus_secrets set vault_secret_id=vid where id=k.id;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  value:=zeus_edge_read_secret_bunden('projekt','anthropic',k.id,k.nyckel_satt_den);
  perform pg_temp.assert279(value='selftest279-bound-value','exact key identity/epoch uses existing audited read path');
  select count(*) into audits from zeus_secret_audit where secret_id=k.id and handling='läst';
  begin
    perform zeus_edge_read_secret_bunden('projekt','anthropic',gen_random_uuid(),k.nyckel_satt_den);
    raise exception '279 wrong key identity was accepted';
  exception when others then
    if sqlerrm not like 'zeus_spärr: nyckelversionen ändrades%' then raise;end if;
  end;
  begin
    perform zeus_edge_read_secret_bunden('projekt','anthropic',k.id,k.nyckel_satt_den-interval '1 microsecond');
    raise exception '279 stale key version was accepted';
  exception when others then
    if sqlerrm not like 'zeus_spärr: nyckelversionen ändrades%' then raise;end if;
  end;
  perform pg_temp.assert279((select count(*) from zeus_secret_audit where secret_id=k.id and handling='läst')=audits,
    'mismatched identity or epoch never reads or audits a key value');
  -- PostgreSQL microseconds matter: an older response in the same millisecond
  -- must not prove a newly replaced key's current invocation path.
  before_epoch:=k.nyckel_satt_den;
  update zeus_secrets set nyckel_satt_den=now()+interval '1 microsecond' where id=k.id;
  perform pg_temp.assert279(not exists(select 1 from zeus_modell_ranking('projekt','koda-liten',true)
      where provider='anthropic' and eligible)
    and not exists(select 1 from zeus_modell_ranking('projekt','koda-liten',true) r
      where r.provider='anthropic' and zeus_modell_valbar('koda-liten',r.provider,r.model)),
    'old role receipt cannot authorize a newer credential epoch');
  update zeus_secrets set nyckel_satt_den=before_epoch where id=k.id;
  perform set_config('request.jwt.claims',coalesce(old_claims,''),true);
  -- A model discovered through code routing has no granska proof yet.
  insert into zeus_model_prices(provider,model,tier,sek_per_mtok_in,sek_per_mtok_out,aktiv,kalla)
    values('anthropic',test_model,'billig',1,1,true,'isolated selftest279 fixture');
  insert into zeus_routing(klass,ordning,provider,model)
    values('koda-liten',(select max(ordning)+1 from zeus_routing where klass='koda-liten'),'anthropic',test_model);
  insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
    exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values(ws,'koda-liten','anthropic',test_model,'reserverad',0.001,gen_random_uuid()::text,'selftest279-role',gv.version,gv.sha256)
    returning id into lid;
  update zeus_vaxel_log set status='klar',kostnad_sek=0,tokens_in=2,tokens_out=2 where id=lid;
  perform pg_temp.assert279(zeus_modell_valbar('koda-liten','anthropic',test_model)
    and not zeus_granskare_valbar('anthropic',test_model),
    'code role proof is not reviewer role proof');
  insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
    exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values(ws,'granska','anthropic',test_model,'reserverad',0.001,gen_random_uuid()::text,'selftest279-role',gv.version,gv.sha256)
    returning id into lid;
  update zeus_vaxel_log set status='klar',kostnad_sek=0,tokens_in=2,tokens_out=2 where id=lid;
  perform pg_temp.assert279(zeus_granskare_valbar('anthropic',test_model),
    'reviewer fallback becomes eligible only after actual granska proof');
  -- The investigation can discover a route elsewhere but its actual worker
  -- requests skriva. Both actual-role proof and its credential epoch matter.
  select id into zw from zeus_workspaces where slug='zeus';
  update zeus_workspaces set status='aktiv',vaxel_pa=true,monthly_budget_sek=greatest(monthly_budget_sek,20),
    tillatna_leverantorer=array(select distinct x from unnest(tillatna_leverantorer||array['anthropic']) x)
    where id=zw;
  perform set_config('zeus.secret_fn','1',true);
  insert into zeus_secrets(grupp_id,workspace_id,kind,label,vault_secret_id,last4,status,nyckel_satt_den)
    values(gen_random_uuid(),zw,'anthropic','selftest279 investigation',gen_random_uuid(),'xxxx','fungerar',now()-interval '1 day');
  insert into zeus_routing(klass,ordning,provider,model)
    values('granska',(select max(ordning)+1 from zeus_routing where klass='granska'),'anthropic',test_model);
  insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
    exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values(zw,'granska','anthropic',test_model,'reserverad',0.001,gen_random_uuid()::text,'selftest279-role',gv.version,gv.sha256)
    returning id into lid;
  update zeus_vaxel_log set status='klar',kostnad_sek=0,tokens_in=2,tokens_out=2 where id=lid;
  perform pg_temp.assert279(zeus_utredning_valj_modell('{}'::jsonb) is null,
    'investigation discovery role cannot substitute for actual skriva role');
  insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,
    exekverare,styrkontrakt_version,styrkontrakt_sha256)
    values(zw,'skriva','anthropic',test_model,'reserverad',0.001,gen_random_uuid()::text,'selftest279-role',gv.version,gv.sha256)
    returning id into lid;
  update zeus_vaxel_log set status='klar',kostnad_sek=0,tokens_in=2,tokens_out=2 where id=lid;
  r:=zeus_utredning_valj_modell('{}'::jsonb);
  perform pg_temp.assert279(r->>'modell'=test_model,'actual skriva proof permits the compatible investigation');
end $epoch279$;

rollback;
