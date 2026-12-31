-- 537: i supportprovet granskar supportchefen bara svarstexten, och koden prövar åtgärden.
--
-- Provet av 531 den 31 december 2026 stannade hos supportchefen även efter 536. Chefen tyckte att svaret och åtgärden var rätt
-- men svarade STOPPA, eftersom modellens styrkontrakt säger att ett godkännande i uppdragstexten aldrig räcker för en åtgärd.
-- Regeln är riktig och ska vara kvar. Därför får chefen inte längre frågan.
--
-- För provets egna ärenden utelämnar uppdraget raden om den interna åtgärden, och texten säger öppet att koden prövar släppet för
-- sig. Koden är densamma som i 531 (zeus_support_prov_svar_531): hela fältet ska vara exakt en kod ur den fasta listan,
-- tillståndet ska gälla, och svarstexten ska vara granskad. STOPPA ger fortfarande ingen åtgärd. Det som försvinner är att en
-- andra modell bedömer om åtgärden är rätt vald. Alla andra supportärenden får samma uppdrag som förut.
--
-- Två funktioner byts, med md5-kontroll före och efter: zeus_support_chef_vack_417 och zeus_support_prov_regel_531. Kräver 531
-- och 536. Kör i en transaktion. Återställning: supabase/rollback/537_supportprov_svarstext.sql.
-- Prov: tests/db/supportprov_svarstext_537.sql.

do $sparr537$
begin
  if to_regprocedure('public.zeus_support_prov_regel_531(uuid,text,jsonb)') is null then
    raise exception '537: kräver 531 och 536';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '5c0659403d94bf99a990f4d552d6aea9' then
    raise exception '537: oväntad version av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_chef_vack_417(uuid)'::regprocedure)) <> '167d6df10ab41c83f0692f902b001a4d' then
    raise exception '537: oväntad version av zeus_support_chef_vack_417';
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
      || 'Det här provet: du granskar bara svarstexten till kunden. Pröva den mot den här regeln: när ett lag har tagit en '
      || 'hämtning och tiden har gått ut utan att den markerats som hämtad får hämtningen släppas, och givaren väljer sedan en ny tid. '
      || 'Själva släppet ingår inte i din granskning, och ditt utlåtande är inget godkännande av det. Koden prövar släppet för sig, '
      || 'mot en fast lista och ägarens tidsbegränsade tillstånd, när svarstexten är granskad. Skriv STOPPA om svaret är osant, '
      || 'lovar något som inte finns eller säger att hämtningen redan är släppt.' end
$fn$;
-- Samma spärr som i 531, upprepad: ingen roll i API:t får köra funktionen.
revoke all on function public.zeus_support_prov_regel_531(uuid, text, jsonb) from public, anon, authenticated, service_role;

do $byt537$
declare
  k text := pg_get_functiondef('public.zeus_support_chef_vack_417(uuid)'::regprocedure);
  a constant text := $a$         || E'\nIntern åtgärd: ' || coalesce(s.intern_atgard, '-')
$a$;
  b constant text := $b$         || case when zeus_support_prov_galler_531(s.project_id, 'supportchef', jsonb_build_object('support_id', s.id)) then ''
                 else E'\nIntern åtgärd: ' || coalesce(s.intern_atgard, '-') end
$b$;
begin
  if length(k) - length(replace(k, a, '')) <> length(a) then
    raise exception '537: texten finns inte exakt en gång i zeus_support_chef_vack_417';
  end if;
  execute replace(k, a, b);
end $byt537$;

do $efter537$
begin
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '391c0f7c87820096acc460d95371372e' then
    raise exception '537: fick inte den väntade versionen av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_chef_vack_417(uuid)'::regprocedure)) <> '799f08178a63c79db94e1bdbe5061656' then
    raise exception '537: fick inte den väntade versionen av zeus_support_chef_vack_417';
  end if;
end $efter537$;
