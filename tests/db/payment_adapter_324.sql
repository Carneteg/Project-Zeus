\set ON_ERROR_STOP on
begin;
create function pg_temp.check324(label text, valid boolean) returns void language plpgsql as $$
begin
  if valid is distinct from true then raise exception '324 FAIL: %',label; end if;
  raise notice '324 PASS: %',label;
end $$;
create function pg_temp.denied324(command text, expected text) returns void language plpgsql as $$
begin
  begin
    execute command;
  exception when others then
    if position(expected in sqlerrm)>0 then return; end if;
    raise;
  end;
  raise exception '324 FAIL: expected denial %',expected;
end $$;
create function pg_temp.reserve324(r jsonb,k text,h text,n integer,
  http uuid default '00000000-0000-4000-8000-000000000324', proof boolean default true)
returns jsonb language sql as $$ select public.zeus_vaxel_reservera_324(r,k,h,n,http,proof) $$;
do $$
declare
  ws uuid := (select id from zeus_workspaces where slug='zeus');
  r jsonb; a jsonb; b jsonb; pilot jsonb; task uuid; logid uuid;
  price record; count_before bigint; cost_before numeric;
begin
  perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
  select p.* into price from zeus_model_prices p
    where p.provider='anthropic' and p.aktiv and p.tier<>'abonnemang' order by p.model limit 1;
  if not found then raise exception '324 fixture requires Anthropic price'; end if;
  update zeus_model_prices set kontrollerad_den=(now() at time zone 'Europe/Stockholm')::date,
    kalla='https://example.invalid/324-isolated-fixture' where provider=price.provider and model=price.model;
  r:=jsonb_build_object('workspace_id',ws,'task_id',null,'klass','granska',
    'provider',price.provider,'model',price.model,'steg',1,'kritisk',false,'topp',false,
    'kostnad_sek',1,'styrkontrakt_version',(select version from zeus_styrkontrakt order by skapad desc limit 1),
    'styrkontrakt_sha256',(select sha256 from zeus_styrkontrakt order by skapad desc limit 1));
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1)',r,'request-324-a',repeat('a',64)),
    'bara servern');
  perform pg_temp.check324('owner API cannot reserve',true);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  a:=pg_temp.reserve324(r,'request-324-a',repeat('a',64),1);
  logid:=(a->'rad'->>'id')::uuid;
  perform pg_temp.check324('one new receipt and reserved row',a->>'duplicate'='false' and a->'rad'->>'status'='reserverad');
  b:=pg_temp.reserve324(r,'request-324-a',repeat('a',64),1);
  perform pg_temp.check324('lost ACK replay never reauthorizes',b->>'duplicate'='true' and not b ? 'rad');
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,2)',r,'request-324-a',repeat('a',64)),
    'tidigare betalsteg');
  perform pg_temp.check324('pending previous attempt blocks fallback',true);
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1)',r,'request-324-a',repeat('b',64)),
    'annat innehåll');
  perform pg_temp.check324('changed request hash rejected',true);
  update zeus_vaxel_log set status='fel',kostnad_sek=0 where id=logid;
  a:=pg_temp.reserve324(r,'request-324-a',repeat('a',64),2);
  perform pg_temp.check324('confirmed free refusal permits distinct next attempt',a->>'duplicate'='false' and a->'rad'->>'id'<>logid::text);
  logid:=(a->'rad'->>'id')::uuid;
  update zeus_vaxel_log set status='fel',kostnad_sek=0 where id=logid;
  a:=pg_temp.reserve324(r,'request-324-a',repeat('a',64),1,'00000000-0000-4000-8000-000000000312');
  perform pg_temp.check324('new HTTP request retries confirmed free errors with same key',a->>'duplicate'='false' and (a->>'ordinal')::int=3 and a->>'forsok'='1');
  b:=pg_temp.reserve324(r,'request-324-a',repeat('a',64),1,'00000000-0000-4000-8000-000000000312');
  perform pg_temp.check324('same HTTP replay never authorizes transport twice',b->>'duplicate'='true');

  logid:=(a->'rad'->>'id')::uuid;
  update zeus_vaxel_log set status='osaker' where id=logid;
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,3)',r,'request-324-a',repeat('a',64)),
    'tidigare betalsteg');
  perform pg_temp.check324('unknown cost blocks subsequent attempt',true);
  a:=pg_temp.reserve324(r,'success-request-324',repeat('b',64),1);
  update zeus_vaxel_log set status='klar',kostnad_sek=0.01 where id=(a->'rad'->>'id')::uuid;
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1,%L::uuid)',r,'success-request-324',repeat('b',64),'00000000-0000-4000-8000-000000000313'),'zeus_redan_kort');
  perform pg_temp.check324('successful replay on another HTTP request is already-run',true);

  -- A successful result never authorizes another transport, even when billed 0 kr.
  a:=pg_temp.reserve324(r,'free-success-request-324',repeat('c',64),1);
  update zeus_vaxel_log set status='klar',kostnad_sek=0 where id=(a->'rad'->>'id')::uuid;
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1,%L::uuid)',
    r,'free-success-request-324',repeat('c',64),'00000000-0000-4000-8000-000000000314'),'zeus_redan_kort');
  perform pg_temp.check324('successful zero-cost result still blocks a new HTTP request',true);

  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,2)',r,'request-324-gap',repeat('a',64)),
    'försöksordinal');
  perform pg_temp.check324('ordinal gap rejected',true);
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1)',r||'{"status":"klar"}'::jsonb,'request-324-state',repeat('a',64)),
    'oväntat fält');
  perform pg_temp.check324('caller cannot pre-set terminal status',true);
  select count(*) into count_before from zeus_vaxel_forsok_324;
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1)',r||'{"model":"missing324"}'::jsonb,'request-324-fail',repeat('a',64)),
    'pris');
  perform pg_temp.check324('failed log insert leaves no attempt receipt',count_before=(select count(*) from zeus_vaxel_forsok_324));
  perform pg_temp.check324('no public table access',
    not has_table_privilege('anon','zeus_vaxel_forsok_324','SELECT') and
    not has_table_privilege('authenticated','zeus_vaxel_forsok_324','INSERT') and
    not has_table_privilege('service_role','zeus_vaxel_forsok_324','UPDATE'));
  perform pg_temp.check324('RPC restricted to server',
    not has_function_privilege('anon','zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)','EXECUTE') and
    not has_function_privilege('authenticated','zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)','EXECUTE') and
    has_function_privilege('service_role','zeus_vaxel_reservera_324(jsonb,text,text,integer,uuid,boolean)','EXECUTE'));

  -- Create a real council pilot using the existing owner path, only in rollback.
  perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
  pilot:=zeus_v5_pilot_skapa('ZEUS_CLOUD_AUTH_V5_20991114','Payment adapter324',
    'Isolerat transaktionsprov av betaladapter324.','zeus-digital-product-storefront');
  select id into task from agent_tasks where rad_id=(pilot->>'rad_id')::uuid and rad_roll='expert' order by id limit 1;
  r:=r||jsonb_build_object('task_id',task,'idempotency_key','pilot-request-324');
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  select count(*) into count_before from zeus_v5_betalsteg;
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1)',
    r||jsonb_build_object('workspace_id',(select id from zeus_workspaces where slug='refraim')),
    'pilot-request-324',repeat('c',64)),'isolering');
  perform pg_temp.check324('V5 step rolls back when log guard rejects INSERT',count_before=(select count(*) from zeus_v5_betalsteg));
  -- A free skip must not consume any paid step or become a charged skip.
  select count(*) into count_before from zeus_v5_betalsteg;
  insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,kostnad_sek,styrkontrakt_version,styrkontrakt_sha256,fel)
    values(ws,task,'granska',price.provider,price.model,'hoppad',0,r->>'styrkontrakt_version',r->>'styrkontrakt_sha256','isolated skip324');
  perform pg_temp.check324('free skip consumes no paid step',count_before=(select count(*) from zeus_v5_betalsteg));
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1,%L::uuid,false)',r,'pilot-request-324',repeat('c',64),'00000000-0000-4000-8000-000000000314'),'zeus_v5_prisbevis_saknas');
  perform pg_temp.check324('unverified V5 price creates no paid step',count_before=(select count(*) from zeus_v5_betalsteg));

  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  a:=pg_temp.reserve324(r,'pilot-request-324',repeat('c',64),1);
  logid:=(a->'rad'->>'id')::uuid;
  perform pg_temp.check324('V5 reservation and INSERT commit together',a->>'v5'='true' and exists
    (select 1 from zeus_v5_betalsteg where vaxel_log_id=logid and status='forbrukad'));
  update zeus_vaxel_log set status='fel',kostnad_sek=0 where id=logid;
  a:=pg_temp.reserve324(r,'pilot-request-324',repeat('c',64),2);
  perform pg_temp.check324('V5 fallback receives ordinal-specific key',
    a->'rad'->>'idempotency_key' <> (select idempotency_key from zeus_vaxel_log where id=logid));
  logid:=(a->'rad'->>'id')::uuid;
  select kostnad_sek into cost_before from zeus_vaxel_log where id=logid;
  update zeus_vaxel_log set status='osaker' where id=logid;
  perform pg_temp.check324('unknown V5 effect closes pilot with cost retained',
    (select reservationslage='okand_kostnad' from zeus_v5_piloter where id=(pilot->>'pilot_id')::uuid)
    and (select kostnad_sek=cost_before from zeus_vaxel_log where id=logid));
  perform pg_temp.denied324(format('select pg_temp.reserve324(%L::jsonb,%L,%L,1)',r||'{"idempotency_key":"pilot-new-request-324"}'::jsonb,'pilot-new-request-324',repeat('d',64)),
    'stängd reservation');
  perform pg_temp.check324('different request cannot bypass closed pilot',true);
end $$;
rollback;
