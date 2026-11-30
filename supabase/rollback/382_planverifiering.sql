-- Återställ 042:s uppdragsvakt. Befintliga ärenden bevaras.
do $kontroll$
begin
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_uppdrag_forsok_guard()')) is distinct from 'cef072923fbf330d65fb53accf0e15f0' then
    raise exception '382: oväntad källa för uppdragsvakten före återställning';
  end if;
end
$kontroll$;

create or replace function zeus_uppdrag_forsok_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  aktiv boolean := old.status in ('claimed', 'running', 'waiting_approval');
  max_omforsok int;
  vanta int;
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

drop function public.zeus_selftest_planverifiering_382();
