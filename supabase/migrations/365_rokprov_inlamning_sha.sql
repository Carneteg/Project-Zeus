-- 365: en byggorder lämnas in med sin PR och sin SHA i samma sats, och ett tekniskt hinder i granskningen stoppar
-- ordern med ett ärende i stället för att lämna den hängande. Beställt av Codex i PR #1104 (ärende #1096, steg 1).
--
-- Driftfyndet (Codex, 23-26/11): rökprovet nådde steget pr fyra nätter i rad och slutade på sluttid med ordern i
-- granskas utan granskare. Rotorsaken, läst i repot: 273:s kandidatgrind zeus_modellanslutning_kandidat (klassen
-- granska) kräver zeus_byggorder.head_sha på orderns uppdrag, men 249:s zeus_byggorder_inlamnad(uuid, numeric) sätter
-- bara status och kostnad. head_sha och pr_nummer sätts först av 245:s zeus_forsok_logga, som molnet anropar när
-- körningen slutar (cloud/projektpr.py, finally), alltså efter granskningen. Växeln (index.ts, steget före varje
-- granskningsanrop med recovery) hoppar då över varje granskarmodell: "reservmodellen saknar verifierad behörighet för
-- arbetsrollen".
--
-- 365 gör (inga ändrade befintliga funktioner, inga nya tabeller, inga nya inställningar, inga nya rättigheter för
-- anon eller authenticated):
--   1. Överlagringen zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text), returns
--      void som den gamla. Samma behörighet (bara service_role eller ett anrop utan API-roll), samma kostnadsregel och
--      samma övergång byggs -> granskas som 249:s, och i samma sats pr_nummer = p_pr och head_sha = p_head. Raden låses
--      (select ... for update) före prövningen. p_pr ska vara > 0 och p_head exakt 40 hexadecimala gemener (som
--      kolumnens check och molnets SHA-mönster). Står ordern redan i granskas med samma PR och SHA ändras ingenting
--      (idempotent, kostnaden räknas inte om); med en annan PR eller SHA nekas anropet med zeus_spärr. Den gamla
--      signaturen (två parametrar) är orörd: källkontrollen nedan kräver dess md5 före och efter.
--   2. zeus_byggorder_granskningshinder(p_order uuid, p_head text, p_motivering text), returns jsonb. Molnet anropar den
--      när reservgranskningen inte kan göras (ingen granskarfamilj skild från byggaren, en kortad eller binär diff, ett
--      ogiltigt utlåtande); svaret läses inte av molnet. Behörighet som ovan. Ordern ska stå i granskas och p_head vara
--      exakt den inlämnade SHA:n; motiveringen 10-2000 tecken. Då, i samma transaktion:
--        - ett ärende via 253:s zeus_arende_oppna: klass arbete, kalla granskningshinder, ansvarig codex (molnets
--          reservgranskning, som 337:s tekniska baslinjehinder hos codex), signatur granskningshinder365:<order>:<sha>,
--          med order, uppdrag, PR och SHA. Ett ärende med klass arbete och ansvarig codex startar ingen utredning
--          (261/284) och ingen ägarfråga (253/269). Samma order och SHA ger samma ärende (unikt öppet per signatur).
--        - ordern blir stoppad med motiveringen i utfall. Inget underkänt bygge: status blir aldrig underkand, 189/249:s
--          återkoppling (zeus_vaxel_log.godkand) körs inte, ingen rad i zeus_forsok, och ingen rättning läggs.
--        - rökprovets öppna natt för orderns plan (zeus_rokprov, 343) avslutas med avslut hinder och hindret i klartext.
--        - händelsen granskningshinder i agent_events.
--      Ett andra anrop för en stoppad order med samma SHA och ett befintligt ärende ger samma svar och ändrar ingenting.
--   Ordern efteråt: molnet avslutar uppdraget som failed (reservgranskare_saknas). 188:s zeus_byggorder_folj_uppdrag rör
--   bara en order som byggs, så ordern står kvar som stoppad; uppdraget går till felkön som andra stoppade byggen. I
--   rökprovet stänger 343:s svep (var femte minut) sandlådans plan (ersatt), och natten står kvar med avslut hinder och
--   steget pr i stället för att vänta till sluttiden 04:30 UTC. I ett vanligt projekt tar 339:s stoppvakt delen som
--   ett aktivt stopp: utan något underkänt försök i delens kedja blir det en fråga eller ett ärende, aldrig ett betalt
--   försök; har delen redan underkänts av en modellfamilj gör 339 sitt enda försök med en annan familj, som vid varje
--   annat stopp. Planen fryser alltså inte tyst. Platstaket (028/044) räknar aktiva projekt och påverkas inte.
--
-- Källkontroll överst (md5 av pg_get_functiondef i en PG16-kedja i driftens ordning, scripts/isolerat_prov.bas_ordning;
-- inte läst i drift av Claude, så drift-ja:ts kontroll-SELECT i STATUS.json ska visa samma värden):
--   zeus_byggorder_inlamnad(uuid,numeric)                      c50088dfa5c6fd089043f77869633fc0 (249, oförändrad)
--   zeus_arende_oppna(jsonb)                                   edc154d151da430068e777f26ea865f9 (253)
--   zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)   7709f06b2742c69a8803afca9792adbc (273)
--   zeus_byggorder_forsok_kostnad(uuid)                        3f085f4869eb7225e8013a135dd036b1 (249)
--   zeus_request_role()                                        4d2dcb5228d8caa4dfe88777e03a882f
-- med ägare, ACL, security och search_path, och tabellerna zeus_byggorder (pr_nummer, head_sha från 209), zeus_arende
-- och zeus_rokprov. Driftordning: kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343 (i drift).
-- Nya: de två ovan och zeus_selftest_rokprov_inlamning_365() (7 delar, rullas tillbaka). Ägare postgres, security
-- definer, search_path public. Bara service_role kör de två RPC:erna; ingen API-roll kör självtestet.
-- Självtest: select * from zeus_selftest_rokprov_inlamning_365(); Prov: tests/db/rokprov_inlamning_365.sh (i
-- tests/db/selftest.sh) och tests/test_migration_365.py. Återställning: supabase/rollback/365_rokprov_inlamning_sha.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kalla365$
declare
  r record;
begin
  if to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_arende') is null
     or to_regclass('public.zeus_rokprov') is null or to_regclass('public.agent_events') is null
     or to_regprocedure('public.zeus_stopp_svep_339()') is null or to_regprocedure('public.zeus_rokprov_svep(timestamptz)') is null
     or to_regprocedure('public.zeus_byggorder_uppdrag(uuid)') is null
     or to_regprocedure('public.zeus_byggorder_starta(uuid,uuid)') is null
     or to_regprocedure('public.zeus_byggorder_granskad(uuid,boolean,text)') is null then
    raise exception '365 kräver 185, 188, 209, 249, 253, 261, 273, 276, 339 och 343. Ingenting ändrat.';
  end if;
  if (select count(*) from pg_attribute a where a.attrelid = 'public.zeus_byggorder'::regclass and not a.attisdropped
        and (a.attname, format_type(a.atttypid, a.atttypmod)) in (('pr_nummer', 'integer'), ('head_sha', 'text'))) <> 2 then
    raise exception '365: zeus_byggorder saknar pr_nummer eller head_sha (209). Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric)', 'c50088dfa5c6fd089043f77869633fc0',
       '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_arende_oppna(jsonb)', 'edc154d151da430068e777f26ea865f9',
       '{postgres=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)', '7709f06b2742c69a8803afca9792adbc',
       '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public'),
      ('public.zeus_byggorder_forsok_kostnad(uuid)', '3f085f4869eb7225e8013a135dd036b1',
       '{postgres=X/postgres}|postgres|false|search_path=public'),
      ('public.zeus_request_role()', '4d2dcb5228d8caa4dfe88777e03a882f',
       '{=X/postgres,postgres=X/postgres,anon=X/postgres,authenticated=X/postgres,service_role=X/postgres}|postgres|false|search_path=public')
    ) x(fn, md5, lage) loop
    if to_regprocedure(r.fn) is null
       or md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.md5 then
      raise exception '365: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn)) is distinct from r.lage then
      raise exception '365: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'f37084478774a6481c58af242cbe2476'),
      ('public.zeus_byggorder_granskningshinder(uuid,text,text)', '2561f3286244aff7bc1347442402f745'),
      ('public.zeus_selftest_rokprov_inlamning_365()', '3aefc038355724a2e0ea471130e1b4f1')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '365: % finns redan med en annan källa. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kalla365$;

-- ================================================================ 1. inlämningen med PR och SHA
create or replace function public.zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric, p_pr integer, p_head text)
returns void language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
begin
  -- 249:s behörighet och kostnadskrav, ordagrant.
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus lämnar in en byggorder';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden ska anges';
  end if;
  -- 365: den inlämnade versionen.
  if p_pr is null or p_pr <= 0 then
    raise exception 'zeus_spärr: PR-numret ska vara ett positivt heltal (365)';
  end if;
  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: SHA:n ska vara exakt 40 hexadecimala tecken med gemener (365)';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is not null and o.status = 'granskas' then
    if o.pr_nummer is not distinct from p_pr and o.head_sha is not distinct from p_head then
      return;  -- samma inlämning igen: ingenting ändras
    end if;
    raise exception 'zeus_spärr: ordern är redan inlämnad med PR #% och SHA %; PR #% med SHA % nekas (365)',
      coalesce(o.pr_nummer::text, '-'), coalesce(o.head_sha, '-'), p_pr, p_head;
  end if;
  if o.id is null or o.status <> 'byggs' then
    raise exception 'zeus_spärr: ordern byggs inte';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas',
         kostnad_sek = greatest(coalesce(kostnad_sek, 0), zeus_byggorder_forsok_kostnad(p_order) + p_kostnad_sek),
         pr_nummer = p_pr, head_sha = p_head,
         uppdaterad_at = now()
   where id = o.id and status = 'byggs';
  if not found then
    raise exception 'zeus_spärr: ordern byggs inte';
  end if;
  perform set_config('zeus.byggorder_fn', v_flagga, true);
end $$;
revoke all on function public.zeus_byggorder_inlamnad(uuid, numeric, integer, text) from public, anon, authenticated;
grant execute on function public.zeus_byggorder_inlamnad(uuid, numeric, integer, text) to service_role;

-- ================================================================ 2. ett tekniskt hinder i granskningen
create or replace function public.zeus_byggorder_granskningshinder(p_order uuid, p_head text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_motiv text := btrim(coalesce(p_motivering, ''));
  v_flagga text := coalesce(current_setting('zeus.byggorder_fn', true), '');
  v_sig text;
  v_arende uuid;
  v_natt int;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus anmäler ett granskningshinder';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningshindret (10–2000 tecken)';
  end if;
  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: SHA:n ska vara exakt 40 hexadecimala tecken med gemener (365)';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  v_sig := 'granskningshinder365:' || o.id::text || ':' || p_head;
  -- Samma hinder igen: ordern är redan stoppad för just den SHA:n och ärendet finns.
  if o.status = 'stoppad' and o.head_sha is not distinct from p_head then
    select a.id into v_arende from zeus_arende a where a.kalla = 'granskningshinder' and a.signatur = v_sig
     order by a.skapad_at desc limit 1;
    if v_arende is not null then
      return jsonb_build_object('status', 'stoppad', 'arende', v_arende, 'ny', false);
    end if;
  end if;
  if o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte (%)', o.status;
  end if;
  if o.head_sha is null then
    raise exception 'zeus_spärr: ordern har ingen inlämnad SHA (365)';
  end if;
  if o.head_sha <> p_head then
    raise exception 'zeus_spärr: SHA:n % är inte den inlämnade (%) (365)', p_head, o.head_sha;
  end if;
  v_arende := zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', 'granskningshinder', 'signatur', v_sig, 'ansvarig', 'codex',
    'project_id', o.project_id, 'order_id', o.id, 'task_id', o.task_id, 'pr_nummer', o.pr_nummer, 'head_sha', p_head,
    'migration', '365',
    'rubrik', left('Granskningshinder: del ' || o.del_nr || ', PR #' || coalesce(o.pr_nummer::text, '?'), 200),
    'beskrivning', left('Molnet kunde inte granska PR #' || coalesce(o.pr_nummer::text, '?') || ' (SHA ' || p_head || ') för del '
                        || o.del_nr || ' (' || o.titel || '): ' || v_motiv, 4000),
    'nasta_atgard', 'Codex utreder hindret i molnets reservgranskning. Ordern är stoppad utan underkänt bygge och utan '
                    || 'rättning; stoppvakten (339) tar delen som ett stopp.',
    'underlag', jsonb_build_object('typ', 'granskningshinder', 'order', o.id, 'head_sha', p_head, 'pr', o.pr_nummer,
                                   'motivering', left(v_motiv, 2000))));
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = left('Granskningshinder (365): ' || v_motiv, 2000),
         uppdaterad_at = now()
   where id = o.id and status = 'granskas';
  perform set_config('zeus.byggorder_fn', v_flagga, true);
  -- Rökprovets öppna natt för planen avslutas med hindret i stället för att vänta till sluttiden.
  update zeus_rokprov
     set avslut = 'hinder', avslutad_at = now(),
         hinder = left('Granskningshinder (365) för PR #' || coalesce(o.pr_nummer::text, '?') || ' (SHA ' || left(p_head, 12)
                       || '): ' || v_motiv, 2000)
   where project_id = o.project_id and plan_id = o.plan_id and avslutad_at is null;
  get diagnostics v_natt = row_count;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'granskningshinder', jsonb_build_object('order', o.id, 'project_id', o.project_id, 'pr', o.pr_nummer,
          'head_sha', p_head, 'arende', v_arende, 'rokprov', v_natt > 0, 'motivering', left(v_motiv, 300)));
  return jsonb_build_object('status', 'stoppad', 'arende', v_arende, 'ny', true, 'rokprov', v_natt > 0);
end $$;
revoke all on function public.zeus_byggorder_granskningshinder(uuid, text, text) from public, anon, authenticated;
grant execute on function public.zeus_byggorder_granskningshinder(uuid, text, text) to service_role;

-- ================================================================ 3. självtestet (rullas tillbaka)
create or replace function public.zeus_selftest_rokprov_inlamning_365()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst text := '{"role":"service_role"}';
  namn text[] := array[
    '1. rättigheter: bara service_role kör de två nya RPC:erna, ingen API-roll kör självtestet, och den gamla inlämningen (två parametrar) är orörd',
    '2. driftens fel: den gamla inlämningen sparar ingen SHA, och 273:s kandidatgrind släpper ingen granskare för ordern',
    '3. inlämning med PR och SHA: ordern granskas med PR, SHA och 249:s kostnad i samma sats, och grinden släpper en granskare i en annan familj men inte i byggarens',
    '4. idempotent och nekad: samma PR och SHA ändrar inget; annan SHA eller PR, ogiltig SHA, PR eller kostnad, en order som inte byggs och en API-roll utan service_role nekas',
    '5. granskningshindret: fel SHA, kort motivering och en order som inte granskas nekas; rätt anrop stoppar ordern med ett ärende hos codex (arbete, order och SHA), samma ärende igen, inget underkänt bygge, ingen rättning, nattens rad avslutad med hindret',
    '6. efteråt: stoppvakten (339) lägger ingen ny order, rökprovets svep ersätter planen och natten står kvar med hindret och steget pr, granskningen nekar ordern',
    '7. hela kedjan: inlämnad med PR och SHA, en granskare finns, godkänd: natten når mergad och klar'];
  fel text[] := array_fill(null::text, array[7]);
  rulla constant text := 'zeus_selftest_365_del';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  v_natt date := ((zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours') at time zone 'UTC')::date;
  sha1 constant text := repeat('a1', 20);
  sha2 constant text := repeat('b2', 20);
  pid uuid;
  ide uuid;
  plan uuid;
  o1 uuid;
  tk uuid;
  tlog uuid;
  gl text; gm text;  -- granskaren
  bl text; bm text;  -- byggaren, i en annan familj
  r jsonb;
  r2 jsonb;
  o zeus_byggorder;
  a zeus_arende;
  rad zeus_rokprov;
  v text;
  n int;
  k numeric;
  j int;
begin
  -- 1
  begin
    for v in select unnest(array['public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)',
                                 'public.zeus_byggorder_granskningshinder(uuid,text,text)']) loop
      if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
                 || coalesce(array_to_string(p.proconfig, ','), '') from pg_proc p where p.oid = to_regprocedure(v))
         is distinct from '{postgres=X/postgres,service_role=X/postgres}|postgres|true|search_path=public'
         or has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute')
         or not has_function_privilege('service_role', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' har fel ägare, ACL, security eller search_path';
      end if;
    end loop;
    if has_function_privilege('anon', 'public.zeus_selftest_rokprov_inlamning_365()', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_selftest_rokprov_inlamning_365()', 'execute')
       or has_function_privilege('service_role', 'public.zeus_selftest_rokprov_inlamning_365()', 'execute') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en API-roll kör självtestet';
    end if;
    if md5(pg_get_functiondef('public.zeus_byggorder_inlamnad(uuid,numeric)'::regprocedure)) <> 'c50088dfa5c6fd089043f77869633fc0'
       or (select p.proacl::text from pg_proc p where p.oid = 'public.zeus_byggorder_inlamnad(uuid,numeric)'::regprocedure)
          <> '{postgres=X/postgres,service_role=X/postgres}' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'den gamla inlämningen är ändrad';
    end if;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2-7: en egen sandlåda (som 343:s självtest) med en order som byggs
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 365', 'Fixtur för självtest 365. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 365.', 'selftest-rokprov-365')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 365', '{"sammanfattning":"Fixtur för självtest 365."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 365.', 'import');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() <> pid then
      raise exception 'fixturprojektet pekas inte ut som sandlåda';
    end if;
    r := zeus_rokprov_starta(t_in);
    plan := (r ->> 'plan')::uuid;
    o1 := (r ->> 'order')::uuid;
    if o1 is null then
      raise exception 'drivaren lade ingen order: %', r;
    end if;
    -- Granskaren: den första granskarmodellen i routningen som katalogen tillåter (utan godkännandet och belägget, som
    -- fixturen lägger). Byggaren: en aktiv modell i en annan familj.
    select q.provider, q.model into gl, gm
      from zeus_routing q
      join zeus_providers p on p.id = q.provider and p.aktiv
      join zeus_model_prices_idag mp on mp.provider = q.provider and mp.model = q.model and mp.aktiv
      join zeus_workspaces w on w.id = ws and w.status = 'aktiv' and w.vaxel_pa and q.provider = any (w.tillatna_leverantorer)
     where q.klass = 'granska' and q.provider = any (zeus_vaxel_implementerade())
       and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
     order by q.ordning, q.provider, q.model limit 1;
    select mp.provider, mp.model into bl, bm from zeus_model_prices_idag mp
     where mp.aktiv and zeus_modellanslutning_familj(mp.provider) <> zeus_modellanslutning_familj(gl)
     order by mp.provider, mp.model limit 1;
    if gl is null or bl is null then
      raise exception 'katalogen har ingen granskarmodell (%) eller byggare (%)', gl, bl;
    end if;
    insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt)
    values ('granska', gl, gm, true, 1, 1)
    on conflict (klass, provider, model) do update set godkand = true;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_leverantor = bl, bygg_modell = bm, klass = 'koda-liten' where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    tk := zeus_byggorder_uppdrag(o1);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    perform zeus_byggorder_starta(o1, tk);
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 365: granskarens belägg', ws, 'completed')
    returning id into tlog;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
    values (ws, tlog, 'granska', gl, gm, 'reserverad', 0.01, 'selftest365');
    update zeus_vaxel_log set status = 'klar', tokens_in = 100, tokens_out = 50 where task_id = tlog;
    if (select status from zeus_byggorder where id = o1) <> 'byggs' then
      raise exception 'fixturens order byggs inte';
    end if;

    -- 2
    begin
      perform zeus_byggorder_inlamnad(o1, 1.5);
      select * into o from zeus_byggorder where id = o1;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
      perform set_config('request.jwt.claims', '', true);
      if o.status <> 'granskas' or o.head_sha is not null or o.pr_nummer is not null then
        fel[2] := 'den gamla inlämningen gav ' || o.status || ' med SHA ' || coalesce(o.head_sha, '-');
      elsif (r ->> 'allowed')::boolean then
        fel[2] := 'grinden släppte en granskare utan SHA';
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 3
    begin
      k := greatest(coalesce((select kostnad_sek from zeus_byggorder where id = o1), 0), zeus_byggorder_forsok_kostnad(o1) + 1.5);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      select * into o from zeus_byggorder where id = o1;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
      perform set_config('request.jwt.claims', '', true);
      if (o.status, o.pr_nummer, o.head_sha, o.kostnad_sek) is distinct from ('granskas', 4851, sha1, k) then
        fel[3] := 'inlämningen gav ' || o.status || ' PR ' || coalesce(o.pr_nummer::text, '-') || ' SHA '
                  || coalesce(o.head_sha, '-') || ' kostnad ' || coalesce(o.kostnad_sek::text, '-') || ' (väntat ' || k || ')';
      elsif not coalesce((r ->> 'allowed')::boolean, false) then
        fel[3] := 'grinden släppte ingen granskare i en annan familj (' || gl || '/' || gm || ')';
      end if;
      if fel[3] is null then
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set bygg_leverantor = gl, bygg_modell = gm where id = o1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform set_config('request.jwt.claims', tjanst, true);
        r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
        perform set_config('request.jwt.claims', '', true);
        if coalesce((r ->> 'allowed')::boolean, false) then
          fel[3] := 'grinden släppte en granskare i byggarens familj';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4
    begin
      -- En order som inte byggs (planerad) nekas, före inlämningen.
      begin
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set status = 'planerad' where id = o1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
        fel[4] := 'en planerad order lämnades in';
      exception when others then
        if fel[4] is null and sqlerrm <> 'zeus_spärr: ordern byggs inte' then fel[4] := 'en planerad order: ' || sqlerrm; end if;
      end;
      perform set_config('zeus.byggorder_fn', '', true);
      for j in 1 .. 7 loop
        begin
          case j
            when 1 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, left(sha1, 39));
            when 2 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, upper(sha1));
            when 3 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, null);
            when 4 then perform zeus_byggorder_inlamnad(o1, 1.5, 0, sha1);
            when 5 then perform zeus_byggorder_inlamnad(o1, 1.5, null, sha1);
            when 6 then perform zeus_byggorder_inlamnad(o1, null, 4851, sha1);
            else perform zeus_byggorder_inlamnad(gen_random_uuid(), 1.5, 4851, sha1);
          end case;
          fel[4] := coalesce(fel[4], 'fall ' || j || ' lämnades in');
        exception when others then
          if sqlerrm not like 'zeus_spärr:%' then fel[4] := coalesce(fel[4], 'fall ' || j || ': ' || sqlerrm); end if;
        end;
      end loop;
      foreach v in array array[agare, '{"role":"anon"}'] loop
        begin
          perform set_config('request.jwt.claims', v, true);
          perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
          fel[4] := coalesce(fel[4], 'rollen ' || (v::jsonb ->> 'role') || ' lämnade in');
        exception when others then
          if sqlerrm <> 'zeus_spärr: bara Zeus lämnar in en byggorder' then
            fel[4] := coalesce(fel[4], 'rollen ' || (v::jsonb ->> 'role') || ': ' || sqlerrm);
          end if;
        end;
      end loop;
      perform set_config('request.jwt.claims', '', true);
      if (select status from zeus_byggorder where id = o1) <> 'byggs' then
        fel[4] := coalesce(fel[4], 'en nekad inlämning ändrade ordern');
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      perform set_config('request.jwt.claims', '', true);
      select * into o from zeus_byggorder where id = o1;
      perform zeus_byggorder_inlamnad(o1, 9, 4851, sha1);
      if (select (status, pr_nummer, head_sha, kostnad_sek) is distinct from (o.status, o.pr_nummer, o.head_sha, o.kostnad_sek)
            from zeus_byggorder where id = o1) then
        fel[4] := coalesce(fel[4], 'samma inlämning igen ändrade ordern');
      end if;
      for j in 1 .. 3 loop
        begin
          case j
            when 1 then perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha2);
            when 2 then perform zeus_byggorder_inlamnad(o1, 1.5, 4852, sha1);
            else perform zeus_byggorder_inlamnad(o1, 1.5);
          end case;
          fel[4] := coalesce(fel[4], 'en annan inlämning (' || j || ') godtogs');
        exception when others then
          if (j < 3 and sqlerrm not like 'zeus_spärr: ordern är redan inlämnad med PR #4851 och SHA ' || sha1 || '%')
             or (j = 3 and sqlerrm <> 'zeus_spärr: ordern byggs inte') then
            fel[4] := coalesce(fel[4], 'en annan inlämning (' || j || '): ' || sqlerrm);
          end if;
        end;
      end loop;
      if (select (pr_nummer, head_sha) is distinct from (4851, sha1) from zeus_byggorder where id = o1) then
        fel[4] := coalesce(fel[4], 'en nekad inlämning ändrade PR eller SHA');
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 5 och 6
    begin
      -- En order som byggs har inget att granska.
      begin
        perform zeus_byggorder_granskningshinder(o1, sha1, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
        fel[5] := 'ett hinder för en order som byggs godtogs';
      exception when others then
        if fel[5] is null and sqlerrm <> 'zeus_spärr: ordern granskas inte (byggs)' then fel[5] := 'en order som byggs: ' || sqlerrm; end if;
      end;
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      for j in 1 .. 5 loop
        begin
          case j
            when 1 then perform zeus_byggorder_granskningshinder(o1, sha2, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
            when 2 then perform zeus_byggorder_granskningshinder(o1, sha1, 'kort');
            when 3 then perform zeus_byggorder_granskningshinder(o1, upper(sha1), 'Reservgranskningen behöver hela ändringen som läsbar diff.');
            when 4 then perform zeus_byggorder_granskningshinder(gen_random_uuid(), sha1, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
            else
              perform set_config('request.jwt.claims', agare, true);
              perform zeus_byggorder_granskningshinder(o1, sha1, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
          end case;
          fel[5] := coalesce(fel[5], 'fall ' || j || ' godtogs');
        exception when others then
          if sqlerrm not like 'zeus_spärr:%' or (j = 1 and sqlerrm not like 'zeus_spärr: SHA:n % är inte den inlämnade%') then
            fel[5] := coalesce(fel[5], 'fall ' || j || ': ' || sqlerrm);
          end if;
        end;
        perform set_config('request.jwt.claims', '', true);
      end loop;
      if (select status from zeus_byggorder where id = o1) <> 'granskas' then
        fel[5] := coalesce(fel[5], 'ett nekat hinder ändrade ordern');
      end if;
      n := (select count(*) from zeus_byggorder x where x.plan_id = plan);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_byggorder_granskningshinder(o1, sha1, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
      r2 := zeus_byggorder_granskningshinder(o1, sha1, 'Reservgranskningen behöver hela ändringen som läsbar diff.');
      perform set_config('request.jwt.claims', '', true);
      select * into o from zeus_byggorder where id = o1;
      select * into a from zeus_arende x where x.id = (r ->> 'arende')::uuid;
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[5] is null and (o.status <> 'stoppad' or o.utfall not like 'Granskningshinder (365): Reservgranskningen%'
                             or o.head_sha <> sha1 or o.pr_nummer <> 4851) then
        fel[5] := 'ordern efter hindret: ' || o.status || ' ' || coalesce(o.utfall, '');
      elsif fel[5] is null and (a.id is null or a.klass <> 'arbete' or a.kalla <> 'granskningshinder' or a.ansvarig <> 'codex'
                                or a.status <> 'oppen' or a.signatur <> 'granskningshinder365:' || o1 || ':' || sha1
                                or a.order_id is distinct from o1 or a.task_id is distinct from tk
                                or a.pr_nummer is distinct from 4851 or a.head_sha is distinct from sha1 or a.antal <> 1
                                or a.project_id is distinct from pid) then
        fel[5] := 'ärendet: ' || coalesce(to_jsonb(a)::text, 'saknas');
      elsif fel[5] is null and (r2 ->> 'arende' is distinct from r ->> 'arende' or (r2 ->> 'ny')::boolean
                                or (r ->> 'ny')::boolean is not true or (r ->> 'rokprov')::boolean is not true) then
        fel[5] := 'svaren: ' || r::text || ' ' || r2::text;
      elsif fel[5] is null and (select count(*) from zeus_arende x where x.kalla = 'granskningshinder' and x.order_id = o1) <> 1 then
        fel[5] := 'fler än ett ärende för ordern';
      elsif fel[5] is null and (exists (select 1 from zeus_forsok f where f.order_id = o1)
                                or exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'byggorder_aterkoppling')
                                or exists (select 1 from zeus_vaxel_log l where l.task_id = tk and l.godkand is not null)
                                or (select count(*) from zeus_byggorder x where x.plan_id = plan) <> n
                                or exists (select 1 from zeus_byggorder x where x.foregaende = o1)) then
        fel[5] := 'hindret registrerade ett underkänt bygge eller en rättning';
      elsif fel[5] is null and (rad.avslut is distinct from 'hinder' or rad.avslutad_at is null
                                or coalesce(rad.hinder, '') not like 'Granskningshinder (365) för PR #4851 (SHA ' || left(sha1, 12) || '): Reservgranskningen%') then
        fel[5] := 'nattens rad: ' || coalesce(rad.avslut, '-') || ' ' || coalesce(rad.hinder, '-');
      elsif fel[5] is null and not exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'granskningshinder'
                                             and e.data ->> 'head_sha' = sha1 and e.data ->> 'arende' = a.id::text) then
        fel[5] := 'händelsen granskningshinder saknas';
      end if;
      -- 6: stoppvakten, sedan rökprovets svep, sedan granskningen.
      begin
        perform zeus_stopp_svep_339();
        if exists (select 1 from zeus_byggorder x where x.plan_id = plan and x.id <> o1)
           or exists (select 1 from zeus_byggorder x where x.project_id = pid and x.status in ('planerad', 'byggs', 'granskas')) then
          fel[6] := 'stoppvakten lade en ny order för delen';
        end if;
        r := zeus_rokprov_svep(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        if fel[6] is null and ((rad.steg, rad.avslut) is distinct from ('pr', 'hinder')
                               or coalesce(rad.hinder, '') not like 'Granskningshinder (365)%'
                               or (select status from zeus_byggplaner where id = plan) <> 'ersatt'
                               or (select status from zeus_byggorder where id = o1) <> 'stoppad') then
          fel[6] := 'svepet gav ' || coalesce(rad.steg, '-') || ':' || coalesce(rad.avslut, '-') || ', planen '
                    || coalesce((select status from zeus_byggplaner where id = plan), '-');
        end if;
        perform zeus_stopp_svep_339();
        if fel[6] is null and exists (select 1 from zeus_byggorder x where x.project_id = pid and x.id <> o1) then
          fel[6] := 'stoppvakten lade en order efter svepet';
        end if;
        begin
          perform zeus_byggorder_granskad(o1, false, 'Granskaren: provet ska inte nå hit.');
          fel[6] := coalesce(fel[6], 'granskningen tog emot den stoppade ordern');
        exception when others then
          if sqlerrm <> 'zeus_spärr: ordern granskas inte' then fel[6] := coalesce(fel[6], 'granskningen: ' || sqlerrm); end if;
        end;
      exception when others then fel[6] := coalesce(fel[6], sqlerrm);
      end;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); fel[6] := coalesce(fel[6], 'del 5: ' || sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.byggorder_fn', '', true);

    -- 7
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      perform zeus_byggorder_inlamnad(o1, 1.5, 4851, sha1);
      r := zeus_modellanslutning_kandidat(ws, gl, gm, 'granska', tk);
      perform set_config('request.jwt.claims', '', true);
      if not coalesce((r ->> 'allowed')::boolean, false) then
        fel[7] := 'ingen granskare för den inlämnade ordern';
      else
        r := zeus_byggorder_granskad(o1, true, 'Godkänd av granskaren i självtest 365.');
        perform zeus_rokprov_svep(t_in);
        select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
        if r ->> 'status' <> 'godkand' or (rad.steg, rad.avslut) is distinct from ('mergad', 'klar')
           or (select verifierad_sha from zeus_byggorder where id = o1) is distinct from sha1 then
          fel[7] := 'kedjan gav ' || coalesce(r::text, '-') || ', natten ' || coalesce(rad.steg, '-') || ':' || coalesce(rad.avslut, '-')
                    || ', verifierad ' || coalesce((select verifierad_sha from zeus_byggorder where id = o1), '-');
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_365';
  exception when others then
    if sqlerrm <> 'zeus_selftest_365' then
      for j in 2 .. 7 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  for j in 1 .. 7 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_rokprov_inlamning_365() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter365$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric)', 'c50088dfa5c6fd089043f77869633fc0', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'f37084478774a6481c58af242cbe2476', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_byggorder_granskningshinder(uuid,text,text)', '2561f3286244aff7bc1347442402f745', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_selftest_rokprov_inlamning_365()', '3aefc038355724a2e0ea471130e1b4f1', '{postgres=X/postgres}')) x(fn, efter, acl) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.proconfig = array['search_path=public']) then
      raise exception '365: % har inte 365:s källa, ägare, ACL och search_path', r.fn;
    end if;
    if has_function_privilege('anon', r.fn, 'execute') or has_function_privilege('authenticated', r.fn, 'execute') then
      raise exception '365: % kan köras av anon eller authenticated', r.fn;
    end if;
  end loop;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_rokprov_inlamning_365() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception '365: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter365$;
