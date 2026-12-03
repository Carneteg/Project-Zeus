-- 386: en nekad baslinjeanalys görs om med nejets skäl som underlag i stället för att bli stående.
-- Tobias 2026-12-01 (frågeformulär, ordagrant i docs/zeus/AGARBESLUT.md): "Rätta Zeus, kör om G0 (Recommended)" och
-- därefter "kör alla tre förslagen". Ramar ur tidigare beslut: 2026-11-27 07:15 om korten "Baslinjerapport saknas":
-- "Zeus skall hantera dessa"; 2026-11-30: "Det får inte bli en ägarfråga." och "Ett stopp av det slaget ska alltid ge
-- ett nästa steg inom en timme, så att ordern aldrig står still." (384:s huvud är mönstret).
--
-- Läget i drift (läst med SELECT 2026-12-01): Lokal pantinsamling (88e3febe) och Claude-BugHunter (16b0d428) har fem
-- nekade baslinjeanalyser (24/11–27/11), alla med samma skäl: 'zeus_spärr: citatet "…" står inte i ide/efterfragan'.
-- Pantinsamlingens citat i svaret 441d2921 ("Betalningsvilja hos sponsorer och företag är inte belagd.") står ordagrant
-- i utdraget (strpos 372 i omgång 1 och 2). Nejet kommer från att 352:s zeus_pastaende_kontroll inte godtar utdraget
-- ide/efterfragan som källa för nuläget; BugHunters tre svar markerade dessutom påståendet som omvärld ("Det är
-- omvärldsunderlag, inte Zeus eget bygge"). Efter nejet händer inget: 352:s svep
-- begär en analys bara för en omgång utan uppdrag, och zeus_baslinjehinder_fraga_270 ger ägarfrågan "Baslinjerapport
-- saknas", eller efter ett tidigare ja ett ärende hos codex (337) utan nytt försök. Projekten har 0 analyser.
--
-- 386 gör, utan nya tabeller eller rättigheter:
--   0. zeus_baslinje_omforsok_fran_386(): installationens tidpunkt (klockans tid), inbyggd i funktionen en gång.
--      Analysuppdrag som skapades före den rörs aldrig av 386, varken av triggern, svepet eller ändringen i 270.
--   1. Citatkontrollen (zeus_pastaende_kontroll, 352:s källa, textersättning med md5 före och efter): ett påstående i
--      nuläget (fält nulage.*) får beläggas med utdraget ide/efterfragan. Citatet prövas ordagrant som förut, och
--      utdraget skrivs bara av databasen (352: molnets zeus_projekt_underlag_fil nekar källan ide), så ett påhittat
--      citat eller en påhittad källa nekas som förut. Syftet (primart_syfte) beläggs fortfarande inte ur efterfrågan,
--      och ägarens avsikt (265) beläggs som förut bara med ägarens egna filer.
--      Claudes tolkning (AGARBESLUT.md): det minsta säkra av de två vägarna. Att släppa citatkravet för nuläget skulle
--      låta påståenden utan belägg nå rapporten; att godta efterfrågan för nuläget behåller kravet på ordagrant citat ur
--      det ägaren godkände med idén. Rapporten avgör inget om efterfrågebevis (Tobias 2026-11-24: "det är jag som avgör
--      det och inte zeus"): den visar citatet och källan, och ägaren svarar Proceed eller Adjust.
--      352:s självtest (zeus_selftest_underlag_ide_352) får samma ändring i del 1 (pastaende_kontrolls nya md5) och
--      del 3 (nuläget ur efterfrågan godtas ordagrant, ett påhittat citat ur efterfrågan nekas, syftet nekas som förut).
--   2. zeus_baslinje_omforsok_hantera_386(uuid): för ett analysuppdrag ([TEXTLÄGE] [PROJEKTANALYS ...]) som skapats
--      efter installationen och avslutats utan sparad rapport (completed med projektanalys_nekad, eller failed), som är
--      projektets senaste analysuppdrag, och vars projekt är aktivt, inte pausat och inte har en godkänd baslinje:
--        a. Färre än tre försök i omgången (originalet och högst två omförsök, räknat efter senaste sparade rapport):
--           zeus_projektanalys_begar(projektet, null) beställer ett nytt försök. För den korta mallen (kort_v1) lägger
--           begar själv in nejets skäl ("FÖRRA KORTA FÖRSÖKET NEKADES: ...") ur händelsen projektanalys_nekad för samma
--           omgång och mall. Händelsen baslinje_omforsok_386 bär skälet, försöket och det nya uppdraget. Ligger
--           originalet (failed) i ägarens felkö avfärdar Zeus det där (i_felko av och händelsen felko_avfarda med
--           aktören zeus, som 042:s avfärda men med statusen failed kvar), så att Kör igen inte ger en andra analys
--           och kortet inte blir en ägarfråga.
--        b. Annars, eller när inget nytt försök kunde beställas fast inget annat analysuppdrag väntar och nödstoppet inte
--           gäller: ett ärende hos claude (klass arbete, kalla baslinje_omforsok, signatur baslinje386:<projekt>:<omgång>)
--           med skälet och nästa åtgärd. Ett ärende med ansvarig claude och klass arbete är ingen ägarfråga (253).
--      Skälet tas ur händelsen projektanalys_nekad genom 319:s vitlista (zeus_projektanalys_nekad_orsak_319, som 337);
--      modellens text kopieras aldrig. Under nödstoppet beställs inget och inget ärende öppnas; svepet tar det sedan.
--   3. Triggern zeus_projektanalys_ur_uppdrag_z386 (AFTER UPDATE OF status på agent_tasks, efter
--      zeus_projektanalys_ur_uppdrag, _z318 och _z319 i namnordning, så att nejet redan är loggat) kör hanteringen när
--      ett analysuppdrag blir completed eller failed. Ett fel stoppar aldrig statusen: det loggas som
--      baslinje386_fel och svepet tar det igen. Ett uppdrag som skapades i samma transaktion som svaret (bara
--      självtestens fixturer, som rullas tillbaka; workern svarar alltid i en senare transaktion) lämnas åt svepet,
--      så att andra självtester inte får ett omförsök mitt i sin fixtur.
--   4. zeus_baslinje_omforsok_svep_386() varje timme (minut 53): samma hantering för uppdrag som triggern inte
--      hanterade, bara för uppdrag skapade efter installationen. Varje rad har ett eget felskydd, också runt ärendet.
--      Svepet väljer först varje projekts senaste analysuppdrag och filtrerar sedan, så att projekt utan något att
--      göra inte ger några anrop. Svepet stänger också (lost) ett öppet 386-ärende när projektet har fått en sparad
--      rapport efter ärendet.
--      Ett nej ger alltså ett nästa steg (nytt försök eller ärende) direkt, och senast inom en timme.
--   5. zeus_baslinjehinder_fraga_270 (textersättning med md5 före och efter): när projektets senaste analysuppdrag
--      hanteras av 386 (zeus_baslinje_omforsok_galler_386) ställs ingen fråga "Baslinjerapport saknas" och inget
--      337-ärende hos codex öppnas; 386 äger nästa steg. Allt annat i 270 är oförändrat, också för historiska uppdrag.
--   6. Installationen skriver inte i något uppdrag, ärende, ägarbeslut eller någon analys; den lägger bara markören
--      migration_386_installerad med samma tidpunkt. Pantinsamlingens och BugHunters nekade uppdrag skapades före
--      installationen och rörs inte (prövas i tests/db/baslinje_386.sql). Deras öppna 337-ärende står kvar hos codex.
-- Inte ändrat: mandat, budget, nycklar, nödstopp, promptmallen, zeus_projektanalys_begar, zeus_projektanalys_ur_uppdrag,
-- 337:s ärenden och tabell, molnet och workern (ett omförsök är ett vanligt analysuppdrag).
-- Kräver: 253 (zeus_arende_oppna), 270/337/354 (zeus_baslinjehinder_fraga_270), 319 och 332 (begar med kort_v1) och 352
-- i drift. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Ersätter (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning, samma som driftens med SELECT 2026-12-01):
--   zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)  8f2bb4a62454a6f0a43f7fe7135b641f -> a15fff97f91a08d7501bb62825a52e7b
--   zeus_baslinjehinder_fraga_270(uuid)                       7c77b5c0680c3725a2735b53fa2b69ca -> f21d8f7ae820d523e97e86fbf93e584b
--   zeus_selftest_underlag_ide_352()                          1443d3ed3f2be29b27e20d5b2d407af3 -> 0ccccd0b46b71fa4e02384fb3b5d4248
-- Återställning: supabase/rollback/386_baslinje_omforsok.sql. Prov: tests/db/baslinje_386.sh (.sql) och
-- tests/test_migration_386.py. Självtest: select * from zeus_selftest_baslinje_omforsok_386();

-- ================================================================ kontroll överst, innan något ändras
do $kontroll386$
declare
  r record;
begin
  if to_regprocedure('public.zeus_baslinje_omforsok_fran_386()') is not null
     or to_regprocedure('public.zeus_baslinje_omforsok_hantera_386(uuid)') is not null then
    raise exception '386: redan installerad';
  end if;
  for r in select * from (values
      ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', '8f2bb4a62454a6f0a43f7fe7135b641f', true),
      ('public.zeus_baslinjehinder_fraga_270(uuid)', '7c77b5c0680c3725a2735b53fa2b69ca', true),
      ('public.zeus_selftest_underlag_ide_352()', '1443d3ed3f2be29b27e20d5b2d407af3', false),
      ('public.zeus_projektanalys_begar(uuid,text)', 'd360b53e79e2b794b5f3118e0656a28c', true),
      ('public.zeus_projektanalys_ur_uppdrag()', '99f97a19f6dc73cd2ae764fb12fba585', true),
      ('public.zeus_arende_oppna(jsonb)', 'edc154d151da430068e777f26ea865f9', true)) x(fn, fore, secdef) loop
    if to_regprocedure(r.fn) is null
       or md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception '386: oväntad källa för % före installation; ingenting ändrat', r.fn;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                     and p.prosecdef = r.secdef and p.proconfig = array['search_path=public']) then
      raise exception '386: oväntad ägare, ACL, security eller search_path för %; ingenting ändrat', r.fn;
    end if;
  end loop;
  if to_regprocedure('public.zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)') is null
     or to_regprocedure('public.zeus_projekt_pausar(uuid)') is null
     or to_regprocedure('public.zeus_projekt_baslinje_godkand(uuid)') is null then
    raise exception '386: kräver 319:s orsaksvitlista, zeus_projekt_pausar och zeus_projekt_baslinje_godkand';
  end if;
end
$kontroll386$;

-- ================================================================ 0. installationens tidpunkt
do $fran386$
begin
  execute format($f$create function public.zeus_baslinje_omforsok_fran_386()
    returns timestamptz language sql immutable set search_path = public, pg_temp
    as $b$ select %L::timestamptz $b$$f$, clock_timestamp());
end
$fran386$;
revoke all on function public.zeus_baslinje_omforsok_fran_386() from public, anon, authenticated, service_role;

-- ================================================================ 1. citatkontrollen: nuläget får beläggas ur efterfrågan
do $citat386$
declare
  fn constant regprocedure := 'public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)'::regprocedure;
  fore text := pg_get_functiondef(fn);
  efter text;
begin
  efter := replace(replace(fore,
    $o$    -- 352: den godkända idéns kort (ide/kort) är projektets eget material, som repo och agarfil; efterfrågan inte.
$o$,
    $n$    -- 352: den godkända idéns kort (ide/kort) är projektets eget material, som repo och agarfil; efterfrågan inte.
    -- 386: nuläget (inte syftet) får också beläggas ordagrant ur ide/efterfragan, som bara databasen skriver.
$n$),
    $o$                      and (u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))
$o$,
    $n$                      and (u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort')
                           or (u.kalla = 'ide' and u.sokvag = 'ide/efterfragan' and p_falt like 'nulage.%')
                           or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))
$n$);
  if md5(efter) is distinct from 'a15fff97f91a08d7501bb62825a52e7b' then
    raise exception '386: oväntad zeus_pastaende_kontroll efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end
$citat386$;

-- 352:s självtest: del 1 känner den nya källan, del 3 prövar den nya regeln.
do $sjalvtest352$
declare
  fn constant regprocedure := 'public.zeus_selftest_underlag_ide_352()'::regprocedure;
  fore text := pg_get_functiondef(fn);
  efter text;
begin
  efter := fore;
  efter := replace(efter, $o$'8f2bb4a62454a6f0a43f7fe7135b641f'$o$, $n$'a15fff97f91a08d7501bb62825a52e7b'$n$);
  efter := replace(efter,
    $o$'3. citaten: nuläget och syftet beläggs ur ide/kort, inte ur ide/efterfragan; ett påhittat citat nekas',$o$,
    $n$'3. citaten: nuläget och syftet beläggs ur ide/kort; nuläget också ordagrant ur ide/efterfragan (386), syftet inte; ett påhittat citat nekas',$n$);
  efter := replace(efter,
    $o$      -- Efterfrågan (webbcitat ur idéns research) belägger inte nuläget eller syftet, men får beläggas för annat.
      foreach fn in array array['nulage.finns', 'primart_syfte'] loop
$o$,
    $n$      -- Efterfrågan (webbcitat ur idéns research) belägger inte syftet, men nuläget ordagrant (386) och annat.
      if m[3] is null and zeus_pastaende_kontroll(pi, 1, 'nulage.finns', jsonb_build_object('text', 'Omvärlden: en förebild har många stjärnor.',
           'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat', 'Appen har redan tiotusen stjärnor på GitHub'))), true) <> 1 then
        m[3] := 'ett ordagrant citat ur efterfrågan belade inte nuläget (386)';
      end if;
      begin
        perform zeus_pastaende_kontroll(pi, 1, 'nulage.finns', jsonb_build_object('text', 'Ett påhittat påstående.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat', 'Appen har redan tiotusen betalande kunder i Sverige'))), true);
        m[3] := coalesce(m[3], 'ett påhittat citat ur efterfrågan godtogs för nuläget');
      exception when others then
        if sqlerrm not like 'zeus_spärr: citatet "Appen har redan tiotusen betalande%" står inte i ide/efterfragan' then
          m[3] := coalesce(m[3], 'det påhittade citatet ur efterfrågan nekades av annat skäl: ' || sqlerrm);
        end if;
      end;
      foreach fn in array array['primart_syfte'] loop
$n$);
  if md5(efter) is distinct from '0ccccd0b46b71fa4e02384fb3b5d4248' then
    raise exception '386: oväntat zeus_selftest_underlag_ide_352 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end
$sjalvtest352$;

-- ================================================================ 2. vilka uppdrag 386 äger
-- Projektets senaste analysuppdrag, när det skapats efter installationen och avslutats utan sparad rapport: nekat
-- (completed med projektanalys_nekad) eller failed. Samma urval som hanteringen nedan.
create function public.zeus_baslinje_omforsok_galler_386(p uuid)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((
    select t.created_at >= zeus_baslinje_omforsok_fran_386() and t.status in ('completed', 'failed')
           and (t.status = 'failed'
                or exists (select 1 from agent_events e where e.task_id = t.id and e.event_type = 'projektanalys_nekad'))
           and not exists (select 1 from zeus_projektanalys a
                            where a.project_id = p and (a.task_id = t.id or a.skapad_at >= t.created_at))
      from agent_tasks t
     where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
     order by t.created_at desc, t.id desc limit 1), false)
$$;
revoke all on function public.zeus_baslinje_omforsok_galler_386(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 2. hanteringen
-- Returnerar vad som gjordes: omforsok, arende eller null (inget att göra nu).
create function public.zeus_baslinje_omforsok_hantera_386(p_task uuid)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  e agent_events;
  bp board_projects;
  p uuid;
  v_omg int;
  v_omg_nu int;
  v_sista timestamptz;
  v_forsok int;
  v_skal text;
  v_ny uuid;
  v_orsak text;
  max_forsok constant int := 3;  -- originalet och högst två omförsök
begin
  select * into t from agent_tasks where id = p_task;
  if t.id is null or t.created_at < zeus_baslinje_omforsok_fran_386() or t.status not in ('completed', 'failed') then
    return null;
  end if;
  p := substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]')::uuid;
  v_omg := substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS [0-9a-f-]{36}\] omgång ([0-9]+)')::int;
  if p is null then
    return null;
  end if;
  select * into bp from board_projects where id = p for update;
  if bp.id is null or bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(p)
     or zeus_projekt_baslinje_godkand(p) then
    return null;
  end if;
  -- Bara projektets senaste analysuppdrag, och bara utan sparad rapport (ur uppdraget eller senare).
  if exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
               and (x.created_at, x.id) > (t.created_at, t.id))
     or exists (select 1 from zeus_projektanalys a where a.project_id = p and (a.task_id = t.id or a.skapad_at >= t.created_at)) then
    return null;
  end if;
  select * into e from agent_events where task_id = t.id and event_type = 'projektanalys_nekad'
   order by created_at desc, id desc limit 1;
  if t.status = 'completed' and e.id is null then
    return null;  -- avslutat utan nej och utan rapport: inte ett nej (270 som förut)
  end if;
  -- Redan hanterat (trigger och svep): samma uppdrag ger aldrig två nästa steg.
  if exists (select 1 from agent_events x where x.task_id = t.id
               and x.event_type in ('baslinje_omforsok_386', 'baslinje_omforsok_386_arende')) then
    return null;
  end if;
  v_skal := case when e.id is not null then
              coalesce(nullif(left(zeus_projektanalys_nekad_orsak_319(p, coalesce(v_omg, 0),
                  case when e.data ->> 'kod' ~ '^[A-Z0-9]{5}$' then e.data ->> 'kod' else 'P0001' end, e.data ->> 'orsak'), 500), ''),
                'Analysen nekades med okänd orsak.')
            else 'Analysuppdraget misslyckades utan sparad rapport.' end;
  v_omg_nu := (select omgang from zeus_projekt_underlag_ko where project_id = p);
  select max(a.skapad_at) into v_sista from zeus_projektanalys a where a.project_id = p;
  select count(*) into v_forsok from agent_tasks x
   where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång ' || coalesce(v_omg_nu, -1) || ' %'
     and x.created_at >= greatest(zeus_baslinje_omforsok_fran_386(), coalesce(v_sista, '-infinity'::timestamptz));

  if v_forsok < max_forsok then
    if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
      return null;  -- nödstoppet: inget nytt försök och inget ärende; svepet tar det sedan
    end if;
    v_ny := zeus_projektanalys_begar(p, null);
    if v_ny is not null then
      insert into agent_events (task_id, event_type, data)
      values (t.id, 'baslinje_omforsok_386', jsonb_build_object(
        'project_id', p, 'omgang', v_omg_nu, 'forsok', v_forsok + 1, 'max_forsok', max_forsok,
        'fran_uppdrag', t.id, 'nytt_uppdrag', v_ny, 'skal', v_skal));
      -- Granskningen av 4ebe2947: ett misslyckat original ligger annars kvar i ägarens felkö, där Kör igen ger en
      -- andra analys och kortet blir en ägarfråga. Zeus avfärdar det som 042:s avfärda (i_felko av, händelsen
      -- felko_avfarda), men statusen står kvar som failed: uppdraget är historik, och omförsöket är nästa steg.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set i_felko = false,
             felko_orsak = left(coalesce(felko_orsak || ' ', '') || 'Avfärdad av Zeus (386): ett nytt försök är beställt ('
                                || v_ny || ').', 2000)
       where id = t.id and i_felko and status = 'failed';
      if found then
        insert into agent_events (task_id, event_type, data)
        values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'migration', '386', 'nytt_uppdrag', v_ny));
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      return 'omforsok';
    end if;
    if exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
                 and x.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      return null;  -- ett annat analysuppdrag väntar redan
    end if;
    v_orsak := 'ett nytt försök kunde inte beställas';
  else
    v_orsak := 'försöken är slut (' || v_forsok || ' av ' || max_forsok || ')';
  end if;

  perform zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'baslinje_omforsok', 'signatur', 'baslinje386:' || p || ':' || coalesce(v_omg_nu, 0),
    'ansvarig', 'claude', 'project_id', p, 'task_id', t.id, 'migration', '386',
    'rubrik', left('Baslinjeanalysen nekades igen: ' || bp.name, 200),
    'beskrivning', 'Baslinjeanalysen för projektet avslutades utan sparad rapport, och 386 beställde inget nytt försök ('
                   || v_orsak || '). Senaste skäl: ' || v_skal,
    'nasta_atgard', 'Rätta orsaken (mallen, kontrollen eller underlaget) och beställ en ny baslinje. Ingen fråga till ägaren.',
    'underlag', jsonb_build_object('omgang', v_omg_nu, 'forsok', v_forsok, 'max_forsok', max_forsok, 'orsak', v_orsak,
                                   'skal', v_skal, 'status', t.status)));
  insert into agent_events (task_id, event_type, data)
  values (t.id, 'baslinje_omforsok_386_arende', jsonb_build_object('project_id', p, 'omgang', v_omg_nu,
                                                                   'forsok', v_forsok, 'orsak', v_orsak, 'skal', v_skal));
  return 'arende';
end $$;
revoke all on function public.zeus_baslinje_omforsok_hantera_386(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. triggern
create function public.zeus_projektanalys_omforsok_386()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  -- Ett uppdrag som skapades i samma transaktion (ett självtests fixtur som rullas tillbaka) är ingen körning av
  -- workern, som alltid svarar i en senare transaktion än begar lade uppdraget: triggern lämnar det åt svepet.
  if new.created_at >= now() then
    return null;
  end if;
  begin
    perform zeus_baslinje_omforsok_hantera_386(new.id);
  exception when others then
    -- Statusen stoppas aldrig; svepet tar nejet igen inom en timme.
    begin
      insert into agent_events (task_id, event_type, data)
      values (new.id, 'baslinje386_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'del', 'trigger'));
    exception when others then null;
    end;
  end;
  return null;
end $$;
revoke all on function public.zeus_projektanalys_omforsok_386() from public, anon, authenticated, service_role;

-- Tidpunkten prövas i hanteringen (security definer), inte i WHEN: villkoret körs med den roll som skriver statusen.
create trigger zeus_projektanalys_ur_uppdrag_z386 after update of status on public.agent_tasks
  for each row when (new.status in ('completed', 'failed') and old.status is distinct from new.status
                     and new.goal like '[TEXTLÄGE] [PROJEKTANALYS %')
  execute function public.zeus_projektanalys_omforsok_386();

-- ================================================================ 4. svepet
create function public.zeus_baslinje_omforsok_svep_386()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_fran timestamptz := zeus_baslinje_omforsok_fran_386();
  r record;
  v_n int := 0;
  v_fel text;
begin
  -- Ett ärende vars projekt har fått en sparad rapport efter ärendet är löst.
  update zeus_arende z set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
         utfall = 'En baslinjerapport har sparats.'
   where z.kalla = 'baslinje_omforsok' and z.migration = '386' and z.status in ('oppen', 'pagar')
     and exists (select 1 from zeus_projektanalys a where a.project_id = z.project_id and a.skapad_at >= z.skapad_at);
  -- Först projektets senaste analysuppdrag efter installationen, sedan urvalet (granskningen av 4ebe2947, Gemini):
  -- ett projekt vars senaste uppdrag väntar, har en rapport eller redan är hanterat ger inget anrop.
  for r in
    select l.id
      from (select distinct on (substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]')) t.id, t.status
              from agent_tasks t
             where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and t.created_at >= v_fran
             order by substring(t.goal from '^\[TEXTLÄGE\] \[PROJEKTANALYS ([0-9a-f-]{36})\]'), t.created_at desc, t.id desc) l
     where l.status in ('completed', 'failed')
       and (l.status = 'failed'
            or exists (select 1 from agent_events e where e.task_id = l.id and e.event_type = 'projektanalys_nekad'))
       and not exists (select 1 from zeus_projektanalys a where a.task_id = l.id)
       and not exists (select 1 from agent_events e
                        where e.task_id = l.id and e.event_type in ('baslinje_omforsok_386', 'baslinje_omforsok_386_arende'))
  loop
    begin
      if zeus_baslinje_omforsok_hantera_386(r.id) is not null then
        v_n := v_n + 1;
      end if;
    exception when others then
      -- Ett eget felskydd per rad, också runt händelsen och ärendet: nästa rad hanteras alltid i samma svep.
      v_fel := left(sqlerrm, 300);
      begin
        insert into agent_events (task_id, event_type, data)
        values (r.id, 'baslinje386_fel', jsonb_build_object('fel', v_fel, 'del', 'svep'));
      exception when others then null;
      end;
      begin
        perform zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'baslinje_omforsok', 'signatur', 'baslinje386fel:svep', 'ansvarig', 'claude',
          'migration', '386', 'task_id', r.id,
          'rubrik', 'En nekad baslinjeanalys kunde inte hanteras (386)',
          'beskrivning', 'Felet: ' || v_fel,
          'nasta_atgard', 'Läs felet i agent_events (baslinje386_fel) och rätta hanteringen.'));
      exception when others then
        begin
          insert into agent_events (task_id, event_type, data)
          values (r.id, 'baslinje386_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'del', 'svep_arende'));
        exception when others then null;
        end;
      end;
    end;
  end loop;
  return v_n;
end $$;
revoke all on function public.zeus_baslinje_omforsok_svep_386() from public, anon, authenticated, service_role;

-- ================================================================ 5. 270 lämnar 386:s uppdrag åt 386
do $fraga386$
declare
  fn constant regprocedure := 'public.zeus_baslinjehinder_fraga_270(uuid)'::regprocedure;
  fore text := pg_get_functiondef(fn);
  efter text;
begin
  efter := replace(fore,
    $o$  if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;
$o$,
    $n$  -- 386: ett nej efter 386:s installation får ett nytt försök eller ett ärende hos claude, ingen ägarfråga.
  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;
  if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;
$n$);
  if md5(efter) is distinct from 'f21d8f7ae820d523e97e86fbf93e584b' then
    raise exception '386: oväntad zeus_baslinjehinder_fraga_270 efter ändring (md5 %)', md5(efter);
  end if;
  execute efter;
end
$fraga386$;

-- Markören bär samma tidpunkt som zeus_baslinje_omforsok_fran_386().
insert into agent_events (event_type, data, created_at)
values ('migration_386_installerad', jsonb_build_object('migration', '386', 'fran', zeus_baslinje_omforsok_fran_386()),
        zeus_baslinje_omforsok_fran_386());

do $cron386$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-baslinje-omforsok', '53 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_baslinje_omforsok_svep_386()$c$);
  end if;
end $cron386$;

-- ================================================================ självtestet
-- Läser bara det installerade schemat. Beteendet prövas i tests/db/baslinje_386.sql.
create function public.zeus_selftest_baslinje_omforsok_386()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Källor', (select md5(pg_get_functiondef(to_regprocedure('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)'))))
                     = 'a15fff97f91a08d7501bb62825a52e7b'
           and (select md5(pg_get_functiondef(to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)'))))
                     = 'f21d8f7ae820d523e97e86fbf93e584b'
           and (select md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_underlag_ide_352()'))))
                     = '0ccccd0b46b71fa4e02384fb3b5d4248',
         'Citatkontrollen, 270:s fråga och 352:s självtest har 386:s källa'
  union all
  select 'Citat', strpos(pg_get_functiondef(to_regprocedure('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)')),
                         $q$(u.kalla = 'ide' and u.sokvag = 'ide/efterfragan' and p_falt like 'nulage.%')$q$) > 0
           and strpos(pg_get_functiondef(to_regprocedure('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)')),
                      'strpos(zeus_citat_norm(u.text), c) > 0') > 0,
         'Nuläget får beläggas ur ide/efterfragan, och citatet prövas fortfarande ordagrant'
  union all
  select 'Ingen ägarfråga', strpos(pg_get_functiondef(to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)')),
                                   'if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;')
                            < strpos(pg_get_functiondef(to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)')),
                                     'if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;'),
         '270 frågar inte ägaren och öppnar inget 337-ärende för ett nej som 386 hanterar'
  union all
  select 'Trigger', exists (
    select 1 from pg_trigger t
     where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_projektanalys_ur_uppdrag_z386'
       and t.tgenabled = 'O' and t.tgfoid = to_regprocedure('public.zeus_projektanalys_omforsok_386()')),
         'Avslutade analysuppdrag går genom 386:s hantering'
  union all
  select 'Ordning', 'zeus_projektanalys_ur_uppdrag' < 'zeus_projektanalys_ur_uppdrag_z319'
           and 'zeus_projektanalys_ur_uppdrag_z319' < 'zeus_projektanalys_ur_uppdrag_z386'
           and exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass
                          and t.tgname = 'zeus_projektanalys_ur_uppdrag'),
         'Hanteringen går efter att nejet loggats (zeus_projektanalys_ur_uppdrag, _z318, _z319)'
  union all
  select 'Tidpunkt', zeus_baslinje_omforsok_fran_386() <= clock_timestamp()
           and exists (select 1 from agent_events e where e.event_type = 'migration_386_installerad'
                          and e.created_at = zeus_baslinje_omforsok_fran_386()),
         'Analysuppdrag från före installationen rörs inte'
  union all
  select 'Rättigheter', not exists (
    select 1 from unnest(array['zeus_baslinje_omforsok_fran_386()', 'zeus_baslinje_omforsok_galler_386(uuid)',
                               'zeus_baslinje_omforsok_hantera_386(uuid)', 'zeus_projektanalys_omforsok_386()',
                               'zeus_baslinje_omforsok_svep_386()', 'zeus_selftest_baslinje_omforsok_386()',
                               'zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)',
                               'zeus_baslinjehinder_fraga_270(uuid)', 'zeus_selftest_underlag_ide_352()']) f
     cross join unnest(array['anon', 'authenticated', 'service_role']) r
     where has_function_privilege(r, to_regprocedure('public.' || f), 'execute')),
         'Inga API-roller kan anropa 386:s eller de ändrade funktionerna'
$$;
revoke all on function public.zeus_selftest_baslinje_omforsok_386() from public, anon, authenticated, service_role;
