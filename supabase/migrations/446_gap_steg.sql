-- 446, idékö 46 (#1523). 237/350 prövar baslinjen vid INSERT. 250 ersätter
-- däremot en väntande del med ett nytt JSON-objekt vid UPDATE. Där försvann
-- gap_steg trots att föregångaren hade det. Ingen befintlig plan migreras.
-- 211:s förslag nekas i 333:s vanliga felväg, före ny version och ägarkort.
-- 356 prövar omförsök för BYGGPLAN. OMPLANERA har eget svep och logg i 250.
-- Återställning i supabase/rollback/446_gap_steg.sql. Båda körs i en transaktion.
do $fore446$
begin
  if md5(pg_get_functiondef('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)'::regprocedure))
        is distinct from '787405fb1163d2b3794645b546a33c1a'
     or md5(pg_get_functiondef('public.zeus_byggdel_omplanera(uuid,uuid,jsonb)'::regprocedure))
        is distinct from '1cb7198f762f07e8e62e5a3fe8cf551a' then
    raise exception '446: oväntad källa i 211 eller 250';
  end if;
end $fore446$;

-- Med målprofil ska även en plan som helt saknar nyckeln nekas. Utan profil
-- har äldre projekt, självbygge och rökprov inget gap att hänvisa till.
-- Vid modellförslag gäller kravet även om bara en del anger ett steg.
-- Äldre direktförslag utan uppdrag (237:s import) har ibland steg på enstaka
-- delar. Profilen och föregångaren kontrolleras även för dessa direktförslag.
create function public.zeus_gap_steg_446(p_projekt uuid, p_plan jsonb, p_delar jsonb)
returns void language plpgsql stable set search_path = public, pg_temp as $fn$
declare
  d jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(p_plan) x where x ? 'gap_steg')
     -- 427 kan planera om utan baslinje. Förslaget får inte tappa alla
     -- föregångarens steg, inte heller när en nyare plan har avslagits.
     and not exists (
       select 1 from (
         select b.delar from zeus_byggplaner b
          where b.project_id = p_projekt and b.status in ('godkand','klar')
          order by (b.status = 'godkand') desc, b.version desc limit 1
       ) fore, jsonb_array_elements(fore.delar) x where x ? 'gap_steg'
     ) then
    -- Utkastet är beräknat. CI:s grundkedja saknar 332, där finns bara 237.
    if to_regprocedure('public.zeus_startprofil_332(uuid)') is not null then
      if (public.zeus_startprofil_332(p_projekt)).id is null then return; end if;
    elsif not exists (select 1 from zeus_malprofil m where m.project_id = p_projekt
                       and m.status = 'gallande') then
      return;
    end if;
  end if;
  for d in select value from jsonb_array_elements(p_delar) loop
    -- Samma heltalsform som 426. Kontrollera intervallet före int-casten i 237.
    if jsonb_typeof(d -> 'gap_steg') is distinct from 'number'
       or (d ->> 'gap_steg') !~ '^[1-9][0-9]{0,9}$'
       or (d ->> 'gap_steg')::numeric > 2147483647 then
      raise exception 'zeus_spärr: del % saknar giltigt gap_steg (ange ett positivt heltal)', d ->> 'nr';
    end if;
  end loop;
end $fn$;
revoke all on function public.zeus_gap_steg_446(uuid,jsonb,jsonb) from public, anon, authenticated, service_role;

do $install446$
declare
  f text := pg_get_functiondef('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)'::regprocedure);
  o text := pg_get_functiondef('public.zeus_byggdel_omplanera(uuid,uuid,jsonb)'::regprocedure);
begin
  execute replace(f, '  summa := zeus_byggplan_kontroll(p_delar);',
$plan$  summa := zeus_byggplan_kontroll(p_delar);
  perform zeus_gap_steg_446(p_projekt, case when p_task is not null then p_delar end, p_delar);$plan$);
  -- Läs steget från den låsta planens del med samma nr, aldrig från modellsvar.
  execute replace(o, '    ny := jsonb_strip_nulls(jsonb_build_object(',
$del$    if exists (select 1 from jsonb_array_elements(pl.delar) x where x ? 'gap_steg') then
      perform zeus_gap_steg_446(pl.project_id, pl.delar, jsonb_build_array(gammal));
    end if;
    ny := jsonb_strip_nulls(jsonb_build_object(
      'gap_steg', gammal -> 'gap_steg',$del$);
end $install446$;

create function public.zeus_selftest_gap_steg_446()
returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $fn$
declare
  fel jsonb;
  delar jsonb := '[{"nr":1,"gap_steg":1},{"nr":2,"gap_steg":2},{"nr":3,"gap_steg":2},{"nr":4,"gap_steg":3}]';
begin
  perform zeus_gap_steg_446(null, delar, delar);
  test := 'Vatten v5, del 4 har steg 3'; ok := true; detalj := 'ok'; return next;
  for fel in select value from jsonb_array_elements(
      '[{},{"gap_steg":null},{"gap_steg":"3"},{"gap_steg":0},{"gap_steg":-1},{"gap_steg":1.5},{"gap_steg":2147483648}]') loop
    test := 'Vatten v5, del 4 nekas ' || fel::text;
    begin
      perform zeus_gap_steg_446(null, delar, jsonb_set(delar, '{3}', fel || '{"nr":4}'::jsonb));
      ok := false; detalj := 'delen passerade';
    exception when raise_exception then
      ok := sqlerrm like 'zeus_spärr: del 4 saknar giltigt gap_steg%'; detalj := sqlerrm;
    end;
    return next;
  end loop;
  test := '211 och 250 har väntad källa, 250 ärver gap_steg före planens sha256';
  ok := md5(pg_get_functiondef('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)'::regprocedure))
          = 'ca9d927dc3df272f2509d06bff1c47cd'
    and md5(pg_get_functiondef('public.zeus_byggdel_omplanera(uuid,uuid,jsonb)'::regprocedure))
          = '81608bd7f6bf88d82e1b71ed67d0b91c';
  detalj := '211/250'; return next;
end $fn$;
revoke all on function public.zeus_selftest_gap_steg_446() from public, anon, authenticated, service_role;

do $efter446$
begin
  if (select count(*) from public.zeus_selftest_gap_steg_446() where ok is true) <> 9 then
    raise exception '446: självtestet är inte 9/9';
  end if;
end $efter446$;
