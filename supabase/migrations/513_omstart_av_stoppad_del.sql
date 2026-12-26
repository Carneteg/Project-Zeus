-- 513: ägaren kan låta Zeus försöka igen med en del som granskarens sakfel har stoppat.
--
-- Felet: när rättningarna är slut (bygge.max_rattningar) finns ingen väg att starta om delen. Ägarens kort (339, 508)
-- erbjuder bara en helt ny plan, så Pants del 1 lades om för hand två gånger 2026-12-25, förbi orderns spärr
-- (zeus_byggorder_guard).
--
-- 513 ändrar kortet som 508 just har ställt: ja betyder ett nytt försök med samma del, där byggaren får granskarens
-- sakfel. Koden granskas som vanligt och varje nytt försök kräver ett nytt ja. En del får högst två sådana försök; därefter
-- gäller 339:s fråga om en ny plan som förut. Spärren på zeus_byggorder står kvar, och ingen API-roll får funktionerna.
-- Ett ja som inte kan verkställas blir "misslyckad" med orsaken, och 497 öppnar ett ärende hos Claude. När ärendet är stängt
-- och hindret borta frågar Zeus ägaren igen. Detsamma gäller en del vars ja på en ny plan inte gav någon plan (Pants del 1).
--
-- zeus_stopp_svar_339 får en gren till och zeus_stopp_svep_339 ett anrop, med md5-kontroll före och efter. Kort som redan
-- väntar får den nya texten. Ett besvarat kort är fryst (317), så en ny fråga om samma del får ett eget kort (omstart513:).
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

-- Kortseriens bunt, med klass i ägarens kö (404).
create function public.zeus_omstart_bunt_513(p_plan uuid, p_del integer) returns text
language sql immutable set search_path = public, pg_temp as $$
  select 'omstart513:' || p_plan::text || ':' || p_del::text
$$;
revoke all on function public.zeus_omstart_bunt_513(uuid, integer) from public, anon, authenticated, service_role;
insert into public.zeus_agarko_klass (bunt_prefix, klass, motivering, ansvarig, avstamning_403, agarens_arende, nasta_atgard) values
  ('omstart513', 'affar', 'Ägaren bestämmer om en stoppad del ska få ett nytt försök.', 'claude', false, false, null);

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

-- Uppdraget för det nya försöket: delens mål och sist granskarens fel, som aldrig klipps bort av ett långt mål. Ryms inte
-- allt faller först texten från ett tidigare nytt försök bort.
create function public.zeus_omstart_mal_513(p_mal text, p_sakfel text, p_senast text, p_kommentar text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select left(case when length(p_mal) + length(t.x) > 4000 then split_part(p_mal, E'\n\nNytt försök efter ägarens ja.', 1) else p_mal end,
              4000 - length(t.x)) || t.x
    from (select E'\n\nNytt försök efter ägarens ja. Granskarens fel i koden: '
                 || left(regexp_replace(p_sakfel, '^Granskaren: Sakfel: ', ''), 1500)
                 || coalesce(E'\nDet senaste försöket stoppades av: ' || left(p_senast, 400), '')
                 || E'\nRätta det och lägg till prov som visar att felet är borta. Allt annat i delen gäller som förut.'
                 || coalesce(E'\nÄgarens kommentar: ' || left(nullif(btrim(p_kommentar), ''), 1000), '') as x) t
$fn$;
revoke all on function public.zeus_omstart_mal_513(text, text, text, text) from public, anon, authenticated, service_role;

-- Det senaste stoppet när det inte är granskarens sakfel (röd CI, granskningshinder, miljöfel), annars null.
create function public.zeus_omstart_senast_513(p_utfall text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select case when p_utfall !~ '^Granskaren: Sakfel: ' then nullif(btrim(regexp_replace(p_utfall, '\s+', ' ', 'g')), '') end
$fn$;
revoke all on function public.zeus_omstart_senast_513(text) from public, anon, authenticated, service_role;

-- Texten på ägarens kort om ett nytt försök.
create function public.zeus_omstart_text_513(p_order uuid) returns jsonb
language sql stable security definer set search_path = public, pg_temp as $fn$
  select jsonb_build_object(
           'rubrik', left('Ska Zeus försöka igen med del ' || o.del_nr || ' i ' || split_part(bp.name, ':', 1) || ': ' || o.titel, 200),
           'forklaring', 'Granskaren hittade ett fel i koden, och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'
             || 'Felet: ' || left(regexp_replace(substr(zeus_sakfel_kvar_508(o.id), 21), '\s+', ' ', 'g'), 700)
             || coalesce(E'\nDet senaste försöket stoppades av något annat: ' || left(zeus_omstart_senast_513(o.utfall), 300), ''),
           'rekommendation', 'Ja – ett nytt försök med samma del. Byggaren får granskarens fel.',
           'risk', 'Granskaren kan hitta ett nytt fel. Då står delen still igen och du får en ny fråga.'
             || coalesce(' Förra försöket kostade ' || replace(round(o.kostnad_sek, 2)::text, '.', ',') || ' kr.', ''),
           'alternativ', jsonb_build_array('Ja: försök igen med samma del', 'Nej: delen står kvar stoppad'),
           'vid_ja', 'Zeus bygger delen en gång till med granskarens fel i uppdraget. Koden granskas igen innan något läggs in.',
           'vid_nej', 'Delen står kvar stoppad och Zeus frågar inte igen om den. Att hoppa över delen eller stoppa planen gör du i Styrning.')
    from zeus_byggorder o join board_projects bp on bp.id = o.project_id
   where o.id = p_order
$fn$;
revoke all on function public.zeus_omstart_text_513(uuid) from public, anon, authenticated, service_role;

-- Gör 508:s väntande kort till frågan om ett nytt försök. Falskt om det inte går; då gäller kortet om en ny plan.
create function public.zeus_omstart_kort_513(p_order uuid, p_fraga uuid) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  b zeus_agarbeslut;
  t jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into b from zeus_agarbeslut where id = p_fraga for update;
  if b.id is null or b.status <> 'vantar' or b.bunt is distinct from zeus_stopp_bunt_339(o.plan_id, o.del_nr)
     or b.vid_ja like 'Zeus bygger delen en gång till%' or zeus_omstart_hinder_513(o.id) is not null then
    return false;
  end if;
  t := zeus_omstart_text_513(o.id);
  update zeus_agarbeslut
     set rubrik = t ->> 'rubrik', forklaring = t ->> 'forklaring', rekommendation = t ->> 'rekommendation',
         risk = t ->> 'risk', alternativ = t -> 'alternativ', vid_ja = t ->> 'vid_ja', vid_nej = t ->> 'vid_nej'
   where id = b.id;
  -- Kortets tidigare text sparas, så att återställningen kan lägga tillbaka den.
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'omstart_erbjuden_513', jsonb_build_object('order', o.id, 'fraga', b.id, 'project_id', o.project_id,
          'fore', jsonb_build_object('rubrik', b.rubrik, 'forklaring', b.forklaring, 'rekommendation', b.rekommendation,
                                     'risk', b.risk, 'alternativ', b.alternativ, 'vid_ja', b.vid_ja, 'vid_nej', b.vid_nej)));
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
  select * into b from zeus_agarbeslut where id = p_fraga;
  -- Texten på kortet avgör: ägaren får det kortet lovar.
  if b.id is null or b.svar is distinct from 'ja' or b.status <> 'ja' or b.vid_ja is null
     or b.vid_ja not like 'Zeus bygger delen en gång till%' then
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
            zeus_omstart_mal_513(o.mal, zeus_sakfel_kvar_508(o.id), zeus_omstart_senast_513(o.utfall), b.kommentar),
            o.klart_nar, o.sokvagar, o.budget_sek)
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
           resultat = left('Det nya försöket startade inte: ' || left(sqlerrm, 1500)
             || ' När hindret är borta och ärendet hos Claude är stängt frågar Zeus dig igen.', 2000)
     where id = b.id;
  end;
  return true;
end $fn$;
revoke all on function public.zeus_omstart_svar_513(uuid, uuid) from public, anon, authenticated, service_role;

-- Ägarens svar på 513:s egna kort. Svaret på 339:s kort går genom zeus_stopp_svar_339.
create function public.zeus_omstart_kortsvar_513() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
begin
  select x.* into o from zeus_byggorder x
   where x.plan_id::text = split_part(new.bunt, ':', 2) and x.del_nr::text = split_part(new.bunt, ':', 3)
   order by x.forsok desc limit 1;
  if new.status = 'nej' then
    update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
           resultat = 'Delen står kvar stoppad. Zeus frågar inte igen om den. Att hoppa över delen eller stoppa planen gör du i Styrning.'
     where id = new.id;
  elsif o.id is null or o.status <> 'stoppad' then
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Delen är inte längre stoppad; inget gjordes.'
     where id = new.id;
  elsif not zeus_omstart_svar_513(new.id, o.id) then
    update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(), resultat = 'Svaret kunde inte tolkas; inget startade.'
     where id = new.id;
  end if;
  return null;
end $fn$;
revoke all on function public.zeus_omstart_kortsvar_513() from public, anon, authenticated, service_role;
create trigger zeus_omstart_kortsvar_513 after update of status on public.zeus_agarbeslut
  for each row when (new.bunt like 'omstart513:%' and old.status = 'vantar' and new.status in ('ja', 'nej') and new.svar is not null)
  execute function public.zeus_omstart_kortsvar_513();

-- Frågar igen om en del som står stilla trots ägarens ja: ja:et kunde inte verkställas och ärendet är stängt, eller så gav
-- den nya planeringen ingen plan inom en timme. Ett nej frågas aldrig om. Går det inte att fråga om
-- ett nytt försök (de två är slut, eller stoppet var något annat än ett sakfel) får Claude ett ärende.
-- Ett fel på en del stoppar inte de andra.
create function public.zeus_omstart_svep_513() returns integer
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  r record;
  v_hinder text;
  n int := 0;
begin
  perform pg_advisory_xact_lock(339339);  -- samma lås som 339:s svep: aldrig två frågor om samma del
  update zeus_agarbeslut b
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Delen är inte längre stoppad, eller planen eller projektet är inte längre aktivt; frågan gäller inte.'
   where b.bunt like 'omstart513:%' and b.status = 'vantar'
     and not exists (select 1 from zeus_byggorder o
                       join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                       join board_projects bp on bp.id = o.project_id and bp.status = 'aktiv'
                      where o.plan_id::text = split_part(b.bunt, ':', 2) and o.del_nr::text = split_part(b.bunt, ':', 3)
                        and o.status = 'stoppad'
                        and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr
                                          and x.forsok > o.forsok));
  for r in
    select o.id as order_id, o.project_id, zeus_omstart_bunt_513(o.plan_id, o.del_nr) as bunt
      from zeus_byggorder o
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
      join board_projects bp on bp.id = o.project_id and bp.status = 'aktiv' and bp.phase not in ('Pausat', 'Avvecklat')
      -- Frågan som gäller: en väntande, ett nej, annars den senaste. 513:s egna kommer alltid efter 339:s.
      join lateral (select y.* from zeus_agarbeslut y
                     where y.bunt in (zeus_stopp_bunt_339(o.plan_id, o.del_nr), zeus_omstart_bunt_513(o.plan_id, o.del_nr))
                       and y.status <> 'inaktuell'
                     order by (y.status = 'vantar') desc, (y.svar = 'nej') desc, y.bunt like 'omstart513:%' desc, y.skapad_at desc
                     limit 1) b on b.svar = 'ja'
     where o.status = 'stoppad' and not zeus_projekt_pausar(bp.id)
       -- Delar med ett sakfel eller med ett försök som 513 har startat; andra stopp sköter 339 och 367.
       and (zeus_sakfel_kvar_508(o.id) is not null
            or exists (select 1 from agent_events e where e.event_type = 'omstart_513'
                         and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text))
       and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok)
       and ((b.status = 'misslyckad'
             and not exists (select 1 from zeus_arende a where a.kalla = 'svar_ej_verkstallt' and a.status in ('oppen', 'pagar')
                               and a.underlag ->> 'bunt' = b.bunt))
            or (b.status = 'verkstalld' and b.verkstalld_at < now() - interval '1 hour'
                and not exists (select 1 from zeus_byggplaner x where x.project_id = o.project_id and x.version > pl.version)
                and not exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'
                                  and t.status in ('pending', 'claimed', 'running', 'waiting_approval'))))
     order by o.uppdaterad_at, o.id limit 20
  loop
    begin
      v_hinder := zeus_omstart_hinder_513(r.order_id);
      if v_hinder is null then
        perform zeus_agarbeslut_skapa_v2(zeus_omstart_text_513(r.order_id) || jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'zeus',
          'project_id', r.project_id, 'prioritet', 'hog', 'kategori', 'riktning', 'bunt', r.bunt));
        n := n + 1;
      elsif not exists (select 1 from zeus_arende a where a.kalla = 'stoppad_del' and a.order_id = r.order_id) then
        perform zeus_stopp_arende_339(r.order_id, 'agarens_ja', 'Delen står stilla trots ägarens ja, och Zeus kan inte fråga om '
          || 'ett nytt försök: ' || v_hinder || ' Utred varför och ge ägaren ett förslag.');
        n := n + 1;
      end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('omstart_fel_513', jsonb_build_object('order', r.order_id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $fn$;
revoke all on function public.zeus_omstart_svep_513() from public, anon, authenticated, service_role;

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
  k := pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure);
  if md5(k) <> '551d2ed3200932d56f439b0663bdefb6' then
    raise exception '513: oväntad version av zeus_stopp_svep_339';
  end if;
  k := replace(k, $a2$    raise warning '371: återhämtningen avbröts (SQLSTATE %)', sqlstate;
  end;
$a2$, $b2$    raise warning '371: återhämtningen avbröts (SQLSTATE %)', sqlstate;
  end;
  begin
    n := n + zeus_omstart_svep_513();
  exception when others then
    raise warning '513: svepet avbröts (SQLSTATE %)', sqlstate;
  end;
$b2$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_stopp_svep_339()'::regprocedure)) <> '4185191f22dd87ed0e520f4f5036b832' then
    raise exception '513: fick inte den förväntade versionen av zeus_stopp_svep_339';
  end if;
  -- 367:s självtest låser svepets md5 och följer med.
  k := pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure);
  if strpos(k, '551d2ed3200932d56f439b0663bdefb6') = 0 then
    raise exception '513: oväntad version av zeus_selftest_stoppad_omplanering_367';
  end if;
  execute replace(k, '551d2ed3200932d56f439b0663bdefb6', '4185191f22dd87ed0e520f4f5036b832');
end $byt513$;
revoke all on function public.zeus_stopp_svar_339() from public, anon, authenticated, service_role;

-- Kort som redan väntar på ägaren, och delar som står stilla trots ägarens ja.
do $kort513$
begin
  perform zeus_omstart_kort_513((e.data ->> 'order')::uuid, b.id)
     from agent_events e join zeus_agarbeslut b on b.id::text = e.data ->> 'fraga'
    where e.event_type = 'sakfel_till_agaren_508' and b.status = 'vantar';
  perform zeus_omstart_svep_513();
end $kort513$;

create function public.zeus_selftest_omstart_513() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov513$
declare
  x text;
begin
  return query select '1. Triggrarna är på och 339 lämnar över svaret',
    exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_events'::regclass and t.tgname = 'zeus_omstart_erbjud_513' and t.tgenabled = 'O')
      and exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_agarbeslut'::regclass and t.tgname = 'zeus_omstart_kortsvar_513' and t.tgenabled = 'O')
      and (select prosrc like '%zeus_omstart_svar_513(new.id, o.id)%' from pg_proc where oid = 'public.zeus_stopp_svar_339()'::regprocedure)
      and (select prosrc like '%zeus_omstart_svep_513()%' from pg_proc where oid = 'public.zeus_stopp_svep_339()'::regprocedure), null::text;
  return query select '2. Ingen API-roll får funktionerna',
    (select count(*) = 11 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_513$')
      and not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                       where p.pronamespace = 'public'::regnamespace and p.proname ~ '_513$' and has_function_privilege(r, p.oid, 'execute')), null::text;
  return query select '3. Spärren på byggordern står kvar och kortserien har klass i ägarens kö',
    exists (select 1 from pg_trigger t where t.tgrelid = 'public.zeus_byggorder'::regclass and t.tgname = 'zeus_byggorder_guard' and t.tgenabled = 'O')
      and exists (select 1 from zeus_agarko_klass where bunt_prefix = zeus_agarko_prefix_404(zeus_omstart_bunt_513(gen_random_uuid(), 1)) and klass = 'affar'), null::text;
  x := zeus_omstart_mal_513(repeat('m', 4000), 'Granskaren: Sakfel: ' || repeat('s', 1900), repeat('u', 900), repeat('k', 1000));
  return query select '4. Granskarens fel, det senaste stoppet och ägarens kommentar får alltid plats i uppdraget',
    length(x) = 4000 and strpos(x, 'Granskarens fel i koden: ' || repeat('s', 1500)) > 0 and strpos(x, repeat('u', 400)) > 0
      and right(x, 1000) = repeat('k', 1000)
      and zeus_omstart_mal_513('Bygg sidan.', 'Granskaren: Sakfel: fel summa.', null, null) like E'Bygg sidan.\n\n%: fel summa.\nRätta det%', length(x)::text;
  return query select '5. Bara en stoppad del kan få ett nytt försök',
    zeus_omstart_hinder_513(gen_random_uuid()) is not null and not zeus_omstart_svar_513(gen_random_uuid(), gen_random_uuid())
      and not zeus_omstart_kort_513(gen_random_uuid(), gen_random_uuid()), null::text;
end $prov513$;
revoke all on function public.zeus_selftest_omstart_513() from public, anon, authenticated, service_role;
