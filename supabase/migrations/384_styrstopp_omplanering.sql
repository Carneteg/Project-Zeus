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
--   1. zeus_regel7_traff_384(text): sant när en text kräver förhandsvisning, preview eller Vercel (samma ord som
--      planregler.py, som planverifieringen i workern använder).
--   2. zeus_regel7_ratta_384(text[]): delar varje krav i led (komma, semikolon, "och", "samt") och tar bort de led som
--      träffar regeln. Ett krav utan kvarvarande led tas bort. Övriga krav är oförändrade och i samma ordning.
--   3. zeus_styrstopp_hantera_384(uuid): för ett byggorderuppdrag som misslyckats med "governance_escalation:
--      [GOVERNANCE_FLAG]" och vars flagga gäller ordern (ORDER.md eller klart-när) och vars order står planerad med
--      just det uppdraget:
--        a. Träffar orderns krav regel 7 och har ordern inte redan planerats om av 384: delen planeras om. Kraven
--           rättas med zeus_regel7_ratta_384, task_id nollställs och utfallet säger vad som togs bort och varför.
--           Händelsen byggorder_omplanerad_384 bär stoppets skäl, de borttagna och de nya kraven. Nästa minuts svep
--           (zeus_moln_svep -> zeus_moln_nasta_bygge -> zeus_byggorder_uppdrag) skapar ett nytt uppdrag med de rättade
--           kraven och begär ett nytt bygge. Ingen fråga, ingen människa.
--        b. Annars (flaggan gäller ordern men ingen regel 7-träff, kraven blev tomma, eller ordern har redan planerats om
--           en gång): ett ärende hos claude (klass arbete, kalla styrstopp, signatur styrstopp384:<order>), med
--           stoppets skäl och nästa åtgärd. Ett ärende med ansvarig claude och klass arbete är ingen ägarfråga (253).
--      Gäller flaggan koden och inte ordern görs ingenting (som före 384).
--   4. Triggern zeus_byggorder_styrstopp_384 (AFTER UPDATE OF status på agent_tasks, efter zeus_byggorder_folj_uppdrag
--      i namnordning) kör hanteringen när uppdraget blir failed. Ett fel i hanteringen stoppar aldrig statusen: det
--      loggas som styrstopp384_fel och svepet tar det igen.
--   5. zeus_styrstopp_svep_384() varje timme (minut 29): samma hantering för stopp som triggern inte hanterade, men
--      bara för uppdrag som avslutades efter den senaste installationen (markören migration_384_installerad, skriven
--      med klockans tid). Ett stopp ger alltså ett nästa steg (nytt bygge eller ärende) direkt, och senast inom en timme.
--   6. Installationen skriver inte i någon order, något uppdrag eller något ärende; den lägger bara markören. Ett stopp
--      från före installationen (som Elpriskollens d4e291e7) rörs varken av installationen, triggern eller svepet
--      (prövas i tests/db/styrstopp_384.sql med en order i samma läge).
--   Rättningen skriver orderns krav, inte den godkända planen eller dess SHA. Ingen senare kontroll jämför orderns krav
--   med planen: bygget, granskningen och molnet läser orderns klart_nar (zeus_byggorder_mal, zeus_moln_bygge_start,
--   cloud/projektbygge.py), och zeus_byggorder_scope_revision_279 binds till ordern och uppdraget, som är nytt.
-- Inte ändrat: Växeln, molnet, mandat, budget, byggregel 7, planen och dess SHA (rättningen står i ordern och i
-- händelsen), zeus_byggorder_folj_uppdrag, 367/370:s omplanering och 382:s uppdragsvakt. Elpriskollens order d4e291e7
-- och uppdrag 5a3a44cf avslutades före installationen och rörs inte, varken av triggern (ingen ny statusövergång) eller
-- av svepet (markören).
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
     or to_regprocedure('public.zeus_styrstopp_hantera_384(uuid)') is not null then
    raise exception '384: redan installerad';
  end if;
end
$kontroll384$;

-- ================================================================ 1–2. regel 7
create function public.zeus_regel7_traff_384(p text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(p ~* '(förhandsvis|förhandsgransk|\mpreview|\mvercel\M)', false)
$$;
revoke all on function public.zeus_regel7_traff_384(text) from public, anon, authenticated, service_role;

create function public.zeus_regel7_ratta_384(p text[])
returns text[] language sql immutable set search_path = public, pg_temp as $$
  select coalesce(array_agg(k.ny order by k.nr), '{}'::text[])
    from (
      select x.nr,
             case when not zeus_regel7_traff_384(x.krav) then x.krav
                  else (select string_agg(btrim(l.led), ' och ' order by l.i)
                          from unnest(regexp_split_to_array(x.krav, '(?:\s*[,;]\s*|\s+(?:och|samt)\s+)'))
                               with ordinality as l(led, i)
                         where btrim(l.led) <> '' and not zeus_regel7_traff_384(l.led)) end as ny
        from unnest(p) with ordinality as x(krav, nr)
    ) k
   where k.ny is not null and btrim(k.ny) <> ''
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
begin
  select * into t from agent_tasks where id = p_task;
  if t.id is null or t.status <> 'failed' or coalesce(t.projekt_typ, '') <> 'bygg'
     or position('governance_escalation: [GOVERNANCE_FLAG]' in coalesce(t.error, '')) = 0 then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = t.id and status = 'planerad' for update;
  if o.id is null then
    return null;
  end if;
  -- Flaggan gäller koden, inte ordern: som före 384.
  if t.error !~* '(ORDER\.md|klart[- _]?när|klart_nar)' then
    return null;
  end if;
  v_skal := left(substr(t.error, position('[GOVERNANCE_FLAG]' in t.error)), 500);
  v_nya := zeus_regel7_ratta_384(o.klart_nar);
  select coalesce(array_agg(k), '{}'::text[]) into v_borttagna
    from unnest(o.klart_nar) k where zeus_regel7_traff_384(k);

  if cardinality(v_borttagna) > 0 and cardinality(v_nya) > 0 and v_nya is distinct from o.klart_nar
     and not exists (select 1 from agent_events e
                      where e.event_type = 'byggorder_omplanerad_384' and e.data ->> 'order' = o.id::text) then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder
       set klart_nar = v_nya, task_id = null, uppdaterad_at = now(),
           utfall = left('Omplanerad (384): bygget stoppades av byggregel 7 i projektmallen, och krav som kräver '
                         || 'förhandsvisning, preview eller Vercel togs bort. Ett nytt bygge startar med de rättade '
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
    'beskrivning', 'Bygget stoppades av en styrregel som gäller orderns egna krav, och 384 kunde inte rätta '
                   || 'kraven själv. Stoppets skäl: ' || v_skal,
    'nasta_atgard', 'Rätta orderns krav eller planera om delen med stoppets skäl som underlag. Ingen fråga till ägaren.',
    'underlag', jsonb_build_object('klart_nar', to_jsonb(o.klart_nar), 'regel7_trafar', to_jsonb(v_borttagna),
                                   'redan_omplanerad', exists (select 1 from agent_events e
                                     where e.event_type = 'byggorder_omplanerad_384' and e.data ->> 'order' = o.id::text))));
  insert into agent_events (task_id, event_type, data)
  values (t.id, 'byggorder_styrstopp_384', jsonb_build_object('order', o.id, 'fas', 'arende', 'skal', v_skal));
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

create trigger zeus_byggorder_styrstopp_384 after update of status on public.agent_tasks
  for each row when (new.status = 'failed' and old.status is distinct from new.status and new.projekt_typ = 'bygg'
                     and new.error like '%governance_escalation: [GOVERNANCE_FLAG]%')
  execute function public.zeus_byggorder_styrstopp_384();

-- ================================================================ 5. svepet
create function public.zeus_styrstopp_svep_384()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  -- Den senaste installationen: efter en återställning och ny installation gäller inte glappet däremellan.
  v_fran timestamptz := (select max(e.created_at) from agent_events e where e.event_type = 'migration_384_installerad');
  r record;
  v_n int := 0;
begin
  if v_fran is null then
    return 0;
  end if;
  for r in
    select t.id
      from zeus_byggorder o join agent_tasks t on t.id = o.task_id
     where o.status = 'planerad' and t.status = 'failed' and t.projekt_typ = 'bygg'
       and coalesce(t.completed_at, t.created_at) >= v_fran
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
      insert into agent_events (task_id, event_type, data)
      values (r.id, 'styrstopp384_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'del', 'svep'));
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'styrstopp', 'signatur', 'styrstopp384fel:svep', 'ansvarig', 'claude',
        'migration', '384', 'task_id', r.id,
        'rubrik', 'Ett styrstopp kunde inte hanteras (384)',
        'beskrivning', 'Felet: ' || left(sqlerrm, 300),
        'nasta_atgard', 'Läs felet i agent_events (styrstopp384_fel) och rätta hanteringen.'));
    end;
  end loop;
  return v_n;
end $$;
revoke all on function public.zeus_styrstopp_svep_384() from public, anon, authenticated, service_role;

-- Klockans tid, inte transaktionens: ett stopp som skrevs före installationen har alltid en tidigare tid.
insert into agent_events (event_type, data, created_at)
values ('migration_384_installerad', jsonb_build_object('migration', '384'), clock_timestamp());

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
         'Förhandsvisning, preview och Vercel känns igen; npm test gör det inte'
  union all
  select 'Rättning', zeus_regel7_ratta_384(array['A finns', 'npm test går igenom i CI och förhandsvisningen visar rutan överst',
                                                 'Vercel Preview är grön'])
                     = array['A finns', 'npm test går igenom i CI'],
         'Ledet med förhandsvisning tas bort, ett krav utan kvar led tas bort, resten är oförändrat'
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
  select 'Markör', exists (select 1 from agent_events e where e.event_type = 'migration_384_installerad'),
         'Svepet rör bara stopp efter installationen'
  union all
  select 'Rättigheter', not exists (
    select 1 from unnest(array['zeus_regel7_traff_384(text)', 'zeus_regel7_ratta_384(text[])',
                               'zeus_styrstopp_hantera_384(uuid)', 'zeus_byggorder_styrstopp_384()',
                               'zeus_styrstopp_svep_384()']) f
     cross join unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r, to_regprocedure('public.' || f), 'execute')),
         'Inga API-roller kan anropa 384:s funktioner'
$$;
revoke all on function public.zeus_selftest_styrstopp_384() from public, anon, authenticated, service_role;
