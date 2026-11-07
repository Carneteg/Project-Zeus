-- 264: stillastående reservationer i växeln släpps som osaker, med värsta fallet kvar i taket
-- [C-listad: rör växelns reservationer, som räknas mot totaltaket, och vidgar 163:s engångsbehörighet för
-- avstämningen; Tobias mergar och säger ja till driften].
--
-- Läget i drift 2026-11-07: beteendevakten (262) har kontrollen reservation röd. 11 rader i zeus_vaxel_log står i
-- status reserverad, 68,97 kr, den äldsta från 2026-10-19 (41ac948f). Tio av dem har växeln själv avslutat med
-- "leverantorssvar_osakert; reservation behålls" efter 120 s (vaxel.timeout_s): leverantören svarade inte i tid, och
-- växeln vet inte om anropet debiterades. Växeln sätter då status osaker bara i klassen research
-- (supabase/functions/vaxel/index.ts); i andra klasser lämnas raden som reserverad, för alltid. Den elfte (41ac948f,
-- research) avslutades aldrig alls. Ingen funktion släpper en sådan reservation, och 261 skriver medvetet aldrig i
-- zeus_vaxel_log.
--
-- Valet: status osaker, inte en ny status och inte klar.
--   * osaker finns redan för exakt det här (146, 164): "leverantörens kostnad är okänd; hela reservationen ligger kvar
--     tills ägaren stämt av". 164:s uppdateringsgrind tillåter reserverad -> osaker i alla klasser bara med oförändrat
--     belopp, och ett osäkert anrop avslutas sedan bara av ägaren med zeus_vaxel_avstam (klar med verklig kostnad, eller
--     fel för 0 kr). Ingen ny status, kolumn eller grind behövs.
--   * Taket räknar osaker precis som reserverad: zeus_manad_kostnad (och därmed zeus_budget_global_total, 146/252)
--     summerar kostnad_sek för alla växelrader i månaden oavsett status, takten (252) och uppdragets summa räknar
--     reserverad, klar, fel och osaker, och idempotensindexet (164) håller nyckeln upptagen för båda. Släppet ändrar
--     därför inte totalen med ett öre: värsta fallet står kvar som osäker kostnad tills ägaren stämmer av.
--   * Det försiktiga valet: leverantören kan ha debiterat, så beloppet blir aldrig 0 och raden blir aldrig klar med en
--     påhittad kostnad. Ingen rad tas bort. Ett osäkert researchanrop spärrar (som förut, 146) nya researchanrop i samma
--     lärandeförsök tills ägaren stämt av, och ett osäkert anrop i en v5-pilot stänger piloten (167), som när växeln själv
--     sätter osaker.
--
-- 1. zeus_reservation_slapp(omfång, nu): rader i status reserverad som är äldre än zeus_reservation_grans_min() blir
--    osaker med oförändrad kostnad_sek; fel får en rad om släppet. Bara rader vars uppdrag är avslutat (completed,
--    failed, cancelled eller done_test, alla slutstatusar i agent_tasks_status_check, 001) eller som saknar uppdrag släpps: 143:s granskning (zeus_granskning_spara_intern) räknar
--    byggets leverantörer ur reserverad och klar, så ett släpp i ett uppdrag som fortfarande pågår kunde få en granskning
--    med samma leverantör att se oberoende ut. Raderna låses med for update skip locked: en rad som
--    någon annan håller (växelns avräkning) hoppas över och tas vid nästa svep. Gränsen är generös mot ett levande anrop:
--    minst 60 minuter (2 × molnkörningens tidstak, 30 minuter) och minst 2 × vaxel.timeout_s (120 s i drift, högst 390 s). Ett
--    växelanrop lever bara så länge som ett HTTP-anrop till leverantören (vaxel.timeout_s); i drift avslutade växeln
--    raderna efter 120 s. Gränsen är en konstant i funktionen och ingen ny inställning: den är ett skydd mot en kapplöpning
--    med ett levande anrop, inte en ratt (och contracts/installningar.json och sites-admin/ rörs inte). Tiden är alltid
--    databasens klocka: ett senare nu godtas bara i ett självtest (zeus_reservation_nu: zeus.reservation_264_prov eller
--    262:s zeus.beteende_prov_cron, transaktionslokala och bara från SQL), så att ingen anropare kan släppa ett levande
--    anrop genom att ange en tid i framtiden. Omfånget är uppdrag eller projekt (uppdragets projekt_id), samma predikat
--    som 262:s kontroll reservation: board_project_id räknas inte, så släppet och kontrollen ser samma rader.
--    Varje släpp loggas i zeus_sjalvandring (vad reservation, nyckel vaxel:<id>, från reserverad till osaker, bevis med
--    belopp, ålder, gräns och felet före) och som händelsen vaxel_reservation_slappt. Idempotent: bara rader i status
--    reserverad väljs, och en rad vars släpp ägaren har ångrat släpps aldrig igen. Ett fel på en rad rullar bara tillbaka
--    den raden (händelsen vaxel_reservation_slapp_fel), och svepet tar högst 200 rader per körning.
-- 2. Svepet: zeus_beteendevakt_kor (262, pg_cron zeus-fasgrind-svep, minut 41 varje timme) släpper först och kör sedan
--    kontrollerna, så att kontrollen reservation ser utfallet i samma körning. Vakten räknar ut en enda tid
--    (zeus_reservation_nu) och ger den till både släppet och kontrollerna (och kord_at), så att ett nu i framtiden inte
--    klämms i släppet men inte i kontrollerna. Inget nytt cron-jobb och inget nytt
--    kommando. Släppet följer vaktens omfång och nödstopp. När kontrollen är grön stänger 262 ett öppet ärende som ingen
--    har börjat på (lost), som förut; ett ärende som 261 redan utreder (pagar) avslutas av utredningen, inte av 264.
-- 3. Ångra: zeus_reservation_angra(id) (ägaren, is_admin) återställer raden till reserverad med felet före släppet, om
--    raden står kvar som osaker med samma belopp och samma fel som släppet satte (inte avstämd sedan). Det går genom 163:s
--    engångsbehörighet (zeus_vaxel_avstam_context), som får målet reserverad; uppdateringsgrinden (164) ändras inte.
--    Svepet släpper aldrig en ångrad rad igen. zeus_sjalvandring_angra (230/261) ersätts inte: den skrivs om i öppna PR:er
--    (231–232 i #558, 236 i #556), och en kopia här skulle krocka med dem (samma val som 243:s zeus_kanvas_angra).
--    Värdet reservation läggs till i zeus_sjalvandring_vad_check, till de värden som finns när 264 körs.
-- 4. zeus_selftest_reservation_264(): prov i nio delar i en återrullad transaktion. tests/db/reservation_264.sql kör det med
--    idempotens- och mutationsprov, och tests/db/reservation_las_264.sh prövar låset med två sessioner.
--
-- Väntad effekt i drift: vid första zeus-fasgrind-svep efter driften blir de 11 raderna osaker med samma belopp (om
-- deras uppdrag är avslutade; en rad i ett uppdrag som fortfarande pågår står kvar, och kontrollen reservation är röd
-- för den tills uppdraget avslutas)
-- (68,97 kr, varav 67,67 kr i november: 41ac948f är från oktober och ligger utanför månadens total), totaltaket oförändrat,
-- 11 rader i zeus_sjalvandring och 11 händelser, och kontrollen reservation grön. Raderna syns sedan för avstämning
-- (zeus_vaxel_avstam; 146:s osakra_anrop i projektets underlag).
--
-- Ersatt funktion, kopierad i sin helhet ur sin senaste definition (262), ändringen märkt 264: zeus_beteendevakt_kor.
-- Ändras den igen måste 264:s kopia tas om. Vidgat villkor: zeus_vaxel_avstam_context_target_status_check (163) får
-- reserverad. Inga rader ändras vid installationen. Inga nya rättigheter för anon eller service_role; authenticated får
-- execute på zeus_reservation_angra (security definer, spärr is_admin, som 243:s zeus_kanvas_angra).
--
-- Kräver 146/164 (osaker och avstämningen), 163 (engångsbehörigheten), 203 (zeus_sjalvandring) och 262
-- (zeus_beteendevakt_kor); spärren överst avbryter innan något ändras.

do $ordning$
begin
  if to_regprocedure('zeus_beteendevakt_kor(uuid[],timestamptz)') is null
     or to_regprocedure('zeus_beteende_reservation(uuid[],timestamptz)') is null then
    raise exception '264 kräver 262 (zeus_beteendevakt_kor och kontrollen reservation)';
  end if;
  if to_regprocedure('public.zeus_vaxel_avstam(uuid,numeric)') is null
     or to_regclass('public.zeus_vaxel_avstam_context') is null
     or to_regprocedure('public.zeus_vaxel_update_guard()') is null
     or pg_get_functiondef('public.zeus_vaxel_update_guard()'::regprocedure) not like '%ett osäkert anrop behåller hela reservationen%'
     or pg_get_functiondef('public.zeus_vaxel_update_guard()'::regprocedure) not like '%target_status = new.status and target_cost = new.kostnad_sek%' then
    raise exception '264 kräver 164:s uppdateringsgrind (reserverad -> osaker med oförändrat belopp) och 163:s avstämning';
  end if;
  if to_regclass('public.zeus_sjalvandring') is null
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check') then
    raise exception '264 kräver 203 (zeus_sjalvandring och villkoret för vad)';
  end if;
end $ordning$;

-- ================================================================ självändringen reservation

-- Värdet reservation läggs till de värden som finns nu (inte en fast lista), som 243 och 261.
do $vad$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_sjalvandring_vad_check' and c.conrelid = 'zeus_sjalvandring'::regclass;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(coalesce(v_def, ''), '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 or not ('autonomi' = any (v_vals)) then
    raise exception '264: zeus_sjalvandring_vad_check har oväntad form: %', v_def;
  end if;
  if 'reservation' = any (v_vals) then
    return;
  end if;
  v_vals := v_vals || 'reservation'::text;
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $vad$;

-- 163:s engångsbehörighet får målet reserverad, för ångra (punkt 3). Bara security definer-funktioner skriver i
-- tabellen (den är stängd för alla API-roller), och zeus_vaxel_avstam sätter fortfarande bara klar eller fel.
do $mal$
declare
  v_def text;
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_vaxel_avstam_context_target_status_check'
     and c.conrelid = 'public.zeus_vaxel_avstam_context'::regclass;
  if v_def like '%reserverad%' then
    return;
  end if;
  if v_def is null or v_def not like '%klar%' or v_def not like '%fel%' then
    raise exception '264: zeus_vaxel_avstam_context_target_status_check har oväntad form: %', v_def;
  end if;
  execute 'alter table public.zeus_vaxel_avstam_context drop constraint zeus_vaxel_avstam_context_target_status_check';
  execute 'alter table public.zeus_vaxel_avstam_context add constraint zeus_vaxel_avstam_context_target_status_check '
          || 'check (target_status in (''klar'', ''fel'', ''reserverad''))';
end $mal$;

-- ================================================================ 1. släppet

-- Gränsen i minuter: minst 60 och minst 2 × vaxel.timeout_s. Golvet på 60 minuter är också 2 × molnkörningens tidstak
-- (30 minuter, cloud/projektbygge.py), det längsta ett bygge kan vänta på ett anrop. vaxel.timeout_s får i dag vara högst
-- 390 s (inställningens gränser), så golvet gäller; termen finns kvar om gränserna vidgas. En konstant i funktionen, inte
-- en inställning (se överst).
create or replace function zeus_reservation_grans_min()
returns integer language sql stable security definer set search_path = public as $$
  select greatest(
    60,
    ceil(2 * greatest(coalesce((zeus_installning('vaxel.timeout_s') #>> '{}')::numeric, 120), 0) / 60.0)::int)
$$;
revoke all on function zeus_reservation_grans_min() from public, anon, authenticated, service_role;

-- Den tid som släppet och beteendevaktens kontroller räknar med: databasens klocka, eller ett tidigare nu. Ett senare nu
-- godtas bara i ett självtest från SQL (ingen API-roll), med en transaktionslokal provflagga: 264:s
-- zeus.reservation_264_prov eller 262:s zeus.beteende_prov_cron (262:s prov 16 kör vakten två dygn fram).
create or replace function zeus_reservation_nu(p_nu timestamptz)
returns timestamptz language sql stable security definer set search_path = public as $$
  select case when zeus_request_role() = ''
                   and (coalesce(current_setting('zeus.reservation_264_prov', true), '') = '1'
                        or coalesce(current_setting('zeus.beteende_prov_cron', true), '') <> '')
              then coalesce(p_nu, now())
              else least(coalesce(p_nu, now()), now()) end
$$;
revoke all on function zeus_reservation_nu(timestamptz) from public, anon, authenticated, service_role;

create or replace function zeus_reservation_slapp(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  -- Databasens klocka; ett senare nu godtas bara i självtestet.
  v_nu timestamptz := zeus_reservation_nu(p_nu);
  v_grans int := zeus_reservation_grans_min();
  l zeus_vaxel_log;
  v_proj uuid;
  v_fel text;
  v_alder int;
  v_sj bigint;
  v_antal int := 0;
  v_fel_antal int := 0;
  v_sek numeric := 0;
  v_ids jsonb := '[]'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus släpper reservationer i växeln';
  end if;
  for l in
    select x.* from zeus_vaxel_log x
     where x.status = 'reserverad'
       and x.created_at < v_nu - make_interval(mins => v_grans)
       -- Samma omfång som 262:s kontroll reservation: uppdraget eller uppdragets projekt_id (inte board_project_id).
       and (p_omfang is null or x.task_id = any (p_omfang)
            or exists (select 1 from agent_tasks t where t.id = x.task_id and t.projekt_id = any (p_omfang)))
       -- Bara avslutade uppdrag (eller inget uppdrag): 143:s granskning räknar byggets leverantörer ur reserverad och klar.
       -- Alla slutstatusar i agent_tasks_status_check (001), samma lista som 049 och 261.
       and (x.task_id is null
            or exists (select 1 from agent_tasks t where t.id = x.task_id
                        and t.status in ('completed', 'failed', 'cancelled', 'done_test')))
       and not exists (select 1 from zeus_sjalvandring s
                        where s.vad = 'reservation' and s.nyckel = 'vaxel:' || x.id and s.angrad_at is not null)
     order by x.created_at, x.id
     limit 200
     for update of x skip locked
  loop
    begin
      v_alder := floor(extract(epoch from (v_nu - l.created_at)) / 60);
      v_fel := left(coalesce(l.fel || '; ', '') || '264: släppt som osaker efter ' || v_alder || ' min utan avräkning; '
                    || l.kostnad_sek || ' kr står kvar som osäker kostnad tills ägaren stämt av (zeus_vaxel_avstam)', 500);
      update zeus_vaxel_log set status = 'osaker', fel = v_fel where id = l.id and status = 'reserverad';
      if not found then
        continue;
      end if;
      select bp.id into v_proj
        from agent_tasks t join board_projects bp on bp.id = coalesce(t.projekt_id, t.board_project_id)
       where t.id = l.task_id;
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('reservation', v_proj, 'vaxel:' || l.id, 'reserverad', 'osaker',
              'Reservationen avräknades aldrig och är äldre än ' || v_grans || ' minuter (264). Leverantören kan ha '
              || 'debiterat, så hela beloppet står kvar som osäker kostnad i taket tills ägaren stämt av.',
              jsonb_build_object('anrop_id', l.id, 'task_id', l.task_id, 'workspace_id', l.workspace_id, 'klass', l.klass,
                                 'provider', l.provider, 'model', l.model, 'kostnad_sek', l.kostnad_sek,
                                 'skapad', l.created_at, 'alder_min', v_alder, 'grans_min', v_grans,
                                 'fel_fore', l.fel, 'fel_efter', v_fel, 'migration', 264))
      returning id into v_sj;
      insert into agent_events (task_id, event_type, data)
      values (l.task_id, 'vaxel_reservation_slappt',
              jsonb_build_object('anrop_id', l.id, 'kostnad_sek', l.kostnad_sek, 'alder_min', v_alder,
                                 'grans_min', v_grans, 'sjalvandring', v_sj));
      v_antal := v_antal + 1;
      v_sek := v_sek + l.kostnad_sek;
      v_ids := v_ids || to_jsonb(l.id);
    exception when others then
      v_fel_antal := v_fel_antal + 1;
      insert into agent_events (event_type, data)
      values ('vaxel_reservation_slapp_fel',
              jsonb_build_object('anrop_id', l.id, 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return jsonb_build_object('slappta', v_antal, 'kronor', v_sek, 'fel', v_fel_antal, 'grans_min', v_grans,
                            'ids', v_ids);
end $$;
revoke all on function zeus_reservation_slapp(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- ================================================================ 2. svepet

-- 262:s funktion, kopierad i sin helhet; ändringen (264) är att stillastående reservationer släpps före kontrollerna.
create or replace function zeus_beteendevakt_kor(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k text;
  r jsonb;
  v_ok boolean;
  v_arende uuid;
  a record;
  ut jsonb := '{}'::jsonb;
  v_nu timestamptz;  -- 264
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus kör beteendevakten';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('nodstopp', true);
  end if;
  -- 264: en enda tid för släppet och kontrollerna (ett nu i framtiden klämms till databasens klocka utom i ett självtest).
  v_nu := zeus_reservation_nu(p_nu);  -- 264
  -- 264: stillastående reservationer släpps som osaker först, så att kontrollen reservation ser utfallet.
  begin  -- 264
    perform zeus_reservation_slapp(p_omfang, v_nu);  -- 264
  exception when others then  -- 264
    insert into agent_events (event_type, data)  -- 264
    values ('vaxel_reservation_slapp_fel', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));  -- 264
  end;  -- 264
  foreach k in array zeus_beteende_kontroller() loop
    v_arende := null;
    begin
      execute format('select zeus_beteende_%s($1, $2)', k) into r using p_omfang, v_nu;  -- 264
    exception when others then
      r := jsonb_build_object('ok', false, 'rubrik', 'Kontrollen ' || k || ' kunde inte köras',
                              'bevis', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
    v_ok := coalesce((r ->> 'ok')::boolean, false);
    if not v_ok then
      begin
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'beteendevakt', 'signatur', 'beteende:' || k,
          'rubrik', left('Beteendevakten: ' || coalesce(r ->> 'rubrik', k), 200),
          'beskrivning', left(coalesce(r ->> 'beskrivning', k) || chr(10) || 'Bevis: ' || coalesce((r -> 'bevis')::text, '{}'), 4000),
          'nasta_atgard', coalesce(r ->> 'nasta_atgard', 'Utred varför regeln inte verkar i praktiken och rätta orsaken.'),
          'underlag', jsonb_build_object('kontroll', k, 'bevis', coalesce(r -> 'bevis', '{}'::jsonb), 'vakt', 262)));
      exception when others then
        insert into agent_events (event_type, data)
        values ('beteendevakt_fel', jsonb_build_object('kontroll', k, 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
    else
      for a in select x.id from zeus_arende x
                where x.kalla = 'beteendevakt' and x.signatur = 'beteende:' || k and x.status = 'oppen' and x.forsok = 0 loop
        perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (262): kontrollen är grön igen.');
      end loop;
    end if;
    insert into zeus_beteendevakt_logg (kontroll, status, bevis, arende_id, kord_at)
    values (k, case when v_ok then 'ok' else 'fel' end,
            case when jsonb_typeof(r -> 'bevis') = 'object' then r -> 'bevis' else '{}'::jsonb end, v_arende, v_nu);  -- 264
    ut := ut || jsonb_build_object(k, case when v_ok then 'ok' else 'fel' end);
  end loop;
  return ut;
end $$;
revoke all on function zeus_beteendevakt_kor(uuid[], timestamptz) from public, anon, authenticated;
grant execute on function zeus_beteendevakt_kor(uuid[], timestamptz) to service_role;

-- ================================================================ 3. ångra

-- Ägaren ångrar ett släpp: raden blir reserverad igen med felet före släppet, om den står kvar som släppet lämnade den.
create or replace function zeus_reservation_angra(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  s zeus_sjalvandring;
  l zeus_vaxel_log;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ångrar ett släpp av en reservation';
  end if;
  select * into s from zeus_sjalvandring where id = p_id for update;
  if s.id is null or s.vad <> 'reservation' or s.angrad_at is not null or s.nyckel not like 'vaxel:%' then
    raise exception 'zeus_spärr: självändringen finns inte, är redan ångrad eller är inget släpp av en reservation';
  end if;
  select * into l from zeus_vaxel_log where id = substr(s.nyckel, 7)::uuid for update;
  if l.id is null or l.status <> 'osaker' or l.kostnad_sek is distinct from (s.bevis ->> 'kostnad_sek')::numeric
     or l.fel is distinct from s.bevis ->> 'fel_efter' then
    raise exception 'zeus_spärr: anropet är avstämt eller ändrat sedan släppet; ångra går inte (stäm av med zeus_vaxel_avstam)';
  end if;
  insert into public.zeus_vaxel_avstam_context (anrop_id, backend_pid, transaction_id, target_status, target_cost)
  values (l.id, pg_catalog.pg_backend_pid(), pg_catalog.txid_current(), 'reserverad', l.kostnad_sek);
  update zeus_vaxel_log set status = 'reserverad', fel = s.bevis ->> 'fel_fore' where id = l.id;
  if exists (select 1 from public.zeus_vaxel_avstam_context where anrop_id = l.id) then
    raise exception 'zeus_spärr: ångrets engångsbehörighet förbrukades inte';
  end if;
  update zeus_sjalvandring set angrad_at = now() where id = s.id;
  insert into agent_events (task_id, event_type, data)
  values (l.task_id, 'vaxel_reservation_aterstalld',
          jsonb_build_object('anrop_id', l.id, 'kostnad_sek', l.kostnad_sek, 'sjalvandring', s.id));
  return jsonb_build_object('id', s.id, 'anrop_id', l.id, 'status', 'reserverad', 'kostnad_sek', l.kostnad_sek);
end $$;
revoke all on function zeus_reservation_angra(bigint) from public, anon;
grant execute on function zeus_reservation_angra(bigint) to authenticated;
revoke execute on function zeus_reservation_angra(bigint) from service_role;

-- ================================================================ 4. självtest

-- Kör: select * from zeus_selftest_reservation_264();  Allt rullas tillbaka (varje del i en egen deltransaktion).
-- Inte security definer: testet byter roll för att pröva rättigheterna.
create or replace function zeus_selftest_reservation_264()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims text := '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; v_ws uuid; v_prov text; v_mod text; t uuid; t2 uuid; v_id uuid; v_id2 uuid; v_id3 uuid; sj bigint;
  p1 uuid; p2 uuid; t3 uuid; t4 uuid; v_id4 uuid; v_id5 uuid; t5 uuid; v_id6 uuid; v_slut text;
  b0 numeric; b1 numeric; m0 numeric; m1 numeric; n int; fel0 text;
  msg text;
begin
  -- Fixturen för varje del: arbetsytan zeus, en aktiv modell i klassen klassa och ett avbrutet uppdrag.
  -- 1. En ny reservation släpps inte, inte heller med ett nu i framtiden utan provflaggan (databasens klocka gäller).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 reservation', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '', true);
    r := zeus_reservation_slapp(array[t], now() + interval '3 hours');
    if (r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad' then
      msg := 'en ny reservation släpptes med ett nu i framtiden utan provflaggan: ' || r::text;
    end if;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now());
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'en ny reservation släpptes: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '1. en ny reservation släpps inte, och ett nu i framtiden godtas bara i provet';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Gränsen: minst 60 minuter, minst 2 × vaxel.timeout_s; 59 minuter släpps inte, 61 gör det.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    if zeus_reservation_grans_min() <> 60 then
      msg := 'gränsen är ' || zeus_reservation_grans_min() || ' minuter med vaxel.timeout_s 120, väntade 60';
    end if;
    update zeus_installningar set varde = '390' where nyckel = 'vaxel.timeout_s';
    if msg is null and zeus_reservation_grans_min() <> 60 then
      msg := 'gränsen går under 60 minuter med vaxel.timeout_s 390: ' || zeus_reservation_grans_min();
    end if;
    -- Om inställningens gränser vidgas följer gränsen 2 × vaxel.timeout_s.
    update zeus_installningar set max = 7200 where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '3600' where nyckel = 'vaxel.timeout_s';
    if msg is null and zeus_reservation_grans_min() <> 120 then
      msg := 'gränsen följer inte 2 × vaxel.timeout_s (3600 s): ' || zeus_reservation_grans_min();
    end if;
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 gränsen', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '59 minutes');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'en reservation släpptes efter 59 minuter: ' || r::text;
    end if;
    r := zeus_reservation_slapp(array[t], now() + interval '61 minutes');
    if msg is null and ((r ->> 'slappta')::int <> 1 or (select status from zeus_vaxel_log where id = v_id) <> 'osaker') then
      msg := 'en reservation släpptes inte efter 61 minuter: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '2. gränsen: minst 60 minuter och 2 × vaxel.timeout_s; 59 minuter släpps inte, 61 gör det';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Släppet: osaker med samma belopp, felet får en rad, loggat i zeus_sjalvandring och som händelse, taket oförändrat.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 släppet', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.75) returning id into v_id;
    -- Som i drift: växeln avslutade anropet utan kostnad och lät reservationen ligga kvar.
    update zeus_vaxel_log set latency_ms = 120002, fel = v_mod || ': leverantorssvar_osakert; reservation behålls; HTTP okänd'
     where id = v_id;
    fel0 := (select fel from zeus_vaxel_log where id = v_id);
    b0 := zeus_budget_global_total(); m0 := zeus_manad_kostnad(null);
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '61 minutes');
    b1 := zeus_budget_global_total(); m1 := zeus_manad_kostnad(null);
    select id into sj from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:' || v_id;
    if (r ->> 'slappta')::int <> 1 or (r ->> 'kronor')::numeric <> 0.75 or r -> 'ids' <> jsonb_build_array(v_id) then
      msg := 'släppet rapporterade fel: ' || r::text;
    elsif (select (status, kostnad_sek) from zeus_vaxel_log where id = v_id) is distinct from ('osaker'::text, 0.75::numeric) then
      msg := 'raden blev inte osaker med samma belopp';
    elsif (select fel from zeus_vaxel_log where id = v_id) not like fel0 || '; 264: släppt som osaker efter 61 min%' then
      msg := 'felet fick ingen rad om släppet: ' || coalesce((select fel from zeus_vaxel_log where id = v_id), '(null)');
    elsif b1 is distinct from b0 or m1 is distinct from m0 then
      msg := 'taket ändrades av släppet: ' || b0 || ' -> ' || b1;
    elsif sj is null or (select (fran, till, angrad_at) from zeus_sjalvandring where id = sj)
                        is distinct from ('reserverad'::text, 'osaker'::text, null::timestamptz) then
      msg := 'släppet loggades inte i zeus_sjalvandring';
    elsif (select bevis ->> 'fel_fore' from zeus_sjalvandring where id = sj) is distinct from fel0
          or (select (bevis ->> 'kostnad_sek')::numeric from zeus_sjalvandring where id = sj) <> 0.75
          or (select (bevis ->> 'grans_min')::int from zeus_sjalvandring where id = sj) <> 60 then
      msg := 'beviset i zeus_sjalvandring saknar belopp, gräns eller felet före';
    elsif not exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'vaxel_reservation_slappt'
                        and e.data ->> 'anrop_id' = v_id::text and (e.data ->> 'sjalvandring')::bigint = sj) then
      msg := 'händelsen vaxel_reservation_slappt saknas';
    elsif exists (select 1 from zeus_vaxel_log where id = v_id and status = 'klar') then
      msg := 'raden blev klar';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '3. släppet: osaker med samma belopp, raden i fel, zeus_sjalvandring och händelsen; taket oförändrat';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Idempotent, bara reserverad, och omfånget gäller: en andra körning släpper inget; klar och fel rörs inte;
  --    ett annat uppdrags reservation rörs inte när omfånget är ett uppdrag; med ett projekt som omfång släpps uppdrag
  --    med det projekt_id, men inte ett uppdrag som bara har projektet som board_project_id (262:s kontroll räknar det inte);
  --    en reservation i ett uppdrag som fortfarande pågår släpps inte (143:s granskning räknar den som byggets leverantör);
  --    en reservation i ett uppdrag med varje annan slutstatus (completed, failed, done_test) släpps.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 idempotens', v_ws, 'cancelled') returning id into t;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 annat uppdrag', v_ws, 'cancelled') returning id into t2;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id2;
    update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.2, tokens_in = 10, tokens_out = 10 where id = v_id2;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t2, 'klassa', v_prov, v_mod, 0.5) returning id into v_id3;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '2 hours');
    n := (select count(*) from zeus_sjalvandring where vad = 'reservation');
    if (r ->> 'slappta')::int <> 1 or (r ->> 'fel')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'osaker' then
      msg := 'första körningen släppte inte (bara) reservationen: ' || r::text;
    elsif (select (status, kostnad_sek) from zeus_vaxel_log where id = v_id2) is distinct from ('klar'::text, 0.2::numeric) then
      msg := 'ett klart anrop ändrades';
    elsif (select status from zeus_vaxel_log where id = v_id3) <> 'reserverad' then
      msg := 'ett annat uppdrags reservation släpptes utanför omfånget';
    end if;
    r := zeus_reservation_slapp(array[t], now() + interval '3 hours');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select count(*) from zeus_sjalvandring where vad = 'reservation') <> n) then
      msg := 'en andra körning släppte igen: ' || r::text;
    end if;
    -- Projektet som omfång: projekt_id gäller, board_project_id inte (samma omfång som kontrollen reservation).
    insert into board_projects (name, thesis, status, phase) values ('Självtest 264 omfång', 'Prov.', 'aktiv', 'Idé') returning id into p1;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 264 annat projekt', 'Prov.', 'aktiv', 'Idé') returning id into p2;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('Självtest 264 projektets uppdrag', v_ws, 'projekt', 30, p1, 'bygg', 'cancelled') returning id into t3;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, board_project_id)
    values ('Självtest 264 bara board_project_id', v_ws, 'projekt', 30, p2, 'bygg', 'cancelled', p1) returning id into t4;
    perform set_config('zeus.projekt_fn', '', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t3, 'klassa', v_prov, v_mod, 0.5) returning id into v_id4;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t4, 'klassa', v_prov, v_mod, 0.5) returning id into v_id5;
    if msg is null and (zeus_beteende_reservation(array[p1], now() + interval '2 hours') -> 'bevis' -> 'ids') <> jsonb_build_array(v_id4) then
      msg := 'kontrollen reservation (262) ser inte just projektets uppdrag; provet förutsätter dess omfång';
    end if;
    r := zeus_reservation_slapp(array[p1], now() + interval '2 hours');
    if msg is null and ((r ->> 'slappta')::int <> 1 or (select status from zeus_vaxel_log where id = v_id4) <> 'osaker') then
      msg := 'projektets uppdrag (projekt_id) släpptes inte med projektet som omfång: ' || r::text;
    elsif msg is null and (select status from zeus_vaxel_log where id = v_id5) <> 'reserverad' then
      msg := 'ett uppdrag med projektet bara som board_project_id släpptes (kontrollen reservation räknar det inte)';
    end if;
    -- Ett uppdrag som pågår: dess reservation står kvar, hur gammal den än är.
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 pågående uppdrag', v_ws, 'running') returning id into t5;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t5, 'klassa', v_prov, v_mod, 0.5) returning id into v_id6;
    r := zeus_reservation_slapp(array[t5], now() + interval '5 hours');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id6) <> 'reserverad') then
      msg := 'en reservation i ett uppdrag som pågår släpptes: ' || r::text;
    end if;
    -- Varje slutstatus (agent_tasks_status_check, 001) räknas som avslutat; cancelled provas ovan.
    foreach v_slut in array array['completed', 'failed', 'done_test'] loop
      insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 ' || v_slut, v_ws, v_slut) returning id into t5;
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
      values (v_ws, t5, 'klassa', v_prov, v_mod, 0.5) returning id into v_id6;
      r := zeus_reservation_slapp(array[t5], now() + interval '2 hours');
      if msg is null and ((r ->> 'slappta')::int <> 1 or (select status from zeus_vaxel_log where id = v_id6) <> 'osaker') then
        msg := 'en gammal reservation i ett uppdrag med status ' || v_slut || ' släpptes inte: ' || r::text;
      end if;
    end loop;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '4. idempotent, bara status reserverad, bara avslutade uppdrag, och omfånget gäller';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Efter släppet stämmer ägaren av som förut (zeus_vaxel_avstam), och växelns sena avräkning nekas av grinden.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 avstämning', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '2 hours');
    begin
      perform set_config('request.jwt.claims', agent_claims, true);
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0 where id = v_id;
      msg := 'växelns sena avräkning till klar för 0 kr gick igenom efter släppet';
    exception when others then
      null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_vaxel_avstam(v_id, 0.3);
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (select (status, kostnad_sek) from zeus_vaxel_log where id = v_id) is distinct from ('klar'::text, 0.3::numeric) then
      msg := 'ägarens avstämning efter släppet gav inte klar med verklig kostnad';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '5. efter släppet stämmer ägaren av med zeus_vaxel_avstam, och en sen avräkning nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Ångra: ägaren återställer reserverad med felet före; svepet släpper den inte igen; ångra två gånger, efter en
  --    avstämning eller av någon annan nekas.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 ångra', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    update zeus_vaxel_log set fel = 'prov: före släppet' where id = v_id;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.4) returning id into v_id2;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_reservation_slapp(array[t], now() + interval '2 hours');
    sj := (select id from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:' || v_id);
    begin
      perform set_config('request.jwt.claims', annan_claims, true);
      perform zeus_reservation_angra(sj);
      msg := 'någon annan än ägaren ångrade släppet';
    exception when others then
      null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      r := zeus_reservation_angra(sj);
      if (select (status, kostnad_sek, fel) from zeus_vaxel_log where id = v_id)
         is distinct from ('reserverad'::text, 0.5::numeric, 'prov: före släppet'::text) then
        msg := 'ångra återställde inte reserverad med samma belopp och felet före';
      elsif (select angrad_at from zeus_sjalvandring where id = sj) is null then
        msg := 'ångra satte inte angrad_at';
      elsif exists (select 1 from zeus_vaxel_avstam_context where anrop_id = v_id) then
        msg := 'ångrets engångsbehörighet ligger kvar';
      end if;
    end if;
    if msg is null then
      begin
        perform zeus_reservation_angra(sj);
        msg := 'ett släpp ångrades två gånger';
      exception when others then
        null;
      end;
    end if;
    -- Efter en avstämning går ångra inte.
    if msg is null then
      r := zeus_vaxel_avstam(v_id2, 0.1);
      begin
        perform zeus_reservation_angra((select id from zeus_sjalvandring where vad = 'reservation' and nyckel = 'vaxel:' || v_id2));
        msg := 'ett avstämt anrop återställdes till reserverad';
      exception when others then
        null;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_reservation_slapp(array[t], now() + interval '5 hours');
    if msg is null and ((r ->> 'slappta')::int <> 0 or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'svepet släppte en ångrad reservation igen: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '6. ångra: ägaren återställer reserverad, svepet släpper den inte igen, och ångra nekas annars';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 7. Svepet: beteendevakten släpper först, och kontrollen reservation är grön i samma körning.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 vakten', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    if (zeus_beteende_reservation(array[t], now() + interval '2 hours') ->> 'ok')::boolean is not false then
      msg := 'kontrollen reservation ser inte reservationen före svepet';
    end if;
    perform set_config('zeus.reservation_264_prov', '1', true);
    r := zeus_beteendevakt_kor(array[t], now() + interval '2 hours');
    if msg is null and (r ->> 'reservation' is distinct from 'ok' or (select status from zeus_vaxel_log where id = v_id) <> 'osaker') then
      msg := 'vakten släppte inte före kontrollen: ' || r::text;
    elsif msg is null and exists (select 1 from jsonb_object_keys(r) k where k not in (select unnest(zeus_beteende_kontroller()))) then
      msg := 'vaktens svar fick nya nycklar: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '7. svepet: beteendevakten släpper först, och kontrollen reservation är grön i samma körning';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 8. Rättigheterna: släppet och gränsen bara för SQL (cron), ångra bara för ägaren; ägaren kan inte släppa.
  msg := null;
  if has_function_privilege('anon', 'zeus_reservation_slapp(uuid[],timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_reservation_slapp(uuid[],timestamptz)', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_slapp(uuid[],timestamptz)', 'execute') then
    msg := 'en API-roll kan släppa reservationer direkt';
  elsif has_function_privilege('anon', 'zeus_reservation_grans_min()', 'execute')
     or has_function_privilege('authenticated', 'zeus_reservation_grans_min()', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_grans_min()', 'execute') then
    msg := 'en API-roll kan läsa gränsen';
  elsif has_function_privilege('anon', 'zeus_reservation_nu(timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_reservation_nu(timestamptz)', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_nu(timestamptz)', 'execute') then
    msg := 'en API-roll kan anropa zeus_reservation_nu';
  elsif not has_function_privilege('authenticated', 'zeus_reservation_angra(bigint)', 'execute')
     or has_function_privilege('anon', 'zeus_reservation_angra(bigint)', 'execute')
     or has_function_privilege('service_role', 'zeus_reservation_angra(bigint)', 'execute') then
    msg := 'ångra har fel rättigheter';
  elsif has_function_privilege('authenticated', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or not has_function_privilege('service_role', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute') then
    msg := 'beteendevakten har fel rättigheter';
  elsif not exists (select 1 from pg_constraint where conname = 'zeus_vaxel_avstam_context_target_status_check'
                      and pg_get_constraintdef(oid) like '%reserverad%')
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                      and pg_get_constraintdef(oid) like '%reservation%') then
    msg := 'villkoren saknar reserverad eller reservation';
  end if;
  if msg is null then
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_reservation_slapp(null, now());
      msg := 'ägaren (authenticated) släppte reservationer';
    exception when others then
      null;
    end;
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  end if;
  test := '8. rättigheterna: släppet bara från SQL och vakten, ångra bara för ägaren';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 9. Ett nu i framtiden utan provflagga: vakten klämmer tiden en gång och ger samma tid till släppet och kontrollerna.
  --    En ny reservation släpps inte, kontrollen reservation är grön (den ser inte två timmar fram), och kord_at är nu.
  --    Både från SQL utan provflaggor och som service_role (där provflaggorna aldrig gäller).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '120' where nyckel = 'vaxel.timeout_s';
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 264 framtida nu', v_ws, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.5) returning id into v_id;
    perform set_config('zeus.reservation_264_prov', '', true);
    perform set_config('zeus.beteende_prov_cron', '', true);
    if zeus_reservation_nu(now() + interval '2 hours') <> now() or zeus_reservation_nu(now() - interval '1 hour') <> now() - interval '1 hour' then
      msg := 'zeus_reservation_nu klämmer inte ett nu i framtiden (eller ändrar ett tidigare nu) utan provflagga';
    end if;
    r := zeus_beteendevakt_kor(array[t], now() + interval '2 hours');
    if msg is null and (r ->> 'reservation' is distinct from 'ok' or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'vakten gav kontrollerna ett annat nu än släppet (från SQL utan provflagga): ' || r::text;
    elsif msg is null and (not exists (select 1 from zeus_beteendevakt_logg where kontroll = 'reservation' and kord_at = now())
                           or exists (select 1 from zeus_beteendevakt_logg where kord_at > now())) then
      msg := 'vakten loggade kord_at i framtiden';
    end if;
    perform set_config('zeus.reservation_264_prov', '1', true);
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_beteendevakt_kor(array[t], now() + interval '2 hours');
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (r ->> 'reservation' is distinct from 'ok' or (select status from zeus_vaxel_log where id = v_id) <> 'reserverad') then
      msg := 'vakten godtog ett nu i framtiden som service_role: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
  perform set_config('zeus.reservation_264_prov', '', true);
  test := '9. ett nu i framtiden: vakten ger släppet och kontrollerna samma klämda tid, utom i ett självtest';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_reservation_264() from public, anon, authenticated, service_role;
