-- 284: engångsstädningens utfall på fixturerna från larm_fore_284.sql. Körs efter migrationen, av
-- larm_utreds_inte_284.sql i huvudkedjan och av selftest.sh mot försvagade varianter av städningen, som ska ge rött.
-- Läget skrivs som ärende/utredning/uppdrag. Varje avvikelse står i felet, så att en variant kan kännas igen på den.
\set ON_ERROR_STOP on
do $$
declare
  v_fel text;
  n int;
begin
  with vantat(signatur, lage) as (values
    ('prov284:annan',             'oppen/-/-'),
    ('prov284:ddl:fallet',        'pagar/pagar/failed'),
    ('prov284:ddl:koad',          'stangd/avbruten/cancelled'),
    ('prov284:ddl:kors',          'pagar/pagar/running'),
    ('prov284:merge:agaren',      'oppen/-/-'),
    ('prov284:merge:agarens',     'oppen/avbruten/cancelled'),
    ('prov284:merge:avbrutet',    'pagar/pagar/cancelled'),
    ('prov284:merge:godkannande', 'pagar/pagar/waiting_approval'),
    ('prov284:merge:klart',       'pagar/pagar/completed'),
    ('prov284:merge:koad',        'stangd/avbruten/cancelled'),
    ('prov284:merge:omforsok',    'stangd/avbruten/cancelled'),
    ('prov284:merge:oppen',       'stangd/-/-'),
    ('prov284:merge:tagen',       'pagar/pagar/claimed')),
  nu as (
    select a.signatur, a.status || '/' || coalesce(u.status, '-') || '/' || coalesce(t.status, '-') as lage
      from zeus_arende a
      left join zeus_utredning u on u.arende_id = a.id
      left join agent_tasks t on t.id = u.task_id
     where a.signatur like 'prov284:%')
  select string_agg(v.signatur || ' är ' || coalesce(x.lage, 'borta') || ', väntat ' || v.lage, '; ' order by v.signatur)
    into v_fel
    from vantat v left join nu x on x.signatur = v.signatur
   where x.lage is distinct from v.lage;
  if v_fel is not null then
    raise exception '284: städningen gav fel läge (ärende/utredning/uppdrag): %', v_fel;
  end if;

  -- Det som avbröts: utredningen avslutad med 284:s utfall, uppdraget avbrutet med 284:s orsak och ute ur felkön.
  select count(*) into n
    from zeus_utredning u join zeus_arende a on a.id = u.arende_id join agent_tasks t on t.id = u.task_id
   where a.signatur in ('prov284:merge:koad', 'prov284:ddl:koad', 'prov284:merge:omforsok', 'prov284:merge:agarens')
     and u.avslutad_at is not null
     and u.utfall like 'Avbruten i klump enligt ägarbeslut 2026-11-11 (284)%'
     and t.felko_orsak like '%Avbruten enligt ägarbeslut 2026-11-11 (284).%' and not t.i_felko;
  if n <> 4 then raise exception '284: % av 4 avbrutna utredningar har 284:s utfall och orsak', n; end if;
  -- Ärendet hos ägaren vars köade utredning avbröts: öppet igen, kvar hos ägaren, inte stängt.
  if not exists (select 1 from zeus_arende a where a.signatur = 'prov284:merge:agarens' and a.ansvarig = 'agaren'
                    and a.klass = 'incident' and a.stangd_at is null
                    and a.nasta_atgard like 'Utredningen avbröts enligt ägarbeslut 2026-11-11 (284)%'
                    and coalesce(a.utfall, '') not like '%Stängt i klump%') then
    raise exception '284: ärendet hos ägaren med avbruten utredning står inte kvar öppet hos ägaren';
  end if;
  -- Det som stängdes: stängt som incidentärende med 284:s utfall.
  select count(*) into n from zeus_arende a
   where a.signatur in ('prov284:merge:oppen', 'prov284:merge:koad', 'prov284:ddl:koad', 'prov284:merge:omforsok')
     and a.stangd_at is not null and a.klass = 'incident'
     and a.utfall like '%Stängt i klump enligt ägarbeslut 2026-11-11 (284)%';
  if n <> 4 then raise exception '284: % av 4 stängda ärenden har 284:s utfall', n; end if;
  -- Det som lämnades: inget spår av 284 i utredningen, uppdraget eller ärendet.
  select count(*) into n
    from zeus_utredning u join zeus_arende a on a.id = u.arende_id join agent_tasks t on t.id = u.task_id
   where a.signatur in ('prov284:merge:tagen', 'prov284:ddl:kors', 'prov284:merge:godkannande', 'prov284:merge:klart',
                        'prov284:ddl:fallet', 'prov284:merge:avbrutet')
     and u.avslutad_at is null and u.utfall is null and a.stangd_at is null and a.klass = 'incident'
     and coalesce(a.utfall, '') not like '%(284)%' and coalesce(t.felko_orsak, '') not like '%(284)%'
     and t.i_felko = (a.signatur = 'prov284:ddl:fallet');
  if n <> 6 then raise exception '284: % av 6 lämnade utredningar är orörda', n; end if;
  select count(*) into n from zeus_arende a
   where (a.signatur, a.klass, a.ansvarig) in (('prov284:merge:agaren', 'incident', 'agaren'), ('prov284:annan', 'incident', 'zeus'))
     and a.stangd_at is null and coalesce(a.utfall, '') not like '%(284)%';
  if n <> 2 then raise exception '284: ärendet hos ägaren eller ärendet från en annan källa ändrades'; end if;
end $$;
