-- 537: tillbaka till 531:s svar och 536:s regeltext. Stoppar om en senare migration har ändrat funktionerna. Kör i en
-- transaktion. Återställs i ordningen 537, 536, 531.

do $sparr537$
begin
  if to_regprocedure('public.zeus_support_prov_svar_531(uuid,text,uuid)') is null then
    raise exception '537: kräver 531 och 536';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '75195fb7974829ae71f8f27580ae000d' then
    raise exception '537: oväntad version av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_svar_531(uuid,text,uuid)'::regprocedure)) <> 'd151448eff3dbdafd6b07024fae38621' then
    raise exception '537: oväntad version av zeus_support_prov_svar_531';
  end if;
end $sparr537$;

create or replace function public.zeus_support_prov_regel_531(p_project uuid, p_roll text, p_ref jsonb) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  select case when not zeus_support_prov_galler_531(p_project, p_roll, p_ref) then ''
    when p_roll = 'supportagent' then E'\n\n'
      || 'Regel för det här provet: när ett lag har tagit en hämtning och tiden har gått ut utan att den markerats som hämtad '
      || 'får hämtningen släppas, så att givaren väljer en ny tid. Det är en enskild händelse och ingen bugg: klassen är fraga. '
      || 'Hela intern_atgard ska vara exakt ATGARD:frigor_hamtning om hämtningen ska släppas, annars exakt ATGARD:ingen. '
      || 'Skriv inget mer i det fältet, varken skäl eller punkt. '
      || 'Appen utför åtgärden först när svaret är granskat. Skriv därför inte att den redan är gjord.'
    else E'\n\n'
      || 'Regel för det här provet: när ett lag har tagit en hämtning och tiden har gått ut utan att den markerats som hämtad '
      || 'får hämtningen släppas, så att givaren väljer en ny tid. Hela den interna åtgärden ska vara exakt ATGARD:frigor_hamtning '
      || 'eller ATGARD:ingen. ' || (
        select 'Vem som har godkänt åtgärden: ägaren, en människa, i provtillståndet ' || p.id || ' från '
            || to_char(p.created_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD') || '. Det gäller till '
            || to_char(p.giltig_till at time zone 'Europe/Stockholm', 'YYYY-MM-DD') || ', för högst ' || p.max_arenden
            || ' ärenden och bara påhittade hämtningar i en testdatabas. '
          from zeus_support_prov_arende_531 a join zeus_support_prov_531 p on p.id = a.prov_id
         where a.support_id::text = p_ref ->> 'support_id')
      || 'Koden kontrollerar tillståndet innan appen får åtgärden, och givaren kan boka om efteråt. Du godkänner alltså inte åtgärden. '
      || 'Du bedömer om svaret till kunden är sant och om åtgärden följer regeln ovan. GODKANN eller ANDRA betyder att båda stämmer, '
      || 'och då utför appen åtgärden inom tillståndet. Skriv STOPPA om åtgärden är fel, saknas eller säger emot svaret till kunden.' end
$fn$;

create or replace function public.zeus_support_prov_svar_531(p_id uuid, p_nyckel text, p_ref uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  p zeus_support_prov_531;
  s zeus_support_arende;
  v_kod text;
  v_lage text;
begin
  p := zeus_support_prov_las_531(p_id, p_nyckel);
  select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id
   where a.prov_id = p.id and a.extern_ref = p_ref;
  if s.id is null then
    raise exception 'zeus_spärr: 531: okänt ärende';
  end if;
  -- Åtgärden gäller bara när supportchefen själv har godkänt den, inte efter STOPPA och ett rådslag.
  -- Hela fältet ska vara koden. Text runt den kan säga tvärtom, så allt annat är ett slutligt hinder.
  v_kod := case when s.klass in ('fraga', 'onskemal') and s.utlatande in ('GODKANN', 'ANDRA')
                then substring(btrim(s.intern_atgard, E' \t\r\n') from '^ATGARD:(frigor_hamtning|ingen)$') else 'ingen' end;
  -- Ett hinder som svepet i 417 tar om (samma villkor och tidsgräns) pågår fortfarande. Alla andra hinder är slutliga,
  -- även STOPPA: rådslaget nekar ett pausat projekt.
  v_lage := case
    when s.status = 'klar' and v_kod is not null then 'klar'
    when s.status in ('ny', 'klassas', 'granskas', 'radslag') then 'pagar'
    when s.status = 'hinder' and s.created_at > now() - interval '2 days'
      and ((s.klass is null and s.agent_task is null)
           or (s.klass in ('fraga', 'bugg', 'onskemal') and s.chef_task is null and s.utlatande is null)) then 'pagar'
    else 'hinder' end;
  return jsonb_build_object(
    'lage', v_lage, 'atgard', case when v_lage = 'klar' then v_kod end, 'svar', case when v_lage = 'klar' then s.slutligt_svar end);
end $fn$;

-- Samma rättigheter som i 531, upprepade: svaret läses bara av Edge-funktionen, och regeltexten av ingen roll i API:t.
revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_svar_531(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.zeus_support_prov_svar_531(uuid, text, uuid) to service_role;

do $efter537$
begin
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '5c0659403d94bf99a990f4d552d6aea9' then
    raise exception '537: fick inte den väntade versionen av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_svar_531(uuid,text,uuid)'::regprocedure)) <> 'd44df4e6c544266c35b45a03f67f507b' then
    raise exception '537: fick inte den väntade versionen av zeus_support_prov_svar_531';
  end if;
end $efter537$;
