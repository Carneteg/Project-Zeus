-- Run the entire rollback in ONE transaction. No financial/audit data may be removed by rollback. Forward repair after any real grant.
do $$ begin perform public.zeus_budget_globalt_lasa(); if exists(select from public.zeus_extern_budget_488) then raise exception '488: grants exist; revoke and forward-repair'; end if; end $$;
do $undo488$
declare d text;b text;
begin
 select pg_get_functiondef(oid),prosrc into strict d,b from pg_proc where oid='public.zeus_manad_kostnad(uuid)'::regprocedure;
 if md5(b)<>'a3584fca3e70d46d336082cdf373dd51' then raise exception '488: unknown rollback source'; end if;
 execute replace(d,b,$original488$
  with m as (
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
                and (p_workspace is null or b.workspace_id = p_workspace)), 0)
$original488$);
end $undo488$;
do $undo488$
declare d text;b text;
begin
 select pg_get_functiondef(oid),prosrc into strict d,b from pg_proc where oid='public.zeus_budget_reserverat()'::regprocedure;
 if md5(b)<>'d49e8f7b2a7cd40704c4d2e21d8a17b7' then raise exception '488: unknown rollback source'; end if;
 execute replace(d,b,$original488$
  select
    coalesce((select sum(r.belopp_sek) from public.zeus_uppdrag_reservation r
              where r.status in ('reserverad', 'okand_kostnad')), 0)
    + coalesce((select sum(p.max_total_sek) from public.zeus_v5_piloter p
                where p.reservationslage in ('aktiv', 'okand_kostnad')), 0)
$original488$);
end $undo488$;
drop function public.zeus_extern_budget_avsluta_488(uuid,boolean);
drop function public.zeus_extern_anrop_avrakna_488(uuid,text,text,bigint,bigint,text,text,boolean);
drop function public.zeus_extern_anrop_reservera_488(uuid,text,text,text,text,numeric);
drop function public.zeus_selftest_extern_budget_488();
drop function public.zeus_extern_budget_status_488(uuid,text);
drop function public.zeus_extern_auth_488(uuid,text);
drop function public.zeus_extern_budget_skapa_488(text,uuid,text,numeric,timestamptz,text,numeric,numeric,text,text,text[]);
drop function public.zeus_extern_reserverat_488();
drop function public.zeus_extern_kostnad_488(uuid);
drop table public.zeus_extern_anrop_488;
drop table public.zeus_extern_budget_488;
