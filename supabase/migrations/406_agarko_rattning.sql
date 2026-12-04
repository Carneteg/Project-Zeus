-- 406: spärrättningen. Två slags tekniska kort som 404 inte når blir ärenden hos ansvarig part.
-- Ägarkrav (Tobias 2026-12-04, ordagrant): "bygg spärrättningen". Ansvarsfördelningen 2026-12-01 (AGARBESLUT.md):
-- tekniska blockers ägs av Zeus, Claude och Codex; bara affärsbeslut (mål, målgrupp, prioritering, omfattning, pris,
-- budget, kostnader, externa åtaganden) eskaleras till ägaren.
--
-- Läget i drift (läst med SELECT 2026-12-04, inget skrivet): tre väntande kort som 404 inte når.
--   a) 269:s utredningskort (bunt utredning269:<ärende>, fragat_av zeus, kategori riktning, beslutsklass affar, regel
--      28): 404 rör aldrig en rad som 253 har klassat affar, och 253 klassar 269:s reservkategori riktning som affar.
--      Kortets text är 269:s fasta mall: "Prioritera manuell rättning av Codex och nytt testbevis. ..." och "Ditt
--      prioriteringsbeslut sparas ... inga uppdrag, modellförsök eller budgetändringar startas av svaret."
--   b) stoppvaktens kort "Projektet står still" (fragat_av stoppvakt, kategori aterupptagning, beslutsklass agaratgard,
--      253:s reservregel för stoppvakten, utan bunt): 404 klassar efter bunt och lämnar en rad utan bunt orörd. Svaret
--      ja är "Zeus väljer modell igen om den saknas och släpper ett väntande omförsök".
--
-- Varför ett svep och inte en trigger: 269 verifierar direkt efter sin insert att kortet väntar med beslutsklass affar
-- eller agaratgard och kastar annars ett fel ("269: ägarfrågan kunde inte verifieras"), som rullar tillbaka 261:s svep.
-- Ett kort kan därför inte döljas i samma sats som det läggs in. Svepet gör samma sak som 404:s spärr gör vid insert
-- (status omklassificerad, beslutsklass teknisk, ett ärende med kalla agarko_sparr hos ansvarig part), och tar på samma
-- sätt de kort som redan väntar, nästa gång det går. Ingen rad skrivs vid installationen.
--
-- 406 gör, och inget annat. Ingen befintlig funktion ersätts.
--   1. Två rader i 404:s klasstabell zeus_agarko_klass (klass teknisk, ansvarig part, motivering och nästa åtgärd), med
--      namn som ingen bunt har: agarko406-utredning (codex: 269:s mall säger "manuell rättning av Codex") och
--      agarko406-stoppvakt (claude: G0-kedjan och byggets infrastruktur). Rör inte 404:s rader.
--   2. zeus_agarko_kort_406(id): vilken av de två raderna ett väntande kort hör till, eller null (kortet stannar hos
--      ägaren). Ett kort utan svar, med kostnad_sek null eller 0 och utan ägarens undantagskategorier (404:s lista, läst
--      genom zeus_agarko_undantag_404 utan bunt) räknas som tekniskt bara när:
--      utredningskortet: bunten är utredning269:<uuid>, fragat_av zeus, kategori riktning och rekommendation och vid_ja
--        är exakt 269:s mall för reservkategorin (269 väljer budget_over_mandat eller nyckel, med andra texter, när
--        utredningen gällde budget eller nyckel). Ärendet i bunten finns, är öppet, klass incident eller arbete, och
--        källan (kalla) är en teknisk vakt: stoppvakt, beteendevakt eller merge_vakt med ansvarig zeus, claude eller
--        codex, eller moln_okvitterad (315, ansvarig agaren av producenten) vars samlade kostnad ligger under 403:s
--        ägartröskel (som 404:s avstämning): det högsta av antal gånger den senaste körningens tak och summan av
--        körningarna utan kvitto sedan ärendet öppnades. Ärendet får inte bära 261:s eller 335:s ägarmarkering ("Behöver ägaren (...)"), ingen
--        utredning av det får ha orsak budget, nyckel eller riktning, och inget av dess uppdrag får ha nekats på saldo
--        (insufficient_balance, 269:s egen diagnos).
--      stoppvaktskortet: fragat_av stoppvakt, kategori aterupptagning, beslutsklass agaratgard, utan bunt, och regeln som
--        253 valde är stoppvaktens reservregel (alla fält, inget mönster, ny kategori aterupptagning), med aktiva
--        stoppvaktsregler för budget_over_mandat, projektstart, nyckel, riktning och nodstopp före den i prioritet.
--        Rekommendationen är exakt "Ja – starta delen" och vid_ja exakt stoppvaktens mall för omförsök och modellval
--        (de andra rekommendationerna, nödstoppet, molnbyggen och budgeten, och frågan "inget nästa steg" stannar).
--   3. zeus_agarko_dolj_406(id): låser kortet, prövar det igen och gör det till ett ärende som 404 gör: status
--      omklassificerad, beslutsklass teknisk, omklassificerad_at och skäl, och zeus_arende_oppna med kalla
--      agarko_sparr. Utredningskortets signatur är 404:s (agarko404:<bunt>) och underlaget har prefix utredning269 och
--      ärendets id, så 404:s svep stänger ärendet när utredningens ärende är löst eller stängt. Stoppvaktskortets
--      signatur är agarko406:stoppvakt:<projekt> (en upprepning räknar upp antal).
--   4. Svepet zeus_agarko_svep_406 (pg_cron minut 8, 23, 38 och 53 varje timme utom 01 och 02 UTC, som 404): varje
--      väntande kandidat (utan gräns, så att kort som stannar hos ägaren aldrig skymmer nyare), var för sig i en egen
--      felfångst (ett fel blir händelsen agarko406_fel, högst en per kort och dygn). Stänger också ett stoppvaktsärende
--      när projektet har rört sig efter kortet (ett nytt uppdrag eller en begärd molnkörning, stoppvaktens egen regel)
--      eller inte längre är aktivt; lost_av är då ansvarig part.
-- Cockpitens kort (Skyddad merge, cockpit272), planens ja och vattenbyggets (6d8f06ac) avsikt och baslinje rörs inte.
-- Kräver 253 (routning, regler, ärenden), 269 (utredningskorten), 270 och senare (stoppvaktens kort), 403 (tröskeln)
-- och 404 (klasstabellen, undantagen och svepet) i drift. Kontrollen överst stoppar innan något ändras och prövar md5
-- för zeus_agarbeslut_routning, zeus_arende_oppna, 403:s tröskel och de två 404-funktioner som 406 anropar eller
-- bygger på (zeus_agarko_undantag_404 och zeus_agarko_svep_404).
-- Självtest: zeus_selftest_agarko_406(). Prov: tests/db/agarko_406.sh och .sql, tests/test_migration_406.py.
-- Återställning: supabase/rollback/406_agarko_rattning.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll406$
declare
  f text;
  v_prio int;
begin
  if to_regprocedure('public.zeus_agarko_svep_406()') is not null
     or exists (select 1 from public.zeus_agarko_klass where bunt_prefix like 'agarko406-%') then
    raise exception '406: redan installerad';
  end if;
  foreach f in array array['public.zeus_arende_oppna(jsonb)', 'public.zeus_agarbeslut_routning()',
      'public.zeus_agarko_undantag_404(text,text,numeric)', 'public.zeus_agarko_svep_404()',
      'public.zeus_avstamning_troskel_403()', 'public.zeus_utredning_agarfraga_269(uuid)', 'public.zeus_stoppvakt()'] loop
    if to_regprocedure(f) is null then
      raise exception '406: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_agarbeslut_routning()'::regprocedure)
       <> '5420bd72df9e139a8c6d9820d4ca0c5d' then
    raise exception '406: zeus_agarbeslut_routning har ändrats sedan 253; ingenting ändrat';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_arende_oppna(jsonb)'::regprocedure)
       <> '76969530552bfdca8846fd3af2d2e343' then
    raise exception '406: zeus_arende_oppna har ändrats sedan 253; ingenting ändrat';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_agarko_undantag_404(text,text,numeric)'::regprocedure)
       <> '2f6d34199dfbbaa072115790d84dad6e'
     or (select md5(prosrc) from pg_proc where oid = 'public.zeus_agarko_svep_404()'::regprocedure)
       <> 'fa18771c28116f09e30f6d711104c329' then
    raise exception '406: 404:s undantag eller svep har ändrats; ingenting ändrat';
  end if;
  if (select md5(prosrc) from pg_proc where oid = 'public.zeus_avstamning_troskel_403()'::regprocedure)
       <> 'f4fbf63752b37d95927b2f3f5630fa17' then
    raise exception '406: 403:s tröskel har ändrats; ingenting ändrat';
  end if;
  -- Stoppvaktens reservregel finns, och budget, nyckel, riktning och nödstopp har egna regler före den.
  select min(r.prioritet) into v_prio from public.zeus_beslut_regel r
   where r.fragat_av = 'stoppvakt' and r.falt = 'alla' and r.monster is null and r.ny_kategori = 'aterupptagning'
     and r.aktiv;
  if v_prio is null then
    raise exception '406: stoppvaktens reservregel (aterupptagning) saknas i zeus_beslut_regel; ingenting ändrat';
  end if;
  foreach f in array array['budget_over_mandat', 'projektstart', 'nyckel', 'riktning', 'nodstopp'] loop
    if not exists (select 1 from public.zeus_beslut_regel r where r.fragat_av = 'stoppvakt' and r.ny_kategori = f
                     and r.aktiv and r.prioritet < v_prio) then
      raise exception '406: stoppvaktens regel för % före reservregeln saknas; ingenting ändrat', f;
    end if;
  end loop;
  foreach f in array array['zeus_agarbeslut.regel_id', 'zeus_agarbeslut.rekommendation', 'zeus_agarbeslut.svar',
      'zeus_arende.lost_av', 'zeus_arende.antal', 'zeus_utredning.orsak', 'zeus_utredning.task_id', 'agent_tasks.error',
      'zeus_moln_korningar.okvitterad_at_315', 'zeus_moln_korningar.kostnad_sek'] loop
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = split_part(f, '.', 1)
                      and column_name = split_part(f, '.', 2)) then
      raise exception '406: kräver kolumnen %; ingenting ändrat', f;
    end if;
  end loop;
end
$kontroll406$;

-- ================================================================ 1. två rader i 404:s klasstabell
insert into public.zeus_agarko_klass (bunt_prefix, klass, motivering, ansvarig, avstamning_403, agarens_arende, nasta_atgard) values
  ('agarko406-utredning', 'teknisk',
   '269:s utredningskort med reservmallen (manuell rättning av Codex, inga budgetändringar) för ett tekniskt stopp utan kostnad (406).',
   'codex', false, false,
   'Läs utredningens ärende (bunten), rätta orsaken med nytt testbevis och stäng ärendet; budget, nycklar och riktning går till ägaren som förut.'),
  ('agarko406-stoppvakt', 'teknisk',
   'Stoppvaktens kort om en del som står still, där ja bara väljer modell igen och släpper ett omförsök, utan kostnad (406).',
   'claude', false, false,
   'Välj modell igen för projektets planerade order och släpp väntande omförsök (som stoppvaktens ja: zeus_byggorder_omval), eller utred varför delen står still.');

-- ================================================================ 2. klassningen
create function public.zeus_agarko_kort_406(p_id uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  b zeus_agarbeslut;
  a zeus_arende;
  r zeus_beslut_regel;
  v_kostnad numeric;
begin
  select * into b from zeus_agarbeslut where id = p_id;
  if b.id is null or b.status <> 'vantar' or b.svar is not null or coalesce(b.kostnad_sek, 0) <> 0 then
    return null;
  end if;
  -- 404:s undantag: kategorierna som alltid är ägarens och en kostnad (bunten utelämnas, så inget prefix gäller).
  if zeus_agarko_undantag_404(null, b.kategori, b.kostnad_sek) then
    return null;
  end if;

  if b.bunt ~ '^utredning269:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    -- 269:s reservmall: kategori riktning med exakt de texter 269 skriver när utredningen varken gällde budget eller
    -- nyckel. Ett svar sparar bara ett prioriteringsbeslut; inga uppdrag, modellförsök eller budgetändringar.
    if b.fragat_av is distinct from 'zeus' or b.kategori is distinct from 'riktning'
       or b.rekommendation is distinct from
          'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.'
       or b.vid_ja is distinct from
          'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.' then
      return null;
    end if;
    select * into a from zeus_arende where id = substring(b.bunt from 14)::uuid;
    if a.id is null or a.status not in ('oppen', 'pagar') or a.klass not in ('incident', 'arbete')
       or coalesce(a.nasta_atgard, '') like 'Behöver ägaren%' then
      return null;
    end if;
    if a.kalla in ('stoppvakt', 'beteendevakt', 'merge_vakt') then
      if a.ansvarig not in ('zeus', 'claude', 'codex') then
        return null;
      end if;
    elsif a.kalla = 'moln_okvitterad' then
      -- 315: en körning utan GitHub-kvitto är redan bokförd på sitt tak (den övre gränsen); att kontrollera körningarna
      -- är bokföring, som 404:s avstämning, och bara när ärendets samlade kostnad ligger under 403:s ägartröskel. 315
      -- öppnar ärendet med en fast signatur, så zeus_arende_oppna räknar upp antal och skriver över underlaget med den
      -- senaste körningen. Kostnaden räknas därför konservativt som det högsta av antal gånger den senaste körningens
      -- tak och summan av de körningar utan kvitto som bokförts sedan ärendet öppnades. Saknas belopp eller antal
      -- stannar kortet hos ägaren.
      if coalesce(a.underlag ->> 'kostnad_sek', '') !~ '^[0-9]+(\.[0-9]+)?$' or coalesce(a.antal, 0) < 1 then
        return null;
      end if;
      v_kostnad := greatest(a.antal * (a.underlag ->> 'kostnad_sek')::numeric,
                            coalesce((select sum(m.kostnad_sek) from zeus_moln_korningar m
                                       where m.okvitterad_at_315 >= a.skapad_at), 0));
      if v_kostnad >= zeus_avstamning_troskel_403() then
        return null;
      end if;
    else
      return null;
    end if;
    if exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.orsak in ('budget', 'nyckel', 'riktning'))
       or exists (select 1 from zeus_utredning u join agent_tasks t on t.id = u.task_id
                   where u.arende_id = a.id and t.error like '%insufficient_balance%') then
      return null;
    end if;
    return 'agarko406-utredning';
  end if;

  if b.fragat_av = 'stoppvakt' and b.kategori = 'aterupptagning' then
    if b.bunt is not null or b.beslutsklass is distinct from 'agaratgard'
       or b.rekommendation is distinct from 'Ja – starta delen'
       or b.vid_ja is distinct from
          'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.' then
      return null;
    end if;
    -- Regeln som 253 valde är stoppvaktens reservregel, och budget, nyckel, riktning och nödstopp har egna regler före
    -- den: ett kort som når reservregeln gäller inget av dem.
    select * into r from zeus_beslut_regel where id = b.regel_id;
    if r.id is null or r.fragat_av is distinct from 'stoppvakt' or r.falt <> 'alla' or r.monster is not null
       or r.ny_kategori is distinct from 'aterupptagning' then
      return null;
    end if;
    if (select count(distinct x.ny_kategori) from zeus_beslut_regel x
         where x.fragat_av = 'stoppvakt' and x.aktiv and x.prioritet < r.prioritet
           and x.ny_kategori in ('budget_over_mandat', 'projektstart', 'nyckel', 'riktning', 'nodstopp')) <> 5 then
      return null;
    end if;
    return 'agarko406-stoppvakt';
  end if;
  return null;
end $$;

-- ================================================================ 3. kortet blir ett ärende
create function public.zeus_agarko_dolj_406(p_id uuid)
returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
declare
  b zeus_agarbeslut;
  k zeus_agarko_klass;
  v_nyckel text;
  v_sig text;
  v_underlag jsonb;
begin
  select * into b from zeus_agarbeslut where id = p_id for update;
  v_nyckel := zeus_agarko_kort_406(p_id);
  if v_nyckel is null then
    return null;
  end if;
  select * into k from zeus_agarko_klass where bunt_prefix = v_nyckel and klass = 'teknisk';
  if k.bunt_prefix is null then
    return null;
  end if;
  if v_nyckel = 'agarko406-utredning' then
    v_sig := 'agarko404:' || b.bunt;
    v_underlag := jsonb_build_object('prefix', 'utredning269', 'del', substring(b.bunt from 14));
  else
    v_sig := 'agarko406:stoppvakt:' || coalesce(b.project_id::text, b.id::text);
    v_underlag := jsonb_build_object('prefix', v_nyckel, 'kort_skapad_at', b.skapad_at);
  end if;
  update zeus_agarbeslut
     set status = 'omklassificerad', beslutsklass = 'teknisk', omklassificerad_at = now(),
         omklassificerad_skal = left('Teknisk enligt spärrättningen 406 (' || v_nyckel || '): frågan blev ett ärende hos '
                                     || k.ansvarig || ', ingen ägarfråga.', 500)
   where id = p_id and status = 'vantar' and svar is null;
  if not found then
    return null;
  end if;
  return zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'agarko_sparr', 'signatur', left(v_sig, 200),
    'rubrik', left(b.rubrik, 200),
    'beskrivning', left(coalesce(b.forklaring, b.rubrik), 4000),
    'ansvarig', k.ansvarig,
    'nasta_atgard', k.nasta_atgard,
    'project_id', b.project_id,
    'underlag', v_underlag || jsonb_build_object('agarbeslut_id', b.id, 'bunt', b.bunt, 'klass', k.klass,
                                                 'fragat_av', b.fragat_av, 'kategori', b.kategori,
                                                 'regel_id', b.regel_id, 'kostnad_sek', b.kostnad_sek,
                                                 'kalla', 'spärrättningen 406')));
end $$;

-- ================================================================ 4. svepet
create function public.zeus_agarko_svep_406()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  q record;
  n integer := 0;
begin
  for q in select b.id from zeus_agarbeslut b
            where b.status = 'vantar' and b.svar is null
              and (b.bunt like 'utredning269:%' or (b.fragat_av = 'stoppvakt' and b.kategori = 'aterupptagning'))
            order by b.skapad_at loop
    begin
      if zeus_agarko_dolj_406(q.id) is not null then
        n := n + 1;
      end if;
    exception when others then
      -- Högst en händelse per kort och dygn: svepet går var 15:e minut.
      if not exists (select 1 from agent_events e where e.event_type = 'agarko406_fel'
                       and e.data ->> 'agarbeslut_id' = q.id::text and e.created_at > now() - interval '1 day') then
        insert into agent_events (event_type, data)
        values ('agarko406_fel', jsonb_build_object('agarbeslut_id', q.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      end if;
    end;
  end loop;
  -- Ett stoppvaktsärende är avklarat när projektet har rört sig efter kortet (stoppvaktens egen regel för sina frågor)
  -- eller inte längre är aktivt.
  update zeus_arende a
     set status = 'lost', stangd_at = now(), uppdaterad_at = now(), lost_av = a.ansvarig,
         utfall = left('Svep 406: projektet rörde sig efter kortet eller är inte längre aktivt; löst av ' || a.ansvarig || '.', 2000)
   where a.kalla = 'agarko_sparr' and a.status in ('oppen', 'pagar') and a.underlag ->> 'prefix' = 'agarko406-stoppvakt'
     and a.project_id is not null and a.ansvarig in ('zeus', 'claude', 'codex', 'agaren')
     and (exists (select 1 from agent_tasks x where x.projekt_id = a.project_id
                    and x.created_at > (a.underlag ->> 'kort_skapad_at')::timestamptz)
          or exists (select 1 from zeus_moln_korningar m join zeus_byggorder o on o.id = m.byggorder_id
                      where o.project_id = a.project_id and m.begard_at > (a.underlag ->> 'kort_skapad_at')::timestamptz)
          or exists (select 1 from board_projects p where p.id = a.project_id
                      and (p.status <> 'aktiv' or p.phase in ('Pausat', 'Avvecklat'))));
  return n;
end $$;

do $cron406$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-agarko-svep-406', '8,23,38,53 0,3-23 * * *', $c$select zeus_agarko_svep_406()$c$);
  end if;
end $cron406$;

revoke all on function public.zeus_agarko_kort_406(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarko_dolj_406(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_agarko_svep_406() from public, anon, authenticated, service_role;

-- ================================================================ 5. självtestet
-- Fixturerna läggs i ett block som alltid rullas tillbaka (mönstret från 262); resultaten samlas i variabler, som
-- överlever återrullningen. 404:s spärr släpper igenom raderna, eftersom anropsstacken har en självtestsram.
create function public.zeus_selftest_agarko_406()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $test406$
declare
  v_t text[] := '{}';
  v_o boolean[] := '{}';
  v_d text[] := '{}';
  v_a uuid;
  v_ar uuid;
  v_u uuid;
  v_uk uuid;
  v_ub uuid;
  v_ur uuid;
  v_am uuid;
  v_um uuid;
  v_s uuid;
  v_sb uuid;
  v_sk uuid;
  v_c uuid;
  v_p uuid;
  v_x uuid;
  v_ok boolean;
  v_fel text;
  i int;
begin
  begin
    insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
    values ('incident', 'stoppvakt', 'selftest406:tekniskt', 'Självtest 406: tekniskt stopp',
            'Utredningen gav inget godkänt resultat inom försöksgränsen.', 'zeus', 'Utred stoppet')
    returning id into v_a;
    insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
    values ('incident', 'stoppvakt', 'selftest406:riktning', 'Självtest 406: riktning', 'Utredningen gällde riktningen.',
            'agaren', 'Behöver ägaren (261, riktning): självtest 406')
    returning id into v_ar;
    -- En körning utan kvitto som har upprepats: 2,40 kr per körning men 3 × 2,40 = 7,20 kr totalt, över tröskeln 5 kr.
    insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, antal, underlag)
    values ('incident', 'moln_okvitterad', 'selftest406:moln', 'Självtest 406: körningar utan kvitto',
            'Taket per körning, 2.40 kr, är bokfört.', 'agaren',
            'Kontrollera i GitHub Actions om körningen startade och vad den kostade.', 3,
            '{"orsak": "start_uteblev", "kostnad_sek": 2.4}')
    returning id into v_am;
    -- Utredningskort: tekniskt, med kostnad, budgetmallen och ett ärende med ägarens riktning.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                                 bunt, kostnad_sek)
    values ('ovrigt', 'Självtest 406: utredning', 'Ärende för självtestet. 2 misslyckade försök.',
            'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.',
            'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
            'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.', 'zeus', 'hog', 'riktning',
            'utredning269:' || v_a, null)
    returning id into v_u;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                                 bunt, kostnad_sek)
    values ('ovrigt', 'Självtest 406: utredning med kostnad', 'Ärende för självtestet med en kostnad.',
            'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.',
            'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
            'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.', 'zeus', 'hog', 'riktning',
            'utredning269:' || v_a, 3)
    returning id into v_uk;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                                 bunt)
    values ('ovrigt', 'Självtest 406: utredning om taket', 'Det gemensamma månadstaket stoppade utredningen.',
            'Ta ställning till det gemensamma taket eller behåll stoppet. Ett ja här ändrar ingen budget.',
            'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
            'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.', 'zeus', 'hog', 'budget_over_mandat',
            'utredning269:' || v_a)
    returning id into v_ub;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                                 bunt)
    values ('ovrigt', 'Självtest 406: utredning om riktningen', 'Utredningen kräver en ägaråtgärd.',
            'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.',
            'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
            'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.', 'zeus', 'hog', 'riktning',
            'utredning269:' || v_ar)
    returning id into v_ur;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                                 bunt)
    values ('ovrigt', 'Självtest 406: utredning om körningar utan kvitto', 'Utredningen kräver en ägaråtgärd.',
            'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.',
            'Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
            'Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.', 'zeus', 'hog', 'riktning',
            'utredning269:' || v_am)
    returning id into v_um;
    -- Stoppvaktskort: omförsök, budgeten och omförsök med kostnad.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kostnad_sek)
    values ('ovrigt', 'Projektet står still: Självtest 406', E'Rekommendation: Ja – starta delen.\nVarför: delen väntar på ett omförsök.',
            'Ja – starta delen',
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.', 'stoppvakt', 'hog', null)
    returning id into v_s;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet)
    values ('ovrigt', 'Projektet står still: Självtest 406 budget', E'Rekommendation: Nej – höj budgeten i Styrning först.\nVarför: byggbudgeten räcker inte.',
            'Nej – höj budgeten i Styrning först',
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.', 'stoppvakt', 'hog')
    returning id into v_sb;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kostnad_sek)
    values ('ovrigt', 'Projektet står still: Självtest 406 kostnad', E'Rekommendation: Ja – starta delen.\nVarför: delen väntar.',
            'Ja – starta delen',
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.', 'stoppvakt', 'hog', 2)
    returning id into v_sk;
    -- Cockpitens skyddade merge och planens ja.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, rekommendation, vid_ja, vid_nej, fragat_av, prioritet, kategori,
                                 bunt, pr_nummer)
    values ('ovrigt', 'Skyddad merge: #1 Självtest 406', 'Skyddad ändring i självtestet.', 'Läs underlaget och svara.',
            'Ditt ja sparas för denna head.', 'Ingen merge beställs.', 'cockpit_atgard', 'normal', 'mandat',
            'cockpit272:1:' || repeat('a', 40), 1)
    returning id into v_c;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet, kostnad_sek)
    values ('ovrigt', 'Godkänn byggplanen för Självtest 406 (version 1)', 'Planen i tre delar för självtestet.',
            'Planen godkänns direkt i exakt den här versionen.', 'Planen avslås.', 'zeus', 'normal', 6)
    returning id into v_p;

    -- Varje anrop görs i en egen sats: en sats ser inte rader som en funktion i samma sats skriver.
    v_x := zeus_agarko_dolj_406(v_u);
    v_o := v_o || (v_x is not null
      and exists (select 1 from zeus_agarbeslut where id = v_u and status = 'omklassificerad' and beslutsklass = 'teknisk')
      and not exists (select 1 from zeus_beslutsko where id = v_u)
      and exists (select 1 from zeus_arende a where a.kalla = 'agarko_sparr' and a.signatur = 'agarko404:utredning269:' || v_a
                    and a.ansvarig = 'codex' and a.status = 'oppen' and a.underlag ->> 'prefix' = 'utredning269'
                    and a.underlag ->> 'del' = v_a::text and a.underlag ->> 'agarbeslut_id' = v_u::text));
    v_t := v_t || 'Tekniskt utredningskort döljs'::text;
    v_d := v_d || 'Reservmallen för ett tekniskt stopp utan kostnad blir ett ärende hos codex med 404:s signatur och underlag'::text;

    v_ok := zeus_agarko_dolj_406(v_uk) is null;
    v_ok := v_ok and zeus_agarko_dolj_406(v_ub) is null;
    v_ok := v_ok and zeus_agarko_dolj_406(v_ur) is null;
    v_ok := v_ok and zeus_agarko_dolj_406(v_um) is null;
    v_o := v_o || (v_ok
      and (select count(*) from zeus_agarbeslut where id in (v_uk, v_ub, v_ur, v_um) and status = 'vantar') = 4
      and not exists (select 1 from zeus_arende where kalla = 'agarko_sparr'
                        and signatur in ('agarko404:utredning269:' || v_ar, 'agarko404:utredning269:' || v_am)));
    v_t := v_t || 'Utredningskort med kostnad, budget eller ägarens riktning stannar'::text;
    v_d := v_d || 'Kostnad 3 kr, kategori budget_over_mandat, ett ärende med "Behöver ägaren (261, riktning)" och tre körningar utan kvitto (7,20 kr totalt, 2,40 kr var) väntar kvar'::text;

    v_ok := exists (select 1 from zeus_agarbeslut b join zeus_beslut_regel r on r.id = b.regel_id
                     where b.id = v_s and b.kategori = 'aterupptagning' and r.ny_kategori = 'aterupptagning');
    v_x := zeus_agarko_dolj_406(v_s);
    v_o := v_o || (v_ok and v_x is not null
      and exists (select 1 from zeus_agarbeslut where id = v_s and status = 'omklassificerad')
      and exists (select 1 from zeus_arende a where a.kalla = 'agarko_sparr' and a.signatur = 'agarko406:stoppvakt:' || v_s
                    and a.ansvarig = 'claude' and a.underlag ->> 'prefix' = 'agarko406-stoppvakt'));
    v_t := v_t || 'Stoppvaktens omförsök döljs'::text;
    v_d := v_d || 'Reservregeln (aterupptagning) med ja = modellval och omförsök blir ett ärende hos claude'::text;

    v_ok := zeus_agarko_dolj_406(v_sb) is null;
    v_ok := v_ok and zeus_agarko_dolj_406(v_sk) is null;
    v_o := v_o || (v_ok
      and (select kategori from zeus_agarbeslut where id = v_sb) is distinct from 'aterupptagning'
      and (select count(*) from zeus_agarbeslut where id in (v_sb, v_sk) and status = 'vantar') = 2);
    v_t := v_t || 'Stoppvaktens budgetkort stannar'::text;
    v_d := v_d || '"Nej – höj budgeten" (253:s budgetregel) och ett omförsök med kostnad 2 kr väntar kvar'::text;

    v_ok := zeus_agarko_kort_406(v_c) is null and zeus_agarko_kort_406(v_p) is null;
    v_ok := v_ok and zeus_agarko_dolj_406(v_c) is null;
    v_ok := v_ok and zeus_agarko_dolj_406(v_p) is null;
    v_o := v_o || (v_ok
      and (select count(*) from zeus_agarbeslut where id in (v_c, v_p) and status = 'vantar') = 2);
    v_t := v_t || 'Cockpit och planens ja rörs inte'::text;
    v_d := v_d || 'Skyddad merge (cockpit272) och planens ja (utan bunt, med kostnad) väntar kvar'::text;

    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then
      v_fel := left(sqlerrm, 300);
    end if;
  end;
  if v_fel is not null then
    v_t := v_t || 'Fixturerna'::text;
    v_o := v_o || false;
    v_d := v_d || ('Provet föll: ' || v_fel);
  end if;

  v_t := v_t || 'Klassraderna'::text;
  v_o := v_o || ((select count(*) from zeus_agarko_klass where bunt_prefix in ('agarko406-utredning', 'agarko406-stoppvakt')
                    and klass = 'teknisk') = 2
    and (select ansvarig from zeus_agarko_klass where bunt_prefix = 'agarko406-utredning') = 'codex'
    and (select ansvarig from zeus_agarko_klass where bunt_prefix = 'agarko406-stoppvakt') = 'claude'
    and zeus_agarko_prefix_404('utredning269:x') = 'utredning269');
  v_d := v_d || 'Två tekniska rader (codex och claude); 404:s rader och prefix är orörda'::text;

  v_t := v_t || 'Rättigheter'::text;
  v_o := v_o || (not has_function_privilege('anon', 'public.zeus_agarko_kort_406(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_agarko_kort_406(uuid)', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_agarko_kort_406(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_agarko_dolj_406(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_agarko_dolj_406(uuid)', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_agarko_dolj_406(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.zeus_agarko_svep_406()', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_agarko_svep_406()', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_agarko_svep_406()', 'execute')
    and not has_function_privilege('anon', 'public.zeus_selftest_agarko_406()', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_selftest_agarko_406()', 'execute'));
  v_d := v_d || 'Inget nytt kan köras av anon, authenticated eller service_role (självtestet bara av service_role)'::text;

  v_t := v_t || '404:s självtest är grönt'::text;
  v_o := v_o || (not exists (select 1 from zeus_selftest_agarko_404() s where s.ok is not true));
  v_d := v_d || 'zeus_selftest_agarko_404 har inget rött fall'::text;

  for i in 1 .. coalesce(array_length(v_t, 1), 0) loop
    test := v_t[i];
    ok := coalesce(v_o[i], false);
    detalj := v_d[i];
    return next;
  end loop;
end $test406$;
revoke all on function public.zeus_selftest_agarko_406() from public, anon, authenticated;
grant execute on function public.zeus_selftest_agarko_406() to service_role;
do $sjalvtest406$
begin
  if exists (select 1 from public.zeus_selftest_agarko_406() where ok is not true) then
    raise exception '406: självtestet är inte grönt efter installationen: %',
      (select string_agg(test, ', ') from public.zeus_selftest_agarko_406() where ok is not true);
  end if;
end $sjalvtest406$;
