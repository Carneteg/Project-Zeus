-- 537: tillbaka till 536:s uppdragstext. Stoppar om en senare migration har ändrat funktionerna. Kör i en transaktion.
do $sparr537$
begin
  if to_regprocedure('public.zeus_support_prov_regel_531(uuid,text,jsonb)') is null then
    raise exception '537: kräver 531 och 536';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '391c0f7c87820096acc460d95371372e' then
    raise exception '537: oväntad version av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_chef_vack_417(uuid)'::regprocedure)) <> '799f08178a63c79db94e1bdbe5061656' then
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

do $byt537$
declare
  k text := pg_get_functiondef('public.zeus_support_chef_vack_417(uuid)'::regprocedure);
  a constant text := $a$         || case when zeus_support_prov_galler_531(s.project_id, 'supportchef', jsonb_build_object('support_id', s.id)) then ''
                 else E'\nIntern åtgärd: ' || coalesce(s.intern_atgard, '-') end
$a$;
  b constant text := $b$         || E'\nIntern åtgärd: ' || coalesce(s.intern_atgard, '-')
$b$;
begin
  if length(k) - length(replace(k, a, '')) <> length(a) then
    raise exception '537: texten finns inte exakt en gång i zeus_support_chef_vack_417';
  end if;
  execute replace(k, a, b);
end $byt537$;

do $efter537$
begin
  if md5(pg_get_functiondef('public.zeus_support_prov_regel_531(uuid,text,jsonb)'::regprocedure)) <> '5c0659403d94bf99a990f4d552d6aea9' then
    raise exception '537: fick inte den väntade versionen av zeus_support_prov_regel_531';
  end if;
  if md5(pg_get_functiondef('public.zeus_support_chef_vack_417(uuid)'::regprocedure)) <> '167d6df10ab41c83f0692f902b001a4d' then
    raise exception '537: fick inte den väntade versionen av zeus_support_chef_vack_417';
  end if;
end $efter537$;
