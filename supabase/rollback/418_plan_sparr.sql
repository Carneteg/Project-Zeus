-- Återställ 418: zeus_byggorder_starta får tillbaka sin källa (md5 d1086a11509e6359962df49545b30c12), check-villkoret
-- på zeus_byggplaner.status blir som före 418, och 418:s funktioner tas bort. Exakt omvänd textersättning; källan ska
-- vara 418:s eller redan den gamla, annars ändras ingenting. Kan köras igen.
-- Vägrar så länge en plan är spärrad: ägaren häver spärren först (zeus_byggplan_hav_sparr), eller planen ersätts.
-- Återställningen skriver inga rader och gör aldrig en spärrad plan godkänd på egen hand.
-- Bevaras som historik: händelserna byggplan_sparrad_418 och byggplan_sparr_havd_418.
do $ater418$
declare
  f regprocedure;
  v text;
  s_gammal constant text := $g$    raise exception 'zeus_spärr: bara Zeus startar en byggorder';
  end if;
$g$;
  s_ny constant text := $n$    raise exception 'zeus_spärr: bara Zeus startar en byggorder';
  end if;
  -- 418: en order i en plan som ägaren har spärrat startar inte.
  if exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id
              where o.id = p_order and pl.status = 'sparrad') then
    raise exception 'zeus_spärr: planen är spärrad av ägaren (418)';
  end if;
$n$;
begin
  -- Kontroll först: ingenting ändras vid en okänd källa eller en spärrad plan.
  if md5(pg_get_functiondef('public.zeus_byggorder_starta(uuid,uuid)'::regprocedure))
       not in ('949cee94f13cce25e6a8dc758c59ae64', 'd1086a11509e6359962df49545b30c12') then
    raise exception '418 återställning: oväntad källa; ingenting ändrat';
  end if;
  if exists (select 1 from public.zeus_byggplaner where status = 'sparrad') then
    raise exception '418 återställning: en plan är spärrad; häv spärren först. Ingenting ändrat';
  end if;

  f := 'public.zeus_byggorder_starta(uuid,uuid)'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = '949cee94f13cce25e6a8dc758c59ae64' then
    execute replace(v, s_ny, s_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from 'd1086a11509e6359962df49545b30c12' then
    raise exception '418 återställning: oväntad zeus_byggorder_starta efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $ater418$;

alter table public.zeus_byggplaner drop constraint if exists zeus_byggplaner_status_check;
alter table public.zeus_byggplaner add constraint zeus_byggplaner_status_check
  check (status = any (array['forslag'::text, 'godkand'::text, 'ersatt'::text, 'avslagen'::text, 'klar'::text]));

drop function if exists public.zeus_selftest_plan_sparr_418();
drop function if exists public.zeus_byggplan_hav_sparr(uuid);
drop function if exists public.zeus_byggplan_sparra(uuid, text);
