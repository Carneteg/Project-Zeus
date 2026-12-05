-- Återställ 418: zeus_byggorder_starta får tillbaka sin källa (md5 d1086a11509e6359962df49545b30c12),
-- zeus_moln_bygge_start sin (md5 d0ac55676134deb05a7a6b7f552ec208), check-villkoret
-- på zeus_byggplaner.status blir som före 418, och 418:s funktioner tas bort. Exakt omvänd textersättning; källan ska
-- vara 418:s eller redan den gamla, annars ändras ingenting. Kan köras igen.
-- En spärrad plan vars projekt har en senare version som godkänts (godkand, klar eller ersatt) blir ersatt, som när
-- ägaren häver spärren (F1). Vägrar så länge en annan plan är spärrad: ägaren häver spärren först
-- (zeus_byggplan_hav_sparr). Återställningen gör aldrig en spärrad plan godkänd på egen hand; den skriver inga andra
-- rader än ersatt-statusen och händelsen byggplan_sparr_ersatt_418 för varje sådan plan.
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
  m_gammal constant text := $g$  -- 226: urvalet godkände ordern med den effektiva byggaren (zeus_byggorder_byggare). Går den inte längre att
$g$;
  m_ny constant text := $n$  -- 418: ägaren har spärrat planen sedan begäran: körningen avbryts innan något byggs.
  if k.status = 'begard' and o.status = 'planerad'
     and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'sparrad') then
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar
       set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = 0, kostnad_sek = 0,
           orsak = 'stoppad_fore_start:plan_sparrad'
     where id = k.id;
    perform set_config('zeus.moln_korning_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_stoppad_fore_start', jsonb_build_object('korning_id', k.id, 'orsak', 'plan_sparrad'));
    return null;
  end if;
  -- 226: urvalet godkände ordern med den effektiva byggaren (zeus_byggorder_byggare). Går den inte längre att
$n$;
begin
  -- Kontroll först: ingenting ändras vid en okänd källa eller en spärrad plan.
  if md5(pg_get_functiondef('public.zeus_byggorder_starta(uuid,uuid)'::regprocedure))
       not in ('949cee94f13cce25e6a8dc758c59ae64', 'd1086a11509e6359962df49545b30c12') then
    raise exception '418 återställning: oväntad källa; ingenting ändrat';
  end if;
  if md5(pg_get_functiondef('public.zeus_moln_bygge_start(uuid,bigint)'::regprocedure))
       not in ('8a813ae1d8cd4f7c0fb494b3e0b2d78e', 'd0ac55676134deb05a7a6b7f552ec208') then
    raise exception '418 återställning: oväntad källa för molnstarten; ingenting ändrat';
  end if;
  -- F1: spärrad plan med en senare godkänd version blir ersatt.
  perform set_config('zeus.byggorder_fn', '1', true);
  with e as (
    update public.zeus_byggplaner pl set status = 'ersatt'
     where pl.status = 'sparrad'
       and exists (select 1 from public.zeus_byggplaner b where b.project_id = pl.project_id and b.id <> pl.id
                     and b.version > pl.version and b.status in ('godkand', 'klar', 'ersatt'))
    returning pl.id, pl.project_id, pl.version)
  insert into public.agent_events (event_type, data)
  select 'byggplan_sparr_ersatt_418', jsonb_build_object('plan_id', e.id, 'project_id', e.project_id, 'version', e.version,
                                                          'av', 'återställning')
    from e;
  perform set_config('zeus.byggorder_fn', '', true);
  if exists (select 1 from public.zeus_byggplaner where status = 'sparrad') then
    raise exception '418 återställning: en plan är spärrad utan senare godkänd version; häv spärren först. Ingenting ändrat';
  end if;

  f := 'public.zeus_byggorder_starta(uuid,uuid)'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = '949cee94f13cce25e6a8dc758c59ae64' then
    execute replace(v, s_ny, s_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from 'd1086a11509e6359962df49545b30c12' then
    raise exception '418 återställning: oväntad zeus_byggorder_starta efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;

  f := 'public.zeus_moln_bygge_start(uuid,bigint)'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = '8a813ae1d8cd4f7c0fb494b3e0b2d78e' then
    execute replace(v, m_ny, m_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from 'd0ac55676134deb05a7a6b7f552ec208' then
    raise exception '418 återställning: oväntad zeus_moln_bygge_start efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $ater418$;

alter table public.zeus_byggplaner drop constraint if exists zeus_byggplaner_status_check;
alter table public.zeus_byggplaner add constraint zeus_byggplaner_status_check
  check (status = any (array['forslag'::text, 'godkand'::text, 'ersatt'::text, 'avslagen'::text, 'klar'::text]));

drop function if exists public.zeus_selftest_plan_sparr_418();
drop function if exists public.zeus_byggplan_hav_sparr(uuid);
drop function if exists public.zeus_byggplan_sparra(uuid, text);
