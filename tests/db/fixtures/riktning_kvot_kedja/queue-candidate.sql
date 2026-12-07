-- Candidate only; migration numbering/reservation and exact-head review remain.
-- Must not acquire the global budget lock here. The ordinary dispatcher can
-- fall through to a build and takes its build-order lock before budget.
create or replace function public.zeus_riktning_kvot_kopa()
returns uuid language plpgsql set search_path to public, pg_temp as $$
declare
  p_id uuid;
  t_id uuid;
  t agent_tasks;
begin
  if zeus_moln_hinder() is not null then return null; end if;
  -- Same ordering as the ordinary dispatcher; do not wait behind other work.
  if not pg_try_advisory_xact_lock(hashtext('zeus_moln_begar')) then return null; end if;
  select p.id, k.t_id into p_id,t_id
    from board_projects p
    cross join lateral (select zeus_riktning_kvot_kandidat(p.id) t_id) k
    where p.status='aktiv' and k.t_id is not null
    order by p.created_at,p.id limit 1
    for no key update of p skip locked;
  if t_id is null then return null; end if;
  select * into t from agent_tasks where id=t_id for update skip locked;
  if not found or zeus_riktning_kvot_kandidat(p_id) is distinct from t.id then return null; end if;

  -- Use the ordinary retry epoch before moving to pending (725). No
  -- artificial worker acknowledgement, raising budgets or change of goal.
  insert into agent_events(task_id,event_type,data,created_at)
  values(t.id,'felko_kor_igen',jsonb_build_object('aktor','zeus','via','riktning_kvot_omtag','project_id',p_id),
         now()-interval '1 microsecond');
  insert into agent_events(task_id,event_type,data)
  values(t.id,'riktning_kvot_omtag',jsonb_build_object('project_id',p_id,'felko_at',t.felko_at));
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='pending', i_felko=false, forsok=0, nasta_forsok_at=null,
    claimed_by=null, claimed_at=null, started_at=null, completed_at=null,
    tidigare_kostnad_sek=coalesce(cost_sek,0), tidigare_tokens_in=coalesce(tokens_in,0),
    tidigare_tokens_out=coalesce(tokens_out,0)
    where id=t.id and status='failed' and i_felko and felko_at=t.felko_at;
  if not found then
    raise exception 'Zeus omtag: felköposten ändrades före återkö';
  end if;
  perform set_config('zeus.uppdrag_fn','',true);
  return t.id;
end
$$;
revoke all on function public.zeus_riktning_kvot_kopa() from public, anon, authenticated, service_role;
