-- 447. Kör i en transaktion. Befintliga ärenden och uppdrag bevaras.
-- Källkontroll även för självtesterna som bär definitionernas md5.
-- Endast kontrollsummorna ändras i 386, 343, 355, 367, 407, 424 och 427.
do $patch447$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_nasta_plan_hinder(uuid)', 'af932e0271fa7baebad9b4f2de98174d', 'e12dcd94d2f84d4fdb13c8cef348a8ec'),
    (1, 'public.zeus_stoppvakt()', '59f4cecaae3cd084be419c977b97d589', 'cd973731b8a5c8764e331cbdbd6d86c9'),
    (2, 'public.zeus_baslinjehinder_fraga_270(uuid)', '6d7eac3ca1e1722d6863ca428e7c6124', 'f21d8f7ae820d523e97e86fbf93e584b'),
    (3, 'public.zeus_selftest_baslinje_omforsok_386()', 'eac6302fd6f7b4d7209d19302c7bdc48', '49f9dc637f0f15afc576e6a89e49528a'),
    (4, 'public.zeus_selftest_rokprov_343()', '5e6a52ecf561a9925dcb39a1fa64a24b', '72cb5860ebe3c187bb8b777443a454f5'),
    (5, 'public.zeus_selftest_platstak_355()', 'ffb7fc1bc357e21da0cb5a006c8fc026', '6ee4e2baddc4dcc7a425d0b94139f40d'),
    (6, 'public.zeus_selftest_stoppad_omplanering_367()', '82d804c4382fab85ea07220541df51b1', 'd6965122a8549d9887d55c4f0de4fdc0'),
    (7, 'public.zeus_selftest_borttagning_407()', '52555911a702d997a264bf912252e662', 'eb6786d316fc6883aed4fbbb92d06607'),
    (8, 'public.zeus_selftest_tekniskt_stopp_424()', 'db906e8ace35a997f3d91397c1923917', '5a783fb30c17968cafce02c0d53a12f0'),
    (9, 'public.zeus_selftest_omplanering_baslinje_427()', 'ba2cbc0ad6c6613ce42b07a6d1d428ee', '114d0c0e5480c257367789a299001be2')
  ) v(n,fn,fore,efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '447: oväntad källa för %',r.fn;
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$    if zeus_baslinje_nekad_447(p_projekt) is not null then
      return 'vantar: projektets baslinjeanalys nekades utan sparad rapport (447)';
    end if;
    return 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)';$g$,
$n$    return 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)';$n$);
      when 1 then
        d := replace(d, $g$or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)'
                       or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinjeanalys nekades utan sparad rapport (447)'$g$,
$n$or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)'$n$);
      when 2 then
        d := replace(d, $g$    where kalla='baslinjehinder' and signatur='baslinjehinder337:'||bp.id and status in ('oppen','pagar');
    update zeus_arende set status='lost', stangd_at=clock_timestamp(), uppdaterad_at=clock_timestamp(),
      utfall='En baslinjerapport har sparats.'
     where project_id=bp.id and kalla='baslinje_nekad' and migration='447' and status in ('oppen','pagar')
       and a.skapad_at >= skapad_at;$g$,
$n$    where kalla='baslinjehinder' and signatur='baslinjehinder337:'||bp.id and status in ('oppen','pagar');$n$);
        d := replace(d, $g$      or zeus_baslinje_nekad_447(bp.id) is not null
      or q.behovs or q.pagaende_omgang is not null or bp.status<>'aktiv'$g$,
$n$      or q.behovs or q.pagaende_omgang is not null or bp.status<>'aktiv'$n$);
        d := replace(d, $g$  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;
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
  end if;$g$,
$n$  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;$n$);
      when 3 then
        d := replace(d, '6d7eac3ca1e1722d6863ca428e7c6124', 'f21d8f7ae820d523e97e86fbf93e584b');
      when 4 then
        d := replace(d, 'af932e0271fa7baebad9b4f2de98174d', 'e12dcd94d2f84d4fdb13c8cef348a8ec');
        d := replace(d, '59f4cecaae3cd084be419c977b97d589', 'cd973731b8a5c8764e331cbdbd6d86c9');
      when 5 then
        d := replace(d, '5e6a52ecf561a9925dcb39a1fa64a24b', '72cb5860ebe3c187bb8b777443a454f5');
      when 6 then
        d := replace(d, 'af932e0271fa7baebad9b4f2de98174d', 'e12dcd94d2f84d4fdb13c8cef348a8ec');
        d := replace(d, '5e6a52ecf561a9925dcb39a1fa64a24b', '72cb5860ebe3c187bb8b777443a454f5');
        d := replace(d, 'ffb7fc1bc357e21da0cb5a006c8fc026', '6ee4e2baddc4dcc7a425d0b94139f40d');
      when 7 then
        d := replace(d, 'cd971fc12a07b3c5ef2e2e9d414bff0b', 'a430df336581ce807c173f3c318d1e70');
      when 8 then
        d := replace(d, 'af932e0271fa7baebad9b4f2de98174d', 'e12dcd94d2f84d4fdb13c8cef348a8ec');
        d := replace(d, '59f4cecaae3cd084be419c977b97d589', 'cd973731b8a5c8764e331cbdbd6d86c9');
        d := replace(d, '5e6a52ecf561a9925dcb39a1fa64a24b', '72cb5860ebe3c187bb8b777443a454f5');
        d := replace(d, 'ffb7fc1bc357e21da0cb5a006c8fc026', '6ee4e2baddc4dcc7a425d0b94139f40d');
        d := replace(d, '82d804c4382fab85ea07220541df51b1', 'd6965122a8549d9887d55c4f0de4fdc0');
        d := replace(d, '52555911a702d997a264bf912252e662', 'eb6786d316fc6883aed4fbbb92d06607');
      when 9 then
        d := replace(d, '82d804c4382fab85ea07220541df51b1', 'd6965122a8549d9887d55c4f0de4fdc0');
        d := replace(d, 'db906e8ace35a997f3d91397c1923917', '5a783fb30c17968cafce02c0d53a12f0');
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '447: fel källsumma efter ändring av %',r.fn;
    end if;
  end loop;
end $patch447$;
do $ny447$
begin
  if md5(pg_get_functiondef('public.zeus_baslinje_nekad_447(uuid)'::regprocedure))
        is distinct from '3301e89735f0704061b35b38c804f3bb'
     or md5(pg_get_functiondef('public.zeus_selftest_baslinje_nekad_447()'::regprocedure))
        is distinct from 'ab9c89a26182e7275530861caa9e7ed1' then
    raise exception '447: en ny funktion har ändrats';
  end if;
end $ny447$;
drop function public.zeus_selftest_baslinje_nekad_447();
drop function public.zeus_baslinje_nekad_447(uuid);
