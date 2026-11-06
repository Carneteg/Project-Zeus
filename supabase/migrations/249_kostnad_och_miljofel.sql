-- 249: en orders kostnad är summan av alla försök, och miljöfel räknas inte mot modellen.
--
-- Läget i drift 2026-11-06:
-- * zeus_byggorder.kostnad_sek skrivs bara av zeus_byggorder_inlamnad (185) med det sista försökets byggkostnad.
--   Ett omförsök på samma order (zeus_byggorder_kor_igen, 229) skriver över den, och försök som aldrig lämnades in
--   (fel, stopp vid taket) syns inte alls. Plan 802e901e v5 del 2 (ordrarna 4a1f3fbb, f5cf6223 och 96d8216e) visar
--   7,00 + 7,53 + 8,50 ≈ 23 kr, men försöken i zeus_forsok kostade 17,42 + 7,56 + 16,19 ≈ 41 kr (växelns logg för
--   ordrarnas uppdrag ≈ 45 kr, där 4,06 kr är en kvarlämnad reservation). 14 ordrar har försök; summan av deras
--   kostnad_sek är 68,27 kr mot 202,18 kr i försöken. Budgetkontrollen zeus_byggorder_kvar_sek (229) räknar redan
--   rätt: budget minus alla växelns anrop för orderns uppdrag, reservationer inräknade, alltså minst summan av
--   försöken. Den ändras inte. Det som visar fel är kostnad_sek och allt som läser den: zeus_modell_effektivitet
--   (kostnad per godkänd, 187:s modellförslag), händelseloggen, tidslinjen, exporten, roadmapen och Sites.
-- * Ett miljöfel räknas som modellens. Före #579 avgjorde jobbet forhandsvisning (Vercels förhandsvisning) CI-läget;
--   det blev rött av skäl som inte har med bygget att göra, och försöken 1300, 1303 och 1307 (anthropic/
--   claude-sonnet-5-5, de tre ordrarna ovan) underkändes med "CI är röd: forhandsvisning: failure; … success" och
--   fick felsignaturen ci_rod. zeus_forsok_underkant (203) räknar varje underkänt försök mot modellen oavsett
--   signatur, så de sänkte modellens andel godkända (zeus_modell_andel_godkanda: förbedömningens val per godkänt
--   resultat, 210/224/226/227), drev trappan uppåt (zeus_byggorder_trappsteg: två misslyckade på ett steg ger nästa
--   steg) och räknades i autonominivåns tio senaste leveranser (zeus_autonomi_utvardera). Ordern blev underkänd, och
--   zeus_modell_effektivitet (187:s modellförslag) och växelns omdöme per anrop (zeus_vaxel_log.godkand via 189:s
--   zeus_byggorder_aterkoppla, som zeus_vaxel_rekommendation och zeus_vaxel_statistik läser) fick ett underkännande.
--
-- 1. Kostnaden är summan av försöken.
--    zeus_byggorder_forsok_kostnad(order): summan av zeus_forsok.kostnad_sek för ordern (inte provuppgifter). Varje
--    försök (216:s zeus_forsok_logga) är redan hela försökets kostnad: växelns klara anrop sedan försökets start (204),
--    byggare, förbedömning och granskare. Triggern zeus_forsok_byggorder_kostnad (efter insert eller ändrad kostnad
--    på zeus_forsok) sätter orderns kostnad_sek till summan, aldrig lägre än det som står (kostnaden sjunker aldrig).
--    Den använder 185:s flagga zeus.byggorder_fn och lämnar uppdaterad_at orörd (stoppvakten och händelseloggen läser
--    den), som 209:s uppdatering av PR och head i zeus_forsok_logga. zeus_byggorder_inlamnad (185:s funktion,
--    kopierad i sin helhet) skriver summan av de tidigare försöken plus det inlämnade försökets byggkostnad, så att
--    ordern under CI och granskning inte visar bara det sista försöket; försöket som loggas efteråt (med granskaren)
--    gör summan exakt. Ingen kolumn läggs till: alla som läser kostnad_sek får den verkliga summan utan att ändras.
--    zeus_forsok_logga (216, ersatt i 245) ändras inte, så 249 kräver inte 245 och 245 kräver inte 249.
--    Vyn zeus_byggorder_delkostnad: en rad per plandel och kedja av rättningsordrar (foregaende, 185), från den första
--    ordern: senaste ordern och dess status, antal ordrar och försök, summan av ordrarnas budget och kostnad, och hur
--    mycket av kostnaden som var miljöfel. Bara ägaren och Zeus (security_invoker och samma villkor som
--    zeus_modell_effektivitet).
-- 2. Miljöfel räknas inte mot modellen.
--    Klassningen görs i databasen ur felets text, som molnet redan skickar (cloud/projektpr.py ändras inte).
--    zeus_felsignatur (203:s funktion, kopierad i sin helhet) ger 'miljo' när
--    a) texten är molnets "CI är röd: …" och varje röd rad är ett miljöjobb: ett jobb i zeus_ci_miljojobb()
--       (forhandsvisning, samma som EJ_AVGORANDE_JOBB i cloud/projektpr.py; ett kontraktstest håller dem lika) eller
--       ett jobb som GitHub inte kunde starta (startup_failure), och minst en sådan rad finns; "CI kunde inte läsas"
--       (GitHub svarade inte på check runs) räknas som miljö. Rader som molnet märker "avgör inte" och "CI blev inte
--       klar på N minuter" bortses från. En rad som inte känns igen räknas som röd (inte miljö), och en kortad text
--       (molnet kortar raderna till 1 800 tecken) klassas aldrig som miljö. zeus_ci_bara_miljo(text) gör detta.
--    b) texten börjar som molnets egna fel ("Bygget stoppades: ", "Körningen avbröts av GitHub", "Oväntat fel i
--       byggflödet", "Godkänd men ") och nämner ett miljöfel: 203:s mönster (växeln HTTP, växeln svarade inte,
--       Oväntat fel, avbröts av GitHub, HTTP 401/403, kunde inte läsas) och nya: HTTP 404, GitHub svarade inte,
--       kommandot saknas, command not found, slutkod 127, Permission denied, git push/clone/fetch misslyckades eller
--       tog för lång tid, och appnyckelns fel (github_app.AppTokenError: signature, app_id, key, org, permissions,
--       repositories, installation). Kravet på molnets början är nytt: granskarens egen motivering (fri modelltext)
--       blir aldrig miljo, hur den än är formulerad.
--    zeus_forsok_underkant (203, kopierad): ett underkänt försök med signaturen miljo räknas inte mot modellen (fel med
--    miljo räknades redan inte). Det gäller andelen godkända, trappan och autonominivån, som alla läser den.
--    zeus_modell_effektivitet (187, kopierad): en order som underkändes eller stoppades med ett miljöfel
--    (zeus_felsignatur(utfall) = 'miljo', granskningens motivering, 185) räknas inte i ordrar, andel godkända och
--    snitt rättningar, men dess kostnad räknas i kostnad per godkänd. Andelen är null när alla ordrar var miljöfel.
--    zeus_byggorder_aterkoppla (189, kopierad): en underkänd order med miljöfel ger inget omdöme på växelns anrop
--    (godkand förblir null); händelsen byggorder_aterkoppling får miljo true och anrop 0. Begränsning: körs ordern
--    igen på samma uppdrag får de anropen nästa omdöme, som förut för anrop utan omdöme.
--    Miljöfelen räknas fortfarande i kostnaden: i ordern, i delens summa och i zeus_byggorder_kvar_sek.
-- 3. Bakåt: zeus_kostnad_miljo_backfill_249() (anropas en gång nedan, idempotent, raderar inget):
--    a) varje order med försök får kostnad_sek = summan av försöken där summan är större än det som står (i drift
--       14 ordrar, 68,27 → 202,18 kr; ingen sänks);
--    b) underkända försök med ci_rod vars sparade motivering (sammanfattning, högst 500 tecken, kortare än 500 så att
--       den inte är kortad) är ett miljöfel enligt a) ovan får signaturen miljo (i drift 1300, 1303 och 1307).
--    Vad som ändrades sparas i händelsen kostnad_miljo_249 (ordrarnas kostnad före och efter, försökens id), så att
--    det kan återställas. En andra körning ändrar inget och loggar inget. Växelns sparade omdömen (godkand) ändras
--    inte bakåt: zeus_vaxel_update_guard tillåter inte att ett satt omdöme skrivs om, och det ska den inte.
-- 4. 209:s självtest zeus_selftest_tidslinje (kopierat i sin helhet) väntade att orderns kostnad var det sista
--    försökets; provet för avvikelsen mot planen räknar nu med summan av försöken. Inget annat ändras i det.
-- 5. zeus_selftest_kostnad_miljo_249(): prov i en återrullad transaktion. tests/db/kostnad_miljo_249.sql kör det med
--    mutationsprov.
--
-- Driftordning: kräver 185, 187, 189, 203, 216 och 229 (spärr överst: funktionerna och vyn som ersätts, och
-- zeus_byggorder_kvar_sek, måste finnas). Fri mot 245 (körningstaket): 249 ersätter varken zeus_forsok_logga eller
-- zeus_byggorder_budget_svep, och 245 ersätter ingen av 249:s funktioner; 245:s golv läser zeus_forsok.kostnad_sek och
-- felsignaturen kostnadstak, som 249 inte ändrar. Ändrar befintliga rader (kostnad_sek i zeus_byggorder och
-- felsignatur i zeus_forsok) med en uppdatering med villkor; drift kräver Tobias ja. Inga nya rättigheter för
-- API-rollerna utom läsning av den nya vyn för ägaren (authenticated med is_admin) och service_role.

-- ================================================================ ordningen

do $ordning$
begin
  if to_regprocedure('zeus_felsignatur(text)') is null
     or to_regprocedure('zeus_forsok_underkant(text,text)') is null
     or to_regprocedure('zeus_byggorder_inlamnad(uuid,numeric)') is null
     or to_regprocedure('zeus_byggorder_aterkoppla()') is null
     or to_regprocedure('zeus_byggorder_kvar_sek(uuid)') is null
     or to_regprocedure('zeus_modell_andel_godkanda(text,text,text)') is null
     or to_regprocedure('zeus_byggorder_trappsteg(uuid,integer)') is null
     or to_regclass('zeus_modell_effektivitet') is null
     or pg_get_functiondef('zeus_forsok_logga(uuid,jsonb)'::regprocedure) not like '%zeus_felsignatur(coalesce(v_fel, v_res))%'
     or pg_get_functiondef('zeus_byggorder_inlamnad(uuid,numeric)'::regprocedure) not like '%set status = ''granskas''%'
     or pg_get_functiondef('zeus_byggorder_aterkoppla()'::regprocedure) not like '%byggorder_aterkoppling%'
     or pg_get_functiondef('zeus_modell_andel_godkanda(text,text,text)'::regprocedure) not like '%zeus_forsok_underkant(resultat, felsignatur)%'
     or pg_get_functiondef('zeus_byggorder_trappsteg(uuid,integer)'::regprocedure) not like '%zeus_forsok_underkant(resultat, felsignatur)%'
     or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'zeus_byggorder' and column_name = 'utfall')
     or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'zeus_byggorder' and column_name = 'foregaende')
     or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'zeus_forsok' and column_name = 'testfall') then
    raise exception '249 kräver 185, 187, 189, 203, 216 och 229 (felsignaturen, underkänt, inlämningen, återkopplingen, effektiviteten, försöksloggen och budgeten kvar): kör dem först';
  end if;
end $ordning$;

-- ================================================================ 1. kostnaden är summan av försöken

-- Orderns kostnad: summan av försöken (inte provuppgifter). Varje försök är hela försökets kostnad (204).
create or replace function zeus_byggorder_forsok_kostnad(p_order uuid)
returns numeric language sql stable set search_path = public as $$
  select round(coalesce(sum(f.kostnad_sek), 0), 4) from zeus_forsok f where f.order_id = p_order and not f.testfall
$$;
revoke all on function zeus_byggorder_forsok_kostnad(uuid) from public, anon, authenticated, service_role;

-- Ett nytt eller ändrat försök: orderns kostnad blir summan, aldrig lägre än det som står. uppdaterad_at orörd.
create or replace function zeus_forsok_byggorder_kostnad()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
  v_summa numeric := zeus_byggorder_forsok_kostnad(new.order_id);
begin
  if exists (select 1 from zeus_byggorder o where o.id = new.order_id and coalesce(o.kostnad_sek, 0) < v_summa) then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set kostnad_sek = v_summa where id = new.order_id and coalesce(kostnad_sek, 0) < v_summa;
    perform set_config('zeus.byggorder_fn', v_flagga, true);
  end if;
  return null;
end $$;
revoke all on function zeus_forsok_byggorder_kostnad() from public, anon, authenticated, service_role;

drop trigger if exists zeus_forsok_byggorder_kostnad on zeus_forsok;
create trigger zeus_forsok_byggorder_kostnad after insert or update of kostnad_sek, order_id on zeus_forsok
  for each row when (new.order_id is not null and not new.testfall)
  execute function zeus_forsok_byggorder_kostnad();

-- byggs -> granskas (byggaren har lämnat in; PR och CI finns).
-- 249: kostnaden är de tidigare försökens summa plus det inlämnade försökets byggkostnad, aldrig lägre än det som står.
create or replace function zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus lämnar in en byggorder';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden ska anges';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas',
         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),
         uppdaterad_at = now()
   where id = p_order and status = 'byggs';
  if not found then
    raise exception 'zeus_spärr: ordern byggs inte';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;
revoke all on function zeus_byggorder_inlamnad(uuid, numeric) from public, anon, authenticated;
grant execute on function zeus_byggorder_inlamnad(uuid, numeric) to service_role;

-- ================================================================ 2. miljöfel

-- Jobben i ett projekts CI som inte är projektets prov (samma som EJ_AVGORANDE_JOBB i cloud/projektpr.py).
create or replace function zeus_ci_miljojobb()
returns text[] language sql immutable set search_path = public as $$
  select array['forhandsvisning']::text[]
$$;
revoke all on function zeus_ci_miljojobb() from public, anon, authenticated, service_role;

-- Är molnets "CI är röd: …" bara miljön? Varje röd rad är ett miljöjobb eller ett jobb som inte kunde starta, eller så
-- kunde CI inte läsas, och minst en sådan rad finns. "avgör inte" och "CI blev inte klar" bortses från; en okänd rad
-- är röd. En kortad text (1 800 tecken, cloud/projektpr.py) är aldrig miljö.
create or replace function zeus_ci_bara_miljo(p_text text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce((
    select count(*) filter (where y.k = 'fel') = 0 and count(*) filter (where y.k = 'miljo') > 0
      from (select case
                     when x ~ '\([^()]*avgör inte\): [a-z_]*$' then 'info'
                     when x ~ '^CI blev inte klar på [0-9]+ minuter$' then 'info'
                     when x = 'CI kunde inte läsas' then 'miljo'
                     when x ~ '^.+: (success|neutral|skipped)$' then 'ok'
                     when x ~ '^.+: [a-z_]+$'
                          and (substring(x from '^(.+): [a-z_]+$') = any (zeus_ci_miljojobb())
                               or substring(x from ': ([a-z_]+)$') = 'startup_failure') then 'miljo'
                     else 'fel' end as k
              from regexp_split_to_table(substring(p_text from '^CI är röd: (.*)$'), '; ') x
             where length(substring(p_text from '^CI är röd: (.*)$')) < 1800) y), false)
$$;
revoke all on function zeus_ci_bara_miljo(text) from public, anon, authenticated, service_role;

-- 203:s funktion. 249: CI-raden prövas för miljö (zeus_ci_bara_miljo), miljömönstren gäller bara molnets egna fel och
-- har fått HTTP 404, GitHub svarade inte, saknade kommandon, behörighet, git och appnyckelns fel.
create or replace function zeus_felsignatur(p_fel text)
returns text language sql immutable set search_path = public as $$
  select case
    when p_fel is null or btrim(p_fel) = '' then 'okant'
    when p_fel ~* 'Förbedömningen' then 'forbedomning'
    when p_fel ~* 'Skyddsregeln' then 'skyddsregel'
    when p_fel ~* 'Stoppad vid kostnadstak' then 'kostnadstak'
    when p_fel ~* 'Stoppad vid tidstak' then 'tidstak'
    when p_fel ~* 'Stoppad vid stegtak' then 'stegtak'
    when p_fel ~* 'tidsgränsen för bygget' then 'tidsgrans'
    when p_fel ~* '(budget_sp|budget tog slut)' then 'budget'
    when p_fel ~* 'max_tokens' then 'avklippt'
    when p_fel ~* '(slutade utan att anropa klar|blev inte klar på [0-9]+ varv)' then 'ingen_klar'
    when p_fel ~* 'byggjournalen' then 'journal'
    when p_fel ~* 'ordern går inte att bygga' then 'blockerad'
    when p_fel ~* 'ändrade inga filer' then 'inga_andringar'
    when p_fel ~* 'CI är röd' then case when zeus_ci_bara_miljo(p_fel) then 'miljo' else 'ci_rod' end
    when p_fel ~ '^(Bygget stoppades: |Körningen avbröts av GitHub|Oväntat fel i byggflödet|Godkänd men )'
         and (p_fel ~* '(växeln HTTP|växeln svarade inte|Oväntat fel|avbröts av GitHub|HTTP 40[134]|kunde inte läsas|GitHub svarade inte|kommandot saknas|command not found|slutkod 127|Permission denied|git (push|clone|fetch) (misslyckades|tog för lång tid))'
              or p_fel ~ '^Bygget stoppades: (signature|app_id|key|org|permissions|repositories|installation)$') then 'miljo'
    else 'ovrigt' end
$$;
revoke all on function zeus_felsignatur(text) from public, anon;
grant execute on function zeus_felsignatur(text) to authenticated, service_role;

-- 203:s funktion. 249: ett underkänt försök med miljöfel räknas inte mot modellen.
create or replace function zeus_forsok_underkant(p_resultat text, p_felsignatur text)
returns boolean language sql immutable set search_path = public as $$
  select (p_resultat = 'underkand' and coalesce(p_felsignatur, '') <> 'miljo')
      or (p_resultat = 'fel' and coalesce(p_felsignatur, '') in ('ingen_klar', 'avklippt', 'journal', 'inga_andringar', 'ci_rod', 'ovrigt',
                                                                  'kostnadstak', 'stegtak'))
$$;
revoke all on function zeus_forsok_underkant(text, text) from public, anon;

-- 187:s vy. 249: en order som underkändes eller stoppades med ett miljöfel räknas inte i ordrar, andel och rättningar,
-- men dess kostnad räknas i kostnad per godkänd.
create or replace view zeus_modell_effektivitet with (security_invoker = true) as
select o.klass, o.bygg_leverantor as leverantor, o.bygg_modell as modell,
       count(*) filter (where not m.miljo) as ordrar,
       count(*) filter (where o.status = 'godkand') as godkanda,
       round(100.0 * count(*) filter (where o.status = 'godkand') / nullif(count(*) filter (where not m.miljo), 0), 1) as andel_godkanda,
       round((avg(o.forsok) filter (where not m.miljo))::numeric, 2) as snitt_rattning,
       round(sum(coalesce(o.kostnad_sek, 0)) / nullif(count(*) filter (where o.status = 'godkand'), 0), 2)
         as kostnad_per_godkand_sek,
       percentile_cont(0.5) within group (order by extract(epoch from (o.uppdaterad_at - o.created_at)))
         as median_sekunder
from zeus_byggorder o
cross join lateral (select o.status <> 'godkand' and zeus_felsignatur(o.utfall) = 'miljo' as miljo) m
where o.status in ('godkand', 'underkand', 'stoppad') and o.bygg_modell is not null
  and (public.is_admin() or zeus_request_role() in ('service_role', ''))
group by o.klass, o.bygg_leverantor, o.bygg_modell;
revoke all on zeus_modell_effektivitet from public, anon;
grant select on zeus_modell_effektivitet to authenticated, service_role;

-- 189:s funktion. 249: en underkänd order med miljöfel ger inget omdöme på växelns anrop.
-- Ett godkänt eller underkänt utfall blir omdömet på orderns egna kodanrop (en gång per anrop, 033).
create or replace function zeus_byggorder_aterkoppla()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  n int := 0;
  v_miljo boolean := new.status = 'underkand' and zeus_felsignatur(new.utfall) = 'miljo';
begin
  if not v_miljo then
    update zeus_vaxel_log set godkand = (new.status = 'godkand')
     where task_id = new.task_id and godkand is null and status <> 'reserverad'
       and klass in ('koda-liten', 'koda-stor');
    get diagnostics n = row_count;
  end if;
  insert into agent_events (task_id, event_type, data)
  values (new.task_id, 'byggorder_aterkoppling', jsonb_build_object(
    'order', new.id, 'status', new.status, 'anrop', n,
    'bygg', new.bygg_leverantor || '/' || new.bygg_modell)
    || case when v_miljo then jsonb_build_object('miljo', true) else '{}'::jsonb end);
  return null;
end $$;
revoke all on function zeus_byggorder_aterkoppla() from public, anon, authenticated, service_role;

-- En rad per plandel och kedja av rättningsordrar (foregaende), från den första ordern i kedjan.
create or replace view zeus_byggorder_delkostnad with (security_invoker = true) as
with recursive kedja as (
  select o.id as rot_order, o.id, 1 as led
    from zeus_byggorder o
   where o.foregaende is null or not exists (select 1 from zeus_byggorder f where f.id = o.foregaende)
  union all
  select k.rot_order, o.id, k.led + 1
    from kedja k join zeus_byggorder o on o.foregaende = k.id
   where k.led < 100
)
select r.project_id, r.plan_id, r.del_nr, k.rot_order,
       (array_agg(o.id order by o.forsok desc, o.created_at desc))[1] as senaste_order,
       (array_agg(o.status order by o.forsok desc, o.created_at desc))[1] as senaste_status,
       count(*)::int as ordrar,
       coalesce(sum(f.forsok), 0)::int as forsok,
       coalesce(sum(f.miljo_forsok), 0)::int as miljo_forsok,
       round(sum(o.budget_sek), 2) as budget_sek,
       round(sum(coalesce(o.kostnad_sek, 0)), 4) as kostnad_sek,
       round(coalesce(sum(f.miljo_kostnad_sek), 0), 4) as miljo_kostnad_sek
  from kedja k
  join zeus_byggorder o on o.id = k.id
  join zeus_byggorder r on r.id = k.rot_order
  left join lateral (select count(*) as forsok, count(*) filter (where x.felsignatur = 'miljo') as miljo_forsok,
                            sum(x.kostnad_sek) filter (where x.felsignatur = 'miljo') as miljo_kostnad_sek
                       from zeus_forsok x where x.order_id = o.id and not x.testfall) f on true
 where public.is_admin() or zeus_request_role() in ('service_role', '')
 group by r.project_id, r.plan_id, r.del_nr, k.rot_order;
revoke all on zeus_byggorder_delkostnad from public, anon, authenticated, service_role;
grant select on zeus_byggorder_delkostnad to authenticated, service_role;

-- ================================================================ 3. bakåt

-- Ordrarnas kostnad blir summan av försöken där den är större, och underkända försök med ci_rod som bara var miljön
-- får miljo. Idempotent; det som ändras sparas i händelsen kostnad_miljo_249.
create or replace function zeus_kostnad_miljo_backfill_249()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_ordrar jsonb;
  v_forsok jsonb;
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  with s as (
    select o.id, o.kostnad_sek as fore, zeus_byggorder_forsok_kostnad(o.id) as efter
      from zeus_byggorder o
     where exists (select 1 from zeus_forsok f where f.order_id = o.id and not f.testfall)
  ), u as (
    update zeus_byggorder o set kostnad_sek = s.efter
      from s where s.id = o.id and coalesce(s.fore, 0) < s.efter
    returning o.id, s.fore, s.efter
  )
  select jsonb_agg(jsonb_build_object('order', u.id, 'fore', u.fore, 'efter', u.efter) order by u.id) into v_ordrar from u;
  perform set_config('zeus.byggorder_fn', v_flagga, true);
  with u as (
    update zeus_forsok f set felsignatur = 'miljo'
     where f.resultat = 'underkand' and f.felsignatur = 'ci_rod'
       and length(f.sammanfattning) < 500 and zeus_ci_bara_miljo(f.sammanfattning)
    returning f.id
  )
  select jsonb_agg(u.id order by u.id) into v_forsok from u;
  if v_ordrar is not null or v_forsok is not null then
    insert into agent_events (event_type, data)
    values ('kostnad_miljo_249', jsonb_build_object('ordrar', coalesce(v_ordrar, '[]'::jsonb),
                                                    'forsok_till_miljo', coalesce(v_forsok, '[]'::jsonb), 'fran', 'ci_rod'));
  end if;
  return jsonb_build_object('ordrar', coalesce(jsonb_array_length(v_ordrar), 0), 'forsok', coalesce(jsonb_array_length(v_forsok), 0));
end $$;
revoke all on function zeus_kostnad_miljo_backfill_249() from public, anon, authenticated, service_role;

select zeus_kostnad_miljo_backfill_249();

-- 209:s självtest, kopierat i sin helhet (lagrad md5 i drift 810924d529011612329a0acd8a267659). 249: provet för avvikelsen väntade
-- att orderns kostnad var det sista försökets (4 kr, -20 % mot planens 5 kr); nu är den summan av försöken.
create or replace function zeus_selftest_tidslinje()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb;
  ide uuid; p uuid; o uuid; tk uuid;
  f1 bigint; f2 bigint;
  sha1 text := repeat('a', 40);
  sha2 text := repeat('b', 40);
  rad record;
  n int;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 20000,
                                  'minuter', 6, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 209: en liten del med en tydlig prognos.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
  falt text[] := array['observation', 'bedomning', 'alternativ', 'beslut', 'atgard', 'resultat', 'nasta_steg', 'mandat'];
begin
  -- 1. Avvikelsen mot prognos.
  test := 'avvikelsen: skillnad, procent och om utfallet ligger inom 25 %';
  ok := zeus_tidslinje_avvikelse(12, 10) = jsonb_build_object('skillnad', 2, 'procent', 20.0, 'inom_25_procent', true)
    and (zeus_tidslinje_avvikelse(13, 10) ->> 'inom_25_procent')::boolean = false
    and (zeus_tidslinje_avvikelse(8, 10) ->> 'procent')::numeric = -20
    and zeus_tidslinje_avvikelse(null, 10) is null and zeus_tidslinje_avvikelse(3, null) is null
    and (zeus_tidslinje_avvikelse(3, 0) -> 'procent') = 'null'::jsonb;
  detalj := null; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget where true;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Tidslinje självtest 209', jsonb_build_object(
      'problem', 'Ägaren ser inte vad Zeus gjorde i efterhand.', 'malgrupp', 'Ägaren',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/209')),
      'konkurrenter', 'Inga', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 209: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, result)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending', 'RÅ-MODELLTEXT-209 som aldrig får synas i tidslinjen')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200, godkand_min = 60 where id = o;  -- 207: tiden är godkänd
    perform set_config('zeus.byggorder_fn', '', true);

    -- Försök 1: förbedömt, CI röd, underkänt. PR och head sparas men delen är inte godkänd.
    v := zeus_byggorder_forbedomning_spara(tk, bed);
    if not coalesce((v ->> 'bygg')::boolean, false) then
      raise exception 'förbedömningen byggde inte: %', v;
    end if;
    f1 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 7.2, 'steg', 9, 'fel', 'Bygget stoppades: CI är röd', 'version', 'abc123 zeus_projektbygge_v1',
             'sammanfattning', 'Skelettet med ett test.', 'pr_nummer', 11, 'head_sha', sha1,
             'tester', jsonb_build_object('grona', 3, 'roda', 1, 'ci_url', 'https://github.com/zeus-projekt/x/commit/' || sha1 || '/checks',
                                          'lage', 'rod', 'okand', 'tas bort')));
    -- Kostnaden ska vara 20 % över prognosen så att avvikelsen går att räkna exakt.
    update zeus_forsok set kostnad_sek = round(prognos_sek * 1.2, 4) where id = f1;
    if (select verifierad_sha from zeus_byggorder where id = o) is not null then
      msg := 'verifierad_sha sattes fast delen inte är godkänd';
    end if;
    -- En hand som försöker sätta verifierad_sha skrivs över av triggern.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set verifierad_sha = sha2 where id = o;
    if msg is null and (select verifierad_sha from zeus_byggorder where id = o) is not null then
      msg := 'verifierad_sha kunde sättas för hand';
    end if;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Försök 2 startar: orderns PR och head töms (försök 1 behåller sina).
    perform zeus_byggorder_starta(o, tk);
    if msg is null and (select coalesce(pr_nummer::text, head_sha, verifierad_sha) from zeus_byggorder where id = o) is not null then
      msg := 'ett nytt försök började med förra försökets PR eller head';
    end if;
    -- Grön CI, granskningen godkänner (som molnet: granskad före loggen), loggen ger head.
    perform zeus_byggorder_inlamnad(o, 4);
    perform zeus_byggorder_granskad(o, true, 'Selftest 209: ordern är uppfylld och CI är grön.');
    f2 := zeus_forsok_logga(tk, jsonb_build_object('resultat', 'godkand', 'leverantor', v ->> 'leverantor', 'modell', v ->> 'modell',
             'minuter', 5, 'steg', 6, 'version', 'abc123 zeus_projektbygge_v1', 'pr_nummer', 12, 'head_sha', sha2,
             'tester', jsonb_build_object('grona', 4, 'roda', 0, 'ci_url', null, 'lage', 'gron')));

    -- 2. sha-fälten och testerna sparas; verifierad_sha är godkända försökets head och är sedan låst.
    if msg is null then
      select x.pr_nummer, x.head_sha, x.verifierad_sha, x.status into rad from zeus_byggorder x where x.id = o;
      if rad.status <> 'godkand' or rad.pr_nummer <> 12 or rad.head_sha <> sha2 or rad.verifierad_sha is distinct from sha2 then
        msg := 'ordern fick fel PR eller sha: ' || row_to_json(rad)::text;
      elsif (select tester from zeus_forsok where id = f1)
              <> jsonb_build_object('grona', 3, 'roda', 1, 'ci_url', 'https://github.com/zeus-projekt/x/commit/' || sha1 || '/checks', 'lage', 'rod')
            or (select pr_nummer || ' ' || head_sha from zeus_forsok where id = f1) <> '11 ' || sha1 then
        msg := 'försöket fick fel tester, PR eller head';
      end if;
    end if;
    if msg is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set head_sha = sha1, verifierad_sha = sha1 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select verifierad_sha || head_sha from zeus_byggorder where id = o) <> sha2 || sha2 then
        msg := 'verifierad sha eller head ändrades efter godkännandet';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'head_sha', 'inte-en-sha'));
        msg := 'en ogiltig head_sha godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr för head_sha: ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'tester', jsonb_build_object('grona', -1)));
        msg := 'ogiltiga tester godtogs';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr för tester: ' || sqlerrm; end if;
      end;
    end if;
    test := 'sha-fälten: PR och head sparas per försök och på ordern; verifierad_sha sätts bara vid godkänt och låses';
    ok := msg is null; detalj := coalesce(msg, 'PR 12, verifierad ' || left(sha2, 7)); return next;

    -- Ett ägarbeslut i projektet.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, rekommendation, risk, alternativ)
    values ('ovrigt', 'Selftest 209: höj budgeten', 'Rekommendation: Ja.' || chr(10) || 'Varför: prov.', 'Budgeten höjs.',
            'Inget händer.', 'stoppvakt', p, 'Ja – höj budgeten', 'Låg risk.', jsonb_build_array('Höj', 'Avbryt'));

    -- 3. Ett försök med förbedömning ger alla åtta fält, i tidsordning med plan, order och beslut.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    select count(*) into n from zeus_projekt_tidslinje(p);
    select * into rad from zeus_projekt_tidslinje(p) z where z.typ = 'forsok' and z.kalla_id = f1::text;
    if rad.typ is null then
      msg := 'försöket saknas i tidslinjen';
    elsif exists (select 1 from unnest(falt) x
                   where jsonb_typeof((to_jsonb(rad)) -> x) is distinct from 'object' or (to_jsonb(rad) -> x) = '{}'::jsonb) then
      msg := 'ett av de åtta fälten saknas: ' || to_jsonb(rad)::text;
    elsif not (rad.bedomning ->> 'forbedomd')::boolean or rad.bedomning ->> 'motivering' not like 'Selftest 209%'
          or rad.beslut ->> 'val' <> (v ->> 'leverantor') || '/' || (v ->> 'modell') or (rad.beslut ->> 'bygg')::boolean is not true
          or rad.atgard ->> 'modell' <> v ->> 'modell' or rad.atgard ->> 'roll' <> 'bygg'
          or (rad.atgard ->> 'pr_nummer')::int <> 11 or rad.atgard ->> 'head_sha' <> sha1
          or rad.atgard ->> 'version' <> 'abc123 zeus_projektbygge_v1' or rad.atgard -> 'verifierad_sha' <> 'null'::jsonb
          or (rad.resultat #>> '{tester,roda}')::int <> 1 or rad.resultat ->> 'utfall' <> 'fel'
          or (rad.resultat ->> 'minuter')::numeric <> 7.2
          or rad.nasta_steg ->> 'regel' is null or jsonb_typeof(rad.nasta_steg -> 'faktiskt') <> 'object'
          or rad.mandat ->> 'autonomi' not in ('A', 'B', 'C') or (rad.mandat #>> '{tak,sek}') is null
          or (rad.mandat ->> 'budget_kvar_sek') is null or jsonb_typeof(rad.alternativ -> 'kostnad_per_niva') <> 'object' then
      msg := 'försöksraden har fel innehåll: ' || to_jsonb(rad)::text;
    elsif not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'forsok' and z.kalla_id = f2::text
                        and z.atgard ->> 'verifierad_sha' = sha2 and z.resultat ->> 'utfall' = 'godkand') then
      msg := 'det godkända försöket visar inte verifierad sha';
    elsif (select count(distinct z.typ) from zeus_projekt_tidslinje(p) z) <> 4 then
      msg := 'tidslinjen saknar planversion, byggorder, försök eller ägarbeslut';
    elsif exists (select 1 from (select z.tid, lag(z.tid) over (order by z.steg_nr) as fore from zeus_projekt_tidslinje(p) z) x
                   where x.tid < x.fore) then
      msg := 'stegen är inte i tidsordning';
    elsif exists (select 1 from zeus_projekt_tidslinje(p) z where to_jsonb(z)::text like '%RÅ-MODELLTEXT-209%'
                                                                  or to_jsonb(z)::text like '%CI är röd%') then
      msg := 'tidslinjen visar rå modelltext eller felmeddelanden';
    end if;
    test := 'ett steg med förbedömning och försök ger alla åtta fält, i tidsordning med plan, order och beslut';
    ok := msg is null; detalj := coalesce(msg, n || ' steg'); return next;

    -- 4. Avvikelsen mot prognos räknas för försöket.
    msg := null;
    if (rad.resultat #>> '{avvikelse,kostnad,procent}')::numeric <> 20
       or (rad.resultat #>> '{avvikelse,kostnad,skillnad}')::numeric
          <> round((rad.resultat ->> 'kostnad_sek')::numeric - (rad.resultat ->> 'prognos_sek')::numeric, 2)
       or (rad.resultat #>> '{avvikelse,kostnad,inom_25_procent}')::boolean is not true
       or (rad.resultat #>> '{avvikelse,minuter,skillnad}')::numeric <> round(7.2 - (rad.resultat ->> 'prognos_min')::numeric, 2) then
      msg := 'avvikelsen är fel: ' || (rad.resultat -> 'avvikelse')::text;
    end if;
    -- 249: orderns kostnad är summan av försöken (försök 1 plus inlämningens 4 kr, eller summan om den är större),
    -- inte bara det sista försöket; avvikelsen mot planens 5 kr räknas på den.
    if msg is null and (select kostnad_sek from zeus_byggorder where id = o)
                       is distinct from greatest(zeus_byggorder_forsok_kostnad(o), (select kostnad_sek from zeus_forsok where id = f1) + 4) then
      msg := 'orderns kostnad är inte summan av försöken (249)';
    elsif msg is null and not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'byggorder'
                                     and (z.resultat #>> '{avvikelse,procent}')::numeric
                                         = round(100 * ((select kostnad_sek from zeus_byggorder where id = o) - 5) / 5, 1)
                                     and (z.resultat ->> 'prognos_sek')::numeric = 5) then
      msg := 'orderns avvikelse räknas inte mot planens uppskattning';
    end if;
    test := 'avvikelsen mot prognos räknas för försökets kostnad och tid och för orderns kostnad mot planen';
    ok := msg is null; detalj := coalesce(msg, (rad.resultat #>> '{avvikelse,kostnad,procent}') || ' %'); return next;

    -- 5. Bara ägaren.
    msg := null;
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}', true);
    begin
      perform zeus_projekt_tidslinje(p);
      msg := 'en annan användare fick läsa tidslinjen';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      begin
        perform zeus_projekt_tidslinje(gen_random_uuid());
        msg := 'ett okänt projekt gav ingen spärr';
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := 'fel spärr för okänt projekt: ' || sqlerrm; end if;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'bara ägaren läser tidslinjen; en annan användare och ett okänt projekt nekas';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 6. Rättigheter.
  test := 'rättigheter: bara inloggade når tidslinjen (ägaren i funktionen); avvikelsen och triggern är interna';
  ok := has_function_privilege('authenticated', 'zeus_projekt_tidslinje(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_tidslinje(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_tidslinje(uuid)', 'execute')
    and (select prosecdef from pg_proc where oid = 'zeus_projekt_tidslinje(uuid)'::regprocedure)
    and not has_function_privilege('authenticated', 'zeus_tidslinje_avvikelse(numeric,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_verifierad()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_forsok_logga(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_forsok_logga(uuid,jsonb)', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_tidslinje() from public, anon, authenticated;
grant execute on function zeus_selftest_tidslinje() to service_role;

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_kostnad_miljo_249();  Allt rullas tillbaka (zeus_selftest_rollback).
-- Fall: 1 CI-raden (bara förhandsvisningen, CI kunde inte läsas, inte startat ⇒ miljo; prov rött, okänd rad, väntan,
-- ingen CI, kortad text ⇒ ci_rod), 2 molnets övriga miljöfel, granskarens fria text är aldrig miljo och 203:s fall
-- håller, 3 underkänt med miljo räknas inte, 4 orderns kostnad är summan av försöken (inlämningen och triggern,
-- provuppgifter räknas inte), 5 delens kedja och återkopplingen utan omdöme vid miljöfel, 6 andelen godkända, trappan
-- och effektiviteten bortser från miljöfel men räknar kostnaden, 7 bakåt (kostnad och signatur, idempotent, sänker
-- inget, kortad text orörd), 8 rättigheter.
create or replace function zeus_selftest_kostnad_miljo_249()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; ide uuid; p uuid; o uuid; o2 uuid; tk uuid; f7 bigint; f8 bigint; f9 bigint;
  msg text; e record; d record;
  mod text := 'selftest-249-modell';
  ci_fv text := 'CI är röd: Växeln (Edge Function): success; Kommandobryggans klienttester: success; Migrationer och självtester (Postgres 16 med Supabase-stubbar): success; Kontrakt, Sites, databas och worker: success; forhandsvisning: failure';
  ci_test text := 'CI är röd: test: failure; Vercel Preview Comments (vercel, avgör inte): success; Vercel (status, avgör inte): failure';
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. CI-raden.
  msg := null;
  if zeus_felsignatur(ci_fv) <> 'miljo' then msg := 'bara förhandsvisningen röd ger ' || zeus_felsignatur(ci_fv);
  elsif zeus_felsignatur(ci_test) <> 'ci_rod' then msg := 'testet rött ger ' || zeus_felsignatur(ci_test);
  elsif zeus_felsignatur('CI är röd: forhandsvisning: failure; test: failure') <> 'ci_rod' then msg := 'förhandsvisning och test röda är miljö';
  elsif zeus_felsignatur('CI är röd: CI kunde inte läsas; CI blev inte klar på 10 minuter') <> 'miljo' then msg := 'CI som inte kunde läsas är inte miljö';
  elsif zeus_felsignatur('CI är röd: build: startup_failure; forhandsvisning (inte obligatorisk, avgör inte): failure') <> 'miljo' then msg := 'ett jobb som inte startade är inte miljö';
  elsif zeus_felsignatur('CI är röd: test: in_progress; CI blev inte klar på 10 minuter') <> 'ci_rod' then msg := 'ett prov som inte blev klart är miljö';
  elsif zeus_felsignatur('CI är röd: projektet har ingen CI som kördes på PR:en') <> 'ci_rod' then msg := 'ingen CI är miljö';
  elsif zeus_felsignatur('CI är röd: forhandsvisning: failure; okänd rad') <> 'ci_rod' then msg := 'en okänd rad räknas inte som röd';
  elsif zeus_felsignatur('CI är röd: forhandsvisning: failure' || repeat('; a: success', 160)) <> 'ci_rod' then msg := 'en kortad text klassas som miljö';
  elsif zeus_felsignatur('CI är röd: test: success; Vercel (status, avgör inte): failure') <> 'ci_rod' then msg := 'bara information ger miljö';
  end if;
  test := 'CI-raden: bara förhandsvisningen, oläst CI eller ett jobb som inte startade är miljö; prov, okänt, väntan och kortat är ci_rod';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Molnets övriga miljöfel; granskarens fria text aldrig; 203:s fall håller.
  msg := null;
  if zeus_felsignatur('Bygget stoppades: PR:en kunde inte öppnas (HTTP 404)') <> 'miljo' then msg := 'HTTP 404';
  elsif zeus_felsignatur('Godkänd men PR #5 kunde inte mergas (HTTP 403); ordern görs om mot aktuell main.') <> 'miljo' then msg := 'merge 403';
  elsif zeus_felsignatur('Godkänd men PR #5 kunde inte mergas (HTTP 405); ordern görs om mot aktuell main.') <> 'ovrigt' then msg := 'merge 405 är miljö';
  elsif zeus_felsignatur('Bygget stoppades: GitHub svarade inte') <> 'miljo' then msg := 'GitHub svarade inte';
  elsif zeus_felsignatur('Bygget stoppades: kommandot saknas') <> 'miljo' then msg := 'kommandot saknas';
  elsif zeus_felsignatur('Bygget stoppades: permissions') <> 'miljo' then msg := 'appnyckelns behörighet';
  elsif zeus_felsignatur('Bygget stoppades: git push misslyckades: remote: Permission denied') <> 'miljo' then msg := 'git push';
  elsif zeus_felsignatur('Bygget stoppades: växeln HTTP 403 : x') <> 'miljo' then msg := '203: växeln HTTP';
  elsif zeus_felsignatur('Körningen avbröts av GitHub.') <> 'miljo' then msg := 'runnern försvann';
  elsif zeus_felsignatur('Oväntat fel i byggflödet: KeyError') <> 'miljo' then msg := 'oväntat fel';
  elsif zeus_felsignatur('Bygget stoppades: tidsgränsen för bygget') <> 'tidsgrans' then msg := '203: tidsgränsen';
  elsif zeus_felsignatur('Bygget stoppades: byggaren slutade utan att anropa klar') <> 'ingen_klar' then msg := '203: ingen klar';
  elsif zeus_felsignatur('Filen kunde inte läsas av sidan och API:t svarar HTTP 403; klart-när 2 saknas.') <> 'ovrigt' then msg := 'granskarens text blev miljö';
  elsif zeus_felsignatur('Bygget stoppades: provet npm test gick inte igenom (slutkod 1): assert') <> 'ovrigt' then msg := 'ett rött prov är miljö';
  end if;
  test := 'molnets miljöfel (HTTP 401/403/404, GitHub, kommandon, nyckel, runnern) är miljo; granskarens text och röda prov aldrig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Underkänt med miljöfel räknas inte mot modellen.
  test := 'underkänt med miljo räknas inte mot modellen; underkänt annars och fel som förut';
  ok := not zeus_forsok_underkant('underkand', 'miljo') and zeus_forsok_underkant('underkand', 'ci_rod')
    and zeus_forsok_underkant('underkand', null) and not zeus_forsok_underkant('fel', 'miljo')
    and zeus_forsok_underkant('fel', 'ci_rod') and not zeus_forsok_underkant('fel', 'tidsgrans')
    and not zeus_forsok_underkant('godkand', null);
  detalj := null; return next;

  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Kostnad och miljöfel självtest 249', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/249')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 249: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 30, p, 'bygg', 'running')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 30, klass = 'koda-stor', bygg_leverantor = 'anthropic',
                              bygg_modell = mod, kostnad_sek = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Två klara kodanrop för uppdraget (växelns väg, som 204:s prov): de får inget omdöme vid ett miljöfel.
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
    values ((select id from zeus_workspaces where slug = 'projekt'), tk, 'koda-stor', 'anthropic', 'claude-sonnet-5-5', 0.5, 'selftest-249-a'),
           ((select id from zeus_workspaces where slug = 'projekt'), tk, 'koda-stor', 'anthropic', 'claude-sonnet-5-5', 0.5, 'selftest-249-b');
    update zeus_vaxel_log set status = 'klar' where task_id = tk;

    -- 4. Orderns kostnad är summan av försöken: 3,0 (fel, miljöfel) + 4,5 (underkänt) = 7,5; en provuppgift räknas
    --    inte; inlämningen med 2,0 kr ger 9,5 kr; försöket som loggas efteråt (2,2 kr) ger summan 9,7 kr.
    msg := null;
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
    values (p, o, tk, 'bygg', 2, 'anthropic', mod, 3.0, 5, 'fel', 'miljo'),
           (p, o, tk, 'bygg', 2, 'anthropic', mod, 4.5, 5, 'underkand', 'ci_rod');
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, testfall)
    values (p, o, tk, 'bygg', 2, 'anthropic', mod || '-prov', 50, 5, 'godkand', true);
    if (select kostnad_sek from zeus_byggorder where id = o) is distinct from 7.5 then
      msg := 'två försök gav ' || coalesce((select kostnad_sek from zeus_byggorder where id = o)::text, 'null') || ' kr, väntade 7,5';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_inlamnad(o, 2.0);
    if msg is null and (select kostnad_sek from zeus_byggorder where id = o) is distinct from 9.5 then
      msg := 'inlämningen gav ' || (select kostnad_sek from zeus_byggorder where id = o) || ' kr, väntade 9,5';
    end if;
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur)
    values (p, o, tk, 'bygg', 2, 'anthropic', mod, 2.2, 5, 'underkand', zeus_felsignatur(ci_fv));
    if msg is null and (select kostnad_sek from zeus_byggorder where id = o) is distinct from 9.7 then
      msg := 'det loggade försöket gav ' || (select kostnad_sek from zeus_byggorder where id = o) || ' kr, väntade 9,7';
    elsif msg is null and (select status from zeus_byggorder where id = o) <> 'granskas' then
      msg := 'triggern ändrade orderns status';
    end if;
    test := 'orderns kostnad är summan av försöken: inlämningen och varje loggat försök, inte provuppgifter';
    ok := msg is null; detalj := coalesce(msg, '9,7 kr'); return next;

    -- 5. Granskningen underkänner med bara förhandsvisningen röd: rättningsorder, inget omdöme på växelns anrop
    --    (miljo true, anrop 0). Rättningen kostar 1,0 + 0,5 kr; delens kedja är två ordrar och 11,2 kr.
    msg := null;
    r := zeus_byggorder_granskad(o, false, ci_fv);
    o2 := (r ->> 'rattning')::uuid;
    if o2 is null then
      msg := 'ingen rättningsorder: ' || r::text;
    else
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set klass = 'koda-stor', bygg_leverantor = 'anthropic', bygg_modell = mod where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat)
      values (p, o2, 'bygg', 2, 'anthropic', mod, 1.0, 5, 'godkand'),
             (p, o2, 'bygg', 2, 'anthropic', mod, 0.5, 5, 'godkand');
      select * into e from agent_events where event_type = 'byggorder_aterkoppling' and data ->> 'order' = o::text order by id desc limit 1;
      select * into d from zeus_byggorder_delkostnad where rot_order = o;
      if e.id is null or (e.data ->> 'miljo') is distinct from 'true' or (e.data ->> 'anrop')::int <> 0
         or (select count(*) from zeus_vaxel_log where task_id = tk and godkand is null) <> 2 then
        msg := 'återkopplingen: ' || coalesce(e.data::text, 'ingen händelse');
      elsif d.rot_order is null then
        msg := 'delen saknas i zeus_byggorder_delkostnad';
      elsif d.ordrar <> 2 or d.forsok <> 5 or d.miljo_forsok <> 2 or d.kostnad_sek <> 11.2 or d.miljo_kostnad_sek <> 5.2
            or d.senaste_order <> o2 or d.del_nr <> 1 or d.project_id <> p then
        msg := 'delen: ' || row_to_json(d)::text;
      end if;
    end if;
    test := 'delens kedja av rättningsordrar summeras; underkänt med miljöfel ger inget omdöme på växelns anrop';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Statistiken: andelen godkända räknar 4,5 (ci_rod), 1,0 och 0,5 (godkända) = 2/3, inte miljöfelen; trappan
    --    står kvar (ett misslyckat på steg 2); effektiviteten räknar inte den underkända ordern med miljöfel men dess
    --    kostnad (9,7 + 1,5 kr per godkänd order).
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand', utfall = 'Godkänd av granskaren.' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    select * into e from zeus_modell_effektivitet x where x.leverantor = 'anthropic' and x.modell = mod and x.klass = 'koda-stor';
    if round(zeus_modell_andel_godkanda('anthropic', mod, 'bygg'), 3) is distinct from 0.667 then
      msg := 'andelen godkända är ' || coalesce(zeus_modell_andel_godkanda('anthropic', mod, 'bygg')::text, 'null');
    elsif zeus_byggorder_trappsteg(o, 1) <> 1 then
      msg := 'trappan gick till steg ' || zeus_byggorder_trappsteg(o, 1);
    elsif e.ordrar is distinct from 1::bigint or e.godkanda is distinct from 1::bigint or e.andel_godkanda is distinct from 100.0
          or e.kostnad_per_godkand_sek is distinct from 11.20 then
      msg := 'effektiviteten: ' || coalesce(row_to_json(e)::text, 'ingen rad');
    end if;
    test := 'andelen godkända, trappan och effektiviteten bortser från miljöfel men räknar deras kostnad';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Bakåt: en order med för låg kostnad får summan, en högre sänks inte; ci_rod med bara förhandsvisningen blir
    --    miljo, ett rött prov och en motivering på 500 tecken (kan vara kortad) står kvar. En andra körning ändrar
    --    inget och loggar inget.
    msg := null;
    insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning)
    values (p, o2, 'bygg', 2, 'anthropic', mod, 0, 5, 'underkand', 'ci_rod', ci_fv) returning id into f7;
    insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning)
    values (p, o2, 'bygg', 2, 'anthropic', mod, 0, 5, 'underkand', 'ci_rod', ci_test) returning id into f8;
    insert into zeus_forsok (project_id, order_id, uppgiftstyp, niva, provider, model, kostnad_sek, minuter, resultat, felsignatur, sammanfattning)
    values (p, o2, 'bygg', 2, 'anthropic', mod, 0, 5, 'underkand', 'ci_rod', ci_fv || '; ' || repeat('b', 500 - length(ci_fv) - 11) || ': success') returning id into f9;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set kostnad_sek = 1 where id = o;
    update zeus_byggorder set kostnad_sek = 99 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_kostnad_miljo_backfill_249();
    if (select kostnad_sek from zeus_byggorder where id = o) <> 9.7 then
      msg := 'ordern fick ' || (select kostnad_sek from zeus_byggorder where id = o) || ' kr, väntade 9,7';
    elsif (select kostnad_sek from zeus_byggorder where id = o2) <> 99 then
      msg := 'en högre kostnad sänktes';
    elsif (select felsignatur from zeus_forsok where id = f7) <> 'miljo' then
      msg := 'förhandsvisningen blev inte miljo';
    elsif (select felsignatur from zeus_forsok where id = f8) <> 'ci_rod' or (select felsignatur from zeus_forsok where id = f9) <> 'ci_rod' then
      msg := 'ett rött prov eller en kortad motivering blev miljo';
    elsif (r ->> 'ordrar')::int < 1 or (r ->> 'forsok')::int < 1
          or not exists (select 1 from agent_events x where x.event_type = 'kostnad_miljo_249'
                           and x.data -> 'forsok_till_miljo' @> to_jsonb(f7)
                           and x.data -> 'ordrar' @> jsonb_build_array(jsonb_build_object('order', o, 'fore', 1)))
    then
      msg := 'händelsen saknar det som ändrades: ' || r::text;
    else
      select count(*) into f8 from agent_events where event_type = 'kostnad_miljo_249';
      r := zeus_kostnad_miljo_backfill_249();
      if (r ->> 'ordrar')::int <> 0 or (r ->> 'forsok')::int <> 0
         or (select count(*) from agent_events where event_type = 'kostnad_miljo_249') <> f8 then
        msg := 'en andra körning ändrade eller loggade: ' || r::text;
      end if;
    end if;
    test := 'bakåt: kostnaden blir summan (aldrig lägre), ci_rod som bara var miljön blir miljo; idempotent och loggat';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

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

  -- 8. Rättigheter: inget nytt för API-rollerna utom vyn för ägaren och Zeus.
  test := 'rättigheter: API-rollerna når inte summan, klassningen eller bakåtfyllnaden; vyn bara för ägaren och Zeus';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forsok_kostnad(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_forsok_byggorder_kostnad()', 'execute')
    and not has_function_privilege('service_role', 'zeus_ci_bara_miljo(text)', 'execute')
    and not has_function_privilege('anon', 'zeus_ci_miljojobb()', 'execute')
    and not has_function_privilege('service_role', 'zeus_kostnad_miljo_backfill_249()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kostnad_miljo_backfill_249()', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_aterkoppla()', 'execute')
    and not has_function_privilege('anon', 'zeus_felsignatur(text)', 'execute')
    and not has_function_privilege('anon', 'zeus_forsok_underkant(text,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_inlamnad(uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_inlamnad(uuid,numeric)', 'execute')
    and not has_table_privilege('anon', 'zeus_byggorder_delkostnad', 'select')
    and has_table_privilege('authenticated', 'zeus_byggorder_delkostnad', 'select')
    and has_table_privilege('service_role', 'zeus_byggorder_delkostnad', 'select')
    and not has_table_privilege('authenticated', 'zeus_byggorder_delkostnad', 'insert')
    and (select reloptions from pg_class where oid = 'zeus_byggorder_delkostnad'::regclass) @> array['security_invoker=true'];
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_kostnad_miljo_249() from public, anon, authenticated, service_role;
