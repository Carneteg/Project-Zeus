-- 166 (tidigare 164, omnumrerad 2026-10-26): Preserve unknown Kain cost as NULL in the job ledger.
-- This is a representation fix; it never reconciles existing reservations.
-- Run only after migrations 160-163, which can redefine kain_slutfor.

alter table public.kain_uppdrag
  alter column cost_sek drop default,
  alter column cost_sek drop not null;

comment on column public.kain_uppdrag.cost_sek is
  'NULL means no verified monetary receipt; historical zeroes remain ambiguous and must be read with the central reservation.';

CREATE OR REPLACE FUNCTION public.kain_slutfor(p_token uuid, p_uppdrag_id uuid, p_instance text, p_fence bigint, p_status text, p_result jsonb DEFAULT NULL::jsonb, p_error text DEFAULT NULL::text, p_tokens_in integer DEFAULT 0, p_tokens_out integer DEFAULT 0, p_cost_sek numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_job kain_uppdrag%rowtype;
begin
  if p_status not in ('completed','failed') then raise exception 'kain_spärr: status måste vara completed eller failed'; end if;
  if p_result is not null and octet_length(p_result::text)>262144 then raise exception 'kain_spärr: resultat överstiger 256 KiB'; end if;
  if p_error is not null and char_length(p_error)>2000 then raise exception 'kain_spärr: feltext överstiger 2000 tecken'; end if;
  if coalesce(p_tokens_in,0)<0 or coalesce(p_tokens_out,0)<0 or coalesce(p_cost_sek,0)<0 then
    raise exception 'kain_spärr: räknare får inte vara negativa';
  end if;
  v_job := kain_minneskontroll(p_token,p_uppdrag_id,p_instance,p_fence);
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
    -- cancelled releases the reservation; actual cost remains counted on the
    -- direct task. The second update records the truthful terminal failure
    -- without entering the normal worker's retry loop (Kain owns its retries).
    update agent_tasks set status='cancelled',error='kain_terminal: '||coalesce(p_error,'okänt fel'),
      tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',i_felko=true,felko_at=now(),
      felko_orsak='Kain avslutade uppdraget som failed' where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  else
    -- Runner/provider failure after kain_kor with no trusted cost receipt.
    -- Never convert missing evidence to zero: keep the full reservation in
    -- okand_kostnad until an owner reconciliation supplies the actual cost.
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
end $function$
;
