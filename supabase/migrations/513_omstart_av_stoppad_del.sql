-- 513: ägaren kan låta Zeus försöka igen med en del som granskarens sakfel har stoppat.
--
-- Felet: när rättningarna är slut (bygge.max_rattningar) finns ingen väg att starta om delen. Ägarens kort (339, 508)
-- erbjuder bara en helt ny plan, så Pants del 1 lades om för hand två gånger 2026-12-25, förbi orderns spärr
-- (zeus_byggorder_guard).
--
-- 513 ändrar kortet som 508 just har ställt: ja betyder ett nytt försök med samma del, där byggaren får granskarens
-- sakfel. Koden granskas som vanligt och varje nytt försök kräver ett nytt ja. En del får högst två sådana försök; därefter
-- gäller 339:s fråga om en ny plan som förut. Spärren på zeus_byggorder står kvar, och ingen API-roll får funktionerna.
-- Ett ja som inte kan verkställas blir "misslyckad" med orsaken, och 497 öppnar ett ärende hos Claude.
--
-- zeus_stopp_svar_339 får en gren till, med md5-kontroll före och efter. Kort som redan väntar får den nya texten.
-- Inga tabeller, policyer, inställningar eller cron-jobb. Kör i en transaktion.
-- Återställning: supabase/rollback/513_omstart_av_stoppad_del.sql. Prov: tests/db/omstart_513.sql.

do $sparr513$
begin
  if to_regprocedure('public.zeus_omstart_svar_513(uuid,uuid)') is not null then
    raise exception '513: redan installerad';
  end if;
  if to_regprocedure('public.zeus_sakfel_kvar_508(uuid)') is null
     or to_regprocedure('public.zeus_svar_ej_verkstallt_497()') is null
     or to_regprocedure('public.zeus_byggorder_budget_las(uuid)') is null then
    raise exception '513 kräver 229, 339, 497 och 508';
  end if;
end $sparr513$;

-- Varför delen inte kan få ett nytt försök, annars null.
create function public.zeus_omstart_hinder_513(p_order uuid) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'stoppad'
     or exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok) then
    return 'Delen är inte stoppad.';
  end if;
  if not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
    return 'Planen gäller inte längre.';
  end if;
  if not exists (select 1 from board_projects bp where bp.id = o.project_id and bp.status = 'aktiv'
                   and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)) then
    return 'Projektet är inte aktivt.';
  end if;
  if zeus_sakfel_kvar_508(o.id) is null then
    return 'Delen stoppades inte av ett sakfel från granskaren.';
  end if;
  if (select count(*) from agent_events e where e.event_type = 'omstart_513'
        and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text) >= 2 then
    return 'Delen har redan fått två nya försök.';
  end if;
  if o.budget_sek > zeus_byggplan_kvar(o.project_id) then
    return 'Byggbudgeten räcker inte till ett nytt försök.';
  end if;
  return null;
end $fn$;
revoke all on function public.zeus_omstart_hinder_513(uuid) from public, anon, authenticated, service_role;

-- Uppdraget för det nya försöket: delens mål och sist granskarens fel, som aldrig klipps bort av ett långt mål.
create function public.zeus_omstart_mal_513(p_mal text, p_sakfel text, p_kommentar text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select left(p_mal, 4000 - length(t.x)) || t.x
    from (select E'\n\nNytt försök efter ägarens ja. Granskaren stoppade förra försöket: '
                 || left(regexp_replace(p_sakfel, '^Granskaren: Sakfel: ', ''), 1500)
                 || E'\nRätta det och lägg till prov som visar att felet är borta. Allt annat i delen gäller som förut.'
                 || coalesce(E'\nÄgarens kommentar: ' || left(nullif(btrim(p_kommentar), ''), 500), '') as x) t
$fn$;
revoke all on function public.zeus_omstart_mal_513(text, text, text) from public, anon, authenticated, service_role;

-- Gör 508:s väntande kort till frågan om ett nytt försök. Falskt om det inte går; då gäller kortet om en ny plan.
create function public.zeus_omstart_kort_513(p_order uuid, p_fraga uuid) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  b zeus_agarbeslut;
  v_namn text;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into b from zeus_agarbeslut where id = p_fraga for update;
  if b.id is null or b.status <> 'vantar' or b.bunt is distinct from zeus_stopp_bunt_339(o.plan_id, o.del_nr)
     or zeus_omstart_hinder_513(o.id) is not null
     or exists (select 1 from agent_events e where e.event_type = 'omstart_erbjuden_513' and e.data ->> 'fraga' = b.id::text) then
    return false;
  end if;
  select split_part(name, ':', 1) into v_namn from board_projects where id = o.project_id;
  update zeus_agarbeslut
     set rubrik = left('Ska Zeus försöka igen med del ' || o.del_nr || ' i ' || v_namn || ': ' || o.titel, 200),
         forklaring = 'Granskaren hittade ett fel i koden, och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'
           || 'Felet: ' || left(regexp_replace(substr(zeus_sakfel_kvar_508(o.id), 21), '\s+', ' ', 'g'), 700),
         rekommendation = 'Ja – ett nytt försök med samma del. Byggaren får granskarens fel.',
         risk = 'Granskaren kan hitta ett nytt fel. Då står delen still igen och du får en ny fråga.'
           || coalesce(' Förra försöket kostade ' || replace(round(o.kostnad_sek, 2)::text, '.', ',') || ' kr.', ''),
         alternativ = jsonb_build_array('Ja: försök igen med samma del', 'Nej: delen står kvar stoppad'),
         vid_ja = 'Zeus bygger delen en gång till med granskarens fel i uppdraget. Koden granskas igen innan något läggs in.'
   where id = b.id;
  -- Kortets tidigare text sparas, så att återställningen kan lägga tillbaka den.
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'omstart_erbjuden_513', jsonb_build_object('order', o.id, 'fraga', b.id, 'project_id', o.project_id,
          'fore', jsonb_build_object('rubrik', b.rubrik, 'forklaring', b.forklaring, 'rekommendation', b.rekommendation,
                                     'risk', b.risk, 'alternativ', b.alternativ, 'vid_ja', b.vid_ja)));
  return true;
end $fn$;
revoke all on function public.zeus_omstart_kort_513(uuid, uuid) from public, anon, authenticated, service_role;

-- 508 har ställt en fråga till ägaren. Ett fel här lämnar 508:s kort som det är.
create function public.zeus_omstart_erbjud_513() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  perform zeus_omstart_kort_513((new.data ->> 'order')::uuid, (new.data ->> 'fraga')::uuid);
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('omstart_fel_513', jsonb_build_object('order', new.data ->> 'order', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$;
revoke all on function public.zeus_omstart_erbjud_513() from public, anon, authenticated, service_role;
create trigger zeus_omstart_erbjud_513 after insert on public.agent_events
  for each row when (new.event_type = 'sakfel_till_agaren_508' and new.data ->> 'fraga' is not null)
  execute function public.zeus_omstart_erbjud_513();

-- Ägarens ja på ett kort om ett nytt försök. Falskt om kortet gäller något annat; då gör 339 som förut.
create function public.zeus_omstart_svar_513(p_fraga uuid, p_order uuid) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  b zeus_agarbeslut;
  v_hinder text;
  v_ny uuid;
begin
  if not exists (select 1 from agent_events e where e.event_type = 'omstart_erbjuden_513'
                   and e.data ->> 'fraga' = p_fraga::text and e.data ->> 'order' = p_order::text) then
    return false;
  end if;
  select * into b from zeus_agarbeslut where id = p_fraga;
  if b.svar is distinct from 'ja' or b.status <> 'ja' then
    return false;
  end if;
  begin
    perform zeus_byggorder_budget_las(p_order);
    select * into o from zeus_byggorder where id = p_order for update;
    v_hinder := case when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'Nödstoppet är på.'
                     else zeus_omstart_hinder_513(o.id) end;
    if v_hinder is not null then
      raise exception '%', v_hinder;
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand', uppdaterad_at = now() where id = o.id;
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
    values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
            zeus_omstart_mal_513(o.mal, zeus_sakfel_kvar_508(o.id), b.kommentar), o.klart_nar, o.sokvagar, o.budget_sek)
    returning id into v_ny;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'omstart_513', jsonb_build_object('order', o.id, 'ny', v_ny, 'fraga', b.id, 'project_id', o.project_id,
            'plan', o.plan_id, 'del_nr', o.del_nr, 'budget_sek', o.budget_sek));
    -- Inaktuell i stället för verkställd: 339 tillåter en fråga per del, och ett nytt stopp ska ge ägaren en ny.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
           resultat = 'Klart: Zeus startade ett nytt försök med delen. Frågan är avslutad.'
     where id = b.id;
  exception when others then
    update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(),
           resultat = left('Det nya försöket startade inte: ' || sqlerrm, 2000)
     where id = b.id;
  end;
  return true;
end $fn$;
revoke all on function public.zeus_omstart_svar_513(uuid, uuid) from public, anon, authenticated, service_role;

do $byt513$
declare
  k text := pg_get_functiondef('public.zeus_stopp_svar_339()'::regprocedure);
begin
  if md5(k) <> 'f00e6a4c3b65401484d4fb9e28245e1b' then
    raise exception '513: oväntad version av zeus_stopp_svar_339';
  end if;
  k := replace(k, $a1$             resultat = 'Delen är inte längre stoppad; inget gjordes.'
       where id = new.id;
$a1$, $b1$             resultat = 'Delen är inte längre stoppad; inget gjordes.'
       where id = new.id;
    elsif zeus_omstart_svar_513(new.id, o.id) then
      null;  -- 513: ett nytt försök med samma del
$b1$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_stopp_svar_339()'::regprocedure)) <> 'a6a784aa5635c78708e61002533d3c4b' then
    raise exception '513: fick inte den förväntade versionen av zeus_stopp_svar_339';
  end if;
end $byt513$;
revoke all on function public.zeus_stopp_svar_339() from public, anon, authenticated, service_role;

-- Kort som redan väntar på ägaren.
do $kort513$
begin
  perform zeus_omstart_kort_513((e.data ->> 'order')::uuid, b.id)
     from agent_events e join zeus_agarbeslut b on b.id::text = e.data ->> 'fraga'
    where e.event_type = 'sakfel_till_agaren_508' and b.status = 'vantar';
end $kort513$;

create function public.zeus_selftest_omstart_513() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov513$
declare
  x text;
begin
  return query select '1. Triggern är på och 339 lämnar över svaret',
    exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_events'::regclass and t.tgname = 'zeus_omstart_erbjud_513' and t.tgenabled = 'O')
      and (select prosrc like '%zeus_omstart_svar_513(new.id, o.id)%' from pg_proc where oid = 'public.zeus_stopp_svar_339()'::regprocedure), null::text;
  return query select '2. Ingen API-roll får funktionerna',
    (select count(*) = 6 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_513$')
      and not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                       where p.pronamespace = 'public'::regnamespace and p.proname ~ '_513$' and has_function_privilege(r, p.oid, 'execute')), null::text;
  return query select '3. Spärren på byggordern står kvar',
    exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_byggorder'::regclass and t.tgname = 'zeus_byggorder_guard' and t.tgenabled = 'O'), null::text;
  x := zeus_omstart_mal_513(repeat('m', 4000), 'Granskaren: Sakfel: ' || repeat('s', 1900), repeat('k', 900));
  return query select '4. Granskarens fel får alltid plats i uppdraget',
    length(x) = 4000 and strpos(x, 'Granskaren stoppade förra försöket: ' || repeat('s', 1500)) > 0 and right(x, 500) = repeat('k', 500)
      and zeus_omstart_mal_513('Bygg sidan.', 'Granskaren: Sakfel: fel summa.', null) like E'Bygg sidan.\n\n%: fel summa.\nRätta det%', length(x)::text;
  return query select '5. Bara en stoppad del kan få ett nytt försök',
    zeus_omstart_hinder_513(gen_random_uuid()) is not null and not zeus_omstart_svar_513(gen_random_uuid(), gen_random_uuid())
      and not zeus_omstart_kort_513(gen_random_uuid(), gen_random_uuid()), null::text;
end $prov513$;
revoke all on function public.zeus_selftest_omstart_513() from public, anon, authenticated, service_role;
