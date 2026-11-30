-- 384: ett bygge som stoppas av en styrregel om orderns egna krav planeras om i stället för att bli stående.
-- Tobias 2026-11-30 (chatt, ordagrant i docs/zeus/AGARBESLUT.md): "När ett bygge stoppas med governance_escalation som
-- gäller ordern själv, alltså kraven och inte koden, ska ordern inte bli stående. Delen ska planeras om med stoppets
-- skäl som underlag. Det får inte bli en ägarfråga." och "Ett stopp av det slaget ska alltid ge ett nästa steg inom en
-- timme, så att ordern aldrig står still."
--
-- Läget i drift (läst med SELECT 2026-11-30): plan v2 för Elpriskollen godkändes 18:19 CET och order d4e291e7 skapades.
-- Sista klart-när-kravet var "npm test går igenom i CI och förhandsvisningen visar rutan överst". Bygget 5a3a44cf
-- stoppades 18:21 av Växeln med HTTP 409 governance_escalation (byggregel 7 i projektmallen: bara npm test får krävas,
-- Vercel Preview får aldrig vara ett krav). zeus_byggorder_folj_uppdrag satte ordern till planerad med utfallet
-- "Körningen avbröts: ...", uppdraget gick till felkön, och orderns task_id pekar kvar på det misslyckade uppdraget.
-- zeus_moln_nasta_bygge väljer en order med task_id bara när uppdraget väntar och inte står i felkön, och
-- zeus_byggorder_uppdrag skapar ett nytt uppdrag bara när task_id saknas. Ordern står därför som planerad med försök 0
-- och inget händer.
--
-- 384 gör, utan nya kostnader:
--   0. zeus_styrstopp_fran_384(): installationens tidpunkt (klockans tid), satt en gång när filen körs och inbyggd i
--      funktionen. Uppdrag och ordrar som skapades före den rörs aldrig av 384, varken av triggern eller av svepet,
--      inte heller om ett sådant uppdrag körs igen ("Kör igen" i felkön) och stoppas på nytt.
--   1. zeus_regel7_traff_384(text): sant när en text kräver förhandsvisning eller preview (också Vercel Preview).
--      Filnamn och paket (vercel.json, @vercel/analytics, src/preview.js, PreviewCard.tsx) träffar inte. Samma
--      mönster som planregler.py, som planverifieringen i workern använder.
--   2. zeus_regel7_led_384(text) delar ett krav i led vid komma, semikolon, "och" och "samt", men bara utanför
--      parenteser, klamrar och citat. zeus_regel7_ratta_krav_384(text) tar bort de led som är rena
--      förhandsvisningsled och behåller resten ordagrant, med originalets skiljetecken. Är rättningen osäker blir
--      svaret null: ett led som ska bort börjar inte med förhandsvisningen (till exempel "När förhandsvisningen
--      laddas ..."), ett kvarvarande led är kortare än tre ord eller börjar med en bisats ("när", "om" ...), eller
--      parenteserna går inte jämnt ut. zeus_regel7_ratta_384(text[]) rättar alla krav, eller ger null om något krav
--      är osäkert. Hellre ett ärende än en tyst förstörd rad.
--   3. zeus_styrstopp_hantera_384(uuid): för ett byggorderuppdrag som skapats efter installationen, misslyckats med
--      "governance_escalation: [GOVERNANCE_FLAG]" och vars flagga gäller ordern (ORDER.md eller klart-när), och vars
--      order skapats efter installationen och står planerad med just det uppdraget:
--        a. Gäller stoppet regel 7, träffar orderns krav regel 7, går kraven att rätta säkert och har ordern inte
--           redan planerats om av 384: delen planeras om. Kraven rättas, task_id nollställs och utfallet säger vad
--           som togs bort och varför. Händelsen byggorder_omplanerad_384 bär stoppets skäl, de berörda och de nya
--           kraven. Nästa minuts svep (zeus_moln_svep -> zeus_moln_nasta_bygge -> zeus_byggorder_uppdrag) skapar ett
--           nytt uppdrag med de rättade kraven och begär ett nytt bygge. Ingen fråga, ingen människa.
--        b. Annars (stoppet gäller en annan regel, ingen regel 7-träff, osäker rättning, kraven blev tomma, eller
--           ordern har redan planerats om en gång): ett ärende hos claude (klass arbete, kalla styrstopp, signatur
--           styrstopp384:<order>), med stoppets skäl, orsaken och nästa åtgärd. Ett ärende med ansvarig claude och
--           klass arbete är ingen ägarfråga (253).
--      Gäller flaggan koden och inte ordern görs ingenting (som före 384).
--   4. Triggern zeus_byggorder_styrstopp_384 (AFTER UPDATE OF status på agent_tasks, efter zeus_byggorder_folj_uppdrag
--      i namnordning) kör hanteringen när uppdraget blir failed. Ett fel i hanteringen stoppar aldrig statusen: det
--      loggas som styrstopp384_fel och svepet tar det igen.
--   5. zeus_styrstopp_svep_384() varje timme (minut 29): samma hantering för stopp som triggern inte hanterade, bara
--      för uppdrag och ordrar som skapats efter installationen. Varje rad har ett eget felskydd, också runt ärendet,
--      så ett fel på en rad låter övriga stopp hanteras i samma svep. Ett stopp ger alltså ett nästa steg (nytt bygge
--      eller ärende) direkt, och senast inom en timme.
--   6. Installationen skriver inte i någon order, något uppdrag eller något ärende; den lägger bara markören
--      migration_384_installerad med samma tidpunkt. Ett stopp från före installationen (som Elpriskollens d4e291e7)
--      rörs varken av installationen, triggern eller svepet, inte heller när uppdraget körs igen och stoppas på nytt
--      (prövas i tests/db/styrstopp_384.sql med en order i samma läge).
--   Rättningen skriver orderns krav, inte den godkända planen eller dess SHA. Ingen senare kontroll jämför orderns krav
--   med planen: bygget, granskningen och molnet läser orderns klart_nar (zeus_byggorder_mal, zeus_moln_bygge_start,
--   cloud/projektbygge.py), och zeus_byggorder_scope_revision_279 binds till ordern och uppdraget, som är nytt.
-- Inte ändrat: Växeln, molnet, mandat, budget, byggregel 7, planen och dess SHA (rättningen står i ordern och i
-- händelsen), zeus_byggorder_folj_uppdrag, 367/370:s omplanering och 382:s uppdragsvakt. Elpriskollens order d4e291e7
-- och uppdrag 5a3a44cf skapades före installationen och rörs inte.
-- Kräver: 185 (zeus_byggorder), 253 (zeus_arende_oppna) och 172/188 (zeus_byggorder_folj_uppdrag) i drift. Kontrollen
-- överst stoppar vid en annan källa innan något ändras.
-- Återställning: supabase/rollback/384_styrstopp_omplanering.sql. Prov: tests/db/styrstopp_384.sql och
-- tests/test_migration_384.py. Självtest: select * from zeus_selftest_styrstopp_384();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll384$
begin
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_byggorder_folj_uppdrag()')) is distinct from '99f6f29e9c4fd001f84ae6b1e333c403' then
    raise exception '384: oväntad källa för zeus_byggorder_folj_uppdrag före installation';
  end if;
  if to_regprocedure('public.zeus_arende_oppna(jsonb)') is null then
    raise exception '384: zeus_arende_oppna(jsonb) saknas (253)';
  end if;
  if to_regprocedure('public.zeus_regel7_traff_384(text)') is not null
     or to_regprocedure('public.zeus_styrstopp_hantera_384(uuid)') is not null
     or to_regprocedure('public.zeus_styrstopp_fran_384()') is not null then
    raise exception '384: redan installerad';
  end if;
end
$kontroll384$;

-- ================================================================ 0. installationens tidpunkt
-- Klockans tid, inte transaktionens: ett uppdrag eller en order som skrevs före installationen har alltid en tidigare
-- tid. Värdet byggs in i funktionen en gång och ändras inte av senare händelser.
do $fran384$
begin
  execute format($f$create function public.zeus_styrstopp_fran_384()
    returns timestamptz language sql immutable set search_path = public, pg_temp
    as $b$ select %L::timestamptz $b$$f$, clock_timestamp());
end
$fran384$;
revoke all on function public.zeus_styrstopp_fran_384() from public, anon, authenticated, service_role;

-- ================================================================ 1–2. regel 7
create function public.zeus_regel7_traff_384(p text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(p ~* '((?<![@/.\w-])preview|(?<![@/.-])[fF][öÖ]rhands(?:vis|gransk))(?![\w-]*[./]\w)', false)
$$;
revoke all on function public.zeus_regel7_traff_384(text) from public, anon, authenticated, service_role;

-- Led och skiljetecken om vartannat: {led, skiljetecken, led, ...}. Delar bara utanför (), [], {} och citat.
-- Null när parenteser eller citat inte går jämnt ut.
create function public.zeus_regel7_led_384(p text)
returns text[] language plpgsql immutable set search_path = public, pg_temp as $$
declare
  n int := length(coalesce(p, ''));
  i int := 1;
  v_start int := 1;
  v_djup int := 0;
  v_citat text;
  c text;
  m text;
  ut text[] := '{}';
begin
  while i <= n loop
    c := substr(p, i, 1);
    if v_citat is not null then
      if c = v_citat then v_citat := null; end if;
    elsif c in ('"', '`', '”') then
      v_citat := c;
    elsif c in ('(', '[', '{') then
      v_djup := v_djup + 1;
    elsif c in (')', ']', '}') then
      v_djup := v_djup - 1;
      if v_djup < 0 then return null; end if;
    elsif v_djup = 0 and c in (',', ';') then
      m := (regexp_match(substr(p, i), '^([,;]\s*(?:(?:och|samt)\s+)?)', 'i'))[1];
      ut := ut || substr(p, v_start, i - v_start) || m;
      i := i + length(m);
      v_start := i;
      continue;
    elsif v_djup = 0 and c ~ '\s' then
      m := (regexp_match(substr(p, i), '^(\s+(?:och|samt)\s+)', 'i'))[1];
      if m is not null then
        ut := ut || substr(p, v_start, i - v_start) || m;
        i := i + length(m);
        v_start := i;
        continue;
      end if;
    end if;
    i := i + 1;
  end loop;
  if v_djup <> 0 or v_citat is not null then
    return null;
  end if;
  return ut || substr(p, v_start);
end $$;
revoke all on function public.zeus_regel7_led_384(text) from public, anon, authenticated, service_role;

-- Ett krav: oförändrat utan träff, '' när varje led är ett rent förhandsvisningsled, annars kravet utan de leden.
-- Null när rättningen är osäker (se huvudet).
create function public.zeus_regel7_ratta_krav_384(p text)
returns text language plpgsql immutable set search_path = public, pg_temp as $$
declare
  v_led text[];
  v_ut text := '';
  v_sep text := '';
  v_kvar int := 0;
  l text;
  i int;
begin
  if not zeus_regel7_traff_384(p) then
    return p;
  end if;
  v_led := zeus_regel7_led_384(p);
  if v_led is null then
    return null;
  end if;
  i := 1;
  while i <= cardinality(v_led) loop
    l := btrim(v_led[i]);
    if l = '' then
      null;
    elsif zeus_regel7_traff_384(l) then
      -- Bara ett led som självt handlar om förhandsvisningen tas bort; "När förhandsvisningen laddas visar rutan ..."
      -- är ett villkor för något annat och rättas inte på gissning.
      if l !~* '^(?:(?:en|ett|den|det|the|a)\s+)?(?:vercel\s+)?(?:preview|[fF][öÖ]rhands(?:vis|gransk))' then
        return null;
      end if;
    else
      if cardinality(regexp_split_to_array(l, '\s+')) < 3
         or l ~* '^(?:när|om|då|medan|efter|innan|eftersom|tills|sedan|så att|där|vilket|som|if|when|and|or)\M' then
        return null;
      end if;
      v_ut := v_ut || (case when v_kvar > 0 then v_sep else '' end) || l;
      v_kvar := v_kvar + 1;
    end if;
    -- Skiljetecknet före nästa led (originalets, inte ett nytt "och").
    v_sep := case when i + 1 <= cardinality(v_led)
                  then (case when v_led[i + 1] ~ '^[,;]' then rtrim(v_led[i + 1]) || ' ' else v_led[i + 1] end)
                  else '' end;
    i := i + 2;
  end loop;
  return v_ut;
end $$;
revoke all on function public.zeus_regel7_ratta_krav_384(text) from public, anon, authenticated, service_role;

-- Alla krav i samma ordning; ett krav som blev tomt tas bort. Null när något krav inte går att rätta säkert.
create function public.zeus_regel7_ratta_384(p text[])
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select case when bool_or(k.ny is null) then null
              else coalesce(array_agg(k.ny order by k.nr) filter (where btrim(k.ny) <> ''), '{}'::text[]) end
    from (select x.nr, zeus_regel7_ratta_krav_384(x.krav) as ny
            from unnest(coalesce(p, '{}'::text[])) with ordinality as x(krav, nr)) k
$$;
revoke all on function public.zeus_regel7_ratta_384(text[]) from public, anon, authenticated, service_role;

-- ================================================================ 3. hanteringen
-- Returnerar vad som gjordes: omplanerad, arende eller null (inget att göra).
create function public.zeus_styrstopp_hantera_384(p_task uuid)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  v_nya text[];
  v_borttagna text[];
  v_skal text;
  v_regel7 boolean;
  v_redan boolean;
  v_orsak text;
begin
  select * into t from agent_tasks where id = p_task;
  if t.id is null or t.status <> 'failed' or coalesce(t.projekt_typ, '') <> 'bygg'
     or position('governance_escalation: [GOVERNANCE_FLAG]' in coalesce(t.error, '')) = 0
     or t.created_at < zeus_styrstopp_fran_384() then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = t.id and status = 'planerad' for update;
  if o.id is null or o.created_at < zeus_styrstopp_fran_384() then
    return null;
  end if;
  -- Flaggan gäller koden, inte ordern: som före 384.
  if t.error !~* '(ORDER\.md|klart[- _]?när|klart_nar)' then
    return null;
  end if;
  v_skal := left(substr(t.error, position('[GOVERNANCE_FLAG]' in t.error)), 500);
  v_regel7 := v_skal ~* 'regel\s*7\M';
  v_nya := zeus_regel7_ratta_384(o.klart_nar);
  select coalesce(array_agg(k), '{}'::text[]) into v_borttagna
    from unnest(o.klart_nar) k where zeus_regel7_traff_384(k);
  v_redan := exists (select 1 from agent_events e
                      where e.event_type = 'byggorder_omplanerad_384' and e.data ->> 'order' = o.id::text);
  v_orsak := case when not v_regel7 then 'stoppet gäller inte regel 7'
                  when cardinality(v_borttagna) = 0 then 'inget krav träffar regel 7'
                  when v_nya is null then 'rättningen är osäker'
                  when cardinality(v_nya) = 0 then 'inga krav blev kvar'
                  when v_nya is not distinct from o.klart_nar then 'rättningen ändrade inget'
                  when v_redan then 'ordern har redan planerats om en gång'
             end;

  if v_orsak is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder
       set klart_nar = v_nya, task_id = null, uppdaterad_at = now(),
           utfall = left('Omplanerad (384): bygget stoppades av byggregel 7 i projektmallen, och krav som kräver '
                         || 'förhandsvisning eller preview togs bort. Ett nytt bygge startar med de rättade '
                         || 'kraven. Stoppets skäl: ' || v_skal, 2000)
     where id = o.id;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'byggorder_omplanerad_384', jsonb_build_object(
      'order', o.id, 'project_id', o.project_id, 'plan_id', o.plan_id, 'del_nr', o.del_nr,
      'skal', v_skal, 'borttagna', to_jsonb(v_borttagna),
      'fore', to_jsonb(o.klart_nar), 'efter', to_jsonb(v_nya)));
    return 'omplanerad';
  end if;

  perform zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'styrstopp', 'signatur', 'styrstopp384:' || o.id,
    'ansvarig', 'claude', 'project_id', o.project_id, 'order_id', o.id, 'task_id', t.id, 'migration', '384',
    'rubrik', left('Del ' || o.del_nr || ' stoppad av en styrregel om orderns krav: ' || o.titel, 200),
    'beskrivning', 'Bygget stoppades av en styrregel som gäller orderns egna krav, och 384 rättade inte kraven själv ('
                   || v_orsak || '). Stoppets skäl: ' || v_skal,
    'nasta_atgard', 'Rätta orderns krav eller planera om delen med stoppets skäl som underlag. Ingen fråga till ägaren.',
    'underlag', jsonb_build_object('klart_nar', to_jsonb(o.klart_nar), 'regel7_trafar', to_jsonb(v_borttagna),
                                   'orsak', v_orsak, 'regel7_stopp', v_regel7, 'redan_omplanerad', v_redan)));
  insert into agent_events (task_id, event_type, data)
  values (t.id, 'byggorder_styrstopp_384', jsonb_build_object('order', o.id, 'fas', 'arende', 'orsak', v_orsak,
                                                              'skal', v_skal));
  return 'arende';
end $$;
revoke all on function public.zeus_styrstopp_hantera_384(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. triggern
create function public.zeus_byggorder_styrstopp_384()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  begin
    perform zeus_styrstopp_hantera_384(new.id);
  exception when others then
    -- Statusen stoppas aldrig; svepet tar stoppet igen inom en timme.
    begin
      insert into agent_events (task_id, event_type, data)
      values (new.id, 'styrstopp384_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'del', 'trigger'));
    exception when others then null;
    end;
  end;
  return null;
end $$;
revoke all on function public.zeus_byggorder_styrstopp_384() from public, anon, authenticated, service_role;

-- Tidpunkten prövas i hanteringen (security definer), inte i WHEN: villkoret körs med den roll som skriver statusen,
-- och molnets roll (service_role) får inte anropa 384:s funktioner.
create trigger zeus_byggorder_styrstopp_384 after update of status on public.agent_tasks
  for each row when (new.status = 'failed' and old.status is distinct from new.status and new.projekt_typ = 'bygg'
                     and new.error like '%governance_escalation: [GOVERNANCE_FLAG]%')
  execute function public.zeus_byggorder_styrstopp_384();

-- ================================================================ 5. svepet
create function public.zeus_styrstopp_svep_384()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_fran timestamptz := zeus_styrstopp_fran_384();
  r record;
  v_n int := 0;
  v_fel text;
begin
  for r in
    select t.id
      from zeus_byggorder o join agent_tasks t on t.id = o.task_id
     where o.status = 'planerad' and t.status = 'failed' and t.projekt_typ = 'bygg'
       and t.created_at >= v_fran and o.created_at >= v_fran
       and t.error like '%governance_escalation: [GOVERNANCE_FLAG]%'
       and not exists (select 1 from agent_events e
                        where e.task_id = t.id and e.event_type in ('byggorder_omplanerad_384', 'byggorder_styrstopp_384'))
     order by t.created_at
  loop
    begin
      if zeus_styrstopp_hantera_384(r.id) is not null then
        v_n := v_n + 1;
      end if;
    exception when others then
      -- Ett eget felskydd per rad, också runt händelsen och ärendet: nästa rad hanteras alltid i samma svep.
      v_fel := left(sqlerrm, 300);
      begin
        insert into agent_events (task_id, event_type, data)
        values (r.id, 'styrstopp384_fel', jsonb_build_object('fel', v_fel, 'del', 'svep'));
      exception when others then null;
      end;
      begin
        perform zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'styrstopp', 'signatur', 'styrstopp384fel:svep', 'ansvarig', 'claude',
          'migration', '384', 'task_id', r.id,
          'rubrik', 'Ett styrstopp kunde inte hanteras (384)',
          'beskrivning', 'Felet: ' || v_fel,
          'nasta_atgard', 'Läs felet i agent_events (styrstopp384_fel) och rätta hanteringen.'));
      exception when others then
        begin
          insert into agent_events (task_id, event_type, data)
          values (r.id, 'styrstopp384_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'del', 'svep_arende'));
        exception when others then null;
        end;
      end;
    end;
  end loop;
  return v_n;
end $$;
revoke all on function public.zeus_styrstopp_svep_384() from public, anon, authenticated, service_role;

-- Markören bär samma tidpunkt som zeus_styrstopp_fran_384().
insert into agent_events (event_type, data, created_at)
values ('migration_384_installerad', jsonb_build_object('migration', '384', 'fran', zeus_styrstopp_fran_384()),
        zeus_styrstopp_fran_384());

do $cron384$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-styrstopp-svep', '29 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_styrstopp_svep_384()$c$);
  end if;
end $cron384$;

-- ================================================================ självtestet
-- Läser bara det installerade schemat och de rena funktionerna. Beteendet prövas i tests/db/styrstopp_384.sql.
create function public.zeus_selftest_styrstopp_384()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Regel 7', zeus_regel7_traff_384('npm test går igenom i CI och förhandsvisningen visar rutan överst')
           and zeus_regel7_traff_384('Vercel Preview är grön')
           and not zeus_regel7_traff_384('npm test går igenom i CI'),
         'Förhandsvisning, preview och Vercel Preview känns igen; npm test gör det inte'
  union all
  select 'Filnamn', not zeus_regel7_traff_384('vercel.json har rätt rubriker')
           and not zeus_regel7_traff_384('@vercel/analytics är installerad')
           and not zeus_regel7_traff_384('src/preview.js exporterar visa()'),
         'Filnamn och paket är inga krav på förhandsvisning'
  union all
  select 'Rättning', zeus_regel7_ratta_384(array['A finns', 'npm test går igenom i CI och förhandsvisningen visar rutan överst',
                                                 'Vercel Preview är grön'])
                     = array['A finns', 'npm test går igenom i CI']
           and zeus_regel7_ratta_krav_384('extremer ger {timme,ore} för dagen, och förhandsvisningen visar rutan')
               = 'extremer ger {timme,ore} för dagen',
         'Ledet med förhandsvisning tas bort, klamrar delas inte, ett krav utan kvar led tas bort, resten är oförändrat'
  union all
  select 'Osäker', zeus_regel7_ratta_384(array['När förhandsvisningen laddas visar rutan dagens pris och klockslag']) is null,
         'En osäker rättning ger null (ärende), inte ett förstört krav'
  union all
  select 'Trigger', exists (
    select 1 from pg_trigger t
     where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_byggorder_styrstopp_384'
       and t.tgenabled = 'O' and t.tgfoid = to_regprocedure('public.zeus_byggorder_styrstopp_384()')),
         'Misslyckade byggorderuppdrag går genom 384:s hantering'
  union all
  select 'Ordning', 'zeus_byggorder_folj_uppdrag' < 'zeus_byggorder_styrstopp_384'
           and exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass
                          and t.tgname = 'zeus_byggorder_folj_uppdrag'),
         'Hanteringen går efter zeus_byggorder_folj_uppdrag'
  union all
  select 'Tidpunkt', zeus_styrstopp_fran_384() <= clock_timestamp()
           and exists (select 1 from agent_events e where e.event_type = 'migration_384_installerad'
                          and e.created_at = zeus_styrstopp_fran_384()),
         'Uppdrag och ordrar från före installationen rörs inte'
  union all
  select 'Rättigheter', not exists (
    select 1 from unnest(array['zeus_regel7_traff_384(text)', 'zeus_regel7_led_384(text)',
                               'zeus_regel7_ratta_krav_384(text)', 'zeus_regel7_ratta_384(text[])',
                               'zeus_styrstopp_fran_384()', 'zeus_styrstopp_hantera_384(uuid)',
                               'zeus_byggorder_styrstopp_384()', 'zeus_styrstopp_svep_384()']) f
     cross join unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r, to_regprocedure('public.' || f), 'execute')),
         'Inga API-roller kan anropa 384:s funktioner'
$$;
revoke all on function public.zeus_selftest_styrstopp_384() from public, anon, authenticated, service_role;
