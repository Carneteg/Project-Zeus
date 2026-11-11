-- 284, före migrationen: fixturer som engångsstädningen i 284 ska hantera. Körs av selftest.sh direkt före
-- 284_larm_utreds_inte_automatiskt.sql och städas bort av larm_utreds_inte_284.sql direkt efter.
--   prov284:merge:oppen   öppet mergeärende utan utredning            -> ska stängas
--   prov284:merge:koad    mergeärende med köad utredning (pending)    -> utredningen avbryts, ärendet stängs
--   prov284:ddl:koad      installationsärende med köad utredning      -> utredningen avbryts, ärendet stängs
--   prov284:merge:agaren  mergeärende som ligger hos ägaren           -> ska lämnas orört
--   prov284:annan         ärende från en annan källa (stoppvakt)      -> ska lämnas orört
\set ON_ERROR_STOP on
-- Definitionen som den var före 284 sparas, så att provet kan visa att 284 bara lägger till och att
-- återställningen ger exakt samma text tillbaka.
drop table if exists prov284_fore;
create table prov284_fore as
  select pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure) as def;
do $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  a uuid;
  t uuid;
  v_kalla text;
begin
  if ws is null then raise exception 'prov 284: arbetsytan zeus saknas'; end if;
  if to_regprocedure('zeus_utredning_undantagen(text)') is not null then
    raise exception 'prov 284: fixturerna ska läggas före migration 284';
  end if;
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov284:merge:oppen',
    'ansvarig', 'claude', 'rubrik', 'Prov 284: öppet mergeärende', 'beskrivning', 'Fixtur för prov 284.'));
  foreach v_kalla in array array['merge_vakt', 'ddl_vakt'] loop
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', v_kalla,
      'signatur', 'prov284:' || case v_kalla when 'merge_vakt' then 'merge' else 'ddl' end || ':koad',
      'ansvarig', 'claude', 'rubrik', 'Prov 284: ärende med köad utredning', 'beskrivning', 'Fixtur för prov 284.'));
    insert into agent_tasks (goal, workspace_id)
    values ('[TEXTLÄGE] [KLASS:skriva] Prov 284: köad utredning (fixtur, körs aldrig).', ws) returning id into t;
    insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, tak_sek)
    values (a, 1, t, 'prov', 'prov-modell', 20);
    update zeus_arende set status = 'pagar', forsok = 1, uppdaterad_at = now() where id = a;
  end loop;
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'prov284:merge:agaren',
    'ansvarig', 'agaren', 'rubrik', 'Prov 284: mergeärende hos ägaren', 'beskrivning', 'Fixtur för prov 284.'));
  perform zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'prov284:annan',
    'ansvarig', 'zeus', 'rubrik', 'Prov 284: ärende från en annan källa', 'beskrivning', 'Fixtur för prov 284.'));
end $$;
