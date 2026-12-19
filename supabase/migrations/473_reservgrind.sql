create or replace function public.zeus_modellanslutning_kandidat(p_workspace uuid,p_provider text,p_model text,p_klass text,p_task uuid,p_topp boolean)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare eligible boolean;
begin
  perform zeus_modellanslutning_service();
  -- 373 äger hela granskningsbeslutet, även för en toppmodell.
  if p_klass='granska' then
    return zeus_modellanslutning_kandidat(p_workspace,p_provider,p_model,p_klass,p_task);
  end if;
  select exists(select 1 from zeus_routing g
    join zeus_model_prices_idag mp on mp.provider=g.provider and mp.model=g.model and mp.aktiv
    join zeus_providers p on p.id=g.provider and p.aktiv
    join zeus_workspaces w on w.id=p_workspace and w.status='aktiv' and w.vaxel_pa and g.provider=any(w.tillatna_leverantorer)
    where p_klass is not null and g.klass=case when p_topp then 'topp' else p_klass end and g.provider=p_provider and g.model=p_model
      and p_provider=any(zeus_vaxel_implementerade()) and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
      and (p_topp or exists(select from zeus_vaxel_log l
        where l.workspace_id=p_workspace and l.klass=p_klass and l.provider=p_provider
          and l.model=p_model and l.status='klar' and l.created_at between now()-interval '30 days' and now()))) into eligible;
  if p_task is not null and not exists(select 1 from agent_tasks where id=p_task and workspace_id=p_workspace) then eligible:=false;end if;
  return jsonb_build_object('allowed',coalesce(eligible,false));
end $$;
revoke all on function public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid,boolean) from public,anon,authenticated;
grant execute on function public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid,boolean) to service_role;

-- G1:s omförsöksprov behöver en konkret tillfällig hopporsak.
do $$
declare r record; src text;
begin
  for r in select * from (values
    ('public.zeus_utredning_felko(uuid,boolean)', '4d42eb77d66bfddfeaac862769d372c8',
     $a$zeus_felklass_472(x.error) in ('verifiering','max_tokens','styrflagga')$a$, $b$zeus_felklass_472(x.error) in ('verifiering','max_tokens','styrflagga','ingen_modell')$b$),
    ('public.zeus_tillfalligt_fel(text)', '81ccc735a466376a6c99b1872a82d969',
     $a$return zeus_felklass_472(p_fel)='ingen_modell' or p_fel ~*$a$, $b$if zeus_felklass_472(p_fel)='ingen_modell' then
    return p_fel ~* '\m[1-9][0-9]*x (kvot|anslutning)\M';
  end if;
  return p_fel ~*$b$),
    ('public.zeus_selftest_grundstabilitet_472()', '73a5ccc8bf350a9bcb57ab6968bc065d',
     $a$växeln HTTP 409 ingen_modell'$a$, $b$växeln HTTP 409 ingen_modell: 1x kvot'$b$)
  ) v(fn, kall_md5, gammal, ny) loop
    src:=pg_get_functiondef(r.fn::regprocedure);
    if md5(src) is distinct from r.kall_md5 or strpos(src,r.gammal)=0 then
      raise exception '473 okänd källa %',r.fn;
    end if;
    execute replace(src,r.gammal,r.ny);
  end loop;
end $$;

create or replace function public.zeus_selftest_reservgrind_473()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  ws uuid:=(select id from zeus_workspaces where slug='zeus');
  m text:='claude-test-'||gen_random_uuid();
  l uuid; t uuid; a uuid; gv record; prov boolean[];
  fel text:='växeln HTTP 409 ingen_modell: 7x policy';
begin
  begin
    insert into zeus_model_prices(provider,model,tier,sek_per_mtok_in,sek_per_mtok_out,aktiv,kalla,kontrollerad_den)
      values('anthropic',m,'mellan',10,30,true,'473',current_date);
    perform set_config('request.jwt.claims','',true);
    insert into zeus_routing(klass,ordning,provider,model)
      select 'skriva',max(ordning)+1,'anthropic',m from zeus_routing where klass='skriva';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    prov:=array[
      zeus_modellanslutning_kandidat(ws,'anthropic',m,'skriva',null,false)='{"allowed":false}',
      zeus_modellanslutning_kandidat(ws,'anthropic',m,'skriva',null,true)='{"allowed":false}'];
    perform set_config('request.jwt.claims','',true);
    insert into zeus_routing(klass,ordning,provider,model)
      select 'topp',max(ordning)+1,'anthropic',m from zeus_routing where klass='topp';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    prov:=array_append(prov,zeus_modellanslutning_kandidat(ws,'anthropic',m,'skriva',null,true)='{"allowed":true}');
    prov:=array_append(prov,zeus_modellanslutning_kandidat(ws,'anthropic',m,'granska',null,true)='{"allowed":false}');
    select * into gv from zeus_styrkontrakt_aktiv();
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,
      prompt_version,styrkontrakt_version,styrkontrakt_sha256)
      values(ws,'skriva','anthropic',m,'reserverad',0.01,m,'selftest','473',gv.version,gv.sha256) returning id into l;
    update zeus_vaxel_log set status='klar',kostnad_sek=0.005,tokens_in=10,tokens_out=5 where id=l;
    prov:=array_append(prov,zeus_modellanslutning_kandidat(ws,'anthropic',m,'skriva',null,false)='{"allowed":true}');
    insert into agent_tasks(goal,workspace_id,status,claimed_at,claimed_by)
      values(m,ws,'running',now(),(select id from agent_workers limit 1)) returning id into t;
    update agent_tasks set status='failed',error=fel where id=t;
    select arende_id into a from zeus_stoppvakt where task_id=t and typ='felko';
    if a is null and exists(select from agent_tasks where id=t and i_felko) then
      a:=zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','felko','signatur',m,
        'rubrik',m,'beskrivning',fel,'nasta_atgard','utred','task_id',t));
      insert into zeus_stoppvakt(typ,task_id,felko_at,arende_id)
        select 'felko',t,felko_at,a from agent_tasks where id=t;
    end if;
    if a is not null then perform zeus_utredning_felko(a,true); end if;
    prov:=array_append(prov,a is not null and exists(select from agent_tasks where id=t and status='failed' and i_felko)
      and not zeus_utredning_tillfalligt_fel(fel));
    prov:=array_append(prov,zeus_tillfalligt_fel(fel||', 1x kvot') and zeus_tillfalligt_fel(fel||', 2x anslutning')
      and not zeus_tillfalligt_fel('HTTP 409 ingen_modell: 2x saknad rollbehörighet'));
    raise exception 'rollback 473';
  exception when raise_exception then if sqlerrm<>'rollback 473' then raise; end if; end;
  return query select namn,coalesce(prov[i],false),i||'/7'
    from unnest(array['utan kvitto','utan topp','topp utan kvitto','granska','klar utan godkännande',
      'Pant 7 policyhopp utan omförsök','kvot, anslutning och roll']) with ordinality u(namn,i);
end $$;
revoke all on function public.zeus_selftest_reservgrind_473() from public,anon,authenticated,service_role;
