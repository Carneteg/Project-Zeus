-- 434: Zeus avgör själv varför ett projekt står still (Tobias 2026-12-08 16:13 svensk tid: "Godkänner 1-4", punkt 2,
-- självdiagnos vid stillestånd, och punkt 4, mätning av Claude-ingrepp med en veckosiffra och målet noll).
--
-- Läget i drift (läst med SELECT 2026-12-08 16:15–16:40 UTC, inget skrivet):
--   Alla tre anslutna projekt (zeus_projektledare_arbete_390) stod still. Vatten i vantar_slutbevis sedan 06:04 UTC
--   (orderkvittoarende_aktivt, ärendet 24045553 hos codex, orört), Elpriskollen i vantar_slutbevis sedan 05:39 UTC
--   (slutverifieringsarende_aktivt, ärendet d5de11ca hos codex, orört), Pant i vantar_tid till 2026-12-09 07:00 UTC
--   efter beslutet avvakta, eftersom ärendena 50cae779 och 309e669b ligger hos claude sedan 2026-12-07. Ingen part
--   bevakar kön, så väntan tar aldrig slut av sig själv.
--   Projektledaruppdragen 2026-12-07 20:00 – 2026-12-08 05:00 UTC: 17 föll på "ingen_modell: 1x kvot, 6x saknad
--   rollbehörighet" (looppotten kritisk.kr_per_dygn slut). 390 sätter då inget_godkant_beslut med nasta_at fem minuter
--   fram, och nästa varv lägger ett nytt uppdrag som faller på samma kvot (03:59–05:39 UTC var tionde minut för två
--   projekt).
--   Vatten 2026-12-08 01:04 och 01:44 UTC: två godkända bestall_byggorder gav ordinarie_byggko_saknar_korbar_del
--   (kallhindret "ogiltig_sokvag" i del 4, rättat av Claude i 429). Projektledaren fick aldrig veta varför.
--
-- 434 gör, och inget annat:
--   1. zeus_byggko_varfor_434(uuid): samma villkor som zeus_byggorder_nasta läser, utan lås och utan att lägga något,
--      och svarar med det första som hindrar en order (ingen godkänd plan, pausat, stoppad del, fulla platser, stor
--      order, alla delar beställda, kallhinder, ägarens avsikt, beroenden, budget, sökvägskrock) och vem som kan häva
--      det.
--   2. zeus_stillestand_diagnos_434(uuid, timestamptz): står projektet still (ingen rörelse i ordrar, planer,
--      leveranskvitton, molnkörningar eller beslut som 425 har verkställt, utom avvakta, på stillestand.minuter,
--      standard 60; 425 sätter verkstalld bara när åtgärden gick igenom, till exempel när en order lades) och i
--      så fall den första orsaken i en fast ordning: nödstopp, pausat, ägarbeslut, körning som hänger, kvot,
--      projektledaren nekas, byggkön, väntan på en part, planhinder, okänd. Varje orsak har en ansvarig (zeus,
--      projektledare, claude, codex, agaren), en åtgärd (ingen, vanta_till, lyft, svep_rensar) och om ett ingrepp av
--      Claude eller Codex krävs.
--   3. zeus_stillestand: en rad per episod (projekt och orsak), skrivs bara av svepet, tas aldrig bort. RLS: ägaren
--      läser. zeus_stillestand_vecka (vy): episoder, lyft och ingrepp per Stockholmsvecka, orsak och ansvarig.
--   4. zeus_stillestand_svep_434() var tionde minut (cron zeus-stillestand-434, minut 2-52/10, mellan 390:s varv).
--      Ny orsak: ny episod och händelsen stillestand_434. Åtgärden görs en gång per episod:
--        vanta_till (kvot): projektledarens rad i vantar_tid utan uppdrag får nasta_at = nästa Stockholmsmidnatt, då
--          looppotten nollställs, i stället för fem minuter. Inget annat i raden ändras.
--        lyft (ett hinder hos en part, projektledaren nekas tre gånger, kallhinder, okänd orsak): ett info-ärende
--          (kalla stillestand, ansvarig den part som kan häva hindret). Info-ärenden utreds inte av 261, och 377:s
--          projektledarmål visar projektets öppna ärenden, så projektledaren ser orsaken och vad den inte ska göra.
--        svep_rensar, ingen: bara episoden.
--      Rörelse igen: episoden får slut_at och lyftets ärende blir löst med utfallet.
--   5. Inställningarna stillestand.aktiv (bool, true; false stänger av svepet) och stillestand.minuter (15–1440, 60).
--   6. zeus_selftest_stillestand_434(): sju delar utan kvarlämnade rader.
--
-- Inte i 434: inga befintliga funktioner, triggrar eller rader ändras utöver nasta_at i 390:s rad vid kvot. Inga
-- byggordrar, planer, uppdrag eller ägarkort läggs. Pengar, budgettak, nödstopp och mandat rörs inte.
-- Kräver 377, 390, 363 (zeus_kritisk_kvar), 339, 210, 404 (zeus_arende.lost_av) och 425 (verkställda beslut) i drift; kontrollen överst stoppar annars innan något ändras.
-- Advisors väntas bli oförändrade utom en ny security invoker-vy med RLS-tabell under sig (ingen ny definer-funktion för
-- API-roller). Självtest: select * from zeus_selftest_stillestand_434();
-- Prov: tests/db/stillestand_434.sh (slutprov 434) och tests/test_migration_434.py.
-- Återställning: supabase/rollback/434_stillestand.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll434$
begin
  if to_regclass('public.zeus_stillestand') is not null
     or to_regprocedure('public.zeus_selftest_stillestand_434()') is not null then
    raise exception '434: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_projektledare_arbete_390') is null or to_regclass('public.zeus_projektledare_beslut') is null
     or to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_byggplaner') is null
     or to_regclass('public.zeus_arende') is null or to_regclass('public.zeus_moln_korningar') is null
     or to_regclass('public.zeus_projekt_leveranskvitton') is null or to_regclass('public.zeus_agarbeslut') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'zeus_arende'
                     and column_name = 'lost_av')
     or to_regprocedure('public.zeus_installning(text)') is null
     or to_regprocedure('public.zeus_projekt_pausar(uuid)') is null
     or to_regprocedure('public.zeus_kritisk_kvar(text)') is null
     or to_regprocedure('public.zeus_nasta_plan_hinder(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_beroenden_angivna_339(jsonb)') is null
     or to_regprocedure('public.zeus_byggdel_beroenden_klara(uuid,jsonb)') is null
     or to_regprocedure('public.zeus_byggdel_kallhinder(uuid,jsonb)') is null
     or to_regprocedure('public.zeus_byggdel_avsikt_hinder(uuid,jsonb)') is null
     or to_regprocedure('public.zeus_byggorder_vilar(uuid)') is null
     or to_regprocedure('public.zeus_byggorder_vantar(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_kvar(uuid)') is null
     or to_regprocedure('public.zeus_projektledare_verkstalld_425(bigint,text,text)') is null
     or to_regprocedure('public.zeus_byggsokvagar_krock(text[],text[])') is null
     or to_regprocedure('public.is_admin()') is null then
    raise exception '434 kräver 210, 339, 363, 377, 390, 404 och 425 i drift (projektledarens arbetsrad, byggkön, ärendena). Ingenting ändrat.';
  end if;
  if exists (select 1 from zeus_installningar where nyckel in ('stillestand.aktiv', 'stillestand.minuter')) then
    raise exception '434: inställningarna finns redan. Ingenting ändrat.';
  end if;
end $kontroll434$;

-- ================================================================ 5. inställningarna
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('stillestand.aktiv', 'true', 'true', 'bool', null, null, null, null,
   'Självdiagnos vid stillestånd (434): på avgör Zeus var tionde minut varför ett anslutet projekt står still, väntar ut kvoten och lyfter ett hinder hos en part en gång. Av stänger av svepet; diagnosen kan fortfarande läsas. Tobias 2026-12-08: "Godkänner 1-4".'),
  ('stillestand.minuter', '60', '60', 'heltal', 15, 1440, null, 'min',
   'Självdiagnos vid stillestånd (434): så många minuter utan rörelse (ordrar, planer, leveranskvitton, molnkörningar, verkställda beslut utom avvakta) innan ett projekt räknas som stillastående. Oläslig inställning ger 60.');

-- ================================================================ 1. varför byggkön inte ger en order
create function public.zeus_byggko_varfor_434(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_max int;
  v_order_max numeric;
  v_oppna int;
  v_kvar numeric;
  v_kall text;
  v_stoppad int;
begin
  -- Samma villkor och samma ordning som zeus_byggorder_nasta (229/339), men bara läsning: inga lås och ingen order.
  begin
    v_max := coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2);
    v_order_max := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  exception when others then
    v_max := 2; v_order_max := 100;
  end;
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand'
   order by created_at desc limit 1;
  if pl.id is null then
    return jsonb_build_object('hinder', 'ingen_godkand_plan', 'vem', 'projektledare',
      'text', 'Projektet har ingen godkänd byggplan, så det finns ingen del att beställa.');
  end if;
  if zeus_projekt_pausar(p_projekt) then
    return jsonb_build_object('hinder', 'pausat', 'vem', 'agaren', 'plan', pl.id,
      'text', 'Projektet pausas, så byggkön lägger ingen order.');
  end if;
  select min(del_nr) into v_stoppad from zeus_byggorder where plan_id = pl.id and status = 'stoppad';
  if v_stoppad is not null and not zeus_byggplan_beroenden_angivna_339(pl.delar) then
    return jsonb_build_object('hinder', 'stoppad_del', 'vem', 'projektledare', 'plan', pl.id, 'del', v_stoppad,
      'text', 'Del ' || v_stoppad || ' är stoppad och planen anger inga beroenden, så hela planen står. Lägg om planen; samma order igen ger inget.');
  end if;
  select count(*) into v_oppna from zeus_byggorder where project_id = p_projekt
   and status in ('planerad', 'byggs', 'granskas') and not zeus_byggorder_vilar(id) and not zeus_byggorder_vantar(id);
  if v_oppna >= v_max then
    return jsonb_build_object('hinder', 'fulla_platser', 'vem', 'zeus', 'plan', pl.id, 'oppna', v_oppna,
      'text', v_oppna || ' ordrar byggs redan (taket är ' || v_max || '). Nästa del beställs när en är klar.');
  end if;
  if exists (select 1 from zeus_byggorder where project_id = p_projekt and status in ('planerad', 'byggs', 'granskas')
              and budget_sek > v_order_max and not zeus_byggorder_vilar(id)) then
    return jsonb_build_object('hinder', 'stor_order', 'vem', 'zeus', 'plan', pl.id,
      'text', 'En stor order byggs ensam i projektet. Nästa del beställs när den är klar.');
  end if;
  v_kvar := zeus_byggplan_kvar(p_projekt);
  for d in select x from jsonb_array_elements(pl.delar) x
            where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
                               and o.del_nr = (x ->> 'nr')::int
                               and o.status in ('planerad', 'byggs', 'granskas', 'godkand', 'stoppad'))
            order by (x ->> 'nr')::int
  loop
    if not zeus_byggdel_beroenden_klara(pl.id, d) then
      v_kall := zeus_byggdel_kallhinder(pl.id, d);
      if v_kall is not null then
        return jsonb_build_object('hinder', 'kallhinder', 'vem', 'claude', 'plan', pl.id, 'del', (d ->> 'nr')::int,
          'text', left('Del ' || (d ->> 'nr') || ' har ett kallhinder: ' || v_kall
                       || '. Samma order igen ger inget; hindret ligger i planen eller i Zeus.', 400));
      end if;
      v_kall := zeus_byggdel_avsikt_hinder(pl.id, d);
      if v_kall is not null then
        return jsonb_build_object('hinder', 'avsikt', 'vem', 'projektledare', 'plan', pl.id, 'del', (d ->> 'nr')::int,
          'text', left('Del ' || (d ->> 'nr') || ' strider mot ägarens sparade avsikt: ' || v_kall
                       || '. Lägg om planen; samma order igen ger inget.', 400));
      end if;
      return jsonb_build_object('hinder', 'beroenden', 'vem', 'zeus', 'plan', pl.id, 'del', (d ->> 'nr')::int,
        'text', 'Del ' || (d ->> 'nr') || ' väntar på delar den beror på. Den beställs när de är godkända.');
    end if;
    if (d ->> 'uppskattad_sek')::numeric > v_kvar then
      return jsonb_build_object('hinder', 'budget', 'vem', 'agaren', 'plan', pl.id, 'del', (d ->> 'nr')::int,
        'text', 'Del ' || (d ->> 'nr') || ' kostar ' || (d ->> 'uppskattad_sek') || ' kr men planens byggbudget har '
                || round(v_kvar, 2) || ' kr kvar.');
    end if;
    if v_oppna > 0 and (d ->> 'uppskattad_sek')::numeric > v_order_max then
      return jsonb_build_object('hinder', 'stor_del_vantar', 'vem', 'zeus', 'plan', pl.id, 'del', (d ->> 'nr')::int,
        'text', 'Del ' || (d ->> 'nr') || ' är stor och byggs ensam när de pågående ordrarna är klara.');
    end if;
    if exists (select 1 from zeus_byggorder o where o.project_id = p_projekt and o.status in ('planerad', 'byggs', 'granskas')
                and not zeus_byggorder_vilar(o.id)
                and zeus_byggsokvagar_krock(o.sokvagar, array(select jsonb_array_elements_text(d -> 'sokvagar')))) then
      return jsonb_build_object('hinder', 'sokvagskrock', 'vem', 'zeus', 'plan', pl.id, 'del', (d ->> 'nr')::int,
        'text', 'Del ' || (d ->> 'nr') || ' rör samma filer som en pågående order och beställs när den är klar.');
    end if;
    return jsonb_build_object('hinder', 'ingen', 'vem', 'zeus', 'plan', pl.id, 'del', (d ->> 'nr')::int,
      'text', 'Del ' || (d ->> 'nr') || ' kan beställas.');
  end loop;
  return jsonb_build_object('hinder', 'alla_delar_bestallda', 'vem', 'projektledare', 'plan', pl.id,
    'text', 'Alla delar i planen har redan en order. Följ upp leveransen i stället för att beställa igen.');
end $fn$;

-- ================================================================ 2. diagnosen
create function public.zeus_stillestand_diagnos_434(p_projekt uuid, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  a zeus_projektledare_arbete_390;
  p board_projects;
  v_min int;
  v_rorelse timestamptz;
  v_prefix text := '[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p_projekt::text || ']%';
  v_fel text[];
  v_fel_tid timestamptz;
  v_logg boolean;
  v_kvar numeric;
  v_midnatt timestamptz;
  v_bk jsonb;
  z zeus_arende;
  v_hinder text;
  r jsonb;
begin
  select * into p from board_projects where id = p_projekt;
  select * into a from zeus_projektledare_arbete_390 where project_id = p_projekt;
  if p.id is null or a.project_id is null then
    return jsonb_build_object('project_id', p_projekt, 'ansluten', false, 'still', false);
  end if;
  begin
    v_min := (zeus_installning('stillestand.minuter') #>> '{}')::int;
    if v_min is null or v_min not between 15 and 1440 then v_min := 60; end if;
  exception when others then
    v_min := 60;
  end;
  -- Rörelse: det som för projektet framåt. Ett verkställt avvakta är ingen rörelse.
  select max(t) into v_rorelse from (
    select max(greatest(o.created_at, o.uppdaterad_at)) t from zeus_byggorder o where o.project_id = p_projekt
    union all select max(b.created_at) from zeus_byggplaner b where b.project_id = p_projekt
    union all select max(k.uppdaterad_at) from zeus_projekt_leveranskvitton k where k.project_id = p_projekt
    union all select max(greatest(m.begard_at, m.startad_at, m.klar_at)) from zeus_moln_korningar m
                join zeus_byggorder o on o.id = m.byggorder_id where o.project_id = p_projekt
    union all select max(d.created_at) from zeus_projektledare_beslut d
               where d.project_id = p_projekt and d.verkstalld and d.atgard is distinct from 'avvakta'
  ) s;
  -- Ett projekt utan något av detta har rört sig senast när det skapades.
  v_rorelse := coalesce(v_rorelse, p.created_at);
  r := jsonb_build_object('project_id', p_projekt, 'ansluten', true, 'rorelse', v_rorelse, 'minuter', v_min,
                          'lage', a.lage, 'lage_orsak', a.orsak);
  if v_rorelse is not null and p_nu - v_rorelse < make_interval(mins => v_min) then
    return r || jsonb_build_object('still', false);
  end if;
  r := r || jsonb_build_object('still', true, 'sedan', coalesce(v_rorelse, now()));

  -- 1–3: det som ägaren avgör. Ingen fälla, bara väntan.
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return r || jsonb_build_object('orsak', 'nodstopp', 'vem', 'agaren', 'atgard', 'ingen', 'ingrepp', false,
      'text', 'Nödstoppet är på.');
  end if;
  if p.status <> 'aktiv' or zeus_projekt_pausar(p_projekt) then
    return r || jsonb_build_object('orsak', 'pausat', 'vem', 'agaren', 'atgard', 'ingen', 'ingrepp', false,
      'text', 'Projektet är inte aktivt eller pausas.');
  end if;
  if a.lage = 'vantar_agare' or exists (select 1 from zeus_agarbeslut b where b.project_id = p_projekt and b.status = 'vantar') then
    return r || jsonb_build_object('orsak', 'agarbeslut', 'vem', 'agaren', 'atgard', 'ingen', 'ingrepp', false,
      'text', 'Ett ägarbeslut för projektet väntar på svar.');
  end if;

  -- 4: en molnkörning som har hängt längre än svepets gräns (timeout + 5 min, 35 min) rensas av zeus_moln_svep.
  if exists (select 1 from zeus_moln_korningar m join zeus_byggorder o on o.id = m.byggorder_id
              where o.project_id = p_projekt and m.status in ('begard', 'startad')
                and coalesce(m.startad_at, m.begard_at) < p_nu - interval '35 minutes') then
    return r || jsonb_build_object('orsak', 'korning_pagar', 'vem', 'zeus', 'atgard', 'svep_rensar', 'ingrepp', false,
      'text', 'En molnkörning har hängt i över 35 minuter (korning_pagar). Molnsvepet rensar den; beställ inget nytt så länge.');
  end if;

  -- 5–6: projektledarens egna uppdrag faller.
  select array_agg(coalesce(t.error, '') order by t.created_at desc) into v_fel from (
    select x.error, x.created_at from agent_tasks x
     where x.goal like v_prefix and x.status in ('completed', 'failed') and x.created_at > p_nu - interval '24 hours'
     order by x.created_at desc limit 3) t;
  begin
    v_kvar := (zeus_kritisk_kvar('zeus') ->> 'kvar')::numeric;
  exception when others then
    v_kvar := null;
  end;
  -- Potten nollställs vid Stockholmsmidnatt. Väntan gäller till midnatten efter det senaste kvotfelet, inte efter
  -- svepets tid: efter den midnatten är vanta_till passerad och svepet flyttar inget (greatest), men orsaken står kvar
  -- tills 390 har lagt ett nytt uppdrag, så att ett svep 00:02 före 390:s varv inte byter episod.
  select coalesce(x.completed_at, x.created_at) into v_fel_tid from agent_tasks x
   where x.goal like v_prefix and x.status in ('completed', 'failed') and x.created_at > p_nu - interval '24 hours'
   order by x.created_at desc limit 1;
  v_midnatt := (date_trunc('day', coalesce(v_fel_tid, p_nu) at time zone 'Europe/Stockholm') + interval '1 day')
               at time zone 'Europe/Stockholm';
  if a.lage in ('vantar_tid', 'vantar_beslut') and a.orsak in ('inget_godkant_beslut', '377_vantar', 'projektledaruppdrag_lagt')
     and v_fel is not null and v_fel[1] like '%ingen_modell%kvot%' then
    return r || jsonb_build_object('orsak', 'kvot', 'vem', 'zeus', 'atgard', 'vanta_till', 'ingrepp', false,
      'vanta_till', v_midnatt,
      'text', 'Dygnets pott för kritiska anrop är slut (' || coalesce(round(v_kvar, 2)::text, '?')
              || ' kr kvar). Projektledaren väcks när potten nollställs 00:00 svensk tid, inte var femte minut.');
  end if;
  -- 7: byggkön gav ingen order efter ett godkänt beslut. 390:s orsak står bara till nästa varv (5 min). Därför läses
  -- också 390:s egen logg: har steget sedan senaste rörelsen skrivit ordinarie_byggko_saknar_korbar_del, och står
  -- projektledaren kvar i vantar_tid eller vantar_beslut (loop, avvakta, avvisat beslut), är det samma stillestånd så
  -- länge byggkön fortfarande har ett hinder. Kan en order läggas nu (hinder ingen) är byggkön inte orsaken.
  v_logg := a.lage in ('vantar_beslut', 'vantar_tid')
            and exists (select 1 from agent_events ev where ev.event_type = 'projektledare_steg_390'
                         and ev.created_at > v_rorelse and ev.data ->> 'project_id' = p_projekt::text
                         and ev.data ->> 'orsak' = 'ordinarie_byggko_saknar_korbar_del');
  if a.orsak = 'ordinarie_byggko_saknar_korbar_del' or v_logg then
    v_bk := zeus_byggko_varfor_434(p_projekt);
  end if;
  if a.orsak = 'ordinarie_byggko_saknar_korbar_del' or (v_logg and v_bk ->> 'hinder' <> 'ingen') then
    return r || jsonb_build_object('orsak', 'byggko', 'hinder', v_bk ->> 'hinder', 'vem', v_bk ->> 'vem',
      'atgard', case when v_bk ->> 'vem' in ('claude', 'codex', 'projektledare') then 'lyft' else 'ingen' end,
      'ingrepp', v_bk ->> 'vem' in ('claude', 'codex'),
      'text', v_bk ->> 'text',
      'nasta', case v_bk ->> 'vem'
                 when 'projektledare' then 'Beställ inte samma order igen. ' || (v_bk ->> 'text')
                 when 'claude' then 'Häv hindret i planen eller i Zeus; samma order igen ger inget.'
                 else v_bk ->> 'text' end);
  end if;

  -- Ett projektledaruppdrag som ligger i kön (390 stoppar själv efter två timmar) är arbete, inte stillestånd.
  if a.lage = 'vantar_beslut' then
    return r || jsonb_build_object('still', false, 'arbetar', true);
  end if;
  if a.lage = 'vantar_tid' and a.orsak = 'inget_godkant_beslut' and cardinality(v_fel) = 3
     and v_fel[1] <> '' and v_fel[2] <> '' and v_fel[3] <> '' then
    return r || jsonb_build_object('orsak', 'projektledaren_nekas', 'vem', 'claude', 'atgard', 'lyft', 'ingrepp', true,
      'text', left('Projektledarens tre senaste uppdrag föll: ' || left(v_fel[1], 200), 400),
      'nasta', 'Läs projektledaruppdragens fel och rätta formen eller grinden i Zeus. Fler väckningar ger samma fel.');
  end if;

  -- 8: projektledaren väntar på ett ärende hos en part, eller avvaktar medan ett sådant är öppet, och ärendet har inte
  -- rörts på lika länge som gränsen.
  if a.lage in ('vantar_arende', 'vantar_slutbevis')
     or (a.lage = 'vantar_tid' and a.orsak = 'avvaktar_enligt_beslut') then
    select * into z from zeus_arende x where x.id = a.arende_id and x.status in ('oppen', 'pagar')
                                         and x.ansvarig in ('claude', 'codex');
    if z.id is null then
      select * into z from zeus_arende x where x.project_id = p_projekt and x.status in ('oppen', 'pagar')
         and x.ansvarig in ('claude', 'codex') and x.kalla <> 'stillestand'
       order by x.uppdaterad_at desc limit 1;
    end if;
    -- Parten har rört ärendet inom gränsen: den arbetar. Episoden står kvar och ingen ny öppnas.
    if z.id is not null and z.uppdaterad_at >= p_nu - make_interval(mins => v_min) then
      return r || jsonb_build_object('still', false, 'arbetar', true, 'arende_id', z.id);
    end if;
    if z.id is not null then
      return r || jsonb_build_object('orsak', 'vantar_part', 'vem', z.ansvarig, 'atgard', 'lyft', 'ingrepp', true,
        'arende_id', z.id,
        'text', left('Väntar på ärendet "' || z.rubrik || '" hos ' || z.ansvarig || ', orört sedan '
                     || to_char(z.uppdaterad_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || '.', 400),
        'nasta', left(z.ansvarig || ': ta upp ärendet ' || z.id || ' (' || z.kalla || '). Projektledaren: avvakta inte '
                      || 'tills vidare och kalla inte in samma specialist igen; välj en åtgärd som inte kräver ärendet.', 600));
    end if;
  end if;

  -- 9: ingen godkänd plan och nästa plan spärras (dygnsspärr, baslinje, nödstopp med mera).
  if not exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status = 'godkand') then
    v_hinder := zeus_nasta_plan_hinder(p_projekt);
    if v_hinder is not null then
      return r || jsonb_build_object('orsak', 'plan_hinder', 'vem', 'zeus', 'atgard', 'ingen', 'ingrepp', false,
        'text', left(v_hinder, 400));
    end if;
  end if;

  -- 10: inget av ovanstående. Det är en lucka i självdiagnosen; den lyfts och räknas.
  return r || jsonb_build_object('orsak', 'okand', 'vem', 'claude', 'atgard', 'lyft', 'ingrepp', true,
    'text', left('Projektet står still utan känd orsak (läge ' || a.lage || ', ' || a.orsak || ').', 400),
    'nasta', 'Ta reda på orsaken och lägg till den i 434:s diagnos, så att Zeus känner igen den nästa gång.');
end $fn$;

-- ================================================================ 3. episoderna
create table public.zeus_stillestand (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.board_projects (id),
  orsak text not null check (orsak in ('nodstopp', 'pausat', 'agarbeslut', 'korning_pagar', 'kvot',
    'projektledaren_nekas', 'byggko', 'vantar_part', 'plan_hinder', 'okand')),
  hinder text check (hinder is null or hinder ~ '^[a-z_]{3,40}$'),
  vem text not null check (vem in ('zeus', 'projektledare', 'claude', 'codex', 'agaren')),
  atgard text not null check (atgard in ('ingen', 'vanta_till', 'lyft', 'svep_rensar')),
  ingrepp boolean not null,
  text text not null check (length(text) between 3 and 400),
  diagnos jsonb not null check (jsonb_typeof(diagnos) = 'object'),
  stilla_sedan timestamptz not null,
  forst_sedd timestamptz not null default now(),
  senast_sedd timestamptz not null default now(),
  antal_svep integer not null default 1 check (antal_svep >= 1),
  vanta_till timestamptz,
  arende_id uuid references public.zeus_arende (id),
  atgard_gjord boolean not null default false,
  slut_at timestamptz,
  slut_hur text check (slut_hur is null or slut_hur in ('rorelse', 'ny_orsak', 'ej_ansluten')),
  check ((slut_at is null) = (slut_hur is null)),
  check (ingrepp = (vem in ('claude', 'codex') and atgard = 'lyft'))
);
create unique index zeus_stillestand_en_oppen on public.zeus_stillestand (project_id) where slut_at is null;
create index zeus_stillestand_vecka_idx on public.zeus_stillestand (forst_sedd);
comment on table public.zeus_stillestand is
  'Självdiagnos vid stillestånd (434): en rad per episod (projekt och orsak). Skrivs bara av zeus_stillestand_svep_434, tas aldrig bort.';
alter table public.zeus_stillestand enable row level security;
create policy zeus_stillestand_agare on public.zeus_stillestand for select to authenticated using (public.is_admin());
revoke all on public.zeus_stillestand from public, anon, authenticated, service_role;
grant select on public.zeus_stillestand to authenticated, service_role;

create function public.zeus_stillestand_vakt_434()
returns trigger language plpgsql set search_path = public, pg_temp as $fn$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en stilleståndsepisod tas aldrig bort (434)';
  end if;
  if coalesce(current_setting('zeus.stillestand_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: stilleståndsepisoderna skrivs bara av svepet (434)';
  end if;
  return new;
end $fn$;
create trigger zeus_stillestand_vakt_434 before insert or update or delete on public.zeus_stillestand
  for each row execute function public.zeus_stillestand_vakt_434();

-- Veckosiffran (punkt 4): episoder, lyft och ingrepp per Stockholmsvecka. Målet för ingrepp är 0.
create view public.zeus_stillestand_vecka with (security_invoker = true) as
  select (date_trunc('week', s.forst_sedd at time zone 'Europe/Stockholm'))::date as vecka,
         s.orsak, s.vem,
         count(*) as episoder,
         count(*) filter (where s.ingrepp) as ingrepp,
         count(*) filter (where s.atgard = 'lyft') as lyft,
         count(*) filter (where s.slut_at is null) as oppna,
         round(avg(extract(epoch from (coalesce(s.slut_at, now()) - s.stilla_sedan)) / 60)::numeric, 0) as snitt_minuter_still
    from public.zeus_stillestand s
   group by 1, 2, 3;
comment on view public.zeus_stillestand_vecka is
  'Självdiagnos vid stillestånd (434), per Stockholmsvecka: episoder, ingrepp (ett hinder som bara Claude eller Codex kan häva) och lyft. Målet för ingrepp är 0.';
revoke all on public.zeus_stillestand_vecka from public, anon, authenticated, service_role;
grant select on public.zeus_stillestand_vecka to authenticated, service_role;

-- ================================================================ 4. svepet
create function public.zeus_stillestand_svep_434(p_nu timestamptz default now())
returns integer language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  r record;
  d jsonb;
  e zeus_stillestand;
  v_ny uuid;
  v_arende uuid;
  v_n integer := 0;
  v_rubrik text;
begin
  if not coalesce((zeus_installning('stillestand.aktiv') #>> '{}')::boolean, false) then
    return 0;
  end if;
  perform set_config('zeus.stillestand_fn', '1', true);
  for r in select a.project_id, p.name from zeus_projektledare_arbete_390 a join board_projects p on p.id = a.project_id
            where a.lage not in ('inaktiv', 'klar') order by a.project_id
  loop
    begin
      d := zeus_stillestand_diagnos_434(r.project_id, p_nu);
      select * into e from zeus_stillestand where project_id = r.project_id and slut_at is null;
      -- Ett projektledaruppdrag i kön är arbete, men 390 växlar mellan vantar_tid och vantar_beslut varje varv. En öppen
      -- episod slutar därför bara vid verklig rörelse, annars skulle varje varv ge en ny episod och ett nytt ärende.
      if coalesce((d ->> 'arbetar')::boolean, false) then
        if e.id is not null then
          update zeus_stillestand set senast_sedd = p_nu, antal_svep = antal_svep + 1 where id = e.id;
        end if;
        continue;
      end if;
      if not coalesce((d ->> 'still')::boolean, false) then
        if e.id is not null then
          update zeus_stillestand set slut_at = p_nu, slut_hur = case when (d ->> 'ansluten')::boolean then 'rorelse' else 'ej_ansluten' end,
                 senast_sedd = p_nu where id = e.id;
          if e.arende_id is not null then
            update zeus_arende set status = 'lost', lost_av = 'zeus', stangd_at = p_nu, uppdaterad_at = p_nu,
                   utfall = left('Självdiagnosen (434): projektet rör sig igen ' || coalesce(d ->> 'rorelse', '') || '.', 2000)
             where id = e.arende_id and status in ('oppen', 'pagar');
          end if;
        end if;
        continue;
      end if;
      if e.id is not null and e.orsak = d ->> 'orsak' and e.hinder is not distinct from d ->> 'hinder'
         and e.vem = d ->> 'vem' then
        update zeus_stillestand set senast_sedd = p_nu, antal_svep = antal_svep + 1, diagnos = d,
               text = left(d ->> 'text', 400) where id = e.id;
        -- Väntan ut kvoten görs när projektledarens rad står i vantar_tid; den kan ha stått i vantar_beslut förra varvet.
        -- Väntan gäller till nästa midnatt i diagnosen, inte i episoden: tar potten slut igen nästa dygn utan rörelse
        -- emellan väntar projektledaren till nästa midnatt igen.
        if d ->> 'atgard' = 'vanta_till' then
          update zeus_projektledare_arbete_390 a
             set nasta_at = greatest(a.nasta_at, (d ->> 'vanta_till')::timestamptz), updated_at = p_nu
           where a.project_id = r.project_id and a.lage = 'vantar_tid' and a.task_id is null
             and a.orsak in ('inget_godkant_beslut', '377_vantar') and a.nasta_at < (d ->> 'vanta_till')::timestamptz;
          update zeus_stillestand set vanta_till = (d ->> 'vanta_till')::timestamptz,
                 atgard_gjord = atgard_gjord or found
           where id = e.id;
        end if;
        continue;
      end if;
      if e.id is not null then
        update zeus_stillestand set slut_at = p_nu, slut_hur = 'ny_orsak', senast_sedd = p_nu where id = e.id;
        if e.arende_id is not null then
          update zeus_arende set status = 'stangd', lost_av = 'zeus', stangd_at = p_nu, uppdaterad_at = p_nu,
                 utfall = left('Självdiagnosen (434): ny orsak, ' || (d ->> 'orsak') || '.', 2000)
           where id = e.arende_id and status in ('oppen', 'pagar');
        end if;
      end if;
      insert into zeus_stillestand (project_id, orsak, hinder, vem, atgard, ingrepp, text, diagnos, stilla_sedan,
                                    forst_sedd, senast_sedd, vanta_till)
      values (r.project_id, d ->> 'orsak', d ->> 'hinder', d ->> 'vem', d ->> 'atgard', (d ->> 'ingrepp')::boolean,
              left(d ->> 'text', 400), d, (d ->> 'sedan')::timestamptz, p_nu, p_nu, (d ->> 'vanta_till')::timestamptz)
      returning id into v_ny;
      v_n := v_n + 1;
      insert into agent_events (event_type, data) values ('stillestand_434',
        jsonb_build_object('project_id', r.project_id, 'episod', v_ny, 'orsak', d ->> 'orsak', 'hinder', d ->> 'hinder',
                           'vem', d ->> 'vem', 'atgard', d ->> 'atgard', 'ingrepp', (d ->> 'ingrepp')::boolean,
                           'sedan', d ->> 'sedan', 'text', d ->> 'text'));
      -- Åtgärden, en gång per episod.
      if d ->> 'atgard' = 'vanta_till' then
        update zeus_projektledare_arbete_390 a
           set nasta_at = greatest(a.nasta_at, (d ->> 'vanta_till')::timestamptz), updated_at = p_nu
         where a.project_id = r.project_id and a.lage = 'vantar_tid' and a.task_id is null
           and a.orsak in ('inget_godkant_beslut', '377_vantar');
        update zeus_stillestand set atgard_gjord = found where id = v_ny;
      elsif d ->> 'atgard' = 'lyft' then
        v_rubrik := left('Zeus står still: ' || coalesce(r.name, '?'), 120) || ' (' || (d ->> 'orsak')
                    || coalesce(', ' || (d ->> 'hinder'), '') || ')';
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'info', 'kalla', 'stillestand',
          'signatur', left('stillestand434:' || r.project_id || ':' || (d ->> 'orsak') || ':' || coalesce(d ->> 'hinder', d ->> 'arende_id', '-'), 200),
          'rubrik', left(v_rubrik, 200),
          'beskrivning', left('Självdiagnos (434): ' || (d ->> 'text') || ' Stilla sedan '
                              || to_char((d ->> 'sedan')::timestamptz at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
                              || ' svensk tid.', 4000),
          'ansvarig', case when d ->> 'vem' in ('claude', 'codex') then d ->> 'vem' else 'zeus' end,
          'nasta_atgard', left(coalesce(d ->> 'nasta', d ->> 'text'), 1000),
          'project_id', r.project_id, 'migration', '434',
          'underlag', jsonb_build_object('episod', v_ny, 'diagnos', d)));
        update zeus_stillestand set arende_id = v_arende, atgard_gjord = true where id = v_ny;
      end if;
    exception when others then
      insert into agent_events (event_type, data) values ('stillestand_434_fel',
        jsonb_build_object('project_id', r.project_id, 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  perform set_config('zeus.stillestand_fn', '', true);
  return v_n;
end $fn$;

revoke all on function public.zeus_byggko_varfor_434(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_stillestand_diagnos_434(uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.zeus_stillestand_svep_434(timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.zeus_stillestand_vakt_434() from public, anon, authenticated, service_role;

do $cron434$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-stillestand-434', '2-52/10 * * * *', $c$select public.zeus_stillestand_svep_434()$c$);
  end if;
end $cron434$;

-- ================================================================ 6. självtest
create function public.zeus_selftest_stillestand_434()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  d jsonb;
  v_ok boolean;
begin
  test := 'inställningarna finns med standard (aktiv true, 60 minuter)';
  ok := (zeus_installning('stillestand.aktiv') #>> '{}') = 'true' and (zeus_installning('stillestand.minuter') #>> '{}') = '60';
  detalj := ''; return next;

  d := zeus_stillestand_diagnos_434(gen_random_uuid());
  test := 'ett okänt projekt är inte anslutet och står inte still';
  ok := d ->> 'ansluten' = 'false' and d ->> 'still' = 'false'; detalj := d::text; return next;

  d := zeus_byggko_varfor_434(gen_random_uuid());
  test := 'byggkön utan godkänd plan säger ingen_godkand_plan till projektledaren';
  ok := d ->> 'hinder' = 'ingen_godkand_plan' and d ->> 'vem' = 'projektledare'; detalj := d::text; return next;

  test := 'en episod kan inte skrivas utanför svepet';
  begin
    perform set_config('zeus.stillestand_fn', '', true);
    insert into zeus_stillestand (project_id, orsak, vem, atgard, ingrepp, text, diagnos, stilla_sedan)
    select id, 'okand', 'claude', 'lyft', true, 'prov', '{}'::jsonb, now() from board_projects limit 1;
    v_ok := not exists (select 1 from board_projects);
  exception when others then
    v_ok := sqlerrm like 'zeus_spärr: stilleståndsepisoderna skrivs bara av svepet%';
  end;
  ok := v_ok; detalj := ''; return next;

  test := 'ingrepp är bara ett lyft till Claude eller Codex (check)';
  ok := exists (select 1 from pg_constraint where conrelid = 'public.zeus_stillestand'::regclass
                   and pg_get_constraintdef(oid) like '%ingrepp = ((vem = ANY%claude%codex%AND (atgard = %lyft%');
  detalj := ''; return next;

  test := 'ingen API-roll kör 434:s funktioner';
  ok := not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                     where n.nspname = 'public' and p.proname in ('zeus_byggko_varfor_434', 'zeus_stillestand_diagnos_434',
                       'zeus_stillestand_svep_434', 'zeus_stillestand_vakt_434', 'zeus_selftest_stillestand_434')
                       and (has_function_privilege('anon', p.oid, 'execute')
                            or has_function_privilege('authenticated', p.oid, 'execute')
                            or has_function_privilege('service_role', p.oid, 'execute')));
  detalj := ''; return next;

  test := 'svepet är schemalagt var tionde minut där cron finns';
  if to_regclass('cron.job') is not null then
    execute $q$select exists (select 1 from cron.job where jobname = 'zeus-stillestand-434' and schedule = '2-52/10 * * * *')$q$ into v_ok;
    ok := v_ok; detalj := '';
  else
    ok := true; detalj := 'cron.job finns inte här (stubbe)';
  end if;
  return next;
end $fn$;
revoke all on function public.zeus_selftest_stillestand_434() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter434$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_stillestand_434() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '434: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter434$;
