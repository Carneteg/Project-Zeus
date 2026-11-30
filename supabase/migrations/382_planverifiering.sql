-- #1185: innehållsunderkännande vid planeringens försökstak.
do $kontroll$
begin
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_uppdrag_forsok_guard()')) is distinct from 'c70fe8b31ca72ed82e51c4974bd95e77' then
    raise exception '382: oväntad källa för uppdragsvakten före installation';
  end if;
end
$kontroll$;

create or replace function zeus_uppdrag_forsok_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  aktiv boolean := old.status in ('claimed', 'running', 'waiting_approval');
  max_omforsok int;
  vanta int;
  v_verifiering jsonb;
begin
  -- Försök, felkö och tidigare kostnad skrivs bara av databasen själv.
  if coalesce(current_setting('zeus.uppdrag_fn', true), '') <> '1' then
    new.forsok := old.forsok;
    new.nasta_forsok_at := old.nasta_forsok_at;
    new.i_felko := old.i_felko;
    new.felko_at := old.felko_at;
    new.felko_orsak := old.felko_orsak;
    new.tidigare_kostnad_sek := old.tidigare_kostnad_sek;
    new.tidigare_tokens_in := old.tidigare_tokens_in;
    new.tidigare_tokens_out := old.tidigare_tokens_out;
  end if;

  -- En körning som skriver sin kostnad läggs ovanpå de tidigare försöken.
  -- (Skriver workern exakt samma belopp som redan står räknas det som
  -- oförändrat; med kronor på fyra decimaler är det försumbart.)
  if aktiv then
    if new.cost_sek is not null and new.cost_sek is distinct from old.cost_sek then
      new.cost_sek := new.cost_sek + old.tidigare_kostnad_sek;
    end if;
    if new.tokens_in is not null and new.tokens_in is distinct from old.tokens_in then
      new.tokens_in := new.tokens_in + old.tidigare_tokens_in;
    end if;
    if new.tokens_out is not null and new.tokens_out is distinct from old.tokens_out then
      new.tokens_out := new.tokens_out + old.tidigare_tokens_out;
    end if;
  end if;

  -- Ett innehållsunderkännande vid försökstaket behöver en ansvarig.
  -- Ärendet och slutstatusen skrivs i samma transaktion.
  if aktiv and new.status = 'failed'
     and old.rad_id is null
     and (old.goal like '[TEXTLÄGE] [BYGGPLAN %' or old.goal like '[TEXTLÄGE] [OMPLANERA %')
     and starts_with(new.error, '[planverifiering_uttomd] ') then
    select e.data into v_verifiering
      from agent_events e
     where e.task_id = old.id and e.worker_id = old.claimed_by
       and e.event_type in ('agent_verification_exhausted', 'agent_verification_failed')
       and e.created_at >= coalesce(old.claimed_at, old.started_at, old.created_at)
     order by e.created_at desc, e.id desc
     limit 1;
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'planverifiering',
      'signatur', 'planverifiering:' || old.id,
      'ansvarig', 'claude', 'task_id', old.id,
      'project_id', (select p.id from board_projects p
                      where p.id = coalesce(old.projekt_id, zeus_kalluppdrag_projekt(old.goal))),
      'migration', '382',
      'rubrik', 'Planen underkändes vid verifieringens försökstak',
      'beskrivning', 'Verifierarens sista skäl: ' || coalesce(nullif(btrim(v_verifiering ->> 'feedback'), ''),
        'saknas i händelseloggen.'),
      'nasta_atgard', 'Läs verifierarens skäl och rätta planeringsunderlaget före nästa planeringsuppdrag.',
      'underlag', jsonb_build_object('forsok', coalesce(v_verifiering -> 'attempts', v_verifiering -> 'attempt'))));
    new.forsok := old.forsok + 1;
    new.nasta_forsok_at := null;
    new.i_felko := false;
    new.felko_at := null;
    new.felko_orsak := null;
    return new;
  end if;

  -- Ett misslyckat försök: kör igen efter en väntetid, eller lägg i felkön.
  if aktiv and new.status = 'failed' then
    new.forsok := old.forsok + 1;
    max_omforsok := (zeus_installning('exekverare.omforsok') #>> '{}')::int;
    if zeus_tillfalligt_fel(new.error) and new.forsok <= max_omforsok then
      vanta := (zeus_installning('exekverare.omforsok_forsta_s') #>> '{}')::int * power(4, new.forsok - 1)::int;
      new.status := 'pending';
      new.nasta_forsok_at := now() + make_interval(secs => vanta);
      new.claimed_by := null;
      new.claimed_at := null;
      new.started_at := null;
      new.completed_at := null;
      new.tidigare_kostnad_sek := coalesce(new.cost_sek, 0);
      new.tidigare_tokens_in := coalesce(new.tokens_in, 0);
      new.tidigare_tokens_out := coalesce(new.tokens_out, 0);
      insert into agent_events (task_id, worker_id, event_type, data)
      values (new.id, old.claimed_by, 'task_retry_scheduled',
              jsonb_build_object('forsok', new.forsok, 'vantar_s', vanta, 'fel', left(new.error, 300)));
    else
      new.i_felko := true;
      new.felko_at := now();
      new.felko_orsak := case
        when new.error is null then 'Uppdraget kördes klart men lyckades inte. Det körs inte igen automatiskt.'
        when zeus_tillfalligt_fel(new.error) then 'Tillfälligt fel som kvarstod efter ' || max_omforsok || ' omförsök.'
        else 'Felet går inte att lösa genom att köra igen.'
      end;
      insert into agent_events (task_id, worker_id, event_type, data)
      values (new.id, old.claimed_by, 'task_to_felko',
              jsonb_build_object('forsok', new.forsok, 'orsak', new.felko_orsak, 'fel', left(new.error, 300)));
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.zeus_uppdrag_forsok_guard()
  from public, anon, authenticated;

-- Driftprovet läser bara det installerade schemat. Beteendet prövas i tests/db.
create or replace function public.zeus_selftest_planverifiering_382()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Uppdragsvakt', exists (
    select 1 from pg_proc p
     where p.oid = to_regprocedure('public.zeus_uppdrag_forsok_guard()')
       and md5(p.prosrc) = 'cef072923fbf330d65fb53accf0e15f0' and p.prosecdef
  ), 'Versionen med ärende vid verifieringens försökstak är installerad'
  union all
  select 'Statusövergång', exists (
    select 1 from pg_trigger t
     where t.tgrelid = 'public.agent_tasks'::regclass
       and t.tgname = 'zeus_uppdrag_forsok_guard' and t.tgenabled = 'O'
       and t.tgfoid = to_regprocedure('public.zeus_uppdrag_forsok_guard()')
  ), 'Agentens statusuppdateringar går genom uppdragsvakten'
$$;
revoke all on function public.zeus_selftest_planverifiering_382()
  from public, anon, authenticated, service_role;
