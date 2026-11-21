-- 347: vaktärenden med belägg stängs av ett svep utan modell. Följd av 341 (planens steg 1, Utredning 20 november).
--
-- Underlag: läst i drift 2026-11-21 (bara SELECT). 105 öppna ärenden hos claude, varav 88 från merge_vakt
-- ("Merge utan leveranskvitto: PR #NNN") och 4 från ddl_vakt. De växer med varje merge, 284 gör dem till loggrader
-- som ingen utreder, och ingen stänger dem. Hälsoregeln arende i 341 ("Ärenden som ingen läser") och den schemalagda
-- läsaren drunknar i dem.
--
-- 347 stänger ett sådant ärende bara när databasen redan har belägg för att händelsen är i ordning. Ett ärende utan
-- belägg står kvar. Inga modellanrop, inga anrop utåt, inga ägarfrågor.
--
-- 1. zeus_vaktarende_belagg_347(ärende): belägget som jsonb, eller null när belägg saknas.
--    merge_vakt (signatur merge:pr:<nr>): Zeus verifierade GitHub-läsning, alltså Cockpits ärende
--      (kalla cockpit_arbetslage, signatur pr:<nr>) som bara zeus_cockpit_rapportera_272 skriver, från
--      scripts/cockpit_atgarder.py. Samma källa som 272, 320 och 341:s cockpit272 läser. Villkoren:
--        - mergevaktens rapport (zeus_merge_rapport) hör till ärendet och bär samma PR och samma mergade sha, och
--          ingen annan rapport på ärendet bär en annan sha;
--        - Cockpits SENASTE ärende för PR:en är löst (status lost) med resultat_verifierat och kallor_ok true,
--          pr_lage mergad och merge_ci gron. merge_ci är de fyra obligatoriska kontrollerna (REQUIRED i
--          cockpit_atgarder.py) lästa på merge-commiten, inte på PR:ens head;
--        - Cockpits merge_sha är ärendets sha, och mergebeviset (repo, base main, pr, head_sha, merge_sha, merged_at)
--          håller enligt 277:s zeus_merge_identitet_277;
--        - läsningens tid (kontrollerad_at) går att tolka som en tid och ligger mellan mergen (merged_at) och nu. En
--          läsning utan giltig tid, gjord före mergen eller daterad i framtiden ger inget belägg (och inget fel).
--      En push utan PR (merge:push:<sha>) har ingen sådan läsning och står kvar. Det gör också en merge vars
--      kontroller är röda, körs eller inte har lästs än; den stängs av ett senare svep om läsningen blir grön.
--    ddl_vakt (signatur ddl:migration:<NNN>): samma prövning som 314:s kontroll vid commit, gjord i efterhand:
--        - ärendet har minst en rad i zeus_ddl_logg, och VARJE rad på ärendet kommer från mgmt-api som postgres och
--          bär markören zeus.drift_ja i driftflödets exakta form för just NNN
--          ('NNN Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run <id>'), liksom ärendets underlag;
--        - supabase_migrations.schema_migrations har exakt en post för numret (namn NNN_ eller nyckel
--          zeus-drift-godkand-NNN-), och den har namnet NNN_<namn>, nyckeln zeus-drift-godkand-NNN-<run-id ur
--          markören>, en sats som börjar med markörraden, och versionen från radens transaktionsstart
--          (zeus_ddl_logg.tid, UTC).
--      Ett ärende som 314:s egen kontroll öppnade (underlag kvitto_314) står kvar: där har databasen redan sagt nej.
--      Ett ärende utan markör (ddl:session:…) står kvar.
-- 2. zeus_vaktarende_svep(p_max default 200), pg_cron zeus-vaktarende-svep (minut 49 varje timme, före hälsans svep
--    minut 53): öppna ärenden (status oppen) hos claude från de två källorna, äldst först, låsta med skip locked.
--    Samma undantag som 284:s städning: ett ärende med en pågående utredning eller som en order väntar på rörs inte.
--    Ett ärende med belägg stängs (status stangd) med zeus_arende_uppdatera; orsaken och belägget står i utfall, och
--    hela belägget loggas i agent_events (vaktarende_stangt). Ett fel på ett ärende loggas (vaktarende_fel) och
--    stoppar inte de andra. Nödstoppet stoppar svepet. Nya ärenden av samma slag stängs av samma svep.
-- 3. Vyn zeus_vaktarende_stangda_vecka: de senaste sju dygnens automatiska stängningar, en rad per stängning: pr,
--    kalla, signatur, stangd_at, c_listad (fil i C-listan enligt mergevakten), granskning_fynd (Cockpits granskning
--    säger fynd) och belagg. Läses som 341:s vy zeus_halsa: bara service_role (och ägaren postgres), aldrig anon
--    eller authenticated.
--    Tobias 2026-11-21, frågeformulär, valt alternativ: "Alla 85, med veckosummering (Rekommenderas)", med
--    alternativets beskrivning "Mergad och grön räcker för att stänga. C-listade och de med fynd räknas upp i
--    veckorapporten, så att du ser dem utan att de ligger öppna. Mina ärenden går från 107 till 20." Frågan och de
--    andra alternativen står i docs/zeus/AGARBESLUT.md. Att vyn är underlaget för den uppräkningen är byggarens
--    lösning, inte Tobias ord; ingen rapport läser vyn än.
-- 4. zeus_selftest_vaktarenden_347 (9 delar), rullas tillbaka.
--
-- Eget cron-jobb och inte inbakat i 341:s zeus_halsa_kor: då ersätts ingen befintlig funktion (ingen källkontroll att
-- hålla i takt med 343 och 344, som rör hälsan), ett fel här kan inte stoppa hälsosvepet, och återställningen är att ta
-- bort jobbet och tre funktioner.
--
-- Rör inga befintliga funktioner eller tabeller: inte vakterna (zeus_merge_vakt, zeus_ddl_vakt, 314:s kontroll), inte
-- 284:s undantag, inte Cockpit och inte hälsan. Migrationen ändrar inga rader; svepet gör det, första gången minut 49.
-- Rättigheter: ingen API-roll (anon, authenticated, service_role) får köra någon av funktionerna. Vyn läses bara av
-- service_role, som 341:s zeus_halsa; anon och authenticated får ingenting.
-- Kräver 217, 253, 261, 277 och 314. Återställning: supabase/rollback/347_vaktarenden_belagg.sql.
-- Prov: tests/db/vaktarenden_347.sh (i tests/db/selftest.sh) och tests/test_migration_347.py.

-- ================================================================ kontroll överst, innan något skapas
do $ordning347$
begin
  if to_regclass('public.zeus_ddl_logg') is null or to_regclass('public.zeus_merge_rapport') is null
     or to_regprocedure('public.zeus_request_role()') is null or to_regprocedure('public.zeus_installning(text)') is null then
    raise exception '347 kräver 217 (zeus_ddl_logg och zeus_merge_rapport). Ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_arende') is null
     or to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or not exists (select 1 from pg_attribute where attrelid = to_regclass('public.zeus_ddl_logg') and attname = 'arende_id' and not attisdropped)
     or not exists (select 1 from pg_attribute where attrelid = to_regclass('public.zeus_merge_rapport') and attname = 'arende_id' and not attisdropped) then
    raise exception '347 kräver 253 (zeus_arende, zeus_arende_uppdatera och arende_id i loggarna). Ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_utredning') is null or to_regclass('public.zeus_utredning_hall') is null then
    raise exception '347 kräver 261 (zeus_utredning och zeus_utredning_hall). Ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_merge_identitet_277(jsonb,integer,text)') is null then
    raise exception '347 kräver 277 (zeus_merge_identitet_277). Ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_ddl_drift_kvitto_314()') is null then
    raise exception '347 kräver 314 (driftflödets kvitto, vars form 347 prövar i efterhand). Ingenting ändrat.';
  end if;
end $ordning347$;

-- ================================================================ 1. belägget
create or replace function public.zeus_vaktarende_belagg_347(p_arende uuid)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  a zeus_arende;
  c zeus_arende;
  m zeus_merge_rapport;
  v_form text;
  v_rader int;
  v_ratt int;
  v_run text[];
  v_poster jsonb;
  v_las timestamptz;
begin
  select * into a from zeus_arende where id = p_arende;
  if a.id is null then
    return null;
  end if;

  if a.kalla = 'merge_vakt' then
    if a.pr_nummer is null or a.head_sha is null or a.signatur is distinct from 'merge:pr:' || a.pr_nummer then
      return null;
    end if;
    -- Mergevaktens rapport hör till ärendet och bär samma PR och sha; ingen annan rapport på ärendet bär en annan.
    select * into m from zeus_merge_rapport x
     where x.arende_id = a.id and x.sha = a.head_sha and x.pr_nummer = a.pr_nummer
     order by x.id limit 1;
    if m.id is null
       or exists (select 1 from zeus_merge_rapport x
                   where x.arende_id = a.id and (x.sha <> a.head_sha or x.pr_nummer is distinct from a.pr_nummer)) then
      return null;
    end if;
    -- Cockpits senaste ärende för PR:en. Ett äldre löst ärende räcker inte om en senare läsning säger något annat.
    select * into c from zeus_arende x
     where x.kalla = 'cockpit_arbetslage' and x.signatur = 'pr:' || a.pr_nummer
     order by x.uppdaterad_at desc, x.skapad_at desc, x.id limit 1;
    if c.id is null or c.status <> 'lost'
       or c.underlag -> 'resultat_verifierat' is distinct from 'true'::jsonb
       or c.underlag -> 'kallor_ok' is distinct from 'true'::jsonb
       or c.underlag ->> 'pr_lage' is distinct from 'mergad'
       or c.underlag ->> 'merge_ci' is distinct from 'gron'
       or c.underlag ->> 'merge_sha' is distinct from a.head_sha
       or c.underlag -> 'pr' is distinct from to_jsonb(a.pr_nummer)
       or c.underlag ->> 'head_sha' is distinct from c.underlag #>> '{merge_identity,head_sha}'
       or not coalesce(zeus_merge_identitet_277(c.underlag -> 'merge_identity', a.pr_nummer, a.head_sha), false) then
      return null;
    end if;
    -- Läsningens tid ska gå att tolka och ligga mellan mergen och nu. Ett ogiltigt värde ger inget belägg, inget fel.
    begin
      v_las := (c.underlag ->> 'kontrollerad_at')::timestamptz;
    exception when others then
      v_las := null;
    end;
    if v_las is null
       or v_las < (c.underlag #>> '{merge_identity,merged_at}')::timestamptz
       or v_las > now() then
      return null;
    end if;
    return jsonb_build_object(
      'slag', 'merge_vakt', 'pr', a.pr_nummer, 'merge_sha', a.head_sha,
      'head_sha', c.underlag ->> 'head_sha', 'merged_at', c.underlag #>> '{merge_identity,merged_at}',
      'merge_ci', 'gron', 'kontrollerad_at', c.underlag ->> 'kontrollerad_at',
      'cockpit_arende', c.id, 'merge_rapport', m.id, 'merged_by', m.merged_by,
      'granskning', c.underlag ->> 'granskning', 'c_lista', coalesce(a.underlag -> 'c_lista', 'null'::jsonb));
  end if;

  if a.kalla = 'ddl_vakt' then
    if a.migration is null or a.signatur is distinct from 'ddl:migration:' || a.migration
       or a.underlag ? 'kvitto_314' or to_regclass('supabase_migrations.schema_migrations') is null then
      return null;
    end if;
    -- Driftflödets markör i exakt form för just det här numret (scripts/zeus_drift_godkand.py, 314).
    v_form := '^' || a.migration || ' Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run ([0-9]{1,20})$';
    if coalesce(a.underlag ->> 'marke', '') !~ v_form or a.underlag ->> 'app' is distinct from 'mgmt-api'
       or a.underlag ->> 'session' is distinct from 'postgres' then
      return null;
    end if;
    select count(*),
           count(*) filter (where l.app = 'mgmt-api' and l.session_roll = 'postgres' and coalesce(l.drift_marke, '') ~ v_form),
           array_agg(distinct substring(l.drift_marke from v_form))
      into v_rader, v_ratt, v_run
      from zeus_ddl_logg l where l.arende_id = a.id;
    if v_rader < 1 or v_ratt <> v_rader then
      return null;
    end if;
    -- Varje rad ska ha sin post i migrationshistoriken, och numret ska ha exakt en post. Dynamiskt, så att ingen
    -- plan binds till en tabell som i testdatabasen skapas och rullas tillbaka.
    execute $q$
      select case when count(*) = 1 and bool_and(coalesce(k.ok, false)) then jsonb_agg(k.post) end
        from (select jsonb_build_object('version', s.version, 'name', s.name, 'idempotency_key', s.idempotency_key) as post,
                     s.name ~ ('^' || $2 || '_[a-z0-9_]+$') and array_length(s.statements, 1) = 1
                     and not exists (
                       select 1 from zeus_ddl_logg l
                        where l.arende_id = $1
                          and not (s.idempotency_key = 'zeus-drift-godkand-' || $2 || '-' || substring(l.drift_marke from $3)
                                   and s.version = to_char(l.tid at time zone 'UTC', 'YYYYMMDDHH24MISS')
                                   and left(s.statements[1], length(format('select set_config(''zeus.drift_ja'', %L, true);', l.drift_marke) || E'\n'))
                                       = format('select set_config(''zeus.drift_ja'', %L, true);', l.drift_marke) || E'\n')) as ok
                from supabase_migrations.schema_migrations s
               where s.name like $2 || '\_%' or s.idempotency_key like 'zeus-drift-godkand-' || $2 || '-%') k $q$
      into v_poster using a.id, a.migration, v_form;
    if v_poster is null then
      return null;
    end if;
    return jsonb_build_object(
      'slag', 'ddl_vakt', 'migration', a.migration, 'run', v_run[1], 'ddl_rader', v_rader,
      'marke', a.underlag ->> 'marke', 'post', v_poster -> 0);
  end if;

  return null;
end $$;
revoke all on function public.zeus_vaktarende_belagg_347(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 2. svepet
create or replace function public.zeus_vaktarende_svep(p_max int default 200)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_max int := least(greatest(coalesce(p_max, 200), 0), 1000);
  r record;
  b jsonb;
  v_utfall text;
  provade int := 0;
  stangda int := 0;
  utan int := 0;
  hoppade int := 0;
  felade int := 0;
  v_tak boolean := false;
  per_kalla jsonb := '{}'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus kör vaktärendesvepet';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('nodstopp', true);
  end if;
  for r in select x.id, x.kalla, x.signatur from zeus_arende x
            where x.status = 'oppen' and x.ansvarig = 'claude' and x.kalla in ('merge_vakt', 'ddl_vakt')
            order by x.skapad_at, x.id
            for update of x skip locked loop
    -- 284:s undantag: en pågående utredning eller en order som väntar på ärendet.
    if exists (select 1 from zeus_utredning u where u.arende_id = r.id and u.status = 'pagar')
       or exists (select 1 from zeus_utredning_hall h where h.arende_id = r.id and h.slappt_at is null) then
      hoppade := hoppade + 1;
      continue;
    end if;
    provade := provade + 1;
    begin
      b := zeus_vaktarende_belagg_347(r.id);
      if b is null then
        utan := utan + 1;
        continue;
      end if;
      if stangda >= v_max then
        v_tak := true;
        exit;
      end if;
      v_utfall := case b ->> 'slag'
        when 'merge_vakt' then
          'Stängt med belägg (347, utan modell): PR #' || (b ->> 'pr') || ' är mergad (merge-commit ' || (b ->> 'merge_sha')
          || ', ' || (b ->> 'merged_at') || ') och de obligatoriska kontrollerna är gröna på merge-commiten enligt Cockpits '
          || 'verifierade GitHub-läsning ' || coalesce(b ->> 'kontrollerad_at', '?') || ' (Cockpits ärende ' || (b ->> 'cockpit_arende')
          || ', mergevaktens rapport ' || (b ->> 'merge_rapport') || '). Fil i C-listan enligt mergevakten: '
          || case b -> 'c_lista' when 'true'::jsonb then 'ja' when 'false'::jsonb then 'nej' else 'okänt' end
          || '; granskning enligt Cockpit: ' || coalesce(b ->> 'granskning', 'okänd')
          || '. Ägarens ja och leveranskvittot är inte prövade här; belägget gäller bara merge och kontroller.'
        else
          'Stängt med belägg (347, utan modell): migration ' || (b ->> 'migration') || ' kördes av zeus-drift-godkand (run '
          || coalesce(b ->> 'run', '?') || '). Alla ' || (b ->> 'ddl_rader') || ' rader på ärendet i zeus_ddl_logg kommer från mgmt-api '
          || 'som postgres med driftflödets markör, och supabase_migrations.schema_migrations har exakt en post för numret: '
          || coalesce(b #>> '{post,name}', '?') || ' (version ' || coalesce(b #>> '{post,version}', '?') || ', nyckel '
          || coalesce(b #>> '{post,idempotency_key}', '?') || ') med markörraden först.'
        end;
      perform zeus_arende_uppdatera(r.id, 'stangd', v_utfall, 'Ingen åtgärd: stängt med belägg av vaktärendesvepet (347).');
      insert into agent_events (event_type, data)
      values ('vaktarende_stangt', jsonb_build_object('arende', r.id, 'kalla', r.kalla, 'signatur', r.signatur,
                                                      'orsak', 'belägg i databasen (347)', 'belagg', b, 'vakt', 347));
      stangda := stangda + 1;
      per_kalla := per_kalla || jsonb_build_object(r.kalla, coalesce((per_kalla ->> r.kalla)::int, 0) + 1);
    exception when others then
      felade := felade + 1;
      insert into agent_events (event_type, data)
      values ('vaktarende_fel', jsonb_build_object('arende', r.id, 'kalla', r.kalla, 'sqlstate', sqlstate,
                                                   'fel', left(sqlerrm, 300), 'vakt', 347));
    end;
  end loop;
  return jsonb_build_object('provade', provade, 'stangda', stangda, 'per_kalla', per_kalla, 'utan_belagg', utan,
                            'hoppade', hoppade, 'fel', felade, 'tak_natt', v_tak);
end $$;
revoke all on function public.zeus_vaktarende_svep(int) from public, anon, authenticated, service_role;

-- ================================================================ 3. veckosummeringen
-- En rad per automatisk stängning de senaste sju dygnen, ur svepets egna loggrader (agent_events vaktarende_stangt)
-- och ärendet. För veckorapporten och Kommandobryggan; bara service_role läser (som zeus_halsa i 341).
create or replace view public.zeus_vaktarende_stangda_vecka as
select a.pr_nummer as pr, a.kalla, a.signatur, a.stangd_at,
       coalesce(e.data #> '{belagg,c_lista}' = 'true'::jsonb, false) as c_listad,
       coalesce(e.data #>> '{belagg,granskning}' = 'fynd', false) as granskning_fynd,
       e.data -> 'belagg' as belagg
  from agent_events e
  join zeus_arende a on a.id::text = e.data ->> 'arende'
 where e.event_type = 'vaktarende_stangt' and e.created_at > now() - interval '7 days'
   and a.status = 'stangd' and a.kalla in ('merge_vakt', 'ddl_vakt')
 order by a.stangd_at desc, a.signatur;
revoke all on public.zeus_vaktarende_stangda_vecka from public, anon, authenticated, service_role;
grant select on public.zeus_vaktarende_stangda_vecka to service_role;

-- Varje timme, minut 49: före hälsans svep (minut 53), så att regeln arende räknar det som återstår.
do $cron347$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-vaktarende-svep', '49 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_vaktarende_svep()$c$);
  end if;
end $cron347$;

-- ================================================================ 4. självtestet
-- Varje del körs i en deltransaktion som alltid rullas tillbaka. Fixturerna har egna namn (PR 9993470–9993479,
-- migration 997), så provet går också mot driftens data. Svepet i provet kan röra driftens ärenden; allt rullas tillbaka.
create or replace function public.zeus_selftest_vaktarenden_347()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $$
declare
  namn text[] := array[
    '1. rättigheter: ingen API-roll kör belägget, svepet eller självtestet, veckovyn läses bara av service_role, och jobbet zeus-vaktarende-svep finns där cron finns',
    '2. merge med belägg: mergad med gröna kontroller på merge-commiten enligt Cockpits verifierade läsning stängs, med orsak och belägg i utfall och i agent_events; veckovyn visar stängningen med c_listad och granskning_fynd i sju dygn',
    '3. merge utan belägg står kvar: ingen läsning, röda eller pågående kontroller, annan sha, falskt mergebevis, oläst källa, en läsning utan giltig tid, före mergen eller i framtiden, en senare läsning som inte är verifierad, en rapport med annan sha, en push utan PR',
    '4. ddl med belägg: markören från zeus-drift-godkand på varje rad och posten i schema_migrations med samma nummer, nyckel, version och markörrad stänger ärendet, och veckovyn visar det',
    '5. ddl utan belägg står kvar: ingen markör, en rad utan markör, annat program, ingen post, annan run, annan version, markörraden inte först, två poster för numret, 314:s eget nej',
    '6. undantagen: ärenden hos ägaren, pågående ärenden, ärenden med en pågående utredning, ärenden som en order väntar på och andra källor rörs inte, också med belägg',
    '7. nödstoppet stoppar svepet, och en API-roll som inte är Zeus nekas',
    '8. taket p_max, och ett andra svep stänger ingenting mer',
    '9. inga ägarfrågor, inga uppdrag och vakternas egna rader orörda'];
  fel text[] := array_fill(null::text, array[9]);
  i int;
  n int;
  n2 int;
  r jsonb;
  b jsonb;
  a uuid;
  a2 uuid;
  a3 uuid;
  c uuid;
  v text;
  s1 text := repeat('a', 36) || '3470';
  s2 text := repeat('b', 36) || '3470';
  h1 text := repeat('c', 36) || '3470';
  nr int := 9993470;
  mig text := '997';
  run text := '3470000001';
  marke text;
  rad text;
  t_rad timestamptz := timestamptz '2001-03-04 05:06:07+00';
  ver text := '20010304050607';
  rulla text := 'självtest 347: rullas tillbaka';
  u_ok jsonb;
  variant record;
begin
  marke := mig || ' Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run ' || run;
  rad := format('select set_config(''zeus.drift_ja'', %L, true);', marke) || E'\n';
  -- Cockpits verifierade läsning av en mergad PR, som zeus_cockpit_rapportera_272 skriver den.
  u_ok := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', h1, 'pr_lage', 'mergad', 'merge_sha', s1, 'merge_ci', 'gron',
    'ci', 'okand', 'granskning', 'saknas', 'kallor_ok', true, 'resultat_verifierat', true, 'grupp', 'lost',
    'kontrollerad_at', '2001-03-04T05:06:07+00:00',
    'merge_identity', jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
                                         'head_sha', h1, 'merge_sha', s1, 'merged_at', '2001-03-04T05:00:00Z'));

  -- 1
  begin
    foreach v in array array['public.zeus_vaktarende_belagg_347(uuid)', 'public.zeus_vaktarende_svep(integer)',
                             'public.zeus_selftest_vaktarenden_347()'] loop
      if has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute')
         or has_function_privilege('service_role', v, 'execute') or has_function_privilege('public', v, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' kan köras av en API-roll';
      end if;
    end loop;
    if has_table_privilege('anon', 'public.zeus_vaktarende_stangda_vecka', 'select')
       or has_table_privilege('authenticated', 'public.zeus_vaktarende_stangda_vecka', 'select')
       or has_table_privilege('public', 'public.zeus_vaktarende_stangda_vecka', 'select')
       or not has_table_privilege('service_role', 'public.zeus_vaktarende_stangda_vecka', 'select')
       or has_table_privilege('service_role', 'public.zeus_vaktarende_stangda_vecka', 'insert, update, delete') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'veckovyn har fel rättigheter';
    end if;
    if to_regclass('cron.job') is not null then
      execute $q$select count(*) from cron.job where jobname = 'zeus-vaktarende-svep' and schedule = '49 * * * *' and active
                         and command like '%select zeus_vaktarende_svep()%'$q$ into n;
      if n <> 1 then
        fel[1] := coalesce(fel[1] || '; ', '') || 'jobbet zeus-vaktarende-svep saknas eller har ett annat schema';
      end if;
    end if;
  exception when others then fel[1] := coalesce(fel[1], sqlerrm);
  end;

  -- 2
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || nr,
      'rubrik', 'Merge utan leveranskvitto: PR #' || nr, 'ansvarig', 'claude', 'pr_nummer', nr, 'head_sha', s1,
      'underlag', jsonb_build_object('c_lista', true, 'merged_by', 'Carneteg')));
    insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
    values (s1, nr, 'Carneteg', now(), false, a);
    c := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:' || nr,
      'rubrik', 'Merge #' || nr || ': självtest 347', 'pr_nummer', nr, 'head_sha', h1,
      'underlag', u_ok || jsonb_build_object('granskning', 'fynd')));
    perform zeus_arende_uppdatera(c, 'lost', 'Merge verifierad (självtest 347).');
    -- Ett mergeärende till, utan fil i C-listan och utan granskningsfynd.
    a2 := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || (nr + 1),
      'rubrik', 'Merge utan leveranskvitto: PR #' || (nr + 1), 'ansvarig', 'claude', 'pr_nummer', nr + 1, 'head_sha', s2,
      'underlag', jsonb_build_object('c_lista', false, 'merged_by', 'Carneteg')));
    insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
    values (s2, nr + 1, 'Carneteg', now(), false, a2);
    perform zeus_arende_uppdatera(zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage',
      'signatur', 'pr:' || (nr + 1), 'rubrik', 'Merge #' || (nr + 1) || ': självtest 347', 'pr_nummer', nr + 1, 'head_sha', h1,
      'underlag', u_ok || jsonb_build_object('pr', nr + 1, 'merge_sha', s2,
        'merge_identity', (u_ok -> 'merge_identity') || jsonb_build_object('pr', nr + 1, 'merge_sha', s2)))),
      'lost', 'Merge verifierad (självtest 347).');
    b := zeus_vaktarende_belagg_347(a);
    r := zeus_vaktarende_svep(1000);
    if b is null or b ->> 'slag' <> 'merge_vakt' or b ->> 'merge_sha' <> s1 or b ->> 'cockpit_arende' <> c::text then
      fel[2] := 'belägget saknas eller är fel: ' || coalesce(b::text, 'null');
    elsif (select x.status from zeus_arende x where x.id = a) <> 'stangd' then
      fel[2] := 'ärendet stängdes inte: ' || r::text;
    elsif (select x.utfall from zeus_arende x where x.id = a) not like 'Stängt med belägg (347, utan modell): PR #' || nr
            || ' är mergad (merge-commit ' || s1 || '%gröna på merge-commiten%Fil i C-listan enligt mergevakten: ja%' then
      fel[2] := 'utfallet saknar orsak och belägg: ' || (select x.utfall from zeus_arende x where x.id = a);
    elsif (select count(*) from agent_events e where e.event_type = 'vaktarende_stangt' and e.data ->> 'arende' = a::text
             and e.data #>> '{belagg,merge_sha}' = s1 and e.data #>> '{belagg,merge_ci}' = 'gron'
             and e.data ->> 'signatur' = 'merge:pr:' || nr) <> 1 then
      fel[2] := 'stängningen loggades inte med belägget';
    elsif (select x.status from zeus_arende x where x.id = c) <> 'lost' or (r #>> '{per_kalla,merge_vakt}')::int < 2 then
      fel[2] := 'Cockpits ärende ändrades eller räkningen är fel: ' || r::text;
    elsif (select count(*) from zeus_vaktarende_stangda_vecka w where w.pr = nr and w.kalla = 'merge_vakt'
             and w.signatur = 'merge:pr:' || nr and w.stangd_at is not null and w.c_listad and w.granskning_fynd
             and w.belagg ->> 'merge_sha' = s1 and w.belagg ->> 'merge_ci' = 'gron') <> 1 then
      fel[2] := 'veckovyn visar inte den C-listade stängningen med granskningsfynd';
    elsif (select count(*) from zeus_vaktarende_stangda_vecka w where w.pr = nr + 1 and not w.c_listad and not w.granskning_fynd
             and w.belagg ->> 'merge_sha' = s2) <> 1 then
      fel[2] := 'veckovyn visar inte stängningen utan C-lista och fynd, eller märker den fel';
    else
      -- Sex dygn gammal syns, åtta dygn gammal syns inte.
      update agent_events e set created_at = now() - interval '6 days'
       where e.event_type = 'vaktarende_stangt' and e.data ->> 'arende' = a::text;
      update agent_events e set created_at = now() - interval '8 days'
       where e.event_type = 'vaktarende_stangt' and e.data ->> 'arende' = a2::text;
      if (select count(*) from zeus_vaktarende_stangda_vecka w where w.pr = nr) <> 1
         or (select count(*) from zeus_vaktarende_stangda_vecka w where w.pr = nr + 1) <> 0 then
        fel[2] := 'veckovyn håller inte sju dygn';
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
  end;

  -- 3
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || nr,
      'rubrik', 'Merge utan leveranskvitto: PR #' || nr, 'ansvarig', 'claude', 'pr_nummer', nr, 'head_sha', s1,
      'underlag', jsonb_build_object('c_lista', false)));
    insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
    values (s1, nr, 'Carneteg', now(), false, a);
    -- Ingen läsning alls.
    if zeus_vaktarende_belagg_347(a) is not null then
      fel[3] := 'belägg utan Cockpits läsning';
    end if;
    c := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:' || nr,
      'rubrik', 'Merge #' || nr || ': självtest 347', 'pr_nummer', nr, 'head_sha', h1, 'underlag', u_ok));
    -- Öppet (inte löst) ärende med grönt underlag räcker inte.
    if zeus_vaktarende_belagg_347(a) is not null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'belägg fast Cockpits ärende inte är löst';
    end if;
    perform zeus_arende_uppdatera(c, 'lost', 'Merge verifierad (självtest 347).');
    if zeus_vaktarende_belagg_347(a) is null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'fixturen ger inget belägg';
    end if;
    for variant in
      select * from (values
        ('röda kontroller', jsonb_build_object('merge_ci', 'rod')),
        ('pågående kontroller', jsonb_build_object('merge_ci', 'kor')),
        ('okända kontroller', jsonb_build_object('merge_ci', 'okand')),
        ('inte verifierat', jsonb_build_object('resultat_verifierat', false)),
        ('verifierat som text', jsonb_build_object('resultat_verifierat', 'true')),
        ('oläst källa', jsonb_build_object('kallor_ok', false)),
        ('inte mergad', jsonb_build_object('pr_lage', 'stangd')),
        ('annan merge-sha', jsonb_build_object('merge_sha', s2)),
        ('annan PR i underlaget', jsonb_build_object('pr', nr + 1)),
        ('annan head än mergebeviset', jsonb_build_object('head_sha', s2)),
        ('mergebevis för ett annat repo', jsonb_build_object('merge_identity', (u_ok -> 'merge_identity') || '{"repo":"Annan/Repo"}'::jsonb)),
        ('mergebevis för en annan sha', jsonb_build_object('merge_identity', (u_ok -> 'merge_identity') || jsonb_build_object('merge_sha', s2))),
        ('mergebevis saknas', jsonb_build_object('merge_identity', null)),
        ('läsningens tid är inte en tid', jsonb_build_object('kontrollerad_at', 'skräp')),
        ('läsningens tid saknas', jsonb_build_object('kontrollerad_at', null)),
        ('läsningens tid är ett tal', jsonb_build_object('kontrollerad_at', 12345)),
        ('läsningen är gjord före mergen', jsonb_build_object('kontrollerad_at', '2001-03-04T04:59:59+00:00')),
        ('läsningen är daterad i framtiden', jsonb_build_object('kontrollerad_at', '2999-01-01T00:00:00+00:00'))) t(vad, andring)
    loop
      update zeus_arende set underlag = u_ok || variant.andring where id = c;
      if zeus_vaktarende_belagg_347(a) is not null then
        fel[3] := coalesce(fel[3] || '; ', '') || 'belägg trots: ' || variant.vad;
      end if;
    end loop;
    update zeus_arende set underlag = u_ok where id = c;
    -- En rapport till på ärendet med en annan sha.
    insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
    values (s2, nr, 'Carneteg', now(), false, a);
    if zeus_vaktarende_belagg_347(a) is not null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'belägg trots en rapport med annan sha';
    end if;
    update zeus_merge_rapport set arende_id = null where sha = s2;
    -- Rapporten hör inte till ärendet.
    update zeus_merge_rapport set arende_id = null where sha = s1;
    if zeus_vaktarende_belagg_347(a) is not null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'belägg utan mergevaktens rapport';
    end if;
    update zeus_merge_rapport set arende_id = a where sha = s1;
    -- En senare läsning som inte är verifierad (ett nytt öppet ärende hos Cockpit) går före den äldre lösta.
    update zeus_arende set uppdaterad_at = now() - interval '1 hour' where id = c;
    perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:' || nr,
      'rubrik', 'Merge #' || nr || ': självtest 347, senare', 'pr_nummer', nr, 'head_sha', h1,
      'underlag', u_ok || jsonb_build_object('merge_ci', 'rod', 'resultat_verifierat', false)));
    if zeus_vaktarende_belagg_347(a) is not null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'belägg trots en senare läsning som inte är verifierad';
    end if;
    -- En push utan PR.
    a2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:push:' || s2,
      'rubrik', 'Push till main utan PR: 3470', 'ansvarig', 'claude', 'head_sha', s2));
    update zeus_merge_rapport set arende_id = a2, pr_nummer = null where sha = s2;
    if zeus_vaktarende_belagg_347(a2) is not null then
      fel[3] := coalesce(fel[3] || '; ', '') || 'belägg för en push utan PR';
    end if;
    r := zeus_vaktarende_svep(1000);
    if (select count(*) from zeus_arende x where x.id in (a, a2) and x.status = 'oppen' and x.utfall is null) <> 2 then
      fel[3] := coalesce(fel[3] || '; ', '') || 'svepet stängde ett ärende utan belägg: ' || r::text;
    end if;
    raise exception '%', rulla;
  exception when others then if sqlerrm <> rulla then fel[3] := coalesce(fel[3], sqlerrm); end if;
  end;

  -- 4 och 5: ddl. Finns inte supabase_migrations (testdatabasen) skapas den i fallet och rullas tillbaka (som i 314).
  for i in 4 .. 5 loop
    begin
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      if to_regclass('supabase_migrations.schema_migrations') is null then
        create schema if not exists supabase_migrations;
        create table supabase_migrations.schema_migrations (version text primary key, statements text[], name text,
                                                            created_by text, idempotency_key text unique, rollback text[]);
      end if;
      a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'ddl_vakt', 'signatur', 'ddl:migration:' || mig,
        'rubrik', 'Migration ' || mig || ' kördes utan ägarens ja', 'ansvarig', 'claude', 'migration', mig,
        'underlag', jsonb_build_object('app', 'mgmt-api', 'session', 'postgres', 'marke', marke, 'pid', 1,
                                       'kommando', 'CREATE FUNCTION', 'objekt', jsonb_build_array('public.prov_347()'))));
      insert into zeus_ddl_logg (tid, roll, session_roll, app, kommando, objekt, utanfor_flodet, drift_marke, arende_id, pid)
      values (t_rad, 'postgres', 'postgres', 'mgmt-api', 'CREATE FUNCTION', array['public.prov_347()'], true, marke, a, 1),
             (t_rad, 'postgres', 'postgres', 'mgmt-api', 'CREATE FUNCTION', array['public.prov_347b()'], true, marke, a, 1);
      -- Ingen post i migrationshistoriken än.
      if zeus_vaktarende_belagg_347(a) is not null then
        fel[5] := coalesce(fel[5] || '; ', '') || 'belägg utan post i schema_migrations';
      end if;
      insert into supabase_migrations.schema_migrations (version, statements, name, idempotency_key)
      values (ver, array[rad || '-- prov 347'], mig || '_prov_347', 'zeus-drift-godkand-' || mig || '-' || run);
      b := zeus_vaktarende_belagg_347(a);
      if b is null then
        fel[i] := coalesce(fel[i] || '; ', '') || 'fixturen ger inget belägg';
      end if;
      if i = 4 then
        r := zeus_vaktarende_svep(1000);
        if b ->> 'slag' <> 'ddl_vakt' or b ->> 'run' <> run or b #>> '{post,name}' <> mig || '_prov_347' or b ->> 'ddl_rader' <> '2' then
          fel[4] := 'belägget är fel: ' || coalesce(b::text, 'null');
        elsif (select x.status from zeus_arende x where x.id = a) <> 'stangd' then
          fel[4] := 'ärendet stängdes inte: ' || r::text;
        elsif (select x.utfall from zeus_arende x where x.id = a) not like 'Stängt med belägg (347, utan modell): migration ' || mig
                || ' kördes av zeus-drift-godkand (run ' || run || ')%' || mig || '_prov_347 (version ' || ver || ', nyckel zeus-drift-godkand-'
                || mig || '-' || run || ')%' then
          fel[4] := 'utfallet saknar orsak och belägg: ' || (select x.utfall from zeus_arende x where x.id = a);
        elsif (select count(*) from agent_events e where e.event_type = 'vaktarende_stangt' and e.data ->> 'arende' = a::text
                 and e.data #>> '{belagg,post,idempotency_key}' = 'zeus-drift-godkand-' || mig || '-' || run) <> 1
              or (r #>> '{per_kalla,ddl_vakt}')::int < 1 then
          fel[4] := 'stängningen loggades inte med belägget: ' || r::text;
        elsif (select count(*) from zeus_vaktarende_stangda_vecka w where w.kalla = 'ddl_vakt' and w.signatur = 'ddl:migration:' || mig
                 and w.pr is null and not w.c_listad and not w.granskning_fynd and w.belagg ->> 'run' = run) <> 1 then
          fel[4] := 'veckovyn visar inte ddl-stängningen';
        end if;
      else
        -- Posten i olika felaktiga former.
        for variant in
          select * from (values
            ('annan run i nyckeln', jsonb_build_object('idempotency_key', 'zeus-drift-godkand-' || mig || '-1')),
            ('annan version', jsonb_build_object('version', '20010304050608')),
            ('annat nummer i namnet', jsonb_build_object('name', '996_prov_347')),
            ('markörraden inte först', jsonb_build_object('statements', jsonb_build_array('-- prov 347' || E'\n' || rad))),
            ('markörrad för en annan run', jsonb_build_object('statements', jsonb_build_array(replace(rad, run, '1')))),
            ('två satser', jsonb_build_object('statements', jsonb_build_array(rad, 'select 1;')))) t(vad, andring)
        loop
          update supabase_migrations.schema_migrations s
             set idempotency_key = coalesce(variant.andring ->> 'idempotency_key', s.idempotency_key),
                 version = coalesce(variant.andring ->> 'version', s.version),
                 name = coalesce(variant.andring ->> 'name', s.name),
                 statements = coalesce((select array_agg(e order by o) from jsonb_array_elements_text(variant.andring -> 'statements') with ordinality t(e, o)), s.statements)
           where s.idempotency_key = 'zeus-drift-godkand-' || mig || '-' || run or s.name in (mig || '_prov_347', '996_prov_347');
          if zeus_vaktarende_belagg_347(a) is not null then
            fel[5] := coalesce(fel[5] || '; ', '') || 'belägg trots: ' || variant.vad;
          end if;
          update supabase_migrations.schema_migrations s
             set idempotency_key = 'zeus-drift-godkand-' || mig || '-' || run, version = ver, name = mig || '_prov_347',
                 statements = array[rad || '-- prov 347']
           where s.idempotency_key in ('zeus-drift-godkand-' || mig || '-' || run, 'zeus-drift-godkand-' || mig || '-1')
              or s.name in (mig || '_prov_347', '996_prov_347');
        end loop;
        -- Två poster för numret.
        insert into supabase_migrations.schema_migrations (version, statements, name, idempotency_key)
        values ('19990101000347', array['select 1;'], mig || '_aldre_prov', null);
        if zeus_vaktarende_belagg_347(a) is not null then
          fel[5] := coalesce(fel[5] || '; ', '') || 'belägg trots två poster för numret';
        end if;
        update supabase_migrations.schema_migrations set name = '996_aldre_prov' where version = '19990101000347';
        if zeus_vaktarende_belagg_347(a) is null then
          fel[5] := coalesce(fel[5] || '; ', '') || 'fixturen ger inget belägg efter återställd post';
        end if;
        -- Raderna i loggen i olika felaktiga former (en av två rader).
        for variant in
          select * from (values
            ('en rad utan markör', jsonb_build_object('drift_marke', null)),
            ('en rad med markör för ett annat nummer', jsonb_build_object('drift_marke', replace(marke, mig || ' ', '996 '))),
            ('en rad med markören ensam (217:s form)', jsonb_build_object('drift_marke', mig || ' prov')),
            ('en rad från ett annat program', jsonb_build_object('app', 'supabase/dashboard-query-editor')),
            ('en rad från en annan session', jsonb_build_object('session_roll', 'supabase_admin')),
            ('en rad från en annan run', jsonb_build_object('drift_marke', replace(marke, run, '1'))),
            ('en rad från en annan transaktion', jsonb_build_object('tid', '2001-03-04T05:06:09+00:00'))) t(vad, andring)
        loop
          update zeus_ddl_logg l
             set drift_marke = case when variant.andring ? 'drift_marke' then variant.andring ->> 'drift_marke' else l.drift_marke end,
                 app = coalesce(variant.andring ->> 'app', l.app),
                 session_roll = coalesce(variant.andring ->> 'session_roll', l.session_roll),
                 tid = coalesce((variant.andring ->> 'tid')::timestamptz, l.tid)
           where l.arende_id = a and l.objekt = array['public.prov_347b()'];
          if zeus_vaktarende_belagg_347(a) is not null then
            fel[5] := coalesce(fel[5] || '; ', '') || 'belägg trots: ' || variant.vad;
          end if;
          update zeus_ddl_logg l set drift_marke = marke, app = 'mgmt-api', session_roll = 'postgres', tid = t_rad
           where l.arende_id = a;
        end loop;
        -- Ärendets eget underlag utan markör, och 314:s eget nej.
        update zeus_arende set underlag = underlag - 'marke' where id = a;
        if zeus_vaktarende_belagg_347(a) is not null then
          fel[5] := coalesce(fel[5] || '; ', '') || 'belägg trots underlag utan markör';
        end if;
        update zeus_arende set underlag = underlag || jsonb_build_object('marke', marke, 'kvitto_314', jsonb_build_object('ratt', 0, 'poster', 1))
         where id = a;
        if zeus_vaktarende_belagg_347(a) is not null then
          fel[5] := coalesce(fel[5] || '; ', '') || 'belägg trots 314:s eget nej (kvitto_314)';
        end if;
        update zeus_arende set underlag = underlag - 'kvitto_314' where id = a;
        -- Inga rader på ärendet.
        update zeus_ddl_logg set arende_id = null where arende_id = a;
        if zeus_vaktarende_belagg_347(a) is not null then
          fel[5] := coalesce(fel[5] || '; ', '') || 'belägg utan rader i zeus_ddl_logg';
        end if;
        -- En session utan markör (ddl:session:…).
        a2 := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'ddl_vakt', 'signatur', 'ddl:session:347:1',
          'rubrik', 'Schemaändring utanför driftflödet', 'ansvarig', 'claude',
          'underlag', jsonb_build_object('app', 'mgmt-api', 'session', 'postgres', 'marke', null, 'pid', 347)));
        insert into zeus_ddl_logg (tid, roll, session_roll, app, kommando, objekt, utanfor_flodet, drift_marke, arende_id, pid)
        values (t_rad, 'postgres', 'postgres', 'mgmt-api', 'CREATE TABLE', array['zeus_sim.prov_347'], true, null, a2, 347);
        if zeus_vaktarende_belagg_347(a2) is not null then
          fel[5] := coalesce(fel[5] || '; ', '') || 'belägg för en session utan markör';
        end if;
        r := zeus_vaktarende_svep(1000);
        if (select count(*) from zeus_arende x where x.id in (a, a2) and x.status = 'oppen' and x.utfall is null) <> 2 then
          fel[5] := coalesce(fel[5] || '; ', '') || 'svepet stängde ett ärende utan belägg: ' || r::text;
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[i] := coalesce(fel[i], sqlerrm); end if;
    end;
  end loop;

  -- 6, 7, 8 och 9 delar fixtur: tre mergeärenden med fullt belägg (PR nr, nr+1 och nr+2).
  for i in 6 .. 9 loop
    begin
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      for n in 0 .. 2 loop
        v := repeat(chr(100 + n), 36) || '3470';
        a := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', case when i = 6 and n = 2 then 'selftest_vakt' else 'merge_vakt' end,
          'signatur', 'merge:pr:' || (nr + n), 'rubrik', 'Merge utan leveranskvitto: PR #' || (nr + n), 'ansvarig', 'claude',
          'pr_nummer', nr + n, 'head_sha', v, 'underlag', jsonb_build_object('c_lista', false)));
        insert into zeus_merge_rapport (sha, pr_nummer, merged_by, kontrollerad_at, via_verkstallare, arende_id)
        values (v, nr + n, 'Carneteg', now(), false, a);
        c := zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'cockpit_arbetslage', 'signatur', 'pr:' || (nr + n),
          'rubrik', 'Merge #' || (nr + n) || ': självtest 347', 'pr_nummer', nr + n, 'head_sha', h1,
          'underlag', u_ok || jsonb_build_object('pr', nr + n, 'merge_sha', v,
            'merge_identity', (u_ok -> 'merge_identity') || jsonb_build_object('pr', nr + n, 'merge_sha', v))));
        perform zeus_arende_uppdatera(c, 'lost', 'Merge verifierad (självtest 347).');
        if zeus_vaktarende_belagg_347(a) is null and not (i = 6 and n = 2) then
          fel[i] := coalesce(fel[i] || '; ', '') || 'fixturen ger inget belägg';
        end if;
      end loop;
      select x.id into a from zeus_arende x where x.signatur = 'merge:pr:' || nr and x.status = 'oppen' and x.kalla = 'merge_vakt';
      select x.id into a2 from zeus_arende x where x.signatur = 'merge:pr:' || (nr + 1) and x.status = 'oppen' and x.kalla = 'merge_vakt';
      select x.id into a3 from zeus_arende x where x.signatur = 'merge:pr:' || (nr + 2) and x.status = 'oppen';
      if i = 6 then
        -- Hos ägaren.
        update zeus_arende set ansvarig = 'agaren' where id = a;
        r := zeus_vaktarende_svep(1000);
        if (select x.status from zeus_arende x where x.id = a) <> 'oppen' then
          fel[6] := coalesce(fel[6] || '; ', '') || 'ett ärende hos ägaren stängdes';
        end if;
        -- Pågående.
        update zeus_arende set ansvarig = 'claude', status = 'pagar' where id = a;
        r := zeus_vaktarende_svep(1000);
        if (select x.status from zeus_arende x where x.id = a) <> 'pagar' then
          fel[6] := coalesce(fel[6] || '; ', '') || 'ett pågående ärende stängdes';
        end if;
        -- En pågående utredning.
        update zeus_arende set status = 'oppen' where id = a;
        insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek)
        values (a, 1, 'pagar', 'selftest', 'selftest-347', 1);
        r := zeus_vaktarende_svep(1000);
        if (select x.status from zeus_arende x where x.id = a) <> 'oppen' or (r ->> 'hoppade')::int < 1 then
          fel[6] := coalesce(fel[6] || '; ', '') || 'ett ärende med en pågående utredning stängdes: ' || r::text;
        end if;
        -- En annan källa med samma form (a3) står kvar; det andra mergeärendet (a2) är stängt av sveparna ovan.
        if (select x.status from zeus_arende x where x.id = a3) <> 'oppen' then
          fel[6] := coalesce(fel[6] || '; ', '') || 'ett ärende från en annan källa stängdes';
        end if;
        if (select x.status from zeus_arende x where x.id = a2) <> 'stangd' then
          fel[6] := coalesce(fel[6] || '; ', '') || 'kontrollärendet med belägg stängdes inte';
        end if;
        -- Utredningen avslutad: nästa svep tar ärendet.
        update zeus_utredning set status = 'avbruten', avslutad_at = now() where arende_id = a;
        r := zeus_vaktarende_svep(1000);
        if (select x.status from zeus_arende x where x.id = a) <> 'stangd' then
          fel[6] := coalesce(fel[6] || '; ', '') || 'ärendet stängdes inte när utredningen var avslutad: ' || r::text;
        end if;
      elsif i = 7 then
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        r := zeus_vaktarende_svep(1000);
        if r is distinct from '{"nodstopp": true}'::jsonb
           or (select count(*) from zeus_arende x where x.id in (a, a2, a3) and x.status = 'oppen') <> 3 then
          fel[7] := 'nödstoppet stoppade inte svepet: ' || r::text;
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
        perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
        begin
          r := zeus_vaktarende_svep(1000);
          fel[7] := coalesce(fel[7] || '; ', '') || 'en inloggad användare fick köra svepet';
        exception when others then
          if sqlerrm not like 'zeus_spärr: bara Zeus kör vaktärendesvepet%' then
            fel[7] := coalesce(fel[7] || '; ', '') || 'oväntat fel: ' || sqlerrm;
          end if;
        end;
        perform set_config('request.jwt.claims', '', true);
        if (select count(*) from zeus_arende x where x.id in (a, a2, a3) and x.status = 'oppen') <> 3 then
          fel[7] := coalesce(fel[7] || '; ', '') || 'ett ärende stängdes fast svepet nekades';
        end if;
      elsif i = 8 then
        r := zeus_vaktarende_svep(0);
        if (r ->> 'stangda')::int <> 0 or r -> 'tak_natt' <> 'true'::jsonb then
          fel[8] := 'taket 0 stängde något: ' || r::text;
        end if;
        r := zeus_vaktarende_svep(1);
        if (r ->> 'stangda')::int <> 1 or r -> 'tak_natt' <> 'true'::jsonb then
          fel[8] := coalesce(fel[8] || '; ', '') || 'taket 1 gav: ' || r::text;
        end if;
        r := zeus_vaktarende_svep(1000);
        if (select count(*) from zeus_arende x where x.id in (a, a2, a3) and x.status = 'stangd') <> 3 or r -> 'tak_natt' <> 'false'::jsonb then
          fel[8] := coalesce(fel[8] || '; ', '') || 'alla tre stängdes inte utan tak: ' || r::text;
        end if;
        n2 := (select count(*) from agent_events e where e.event_type = 'vaktarende_stangt');
        r := zeus_vaktarende_svep(1000);
        if (r ->> 'stangda')::int <> 0 or (select count(*) from agent_events e where e.event_type = 'vaktarende_stangt') <> n2
           or (r ->> 'fel')::int <> 0 then
          fel[8] := coalesce(fel[8] || '; ', '') || 'ett andra svep stängde något: ' || r::text;
        end if;
      else
        n := (select count(*) from zeus_agarbeslut);
        n2 := (select count(*) from agent_tasks);
        v := (select md5(string_agg(x.id::text || coalesce(x.kontrollerad_at::text, '') || coalesce(x.arende_id::text, ''), ',' order by x.id))
                from zeus_merge_rapport x);
        r := zeus_vaktarende_svep(1000);
        if (select count(*) from zeus_agarbeslut) <> n then
          fel[9] := 'svepet skapade en ägarfråga';
        elsif (select count(*) from agent_tasks) <> n2 then
          fel[9] := 'svepet skapade ett uppdrag';
        elsif (select md5(string_agg(x.id::text || coalesce(x.kontrollerad_at::text, '') || coalesce(x.arende_id::text, ''), ',' order by x.id))
                 from zeus_merge_rapport x) is distinct from v then
          fel[9] := 'svepet ändrade mergevaktens rapporter';
        elsif (select count(*) from zeus_arende x where x.id in (a, a2, a3) and x.status = 'stangd' and x.stangd_at is not null
                 and x.nasta_atgard = 'Ingen åtgärd: stängt med belägg av vaktärendesvepet (347).') <> 3 then
          fel[9] := 'de tre ärendena stängdes inte: ' || r::text;
        elsif exists (select 1 from agent_events e where e.event_type = 'vaktarende_fel' and e.data ->> 'arende' in (a::text, a2::text, a3::text)) then
          fel[9] := 'svepet loggade ett fel';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[i] := coalesce(fel[i], sqlerrm); end if;
    end;
  end loop;

  for i in 1 .. 9 loop
    test := namn[i]; ok := fel[i] is null; detalj := coalesce(fel[i], 'ok');
    return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_vaktarenden_347() from public, anon, authenticated, service_role;

-- ================================================================ efterkontroll
do $efter347$
declare
  v text;
begin
  foreach v in array array['public.zeus_vaktarende_belagg_347(uuid)', 'public.zeus_vaktarende_svep(integer)',
                           'public.zeus_selftest_vaktarenden_347()'] loop
    if to_regprocedure(v) is null then
      raise exception '347: % saknas efter installationen', v;
    end if;
    if has_function_privilege('anon', v, 'execute') or has_function_privilege('authenticated', v, 'execute')
       or has_function_privilege('service_role', v, 'execute') or has_function_privilege('public', v, 'execute') then
      raise exception '347: % kan köras av en API-roll', v;
    end if;
  end loop;
  if to_regclass('public.zeus_vaktarende_stangda_vecka') is null then
    raise exception '347: veckovyn saknas efter installationen';
  end if;
  if has_table_privilege('anon', 'public.zeus_vaktarende_stangda_vecka', 'select')
     or has_table_privilege('authenticated', 'public.zeus_vaktarende_stangda_vecka', 'select')
     or has_table_privilege('public', 'public.zeus_vaktarende_stangda_vecka', 'select')
     or not has_table_privilege('service_role', 'public.zeus_vaktarende_stangda_vecka', 'select') then
    raise exception '347: veckovyn har fel rättigheter';
  end if;
end $efter347$;
