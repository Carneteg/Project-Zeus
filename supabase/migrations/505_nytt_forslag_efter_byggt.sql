-- 505: ett färdigbyggt produktförslag spärrar inte längre nästa förslag när ägaren har satt en ny målbeskrivning.
-- Felet: zeus_produktforslag_bestall_433 säger alltid nej när projektet har ett godkänt förslag, och
-- zeus_produktforslag_fore_plan_433 lägger då det gamla förslagets krav i nästa planeringsmål. Är alla krav redan
-- byggda finns inget kvar att bygga mot, och projektet får små planer utan mål i stället för ett nytt förslag.
--
-- 505 gör, med exakta textbyten och källkontroll mot driften före och efter:
-- 1. zeus_forslag_nytt_mal_505(projekt): sant bara när projektet har ett godkänt förslag, varje krav i det står
--    ordagrant i klart_nar för en godkänd byggorder som lades efter förslagets ja, och ägaren själv (kalla 'agare') har
--    satt en gällande målprofil efter sitt senaste Godkänn eller Nej. Ett Ändra räknas inte: då ska en ny version skrivas.
-- 2. Beställningen (433): ett sådant projekt får ett nytt förslag, också efter ett tidigare Nej som är äldre än
--    målprofilen. Övriga bromsar är kvar: ett förslag som väntar på svar, ett pågående uppdrag och tre per dygn.
-- 3. Före planen (433): för ett sådant projekt beställs förslaget och ingen plan läggs mot det gamla förslaget.
--    Det gamla förslaget är godkänt tills ägaren godkänner det nya (431 sätter det då till ersatt).
-- 4. Underlaget (433): ägarens egen målprofil och stegen dit följer med, och att det förra förslaget är färdigbyggt.
-- Ingen ny spärr, inget nytt kort, inga rader ändras vid installationen. Återställning i en transaktion:
-- supabase/rollback/505_nytt_forslag_efter_byggt.sql. Prov: zeus_selftest_nytt_forslag_505 (6 delar) och
-- tests/db/nytt_forslag_505.py.

do $sparr505$
begin
  if to_regprocedure('public.zeus_selftest_forslag_underlag_494()') is null or to_regclass('public.zeus_malprofil') is null
     or to_regclass('public.zeus_byggorder') is null then
    raise exception '505 kräver 185, 237 och 494';
  end if;
  if to_regprocedure('public.zeus_forslag_nytt_mal_505(uuid)') is not null then
    raise exception '505: redan installerad';
  end if;
end $sparr505$;

create function public.zeus_forslag_nytt_mal_505(p_projekt uuid)
returns boolean
language sql stable security definer set search_path = public, pg_temp as $nytt505$
  select exists (
    select 1
      from zeus_produktforslag f
      join zeus_malprofil m on m.project_id = f.project_id and m.status = 'gallande' and m.kalla = 'agare'
     where f.project_id = p_projekt and f.status = 'godkand'
       and m.skapad_at > (select max(n.besvarad_at) from zeus_produktforslag n
                           where n.project_id = p_projekt and n.status in ('godkand', 'avslagen'))
       and jsonb_array_length(f.krav) > 0
       and not exists (
         select 1 from jsonb_array_elements(f.krav) k
          where not exists (
            select 1 from zeus_byggorder o, unnest(o.klart_nar) rad
             where o.project_id = p_projekt and o.status = 'godkand' and o.created_at >= f.besvarad_at
               and btrim(coalesce(k ->> 'text', '')) <> ''
               and strpos(lower(rad), lower(btrim(k ->> 'text'))) > 0)))
$nytt505$;
revoke all on function public.zeus_forslag_nytt_mal_505(uuid) from public, anon, authenticated, service_role;

do $patch505$
declare
  r record;
  ny text;
begin
  for r in select fn, fore, efter, array_agg(a order by nr) a, array_agg(b order by nr) b from (values
    (1, 'zeus_produktforslag_bestall_433(uuid,text)', '2bb79cda5514da31480b98c153c8c9b5', 'd35b3ae705495fd016a5c5941c9392d6',
     $a$where project_id = p_projekt and status = 'godkand')
      then 'projektet har ett godkänt förslag'$a$,
     $b$where project_id = p_projekt and status = 'godkand')
         and not zeus_forslag_nytt_mal_505(p_projekt)
      then 'projektet har ett godkänt förslag'$b$),
    (2, 'zeus_produktforslag_bestall_433(uuid,text)', '2bb79cda5514da31480b98c153c8c9b5', 'd35b3ae705495fd016a5c5941c9392d6',
     $a$when s.status = 'avslagen' then$a$,
     $b$when s.status = 'avslagen' and not zeus_forslag_nytt_mal_505(p_projekt) then$b$),
    (3, 'zeus_produktforslag_fore_plan_433()', '22912db9f70296cdbb00fdcd84fc9902', '3a872801f510aeb3af27920126752d9e',
     $a$  if exists (select 1 from zeus_produktforslag where project_id = v_pid and status = 'godkand') then
$a$,
     $b$  -- 505: det godkända förslaget är färdigbyggt och ägaren har satt ett nytt mål. Ett nytt förslag före nästa plan.
  if zeus_forslag_nytt_mal_505(v_pid) then
    begin
      perform zeus_produktforslag_bestall_433(v_pid, 'nytt_mal_505');
    exception when others then
      insert into agent_events (event_type, data)
      values ('produktforslag_fel_433', jsonb_build_object('project_id', v_pid, 'steg', 'nytt_mal_505', 'fel', left(sqlerrm, 300)));
    end;
    return null;
  end if;
  if exists (select 1 from zeus_produktforslag where project_id = v_pid and status = 'godkand') then
$b$),
    (4, 'zeus_produktforslag_underlag_433(uuid)', '765483919f938d7554296de441566649', '7320ec1426b2bd5652b6b7e555fc39f5',
     $a$    || coalesce(E'\n\nKrav (senaste versionen):\n' || ($a$,
     $b$    || coalesce((select E'\n\nÄgarens målbeskrivning v' || m.version || ', satt '
           || to_char(m.skapad_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
           || E' (505). Säger äldre underlag något annat gäller målbeskrivningen:\n' || left(m.profil::text, 2500)
           || case when length(m.profil::text) > 2500 then ' … (avkortad)' else '' end
           || E'\nSteg från nuläget till målet: ' || left(m.gap::text, 2500)
           || case when length(m.gap::text) > 2500 then ' … (avkortad)' else '' end
         from zeus_malprofil m where m.project_id = p_projekt and m.status = 'gallande' and m.kalla = 'agare'), '')
    || case when zeus_forslag_nytt_mal_505(p_projekt) then
         E'\n\nDet godkända förslaget är färdigbyggt (505). Skriv ett nytt förslag som tar produkten från dagens läge till '
         || 'målbeskrivningen. Upprepa inte krav som redan är byggda. Varje krav ska gå att pröva i den färdiga produkten.'
       else '' end
    || coalesce(E'\n\nKrav (senaste versionen):\n' || ($b$)
  ) v(nr, fn, fore, efter, a, b) group by fn, fore, efter loop
    ny := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(ny) <> r.fore then
      raise exception '505: oväntad version av %', r.fn;
    end if;
    for i in 1..cardinality(r.a) loop
      if cardinality(string_to_array(ny, r.a[i])) <> 2 then
        raise exception '505: fel träffantal i % (byte %)', r.fn, i;
      end if;
      ny := replace(ny, r.a[i], r.b[i]);
    end loop;
    execute ny;
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '505: fick inte den förväntade versionen av %', r.fn;
    end if;
  end loop;
end $patch505$;

create function public.zeus_selftest_nytt_forslag_505()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public, pg_temp as $prov505$
declare
  bestall text := pg_get_functiondef('public.zeus_produktforslag_bestall_433(uuid,text)'::regprocedure);
  fore text := pg_get_functiondef('public.zeus_produktforslag_fore_plan_433()'::regprocedure);
  underlag text := pg_get_functiondef('public.zeus_produktforslag_underlag_433(uuid)'::regprocedure);
  v_fel int;
begin
  return query select '1. Okänt projekt ger falskt', zeus_forslag_nytt_mal_505(gen_random_uuid()) is false, 'ok';
  -- Läser de projekt som finns: utan ägarens egen, nyare målprofil är svaret alltid falskt.
  select count(*) into v_fel from zeus_produktforslag f
   where f.status = 'godkand' and zeus_forslag_nytt_mal_505(f.project_id)
     and not exists (select 1 from zeus_malprofil m where m.project_id = f.project_id and m.status = 'gallande'
                       and m.kalla = 'agare' and m.skapad_at > f.besvarad_at);
  return query select '2. Bara ägarens egen, nyare målprofil öppnar för ett nytt förslag', v_fel = 0, v_fel::text;
  return query select '3. Beställningen: undantaget gäller godkänt och avslaget, övriga bromsar är kvar',
    cardinality(string_to_array(bestall, 'and not zeus_forslag_nytt_mal_505(p_projekt)')) = 3
      and bestall like '%when s.status = ''forslag'' then ''förslaget väntar på ägaren''%'
      and bestall like '%''ett förslagsuppdrag pågår''%' and bestall like '%''tre förslagsuppdrag det senaste dygnet''%', 'ok';
  return query select '4. Före planen: nytt förslag i stället för en plan mot det färdigbyggda',
    fore like '%if zeus_forslag_nytt_mal_505(v_pid) then%''nytt_mal_505''%return null;%zeus_produktforslag_planmal_433(v_pid)%', 'ok';
  return query select '5. Underlaget har ägarens målbeskrivning',
    underlag like '%m.kalla = ''agare''%färdigbyggt (505)%Krav (senaste versionen)%', 'ok';
  return query select '6. Inga API-roller kör 505:s funktioner',
    not has_function_privilege('anon', 'public.zeus_forslag_nytt_mal_505(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_forslag_nytt_mal_505(uuid)', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_forslag_nytt_mal_505(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_selftest_nytt_forslag_505()', 'execute')
      and not has_function_privilege('anon', 'public.zeus_produktforslag_bestall_433(uuid,text)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_produktforslag_underlag_433(uuid)', 'execute'), 'ok';
end $prov505$;
revoke all on function public.zeus_selftest_nytt_forslag_505() from public, anon, authenticated, service_role;
