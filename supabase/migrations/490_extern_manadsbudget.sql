-- 490: a separately issued calendar-month grant. Installation spends nothing.
-- The existing one-off grant remains bounded to its original purpose and lifetime.
alter table public.zeus_extern_budget_488 add column budget_month date;
alter table public.zeus_extern_budget_488 drop constraint zeus_extern_budget_488_purpose_check;
alter table public.zeus_extern_budget_488 drop constraint zeus_extern_budget_488_max_sek_check;
alter table public.zeus_extern_budget_488 drop constraint zeus_extern_budget_488_check;
alter table public.zeus_extern_budget_488 add constraint extern_purpose_490 check(purpose in ('foretagsprov','foretagsradar'));
alter table public.zeus_extern_budget_488 add constraint extern_period_490 check(
 max_sek>0 and expires_at>issued_at and (
  (purpose='foretagsprov' and budget_month is null and max_sek<=25 and expires_at<=issued_at+interval '24 hours') or
  (purpose='foretagsradar' and max_sek<=100 and budget_month is not null
   and budget_month=date_trunc('month',issued_at at time zone 'Europe/Stockholm')::date
   and expires_at=((budget_month+interval '1 month') at time zone 'Europe/Stockholm'))
 ));
-- Closing/revoking or changing a request key never creates another monthly pot.
create unique index extern_project_month_490 on public.zeus_extern_budget_488(project_id,budget_month)
 where purpose='foretagsradar';

create function public.zeus_extern_manad_skapa_490(p_request text,p_project uuid,p_hash text,p_max numeric,
 p_month date,p_model text,p_input numeric,p_output numeric,p_prices text,p_owner text,p_companies text[])
 returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488; expiry timestamptz;
begin
 if session_user<>'postgres' and not public.is_admin() then raise exception '490: owner required'; end if;
 if p_max is null or p_max<=0 or p_max>100 or p_month is null
 or p_month<>date_trunc('month',now() at time zone 'Europe/Stockholm')::date
 or p_hash is null or p_hash!~'^[0-9a-f]{64}$'
 or p_input is null or p_input<=0 or p_input>=1000000 or p_output is null or p_output<=0 or p_output>=1000000
 or coalesce(length(p_prices),0)<20 or coalesce(length(p_owner),0)<20
 or coalesce(cardinality(p_companies),0) not between 1 and 9 or array_position(p_companies,null) is not null
 or not p_companies <@ array['catalystone','simployer','capitech','workz','tholin','medhelp','cypoint','framsikt','refraim']::text[]
 or not exists(select from board_projects p join zeus_projekt_import i on i.project_id=p.id
               where p.id=p_project and p.slug='kommunradar' and lower(i.repo)='carneteg/kommunradar')
 then raise exception '490: invalid monthly grant'; end if;
 expiry:=(p_month+interval '1 month') at time zone 'Europe/Stockholm';
 perform public.zeus_budget_globalt_lasa();
 if public.zeus_installning('nodstopp') is distinct from 'false'::jsonb then raise exception '490: nodstopp'; end if;
 select * into g from zeus_extern_budget_488 where request_key=p_request;
 if found then
  if g.purpose<>'foretagsradar' or (g.project_id,g.token_hash,g.max_sek,g.budget_month,g.model,g.input_rate,g.output_rate,g.price_evidence,g.owner_evidence,g.company_ids)
  is distinct from (p_project,p_hash,p_max,p_month,p_model,p_input,p_output,p_prices,p_owner,p_companies)
  then raise exception '490: conflicting grant request'; end if;
  return jsonb_build_object('id',g.id,'maxSEK',g.max_sek,'status',g.status,'expiresAt',g.expires_at,'duplicate',true);
 end if;
 if exists(select from zeus_extern_budget_488 where project_id=p_project and purpose='foretagsradar' and budget_month=p_month)
 then raise exception '490: monthly allocation already exists; reconcile the original'; end if;
 perform public.zeus_budget_globalt_prova(p_max);
 insert into zeus_extern_budget_488(request_key,project_id,purpose,scope,token_hash,max_sek,expires_at,model,
   provider,input_rate,output_rate,price_evidence,owner_evidence,company_ids,budget_month)
 values(p_request,p_project,'foretagsradar','kommunradar',p_hash,p_max,expiry,p_model,'openai',p_input,p_output,p_prices,p_owner,p_companies,p_month)
 returning * into g;
 return jsonb_build_object('id',g.id,'maxSEK',g.max_sek,'status',g.status,'expiresAt',g.expires_at,'duplicate',false);
end $$;

create or replace function public.zeus_extern_budget_status_488(p_id uuid,p_token text) returns jsonb
 language plpgsql security definer set search_path=public,pg_temp as $$
declare g zeus_extern_budget_488; used numeric;
begin
 g:=zeus_extern_auth_488(p_id,p_token);
 select coalesce(sum(case when status='not_sent' then 0 else reserved_sek end),0) into used from zeus_extern_anrop_488 where grant_id=g.id;
 return jsonb_build_object('source','zeus-ledger','scope',g.scope,'reservationId',g.id,'projectId',g.project_id,
 'purpose',g.purpose,'month',case when g.purpose='foretagsradar' then to_char(g.budget_month,'YYYY-MM') else to_char(g.issued_at at time zone 'UTC','YYYY-MM') end,'maxSEK',g.max_sek,
 'issuedAt',g.issued_at,'remainingSEK',g.max_sek-used,'expiresAt',g.expires_at,'status',g.status,'model',g.model,'provider',g.provider,
 'inputRate',g.input_rate,'outputRate',g.output_rate,'companyIds',g.company_ids,
 'canSpend',g.status='active' and g.expires_at>now() and g.max_sek>used and public.zeus_installning('nodstopp')='false'::jsonb);
end $$;
revoke all on function public.zeus_extern_manad_skapa_490(text,uuid,text,numeric,date,text,numeric,numeric,text,text,text[]) from public,anon,authenticated,service_role;
grant execute on function public.zeus_extern_manad_skapa_490(text,uuid,text,numeric,date,text,numeric,numeric,text,text,text[]) to authenticated;
-- Keep the existing service-only ACL explicit, including in static release checks.
revoke all on function public.zeus_extern_budget_status_488(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.zeus_extern_budget_status_488(uuid,text) to service_role;

create function public.zeus_selftest_extern_manad_490() returns table(test text,ok boolean,detalj text)
 language sql security definer set search_path=public,pg_temp as $$
 select q.test,q.ok,'Separata ändamål, en månadspott och oförändrad global bokföring'::text from (
 select 'month_unique',exists(select from pg_indexes where schemaname='public' and indexname='extern_project_month_490')
 union all select 'period_constraint',exists(select from pg_constraint where conrelid='public.zeus_extern_budget_488'::regclass and conname='extern_period_490')
 union all select 'owner_only_issue',not has_function_privilege('service_role','public.zeus_extern_manad_skapa_490(text,uuid,text,numeric,date,text,numeric,numeric,text,text,text[])','execute') and not has_function_privilege('anon','public.zeus_extern_manad_skapa_490(text,uuid,text,numeric,date,text,numeric,numeric,text,text,text[])','execute')
 union all select 'original_security',not exists(select from public.zeus_selftest_extern_budget_488() where not ok)
 ) q(test,ok)
$$;
revoke all on function public.zeus_selftest_extern_manad_490() from public,anon,authenticated,service_role;
