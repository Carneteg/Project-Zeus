-- 227: trappans billigaste val ser på syskon som bygger (Tobias 2026-11-05, beslutskön 5b08b99d: "Uppföljning 226:
-- trappans billigaste val ska se på syskon som bygger"). Kräver 226 (#542) och körs efter den.
--
-- Läget efter 226: utforskningen väljer aldrig en leverantör som har ett syskon i projektet som bygger, granskas
-- eller har en aktiv körning, men trappans eget billigaste val gör det. Molnets urval startar ordern för dess
-- byggare efter 211:s spärr; förbedömningen körs efter starten och kan välja en leverantör som redan bygger.
--
-- 1. Förbedömningen (226:s zeus_byggorder_forbedomning_spara, kopierad i sin helhet, tilläggen märkta 227):
--    a) De upptagna leverantörerna räknas av zeus_byggorder_upptagna(order): syskon i projektet (inte ordern själv)
--       som bygger, granskas eller har en aktiv körning, med sin bygg_leverantor och sitt ägarval. Samma lista
--       används av utforskningen (226), trappan och urvalet.
--    b) Nivån väljs som förut, utan hänsyn till syskon. Nivåvalet och stoppet "Ingen modell" är oförändrade, och en
--       upptagen leverantör flyttar aldrig ordern till en dyrare nivå.
--    c) Är trappans billigaste val upptaget väljs den billigaste lediga modellen på samma nivå som ryms i orderns
--       budget och modellens månadstak (zeus_byggorder_fri_modell).
--    d) Finns ingen behålls orderns eget modellval på samma villkor, om modellen är minst på nivån
--       (zeus_byggorder_egen_modell). Motivering: urvalet startade ordern för den modellen efter 211:s spärr, så den
--       ger ingen ny krock, och molnbygget använder den när förbedömningen inte svarar. En modell under nivån
--       behålls inte, eftersom trappan höjer nivån efter underkända försök.
--    e) Annars väntar ordern. Den stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens rad (vanta,
--       vanta_nr, steg = nivån, upptagna), uppdraget lämnas tillbaka som väntande (nasta_forsok_at) och 188:s
--       trigger gör ordern planerad. Händelsen byggorder_forbedomning_vantar loggas. Svaret är {bygg: false,
--       vanta: true}; cloud/projektpr.py avslutar körningen som avbruten med orsaken vantar_leverantor utan försök.
--    f) Taket: efter bygge.vanta_max_antal väntor i följd (ny, standard 6) eller bygge.vanta_max_timmar (ny,
--       standard 4) sedan den första väntan i följden byggs ordern som i 226, med trappans billigaste val oavsett
--       syskon (vantetak i valet). Ingen ägarfråga: valet är detsamma som före 227 och loggas.
--    g) Väntetiden växer: 2, 4, 8, 16, 32 och sedan 60 minuter (zeus_byggorder_vantetid).
--    i) Väntan är på bara med bygge.vanta_pa (ny, standard av). Av: finns ingen ledig modell eller eget val gäller
--       trappans val som i 226 (vanta_av i valet), och urvalet väntar aldrig. Slås på när molnbyggets kod från 227
--       är i drift, så att ingen äldre körning avslutar en väntan som misslyckad.
--    h) Lås: förbedömningar i samma projekt körs en i taget (pg_advisory_xact_lock på projektet, infört i 226).
-- 2. Molnets urval (226:s zeus_moln_nasta_bygge, kopierad i sin helhet) avgör väntan innan en körning startas:
--    zeus_byggorder_vantar(order) är sant så länge väntetiden inte har gått, eller ingen leverantör med en modell
--    på den sparade nivån som ryms i orderns budget (eller orderns eget val) är ledig. Med ägarens modellval (210)
--    eller med väntan av väntar urvalet aldrig. Då startas ingen körning och ingen förbedömning. En
--    körning med orsaken vantar_leverantor hindrar inte en senare start och räknas inte som en utebliven start.
-- 3. En väntande order tar ingen av projektets platser: zeus_byggorder_nasta (224:s, kopierad i sin helhet) räknar
--    den inte bland de öppna ordrarna. Den håller sina sökvägar som förut.
-- 4. cloud/projektpr.py: Vantar och VANTAR_ORSAK. cloud/forbedomning.py: när förbedömningen inte ger något svar
--    läses uppdragets status; är uppdraget inte längre igång avbryts körningen i stället för att bygga.
-- 5. zeus_selftest_trappan_227(): prov i en återrullad transaktion. tests/db/trappan_mutation_227.sql slår ut varje
--    nytt villkor ett i taget.
--
-- Driftordning: cloud/projektpr.py och cloud/forbedomning.py från 227 i drift, sedan migrationen, sedan slås
-- bygge.vanta_pa på. En äldre körning avslutar annars en väntan som misslyckad (bygge_fel), och uppdraget startas
-- inte igen förrän ägaren kör det. Med bygge.vanta_pa av väntar ingen order.
--
-- Inga ändrade rättigheter och inga befintliga data ändras; tre inställningar läggs till. Ej i drift; kräver eget ja.

-- ================================================================ 0. kräver 226
do $$
begin
  if to_regprocedure('zeus_byggorder_byggare(uuid)') is null
     or position('zeus_forbedomning_projekt' in pg_get_functiondef('zeus_byggorder_forbedomning_spara(uuid,jsonb)'::regprocedure)) = 0 then
    raise exception 'zeus_spärr: 227 kräver migration 226 (zeus_byggorder_byggare och förbedömningens projektlås)';
  end if;
end $$;

-- ================================================================ inställningarna
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.vanta_max_antal', '6', '6', 'heltal', 1, 50, null, 'väntor',
   'En order vars leverantörer på nivån är upptagna av syskon väntar högst så här många gånger i följd; sedan byggs den med trappans billigaste val (227).'),
  ('bygge.vanta_max_timmar', '4', '4', 'heltal', 1, 72, null, 'h',
   'En order väntar på en ledig leverantör högst så här många timmar sedan den första väntan i följden; sedan byggs den med trappans billigaste val (227).'),
  ('bygge.vanta_pa', 'false', 'false', 'bool', null, null, null, null,
   'Väntan på en ledig leverantör (227) är på. Slås på först när molnbyggets kod från 227 är i drift; av betyder att trappans val gäller som i 226 när ingen ledig modell finns.')
on conflict (nyckel) do nothing;

-- ================================================================ hjälpfunktioner

-- Leverantörer som har ett syskon i projektet (inte ordern själv) som bygger, granskas eller har en aktiv körning,
-- med sin bygg_leverantor och sitt ägarval (samma villkor som 211:s spärr i zeus_moln_nasta_bygge).
create or replace function zeus_byggorder_upptagna(p_order uuid)
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct l.leverantor) filter (where l.leverantor is not null), '{}')
    from zeus_byggorder o
    join zeus_byggorder a on a.project_id = o.project_id and a.id <> o.id
    left join zeus_moln_korningar km on km.byggorder_id = a.id and km.status in ('begard', 'startad')
    left join lateral (select g ->> 'leverantor' as leverantor
                         from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
    cross join lateral (values (a.bygg_leverantor), (ga.leverantor)) l(leverantor)
   where o.id = p_order
     and (a.status in ('byggs', 'granskas') or km.id is not null)
$$;
revoke all on function zeus_byggorder_upptagna(uuid) from public, anon, authenticated, service_role;

-- Den billigaste lediga modellen på nivån (samma villkor som trappan), hos en leverantör som inte är upptagen.
-- Med p_kvar prövas också budget och månadstak; utan (null) bara att leverantören är ledig.
create or replace function zeus_byggorder_fri_modell(p_niva int, p_tin bigint, p_tout bigint, p_upptagna text[], p_kvar numeric)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('provider', c.provider, 'model', c.model, 'niva', c.niva, 'prognos', c.prognos,
                            'per_godkand', c.per_godkand, 'egen', false)
    from (select f.provider, f.model, f.niva, p.prognos,
                 round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2) as per_godkand
            from zeus_modell_formaga f
            cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, p_tin, p_tout) as prognos) p
           where f.vag = 'api' and f.niva = p_niva and p.prognos is not null
             and exists (select 1 from zeus_routing r where r.provider = f.provider and r.model = f.model
                           and r.klass in ('koda-liten', 'koda-stor'))
             and zeus_modell_anropbar(f.provider, f.model)
             and not f.provider = any(coalesce(p_upptagna, '{}'))
             and (p_kvar is null or (p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos)))) c
   order by c.per_godkand, c.prognos, c.provider, c.model
   limit 1
$$;
revoke all on function zeus_byggorder_fri_modell(int, bigint, bigint, text[], numeric) from public, anon, authenticated, service_role;

-- Orderns eget modellval, om leverantören är ledig, modellen kan anropas och är minst på nivån. Med p_kvar prövas
-- också budget och månadstak.
create or replace function zeus_byggorder_egen_modell(p_order uuid, p_niva int, p_tin bigint, p_tout bigint,
                                                      p_upptagna text[], p_kvar numeric)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('provider', f.provider, 'model', f.model, 'niva', f.niva, 'prognos', p.prognos,
                            'per_godkand', round(p.prognos / greatest(coalesce(zeus_modell_andel_godkanda(f.provider, f.model, 'bygg'), 1), 0.2), 2),
                            'egen', true)
    from zeus_byggorder o
    join zeus_modell_formaga f on f.provider = o.bygg_leverantor and f.model = o.bygg_modell
    cross join lateral (select zeus_modell_prognos_tokens_sek(f.provider, f.model, p_tin, p_tout) as prognos) p
   where o.id = p_order and f.vag = 'api'
     and f.niva >= p_niva and p.prognos is not null and zeus_modell_anropbar(f.provider, f.model)
     and not f.provider = any(coalesce(p_upptagna, '{}'))
     and (p_kvar is null or (p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos)))
$$;
revoke all on function zeus_byggorder_egen_modell(uuid, int, bigint, bigint, text[], numeric) from public, anon, authenticated, service_role;

-- Väntetiden efter väntan nummer n: 2, 4, 8, 16, 32 och sedan 60 minuter.
create or replace function zeus_byggorder_vantetid(p_n int)
returns interval language sql immutable set search_path = public as $$
  select make_interval(mins => least(60, 2 * power(2, greatest(coalesce(p_n, 1), 1) - 1))::int)
$$;
revoke all on function zeus_byggorder_vantetid(int) from public, anon, authenticated, service_role;

-- Orderns pågående följd av väntor (förbedömningens rader med vanta efter den senaste raden utan): antal, första och
-- senaste tid, nivån och tokens ur den senaste. Null när ordern inte väntar.
create or replace function zeus_byggorder_vantan(p_order uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when count(*) = 0 then null else jsonb_build_object(
           'antal', count(*), 'forsta_at', min(f.skapad_at), 'senaste_at', max(f.skapad_at),
           'niva', (array_agg(f.steg order by f.id desc))[1],
           'tokens_in', (array_agg(f.tokens_in order by f.id desc))[1],
           'tokens_out', (array_agg(f.tokens_out order by f.id desc))[1]) end
    from zeus_byggorder_forbedomning f
   where f.order_id = p_order and f.val ->> 'vanta' = 'true'
     and f.id > coalesce((select max(g.id) from zeus_byggorder_forbedomning g
                           where g.order_id = p_order and g.val ->> 'vanta' is distinct from 'true'), 0)
$$;
revoke all on function zeus_byggorder_vantan(uuid) from public, anon, authenticated, service_role;

-- Är taket för orderns väntan nått (bygge.vanta_max_antal väntor i följd eller bygge.vanta_max_timmar sedan den
-- första)? Då byggs ordern som i 226.
create or replace function zeus_byggorder_vantetak(p_order uuid)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb := zeus_byggorder_vantan(p_order);
  v_antal int := coalesce((zeus_installning('bygge.vanta_max_antal') #>> '{}')::int, 6);
  v_timmar int := coalesce((zeus_installning('bygge.vanta_max_timmar') #>> '{}')::int, 4);
begin
  if v is null then
    return false;
  end if;
  return (v ->> 'antal')::int >= v_antal
      or now() - (v ->> 'forsta_at')::timestamptz >= make_interval(hours => v_timmar);
end $$;
revoke all on function zeus_byggorder_vantetak(uuid) from public, anon, authenticated, service_role;

-- Väntar ordern på en ledig leverantör? Sant medan väntetiden efter den senaste väntan inte har gått, eller ingen
-- leverantör med en modell på den sparade nivån (och inte orderns eget val) är ledig. Falskt när ordern inte väntar
-- eller taket är nått. Molnets urval startar ingen körning för en order som väntar.
create or replace function zeus_byggorder_vantar(p_order uuid)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb := zeus_byggorder_vantan(p_order);
  u text[];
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
  return zeus_byggorder_fri_modell((v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u,
                                   zeus_byggorder_kvar_sek(p_order)) is null
     and zeus_byggorder_egen_modell(p_order, (v ->> 'niva')::int, (v ->> 'tokens_in')::bigint, (v ->> 'tokens_out')::bigint, u, null) is null;
end $$;
revoke all on function zeus_byggorder_vantar(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 1. förbedömningen (226:s funktion, 227)
-- Kopierad i sin helhet från 226. Tilläggen (märkta 227) står före och efter trappan och före budgetkontrollen.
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
  v_upptagna text[];  -- 226: leverantörer med ett syskon i projektet som bygger, granskas eller körs
  v_x jsonb;  -- 227: ledig modell på nivån eller orderns eget val
  v_upptagen_billigast text;  -- 227: trappans billigaste val när dess leverantör var upptagen
  v_egen boolean := false;  -- 227: orderns eget modellval behölls, inget ledigt val på nivån
  v_vanta text;  -- 227: ordern väntar på en ledig leverantör
  v_vantetak boolean := false;  -- 227: taket för väntan är nått, ordern byggs som i 226
  v_vanta_av boolean := false;  -- 227: väntan är av (bygge.vanta_pa), ordern byggs som i 226
  v_n int;  -- 227: den här väntans nummer
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnbygget sparar en förbedömning';
  end if;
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
    -- 227: upptagna leverantörer räknas en gång före trappan (zeus_byggorder_upptagna, samma villkor som 226).
    v_upptagna := zeus_byggorder_upptagna(o.id);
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
    end if;
    -- 227: ingen ledig leverantör. Ordern stoppas inte och ingen fråga ställs. Väntan sparas på förbedömningens
    -- rad (vanta, steg, upptagna), uppdraget lämnas tillbaka som väntande och molnets urval (zeus_byggorder_vantar)
    -- startar det inte igen förrän en leverantör med en modell på nivån är ledig och väntetiden har gått.
    if v_vanta is not null then
      v_n := coalesce((zeus_byggorder_vantan(o.id) ->> 'antal')::int, 0) + 1;
      insert into zeus_byggorder_forbedomning (order_id, task_id, typ, svarighet, risk, min_niva, steg, tokens_in, tokens_out,
                                               minuter, risk_tid, dela, delningsforslag, motivering, kostnad_per_niva, bygg, val)
      values (o.id, p_task, v_typ, v_svar, zeus_byggorder_risk(o.id), v_niva, k.niva, v_tin, v_tout, v_min, v_risk,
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
                              'tak', zeus_forsok_tak(k.prognos, v_kvar, o.id),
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
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set klass = v_klass, bygg_leverantor = k.provider, bygg_modell = k.model,
         granskare_leverantor = gr ->> 'leverantor', granskare_modell = gr ->> 'modell',
         valmotivering = left(case when v_agar ->> 'modell' is not null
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
  return v_val || jsonb_build_object('bygg', true, 'tidigare', v_tidigare);
end $$;

revoke all on function zeus_byggorder_forbedomning_spara(uuid, jsonb) from public, anon, authenticated;
grant execute on function zeus_byggorder_forbedomning_spara(uuid, jsonb) to service_role;

-- ================================================================ 2. urvalet avgör väntan (226:s funktion, 227)
-- Kopierad i sin helhet från 226. Tilläggen (märkta 227): en väntande order startas inte, och en körning som
-- förbedömningen avslutade för att vänta (orsak vantar_leverantor) hindrar inte en senare start. Orsaken är inte
-- omförsökbar enligt zeus_moln_omforsokbar, så väntan räknas inte som en utebliven start (212:s starter_uteblir).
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
  -- 226: den effektiva byggaren (zeus_byggorder_byggare, en gång per order): ägarens val när det finns, annars
  -- orderns modellval, eller null när valet inte går att använda.
  left join lateral zeus_byggorder_byggare(o.id) as hb(b) on true
  cross join lateral (select hb.b ->> 'leverantor' as leverantor, hb.b ->> 'modell' as modell) eb
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad' and not zeus_projekt_pausar(o.project_id)
    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta.
    and not exists (select 1 from zeus_byggorder s where s.plan_id = o.plan_id and s.status = 'stoppad')
    -- 226: en byggare och en granskare som går att använda, ägarens val eller orderns (samma krav som starten)
    and hb.b is not null
    -- 227: en order som väntar på en ledig leverantör startas inte (ingen körning, ingen förbedömning)
    and not zeus_byggorder_vantar(o.id)
    and not exists (
      select 1 from zeus_byggorder a
      left join zeus_moln_korningar k on k.byggorder_id = a.id and k.status in ('begard', 'startad')
      -- 226: syskonets ägarval, en gång per syskon
      left join lateral (select g ->> 'leverantor' as leverantor
                           from zeus_byggorder_agarval(a.id) g where g ->> 'modell' is not null) ga on true
       where a.project_id = o.project_id and a.id <> o.id
         -- 226: 211:s leverantörsspärr med orderns effektiva byggare. Ett syskon som bygger, granskas eller körs
         -- spärrar med den leverantör som faktiskt kör (bygg_leverantor) och med sitt ägarval för nästa försök;
         -- ägarvalet frigör aldrig ett syskon som kör.
         and (a.bygg_leverantor = eb.leverantor or ga.leverantor = eb.leverantor)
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
                               and k.orsak is distinct from 'vantar_leverantor'  -- 227: förbedömningen väntade
                               and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                 where e.task_id = t.id and e.event_type = 'felko_kor_igen'), '-infinity'::timestamptz)) end
  order by o.created_at limit 1
$$;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;

-- ================================================================ 3. en väntande order tar ingen plats (224:s funktion, 227)
-- Kopierad i sin helhet från 224. Tillägget (märkt 227): en väntande order räknas inte bland projektets öppna ordrar.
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
   and status in ('planerad', 'byggs', 'granskas') and not zeus_byggorder_vilar(id)  -- 224
   and not zeus_byggorder_vantar(id);  -- 227: en väntande order tar ingen plats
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

-- ================================================================ 226:s självtest (227: ett ägarval i fixturen)
-- Kopierat i sin helhet från 226. Det enda tillägget (märkt 227) är ett ägarval för del 3 som stämmer med dess
-- bygg_leverantor i provet för upptagen leverantör; utan det är båda leverantörerna på nivån upptagna och del 1
-- väntar (227), vilket inte är det 226 prövar. Som i 226 läser provet befintliga byggförsök per modell och jämför
-- relativt, eftersom räkningen är global och drift redan har avslutade försök (tests/db/driftdata_226_230.sql).
create or replace function zeus_selftest_utforska_226()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; o1 uuid; o2 uuid; o3 uuid; tk1 uuid; tk2 uuid; tk3 uuid; msg text; i int; fel text;
  v_tal int; n_s int; g_s int; n_k int; a_n int; n_o0 int; n_h0 int; n_k0 int; n_s0 int;
  x record;
  byggs_fel text;
  start_fel text;
  stopp_fel text;
  kid uuid;
  lock_fel text;
  kapp_fel text;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  res text[] := array[]::text[];
  m text[] := array[]::text[];
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 226: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
begin
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Utforskning självtest 226', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/226')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 226: tre delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null then
      raise exception 'provet fick inte tre ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100 where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100 where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100 where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);

    -- Underlaget: sonnet 5 avslutade byggförsök, kimi 2 (ett godkänt, ett som slog i tidsgränsen). Kimi har också
    -- 10 granskningar, som inte är byggförsök och inte räknas.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'godkand', null from generate_series(1, 5)
    union all select p, 'bygg', 2, 'moonshot', kim, 'godkand', null
    union all select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans'
    union all select p, 'granska', 2, 'moonshot', kim, 'godkand', null from generate_series(1, 10);
    if (select count(*) from zeus_forsok where order_id in (o1, o2, o3)) <> 0 then
      raise exception 'ordrarna har redan försök';
    end if;
    -- Befintliga byggförsök (i drift finns redan avslutade försök). Räkningen i förbedömningen är global per modell,
    -- så provet läser antalen och jämför relativt. Det fyller bara på där provets premisser annars inte håller; i en
    -- tom databas läggs inget till. Premisserna: kimi och sonnet har andel godkända minst 0,75 (eller okänd), så att
    -- sonnet är billigast per godkänt och kimi kan bli det i provet med lika många försök; kimi har fler försök än
    -- opus och haiku; sonnet har minst 3 fler än kimi.
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) filter (where model = kim), count(*) filter (where model = 'claude-opus-5-5'),
           count(*) filter (where model = 'claude-haiku-5-5')
      into n_k0, n_o0, n_h0 from zeus_forsok
     where uppgiftstyp = 'bygg' and ((provider = 'moonshot' and model = kim) or (provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-haiku-5-5')));
    if n_k0 <= greatest(n_o0, n_h0) then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
      select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans' from generate_series(1, greatest(n_o0, n_h0) - n_k0 + 1);
      n_k0 := greatest(n_o0, n_h0) + 1;
    end if;
    select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
      into g_s, a_n from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if a_n >= 3 and g_s < 0.75 * a_n then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, 3 * a_n - 4 * g_s);
    end if;
    select count(*) into n_s0 from zeus_forsok where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    if n_s0 < n_k0 + 3 then
      insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
      select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, n_k0 + 3 - n_s0);
      n_s0 := n_k0 + 3;
    end if;

    -- (a) 0 %: alltid billigast
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son then '0 % valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades inte som false'
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'false' then 'förbedömningens rad saknar utforskning false'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Billigast per godkänt resultat: anthropic/' || son || '%'
                        then 'valmotiveringen säger inte billigast' else 'ok' end);

    -- Gränsen: talet ur orderns id (189/190) avgör. Procent = talet utforskar inte, talet + 1 gör det. Prövas för alla
    -- tre ordrarna, så att ett annat tal (en annan hash) inte råkar ge samma utfall.
    fel := null;
    for x in select * from unnest(array[o1, o2, o3], array[tk1, tk2, tk3]) as z(o, t) loop
      v_tal := abs(('x' || substr(md5(x.o::text), 1, 7))::bit(28)::int) % 100;
      update zeus_installningar set varde = to_jsonb(v_tal) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                                then 'procent ' || v_tal || ' (= orderns tal) utforskade: ' || coalesce(v ->> 'modell', v::text) end);
      update zeus_installningar set varde = to_jsonb(v_tal + 1) where nyckel = 'bygge.modell_utforska_procent';
      v := zeus_byggorder_forbedomning_spara(x.t, bed);
      fel := coalesce(fel, case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                                then 'procent ' || (v_tal + 1) || ' (orderns tal + 1) utforskade inte: ' || coalesce(v ->> 'modell', v::text) end);
    end loop;
    res := res || coalesce(fel, 'ok');

    -- (b) 100 %: den minst prövade modellen på steget, loggat. Orderns granskare är från Moonshot före valet, så
    -- granskaren måste bytas till en annan leverantör än den utforskade byggaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'moonshot', granskare_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' is distinct from 'moonshot' or v ->> 'modell' is distinct from kim then '100 % valde ' || coalesce((v ->> 'leverantor') || '/' || coalesce(v ->> 'modell', v::text), v::text)
                        when (v ->> 'niva')::int is distinct from 2 then 'utforskningen lämnade steget'
                        else 'ok' end);
    res := res || (case when (v ->> 'utforskning') is distinct from 'true' then 'utforskning true saknas i valet'
                        when v ->> 'utforskning_billigast' is distinct from 'anthropic/' || son then 'billigaste valet saknas: ' || v::text
                        when (v ->> 'utforskning_provade')::int is distinct from n_k0 then 'antalet försök är inte ' || n_k0 || ': ' || v::text
                        when (v ->> 'utforskning_procent')::int is distinct from 100 then 'procenten loggades inte som 100: ' || v::text
                        when (select f.val ->> 'utforskning' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true' then 'förbedömningens rad saknar utforskning true'
                        when not exists (select 1 from agent_events e where e.task_id = tk1 and e.event_type = 'byggorder_forbedomning'
                                          and e.data ->> 'utforskning' = 'true' and e.data ->> 'modell' = kim)
                        then 'händelsen byggorder_forbedomning saknar utforskningen'
                        when (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o1) is distinct from 'moonshot/' || kim
                        then 'ordern fick inte den utforskade modellen'
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Utforskning (226, 100 %%moonshot/' || kim
                                                                                      || ' med ' || n_k0 || ' avslutade byggförsök i stället för anthropic/' || son || '%'
                        then 'valmotiveringen nämner inte utforskningen: ' || coalesce((select valmotivering from zeus_byggorder where id = o1), 'tom')
                        when coalesce((select granskare_leverantor from zeus_byggorder where id = o1), 'moonshot') = 'moonshot'
                          or coalesce(v ->> 'granskare', 'moonshot/') like 'moonshot/%'
                        then 'granskaren är från samma leverantör som den utforskade byggaren'
                        when v ->> 'granskare_leverantor' is distinct from (select granskare_leverantor from zeus_byggorder where id = o1)
                          or v ->> 'granskare_modell' is distinct from (select granskare_modell from zeus_byggorder where id = o1)
                        then 'svaret anger inte orderns granskare (leverantör och modell): ' || v::text else 'ok' end);
    -- Förbedömningen håller ett transaktionslås på projektet (samtidiga förbedömningar av syskon körs en i taget).
    lock_fel := case when not exists (select 1 from pg_locks l
                                       where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                         and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                         and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                     then 'förbedömningen tog inget lås på projektet' end;

    -- (e) utforskningsmodellen ryms inte i budgeten (3 kr kvar): billigast, inget stopp
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över budget valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when coalesce(v ->> 'utforskning_avstod', '') not like 'moonshot/' || kim || '%3 kr kvar%'
                        then 'återfallet loggades inte: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Utforskning (226) avstod%'
                        then 'valmotiveringen nämner inte återfallet' else 'ok' end);
    -- (e) gränsen: kvar är exakt utforskningsmodellens prognos: den ryms och väljs
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = zeus_modell_prognos_tokens_sek('moonshot', kim, 200000, 3000) where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (v ->> 'kvar_sek')::numeric is distinct from (v ->> 'prognos_sek')::numeric
                        then 'kontroll: kvar är inte lika med prognosen: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                        then 'prognos lika med kvar utforskade inte: ' || v::text else 'ok' end);
    -- (e) negativt: inget ryms (2 kr kvar): Zeus stoppar som förut med det billigaste valet
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := null;
    begin
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      fel := case when coalesce((v ->> 'bygg')::boolean, true) then 'delen byggdes över budget: ' || v::text
                  when coalesce(v ->> 'orsak', '') not like 'Budgeten räcker inte: anthropic/' || son || '%'
                  then 'stoppet gäller inte det billigaste valet: ' || coalesce(v ->> 'orsak', v::text) end;
    exception when others then fel := 'undantag: ' || sqlerrm;
    end;
    res := res || coalesce(fel, 'ok');
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- (e) utforskningsmodellens månadstak nås: billigast, inget stopp
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'ordern stoppades: ' || v::text
                        when v ->> 'modell' is distinct from son then 'över månadstaket valde ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' then 'utforskning loggades som true'
                        when coalesce(v ->> 'utforskning_avstod', '') not like '%månadstak%' then 'återfallet loggades inte: ' || v::text
                        else 'ok' end);
    delete from zeus_modell_budget;

    -- (f) bara en kandidat på steget (kimi flyttad till nivå 3): billigast, ingen utforskning
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'en kandidat gav ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'en kandidat loggades som utforskning: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;

    -- Alla avslutade byggförsök räknas, även fel och tidsgräns: kimi med så många till som slog i tidsgränsen att den
    -- har 7 fler än sonnet (10 i en tom databas) är mer prövad än sonnet. Då är den minst prövade det billigaste
    -- valet, och det är ingen utforskning.
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'moonshot', kim, 'fel', 'tidsgrans226' from generate_series(1, n_s0 - n_k0 + 7);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from son then 'fel och tidsgräns räknades inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod' or v ? 'utforskning_billigast'
                        then 'samma modell som det billigaste loggades som utforskning: ' || v::text else 'ok' end);
    delete from zeus_forsok where provider = 'moonshot' and model = kim and felsignatur = 'tidsgrans226';

    -- Försöken räknas per modell, inte per leverantör: opus (anthropic, färre försök än kimi; inga i en tom databas)
    -- på steget är minst prövad fast anthropic har fler försök än moonshot.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-opus-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or (v ->> 'utforskning') is distinct from 'true'
                          or (v ->> 'utforskning_provade')::int is distinct from n_o0
                        then 'försöken räknades inte per modell: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 3 where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Samma villkor som vanliga valet: en anropbar modell utan kodroutning, eller som inte går via api, prövas inte.
    update zeus_modell_formaga set niva = 2 where provider = 'anthropic' and model = 'claude-haiku-5-5';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from kim then 'modell utan kodroutning: ' || coalesce(v ->> 'modell', v::text) end;
    update zeus_modell_formaga set vag = 'agent' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'anthropic', 'claude-haiku-5-5');
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when v ->> 'modell' is distinct from kim then 'modell utan api: ' || coalesce(v ->> 'modell', v::text) end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'anthropic' and model = 'claude-haiku-5-5';
    update zeus_modell_formaga set niva = 1, vag = 'api' where provider = 'anthropic' and model = 'claude-haiku-5-5';
    res := res || coalesce(fel, 'ok');

    -- (c) negativt: ett godkänt försök på ordern gör den inte till ett omförsök: utforskar
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'godkand');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                        then 'ett godkänt försök stoppade utforskningen: ' || coalesce(v ->> 'modell', v::text) else 'ok' end);
    -- (c) omförsök efter ett försök som slog i tidsgränsen (fel, inte underkänt): utforskar inte heller
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'fel', 'tidsgrans');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'omförsöket efter tidsgränsen utforskade: ' || v::text else 'ok' end);
    -- (c) omförsök efter ett underkänt försök: trappan styr (samma val som med 0 %)
    insert into zeus_forsok (project_id, order_id, task_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    values (p, o2, tk2, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod');
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false' or v ? 'utforskning_avstod'
                        then 'omförsöket utforskade: ' || v::text
                        when (v ->> 'modell', v ->> 'niva') is distinct from (r ->> 'modell', r ->> 'niva')
                        then 'omförsöket följde inte trappan: ' || v::text || ' mot ' || r::text else 'ok' end);

    -- (c) en rättningsorder vars föregående order har ett underkänt försök utforskar inte (del 1 pekar på del 2)
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = o2 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set foregaende = null where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when (r ->> 'utforskning') is distinct from 'true' then 'kontroll: del 1 utan kedja utforskade inte: ' || r::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'rättningsordern utforskade: ' || v::text else 'ok' end);

    -- (d) ägarens modellval gäller före utforskningen
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_beslut_overstyr('forbedomning', (select max(id) from zeus_byggorder_forbedomning where order_id = o3)::text,
                              jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                              'Selftest 226: ägaren vill ha opus för delen.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk3, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from 'claude-opus-5-5' then 'ägarens val gällde inte: ' || coalesce(v ->> 'modell', v::text)
                        when (v ->> 'utforskning') is distinct from 'false' or not v ? 'agarval'
                        then 'ägarens val loggades som utforskning: ' || v::text else 'ok' end);

    -- Utforskningen väljer aldrig en leverantör som har ett syskon som bygger, granskas eller körs. Del 3 bygger med
    -- moonshot: del 1 (100 %) får trappans val i stället för kimi, och byggs inte bredvid ett moonshot-bygge.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    -- 227: del 3 bygger med moonshot, så dess ägarval för nästa försök sätts också till moonshot. Ägarvalet från
    -- prov (d) (opus) skulle annars göra anthropic upptaget, och sedan 227 väntar del 1 när båda leverantörerna på
    -- nivån är upptagna.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: del 3 bygger med kimi.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'leverantor' = 'moonshot' then 'utforskningen valde moonshot bredvid ett moonshot-bygge: ' || v::text
                        when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                        then 'trappans val gällde inte: ' || v::text else 'ok' end);
    -- Del 3 granskas med en annan leverantör men ägaren har valt moonshot för dess nästa försök: moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = 'gemini-3.5-flash-lite' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o3::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 3.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when v ->> 'modell' is distinct from son or (v ->> 'utforskning') is distinct from 'false'
                then 'syskonets ägarval räknades inte som upptaget: ' || v::text end;
    -- Kontroll: del 3 kör inte (planerad): kimi utforskas som förut.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || coalesce(fel, case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                                     then 'kontroll: ett syskon som inte kör hindrade utforskningen: ' || v::text else 'ok' end);

    -- Lika många försök: billigast per godkänt resultat. Sonnet får så många underkända att kimi blir billigast per
    -- godkänt, och kimi lika många avslutade försök som sonnet. Den minst prövade är då trappans val, alltså ingen
    -- utforskning; med en annan ordning vid lika (t.ex. prognosen) hade sonnet valts.
    select count(*), count(*) filter (where resultat = 'godkand') into n_s, g_s from zeus_forsok
     where provider = 'anthropic' and model = son and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat, felsignatur)
    select p, 'bygg', 2, 'anthropic', son, 'underkand', 'ci_rod' from generate_series(1, 2 * g_s);
    n_s := n_s + 2 * g_s;
    select count(*) into n_k from zeus_forsok
     where provider = 'moonshot' and model = kim and uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'moonshot', kim, 'godkand' from generate_series(1, n_s - n_k);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    r := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when r ->> 'modell' is distinct from kim then 'kontroll: kimi är inte billigast per godkänt: ' || r::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'false'
                        then 'lika många försök gav inte den billigaste (som då inte är utforskning): ' || v::text else 'ok' end);

    -- Molnets urval (zeus_moln_nasta_bygge) med ägarens modellval. Del 1 granskas med anthropic; del 2 är äldst och
    -- väntar på att starta; del 3 har ingen byggare (utanför provet, som i 224). Sökvägarna krockar inte.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son, created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = 'gemini-3.5-flash-lite' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval och utan lagrad modell startar ordern inte (kravet på en användbar modell gäller som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 utan modell och utan ägarval valdes' end;
    -- Utan ägarval och med en lagrad modell som inte kan anropas startar ordern inte heller (som förut).
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'deepinfra', bygg_modell = 'moonshotai/Kimi-K3' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                          then 'del 2 med en lagrad modell som inte kan anropas valdes' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Utan ägarval oförändrat: samma leverantör som syskonet väntar, en annan startar.
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid samma leverantör utan ägarval'
                    when not zeus_modell_anropbar('gemini_vertex_eu', 'gemini-3.5-flash-lite') then 'provets granskare kan inte anropas'
                    else 'ok' end);
    -- Samma med ett syskon som bygger (status byggs) i stället för granskas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    byggs_fel := case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startade bredvid ett syskon som bygger med samma leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 med en annan leverantör startade inte (kontroll)' else 'ok' end);
    -- Ägarval till syskonets leverantör (del 2 har kvar moonshot i bygg_leverantor): del 2 väntar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till syskonets leverantör startade del 2' else 'ok' end);
    -- Ägarval till en annan leverantör (del 2 har anthropic i bygg_leverantor, som syskonet): del 2 startar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is distinct from o2 then 'ägarval till en annan leverantör startade inte del 2' else 'ok' end);
    -- Ägarval till en modell som inte kan anropas (ingen nyckel för deepinfra): del 2 startar inte.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'deepinfra', 'modell', 'moonshotai/Kimi-K3'),
                                 'Selftest 226: ägaren vill ha deepinfra för del 2.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_modell_anropbar('deepinfra', 'moonshotai/Kimi-K3') then 'provets modell kan anropas'
                    when zeus_moln_nasta_bygge() is not distinct from o2 then 'ägarval till en modell som inte kan anropas startade del 2'
                    else 'ok' end);
    -- Ett syskon som granskas spärrar med den leverantör som faktiskt kör. Del 1 granskas med anthropic och ägaren
    -- har valt moonshot för dess nästa försök; del 2 (ägarval anthropic) väntar ändå.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 2.');
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'del 2 startade bredvid en anthropic-körning som ägaren överstyrt för nästa försök' else 'ok' end);
    -- Del 1 granskas med moonshot men ägaren har valt anthropic för nästa försök: del 2 (anthropic) väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || (case when zeus_moln_nasta_bygge() is not distinct from o2
                    then 'syskonets ägarval till samma leverantör räknades inte' else 'ok' end);
    -- Kontroll: del 1 granskas med moonshot och ägarvalet är moonshot: del 2 startar. Ett syskon som inte kör
    -- (planerad, anthropic) spärrar inte, oavsett ägarval.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1 igen.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startade inte bredvid ett syskon med en annan leverantör' end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren vill ha sonnet för del 1.');
    perform set_config('request.jwt.claims', '', true);
    m := m || coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                 then 'ett syskon som inte kör spärrade del 2' else 'ok' end);
    -- Modelldelen av den effektiva byggaren: ägarens val är en modell hos samma leverantör (opus) som inte kan
    -- anropas, medan orderns egen modell (sonnet) kan det. Del 1 granskas med moonshot.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'granskas', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 1.');
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 226: ägaren vill ha opus för del 2.');
    perform set_config('request.jwt.claims', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'kontroll: del 2 med opus startade inte' end;
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model = 'claude-opus-5-5';
    m := m || coalesce(fel, case when zeus_modell_anropbar('anthropic', 'claude-opus-5-5') then 'kontroll: opus kan fortfarande anropas'
                                 when not zeus_modell_anropbar('anthropic', son) then 'kontroll: sonnet kan inte anropas'
                                 when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'ägarens modell som inte kan anropas startade del 2' else 'ok' end);
    update zeus_model_prices set aktiv = true where provider = 'anthropic' and model = 'claude-opus-5-5';

    -- Starten använder den effektiva byggaren. Del 2 har ingen lagrad modell och en granskare från moonshot; ägaren
    -- har valt kimi. Del 1 kör inte. Urvalet väljer del 2, och molnets start ger kimi med en granskare från en
    -- annan leverantör, skrivet i ordern.
    -- Utgångsläge som i 188:s självtest: bara zeus-cloud påslagen, växeln och molnet på, inget anrop till GitHub.
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;
    update agent_workers set enabled = false where enabled;
    if exists (select 1 from agent_workers where name = 'zeus-cloud') then
      update agent_workers set enabled = true where name = 'zeus-cloud';
    else
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
    end if;
    update zeus_installningar set varde = 'true' where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null, vald_at = '2000-01-01',
           valmotivering = 'Selftest 226: tidigare val.',
           granskare_leverantor = 'moonshot', granskare_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2.');
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case when zeus_moln_nasta_bygge() is distinct from o2
                                          then 'del 2 utan lagrad modell men med ägarval valdes inte' end);
    -- Säkert stopp: ägarens val går inte längre att använda när körningen startar. Körningen avbryts före start.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov226'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    kid := zeus_moln_begar_intern();
    if start_fel is null and (select byggorder_id from zeus_moln_korningar where id = kid) is distinct from o2 then
      start_fel := 'ingen körning begärdes för del 2: ' || coalesce(zeus_moln_bygghinder(), 'inget hinder');
    end if;
    update zeus_model_prices set aktiv = false where provider = 'moonshot' and model = kim;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4226);
    exception when others then
      stopp_fel := 'starten kastade i stället för att avbryta: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    -- Starten av ordern (zeus_byggorder_starta) nekar också ett ägarval som inte kan användas.
    begin
      perform zeus_byggorder_starta(o2);
      stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta startade ordern med ett ägarval som inte kan anropas');
    exception when others then
      if sqlerrm not like 'zeus_spärr: ägarens modellval%' then
        stopp_fel := coalesce(stopp_fel, 'zeus_byggorder_starta nekade av fel orsak: ' || sqlerrm);
      end if;
    end;
    stopp_fel := coalesce(stopp_fel, case when v is not null then 'starten gav en order fast ägarens val inte kan anropas: ' || v::text
                      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
                           is distinct from 'avbruten:stoppad_fore_start:byggare'
                      then 'körningen avbröts inte före start: '
                           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
                      when (select status from zeus_byggorder where id = o2) <> 'planerad'
                        or (select status from agent_tasks where id = tk2) <> 'pending'
                      then 'ordern eller uppdraget startade' end);
    update zeus_model_prices set aktiv = true where provider = 'moonshot' and model = kim;
    -- Ägaren byter val efter urvalet till en leverantör som ett syskon bygger med: starten avbryts (211:s spärr).
    kid := zeus_moln_begar_intern();
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                 'Selftest 226: ägaren byter till sonnet för del 2.');
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4228);
    exception when others then
      kapp_fel := 'starten kastade: ' || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    kapp_fel := coalesce(kapp_fel, case
      when v is not null then 'starten gav en order bredvid ett syskon med samma leverantör: ' || v::text
      when (select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid)
           is distinct from 'avbruten:stoppad_fore_start:leverantor'
      then 'körningen avbröts inte för leverantören: '
           || coalesce((select status || ':' || coalesce(orsak, '') from zeus_moln_korningar where id = kid), 'ingen')
      when (select status from zeus_byggorder where id = o2) <> 'planerad' then 'ordern startade' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Kontroll: syskonet kör inte, samma val startar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'moonshot', 'modell', kim),
                                 'Selftest 226: ägaren vill ha kimi för del 2 igen.');
    perform set_config('request.jwt.claims', '', true);
    -- Nu går valet att använda: starten ger den effektiva byggaren och granskaren.
    kid := zeus_moln_begar_intern();
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      v := zeus_moln_bygge_start(kid, 4227);
    exception when others then
      start_fel := coalesce(start_fel, 'starten kastade: ' || sqlerrm);
    end;
    perform set_config('request.jwt.claims', '', true);
    start_fel := coalesce(start_fel, case
      when v is null then 'starten gav ingen order'
      when v #>> '{bygg,leverantor}' is distinct from 'moonshot' or v #>> '{bygg,modell}' is distinct from kim
      then 'starten gav inte ägarens modell: ' || v::text
      when coalesce(v #>> '{granskare,leverantor}', 'moonshot') = 'moonshot' or v #>> '{granskare,modell}' is null
      then 'granskaren är inte från en annan leverantör: ' || v::text
      when (select bygg_leverantor || '/' || bygg_modell || ':' || status from zeus_byggorder where id = o2)
           is distinct from 'moonshot/' || kim || ':byggs'
      then 'ordern fick inte den effektiva byggaren'
      when (select granskare_leverantor from zeus_byggorder where id = o2) is distinct from v #>> '{granskare,leverantor}'
      then 'orderns granskare stämmer inte med starten'
      when not exists (select 1 from agent_events where event_type = 'byggorder_agarval_startad' and data ->> 'order' = o2::text)
      then 'händelsen byggorder_agarval_startad saknas'
      when coalesce((select valmotivering from zeus_byggorder where id = o2), '') not like 'Ägarens val (226, överstyrning %): moonshot/' || kim || '%'
        or (select vald_at from zeus_byggorder where id = o2) is distinct from now()
      then 'orderns valmotivering och vald_at anger inte ägarens val: '
           || coalesce((select valmotivering from zeus_byggorder where id = o2), 'tom') end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := '(a) 0 %: alltid billigast, utforskning false loggas'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'gränsen: orderns tal ur md5 (189/190) avgör, procent = talet utforskar inte, talet + 1 gör det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := '(b) 100 %: minst prövade modellen på steget (andra uppgiftstyper räknas inte)'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := '(b) utforskningen loggas i valet, förbedömningens rad, händelsen och valmotiveringen; granskaren från en annan leverantör'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := '(e) utforskningsmodellen över budget: billigast i stället, inget stopp'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := '(e) gränsen: prognos lika med kvar ryms'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := '(e) negativt: ryms inte heller det billigaste stoppar Zeus som förut'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := '(e) utforskningsmodellens månadstak nås: billigast i stället, inget stopp'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := '(f) bara en kandidat på steget: billigast, ingen utforskning'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'fel och tidsgräns räknas som prövade; samma modell som billigast är ingen utforskning'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'försöken räknas per modell, inte per leverantör'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'samma villkor: utan kodroutning eller utan api prövas modellen inte'; ok := res[12] = 'ok'; detalj := res[12]; return next;
  test := '(c) negativt: ett godkänt försök på ordern hindrar inte utforskningen'; ok := res[13] = 'ok'; detalj := res[13]; return next;
  test := '(c) omförsök efter ett försök som slog i tidsgränsen: ingen utforskning'; ok := res[14] = 'ok'; detalj := res[14]; return next;
  test := '(c) omförsök efter ett underkänt försök: trappan styr, ingen utforskning'; ok := res[15] = 'ok'; detalj := res[15]; return next;
  test := '(c) rättningsorder: ett underkänt försök på föregående order hindrar utforskningen'; ok := res[16] = 'ok'; detalj := res[16]; return next;
  test := '(d) ägarens modellval gäller före utforskningen'; ok := res[17] = 'ok'; detalj := res[17]; return next;
  test := 'upptagen leverantör: ett syskon som bygger med leverantören utforskas inte'; ok := res[18] = 'ok'; detalj := res[18]; return next;
  test := 'upptagen leverantör: syskonets ägarval räknas, ett syskon som inte kör hindrar inte'; ok := res[19] = 'ok'; detalj := res[19]; return next;
  test := 'lika många försök: billigast per godkänt resultat'; ok := res[20] = 'ok'; detalj := res[20]; return next;
  test := 'molnet: utan ägarval oförändrat, samma leverantör som ett syskon som granskas väntar'; ok := m[1] = 'ok'; detalj := m[1]; return next;
  test := 'molnet: samma leverantör som ett syskon som bygger väntar'; ok := byggs_fel is null; detalj := byggs_fel; return next;
  test := 'molnet: utan ägarval oförändrat, en annan leverantör startar'; ok := m[2] = 'ok'; detalj := m[2]; return next;
  test := 'molnet: ägarval till syskonets leverantör väntar'; ok := m[3] = 'ok'; detalj := m[3]; return next;
  test := 'molnet: ägarval till en annan leverantör startar bredvid syskonet med den ursprungliga'; ok := m[4] = 'ok'; detalj := m[4]; return next;
  test := 'molnet: ägarval till en modell som inte kan anropas startar inte'; ok := m[5] = 'ok'; detalj := m[5]; return next;
  test := 'molnet: ett syskon som kör spärrar med sin faktiska leverantör, även när ägaren valt en annan för nästa försök'; ok := m[6] = 'ok'; detalj := m[6]; return next;
  test := 'molnet: ett syskon som kör spärrar också med sitt ägarval för nästa försök'; ok := m[7] = 'ok'; detalj := m[7]; return next;
  test := 'molnet: kontroll, annan leverantör startar och ett syskon som inte kör spärrar inte'; ok := m[8] = 'ok'; detalj := m[8]; return next;
  test := 'molnet: modelldelen av ägarvalet, en modell hos samma leverantör som inte kan anropas startar inte'; ok := m[9] = 'ok'; detalj := m[9]; return next;
  test := 'molnet: modellkravet med den effektiva byggaren (utan modell och ägarval väljs ordern inte, med ägarval väljs den); starten ger ägarens modell och en granskare från en annan leverantör'; ok := start_fel is null; detalj := start_fel; return next;
  test := 'molnet: går ägarens val inte att använda vid starten avbryts körningen före start'; ok := stopp_fel is null; detalj := stopp_fel; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := lock_fel is null; detalj := lock_fel; return next;
  test := 'molnet: ett ägarval som byts efter urvalet till ett syskons leverantör avbryter starten'; ok := kapp_fel is null; detalj := kapp_fel; return next;
  test := '(g) rättigheter: förbedömningen och molnets start bara för service_role, byggaren och självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_utforska_226()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_byggare(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_starta(uuid,uuid)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_bygge_start(uuid,bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_bygge_start(uuid,bigint)', 'execute');
  detalj := null; return next;
  test := 'inställningen: bygge.modell_utforska_procent finns med standard 10 och max 50';
  ok := exists (select 1 from zeus_installningar where nyckel = 'bygge.modell_utforska_procent' and standard = '10'::jsonb and max = 50);
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_utforska_226() from public, anon, authenticated, service_role;

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_trappan_227();  Allt rullas tillbaka.
-- Underlaget: på nivå 2 är Anthropic Sonnet billigast och Kimi via Moonshot näst billigast; på nivå 3 finns opus och
-- fable (anthropic). Del 1 förbedöms; del 2 och 3 är syskon som bygger eller körs. Ett annat projekt har en egen order.
create or replace function zeus_selftest_trappan_227()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb; v jsonb; ide uuid; p uuid; p2 uuid; o1 uuid; o2 uuid; o3 uuid; ox uuid; tk1 uuid; tk2 uuid; tk3 uuid;
  msg text; i int; fel text; n int; n_k int; n_s int; n_f int; g_a int; a_a int;
  x record;
  son text := 'claude-sonnet-5-5';
  kim text := 'kimi-k3';
  fla text := 'gemini-3.5-flash-lite';
  res text[] := array[]::text[];
  w text[] := array[]::text[];
  o4 uuid; f_id bigint; av_fel text;
  bed jsonb := jsonb_build_object('typ', 'kod', 'svarighet', 'medel', 'min_niva', 2, 'tokens_in', 200000, 'tokens_out', 3000,
                                  'minuter', 8, 'risk_tid', 'lag', 'dela', false, 'delningsforslag', '[]'::jsonb,
                                  'motivering', 'Selftest 227: en liten del.');
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Vy A', 'mal', 'Vy A i appen.', 'klart_nar', jsonb_build_array('a'),
                       'sokvagar', jsonb_build_array('web/a.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Vy B', 'mal', 'Vy B i appen.', 'klart_nar', jsonb_build_array('b'),
                       'sokvagar', jsonb_build_array('web/b.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 3, 'titel', 'Vy C', 'mal', 'Vy C i appen.', 'klart_nar', jsonb_build_array('c'),
                       'sokvagar', jsonb_build_array('web/c.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5),
    jsonb_build_object('nr', 4, 'titel', 'Vy D', 'mal', 'Vy D i appen.', 'klart_nar', jsonb_build_array('d'),
                       'sokvagar', jsonb_build_array('web/d.js'), 'beror_pa', '[]'::jsonb, 'uppskattad_sek', 5));
  idedata jsonb := jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/227')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet');
begin
  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set max = 100 where nyckel = 'bygge.modell_utforska_procent';  -- bara i provet
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    update zeus_installningar set varde = '4' where nyckel = 'bygge.vanta_max_timmar';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    delete from zeus_modell_budget;
    -- Två projekt: p med tre delar och p2 med en del.
    for i in 1..2 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_skapa('Trappan självtest 227 ' || i, idedata, null);
      ide := (r ->> 'ide_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', owner_claims, true);
      r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                            1000, 0, 0, array[]::text[], null, 0);
      if i = 1 then p := (r ->> 'project_id')::uuid; else p2 := (r ->> 'project_id')::uuid; end if;
      perform set_config('request.jwt.claims', '', true);
      r := zeus_byggplan_foresla((r ->> 'project_id')::uuid, case when i = 1 then delar else jsonb_build_array(delar -> 0) end,
                                 'Selftest 227: plan ' || i || '.');
      perform set_config('request.jwt.claims', owner_claims, true);
      if i = 1 then
        o1 := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      else
        ox := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
      end if;
      perform set_config('request.jwt.claims', '', true);
    end loop;
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id in (p, p2);
    for i in 1..3 loop
      exit when zeus_byggorder_nasta(p) is null;
    end loop;
    select id into o2 from zeus_byggorder where project_id = p and del_nr = 2;
    select id into o3 from zeus_byggorder where project_id = p and del_nr = 3;
    if o1 is null or o2 is null or o3 is null or ox is null then
      raise exception 'provet fick inte fyra ordrar';
    end if;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o1 || '] Del 1: Vy A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk1;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o2 || '] Del 2: Vy B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk2;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o3 || '] Del 3: Vy C', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
    returning id into tk3;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk1, budget_sek = 100, bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set task_id = tk2, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o2;
    update zeus_byggorder set task_id = tk3, budget_sek = 100, bygg_leverantor = null, bygg_modell = null where id = o3;
    update zeus_byggorder set bygg_leverantor = null, bygg_modell = null where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);

    -- Sonnet har tre avslutade byggförsök fler än kimi, så kimi är minst prövad när utforskningen är på (i en tom
    -- databas: sonnet tre, kimi inga). Räkningen i förbedömningen är global per modell, så provet läser befintliga
    -- byggförsök och fyller bara på där premisserna annars inte håller: sonnet och opus har andel godkända minst
    -- 0,75 (eller okänd), så att sonnet är billigast på nivå 2 och opus på nivå 3.
    for x in select * from (values ('anthropic', son), ('anthropic', 'claude-opus-5-5')) z(prov, modell) loop
      select count(*) filter (where resultat = 'godkand'), count(*) filter (where resultat = 'godkand' or zeus_forsok_underkant(resultat, felsignatur))
        into g_a, a_a from zeus_forsok where provider = x.prov and model = x.modell and uppgiftstyp = 'bygg';
      if a_a >= 3 and g_a < 0.75 * a_a then
        insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
        select p, 'bygg', case when x.modell = son then 2 else 3 end, x.prov, x.modell, 'godkand' from generate_series(1, 3 * a_a - 4 * g_a);
      end if;
    end loop;
    select count(*) filter (where provider = 'moonshot' and model = kim), count(*) filter (where provider = 'anthropic' and model = son)
      into n_k, n_s from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 2, 'anthropic', son, 'godkand' from generate_series(1, greatest(n_k + 3 - n_s, 0));

    -- 1. Inga syskon som kör: samma val som i 226 (nivå 2: sonnet; lägsta nivå 3: opus), ingen upptagen leverantör.
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    r := zeus_byggorder_forbedomning_spara(tk1, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when v ->> 'modell' is distinct from son or (v ->> 'niva')::int is distinct from 2
                        then 'nivå 2 gav inte sonnet: ' || v::text
                        when r ->> 'modell' is distinct from 'claude-opus-5-5' or (r ->> 'niva')::int is distinct from 3
                        then 'lägsta nivå 3 gav inte opus: ' || r::text
                        when v ? 'upptagna' or v ? 'upptagen_billigast' or r ? 'upptagna'
                        then 'upptagna leverantörer loggades utan syskon: ' || v::text else 'ok' end);

    -- 2. Del 3 bygger med anthropic: trappan väljer den billigaste lediga på samma nivå (kimi), inte en högre nivå.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when not coalesce((v ->> 'bygg')::boolean, false) then 'delen byggdes inte: ' || v::text
                        when v ->> 'modell' is distinct from kim or (v ->> 'niva')::int is distinct from 2
                        then 'trappan valde inte kimi på nivå 2: ' || v::text
                        when v ->> 'upptagen_billigast' is distinct from 'anthropic/' || son
                          or (v ->> 'egen_modell') is distinct from 'false' or v -> 'upptagna' is distinct from '["anthropic"]'::jsonb
                        then 'valet loggade inte den upptagna leverantören: ' || v::text
                        when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%Upptagen leverantör (227)%'
                        then 'valmotiveringen nämner inte den upptagna leverantören'
                        when (v ->> 'utforskning') is distinct from 'false' then 'trappans byte loggades som utforskning' else 'ok' end);

    -- 3. Del 2 bygger med moonshot också: ingen ledig modell på nivå 2. Ordern går inte till nivå 3 och stoppas inte;
    -- den väntar. Uppdraget är pending med nasta_forsok_at, ordern planerad, och orsaken loggas.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') is distinct from 'true'
                        then 'ordern väntade inte: ' || v::text
                        when (select status from agent_tasks where id = tk1) is distinct from 'pending'
                          or coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                             not between now() + interval '1 minute' and now() + interval '3 minutes'
                          or (select claimed_by from agent_tasks where id = tk1) is not null
                        then 'uppdraget lämnades inte tillbaka som väntande'
                        when (select status from zeus_byggorder where id = o1) is distinct from 'planerad'
                          or coalesce((select utfall from zeus_byggorder where id = o1), '') not like 'Väntar på en ledig leverantör (227)%'
                        then 'ordern är inte planerad med orsaken'
                        when not exists (select 1 from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_vantar'
                                          and data -> 'upptagna' ? 'moonshot' and data -> 'upptagna' ? 'anthropic')
                        then 'händelsen byggorder_forbedomning_vantar saknas'
                        when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                          or coalesce(v ->> 'orsak', '') like '%Ingen modell%'
                        then 'ordern stoppades i stället för att vänta'
                        when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                             is distinct from 'true'
                          or (select f.steg from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1) is distinct from 2
                        then 'förbedömningens rad saknar väntan eller lämnade nivå 2' else 'ok' end);

    -- Med väntan av (bygge.vanta_pa) byggs ordern som i 226 med trappans val, och urvalet väntar inte.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    begin
      v := zeus_byggorder_forbedomning_spara(tk1, bed);
      av_fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                       or (v ->> 'vanta_av') is distinct from 'true'
                     then 'väntan av gav inte trappans val: ' || v::text
                     when (select f.val ->> 'vanta' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                          is not distinct from 'true' then 'väntan av gav en väntan' end;
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      if sqlerrm <> 'zeus_selftest_delrollback' then av_fel := coalesce(av_fel, 'undantag: ' || sqlerrm); end if;
    end;
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';
    -- Väntetiden växer: 2, 4, 8 … minuter, högst 60. Den andra väntan ger 4 minuter.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'den andra förbedömningen väntade inte: ' || v::text
                    when (select f.val ->> 'vanta_nr' from zeus_byggorder_forbedomning f where f.order_id = o1 order by f.id desc limit 1)
                         is distinct from '2' then 'väntans nummer är inte 2'
                    when coalesce((select nasta_forsok_at from agent_tasks where id = tk1), '-infinity')
                         not between now() + interval '3 minutes' and now() + interval '5 minutes'
                    then 'den andra väntetiden är inte 4 minuter'
                    when zeus_byggorder_vantetid(1) <> interval '2 minutes' or zeus_byggorder_vantetid(3) <> interval '8 minutes'
                      or zeus_byggorder_vantetid(6) <> interval '60 minutes' or zeus_byggorder_vantetid(20) <> interval '60 minutes'
                    then 'väntetiden växer inte som 2, 4, 8 … högst 60 minuter' else 'ok' end);
    -- Taket, antal: med bygge.vanta_max_antal 2 byggs ordern vid den tredje förbedömningen som i 226, med trappans
    -- billigaste val fast dess leverantör är upptagen.
    update zeus_installningar set varde = '2' where nyckel = 'bygge.vanta_max_antal';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from son
                      or (v ->> 'vantetak') is distinct from 'true'
                    then 'taket för antal väntor gav inte trappans val: ' || v::text
                    when coalesce((select valmotivering from zeus_byggorder where id = o1), '') not like '%taket för väntan är nått%'
                    then 'valmotiveringen nämner inte taket' else 'ok' end);
    -- Taket, tid: den första väntan i följden ligger 5 timmar bakåt (bygge.vanta_max_timmar 4): ordern byggs.
    update agent_tasks set status = 'running', started_at = now() where id = tk1;
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: en ny följd började inte med en väntan: ' || v::text end;
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '5 hours'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when not coalesce((v ->> 'bygg')::boolean, false) or (v ->> 'vantetak') is distinct from 'true'
                                 then 'taket för väntetid gav inte trappans val: ' || v::text else 'ok' end);
    -- Budget och tak (P2): den lediga modellen (kimi) ryms inte i orderns budget eller i sitt månadstak. Ordern väntar
    -- i stället för att fråga ägaren.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    update zeus_byggorder set budget_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    select count(*) into n from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över budget gav inte väntan: ' || v::text end;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into zeus_modell_budget (provider, model, tak_sek_manad) values ('moonshot', kim, 1);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true' then 'ledig modell över månadstaket gav inte väntan: ' || v::text end);
    delete from zeus_modell_budget;
    fel := coalesce(fel, case when (select count(*) from agent_events where task_id = tk1 and event_type = 'byggorder_forbedomning_stopp') <> n
                              then 'ordern stoppades med en fråga i stället för att vänta' end);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || coalesce(fel, case when v ->> 'modell' is distinct from kim then 'kontroll: kimi valdes inte inom budget: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4. Orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån (flash-lite på nivå 3,
    -- routad för koda-liten). På nivå 1 behålls det inte, och ordern väntar.
    update zeus_modell_formaga set niva = 3 where provider = 'gemini_vertex_eu' and model = fla;
    insert into zeus_routing (klass, ordning, provider, model)
    values ('koda-liten', (select max(ordning) + 1 from zeus_routing where klass = 'koda-liten'), 'gemini_vertex_eu', fla);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := case when not coalesce((v ->> 'bygg')::boolean, false) or v ->> 'modell' is distinct from fla
                  or (v ->> 'egen_modell') is distinct from 'true'
                then 'orderns eget lediga val behölls inte: ' || v::text end;
    -- Orderns eget val ryms inte i budgeten (0,40 kr): ordern väntar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.4, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    w := w || (case when (v ->> 'vanta') is distinct from 'true' then 'orderns eget val över budget gav inte väntan: ' || v::text else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100, bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- En utforskning på det egna valets nivå (3) byter bort det egna valet: egen_modell blir false. Kimi ligger på
    -- nivå 3 och är minst prövad: flash-lite får tre försök, och fler om det behövs för att ha fler än kimi
    -- (befintliga försök räknas, se ovan). Anthropic är upptagen, moonshot är ledig.
    update zeus_modell_formaga set niva = 3 where provider = 'moonshot' and model = kim;
    select count(*) filter (where provider = 'gemini_vertex_eu' and model = fla) into n_f from zeus_forsok where uppgiftstyp = 'bygg';
    insert into zeus_forsok (project_id, uppgiftstyp, niva, provider, model, resultat)
    select p, 'bygg', 3, 'gemini_vertex_eu', fla, 'godkand' from generate_series(1, greatest(3, n_k - n_f + 1));
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    w := w || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                      or (v ->> 'egen_modell') is distinct from 'false'
                    then 'utforskningen bytte inte bort det egna valet: ' || v::text else 'ok' end);
    update zeus_modell_formaga set niva = 2 where provider = 'moonshot' and model = kim;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_modell_formaga set niva = 1 where provider = 'gemini_vertex_eu' and model = fla;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    fel := coalesce(fel, case when (v ->> 'vanta') is distinct from 'true'
                              then 'orderns eget val under nivån behölls: ' || v::text end);
    delete from zeus_routing where klass = 'koda-liten' and provider = 'gemini_vertex_eu' and model = fla;
    res := res || coalesce(fel, 'ok');
    -- Ägarens val styr som förut, även när leverantören har ett syskon som kör (urvalet har redan prövat det).
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o1::text, jsonb_build_object('leverantor', 'anthropic', 'modell', 'claude-opus-5-5'),
                                 'Selftest 227: ägaren vill ha opus för del 1.');
    perform set_config('request.jwt.claims', '', true);
    v := zeus_byggorder_forbedomning_spara(tk1, bed);
    res := res || (case when v ->> 'modell' is distinct from 'claude-opus-5-5' or v ? 'upptagen_billigast' or (v ->> 'vanta') = 'true'
                        then 'ägarens val följdes inte: ' || v::text else 'ok' end);

    -- 5–7 med del 1 utan ägarval: del 4, som inte är ett syskon, och ordern själv. Del 1 (ny order i p) är ox:s motsvarighet.
    -- Från och med här förbedöms del 2 (o2), som inte har något ägarval.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o1, o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'pending', nasta_forsok_at = null where id in (tk1, tk2, tk3) and status <> 'pending';
    update zeus_installningar set varde = '100' where nyckel = 'bygge.modell_utforska_procent';
    -- Kontroll: inget syskon kör, del 2 utforskar kimi.
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                then 'kontroll: del 2 utforskade inte kimi: ' || v::text end;
    -- 5. Ett syskon med en aktiv körning men status planerad (del 3, moonshot): moonshot är upptagen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk3, (select forsok from agent_tasks where id = tk3), o3);
    perform set_config('zeus.moln_korning_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || coalesce(fel, case when v ->> 'leverantor' = 'moonshot' or (v ->> 'utforskning') is distinct from 'false'
                                     then 'ett syskon med en aktiv körning räknades inte: ' || v::text else 'ok' end);
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov227'
     where byggorder_id = o3 and status in ('begard', 'startad');
    perform set_config('zeus.moln_korning_fn', '', true);
    -- 6. En order i ett annat projekt som bygger med moonshot är inget syskon: del 2 utforskar kimi.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true' or v ? 'upptagna'
                        then 'en order i ett annat projekt räknades som syskon: ' || v::text else 'ok' end);
    -- 7. Ordern själv (del 2 bygger med moonshot) är inget syskon: kimi utforskas, och trappan väljer sonnet fast
    -- del 2:s egen bygg_leverantor är anthropic.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggorder_forbedomning_spara(tk2, bed);
    res := res || (case when v ->> 'modell' is distinct from kim or (v ->> 'utforskning') is distinct from 'true'
                        then 'ordern räknades som sitt eget syskon i utforskningen: ' || v::text
                        when r ->> 'modell' is distinct from son or r ? 'upptagen_billigast'
                        then 'ordern räknades som sitt eget syskon i trappan: ' || r::text else 'ok' end);

    -- Inget dödläge mellan två ordrar: del 2 (anthropic) och del 3 (moonshot) byggs samtidigt och förbedöms efter
    -- varandra. Båda bygger, med olika leverantörer, och ingen väntar på den andra.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o2;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    r := zeus_byggorder_forbedomning_spara(tk3, bed);
    w := w || (case when not coalesce((v ->> 'bygg')::boolean, false) or not coalesce((r ->> 'bygg')::boolean, false)
                    then 'en av två samtidiga ordrar väntade: ' || v::text || ' / ' || r::text
                    when v ->> 'leverantor' = r ->> 'leverantor' then 'två samtidiga ordrar fick samma leverantör'
                    else 'ok' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'anthropic', bygg_modell = son where id in (o2, o3);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 8. Låset: förbedömningen håller ett transaktionslås på projektet.
    res := res || (case when exists (select 1 from pg_locks l
                                      where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted and l.objsubid = 2
                                        and l.classid::bigint = ((hashtext('zeus_forbedomning_projekt')::bigint + 4294967296) % 4294967296)
                                        and l.objid::bigint = ((hashtext(p::text)::bigint + 4294967296) % 4294967296))
                        then 'ok' else 'förbedömningen tog inget lås på projektet' end);

    -- 9. Urvalet startar ett uppdrag igen efter en körning som väntade, men inte efter ett annat avbrott.
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;  -- 188
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', created_at = '2000-01-01',
           granskare_leverantor = 'gemini_vertex_eu', granskare_modell = fla where id = o2;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o1, o3);
    update zeus_byggorder set status = 'planerad' where id = ox;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'vantar_leverantor'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    fel := case when zeus_moln_nasta_bygge() is distinct from o2 then 'del 2 startades inte igen efter en väntan' end;
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk2, (select forsok from agent_tasks where id = tk2), o2);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'runtime_fel'
     where byggorder_id = o2 and status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    res := res || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                     then 'kontroll: del 2 startades igen efter ett fel'
                                     when zeus_moln_omforsokbar('vantar_leverantor')
                                     then 'väntan räknas som en utebliven start' else 'ok' end);

    -- Urvalet avgör väntan innan någon körning startas. Del 2 väntar (del 1 bygger med anthropic, del 3 med moonshot,
    -- del 2:s eget val är på nivå 1). Urvalet hoppar över del 2 så länge ingen leverantör på nivån är ledig och
    -- väntetiden inte har gått, och en väntande order tar ingen av projektets platser.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'anthropic', bygg_modell = son where id = o1;
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    update zeus_byggorder set status = 'planerad', bygg_leverantor = 'gemini_vertex_eu', bygg_modell = fla where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set forsok = forsok + 1 where id = tk2;  -- provets tidigare körningar gäller ett tidigare försök
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk2;
    v := zeus_byggorder_forbedomning_spara(tk2, bed);
    fel := case when (v ->> 'vanta') is distinct from 'true' then 'kontroll: del 2 väntade inte: ' || v::text
                when not zeus_byggorder_vantar(o2) then 'zeus_byggorder_vantar säger att del 2 inte väntar'
                when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end;
    -- Uppdragets egen nasta_forsok_at läggs bakåt, så att bara urvalets väntan (zeus_byggorder_vantar) prövas nedan.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set nasta_forsok_at = now() - interval '1 minute' where id = tk2;
    perform set_config('zeus.uppdrag_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'urvalet startade del 2 under väntan' end);
    -- En väntande order tar ingen plats: del 4 skapas fast tre delar är öppna (gränsen är tre).
    o4 := zeus_byggorder_nasta(p);
    w := w || (case when o4 is null or (select del_nr from zeus_byggorder where id = o4) <> 4
                    then 'del 4 skapades inte bredvid en väntande order' else 'ok' end);
    -- Moonshot blir ledig, men väntetiden (2 min) har inte gått: del 2 startas inte än.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad', bygg_leverantor = null, bygg_modell = null where id in (o3, o4);
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2 then 'del 2 startades före väntetiden' end);
    -- Taket i urvalet: med bygge.vanta_max_antal 1 väntar del 2 inte längre, och urvalet startar den direkt.
    update zeus_installningar set varde = '1' where nyckel = 'bygge.vanta_max_antal';
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2 then 'urvalet startade inte del 2 när taket var nått' end);
    update zeus_installningar set varde = '6' where nyckel = 'bygge.vanta_max_antal';
    -- Väntetiden har gått (väntan för 10 minuter sedan): del 2 startas.
    update zeus_byggorder_forbedomning set skapad_at = now() - interval '10 minutes'
     where id = (select max(id) from zeus_byggorder_forbedomning where order_id = o2);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is distinct from o2
                              then 'del 2 startades inte när moonshot blev ledig och väntetiden hade gått' end);
    -- Den lediga modellen ryms inte i del 2:s budget (3 kr): del 2 väntar kvar.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 3 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    fel := coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                              then 'del 2 startades fast den lediga modellen inte ryms i budgeten' end);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 100 where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Och omvänt: väntetiden har gått men ingen leverantör på nivån är ledig: del 2 startas inte.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'byggs', bygg_leverantor = 'moonshot', bygg_modell = kim where id = o3;
    perform set_config('zeus.byggorder_fn', '', true);
    w := w || coalesce(fel, case when zeus_moln_nasta_bygge() is not distinct from o2
                                 then 'del 2 startades fast ingen leverantör på nivån är ledig' else 'ok' end);
    -- Ägarens modellval gäller före väntan (210), och med väntan av väntar urvalet inte. Prövas i en återrullad
    -- deltransaktion, så att ägarvalet inte påverkar proven efter.
    fel := case when not zeus_byggorder_vantar(o2) then 'kontroll: del 2 väntar inte' end;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_beslut_overstyr('byggorder', o2::text, jsonb_build_object('leverantor', 'anthropic', 'modell', son),
                                   'Selftest 227: ägaren vill ha sonnet för del 2.');
      perform set_config('request.jwt.claims', '', true);
      fel := coalesce(fel, case when zeus_byggorder_vantar(o2) then 'del 2 väntar fast ägaren har valt modell' end);
      raise exception 'zeus_selftest_delrollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_selftest_delrollback' then fel := coalesce(fel, 'undantag: ' || sqlerrm); end if;
    end;
    w := w || coalesce(fel, 'ok');
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.vanta_pa';
    av_fel := coalesce(av_fel, case when zeus_byggorder_vantar(o2) then 'urvalet väntar fast väntan är av' end);
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.vanta_pa';

    -- 10. Utan syskon och utan anropbar modell på nivån stoppar Zeus som förut med "Ingen modell".
    update zeus_model_prices set aktiv = false where provider = 'anthropic' and model in ('claude-opus-5-5', 'claude-fable-5-1');
    v := zeus_byggorder_forbedomning_spara(tk2, bed || jsonb_build_object('min_niva', 3));
    res := res || (case when coalesce((v ->> 'bygg')::boolean, true) or (v ->> 'vanta') = 'true'
                          or coalesce(v ->> 'orsak', '') not like '%Ingen modell på nivå 3%'
                        then 'stoppet Ingen modell ändrades: ' || v::text else 'ok' end);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  if msg is not null then
    test := 'uppställning'; ok := false; detalj := msg; return next; return;
  end if;
  test := 'utan syskon som kör: samma nivå och val som i 226'; ok := res[1] = 'ok'; detalj := res[1]; return next;
  test := 'upptagen leverantör: trappan väljer den billigaste lediga på samma nivå och loggar det'; ok := res[2] = 'ok'; detalj := res[2]; return next;
  test := 'ingen ledig modell på nivån: ordern väntar (pending, planerad, orsak), stoppas inte och går inte till en högre nivå'; ok := res[3] = 'ok'; detalj := res[3]; return next;
  test := 'orderns eget val behålls när dess leverantör är ledig och modellen är minst på nivån, annars väntar ordern'; ok := res[4] = 'ok'; detalj := res[4]; return next;
  test := 'ägarens val styr som förut'; ok := res[5] = 'ok'; detalj := res[5]; return next;
  test := 'ett syskon med en aktiv körning men status planerad räknas som upptaget (226:202)'; ok := res[6] = 'ok'; detalj := res[6]; return next;
  test := 'en order i ett annat projekt är inget syskon'; ok := res[7] = 'ok'; detalj := res[7]; return next;
  test := 'ordern själv är inget syskon, varken i utforskningen eller i trappan'; ok := res[8] = 'ok'; detalj := res[8]; return next;
  test := 'låset: förbedömningen håller ett transaktionslås på projektet'; ok := res[9] = 'ok'; detalj := res[9]; return next;
  test := 'urvalet startar uppdraget igen efter en väntan men inte efter ett annat avbrott'; ok := res[10] = 'ok'; detalj := res[10]; return next;
  test := 'utan syskon: stoppet Ingen modell är oförändrat'; ok := res[11] = 'ok'; detalj := res[11]; return next;
  test := 'väntetiden växer (2, 4, 8 … högst 60 min) och väntans nummer sparas'; ok := w[1] = 'ok'; detalj := w[1]; return next;
  test := 'taket: efter bygge.vanta_max_antal väntor byggs ordern med trappans val (som i 226)'; ok := w[2] = 'ok'; detalj := w[2]; return next;
  test := 'taket: efter bygge.vanta_max_timmar sedan första väntan byggs ordern med trappans val'; ok := w[3] = 'ok'; detalj := w[3]; return next;
  test := 'budget: en ledig modell över budget eller månadstak ger väntan, ingen fråga'; ok := w[4] = 'ok'; detalj := w[4]; return next;
  test := 'budget: orderns eget val över budget ger väntan'; ok := w[5] = 'ok'; detalj := w[5]; return next;
  test := 'utforskning på det egna valets nivå byter bort det (egen_modell false)'; ok := w[6] = 'ok'; detalj := w[6]; return next;
  test := 'inget dödläge: två samtidiga ordrar bygger med olika leverantörer'; ok := w[7] = 'ok'; detalj := w[7]; return next;
  test := 'platser: en väntande order tar ingen av projektets platser'; ok := w[8] = 'ok'; detalj := w[8]; return next;
  test := 'urvalet avgör väntan: ingen körning under väntan, start först när en leverantör är ledig och väntetiden gått'; ok := w[9] = 'ok'; detalj := w[9]; return next;
  test := 'ägarens modellval gäller före väntan i urvalet (210)'; ok := w[10] = 'ok'; detalj := w[10]; return next;
  test := 'bygge.vanta_pa av: trappans val som i 226 och ingen väntan i urvalet'; ok := av_fel is null; detalj := av_fel; return next;
  test := 'rättigheter: förbedömningen bara för service_role, självtestet för ingen API-roll';
  ok := not has_function_privilege('authenticated', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and has_function_privilege('service_role', 'zeus_byggorder_forbedomning_spara(uuid,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_nasta_bygge()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggorder_vantar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_upptagna(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_trappan_227()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_trappan_227()', 'execute');
  detalj := null; return next;
end $$;

revoke all on function zeus_selftest_trappan_227() from public, anon, authenticated, service_role;
