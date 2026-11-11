-- Återställning 284: tillägget tas bort ur den installerade zeus_utredning_starta. Resten av funktionen,
-- dess ägare och rättigheter lämnas som de är (261:s eller 269:s definition, vilken som än är installerad).
-- Driftordning: kräver 284. Efter återställningen utreds merge- och installationslarm automatiskt igen.
-- Öppna ärenden som 284 gjorde till loggrader (underlag.undantag_284) blir incidentärenden igen.
-- Ärenden som 284 stängde och utredningar som 284 avbröt ligger kvar som historik och öppnas inte.
-- Inget raderas. Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $aterstall284$
declare
  v_def text := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
  v_tillagg text := $tillagg$  -- 284 (ägarbeslut 2026-11-11): merge- och installationslarm utreds inte automatiskt. Larmet står kvar som en
  -- öppen loggrad (klass info), så att svepet inte väljer det igen. Ingen utredning, inget uppdrag, ingen fråga.
  if zeus_utredning_undantagen(a.kalla) then
    update zeus_arende
       set klass = 'info', uppdaterad_at = now(),
           nasta_atgard = 'Loggat larm (284): utreds inte automatiskt. Köägaren går igenom det i sitt pass.',
           underlag = underlag || jsonb_build_object('undantag_284', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
     where id = a.id;
    return null;
  end if;
$tillagg$;
  n int;
begin
  n := (length(v_def) - length(replace(v_def, v_tillagg, ''))) / length(v_tillagg);
  if n = 0 and position('zeus_utredning_undantagen' in v_def) = 0 then
    raise notice 'återställning 284: tillägget finns inte i zeus_utredning_starta. Funktionen lämnas orörd.';
  elsif n <> 1 then
    raise exception 'återställning 284: tillägget finns % gånger eller i annan form i zeus_utredning_starta. Ingenting ändrat.', n;
  else
    execute replace(v_def, v_tillagg, '');
  end if;
end $aterstall284$;

update zeus_arende
   set klass = 'incident', underlag = underlag - 'undantag_284', uppdaterad_at = now(),
       nasta_atgard = 'Utred händelsen och välj nästa åtgärd inom mandatet.'
 where status = 'oppen' and klass = 'info' and kalla in ('merge_vakt', 'ddl_vakt')
   -- Märket i underlag skrivs över om samma larm kommer igen (zeus_arende_oppna); texten i nasta_atgard står kvar.
   and (underlag ? 'undantag_284' or nasta_atgard like 'Loggat larm (284)%');

drop function if exists zeus_selftest_larm_utreds_inte_284();
drop function if exists zeus_utredning_undantagen(text);

do $efter284$
begin
  if position('zeus_utredning_undantagen' in pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure)) > 0 then
    raise exception 'återställning 284: zeus_utredning_starta nämner fortfarande undantaget';
  end if;
  if not has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
     or has_function_privilege('anon', 'zeus_utredning_starta(uuid,text)', 'execute')
     or has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute') then
    raise exception 'återställning 284: rättigheterna på zeus_utredning_starta är inte som i 261';
  end if;
end $efter284$;
