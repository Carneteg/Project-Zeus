-- 251: nästa åtgärd efter fel. Ett avslutat eller misslyckat byggförsök leder till rätt nästa åtgärd i stället för ett
-- dött stopp eller en fråga till ägaren [C-listad: ändrar skyddet mot loopar, Tobias mergar].
--
-- Tobias 2026-11-06: "Sluta kedjan så att avslutade eller misslyckade uppdrag automatiskt leder till rätt nästa
-- åtgärd." Principerna: saknade bevis blir en uppgift, inte ett underkännande; hinder löses aktivt (utred, pröva
-- alternativ, använd andra modeller); ägaren frågas bara vid riktiga gafflar (riktning, budget över taken, nycklar). Sedan 252 är
-- det gemensamma månadstaket det enda penningtaket, och 251 ställer ingen egen budgetfråga.
-- Ägarens godkännande av ändringen i skyddet mot loopar, Tobias i chatten 2026-11-06 ("no, you are right"): samma fel
-- två gånger ger exakt en utredning med ett annat angreppssätt eller en annan modell, själv begränsad av gränserna
-- för försök, eskaleringstrappan och taken; först om den också misslyckas får han en fråga. Ändringen är klass C
-- (docs/zeus/AUTONOMI.md: skyddet mot loopar och taket per körning); Tobias mergar och säger ja till driften.
--
-- Läget i drift 2026-11-06: order a69c8518 (Polymorphic, del 1, plan 8ad1209e) står som planerad med sitt uppdrag i
-- felkön. Förbedömningen (203–245, zeus_byggorder_forbedomning_spara) stoppade den med "Samma fel (kostnadstak) två
-- gånger i rad på olika nivåer; Zeus slutar försöka." Båda stoppen kom före 245 (taket per körning efter verklig
-- byggkostnad, i drift 2026-11-06 16:34 UTC), när taket var 1,5 × en för låg prognos. De tidigare ordrarna för delen
-- (7a2543f4, e85ac66e) underkändes med "CI är röd: test: failure" i projektets repo. zeus_byggorder_budget_zeus nekar
-- ("ordern stoppades inte på budget"), och inget annat startar om ordern: ett dött stopp.
--
-- 1. Samma fel två gånger: en utredningsorder, inte ett stopp. zeus_byggorder_forbedomning_spara (245:s funktion,
--    kopierad i sin helhet; ändringarna är märkta 251): när regeln "samma fel två gånger i rad på olika nivåer" slår
--    till, eller trappan är slut, och felet inte är ett miljöfel (249/250 tar dem), avslutas ordern som underkänd och
--    en utredningsorder läggs (zeus_nasta_atgard_utredningsorder: nästa rättning för delen, foregaende = ordern, samma
--    budgetram, ingen prövning mot planens byggbudget (252 tog bort småtaken), och målet med de tidigare felen som
--    underlag:
--    försöken med leverantör, nivå, felsignatur och sammanfattning, de röda CI-jobben, den senaste granskningen och
--    uppmaningen att först ta reda på orsaken). Ordern får ett eget uppdrag (185/188:s vanliga väg för en rättning)
--    och därmed egna försök: governance.v1.json (attempts.task_total_maximum 2, sedan eskalering) räknas för
--    utredningens uppdrag, inte för det uppdrag som redan har misslyckats två gånger, så regeln eskalerar inte direkt
--    till ägaren. Det gamla uppdraget avslutas (cancelled, "Ersatt av utredningsorder", 146 frigör reservationen) och
--    förbedömningen svarar som 227:s väntan (vanta) med utredningsordern, så molnet loggar inget försök och avslutar
--    körningen med orsaken ersatt_utredning (cloud/projektpr.py, Ersatt), inte 227:s vantar_leverantor. Förbedömningen känner igen
--    utredningsordern (zeus_nasta_atgard_ar_utredning) och väljer en byggare från en annan leverantör än de som har
--    misslyckats i kedjan (zeus_nasta_atgard_kedja, zeus_nasta_atgard_leverantorer), helst på minst den högsta nivån
--    som misslyckades. Inget eget kostnadstak (Tobias 2026-11-06: alla små tak bort): utredningen begränsas av antalet,
--    exakt en per plandel, som är skyddet mot loopar; taket per körning är 245:s tid och steg (252: inget kostnadstak per körning), och
--    det enda penningtaket är det gemensamma månadstaket (10 000 kr, 255). Utredningen loggas i zeus_sjalvandring (vad nasta_atgard, klass A, nyckel utredning:<utredningsorder>) och
--    som händelsen nasta_atgard_utredning. Gränsen: exakt en utredning per plandel (zeus_nasta_atgard_tillaten räknar
--    självändringarna för planens del; bygge.utredning_max är 0 eller 1). Misslyckas utredningsordern med samma fel
--    två gånger (eller tar trappan slut) stoppar förbedömningen och ägaren frågas med gaffeln riktning ("också efter
--    Zeus utredning med en annan leverantör (251) … Gaffel: riktning"); kan ingen annan leverantör anropas blir den
--    nyckel. 251 ställer ingen budgetfråga (252: inga småtak; 203:s budgetfråga i 245:s kopia nås bara i prov,
--    zeus_smatak_prov). Ingen annan väg leder till ägaren.
-- 2. Röda tester: en rättning med CI-bevisen, sedan en utredningsorder. zeus_byggorder_granskad (229:s funktion,
--    kopierad i sin helhet; ändringarna är märkta 251): när molnet underkänner med "CI är röd: …" och minst ett rött
--    jobb är projektets eget (inte förhandsvisningen, inte "avgör inte", inte ett jobb som inte kunde starta;
--    zeus_nasta_atgard_ci_roda, och 249:s zeus_ci_bara_miljo om den finns) får rättningsordern ett avsnitt
--    "CI-bevis (251)" med jobbens namn och uppmaningen att köra proven lokalt, före resten av målet så att det inte
--    kortas bort. Rättningarna är som förut högst bygge.max_rattningar (2), 229:s regler (planens återstod stoppar inte sedan 252). När de är slut och
--    testerna fortfarande föll läggs en utredningsorder (rättning nummer max + 1, samma budget,
--    med CI-bevisen och uppmaningen att byta angreppssätt i målet; loggad som ovan med typ order). Förbedömningen
--    känner igen den (zeus_nasta_atgard_ar_utredning) och väljer en annan leverantör än kedjans, med eget uppdrag och
--    eget tak per körning som i 1. Den räknas mot samma
--    gräns: en utredning per plandel. Underkänns den stoppas delen och ägaren frågas som förut (185:s fråga om en ny
--    version av planen: riktning).
-- 3. Inaktuella bevis. Ett stopp vid kostnadstaket före 245 (zeus_forsok.skapad_at före 2026-11-06 16:34 UTC,
--    zeus_korningstak_245_fran) räknas inte som "samma fel" efter 245: taket bygger nu på verklig byggkostnad.
--    Förbedömningens egna stopp (felsignatur forbedomning, 0,03 kr) är inte heller bevis på att bygget misslyckas.
--    zeus_forsok_gammalt_bevis(felsignatur, tid) avgör det; förbedömningen läser regeln och trappan
--    (zeus_byggorder_trappsteg_aktuell, 203:s trappa med samma undantag) med det. 203:s zeus_byggorder_trappsteg ändras
--    inte (249 kräver dess kropp).
--    Bakåt: zeus_nasta_atgard_backfill_251() (anropas en gång nedan, idempotent, raderar inget) öppnar igen en order
--    som är planerad i en godkänd plan, vars senaste förbedömning de senaste 7 dagarna stoppade med "Samma fel" eller
--    "Trappan är slut" och vars uppdrag ligger i felkön, när stoppet bara berodde på inaktuella bevis (regeln slår inte
--    längre till och ett stopp före 245 finns) eller när utredningen nu får göras. Den stänger i osäkra fall: inget
--    görs under nödstoppet, när projektet pausar, när en körning är begärd eller startad, när ett nyare försök finns,
--    när ägaren har valt något annat än stoppets rekommendation "Claude utreder" (ett nej, eller ett ja på en annan
--    rekommendation) eller har ett eget val för ordern, när uppdraget inte ligger i felkön, och när ordern redan har
--    öppnats igen av 251 (raden aterupptagen:<order> eller händelsen, en gång per order). En fråga som är misslyckad,
--    inaktuell eller väntar, och ett ja på "Claude utreder" som inte verkställts, blockerar inte: utredningen är 251:s
--    nästa åtgärd. Omstarten går genom zeus_byggorder_kor_igen (229, eller 243:s med kanvasens spärr) med via
--    nasta_atgard_251; förbedömningens väntande fråga för ordern blir inaktuell och ett ja på "Claude utreder"
--    verkställt; ändringen loggas i zeus_sjalvandring (nyckel aterupptagen:<order>, räknas inte som utredning) och i
--    händelsen nasta_atgard_backfill_251. I drift väntas a69c8518 öppnas igen: dess fråga d464110b (svaret "Claude
--    utreder") är markerad misslyckad efter utredningen, som fann att bevisen var inaktuella.
-- 4. Gränser (skyddet mot loopar behålls, det försvagas inte): rättningarna högst bygge.max_rattningar (oförändrad),
--    utredningen exakt en per plandel (bygge.utredning_max, max 1, att stänga av är 0; antalet är skyddet mot loopar),
--    utredningsorderns eget uppdrag med försöken i governance.v1.json, 245:s tak per körning (tid och steg; inget
--    kostnadstak sedan 252), 229:s höjningar, 245:s omstart en gång per order. Inget eget
--    kostnadstak för utredningen: Tobias tog bort alla små tak 2026-11-06 (kvar: det gemensamma månadstaket, 10 000 kr
--    totalt sedan 255, skyddet mot loopar, larmet om takten och nödstoppet). Självtestet visar gränsen: en
--    tredje gång med samma fel ger en fråga och ingen ny utredning, och en underkänd utredningsorder ger ingen ny order.
--    Äldre självtester (zeus.modellbudget_prov, 201) ser 251 avstängt, som 229 och 245.
-- 5. 249 och 250. 249 (PR #586, gren claude/249-kostnad-miljo: kostnaden per order och miljöfel) ersätter också
--    zeus_byggorder_granskad. Ordningen är 249 -> 251: 251:s granskning är 249:s version (229:s med 249:s miljöfel:
--    omkörning en gång, sedan ett undersökningsuppdrag) med 251:s ändringar ovanpå, båda märkta, och spärren överst
--    kräver 249 (zeus_ci_bara_miljo och 249:s granskning). Merga 249 först; 251 går inte in före 249. Övriga
--    funktioner som 249 ersätter (zeus_felsignatur, zeus_forsok_underkant, zeus_byggorder_inlamnad,
--    zeus_byggorder_aterkoppla, zeus_modell_effektivitet, zeus_selftest_tidslinje) ersätts inte av 251. Ett samma fel
--    med felsignaturen miljo utreds inte (249 kör om och undersöker miljöfel, också HTTP 401/403 som 250 tar), och
--    zeus_nasta_atgard_ci_roda läser 249:s zeus_ci_bara_miljo. 250 (claude/250-kallatkomst, fel i åtkomsten till
--    repot) fanns inte pushad 2026-11-06; den ska inte ersätta zeus_byggorder_forbedomning_spara eller
--    zeus_byggorder_granskad utan att utgå från 251:s version.
-- 6. zeus_selftest_nasta_atgard_251(): prov i en återrullad transaktion. tests/db/nasta_atgard_251.sql kör det med
--    mutationsprov.
--
-- Ersätter (kopierade i sin helhet): zeus_byggorder_forbedomning_spara (245), zeus_byggorder_granskad (249:s, som
-- är 229:s med 249:s miljöfel) och zeus_byggorder_vantar (229: molnets väntan; för en utredningsorder räknas kedjans
-- misslyckade leverantörer som upptagna). Driftordning: 245 -> 249 -> 251 (spärr överst: 245:s förbedömning med taket för den
-- valda modellen, 249:s granskning med miljöfelen och zeus_ci_bara_miljo, och zeus_byggorder_kor_igen måste finnas),
-- 250 fri mot 251 (se 5). Ny inställning bygge.utredning_max (skyddet mot loopar, klass C) och värdet nasta_atgard i
-- zeus_sjalvandring_vad_check (lagt till de värden som finns, som 243). Inget raderas och inga befintliga rader skrivs
-- om, utom backfillens omstart (uppdraget i felkön blir väntande genom 229:s funktion) och den väntande frågan som blir
-- inaktuell. Inga nya rättigheter för API-rollerna.

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_byggorder_forbedomning_spara(uuid,jsonb)') is null
     or to_regprocedure('zeus_byggorder_granskad(uuid,boolean,text)') is null
     or to_regprocedure('zeus_byggorder_kor_igen(uuid,uuid,boolean,text,text)') is null
     or to_regprocedure('zeus_korningstak_omforsok_svep()') is null
     or to_regprocedure('zeus_forsok_tak(numeric,numeric,uuid,text,text,text)') is null
     or to_regprocedure('zeus_byggorder_trappsteg(uuid,integer)') is null
     or to_regprocedure('zeus_agarbeslut_verkstall(uuid,text,text)') is null
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure)
          not like '%zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass)%'
     or pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure)
          not like '%Samma fel (%) två gånger i rad på olika nivåer; Zeus slutar försöka.%'
     or pg_get_functiondef('zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure) not like '%perform zeus_byggorder_budget_las(p_order);%'
     or to_regprocedure('zeus_ci_bara_miljo(text)') is null
     or to_regprocedure('zeus_miljo_undersok(uuid,text)') is null
     or pg_get_functiondef('zeus_byggorder_granskad(uuid,boolean,text)'::regprocedure) not like '%zeus_miljo_omforsok_anvand(o.id)%'
     or to_regprocedure('zeus_byggorder_vantar(uuid)') is null
     or pg_get_functiondef('zeus_byggorder_vantar(uuid)'::regprocedure) not like '%zeus_byggorder_budget_sjalv_tak(p_order, false, ''forbedomning_vantan'')%'
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check') then
    raise exception '251 kräver 245 (förbedömningen med taket för den valda modellen och omstarten), 229 (kör om, molnets väntan) och 249 (granskningen med miljöfelen, zeus_ci_bara_miljo): kör dem först';
  end if;
end $ordning$;

-- ================================================================ 0. inställningen och självändringen

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.utredning_max', '1', '1', 'heltal', 0, 1, null, 'utredningar',
   'Skyddet mot loopar (251, klass C): när samma fel kommer två gånger i rad, trappan är slut eller testerna föll efter sista rättningen utreder Zeus med en annan leverantör, högst så här många gånger per plandel (0 = av, som före 251). Därefter frågas ägaren.')
on conflict (nyckel) do nothing;

-- Värdet nasta_atgard läggs till de värden som finns nu (inte en fast lista), som 243 gör med kanvas.
do $vad$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_sjalvandring_vad_check' and c.conrelid = 'zeus_sjalvandring'::regclass;
  if v_def is null then
    raise exception '251: zeus_sjalvandring_vad_check saknas';
  end if;
  if v_def like '%''nasta_atgard''%' then
    return;
  end if;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(v_def, '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 then
    raise exception '251: kunde inte läsa värdena i zeus_sjalvandring_vad_check (%)', v_def;
  end if;
  v_vals := v_vals || array['nasta_atgard'];
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $vad$;

-- ================================================================ 3. inaktuella bevis

-- När 245 (taket per körning efter verklig byggkostnad) gick i drift.
create or replace function zeus_korningstak_245_fran()
returns timestamptz language sql immutable set search_path = public as $$
  select timestamptz '2026-11-06 16:34:00+00'
$$;
revoke all on function zeus_korningstak_245_fran() from public, anon, authenticated, service_role;

-- Är försöket ett inaktuellt bevis? Ett stopp vid kostnadstaket före 245 och förbedömningens egna stopp.
create or replace function zeus_forsok_gammalt_bevis(p_felsignatur text, p_skapad timestamptz)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_felsignatur = 'forbedomning', false)
      or coalesce(p_felsignatur = 'kostnadstak' and p_skapad < zeus_korningstak_245_fran(), false)
$$;
revoke all on function zeus_forsok_gammalt_bevis(text, timestamptz) from public, anon, authenticated, service_role;

-- 203:s trappa utan inaktuella bevis.
create or replace function zeus_byggorder_trappsteg_aktuell(p_order uuid, p_min_niva int)
returns int language sql stable set search_path = public as $$
  select greatest(p_min_niva, coalesce((select max(niva) + 1 from (
           select niva from zeus_forsok where order_id = p_order and niva between 1 and 3
              and zeus_forsok_underkant(resultat, felsignatur)
              and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)
            group by niva having count(*) >= 2) x), 1))
$$;
revoke all on function zeus_byggorder_trappsteg_aktuell(uuid, int) from public, anon, authenticated, service_role;

-- Regeln "samma fel två gånger i rad på olika nivåer" (203) utan inaktuella bevis: felsignaturen, annars null.
create or replace function zeus_nasta_atgard_samma_fel(p_order uuid)
returns text language plpgsql stable set search_path = public as $$
declare
  v zeus_forsok[];
begin
  select array_agg(f order by f.id desc) into v
    from (select * from zeus_forsok where order_id = p_order and resultat <> 'godkand'
            and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)
          order by id desc limit 2) f;
  if array_length(v, 1) = 2 and v[1].felsignatur = v[2].felsignatur and v[1].niva is distinct from v[2].niva then
    return v[1].felsignatur;
  end if;
  return null;
end $$;
revoke all on function zeus_nasta_atgard_samma_fel(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 1–2. utredningen

-- Ordern och dess föregående rättningar (185:s foregaende), högst 10 led.
create or replace function zeus_nasta_atgard_kedja(p_order uuid)
returns uuid[] language sql stable set search_path = public as $$
  with recursive k(id, foregaende, n) as (
    select o.id, o.foregaende, 1 from zeus_byggorder o where o.id = p_order
    union all
    select o.id, o.foregaende, k.n + 1 from zeus_byggorder o join k on o.id = k.foregaende where k.n < 10)
  select coalesce(array_agg(id), '{}'::uuid[]) from k
$$;
revoke all on function zeus_nasta_atgard_kedja(uuid) from public, anon, authenticated, service_role;

-- Leverantörerna och den högsta nivån bland kedjans misslyckade försök (inte inaktuella bevis, miljöfel eller provuppgifter).
create or replace function zeus_nasta_atgard_leverantorer(p_order uuid)
returns text[] language sql stable set search_path = public as $$
  select coalesce(array_agg(distinct f.provider order by f.provider), '{}'::text[])
    from zeus_forsok f
   where f.order_id = any(zeus_nasta_atgard_kedja(p_order)) and f.resultat <> 'godkand' and f.provider is not null
     and not f.testfall and coalesce(f.felsignatur, '') <> 'miljo' and not zeus_forsok_gammalt_bevis(f.felsignatur, f.skapad_at)
$$;
revoke all on function zeus_nasta_atgard_leverantorer(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_nasta_atgard_niva(p_order uuid)
returns int language sql stable set search_path = public as $$
  select max(f.niva)
    from zeus_forsok f
   where f.order_id = any(zeus_nasta_atgard_kedja(p_order)) and f.resultat <> 'godkand' and f.provider is not null
     and not f.testfall and coalesce(f.felsignatur, '') <> 'miljo' and not zeus_forsok_gammalt_bevis(f.felsignatur, f.skapad_at)
$$;
revoke all on function zeus_nasta_atgard_niva(uuid) from public, anon, authenticated, service_role;

-- Antalet utredningar för orderns plandel (alla ordrar med samma plan och del), ångrade eller inte.
create or replace function zeus_nasta_atgard_antal(p_order uuid)
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int
    from zeus_sjalvandring s join zeus_byggorder o on o.id = p_order
   where s.vad = 'nasta_atgard' and s.nyckel like 'utredning:%'
     and s.bevis ->> 'plan' = o.plan_id::text and s.bevis ->> 'del_nr' = o.del_nr::text
$$;
revoke all on function zeus_nasta_atgard_antal(uuid) from public, anon, authenticated, service_role;

-- Får Zeus utreda nu? Inte under nödstoppet eller i äldre självtester, och högst bygge.utredning_max (0 eller 1) per plandel.
create or replace function zeus_nasta_atgard_tillaten(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
     and not coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
     and exists (select 1 from zeus_byggorder o where o.id = p_order)
     and zeus_nasta_atgard_antal(p_order)
         < least(greatest(coalesce((zeus_installning('bygge.utredning_max') #>> '{}')::int, 1), 0), 1)
$$;
revoke all on function zeus_nasta_atgard_tillaten(uuid) from public, anon, authenticated, service_role;

-- Är utredningen redan gjord för plandelen?
create or replace function zeus_nasta_atgard_anvand(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' and zeus_nasta_atgard_antal(p_order) >= 1
$$;
revoke all on function zeus_nasta_atgard_anvand(uuid) from public, anon, authenticated, service_role;

-- Är ordern en utredningsorder (förbedömningens eller granskningens)? Den byggs med en annan leverantör än de som
-- misslyckades före den; misslyckas den själv med samma fel två gånger, eller tar trappan slut, frågas ägaren (se 1).
create or replace function zeus_nasta_atgard_ar_utredning(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
     and exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'utredning:' || p_order)
$$;
revoke all on function zeus_nasta_atgard_ar_utredning(uuid) from public, anon, authenticated, service_role;

-- Projektets egna röda jobb i molnets "CI är röd: …" (cloud/projektpr.py), annars null. Inte förhandsvisningen
-- (EJ_AVGORANDE_JOBB), inte rader som "avgör inte", inte ett jobb som inte kunde starta, inte "CI kunde inte läsas"
-- och inte "CI blev inte klar". Säger 249:s zeus_ci_bara_miljo att texten bara är miljön gäller den.
create or replace function zeus_nasta_atgard_ci_roda(p_text text)
returns text[] language plpgsql stable set search_path = public as $$
declare
  v_miljo boolean;
  v_jobb text[];
begin
  if p_text is null or p_text not like 'CI är röd: %' then
    return null;
  end if;
  v_miljo := zeus_ci_bara_miljo(p_text);  -- 249
  if coalesce(v_miljo, false) then
    return null;
  end if;
  select array_agg(distinct substring(x from '^(.+): [a-z_]+$') order by substring(x from '^(.+): [a-z_]+$'))
    into v_jobb
    from regexp_split_to_table(substring(p_text from '^CI är röd: (.*)$'), '; ') x
   where x ~ '^.+: [a-z_]+$'
     and x !~ '\([^()]*avgör inte\): [a-z_]*$'
     and x !~ ': (success|neutral|skipped|startup_failure)$'
     and substring(x from '^(.+): [a-z_]+$') <> 'forhandsvisning';
  return v_jobb;
end $$;
revoke all on function zeus_nasta_atgard_ci_roda(text) from public, anon, authenticated, service_role;

-- Avsnittet CI-bevis i en rättnings- eller utredningsorders mål, annars null.
create or replace function zeus_nasta_atgard_ci_avsnitt(p_text text)
returns text language sql stable set search_path = public as $$
  select 'CI-bevis (251): projektets egna tester föll i ' || array_to_string(j, ', ')
         || '. Kör samma prov lokalt, läs felutskriften och rätta orsaken i koden; ändra inte proven för att få dem gröna '
         || 'om ordern inte kräver det.'
    from (select zeus_nasta_atgard_ci_roda(p_text) as j) x
   where j is not null
$$;
revoke all on function zeus_nasta_atgard_ci_avsnitt(text) from public, anon, authenticated, service_role;

-- Underlaget som utredningens byggare får (molnet skickar det som "Tidigare försök", högst 1 500 tecken). CI-bevisen
-- står före försöken, så att de inte kortas bort.
create or replace function zeus_nasta_atgard_bevis(p_order uuid)
returns text language sql stable security definer set search_path = public as $$
  select left('UTREDNING (251): samma fel har kommit igen, eller trappan eller rättningarna är slut. Ta först reda på '
    || 'orsaken innan du ändrar något: läs felen nedan, kör projektets prov lokalt (samma kommandon som CI) och jämför '
    || 'med vad de tidigare försöken gjorde. Välj ett annat angreppssätt än de försök som misslyckades.'
    || coalesce(E'\n' || (
         select zeus_nasta_atgard_ci_avsnitt(o.utfall) from zeus_byggorder o
          where o.id = any(zeus_nasta_atgard_kedja(p_order)) and zeus_nasta_atgard_ci_avsnitt(o.utfall) is not null
          order by o.forsok desc, o.created_at desc limit 1), '')
    || coalesce(E'\nMisslyckade försök:\n' || (
         select string_agg('- försök ' || f.id || ' (' || coalesce(f.provider || '/' || f.model, '?') || ', nivå '
                           || coalesce(f.niva::text, '?') || '): ' || coalesce(f.felsignatur, f.resultat)
                           || coalesce(' – ' || left(f.sammanfattning, 160), ''), E'\n' order by f.id desc)
           from (select * from zeus_forsok x
                  where x.order_id = any(zeus_nasta_atgard_kedja(p_order)) and x.resultat <> 'godkand' and not x.testfall
                    and not zeus_forsok_gammalt_bevis(x.felsignatur, x.skapad_at)
                  order by x.id desc limit 4) f), '')
    || coalesce(E'\nSenaste granskningen: ' || (
         select left(regexp_replace(o.utfall, '\s+', ' ', 'g'), 300) from zeus_byggorder o
          where o.id = any(zeus_nasta_atgard_kedja(p_order)) and o.id <> p_order and o.utfall is not null
          order by o.forsok desc, o.created_at desc limit 1), ''), 1500)
$$;
revoke all on function zeus_nasta_atgard_bevis(uuid) from public, anon, authenticated, service_role;

-- Loggar en utredning: zeus_sjalvandring (vad nasta_atgard, klass A) och händelsen nasta_atgard_utredning.
create or replace function zeus_nasta_atgard_logga(p_order uuid, p_task uuid, p_typ text, p_till text, p_motivering text, p_bevis jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_id bigint;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or p_typ not in ('samma_fel', 'trappan', 'order') then
    raise exception 'zeus_spärr: utredningen saknar order eller har en okänd typ';
  end if;
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('nasta_atgard', o.project_id, 'utredning:' || o.id, 'stopp', left(coalesce(p_till, p_typ), 500),
          left(rpad(coalesce(p_motivering, ''), 10, '.'), 2000),
          coalesce(p_bevis, '{}'::jsonb) || jsonb_build_object('typ', p_typ, 'order', o.id, 'plan', o.plan_id, 'del_nr', o.del_nr,
                                                               'task', p_task, 'klass', 'A'))
  returning id into v_id;
  insert into agent_events (task_id, event_type, data) values (p_task, 'nasta_atgard_utredning',
    jsonb_build_object('order', o.id, 'typ', p_typ, 'till', p_till, 'sjalvandring', v_id, 'plan', o.plan_id, 'del_nr', o.del_nr));
  return v_id;
end $$;
revoke all on function zeus_nasta_atgard_logga(uuid, uuid, text, text, text, jsonb) from public, anon, authenticated, service_role;

-- Lägger utredningsordern för delen: nästa rättning (forsok + 1, foregaende = ordern) med samma budgetram. Ingen
-- prövning mot planens byggbudget (252, Tobias 2026-11-06: inga småtak; det gemensamma månadstaket gäller i växeln).
-- En order som planeras eller byggs avslutas först som underkänd (förbedömningens väg); granskningens order är redan
-- underkänd. Loggas med zeus_nasta_atgard_logga.
create or replace function zeus_nasta_atgard_utredningsorder(p_order uuid, p_task uuid, p_typ text, p_orsak text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_ny uuid;
  v_orsak text := left(btrim(coalesce(p_orsak, 'okänd orsak')), 500);
begin
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or p_typ not in ('samma_fel', 'trappan', 'order') then
    raise exception 'zeus_spärr: utredningsordern saknar order eller har en okänd typ';
  end if;
  if o.status not in ('planerad', 'byggs', 'underkand') then
    raise exception 'zeus_spärr: ordern är % och kan inte utredas', o.status;
  end if;
  -- Budgetlåset (229) är taget, så ingen samtidig höjning eller order ändrar ordern under tiden.
  perform zeus_byggorder_budget_las(o.id);
  perform set_config('zeus.byggorder_fn', '1', true);
  if o.status in ('planerad', 'byggs') then
    update zeus_byggorder set status = 'underkand', uppdaterad_at = now(),
           utfall = left('Förbedömningen (251): ' || v_orsak || '. En utredningsorder tar över delen.', 2000)
     where id = o.id;
  end if;
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
  values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
          left(left(o.mal, 1900) || E'\n\nUtredningsorder (251): ' || v_orsak || E'.\n' || zeus_nasta_atgard_bevis(o.id), 4000),  -- plats för underlaget (högst 1 500)
          o.klart_nar, o.sokvagar, o.budget_sek)
  returning id into v_ny;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_nasta_atgard_logga(v_ny, p_task, p_typ, 'utredningsorder ' || v_ny,
    v_orsak || ': Zeus lägger utredningsorder ' || v_ny || ' med ett eget uppdrag och en annan leverantör i stället för att '
    || 'stoppa eller fråga (251).',
    jsonb_build_object('foregaende', o.id, 'orsak', v_orsak, 'budget_sek', o.budget_sek));
  return v_ny;
end $$;
revoke all on function zeus_nasta_atgard_utredningsorder(uuid, uuid, text, text) from public, anon, authenticated, service_role;

-- ================================================================ 1. förbedömningen

-- 245:s funktion (229:s med 245:s tak för den valda modellen), kopierad i sin helhet; ändringarna är märkta 251.
create or replace function zeus_byggorder_forbedomning_spara(p_task uuid, p_bedomning jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  b jsonb := coalesce(p_bedomning, '{}'::jsonb);
  v_typ text; v_svar text; v_niva int; v_tin bigint; v_tout bigint; v_min numeric; v_risk text; v_dela boolean;
  v_forslag jsonb; v_mot text;
  v_est numeric;  -- 207: väntad tid i minuter (modellens bedömning och orderns egen historik)
  v_bid uuid;
  v_kvar numeric;
  v_steg int;
  v_per_niva jsonb;
  v_senaste zeus_forsok[];
  k record;
  v_klass text;
  gr jsonb;
  v_orsak text; v_rek text; v_alt jsonb; v_kost numeric;
  v_val jsonb;
  v_tidigare text;
  v_agar jsonb;  -- 210: ägarens val för ordern (zeus_beslut_overstyr), annars null
  v_auto_max numeric := coalesce((zeus_installning('bygge.tid_auto_max_min') #>> '{}')::numeric, 30);  -- 224
  v_tid uuid;  -- 224
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);  -- 226
  v_tal int;  -- 226: orderns tal 0–99, samma som 189/190
  v_utf boolean := false;  -- 226: valet gjordes genom utforskning
  v_utf_avstod text;  -- 226: utforskningen prövades men modellen rymdes inte
  v_billigast text;  -- 226: trappans billigaste val när utforskningen valde en annan
  u record;  -- 226: den minst prövade kandidaten på steget
  v_provade bigint;  -- 226: avslutade byggförsök för den utforskade modellen
  v_hoj text;  -- 229
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
  v_samma boolean;  -- 251: samma fel två gånger i rad på olika nivåer (inaktuella bevis räknas inte)
  v_utr text;  -- 251: utredningen som gäller (samma_fel, trappan eller order), annars null
  v_utr_niva int;  -- 251: den högsta nivån bland delens misslyckade försök
  v_misslyckade text[] := '{}';  -- 251: leverantörer med misslyckade försök på delen
  v_utr_order uuid;  -- 251: utredningsordern som tar över delen
  v_uppdrag agent_tasks;  -- 251: uppdraget som ersätts, låst
  v_utr_hinder text;  -- 251: varför utredningsordern inte kunde läggas
  v_vanta_niva int;  -- 251: nivån som utredningens väntan sparar (den bästa upptagna andra leverantörens)
  v_vanta_pa boolean := coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false);  -- 251: som 227
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  -- 229: låset för budgethöjningar först, före orderns rad (samma ordning som höjningarna).
  perform zeus_byggorder_budget_las((select x.id from zeus_byggorder x where x.task_id = p_task and x.status in ('planerad', 'byggs') limit 1));
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
  -- 226: förbedömningar i samma projekt körs en i taget, så att två syskon inte väljer samma lediga leverantör utan
  -- att se varandras val. Transaktionslåset släpps när förbedömningen avslutas, även vid fel.
  perform pg_advisory_xact_lock(hashtext('zeus_forbedomning_projekt'), hashtext(o.project_id::text));
  -- 210: ägarens val gäller före Zeus eget. En godkänd tid från ägaren följer med till en rättningsorder.
  v_agar := zeus_byggorder_agarval(o.id);
  if (v_agar ->> 'godkand_min') is not null and o.godkand_min is null then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set godkand_min = (v_agar ->> 'godkand_min')::numeric where id = o.id returning * into o;
    perform set_config('zeus.byggorder_fn', '', true);
  end if;
  begin
    v_typ := coalesce(b ->> 'typ', 'kod');
    v_svar := b ->> 'svarighet';
    v_niva := (b ->> 'min_niva')::int;
    v_tin := (b ->> 'tokens_in')::bigint;
    v_tout := (b ->> 'tokens_out')::bigint;
    v_min := (b ->> 'minuter')::numeric;
    v_risk := b ->> 'risk_tid';
    v_dela := (b ->> 'dela')::boolean;
  exception when others then
    raise exception 'zeus_spärr: förbedömningen har fel format';
  end;
  v_forslag := coalesce(b -> 'delningsforslag', '[]'::jsonb);
  v_mot := left(btrim(coalesce(b ->> 'motivering', '')), 2000);
  if v_svar not in ('lag', 'medel', 'hog') or v_niva not between 1 and 3 or v_tin is null or v_tout is null
     or v_min is null or v_risk not in ('lag', 'medel', 'hog') or v_dela is null
     or v_typ not in ('kod', 'text', 'analys', 'research', 'bild', 'annat')
     or jsonb_typeof(v_forslag) <> 'array' or jsonb_array_length(v_forslag) > 6 or length(v_mot) < 10 then
    raise exception 'zeus_spärr: förbedömningen saknar fält eller har fel värden';
  end if;
  v_tin := greatest(1000, least(v_tin, 20000000));
  v_tout := greatest(100, least(v_tout, 2000000));
  v_min := least(v_min, 600);
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  v_steg := zeus_byggorder_trappsteg_aktuell(o.id, v_niva);  -- 251: stopp vid kostnadstaket före 245 räknas inte
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand'
            and not zeus_forsok_gammalt_bevis(felsignatur, skapad_at)  -- 251
          order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;
  -- 251: nästa åtgärd i stället för stopp. Samma fel två gånger i rad (miljöfel undantagna, 249/250) eller slut på
  -- trappan ger en utredningsorder, högst en per plandel (zeus_nasta_atgard_tillaten). En utredningsorder som ännu inte
  -- har misslyckats (zeus_nasta_atgard_ar_utredning) byggs med en annan leverantör än kedjans.
  v_samma := coalesce(array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
                      and v_senaste[1].niva is distinct from v_senaste[2].niva, false);
  if v_agar ->> 'modell' is null and not (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    if (v_samma and v_senaste[1].felsignatur is distinct from 'miljo') or (not v_samma and v_steg > 3) then
      if zeus_nasta_atgard_tillaten(o.id) then
        v_utr := case when v_samma then 'samma_fel' else 'trappan' end;
      end if;
    elsif not v_samma and zeus_nasta_atgard_ar_utredning(o.id) then
      v_utr := 'order';
    end if;
  end if;
  -- 251: samma fel eller slut på trappan. Ordern avslutas som underkänd och en utredningsorder tar över med ett eget
  -- uppdrag (egna försök enligt governance.v1.json, inte det här uppdragets), samma budgetram och 245:s tak per
  -- körning (tid och steg). Uppdraget avslutas här (cancelled) och molnet loggar inget försök (vanta).
  if v_utr in ('samma_fel', 'trappan') and not exists (
       select 1 from zeus_modell_formaga f
        where f.vag = 'api' and f.niva >= v_niva and zeus_modell_anropbar(f.provider, f.model)
          and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                        and r.klass in ('koda-liten', 'koda-stor'))
          and not f.provider = any(coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]))) then
    v_utr_hinder := 'nyckel';  -- ingen annan leverantör kan anropas: gaffeln nyckel nedan, ingen utredningsorder
    v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.id), '{}'::text[]);
    v_utr := null;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    -- Granskningen av #587 (Qodo): uppdraget låses och måste köras av den här körningen (running); det avslutas nedan
    -- bara om status, claimed_by och started_at är desamma som när det låstes. Körs det inte skapas ingen
    -- utredningsorder och förbedömningen stoppar som före 251 (203:s regel; stänger i osäkra fall, och 252:s självtest
    -- prövar loop-skyddet så med ett väntande uppdrag).
    select * into v_uppdrag from agent_tasks where id = p_task for update;
    if v_uppdrag.id is null or v_uppdrag.status <> 'running' then
      v_utr := null;
    end if;
  end if;
  if v_utr in ('samma_fel', 'trappan') then
    v_utr_order := zeus_nasta_atgard_utredningsorder(o.id, p_task, v_utr,
      case when v_utr = 'samma_fel'
           then 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer (försök ' || v_senaste[2].id
                || ' och ' || v_senaste[1].id || ')'
           else 'Trappan är slut: nivå 3 har underkänts två gånger' end);
    if v_utr_order is not null then
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', 'Utredning (251): utredningsorder ' || v_utr_order, 'utredning', v_utr, 'utredningsorder', v_utr_order));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'cancelled', completed_at = now(), i_felko = false,
             error = left('Ersatt av utredningsorder ' || v_utr_order || ' (251).', 2000)
       where id = p_task and status = 'running'
         and claimed_by is not distinct from v_uppdrag.claimed_by and started_at is not distinct from v_uppdrag.started_at;
      if not found then
        raise exception 'zeus_spärr: uppdraget ändrades under förbedömningen (251)';
      end if;
      perform set_config('zeus.uppdrag_fn', '', true);
      return jsonb_build_object('bygg', false, 'vanta', true, 'utredning', v_utr, 'utredningsorder', v_utr_order,
                                'orsak', 'Förbedömningen (251): ' || v_utr || ', utredningsorder ' || v_utr_order || ' tar över delen.',
                                'delningsforslag', v_forslag);
    end if;
    v_utr := null;  -- ingen utredningsorder: förbedömningen stoppar som före 251
  end if;
  if v_utr is not null then
    v_steg := least(v_steg, 3);
  end if;

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva and v_utr is null then  -- 251
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251: utredningen är gjord; det som återstår är en gaffel för ägaren
      v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer, också efter Zeus utredning '
                 || 'med en annan leverantör (251); Zeus slutar försöka. Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  elsif v_agar ->> 'modell' is null and v_steg > 3 and v_utr is null then  -- 251
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
    if v_utr_hinder = 'nyckel' then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger; utredningen (251) behöver en annan leverantör än '
                 || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                 || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.';
      v_rek := 'Lägg till en nyckel för en annan leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Dela delen', 'Avbryt delen');
    elsif zeus_nasta_atgard_anvand(o.id) then  -- 251
      v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger, också efter Zeus utredning med en annan leverantör (251). '
                 || 'Gaffel: riktning.';
      v_rek := 'Bestäm riktningen för delen: dela den eller ändra ordern i en ny version av planen.';
      v_alt := jsonb_build_array('Dela delen', 'Ändra ordern', 'Avbryt delen');
    end if;
  else
    if v_agar ->> 'modell' is not null then
      -- 210: ägarens modell, om den kan anropas. Trappan och billigaste valet styr inte; budget, tak och
      -- granskare från en annan leverantör kontrolleras som för Zeus eget val.
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.provider = v_agar ->> 'leverantor' and f.model = v_agar ->> 'modell'
         and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model);
    else
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
    if v_utr is not null then
      -- 251: utredningsordern. Billigast per godkänt resultat bland modeller från leverantörer som inte misslyckades
      -- före den (den föregående orderns kedja, zeus_nasta_atgard_leverantorer) och inte har ett syskon som bygger; helst
      -- på minst den högsta nivån som misslyckades, annars på lägsta nivån eller högre. Ingen utforskning: utredningen
      -- är redan ett byte. Budget, tak och granskare prövas som för trappans val nedan.
      v_misslyckade := coalesce(zeus_nasta_atgard_leverantorer(o.foregaende), '{}');  -- felen före utredningsordern
      v_utr_niva := greatest(v_niva, coalesce(zeus_nasta_atgard_niva(o.foregaende), v_niva));
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
         and not f.provider = any(v_misslyckade)
         and (not f.provider = any(coalesce(v_upptagna, '{}'::text[])) or zeus_byggorder_vantetak(o.id)
              or not v_vanta_pa)  -- 251: väntan är av (bygge.vanta_pa): den upptagna väljs, som trappans val i 227
       order by (f.niva >= v_utr_niva) desc, per_godkand, p.prognos, f.provider, f.model
       limit 1;
      -- Granskningen av #587 (Qodo): finns en anropbar annan leverantör som bara är upptagen av ett syskon väntar
      -- utredningen som 227 (tills taket för väntan är nått, då väljs den ändå); gaffeln nyckel gäller bara när ingen
      -- annan leverantör kan anropas alls. Väntan sparar nivån för den andra leverantör som valet ovan skulle ta om den
      -- vore ledig (samma villkor och ordning), inte valets tomma nivå: annars letar molnets urval
      -- (zeus_byggorder_vantar) efter en ledig modell på nivån null och släpper inte ordern förrän taket för väntan.
      if k.model is null then
        select f.niva into v_vanta_niva
          from zeus_modell_formaga f
          cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
         where f.vag = 'api' and f.niva >= v_niva and p.prognos is not null
           and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                         and r.klass in ('koda-liten', 'koda-stor'))
           and zeus_modell_anropbar(f.provider, f.model)
           and not f.provider = any(v_misslyckade)
         order by (f.niva >= v_utr_niva) desc,
                  round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                  p.prognos, f.provider, f.model
         limit 1;
        if v_vanta_niva is not null then
          v_vanta := 'Utredningen (251): alla anropbara leverantörer utom ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-')
                     || ' har ett syskon som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || ').';
        end if;
      end if;
    else
    -- Steget: billigast per godkänt resultat (prognos / andel godkända, minst 0,2), inom budget och tak.
    for i in v_steg..3 loop
      select f.provider, f.model, f.niva, p.prognos,
             round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
        into k
        from zeus_modell_formaga f
        cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
       where f.vag = 'api' and f.niva = i and p.prognos is not null
         and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                       and r.klass in ('koda-liten', 'koda-stor'))
         and zeus_modell_anropbar(f.provider, f.model)
       order by per_godkand, p.prognos, f.provider, f.model
       limit 1;
      exit when k.model is not null;
      v_steg := i + 1;  -- ingen anropbar modell på steget: nästa nivå
    end loop;
    -- 227: nivån väljs som förut, utan hänsyn till syskon. Är trappans billigaste val hos en upptagen leverantör
    -- väljs den billigaste lediga modellen på samma nivå som ryms i budget och månadstak. Finns ingen behålls
    -- orderns eget modellval på samma villkor. Annars väntar ordern, tills taket för väntan är nått; då byggs den
    -- som i 226 med trappans val.
    if k.model is not null and k.provider = any(v_upptagna) then
      v_upptagen_billigast := k.provider || '/' || k.model;
      if zeus_byggorder_vantetak(o.id) then
        v_vantetak := true;
      else
        v_x := coalesce(zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, v_kvar),
                        zeus_byggorder_egen_modell(o.id, k.niva, v_tin, v_tout, v_upptagna, v_kvar));
        if v_x is not null then
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := coalesce((v_x ->> 'egen')::boolean, false);
        elsif not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
          v_vanta_av := true;  -- 227: väntan är av (bygge.vanta_pa); trappans val gäller som i 226
        else
          v_vanta := 'Alla leverantörer med en modell på nivå ' || k.niva || ' som ryms i budget och tak har ett syskon '
                     || 'som bygger, granskas eller körs (' || array_to_string(v_upptagna, ', ') || '), och orderns eget val '
                     || coalesce(o.bygg_leverantor || '/' || o.bygg_modell, 'saknas') || ' kan inte användas.';
        end if;
      end if;
    end if;
    -- 229: väntar ordern (eller gäller trappans upptagna val för att väntan är av, bygge.vanta_pa) för att ingen ledig
    -- modell på nivån ryms i budgeten (227), men en ledig modell finns och dess prognos ryms i månadstaket, höjer Zeus
    -- budgeten själv (bristen gånger 1,2, inom planens återstod, månadstaken och 500 kr) och väljer den lediga modellen,
    -- så att ordern inte krockar med 211:s spärr. Ryms höjningen inte gäller 227 som förut. Inte i äldre självtester (201).
    if (v_vanta is not null or v_vanta_av) and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_x := zeus_byggorder_fri_modell(k.niva, v_tin, v_tout, v_upptagna, null);
      if v_x is not null and (v_x ->> 'prognos')::numeric > v_kvar
         and zeus_modell_inom_tak(v_x ->> 'provider', v_x ->> 'model', (v_x ->> 'prognos')::numeric) then
        v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil(((v_x ->> 'prognos')::numeric - v_kvar) * 1.2),
          'Förbedömningen (229): ' || (v_x ->> 'provider') || '/' || (v_x ->> 'model') || ' är ledig på nivå ' || k.niva
          || ' men väntas kosta ' || (v_x ->> 'prognos') || ' kr och ' || v_kvar || ' kr är kvar; Zeus höjer i stället för att vänta.',
          'forbedomning_vantan', jsonb_build_object('prognos_sek', (v_x ->> 'prognos')::numeric, 'kvar_sek', v_kvar, 'task', p_task,
                                                    'leverantor', v_x ->> 'provider', 'modell', v_x ->> 'model'));
        if v_hoj is null then
          select * into o from zeus_byggorder where id = o.id;
          v_kvar := zeus_byggorder_kvar_sek(o.id);
          select v_x ->> 'provider' as provider, v_x ->> 'model' as model, (v_x ->> 'niva')::int as niva,
                 (v_x ->> 'prognos')::numeric as prognos, (v_x ->> 'per_godkand')::numeric as per_godkand
            into k;
          v_egen := false;
          v_vanta := null;
          v_vanta_av := false;  -- 229: den lediga modellen gäller, inte den upptagna (211:s spärr)
        end if;
      end if;
    end if;
    -- 226: utforskning. I ungefär bygge.modell_utforska_procent % av ordrarna (samma tal ur orderns id som 189/190)
    -- väljs på steget den minst prövade modellen, med samma villkor som valet ovan. Minst prövad = färst avslutade
    -- byggförsök i zeus_forsok, oavsett resultat (även fel, tidstak och miljöfel); lika många: billigast per godkänt
    -- resultat. Det är utforskning bara när modellen skiljer sig från trappans billigaste val (alltså minst två
    -- kandidater). Inte vid ett omförsök efter ett försök som inte godkändes, på ordern eller på den föregående order
    -- som en rättningsorder pekar på (foregaende). Ryms modellen inte i budget eller månadstak gäller trappans val.
    -- En leverantör som har ett syskon i projektet som bygger, granskas eller har en aktiv körning (med sin
    -- bygg_leverantor eller sitt ägarval, samma villkor som 211:s spärr i zeus_moln_nasta_bygge) utforskas inte;
    -- utforskningen får inte ge två samtidiga byggen hos samma leverantör.
    v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
    if v_tal < v_utforska
       and not exists (select 1 from zeus_forsok x where x.order_id in (o.id, o.foregaende) and x.resultat <> 'godkand') then
      select c.* into u
        from (select f.provider, f.model, f.niva, p.prognos,
                     round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand,
                     (select count(*) from zeus_forsok x
                       where x.provider = f.provider and x.model = f.model and x.uppgiftstyp = 'bygg') as provade
                from zeus_modell_formaga f
                cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout) as prognos) p
               where f.vag = 'api' and f.niva = k.niva and p.prognos is not null
                 and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                               and r.klass in ('koda-liten', 'koda-stor'))
                 and zeus_modell_anropbar(f.provider, f.model)
                 and not f.provider = any(v_upptagna)) c
       order by c.provade, c.per_godkand, c.prognos, c.provider, c.model
       limit 1;
      if u.model is null then
        v_utf_avstod := 'Alla leverantörer på steget har ett syskon som bygger, granskas eller körs. Trappans billigaste val gäller.';
      elsif (u.provider, u.model) is distinct from (k.provider, k.model) then
        if u.prognos <= v_kvar and zeus_modell_inom_tak(u.provider, u.model, u.prognos) then
          v_billigast := k.provider || '/' || k.model;
          v_provade := u.provade;
          k := u;
          v_utf := true;
          v_egen := false;  -- 227
        else
          v_utf_avstod := u.provider || '/' || u.model || ' (' || u.provade || ' avslutade byggförsök) väntas kosta ' || u.prognos
                          || ' kr; ' || v_kvar || ' kr kvar' ||
                          case when not zeus_modell_inom_tak(u.provider, u.model, u.prognos) then ', och modellens månadstak nås' else '' end
                          || '. Trappans billigaste val gäller.';
        end if;
      end if;
    end if;
    end if;  -- 251: utredningens val ovan, annars trappan
    end if;
    -- 227: ingen ledig leverantör. Ordern stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens
    -- rad (vanta, steg, upptagna), uppdraget lämnas tillbaka som väntande och molnets urval (zeus_byggorder_vantar)
    -- startar det inte igen förrän en leverantör med en modell på nivån är ledig och väntetiden har gått.
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva,
              coalesce(v_vanta_niva, k.niva),  -- 251: utredningens väntan har ingen vald modell (k.niva är null)
              v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false,
              jsonb_build_object('orsak', v_vanta, 'vanta', true, 'vanta_nr', v_n, 'upptagna', to_jsonb(v_upptagna)));
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks
         set status = 'pending', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),
             claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
             tidigare_kostnad_sek = coalesce(cost_sek, 0),
             tidigare_tokens_in = coalesce(tokens_in, 0),
             tidigare_tokens_out = coalesce(tokens_out, 0)
       where id = p_task and status = 'running';
      perform set_config('zeus.uppdrag_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', utfall = left('Väntar på en ledig leverantör (227): ' || v_vanta, 2000),
             uppdaterad_at = now()
       where id = o.id and status in ('planerad', 'byggs');
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_vantar',
        jsonb_build_object('order', o.id, 'orsak', v_vanta, 'upptagna', to_jsonb(v_upptagna), 'vanta_nr', v_n,
                           'nasta_forsok_at', (select nasta_forsok_at from agent_tasks where id = p_task)));
      return jsonb_build_object('bygg', false, 'vanta', true, 'orsak', 'Förbedömningen: ' || v_vanta,
                                'delningsforslag', v_forslag);
    end if;
    -- 229: ryms modellen inte i orderns återstående budget höjer Zeus budgeten själv med bristen gånger 1,2, inom
    -- planens återstående byggbudget, månadstaken och 500 kr. Höjningen loggas i zeus_sjalvandring och kan ångras;
    -- ingen fråga ställs. Ryms höjningen inte stoppar förbedömningen som förut. Inte i äldre självtester (201).
    if k.model is not null and k.prognos > v_kvar and zeus_modell_inom_tak(k.provider, k.model, k.prognos)
       and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1' then
      v_hoj := zeus_byggorder_budget_sjalv(o.id, o.budget_sek + ceil((k.prognos - v_kvar) * 1.2),
        'Förbedömningen (229): ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta ' || k.prognos
        || ' kr och ' || v_kvar || ' kr är kvar av orderns budget; Zeus höjer med bristen gånger 1,2.',
        'forbedomning', jsonb_build_object('prognos_sek', k.prognos, 'kvar_sek', v_kvar, 'task', p_task,
                                           'leverantor', k.provider, 'modell', k.model));
      if v_hoj is null then
        select * into o from zeus_byggorder where id = o.id;
        v_kvar := zeus_byggorder_kvar_sek(o.id);
      end if;
    end if;
    if k.model is null then
      v_orsak := case when v_agar ->> 'modell' is not null
                      then 'Ägarens val (210) ' || (v_agar ->> 'leverantor') || '/' || (v_agar ->> 'modell') || ' kan inte anropas.'
                      when v_utr is not null  -- 251: gaffel nyckel
                      then 'Utredningen (251) behöver en annan leverantör än ' || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), 'de som prövats')
                           || ', men ingen modell på nivå ' || v_niva || ' eller högre från en annan leverantör kan anropas. Gaffel: nyckel.'
                      else 'Ingen modell på nivå ' || v_niva || ' eller högre kan anropas.' end;
      v_rek := 'Lägg till en nyckel för en leverantör på nivån i Kommandobryggan.';
      v_alt := jsonb_build_array('Lägg till nyckel', 'Avbryt delen');
    elsif k.prognos > v_kvar or not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then
      v_kost := k.prognos - v_kvar;
      v_orsak := 'Budgeten räcker inte: ' || k.provider || '/' || k.model || ' (nivå ' || k.niva || ') väntas kosta '
                 || k.prognos || ' kr; ' || v_kvar || ' kr kvar' ||
                 case when not zeus_modell_inom_tak(k.provider, k.model, k.prognos) then ', och modellens månadstak nås' else '' end || '.';
      v_rek := 'Höj orderns budget med ' || ceil(greatest(v_kost, 0) * 1.2) || ' kr och kör delen.';
      v_alt := jsonb_build_array('Höj budgeten', 'Dela delen', 'Avbryt delen');
    else
      v_klass := case when k.niva >= 2 then 'koda-stor' else 'koda-liten' end;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) then
        v_klass := case when v_klass = 'koda-stor' then 'koda-liten' else 'koda-stor' end;
      end if;
      if o.granskare_leverantor is not null and o.granskare_leverantor <> k.provider then
        gr := jsonb_build_object('leverantor', o.granskare_leverantor, 'modell', o.granskare_modell);
      else
        select g into gr from jsonb_array_elements(zeus_granskare_kandidater()) g where g ->> 'leverantor' <> k.provider limit 1;
      end if;
      if not zeus_modell_valbar(v_klass, k.provider, k.model) or gr is null then
        v_orsak := 'Modellen ' || k.provider || '/' || k.model || ' kan inte väljas för projektet, eller ingen granskare från en annan leverantör kan anropas.';
        v_rek := 'Låt Claude kontrollera nycklar och routning.';
        v_alt := jsonb_build_array('Claude kontrollerar', 'Avbryt delen');
      end if;
    end if;
  end if;

  -- 207: ingen fast tidsgräns. Zeus uppskattar tiden och ägaren godkänner den innan delen byggs.
  if v_orsak is null then
    v_est := zeus_forsok_tid_prognos(o.id, v_min);
    -- 224: tiden ingår i ägarens ja till planen. En order i en godkänd plan får den väntade tiden som godkänd tid
    -- utan en egen fråga, om tiden är högst bygge.tid_auto_max_min och kostnaden ryms i orderns återstående budget.
    -- Annars frågar Zeus som i 207. Godkänd tid är minst 10 min men aldrig mer än gränsen (v_est <= gränsen, så den
    -- räcker alltid för prognosen; samma krav som 207 ställer på en godkänd tid). En tid som ägaren själv har godkänt (210:s val
    -- eller ett ja på 207:s fråga) höjs aldrig automatiskt: bara en tid som 224 själv har satt (händelsen
    -- byggorder_tid_auto med samma godkand_min) får höjas. Är ägarens tid för kort frågar Zeus som i 207.
    if (o.godkand_min is null
        or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null
            and exists (select 1 from agent_events e where e.event_type = 'byggorder_tid_auto'
                          and e.data ->> 'order' = o.id::text
                          and (e.data ->> 'godkand_min')::numeric = o.godkand_min)))
       and v_auto_max > 0 and v_est <= v_auto_max
       and k.prognos <= v_kvar  -- extra skydd: en prognos över budgeten har redan stoppats ovan (v_orsak)
       and exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set godkand_min = least(greatest(v_est, 10), v_auto_max), uppdaterad_at = now() where id = o.id returning * into o;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_tid_auto',
        jsonb_build_object('order', o.id, 'plan', o.plan_id, 'minuter', v_est, 'godkand_min', o.godkand_min,
                           'max_min', v_auto_max, 'prognos_sek', k.prognos, 'kvar_sek', v_kvar));
      -- En äldre fråga om tiden för ordern gäller inte längre: ett sent ja får inte ändra den godkända tiden.
      for v_tid in select t.agarbeslut_id from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                    where t.order_id = o.id and a.status = 'vantar' loop
        perform zeus_agarbeslut_verkstall(v_tid, 'inaktuell',
          'Tiden ' || o.godkand_min || ' min ingår i ditt ja till byggplanen (224); frågan behövs inte längre.');
      end loop;
    end if;
    if o.godkand_min is null or (o.godkand_min < v_est and (v_agar ->> 'godkand_min') is null) then  -- 210: ägarens tid gäller
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
              v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', 'tidsestimat', 'minuter', v_est));
      insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning_stopp',
        jsonb_build_object('order', o.id, 'orsak', 'tidsestimat', 'minuter', v_est));
      v_bid := zeus_byggorder_paus(o, p_task, 'tidsestimat', 'väntar på ditt ja till tiden',
        'Rekommendation: Ja – godkänn ' || v_est || ' min.' || chr(10)
        || 'Varför: ' || k.provider || '/' || k.model || ' väntas behöva ' || v_est || ' min'
        || case when v_est > v_min then ' (tidigare försök på delen tog längre än modellens egen bedömning, ' || v_min || ' min)' else '' end
        || '. Kostnaden väntas bli ' || k.prognos || ' kr.' || chr(10)
        || 'Vid ja körs delen med högst ' || zeus_tid_tak_min(v_est) || ' min.',
        'Ja – godkänn ' || v_est || ' min',
        jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'), k.prognos);
      if v_bid is not null then
        insert into zeus_tidsbeslut (agarbeslut_id, order_id, task_id, minuter) values (v_bid, o.id, p_task, v_est);
      end if;
      return jsonb_build_object('bygg', false, 'orsak', 'Förbedömningen: väntar på ägarens ja till tiden (' || v_est || ' min).',
                                'rekommendation', 'Godkänn ' || v_est || ' min',
                                'alternativ', jsonb_build_array('Godkänn tiden', 'Dela delen', 'Avbryt delen'),
                                'delningsforslag', v_forslag, 'minuter', v_est);
    end if;
  end if;

  if v_orsak is not null then
    insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                             minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
    values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, least(v_steg, 4), v_tin, v_tout, v_min, v_risk,
            v_dela, v_forslag, v_mot, v_per_niva, false, jsonb_build_object('orsak', v_orsak));
    return zeus_byggorder_forbedomning_stopp(o, p_task, v_orsak, v_rek, v_alt, v_kost)
           || jsonb_build_object('delningsforslag', v_forslag);
  end if;

  v_val := jsonb_build_object('klass', v_klass, 'leverantor', k.provider, 'modell', k.model, 'niva', k.niva,
                              'prognos_sek', k.prognos, 'per_godkand_sek', k.per_godkand, 'kvar_sek', v_kvar,
                              'prognos_min', v_est, 'granskare', (gr ->> 'leverantor') || '/' || (gr ->> 'modell'),
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen
                              'granskare_leverantor', gr ->> 'leverantor', 'granskare_modell', gr ->> 'modell');  -- 226
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  -- 226: om valet gjordes genom utforskning, och vad det billigaste valet var
  v_val := v_val || jsonb_build_object('utforskning', v_utf);
  if v_utf then
    v_val := v_val || jsonb_build_object('utforskning_billigast', v_billigast, 'utforskning_provade', v_provade,
                                         'utforskning_procent', v_utforska);
  elsif v_utf_avstod is not null then
    v_val := v_val || jsonb_build_object('utforskning_avstod', v_utf_avstod);
  end if;
  -- 227: upptagna leverantörer, trappans upptagna billigaste val, orderns eget val och taket för väntan
  if cardinality(v_upptagna) > 0 then
    v_val := v_val || jsonb_build_object('upptagna', to_jsonb(v_upptagna));
  end if;
  if v_upptagen_billigast is not null then
    v_val := v_val || jsonb_build_object('upptagen_billigast', v_upptagen_billigast, 'egen_modell', v_egen,
                                         'vantetak', v_vantetak, 'vanta_av', v_vanta_av);
  end if;
  -- 251: utredningsorderns val (loggad i zeus_sjalvandring när ordern lades).
  if v_utr is not null then
    v_val := v_val || jsonb_build_object('utredning', v_utr, 'misslyckade', to_jsonb(v_misslyckade));
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(coalesce('Utredning (251, ' || v_utr || '): en annan leverantör än '
                                       || coalesce(nullif(array_to_string(v_misslyckade, ', '), ''), '-') || '. ', '')
                              || case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). '
                              || case when v_utf  -- 226
                                      then 'Utforskning (226, ' || v_utforska || ' % av ordrarna prövar den minst prövade modellen): '
                                           || k.provider || '/' || k.model || ' med ' || v_provade || ' avslutade byggförsök i stället för '
                                           || v_billigast
                                      else 'Billigast per godkänt resultat: ' || k.provider || '/' || k.model end
                              || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || coalesce('Utforskning (226) avstod: ' || v_utf_avstod || ' ', '')  -- 226
                              || coalesce('Upptagen leverantör (227): ' || v_upptagen_billigast || ' har ett syskon som kör; '
                                          || case when v_vantetak then 'taket för väntan är nått, trappans val gäller. '
                                                  when v_vanta_av then 'väntan är av, trappans val gäller. '
                                                  when v_egen then 'orderns eget val behölls. '
                                                  else 'billigaste lediga valdes. ' end, '')
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true,
                                     'tidigare', case when v_utr is not null then zeus_nasta_atgard_bevis(o.id) else v_tidigare end);  -- 251
end $$;
revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- 229:s zeus_byggorder_vantar (molnets urval: väntar ordern på en ledig leverantör?), kopierad i sin helhet; tillägget
-- är märkt 251 (granskningen av #587, Qodo): för en utredningsorder räknas leverantörerna som misslyckades före den
-- som upptagna, så att väntan släpps när en annan leverantör på den sparade nivån blir ledig, och inte förr.
create or replace function zeus_byggorder_vantar(p_order uuid)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb := zeus_byggorder_vantan(p_order);
  u text[];
  w jsonb;  -- 229
begin
  -- Väntan är av (bygge.vanta_pa), ägarens modellval gäller före Zeus eget (210), eller taket är nått: ingen väntan.
  if not coalesce((zeus_installning('bygge.vanta_pa') #>> '{}')::boolean, false) then
    return false;
  end if;
  if zeus_byggorder_agarval(p_order) ->> 'modell' is not null then
    return false;
  end if;
  if v is null or zeus_byggorder_vantetak(p_order) then
    return false;
  end if;
  if now() < (v ->> 'senaste_at')::timestamptz + zeus_byggorder_vantetid((v ->> 'antal')::int) then
    return true;
  end if;
  u := zeus_byggorder_upptagna(p_order);
  -- 251: en utredningsorder väntar på en annan leverantör än de som misslyckades före den (förbedömningens val). De
  -- räknas här som upptagna; annars släpper urvalet ordern så snart den misslyckade leverantören är ledig på nivån,
  -- förbedömningen väntar igen och väntorna räknas av mot taket utan att någon annan leverantör har blivit ledig.
  if zeus_nasta_atgard_ar_utredning(p_order) then
    u := u || coalesce(zeus_nasta_atgard_leverantorer((select b.foregaende from zeus_byggorder b where b.id = p_order)), '{}'::text[]);
  end if;
  -- 229: en ledig modell finns men ryms inte i budgeten. Kan Zeus höja inom ramarna (planens återstod, månadstaken,
  -- 500 kr och taket en gång per dygn) väntar ordern inte: förbedömningen höjer och bygger med den modellen.
  w := zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u, null);
  if w is not null and coalesce(current_setting('zeus.modellbudget_prov', true), '') <> '1'
     and zeus_modell_inom_tak(w ->> 'provider', w ->> 'model', (w ->> 'prognos')::numeric)
     and zeus_byggorder_budget_sjalv_tak(p_order, false, 'forbedomning_vantan') is null
     and zeus_byggorder_budget_hinder(p_order, (select o.budget_sek from zeus_byggorder o where o.id = p_order)
           + ceil(greatest((w ->> 'prognos')::numeric - zeus_byggorder_kvar_sek(p_order), 0) * 1.2)) is null then
    return false;
  end if;
  -- 229: orderns eget val prövas mot budgeten som de lediga modellerna (227:s granskning, P3); annars startar urvalet
  -- en körning för ett eget val som ligger över budget.
  return zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                   zeus_byggorder_kvar_sek(p_order)) is null
     and zeus_byggorder_egen_modell(p_order, (v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                    zeus_byggorder_kvar_sek(p_order)) is null;
end $$;
revoke all on function zeus_byggorder_vantar(uuid) from public, anon, authenticated, service_role;


-- ================================================================ 2. granskningen

-- 249:s funktion (185:s med 229:s budgetlås och 249:s miljöfel), kopierad i sin helhet; 249:s ändringar är märkta 249
-- och 251:s märkta 251.
create or replace function zeus_byggorder_granskad(p_order uuid, p_godkand boolean, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text := btrim(coalesce(p_motivering, ''));
  v_nasta uuid;
  v_fraga uuid;
  v_ci text;  -- 251: CI-bevisen när projektets egna tester föll
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning beslutar om en byggorder';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningen (10–2000 tecken)';
  end if;
  -- 229: budgetlåset för projektet före orderns rad. Ett godkännande ger nästa order (zeus_byggorder_nasta tar
  -- låset), och en rättning räknar planens återstod; med låset först kan en samtidig höjning (som tar låset före
  -- orderns rad) inte ge ett dödläge eller överboka.
  perform zeus_byggorder_budget_las(p_order);
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = case when p_godkand then 'godkand' else 'underkand' end,
         utfall = v_motiv, uppdaterad_at = now()
   where id = o.id;
  if p_godkand then
    perform set_config('zeus.byggorder_fn', '', true);
    v_nasta := zeus_byggorder_nasta(o.project_id);
    return jsonb_build_object('status', 'godkand', 'nasta_order', v_nasta);
  end if;
  -- 249: bara miljön underkände. Planerad (inte underkänd) så att zeus_byggorder_nasta inte lägger en ny order för
  -- delen medan omkörningen väntar; uppdraget startas om av svepet när molnkörningen har slutat.
  if zeus_felsignatur(v_motiv) = 'miljo' then
    if not zeus_miljo_omforsok_anvand(o.id) then
      update zeus_byggorder set status = 'planerad', uppdaterad_at = now() where id = o.id;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into agent_events (task_id, event_type, data)
      values (o.task_id, 'miljo_omforsok_vantar', jsonb_build_object('order', o.id, 'task', o.task_id, 'via', 'granskning',
                                                                     'motivering', left(v_motiv, 300)));
      return jsonb_build_object('status', 'planerad', 'miljo_omforsok', true);
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
    return jsonb_build_object('status', 'stoppad', 'miljo_undersok', zeus_miljo_undersok(o.id, v_motiv));
  end if;
  v_ci := zeus_nasta_atgard_ci_avsnitt(v_motiv);  -- 251
  if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                sokvagar, budget_sek)
    values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
            left(case when v_ci is null then o.mal else left(o.mal, 3800 - length(v_ci)) end  -- 251: plats för CI-bevisen
                 || coalesce(E'\n\n' || v_ci, '')
                 || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. Granskningen underkände förra försöket: '
                 || v_motiv, 4000),
            o.klart_nar, o.sokvagar, o.budget_sek)
    returning id into v_nasta;
    perform set_config('zeus.byggorder_fn', '', true);
    return jsonb_build_object('status', 'underkand', 'rattning', v_nasta);
  end if;
  -- 251: rättningarna är slut och projektets egna tester föll. Nästa åtgärd är en utredningsorder (en rättning till,
  -- med en annan leverantör i förbedömningen och CI-bevisen i målet), högst en per plandel.
  if v_ci is not null and zeus_nasta_atgard_tillaten(o.id) then  -- 251: ingen budgetprövning (252: inga småtak)
    perform set_config('zeus.byggorder_fn', '', true);
    v_nasta := zeus_nasta_atgard_utredningsorder(o.id, o.task_id, 'order',
      'Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger med röda prov i projektets CI');
    if v_nasta is not null then
      return jsonb_build_object('status', 'underkand', 'rattning', v_nasta, 'utredning', true);
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
  end if;
  -- Rättningarna är slut (eller budgeten räcker inte): delen stoppas och ägaren tillfrågas.
  update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  begin
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Byggorder stoppad: ' || o.titel, 200),
      left('Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger. Senaste granskningen: ' || v_motiv, 4000),
      'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
      'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.',
      null, null, null, 'zeus');
  exception when others then
    v_fraga := null;  -- en redan öppen fråga räcker; stoppet står kvar ändå
  end;
  return jsonb_build_object('status', 'stoppad', 'fraga', v_fraga);
end $$;
revoke all on function zeus_byggorder_granskad(uuid, boolean, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_granskad(uuid, boolean, text) to service_role;

-- ================================================================ 3. bakåt: döda stopp öppnas igen

-- Öppnar igen ordrar som förbedömningen stoppade med "Samma fel" eller "Trappan är slut" de senaste 7 dagarna, när
-- stoppet bara berodde på inaktuella bevis eller när utredningen nu får göras. Stänger i osäkra fall (se huvudet).
-- Idempotent: en andra körning startar inget och loggar inget nytt.
create or replace function zeus_nasta_atgard_backfill_251()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  x record;
  o zeus_byggorder;
  t agent_tasks;
  fb zeus_byggorder_forbedomning;
  a record;
  v_hinder text;
  v_skal text;
  v_samma text;
  v_ok jsonb := '[]'::jsonb;
  v_ej jsonb := '[]'::jsonb;
  v_fel jsonb := '[]'::jsonb;
begin
  for x in
    select ob.id from zeus_byggorder ob
     where ob.status = 'planerad' and ob.task_id is not null
       and exists (select 1 from zeus_byggorder_forbedomning f where f.order_id = ob.id and f.skapad_at > now() - interval '7 days')
     order by ob.created_at
  loop
    begin
      v_hinder := null; v_skal := null;
      select * into fb from zeus_byggorder_forbedomning f where f.order_id = x.id order by f.skapad_at desc, f.id desc limit 1;
      if fb.bygg or fb.skapad_at <= now() - interval '7 days'
         or not (coalesce(fb.val ->> 'orsak', '') like 'Samma fel (%' or coalesce(fb.val ->> 'orsak', '') like 'Trappan är slut%') then
        continue;
      end if;
      perform zeus_byggorder_budget_las(x.id);  -- planen före ordern, som 229:s höjningar och 245:s omstart
      select * into o from zeus_byggorder where id = x.id for update;
      select * into t from agent_tasks where id = o.task_id for update;
      v_hinder := case
        when coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then 'nödstoppet är på'
        when exists (select 1 from agent_events e where e.event_type = 'nasta_atgard_backfill_251'
                       and e.data -> 'startade' @> jsonb_build_array(jsonb_build_object('order', o.id)))
          or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'aterupptagen:' || o.id)
          then 'ordern har redan öppnats igen av 251'
        when o.status <> 'planerad' then 'ordern är ' || o.status
        when t.id is null or not (t.status = 'failed' and coalesce(t.i_felko, false)) then 'uppdraget ligger inte i felkön'
        when not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then 'planen är inte godkänd'
        when zeus_projekt_pausar(o.project_id) then 'projektet pausar'
        when exists (select 1 from zeus_moln_korningar k where k.byggorder_id = o.id and k.status in ('begard', 'startad'))
          then 'en körning är begärd eller startad'
        when exists (select 1 from zeus_forsok f where f.order_id = o.id and f.skapad_at > fb.skapad_at
                       and coalesce(f.felsignatur, '') <> 'forbedomning') then 'ett nyare försök finns'
        -- Ägarens svar blockerar bara när han valde något annat än det stoppet rekommenderade (Claude utreder): ett nej,
        -- eller ett ja eller verkställt ja på en annan rekommendation. Ett ja på "Claude utreder" som inte verkställts,
        -- och en fråga som är misslyckad, inaktuell eller väntar, blockerar inte: 251:s nästa åtgärd är just utredningen.
        -- Oavsett när frågan ställdes (granskningen av #587, P1): 203:s zeus_byggorder_paus ställer ingen ny fråga medan
        -- en väntar, så ett senare stopp kan ligga efter frågan som ägaren sedan svarade nej på.
        when exists (select 1 from zeus_agarbeslut b where b.fragat_av = 'forbedomning' and b.forklaring like '%' || o.id || '%'
                       and (b.status = 'nej'
                            or (b.status in ('ja', 'verkstalld') and coalesce(b.rekommendation, '') not like 'Låt Claude utreda%')))
          then 'ägaren har valt något annat än utredningen'
        when zeus_byggorder_agarval(o.id) is not null then 'ägaren har ett eget val för ordern'
      end;
      if v_hinder is null then
        v_samma := zeus_nasta_atgard_samma_fel(o.id);
        if v_samma is null and zeus_byggorder_trappsteg_aktuell(o.id, coalesce(fb.min_niva, 1)) <= 3
           and exists (select 1 from zeus_forsok f where f.order_id = o.id
                         and zeus_forsok_gammalt_bevis(f.felsignatur, f.skapad_at) and f.felsignatur = 'kostnadstak') then
          v_skal := 'inaktuellt_bevis';
        elsif coalesce(v_samma, '') <> 'miljo' and zeus_nasta_atgard_tillaten(o.id) then
          v_skal := 'utredning';
        else
          v_hinder := 'beviset är aktuellt och utredningen är gjord eller gäller ett miljöfel';
        end if;
      end if;
      if v_hinder is null then
        if zeus_byggorder_kor_igen(t.id, o.id, false, 'zeus', 'nasta_atgard_251') then
          -- Förbedömningens öppna frågor för ordern: en väntande blir inaktuell, ett ja på "Claude utreder" verkställt.
          for a in select b.id, b.status from zeus_agarbeslut b where b.fragat_av = 'forbedomning' and b.status in ('vantar', 'ja')
                     and b.forklaring like '%' || o.id || '%' loop
            perform zeus_agarbeslut_verkstall(a.id, case when a.status = 'ja' then 'verkstalld' else 'inaktuell' end,
              'Zeus kör delen igen (251): stoppet berodde på ' || case when v_skal = 'inaktuellt_bevis'
                then 'stopp vid kostnadstaket före 245, som inte längre räknas som samma fel.'
                else 'samma fel, och nästa åtgärd är en utredning med en annan leverantör.' end);
          end loop;
          insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
          values ('nasta_atgard', o.project_id, 'aterupptagen:' || o.id, 'stopp', v_skal,
                  'Förbedömningens stopp (' || left(fb.val ->> 'orsak', 200) || ') öppnades igen av 251: '
                  || case when v_skal = 'inaktuellt_bevis' then 'beviset var inaktuellt.' else 'Zeus utreder i stället.' end,
                  jsonb_build_object('order', o.id, 'task', t.id, 'forbedomning', fb.id, 'skal', v_skal, 'klass', 'A',
                                     'plan', o.plan_id, 'del_nr', o.del_nr));
          v_ok := v_ok || jsonb_build_array(jsonb_build_object('order', o.id, 'task', t.id, 'skal', v_skal));
        else
          v_hinder := 'uppdraget kunde inte köras igen (zeus_byggorder_kor_igen)';
        end if;
      end if;
      if v_hinder is not null then
        v_ej := v_ej || jsonb_build_array(jsonb_build_object('order', o.id, 'hinder', v_hinder));
      end if;
    exception when others then
      v_fel := v_fel || jsonb_build_array(jsonb_build_object('order', x.id, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  if jsonb_array_length(v_ok) > 0
     or not exists (select 1 from agent_events e where e.event_type = 'nasta_atgard_backfill_251') then
    insert into agent_events (event_type, data)
    values ('nasta_atgard_backfill_251', jsonb_build_object('startade', v_ok, 'ej', v_ej, 'fel', v_fel));
  end if;
  return jsonb_build_object('startade', v_ok, 'ej', v_ej, 'fel', v_fel);
end $$;
revoke all on function zeus_nasta_atgard_backfill_251() from public, anon, authenticated, service_role;

-- ================================================================ 6. självtest

-- Kör: select * from zeus_selftest_nasta_atgard_251();  Allt rullas tillbaka (zeus_selftest_rollback).
-- Fall: 1 inaktuella bevis, 2 samma fel ger en utredningsorder (ingen fråga, ingen eskalering), 3 utredningsordern
-- väljer en annan leverantör med eget tak och underlag, 4 utredningen misslyckas: frågan (riktning) och ingen ny
-- utredning, 5 miljöfel utreds inte, 6 ingen annan leverantör: gaffeln nyckel, 7 gränsen är antalet (en per plandel), 8 röda
-- prov ger CI-bevisen i rättningen, 9 rättningarna slut: utredningsorder, och en underkänd utredningsorder ger frågan,
-- 10 annat underkännande frågar som förut, 11 bakåt stänger i osäkra fall, 12 bakåt öppnas ett dött stopp en gång,
-- 13 rättigheter. Byggarna väljs ur de anropbara modellerna (inga modellnamn i provet).
create or replace function zeus_selftest_nasta_atgard_251()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid; ru uuid; tku uuid; r1 uuid; r2 uuid; r3 uuid; pl uuid;
  la text; ma1 text; na1 int; ma2 text; na2 int; xr record; ob zeus_byggorder;
  msg text; msg2 text; n int; n2 int; v_fall_txt text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 1, 'tokens_in', 20000, 'tokens_out', 2000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 251: en del som har misslyckats.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  ci text := 'CI är röd: test: failure; lint: success; forhandsvisning (inte obligatorisk, avgör inte): failure';
  gammal timestamptz := zeus_korningstak_245_fran() - interval '4 hours';
  samma text := 'Samma fel (kostnadstak) två gånger i rad på olika nivåer; Zeus slutar försöka.';
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190 (sätter zeus.modellbudget_prov; 251 prövas utan den)
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Nästa åtgärd självtest 251', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/251')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 251: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 30, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    pl := (select plan_id from zeus_byggorder where id = o);
    -- Byggarna ur de anropbara modellerna: en leverantör med två nivåer (la) och resten.
    select f.provider into la
      from zeus_modell_formaga f
     where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
       and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
     group by f.provider having count(distinct f.niva) >= 2 order by f.provider limit 1;
    select f.model, f.niva into ma1, na1 from zeus_modell_formaga f
     where f.provider = la and f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
       and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
     order by f.niva, f.model limit 1;
    select f.model, f.niva into ma2, na2 from zeus_modell_formaga f
     where f.provider = la and f.vag = 'api' and f.niva > na1 and zeus_modell_anropbar(f.provider, f.model)
       and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
     order by f.niva desc, f.model limit 1;
    if la is null or ma2 is null or not exists (
         select 1 from zeus_modell_formaga f where f.vag = 'api' and f.provider <> la and zeus_modell_anropbar(f.provider, f.model)
            and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))) then
      raise exception 'selftest 251: saknar två anropbara leverantörer för bygg (en med två nivåer)';
    end if;

    -- 1. Inaktuella bevis: två stopp vid kostnadstaket före 245 på olika nivåer och förbedömningens eget stopp gav förut
    --    "Samma fel (kostnadstak)"; nu byggs ordern som vanligt, utan utredning. Trappan räknar dem inte heller.
    msg := null;
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 0.03, 1, 'stoppad', 'forbedomning', gammal - interval '1 hour'),
             (p, o, tk, 'bygg', na1, la, ma1, 0.4, 3, 'fel', 'kostnadstak', gammal),
             (p, o, tk, 'bygg', na2, la, ma2, 1.7, 3, 'fel', 'kostnadstak', gammal + interval '1 hour');
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if not coalesce((v ->> 'bygg')::boolean, false) or v ? 'utredning' then
        msg := 'ordern byggdes inte som vanligt: ' || v::text;
      elsif exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'en utredning loggades';
      elsif zeus_nasta_atgard_samma_fel(o) is not null or not zeus_forsok_gammalt_bevis('kostnadstak', gammal)
            or zeus_forsok_gammalt_bevis('kostnadstak', zeus_korningstak_245_fran()) or zeus_forsok_gammalt_bevis('ci_rod', gammal)
            or not zeus_forsok_gammalt_bevis('forbedomning', now()) then
        msg := 'zeus_forsok_gammalt_bevis eller regeln räknar fel';
      else
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
        values (p, o, tk, 'bygg', na2, la, ma2, 1.7, 3, 'fel', 'kostnadstak', gammal + interval '2 hours');
        if zeus_byggorder_trappsteg(o, 1) <> na2 + 1 or zeus_byggorder_trappsteg_aktuell(o, 1) <> 1 then
          msg := 'trappan: 203 ger ' || zeus_byggorder_trappsteg(o, 1) || ', 251 ger ' || zeus_byggorder_trappsteg_aktuell(o, 1);
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'inaktuella bevis: stopp vid kostnadstaket före 245 och förbedömningens egna stopp räknas inte som samma fel';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2–4. Samma fel två gånger (röda prov på två nivåer): en utredningsorder med eget uppdrag, ingen fråga; den väljer
    --      en annan leverantör med eget tak; misslyckas den med samma fel frågas ägaren och ingen ny utredning läggs.
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      -- Ett uppdrag som inte körs (här väntande) ersätts inte: ingen utredningsorder (granskningen av #587).
      -- Förbedömningen stoppar då som före 251 (återrullas här).
      msg2 := null;
      begin
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if v ? 'utredningsorder' or coalesce((v ->> 'bygg')::boolean, true)
           or coalesce(v ->> 'orsak', '') not like 'Samma fel (ci_rod) två gånger i rad på olika nivåer; Zeus slutar försöka.%' then
          msg2 := 'ett uppdrag som inte körs ersattes: ' || v::text;
        elsif (select count(*) from zeus_byggorder b where b.plan_id = pl) <> 1 then
          msg2 := 'en utredningsorder lades för ett uppdrag som inte körs';
        end if;
        raise exception 'zeus_selftest_251_inre2';
      exception when others then
        if sqlerrm <> 'zeus_selftest_251_inre2' then msg2 := coalesce(msg2, 'uppdraget som inte körs: ' || sqlerrm); end if;
      end;
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      -- Inga småtak (252): ett avslutat uppdrag har förbrukat allt utom 20 kr av projektets byggbudget, och
      -- utredningsordern (30 kr) läggs ändå utan budgetfråga.
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, cost_sek)
      values ('Selftest 251: förbrukad budget', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, p, 'bygg',
              'completed', greatest(coalesce(zeus_projekt_bygg_budget(p), 0) - 20, 0));
      perform set_config('zeus.projekt_fn', '', true);
      msg := null;
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      ru := (v ->> 'utredningsorder')::uuid;
      select * into ob from zeus_byggorder where id = ru;
      if coalesce((v ->> 'bygg')::boolean, true) or not coalesce((v ->> 'vanta')::boolean, false) or ru is null then
        msg := 'ingen utredningsorder: ' || v::text;
      elsif (select status from zeus_byggorder where id = o) <> 'underkand' or ob.status <> 'planerad' or ob.foregaende <> o
            or ob.forsok <> (select forsok from zeus_byggorder where id = o) + 1 or ob.budget_sek <> 30 then
        msg := 'ordrarna står fel: ' || (select status from zeus_byggorder where id = o) || ', ' || ob.status || ', ' || ob.forsok;
      elsif (select status from agent_tasks where id = tk) <> 'cancelled' then
        msg := 'det misslyckade uppdraget avslutades inte: ' || (select status from agent_tasks where id = tk);
      elsif exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar'
                      and (a.forklaring like '%' || o || '%' or a.forklaring like '%' || ru || '%')) then
        msg := 'ägaren frågades: ' || (select string_agg(a.rubrik, '; ') from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar');
      elsif (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'utredning:' || ru
               and s.bevis ->> 'typ' = 'samma_fel' and s.bevis ->> 'klass' = 'A') <> 1
            or zeus_nasta_atgard_antal(o) <> 1 or zeus_nasta_atgard_tillaten(ru)
            or not exists (select 1 from agent_events e where e.event_type = 'nasta_atgard_utredning' and e.data ->> 'order' = ru::text) then
        msg := 'utredningen loggades inte exakt en gång i zeus_sjalvandring';
      elsif ob.mal not like '%Utredningsorder (251): Samma fel (ci_rod)%' or ob.mal not like '%UTREDNING (251)%' then
        msg := 'utredningsorderns mål saknar underlaget: ' || right(ob.mal, 300);
      end if;
      msg := coalesce(msg2, msg);
      test := 'samma fel två gånger: en utredningsorder med eget uppdrag, ingen fråga och ingen eskalering';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

      msg := null;
      tku := zeus_byggorder_uppdrag(ru);
      v := zeus_byggorder_forbedomning_spara(tku, bed);
      if not coalesce((v ->> 'bygg')::boolean, false) then
        msg := 'utredningsordern byggdes inte: ' || v::text;
      elsif v ->> 'leverantor' = la or v ->> 'utredning' is distinct from 'order' then
        msg := 'utredningen valde samma leverantör eller ingen utredning: ' || (v ->> 'leverantor') || ', ' || coalesce(v ->> 'utredning', '-');
      elsif (v #>> '{tak,sek}')::numeric > (v ->> 'kvar_sek')::numeric or (v #>> '{tak,min}') is null or (v #>> '{tak,steg}') is null
            or v ? 'utredning_tak_sek' then
        msg := 'utredningen har inte 245:s tak per körning (tid, steg, orderns budget) eller ett eget kostnadstak: ' || (v ->> 'tak');
      elsif v ->> 'tidigare' not like 'UTREDNING (251)%' or v ->> 'tidigare' not like '%ci_rod%' or length(v ->> 'tidigare') > 1500 then
        msg := 'byggaren fick inte felen som underlag';
      elsif zeus_nasta_atgard_antal(ru) <> 1 then
        msg := 'utredningen räknades två gånger';
      elsif not coalesce(v -> 'misslyckade' ? la, false) then
        msg := 'utredningen visste inte vilken leverantör som misslyckades: ' || coalesce(v ->> 'misslyckade', '-');
      end if;
      test := 'utredningsordern: en annan leverantör än den som misslyckades, 245:s tak per körning och felen som underlag';
      ok := msg is null; detalj := coalesce(msg, (v ->> 'leverantor') || ', ' || (v #>> '{tak,sek}') || ' kr'); return next;

      msg := null;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning)
      values (p, ru, tku, 'bygg', 1, v ->> 'leverantor', v ->> 'modell', 5, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure'),
             (p, ru, tku, 'bygg', 2, v ->> 'leverantor', v ->> 'modell', 5, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure');
      v := zeus_byggorder_forbedomning_spara(tku, bed);
      perform zeus_byggorder_forbedomning_spara(tku, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or coalesce((v ->> 'vanta')::boolean, false) then
        msg := 'utredningen fortsatte: ' || v::text;
      elsif v ->> 'orsak' not like 'Samma fel (ci_rod)%också efter Zeus utredning%Gaffel: riktning.' then
        msg := 'frågan säger inte gaffeln: ' || (v ->> 'orsak');
      elsif (select count(*) from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar' and a.fragat_av = 'forbedomning'
               and a.forklaring like '%' || ru || '%') <> 1 then
        msg := 'ägaren frågades inte exakt en gång';
      elsif (select count(*) from zeus_byggorder b where b.plan_id = pl and b.del_nr = 1) <> 2 or zeus_nasta_atgard_antal(o) <> 1 then
        msg := 'en ny utredning lades';
      end if;
      test := 'utredningen misslyckas med samma fel: ägaren frågas (gaffeln riktning), ingen ny utredning';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then
        test := 'samma fel, utredningsordern och frågan kördes klart'; ok := false; detalj := sqlerrm; return next;
      end if;
    end;

    -- 5. Miljöfel två gånger: ingen utredning (249/250 tar dem); stoppet som förut.
    msg := null;
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 1, 5, 'fel', 'miljo', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 1, 5, 'fel', 'miljo', now() - interval '9 minutes');
      -- Uppdraget körs: annars stoppar förbedömningen redan för att uppdraget inte körs (provet måste se undantaget).
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' <> 'Samma fel (miljo) två gånger i rad på olika nivåer; Zeus slutar försöka.'
         or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'ett miljöfel utreddes: ' || v::text;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'miljöfel två gånger utreds inte (249 och 250 tar miljö och åtkomst)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Alla anropbara leverantörer har misslyckats: ingen utredningsorder, gaffeln nyckel.
    msg := null;
    begin
      for xr in select distinct on (f.provider) f.provider, f.model, f.niva from zeus_modell_formaga f
                where f.vag = 'api' and f.provider <> la and zeus_modell_anropbar(f.provider, f.model)
                  and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor'))
                order by f.provider, f.niva loop
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
        values (p, o, tk, 'bygg', xr.niva, xr.provider, xr.model, 3, 5, 'underkand', 'ci_rod', now() - interval '20 minutes');
      end loop;
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', now() - interval '9 minutes');
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or v ->> 'orsak' not like '%Gaffel: nyckel.'
         or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'utan annan leverantör: ' || v::text;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'ingen annan leverantör kan anropas: ingen utredningsorder, ägaren frågas med gaffeln nyckel';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Gränsen är antalet: bygge.utredning_max 0 ger 203:s stopp, inställningen kan inte vara mer än 1, inget eget
    --    kostnadstak finns, och när plandelen redan har en utredning nekas en andra (ägaren frågas, ingen ny order).
    msg := null;
    begin
      update zeus_installningar set varde = '0' where nyckel = 'bygge.utredning_max';
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', now() - interval '9 minutes');
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      if coalesce((v ->> 'bygg')::boolean, true) or v ->> 'orsak' <> 'Samma fel (ci_rod) två gånger i rad på olika nivåer; Zeus slutar försöka.' then
        msg := 'utredningen var inte av: ' || v::text;
      elsif (select max from zeus_installningar where nyckel = 'bygge.utredning_max') <> 1
            or exists (select 1 from zeus_installningar where nyckel = 'bygge.utredning_tak_sek') then
        msg := 'inställningen kan bli mer än 1, eller ett eget kostnadstak finns';
      else
        update zeus_installningar set varde = '1' where nyckel = 'bygge.utredning_max';
        perform zeus_nasta_atgard_logga(o, tk, 'order', 'prov', 'Selftest 251: plandelen har redan en utredning.', '{}'::jsonb);
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if coalesce((v ->> 'bygg')::boolean, true) or v ? 'utredningsorder' or v ->> 'orsak' not like '%också efter Zeus utredning%Gaffel: riktning.'
           or zeus_nasta_atgard_tillaten(o) or zeus_nasta_atgard_antal(o) <> 1
           or (select count(*) from zeus_byggorder b where b.plan_id = pl) <> 1 then
          msg := 'en andra utredning för plandelen nekades inte: ' || v::text;
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'gränsen är antalet: exakt en utredning per plandel (bygge.utredning_max högst 1, 0 stänger av), inget eget kostnadstak';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8–10. Granskningen: röda prov ger CI-bevisen i rättningen; när rättningarna är slut en utredningsorder; en
    --       underkänd utredningsorder ger frågan; ett annat underkännande efter sista rättningen frågar som förut.
    begin
      msg := null;
      if zeus_nasta_atgard_ci_roda(ci) is distinct from array['test']
         or zeus_nasta_atgard_ci_roda('CI är röd: forhandsvisning: failure') is not null
         or zeus_nasta_atgard_ci_roda('CI är röd: test: failure; forhandsvisning: failure') is distinct from array['test']
         or zeus_nasta_atgard_ci_roda('CI är röd: bygg: startup_failure; lint: success') is not null
         or zeus_nasta_atgard_ci_roda('Kriterium 2 saknar prov.') is not null
         or zeus_nasta_atgard_ci_roda('CI är röd: CI blev inte klar på 20 minuter') is not null then
        msg := 'zeus_nasta_atgard_ci_roda läser CI-raden fel: ' || coalesce(zeus_nasta_atgard_ci_roda(ci)::text, 'null');
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      -- Ett mål med största tillåtna längd: CI-bevisen ska ändå finnas i rättningen (granskningen av #587).
      update zeus_byggorder set status = 'granskas', mal = rpad(mal || ' ', 4000, 'x') where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_byggorder_granskad(o, false, ci);
      r1 := (r ->> 'rattning')::uuid;
      if msg is null and (r1 is null or position('CI-bevis (251): projektets egna tester föll i test. ' in (select mal from zeus_byggorder where id = r1)) = 0
                          or (select mal from zeus_byggorder where id = r1) like '%föll i test, %') then
        msg := 'rättningen saknar CI-bevisen: ' || coalesce((select mal from zeus_byggorder where id = r1), r::text);
      end if;
      test := 'röda prov i projektets CI: rättningen får CI-bevisen (jobben och uppmaningen att köra proven)';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

      msg := null;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = r1;
      perform set_config('zeus.byggorder_fn', '', true);
      r2 := (zeus_byggorder_granskad(r1, false, ci) ->> 'rattning')::uuid;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = r2;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_byggorder_granskad(r2, false, ci);
      r3 := (r ->> 'rattning')::uuid;
      if r3 is null or not coalesce((r ->> 'utredning')::boolean, false) then
        msg := 'ingen utredningsorder när rättningarna var slut: ' || r::text;
      elsif (select forsok from zeus_byggorder where id = r3) <> 3 or (select status from zeus_byggorder where id = r2) <> 'underkand'
            or (select mal from zeus_byggorder where id = r3) not like '%CI-bevis (251)%' then
        msg := 'utredningsordern står fel';
      elsif exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.rubrik like 'Byggorder stoppad:%'
                      and a.forklaring like 'Del 1 underkändes%' and a.skapad_at >= now()) then
        msg := 'ägaren frågades när rättningarna var slut';
      elsif (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'utredning:' || r3 and s.bevis ->> 'typ' = 'order') <> 1 then
        msg := 'utredningsordern loggades inte';
      else
        tku := zeus_byggorder_uppdrag(r3);
        insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
        values (p, r2, null, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', now() - interval '5 minutes');
        v := zeus_byggorder_forbedomning_spara(tku, bed);
        if not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'leverantor' = la or v ->> 'utredning' is distinct from 'order' then
          msg := 'utredningsordern efter rättningarna valde inte en annan leverantör: ' || v::text;
        else
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set status = 'granskas' where id = r3;
          perform set_config('zeus.byggorder_fn', '', true);
          r := zeus_byggorder_granskad(r3, false, ci);
          if r ->> 'status' <> 'stoppad' or r ? 'rattning'
             or (select count(*) from zeus_byggorder b where b.plan_id = pl and b.del_nr = 1) <> 4
             or not exists (select 1 from zeus_agarbeslut a where a.status = 'vantar' and a.rubrik like 'Byggorder stoppad:%'
                              and a.forklaring like 'Del 1 underkändes 4 gånger%') then
            msg := 'en underkänd utredningsorder gav inte frågan: ' || r::text;
          end if;
        end if;
      end if;
      test := 'rättningarna slut med röda prov: en utredningsorder; underkänns den frågas ägaren och ingen ny order läggs';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.projekt_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then
        test := 'granskningen kördes klart'; ok := false; detalj := sqlerrm; return next;
      end if;
    end;

    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas', forsok = 2 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_byggorder_granskad(o, false, 'Kriterium 2 saknar prov som visar ändringen.');
      if r ->> 'status' <> 'stoppad' or (select count(*) from zeus_byggorder b where b.plan_id = pl) <> 1
         or exists (select 1 from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.bevis ->> 'plan' = pl::text) then
        msg := 'ett annat underkännande gav en utredning: ' || r::text;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'ett annat underkännande efter sista rättningen frågar som förut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 11–12. Bakåt: ett dött stopp på inaktuella bevis (som a69c8518) öppnas igen en gång; under nödstoppet och när
    --        projektet pausar görs inget.
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 0.4, 3, 'fel', 'kostnadstak', gammal),
             (p, o, tk, 'bygg', na2, la, ma2, 1.7, 3, 'fel', 'kostnadstak', gammal + interval '1 hour');
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val, skapad_at)
      values (o, tk, 'kod', 'medel', zeus_byggorder_risk(o), 1, 2, 20000, 2000, 6, 'lag', false, '[]'::jsonb,
              'Selftest 251: stoppet före 245.', '{}'::jsonb, false, jsonb_build_object('orsak', samma), now() - interval '1 hour');
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, skapad_at)
      values (p, o, tk, 'bygg', na2, la, ma2, 0.03, 1, 'stoppad', 'forbedomning', now() - interval '59 minutes');
      perform zeus_byggorder_paus((select b from zeus_byggorder b where b.id = o), tk, 'forbedomning', 'pausad', samma,
                                  'Låt Claude utreda felet och föreslå en ändrad order.',
                                  jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen'), 0);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), completed_at = now(),
                             error = 'Bygget stoppades: Förbedömningen stoppade bygget: ' || samma where id = tk;
      msg := null;
      foreach v_fall_txt in array array['nodstopp', 'paus'] loop
        begin
          if v_fall_txt = 'nodstopp' then
            update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
          else
            perform set_config('zeus.paus_fn', '1', true);
            insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (p, 'pausar', 'Bygge', now())
            on conflict (project_id) do update set lage = 'pausar';
            perform set_config('zeus.paus_fn', '', true);
          end if;
          perform zeus_nasta_atgard_backfill_251();
          if not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko)
             or not exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar' and a.fragat_av = 'forbedomning') then
            msg := coalesce(msg || '; ', '') || v_fall_txt || ': ordern öppnades ändå';
          end if;
          raise exception 'zeus_selftest_251_inre';
        exception when others then
          perform set_config('zeus.paus_fn', '', true);
          if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg || '; ', '') || v_fall_txt || ': ' || sqlerrm; end if;
        end;
      end loop;

      -- Ett nej på en fråga som är äldre än det senaste stoppet blockerar också (granskningen av #587, P1): 203 ställer
      -- ingen ny fråga medan en väntar, så ett senare stopp ligger efter frågan (provet rullas tillbaka).
      begin
        update zeus_agarbeslut set skapad_at = now() - interval '2 hours'
         where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
        update zeus_agarbeslut set status = 'nej', besvarad_at = now() where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
        if (select max(f.skapad_at) from zeus_byggorder_forbedomning f where f.order_id = o)
           <= (select max(a.skapad_at) from zeus_agarbeslut a where a.project_id = p and a.fragat_av = 'forbedomning') then
          msg := coalesce(msg || '; ', '') || 'uppställningen: frågan är inte äldre än stoppet';
        end if;
        perform zeus_nasta_atgard_backfill_251();
        if not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
          msg := coalesce(msg || '; ', '') || 'nej på en äldre fråga: ordern öppnades ändå';
        end if;
        raise exception 'zeus_selftest_251_inre';
      exception when others then
        if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg || '; ', '') || 'nej på en äldre fråga: ' || sqlerrm; end if;
      end;

      -- Ett nej på stoppet blockerar (provet rullas tillbaka); därefter blir frågan misslyckad som d464110b, som inte blockerar.
      begin
        update zeus_agarbeslut set status = 'nej', besvarad_at = now() where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
        perform zeus_nasta_atgard_backfill_251();
        if not exists (select 1 from agent_tasks where id = tk and status = 'failed' and i_felko) then
          msg := coalesce(msg || '; ', '') || 'nej: ordern öppnades ändå';
        end if;
        raise exception 'zeus_selftest_251_inre';
      exception when others then
        if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg || '; ', '') || 'nej: ' || sqlerrm; end if;
      end;
      test := 'bakåt stänger i osäkra fall: under nödstoppet, när projektet pausar och efter ägarens nej (också på en fråga äldre än stoppet) öppnas inget';
      ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

      msg := null;
      update zeus_agarbeslut set status = 'misslyckad', besvarad_at = now(), verkstalld_at = now(),
             resultat = 'Selftest 251: Claude utredde; bevisen var inaktuella.'
       where project_id = p and fragat_av = 'forbedomning' and status = 'vantar';
      r := zeus_nasta_atgard_backfill_251();
      n := (select count(*) from agent_events e where e.event_type = 'nasta_atgard_backfill_251');
      n2 := (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'aterupptagen:' || o);
      perform zeus_nasta_atgard_backfill_251();
      if not exists (select 1 from agent_tasks where id = tk and status = 'pending' and not i_felko) then
        msg := 'ordern öppnades inte: ' || r::text;
      elsif not exists (select 1 from jsonb_array_elements(r -> 'startade') s where s ->> 'order' = o::text and s ->> 'skal' = 'inaktuellt_bevis') then
        msg := 'backfillen gav fel skäl: ' || r::text;
      elsif exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.status = 'vantar' and a.fragat_av = 'forbedomning')
            or not exists (select 1 from jsonb_array_elements(r -> 'startade') s where s ->> 'order' = o::text) then
        msg := 'förbedömningens fråga står kvar, eller den misslyckade frågan blockerade';
      elsif not exists (select 1 from jsonb_array_elements(zeus_nasta_atgard_backfill_251() -> 'ej') s
                          where s ->> 'order' = o::text and s ->> 'hinder' = 'ordern har redan öppnats igen av 251') then
        msg := 'en tredje körning såg inte att ordern redan öppnats igen';
      elsif n2 <> 1 or (select count(*) from agent_events e where e.event_type = 'nasta_atgard_backfill_251') <> n
            or (select count(*) from zeus_sjalvandring s where s.vad = 'nasta_atgard' and s.nyckel = 'aterupptagen:' || o) <> 1
            or not exists (select 1 from agent_events e where e.event_type = 'felko_kor_igen' and e.task_id = tk and e.data ->> 'via' = 'nasta_atgard_251') then
        msg := 'backfillen var inte idempotent eller loggade inte';
      else
        v := zeus_byggorder_forbedomning_spara(tk, bed);
        if not coalesce((v ->> 'bygg')::boolean, false) then
          msg := 'den öppnade ordern stoppades igen: ' || v::text;
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.paus_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'bakåt: ett dött stopp på inaktuella bevis öppnas igen en gång trots en misslyckad fråga, en andra körning gör inget';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 13. Utredningen väntar på en upptagen annan leverantör (granskningen av #587, Qodo): väntans rad sparar en nivå,
    --     inte valets tomma nivå, och molnets urval släpper ordern när en annan leverantör blir ledig, inte när bara den
    --     som misslyckades är ledig. Med väntan av (bygge.vanta_pa) väljs den upptagna direkt, som trappans val i 227.
    msg := null;
    begin
      insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, o, tk, 'bygg', na1, la, ma1, 4, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '10 minutes'),
             (p, o, tk, 'bygg', na2, la, ma2, 6, 5, 'underkand', 'ci_rod', 'CI är röd: test: failure', now() - interval '9 minutes');
      update agent_tasks set status = 'running', started_at = now(), claimed_at = now() where id = tk;
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      ru := (v ->> 'utredningsorder')::uuid;
      if ru is null then
        msg := 'ingen utredningsorder: ' || v::text;
      else
        tku := zeus_byggorder_uppdrag(ru);
        -- Varje annan anropbar leverantör får ett syskon som bygger.
        perform set_config('zeus.byggorder_fn', '1', true);
        n2 := 100;
        for xr in select distinct f.provider from zeus_modell_formaga f
                   where f.vag = 'api' and f.provider <> la and zeus_modell_anropbar(f.provider, f.model)
                     and exists (select 1 from zeus_routing q where q.provider = f.provider and q.model = f.model and q.klass in ('koda-liten', 'koda-stor')) loop
          n2 := n2 + 1;
          insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
          select b.plan_id, b.project_id, b.del_nr, n2, b.titel, 'Selftest 251: syskon hos ' || xr.provider, b.klart_nar,
                 array['syskon/' || xr.provider], 1
            from zeus_byggorder b where b.id = o
          returning id into r1;
          perform set_config('zeus.byggorder_fn', '1', true);  -- triggern vid ny order nollställer den
          update zeus_byggorder set status = 'byggs', bygg_leverantor = xr.provider where id = r1;
          perform set_config('zeus.byggorder_fn', '1', true);
        end loop;
        perform set_config('zeus.byggorder_fn', '', true);
        -- Väntan av: den upptagna andra leverantören väljs direkt (återrullas).
        begin
          update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
          v := zeus_byggorder_forbedomning_spara(tku, bed);
          if not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'leverantor' = la then
            msg := 'med väntan av valdes inte en upptagen annan leverantör: ' || v::text;
          end if;
          raise exception 'zeus_selftest_251_inre2';
        exception when others then
          if sqlerrm <> 'zeus_selftest_251_inre2' then msg := coalesce(msg, 'väntan av: ' || sqlerrm); end if;
        end;
        if msg is null then
          -- Väntan på: utredningen väntar.
          update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
          v := zeus_byggorder_forbedomning_spara(tku, bed);
          n := (zeus_byggorder_vantan(ru) ->> 'niva')::int;
          if coalesce((v ->> 'bygg')::boolean, true) or not coalesce((v ->> 'vanta')::boolean, false) or v ? 'utredningsorder' then
            msg := 'utredningen väntade inte på den upptagna leverantören: ' || v::text;
          elsif n is null then
            msg := 'väntans rad saknar nivå';
          elsif not exists (select 1 from zeus_modell_formaga f where f.provider = la and f.niva = n and f.vag = 'api') then
            msg := 'uppställningen: ' || la || ' saknar en modell på väntans nivå ' || n;
          else
            -- Väntetiden har gått. Bara den misslyckade leverantören är ledig: ordern väntar kvar.
            update zeus_byggorder_forbedomning set skapad_at = now() - interval '1 hour' where order_id = ru and val ->> 'vanta' = 'true';
            if not zeus_byggorder_vantar(ru) then
              msg := 'urvalet släppte utredningen när bara ' || la || ' (som misslyckades) var ledig på nivå ' || n;
            else
              -- Syskonen är klara: en annan leverantör är ledig och urvalet släpper ordern.
              perform set_config('zeus.byggorder_fn', '1', true);
              update zeus_byggorder set status = 'underkand' where project_id = p and mal like 'Selftest 251: syskon hos %';
              perform set_config('zeus.byggorder_fn', '', true);
              if zeus_byggorder_vantar(ru) then
                msg := 'urvalet släppte inte utredningen när en annan leverantör blev ledig (nivå ' || n || ')';
              end if;
            end if;
          end if;
        end if;
      end if;
      raise exception 'zeus_selftest_251_inre';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.uppdrag_fn', '', true);
      if sqlerrm <> 'zeus_selftest_251_inre' then msg := coalesce(msg, sqlerrm); end if;
    end;
    test := 'utredningen väntar på en upptagen annan leverantör: väntan sparar en nivå och släpps när en annan blir ledig';
    ok := msg is null; detalj := coalesce(msg, 'ok, nivå ' || n); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 14. Rättigheter: inget nytt för API-rollerna; molnbygget når förbedömningen och granskningen som förut.
  test := 'rättigheter: API-rollerna når inte utredningen, bevisen eller backfillen';
  ok := not has_function_privilege('service_role', 'zeus_nasta_atgard_utredningsorder(uuid,uuid,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_atgard_logga(uuid,uuid,text,text,text,jsonb)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nasta_atgard_backfill_251()', 'execute')
    and not has_function_privilege('anon', 'zeus_nasta_atgard_bevis(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_atgard_tillaten(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_gammalt_bevis(text,timestamptz)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_granskad(uuid,boolean,text)', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_nasta_atgard_251() from public, anon, authenticated, service_role;

-- ================================================================ bakåt, en gång

select zeus_nasta_atgard_backfill_251();
