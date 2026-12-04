-- Återställ 403: pulsen får tillbaka 401:s källtext (tillägget tas bort vid samma ankare, md5 kontrolleras före och
-- efter), 403:s funktioner och inställningen tas bort. Kan köras igen.
-- Bevaras som historik: kort som svepet satte inaktuella, avstämningar som redan gjorts (zeus_vaxel_log, en bokförd
-- kostnad ändras inte tillbaka), raderna i zeus_sjalvandring och händelserna i agent_events.
do $puls403$
declare
  v_fn regprocedure := 'public.zeus_projektpuls_401()'::regprocedure;
  v_def text := pg_get_functiondef('public.zeus_projektpuls_401()'::regprocedure);
  v_ankare text := $ankare$  -- 0. Stäng 401:s ärenden vars orsak är borta.
$ankare$;
  v_tillagg text := $tillagg$  -- 403 (Tobias 2026-12-03, "fortsätt och bygg den"): först stängs tekniska kort vars orsak är borta, och små
  -- osäkra modellkostnader stäms av utan ägarfråga (zeus_tekniska_kort_403). Ett fel där stoppar inte pulsen.
  begin
    perform zeus_tekniska_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'svepet', 'fel', left(sqlerrm, 300)));
  end;

$tillagg$;
  v text;
begin
  select md5(prosrc) into v from pg_proc where oid = v_fn;
  if v = '84b31b79d951ec5814edc6614e998c70' then
    raise notice '403: pulsen har redan 401:s källtext. Ingen ändring.';
    return;
  end if;
  if v is distinct from 'a7cdf6c3374ad10036240aefcaa38a3c' then
    raise exception '403: zeus_projektpuls_401 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute replace(v_def, v_tillagg || v_ankare, v_ankare);
  select md5(prosrc) into v from pg_proc where oid = v_fn;
  if v is distinct from '84b31b79d951ec5814edc6614e998c70' then
    raise exception '403: pulsen fick inte tillbaka 401:s källtext (md5 %)', v;
  end if;
end $puls403$;

drop function if exists public.zeus_selftest_tekniska_kort_403();
drop function if exists public.zeus_tekniska_kort_403();
drop function if exists public.zeus_utredning_kort_403();
drop function if exists public.zeus_utredning_kort_skal_403(uuid);
drop function if exists public.zeus_cockpit_kort_403();
drop function if exists public.zeus_avstamning_auto_403(uuid);
drop function if exists public.zeus_avstamning_hinder_403(uuid);
drop function if exists public.zeus_avstamning_troskel_403();
delete from zeus_installningar where nyckel = 'projektpuls.avst_agartroskel_sek';
