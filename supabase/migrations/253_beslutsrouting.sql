-- 253: beslutskön bara för affärsbeslut och verkliga ägaråtgärder – rutinmandatet, ärenden och leveranskvittot
-- (Tobias 2026-11-06 godkände planen; C-listad: larmen i 217 och 246, mandatgränsen. Tobias mergar och driften kräver
-- hans ja).
--
-- Varför: på ett dygn fick zeus_agarbeslut 25 frågor från merge_vakt och 5 från ddl_vakt som besvarades ja men aldrig
-- verkställdes, och stoppvakten, körningstaket och förbedömningen lade tekniska stopp i samma kö
-- (rotorsaksrapporten 2026-11-06). Åtta funktioner skriver till kön själva (zeus_agarbeslut_skapa, _skapa_v2,
-- zeus_larm_fraga, zeus_stoppvakt, zeus_byggorder_valj_auto, zeus_steg_auto, zeus_steg_begar, zeus_aterstall), och
-- skapa/skapa_v2 anropas i sin tur av zeus_byggorder_paus (förbedömning, körningstak, tidsestimat, skyddsregel),
-- zeus_byggorder_granskad, zeus_byggplan_ur_uppdrag, zeus_protokoll_steg, zeus_sjalv_granskad och
-- zeus_start_reserv_fraga. Därför en grind i databasen i stället för åtta lappar.
--
-- Vad:
-- 1. zeus_agarens_session(): ägarens riktiga session (session_user 'authenticator', som PostgREST, med claims-rollen
--    authenticated och is_admin()), identisk med 237:s; falska claims i direkt SQL räknas inte. Ingen API-roll kör
--    den direkt.
-- 2. zeus_mandat: rutinmandatet. Tillåtna åtgärder (merge, migration_icke_destruktiv, edge_deploy, omstart,
--    modellbyte), projektomfång (bara alla; en lista avvisas av zeus_mandat_satt tills kvittot bär projektet),
--    penningtaket som nyckel till den befintliga inställningen budget.manadstak_totalt_sek (det gemensamma
--    månadstaket, det enda penningtaket sedan 252; värdet läses ur inställningen, och att ändra det är klass C),
--    obligatoriska kontroller, policyversion,
--    giltig_fran/giltig_till, återkallelse och beslutsreferens. Skrivs bara av zeus_mandat_satt (ägarens session) med en
--    rad i zeus_mandat_logg; en guard nekar allt annat och all borttagning. Ett mandat ändras aldrig: ett nytt mandat är
--    en ny rad och det gamla återkallas. Ett aktivt mandat läggs in enligt docs/zeus/AUTONOMI.md BK-A.
-- 3. zeus_beslut_regel och zeus_beslut_klass(kalla = radens typ, fragat_av, payload): varje ny fråga (status vantar)
--    klassas som affar (budget över mandatet, det vill säga över det gemensamma månadstaket eller ett projekt utan
--    byggbudget i mandatet, riktning, publicering, människor, pengar och varje BK-B/BK-C-kategori),
--    agaratgard (nyckel, inloggning, konto, mandat, nödstopp, C-listan, ägarens ja till merge och drift) eller teknisk.
--    Första regeln i prioritetsordning gäller; ingen träff är teknisk och blir ett utredningsärende (arbete), aldrig en
--    fråga. En fråga med kostnad_sek > 0 är aldrig teknisk: de tekniska reglerna hoppas över och regel 92 ger ett
--    affärsbeslut (kategori kostnad). Producenten kan ange kategorin med zeus_agarbeslut_skapa_v2 (nyckeln kategori).
--    Övergångar, enligt samordnarens beslut 2026-11-06: merge_pr och drift_migration är ägaråtgärder tills
--    verkställaren inom mandat finns (moln-PR:en efter 253), och godkännande av byggplanen (regel 43, oförankrat
--    "godkänn (bygg)plan" var som helst i rubriken) är ett affärsbeslut tills 231 är i drift; tidsestimat ställs bara
--    över 224:s gräns och går också till kön.
--    252 (inga småtak, Tobias 2026-11-06): taken per order, plan och körning och budgetfrågorna finns inte längre; det
--    enda penningtaket är det gemensamma månadstaket (budget.manadstak_totalt_sek). Kvar som affärsbeslut: stoppvaktens
--    fråga när projektets mandat saknar byggbudget (startknappen, regel 31), takt-larmet (regel 25, 252:s
--    informationsfråga om förbrukningen), fri text om månadstaket eller totaltaket (regel 91) och kategorin
--    budget_over_mandat (regel 60; att höja månadstaket är ett C-steg för Tobias). Reglerna för modellbudgetens och
--    förbedömningens budgetfrågor (30 och 51) gäller bara under 252:s provflagga zeus.smatak_prov (253 kräver 252);
--    de står kvar så att en sådan fråga aldrig blir ett ärende. En stoppad del utan budgetspärr är en
--    återupptagning (regel 33).
--    237 (projektimporten) ställer tre slags frågor med fragat_av zeus, igenkända på bunten (kolumnen bunt i
--    zeus_beslut_regel): baslinjen Proceed/Adjust är ett affärsbeslut (regel 45, riktning), ett gapsteg som är ägarens
--    är en ägaråtgärd (46) och ett importhinder (installera appen, välj repo eller läsdjup, ladda upp underlag) är en
--    ägaråtgärd (47). Alla tre återupptas av 237:s triggrar på ägarens svar och ligger därför i kön. 248 ställer inga
--    frågor.
--    ÅTERUPPTAGNING (granskningen av #593, P1-2): stoppvaktens felkö och stillastående (regel 33), granskningens
--    stopp (44), förbedömningen (53) och körningstaket (54) återupptas bara av AFTER UPDATE-triggrarna på ägarens svar
--    (zeus_stoppvakt_svar m.fl., vantar -> ja/nej), och ingenting verkställer ett zeus_arende ännu. De ligger därför
--    kvar i kön som ägaråtgärder (kategori aterupptagning) tills molnets verkställare för ärenden finns. Moln-PR:en
--    efter 253 flyttar dem till ärenden (klass teknisk) i samma ändring som verkställaren, så att inget stopp blir
--    stående utan någon som kör det igen.
-- 4. zeus_arende (arbete, incident, info): källa, signatur, ansvarig, nästa åtgärd, försök, antal och länkar till
--    order, uppdrag, PR, head och migration. Ett öppet ärende per (kalla, signatur); en upprepning uppdaterar det
--    (antal + 1) i stället för en ny rad. Ett nytt ärende loggas i zeus_sjalvandring (vad 'arende').
-- 5. Triggern zeus_agarbeslut_routning (BEFORE INSERT på zeus_agarbeslut): en teknisk fråga läggs inte i kön; den
--    blir ett ärende och triggern returnerar NULL. Den dokumenterade vägen till ärendet: insert ... returning ger ingen
--    rad, och zeus_beslut_senaste_arende() ger ärendets id resten av transaktionen. Producenter som läser id:t:
--    zeus_stoppvakt sparar det i zeus_stoppvakt.agarbeslut_id (not null). Kolumnen tillåter nu null och får arende_id,
--    som triggern zeus_stoppvakt_arende fyller; stoppvaktens funktion ändras inte. zeus_byggorder_paus,
--    zeus_byggorder_granskad och zeus_start_reserv_fraga tål null (tidsestimatets zeus_tidsbeslut skrivs då inte). Övriga
--    producenter som sparar id:t (steg_auto/steg_begar, aterstall, sjalv_granskad, protokoll_steg,
--    byggplan_ur_uppdrag) ger affärsbeslut eller ägaråtgärder och får sitt id som förut.
-- 6. zeus_agarbeslut får svar och svar_av (ägarens svar, sparat när ägaren svarar och aldrig ändrat därefter; ifyllt ur
--    befintliga status ja och nej, inget ja hittas på), beslutsklass, kategori, regel_id och omklassificerad_at/_skal.
--    Status får värdet omklassificerad. zeus_sjalvandring_vad_check får 'arende' (och 'merge' om den saknas).
-- 7. zeus_leveranskvitto: oberoendebeviset som ersätter ACK-kommentaren från det delade GitHub-kontot (Qodos fynd
--    High på #578). repo (bara Carneteg/Project-Zeus), pr_nummer, head_sha (fullständig), åtgärd (bara merge),
--    byggarens och granskarens leverantör och modell (CHECK: olika leverantörer), CI:s slutsats och sha samt
--    granskningens sha (CHECK: samma som head), policyversion, mandat_id, filer, C-listade filer och mergens sha. Skrivs
--    bara av zeus_leveranskvitto_registrera (service_role); en guard nekar annan skrivning och all borttagning.
--    Inget migrationskvitto (granskningen av #593, P2-1): mergevakten (scripts/merge_vakt.py) räknar varje fil under
--    supabase/migrations/ utom STATUS.json som C-listan, så ett kvitto för en migration med tom C-lista kunde bara finnas
--    om verkställaren angav C-listan för kort. Det enklare valet: vägen tas bort. En migration i drift kräver ägarens ja.
-- 8. Vakterna, kopierade i sin helhet med ändringarna märkta 253:
--    - zeus_merge_vakt (246): en merge vars mergade sha har ett giltigt kvitto (samma repo och PR, grön CI, ingen fil i
--      C-listan, mandat för merge) loggas i zeus_sjalvandring, men bara om 246:s egen bedömning från GitHub
--      (zeus_merge_rapport.auto_bevis) inte motsäger kvittot: finns den ska dess c_lista vara tom och dess head_sha,
--      när den är satt, vara kvittots head. Via verkställaren (ägarens merge av en C-listad PR) och 246:s BK-A-rapport
--      är som förut. Allt annat ger ett incidentärende, ingen fråga.
--    - zeus_ddl_vakt (217): en körning vars markör namnger en migration med ägarens ja (svar 'ja') på en fråga
--      drift_migration för migrationen, besvarad de senaste 24 timmarna och med status ja nu (inte verkstalld,
--      inaktuell eller misslyckad: ett ja gäller en körning), godtas från vilket program som helst, också SQL-editorn.
--      Allt annat, också mgmt-api med markören utan ägarens ja, ger ett incidentärende: ett per migration, annars ett
--      per databassession. Markören: select set_config('zeus.drift_ja', 'NNN <var underlaget finns>', true).
-- 9. Självtesterna zeus_selftest_larm_217 och zeus_selftest_merge_auto_246 ersätts (larmen ger ärenden i stället för
--    frågor), och zeus_selftest_beslutsrouting_253() prövar alla åtta producenterna (tests/db/beslutsrouting_253.sql
--    med mutationsprov). Nio äldre självtester prövar att en producent ställer en teknisk fråga och svarar på den
--    (beslutsko_ekonomi, beslutsloop, byggorder, forbedomning, korningstak_245, projektregel, sjalvlakning,
--    start_utan_schema, styrskydd). 252 ersätter byggorder, forbedomning, korningstak_245 och styrskydd med kopior
--    som sätter sin provflagga zeus.smatak_prov; 253 döper om den version som är installerad och ändrar inte dess
--    innehåll, så 252:s version är den som körs. Spärren överst kräver att det är 252:s version (252 före 253). Ingen annan funktion som 253 kopierar (zeus_merge_vakt,
--    zeus_ddl_vakt, zeus_agarbeslut_skapa_v2 och självtesterna för 217 och 246) ersätts av 252.
--    De behålls oförändrade som zeus_fore253_selftest_*, och zeus_selftest_* kör dem med
--    den transaktionslokala flaggan zeus.beslut_routning_prov, som routningen respekterar. Ingen API-roll kan sätta
--    zeus.*-inställningar (samma mönster som zeus.byggorder_fn), och självtesten rullas alltid tillbaka.
--    GRANSKAREN PRÖVAR: flaggan är en avsiktlig väg förbi routningen. Den ska bara sättas i dessa nio omslutningar
--    (grep zeus.beslut_routning_prov), vara transaktionslokal (set_config(..., true)) och återställas efter anropet;
--    zeus_selftest_beslutsrouting_253 prov 1 är rött om den är satt utanför dem.
-- 10. Historiken (UPDATE med WHERE, ingen DELETE): frågor från merge_vakt och ddl_vakt med status vantar eller ja,
--     och andra tekniska frågor i samma läge, får status omklassificerad med skälet "teknisk händelse, utredd/loggad
--     enligt mandat 253". Kolumnen svar rörs inte; en obesvarad teknisk fråga får också ett ärende, och en
--     omklassificerad stoppvaktsfråga får ärendet i zeus_stoppvakt.arende_id. Väntande frågor från producenter vars
--     återupptagning hänger på svaret (stoppvakt, förbedömning, körningstak och granskningens "Byggorder stoppad")
--     omklassificeras inte: de står kvar i kön så att ägarens ja fortfarande kör dem igen. Frågor med andra statusar
--     (verkstalld, misslyckad, inaktuell, nej) ändras inte.
--
-- Nya security definer-funktioner och deras rättigheter:
--   zeus_mandat_satt(jsonb)                          authenticated (spärr: zeus_agarens_session())
--   zeus_mandat_aktivt(text, uuid)                   service_role
--   zeus_beslut_klass(text, text, jsonb)             service_role
--   zeus_arende_oppna(jsonb)                         ingen API-roll (anropas av triggern och vakterna)
--   zeus_arende_uppdatera(uuid, text, text, text, text)  service_role
--   zeus_beslut_arende_ur_fraga(jsonb, jsonb)        ingen API-roll
--   zeus_agarbeslut_routning()                       triggerfunktion, ingen API-roll
--   zeus_leveranskvitto_registrera(jsonb)            service_role
-- Ersatta security definer-funktioner med oförändrade rättigheter: zeus_agarbeslut_skapa_v2 (service_role, som 203),
-- zeus_merge_vakt och zeus_ddl_vakt (ingen API-roll). Övriga nya funktioner är security invoker: zeus_agarens_session
-- (ingen API-roll, som i 237), zeus_beslut_senaste_arende (service_role), zeus_mandat_giltigt,
-- zeus_leveranskvitto_for_merge, zeus_beslut_aterupptas, zeus_beslut_historik_253 och triggerfunktionerna (ingen
-- API-roll), zeus_selftest_beslutsrouting_253 (service_role). Nya tabeller har RLS med en policy för ägaren (select) och bara
-- select för authenticated och service_role; ingen app-roll skriver dem.
-- Advisors: baslinjen 13/0/137/1 väntas bli 13/0/138/1 (+1 authenticated security definer: zeus_mandat_satt, med
-- spärren för ägarens session). Inga nya RLS-fynd.
--
-- Molnsidan (en separat C-listad PR efter 253, inte här) anropar med service-nyckeln:
--   1. mandat := rpc zeus_mandat_aktivt('merge');
--   2. efter grön CI och granskarens ACK på exakt head, före mergen:
--      rpc zeus_leveranskvitto_registrera({repo, pr_nummer, head_sha, atgard: 'merge', byggare_leverantor,
--        byggare_modell, granskare_leverantor, granskare_modell, ci_slutsats, ci_sha, granskning_sha, granskning_url,
--        policy_version, mandat_id, filer, c_lista});
--   3. merge med expectedHeadSha = head_sha och samma anrop igen med merge_sha (fästs bara på kvittot för exakt den
--      head; en ny head kräver ett nytt kvitto). Mergevakten känner sedan igen mergen. En migration i drift kräver
--      ägarens ja på drift_migration (punkt 8).
--   4. verkställaren för ärenden (zeus_arende_uppdatera) och flytten av återupptagningsfrågorna (regel 33, 44, 53 och
--      54) från kön till ärenden, i samma PR (punkt 3, ÅTERUPPTAGNING).
--
-- Driftordning: kräver 217, 246 och 252 (spärr överst) samt 203, 206 och 230. Kör efter 246 och 252: 252 ersätter fyra
-- av de omslutna självtesterna, och spärren avbryter 253 om de inte redan är 252:s versioner. Inga data raderas; befintliga
-- frågor ändrar bara status och de nya kolumnerna enligt punkt 10. Den här migrationens egen DDL loggas av DDL-vakten:
-- ställ en fråga drift_migration för 253 och låt Tobias svara ja i beslutskön inom 24 timmar före driften, och markera
-- den verkstalld först efter körningen, annars blir körningen ett incidentärende (ingen fråga).

-- ================================================================ spärren överst

do $ordning$
begin
  if to_regclass('public.zeus_agarbeslut') is null
     or to_regclass('public.zeus_sjalvandring') is null
     or to_regclass('public.zeus_stoppvakt') is null
     or to_regclass('public.zeus_merge_rapport') is null
     or to_regclass('public.zeus_ddl_logg') is null
     or to_regprocedure('public.zeus_larm_fraga(text,text,text,text,text)') is null
     or to_regprocedure('public.zeus_agarbeslut_skapa_v2(jsonb)') is null
     or to_regprocedure('public.zeus_stoppvakt()') is null
     or to_regprocedure('public.zeus_ddl_vakt()') is null
     or to_regprocedure('public.zeus_merge_vakt()') is null
     or to_regprocedure('public.zeus_selftest_larm_217()') is null
     or not exists (select 1 from pg_event_trigger where evtname = 'zeus_ddl_vakt') then
    raise exception '253 kräver 183, 203, 206 och 217 (beslutskön, självändringen, stoppvakten och larmen): kör dem först';
  end if;
  if to_regprocedure('public.zeus_merge_rapportera(text,int,text,jsonb)') is null
     or to_regprocedure('public.zeus_selftest_merge_auto_246()') is null
     or not exists (select 1 from information_schema.columns where table_schema = 'public'
                      and table_name = 'zeus_merge_rapport' and column_name = 'auto_godkand') then
    raise exception '253 kräver 246 (zeus_merge_rapport.auto_godkand och zeus_merge_rapportera med bedömning): kör 246 först';
  end if;
  if not exists (select 1 from zeus_installningar where nyckel = 'budget.manadstak_totalt_sek') then
    raise exception '253 kräver inställningen budget.manadstak_totalt_sek (177)';
  end if;
  -- 252 före 253 (granskningen av #593, Qodos ordningsfynd): 252 ersätter fyra av självtesterna som 253 omsluter
  -- (byggorder, forbedomning, korningstak_245, styrskydd). Körs 252 efter 253 skriver den över omslutningarna, och
  -- självtesterna blir gröna utan att pröva det de ska. Den version som omsluts ska därför vara 252:s (med
  -- provflaggan zeus.smatak_prov): antingen som zeus_selftest_* (första körningen) eller som zeus_fore253_selftest_*
  -- (en andra körning av 253).
  if to_regprocedure('public.zeus_selftest_inga_smatak_252()') is null
     or to_regprocedure('public.zeus_smatak_prov()') is null then
    raise exception '253 kräver 252 (inga småtak: zeus_smatak_prov och zeus_selftest_inga_smatak_252 saknas): kör 252 först';
  end if;
  if exists (select 1 from unnest(array['byggorder', 'forbedomning', 'korningstak_245', 'styrskydd']) n
              where coalesce(pg_get_functiondef(coalesce(to_regprocedure('public.zeus_fore253_selftest_' || n || '()'),
                                                         to_regprocedure('public.zeus_selftest_' || n || '()'))), '')
                    not like '%smatak_prov%') then
    raise exception '253 kräver 252:s versioner av zeus_selftest_byggorder, _forbedomning, _korningstak_245 och _styrskydd (med zeus.smatak_prov): kör 252 först';
  end if;
end $ordning$;

-- ================================================================ 1. ägarens session

-- Ägarens riktiga session: anropet kommer genom PostgREST (session_user 'authenticator'), med claims-rollen
-- 'authenticated' och is_admin(). Falska claims i direkt SQL (Management API, MCP, SQL-editorn) ger aldrig det.
-- DELAS MED 237 (projektimporten) och 239 (#557, tests/db/edge_agare_239.sql): samma signatur, IDENTISK kropp och
-- samma rättigheter som i 237, så att ordningen mellan dem inte spelar någon roll; ändras den i en av migrationerna
-- ska den ändras likadant i de andra (test_contracts jämför).
create or replace function zeus_agarens_session()
returns boolean language sql stable set search_path = public as $$
  select session_user::text = 'authenticator' and zeus_request_role() = 'authenticated' and public.is_admin()
$$;
revoke all on function zeus_agarens_session() from public, anon, authenticated, service_role;

-- ================================================================ 2. rutinmandatet

create table if not exists zeus_mandat (
  id bigint generated always as identity primary key,
  namn text not null check (length(btrim(namn)) between 3 and 120),
  atgarder text[] not null check (cardinality(atgarder) >= 1 and atgarder <@ array['merge', 'migration_icke_destruktiv',
                                                                                    'edge_deploy', 'omstart', 'modellbyte']),
  omfang text not null default 'alla' check (omfang in ('alla', 'lista')),
  projekt_ids uuid[] not null default '{}',
  kostnadstak_nyckel text not null default 'budget.manadstak_totalt_sek' check (kostnadstak_nyckel = 'budget.manadstak_totalt_sek'),
  kontroller text[] not null check (cardinality(kontroller) >= 1),
  policy_version text not null check (length(btrim(policy_version)) between 3 and 120),
  beslut_ref text not null check (length(btrim(beslut_ref)) between 10 and 500),
  giltig_fran timestamptz not null default now(),
  giltig_till timestamptz,
  aterkallad_at timestamptz,
  aterkallad_skal text check (aterkallad_skal is null or length(aterkallad_skal) between 3 and 500),
  skapad_av text not null check (length(skapad_av) between 3 and 200),
  skapad_at timestamptz not null default now(),
  check (giltig_till is null or giltig_till > giltig_fran),
  check ((aterkallad_at is null) = (aterkallad_skal is null)),
  check (omfang = 'lista' or cardinality(projekt_ids) = 0),
  check (omfang = 'alla' or cardinality(projekt_ids) >= 1)
);
alter table zeus_mandat enable row level security;
drop policy if exists zeus_mandat_agaren_laser on zeus_mandat;
create policy zeus_mandat_agaren_laser on zeus_mandat for select to authenticated using (public.is_admin());
revoke all on zeus_mandat from public, anon, authenticated, service_role;
grant select on zeus_mandat to authenticated, service_role;

create table if not exists zeus_mandat_logg (
  id bigint generated always as identity primary key,
  mandat_id bigint not null references zeus_mandat(id),
  handling text not null check (handling in ('skapa', 'aterkalla')),
  av text not null check (length(av) between 3 and 200),
  motivering text not null check (length(motivering) between 3 and 1000),
  fore jsonb,
  efter jsonb not null,
  tid timestamptz not null default now()
);
alter table zeus_mandat_logg enable row level security;
drop policy if exists zeus_mandat_logg_agaren_laser on zeus_mandat_logg;
create policy zeus_mandat_logg_agaren_laser on zeus_mandat_logg for select to authenticated using (public.is_admin());
revoke all on zeus_mandat_logg from public, anon, authenticated, service_role;
grant select on zeus_mandat_logg to authenticated, service_role;

-- Ett mandat ändras aldrig i efterhand: ett nytt mandat är en ny rad, och den gamla återkallas. Bara
-- zeus_mandat_satt (flaggan zeus.mandat_fn) får skriva, och bara återkallelsen. Ingen rad tas bort, inte heller i loggen.
create or replace function zeus_mandat_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett mandat eller dess logg tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.mandat_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: mandatet ändras bara med zeus_mandat_satt';
  end if;
  if tg_op = 'UPDATE' then
    if tg_table_name = 'zeus_mandat_logg' then
      raise exception 'zeus_spärr: mandatets logg ändras aldrig';
    end if;
    if (to_jsonb(new) - 'aterkallad_at' - 'aterkallad_skal') <> (to_jsonb(old) - 'aterkallad_at' - 'aterkallad_skal')
       or to_jsonb(old) ->> 'aterkallad_at' is not null then
      raise exception 'zeus_spärr: ett mandat kan bara återkallas, en gång; ett nytt mandat är en ny rad';
    end if;
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
revoke all on function zeus_mandat_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_mandat_guard on zeus_mandat;
create trigger zeus_mandat_guard before insert or update or delete on zeus_mandat
  for each row execute function zeus_mandat_guard();
drop trigger if exists zeus_mandat_logg_guard on zeus_mandat_logg;
create trigger zeus_mandat_logg_guard before insert or update or delete on zeus_mandat_logg
  for each row execute function zeus_mandat_guard();

-- Gäller mandatet p_id nu för åtgärden (och projektet, när mandatet har en lista)?
create or replace function zeus_mandat_giltigt(p_id bigint, p_atgard text, p_projekt uuid default null)
returns boolean language sql stable set search_path = public as $$
  select coalesce((select p_atgard = any (m.atgarder) and m.aterkallad_at is null and m.giltig_fran <= now()
                          and (m.giltig_till is null or m.giltig_till > now())
                          and (m.omfang = 'alla' or p_projekt = any (m.projekt_ids))
                     from zeus_mandat m where m.id = p_id), false)
$$;
revoke all on function zeus_mandat_giltigt(bigint, text, uuid) from public, anon, authenticated, service_role;

-- Det aktiva mandatet för en åtgärd (det senaste giltiga), för molnets verkställare.
create or replace function zeus_mandat_aktivt(p_atgard text, p_projekt uuid default null)
returns bigint language sql stable security definer set search_path = public as $$
  select m.id from zeus_mandat m where zeus_mandat_giltigt(m.id, p_atgard, p_projekt) order by m.id desc limit 1
$$;
revoke all on function zeus_mandat_aktivt(text, uuid) from public, anon, authenticated, service_role;
grant execute on function zeus_mandat_aktivt(text, uuid) to service_role;

-- Bara ägarens session. p: {namn, atgarder, omfang, projekt_ids, kontroller, policy_version, beslut_ref, giltig_till,
-- ersatter, motivering} skapar ett nytt mandat (ersatter återkallar det gamla i samma anrop), eller
-- {aterkalla: id, motivering} återkallar. Varje ändring ger en rad i zeus_mandat_logg.
create or replace function zeus_mandat_satt(p jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_av text := coalesce(auth.jwt() ->> 'email', '');
  v_mot text := btrim(coalesce(p ->> 'motivering', ''));
  m zeus_mandat;
  v_gammal bigint := coalesce((p ->> 'aterkalla')::bigint, (p ->> 'ersatter')::bigint);
  v_id bigint;
begin
  -- Granskningen av #593 (Qodos 2): kvittot och vakterna bär inget projekt, så ett mandat med en projektlista skulle
  -- aldrig godta något. Omfånget lista stöds inte förrän kvittot binds till ett projekt; det avvisas före allt annat.
  if not coalesce(p ? 'aterkalla', false)
     and (coalesce(p ->> 'omfang', 'alla') <> 'alla' or jsonb_array_length(coalesce(p -> 'projekt_ids', '[]')) > 0) then
    raise exception 'zeus_spärr: omfånget lista stöds inte än (kvittot bär inget projekt); ett mandat gäller alla projekt';
  end if;
  if not zeus_agarens_session() then
    raise exception 'zeus_spärr: bara ägaren ändrar mandatet, från sin egen session';
  end if;
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'zeus_spärr: mandatet anges som ett objekt';
  end if;
  if length(v_mot) not between 3 and 1000 then
    raise exception 'zeus_spärr: en motivering på 3–1 000 tecken krävs';
  end if;
  perform set_config('zeus.mandat_fn', '1', true);
  if v_gammal is not null then
    select * into m from zeus_mandat where id = v_gammal for update;
    if m.id is null or m.aterkallad_at is not null then
      raise exception 'zeus_spärr: mandatet % finns inte eller är redan återkallat', v_gammal;
    end if;
    update zeus_mandat set aterkallad_at = now(),
                           aterkallad_skal = left(case when p ? 'aterkalla' then v_mot else 'Ersatt av ett nytt mandat: ' || v_mot end, 500)
     where id = m.id;
    insert into zeus_mandat_logg (mandat_id, handling, av, motivering, fore, efter)
    values (m.id, 'aterkalla', v_av, v_mot, to_jsonb(m), (select to_jsonb(x) from zeus_mandat x where x.id = m.id));
  end if;
  if not (p ? 'aterkalla') then
    insert into zeus_mandat (namn, atgarder, omfang, projekt_ids, kontroller, policy_version, beslut_ref, giltig_till, skapad_av)
    values (p ->> 'namn',
            (select coalesce(array_agg(x), '{}') from jsonb_array_elements_text(coalesce(p -> 'atgarder', '[]')) x),
            coalesce(p ->> 'omfang', 'alla'),
            (select coalesce(array_agg(x::uuid), '{}') from jsonb_array_elements_text(coalesce(p -> 'projekt_ids', '[]')) x),
            (select coalesce(array_agg(x), '{}') from jsonb_array_elements_text(coalesce(p -> 'kontroller', '[]')) x),
            p ->> 'policy_version', p ->> 'beslut_ref', (p ->> 'giltig_till')::timestamptz, v_av)
    returning id into v_id;
    insert into zeus_mandat_logg (mandat_id, handling, av, motivering, fore, efter)
    values (v_id, 'skapa', v_av, v_mot, case when v_gammal is not null then to_jsonb(m) end,
            (select to_jsonb(x) from zeus_mandat x where x.id = v_id));
  end if;
  perform set_config('zeus.mandat_fn', '', true);
  return jsonb_build_object('mandat_id', v_id, 'aterkallat', v_gammal);
end $$;
revoke all on function zeus_mandat_satt(jsonb) from public, anon, service_role;
grant execute on function zeus_mandat_satt(jsonb) to authenticated;

-- Rutinmandatet enligt docs/zeus/AUTONOMI.md BK-A (Tobias 2026-11-05), en gång.
do $seed$
begin
  if not exists (select 1 from zeus_mandat where aterkallad_at is null) then
    perform set_config('zeus.mandat_fn', '1', true);
    insert into zeus_mandat (namn, atgarder, omfang, kontroller, policy_version, beslut_ref, skapad_av)
    values ('Rutinmandat BK-A',
            array['merge', 'migration_icke_destruktiv', 'edge_deploy', 'omstart', 'modellbyte'], 'alla',
            array['ci_gron_pa_exakt_head', 'granskare_annan_leverantor_an_byggaren', 'ingen_fil_i_c_listan',
                  'ingen_traff_i_skyddsreglerna_f36', 'inte_destruktiv_sql', 'inom_totaltaket'],
            'AUTONOMI.md 2026-11-05',
            'docs/zeus/AUTONOMI.md BK-A (Tobias 2026-11-05: "Zeus ska fatta beslut själv"); planen för 253 godkänd av Tobias 2026-11-06',
            'migration 253');
    insert into zeus_mandat_logg (mandat_id, handling, av, motivering, efter)
    select m.id, 'skapa', 'migration 253', 'Rutinmandatet ur AUTONOMI.md BK-A läggs in av 253.', to_jsonb(m)
      from zeus_mandat m where m.aterkallad_at is null order by m.id desc limit 1;
    perform set_config('zeus.mandat_fn', '', true);
  end if;
end $seed$;

-- ================================================================ 3. reglerna för beslutskön

create table if not exists zeus_beslut_regel (
  id bigint generated always as identity primary key,
  prioritet int not null check (prioritet between 1 and 1000),
  fragat_av text check (fragat_av is null or fragat_av ~ '^[a-z_-]{2,40}$'),
  typ text check (typ is null or typ in ('merge_pr', 'drift_migration', 'ovrigt')),
  kategori text check (kategori is null or kategori ~ '^[a-z_]{2,40}$'),
  bunt text check (bunt is null or bunt ~ '^[a-z0-9_:-]{2,80}$'),  -- frågans bunt (237: baslinje, gapsteg, projekt_las_hinder)
  falt text not null default 'alla' check (falt in ('alla', 'rubrik', 'rekommendation')),
  monster text check (monster is null or length(monster) between 2 and 500),
  klass text not null check (klass in ('affar', 'agaratgard', 'teknisk')),
  ny_kategori text check (ny_kategori is null or ny_kategori ~ '^[a-z_]{2,40}$'),
  arende_klass text check (arende_klass is null or arende_klass in ('arbete', 'incident', 'info')),
  ansvarig text not null default 'zeus' check (ansvarig ~ '^[a-z_-]{2,40}$'),
  nasta_atgard text check (nasta_atgard is null or length(nasta_atgard) between 3 and 500),
  motivering text not null check (length(motivering) between 10 and 500),
  aktiv boolean not null default true,
  bara_kostnad boolean not null default false,  -- regeln gäller bara en fråga med kostnad_sek > 0 (regel 92)
  unique (prioritet),
  check ((klass = 'teknisk') = (arende_klass is not null))
);
alter table zeus_beslut_regel enable row level security;
drop policy if exists zeus_beslut_regel_agaren_laser on zeus_beslut_regel;
create policy zeus_beslut_regel_agaren_laser on zeus_beslut_regel for select to authenticated using (public.is_admin());
revoke all on zeus_beslut_regel from public, anon, authenticated, service_role;
grant select on zeus_beslut_regel to authenticated, service_role;

-- Reglerna. Lägst prioritet prövas först; första träffen gäller. Ingen träff: teknisk, ett utredningsärende (arbete).
-- Raderna ersätts i sin helhet när migrationen körs igen (samma prioritet = samma regel).
insert into zeus_beslut_regel (prioritet, fragat_av, typ, kategori, falt, monster, klass, ny_kategori, arende_klass, ansvarig, nasta_atgard, motivering) values
  (10, null, 'merge_pr', null, 'alla', null, 'agaratgard', 'merge_agarens_ja', null, 'agaren', null,
   'Verkställaren (183) mergar bara efter ägarens ja. Gäller C-listade PR:er och självbygget tills verkställaren inom mandat finns (moln-PR:en efter 253).'),
  (11, null, 'drift_migration', null, 'alla', null, 'agaratgard', 'drift_agarens_ja', null, 'agaren', null,
   'Ägarens ja till en migration i drift (C-listan) är en ägaråtgärd; ett ja här godtas av DDL-vakten (253).'),
  (20, 'merge_vakt', null, null, 'alla', null, 'teknisk', null, 'incident', 'claude',
   'Utred diffen, påverkan och mandatet; saknas underlag, återställ med en revert-PR.',
   'Mergelarmet är en teknisk händelse i efterhand, ingen fråga (rotorsaksrapporten 2026-11-06).'),
  (21, 'ddl_vakt', null, null, 'alla', null, 'teknisk', null, 'incident', 'claude',
   'Utred schemaändringen mot migrationerna och mandatet; föreslå återställning om den saknar underlag.',
   'DDL-larmet är en teknisk händelse i efterhand, ingen fråga (rotorsaksrapporten 2026-11-06).'),
  (25, 'takt_larm', null, null, 'alla', null, 'affar', 'takt_larm', null, 'agaren', null,
   'Takt-larmet (252): förbrukningen den senaste timmen är över zeus.takt_larm_sek_per_timme. En informationsfråga om pengar till ägaren; den stoppar ingenting.'),
  (30, 'modellbudget', null, null, 'alla', null, 'affar', 'budget_over_mandat', null, 'agaren', null,
   'Ingen modell ryms i orderns budget (229). Finns bara under 252:s provflagga zeus.smatak_prov (253 kräver 252); blir aldrig ett ärende.'),
  (31, 'stoppvakt', null, null, 'rekommendation', 'höj (bygg)?budgeten', 'affar', 'projektstart', null, 'agaren', null,
   'Stoppvakten: projektets mandat saknar byggbudget (startknappen, 230; kvar efter 252), eller under 252:s provflagga zeus.smatak_prov: byggbudgeten räcker inte. Att ge projektet budget är ägarens beslut.'),
  (32, 'stoppvakt', null, null, 'rekommendation', 'nödstoppet', 'agaratgard', 'nodstopp', null, 'agaren', null,
   'Nödstoppet är BK-C: bara ägaren stänger av det.'),
  (33, 'stoppvakt', null, null, 'alla', null, 'agaratgard', 'aterupptagning', null, 'agaren',
   'Kör igen, välj modell igen eller föreslå nästa del inom mandatet; avfärda och utred om felet ligger i uppdraget.',
   'Ett stopp i felkön, en del som står still eller ett projekt utan nästa steg återupptas bara av ägarens svar (zeus_stoppvakt_svar). I kön tills molnets verkställare för ärenden finns.'),
  (40, 'fasgrind', null, null, 'alla', null, 'affar', 'publicering', null, 'agaren', null,
   'Steg upp till Lansering och Intäkt är första gången projektet når andra människor (BK-B); ägarens egna begäran om steg är hans beslut.'),
  (41, 'agaren', null, null, 'alla', null, 'affar', 'riktning', null, 'agaren', null,
   'Ägaren gjorde själv åtgärden (till exempel återställde en plan) och beslutar om den.'),
  (42, 'planera', null, null, 'alla', null, 'affar', 'riktning', null, 'agaren', null,
   'Milstolparna i planeringen är projektets riktning.'),
  (43, null, null, null, 'rubrik', '\mgodkänn\s+(bygg)?plan', 'affar', 'riktning', null, 'agaren', null,
   'Byggplanen anger vad projektet bygger och för vilken budget. Ägarens beslut tills 231 är i drift (oförankrat: också "Polymorphic: godkänn byggplan v2").'),
  (44, 'zeus', null, null, 'rubrik', '^Byggorder stoppad', 'agaratgard', 'aterupptagning', null, 'agaren',
   'Utred varför granskningen underkände delen och föreslå en ändrad order eller delning.',
   'En del som underkänts två gånger återupptas bara av ägarens svar. I kön tills molnets verkställare för ärenden finns.'),
  -- 237 (projektimporten): frågorna känns igen på bunten (regel 45–47 sätter bunt nedan) och återupptas av sina
  -- AFTER UPDATE-triggrar på ägarens svar (zeus_baslinje_svar, zeus_import_hinder_svar).
  (45, 'zeus', null, null, 'alla', null, 'affar', 'riktning', null, 'agaren', null,
   'Baslinjen (237): Proceed gör framtidsbilden och gapet till projektets målprofil, Adjust ger en ny version. Projektets riktning, ägarens beslut; zeus_baslinje_svar verkställer svaret.'),
  (46, 'zeus', null, null, 'alla', null, 'agaratgard', 'gapsteg', null, 'agaren', null,
   'Ett gapsteg (237) som är ägarens: juridik, konton, live-data eller andra människor (BK-B/BK-C). Zeus bygger det inte.'),
  (47, 'zeus', null, null, 'alla', null, 'agaratgard', 'importhinder', null, 'agaren', null,
   'Importen (237) kan inte läsa eller binda repot: installera appen, välj repo eller läsdjup, ladda upp underlag. Bara ägaren kan göra det; zeus_import_hinder_svar läser om efter svaret.'),
  (50, 'skyddsregel', null, null, 'alla', null, 'affar', 'skyddsregel_forsta', null, 'agaren', null,
   'En träff i skyddsreglerna F36 frågar första gången (BK-B).'),
  (51, 'forbedomning', null, null, 'alla', 'Budgeten räcker inte', 'affar', 'budget_over_mandat', null, 'agaren', null,
   'Förbedömningen: budgeten räcker inte för någon modell. Finns bara under 252:s provflagga zeus.smatak_prov (253 kräver 252).'),
  (52, 'forbedomning', null, null, 'rekommendation', '\mnyckel', 'agaratgard', 'nyckel', null, 'agaren', null,
   'En saknad nyckel för en leverantör läggs till av ägaren (BK-C).'),
  (53, 'forbedomning', null, null, 'alla', null, 'agaratgard', 'aterupptagning', null, 'agaren',
   'Utred felet, byt modell eller dela delen inom budgeten.',
   'Förbedömningens stopp (samma fel, trappan slut, delning, routning) återupptas bara av ägarens svar. I kön tills molnets verkställare för ärenden finns.'),
  (54, 'korningstak', null, null, 'alla', null, 'agaratgard', 'aterupptagning', null, 'agaren',
   'Kör igen inom orderns budget eller dela delen; 245 har redan kört om en gång.',
   'Ett stopp vid taket per körning återupptas bara av ägarens svar. I kön tills molnets verkställare för ärenden finns. Att ändra taket är fortfarande BK-C.'),
  (55, 'tidsestimat', null, null, 'alla', null, 'affar', 'tid_over_mandat', null, 'agaren', null,
   'Tid inom gränsen godkänner Zeus själv (224, bygge.tid_auto_max_min); frågan ställs bara över gränsen, alltså över mandatet.'),
  (56, 'start_reserv', null, null, 'rubrik', '^Databasen kan inte starta', 'agaratgard', 'nyckel', null, 'agaren', null,
   'Starten nekas: nyckeln zeus_github_dispatch kan ha gått ut. Nycklar är BK-C.'),
  (57, 'start_reserv', null, null, 'alla', null, 'teknisk', null, 'incident', 'claude',
   'Utred varför arbetsflödet inte verkställer (röd CI, konflikt, GitHub) och rätta.',
   'Ett arbetsflöde som inte verkställer är en teknisk incident.'),
  (58, 'sjalvbygge', null, null, 'alla', null, 'teknisk', null, 'arbete', 'zeus', null,
   'Självbyggets övriga händelser är tekniskt arbete; mergefrågan fångas av regel 10.'),
  -- Kategori som producenten anger (zeus_agarbeslut_skapa_v2, nyckeln kategori).
  (60, null, null, 'budget_over_mandat', 'alla', null, 'affar', null, null, 'agaren', null, 'Budget över mandatet: över det gemensamma månadstaket budget.manadstak_totalt_sek, det enda penningtaket sedan 252. Att höja det är ett C-steg för Tobias.'),
  (61, null, null, 'riktning', 'alla', null, 'affar', null, null, 'agaren', null, 'Riktning, erbjudande eller målgrupp (BK-B 8).'),
  (62, null, null, 'publicering', 'alla', null, 'affar', null, null, 'agaren', null, 'Första offentliga publicering (BK-B 1).'),
  (63, null, null, 'utskick', 'alla', null, 'affar', null, null, 'agaren', null, 'Första mejl eller meddelande till en ny mottagare (BK-B 2).'),
  (64, null, null, 'pengar_in', 'alla', null, 'affar', null, null, 'agaren', null, 'Första pris, betallänk eller betalning från kund (BK-B 3).'),
  (65, null, null, 'annons', 'alla', null, 'affar', null, null, 'agaren', null, 'Första annons (BK-B 4).'),
  (66, null, null, 'avtal', 'alla', null, 'affar', null, null, 'agaren', null, 'Första avtal eller villkor (BK-B 5).'),
  (67, null, null, 'personuppgifter', 'alla', null, 'affar', null, null, 'agaren', null, 'Första gången riktiga personers personuppgifter tas emot (BK-B 6).'),
  (68, null, null, 'kontakt', 'alla', null, 'affar', null, null, 'agaren', null, 'Första kontakt med en enskild person (BK-B 7).'),
  (69, null, null, 'juridik', 'alla', null, 'affar', null, null, 'agaren', null, 'Juridik utöver avtal och villkor (BK-C).'),
  (70, null, null, 'pengar_ut', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'Pengar som lämnar ägarens konto (BK-C).'),
  (71, null, null, 'nyckel', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'En nyckel eller hemlighet (BK-C).'),
  (72, null, null, 'inloggning', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'En inloggning eller kontoåtkomst som bara ägaren kan ge (BK-C).'),
  (73, null, null, 'konto', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'Ett nytt konto (BK-C).'),
  (74, null, null, 'mandat', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'En ändring av mandatet; Zeus ger sig aldrig själv större makt (BK-C).'),
  (75, null, null, 'destruktiv_sql', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'Destruktiv SQL enligt SQL-villkoret (BK-C).'),
  (76, null, null, 'nodstopp', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'Nödstoppet (BK-C).'),
  (77, null, null, 'skyddsandring', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'Skyddet mot loopar, larmet om takten eller taket per körning (BK-C).'),
  (78, null, null, 'c_lista', 'alla', null, 'agaratgard', null, null, 'agaren', null, 'En ändring i C-listan (BK-C).'),
  -- Nyckelord i fri text (Claude och andra som frågar utan kategori). Vid tvekan den strängare klassen.
  (90, null, null, null, 'alla',
   '\m(api-?nyckel\w*|nyckel(n|ar|arna)?|hemlighet(en|er|erna)?|inloggning(en|ar)?|logga in|lösenord(et)?|konto(t|n)?|mandat(et)?|nödstopp(et)?|destruktiv\w*)\M',
   'agaratgard', 'nyckel_konto_mandat', null, 'agaren', null,
   'Fri text som nämner nyckel, inloggning, konto, mandat, nödstopp eller destruktiv SQL: ägaråtgärd.'),
  (91, null, null, null, 'alla',
   '\m(totaltak(et)?|månadstak(et)?|budget(en|ar|arna)?|kostnadstak(et)?|pengar(na)?|betalning(en|ar)?|betallänk\w*|pris(et|er)?|faktur\w*|utbetalning\w*|återbetalning\w*|publicer\w*|lansering\w*|annons\w*|utskick\w*|mejl\w*|kund(en|er|erna)?|avtal(et)?|villkor(en)?|personuppgift\w*|juridi\w*|riktning(en)?|affärsmodell\w*|målgrupp\w*|erbjudande\w*)\M',
   'affar', 'affar_fritext', null, 'agaren', null,
   'Fri text som nämner budget, månadstaket, pengar, publicering, kunder, avtal, personuppgifter, juridik eller riktning: affärsbeslut.'),
  -- En fråga som kostar pengar (kostnad_sek > 0) är aldrig teknisk (granskningen av #593, P1-1).
  (92, null, null, null, 'alla', null, 'affar', 'kostnad', null, 'agaren', null,
   'Frågan anger en kostnad (kostnad_sek > 0): ett affärsbeslut, aldrig ett tekniskt ärende.')
on conflict (prioritet) do update
  set fragat_av = excluded.fragat_av, typ = excluded.typ, kategori = excluded.kategori, falt = excluded.falt,
      bunt = excluded.bunt,
      monster = excluded.monster, klass = excluded.klass, ny_kategori = excluded.ny_kategori,
      arende_klass = excluded.arende_klass, ansvarig = excluded.ansvarig, nasta_atgard = excluded.nasta_atgard,
      motivering = excluded.motivering, aktiv = true;
update zeus_beslut_regel set bara_kostnad = (prioritet = 92) where bara_kostnad is distinct from (prioritet = 92);
update zeus_beslut_regel
   set bunt = case prioritet when 45 then 'baslinje' when 46 then 'gapsteg' when 47 then 'projekt_las_hinder' end
 where prioritet in (45, 46, 47)
   and bunt is distinct from case prioritet when 45 then 'baslinje' when 46 then 'gapsteg' when 47 then 'projekt_las_hinder' end;

-- Klassen för en ny fråga. p_kalla är radens typ (merge_pr, drift_migration, ovrigt), p_fragat_av producenten och
-- p_payload raden som jsonb (rubrik, forklaring, rekommendation, kategori). Returnerar klass (affar, agaratgard,
-- teknisk), arende_klass, kategori, regel_id, ansvarig, nasta_atgard och motivering.
create or replace function zeus_beslut_klass(p_kalla text, p_fragat_av text, p_payload jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  g zeus_beslut_regel;
  v_rubrik text := coalesce(p_payload ->> 'rubrik', '');
  v_rek text := coalesce(p_payload ->> 'rekommendation', '');
  v_alla text := v_rubrik || chr(10) || coalesce(p_payload ->> 'forklaring', '') || chr(10) || v_rek;
  v_kat text := p_payload ->> 'kategori';
  v_kostnad boolean := case when coalesce(p_payload ->> 'kostnad_sek', '') ~ '^\s*[0-9]*\.?[0-9]+\s*$'
                            then (p_payload ->> 'kostnad_sek')::numeric > 0 else false end;  -- granskningen av #593, P1-1
begin
  for g in select * from zeus_beslut_regel where aktiv order by prioritet, id loop
    -- En fråga som kostar pengar blir aldrig teknisk: de tekniska reglerna hoppas över, regel 92 tar den.
    continue when g.klass = 'teknisk' and v_kostnad;
    continue when g.bara_kostnad and not v_kostnad;
    continue when g.fragat_av is not null and g.fragat_av is distinct from p_fragat_av;
    continue when g.typ is not null and g.typ is distinct from p_kalla;
    continue when g.kategori is not null and g.kategori is distinct from v_kat;
    continue when g.bunt is not null and g.bunt is distinct from p_payload ->> 'bunt';
    continue when g.monster is not null
                  and not (case g.falt when 'rubrik' then v_rubrik when 'rekommendation' then v_rek else v_alla end ~* g.monster);
    return jsonb_build_object('klass', g.klass, 'arende_klass', g.arende_klass,
                              'kategori', coalesce(g.ny_kategori, g.kategori, v_kat), 'regel_id', g.id,
                              'ansvarig', g.ansvarig, 'nasta_atgard', g.nasta_atgard, 'motivering', g.motivering);
  end loop;
  -- Ingen träff kan inte gälla en fråga med kostnad (regel 92 tar den); okänd klass är teknisk.
  return jsonb_build_object('klass', 'teknisk', 'arende_klass', 'arbete', 'kategori', v_kat, 'regel_id', null,
                            'ansvarig', 'zeus', 'nasta_atgard', null,
                            'motivering', 'Okänd klass: ingen regel matchar. Utreds som arbete, aldrig som fråga (253).');
end $$;
revoke all on function zeus_beslut_klass(text, text, jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_beslut_klass(text, text, jsonb) to service_role;

-- ================================================================ 4. ärendena

create table if not exists zeus_arende (
  id uuid primary key default gen_random_uuid(),
  klass text not null check (klass in ('arbete', 'incident', 'info')),
  kalla text not null check (kalla ~ '^[a-z_-]{2,40}$'),
  signatur text not null check (length(signatur) between 3 and 200),
  rubrik text not null check (length(rubrik) between 3 and 200),
  beskrivning text not null check (length(beskrivning) between 3 and 4000),
  status text not null default 'oppen' check (status in ('oppen', 'pagar', 'lost', 'stangd')),
  ansvarig text not null default 'zeus' check (ansvarig ~ '^[a-z_-]{2,40}$'),
  nasta_atgard text not null check (length(nasta_atgard) between 3 and 1000),
  forsok int not null default 0 check (forsok >= 0),
  antal int not null default 1 check (antal >= 1),
  project_id uuid references board_projects(id) on delete set null,
  order_id uuid references zeus_byggorder(id) on delete set null,
  task_id uuid references agent_tasks(id) on delete set null,
  pr_nummer int check (pr_nummer is null or pr_nummer > 0),
  head_sha text check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$'),
  migration text check (migration is null or migration ~ '^[0-9]{3}$'),
  mandat_id bigint references zeus_mandat(id),
  regel_id bigint references zeus_beslut_regel(id),
  utfall text check (utfall is null or length(utfall) <= 2000),
  underlag jsonb not null default '{}'::jsonb,
  skapad_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  senast_sedd_at timestamptz not null default now(),
  stangd_at timestamptz,
  check ((stangd_at is null) = (status in ('oppen', 'pagar')))
);
create unique index if not exists zeus_arende_ett_oppet on zeus_arende (kalla, signatur) where status in ('oppen', 'pagar');
create index if not exists zeus_arende_projekt on zeus_arende (project_id, status);
alter table zeus_arende enable row level security;
drop policy if exists zeus_arende_agaren_laser on zeus_arende;
create policy zeus_arende_agaren_laser on zeus_arende for select to authenticated using (public.is_admin());
revoke all on zeus_arende from public, anon, authenticated, service_role;
grant select on zeus_arende to authenticated, service_role;

-- Öppnar ett ärende, eller uppdaterar det öppna med samma källa och signatur (antal + 1). Ett nytt ärende loggas i
-- zeus_sjalvandring (vad 'arende'). Returnerar ärendets id.
create or replace function zeus_arende_oppna(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_ny boolean;
begin
  insert into zeus_arende (klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard, project_id, order_id,
                           task_id, pr_nummer, head_sha, migration, mandat_id, regel_id, underlag)
  values (p ->> 'klass', p ->> 'kalla', left(p ->> 'signatur', 200), left(p ->> 'rubrik', 200),
          left(coalesce(nullif(p ->> 'beskrivning', ''), p ->> 'rubrik'), 4000), coalesce(p ->> 'ansvarig', 'zeus'),
          left(coalesce(nullif(p ->> 'nasta_atgard', ''), 'Utred händelsen och välj nästa åtgärd inom mandatet.'), 1000),
          (p ->> 'project_id')::uuid, (p ->> 'order_id')::uuid, (p ->> 'task_id')::uuid, (p ->> 'pr_nummer')::int,
          p ->> 'head_sha', p ->> 'migration', (p ->> 'mandat_id')::bigint, (p ->> 'regel_id')::bigint,
          coalesce(p -> 'underlag', '{}'::jsonb))
  on conflict (kalla, signatur) where status in ('oppen', 'pagar') do update
    set antal = zeus_arende.antal + 1, senast_sedd_at = now(), uppdaterad_at = now(),
        beskrivning = excluded.beskrivning, underlag = excluded.underlag
  returning id, (xmax = 0) into v_id, v_ny;
  if v_ny then
    insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
    values ('arende', (p ->> 'project_id')::uuid, left('arende:' || (p ->> 'kalla') || ':' || (p ->> 'signatur'), 200),
            null, v_id::text,
            left('Teknisk händelse (253): ' || (p ->> 'klass') || 'ärende öppnat för ' || (p ->> 'kalla') || ': '
                 || (p ->> 'rubrik') || '. Ingen fråga i beslutskön.', 2000),
            jsonb_build_object('arende', v_id, 'regel', p -> 'regel_id', 'signatur', p ->> 'signatur'));
  end if;
  return v_id;
end $$;
revoke all on function zeus_arende_oppna(jsonb) from public, anon, authenticated, service_role;

-- Zeus, Claude och molnet uppdaterar ett ärende: status, utfall, nästa åtgärd, ansvarig. Ett försök räknas när
-- status går till pagar.
create or replace function zeus_arende_uppdatera(p_id uuid, p_status text, p_utfall text default null,
                                                 p_nasta text default null, p_ansvarig text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare a zeus_arende;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: ärenden uppdateras av Zeus';
  end if;
  if p_status not in ('oppen', 'pagar', 'lost', 'stangd') then
    raise exception 'zeus_spärr: status är oppen, pagar, lost eller stangd';
  end if;
  select * into a from zeus_arende where id = p_id for update;
  if a.id is null then
    raise exception 'zeus_spärr: ärendet finns inte';
  end if;
  if a.status in ('lost', 'stangd') then
    raise exception 'zeus_spärr: ärendet är redan avslutat (%)', a.status;
  end if;
  update zeus_arende
     set status = p_status, utfall = coalesce(left(p_utfall, 2000), utfall),
         nasta_atgard = coalesce(left(nullif(btrim(p_nasta), ''), 1000), nasta_atgard),
         ansvarig = coalesce(p_ansvarig, ansvarig),
         forsok = forsok + case when p_status = 'pagar' and a.status <> 'pagar' then 1 else 0 end,
         stangd_at = case when p_status in ('lost', 'stangd') then now() end, uppdaterad_at = now()
   where id = p_id;
  return (select to_jsonb(x) - 'underlag' from zeus_arende x where x.id = p_id);
end $$;
revoke all on function zeus_arende_uppdatera(uuid, text, text, text, text) from public, anon, authenticated, service_role;
grant execute on function zeus_arende_uppdatera(uuid, text, text, text, text) to service_role;

-- Den dokumenterade vägen till ärendet när en fråga leddes om: insert ... returning ger ingen rad, och ärendets id
-- står i zeus.beslut_arende resten av transaktionen (tomt när den senaste frågan gick till kön).
create or replace function zeus_beslut_senaste_arende()
returns uuid language sql stable set search_path = public as $$
  select nullif(current_setting('zeus.beslut_arende', true), '')::uuid
$$;
revoke all on function zeus_beslut_senaste_arende() from public, anon, authenticated;
grant execute on function zeus_beslut_senaste_arende() to service_role;

-- ================================================================ 5. beslutskön: svaret, klassen och omklassificerad

alter table zeus_agarbeslut add column if not exists svar text check (svar is null or svar in ('ja', 'nej'));
alter table zeus_agarbeslut add column if not exists svar_av text check (svar_av is null or length(svar_av) between 3 and 200);
alter table zeus_agarbeslut add column if not exists beslutsklass text check (beslutsklass is null or beslutsklass in ('affar', 'agaratgard', 'teknisk'));
alter table zeus_agarbeslut add column if not exists kategori text check (kategori is null or kategori ~ '^[a-z_]{2,40}$');
alter table zeus_agarbeslut add column if not exists regel_id bigint references zeus_beslut_regel(id);
alter table zeus_agarbeslut add column if not exists omklassificerad_at timestamptz;
alter table zeus_agarbeslut add column if not exists omklassificerad_skal text
  check (omklassificerad_skal is null or length(omklassificerad_skal) between 10 and 500);
alter table zeus_agarbeslut drop constraint if exists zeus_agarbeslut_status_check;
alter table zeus_agarbeslut add constraint zeus_agarbeslut_status_check
  check (status in ('vantar', 'ja', 'nej', 'verkstalld', 'misslyckad', 'inaktuell', 'omklassificerad'));
alter table zeus_agarbeslut drop constraint if exists zeus_agarbeslut_omklassificerad_check;
alter table zeus_agarbeslut add constraint zeus_agarbeslut_omklassificerad_check
  check ((status = 'omklassificerad') = (omklassificerad_at is not null and omklassificerad_skal is not null));

-- Ägarens svar sparas i svar när ägaren (is_admin) svarar, och ändras aldrig efter det: en omklassificering eller en
-- verkställning rör inte svaret. Ett svar kan inte skrivas in av någon annan, och inte vid insert.
create or replace function zeus_agarbeslut_svar_spara()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.svar := null; new.svar_av := null;
    return new;
  end if;
  if old.svar is not null and (new.svar is distinct from old.svar or new.svar_av is distinct from old.svar_av) then
    raise exception 'zeus_spärr: ägarens svar ändras aldrig';
  end if;
  if old.svar is null and new.svar is distinct from old.svar
     and coalesce(current_setting('zeus.svar_backfill', true), '') <> '1' then
    raise exception 'zeus_spärr: svaret sparas bara när ägaren svarar';
  end if;
  if old.svar is null and old.status = 'vantar' and new.status in ('ja', 'nej') and public.is_admin() then
    new.svar := new.status;
    new.svar_av := coalesce(auth.jwt() ->> 'email', 'agaren');
  end if;
  return new;
end $$;
revoke all on function zeus_agarbeslut_svar_spara() from public, anon, authenticated, service_role;
drop trigger if exists zeus_agarbeslut_svar_spara on zeus_agarbeslut;
create trigger zeus_agarbeslut_svar_spara before insert or update on zeus_agarbeslut
  for each row execute function zeus_agarbeslut_svar_spara();

-- Historiken: svar ur status ja och nej som redan finns (inget annat; ett ja hittas aldrig på).
do $backfill$
begin
  perform set_config('zeus.svar_backfill', '1', true);
  update zeus_agarbeslut set svar = status, svar_av = 'historik före 253'
   where svar is null and status in ('ja', 'nej') and besvarad_at is not null;
  perform set_config('zeus.svar_backfill', '', true);
end $backfill$;

-- Självändringen 'arende' och 'merge' (246 har lagt till 'merge'); värdena som finns behålls.
do $$
declare
  v_def text := (select pg_get_constraintdef(oid) from pg_constraint
                  where conname = 'zeus_sjalvandring_vad_check' and conrelid = 'public.zeus_sjalvandring'::regclass);
  v_varden text[];
begin
  select array_agg(m[1] order by n) into v_varden from regexp_matches(v_def, '''([a-z_]+)''', 'g') with ordinality t(m, n);
  if v_varden is null or not ('autonomi' = any (v_varden)) then
    raise exception '253: zeus_sjalvandring_vad_check har oväntad form: %', v_def;
  end if;
  if not ('merge' = any (v_varden)) then v_varden := v_varden || 'merge'::text; end if;
  if not ('arende' = any (v_varden)) then v_varden := v_varden || 'arende'::text; end if;
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(x), ', ' order by n) from unnest(v_varden) with ordinality u(x, n)));
end $$;

-- ================================================================ 6. stoppvakten får ett ärende i stället för en fråga

-- zeus_stoppvakt (230) sparar frågans id i zeus_stoppvakt.agarbeslut_id. När frågan leds om är id:t null och
-- ärendet står i zeus.beslut_arende; den här triggern lägger det i arende_id. Stoppvaktens funktion ändras inte.
alter table zeus_stoppvakt alter column agarbeslut_id drop not null;
alter table zeus_stoppvakt add column if not exists arende_id uuid references zeus_arende(id) on delete set null;
create or replace function zeus_stoppvakt_arende()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.agarbeslut_id is null and new.arende_id is null then
    new.arende_id := zeus_beslut_senaste_arende();
    if new.arende_id is null then
      raise exception 'zeus_spärr: stoppvakten saknar både fråga och ärende';
    end if;
  end if;
  return new;
end $$;
revoke all on function zeus_stoppvakt_arende() from public, anon, authenticated, service_role;
drop trigger if exists zeus_stoppvakt_arende on zeus_stoppvakt;
create trigger zeus_stoppvakt_arende before insert on zeus_stoppvakt
  for each row execute function zeus_stoppvakt_arende();

-- ================================================================ 7. routningen

-- Varje ny fråga (status vantar) prövas, oavsett producent och väg in. Affärsbeslut och ägaråtgärder läggs i kön
-- med klass och kategori. En teknisk fråga läggs inte i kön: den blir ett ärende (eller uppdaterar det öppna med
-- samma signatur), triggern returnerar NULL, och ärendets id står i zeus.beslut_arende. En rad som läggs in med en
-- annan status än vantar är ingen fråga till ägaren och routas inte; dess svar är alltid tomt (zeus_agarbeslut_svar_spara).
-- Ärendet för en teknisk fråga (p_rad är frågan som jsonb, k klassen ur zeus_beslut_klass). Signaturen är bunt, typ,
-- projekt och rubrik: samma händelse igen uppdaterar det öppna ärendet.
create or replace function zeus_beslut_arende_ur_fraga(p_rad jsonb, k jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare v_order uuid;
begin
  v_order := substring(p_rad ->> 'forklaring' from '[Oo]rder ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})')::uuid;
  if v_order is not null and not exists (select 1 from zeus_byggorder o where o.id = v_order) then
    v_order := null;
  end if;
  return zeus_arende_oppna(jsonb_build_object(
    'klass', k ->> 'arende_klass', 'kalla', p_rad ->> 'fragat_av',
    'signatur', 'agarbeslut:' || md5(coalesce(p_rad ->> 'bunt', '') || '|' || (p_rad ->> 'typ') || '|'
                                     || coalesce(p_rad ->> 'project_id', '') || '|' || (p_rad ->> 'rubrik')),
    'rubrik', p_rad ->> 'rubrik', 'beskrivning', p_rad ->> 'forklaring', 'ansvarig', k ->> 'ansvarig',
    'nasta_atgard', coalesce(k ->> 'nasta_atgard', 'Utred: ' || coalesce(p_rad ->> 'rekommendation', p_rad ->> 'vid_ja')),
    'project_id', p_rad ->> 'project_id', 'order_id', v_order, 'pr_nummer', p_rad ->> 'pr_nummer',
    'migration', p_rad ->> 'migration', 'regel_id', k -> 'regel_id',
    'underlag', jsonb_build_object('fraga', p_rad - 'id', 'klass', k)));
end $$;
revoke all on function zeus_beslut_arende_ur_fraga(jsonb, jsonb) from public, anon, authenticated, service_role;

create or replace function zeus_agarbeslut_routning()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  k jsonb;
  v_id uuid;
begin
  perform set_config('zeus.beslut_arende', '', true);
  if new.status is distinct from 'vantar' then
    return new;
  end if;
  -- De äldre självtesterna (punkt 9 i huvudet) prövar att producenten frågar, inte vart frågan går. De sätter den
  -- transaktionslokala flaggan zeus.beslut_routning_prov, som ingen API-roll kan sätta (samma mönster som
  -- zeus.byggorder_fn), och rullas alltid tillbaka.
  if coalesce(current_setting('zeus.beslut_routning_prov', true), '') = '1' then
    return new;
  end if;
  k := zeus_beslut_klass(new.typ, new.fragat_av, to_jsonb(new));
  new.beslutsklass := k ->> 'klass';
  new.regel_id := (k ->> 'regel_id')::bigint;
  new.kategori := coalesce(k ->> 'kategori', new.kategori);
  if new.beslutsklass in ('affar', 'agaratgard') then
    return new;
  end if;
  v_id := zeus_beslut_arende_ur_fraga(to_jsonb(new), k);
  perform set_config('zeus.beslut_arende', v_id::text, true);
  return null;
end $$;
revoke all on function zeus_agarbeslut_routning() from public, anon, authenticated, service_role;
-- Namnet sorterar efter zeus_agarbeslut_projekt_fran_plan (192), så projektet är satt när klassen prövas.
drop trigger if exists zeus_agarbeslut_routning on zeus_agarbeslut;
create trigger zeus_agarbeslut_routning before insert on zeus_agarbeslut
  for each row execute function zeus_agarbeslut_routning();

-- zeus_agarbeslut_skapa_v2 (203), kopierad i sin helhet; ändringen (märkt 253) är nyckeln kategori.
create or replace function zeus_agarbeslut_skapa_v2(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  v_forklaring text := btrim(coalesce(p ->> 'forklaring', ''));
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: beslut skapas av Zeus';
  end if;
  if array_length(regexp_split_to_array(v_forklaring, E'\n'), 1) > 5 then
    raise exception 'zeus_spärr: förklaringen får vara högst 5 rader';
  end if;
  if coalesce(p ->> 'rekommendation', '') = '' or coalesce(p ->> 'risk', '') = ''
     or jsonb_typeof(p -> 'alternativ') is distinct from 'array' then
    raise exception 'zeus_spärr: beslutet saknar rekommendation, risk eller alternativ';
  end if;
  if (p ->> 'pr_nummer') is not null or (p ->> 'migration') is not null then
    if exists (select 1 from zeus_agarbeslut a where a.status in ('vantar', 'ja')
                 and (a.pr_nummer = (p ->> 'pr_nummer')::int or a.migration = p ->> 'migration')) then
      raise exception 'zeus_spärr: det finns redan en öppen fråga om samma PR eller migration';
    end if;
  end if;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, pr_nummer, migration, fragat_av,
                               project_id, prioritet, forfaller_at, rekommendation, risk, alternativ, bunt,
                               kategori)  -- 253
  values (coalesce(p ->> 'typ', 'ovrigt'), p ->> 'rubrik', v_forklaring, p ->> 'vid_ja', p ->> 'vid_nej',
          (p ->> 'kostnad_sek')::numeric, (p ->> 'pr_nummer')::int, p ->> 'migration', coalesce(p ->> 'fragat_av', 'zeus'),
          (p ->> 'project_id')::uuid, coalesce(p ->> 'prioritet', 'normal'), (p ->> 'forfaller_at')::timestamptz,
          p ->> 'rekommendation', p ->> 'risk', p -> 'alternativ', p ->> 'bunt',
          p ->> 'kategori')  -- 253
  returning id into v_id;
  return v_id;
end $$;

-- ================================================================ 8. leveranskvittot

create table if not exists zeus_leveranskvitto (
  id bigint generated always as identity primary key,
  repo text not null check (repo = 'Carneteg/Project-Zeus'),
  pr_nummer int not null check (pr_nummer > 0),
  head_sha text not null check (head_sha ~ '^[0-9a-f]{40}$'),
  atgard text not null default 'merge' check (atgard = 'merge'),  -- inget migrationskvitto (huvudet, punkt 7)
  byggare_leverantor text not null check (byggare_leverantor ~ '^[a-z0-9_-]{2,40}$'),
  byggare_modell text not null check (length(byggare_modell) between 1 and 120),
  granskare_leverantor text not null check (granskare_leverantor ~ '^[a-z0-9_-]{2,40}$'),
  granskare_modell text not null check (length(granskare_modell) between 1 and 120),
  ci_slutsats text not null check (ci_slutsats in ('gron', 'rod')),
  ci_sha text not null,
  granskning_sha text not null,
  granskning_url text check (granskning_url is null or granskning_url ~ '^https://'),
  policy_version text not null check (length(policy_version) between 3 and 120),
  mandat_id bigint not null references zeus_mandat(id),
  filer text[] not null default '{}',
  c_lista text[] not null default '{}',
  merge_sha text unique check (merge_sha is null or merge_sha ~ '^[0-9a-f]{40}$'),
  ersatt_at timestamptz,
  skapad_at timestamptz not null default now(),
  unique (repo, pr_nummer, head_sha),
  -- Oberoendet: granskaren kommer från en annan leverantör än byggaren.
  constraint zeus_leveranskvitto_oberoende check (byggare_leverantor <> granskare_leverantor),
  -- CI och granskningen gäller exakt den head kvittot gäller.
  constraint zeus_leveranskvitto_samma_sha check (ci_sha = head_sha and granskning_sha = head_sha),
  check (ersatt_at is null or merge_sha is null)
);
alter table zeus_leveranskvitto enable row level security;
drop policy if exists zeus_leveranskvitto_agaren_laser on zeus_leveranskvitto;
create policy zeus_leveranskvitto_agaren_laser on zeus_leveranskvitto for select to authenticated using (public.is_admin());
revoke all on zeus_leveranskvitto from public, anon, authenticated, service_role;
grant select on zeus_leveranskvitto to authenticated, service_role;

-- Kvittot skrivs bara av zeus_leveranskvitto_registrera (flaggan zeus.kvitto_fn): en ny rad, merge_sha en gång och
-- ersatt_at. Inget tas bort.
create or replace function zeus_leveranskvitto_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett leveranskvitto tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.kvitto_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: leveranskvittot skrivs bara med zeus_leveranskvitto_registrera';
  end if;
  if tg_op = 'UPDATE'
     and ((to_jsonb(new) - 'merge_sha' - 'ersatt_at') <> (to_jsonb(old) - 'merge_sha' - 'ersatt_at')
          or (old.merge_sha is not null and new.merge_sha is distinct from old.merge_sha)
          or (old.ersatt_at is not null and new.ersatt_at is distinct from old.ersatt_at)) then
    raise exception 'zeus_spärr: ett kvitto ändras inte; bara mergens sha läggs till en gång';
  end if;
  return new;
end $$;
revoke all on function zeus_leveranskvitto_guard() from public, anon, authenticated, service_role;
drop trigger if exists zeus_leveranskvitto_guard on zeus_leveranskvitto;
create trigger zeus_leveranskvitto_guard before insert or update or delete on zeus_leveranskvitto
  for each row execute function zeus_leveranskvitto_guard();

-- Bara service_role (molnets verkställare, aldrig en GitHub-kommentar). Se huvudet för fälten. En ny head för samma
-- PR ersätter äldre kvitton som inte mergats; merge_sha fästs bara på kvittot för exakt den head som mergades.
create or replace function zeus_leveranskvitto_registrera(p jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  k zeus_leveranskvitto;
  v_repo text := btrim(coalesce(p ->> 'repo', ''));
  v_pr int := (p ->> 'pr_nummer')::int;
  v_head text := lower(coalesce(p ->> 'head_sha', ''));
  v_merge text := lower(nullif(p ->> 'merge_sha', ''));
  v_atgard text := coalesce(p ->> 'atgard', 'merge');
  v_id bigint;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara verkställaren registrerar ett leveranskvitto';
  end if;
  if v_head !~ '^[0-9a-f]{40}$' or (v_merge is not null and v_merge !~ '^[0-9a-f]{40}$') then
    raise exception 'zeus_spärr: head_sha och merge_sha är fullständiga sha (40 hexadecimala tecken)';
  end if;
  if v_pr is null or v_pr <= 0 or v_repo = '' then
    raise exception 'zeus_spärr: repo och pr_nummer krävs';
  end if;
  if v_repo <> 'Carneteg/Project-Zeus' then  -- granskningen av #593 (Qodos 3): kvitton gäller bara den här databasens repo
    raise exception 'zeus_spärr: kvittot gäller bara Carneteg/Project-Zeus, inte %', left(v_repo, 100);
  end if;
  perform set_config('zeus.kvitto_fn', '1', true);
  select * into k from zeus_leveranskvitto where repo = v_repo and pr_nummer = v_pr and head_sha = v_head for update;
  if k.id is not null then
    if v_merge is not null then
      if k.ersatt_at is not null then
        raise exception 'zeus_spärr: kvittot gäller en äldre head (%); en ny head kräver ett nytt kvitto', left(k.head_sha, 7);
      end if;
      if k.merge_sha is null then
        update zeus_leveranskvitto set merge_sha = v_merge where id = k.id;
      elsif k.merge_sha <> v_merge then
        raise exception 'zeus_spärr: kvittot har redan en annan merge (%)', left(k.merge_sha, 7);
      end if;
    end if;
    perform set_config('zeus.kvitto_fn', '', true);
    return k.id;
  end if;
  if coalesce(p ->> 'byggare_leverantor', '') = coalesce(p ->> 'granskare_leverantor', '') then
    raise exception 'zeus_spärr: byggare och granskare har samma leverantör; granskningen är inte oberoende';
  end if;
  if lower(coalesce(p ->> 'ci_sha', '')) <> v_head or lower(coalesce(p ->> 'granskning_sha', '')) <> v_head then
    raise exception 'zeus_spärr: CI och granskningen ska gälla exakt head %', left(v_head, 7);
  end if;
  if v_atgard <> 'merge' then  -- granskningen av #593 (P2-1): inget migrationskvitto; en migration kräver ägarens ja
    raise exception 'zeus_spärr: kvittot gäller bara merge; en migration i drift kräver ägarens ja (drift_migration)';
  end if;
  if not zeus_mandat_giltigt((p ->> 'mandat_id')::bigint, 'merge', null) then
    raise exception 'zeus_spärr: mandatet % gäller inte för %', coalesce(p ->> 'mandat_id', 'null'), v_atgard;
  end if;
  -- En ny head ersätter äldre kvitton för samma PR som inte har mergats.
  update zeus_leveranskvitto set ersatt_at = now()
   where repo = v_repo and pr_nummer = v_pr and head_sha <> v_head and merge_sha is null and ersatt_at is null;
  insert into zeus_leveranskvitto (repo, pr_nummer, head_sha, atgard, byggare_leverantor, byggare_modell,
                                   granskare_leverantor, granskare_modell, ci_slutsats, ci_sha, granskning_sha,
                                   granskning_url, policy_version, mandat_id, filer, c_lista, merge_sha)
  values (v_repo, v_pr, v_head, v_atgard, p ->> 'byggare_leverantor', p ->> 'byggare_modell',
          p ->> 'granskare_leverantor', p ->> 'granskare_modell', p ->> 'ci_slutsats', lower(p ->> 'ci_sha'),
          lower(p ->> 'granskning_sha'), p ->> 'granskning_url', p ->> 'policy_version', (p ->> 'mandat_id')::bigint,
          (select coalesce(array_agg(x), '{}') from jsonb_array_elements_text(coalesce(p -> 'filer', '[]')) x),
          (select coalesce(array_agg(x), '{}') from jsonb_array_elements_text(coalesce(p -> 'c_lista', '[]')) x),
          v_merge)
  returning id into v_id;
  perform set_config('zeus.kvitto_fn', '', true);
  return v_id;
end $$;
revoke all on function zeus_leveranskvitto_registrera(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_leveranskvitto_registrera(jsonb) to service_role;

-- Ett kvitto som gör en merge känd: samma repo, PR och mergens sha, grön CI, ingen fil i C-listan och ett mandat som
-- gäller för merge.
create or replace function zeus_leveranskvitto_for_merge(p_sha text, p_pr int)
returns bigint language sql stable set search_path = public as $$
  select k.id from zeus_leveranskvitto k
   where k.repo = 'Carneteg/Project-Zeus' and k.atgard = 'merge' and k.merge_sha = lower(p_sha) and k.pr_nummer = p_pr
     and k.ci_slutsats = 'gron' and cardinality(k.c_lista) = 0 and k.ersatt_at is null
     and zeus_mandat_giltigt(k.mandat_id, 'merge')
   order by k.id desc limit 1
$$;
revoke all on function zeus_leveranskvitto_for_merge(text, int) from public, anon, authenticated, service_role;

-- ================================================================ 9. vakterna

alter table zeus_merge_rapport add column if not exists kvitto_id bigint references zeus_leveranskvitto(id) on delete set null;
alter table zeus_merge_rapport add column if not exists arende_id uuid references zeus_arende(id) on delete set null;
alter table zeus_ddl_logg add column if not exists arende_id uuid references zeus_arende(id) on delete set null;
alter table zeus_ddl_logg add column if not exists agarens_ja uuid references zeus_agarbeslut(id) on delete set null;
-- Rättigheterna från 217 gäller också de nya kolumnerna: bara select för authenticated (ägaren via RLS) och service_role.
revoke all on zeus_merge_rapport from public, anon, authenticated, service_role;
grant select on zeus_merge_rapport to authenticated, service_role;
revoke all on zeus_ddl_logg from public, anon, authenticated, service_role;
grant select on zeus_ddl_logg to authenticated, service_role;

-- zeus_merge_vakt (246), kopierad i sin helhet. Ändringarna är märkta 253:
-- - en merge vars mergade sha har ett leveranskvitto (zeus_leveranskvitto_for_merge: samma PR, grön CI på kvittots
--   head, granskare från en annan leverantör, ingen fil i C-listan, giltigt mandat för merge) loggas i
--   zeus_sjalvandring (vad 'merge', nyckel 'merge:pr:N'), utan fråga och utan ärende;
-- - via verkställaren (merge_pr verkstalld, ägarens merge av en C-listad PR) och 246:s BK-A-rapport är som förut;
-- - allt annat ger ett incidentärende (signatur merge:pr:N eller merge:push:<sha>), aldrig en fråga i beslutskön.
create or replace function zeus_merge_vakt()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_merge_rapport;
  v_via boolean;
  v_fraga uuid;
  v_sjalv bigint;  -- 246
  v_kvitto bigint;  -- 253
  v_arende uuid;  -- 253
  v_c_lista boolean;  -- 253
  v_motsagd boolean;  -- 253
  n_prov int := 0;
  n_fragor int := 0;
  n_auto int := 0;  -- 246
  n_kvitto int := 0;  -- 253
  n_arenden int := 0;  -- 253
begin
  for r in select * from zeus_merge_rapport
            where kontrollerad_at is null and rapporterad_at < now() - interval '5 minutes'
            order by id for update skip locked loop
    v_fraga := null;
    v_sjalv := null;  -- 246
    v_kvitto := null;  -- 253
    v_arende := null;  -- 253
    v_via := r.pr_nummer is not null
             and exists (select 1 from zeus_agarbeslut a
                          where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'verkstalld');
    v_motsagd := false;  -- 253
    -- 253: en merge med leveranskvitto för exakt den mergade sha:n loggas, ingen fråga och inget ärende.
    if not v_via and r.pr_nummer is not null then
      v_kvitto := zeus_leveranskvitto_for_merge(r.sha, r.pr_nummer);
    end if;
    -- 253: kvittot godtas bara om 246:s egen bedömning från GitHub (auto_bevis) inte motsäger det: finns bedömningen
    -- ska dess C-lista vara tom och dess head, när den är satt, vara kvittots head (granskningen av #593, Qodos 5).
    if v_kvitto is not null and r.auto_bevis is not null then
      select r.auto_bevis -> 'c_lista' is distinct from '[]'::jsonb
             or (r.auto_bevis ->> 'head_sha' is not null and lower(r.auto_bevis ->> 'head_sha') <> k.head_sha)
        into v_motsagd
        from zeus_leveranskvitto k where k.id = v_kvitto;
      if v_motsagd then
        v_kvitto := null;
      end if;
    end if;
    if v_kvitto is not null then
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      select 'merge', null, 'merge:pr:' || r.pr_nummer, k.head_sha, r.sha,
             left('Merge inom mandat (253): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') från head '
                  || left(k.head_sha, 7) || ', byggd av ' || k.byggare_leverantor || ' och granskad av '
                  || k.granskare_leverantor || ', grön CI på samma head, ingen fil i C-listan, mandat ' || k.mandat_id
                  || '. Leveranskvitto ' || k.id || '. Ångras med en revert-PR.', 2000),
             jsonb_build_object('merge_rapport', r.id, 'kvitto', k.id, 'mandat', k.mandat_id, 'policy', k.policy_version,
                                'kvitto_head', k.head_sha, 'kvitto_c_lista', to_jsonb(k.c_lista),
                                'github_bevis', r.auto_bevis)
        from zeus_leveranskvitto k where k.id = v_kvitto
      returning id into v_sjalv;
      n_kvitto := n_kvitto + 1;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv, kvitto_id = v_kvitto
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- 246: en BK-A-merge (docs/zeus/AUTONOMI.md) som mergevakten rapporterade med full bevisning ger ingen fråga;
    -- den loggas i zeus_sjalvandring. Ångras med en revert-PR.
    if not v_via and r.pr_nummer is not null and r.auto_godkand is true
       and not v_motsagd then  -- 253: ett motsagt kvitto blir ett ärende, också med 246:s bedömning
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('merge', null, 'merge:pr:' || r.pr_nummer, null, r.sha,
              left('BK-A-merge (246): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
                   || coalesce(r.merged_by, 'okänd') || ' som squash av head '
                   || left(coalesce(r.auto_bevis ->> 'head_sha', ''), 7) || ', med grön CI och ACK från '
                   || coalesce(r.auto_bevis ->> 'ack_av', 'okänd') || ' på samma head och ingen fil i C-listan. '
                   || 'Ingen fråga ställdes. Ångras med en revert-PR.', 2000),
              coalesce(r.auto_bevis, '{}'::jsonb) || jsonb_build_object('merge_rapport', r.id))
      returning id into v_sjalv;
      n_auto := n_auto + 1;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- Verkställaren har mergat men inte hunnit skriva verkstalld: vänta, högst 30 minuter.
    if not v_via and r.pr_nummer is not null and r.rapporterad_at > now() - interval '30 minutes'
       and exists (select 1 from zeus_agarbeslut a
                    where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'ja') then
      continue;
    end if;
    if not v_via then
      -- 253: ett incidentärende i stället för zeus_larm_fraga.
      v_c_lista := exists (select 1 from zeus_leveranskvitto k where k.merge_sha = r.sha and cardinality(k.c_lista) > 0)
                   or jsonb_typeof(r.auto_bevis -> 'c_lista') = 'array' and jsonb_array_length(r.auto_bevis -> 'c_lista') > 0;
      if r.pr_nummer is not null then
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || r.pr_nummer,
          'rubrik', 'Merge utan leveranskvitto: PR #' || r.pr_nummer,
          'beskrivning', 'PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
            || coalesce(r.merged_by, 'okänd')
            || case when v_c_lista then ' med en fil i C-listan, utan ägarens verkställda ja i beslutskön.'
                    else ' utan ett leveranskvitto för den mergade sha:n och utan ett verkställt ja i beslutskön.' end
            || case when v_motsagd then ' Kvittot motsägs av mergevaktens bedömning från GitHub (C-listan eller head).'
                    else '' end,
          'ansvarig', 'claude', 'pr_nummer', r.pr_nummer, 'head_sha', r.sha,
          'nasta_atgard', 'Utred diffen, påverkan och mandatet. Saknas underlag: återställ med en revert-PR. '
                          || 'Ägaren frågas bara om ändringen kräver ett nytt mandat.',
          'underlag', jsonb_build_object('merge_rapport', r.id, 'merged_by', r.merged_by, 'c_lista', v_c_lista,
                                         'kvitto_motsagt', v_motsagd, 'github_bevis', r.auto_bevis)));
      else
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:push:' || r.sha,
          'rubrik', 'Push till main utan PR: ' || left(r.sha, 7),
          'beskrivning', 'Main ändrades (' || left(r.sha, 7) || ') av en push som inte hör till någon PR.',
          'ansvarig', 'claude', 'head_sha', r.sha,
          'nasta_atgard', 'Utred pushen och återställ den med en revert-PR om den saknar underlag.',
          'underlag', jsonb_build_object('merge_rapport', r.id, 'merged_by', r.merged_by)));
      end if;
      n_arenden := n_arenden + 1;
    end if;
    update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = v_via, fraga_id = v_fraga,
                                  arende_id = v_arende  -- 253
     where id = r.id;
    n_prov := n_prov + 1;
  end loop;
  return jsonb_build_object('provade', n_prov, 'fragor', n_fragor, 'bk_a', n_auto,  -- 246: bk_a
                            'kvitto', n_kvitto, 'arenden', n_arenden);  -- 253
end $$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

-- zeus_ddl_vakt (217), kopierad i sin helhet. Ändringarna är märkta 253: en körning vars markör namnger en migration
-- med ägarens ja godtas från vilket program som helst, också SQL-editorn; allt annat blir ett incidentärende (ett per
-- migration, annars ett per databassession), aldrig en fråga. Ägarens ja är svar = 'ja' på en fråga drift_migration
-- för migrationen, besvarad de senaste 24 timmarna, och frågan har status ja nu: ett ja som blivit verkstalld,
-- inaktuell eller misslyckad godtas inte (granskningen av #593, P2-2; ett ja gäller en körning). Markören:
-- set_config('zeus.drift_ja', 'NNN <var underlaget finns>', true) överst i migrationstexten.
create or replace function zeus_ddl_vakt()
returns event_trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_session text := session_user;
  v_app text;
  v_marke text;
  v_objekt text[];
  v_alla int;
  v_utanfor boolean;
  v_fraga uuid;
  v_bunt text;
  v_nr text;  -- 253
  v_ja uuid;  -- 253
  v_arende uuid;  -- 253
  v_signatur text;  -- 253
begin
  begin
    if v_session like 'supabase\_%' or v_session in ('supabase', 'authenticator', 'pgbouncer') then
      return;
    end if;
    v_app := coalesce(current_setting('application_name', true), '');
    select coalesce(array_agg(c.object_identity order by c.object_identity)
                      filter (where c.object_identity is not null
                                and coalesce(c.schema_name, '') not like 'pg\_temp%'
                                and not c.in_extension
                                and c.object_identity not like 'public.zeus\_ddl\_logg%'
                                and c.object_identity not like '% on public.zeus\_ddl\_logg'), '{}'),
           count(*)
      into v_objekt, v_alla
      from pg_event_trigger_ddl_commands() c;
    -- Allt i kommandot var tillfälligt, i ett tillägg eller själva loggen.
    if v_alla > 0 and cardinality(v_objekt) = 0 then
      return;
    end if;
    v_marke := left(nullif(current_setting('zeus.drift_ja', true), ''), 200);
    -- 253: ägarens ja för migrationen i markören, oberoende av program.
    v_nr := substring(coalesce(v_marke, '') from '^([0-9]{3})(?: |$)');
    if v_nr is not null then
      select a.id into v_ja from zeus_agarbeslut a
       where a.typ = 'drift_migration' and a.migration = v_nr and a.svar = 'ja' and a.status = 'ja'
         and a.besvarad_at > now() - interval '24 hours'
       order by a.besvarad_at desc limit 1;
    end if;
    v_utanfor := v_ja is null;  -- 253: inte längre application_name 'mgmt-api'
    if v_utanfor then
      -- 253: ett incidentärende, inte en fråga. Ett per migration i markören, annars ett per databassession.
      v_bunt := 'ddl_vakt:' || pg_backend_pid();
      v_signatur := coalesce('ddl:migration:' || v_nr,
                             'ddl:session:' || pg_backend_pid() || ':'
                             || coalesce((select extract(epoch from a.backend_start)::bigint::text from pg_stat_activity a
                                           where a.pid = pg_backend_pid()), '0'));
      v_arende := zeus_arende_oppna(jsonb_build_object(
        'klass', 'incident', 'kalla', 'ddl_vakt', 'signatur', v_signatur,
        'rubrik', coalesce('Migration ' || v_nr || ' kördes utan ägarens ja', 'Schemaändring utanför driftflödet'),
        'beskrivning', 'Databasen ändrades (' || tg_tag || coalesce(' ' || left(array_to_string(v_objekt, ', '), 200), '')
            || ') av ' || v_session || ' från ' || coalesce(nullif(v_app, ''), 'okänt program')
            || case when v_nr is not null then ' med markören för ' || v_nr || ' men utan ägarens gällande ja'
                                               || ' (drift_migration, status ja, senaste 24 timmarna)'
                    else ' utan driftflödets markör' end
            || '. Alla ändringar i sessionen står i zeus_ddl_logg.',
        'ansvarig', 'claude', 'migration', v_nr,
        'nasta_atgard', 'Jämför ändringen med migrationerna på main och mandatet; föreslå återställning om den saknar '
                        || 'underlag. Ägaren frågas bara om ändringen kräver ett nytt mandat.',
        'underlag', jsonb_build_object('app', v_app, 'session', v_session, 'marke', v_marke, 'pid', pg_backend_pid(),
                                       'kommando', tg_tag, 'objekt', to_jsonb(v_objekt))));
    end if;
    insert into zeus_ddl_logg (roll, session_roll, app, kommando, objekt, utanfor_flodet, drift_marke, fraga_id,
                               arende_id, agarens_ja)  -- 253
    values (current_user, v_session, v_app, tg_tag, v_objekt, v_utanfor, v_marke, v_fraga,
            v_arende, v_ja);  -- 253
  exception when others then
    begin
      raise warning 'zeus_ddl_vakt: larmet kunde inte skrivas (%)', sqlstate;
    exception when others then
      null;
    end;
  end;
end $$;
revoke all on function zeus_ddl_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 10. självtesten för larmen

-- zeus_selftest_larm_217 (217), kopierad i sin helhet. Ändringarna (märkta 253) är att larmen ger incidentärenden
-- och inga frågor, att mgmt-api med markören kräver underlag, och provet med ägarens ja.
create or replace function zeus_selftest_larm_217()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  b uuid;
  msg text;
  n0 int;
  r1 bigint;
  l zeus_ddl_logg;
  m zeus_merge_rapport;
  e zeus_arende;  -- 253
  i int;  -- 253
  sha_a text := repeat('a', 39) || '1';
  sha_b text := repeat('b', 39) || '2';
  sha_c text := repeat('c', 39) || '3';
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = coalesce(besvarad_at, now())
     where fragat_av in ('ddl_vakt', 'merge_vakt') and status = 'vantar';

    -- 0. Händelsetriggern finns och är på; mergevakten ligger i pg_cron där pg_cron finns.
    test := 'händelsetriggern zeus_ddl_vakt är på och mergevakten ligger i pg_cron';
    ok := exists (select 1 from pg_event_trigger where evtname = 'zeus_ddl_vakt' and evtevent = 'ddl_command_end'
                    and evtenabled <> 'D' and evtfoid = 'zeus_ddl_vakt()'::regprocedure);
    if ok and to_regclass('cron.job') is not null then
      execute $q$select exists (select 1 from cron.job where jobname = 'zeus-merge-vakt' and schedule = '*/10 * * * *')$q$ into ok;
    end if;
    detalj := case when to_regclass('cron.job') is null then 'pg_cron saknas här; schemat provas i drift' end;
    return next;

    -- 1. SQL-editorn: loggas utanför flödet och ger exakt en fråga, också vid en andra ändring.
    msg := null;
    if session_user like 'supabase\_%' then
      msg := 'självtestet körs som ' || session_user || ', som larmet inte loggar';
    end if;
    perform set_config('application_name', 'supabase/dashboard-query-editor', true);
    perform set_config('zeus.drift_ja', '', true);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt');
    execute 'create table zeus_prov217_larm (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_larm' = any (objekt) order by id desc limit 1;
    if l.id is null then
      msg := coalesce(msg || '; ', '') || 'ändringen loggades inte';
    elsif not l.utanfor_flodet or l.arende_id is null or l.fraga_id is not null or l.kommando <> 'CREATE TABLE'  -- 253
          or l.app <> 'supabase/dashboard-query-editor' or l.session_roll <> session_user then
      msg := coalesce(msg || '; ', '') || 'fel loggrad: ' || row_to_json(l)::text;
    end if;
    i := (select antal from zeus_arende where id = l.arende_id);  -- 253
    execute 'alter table zeus_prov217_larm add column x int';
    -- 253: ett incidentärende, ingen fråga; andra ändringen i sessionen uppdaterar samma ärende.
    if (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') - n0);
    end if;
    if (select count(*) from zeus_ddl_logg where kommando = 'ALTER TABLE' and arende_id = l.arende_id
          and 'public.zeus_prov217_larm' = any (objekt)) <> 1 then
      msg := coalesce(msg || '; ', '') || 'andra ändringen fick inte samma ärende';
    end if;
    select * into e from zeus_arende where id = l.arende_id;
    if e.id is null or e.klass <> 'incident' or e.kalla <> 'ddl_vakt' or e.status <> 'oppen' or e.antal <> i + 1
       or e.rubrik <> 'Schemaändring utanför driftflödet' or e.signatur not like 'ddl:session:%' then
      msg := coalesce(msg || '; ', '') || 'ärendet har fel form: ' || coalesce(row_to_json(e)::text, 'saknas');
    end if;
    test := 'SQL-editorn utan underlag: loggas utanför flödet, ett incidentärende (253), andra ändringen uppdaterar samma ärende';
    ok := msg is null; detalj := msg; return next;

    -- 2. 253: mgmt-api med markören men utan kvitto eller ägarens ja: ett incidentärende per migration, ingen fråga.
    --    Med ägarens ja på frågan drift_migration för migrationen godtas körningen.
    msg := null;
    perform set_config('application_name', 'mgmt-api', true);
    perform set_config('zeus.drift_ja', '217 prov', true);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt');
    i := coalesce((select antal from zeus_arende where kalla = 'ddl_vakt' and signatur = 'ddl:migration:217'
                     and status in ('oppen', 'pagar')), 0);
    execute 'create table zeus_prov217_drift (id int)';
    execute 'create table zeus_prov217_drift2 (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_drift' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.arende_id is null or l.fraga_id is not null
       or l.drift_marke is distinct from '217 prov' then
      msg := 'fel loggrad: ' || coalesce(row_to_json(l)::text, 'ingen');
    end if;
    if (select count(*) from zeus_arende where kalla = 'ddl_vakt' and signatur = 'ddl:migration:217' and status = 'oppen'
          and antal = i + 2 and migration = '217') <> 1 then
      msg := coalesce(msg || '; ', '') || 'inte ett ärende för migrationen med två ändringar';
    end if;
    if (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'driftflödet gav en fråga';
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('drift_migration', 'Prov 217 drift', 'Självtest: ägarens ja till en migration i drift.',
                               'Migrationen körs.', 'Migrationen körs inte.', null, '217');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    execute 'create table zeus_prov217_drift3 (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_drift3' = any (objekt) order by id desc limit 1;
    if l.id is null or l.utanfor_flodet or l.arende_id is not null or l.agarens_ja is distinct from b then
      msg := coalesce(msg || '; ', '') || 'ägarens ja godtogs inte: ' || coalesce(row_to_json(l)::text, 'ingen');
    end if;
    perform set_config('zeus.drift_ja', '', true);
    test := 'mgmt-api med markören: utan underlag ett ärende per migration (253), med ägarens ja godtas körningen';
    ok := msg is null; detalj := msg; return next;

    -- 2b. mgmt-api utan markör (som 216 den 2026-11-03): utanför flödet; samma session som fall 1 uppdaterar dess
    --     ärende (253), ingen fråga.
    msg := null;
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt');
    execute 'create table zeus_prov217_utan_marke (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov217_utan_marke' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.arende_id is null or l.drift_marke is not null then
      msg := 'fel loggrad: ' || coalesce(row_to_json(l)::text, 'ingen');
    elsif (select count(*) from zeus_agarbeslut where fragat_av = 'ddl_vakt') <> n0
          or l.arende_id is distinct from e.id
          or not exists (select 1 from zeus_arende where id = l.arende_id and antal = e.antal + 1 and beskrivning like '%utan driftflödets markör%') then
      msg := 'mgmt-api utan markör gav en fråga eller fel ärende';
    end if;
    test := 'mgmt-api utan markören: loggas utanför flödet och uppdaterar sessionens ärende (253)';
    ok := msg is null; detalj := msg; return next;

    -- 3. Tillfälliga objekt och loggen själv loggas inte.
    msg := null;
    perform set_config('application_name', 'supabase/dashboard-query-editor', true);
    n0 := (select count(*) from zeus_ddl_logg);
    execute 'create temp table zeus_prov217_tillfallig (id int)';
    execute 'comment on table zeus_ddl_logg is ''prov 217''';
    if (select count(*) from zeus_ddl_logg) <> n0 then
      msg := 'en tillfällig tabell eller loggen själv loggades';
    end if;
    test := 'tillfälliga objekt och zeus_ddl_logg loggas inte';
    ok := msg is null; detalj := msg; return next;
    perform set_config('application_name', '', true);

    -- 4. Merge via verkställaren: ingen fråga. Samma sha igen ändrar inget.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('merge_pr', 'Prov 217', 'Självtest: en merge som verkställaren gjorde.',
                               'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999217);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_agarbeslut_verkstall(b, 'verkstalld', 'Prov 217: mergad av verkställaren.');
    r1 := zeus_merge_rapportera(sha_a, 999217, 'github-actions[bot]');
    if zeus_merge_rapportera(upper(sha_a), 999217, 'någon annan') <> r1
       or (select count(*) from zeus_merge_rapport where sha = sha_a) <> 1
       or (select merged_by from zeus_merge_rapport where id = r1) <> 'github-actions[bot]' then
      msg := 'samma sha två gånger gav en ny eller ändrad rad';
    end if;
    perform set_config('request.jwt.claims', '', true);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    if (select kontrollerad_at from zeus_merge_rapport where id = r1) is not null then
      msg := coalesce(msg || '; ', '') || 'en färsk rapport prövades före 5 minuter';
    end if;
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    if m.kontrollerad_at is null or m.via_verkstallare is not true or m.fraga_id is not null
       or (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'merge via verkställaren gav fråga eller prövades inte: ' || row_to_json(m)::text;
    end if;
    test := 'merge via verkställaren (merge_pr verkstalld): ingen fråga, samma sha igen ändrar inget';
    ok := msg is null; detalj := msg; return next;

    -- 5. Merge utan verkställaren (frågan om PR:en var obesvarad) och push utan PR: en fråga var efter
    --    5 minuter, inte två.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_agarbeslut_skapa('merge_pr', 'Prov 217 obesvarad', 'Självtest: en merge förbi en obesvarad fråga.',
                                  'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999218);
    perform zeus_merge_rapportera(sha_b, 999218, 'Carneteg');
    perform zeus_merge_rapportera(sha_c, null, null);
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where sha in (sha_b, sha_c);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    perform zeus_merge_vakt();
    -- 253: ett incidentärende var, ingen fråga.
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') - n0) || ', inte 0';
    end if;
    select * into m from zeus_merge_rapport where sha = sha_b;
    if m.via_verkstallare is not false or m.fraga_id is not null or not exists (
         select 1 from zeus_arende where id = m.arende_id and status = 'oppen' and klass = 'incident' and kalla = 'merge_vakt'
            and rubrik = 'Merge utan leveranskvitto: PR #999218' and pr_nummer = 999218 and signatur = 'merge:pr:999218') then
      msg := coalesce(msg || '; ', '') || 'fel för PR:en: ' || row_to_json(m)::text;
    end if;
    select * into m from zeus_merge_rapport where sha = sha_c;
    if m.via_verkstallare is not false or m.fraga_id is not null or not exists (
         select 1 from zeus_arende where id = m.arende_id and rubrik like 'Push till main utan PR%' and signatur = 'merge:push:' || sha_c) then
      msg := coalesce(msg || '; ', '') || 'fel för pushen utan PR: ' || row_to_json(m)::text;
    end if;
    test := 'merge utan verkställaren och push utan PR: ett incidentärende var (253), ingen fråga';
    ok := msg is null; detalj := msg; return next;

    -- 6. Bara service_role rapporterar.
    msg := null;
    foreach detalj in array array[owner_claims, '{"role":"anon"}', ''] loop
      perform set_config('request.jwt.claims', detalj, true);
      begin
        perform zeus_merge_rapportera(repeat('d', 40), 1, 'x');
        msg := coalesce(msg || '; ', '') || 'godtogs med ' || coalesce(nullif(detalj, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara mergevakten rapporterar%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_table_privilege('authenticated', 'zeus_ddl_logg', 'insert')
       or has_table_privilege('service_role', 'zeus_ddl_logg', 'insert')
       or has_table_privilege('service_role', 'zeus_merge_rapport', 'insert') then
      msg := coalesce(msg || '; ', '') || 'en app-roll har rätt att skriva';
    end if;
    test := 'bara service_role rapporterar en merge; ingen app-roll skriver loggarna';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_larm_217() from public, anon, authenticated;
grant execute on function zeus_selftest_larm_217() to service_role;

-- zeus_selftest_merge_auto_246 (246), kopierad i sin helhet. Ändringen (märkt 253) är fall 2 och 3: en merge utan
-- giltig bedömning och utan kvitto ger ett incidentärende, ingen fråga.
create or replace function zeus_selftest_merge_auto_246()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  msg text;
  n0 int;
  r1 bigint;
  m zeus_merge_rapport;
  s zeus_sjalvandring;
  sha_a text := repeat('a', 39) || '6';
  sha_b text := repeat('b', 39) || '6';
  sha_c text := repeat('c', 39) || '6';
  sha_d text := repeat('d', 39) || '6';
  head text := repeat('e', 39) || '6';
  bevis jsonb;
  fel jsonb;
  k text;
  i int;
  shas text[] := '{}';
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = coalesce(besvarad_at, now())
     where fragat_av = 'merge_vakt' and status = 'vantar';
    -- Rapporter som väntar i drift prövas inte av självtestet (allt rullas tillbaka ändå).
    update zeus_merge_rapport set kontrollerad_at = now() where kontrollerad_at is null;

    -- 0. Objekten: kolumnerna, den nya rapportfunktionen, 'merge' i självändringen, 217:s cron-jobb oförändrat.
    msg := null;
    if (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'zeus_merge_rapport'
          and column_name in ('auto_godkand', 'auto_bevis', 'sjalvandring_id')) <> 3 then
      msg := 'kolumnerna saknas';
    end if;
    if to_regprocedure('zeus_merge_rapportera(text,int,text,jsonb)') is null
       or to_regprocedure('zeus_merge_rapportera(text,int,text)') is null then
      msg := coalesce(msg || '; ', '') || 'en av rapportfunktionerna saknas';
    end if;
    if not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                     and pg_get_constraintdef(oid) like '%''merge''%' and pg_get_constraintdef(oid) like '%''fas''%'
                     and pg_get_constraintdef(oid) like '%''budget''%' and pg_get_constraintdef(oid) like '%''autonomi''%') then
      msg := coalesce(msg || '; ', '') || 'zeus_sjalvandring_vad_check saknar merge eller ett tidigare värde';
    end if;
    if to_regclass('cron.job') is not null then
      execute $q$select exists (select 1 from cron.job where jobname = 'zeus-merge-vakt' and schedule = '*/10 * * * *')$q$ into ok;
      if not ok then msg := coalesce(msg || '; ', '') || 'cron-jobbet zeus-merge-vakt saknas'; end if;
    end if;
    test := 'kolumnerna, zeus_merge_rapportera med p_auto, självändringen merge och cron-jobbet finns';
    ok := msg is null; detalj := msg; return next;

    -- 1. BK-A-merge med full bevisning: ingen fråga, en rad i zeus_sjalvandring.
    msg := null;
    bevis := jsonb_build_object('version', 1, 'auto', true, 'pr', 999246, 'sha', sha_a, 'head_sha', head,
                                'squash', true, 'ci', 'gron', 'ci_antal', 4, 'c_lista', '[]'::jsonb, 'ack_sha', head,
                                'ack_av', 'granskare', 'ack_url', 'https://github.com/x', 'skal', '[]'::jsonb);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_a, 999246, 'Carneteg', bevis);
    perform set_config('request.jwt.claims', '', true);
    select * into m from zeus_merge_rapport where id = r1;
    if m.auto_godkand is not true or m.auto_bevis is distinct from bevis then
      msg := 'rapporten fick inte auto_godkand: ' || row_to_json(m)::text;
    end if;
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    select * into s from zeus_sjalvandring where id = m.sjalvandring_id;
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'BK-A-mergen gav en fråga';
    end if;
    if m.kontrollerad_at is null or m.fraga_id is not null or m.via_verkstallare is not false or s.id is null
       or s.vad <> 'merge' or s.nyckel <> 'merge:pr:999246' or s.till <> sha_a or s.fran is not null
       or (s.bevis ->> 'merge_rapport')::bigint <> r1 or s.bevis ->> 'ack_av' <> 'granskare'
       or s.motivering not like 'BK-A-merge (246): PR #999246%'
       or (select count(*) from zeus_sjalvandring where nyckel = 'merge:pr:999246') <> 1 then
      msg := coalesce(msg || '; ', '') || 'fel logg: ' || row_to_json(m)::text || ' ' || coalesce(row_to_json(s)::text, 'ingen självändring');
    end if;
    test := 'BK-A-merge (auto, full bevisning): ingen fråga, en rad i zeus_sjalvandring, en gång';
    ok := msg is null; detalj := msg; return next;

    -- 2. Rapport utan bedömning (217:s tre argument): ett incidentärende (253), ingen fråga.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_b, 999247, 'Carneteg');
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    if m.auto_godkand is not null or m.sjalvandring_id is not null or m.via_verkstallare is not false
       or (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0  -- 253
       or m.fraga_id is not null
       or not exists (select 1 from zeus_arende where id = m.arende_id and status = 'oppen' and klass = 'incident'
                        and rubrik = 'Merge utan leveranskvitto: PR #999247') then
      msg := 'fel för rapporten utan bedömning: ' || row_to_json(m)::text;
    end if;
    test := 'rapport utan bedömning (tre argument): ett incidentärende "Merge utan leveranskvitto" (253), ingen fråga';
    ok := msg is null; detalj := msg; return next;

    -- 3. Bedömning som inte håller (varje villkor för sig, och auto false): auto_godkand false och ett ärende (253).
    msg := null;
    i := 0;
    foreach k in array array['auto', 'pr', 'sha', 'head_sha', 'ack_sha', 'squash', 'ci', 'c_lista', 'skal', 'form'] loop
      i := i + 1;
      shas := shas || lpad(i::text, 40, '9');
      fel := bevis || jsonb_build_object('pr', 999300 + i, 'sha', shas[i]);
      fel := case k
        when 'auto' then fel || jsonb_build_object('auto', false)
        when 'pr' then fel || jsonb_build_object('pr', 1)
        when 'sha' then fel || jsonb_build_object('sha', sha_a)
        when 'head_sha' then fel - 'head_sha'
        when 'ack_sha' then fel || jsonb_build_object('ack_sha', repeat('f', 40))
        when 'squash' then fel || jsonb_build_object('squash', false)
        when 'ci' then fel || jsonb_build_object('ci', 'vantar')
        when 'c_lista' then fel || jsonb_build_object('c_lista', jsonb_build_array('.github/workflows/x.yml: C-listan'))
        when 'skal' then fel || jsonb_build_object('skal', jsonb_build_array('CI på head är rod'))
        else '[true]'::jsonb end;
      perform set_config('request.jwt.claims', agent_claims, true);
      r1 := zeus_merge_rapportera(shas[i], 999300 + i, 'Carneteg', fel);
      perform set_config('request.jwt.claims', '', true);
      if (select auto_godkand from zeus_merge_rapport where id = r1) is not false then
        msg := coalesce(msg || '; ', '') || k || ' gav auto_godkand';
      end if;
    end loop;
    -- Push utan PR med en bedömning som säger auto: ändå frågan.
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_merge_rapportera(sha_c, null, null, bevis || jsonb_build_object('sha', sha_c));
    perform set_config('request.jwt.claims', '', true);
    if (select auto_godkand from zeus_merge_rapport where sha = sha_c) is not false then
      msg := coalesce(msg || '; ', '') || 'pushen utan PR gav auto_godkand';
    end if;
    -- Mergevakten själv: en push utan PR ger frågan även om raden skulle säga auto.
    update zeus_merge_rapport set auto_godkand = true where sha = sha_c;
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes'
     where sha = sha_c or sha = any (shas);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    -- 253: inga frågor; ett incidentärende per rapport.
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') - n0) || ', inte 0';
    end if;
    if exists (select 1 from zeus_merge_rapport where (sha = sha_c or sha = any (shas))
                 and (arende_id is null or fraga_id is not null or sjalvandring_id is not null)) then
      msg := coalesce(msg || '; ', '') || 'en rapport som inte höll fick inget ärende eller loggades som BK-A';
    end if;
    if (select count(distinct arende_id) from zeus_merge_rapport where sha = sha_c or sha = any (shas)) <> 11 then
      msg := coalesce(msg || '; ', '') || 'inte ett ärende per rapport';
    end if;
    if not exists (select 1 from zeus_arende a join zeus_merge_rapport x on x.arende_id = a.id
                    where x.sha = sha_c and a.rubrik like 'Push till main utan PR%') then
      msg := coalesce(msg || '; ', '') || 'pushen utan PR fick fel ärende';
    end if;
    test := 'bedömning som inte håller (auto, pr, sha, head, ACK, squash, CI, C-lista, skäl, form) och push utan PR: ett ärende (253)';
    ok := msg is null; detalj := msg; return next;

    -- 4. Samma sha igen ändrar inget: en rapport utan auto blir inte BK-A av en senare rapport.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_d, 999248, 'Carneteg');
    -- Anropet i en egen sats: en fråga i samma sats ser inte vad funktionen skrev.
    n0 := zeus_merge_rapportera(upper(sha_d), 999248, 'Carneteg', bevis || jsonb_build_object('pr', 999248, 'sha', sha_d));
    if n0 <> r1
       or (select auto_godkand from zeus_merge_rapport where id = r1) is not null
       or (select count(*) from zeus_merge_rapport where sha = sha_d) <> 1 then
      msg := 'en andra rapport för samma sha ändrade raden';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'samma sha igen (med auto) ändrar inte den första rapporten';
    ok := msg is null; detalj := msg; return next;

    -- 5. Bara service_role sätter auto; anon och authenticated kör ingen av funktionerna; ingen app-roll skriver.
    msg := null;
    foreach detalj in array array[owner_claims, '{"role":"anon"}', '{"role":"authenticated"}', ''] loop
      perform set_config('request.jwt.claims', detalj, true);
      begin
        perform zeus_merge_rapportera(repeat('8', 40), 999249, 'x', bevis || jsonb_build_object('pr', 999249, 'sha', repeat('8', 40)));
        msg := coalesce(msg || '; ', '') || 'auto godtogs med ' || coalesce(nullif(detalj, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara mergevakten rapporterar%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or has_function_privilege('public', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_function_privilege('anon', 'zeus_merge_vakt()', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_vakt()', 'execute')
       or has_function_privilege('service_role', 'zeus_merge_vakt()', 'execute')
       or has_function_privilege('anon', 'zeus_selftest_merge_auto_246()', 'execute')
       or has_function_privilege('authenticated', 'zeus_selftest_merge_auto_246()', 'execute') then
      msg := coalesce(msg || '; ', '') || 'fel rätt att köra en funktion';
    end if;
    foreach k in array array['anon', 'authenticated', 'service_role'] loop
      if has_table_privilege(k, 'zeus_merge_rapport', 'insert') or has_table_privilege(k, 'zeus_merge_rapport', 'update')
         or has_table_privilege(k, 'zeus_merge_rapport', 'delete')
         or has_column_privilege(k, 'zeus_merge_rapport', 'auto_godkand', 'update')
         or has_column_privilege(k, 'zeus_merge_rapport', 'auto_godkand', 'insert') then
        msg := coalesce(msg || '; ', '') || k || ' kan skriva zeus_merge_rapport';
      end if;
    end loop;
    test := 'bara service_role sätter auto; anon och authenticated kör ingen funktion; ingen app-roll skriver rapporten';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_merge_auto_246() from public, anon, authenticated;
grant execute on function zeus_selftest_merge_auto_246() to service_role;

-- De äldre självtesterna som prövar att en producent ställer en teknisk fråga (192, 189, 185, 203, 245, 208, 197, 214
-- och 205) behålls oförändrade under namnet zeus_fore253_selftest_*, och zeus_selftest_* blir en omslutning som kör dem
-- med flaggan zeus.beslut_routning_prov. Producentens beslut att fråga prövas alltså som förut; vart frågan går (kön
-- eller ett ärende) prövas av zeus_selftest_beslutsrouting_253. Rättigheterna är desamma som förut.
do $omslut$
declare n text;
begin
  foreach n in array array['beslutsko_ekonomi', 'beslutsloop', 'byggorder', 'forbedomning', 'korningstak_245', 'projektregel', 'sjalvlakning', 'start_utan_schema', 'styrskydd'] loop
    if to_regprocedure('zeus_fore253_selftest_' || n || '()') is null then
      execute format('alter function %I() rename to %I', 'zeus_selftest_' || n, 'zeus_fore253_selftest_' || n);
    end if;
  end loop;
end $omslut$;

create or replace function zeus_selftest_beslutsko_ekonomi()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_beslutsko_ekonomi();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_beslutsko_ekonomi() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_beslutsko_ekonomi() to service_role;

create or replace function zeus_selftest_beslutsloop()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_beslutsloop();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_beslutsloop() from public, anon, authenticated, service_role;

create or replace function zeus_selftest_byggorder()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_byggorder();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_byggorder() from public, anon, authenticated, service_role;

create or replace function zeus_selftest_forbedomning()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_forbedomning();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_forbedomning() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_forbedomning() to service_role;

create or replace function zeus_selftest_korningstak_245()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_korningstak_245();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_korningstak_245() from public, anon, authenticated, service_role;

create or replace function zeus_selftest_projektregel()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_projektregel();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_projektregel() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_projektregel() to service_role;

create or replace function zeus_selftest_sjalvlakning()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_sjalvlakning();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_sjalvlakning() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_sjalvlakning() to service_role;

create or replace function zeus_selftest_start_utan_schema()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_start_utan_schema();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_start_utan_schema() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_start_utan_schema() to service_role;

create or replace function zeus_selftest_styrskydd()
returns table (test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
begin
  perform set_config('zeus.beslut_routning_prov', '1', true);
  return query select * from zeus_fore253_selftest_styrskydd();
  perform set_config('zeus.beslut_routning_prov', '', true);
end $$;
revoke all on function zeus_selftest_styrskydd() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_styrskydd() to service_role;

-- ================================================================ 12. självtestet för 253

-- Kör: select * from zeus_selftest_beslutsrouting_253();  Allt rullas tillbaka. tests/db/beslutsrouting_253.sql kör det
-- med mutationsprov.
create or replace function zeus_selftest_beslutsrouting_253()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  msg text;
  r jsonb; ide uuid; p uuid; p2 uuid; plan1 uuid; plan2 uuid; o1 uuid; t uuid; ini uuid; krav uuid;
  b uuid; b2 uuid; e zeus_arende; e2 zeus_arende; n0 int; n1 int; i int; k text;
  mandat bigint; kv bigint; kv2 bigint; r1 bigint; bs uuid; t2 uuid; q1 uuid; q2 uuid; q3 uuid;
  m zeus_merge_rapport; l zeus_ddl_logg;
  sha_head text := repeat('a', 39) || '3'; sha_head2 text := repeat('b', 39) || '3';
  sha_merge text := repeat('c', 39) || '3'; sha_merge2 text := repeat('d', 39) || '3'; sha_merge3 text := repeat('e', 39) || '3';
  sha_m4 text := repeat('1', 39) || '3'; sha_m5 text := repeat('2', 39) || '3';
  kvitto jsonb;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut.', 'klart_nar', jsonb_build_array('sidan svarar'),
                       'sokvagar', jsonb_build_array('src/a.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar svaret.', 'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/b.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.drift_ja', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel in ('bygge.modellval_auto', 'bygge.molnet');
    update zeus_installningar set varde = '2' where nyckel = 'zeus.stoppvakt_timmar';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    -- Rapporter som väntar i drift prövas inte av självtestet (allt rullas tillbaka ändå).
    update zeus_merge_rapport set kontrollerad_at = now() where kontrollerad_at is null;
    -- Ett projekt med mandat och en godkänd plan i två delar (som 230:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beslutsrouting självtest 253', jsonb_build_object(
      'problem', 'Ägaren får tekniska frågor i beslutskön.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/253')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 253: två delar.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    update board_projects set created_at = now() - interval '3 days' where id = p;
    update agent_tasks set created_at = now() - interval '3 days' where projekt_id = p or goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%';
    if o1 is null then
      raise exception 'provet fick ingen order för del 1';
    end if;
    mandat := zeus_mandat_aktivt('merge');

    -- 1. Objekten: tabellerna, triggern, reglerna, rutinmandatet och de nya värdena.
    msg := null;
    if to_regclass('zeus_mandat') is null or to_regclass('zeus_mandat_logg') is null or to_regclass('zeus_arende') is null
       or to_regclass('zeus_beslut_regel') is null or to_regclass('zeus_leveranskvitto') is null then
      msg := 'en tabell saknas';
    end if;
    if not exists (select 1 from pg_trigger where tgname = 'zeus_agarbeslut_routning' and tgrelid = 'zeus_agarbeslut'::regclass
                     and tgenabled = 'O') then
      msg := coalesce(msg || '; ', '') || 'routningstriggern är inte på';
    end if;
    if (select count(*) from zeus_beslut_regel where aktiv) < 40 then
      msg := coalesce(msg || '; ', '') || 'reglerna saknas';
    end if;
    if mandat is null or not exists (select 1 from zeus_mandat where id = mandat and aterkallad_at is null
          and atgarder @> array['merge', 'migration_icke_destruktiv', 'edge_deploy', 'omstart', 'modellbyte']
          and kostnadstak_nyckel = 'budget.manadstak_totalt_sek' and beslut_ref like 'docs/zeus/AUTONOMI.md BK-A%')
       or zeus_installning('budget.manadstak_totalt_sek') is null then
      msg := coalesce(msg || '; ', '') || 'rutinmandatet saknas eller har fel form';
    end if;
    if not exists (select 1 from pg_constraint where conname = 'zeus_agarbeslut_status_check'
                     and pg_get_constraintdef(oid) like '%omklassificerad%')
       or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                        and pg_get_constraintdef(oid) like '%''arende''%' and pg_get_constraintdef(oid) like '%''merge''%'
                        and pg_get_constraintdef(oid) like '%''fas''%') then
      msg := coalesce(msg || '; ', '') || 'status omklassificerad eller vad arende saknas';
    end if;
    if coalesce(current_setting('zeus.beslut_routning_prov', true), '') <> '' then
      msg := coalesce(msg || '; ', '') || 'flaggan zeus.beslut_routning_prov är satt utanför de äldre självtesterna';
    end if;
    test := '1. tabellerna, routningstriggern, reglerna, rutinmandatet (BK-A, totaltaket) och de nya värdena finns';
    ok := msg is null; detalj := msg; return next;

    -- 2. zeus_agarbeslut_skapa: en ägaråtgärd (drift_migration) går till kön; en teknisk fråga och en okänd blir
    --    ärenden (arbete), id:t är null och ärendet nås med zeus_beslut_senaste_arende().
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('drift_migration', 'Prov 253: kör migrationen i drift', 'Självtest 253: ägarens ja till drift.',
                               'Migrationen körs.', 'Migrationen körs inte.', null, '999');
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and status = 'vantar' and beslutsklass = 'agaratgard'
                                  and kategori = 'drift_agarens_ja') then
      msg := 'drift_migration gick inte till kön som ägaråtgärd';
    end if;
    n0 := (select count(*) from zeus_agarbeslut);
    b2 := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: cachen i växeln är kall', 'Självtest 253: ett tekniskt fel i en tjänst.',
                                'Claude värmer cachen.', 'Inget görs.', null, null, null, 'ny_producent');
    select * into e from zeus_arende where id = zeus_beslut_senaste_arende();
    if b2 is not null or (select count(*) from zeus_agarbeslut) <> n0 then
      msg := coalesce(msg || '; ', '') || 'den tekniska frågan lades i kön';
    end if;
    if e.id is null or e.klass <> 'arbete' or e.kalla <> 'ny_producent' or e.status <> 'oppen' or e.regel_id is not null
       or e.rubrik <> 'Prov 253: cachen i växeln är kall'
       or not exists (select 1 from zeus_sjalvandring s where s.vad = 'arende' and s.till = e.id::text) then
      msg := coalesce(msg || '; ', '') || 'fel ärende för en okänd klass: ' || coalesce(row_to_json(e)::text, 'saknas');
    end if;
    b2 := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: höj totaltaket', 'Självtest 253: projekten behöver mer än totaltaket.',
                                'Totaltaket höjs.', 'Inget ändras.');
    if b2 is null or (select beslutsklass from zeus_agarbeslut where id = b2) <> 'affar' or zeus_beslut_senaste_arende() is not null then
      msg := coalesce(msg || '; ', '') || 'ett affärsbeslut i fri text nådde inte kön';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '2. zeus_agarbeslut_skapa: ägaråtgärd och affärsbeslut till kön, teknisk och okänd klass blir ett ärende (arbete)';
    ok := msg is null; detalj := msg; return next;

    -- 3. zeus_agarbeslut_skapa_v2: en angiven affärskategori går till kön; utan kategori blir en teknisk fråga ett ärende.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', p,
      'rubrik', 'Prov 253: första sidan', 'forklaring', 'Självtest 253: första offentliga sidan för projektet.',
      'rekommendation', 'Ja – publicera', 'risk', 'Låg', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Sidan går ut.', 'vid_nej', 'Sidan väntar.', 'kategori', 'publicering'));
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and beslutsklass = 'affar' and kategori = 'publicering') then
      msg := 'kategorin publicering nådde inte kön';
    end if;
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', p,
      'rubrik', 'Prov 253: testsviten är långsam', 'forklaring', 'Självtest 253: sviten tar tio minuter.',
      'rekommendation', 'Dela sviten', 'risk', 'Låg', 'alternativ', jsonb_build_array('Dela', 'Vänta'),
      'vid_ja', 'Sviten delas.', 'vid_nej', 'Inget görs.'));
    if b is not null or not exists (select 1 from zeus_arende where id = zeus_beslut_senaste_arende() and klass = 'arbete'
                                      and project_id = p and kalla = 'claude') then
      msg := coalesce(msg || '; ', '') || 'den tekniska frågan utan kategori blev inte ett ärende';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '3. zeus_agarbeslut_skapa_v2: kategorin publicering till kön, teknisk fråga utan kategori blir ett ärende';
    ok := msg is null; detalj := msg; return next;

    -- 4. zeus_larm_fraga: ett larm blir ett incidentärende; samma larm igen uppdaterar ärendet (antal 2), ingen ny rad.
    msg := null;
    n0 := (select count(*) from zeus_agarbeslut);
    b := zeus_larm_fraga('merge_vakt', 'Prov 253: merge utanför flödet', 'Självtest 253: en merge förbi beslutskön.',
                         'merge_vakt:999253', null);
    select * into e from zeus_arende where id = zeus_beslut_senaste_arende();
    b2 := zeus_larm_fraga('merge_vakt', 'Prov 253: merge utanför flödet', 'Självtest 253: samma merge igen.',
                          'merge_vakt:999253', null);
    select * into e2 from zeus_arende where id = zeus_beslut_senaste_arende();
    if b is not null or b2 is not null or (select count(*) from zeus_agarbeslut) <> n0 then
      msg := 'larmet lades i kön';
    end if;
    if e.id is null or e.klass <> 'incident' or e.ansvarig <> 'claude' or e2.id is distinct from e.id or e2.antal <> 2
       or (select count(*) from zeus_arende where kalla = 'merge_vakt' and signatur = e.signatur) <> 1 then
      msg := coalesce(msg || '; ', '') || 'dubbletten gav ett nytt ärende eller fel antal: ' || coalesce(row_to_json(e2)::text, 'saknas');
    end if;
    test := '4. zeus_larm_fraga: ett incidentärende, och samma incident igen uppdaterar ärendet i stället för en ny rad';
    ok := msg is null; detalj := msg; return next;

    -- 5. zeus_stoppvakt: budgeten räcker inte (affär) ger en fråga; ett uppdrag i felkön ger också en fråga
    --    (ägaråtgärd, kategori aterupptagning; granskningen av #593, P1-2), för bara ägarens ja kör det igen
    --    (zeus_stoppvakt_svar), och ägarens ja kör det igen. Efter 252 finns ingen budgetspärr för delen: delen som
    --    står still är också en återupptagning, och ingen budgetfråga ställs. Kvar som affärsbeslut: ett projekt utan
    --    byggbudget i mandatet och takt-larmet. Förbedömningen, körningstaket och granskningens stopp går också till
    --    kön. Ett delprov visar moln-PR:ens läge (regel 33 teknisk): ett ärende i arende_id.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5000, uppdaterad_at = now() - interval '3 days', task_id = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[PROJEKT] Prov 253: ett uppdrag som fastnade', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into t;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'failed', i_felko = true, felko_at = now() - interval '1 hour', nasta_forsok_at = null,
                           error = 'Prov 253: byggaren kraschade i sandlådan', created_at = now() - interval '3 days'
     where id = t;
    perform set_config('zeus.uppdrag_fn', '', true);
    begin
      update zeus_beslut_regel set klass = 'teknisk', arende_klass = 'arbete', ny_kategori = null where prioritet = 33;
      perform zeus_stoppvakt();
      if not exists (select 1 from zeus_stoppvakt s join zeus_arende a on a.id = s.arende_id
                      where s.task_id = t and s.typ = 'felko' and s.agarbeslut_id is null and a.klass = 'arbete'
                        and a.kalla = 'stoppvakt' and a.rubrik like 'Zeus har stannat:%') then
        msg := 'med regel 33 teknisk gav felkön inget ärende i zeus_stoppvakt.arende_id';
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform zeus_stoppvakt();
    -- 252: ingen budgetspärr finns för delen (inga småtak); delen som står still är en återupptagning i kön (regel 33),
    -- och ingen budgetfråga ställs.
    if not exists (select 1 from zeus_agarbeslut a join zeus_stoppvakt s on s.agarbeslut_id = a.id
                    where a.project_id = p and a.fragat_av = 'stoppvakt' and a.status = 'vantar' and a.beslutsklass = 'agaratgard'
                      and a.kategori = 'aterupptagning' and a.rubrik like 'Projektet står still:%' and s.arende_id is null) then
      msg := coalesce(msg || '; ', '') || 'delen som står still gav ingen återupptagningsfråga: ' || coalesce(zeus_stopp_orsak(o1), '?');
    end if;
    if exists (select 1 from zeus_agarbeslut a where a.project_id = p and a.fragat_av = 'stoppvakt'
                 and a.kategori = 'budget_over_mandat') then
      msg := coalesce(msg || '; ', '') || 'stoppvakten ställde en budgetfråga trots 252';
    end if;
    select a.id into bs from zeus_agarbeslut a join zeus_stoppvakt s on s.agarbeslut_id = a.id
     where s.task_id = t and s.typ = 'felko' and s.arende_id is null and a.fragat_av = 'stoppvakt' and a.status = 'vantar'
       and a.beslutsklass = 'agaratgard' and a.kategori = 'aterupptagning' and a.rubrik like 'Zeus har stannat:%';
    if bs is null then
      msg := coalesce(msg || '; ', '') || 'felkön gav ingen fråga (ägaråtgärd, aterupptagning) med stoppvaktsraden';
    else
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(bs, 'ja', null);
      perform set_config('request.jwt.claims', '', true);
      if (select status from agent_tasks where id = t) <> 'pending' or (select i_felko from agent_tasks where id = t)
         or (select status from zeus_agarbeslut where id = bs) <> 'verkstalld' then
        msg := coalesce(msg || '; ', '') || 'ägarens ja körde inte uppdraget igen';
      end if;
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    -- Kvar efter 252 som affärsbeslut: projektet saknar byggbudget i mandatet (startknappen, regel 31) och takt-larmet
    -- (regel 25, 252:s informationsfråga om förbrukningen).
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'stoppvakt', 'project_id', p2,
      'rubrik', 'Projektet har inget nästa steg: Prov 253', 'forklaring', 'Självtest 253: projektets mandat saknar byggbudget.',
      'rekommendation', 'Nej – höj byggbudgeten i Styrning först', 'risk', 'Låg', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Zeus planerar nästa del.', 'vid_nej', 'Projektet vilar.'));
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and beslutsklass = 'affar' and kategori = 'projektstart') then
      msg := coalesce(msg || '; ', '') || 'ett projekt utan byggbudget i mandatet nådde inte kön som affärsbeslut';
    end if;
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'takt_larm', 'prioritet', 'lag',
      'rubrik', 'Zeus förbrukar snabbt: 618 kr den senaste timmen', 'forklaring', 'Självtest 253: över larmgränsen.',
      'rekommendation', 'Inget behöver göras. Svara ja om takten är väntad.', 'risk', 'Informationsfråga.',
      'kostnad_sek', 0, 'alternativ', jsonb_build_array('Känt', 'Claude utreder takten'),
      'vid_ja', 'Känt; inget ändras.', 'vid_nej', 'Claude utreder.', 'bunt', 'takt_larm'));
    if b is null or not exists (select 1 from zeus_agarbeslut where id = b and beslutsklass = 'affar' and kategori = 'takt_larm') then
      msg := coalesce(msg || '; ', '') || 'takt-larmet (252) nådde inte kön';
    end if;
    foreach k in array array['forbedomning', 'korningstak', 'zeus'] loop
      b := zeus_agarbeslut_skapa('ovrigt', case k when 'zeus' then 'Byggorder stoppad: Prov 253' else 'Prov 253: ' || k || ' stoppade delen' end,
                                 'Självtest 253: ett stopp som bara ägarens svar återupptar.', 'Delen körs igen.', 'Delen står still.',
                                 null, null, null, k);
      if b is null or not exists (select 1 from zeus_agarbeslut where id = b and status = 'vantar' and beslutsklass = 'agaratgard'
                                    and kategori = 'aterupptagning') then
        msg := coalesce(msg || '; ', '') || k || ' gick inte till kön som återupptagning';
      end if;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    test := '5. stoppvakten efter 252: stillastående och felkön är återupptagningar, ägarens ja kör igen; projektstart och takt-larm är affär';
    ok := msg is null; detalj := msg; return next;

    -- 6. zeus_byggorder_valj_auto: ingen modell ryms och Zeus får inte höja (modellbudget, affär): en fråga.
    msg := null;
    -- Ingen modell under maxpriset (201) och ingen höjning (zeus.modellbudget_prov, 229).
    perform set_config('zeus.modellbudget_prov', '1', true);
    perform set_config('zeus.modellval_maxpris', '0', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_auto(o1);
    perform set_config('zeus.modellval_maxpris', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    if not exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                     and forklaring like '%' || o1 || '%' and beslutsklass = 'affar' and kategori = 'budget_over_mandat') then
      msg := 'modellbudgeten gav ingen fråga';
    end if;
    test := '6. zeus_byggorder_valj_auto: budget över mandatet (modellbudget) når kön';
    ok := msg is null; detalj := msg; return next;

    -- 7. zeus_steg_begar: ägarens begäran om steg upp är hans beslut och når kön (fasgrind, affär).
    msg := null;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 253 grind', 'Prov för fasgrinden.', 'aktiv', 'Idé')
      returning id into p2;
    perform set_config('request.jwt.claims', owner_claims, true);
    ini := (zeus_initiativ_skapa(p2, 'Prova betalviljan') ->> 'id')::uuid;
    perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
    krav := (zeus_fasgrind_krav_lagg_till(p2, 1, 'Landningssidan finns') ->> 'id')::uuid;
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_fasgrind_krav_uppfyll(krav, 'https://example.com/landning', 'Sidan är publicerad');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_steg_begar(p2);
    perform set_config('request.jwt.claims', '', true);
    if not exists (select 1 from zeus_agarbeslut where id = (r ->> 'beslut_id')::uuid and fragat_av = 'fasgrind'
                     and status = 'vantar' and beslutsklass = 'affar')
       or not exists (select 1 from zeus_steg_begaran where agarbeslut_id = (r ->> 'beslut_id')::uuid) then
      msg := 'begäran om steg upp nådde inte kön: ' || coalesce(r::text, 'null');
    end if;
    test := '7. zeus_steg_begar: ägarens begäran om steg upp når kön (fasgrind, affär) och begäran har frågans id';
    ok := msg is null; detalj := msg; return next;

    -- 8. zeus_steg_auto: steg upp till Lansering (BK-B, första gången projektet når andra människor) når kön. Provet
    --    körs i ett delblock som rullas tillbaka (planen blir klar och projektet står i Bygge).
    msg := null;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      update board_projects set phase = 'Bygge' where id = p;
      krav := (zeus_fasgrind_krav_lagg_till(p, 3, 'Betalningen fungerar') ->> 'id')::uuid;
      perform set_config('request.jwt.claims', agent_claims, true);
      perform zeus_fasgrind_krav_uppfyll(krav, 'https://example.com/betalning', 'Provköp genomfört');
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 3 where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      t := zeus_byggorder_nasta(p);
      if t is null then
        select id into t from zeus_byggorder where plan_id = plan1 and del_nr = 2;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Formuläret sparar.', kostnad_sek = 4 where id = t;
      perform set_config('zeus.byggorder_fn', '', true);
      update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where project_id = p and status = 'vantar';
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' is distinct from 'fraga'
         or not exists (select 1 from zeus_agarbeslut where id = (r ->> 'beslut_id')::uuid and fragat_av = 'fasgrind'
                          and status = 'vantar' and beslutsklass = 'affar' and kategori = 'publicering')
         or not exists (select 1 from zeus_steg_begaran where agarbeslut_id = (r ->> 'beslut_id')::uuid) then
        msg := 'steget till Lansering nådde inte kön: ' || coalesce(r::text, 'null');
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := '8. zeus_steg_auto: steg upp till Lansering (BK-B) når kön, och begäran har frågans id';
    ok := msg is null; detalj := msg; return next;

    -- 9. zeus_aterstall: ägarens återställning av en plan ger frågan om den återställda planen (affär, riktning).
    msg := null;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 253: en andra version.');
    plan2 := (r ->> 'plan_id')::uuid;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggplaner set status = 'ersatt', beslutad_at = now() where id = plan2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = now() where project_id = p and status = 'vantar';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_aterstall(p, 'plan', plan2::text, 'Selftest 253: tillbaka till den andra versionen.');
    perform set_config('request.jwt.claims', '', true);
    if not exists (select 1 from zeus_agarbeslut where id = (r ->> 'agarbeslut')::uuid and fragat_av = 'agaren'
                     and status = 'vantar' and beslutsklass = 'affar' and byggplan_id is not null) then
      msg := 'återställningen gav ingen fråga i kön: ' || coalesce(r::text, 'null');
    end if;
    test := '9. zeus_aterstall: ägarens återställda plan ger frågan i kön (affär, riktning)';
    ok := msg is null; detalj := msg; return next;

    -- 10. Mergevakten: en merge med kvitto ger inget ärende och ingen fråga (en rad i zeus_sjalvandring); utan kvitto ett
    --     incidentärende; med ett kvitto som har en fil i C-listan ett incidentärende.
    msg := null;
    kvitto := jsonb_build_object('repo', 'Carneteg/Project-Zeus', 'pr_nummer', 999253, 'head_sha', sha_head, 'atgard', 'merge',
      'byggare_leverantor', 'anthropic', 'byggare_modell', 'byggaren', 'granskare_leverantor', 'gemini_vertex_eu',
      'granskare_modell', 'granskaren', 'ci_slutsats', 'gron', 'ci_sha', sha_head, 'granskning_sha', sha_head,
      'policy_version', 'AUTONOMI.md 2026-11-05', 'mandat_id', mandat, 'filer', jsonb_build_array('docs/a.md'),
      'c_lista', '[]'::jsonb);
    perform set_config('request.jwt.claims', agent_claims, true);
    kv := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('merge_sha', sha_merge));
    perform zeus_merge_rapportera(sha_merge, 999253, 'Carneteg');
    perform zeus_merge_rapportera(sha_merge2, 999254, 'Carneteg');
    kv2 := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999255, 'merge_sha', sha_merge3,
                                           'c_lista', jsonb_build_array('.github/workflows/x.yml')));
    perform zeus_merge_rapportera(sha_merge3, 999255, 'Carneteg');
    -- Kvitton med tom C-lista som motsägs av 246:s bedömning från GitHub: C-listan är inte tom, eller en annan head.
    perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999256, 'merge_sha', sha_m4));
    perform zeus_merge_rapportera(sha_m4, 999256, 'Carneteg', jsonb_build_object('version', 1, 'auto', false, 'pr', 999256,
      'sha', sha_m4, 'head_sha', sha_head, 'squash', true, 'ci', 'gron', 'ack_sha', sha_head,
      'c_lista', jsonb_build_array('supabase/migrations/999_x.sql: C-listan'), 'skal', jsonb_build_array('C-listan')));
    perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999257, 'merge_sha', sha_m5));
    perform zeus_merge_rapportera(sha_m5, 999257, 'Carneteg', jsonb_build_object('version', 1, 'auto', true, 'pr', 999257,
      'sha', sha_m5, 'head_sha', sha_head2, 'squash', true, 'ci', 'gron', 'ack_sha', sha_head2,
      'c_lista', '[]'::jsonb, 'skal', '[]'::jsonb));
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes'
     where sha in (sha_merge, sha_merge2, sha_merge3, sha_m4, sha_m5);
    n0 := (select count(*) from zeus_agarbeslut);
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where sha = sha_merge;
    if m.kvitto_id is distinct from kv or m.arende_id is not null or m.fraga_id is not null or m.sjalvandring_id is null
       or not exists (select 1 from zeus_sjalvandring where id = m.sjalvandring_id and vad = 'merge' and nyckel = 'merge:pr:999253'
                        and (bevis ->> 'kvitto')::bigint = kv) then
      msg := 'mergen med kvitto loggades inte rätt: ' || row_to_json(m)::text;
    end if;
    select * into m from zeus_merge_rapport where sha = sha_merge2;
    if m.arende_id is null or m.kvitto_id is not null
       or not exists (select 1 from zeus_arende where id = m.arende_id and klass = 'incident' and signatur = 'merge:pr:999254') then
      msg := coalesce(msg || '; ', '') || 'mergen utan kvitto gav inget incidentärende';
    end if;
    select * into m from zeus_merge_rapport where sha = sha_merge3;
    if m.arende_id is null or m.kvitto_id is not null
       or not exists (select 1 from zeus_arende where id = m.arende_id and beskrivning like '%C-listan%') then
      msg := coalesce(msg || '; ', '') || 'den C-listade mergen utan ägarens ja gav inget ärende';
    end if;
    for m in select * from zeus_merge_rapport where sha in (sha_m4, sha_m5) loop
      if m.kvitto_id is not null or m.sjalvandring_id is not null or m.arende_id is null
         or not exists (select 1 from zeus_arende where id = m.arende_id and klass = 'incident'
                          and beskrivning like '%motsägs av mergevaktens bedömning%') then
        msg := coalesce(msg || '; ', '') || 'ett kvitto som motsägs av GitHub-bedömningen godtogs: ' || row_to_json(m)::text;
      end if;
    end loop;
    if (select count(*) from zeus_agarbeslut) <> n0 then
      msg := coalesce(msg || '; ', '') || 'mergevakten ställde en fråga';
    end if;
    test := '10. mergevakten: med kvitto bara loggad; utan kvitto, C-listad eller motsagd av 246:s bedömning ett incidentärende';
    ok := msg is null; detalj := msg; return next;

    -- 11. Kvittot: samma leverantör för byggare och granskare, CI eller granskning på en annan sha, ett mandat som inte
    --     gäller och en annan roll än service_role nekas; tabellen skrivs inte direkt.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    foreach k in array array['leverantor', 'ci_sha', 'granskning_sha', 'mandat', 'repo', 'migration'] loop
      begin
        perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999260, 'head_sha', sha_head2,
          'ci_sha', sha_head2, 'granskning_sha', sha_head2)
          || case k when 'leverantor' then jsonb_build_object('granskare_leverantor', 'anthropic')
                    when 'ci_sha' then jsonb_build_object('ci_sha', sha_head)
                    when 'granskning_sha' then jsonb_build_object('granskning_sha', sha_head)
                    when 'repo' then jsonb_build_object('repo', 'Annan/Project-Zeus')
                    when 'migration' then jsonb_build_object('atgard', 'migration')
                    else jsonb_build_object('mandat_id', -1) end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm; end if;
      end;
    end loop;
    foreach k in array array[owner_claims, '{"role":"anon"}', ''] loop
      perform set_config('request.jwt.claims', k, true);
      begin
        perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999261));
        msg := coalesce(msg || '; ', '') || 'kvittot godtogs med ' || coalesce(nullif(k, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara verkställaren registrerar%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_leveranskvitto (repo, pr_nummer, head_sha, atgard, byggare_leverantor, byggare_modell,
                                       granskare_leverantor, granskare_modell, ci_slutsats, ci_sha, granskning_sha,
                                       policy_version, mandat_id)
      values ('Carneteg/Project-Zeus', 999262, sha_head2, 'merge', 'anthropic', 'x', 'anthropic', 'y', 'gron',
              sha_head2, sha_head2, 'prov', mandat);
      msg := coalesce(msg || '; ', '') || 'en direkt insert med samma leverantör godtogs';
    exception when others then null;
    end;
    test := '11. kvittot: samma leverantör, CI eller granskning på en annan sha, fel mandat, annat repo, migration och fel roll nekas';
    ok := msg is null; detalj := msg; return next;

    -- 12. En ny head ersätter kvittot för den äldre; det äldre kvittot godtas inte för mergen av den nya head, och en
    --     merge av den nya head utan eget kvitto blir ett incidentärende.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    kv := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999263));
    kv2 := zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999263, 'head_sha', sha_head2,
                                           'ci_sha', sha_head2, 'granskning_sha', sha_head2));
    if (select ersatt_at from zeus_leveranskvitto where id = kv) is null or (select ersatt_at from zeus_leveranskvitto where id = kv2) is not null then
      msg := 'den nya head ersatte inte det äldre kvittot';
    end if;
    begin
      perform zeus_leveranskvitto_registrera(kvitto || jsonb_build_object('pr_nummer', 999263, 'merge_sha', repeat('9', 40)));
      msg := coalesce(msg || '; ', '') || 'mergen fästes på kvittot för den äldre head';
    exception when others then
      if sqlerrm not like '%äldre head%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform zeus_merge_rapportera(repeat('9', 40), 999263, 'Carneteg');
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where sha = repeat('9', 40);
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where sha = repeat('9', 40);
    if m.kvitto_id is not null or m.arende_id is null then
      msg := coalesce(msg || '; ', '') || 'mergen godtogs med ett kvitto för en äldre head: ' || row_to_json(m)::text;
    end if;
    test := '12. ett kvitto för en äldre head godtas inte för den nya head; mergen utan eget kvitto blir ett ärende';
    ok := msg is null; detalj := msg; return next;

    -- 13. DDL från SQL-editorn med markören: utan ägarens ja ett incidentärende per migration; med ägarens ja
    --     (status ja, senaste 24 timmarna) godtas körningen. Ett ja som sedan blivit inaktuellt eller är äldre än 24
    --     timmar godtas inte (granskningen av #593, P2-2). Det finns inget migrationskvitto (P2-1, prov 11).
    msg := null;
    perform set_config('application_name', 'supabase/dashboard-query-editor', true);
    perform set_config('zeus.drift_ja', '998 prov 253', true);
    execute 'create table zeus_prov253_fel1 (id int)';
    execute 'create table zeus_prov253_fel2 (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_fel2' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.agarens_ja is not null or l.arende_id is null
       or not exists (select 1 from zeus_arende where id = l.arende_id and signatur = 'ddl:migration:998' and klass = 'incident'
                        and antal >= 2) then
      msg := 'utan ägarens ja blev det inte ett ärende per migration: ' || coalesce(row_to_json(l)::text, 'ingen');
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('drift_migration', 'Prov 253: kör 998 i drift', 'Självtest 253: ägarens ja till en körning.',
                               'Migrationen körs.', 'Migrationen körs inte.', null, '998');
    b2 := zeus_agarbeslut_skapa('drift_migration', 'Prov 253: kör 997 i drift', 'Självtest 253: ett gammalt ja.',
                                'Migrationen körs.', 'Migrationen körs inte.', null, '997');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform zeus_agarbeslut_svara(b2, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    execute 'create table zeus_prov253_ja (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_ja' = any (objekt) order by id desc limit 1;
    if l.id is null or l.utanfor_flodet or l.agarens_ja is distinct from b or l.arende_id is not null then
      msg := coalesce(msg || '; ', '') || 'SQL-editorn med ägarens ja godtogs inte: ' || coalesce(row_to_json(l)::text, 'ingen loggrad');
    end if;
    update zeus_agarbeslut set status = 'inaktuell' where id = b;
    execute 'create table zeus_prov253_inaktuell (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_inaktuell' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.agarens_ja is not null or l.arende_id is null
       or (select svar from zeus_agarbeslut where id = b) is distinct from 'ja' then
      msg := coalesce(msg || '; ', '') || 'ett ja som blivit inaktuellt godtogs: ' || coalesce(row_to_json(l)::text, 'ingen loggrad');
    end if;
    update zeus_agarbeslut set besvarad_at = now() - interval '25 hours' where id = b2;
    perform set_config('zeus.drift_ja', '997 prov 253', true);
    execute 'create table zeus_prov253_gammalt (id int)';
    select * into l from zeus_ddl_logg where 'public.zeus_prov253_gammalt' = any (objekt) order by id desc limit 1;
    if l.id is null or not l.utanfor_flodet or l.agarens_ja is not null or l.arende_id is null then
      msg := coalesce(msg || '; ', '') || 'ett ja äldre än 24 timmar godtogs: ' || coalesce(row_to_json(l)::text, 'ingen loggrad');
    end if;
    perform set_config('zeus.drift_ja', '', true);
    perform set_config('application_name', '', true);
    test := '13. DDL med markören: ägarens gällande ja godtas; utan ja, ett inaktuellt ja eller ett ja äldre än 24 timmar ger ett ärende';
    ok := msg is null; detalj := msg; return next;

    -- 14. Mandatet: utan ägarens riktiga session nekas en ändring (agent, annan inloggad, anon, direkt SQL och ägarens
    --     claims i direkt SQL, eftersom session_user inte är authenticator), tabellen ändras inte direkt, och omfånget
    --     lista nekas. Ägarens väg genom PostgREST (ersätta mandatet, loggning) prövas i tests/db/mandat_agare_253.sql
    --     med session_user authenticator.
    msg := null;
    foreach k in array array[agent_claims, other_claims, owner_claims, '{"role":"anon"}', ''] loop
      perform set_config('request.jwt.claims', k, true);
      begin
        perform zeus_mandat_satt(jsonb_build_object('namn', 'Utökat', 'atgarder', jsonb_build_array('merge'),
          'kontroller', jsonb_build_array('ingen'), 'policy_version', 'prov', 'beslut_ref', 'Självtest 253 utan ägaren',
          'ersatter', mandat, 'motivering', 'Prov 253'));
        msg := coalesce(msg || '; ', '') || 'mandatet ändrades med ' || coalesce(nullif(k, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara ägaren ändrar mandatet%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    begin
      update zeus_mandat set atgarder = array['merge'] where id = mandat;
      msg := coalesce(msg || '; ', '') || 'mandatet ändrades direkt';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_mandat_satt(jsonb_build_object('namn', 'Mandat för ett projekt', 'atgarder', jsonb_build_array('merge'),
        'omfang', 'lista', 'projekt_ids', jsonb_build_array(p), 'kontroller', jsonb_build_array('ci_gron_pa_exakt_head'),
        'policy_version', 'prov 253', 'beslut_ref', 'Självtest 253: omfånget lista', 'motivering', 'Prov 253: lista'));
      msg := coalesce(msg || '; ', '') || 'ett mandat med omfånget lista godtogs';
    exception when others then
      if sqlerrm not like '%omfånget lista stöds inte%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if (select aterkallad_at from zeus_mandat where id = mandat) is not null then
      msg := coalesce(msg || '; ', '') || 'mandatet återkallades utan ägarens session';
    end if;
    test := '14. mandatet: ändring utan ägarens riktiga session (också ägarens claims i direkt SQL), direkt ändring och omfånget lista nekas';
    ok := msg is null; detalj := msg; return next;

    -- 15. Svaret: ägarens ja sparas i svar och ändras inte av en omklassificering; ett svar kan inte skrivas eller
    --     ändras av någon annan, och en rad som läggs in med status ja får inget svar.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: höj budgeten för projektet', 'Självtest 253: ett svar som ska bevaras.',
                               'Budgeten höjs.', 'Inget ändras.');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(b, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    update zeus_agarbeslut set status = 'omklassificerad', omklassificerad_at = now(),
                               omklassificerad_skal = 'teknisk händelse, utredd/loggad enligt mandat 253'
     where id = b;
    if (select svar from zeus_agarbeslut where id = b) is distinct from 'ja'
       or (select svar_av from zeus_agarbeslut where id = b) is distinct from 'tobias.carneteg@gmail.com' then
      msg := 'svaret ändrades av omklassificeringen';
    end if;
    begin
      update zeus_agarbeslut set svar = 'nej' where id = b;
      msg := coalesce(msg || '; ', '') || 'svaret kunde ändras';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    b2 := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: höj budgeten igen', 'Självtest 253: ett svar som ingen annan skriver.',
                                'Budgeten höjs.', 'Inget ändras.');
    perform set_config('request.jwt.claims', '', true);
    begin
      update zeus_agarbeslut set svar = 'ja' where id = b2;
      msg := coalesce(msg || '; ', '') || 'ett svar skrevs utan ägaren';
    exception when others then null;
    end;
    update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = b2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, svar, besvarad_at)
    values ('ovrigt', 'Prov 253: påhittat ja', 'Självtest 253: ett ja som ingen gav.', 'x x', 'y y', 'claude', 'ja', 'ja', now())
    returning id into b;
    if (select svar from zeus_agarbeslut where id = b2) is not null or (select svar from zeus_agarbeslut where id = b) is not null then
      msg := coalesce(msg || '; ', '') || 'ett ja utan ägaren sparades som svar';
    end if;
    test := '15. svaret: ägarens ja står kvar efter omklassificeringen; inget svar skrivs, ändras eller hittas på av någon annan';
    ok := msg is null; detalj := msg; return next;

    -- 16. Rättigheterna: bara ägaren kör zeus_mandat_satt, bara service_role registrerar kvitton och uppdaterar ärenden,
    --     ingen app-roll skriver tabellerna.
    msg := null;
    if not has_function_privilege('authenticated', 'zeus_mandat_satt(jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_mandat_satt(jsonb)', 'execute')
       or has_function_privilege('service_role', 'zeus_mandat_satt(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_leveranskvitto_registrera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_leveranskvitto_registrera(jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_leveranskvitto_registrera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_arende_uppdatera(uuid,text,text,text,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_arende_uppdatera(uuid,text,text,text,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_arende_oppna(jsonb)', 'execute')
       or has_function_privilege('service_role', 'zeus_arende_oppna(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_beslut_klass(text,text,jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_mandat_aktivt(text,uuid)', 'execute')
       or has_function_privilege('anon', 'zeus_selftest_beslutsrouting_253()', 'execute')
       or has_function_privilege('authenticated', 'zeus_selftest_beslutsrouting_253()', 'execute') then
      msg := 'fel rätt att köra en funktion';
    end if;
    foreach k in array array['anon', 'authenticated', 'service_role'] loop
      foreach detalj in array array['zeus_mandat', 'zeus_mandat_logg', 'zeus_arende', 'zeus_beslut_regel', 'zeus_leveranskvitto'] loop
        if has_table_privilege(k, detalj, 'insert') or has_table_privilege(k, detalj, 'update')
           or has_table_privilege(k, detalj, 'delete') or has_table_privilege(k, detalj, 'truncate') then
          msg := coalesce(msg || '; ', '') || k || ' kan skriva ' || detalj;
        end if;
      end loop;
    end loop;
    test := '16. rättigheterna: ägaren ändrar mandatet, service_role registrerar kvitton, ingen app-roll skriver tabellerna';
    ok := msg is null; detalj := msg; return next;

    -- 17. Fri text (granskningen av #593, P1-1): Claudes godkännanden av en byggplan, med de två verkliga rubrikerna ur
    --     drift, når kön som affärsbeslut (regel 43, riktning) via _skapa_v2 och via zeus_agarbeslut_skapa med 230 kr; en
    --     fråga med kostnad_sek > 0 blir aldrig teknisk (regel 92), också när en teknisk regel annars träffar.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', p,
      'rubrik', 'Polymorphic: godkänn byggplan v2 (230 kr, 5 delar)', 'forklaring', 'Självtest 253: planen i fem delar.',
      'rekommendation', 'Ja – bygg planen', 'risk', 'Låg', 'alternativ', jsonb_build_array('Ja', 'Nej'),
      'vid_ja', 'Zeus bygger planen.', 'vid_nej', 'Planen väntar.', 'kostnad_sek', 230));
    if b is null or not exists (select 1 from zeus_agarbeslut a join zeus_beslut_regel g on g.id = a.regel_id
                                 where a.id = b and a.status = 'vantar' and a.beslutsklass = 'affar'
                                   and a.kategori = 'riktning' and g.prioritet = 43) then
      msg := 'godkänn byggplan v2 (_skapa_v2) nådde inte kön som riktning';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Godkänn byggplan v3 för Polymorphic (230 kr, 5 delar)',
                               'Självtest 253: en tredje version av planen.', 'Zeus bygger planen.', 'Planen väntar.',
                               null, null, 230, 'claude');
    if b is null or not exists (select 1 from zeus_agarbeslut a join zeus_beslut_regel g on g.id = a.regel_id
                                 where a.id = b and a.status = 'vantar' and a.beslutsklass = 'affar'
                                   and a.kategori = 'riktning' and g.prioritet = 43) then
      msg := coalesce(msg || '; ', '') || 'godkänn byggplan v3 (zeus_agarbeslut_skapa, 230 kr) nådde inte kön som riktning';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: självbygget väntar', 'Självtest 253: en teknisk händelse som kostar.',
                               'Zeus fortsätter.', 'Inget görs.', null, null, 5, 'sjalvbygge');
    if b is null or not exists (select 1 from zeus_agarbeslut a join zeus_beslut_regel g on g.id = a.regel_id
                                 where a.id = b and a.beslutsklass = 'affar' and a.kategori = 'kostnad' and g.prioritet = 92) then
      msg := coalesce(msg || '; ', '') || 'en fråga med kostnad_sek > 0 blev teknisk';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: självbygget väntar gratis', 'Självtest 253: samma händelse utan kostnad.',
                               'Zeus fortsätter.', 'Inget görs.', null, null, 0, 'sjalvbygge');
    if b is not null then
      msg := coalesce(msg || '; ', '') || 'en teknisk fråga utan kostnad nådde kön';
    end if;
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 253: månadstaket är nått', 'Självtest 253: det gemensamma taket räcker inte.',
                               'Tobias höjer taket.', 'Zeus väntar till nästa månad.', null, null, null, 'claude');
    if b is null or (select beslutsklass from zeus_agarbeslut where id = b) <> 'affar' then
      msg := coalesce(msg || '; ', '') || 'en fråga om månadstaket blev teknisk';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := '17. fri text: de verkliga godkännandena av byggplanen når kön (regel 43), en fråga med kostnad blir aldrig teknisk';
    ok := msg is null; detalj := msg; return next;

    -- 18. Historiken (zeus_beslut_historik_253): en väntande teknisk fråga omklassificeras, får ett ärende och dess
    --     stoppvaktsrad får arende_id; väntande frågor från körningstaket och stoppvakten, vars återupptagning hänger på
    --     svaret, står kvar i kön (granskningen av #593, P1-2). Frågorna läggs in som före 253 (insert med en annan
    --     status, sedan vantar: routningen gäller bara insert).
    msg := null;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at, project_id)
    values ('ovrigt', 'Prov 253: en gammal teknisk fråga', 'Självtest 253: före 253.', 'Zeus rättar.', 'Inget görs.',
            'sjalvbygge', 'inaktuell', now(), p2)
    returning id into q1;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at, project_id)
    values ('ovrigt', 'Prov 253: taket per körning stoppade delen', 'Självtest 253: före 253.', 'Delen körs igen.',
            'Delen står still.', 'korningstak', 'inaktuell', now(), p2)
    returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, besvarad_at, project_id)
    values ('ovrigt', 'Zeus har stannat: Prov 253 före 253', 'Självtest 253: före 253.', 'Uppdraget körs igen.',
            'Uppdraget avfärdas.', 'stoppvakt', 'inaktuell', now(), p2)
    returning id into q3;
    update zeus_agarbeslut set status = 'vantar', besvarad_at = null where id in (q1, q2, q3);
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id) values ('stillastaende', q1, p2);
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id) values ('stillastaende', q3, p2);
    r := zeus_beslut_historik_253();
    if (select status from zeus_agarbeslut where id = q1) <> 'omklassificerad'
       or (select svar from zeus_agarbeslut where id = q1) is not null
       or not exists (select 1 from zeus_stoppvakt s join zeus_arende a on a.id = s.arende_id
                       where s.agarbeslut_id = q1 and a.kalla = 'sjalvbygge' and a.rubrik = 'Prov 253: en gammal teknisk fråga') then
      msg := 'den tekniska frågan omklassificerades inte eller stoppvaktsraden fick inget ärende: ' || coalesce(r::text, 'null');
    end if;
    if (select status from zeus_agarbeslut where id = q2) <> 'vantar' or (select status from zeus_agarbeslut where id = q3) <> 'vantar'
       or (select arende_id from zeus_stoppvakt where agarbeslut_id = q3) is not null then
      msg := coalesce(msg || '; ', '') || 'en fråga vars återupptagning hänger på svaret omklassificerades';
    end if;
    test := '18. historiken: en teknisk fråga omklassificeras och stoppvaktsraden får ärendet; återupptagningsfrågor står kvar';
    ok := msg is null; detalj := msg; return next;

    -- 19. 237:s frågor (projektimporten), som 237 lägger in dem: baslinjen (Proceed/Adjust) är ett affärsbeslut
    --     (regel 45, riktning), ett gapsteg som är ägarens och ett importhinder (valj_repo) är ägaråtgärder (46, 47).
    --     Alla tre står i kön, så att 237:s triggrar på svaret kan verkställa dem. Texterna saknar nyckelorden i
    --     regel 90 och 91, så bunten avgör.
    msg := null;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation, bunt)
    values ('ovrigt', '⚡ Zeus Project Baseline Report: Prov 253', 'Självtest 253: nuläget, framtidsbilden och gapet.',
            'Proceed: framtidsbilden och gapet blir projektets målprofil.', 'Adjust: Zeus gör en ny version av rapporten.',
            'zeus', p2, 'normal', 'Läs rapporten. Stämmer den: Proceed. Annars Adjust med din ändring.', 'baslinje')
    returning id into q1;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation, bunt)
    values ('ovrigt', 'Prov 253, gapsteg 2: registrera firman', 'Självtest 253: steg 2 i gapet är ditt.',
            'Ja: steget är klart.', 'Nej: steget står kvar som blockerare.', 'zeus', p2, 'normal',
            'Gör steget själv eller säg vem som gör det.', 'gapsteg')
    returning id into q2;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation, bunt)
    values ('ovrigt', 'Repot kan inte bindas för Prov 253', 'Självtest 253: repot är en fork och binds inte om.',
            'Ja: repot är återställt; Zeus läser om.', 'Nej: projektet står spärrat.', 'zeus', p2, 'normal',
            'Återställ det ursprungliga repot eller arkivera projektet.', 'projekt_las_hinder')
    returning id into q3;
    if q1 is null or not exists (select 1 from zeus_agarbeslut where id = q1 and status = 'vantar' and beslutsklass = 'affar' and kategori = 'riktning') then
      msg := 'baslinjen nådde inte kön som affärsbeslut (riktning)';
    end if;
    if q2 is null or not exists (select 1 from zeus_agarbeslut where id = q2 and status = 'vantar' and beslutsklass = 'agaratgard' and kategori = 'gapsteg') then
      msg := coalesce(msg || '; ', '') || 'gapsteget nådde inte kön som ägaråtgärd';
    end if;
    if q3 is null or not exists (select 1 from zeus_agarbeslut where id = q3 and status = 'vantar' and beslutsklass = 'agaratgard' and kategori = 'importhinder') then
      msg := coalesce(msg || '; ', '') || 'importhindret nådde inte kön som ägaråtgärd';
    end if;
    test := '19. 237:s frågor: baslinjen är affär (riktning), gapsteget och importhindret är ägaråtgärder, alla i kön';
    ok := msg is null; detalj := msg; return next;


    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.drift_ja', '', true);
    perform set_config('application_name', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm || ' (' || coalesce(test, '') || ')'; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_beslutsrouting_253() from public, anon, authenticated;
grant execute on function zeus_selftest_beslutsrouting_253() to service_role;

-- ================================================================ 11. historiken

-- Kön städas med bevarad historik (UPDATE med WHERE, ingen DELETE). Larmfrågor från merge_vakt och ddl_vakt som är
-- obesvarade eller besvarade ja men inte verkställda, och andra tekniska frågor i samma läge, får status
-- omklassificerad med skälet nedan. Kolumnen svar rörs inte: ett tidigare ja finns kvar där (ifyllt ovan ur status), och
-- inget ja hittas på. En obesvarad teknisk fråga får dessutom ett ärende, så att arbetet inte tappas, och en
-- stoppvaktsrad som pekar på frågan får ärendet i arende_id. Väntande frågor från producenter vars återupptagning hänger
-- på ägarens svar (zeus_beslut_aterupptas) omklassificeras aldrig: de står kvar i kön (granskningen av #593, P1-2).
create or replace function zeus_beslut_aterupptas(p_fragat_av text, p_rubrik text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_fragat_av in ('stoppvakt', 'forbedomning', 'korningstak')
                  or (p_fragat_av = 'zeus' and p_rubrik like 'Byggorder stoppad%'), false)
$$;
revoke all on function zeus_beslut_aterupptas(text, text) from public, anon, authenticated, service_role;

-- Historiken som funktion, så att självtestet (prov 18) kan pröva den; migrationen kör den en gång nedan. Bara
-- databasens ägare kör den (ingen API-roll). Returnerar antalet nya ärenden, länkade stoppvaktsrader och
-- omklassificerade frågor.
create or replace function zeus_beslut_historik_253()
returns jsonb language plpgsql set search_path = public as $historik$
declare
  q zeus_agarbeslut;
  k jsonb;
  v_arende uuid;
  n_arenden int := 0;
  n_stopp int := 0;
  n_omkl int := 0;
  n int;
begin
  for q in select * from zeus_agarbeslut where status = 'vantar' and not zeus_beslut_aterupptas(fragat_av, rubrik)
            order by skapad_at loop
    k := zeus_beslut_klass(q.typ, q.fragat_av, to_jsonb(q));
    if k ->> 'klass' = 'teknisk' then
      v_arende := zeus_beslut_arende_ur_fraga(to_jsonb(q), k);
      n_arenden := n_arenden + 1;
      update zeus_stoppvakt set arende_id = v_arende where agarbeslut_id = q.id and arende_id is null;
      get diagnostics n = row_count;
      n_stopp := n_stopp + n;
    end if;
  end loop;
  update zeus_agarbeslut a
     set status = 'omklassificerad', omklassificerad_at = now(), beslutsklass = 'teknisk',
         omklassificerad_skal = 'teknisk händelse, utredd/loggad enligt mandat 253'
   where a.status in ('vantar', 'ja')
     and not (a.status = 'vantar' and zeus_beslut_aterupptas(a.fragat_av, a.rubrik))
     and (a.fragat_av in ('merge_vakt', 'ddl_vakt')
          or zeus_beslut_klass(a.typ, a.fragat_av, to_jsonb(a)) ->> 'klass' = 'teknisk');
  get diagnostics n_omkl = row_count;
  return jsonb_build_object('arenden', n_arenden, 'stoppvakt_lankade', n_stopp, 'omklassificerade', n_omkl);
end $historik$;
revoke all on function zeus_beslut_historik_253() from public, anon, authenticated, service_role;

do $historik_kor$
begin
  perform zeus_beslut_historik_253();
end $historik_kor$;
