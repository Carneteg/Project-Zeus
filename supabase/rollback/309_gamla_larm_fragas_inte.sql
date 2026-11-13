-- Återställning av 309: beteendevakten stänger åter bara ärenden utan utredningsförsök (264), 269 frågar som förut,
-- och hjälpfunktionen och självtestet tas bort. Ändringarna tas bort vid samma exakta text som 309 satte in; finns
-- den inte, eller mer än en gång, stannar återställningen utan ändring. Frågor och ärenden som 309 hann stänga
-- eller göra inaktuella öppnas inte igen.

do $vakt309$
declare
  v_fn regprocedure := 'zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure;
  v_def text := pg_get_functiondef('zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure);
  v_ankare text := $ankare$                where x.kalla = 'beteendevakt' and x.signatur = 'beteende:' || k and x.status = 'oppen' and x.forsok = 0 loop
        perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (262): kontrollen är grön igen.');
$ankare$;
  v_ny text := $ny$                where x.kalla = 'beteendevakt' and x.signatur = 'beteende:' || k and x.status = 'oppen' loop
        -- 309 (Tobias 2026-11-13): stängs också efter ett utredningsförsök; en väntande 269-fråga blir inaktuell.
        perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (262): kontrollen är grön igen.');
        perform zeus_beteende_fraga_inaktuell_309(a.id);
$ny$;
  n int;
begin
  n := (length(v_def) - length(replace(v_def, v_ny, ''))) / length(v_ny);
  if n = 0 and position(v_ankare in v_def) > 0 then
    raise notice '309 återställning: zeus_beteendevakt_kor har redan 264:s text. Ingen ändring.';
    return;
  end if;
  if n <> 1 then
    raise exception '309 återställning: 309:s text finns % gånger i zeus_beteendevakt_kor. Ingenting ändrat.', n;
  end if;
  execute replace(v_def, v_ny, v_ankare);
  if position(v_ankare in pg_get_functiondef(v_fn)) = 0 then
    raise exception '309 återställning: 264:s text syns inte efteråt';
  end if;
end $vakt309$;

do $fraga309$
declare
  v_fn regprocedure := 'zeus_utredning_agarfraga_269(uuid)'::regprocedure;
  v_def text := pg_get_functiondef('zeus_utredning_agarfraga_269(uuid)'::regprocedure);
  v_ankare text := $ankare$  if a.id is null or a.status <> 'oppen' or a.klass = 'info' then return null; end if;
$ankare$;
  v_tillagg text := $tillagg$  -- 309 (Tobias 2026-11-13): ett beteendeärende vars senaste kontroll är grön blir ingen fråga; det stängs.
  if a.kalla = 'beteendevakt'
     and (select l.status from zeus_beteendevakt_logg l where l.kontroll = a.underlag ->> 'kontroll'
           order by l.kord_at desc, l.id desc limit 1) = 'ok' then
    perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (309): kontrollen är grön igen; ingen fråga till ägaren.');
    return null;
  end if;
$tillagg$;
  n int;
begin
  n := (length(v_def) - length(replace(v_def, v_ankare || v_tillagg, ''))) / length(v_ankare || v_tillagg);
  if n = 0 and position('309 (Tobias 2026-11-13)' in v_def) = 0 then
    raise notice '309 återställning: zeus_utredning_agarfraga_269 saknar redan tillägget. Ingen ändring.';
    return;
  end if;
  if n <> 1 then
    raise exception '309 återställning: tillägget finns % gånger i zeus_utredning_agarfraga_269. Ingenting ändrat.', n;
  end if;
  execute replace(v_def, v_ankare || v_tillagg, v_ankare);
  if position('309 (Tobias 2026-11-13)' in pg_get_functiondef(v_fn)) > 0 then
    raise exception '309 återställning: tillägget syns fortfarande';
  end if;
end $fraga309$;

drop function if exists zeus_selftest_gamla_larm_309();
drop function if exists zeus_beteende_fraga_inaktuell_309(uuid);
