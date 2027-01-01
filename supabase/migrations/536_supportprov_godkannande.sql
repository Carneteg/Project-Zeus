-- 536: säg i supportprovets uppdrag vem som har godkänt åtgärden.
--
-- Provet av 531 den 31 december 2026 stannade två gånger hos supportchefen. Uppdraget sade att chefens GODKANN också
-- godkänner åtgärden, och modellens styrkontrakt säger att bara en människa godkänner åtgärder med stor påverkan. Chefen
-- svarade därför STOPPA, trots att den tyckte att åtgärden var rätt.
--
-- Ägaren godkänner åtgärden i provtillståndet. Uppdraget säger nu det, med tillståndets id, tid och tak ur tabellen, och att
-- chefen bara bedömer om svaret och åtgärden är rätt. Agentens rad ändras på samma sätt. Styrkontraktet, grindarna, tillståndet
-- och vilka utfall som ger åtgärden är oförändrade: STOPPA ger fortfarande ingen åtgärd.
--
-- En funktion byts, med md5-kontroll före och efter: zeus_support_prov_regel_531. Kräver 531. Kör i en transaktion.
-- Återställning: supabase/rollback/536_supportprov_godkannande.sql. Prov: tests/db/supportprov_godkannande_536.sql.

do $sparr536$
begin
  if to_regprocedure('public.zeus_support_prov_regel_531(uuid,text,jsonb)') is null then
    raise exception '536: kräver 531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '8ac1777194dd74b2c19d85b8339a73e6' then
    raise exception '536: oväntad version av zeus_support_prov_regel_531';
  end if;
end $sparr536$;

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
-- Samma spärr som i 531, upprepad: ingen roll i API:t får köra funktionen.
revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;

do $efter536$
begin
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '5c0659403d94bf99a990f4d552d6aea9' then
    raise exception '536: fick inte den väntade versionen av zeus_support_prov_regel_531';
  end if;
end $efter536$;
