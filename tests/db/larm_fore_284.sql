-- 284, före migrationen: fixturer som engångsstädningen i 284 ska hantera. Körs av selftest.sh direkt före
-- 284_larm_utreds_inte_automatiskt.sql. Utfallet prövas av larm_stadning_284.sql, och fixturerna städas bort
-- av larm_utreds_inte_284.sql.
--
-- Ärenden utan utredning:
--   prov284:merge:oppen        öppet mergeärende                          -> stängs
--   prov284:merge:agaren       mergeärende som ligger hos ägaren          -> orört
--   prov284:annan              ärende från en annan källa (stoppvakt)     -> orört
-- Ärenden med en pågående utredning, ett per läge som utredningens uppdrag kan ha:
--   prov284:merge:koad         uppdraget väntar (pending)                 -> uppdrag och utredning avbryts, ärendet stängs
--   prov284:ddl:koad           uppdraget väntar (pending)                 -> uppdrag och utredning avbryts, ärendet stängs
--   prov284:merge:omforsok     fallet, väntar på nytt försök              -> uppdrag och utredning avbryts, ärendet stängs
--   prov284:merge:agarens      väntar (pending), ärendet hos ägaren       -> uppdrag och utredning avbryts, ärendet öppet hos ägaren
--   prov284:merge:tagen        taget av molnet (claimed)                  -> orört
--   prov284:ddl:kors           körs (running)                             -> orört
--   prov284:merge:godkannande  väntar på godkännande (waiting_approval)   -> orört
--   prov284:merge:klart        klart, resultatet väntar på svepet         -> orört; svepet i 261 avslutar utredningen
--   prov284:ddl:fallet         fallet för gott (i felkön)                 -> orört; svepet i 261 räknar försöket
--   prov284:merge:avbrutet     uppdraget avbrutet av någon annan          -> orört; svepet i 261 avslutar utredningen
\set ON_ERROR_STOP on
-- Definitionen som den var före 284 sparas, så att provet kan visa att 284 bara lägger till och att
-- återställningen ger exakt samma text tillbaka.
drop table if exists prov284_fore;
create table prov284_fore as
  select pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure) as def;
do $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  f record;
  a uuid;
  t uuid;
begin
  if ws is null then raise exception 'prov 284: arbetsytan zeus saknas'; end if;
  if to_regprocedure('zeus_utredning_undantagen(text)') is not null then
    raise exception 'prov 284: fixturerna ska läggas före migration 284';
  end if;
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov284:merge:oppen',
    'ansvarig', 'claude', 'rubrik', 'Prov 284: öppet mergeärende', 'beskrivning', 'Fixtur för prov 284.'));
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov284:merge:agaren',
    'ansvarig', 'agaren', 'rubrik', 'Prov 284: mergeärende hos ägaren', 'beskrivning', 'Fixtur för prov 284.'));
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov284:annan',
    'ansvarig', 'zeus', 'rubrik', 'Prov 284: ärende från en annan källa', 'beskrivning', 'Fixtur för prov 284.'));
  for f in
    select * from (values
      ('merge_vakt', 'prov284:merge:koad',        'pending'),
      ('ddl_vakt',   'prov284:ddl:koad',          'pending'),
      ('merge_vakt', 'prov284:merge:omforsok',    'omforsok'),
      ('merge_vakt', 'prov284:merge:agarens',     'agarens'),
      ('merge_vakt', 'prov284:merge:tagen',       'claimed'),
      ('ddl_vakt',   'prov284:ddl:kors',          'running'),
      ('merge_vakt', 'prov284:merge:godkannande', 'waiting_approval'),
      ('merge_vakt', 'prov284:merge:klart',       'completed'),
      ('ddl_vakt',   'prov284:ddl:fallet',        'failed'),
      ('merge_vakt', 'prov284:merge:avbrutet',    'cancelled')) as v(kalla, signatur, lage)
  loop
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', f.kalla, 'signatur', f.signatur,
      'ansvarig', 'claude', 'rubrik', 'Prov 284: ärende med utredning (' || f.lage || ')', 'beskrivning', 'Fixtur för prov 284.'));
    insert into agent_tasks (goal, workspace_id)
    values ('[TEXTLÄGE] [KLASS:skriva] Prov 284: utredning (fixtur, körs aldrig).', ws) returning id into t;
    insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
    values (a, 1, t, 'prov', 'prov-modell', 20);
    update zeus_arende set status = 'pagar', forsok = 1, uppdaterad_at = now(),
           ansvarig = case when f.lage = 'agarens' then 'agaren' else ansvarig end
     where id = a;
    -- Uppdragets läge sätts direkt, som databasens egna funktioner gör (zeus.uppdrag_fn), utan att något körs.
    perform set_config('zeus.uppdrag_fn', '1', true);
    if f.lage = 'omforsok' then
      update agent_tasks set status = 'failed', error = 'Prov 284: tillfälligt fel', nasta_forsok_at = now() + interval '1 hour' where id = t;
    elsif f.lage = 'claimed' then
      update agent_tasks set status = 'claimed', claimed_at = now() where id = t;
    elsif f.lage = 'running' then
      update agent_tasks set status = 'running', claimed_at = now(), started_at = now() where id = t;
    elsif f.lage = 'waiting_approval' then
      update agent_tasks set status = 'waiting_approval', claimed_at = now(), started_at = now() where id = t;
    elsif f.lage = 'completed' then
      update agent_tasks set status = 'completed', completed_at = now(),
             result = E'Larmet gäller en ändring som redan är granskad.\nÅTGÄRD: STÄNG\nORSAK: TEKNISK' where id = t;
    elsif f.lage = 'failed' then
      update agent_tasks set status = 'failed', error = 'Prov 284: modellen svarade inte', i_felko = true, felko_at = now() where id = t;
    elsif f.lage = 'cancelled' then
      update agent_tasks set status = 'cancelled' where id = t;
    end if;
    perform set_config('zeus.uppdrag_fn', '', true);
  end loop;
  -- Fixturerna ska ha just de lägen som provet säger, annars prövar provet något annat än det påstår.
  if (select count(*) from zeus_utredning u join zeus_arende x on x.id = u.arende_id join agent_tasks k on k.id = u.task_id
       where x.signatur like 'prov284:%' and u.status = 'pagar'
         and (x.signatur, k.status, k.i_felko, k.nasta_forsok_at is not null) in (
           ('prov284:merge:koad', 'pending', false, false), ('prov284:ddl:koad', 'pending', false, false),
           ('prov284:merge:agarens', 'pending', false, false),
           ('prov284:merge:omforsok', 'failed', false, true), ('prov284:merge:tagen', 'claimed', false, false),
           ('prov284:ddl:kors', 'running', false, false), ('prov284:merge:godkannande', 'waiting_approval', false, false),
           ('prov284:merge:klart', 'completed', false, false), ('prov284:ddl:fallet', 'failed', true, false),
           ('prov284:merge:avbrutet', 'cancelled', false, false))) <> 10
     or (select ansvarig from zeus_arende where signatur = 'prov284:merge:agarens') <> 'agaren' then
    raise exception 'prov 284: fixturerna fick inte de lägen som provet förutsätter';
  end if;
end $$;
