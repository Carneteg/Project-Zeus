-- 339: en stoppad del stoppar aldrig ett projekt tyst.
--
-- Tobias 2026-11-19 cirka 16:10 CET: "Tillse och säkerställ att zeus förstår sin roll att fördela och följa upp och
-- tillse att alla projekten kan arbeta 24h med tillgängliga AI modeller."
--
-- Läget i drift 2026-11-19 (bara SELECT): Zeus egen cell (plan v5) och Polymorphic (plan v5) har stått still sedan
-- 2026-11-07. Tre ordrar ligger som stoppad: Zeus del 2 (96d8216e, tre försök med anthropic/claude-sonnet-5-5, ägarens
-- modellval 346), Zeus del 3 (15c3c0e1, moonshot/kimi-k3) och Polymorphic del 1 (cb4dab96, 251:s utredningsorder med
-- moonshot/kimi-k3 efter tre underkända försök med anthropic/claude-sonnet-5-5). Alla tre stoppades på samma sätt:
-- uppdraget fastnade i felkön, stoppvaktens fråga "Zeus har stannat" rekommenderade "Nej – avfärda och be Claude
-- utreda", ägaren svarade nej, 197:s zeus_stoppvakt_svar avbröt uppdraget och 188:s zeus_byggorder_folj_uppdrag satte
-- ordern som stoppad. Ingen kod lägger då en ny order eller en ny fråga, och 229:s zeus_byggorder_nasta och 332:s
-- zeus_moln_nasta_bygge startar ingen del i en plan med en stoppad order. Stoppvaktens fråga "Projektet har inget nästa
-- steg" (208) kom varje dygn, men ett ja ger bara ett nytt planeringsuppdrag (Zeus: nekat, inget JSON-block; Polymorphic:
-- misslyckad, baslinjen väntar på Proceed), aldrig något om den stoppade delen.
--
-- 339 ändrar (inga nya rättigheter, inga nya inställningar, inga nya tak):
--   1. Annan modellfamilj. Stoppvakten (svepet zeus_stopp_svep_339, anropat i zeus_stoppvakt) tar varje aktivt stopp:
--      den stoppade ordern är delens senaste order i en godkänd plan i ett aktivt projekt. Tillåter
--      zeus_stopp_forsok_hinder_339 det, läggs exakt ett nytt försök per del med 251:s väg: ordern blir underkänd och
--      zeus_nasta_atgard_utredningsorder lägger en utredningsorder, som förbedömningen (279/280) bygger med en annan
--      leverantör än de som har misslyckats i kedjan (zeus_nasta_atgard_leverantorer). Ingen egen rankning. Hinder:
--      nödstopp, bygge.utredning_max 0 (avstängt), redan ett 339-försök för delen, delen har redan haft 251:s utredning
--      (zeus_nasta_atgard_antal mot bygge.utredning_max, samma räkning som 251), ägarens modellval för kedjan (210),
--      molnbyggen av, orderns budget över bygge.order_max_sek eller över byggplanens återstod, ingen underkänd familj,
--      eller ingen annan familj (inte misslyckad och inte redan byggare i delens kedja) med en modell som
--      zeus_modell_valbar godtar för orderns klass (fungerande nyckel, verifierad anropsväg, 279).
--   2. Ägarens svar gäller. En fråga om samma del styr (zeus_stopp_agarsvar_339): 185:s "Byggorder stoppad"
--      (granskningen; i drift utan project_id) och stoppvaktens fråga om ett av delens uppdrag. Väntar en sådan fråga gör
--      339 inget. Annars gäller den senast besvarade som ställdes efter delens senaste order: ägarens nej på "Byggorder
--      stoppad" ger ingen åtgärd (delen ligger kvar stoppad); ett ja ger inget försök, och eftersom ja:et inte har någon
--      verkställare (253 regel 44) öppnas ett ärende hos Claude, en gång (R4). Stoppvaktens nej ("avfärda och be Claude
--      utreda") är själva stoppet och tas av 339 som i punkt 1 och 3.
--   3. Fråga bara när ett ja går att verkställa. Går inget försök (eller stoppas även det) ställs en fråga via
--      zeus_agarbeslut_skapa_v2 med två alternativ, ja och nej: "Ja: Zeus föreslår en ny plan där delen delas upp eller
--      tas bort" och "Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning". Ägarens
--      ja lägger ett planeringsuppdrag (samma väg som 208:s ja) där planeraren får föreslå att delen delas upp eller tas
--      bort. Kan ett ja inte verkställas i dag (zeus_stopp_ja_hinder_339: Zeus egen cell, där planeraren saknar källa
--      enligt 327, eller ett projekt utan godkänd baslinje enligt zeus_startklar_332) ställs ingen fråga: ett ärende
--      öppnas hos Claude (zeus_arende_oppna, kalla stoppad_del, ansvarig claude, klass arbete, så att ingen modell utreder
--      det automatiskt) och säger exakt varför. Ett tekniskt fel i försöket blir också ett sådant ärende, aldrig en fråga.
--      Samma fråga ställs aldrig två gånger (unikt index på bunten stopp339:<plan>:<del> för frågor som inte är
--      inaktuella), och samma ärende öppnas en gång per stoppad order.
--   4. Ett tillfälligt hinder låser inte delen. Väntar 339:s fråga om delen (eller är dess hinderärende öppet), har inget
--      339-försök gjorts och har hindret försvunnit (molnet är på igen, en familj är valbar igen), görs försöket och
--      frågan blir inaktuell (ärendet stängs).
--   5. Ingen dubbel fråga om samma stillastånd. När 339 tar ett stopp blir stoppvaktens väntande fråga "Projektet har
--      inget nästa steg" (208) för projektet inaktuell, och stoppvaktens del c) frågar inte om nästa steg medan ett
--      ärende om en stoppad del är öppet i projektet.
--   6. Oberoende delar fortsätter. Anger planen beroenden (beror_pa på varje del, zeus_byggplan_beroenden_angivna_339)
--      startar zeus_byggorder_nasta och zeus_moln_nasta_bygge delar vars beroenden är godkända trots en stoppad del;
--      projektläget visar en sådan planerad del som på tur. Utan angivna beroenden står hela planen som förut.
--   7. Stillastående syns. zeus_stillastaende_339 (i zeus_stoppvakt) öppnar ett informationsärende hos ägaren
--      (zeus_arende_oppna, källa stillastaende_vakt) för ett aktivt projekt med godkänd plan där inget uppdrag eller
--      ingen körning pågår, inget väntar i beslutskön och inget ärende är öppet, och där inget har hänt på 6 timmar.
--      Ärendet stängs när projektet rör sig igen. Ingen modell utreder det (klass info, 261/284).
--   8. Svepet tar pg_advisory_xact_lock, så att två svep samtidigt inte frågar dubbelt, och räknar ut hindret inne i
--      felhanteringen per rad: ett fel i en rad blir händelsen stopp339_fel och stoppar inte svepet.
--
-- Källkontroll före allt: de fyra funktioner som ändras (zeus_byggorder_nasta, zeus_moln_nasta_bygge, zeus_stoppvakt
-- och zeus_projektens_lage) har driftens md5(pg_get_functiondef), lästa med SELECT i drift 2026-11-19 och lika med
-- PG16-kedjan, eller redan 339:s. Ändringen är exakta textersättningar (som 306), så ägare, ACL, säkerhet,
-- volatilitet och search_path står kvar; det prövas efteråt.
-- Driftordning: kräver 229, 251, 253, 270, 279, 306, 313, 327, 332 och 333 (i drift).
-- Självtest: zeus_selftest_stopp_339() (rullas tillbaka). Prov: tests/db/stopp_339.sh (i tests/db/selftest.sh) och
-- tests/test_migration_339.py. Återställning: supabase/rollback/339_stopp_aldrig_tyst.sql (körs med psql -1).
-- Drift-ja: Tobias, bundet till filens sha256 i DRIFT_JA.json (inte i den här ändringen).

-- ================================================================ 1. källkontroll
do $kalla339$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_byggorder_nasta(uuid)', '7515edd3621ddfbecab5c218d2c0e7ec', '81a0b1011269741272647e47a916481b'),
      ('public.zeus_moln_nasta_bygge()', '3a182e8f62c6790454a9a3238fd73af0', '8c84f95fa90d6a5b9e962466565100f7'),
      ('public.zeus_stoppvakt()', '12abfdcaac3cadaf3f31cd8f391d0b14', 'b5c6150bc7c662fe73ad89473dfcf60c'),
      ('public.zeus_projektens_lage()', '1f5cc10b960f534e6ca22f30b9219198', '89ac6e4d2c67a6ce147d6ee48f5a73e1')
    ) x(sig, drift, ny) loop
    if to_regprocedure(r.sig) is null then
      raise exception 'zeus_spärr: 339 kräver % (229, 270/306, 313, 332). Ingenting ändrat.', r.sig;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.sig)));
    if v is distinct from r.drift and v is distinct from r.ny then
      raise exception 'zeus_spärr: 339: % har en okänd definition (md5 %). Ingenting ändrat.', r.sig, v;
    end if;
  end loop;
  if to_regprocedure('public.zeus_nasta_atgard_utredningsorder(uuid,uuid,text,text)') is null
     or to_regprocedure('public.zeus_nasta_atgard_leverantorer(uuid)') is null
     or to_regprocedure('public.zeus_nasta_atgard_antal(uuid)') is null
     or to_regprocedure('public.zeus_byggorder_agarval(uuid)') is null
     or to_regprocedure('public.zeus_modell_valbar(text,text,text)') is null
     or to_regprocedure('public.zeus_agarbeslut_skapa_v2(jsonb)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regprocedure('public.zeus_byggplan_planeringsmal(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_repo_orsak(uuid)') is null
     or to_regprocedure('public.zeus_nasta_plan_hinder(uuid)') is null
     or to_regprocedure('public.zeus_byggdel_beroenden_klara(uuid,jsonb)') is null
     or to_regprocedure('public.zeus_startklar_332(uuid)') is null
     or to_regclass('public.zeus_beslutsko') is null then
    raise exception 'zeus_spärr: 339 kräver 251, 253, 279, 327 och 332 (utredningsordern, modellvalet, beslutskön, ärendena, planerarens källa och baslinjen). Ingenting ändrat.';
  end if;
end $kalla339$;

-- ================================================================ 2. hjälpare
-- Planen anger beroenden: varje del har beror_pa som en lista (212). Annars är planen sekventiell (del n väntar på n-1).
-- case i stället för and: SQL lovar ingen ordning för and, och jsonb_array_length och jsonb_array_elements felar för
-- annat än en lista (Gemini på #907). Null, ett objekt eller en skalär ger false.
create or replace function public.zeus_byggplan_beroenden_angivna_339(p_delar jsonb)
returns boolean language sql immutable set search_path = public as $$
  select case when jsonb_typeof(p_delar) is distinct from 'array' then false
              when jsonb_array_length(p_delar) = 0 then false
              else not exists (select 1 from jsonb_array_elements(p_delar) d
                                where jsonb_typeof(d) is distinct from 'object'
                                   or jsonb_typeof(d -> 'beror_pa') is distinct from 'array') end
$$;
revoke all on function public.zeus_byggplan_beroenden_angivna_339(jsonb) from public, anon, authenticated, service_role;

-- Bunten för frågan om en dels stopp: en fråga per plan och del (en ny bara när den förra har blivit inaktuell).
create or replace function public.zeus_stopp_bunt_339(p_plan uuid, p_del int)
returns text language sql immutable set search_path = public as $$
  select 'stopp339:' || p_plan::text || ':' || p_del::text
$$;
revoke all on function public.zeus_stopp_bunt_339(uuid, int) from public, anon, authenticated, service_role;

-- Samma fråga ställs aldrig två gånger, inte heller av två svep samtidigt: högst en fråga per bunt som inte är inaktuell.
create unique index if not exists zeus_agarbeslut_stopp339_en_fraga on public.zeus_agarbeslut (bunt)
  where bunt like 'stopp339:%' and status <> 'inaktuell';

-- Projektet rör sig: ett uppdrag väntar eller pågår (i projektet eller ett textläge som bär projektets eller planens
-- id), en molnkörning är begärd eller startad, eller något väntar på ägaren i beslutskön (samma källa som Hem och 308).
create or replace function public.zeus_projekt_ror_sig_339(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_tasks x
                  where x.status in ('pending', 'claimed', 'running', 'waiting_approval')
                    and (x.projekt_id = p_projekt
                         or x.goal like '[TEXTLÄGE] [%' || p_projekt::text || ']%'
                         or exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt
                                      and x.goal like '[TEXTLÄGE] [OMPLANERA ' || b.id::text || ']%')))
      or exists (select 1 from zeus_moln_korningar k
                   left join zeus_byggorder o on o.id = k.byggorder_id
                   left join agent_tasks x on x.id = k.task_id
                  where k.status in ('begard', 'startad') and (o.project_id = p_projekt or x.projekt_id = p_projekt))
      or exists (select 1 from zeus_beslutsko k where k.project_id = p_projekt)
$$;
revoke all on function public.zeus_projekt_ror_sig_339(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 3. försök med en annan modellfamilj
-- Varför 339 inte får göra ett nytt försök med en annan modellfamilj för den stoppade ordern, eller null när det får.
-- Familj = leverantör (som 251). Uteslutna: de som har misslyckats i kedjan (zeus_nasta_atgard_leverantorer, samma
-- som förbedömningen utesluter) och de som redan har byggt i delens kedja. Klassen prövas med zeus_modell_valbar (279).
create or replace function public.zeus_stopp_forsok_hinder_339(p_order uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_agar jsonb;
  v_max numeric := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  v_utr int := least(greatest(coalesce((zeus_installning('bygge.utredning_max') #>> '{}')::int, 1), 0), 1);
  v_antal int;
  v_misslyckade text[];
  v_uteslutna text[];
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'stoppad' then
    return 'Ordern är inte stoppad.';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'Nödstoppet är på.';
  end if;
  if v_utr = 0 then
    return 'Försök med en annan modellfamilj är avstängda (bygge.utredning_max är 0).';
  end if;
  if exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok'
               and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text) then
    return 'Zeus har redan gjort sitt enda försök med en annan modellfamilj för delen, och det stoppades också.';
  end if;
  -- 251:s räkning: en del som redan har haft sin utredning (högst bygge.utredning_max per plandel) får inget 339-försök.
  v_antal := zeus_nasta_atgard_antal(o.id);
  if v_antal >= v_utr then
    return 'Zeus har redan utrett delen med en annan leverantör (251: ' || v_antal || ' utredning, högst ' || v_utr
           || ' per del enligt bygge.utredning_max).';
  end if;
  v_agar := zeus_byggorder_agarval(o.id);
  if v_agar ->> 'modell' is not null then
    return 'Ditt modellval för delen (' || coalesce(left(v_agar ->> 'leverantor', 40) || '/', '')
           || left(v_agar ->> 'modell', 80) || ') gäller; Zeus byter inte modell själv.';
  end if;
  if not coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false) then
    return 'Molnbyggen är avstängda (bygge.molnet).';
  end if;
  if o.budget_sek > v_max then
    return 'Delens budget (' || round(o.budget_sek, 2) || ' kr) är över bygge.order_max_sek (' || v_max || ' kr).';
  end if;
  if o.budget_sek > zeus_byggplan_kvar(o.project_id) then
    return 'Byggbudgeten räcker inte: delen behöver ' || round(o.budget_sek, 2) || ' kr och '
           || round(zeus_byggplan_kvar(o.project_id), 2) || ' kr återstår.';
  end if;
  v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]);
  if cardinality(v_misslyckade) = 0 then
    return 'Inget försök har underkänts av en modellfamilj (bara miljö- eller leverantörsfel), så det finns ingen familj att byta bort.';
  end if;
  select coalesce(array_agg(distinct f), '{}'::text[]) into v_uteslutna
    from (select unnest(v_misslyckade) as f
          union
          select x.bygg_leverantor from zeus_byggorder x
           where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.bygg_leverantor is not null
             and x.status in ('underkand', 'stoppad')) u;
  if not exists (select 1 from zeus_modell_formaga f
                  where f.vag = 'api' and not f.provider = any(v_uteslutna)
                    and (case when o.klass is null
                              then zeus_modell_valbar('koda-liten', f.provider, f.model)
                                   or zeus_modell_valbar('koda-stor', f.provider, f.model)
                              else zeus_modell_valbar(o.klass, f.provider, f.model) end)) then
    return 'Ingen annan modellfamilj än ' || array_to_string(v_uteslutna, ', ')
           || ' har en fungerande nyckel och klarar klassen ' || coalesce(o.klass, 'koda-liten/koda-stor') || ' just nu.';
  end if;
  return null;
end $$;
revoke all on function public.zeus_stopp_forsok_hinder_339(uuid) from public, anon, authenticated, service_role;

-- Försöket: den stoppade ordern blir underkänd och 251:s utredningsorder tar över delen (eget uppdrag, samma budget,
-- förbedömningen väljer en annan leverantör än kedjans). Kallas bara när hindret ovan är null.
create or replace function public.zeus_stopp_forsok_339(p_order uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_ny uuid;
  v_antal int;
begin
  perform zeus_byggorder_budget_las(p_order);
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'stoppad' then
    raise exception 'zeus_spärr: ordern är inte stoppad';
  end if;
  select count(*) into v_antal from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set status = 'underkand', uppdaterad_at = now(),
         utfall = left(coalesce(utfall || ' ', '') || '339: stoppet hävs; ett försök med en annan modellfamilj tar över delen.', 2000)
   where id = o.id and status = 'stoppad';
  perform set_config('zeus.byggorder_fn', '', true);
  v_ny := zeus_nasta_atgard_utredningsorder(o.id, null, 'order',
    'Del ' || o.del_nr || ' stoppades efter ' || v_antal || ' försök (339): Zeus prövar en annan modellfamilj än '
    || coalesce(nullif(array_to_string(zeus_nasta_atgard_leverantorer(o.id), ', '), ''), 'kedjans'));
  if v_ny is null then
    raise exception 'zeus_spärr: 339: utredningsordern lades inte';
  end if;
  insert into agent_events (event_type, data)
  values ('stopp339_forsok', jsonb_build_object('order', o.id, 'ny', v_ny, 'plan', o.plan_id::text, 'del_nr', o.del_nr::text,
          'project_id', o.project_id, 'misslyckade', to_jsonb(zeus_nasta_atgard_leverantorer(o.id)), 'klass', o.klass,
          'budget_sek', o.budget_sek));
  return v_ny;
end $$;
revoke all on function public.zeus_stopp_forsok_339(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. ägarens svar, ja som inte går att verkställa, ärendet
-- Varför ett ja på frågan om delen inte kan verkställas i dag, eller null när det kan. Då ställs ingen fråga.
--   Zeus egen cell: planeraren har ingen källa (327, zeus_byggplan_repo_orsak = zeus_egen_cell), och cellens
--   planeringsförslag har nekats ("svaret saknar ett JSON-block"). Utan godkänd baslinje (zeus_startklar_332) nekar 237/332
--   planeringsuppdraget.
create or replace function public.zeus_stopp_ja_hinder_339(p_projekt uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_nekade int;
  v_sedan timestamptz;
begin
  if zeus_byggplan_repo_orsak(p_projekt) = 'zeus_egen_cell' then
    select count(*), min(e.created_at) into v_nekade, v_sedan
      from agent_events e join agent_tasks x on x.id = e.task_id
     where e.event_type = 'byggplan_forslag_nekat' and coalesce(e.data ->> 'orsak', '') like '%JSON-block%'
       and x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt::text || ']%';
    return 'Zeus egen cell: planeraren kan inte läsa Zeus egen kod (327: zeus_egen_cell)'
           || case when v_nekade > 0
                   then ', och ' || v_nekade || ' planeringsförslag för cellen har nekats sedan '
                        || to_char(v_sedan at time zone 'Europe/Stockholm', 'YYYY-MM-DD') || ' (svaret saknar ett JSON-block)'
                   else '' end
           || '. Ett ja skulle ge ett betalt planeringsuppdrag utan plan.';
  end if;
  if not zeus_startklar_332(p_projekt) then
    return 'Projektets baslinje är inte godkänd (237/332), så ett planeringsuppdrag nekas: '
           || coalesce(regexp_replace(zeus_nasta_plan_hinder(p_projekt), '^[a-z_]+: ', ''),
                       'baslinjen väntar på ägarens Proceed eller Adjust') || '.';
  end if;
  return null;
end $$;
revoke all on function public.zeus_stopp_ja_hinder_339(uuid) from public, anon, authenticated, service_role;

-- Ägarens fråga om delen: 185:s "Byggorder stoppad" (granskningen; i drift utan project_id, igenkänd på rubriken och
-- "Del N underkändes") eller stoppvaktens fråga om ett av delens uppdrag (zeus_stoppvakt). En väntande fråga gäller
-- alltid; annars den senast besvarade (svar satt av ägaren, 253) som ställdes efter delens senaste order. beslut är
-- vantar, ja eller nej; kalla är granskning eller stoppvakt. Tomt objekt när ingen finns.
create or replace function public.zeus_stopp_agarsvar_339(p_order uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((
    select jsonb_build_object('id', b.id, 'kalla', q.kalla, 'status', b.status, 'svar', b.svar, 'rubrik', b.rubrik,
                              'vid_ja', b.vid_ja, 'tid', coalesce(b.besvarad_at, b.skapad_at),
                              'beslut', case when b.status = 'vantar' then 'vantar' else b.svar end)
      from zeus_byggorder o
      join lateral (
        select g.id, 'granskning'::text as kalla from zeus_agarbeslut g
         where g.fragat_av = 'zeus' and g.rubrik = left('Byggorder stoppad: ' || o.titel, 200)
           and (g.project_id = o.project_id
                or (g.project_id is null and g.forklaring like 'Del ' || o.del_nr || ' underkändes %'))
        union
        select s.agarbeslut_id, 'stoppvakt'::text from zeus_stoppvakt s
          join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and (s.order_id = x.id or s.task_id = x.task_id)
         where s.agarbeslut_id is not null) q on true
      join zeus_agarbeslut b on b.id = q.id
     where o.id = p_order
       and (b.status = 'vantar' or (b.svar is not null and b.skapad_at >= o.created_at))
     order by (b.status = 'vantar') desc, coalesce(b.besvarad_at, b.skapad_at) desc, b.id desc
     limit 1), '{}'::jsonb)
$$;
revoke all on function public.zeus_stopp_agarsvar_339(uuid) from public, anon, authenticated, service_role;

-- Ärendet hos Claude om en stoppad del, en gång per stoppad order (R4: aldrig samma sak igen). typ: hinder (inget
-- försök och ett ja kan inte verkställas), agarens_ja (ägarens ja saknar verkställare eller gav inget) eller
-- tekniskt_fel. Klass arbete och ansvarig claude: 261 utreder det inte med en modell, och det kostar inget.
create or replace function public.zeus_stopp_arende_339(p_order uuid, p_typ text, p_orsak text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  pl zeus_byggplaner;
  bp board_projects;
  v_sig text;
  v_id uuid;
  v_antal int;
  v_byggare text;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into pl from zeus_byggplaner where id = o.plan_id;
  select * into bp from board_projects where id = o.project_id;
  if o.id is null or pl.id is null or bp.id is null or p_typ is null
     or p_typ not in ('hinder', 'agarens_ja', 'tekniskt_fel') then
    raise exception 'zeus_spärr: 339: ordern, planen eller projektet saknas, eller ärendets typ är okänd';
  end if;
  v_sig := zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text;
  select a.id into v_id from zeus_arende a where a.kalla = 'stoppad_del' and a.signatur = v_sig
   order by a.skapad_at, a.id limit 1;
  if v_id is not null then
    return v_id;
  end if;
  select count(*), string_agg(distinct coalesce(x.bygg_leverantor || '/' || x.bygg_modell, 'okänd modell'), ', ')
    into v_antal, v_byggare
    from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr;
  v_id := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'stoppad_del', 'signatur', v_sig, 'ansvarig', 'claude',
    'rubrik', left('Stoppad del i ' || split_part(bp.name, ':', 1) || ': del ' || o.del_nr || ' ' || o.titel, 200),
    'beskrivning', left('Del ' || o.del_nr || ' i plan v' || pl.version || ' (' || coalesce(o.klass, 'okänd klass')
                        || ') har stoppats efter ' || v_antal || ' försök med ' || coalesce(v_byggare, 'okänd modell')
                        || '. Senaste utfall: ' || left(regexp_replace(coalesce(o.utfall, 'inget utfall'), '\s+', ' ', 'g'), 300)
                        || E'\n' || coalesce(p_orsak, 'okänd orsak'), 4000),
    'nasta_atgard', case p_typ
      when 'hinder' then 'Claude: föreslå en ny version av planen där delen delas upp eller tas bort (ägaren godkänner den), '
                         || 'eller ta upp delen med ägaren. Försvinner hindret gör Zeus försöket med en annan modellfamilj själv och stänger ärendet (339).'
      when 'agarens_ja' then 'Claude: verkställ ägarens ja, en ny version av planen där delen delas upp eller tas bort, som ägaren '
                             || 'godkänner. Zeus gör inget eget försök med delen och frågar inte igen (339).'
      else 'Claude: utred felet och lägg försöket eller frågan för hand. Zeus frågar inte ägaren om ett tekniskt fel (339).' end,
    'project_id', o.project_id, 'order_id', o.id,
    'underlag', jsonb_build_object('migration', '339', 'typ', p_typ, 'plan', o.plan_id, 'del_nr', o.del_nr, 'order', o.id,
                                   'orsak', left(coalesce(p_orsak, ''), 1000))));
  insert into agent_events (event_type, data)
  values ('stopp339_arende', jsonb_build_object('order', o.id, 'arende', v_id, 'typ', p_typ, 'plan', o.plan_id::text,
          'del_nr', o.del_nr::text, 'project_id', o.project_id));
  return v_id;
end $$;
revoke all on function public.zeus_stopp_arende_339(uuid, text, text) from public, anon, authenticated, service_role;

-- När 339 tar ett stopp gäller inte stoppvaktens väntande fråga "Projektet har inget nästa steg" (208/230/270, del c)
-- för projektet längre: den blir inaktuell, så att ägaren inte får två frågor om samma stillastånd.
create or replace function public.zeus_stopp_nasta_steg_inaktuell_339(p_order uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  n int;
begin
  select * into o from zeus_byggorder where id = p_order;
  update zeus_agarbeslut b
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = left('Zeus tar den stoppade del ' || o.del_nr || ' (339: ett försök, en fråga eller ett ärende); '
                         || 'frågan om att projektet saknar nästa steg gäller inte längre.', 2000)
   where b.project_id = o.project_id and b.status = 'vantar' and b.fragat_av = 'stoppvakt'
     and b.rubrik like 'Projektet har inget nästa steg:%';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.zeus_stopp_nasta_steg_inaktuell_339(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 5. frågan
-- Bara när ett ja går att verkställa (zeus_stopp_ja_hinder_339 är null). Två alternativ: ja och nej.
create or replace function public.zeus_stopp_fraga_339(p_order uuid, p_hinder text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  pl zeus_byggplaner;
  bp board_projects;
  v_bunt text;
  v_id uuid;
  v_antal int;
  v_byggare text;
  v_fria text;
  v_under text;
  v_ja text;
begin
  select * into o from zeus_byggorder where id = p_order;
  select * into pl from zeus_byggplaner where id = o.plan_id;
  select * into bp from board_projects where id = o.project_id;
  if o.id is null or pl.id is null or bp.id is null then
    raise exception 'zeus_spärr: 339: ordern, planen eller projektet saknas';
  end if;
  v_bunt := zeus_stopp_bunt_339(o.plan_id, o.del_nr);
  select id into v_id from zeus_agarbeslut where bunt = v_bunt and status <> 'inaktuell' order by skapad_at limit 1;
  if v_id is not null then
    return v_id;
  end if;
  v_ja := zeus_stopp_ja_hinder_339(o.project_id);
  if v_ja is not null then
    raise exception 'zeus_spärr: 339: ett ja kan inte verkställas, så ingen fråga: %', v_ja;
  end if;
  select count(*), string_agg(distinct coalesce(x.bygg_leverantor || '/' || x.bygg_modell, 'okänd modell'), ', ')
    into v_antal, v_byggare
    from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr;
  if zeus_byggplan_beroenden_angivna_339(pl.delar) then
    -- Delarna som beror på en stoppad del (den här eller en annan i planen), direkt eller via andra delar (beror_pa),
    -- och de som inte gör det.
    with recursive blockerade(nr) as (
      select o.del_nr
      union
      select s.del_nr from zeus_byggorder s
       where s.plan_id = o.plan_id and s.status = 'stoppad'
         and not exists (select 1 from zeus_byggorder x where x.plan_id = s.plan_id and x.del_nr = s.del_nr and x.forsok > s.forsok)
      union
      select (d ->> 'nr')::int
        from jsonb_array_elements(pl.delar) d
        cross join lateral jsonb_array_elements_text(d -> 'beror_pa') y
        join blockerade b on y.value ~ '^[0-9]{1,3}$' and y.value::int = b.nr)
    select string_agg(d ->> 'nr', ', ' order by (d ->> 'nr')::int) into v_fria
      from jsonb_array_elements(pl.delar) d
     where (d ->> 'nr')::int not in (select nr from blockerade)
       and not exists (select 1 from zeus_byggorder x where x.plan_id = pl.id and x.del_nr = (d ->> 'nr')::int
                         and x.status in ('godkand', 'stoppad'));
    v_under := case when v_fria is null
                    then 'Under tiden: inget annat i planen kan byggas, eftersom de delar som återstår beror på en stoppad del.'
                    else 'Under tiden: del ' || v_fria || ' kan byggas när deras egna beroenden är klara; de beror inte på en stoppad del.' end;
  else
    v_under := 'Under tiden: planen anger inga beroenden mellan delarna, så inget annat i planen byggs förrän du har bestämt.';
  end if;
  return zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'zeus', 'project_id', bp.id, 'prioritet', 'hog', 'kategori', 'riktning', 'bunt', v_bunt,
    'rubrik', left('Stoppad del i ' || split_part(bp.name, ':', 1) || ': del ' || o.del_nr || ' ' || o.titel, 200),
    'forklaring', left('Del ' || o.del_nr || ' i plan v' || pl.version || ' (' || coalesce(o.klass, 'okänd klass')
                       || ') har stoppats efter ' || v_antal || ' försök med ' || coalesce(v_byggare, 'okänd modell') || '.'
                       || E'\n' || 'Senaste utfall: '
                       || left(regexp_replace(coalesce(o.utfall, 'inget utfall'), '\s+', ' ', 'g'), 300)
                       || E'\n' || 'Därför inget nytt försök: '
                       || left(regexp_replace(coalesce(p_hinder, 'okänt hinder'), '\s+', ' ', 'g'), 300)
                       || E'\n' || v_under, 4000),
    'rekommendation', 'Ja – Zeus föreslår en ny plan där delen delas upp eller tas bort; du godkänner planen innan något byggs',
    'risk', 'Ett planeringsuppdrag kostar några kronor inom det gemensamma månadstaket. Inget byggs innan du godkänner den nya planen.',
    'alternativ', jsonb_build_array('Ja: Zeus föreslår en ny plan där delen delas upp eller tas bort',
                                    'Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning'),
    'vid_ja', left('Zeus lägger ett planeringsuppdrag för en ny version av planen där del ' || o.del_nr
                   || ' delas upp i mindre steg eller tas bort. Förslaget kommer som en ny fråga; inget byggs innan du godkänner det.', 1000),
    'vid_nej', 'Delen står kvar stoppad och Zeus frågar inte igen om den. Att hoppa över delen eller stoppa planen gör du i Styrning.'));
end $$;
revoke all on function public.zeus_stopp_fraga_339(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ 6. ett stopp i taget
-- Hanterar ett aktivt stopp: ett försök med en annan modellfamilj, en fråga eller ett ärende hos Claude. Med
-- p_bara_forsok görs bara ett försök (svepets första varv), så att frågornas rad om vad som fortsätter räknar med dem.
-- Returnerar vad som gjordes.
create or replace function public.zeus_stopp_hantera_339(p_order uuid, p_bara_forsok boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b zeus_agarbeslut;
  a zeus_arende;
  g jsonb;
  v_bunt text;
  v_sig text;
  v_id uuid;
  v_hinder text;
  v_ja text;
  v_ny uuid;
  v_fel text;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'stoppad'
     or exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok)
     or not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand')
     or not exists (select 1 from board_projects bp where bp.id = o.project_id and bp.status = 'aktiv'
                      and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)) then
    return jsonb_build_object('atgard', 'inget', 'orsak', 'inget aktivt stopp');
  end if;
  v_bunt := zeus_stopp_bunt_339(o.plan_id, o.del_nr);
  v_sig := v_bunt || ':' || o.id::text;
  select * into b from zeus_agarbeslut where bunt = v_bunt and status <> 'inaktuell' order by skapad_at desc limit 1;
  select * into a from zeus_arende where kalla = 'stoppad_del' and signatur = v_sig order by skapad_at desc limit 1;
  if b.id is not null or a.id is not null then
    -- Ett tillfälligt hinder låser inte delen: väntar frågan (eller är hinderärendet öppet), har inget 339-försök gjorts
    -- (eller misslyckats tekniskt) och har hindret försvunnit, görs försöket och frågan blir inaktuell (ärendet stängs).
    if not exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok'
                     and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text)
       and not exists (select 1 from agent_events e where e.event_type = 'stopp339_fel' and e.data ->> 'del' = 'forsok'
                         and e.data ->> 'order' = o.id::text)
       and ((b.id is not null and b.status = 'vantar')
            or (b.id is null and a.status in ('oppen', 'pagar') and a.underlag ->> 'typ' = 'hinder')) then
      v_hinder := zeus_stopp_forsok_hinder_339(o.id);
      if v_hinder is null then
        begin
          v_ny := zeus_stopp_forsok_339(o.id);
        exception when others then
          v_ny := null;
          v_fel := left(sqlerrm, 300);
        end;
        if v_ny is null then
          -- Ett tekniskt fel är ett ärende (en gång), aldrig en ny fråga; försöket görs inte om av svepet.
          insert into agent_events (event_type, data)
          values ('stopp339_fel', jsonb_build_object('del', 'forsok', 'order', o.id, 'fel', v_fel));
          if a.id is not null then
            perform zeus_arende_uppdatera(a.id, a.status, left('Hindret var borta, men försöket med en annan modellfamilj kunde '
                                                               || 'inte läggas (tekniskt fel): ' || coalesce(v_fel, 'okänt fel'), 2000));
            v_id := a.id;
          else
            v_id := zeus_stopp_arende_339(o.id, 'tekniskt_fel',
              'Hindret var borta, men försöket med en annan modellfamilj kunde inte läggas (tekniskt fel): ' || coalesce(v_fel, 'okänt fel'));
          end if;
          return jsonb_build_object('atgard', 'arende', 'typ', 'tekniskt_fel', 'arende', v_id, 'orsak', v_fel);
        end if;
        if b.id is not null then
          update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
                 resultat = 'Hindret för ett nytt försök är borta: Zeus gjorde försöket med en annan modellfamilj (order '
                            || v_ny || '). Frågan gäller inte längre.'
           where id = b.id and status = 'vantar';
        end if;
        if a.id is not null and a.status in ('oppen', 'pagar') then
          perform zeus_arende_uppdatera(a.id, 'lost', 'Hindret är borta: Zeus gjorde försöket med en annan modellfamilj (order '
                                                      || v_ny || ') (339).');
        end if;
        perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
        return jsonb_build_object('atgard', 'forsok', 'order', v_ny, 'orsak', 'hindret är borta');
      end if;
    end if;
    return jsonb_build_object('atgard', 'inget', 'orsak', 'redan hanterat', 'fraga', b.id, 'arende', a.id);
  end if;
  -- Ägarens svar på en fråga om delen gäller (185:s "Byggorder stoppad" eller stoppvaktens fråga om delens uppdrag).
  g := zeus_stopp_agarsvar_339(o.id);
  if g ->> 'beslut' = 'vantar' then
    return jsonb_build_object('atgard', 'vantar', 'orsak', 'en fråga om delen väntar', 'fraga', g ->> 'id');
  end if;
  if g ->> 'beslut' = 'nej' and g ->> 'kalla' = 'granskning' then
    return jsonb_build_object('atgard', 'inget', 'orsak', 'ägaren svarade nej: delen ligger kvar stoppad', 'fraga', g ->> 'id');
  end if;
  if g ->> 'beslut' = 'ja' then
    v_id := zeus_stopp_arende_339(o.id, 'agarens_ja',
      'Du svarade ja på "' || left(g ->> 'rubrik', 200) || '" ' || coalesce(to_char((g ->> 'tid')::timestamptz at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), '')
      || case when g ->> 'kalla' = 'granskning'
              then ' (' || left(coalesce(g ->> 'vid_ja', ''), 200) || '), men ingen kod verkställer det ja:et (253 regel 44), så delen står kvar stoppad.'
              else ', men delen är stoppad igen.' end
      || ' Zeus gör inget eget försök med delen och frågar inte igen.');
    perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
    return jsonb_build_object('atgard', 'arende', 'typ', 'agarens_ja', 'arende', v_id, 'fraga', g ->> 'id');
  end if;
  v_hinder := zeus_stopp_forsok_hinder_339(o.id);
  if v_hinder is null then
    begin
      v_ny := zeus_stopp_forsok_339(o.id);
    exception when others then
      v_ny := null;
      v_hinder := left(sqlerrm, 300);
    end;
    if v_ny is not null then
      perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
      return jsonb_build_object('atgard', 'forsok', 'order', v_ny);
    end if;
    -- Ett tekniskt fel är ett ärende, aldrig en fråga (R4).
    v_id := zeus_stopp_arende_339(o.id, 'tekniskt_fel',
      'Försöket med en annan modellfamilj kunde inte läggas (tekniskt fel): ' || v_hinder);
    perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
    return jsonb_build_object('atgard', 'arende', 'typ', 'tekniskt_fel', 'arende', v_id, 'orsak', v_hinder);
  end if;
  if p_bara_forsok then
    return jsonb_build_object('atgard', 'senare', 'orsak', v_hinder);
  end if;
  v_ja := zeus_stopp_ja_hinder_339(o.project_id);
  if v_ja is not null then
    v_id := zeus_stopp_arende_339(o.id, 'hinder',
      'Därför inget nytt försök: ' || v_hinder || E'\n' || 'Därför ingen fråga till ägaren: ett ja kan inte verkställas i dag. ' || v_ja);
    perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
    return jsonb_build_object('atgard', 'arende', 'typ', 'hinder', 'arende', v_id, 'orsak', v_hinder, 'ja_hinder', v_ja);
  end if;
  v_id := zeus_stopp_fraga_339(o.id, v_hinder);
  insert into agent_events (event_type, data)
  values ('stopp339_fraga', jsonb_build_object('order', o.id, 'fraga', v_id, 'plan', o.plan_id::text,
          'del_nr', o.del_nr::text, 'project_id', o.project_id, 'hinder', left(v_hinder, 300)));
  perform zeus_stopp_nasta_steg_inaktuell_339(o.id);
  return jsonb_build_object('atgard', 'fraga', 'fraga', v_id, 'orsak', v_hinder);
end $$;
revoke all on function public.zeus_stopp_hantera_339(uuid, boolean) from public, anon, authenticated, service_role;

-- Svepet (i zeus_stoppvakt): frågor och ärenden om stopp som inte längre finns blir inaktuella eller stängs, och varje
-- aktivt stopp hanteras i två varv: först försöken, sedan frågorna och ärendena. Ett svep i taget (advisory lock).
create or replace function public.zeus_stopp_svep_339()
returns integer language plpgsql security definer set search_path = public as $$
declare
  r record;
  v jsonb;
  n int := 0;
  v_varv boolean;
begin
  perform pg_advisory_xact_lock(339339);
  update zeus_agarbeslut b
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Delen är inte längre stoppad, eller planen eller projektet är inte längre aktivt; frågan gäller inte.'
   where b.bunt like 'stopp339:%' and b.status = 'vantar'
     and not exists (select 1 from zeus_byggorder o
                       join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                       join board_projects bp on bp.id = o.project_id and bp.status = 'aktiv'
                      where o.plan_id::text = split_part(b.bunt, ':', 2) and o.del_nr::text = split_part(b.bunt, ':', 3)
                        and o.status = 'stoppad'
                        and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr
                                          and x.forsok > o.forsok));
  for r in
    select a.id from zeus_arende a
     where a.kalla = 'stoppad_del' and a.status in ('oppen', 'pagar')
       and not exists (select 1 from zeus_byggorder o
                         join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                         join board_projects bp on bp.id = o.project_id and bp.status = 'aktiv'
                        where o.id = a.order_id and o.status = 'stoppad'
                          and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr
                                            and x.forsok > o.forsok))
     order by a.skapad_at, a.id
  loop
    perform zeus_arende_uppdatera(r.id, 'lost', 'Delen är inte längre stoppad, eller planen eller projektet är inte längre aktivt (339).');
  end loop;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  foreach v_varv in array array[true, false] loop
    for r in
      select o.id
        from zeus_byggorder o
        join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
        join board_projects bp on bp.id = o.project_id
       where o.status = 'stoppad'
         and bp.status = 'aktiv' and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)
         and not exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok)
         and ((not exists (select 1 from zeus_agarbeslut b where b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr)
                             and b.status <> 'inaktuell')
               and not exists (select 1 from zeus_arende a where a.kalla = 'stoppad_del'
                                 and a.signatur = zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text)
               and coalesce(zeus_stopp_agarsvar_339(o.id) ->> 'beslut', '') <> 'vantar'
               and not (zeus_stopp_agarsvar_339(o.id) @> '{"beslut": "nej", "kalla": "granskning"}'))
              -- Ett tillfälligt hinder: frågan väntar (eller hinderärendet är öppet) och inget 339-försök är gjort.
              or (not exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok'
                                and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text)
                  and not exists (select 1 from agent_events e where e.event_type = 'stopp339_fel' and e.data ->> 'del' = 'forsok'
                                    and e.data ->> 'order' = o.id::text)
                  and (exists (select 1 from zeus_agarbeslut b where b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr)
                                 and b.status = 'vantar')
                       or exists (select 1 from zeus_arende a where a.kalla = 'stoppad_del'
                                    and a.signatur = zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text
                                    and a.status in ('oppen', 'pagar') and a.underlag ->> 'typ' = 'hinder'))))
       -- Ohanterade stopp först; hindret räknas ut per rad nedan, inne i felhanteringen.
       order by (exists (select 1 from zeus_agarbeslut b where b.bunt = zeus_stopp_bunt_339(o.plan_id, o.del_nr)
                           and b.status <> 'inaktuell')
                 or exists (select 1 from zeus_arende a where a.kalla = 'stoppad_del'
                              and a.signatur = zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text)),
                o.uppdaterad_at, o.id
       limit 20
    loop
      begin
        v := zeus_stopp_hantera_339(r.id, v_varv);
        if v ->> 'atgard' in ('forsok', 'fraga', 'arende') then
          n := n + 1;
        end if;
      exception when others then
        insert into agent_events (event_type, data)
        values ('stopp339_fel', jsonb_build_object('del', 'stopp', 'order', r.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
    end loop;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_stopp_svep_339() from public, anon, authenticated, service_role;

-- Ägarens svar (bara ett riktigt svar: 253 sparar svar bara när ägaren svarar). Ja lägger ett planeringsuppdrag där
-- planeraren får föreslå att den stoppade delen delas upp eller tas bort (samma väg som 208:s ja på "inget nästa steg");
-- nej lämnar delen stoppad. Ett ja som inte kan verkställas blir ett ärende hos Claude (R4), aldrig samma fråga igen.
create or replace function public.zeus_stopp_svar_339()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  pl zeus_byggplaner;
  v_antal int;
  v_mal text;
  v_not text;
  v_pos int;
  v_uppdrag uuid;
  v_ja text;
  v_fel text;
  v_arende uuid;
begin
  select x.* into o from zeus_byggorder x
   where x.plan_id::text = split_part(new.bunt, ':', 2) and x.del_nr::text = split_part(new.bunt, ':', 3)
   order by x.forsok desc limit 1;
  select * into pl from zeus_byggplaner where id = o.plan_id;
  begin
    if new.status = 'nej' then
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = 'Delen står kvar stoppad. Zeus frågar inte igen om den. Att hoppa över delen eller stoppa planen gör du i Styrning.'
       where id = new.id;
    elsif o.id is null or o.status <> 'stoppad' or pl.status is distinct from 'godkand' then
      update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(),
             resultat = 'Delen är inte längre stoppad; inget gjordes.'
       where id = new.id;
    elsif exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'
                    and x.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = 'Ett planeringsuppdrag för projektet väntar redan; inget nytt lades.'
       where id = new.id;
    else
      v_ja := zeus_stopp_ja_hinder_339(o.project_id);
      if v_ja is not null then
        raise exception 'zeus_spärr: ja:et kan inte verkställas i dag: %', v_ja;
      end if;
      v_mal := zeus_byggplan_planeringsmal(o.project_id);
      if v_mal is null then
        raise exception 'zeus_spärr: projektet har inget planeringsmål';
      end if;
      select count(*) into v_antal from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr;
      v_not := E'\n\nStoppad del (339): del ' || o.del_nr || ' "' || left(o.titel, 200) || '" i plan v' || pl.version
               || ' stoppades efter ' || v_antal || ' försök. Senaste utfall: '
               || left(regexp_replace(coalesce(o.utfall, 'inget utfall'), '\s+', ' ', 'g'), 400)
               || E'\nÄgaren svarade ja: föreslå en ny version av planen där den här delen antingen delas upp i mindre steg '
               || 'som var och en kan byggas och provas för sig, eller tas bort om den inte behövs. Behåll de delar som redan '
               || 'är godkända.';
      v_pos := strpos(v_mal, E'\n\nRegler:');
      v_mal := case when v_pos > 0 then overlay(v_mal placing v_not || E'\n\nRegler:' from v_pos for 9) else v_mal || v_not end;
      insert into agent_tasks (goal, workspace_id)
      values (left(v_mal, 9000), (select id from zeus_workspaces where slug = 'zeus'))
      returning id into v_uppdrag;
      insert into agent_events (task_id, event_type, data)
      values (v_uppdrag, 'byggplan_planering', jsonb_build_object('project_id', o.project_id, 'via', 'stopp339',
              'beslut', new.id, 'order', o.id));
      update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now(),
             resultat = 'Zeus lade ett planeringsuppdrag för en ny version av planen där delen delas upp eller tas bort. Förslaget kommer som en ny fråga.'
       where id = new.id;
    end if;
  exception when others then
    v_fel := left(sqlerrm, 1500);
    -- R4: ett ja utan resultat blir ett ärende hos Claude, aldrig samma fråga igen.
    begin
      v_arende := zeus_stopp_arende_339(o.id, 'agarens_ja', 'Ditt ja på frågan om delen kunde inte verkställas: ' || v_fel);
    exception when others then
      v_arende := null;
    end;
    update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now(),
           resultat = left(v_fel || case when v_arende is not null then ' Ett ärende hos Claude är öppnat.' else '' end, 2000)
     where id = new.id;
  end;
  return null;
end $$;
revoke all on function public.zeus_stopp_svar_339() from public, anon, authenticated, service_role;
drop trigger if exists zeus_stopp_svar_339 on public.zeus_agarbeslut;
create trigger zeus_stopp_svar_339 after update of status on public.zeus_agarbeslut
  for each row when (new.bunt like 'stopp339:%' and old.status = 'vantar' and new.status in ('ja', 'nej')
                     and new.svar is not null)
  execute function public.zeus_stopp_svar_339();

-- ================================================================ 7. stillastående syns
create or replace function public.zeus_stillastaende_339(p_timmar numeric default 6)
returns integer language plpgsql security definer set search_path = public as $$
declare
  v_grans interval := make_interval(secs => least(greatest(coalesce(p_timmar, 6), 0), 168) * 3600);
  r record;
  n int := 0;
  v_senast timestamptz;
  v_id uuid;
  v_klara int;
  v_stopp text;
begin
  -- Ärenden som inte längre gäller stängs: projektet rör sig igen, eller är pausat eller inte aktivt.
  for r in
    select a.id from zeus_arende a
     where a.kalla = 'stillastaende_vakt' and a.status in ('oppen', 'pagar')
       and (a.project_id is null or zeus_projekt_ror_sig_339(a.project_id)
            or not exists (select 1 from board_projects bp where bp.id = a.project_id and bp.status = 'aktiv'
                             and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)))
     order by a.skapad_at, a.id
  loop
    perform zeus_arende_uppdatera(r.id, 'lost', 'Projektet rör sig igen eller är pausat (339).');
  end loop;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for r in
    select bp.id, bp.name, bp.created_at, pl.id as plan_id, pl.version, pl.delar, pl.beslutad_at
      from board_projects bp
      join zeus_byggplaner pl on pl.project_id = bp.id and pl.status = 'godkand'
     where bp.status = 'aktiv' and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)
       and not zeus_projekt_ror_sig_339(bp.id)
       and not exists (select 1 from zeus_arende a where a.project_id = bp.id and a.status in ('oppen', 'pagar'))
     order by bp.created_at, bp.id
     limit 20
  loop
    v_senast := greatest(r.created_at, r.beslutad_at,
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = r.id),
      (select max(greatest(x.created_at, x.started_at, x.completed_at)) from agent_tasks x
        where x.projekt_id = r.id or x.goal like '[TEXTLÄGE] [%' || r.id::text || ']%'),
      (select max(greatest(b.skapad_at, b.besvarad_at, b.verkstalld_at)) from zeus_agarbeslut b where b.project_id = r.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
        where o.project_id = r.id),
      (select max(greatest(a.uppdaterad_at, a.stangd_at)) from zeus_arende a where a.project_id = r.id));
    continue when v_senast is not null and v_senast > now() - v_grans;
    select count(distinct o.del_nr) into v_klara from zeus_byggorder o where o.plan_id = r.plan_id and o.status = 'godkand';
    select ' Del ' || o.del_nr || ' är stoppad: ' || left(o.titel, 150) || '.' into v_stopp
      from zeus_byggorder o where o.plan_id = r.plan_id and o.status = 'stoppad' order by o.del_nr limit 1;
    v_id := zeus_arende_oppna(jsonb_build_object(
      'klass', 'info', 'kalla', 'stillastaende_vakt', 'signatur', 'projekt:' || r.id::text,
      'rubrik', left('Projektet står still: ' || split_part(r.name, ':', 1), 200),
      'beskrivning', left('Projektet har en godkänd plan (v' || r.version || ', ' || v_klara || ' av '
                          || jsonb_array_length(r.delar) || ' delar klara), men inget uppdrag eller ingen körning pågår, '
                          || 'inget väntar på dig i beslutskön och inget ärende är öppet. Senast hände något '
                          || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'okänt när')
                          || '.' || coalesce(v_stopp, ''), 4000),
      'ansvarig', 'agaren',
      'nasta_atgard', 'Se projektets läge. Ärendet startar inget själv och utreds inte av en modell; det stängs när projektet rör sig igen (ett uppdrag, en körning eller en fråga) (339).',
      'project_id', r.id,
      'underlag', jsonb_build_object('migration', '339', 'plan', r.plan_id, 'senast', v_senast, 'klara', v_klara,
                                     'delar', jsonb_array_length(r.delar))));
    insert into agent_events (event_type, data)
    values ('stillastaende_vakt', jsonb_build_object('project_id', r.id, 'arende', v_id, 'senast', v_senast));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_stillastaende_339(numeric) from public, anon, authenticated, service_role;

-- ================================================================ 8. textersättningar i fyra funktioner
-- Varje ersättning: källan är driftens (eller redan 339:s), ankartexten finns exakt en gång, och efteråt är md5 den
-- väntade och ägare, ACL, säkerhet, volatilitet och search_path oförändrade. zeus_stoppvakt ändras i tre steg.
do $andra339$
declare
  r record;
  v_def text;
  v_md5 text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  n int;
begin
  for r in select * from (values
    ('public.zeus_byggorder_nasta(uuid)', '7515edd3621ddfbecab5c218d2c0e7ec', '81a0b1011269741272647e47a916481b',
     $g$  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;$g$,
     $n$  -- Ett stopp kräver ägarbeslut. 339: anger planen beroenden (beror_pa på varje del) fortsätter delar som inte beror
  -- på den stoppade delen (zeus_byggdel_beroenden_klara nedan); utan angivna beroenden står hela planen som förut.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad')
     and not zeus_byggplan_beroenden_angivna_339(pl.delar) then return null; end if;$n$),
    ('public.zeus_moln_nasta_bygge()', '3a182e8f62c6790454a9a3238fd73af0', '8c84f95fa90d6a5b9e962466565100f7',
     $g$    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')$g$,
     $n$    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta. 339: utom när
    -- planen anger beroenden (beror_pa på varje del); då har zeus_byggorder_nasta bara lagt delar vars beroenden är godkända.
    and (not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
         or zeus_byggplan_beroenden_angivna_339(pl.delar))$n$),
    ('public.zeus_projektens_lage()', '1f5cc10b960f534e6ca22f30b9219198', '89ac6e4d2c67a6ce147d6ee48f5a73e1',
     $g$        continue when o.status = 'planerad' and v_stoppad;$g$,
     $n$        -- 339: en planerad del som inte beror på den stoppade står på tur när planen anger beroenden.
        continue when o.status = 'planerad' and v_stoppad and not zeus_byggplan_beroenden_angivna_339(pl.delar);$n$),
    ('public.zeus_stoppvakt()', '12abfdcaac3cadaf3f31cd8f391d0b14', 'b09dc5eaa47b39c86cd9970754869447',
     $g$    insert into agent_events(event_type,data) values('baslinjehinder270_fel',jsonb_build_object('kod',sqlstate,'fel','Baslinjesvepet avbröts; övrig stoppvakt fortsätter.'));
  end;
$g$,
     $n$    insert into agent_events(event_type,data) values('baslinjehinder270_fel',jsonb_build_object('kod',sqlstate,'fel','Baslinjesvepet avbröts; övrig stoppvakt fortsätter.'));
  end;
  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
  -- a)-c), så att "inget nästa steg" inte frågas om ett stopp. Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_stopp_svep_339();
  exception when others then
    insert into agent_events (event_type, data) values ('stopp339_fel', jsonb_build_object('del', 'svep', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
$n$),
    ('public.zeus_stoppvakt()', 'b09dc5eaa47b39c86cd9970754869447', '39c92e84ceb9a53f83d8921c6009e6b6',
     $g$  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
$g$,
     $n$  -- 339: ett projekt med godkänd plan där inget har hänt på 6 timmar blir ett ärende hos ägaren (efter a)-c), så att
  -- stoppvaktens egna frågor kommer först). Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_stillastaende_339(6);
  exception when others then
    insert into agent_events (event_type, data) values ('stopp339_fel', jsonb_build_object('del', 'stillastaende', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
$n$),
    ('public.zeus_stoppvakt()', '39c92e84ceb9a53f83d8921c6009e6b6', 'b5c6150bc7c662fe73ad89473dfcf60c',
     $g$       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
$g$,
     $n$       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
       -- 339: ett öppet ärende om en stoppad del (hos Claude) är projektets synliga blockerare; ingen fråga om nästa steg
       and not exists (select 1 from zeus_arende a where a.project_id = bp.id and a.kalla = 'stoppad_del'
                         and a.status in ('oppen', 'pagar'))
$n$)
  ) x(sig, fore, efter, gammal, ny) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    v_md5 := md5(v_def);
    -- Redan 339:s slutliga källa (andra körningen): inget att göra.
    if v_md5 in ('81a0b1011269741272647e47a916481b', '8c84f95fa90d6a5b9e962466565100f7',
                 '89ac6e4d2c67a6ce147d6ee48f5a73e1', 'b5c6150bc7c662fe73ad89473dfcf60c') then
      continue;
    end if;
    if v_md5 = r.efter then
      continue;
    end if;
    if v_md5 is distinct from r.fore then
      raise exception 'zeus_spärr: 339: % har en okänd definition (md5 %, väntad %). Ingenting ändrat.', r.sig, v_md5, r.fore;
    end if;
    n := (length(v_def) - length(replace(v_def, r.gammal, ''))) / length(r.gammal);
    if n <> 1 then
      raise exception 'zeus_spärr: 339: texten att ersätta finns % gånger i %. Ingenting ändrat.', n, r.sig;
    end if;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute replace(v_def, r.gammal, r.ny);
    if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.efter then
      raise exception 'zeus_spärr: 339: % fick inte väntad källa efter ändringen (md5 %)', r.sig,
        md5(pg_get_functiondef(to_regprocedure(r.sig)));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception 'zeus_spärr: 339: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end $andra339$;

-- ================================================================ 9. självtest
create or replace function public.zeus_selftest_stopp_339()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. beroenden räknas som angivna bara när varje del har beror_pa som lista',
    '2. med angivna beroenden lägger zeus_byggorder_nasta en oberoende del trots en stoppad del, aldrig en beroende',
    '3. utan angivna beroenden står hela planen som förut',
    '4. ett stopp utan tillåtet försök ger exakt en fråga med ja och nej som alternativ, rekommendationen ja och en rad om vad som fortsätter',
    '5. samma fråga ställs aldrig två gånger: svepet igen, efter ägarens nej och det unika indexet på bunten',
    '6. ägarens ja lägger ett planeringsuppdrag där delen delas upp eller tas bort, eller blir misslyckad med ett ärende hos Claude; utan ägarens svar händer inget',
    '7. ägarens modellval, nödstoppet, bygge.utredning_max 0 och 251:s gjorda utredning hindrar försöket med en annan familj',
    '8. ett stillastående projekt ger ett ärende hos ägaren en gång, och det stängs när projektet rör sig',
    '9. stoppvakten, utdelningen och projektläget bär 339:s ändringar, bunten har sitt unika index, och inga nya rättigheter finns',
    '10. ägarens svar på Byggorder stoppad om delen gäller: nej ger ingen åtgärd, ja ger inget försök och ett ärende hos Claude en gång',
    '11. kan ett ja inte verkställas (ingen godkänd baslinje) ställs ingen fråga: ett ärende hos Claude med orsaken, och en väntande fråga om nästa steg blir inaktuell'];
  fel text[] := array_fill(null::text, array[11]);
  j int;
  pid uuid;
  ide uuid;
  plan uuid;
  o1 uuid;
  x uuid;
  v jsonb;
  b zeus_agarbeslut;
  a zeus_arende;
  n int;
  t text;
  delar_ber jsonb := '[{"nr":1,"titel":"Del ett","mal":"Prov för 339, del ett.","klart_nar":["a"],"sokvagar":["ett/a"],"uppskattad_sek":10,"klass":"koda-liten","beror_pa":[]},
                       {"nr":2,"titel":"Del två","mal":"Prov för 339, del två.","klart_nar":["a"],"sokvagar":["tva/a"],"uppskattad_sek":10,"klass":"koda-liten","beror_pa":[]},
                       {"nr":3,"titel":"Del tre","mal":"Prov för 339, del tre.","klart_nar":["a"],"sokvagar":["tre/a"],"uppskattad_sek":10,"klass":"koda-liten","beror_pa":[1]}]';
  delar_sek jsonb := '[{"nr":1,"titel":"Del ett"},{"nr":2,"titel":"Del två"}]';
begin
  -- 1
  begin
    if not zeus_byggplan_beroenden_angivna_339(delar_ber) then fel[1] := 'alla delar har beror_pa men räknades inte';
    elsif zeus_byggplan_beroenden_angivna_339(delar_sek) then fel[1] := 'delar utan beror_pa räknades som angivna';
    elsif zeus_byggplan_beroenden_angivna_339('[{"nr":1,"beror_pa":[]},{"nr":2}]') then fel[1] := 'en del utan beror_pa räknades';
    elsif zeus_byggplan_beroenden_angivna_339('[{"nr":1,"beror_pa":"1"}]') then fel[1] := 'beror_pa som text räknades';
    elsif zeus_byggplan_beroenden_angivna_339('[]') or zeus_byggplan_beroenden_angivna_339(null) then fel[1] := 'tom plan räknades';
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2-11: fixturer i en undertransaktion som alltid rullas tillbaka.
  begin
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 339', 'Fixtur för självtest 339. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 339.')
    returning id into pid;
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values ((select id from zeus_workspaces where slug = 'zeus'), 'Självtest 339', '{"problem": "Prov för 339."}'::jsonb,
            'import', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, ide_bedomning_id, board_sha, budget_bygge_sek, budget_verktyg_sek,
                                    budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla)
    values (pid, ide, null, null, 1000, 0, 0, 0, '{}'::text[], 'Prov för 339.', 'import');
    perform set_config('zeus.ide_fn', '', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (pid, 1, delar_ber, 30, repeat('c', 64), 'godkand', 'Prov för 339.', now())
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, utfall)
    values (plan, pid, 1, 'Del ett', 'Prov för 339 del ett.', array['a'], array['ett/a'], 10, 'stoppad',
            'Ägaren avfärdade orderns uppdrag.')
    returning id into o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    -- Fixturens modellval kan ha frågat om budget; de frågorna hör till uppställningen.
    update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 339: fixturens modellval.'
     where project_id = pid and status = 'vantar';
    for x in select a2.id from zeus_arende a2 where a2.project_id = pid and a2.status in ('oppen', 'pagar') loop
      perform zeus_arende_uppdatera(x, 'lost', 'Självtest 339: fixturens modellval.');
    end loop;

    -- 2. Del 2 beror inte på del 1 och får en order; del 3 beror på del 1 och får ingen.
    begin
      perform set_config('zeus.modellbudget_prov', '1', true);
      x := zeus_byggorder_nasta(pid);
      perform set_config('zeus.modellbudget_prov', '', true);
      select del_nr into n from zeus_byggorder where id = x;
      if x is null then fel[2] := 'ingen order för den oberoende delen 2 (' || coalesce(zeus_byggdel_kallhinder(plan, delar_ber -> 1), 'inget kallhinder') || ')';
      elsif n <> 2 then fel[2] := 'ordern gällde del ' || n;
      elsif exists (select 1 from zeus_byggorder where plan_id = plan and del_nr = 3) then fel[2] := 'del 3 fick en order';
      end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[2] := sqlerrm; end if;
    end;

    -- 3. Samma plan utan beror_pa: ingen order.
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set delar = (select jsonb_agg(d - 'beror_pa' order by (d ->> 'nr')::int) from jsonb_array_elements(delar_ber) d)
       where id = plan;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.modellbudget_prov', '1', true);
      x := zeus_byggorder_nasta(pid);
      perform set_config('zeus.modellbudget_prov', '', true);
      if x is not null then fel[3] := 'en order lades trots stoppet i en sekventiell plan'; end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[3] := sqlerrm; end if;
    end;

    -- 4-5 med försöken avstängda: stoppet ger en fråga.
    begin
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      v := zeus_stopp_hantera_339(o1);
      select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1);
      if v ->> 'atgard' <> 'fraga' then fel[4] := 'åtgärden blev ' || v::text;
      elsif b.id is null or b.status <> 'vantar' then fel[4] := 'ingen väntande fråga med bunten';
      elsif jsonb_array_length(b.alternativ) <> 2 or b.alternativ ->> 0 not like 'Ja: Zeus föreslår en ny plan där delen delas upp eller tas bort%'
            or b.alternativ ->> 1 not like 'Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning%' then
        fel[4] := 'alternativen är ' || b.alternativ::text;
      elsif coalesce(b.rekommendation, '') not like 'Ja – Zeus föreslår en ny plan där delen delas upp eller tas bort%' then fel[4] := 'rekommendationen saknas';
      elsif b.vid_ja not like '%delas upp i mindre steg eller tas bort%' then fel[4] := 'vid_ja: ' || b.vid_ja;
      elsif b.forklaring not like '%Under tiden: del 2 kan byggas när deras egna beroenden är klara%' then fel[4] := 'raden om vad som fortsätter saknas: ' || b.forklaring;
      elsif b.forklaring not like '%Därför inget nytt försök: Försök med en annan modellfamilj är avstängda (bygge.utredning_max är 0)%' then fel[4] := 'hindret saknas i förklaringen';
      elsif b.beslutsklass is distinct from 'affar' or b.kategori is distinct from 'riktning' then
        fel[4] := 'klassen blev ' || coalesce(b.beslutsklass, 'null') || '/' || coalesce(b.kategori, 'null');
      elsif (select count(*) from zeus_agarbeslut where project_id = pid and status = 'vantar') <> 1 then fel[4] := 'fler än en fråga';
      end if;
      -- 5. Svepet igen: ingen ny fråga. En andra väntande fråga med samma bunt nekas av indexet. Ägarens nej:
      -- verkställt, och svepet frågar inte igen.
      perform zeus_stopp_svep_339();
      v := zeus_stopp_hantera_339(o1);
      if (select count(*) from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1)) <> 1 or v ->> 'atgard' <> 'inget' then
        fel[5] := 'en andra fråga eller åtgärd: ' || v::text;
      end if;
      begin
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kategori, bunt,
                                     rekommendation, risk, alternativ)
        select typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kategori, bunt, rekommendation, risk,
               alternativ from zeus_agarbeslut where id = b.id;
        fel[5] := coalesce(fel[5], 'en andra väntande fråga med samma bunt lades in');
      exception when unique_violation then null;
      end;
      if fel[5] is null then
        perform set_config('request.jwt.claims', agare, true);
        update zeus_agarbeslut set status = 'nej', besvarad_at = now() where id = b.id;
        perform set_config('request.jwt.claims', '', true);
        select * into b from zeus_agarbeslut where id = b.id;
        perform zeus_stopp_svep_339();
        v := zeus_stopp_hantera_339(o1);
        if b.status <> 'verkstalld' then fel[5] := 'nej verkställdes inte: ' || b.status || ' ' || coalesce(b.resultat, '');
        elsif (select count(*) from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1)) <> 1 then fel[5] := 'frågades igen efter nej';
        elsif (select status from zeus_byggorder where id = o1) <> 'stoppad' then fel[5] := 'delen ändrades efter nej';
        end if;
      end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[4] := coalesce(fel[4], sqlerrm); fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;

    -- 6. Ja utan ägarens svar (tjänsten) gör inget; ägarens ja lägger planeringsuppdraget, eller blir misslyckad med
    -- ett ärende hos Claude.
    begin
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      perform zeus_stopp_hantera_339(o1);
      select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1);
      update zeus_agarbeslut set status = 'ja' where id = b.id;
      if exists (select 1 from agent_events e where e.event_type = 'byggplan_planering' and e.data ->> 'beslut' = b.id::text) then
        fel[6] := 'ett ja utan ägarens svar verkställdes';
      end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[6] := sqlerrm; end if;
    end;
    if fel[6] is null then
      begin
        update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
        perform zeus_stopp_hantera_339(o1);
        select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1);
        perform set_config('request.jwt.claims', agare, true);
        update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = b.id;
        perform set_config('request.jwt.claims', '', true);
        select * into b from zeus_agarbeslut where id = b.id;
        select t2.goal into t from agent_events e join agent_tasks t2 on t2.id = e.task_id
         where e.event_type = 'byggplan_planering' and e.data ->> 'beslut' = b.id::text;
        if b.status = 'verkstalld' then
          if t is null or t not like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%' or t not like '%Stoppad del (339): del 1 "Del ett"%'
             or t not like '%delas upp i mindre steg%' or t not like '%eller tas bort om den inte behövs%' then
            fel[6] := 'planeringsuppdraget saknas eller saknar den stoppade delen';
          end if;
        elsif b.status <> 'misslyckad' or coalesce(b.resultat, '') = '' then
          fel[6] := 'ja gav status ' || b.status;
        elsif not exists (select 1 from zeus_arende a2 where a2.kalla = 'stoppad_del' and a2.project_id = pid and a2.ansvarig = 'claude'
                            and a2.underlag ->> 'typ' = 'agarens_ja') then
          fel[6] := 'ett misslyckat ja gav inget ärende hos Claude: ' || b.resultat;
        end if;
        raise exception 'zeus_selftest_339_inre';
      exception when others then
        if sqlerrm <> 'zeus_selftest_339_inre' then fel[6] := sqlerrm; end if;
      end;
    end if;

    -- 7. Hinder för försöket med en annan familj.
    begin
      update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      if coalesce(zeus_stopp_forsok_hinder_339(o1), '') not like 'Nödstoppet%' then fel[7] := 'nödstoppet hindrade inte'; end if;
      if zeus_stopp_svep_339() <> 0 or exists (select 1 from zeus_agarbeslut where project_id = pid and bunt like 'stopp339:%') then
        fel[7] := coalesce(fel[7], 'svepet arbetade under nödstoppet');
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      if coalesce(zeus_stopp_forsok_hinder_339(o1), '') not like '%bygge.utredning_max är 0%' then fel[7] := coalesce(fel[7], 'utredning_max 0 hindrade inte'); end if;
      update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
      -- 251:s räkning: delen har redan haft sin utredning (i ett eget block som rullas tillbaka).
      begin
        insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
        values ('nasta_atgard', pid, 'utredning:' || o1, 'stopp', 'utredningsorder ' || o1, 'Självtest 339: 251:s utredning är gjord.',
                jsonb_build_object('typ', 'order', 'order', o1, 'plan', plan, 'del_nr', 1, 'klass', 'A'));
        if coalesce(zeus_stopp_forsok_hinder_339(o1), '') not like 'Zeus har redan utrett delen med en annan leverantör (251: 1 utredning%' then
          fel[7] := coalesce(fel[7], '251:s utredning hindrade inte: ' || coalesce(zeus_stopp_forsok_hinder_339(o1), 'null'));
        end if;
        raise exception 'zeus_selftest_339_inre2';
      exception when others then
        if sqlerrm <> 'zeus_selftest_339_inre2' then fel[7] := coalesce(fel[7], sqlerrm); end if;
      end;
      perform set_config('zeus.overstyrning_fn', '1', true);
      insert into zeus_overstyrningar (project_id, kontroll, kalla, order_id, till, orsak, skapad_av)
      values (pid, 'overstyr', 'sjalvtest', o1, '{"leverantor":"anthropic","modell":"claude-sonnet-5-5"}'::jsonb,
              'Självtest 339: ägarens modellval.', 'sjalvtest');
      perform set_config('zeus.overstyrning_fn', '', true);
      if coalesce(zeus_stopp_forsok_hinder_339(o1), '') not like 'Ditt modellval för delen (anthropic/claude-sonnet-5-5)%' then
        fel[7] := coalesce(fel[7], 'ägarens modellval hindrade inte: ' || coalesce(zeus_stopp_forsok_hinder_339(o1), 'null'));
      end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;

    -- 8. Stillastående (gränsen 0 timmar i provet; stoppvakten använder 6): inget väntar och inget pågår ger ett ärende
    -- hos ägaren; igen: inget nytt; när en fråga väntar (projektet rör sig) stängs ärendet.
    begin
      update zeus_agarbeslut set status = 'inaktuell', verkstalld_at = now(), resultat = 'Självtest 339.'
       where project_id = pid and status = 'vantar';
      perform zeus_stillastaende_339(6);
      if exists (select 1 from zeus_arende a2 where a2.project_id = pid and a2.kalla = 'stillastaende_vakt') then
        fel[8] := 'gränsen 6 timmar gav ett ärende för ett projekt där något hände nyss';
      end if;
      perform zeus_stillastaende_339(0);
      select count(*) into n from zeus_arende a2 where a2.project_id = pid and a2.kalla = 'stillastaende_vakt' and a2.status = 'oppen'
                                                  and a2.ansvarig = 'agaren' and a2.klass = 'info';
      if n <> 1 then fel[8] := coalesce(fel[8], n || ' ärenden efter första svepet');
      end if;
      perform zeus_stillastaende_339(0);
      if (select count(*) from zeus_arende a2 where a2.project_id = pid and a2.kalla = 'stillastaende_vakt') <> 1
         or (select max(a2.antal) from zeus_arende a2 where a2.project_id = pid and a2.kalla = 'stillastaende_vakt') <> 1 then
        fel[8] := coalesce(fel[8], 'ett andra ärende, eller samma ärende räknades upp');
      end if;
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      v := zeus_stopp_hantera_339(o1);
      perform zeus_stillastaende_339(0);
      if exists (select 1 from zeus_arende a2 where a2.project_id = pid and a2.kalla = 'stillastaende_vakt' and a2.status = 'oppen') then
        fel[8] := coalesce(fel[8], 'ärendet stängdes inte när projektet rörde sig (' || v::text || ')');
      end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;

    -- 10. Ägarens svar på "Byggorder stoppad" (185, som i drift utan project_id) gäller.
    begin
      update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet)
      values ('ovrigt', 'Byggorder stoppad: Del ett', 'Del 1 underkändes 3 gånger. Självtest 339.',
              'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
              'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.', 'zeus', 'normal')
      returning * into b;
      v := zeus_stopp_hantera_339(o1);
      if v ->> 'atgard' <> 'vantar' then fel[10] := 'en väntande Byggorder stoppad respekterades inte: ' || v::text; end if;
      begin
        perform set_config('request.jwt.claims', agare, true);
        update zeus_agarbeslut set status = 'nej', besvarad_at = now() where id = b.id;
        perform set_config('request.jwt.claims', '', true);
        perform zeus_stopp_svep_339();
        v := zeus_stopp_hantera_339(o1);
        if v ->> 'atgard' <> 'inget' or exists (select 1 from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1))
           or exists (select 1 from zeus_arende a2 where a2.kalla = 'stoppad_del' and a2.project_id = pid)
           or (select status from zeus_byggorder where id = o1) <> 'stoppad' then
          fel[10] := coalesce(fel[10], 'ägarens nej gav en åtgärd: ' || v::text);
        end if;
        raise exception 'zeus_selftest_339_inre';
      exception when others then
        if sqlerrm <> 'zeus_selftest_339_inre' then fel[10] := coalesce(fel[10], sqlerrm); end if;
      end;
      perform set_config('request.jwt.claims', agare, true);
      update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = b.id;
      perform set_config('request.jwt.claims', '', true);
      v := zeus_stopp_hantera_339(o1);
      perform zeus_stopp_svep_339();
      perform zeus_stopp_svep_339();
      select * into a from zeus_arende a2 where a2.kalla = 'stoppad_del' and a2.project_id = pid;
      if v ->> 'atgard' <> 'arende' or a.id is null or a.ansvarig <> 'claude' or a.klass <> 'arbete'
         or a.underlag ->> 'typ' <> 'agarens_ja' or a.antal <> 1 or a.beskrivning not like '%253 regel 44%' then
        fel[10] := coalesce(fel[10], 'ägarens ja gav inte ett ärende hos Claude en gång: ' || v::text || ' ' || coalesce(to_jsonb(a)::text, 'inget ärende'));
      elsif (select count(*) from zeus_arende a2 where a2.kalla = 'stoppad_del' and a2.project_id = pid) <> 1
            or exists (select 1 from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1))
            or exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok' and e.data ->> 'plan' = plan::text)
            or (select status from zeus_byggorder where id = o1) <> 'stoppad' then
        fel[10] := coalesce(fel[10], 'ägarens ja gav ett försök, en fråga eller ett andra ärende');
      end if;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[10] := coalesce(fel[10], sqlerrm); end if;
    end;

    -- 11. Utan godkänd baslinje (237/332) kan ett ja inte verkställas: ett ärende hos Claude med orsaken, ingen fråga;
    -- stoppvaktens väntande "inget nästa steg" blir inaktuell.
    begin
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      perform zeus_forstaelse_skriv_in(pid, 'import');
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation)
      values ('ovrigt', 'Projektet har inget nästa steg: Självtest 339', 'Rekommendation: Ja – låt Zeus föreslå nästa del.',
              'Zeus lägger ett planeringsuppdrag.', 'Inget görs nu.', 'stoppvakt', pid, 'hog', 'Ja – låt Zeus föreslå nästa del')
      returning * into b;
      insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', b.id, pid, null);
      if zeus_startklar_332(pid) then
        fel[11] := 'fixturen blev inte utan baslinje';
      end if;
      v := zeus_stopp_hantera_339(o1);
      select * into a from zeus_arende a2 where a2.kalla = 'stoppad_del' and a2.project_id = pid;
      if v ->> 'atgard' <> 'arende' or a.id is null or a.ansvarig <> 'claude' or a.underlag ->> 'typ' <> 'hinder'
         or a.beskrivning not like '%Därför inget nytt försök: Försök med en annan modellfamilj är avstängda%'
         or a.beskrivning not like '%Därför ingen fråga till ägaren: ett ja kan inte verkställas i dag. Projektets baslinje är inte godkänd (237/332)%' then
        fel[11] := coalesce(fel[11], 'inget ärende med orsaken: ' || v::text || ' ' || coalesce(a.beskrivning, ''));
      elsif exists (select 1 from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(plan, 1)) then
        fel[11] := coalesce(fel[11], 'en fråga ställdes fast ett ja inte kan verkställas');
      elsif (select status from zeus_agarbeslut where id = b.id) <> 'inaktuell' then
        fel[11] := coalesce(fel[11], 'frågan om nästa steg väntar kvar');
      end if;
      begin
        perform zeus_stopp_fraga_339(o1, 'Självtest 339.');
        fel[11] := coalesce(fel[11], 'zeus_stopp_fraga_339 ställde en fråga fast ett ja inte kan verkställas');
      exception when others then
        if sqlerrm not like 'zeus_spärr: 339: ett ja kan inte verkställas%' then fel[11] := coalesce(fel[11], sqlerrm); end if;
      end;
      raise exception 'zeus_selftest_339_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_339_inre' then fel[11] := coalesce(fel[11], sqlerrm); end if;
    end;

    raise exception 'zeus_selftest_339_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_339_rollback' then
      for j in 2 .. 11 loop
        if j <> 9 then fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end if;
      end loop;
    end if;
  end;

  -- 9. Källorna, indexet och rättigheterna.
  begin
    if position('perform zeus_stopp_svep_339();' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)) = 0
       or position('perform zeus_stillastaende_339(6);' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)) = 0
       or position('a.kalla = ''stoppad_del''' in pg_get_functiondef('zeus_stoppvakt()'::regprocedure)) = 0 then
      fel[9] := 'stoppvakten anropar inte 339 eller saknar spärren i del c';
    elsif position('zeus_byggplan_beroenden_angivna_339(pl.delar)' in pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure)) = 0
       or position('zeus_byggplan_beroenden_angivna_339(pl.delar)' in pg_get_functiondef('zeus_byggorder_nasta(uuid)'::regprocedure)) = 0
       or position('zeus_byggplan_beroenden_angivna_339(pl.delar)' in pg_get_functiondef('zeus_projektens_lage()'::regprocedure)) = 0 then
      fel[9] := 'utdelningen, nästa order eller projektläget saknar 339';
    elsif not exists (select 1 from pg_index i where i.indexrelid = to_regclass('public.zeus_agarbeslut_stopp339_en_fraga')
                        and i.indisunique) then
      fel[9] := 'bunten saknar sitt unika index';
    elsif exists (select 1 from pg_proc p join pg_namespace s on s.oid = p.pronamespace
                   where s.nspname = 'public' and p.proname ~ '^zeus_.*_339$'
                     and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                          or has_function_privilege('service_role', p.oid, 'execute'))) then
      fel[9] := 'en 339-funktion kan köras av en API-roll';
    end if;
  exception when others then fel[9] := sqlerrm;
  end;

  perform set_config('request.jwt.claims', '', true);
  for j in 1 .. 11 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_stopp_339() from public, anon, authenticated, service_role;

-- ================================================================ 10. efterkontroll
do $efter339$
declare
  n int;
begin
  select count(*) into n from zeus_selftest_stopp_339() where ok is not true;
  if n > 0 then
    raise exception 'zeus_spärr: 339: självtestet har % röda delar: %', n,
      (select string_agg(test || ': ' || detalj, ' | ') from zeus_selftest_stopp_339() where ok is not true);
  end if;
end $efter339$;
