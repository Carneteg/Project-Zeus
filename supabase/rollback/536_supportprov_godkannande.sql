-- 536: tillbaka till 531:s regeltext. Stoppar om en senare migration har ändrat funktionen. Kör i en transaktion.
do $sparr536$
begin
  if to_regprocedure('public.zeus_support_prov_regel_531(uuid,text,jsonb)') is null then
    raise exception '536: kräver 531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '5c0659403d94bf99a990f4d552d6aea9' then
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
      || 'Appen utför åtgärden först när supportchefen har godkänt den. Skriv därför inte att den redan är gjord.'
    else E'\n\n'
      || 'Regel för det här provet: när ett lag har tagit en hämtning och tiden har gått ut utan att den markerats som hämtad '
      || 'får hämtningen släppas, så att givaren väljer en ny tid. Hela den interna åtgärden ska vara exakt ATGARD:frigor_hamtning '
      || 'eller ATGARD:ingen. Ditt GODKANN eller ANDRA godkänner också åtgärden, och appen utför den då. Skriv STOPPA om åtgärden är '
      || 'fel, saknas eller säger emot svaret till kunden.' end
$fn$;

do $efter536$
begin
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '8ac1777194dd74b2c19d85b8339a73e6' then
    raise exception '536: fick inte den väntade versionen av zeus_support_prov_regel_531';
  end if;
end $efter536$;
