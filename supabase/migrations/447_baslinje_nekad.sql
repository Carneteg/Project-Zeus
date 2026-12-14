-- 447, idékö 50 (#1467). BugHunters tre avslag gav ingen sparad rapport.
-- 386/399 hanterar redan nya avslag men undantar uppdrag skapade före 386.
-- Ett äldre avslag utan fler försök blir därför ett tekniskt ärende i 270:s
-- ordinarie svep, aldrig en ny analys eller en fråga om att beställa en.
-- Installeras i en transaktion efter 427. Varken installation eller återställning
-- ändrar data. Återställning i supabase/rollback/447_baslinje_nekad.sql.
-- Prov i tests/db/baslinje_nekad_447.sql.

-- Bara det senaste uppdraget i den aktuella omgången. En senare läsning,
-- rapport eller analys gör det gamla nejet inaktuellt. Ingen fritext från
-- modellen återges i spärrtexten eller ärendet.
create function public.zeus_baslinje_nekad_447(p uuid)
returns uuid language sql stable set search_path = public, pg_temp as $fn$
  select t.id
    from (select id, goal, created_at, status, error from agent_tasks
           where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
           order by created_at desc, id desc limit 1) t
    join zeus_projekt_underlag_ko q on q.project_id = p
   where t.status in ('completed','failed')
     and not zeus_baslinje_tekniskt_fel_399(t.status, t.error)
     and not q.behovs and q.pagaende_omgang is null
     and t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång ' || q.omgang || ' %'
     and exists (select 1 from agent_events e where e.task_id = t.id and e.event_type = 'projektanalys_nekad')
     and not exists (select 1 from zeus_projektanalys a where a.project_id = p
                       and (a.task_id = t.id or a.skapad_at >= t.created_at or a.status = 'vantar_svar'))
$fn$;
revoke all on function public.zeus_baslinje_nekad_447(uuid) from public, anon, authenticated, service_role;

-- Källkontroll även för självtesterna som bär definitionernas md5.
-- Endast kontrollsummorna ändras i 386, 343, 355, 367, 407, 424 och 427.
do $patch447$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_nasta_plan_hinder(uuid)', 'e12dcd94d2f84d4fdb13c8cef348a8ec', 'af932e0271fa7baebad9b4f2de98174d'),
    (1, 'public.zeus_stoppvakt()', 'cd973731b8a5c8764e331cbdbd6d86c9', '59f4cecaae3cd084be419c977b97d589'),
    (2, 'public.zeus_baslinjehinder_fraga_270(uuid)', 'f21d8f7ae820d523e97e86fbf93e584b', '6d7eac3ca1e1722d6863ca428e7c6124'),
    (3, 'public.zeus_selftest_baslinje_omforsok_386()', '49f9dc637f0f15afc576e6a89e49528a', 'eac6302fd6f7b4d7209d19302c7bdc48'),
    (4, 'public.zeus_selftest_rokprov_343()', '72cb5860ebe3c187bb8b777443a454f5', '5e6a52ecf561a9925dcb39a1fa64a24b'),
    (5, 'public.zeus_selftest_platstak_355()', '6ee4e2baddc4dcc7a425d0b94139f40d', 'ffb7fc1bc357e21da0cb5a006c8fc026'),
    (6, 'public.zeus_selftest_stoppad_omplanering_367()', 'd6965122a8549d9887d55c4f0de4fdc0', '82d804c4382fab85ea07220541df51b1'),
    (7, 'public.zeus_selftest_borttagning_407()', 'eb6786d316fc6883aed4fbbb92d06607', '52555911a702d997a264bf912252e662'),
    (8, 'public.zeus_selftest_tekniskt_stopp_424()', '5a783fb30c17968cafce02c0d53a12f0', 'db906e8ace35a997f3d91397c1923917'),
    (9, 'public.zeus_selftest_omplanering_baslinje_427()', '114d0c0e5480c257367789a299001be2', 'ba2cbc0ad6c6613ce42b07a6d1d428ee')
  ) v(n,fn,fore,efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '447: oväntad källa för %',r.fn;
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$    return 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)';$g$,
$n$    if zeus_baslinje_nekad_447(p_projekt) is not null then
      return 'vantar: projektets baslinjeanalys nekades utan sparad rapport (447)';
    end if;
    return 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)';$n$);
      when 1 then
        d := replace(d, $g$or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)'$g$,
$n$or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)'
                       or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinjeanalys nekades utan sparad rapport (447)'$n$);
      when 2 then
        d := replace(d, $g$    where kalla='baslinjehinder' and signatur='baslinjehinder337:'||bp.id and status in ('oppen','pagar');$g$,
$n$    where kalla='baslinjehinder' and signatur='baslinjehinder337:'||bp.id and status in ('oppen','pagar');
    update zeus_arende set status='lost', stangd_at=clock_timestamp(), uppdaterad_at=clock_timestamp(),
      utfall='En baslinjerapport har sparats.'
     where project_id=bp.id and kalla='baslinje_nekad' and migration='447' and status in ('oppen','pagar')
       and a.skapad_at >= skapad_at;$n$);
        d := replace(d, $g$      or q.behovs or q.pagaende_omgang is not null or bp.status<>'aktiv'$g$,
$n$      or zeus_baslinje_nekad_447(bp.id) is not null
      or q.behovs or q.pagaende_omgang is not null or bp.status<>'aktiv'$n$);
        d := replace(d, $g$  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;$g$,
$n$  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;
  -- 447: Projekt och underlagskö är låsta av 270. 386 lämnar historiska
  -- avslag orörda. Lägg ett ärende per uppdrag och låt avslutade ärenden vila.
  v_id := zeus_baslinje_nekad_447(bp.id);
  if v_id is not null then
    if not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean,false)
       and not exists (select 1 from zeus_arende z where z.kalla='baslinje_nekad'
                         and z.signatur='baslinje447:'||v_id)
       and not exists (select 1 from zeus_arende z where z.project_id=bp.id
                         and z.kalla in ('baslinjehinder','baslinje_omforsok')
                         and z.status in ('oppen','pagar')) then
      perform zeus_arende_oppna(jsonb_build_object(
        'klass','arbete','kalla','baslinje_nekad','signatur','baslinje447:'||v_id,
        'ansvarig','claude','project_id',bp.id,'task_id',v_id,'migration','447',
        'rubrik',left('Baslinjeanalysen nekades: '||bp.name,200),
        'beskrivning','Analysen nekades före 386. Ingen rapport sparades och inget omförsök väntar.',
        'nasta_atgard','Utred projektanalys_nekad, rätta underlaget och beställ en ny analys inom mandatet.',
        'underlag',jsonb_build_object('omgang',q.omgang)));
    end if;
    return null;
  end if;$n$);
      when 3 then
        d := replace(d, 'f21d8f7ae820d523e97e86fbf93e584b', '6d7eac3ca1e1722d6863ca428e7c6124');
      when 4 then
        d := replace(d, 'e12dcd94d2f84d4fdb13c8cef348a8ec', 'af932e0271fa7baebad9b4f2de98174d');
        d := replace(d, 'cd973731b8a5c8764e331cbdbd6d86c9', '59f4cecaae3cd084be419c977b97d589');
      when 5 then
        d := replace(d, '72cb5860ebe3c187bb8b777443a454f5', '5e6a52ecf561a9925dcb39a1fa64a24b');
      when 6 then
        d := replace(d, 'e12dcd94d2f84d4fdb13c8cef348a8ec', 'af932e0271fa7baebad9b4f2de98174d');
        d := replace(d, '72cb5860ebe3c187bb8b777443a454f5', '5e6a52ecf561a9925dcb39a1fa64a24b');
        d := replace(d, '6ee4e2baddc4dcc7a425d0b94139f40d', 'ffb7fc1bc357e21da0cb5a006c8fc026');
      when 7 then
        d := replace(d, 'a430df336581ce807c173f3c318d1e70', 'cd971fc12a07b3c5ef2e2e9d414bff0b');
      when 8 then
        d := replace(d, 'e12dcd94d2f84d4fdb13c8cef348a8ec', 'af932e0271fa7baebad9b4f2de98174d');
        d := replace(d, 'cd973731b8a5c8764e331cbdbd6d86c9', '59f4cecaae3cd084be419c977b97d589');
        d := replace(d, '72cb5860ebe3c187bb8b777443a454f5', '5e6a52ecf561a9925dcb39a1fa64a24b');
        d := replace(d, '6ee4e2baddc4dcc7a425d0b94139f40d', 'ffb7fc1bc357e21da0cb5a006c8fc026');
        d := replace(d, 'd6965122a8549d9887d55c4f0de4fdc0', '82d804c4382fab85ea07220541df51b1');
        d := replace(d, 'eb6786d316fc6883aed4fbbb92d06607', '52555911a702d997a264bf912252e662');
      when 9 then
        d := replace(d, 'd6965122a8549d9887d55c4f0de4fdc0', '82d804c4382fab85ea07220541df51b1');
        d := replace(d, '5a783fb30c17968cafce02c0d53a12f0', 'db906e8ace35a997f3d91397c1923917');
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '447: fel källsumma efter ändring av %',r.fn;
    end if;
  end loop;
end $patch447$;

create function public.zeus_selftest_baslinje_nekad_447()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $fn$
  select 'Spärrtext', strpos(pg_get_functiondef('public.zeus_nasta_plan_hinder(uuid)'::regprocedure),
    'if zeus_baslinje_nekad_447(p_projekt) is not null then') > 0, 'Nekad analys skiljs från Proceed'
  union all
  select 'Stoppvakt', strpos(pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure),
    'vantar: projektets baslinjeanalys nekades utan sparad rapport (447)') > 0, 'Ingen fråga om nästa plan'
  union all
  select 'Ordning', strpos(d,'if zeus_baslinje_omforsok_galler_386(bp.id)') > 0
    and strpos(d,'if zeus_baslinje_omforsok_galler_386(bp.id)') < strpos(d,'v_id := zeus_baslinje_nekad_447(bp.id);')
    and strpos(d,'v_id := zeus_baslinje_nekad_447(bp.id);') < strpos(d,'if zeus_baslinjehinder_arende_337(bp.id)'),
    '386 tar nya avslag före 447'
    from (select pg_get_functiondef('public.zeus_baslinjehinder_fraga_270(uuid)'::regprocedure) d) x
  union all
  select 'Behörighet', not exists (
    select 1 from unnest(array['anon','authenticated','service_role']) r
    where has_function_privilege(r, 'public.zeus_baslinje_nekad_447(uuid)', 'execute')
      or has_function_privilege(r, 'public.zeus_selftest_baslinje_nekad_447()', 'execute')),
    'Ingen ny API-behörighet'
$fn$;
revoke all on function public.zeus_selftest_baslinje_nekad_447() from public, anon, authenticated, service_role;
do $prov447$
begin
  if (select count(*) from public.zeus_selftest_baslinje_nekad_447() where ok) <> 4 then
    raise exception '447: självtestet är inte 4/4';
  end if;
end $prov447$;
