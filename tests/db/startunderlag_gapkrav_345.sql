-- Kör efter 345, i en isolerad databas med migration 332 som bas.
do $prov345$
declare
  framtid jsonb := '{"format":"kort_v1","malkund":"okänt","intaktsmodell":{"vem_betalar":"okänt","for_vad":"okänt","pris_ungefar":"okänt"},"intakt_3m_sek":null,"intakt_12m_sek":null,"aldrig":[],"karaktar":"okänt"}';
  bygg jsonb := '{"nr":1,"steg":"Inventera tester","utfall":"Testläget dokumenterat","flyttar":"validering","typ":"bygg","klass":"A","arbetsform":"isolerad","kraver":[],"avsikt":[],"vantar_pa":[]}';
  agare jsonb := '{"nr":3,"steg":"Komplettera underlaget","utfall":"Ägarens svar finns","flyttar":"validering","typ":"agare","klass":"B","arbetsform":"agarbeslut","kraver":[1],"avsikt":["syfte","malgrupp","framgang"],"vantar_pa":[1,2,3]}';
  gap jsonb := jsonb_build_array(bygg, bygg || '{"nr":2}', agare);
  fel jsonb;
  mall public.zeus_promptmallar;
  diagnos constant text := 'zeus_spärr: steg 3: kraver ska innehålla heltal för tidigare steg. Ange ägarfrågans nummer i vantar_pa.';
begin
  select * into strict mall from public.zeus_promptmallar
    where namn = 'projekt_baseline' order by version desc limit 1;
  if strpos(mall.text, 'kraver innehåller heltal för tidigare gapsteg') = 0
     or strpos(mall.text, 'Ange ägarfrågornas nummer i vantar_pa') = 0
     or mall.sha256 <> encode(sha256(convert_to(mall.text, 'UTF8')), 'hex') then
    raise exception 'Fel mall eller kontrollsumma efter 345';
  end if;

  if public.zeus_projektanalys_nekad_orsak_319(null, 1, 'P0001', diagnos) is distinct from diagnos
     or public.zeus_projektanalys_nekad_orsak_319(null, 1, 'P0001', diagnos || ' opålitlig text') like '%opålitlig text%' then
    raise exception '345 tappar en säker diagnos eller släpper igenom opålitlig text';
  end if;
  perform public.zeus_kort_framtid_kontroll_332(framtid, gap);
  perform public.zeus_kort_framtid_kontroll_332(framtid, jsonb_set(gap, '{2,kraver}', '[]'));

  foreach fel in array array['["agarsvar"]', '["1"]', '[1.5]', '[null]']::jsonb[] loop
    begin
      perform public.zeus_kort_framtid_kontroll_332(framtid, jsonb_set(gap, '{2,kraver}', fel));
      raise exception 'Godtog ogiltigt krav: %', fel using errcode = 'XX000';
    exception when raise_exception then
      if sqlerrm is distinct from diagnos then
        raise;
      end if;
    end;
  end loop;

  begin
    perform public.zeus_kort_framtid_kontroll_332(framtid, jsonb_set(gap, '{1,kraver}', '[3]'));
    raise exception 'Godtog framåtberoende' using errcode = 'XX000';
  exception when raise_exception then
    if sqlerrm <> 'zeus_spärr: ett steg får bara kräva tidigare steg' then
      raise;
    end if;
  end;
end
$prov345$;
