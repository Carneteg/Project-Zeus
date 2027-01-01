-- 537: i supportprovet avgör koden släppet, och supportchefen granskar svarstexten.
--
-- Provet av 531 den 31 december 2026 stannade hos supportchefen även efter 536. Chefen tyckte att svaret och åtgärden var rätt
-- men svarade STOPPA, eftersom modellens styrkontrakt säger att ett godkännande i uppdragstexten aldrig räcker för en åtgärd.
-- Regeln är riktig och ska vara kvar. Därför är släppet inte längre beroende av vad chefen svarar.
--
-- 1. zeus_support_prov_svar_531 lämnar ut frigor_hamtning när supportagenten har valt exakt den koden, klassen är fraga eller
--    onskemal, tillståndet gäller och chefens granskning är avslutad, oavsett utfall. Ett avbrutet uppdrag räknas inte, och
--    nödstoppet håller släppet. Appen kontrollerar själv, i sin databas, att tiden har gått ut och att samma lag står på
--    hämtningen. Bara en svarstext som chefen har godkänt eller ändrat lämnas ut.
-- 2. zeus_support_prov_regel_531 säger det öppet till chefen, som fortfarande ser den interna åtgärden.
-- Det som försvinner: en andra modell kan inte längre stoppa åtgärden. Det gäller bara provets ärenden (högst 10, i 14 dagar).
--
-- Två funktioner byts, med md5-kontroll före och efter. Kräver 531 och 536. Kör i en transaktion.
-- Återställning: supabase/rollback/537_supportprov_svarstext.sql. Prov: tests/db/supportprov_svarstext_537.sql.

do $sparr537$
begin
  if to_regprocedure('public.zeus_support_prov_svar_531(uuid,text,uuid)') is null then
    raise exception '537: kräver 531 och 536';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '5c0659403d94bf99a990f4d552d6aea9' then
    raise exception '537: oväntad version av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_svar_531(uuid,text,uuid)'::regprocedure)) <> 'd44df4e6c544266c35b45a03f67f507b' then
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
      || 'Svaret till kunden ska bara säga att hämtningen kan släppas och att givaren sedan väljer en ny tid. '
      || 'Skriv inte att den redan är släppt, och skriv inget om granskning eller hur appen arbetar.'
    else E'\n\n'
      || 'Det här provet: ditt utlåtande gäller bara svarstexten till kunden. Den interna åtgärden visas för att du ska kunna se om '
      || 'svaret stämmer med den. Kod, inte ditt utlåtande, avgör den: är åtgärden exakt ATGARD:frigor_hamtning släpper appen '
      || 'hämtningen när din granskning är avslutad, oavsett vad du svarar, om appens egen kontroll visar att tiden har gått ut och '
      || 'att samma lag fortfarande står på hämtningen utan att ha markerat den som hämtad. Givaren väljer sedan en ny tid. '
      || 'Skriv STOPPA om svaret är osant, säger emot den interna åtgärden, lovar något som inte finns eller säger att hämtningen '
      || 'redan är släppt. Ett stoppat svar visas aldrig för kunden.' end
$fn$;

create or replace function public.zeus_support_prov_svar_531(p_id uuid, p_nyckel text, p_ref uuid) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  p zeus_support_prov_531;
  s zeus_support_arende;
  v_kod text;
  v_slapp boolean;
  v_lage text;
begin
  p := zeus_support_prov_las_531(p_id, p_nyckel);
  select x.* into s from zeus_support_arende x join zeus_support_prov_arende_531 a on a.support_id = x.id
   where a.prov_id = p.id and a.extern_ref = p_ref;
  if s.id is null then
    raise exception 'zeus_spärr: 531: okänt ärende';
  end if;
  -- Hela fältet ska vara koden. Text runt den kan säga tvärtom, så allt annat är ett slutligt hinder.
  v_kod := case when s.klass in ('fraga', 'onskemal')
                then substring(btrim(s.intern_atgard, E' \t\r\n') from '^ATGARD:(frigor_hamtning|ingen)$') end;
  -- 537: släppet avgörs av koden och tillståndet, aldrig av supportchefens utlåtande. Chefen granskar svarstexten, och släppet
  -- väntar bara tills den granskningen är avslutad. Ett avbrutet uppdrag är inte avslutat, och nödstoppet håller släppet.
  -- Appen kontrollerar själv att hämtningen är missad innan den släpper.
  v_slapp := coalesce(v_kod = 'frigor_hamtning' and s.status in ('klar', 'hinder')
    and exists (select 1 from agent_tasks t where t.id = s.chef_task and t.status in ('completed', 'failed')), false);
  if not v_slapp and (s.klass in ('fraga', 'onskemal') and s.utlatande in ('GODKANN', 'ANDRA')) is not true then
    v_kod := 'ingen';
  end if;
  -- Ett hinder som svepet i 417 tar om (samma villkor och tidsgräns) pågår fortfarande. Alla andra hinder är slutliga,
  -- även STOPPA: rådslaget nekar ett pausat projekt.
  v_lage := case
    when v_slapp and coalesce((zeus_installning('nodstopp') #>> '{}') = 'true', true) then 'pagar'
    when v_slapp then 'klar'
    when s.status = 'klar' and v_kod is not null then 'klar'
    when s.status in ('ny', 'klassas', 'granskas', 'radslag') then 'pagar'
    when s.status = 'hinder' and s.created_at > now() - interval '2 days'
      and ((s.klass is null and s.agent_task is null)
           or (s.klass in ('fraga', 'bugg', 'onskemal') and s.chef_task is null and s.utlatande is null)) then 'pagar'
    else 'hinder' end;
  return jsonb_build_object(
    'lage', v_lage, 'atgard', case when v_lage = 'klar' then v_kod end,
    'svar', case when v_lage = 'klar' and s.status = 'klar' and s.utlatande in ('GODKANN', 'ANDRA') then s.slutligt_svar end);
end $fn$;

-- Samma rättigheter som i 531, upprepade: svaret läses bara av Edge-funktionen, och regeltexten av ingen roll i API:t.
revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_support_prov_svar_531(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.zeus_support_prov_svar_531(uuid, text, uuid) to service_role;

do $efter537$
begin
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '75195fb7974829ae71f8f27580ae000d' then
    raise exception '537: fick inte den väntade versionen av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_svar_531(uuid,text,uuid)'::regprocedure)) <> '8c0768456159b7d2a1f72cb30eeada20' then
    raise exception '537: fick inte den väntade versionen av zeus_support_prov_svar_531';
  end if;
end $efter537$;
