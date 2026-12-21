-- Run atomically. Audit rows are retained; after a monthly grant exists use forward repair.
do $$begin
 perform public.zeus_budget_globalt_lasa();
 lock table public.zeus_extern_budget_488 in access exclusive mode;
 if exists(select from public.zeus_extern_budget_488 where purpose='foretagsradar')
 then raise exception '490: monthly audit exists; forward repair required';end if;
end$$;
drop function public.zeus_selftest_extern_manad_490();
drop function public.zeus_extern_manad_skapa_490(text,uuid,text,numeric,date,text,numeric,numeric,text,text,text[]);
create or replace function public.zeus_extern_budget_status_488(p_id uuid,p_token text) returns jsonb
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
drop index public.extern_project_month_490;
alter table public.zeus_extern_budget_488 drop constraint extern_period_490;
alter table public.zeus_extern_budget_488 drop constraint extern_purpose_490;
alter table public.zeus_extern_budget_488 drop column budget_month;
alter table public.zeus_extern_budget_488 add constraint zeus_extern_budget_488_purpose_check check(purpose='foretagsprov');
alter table public.zeus_extern_budget_488 add constraint zeus_extern_budget_488_max_sek_check check(max_sek>0 and max_sek<=25);
alter table public.zeus_extern_budget_488 add constraint zeus_extern_budget_488_check check(expires_at>issued_at and expires_at<=issued_at+interval '24 hours');
