-- 488: begränsad delegation för ett befintligt projekts företagsprov.
-- Ingen budget höjs, inget projekt skapas och ingen tilldelning/nyckel utfärdas vid installation.
create table public.zeus_extern_budget_488 (
 id uuid primary key default gen_random_uuid(),
 request_key text not null unique check(length(request_key) between 8 and 160),
 project_id uuid not null references public.board_projects(id),
 purpose text not null check(purpose='foretagsprov'),
 scope text not null check(scope='kommunradar'),
 token_hash text not null check(token_hash ~ '^[0-9a-f]{64}$'),
 max_sek numeric not null check(max_sek>0 and max_sek<=25),
 provider text not null check(provider='openai'),
 model text not null check(length(model) between 1 and 150),
 input_rate numeric not null check(input_rate>0 and input_rate<1000000), output_rate numeric not null check(output_rate>0 and output_rate<1000000),
 price_evidence text not null check(length(price_evidence) between 20 and 2000),
 owner_evidence text not null check(length(owner_evidence) between 20 and 3000),
 company_ids text[] not null check(cardinality(company_ids) between 1 and 9 and array_position(company_ids,null) is null),
 status text not null default 'active' check(status in ('active','revoked','closed')),
 issued_at timestamptz not null default now(), expires_at timestamptz not null,
 closed_at timestamptz,
 check(expires_at>issued_at and expires_at<=issued_at+interval '24 hours')
);
create table public.zeus_extern_anrop_488 (
 id uuid primary key default gen_random_uuid(),
 grant_id uuid not null references public.zeus_extern_budget_488(id),
 request_key text not null check(length(request_key) between 8 and 200),
 request_hash text not null check(request_hash ~ '^[0-9a-f]{64}$'),
 company_id text not null,
 reserved_sek numeric not null check(reserved_sek>0),
 status text not null default 'reserved' check(status in ('reserved','known','unknown','not_sent')),
 input_tokens bigint, output_tokens bigint, cost_sek numeric,
 provider_model text, evidence_hash text, created_at timestamptz not null default now(), settled_at timestamptz,
 unique(grant_id,request_key),
 check((status in ('reserved','unknown') and cost_sek is null) or
       (status='known' and input_tokens>=0 and output_tokens>=0 and cost_sek>=0 and settled_at is not null) or
       (status='not_sent' and cost_sek=0 and settled_at is not null))
);
alter table public.zeus_extern_budget_488 enable row level security;
alter table public.zeus_extern_anrop_488 enable row level security;
revoke all on public.zeus_extern_budget_488,public.zeus_extern_anrop_488 from public,anon,authenticated,service_role;
comment on table public.zeus_extern_anrop_488 is 'Provider usage valued at frozen SEK budget rates; not proof of bank settlement. Unknown usage retains its reservation.';

create function public.zeus_extern_kostnad_488(p_workspace uuid) returns numeric
 language sql stable security definer set search_path=public,pg_temp as $$
 select coalesce(sum(r.cost_sek),0) from zeus_extern_anrop_488 r
 join zeus_extern_budget_488 g on g.id=r.grant_id join board_projects p on p.id=g.project_id
 where r.created_at >= (date_trunc('month',now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')
 and (p_workspace is null or p.workspace_id=p_workspace)
$$;
create function public.zeus_extern_reserverat_488() returns numeric
 language sql stable security definer set search_path=public,pg_temp as $$
 select coalesce(sum(greatest(g.max_sek-coalesce(r.known,0),0)),0)
 from zeus_extern_budget_488 g left join
 (select grant_id,sum(cost_sek) known from zeus_extern_anrop_488 group by grant_id) r on r.grant_id=g.id
 where g.status in ('active','revoked')
$$;

create function public.zeus_extern_budget_skapa_488(p_request text,p_project uuid,p_hash text,p_max numeric,
 p_expires timestamptz,p_model text,p_input numeric,p_output numeric,p_prices text,p_owner text,p_companies text[])
 returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488;
begin
 if session_user<>'postgres' and not public.is_admin() then raise exception '488: owner required'; end if;
 if p_max is null or p_max<=0 or p_max>25 or p_expires is null or p_expires<=now()
 or p_expires>now()+interval '24 hours' or p_hash is null or p_hash!~'^[0-9a-f]{64}$'
 or p_input is null or p_input<=0 or p_input>=1000000 or p_output is null or p_output<=0 or p_output>=1000000
 or coalesce(length(p_prices),0)<20 or coalesce(length(p_owner),0)<20
 or coalesce(cardinality(p_companies),0) not between 1 and 9 or array_position(p_companies,null) is not null
 or not p_companies <@ array['catalystone','simployer','capitech','workz','tholin','medhelp','cypoint','framsikt','refraim']::text[]
 or not exists(select from board_projects p join zeus_projekt_import i on i.project_id=p.id
                where p.id=p_project and p.slug='kommunradar' and lower(i.repo)='carneteg/kommunradar')
 then raise exception '488: invalid bounded grant'; end if;
 perform public.zeus_budget_globalt_lasa();
 if public.zeus_installning('nodstopp') is distinct from 'false'::jsonb then raise exception '488: nodstopp'; end if;
 select * into g from zeus_extern_budget_488 where request_key=p_request;
 if found then
  if (g.project_id,g.token_hash,g.max_sek,g.expires_at,g.model,g.input_rate,g.output_rate,g.price_evidence,g.owner_evidence,g.company_ids)
  is distinct from (p_project,p_hash,p_max,p_expires,p_model,p_input,p_output,p_prices,p_owner,p_companies)
  then raise exception '488: conflicting grant request'; end if;
  return jsonb_build_object('id',g.id,'maxSEK',g.max_sek,'status',g.status,'expiresAt',g.expires_at,'duplicate',true);
 end if;
 perform public.zeus_budget_globalt_prova(p_max);
 insert into zeus_extern_budget_488(request_key,project_id,purpose,scope,token_hash,max_sek,expires_at,model,
   provider,input_rate,output_rate,price_evidence,owner_evidence,company_ids)
 values(p_request,p_project,'foretagsprov','kommunradar',p_hash,p_max,p_expires,p_model,'openai',p_input,p_output,p_prices,p_owner,p_companies)
 returning * into g;
 return jsonb_build_object('id',g.id,'maxSEK',g.max_sek,'status',g.status,'expiresAt',g.expires_at,'duplicate',false);
end $$;

create function public.zeus_extern_auth_488(p_id uuid,p_token text) returns public.zeus_extern_budget_488
 language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488;
begin
 if p_token is null or length(p_token)<32 or length(p_token)>512 then raise exception '488: invalid capability'; end if;
 select * into g from zeus_extern_budget_488 where id=p_id;
 if not found or g.token_hash<>encode(sha256(convert_to(p_token,'UTF8')),'hex') then raise exception '488: invalid capability'; end if;
 return g;
end $$;
create function public.zeus_extern_budget_status_488(p_id uuid,p_token text) returns jsonb
 language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488; used numeric;
begin
 g:=zeus_extern_auth_488(p_id,p_token);
 select coalesce(sum(case when status='not_sent' then 0 else reserved_sek end),0) into used from zeus_extern_anrop_488 where grant_id=g.id;
 return jsonb_build_object('source','zeus-ledger','scope',g.scope,'reservationId',g.id,'projectId',g.project_id,
 'purpose',g.purpose,'month',to_char(g.issued_at at time zone 'UTC','YYYY-MM'),'maxSEK',g.max_sek,
 'issuedAt',g.issued_at,'remainingSEK',g.max_sek-used,'expiresAt',g.expires_at,'status',g.status,'model',g.model,'provider',g.provider,
 'inputRate',g.input_rate,'outputRate',g.output_rate,'companyIds',g.company_ids,
 'canSpend',g.status='active' and g.expires_at>now() and g.max_sek>used and public.zeus_installning('nodstopp')='false'::jsonb);
end $$;
create function public.zeus_extern_anrop_reservera_488(p_id uuid,p_token text,p_request text,p_sha text,p_company text,p_reserved numeric)
 returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488; r zeus_extern_anrop_488; used numeric;
begin
 g:=zeus_extern_auth_488(p_id,p_token);
 perform 1 from zeus_extern_budget_488 where id=g.id for update;
 select * into g from zeus_extern_budget_488 where id=g.id;
 select * into r from zeus_extern_anrop_488 where grant_id=g.id and request_key=p_request;
 if found then
  if (r.request_hash,r.company_id,r.reserved_sek) is distinct from (p_sha,p_company,p_reserved)
  then raise exception '488: conflicting paid request'; end if;
  return jsonb_build_object('id',r.id,'duplicate',true,'status',r.status);
 end if;
 if public.zeus_installning('nodstopp') is distinct from 'false'::jsonb then raise exception '488: nodstopp'; end if;
 if g.status<>'active' or g.expires_at<=now() or not p_company=any(g.company_ids)
 or p_company is null or p_reserved is null or p_reserved<=0 or p_reserved>g.max_sek
 then raise exception '488: grant not spendable'; end if;
 select coalesce(sum(case when status='not_sent' then 0 else reserved_sek end),0) into used from zeus_extern_anrop_488 where grant_id=g.id;
 if used+p_reserved>g.max_sek then raise exception '488: allocation exhausted'; end if;
 insert into zeus_extern_anrop_488(grant_id,request_key,request_hash,company_id,reserved_sek)
 values(g.id,p_request,p_sha,p_company,p_reserved) returning * into r;
 return jsonb_build_object('id',r.id,'duplicate',false,'status',r.status);
end $$;
create function public.zeus_extern_anrop_avrakna_488(p_id uuid,p_token text,p_request text,p_in bigint,p_out bigint,p_model text,p_evidence text,p_not_sent boolean default false)
 returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488; r zeus_extern_anrop_488; amount numeric; target text;
begin
 g:=zeus_extern_auth_488(p_id,p_token);
 perform public.zeus_budget_globalt_lasa();
 perform 1 from zeus_extern_budget_488 where id=g.id for update;
 select * into r from zeus_extern_anrop_488 where grant_id=g.id and request_key=p_request for update;
 if not found then raise exception '488: no paid reservation'; end if;
 if p_not_sent then
  if session_user<>'postgres' and not public.is_admin() then raise exception '488: only owner reconciles no dispatch'; end if;
  amount:=0; target:='not_sent';
 elsif p_in is null or p_out is null or p_in<0 or p_out<0 or p_in>100000000 or p_out>100000000
 or p_model is null or (p_model<>g.model and p_model not like g.model||'-%')
 or p_evidence is null or p_evidence!~'^[0-9a-f]{64}$'
 then amount:=null; target:='unknown';
 else amount:=(p_in*g.input_rate+p_out*g.output_rate)/1000000; target:='known'; end if;
 if r.status in ('known','not_sent') then
  if (r.status,r.input_tokens,r.output_tokens,r.cost_sek,r.provider_model,r.evidence_hash)
  is distinct from (target,p_in,p_out,amount,p_model,p_evidence) then raise exception '488: conflicting settlement'; end if;
  return jsonb_build_object('status',r.status,'costSEK',r.cost_sek,'duplicate',true);
 end if;
 update zeus_extern_anrop_488 set status=target,input_tokens=p_in,output_tokens=p_out,cost_sek=amount,
 provider_model=p_model,evidence_hash=p_evidence,settled_at=now() where id=r.id;
 if amount>r.reserved_sek then update zeus_extern_budget_488 set status='revoked' where id=g.id; end if;
 return jsonb_build_object('status',target,'costSEK',amount,'duplicate',false);
end $$;
create function public.zeus_extern_budget_avsluta_488(p_id uuid,p_close boolean default false) returns jsonb
 language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if session_user<>'postgres' and not public.is_admin() then raise exception '488: owner required'; end if;
 perform public.zeus_budget_globalt_lasa();
 perform 1 from zeus_extern_budget_488 where id=p_id for update;
 if not found then raise exception '488: missing grant'; end if;
 if p_close and exists(select from zeus_extern_anrop_488 where grant_id=p_id and status in ('reserved','unknown'))
 then raise exception '488: unknown cost retains reservation'; end if;
 update zeus_extern_budget_488 set status=case when p_close then 'closed' else 'revoked' end,
 closed_at=case when p_close then now() else null end where id=p_id;
 return jsonb_build_object('status',case when p_close then 'closed' else 'revoked' end);
end $$;

do $patch488$
declare d text; b text;
begin
 select pg_get_functiondef(oid),prosrc into strict d,b from pg_proc where oid='public.zeus_manad_kostnad(uuid)'::regprocedure;
 if md5(b)<>'9640fc9f996e63b310fbd486e8d7e76a' or cardinality(string_to_array(d,b))<>2 then raise exception '488: unknown zeus_manad_kostnad source'; end if;
 execute replace(d,b,$body488$
select (with m as (
    select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
  ),
  zeus as (select id from public.zeus_workspaces where slug = 'zeus')
  select
    coalesce((select sum(v.kostnad_sek) from public.zeus_vaxel_log v, m
              where v.created_at >= m.start
                and (p_workspace is null or v.workspace_id = p_workspace)), 0)
  + coalesce((select sum(a.kostnad_sek) from public.zeus_modul_anrop a, m
              where a.created_at >= m.start
                and (p_workspace is null or a.workspace_id = p_workspace)), 0)
  + coalesce((select sum(t.cost_sek) from public.agent_tasks t, m
              where t.cost_sek is not null
                and t.created_at >= m.start
                and (p_workspace is null or t.workspace_id = p_workspace)
                and not exists (select 1 from public.zeus_vaxel_log v where v.task_id = t.id)), 0)
  + coalesce((select sum(l.amount_sek) from public.board_ledger l
              left join public.board_projects bp on bp.id = l.project_id, m
              where l.kind = 'köp' and l.status in ('godkänd', 'bokförd')
                and l.created_at >= m.start
                and (p_workspace is null
                     or bp.workspace_id = p_workspace
                     or (l.project_id is null and p_workspace = (select id from zeus)))), 0)
  + coalesce((select sum(p.runner_faktisk_sek)
              from public.zeus_v5_piloter p
              join public.zeus_bestallningar b on b.id = p.bestallning_id, m
              where p.runner_faktisk_sek is not null
                and p.runner_avstamd_at >= m.start
                and (p_workspace is null or b.workspace_id = p_workspace)), 0)) + public.zeus_extern_kostnad_488(p_workspace)
$body488$);
end $patch488$;

do $patch488$
declare d text; b text;
begin
 select pg_get_functiondef(oid),prosrc into strict d,b from pg_proc where oid='public.zeus_budget_reserverat()'::regprocedure;
 if md5(b)<>'a544622a40de88608363067a6c42886c' or cardinality(string_to_array(d,b))<>2 then raise exception '488: unknown zeus_budget_reserverat source'; end if;
 execute replace(d,b,$body488$
select (select
    coalesce((select sum(r.belopp_sek) from public.zeus_uppdrag_reservation r
              where r.status in ('reserverad', 'okand_kostnad')), 0)
    + coalesce((select sum(p.max_total_sek) from public.zeus_v5_piloter p
                where p.reservationslage in ('aktiv', 'okand_kostnad')), 0)) + public.zeus_extern_reserverat_488()
$body488$);
end $patch488$;
revoke all on function public.zeus_extern_kostnad_488(uuid) from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_reserverat_488() from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_budget_skapa_488(text,uuid,text,numeric,timestamptz,text,numeric,numeric,text,text,text[]) from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_auth_488(uuid,text) from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_budget_status_488(uuid,text) from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_anrop_reservera_488(uuid,text,text,text,text,numeric) from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_anrop_avrakna_488(uuid,text,text,bigint,bigint,text,text,boolean) from public,anon,authenticated,service_role;
revoke all on function public.zeus_extern_budget_avsluta_488(uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function public.zeus_extern_budget_status_488(uuid,text) to service_role;
grant execute on function public.zeus_extern_anrop_reservera_488(uuid,text,text,text,text,numeric) to service_role;
grant execute on function public.zeus_extern_anrop_avrakna_488(uuid,text,text,bigint,bigint,text,text,boolean) to service_role;
grant execute on function public.zeus_extern_budget_skapa_488(text,uuid,text,numeric,timestamptz,text,numeric,numeric,text,text,text[]) to authenticated;
grant execute on function public.zeus_extern_budget_avsluta_488(uuid,boolean) to authenticated;

-- Read-only deployment witness; behavior is exercised on an isolated PostgreSQL fixture in CI.
create function public.zeus_selftest_extern_budget_488() returns table(test text,ok boolean,detalj text)
 language sql security definer set search_path=public,pg_temp as $$
 select q.test,q.ok,'Privat ledger, exakta rättigheter och globala kopplingar'::text from (
 select 'rls', (select count(*)=2 and bool_and(c.relrowsecurity) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relname in ('zeus_extern_budget_488','zeus_extern_anrop_488'))
 union all select 'no_raw_api',not exists(select from (values('anon'),('authenticated'),('service_role')) r(role), (values('zeus_extern_budget_488'),('zeus_extern_anrop_488')) t(tab) where has_table_privilege(r.role,'public.'||t.tab,'SELECT,INSERT,UPDATE,DELETE'))
 union all select 'no_public_consumer',not exists(select from (values('anon'),('authenticated')) r(role), (values('public.zeus_extern_budget_status_488(uuid,text)'),('public.zeus_extern_anrop_reservera_488(uuid,text,text,text,text,numeric)'),('public.zeus_extern_anrop_avrakna_488(uuid,text,text,bigint,bigint,text,text,boolean)')) f(sig) where has_function_privilege(r.role,f.sig,'EXECUTE'))
 union all select 'consumer_service_only',has_function_privilege('service_role','public.zeus_extern_budget_status_488(uuid,text)','EXECUTE') and not has_function_privilege('service_role','public.zeus_extern_budget_skapa_488(text,uuid,text,numeric,timestamptz,text,numeric,numeric,text,text,text[])','EXECUTE')
 union all select 'global_reservation_hook',strpos((select prosrc from pg_proc where oid='public.zeus_budget_reserverat()'::regprocedure),'public.zeus_extern_reserverat_488()')>0
 union all select 'global_cost_hook',strpos((select prosrc from pg_proc where oid='public.zeus_manad_kostnad(uuid)'::regprocedure),'public.zeus_extern_kostnad_488(p_workspace)')>0
 ) q(test,ok)
$$;
revoke all on function public.zeus_selftest_extern_budget_488() from public,anon,authenticated,service_role;
