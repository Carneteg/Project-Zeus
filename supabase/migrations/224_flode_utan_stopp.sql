-- 224: ett godkänt byggplan bygger utan att fastna (Tobias 2026-11-05: "ja bygg 224").
--
-- Läget 2026-11-05: byggplan v5 (fem delar i sites-admin/) är godkänd men ingenting byggs.
--   a) Varje del frågar ägaren om tiden (207, fragat_av tidsestimat: "Del 1 väntar på ditt ja till tiden",
--      cirka 5 min och 3,9 kr) innan den byggs, fast ägaren redan sagt ja till planen.
--   b) Sökvägsspärren (212) räknar varje öppen order som innehavare av sina sökvägar, även en planerad order vars
--      byggare stoppade ("byggaren stoppade: ordern går inte att bygga"). En fastnad del stoppar alla andra.
--   c) Del 1–3 har alla sites-admin/v3/index.html i sina sökvägar. Filen genereras (node sites-admin/build.mjs ur
--      sites-admin/v3/src/**), så delarna krockar alltid och körs en i taget.
--
-- 1. Tiden ingår i planens ja. zeus_byggorder_forbedomning_spara är 210:s funktion, kopierad i sin helhet.
--    Tillägget (märkt 224): en order i en godkänd plan får den väntade tiden som godkänd tid (godkand_min) utan
--    en egen fråga, när tiden är högst bygge.tid_auto_max_min (ny, standard 30 min, 0 = av) och den väntade
--    kostnaden ryms i orderns återstående budget. Händelsen byggorder_tid_auto loggas. Annars frågar Zeus precis
--    som i 207. Den godkända tiden är minst 10 min men aldrig mer än bygge.tid_auto_max_min. En tid som ägaren själv har godkänt (210:s val eller ett ja på
--    207:s fråga) höjs aldrig automatiskt; är den för kort frågar Zeus som i 207. En väntande fråga om tiden för
--    ordern blir inaktuell (zeus_agarbeslut_verkstall), så att ett sent ja inte ändrar den godkända tiden.
-- 2. En vilande order håller inte sina sökvägar. zeus_byggorder_vilar(order): planerad order vars uppdrag ligger
--    i felkön (failed, i_felko) med felet "Bygget stoppades: byggaren stoppade" (cloud/projektbygge.py, verktyget
--    blockerad). zeus_byggorder_nasta är 212:s funktion, kopierad i sin helhet; tillägget är att en vilande
--    order inte räknas i sökvägsspärren, i antalet öppna ordrar eller i regeln att en stor order kör ensam.
--    Beroenden ändras inte: en del som beror på den vilande delen väntar som förut.
--    Inget omförsök i slinga: 197:s självläkning kör bara igen fel som zeus_sjalv_fel känner igen (byggaren
--    slutade utan klar, varven, tidsgränsen), och 199:s modellbyte hoppar över "ordern går inte att bygga".
--    Stoppvakten (197/210, del a) frågar ägaren en gång per felkötillfälle med rekommendationen nej. Bara
--    ägarens ja (Kör igen) gör uppdraget pending igen; då är ordern inte vilande längre och håller sina sökvägar.
--    zeus_moln_nasta_bygge är 212:s funktion, kopierad i sin helhet. Tilläggen: en order startar inte medan en
--    annan order i projektet byggs, granskas eller har en aktiv körning och sökvägarna krockar eller någon av
--    dem är större än bygge.order_max_sek (212:s "en stor order kör ensam" gäller även en vilande stor order som
--    körs igen), och ett omförsök (order med uppdrag) startar inte när cellens budget är överbokad
--    (zeus_byggplan_kvar < 0, t.ex. när syskon har förbrukat budgeten medan ordern vilade). Urvalet prövar också
--    212:s gränser för samtidiga byggkörningar (per projekt och globalt), eftersom en vilande order som körs igen
--    kan ge projektet fler öppna ordrar än gränsen; då väljs ingen order i stället för att triggern kastar.
-- 3. Genererade filer krockar aldrig. bygge.genererade_sokvagar (ny, text, kommaseparerad, standard
--    "sites-admin/v3/index.html"). zeus_byggsokvagar_krock är 212:s funktion, kopierad i sin helhet; tillägget
--    är att en sökväg i listan inte jämförs. Den läser nu en inställning och är därför stable i stället för
--    immutable. Självbygget (cloud/sjalvbygge.py) bygger om sidan med node sites-admin/build.mjs i sandlådan
--    före --check när en ändring rör sites-admin/, och cloud/projektpr.py tar med den ombyggda filen i commit.
--    Två parallella PR:er som båda ändrar sites-admin/v3/index.html får en konflikt i den genererade filen. Den
--    löses alltid genom ombyggnad: ta main:s version av src/ plus grenens ändringar och kör
--    node sites-admin/build.mjs, redigera aldrig filen för hand. CI (build.mjs --check) nekar en hopslagen fil
--    som inte är byggd från src/. Konflikten löses alltså först vid merge och kräver en ombyggnad där.
--    Inställningen gäller hela portföljen (alla projekt) och jämför exakta sökvägar: inga mönster, och en
--    mapp (t.ex. sites-admin/v3/) krockar som förut med sina källfiler. zeus_byggsokvagar_genererade läses
--    bara av Zeus egna funktioner och är stängd för API-rollerna.
-- 4. zeus_selftest_flode_224(): prov för alla tre (positiva och negativa) i en återrullad transaktion.
--    207:s självtest (zeus_selftest_tidsestimat) prövar ägarens fråga om tiden; det kopieras i sin helhet med en
--    rad till som slår av bygge.tid_auto_max_min inom provets transaktion, och det tidigare försökets modellnamn
--    är en platshållare. Inget annat ändras i det.
--
-- Ingen ny security definer som authenticated kan köra. Inga befintliga data ändras; två inställningar läggs till.

-- ================================================================ inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.tid_auto_max_min', '30', '30', 'heltal', 0, 180, null, 'min',
   'En byggorder i en godkänd plan får sin väntade tid godkänd utan egen fråga upp till så här många minuter, om kostnaden ryms i orderns budget (224). Längre tid frågar dig som förut. 0 = fråga alltid.'),
  ('bygge.genererade_sokvagar', '"sites-admin/v3/index.html"', '"sites-admin/v3/index.html"', 'text', null, null,
   '^[A-Za-z0-9_./,-]*$', null,
   'Genererade filer (kommaseparerade) som aldrig ger en sökvägskrock mellan byggordrar (224). De byggs om ur sin källa; en konflikt löses genom ombyggnad.')
on conflict (nyckel) do nothing;

-- ================================================================ 3. genererade filer

create or replace function zeus_byggsokvagar_genererade()
returns text[] language sql stable set search_path = public as $$
  select coalesce(array(select btrim(x)
                          from unnest(string_to_array(coalesce(zeus_installning('bygge.genererade_sokvagar') #>> '{}', ''), ',')) x
                         where btrim(x) <> ''), array[]::text[])
$$;
-- Bara Zeus egna funktioner (security definer) läser listan; Kommandobryggan läser inställningen direkt.
revoke all on function zeus_byggsokvagar_genererade() from public, anon, authenticated;

-- 212:s funktion, kopierad i sin helhet; tillägget (224) är att en genererad fil aldrig jämförs.
create or replace function zeus_byggsokvagar_krock(p_a text[], p_b text[])
returns boolean language sql stable set search_path = public as $$
  select exists (
    select 1 from unnest(coalesce(p_a, array[]::text[])) a
    cross join unnest(coalesce(p_b, array[]::text[])) b
    cross join lateral (select zeus_byggsokvag_prefix(a) ap, zeus_byggsokvag_prefix(b) bp) p
    cross join (select zeus_byggsokvagar_genererade() g) x  -- 224
    where a <> all (x.g) and b <> all (x.g)  -- 224: en genererad fil krockar aldrig
      and (a = b
       or (right(p.ap, 1) = '/' and p.bp like p.ap || '%')
       or (right(p.bp, 1) = '/' and p.ap like p.bp || '%')
       or ((position('*' in a) > 0 or position('?' in a) > 0 or position('[' in a) > 0)
           and p.bp like p.ap || '%')
       or ((position('*' in b) > 0 or position('?' in b) > 0 or position('[' in b) > 0)
           and p.ap like p.bp || '%'))
  )
$$;

-- ================================================================ 2. en vilande order håller inte sina sökvägar

-- Planerad order vars senaste försök stoppades av byggaren: ordern går inte att bygga som den står. Uppdraget
-- ligger i felkön tills ägaren svarar (Kör igen eller Avfärda).
create or replace function zeus_byggorder_vilar(p_order uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_byggorder o join agent_tasks t on t.id = o.task_id
                  where o.id = p_order and o.status = 'planerad'
                    and t.status = 'failed' and coalesce(t.i_felko, false)
                    and coalesce(t.error, '') like 'Bygget stoppades: byggaren stoppade%')
$$;
revoke all on function zeus_byggorder_vilar(uuid) from public, anon, authenticated, service_role;

-- 212:s funktion, kopierad i sin helhet; tilläggen (224) är att en vilande order inte räknas.
create or replace function zeus_byggorder_nasta(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_id uuid;
  v_max int := coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2);
  v_order_max numeric := coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100);
  v_oppna int;
begin
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand' for update;
  if pl.id is null then return null; end if;
  if zeus_projekt_pausar(p_projekt) then return null; end if;
  -- Ett stopp kräver ägarbeslut. Ingen oberoende del får fortsätta innan stoppet är löst.
  if exists (select 1 from zeus_byggorder where plan_id = pl.id and status = 'stoppad') then return null; end if;
  select count(*) into v_oppna from zeus_byggorder where project_id = p_projekt
   and status in ('planerad', 'byggs', 'granskas') and not zeus_byggorder_vilar(id);  -- 224
  if v_oppna >= v_max then return null; end if;
  -- En större order är tillåten, men kör alltid ensam i projektet.
  if exists (select 1 from zeus_byggorder where project_id = p_projekt
              and status in ('planerad', 'byggs', 'granskas') and budget_sek > v_order_max
              and not zeus_byggorder_vilar(id)) then  -- 224
    return null;
  end if;

  select x into d from jsonb_array_elements(pl.delar) x
   where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
                      and o.del_nr = (x ->> 'nr')::int
                      and o.status in ('planerad', 'byggs', 'granskas', 'godkand', 'stoppad'))
     and zeus_byggdel_beroenden_klara(pl.id, x)
     and (x ->> 'uppskattad_sek')::numeric <= zeus_byggplan_kvar(p_projekt)
     and (v_oppna = 0 or (x ->> 'uppskattad_sek')::numeric <= v_order_max)
     and not exists (
       select 1 from zeus_byggorder o
        where o.project_id = p_projekt and o.status in ('planerad', 'byggs', 'granskas')
          and not zeus_byggorder_vilar(o.id)  -- 224: en order som byggaren stoppade håller inte sina sökvägar
          and zeus_byggsokvagar_krock(o.sokvagar,
              array(select jsonb_array_elements_text(x -> 'sokvagar'))))
   order by (x ->> 'nr')::int limit 1;
  if d is null then return null; end if;
  v_nr := (d ->> 'nr')::int;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
  values (pl.id, p_projekt, v_nr, d ->> 'titel', d ->> 'mal',
          array(select jsonb_array_elements_text(d -> 'klart_nar')),
          array(select jsonb_array_elements_text(d -> 'sokvagar')),
          (d ->> 'uppskattad_sek')::numeric)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return v_id;
end $$;
revoke all on function zeus_byggorder_nasta(uuid) from public, anon, authenticated, service_role;

-- 212:s urval, kopierat i sin helhet; tillägget (224) är sökvägsspärren mot ordrar som byggs, granskas eller körs.
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and ((not i.sjalv and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug))
        or (i.sjalv and i.repo = 'Carneteg/Project-Zeus'
            and coalesce((zeus_installning('sjalvbygge.pa') #>> '{}')::boolean, false)))
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    and o.bygg_modell is not null and o.granskare_modell is not null
    and zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
    and zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and a.bygg_leverantor = o.bygg_leverantor
         and (a.status in ('byggs', 'granskas') or k.id is not null))
    -- 224: en order startar inte medan en annan order i projektet byggs, granskas eller har en aktiv körning och
    -- sökvägarna krockar, eller någon av de två är större än bygge.order_max_sek (212: en stor order kör ensam).
    -- Det fångar en vilande order som ägaren kör igen efter att ett syskon har startat.
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
       where a.project_id = o.project_id and a.id <> o.id
         and (a.status in ('byggs', 'granskas') or k.id is not null)
         and (zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)
              or greatest(a.budget_sek, o.budget_sek) > coalesce((zeus_installning('bygge.order_max_sek') #>> '{}')::numeric, 100)))
    -- 224: 212:s gränser för samtidiga byggkörningar per projekt och globalt prövas redan i urvalet. En vilande
    -- order räknas inte som öppen i zeus_byggorder_nasta, så projektet kan ha fler öppna ordrar än gränsen; utan
    -- villkoret skulle insert-triggern zeus_moln_z_parallel_guard kasta och stoppa hela svepet (zeus_parallelbygge_fyll).
    and (select count(*) from zeus_moln_korningar k join zeus_byggorder b on b.id = k.byggorder_id
          where k.status in ('begard', 'startad') and b.project_id = o.project_id)
        < coalesce((zeus_installning('bygge.max_parallel_per_project') #>> '{}')::int, 2)
    and (select count(*) from zeus_moln_korningar k where k.status in ('begard', 'startad') and k.byggorder_id is not null)
        < coalesce((zeus_installning('bygge.max_parallel_globalt') #>> '{}')::int, 4)
    and case when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
             else t.status = 'pending' and not coalesce(t.i_felko, false)
              and zeus_byggplan_kvar(o.project_id) >= 0  -- 224: ett omförsök startar inte när cellens budget är överbokad
              and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
              and not exists (select 1 from zeus_moln_korningar k where k.task_id = t.id and k.forsok = t.forsok
                               and not zeus_moln_omforsokbar(k.orsak)
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  order by o.created_at limit 1
$$;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;

-- ================================================================ 1. tiden ingår i planens ja (210:s funktion, 224)
-- Kopierad i sin helhet från 210. Tillägget (märkt 224) står före 207:s fråga om tiden.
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
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
  select * into o from zeus_byggorder where task_id = p_task and status in ('planerad', 'byggs') for update;
  if o.id is null then
    raise exception 'zeus_spärr: uppdraget har ingen order som planeras eller byggs';
  end if;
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
  v_steg := zeus_byggorder_trappsteg(o.id, v_niva);
  -- Kostnad per nivå: billigaste anropbara modell på varje nivå.
  select coalesce(jsonb_object_agg(niva::text, prognos), '{}'::jsonb) into v_per_niva
    from (select f.niva, min(zeus_modell_prognos_tokens_sek(f.provider, f.model, v_tin, v_tout)) as prognos
            from zeus_modell_formaga f
           where f.vag = 'api' and zeus_modell_anropbar(f.provider, f.model)
           group by f.niva) x;
  select array_agg(f order by f.id desc) into v_senaste
    from (select * from zeus_forsok where order_id = o.id and resultat <> 'godkand' order by id desc limit 2) f;
  select string_agg('försök ' || f.id || ' (' || f.provider || '/' || f.model || ', nivå ' || coalesce(f.niva::text, '?') || '): '
                    || coalesce(f.felsignatur, f.resultat) || coalesce(' – ' || f.sammanfattning, ''), E'\n' order by f.id)
    into v_tidigare
    from (select * from zeus_forsok where order_id = o.id order by id desc limit 3) f;

  if (case when v_agar ? 'dela' then (v_agar ->> 'dela')::boolean else v_dela end) then
    v_orsak := case when v_agar ? 'dela' then 'Ägarens val (210): delen ska delas. '
                    else 'Förbedömningen: delen bör delas. ' end || v_mot;
    v_rek := 'Godkänn delningen: Claude lägger en ny version av byggplanen med de föreslagna delarna.';
    v_alt := jsonb_build_array('Dela enligt förslaget', 'Kör ändå som en del', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and array_length(v_senaste, 1) = 2 and v_senaste[1].felsignatur = v_senaste[2].felsignatur
        and v_senaste[1].niva is distinct from v_senaste[2].niva then
    v_orsak := 'Samma fel (' || v_senaste[1].felsignatur || ') två gånger i rad på olika nivåer; Zeus slutar försöka.';
    v_rek := 'Låt Claude utreda felet och föreslå en ändrad order.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
  elsif v_agar ->> 'modell' is null and v_steg > 3 then
    v_orsak := 'Trappan är slut: nivå 3 har underkänts två gånger.';
    v_rek := 'Låt Claude utreda och föreslå en ändrad order eller delning.';
    v_alt := jsonb_build_array('Claude utreder', 'Dela delen', 'Avbryt delen');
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
    end if;
    if k.model is null then
      v_orsak := case when v_agar ->> 'modell' is not null
                      then 'Ägarens val (210) ' || (v_agar ->> 'leverantor') || '/' || (v_agar ->> 'modell') || ' kan inte anropas.'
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
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id));
  if v_agar is not null then
    v_val := v_val || jsonb_build_object('agarval', v_agar);  -- 210
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(case when v_agar ->> 'modell' is not null
                                   then 'Ägarens val (210, överstyrning ' || (v_agar ->> 'overstyrning_id') || '), förbedömt av Zeus (203): '
                                   else 'Zeus förbedömning (203): ' end || v_typ || ', svårighet ' || v_svar || ', lägsta nivå ' || v_niva
                              || ', trappsteg ' || k.niva || ', väntat ' || v_est || ' min (godkänt ' || o.godkand_min || ' min). Billigast per godkänt resultat: '
                              || k.provider || '/' || k.model || ' (prognos ' || k.prognos || ' kr av ' || v_kvar || ' kr kvar). '
                              || v_mot, 1000),
         vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                           minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
  values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
          v_dela, v_forslag, v_mot, v_per_niva, true, v_val);
  insert into agent_events (task_id, event_type, data) values (p_task, 'byggorder_forbedomning', v_val || jsonb_build_object('order', o.id));
  return v_val || jsonb_build_object('bygg', true, 'tidigare', v_tidigare);
end $$;

revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- ================================================================ 207:s självtest (224: tiden frågas i provet)
-- Kopierat i sin helhet från 207. Tillägget (märkt 224) slår av bygge.tid_auto_max_min inom provets transaktion,
-- så att provet fortsätter att pröva ägarens fråga om tiden och hans ja.
-- Det tidigare försökets modellnamn är en platshållare (selftest-modell); provet läser bara tid och steg.
-- Kör: select * from zeus_selftest_tidsestimat();  Allt rullas tillbaka.
create or replace function zeus_selftest_tidsestimat()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; v2 jsonb;
  ide uuid; p uuid; o uuid; tk uuid; b uuid;
  msg text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'hog', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 207: en mätning som tar tid.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Mätbänk', 'mal', 'Mät motorn vid stor graf.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('bench/'), 'uppskattad_sek', 20));
begin
  test := 'taket för tiden: godkänd tid plus 20 %, högst 200 min; utan godkänd tid 30 min för molnet';
  ok := zeus_tid_tak_min(25) = 30 and zeus_tid_tak_min(180) = 200 and zeus_tid_tak_min(null) is null
    and zeus_moln_order_timeout_min(gen_random_uuid()) = 30 and zeus_moln_korning_timeout_min(gen_random_uuid()) = 30;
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
    update zeus_installningar set varde = '0' where nyckel = 'bygge.tid_auto_max_min';  -- 224: provet gäller ägarens fråga
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Tidsestimat självtest 207', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/207')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 207: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Mätbänk', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk, budget_sek = 200 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- Ett tidigare försök stoppades vid tidstaket: 15 min för 24 av 40 steg. Väntad tid blir 25 min, inte modellens 8.
    perform zeus_forsok_logga(tk, jsonb_build_object('resultat', 'fel', 'leverantor', 'anthropic', 'modell', 'selftest-modell',
             'minuter', 15, 'steg', 24, 'fel', 'Bygget stoppades: Stoppad vid tidstak (15 min)'));
    if zeus_forsok_tid_prognos(o, 8) <> 25 then
      msg := 'väntad tid är inte 25 min: ' || zeus_forsok_tid_prognos(o, 8);
    end if;
    -- Utan godkänd tid byggs inget; Zeus frågar med rekommendation.
    if msg is null then
      v := zeus_byggorder_forbedomning_spara(tk, bed);
      select t.agarbeslut_id into b from zeus_tidsbeslut t where t.order_id = o;
      if (v ->> 'bygg')::boolean then
        msg := 'delen byggdes utan godkänd tid: ' || v::text;
      elsif b is null or not exists (select 1 from zeus_agarbeslut a where a.id = b and a.fragat_av = 'tidsestimat'
                                       and a.status = 'vantar' and a.forklaring like 'Rekommendation: Ja – godkänn 25 min.%') then
        msg := 'ingen fråga om tiden med rekommendation';
      end if;
    end if;
    -- Ägarens ja: tiden sparas och frågan är verkställd; nästa förbedömning bygger med taket 30 min.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(b, 'ja', 'Selftest 207');
      perform set_config('request.jwt.claims', '', true);
      if (select godkand_min from zeus_byggorder where id = o) is distinct from 25
         or (select status from zeus_agarbeslut where id = b) <> 'verkstalld' then
        msg := 'ja verkställdes inte: ' || coalesce((select resultat from zeus_agarbeslut where id = b), 'inget resultat');
      else
        v2 := zeus_byggorder_forbedomning_spara(tk, bed);
        if not (v2 ->> 'bygg')::boolean or (v2 #>> '{tak,min}')::numeric <> 30 or (v2 ->> 'prognos_min')::numeric <> 25 then
          msg := 'delen byggdes inte med den godkända tiden: ' || v2::text;
        elsif zeus_moln_order_timeout_min(o) <> 45 then
          msg := 'molnets tidsgräns är inte 45 min: ' || zeus_moln_order_timeout_min(o);
        end if;
      end if;
    end if;
    test := 'utan godkänd tid frågar Zeus; ägarens ja sparar tiden och delen byggs med taket';
    ok := msg is null; detalj := coalesce(msg, '25 min → tak 30 min, molnet 45 min'); return next;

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

  test := 'rättigheter: bara ägaren läser tidsbesluten; API-rollerna når inte prognosen, taket eller triggern';
  ok := not has_table_privilege('anon', 'zeus_tidsbeslut', 'select')
    and not has_table_privilege('authenticated', 'zeus_tidsbeslut', 'insert')
    and not has_function_privilege('authenticated', 'zeus_forsok_tid_prognos(uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_tidsbeslut_svar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_korning_timeout_min(uuid)', 'execute');
  detalj := null; return next;
end $$;
revoke all on function zeus_selftest_tidsestimat() from public, anon, authenticated;
grant execute on function zeus_selftest_tidsestimat() to service_role;

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_flode_224();  Allt rullas tillbaka.
create or replace function zeus_selftest_flode_224()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; tk1 uuid; tk2 uuid; x uuid; msg text; i int; fel text;
  m text[] := array[]::text[];
  golv text;
  res text[] := array[]::text[];
  stopp text := 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: klart-när kräver filer utanför sökvägarna';
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 224: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i Kommandobryggan.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('sites-admin/v3/src/js/a.js', 'sites-admin/v3/index.html'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i Kommandobryggan.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('sites-admin/v3/src/js/b.js', 'sites-admin/v3/index.html'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy A igen', 'mal', 'Mer i vy A.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('sites-admin/v3/src/js/a.js'),
                       'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  test := 'inställningarna: tid högst 30 min, genererad fil sites-admin/v3/index.html';
  ok := (zeus_installning('bygge.tid_auto_max_min') #>> '{}')::int = 30
    and zeus_byggsokvagar_genererade() = array['sites-admin/v3/index.html'];
  detalj := null; return next;

  test := 'genererad fil krockar inte; vanliga sökvägar krockar som förut';
  ok := not zeus_byggsokvagar_krock(array['sites-admin/v3/index.html'], array['sites-admin/v3/index.html'])
    and not zeus_byggsokvagar_krock(array['sites-admin/v3/src/js/a.js', 'sites-admin/v3/index.html'],
                                    array['sites-admin/v3/src/js/b.js', 'sites-admin/v3/index.html'])
    and zeus_byggsokvagar_krock(array['sites-admin/v3/src/js/a.js', 'sites-admin/v3/index.html'], array['sites-admin/v3/src/js/a.js'])
    and zeus_byggsokvagar_krock(array['sites-admin/'], array['sites-admin/v3/src/js/a.js'])
    and zeus_byggsokvagar_krock(array['sites-admin/v3/'], array['sites-admin/v3/src/js/b.js']);
  detalj := null; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '2' where nyckel = 'bygge.sjalv_omforsok';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Flöde utan stopp självtest 224', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/224')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 224: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o1 is null or (select del_nr from zeus_byggorder where id = o1) <> 1 then
      raise exception 'provet fick ingen order för del 1';
    end if;
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;

    -- 3. del 2 delar bara den genererade filen med del 1 och startar; del 3 delar a.js och väntar.
    res := res || (case when o2 is not null and not exists (select 1 from zeus_byggorder where project_id = p and del_nr = 3)
                        then 'ok' else 'del 2 skapades inte eller del 3 skapades trots krock' end);
    -- 3. utan inställningen krockar den genererade filen igen
    update zeus_installningar set varde = '""' where nyckel = 'bygge.genererade_sokvagar';
    res := res || (case when zeus_byggsokvagar_krock(array['sites-admin/v3/index.html'], array['sites-admin/v3/index.html'])
                        then 'ok' else 'tom lista: den genererade filen krockade inte' end);
    update zeus_installningar set varde = '"sites-admin/v3/index.html"' where nyckel = 'bygge.genererade_sokvagar';

    -- Uppdrag till del 1 och del 2, som i 207:s självtest.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1 where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 5 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 2. negativt: ett annat fel i felkön (repot) håller kvar sökvägarna
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    update agent_tasks set status = 'failed', completed_at = now(), error = 'Bygget stoppades: projektrepots main kunde inte läsas'
     where id = tk1;
    res := res || (case when not (select i_felko from agent_tasks where id = tk1) then 'uppdraget hamnade inte i felkön'
                        when zeus_byggorder_vilar(o1) then 'ett annat fel räknades som vilande'
                        when zeus_byggorder_nasta(p) is not null then 'del 3 skapades fast del 1 håller a.js'
                        else 'ok' end);
    -- 2. positivt: byggaren stoppade; 197 kör inte igen; del 3 får starta
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk1;
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    update agent_tasks set status = 'failed', completed_at = now(), error = stopp where id = tk1;
    res := res || (case when not (select status = 'failed' and i_felko from agent_tasks where id = tk1)
                          or exists (select 1 from agent_events where task_id = tk1 and event_type = 'sjalv_omforsok')
                          or zeus_sjalv_fel(stopp) or zeus_modell_fel(stopp)
                        then 'stoppet kördes igen av Zeus själv eller lämnade felkön'
                        when not zeus_byggorder_vilar(o1) then 'stoppet räknades inte som vilande'
                        else 'ok' end);
    o3 := zeus_byggorder_nasta(p);
    res := res || (case when o3 is not null and (select del_nr from zeus_byggorder where id = o3) = 3
                        then 'ok' else 'del 3 skapades inte efter att byggaren stoppade del 1' end);
    -- 2. ägarens Kör igen: ordern vilar inte längre och håller sina sökvägar igen
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk1;
    perform set_config('zeus.uppdrag_fn', '', true);
    res := res || (case when zeus_byggorder_vilar(o1) then 'en order som körs igen räknades som vilande'
                        when pg_get_functiondef('zeus_moln_nasta_bygge()'::regprocedure)
                             not ilike '%zeus_byggsokvagar_krock(a.sokvagar, o.sokvagar)%'
                        then 'molnets urval saknar sökvägsspärren' else 'ok' end);

    -- 1. negativt: kostnaden ryms inte i orderns budget (5 kr): ingen tid godkänns
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('tokens_in', 20000000));
    res := res || (case when (v ->> 'bygg')::boolean then 'delen byggdes över budget'
                        when (select godkand_min from zeus_byggorder where id = o2) is not null
                          or exists (select 1 from agent_events where task_id = tk2 and event_type = 'byggorder_tid_auto')
                        then 'tiden godkändes fast kostnaden inte ryms' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- 1. negativt: 45 min är mer än 30: Zeus frågar som i 207
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 45));
    res := res || (case when (v ->> 'bygg')::boolean then 'delen byggdes med 45 min utan fråga'
                        when (select godkand_min from zeus_byggorder where id = o2) is not null then 'tiden godkändes över gränsen'
                        when not exists (select 1 from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                                          where t.order_id = o2 and t.minuter = 45 and a.fragat_av = 'tidsestimat' and a.status = 'vantar')
                        then 'ingen fråga om tiden' else 'ok' end);
    -- 1. negativt: gränsen 0 = fråga alltid
    update zeus_installningar set varde = '0' where nyckel = 'bygge.tid_auto_max_min';
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when (v ->> 'bygg')::boolean or (select godkand_min from zeus_byggorder where id = o2) is not null
                        then 'gränsen 0 godkände tiden' else 'ok' end);
    update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
    -- 1. golvet går aldrig över gränsen: gräns 5 min och prognos 3 min ger 5 min, ingen fråga
    update zeus_installningar set varde = '5' where nyckel = 'bygge.tid_auto_max_min';
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 3));
    update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
    golv := (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte med gränsen 5: ' || v::text
                        when (select godkand_min from zeus_byggorder where id = o2) is distinct from 5
                        then 'godkänd tid är ' || coalesce((select godkand_min from zeus_byggorder where id = o2)::text, 'tom') || ', inte 5'
                        else 'ok' end);
    -- 1. positivt: 8 min i en godkänd plan, kostnaden ryms: tiden godkänns (golvet 10 min), händelsen loggas, delen byggs
    x := (select t.agarbeslut_id from zeus_tidsbeslut t where t.order_id = o2 limit 1);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when (select godkand_min from zeus_byggorder where id = o2) is distinct from 10 then 'godkänd tid är inte golvet 10 min'
                        when (v #>> '{tak,min}')::numeric <> zeus_tid_tak_min(10) then 'taket följer inte den godkända tiden'
                        when not exists (select 1 from agent_events where task_id = tk2 and event_type = 'byggorder_tid_auto'
                                          and (data ->> 'minuter')::numeric = 8 and data ->> 'order' = o2::text)
                        then 'händelsen byggorder_tid_auto saknas'
                        when (select count(*) from zeus_tidsbeslut t where t.order_id = o2) <> 1
                        then 'en ny fråga om tiden ställdes' else 'ok' end);
    -- 1. den väntande frågan om 45 min blev inaktuell; ett sent ja ändrar inte den godkända tiden
    fel := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin perform zeus_agarbeslut_svara(x, 'ja', 'Selftest 224: sent ja'); exception when others then fel := sqlerrm; end;
    perform set_config('request.jwt.claims', '', true);
    res := res || (case when x is null then 'ingen fråga om tiden att stänga'
                        when (select status from zeus_agarbeslut where id = x) <> 'inaktuell'
                        then 'frågan om tiden är ' || (select status from zeus_agarbeslut where id = x)
                        when (select godkand_min from zeus_byggorder where id = o2) is distinct from 10
                        then 'ett sent ja ändrade tiden' else 'ok' end);
    -- 1. en tid som 224 själv satt får höjas (10 → 20 min); ägarens ja på 207:s fråga (45 min) höjs aldrig
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 20));
    fel := case when not coalesce((v ->> 'bygg')::boolean, false)
                  or (select godkand_min from zeus_byggorder where id = o2) is distinct from 20
                then 'den egna tiden höjdes inte till 20 min' end;
    if fel is null then
      v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 45));
      select t.agarbeslut_id into x from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
       where t.order_id = o2 and t.minuter = 45 and a.status = 'vantar';
      if x is null then
        fel := 'ingen fråga om 45 min';
      else
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_agarbeslut_svara(x, 'ja', 'Selftest 224: 45 min');
        perform set_config('request.jwt.claims', '', true);
        if (select godkand_min from zeus_byggorder where id = o2) is distinct from 45 then
          fel := 'ägarens ja gav inte 45 min';
        end if;
      end if;
    end if;
    if fel is null then
      update zeus_installningar set varde = '60' where nyckel = 'bygge.tid_auto_max_min';
      v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('minuter', 50));
      update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
      fel := case when coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes utan fråga över ägarens tid'
                  when (select godkand_min from zeus_byggorder where id = o2) is distinct from 45 then 'ägarens tid höjdes automatiskt'
                  when not exists (select 1 from zeus_tidsbeslut t join zeus_agarbeslut a on a.id = t.agarbeslut_id
                                    where t.order_id = o2 and t.minuter = 50 and a.status = 'vantar')
                  then 'ingen fråga om 50 min' end;
    end if;
    res := res || coalesce(fel, 'ok');

    -- Molnets urval (zeus_moln_nasta_bygge) med del 2 som äldsta order i portföljen.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set created_at = '2000-01-01' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 valdes inte' else 'ok' end);
    -- P2: en annan order byggs; liten och utan krock: del 2 startar. Stor (eller del 2 stor): del 2 väntar.
    -- Del 1 och 3 får ingen byggleverantör, så att 211:s leverantörsspridning inte är det som stoppar del 2.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id in (o1, o3);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'en liten order utan krock stoppade del 2' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 101 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid en stor order' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5 where id = o1;
    update zeus_byggorder set budget_sek = 101 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'en stor del 2 startade bredvid en annan order' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    update zeus_byggorder set status = 'planerad' where id = o1;
    -- krock: del 3 byggs med del 2:s källfil
    update zeus_byggorder set status = 'byggs', sokvagar = array['sites-admin/v3/src/js/b.js'] where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade med krockande sökvägar' else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', sokvagar = array['sites-admin/v3/src/js/a.js'] where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Gränsen per projekt: två aktiva byggkörningar (del 1 och del 3), gräns 2: ingen kandidat och inget undantag.
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy A igen', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into x;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = x where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '20' where nyckel = 'bygge.max_parallel_globalt';
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id)
    values (tk1, (select forsok from agent_tasks where id = tk1), o1), (x, (select forsok from agent_tasks where id = x), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
    update zeus_installningar set varde = '2' where nyckel = 'bygge.max_parallel_per_project';
    fel := null;
    begin
      if zeus_moln_nasta_bygge() is not distinct from o2 then fel := 'del 2 valdes fast projektet har två aktiva körningar'; end if;
    exception when others then fel := 'undantag: ' || sqlerrm;
    end;
    if fel is null then
      update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
      if zeus_moln_nasta_bygge() is distinct from o2 then fel := 'del 2 valdes inte med gränsen 3 (kontroll)'; end if;
    end if;
    if fel is null then
      update zeus_installningar set varde = '2' where nyckel = 'bygge.max_parallel_globalt';
      if zeus_moln_nasta_bygge() is not distinct from o2 then fel := 'del 2 valdes över den globala gränsen'; end if;
    end if;
    update zeus_installningar set varde = '20' where nyckel = 'bygge.max_parallel_globalt';
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov224'
     where byggorder_id in (o1, o3) and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    if fel is null and zeus_moln_nasta_bygge() is distinct from o2 then
      fel := 'del 2 valdes inte efter att körningarna avbrutits';
    end if;
    m := m || coalesce(fel, 'ok');
    -- P3-1: ett omförsök startar inte när cellens budget är överbokad (ett annat uppdrag har förbrukat 1 000 kr av 1 000)
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Selftest 224: förbrukat', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into x;
    perform set_config('zeus.projekt_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = x;
    update agent_tasks set status = 'completed', completed_at = now(), cost_sek = 1000, result = 'Selftest 224' where id = x;
    m := m || (case when zeus_byggplan_kvar(p) >= 0 then 'cellen blev inte överbokad'
                    when zeus_moln_nasta_bygge() is not distinct from o2 then 'ett omförsök startade i en överbokad cell' else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'genererad fil: del 2 startar bredvid del 1, del 3 (samma källfil) väntar'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'genererad fil: utan inställningen krockar den igen'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'vilande: ett annat fel i felkön håller kvar sökvägarna'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'vilande: byggarens stopp körs inte igen av Zeus och ordern vilar'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'vilande: del 3 startar när del 1 vilar'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'vilande: ägarens Kör igen håller sökvägarna igen, och molnet startar inte en krockande order'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'tid: kostnad över orderns budget godkänner ingen tid'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'tid: över bygge.tid_auto_max_min frågar Zeus som i 207'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := 'tid: gränsen 0 frågar alltid'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'tid: i en godkänd plan godkänns tiden utan fråga (minst 10 min) och loggas'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'tid: en väntande fråga om tiden blir inaktuell och ett sent ja ändrar inget'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'molnet: ordern väljs (kontroll)'; ok := m[1] = 'ok'; detalj := m[1]; return next;
  test := 'molnet: en liten order utan krock som byggs stoppar inte'; ok := m[2] = 'ok'; detalj := m[2]; return next;
  test := 'molnet: en stor order som byggs kör ensam'; ok := m[3] = 'ok'; detalj := m[3]; return next;
  test := 'molnet: en stor order startar inte bredvid en annan'; ok := m[4] = 'ok'; detalj := m[4]; return next;
  test := 'molnet: krockande sökvägar mot en order som byggs'; ok := m[5] = 'ok'; detalj := m[5]; return next;
  test := 'tid: 224:s egen tid höjs, ägarens godkända tid (207) höjs aldrig automatiskt'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := 'tid: golvet 10 min går aldrig över gränsen (gräns 5, prognos 3 ger 5)'; ok := golv = 'ok'; detalj := golv; return next;
  test := 'molnet: gränserna för samtidiga körningar per projekt och globalt, utan undantag'; ok := m[6] = 'ok'; detalj := m[6]; return next;
  test := 'molnet: inget omförsök när cellens budget är överbokad'; ok := m[7] = 'ok'; detalj := m[7]; return next;
  test := 'rättigheter: API-rollerna når inte zeus_byggorder_vilar eller listan över genererade filer';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_vilar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggsokvagar_genererade()', 'execute')
    and not has_function_privilege('anon', 'zeus_byggsokvagar_genererade()', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_vilar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_vilar(uuid)', 'execute');
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_flode_224() from public, anon, authenticated, service_role;
