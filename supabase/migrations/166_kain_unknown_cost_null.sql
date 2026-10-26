-- 166: Unknown Kain cost is NULL, never evidence for release or a new run.
-- Stacked after 163/164 and main's 165. No historical rows are rewritten.
-- CREATE OR REPLACE preserves kain_slutfor's owner and exact proacl.
alter table public.kain_uppdrag
  alter column cost_sek drop default,
  alter column cost_sek drop not null;
comment on column public.kain_uppdrag.cost_sek is
  'NULL means no verified monetary receipt; historical zeroes remain ambiguous and must be read with the central reservation.';

-- NOT VALID preserves historical data while enforcing new inserts/updates.
do $$ begin
  if not exists(select 1 from pg_constraint where conrelid='public.kain_uppdrag'::regclass
    and conname='kain_uppdrag_cost_finite_166') then
    alter table public.kain_uppdrag add constraint kain_uppdrag_cost_finite_166
      check (cost_sek is null or (cost_sek >= 0 and cost_sek::text not in ('NaN','Infinity','-Infinity'))) not valid;
  end if;
  if not exists(select 1 from pg_constraint where conrelid='public.agent_tasks'::regclass
    and conname='agent_tasks_kain_cost_finite_166') then
    alter table public.agent_tasks add constraint agent_tasks_kain_cost_finite_166
      check (source is distinct from 'kain' or cost_sek is null
        or (cost_sek >= 0 and cost_sek::text not in ('NaN','Infinity','-Infinity'))) not valid;
  end if;
end $$;

create or replace function kain_slutfor(
  p_token uuid,p_uppdrag_id uuid,p_instance text,p_fence bigint,
  p_status text,p_result jsonb default null,p_error text default null,
  p_tokens_in integer default 0,p_tokens_out integer default 0,
  p_cost_sek numeric default null
) returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare v_job kain_uppdrag%rowtype;
begin
  if p_status not in ('completed','failed') then raise exception 'kain_spärr: status måste vara completed eller failed'; end if;
  if p_result is not null and octet_length(p_result::text)>262144 then raise exception 'kain_spärr: resultat överstiger 256 KiB'; end if;
  if p_error is not null and char_length(p_error)>2000 then raise exception 'kain_spärr: feltext överstiger 2000 tecken'; end if;
  if p_cost_sek is not null and (p_cost_sek < 0 or p_cost_sek::text in ('NaN','Infinity','-Infinity')) then
    raise exception 'kain_spärr: kostnaden måste vara ett ändligt belopp >= 0';
  end if;
  if coalesce(p_tokens_in,0)<0 or coalesce(p_tokens_out,0)<0 then
    raise exception 'kain_spärr: räknare får inte vara negativa';
  end if;
  v_job:=kain_minneskontroll(p_token,p_uppdrag_id,p_instance,p_fence);
  if v_job.task_id is null then raise exception 'kain_spärr: uppdraget saknar budgetbindning'; end if;
  update kain_uppdrag set status=p_status,
    result=case when p_status='completed' then p_result end,
    error=case when p_status='failed' then p_error end,
    tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
    completed_at=clock_timestamp()
   where id=v_job.id and fence=p_fence;
  if p_status='completed' then
    update agent_tasks set status='completed',result=coalesce(p_result,'{}'::jsonb)::text,
      error=null,tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
  elsif p_cost_sek is not null then
    update agent_tasks set status='cancelled',error='kain_terminal: '||coalesce(p_error,'okänt fel'),
      tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',i_felko=true,felko_at=now(),
      felko_orsak='Kain avslutade uppdraget som failed' where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  else
    update agent_tasks set status='pending',claimed_by=null,claimed_at=null
      where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',error='kain_terminal: '||coalesce(p_error,'okänt fel'),
      tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=null,
      i_felko=true,felko_at=now(),
      felko_orsak='Kain saknar tillförlitligt kostnadskvitto; kostnaden måste stämmas av'
      where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  end if;
  perform kain_event_logga(v_job.id,case when p_status='completed' then 'slutford' else 'fel' end,
    jsonb_build_object('instance',p_instance,'attempt',v_job.attempts,'fence',p_fence,
      'error',case when p_status='failed' then p_error end),p_cost_sek);
  return jsonb_build_object('id',v_job.id,'task_id',v_job.task_id,'status',p_status,'fence',p_fence);
end $$;

-- Keep 146's accounting/reconciliation and 163's immutable governance intact.
-- A terminal NULL Kain result cannot become a queue item, cancellation or
-- fabricated zero. The existing explicit owner reconciliation changes the
-- reservation first, so a verified settlement can still book its amount.
create or replace function public.kain_unknown_task_guard_166()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if old.status in ('completed','failed','cancelled')
     and exists(select 1 from public.kain_uppdrag k join public.zeus_uppdrag_reservation r on r.task_id=k.task_id
       where k.task_id=old.id and k.status in ('completed','failed','cancelled')
         and r.status='okand_kostnad')
     and (new.status in ('pending','claimed','running','cancelled')
          or new.cost_sek is distinct from old.cost_sek) then
    raise exception 'kain_spärr: okänd kostnad måste stämmas av före ny körning eller frisläppning';
  end if;
  return new;
end $$;
revoke all on function public.kain_unknown_task_guard_166() from public,anon,authenticated,service_role;
do $$ begin
  if not exists(select 1 from pg_trigger where tgrelid='public.agent_tasks'::regclass
    and tgname='zz_kain_unknown_task_guard_166' and not tgisinternal) then
    create trigger zz_kain_unknown_task_guard_166 before update on public.agent_tasks
      for each row execute function public.kain_unknown_task_guard_166();
  end if;
end $$;

-- The older reconciliation helper can receive NaN even when a legacy task
-- already contains zero and therefore does not update task.cost_sek. Protect
-- the Kain reservation write without replacing the shared146 helper.
create or replace function public.kain_reservation_cost_guard_166()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if new.avvikelse_sek is not null
    and (new.avvikelse_sek < 0 or new.avvikelse_sek::text in ('NaN','Infinity','-Infinity'))
    and exists(select 1 from public.kain_uppdrag where task_id=new.task_id) then
    raise exception 'kain_spärr: avstämd kostnad måste vara ett ändligt belopp >= 0';
  end if;
  return new;
end $$;
revoke all on function public.kain_reservation_cost_guard_166() from public,anon,authenticated,service_role;
do $$ begin
  if not exists(select 1 from pg_trigger where tgrelid='public.zeus_uppdrag_reservation'::regclass
    and tgname='zz_kain_reservation_cost_guard_166' and not tgisinternal) then
    create trigger zz_kain_reservation_cost_guard_166 before insert or update on public.zeus_uppdrag_reservation
      for each row execute function public.kain_reservation_cost_guard_166();
  end if;
end $$;

-- Forward-only repair of146's existing owner reconciliation. Keep its exact
-- signature, owner, proacl, security and search_path; other direct tasks retain
-- their established positive/NULL update rule. Never infer this owner decision
-- from a terminal Kain cost or an absent runner event.
create or replace function zeus_uppdrag_reservation_avstam(p_task uuid, p_kostnad_sek numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_uppdrag_reservation;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren stämmer av en reservation';
  end if;
  select * into r from zeus_uppdrag_reservation where task_id = p_task for update;
  if not found or r.status <> 'okand_kostnad' then
    raise exception 'zeus_spärr: uppdraget har ingen reservation med okänd kostnad';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0
     or p_kostnad_sek::text in ('NaN','Infinity','-Infinity') then
    raise exception 'zeus_spärr: ange den verkliga kostnaden (0 eller mer)';
  end if;
  perform set_config('zeus.reservation_fn', '1', true);
  update zeus_uppdrag_reservation
     set status = case when p_kostnad_sek = 0 then 'frislappt' else 'avraknad' end,
         avvikelse_sek = case when p_kostnad_sek > r.belopp_sek then p_kostnad_sek - r.belopp_sek end
   where task_id = p_task;
  perform set_config('zeus.reservation_fn', '', true);
  -- Kostnaden bokförs i uppdraget, så att zeus_manad_kostnad räknar den (cost_sek för direkta uppdrag).
  if exists(select 1 from public.kain_uppdrag where task_id=p_task) then
    -- The locked old reservation was unknown. This explicit owner decision
    -- is authoritative even when an older ledger contains artifact0.
    update agent_tasks set cost_sek=p_kostnad_sek where id=p_task;
  elsif p_kostnad_sek > 0 then
    update agent_tasks set cost_sek = p_kostnad_sek where id = p_task and cost_sek is null;
  end if;
  return jsonb_build_object('task_id', p_task, 'kostnad_sek', p_kostnad_sek);
end $$;

