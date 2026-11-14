-- 314: DDL-vakten godtar en körning från zeus-drift-godkand (Tobias 2026-11-14: "Stäng historiska + rätta vakten").
--
-- 253:s DDL-vakt (zeus_ddl_vakt, händelsetriggern zeus_ddl_vakt) godtar en schemaändring bara när markören
-- zeus.drift_ja namnger en migration med ägarens ja på en fråga drift_migration i beslutskön (svar ja, status ja,
-- senaste 24 timmarna). Sedan 2026-11-07 går drift i stället via .github/workflows/zeus-drift-godkand.yml med Tobias ja
-- per migration i supabase/migrations/DRIFT_JA.json, och flödet skriver ingen fråga i beslutskön. Varje godkänd
-- körning blev därför ett incidentärende "Migration NNN kördes utan ägarens ja" (269, 282, 304–309 och 312; de
-- historiska är stängda i drift). Den här migrationen rättar vakten.
--
-- Vad flödet lämnar i databasen (scripts/zeus_drift_godkand.py, apply via POST /v1/projects/{ref}/database/migrations):
--   a. körtexten börjar med markörraden
--      select set_config('zeus.drift_ja', 'NNN Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run <id>', true);
--      och sedan filen; sessionen är postgres och programmet mgmt-api;
--   b. Management API skriver i samma transaktion en post i supabase_migrations.schema_migrations: version
--      to_char(current_timestamp, 'YYYYMMDDHH24MISS') (transaktionens start), name NNN_<namn>, statements = {körtexten},
--      idempotency_key zeus-drift-godkand-NNN-<run-id> (flödets huvud Idempotency-Key).
-- Markören (a) går att skriva av vem som helst med SQL-åtkomst, också SQL-editorn och Claudes apply_migration.
-- Posten (b) är det som skiljer flödet: den skrivs i samma transaktion som ändringen, med flödets nyckel för just den
-- körningen, och den blir kvar i migrationshistoriken (list_migrations) där den kan jämföras med körningen i GitHub.
--
-- 1. zeus_ddl_drift_kvitto_314() (ny, security definer, ingen API-roll) och kontrolltriggern zeus_ddl_drift_kvitto_314
--    på zeus_ddl_logg (constraint trigger, after insert, deferrable initially deferred): vid commit prövas en rad som
--    vakten lämnat utan ärende. Raden räknas till flödet (utanfor_flodet false) bara om markören har exakt flödets form,
--    programmet är mgmt-api, sessionen postgres, och supabase_migrations.schema_migrations har exakt en post för
--    numret (namn NNN_ eller nyckel zeus-drift-godkand-NNN-) och den posten har nyckeln
--    zeus-drift-godkand-NNN-<run-id ur markören>, versionen från den här transaktionens start, namnet NNN_<namn>,
--    en sats, och satsen börjar med markörraden, och posten är skriven av den här transaktionen (radens xmin är
--    transaktionens XID eller en av dess deltransaktioner, zeus_ddl_egen_rad_314; en post som en annan transaktion
--    committat under samma sekund räknas inte, Codex på #814). Annars öppnas samma incidentärende som 253 öppnar
--    (ddl:migration:NNN), med orsaken. Kontrollen faller stängt (Codex på #814): ett fel i prövningen ger ärendet, och
--    kan ärendet inte öppnas kastas felet, så att transaktionen avbryts och ändringen aldrig committas utan vare sig
--    godkänt kvitto eller ärende.
-- 2. zeus_ddl_vakt() (253) ersätts med samma text och ett tillägg märkt 314: en rad utan ägarens ja med flödets
--    markör (exakt form), mgmt-api och postgres får inget ärende direkt, utan prövas vid commit av kontrolltriggern.
--    Finns inte kontrolltriggern, eller är den avstängd eller inte uppskjuten, öppnas ärendet direkt som i 253.
--    Ägarens ja på drift_migration (253) gäller som förut. Ett fel i vakten (till exempel i loggningen) avbryter
--    transaktionen när den bär driftflödets markör (Codex på #814); utan markör är det en varning som i 253. Samma signatur, ägare, rättigheter, security definer och
--    search_path. Den installerade källan kontrolleras före ersättningen (md5 av prosrc): bara 253:s version eller
--    exakt 314:s godtas; annars ändras ingenting.
-- 3. Självtest zeus_selftest_larmvakt_314 (15 delar), rullas tillbaka. Mutationsprov: tests/db/larmvakt_314.sql.
--
-- Förfalskning: med full SQL-åtkomst som postgres går allt att efterlikna (också att stänga av händelsetriggern, som
-- förut). Det billiga sättet, markören ensam från SQL-editorn eller apply_migration/execute_sql, räcker inte: det krävs
-- en post i supabase_migrations.schema_migrations skriven av samma transaktion med flödets nyckel för numret och
-- run-id:t, och
-- den syns sedan i migrationshistoriken. Det kan inte bli av misstag, och en efterhandskontroll mot GitHub (finns
-- run-id:t som en körning av zeus-drift-godkand för numret?) avslöjar en förfalskning.
--
-- Mergevakten ändras inte: ägarens ja på en merge finns i dag inte i någon data som vakten kan lita på (se
-- driftordningen i STATUS.json). Inga rader ändras och inga ärenden stängs här.
-- Kräver 217 och 253. Återställning: supabase/rollback/314_larmvakt_driftflode.sql.

do $ordning314$
begin
  if to_regprocedure('zeus_ddl_vakt()') is null or to_regprocedure('zeus_arende_oppna(jsonb)') is null
     or to_regclass('zeus_ddl_logg') is null
     or not exists (select 1 from pg_attribute where attrelid = 'zeus_ddl_logg'::regclass and attname = 'arende_id' and not attisdropped)
     or not exists (select 1 from pg_attribute where attrelid = 'zeus_ddl_logg'::regclass and attname = 'agarens_ja' and not attisdropped)
     or not exists (select 1 from pg_event_trigger where evtname = 'zeus_ddl_vakt' and evtfoid = 'zeus_ddl_vakt()'::regprocedure) then
    raise exception '314 kräver 217 och 253 (zeus_ddl_vakt, zeus_ddl_logg med arende_id och agarens_ja, zeus_arende_oppna). Ingenting ändrat.';
  end if;
end $ordning314$;

-- Qodo på #814: den installerade källan kontrolleras före allt som skapas eller ersätts. Vakten ska vara 253:s eller
-- exakt 314:s, och finns 314:s funktioner (också självtestet) eller kontrolltrigger redan ska de vara exakt 314:s.
-- Annars stannar migrationen här, innan något har ändrats (också med psql -f utan -1, där varje sats committas för sig).
do $kalla314$
declare
  v text;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure;
  if v not in ('5799e0980585bc952648b25442762f36', '909cff8e867a0ec8a318a84631e88409') then
    raise exception '314: zeus_ddl_vakt har en okänd källtext (md5 %) före ändringen. Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_ddl_egen_rad_314(xid)');
  if v is distinct from 'c0ded0ec700b64234575ad59b62e3b33' and to_regprocedure('zeus_ddl_egen_rad_314(xid)') is not null then
    raise exception '314: zeus_ddl_egen_rad_314 har en okänd källtext (md5 %) före ändringen. Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_ddl_drift_kvitto_314()');
  if v is distinct from '1649c4070ce3c2ee2d77ef19e1117405' and to_regprocedure('zeus_ddl_drift_kvitto_314()') is not null then
    raise exception '314: zeus_ddl_drift_kvitto_314 har en okänd källtext (md5 %) före ändringen. Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_larmvakt_314()');
  if v is distinct from '0354ad92912141407bf233827505583d' and to_regprocedure('zeus_selftest_larmvakt_314()') is not null then
    raise exception '314: zeus_selftest_larmvakt_314 har en okänd källtext (md5 %) före ändringen. Ingenting ändrat.', v;
  end if;
  if exists (select 1 from pg_trigger where tgrelid = 'zeus_ddl_logg'::regclass and tgname = 'zeus_ddl_drift_kvitto_314')
     and not exists (select 1 from pg_trigger t
                      where t.tgrelid = 'zeus_ddl_logg'::regclass and t.tgname = 'zeus_ddl_drift_kvitto_314'
                        and t.tgfoid = to_regprocedure('zeus_ddl_drift_kvitto_314()') and t.tgenabled = 'O'
                        and t.tgdeferrable and t.tginitdeferred and t.tgconstraint <> 0 and t.tgtype = 5
                        and position(' WHEN ((new.utanfor_flodet AND (new.arende_id IS NULL) AND (new.drift_marke IS NOT NULL))) '
                                     in pg_get_triggerdef(t.oid)) > 0) then
    raise exception '314: triggern zeus_ddl_drift_kvitto_314 finns men har en annan definition före ändringen. Ingenting ändrat.';
  end if;
end $kalla314$;

-- ================================================================ 1. kontrollen vid commit
-- 314 (Codex på #814, P1): posten ska vara skriven av den här transaktionen, inte bara under samma sekund. En
-- uppskjuten kontroll under READ COMMITTED ser poster som andra transaktioner redan har committat. Sant när radens
-- xmin är transaktionens XID (pg_current_xact_id_if_assigned, som inte tilldelar någon ny), eller en av dess
-- deltransaktioner: en synlig rad vars xmin fortfarande pågår kan bara vara den egna transaktionens, eftersom rader
-- från andra pågående transaktioner inte syns. Management API skriver posten utan deltransaktion; självtestet skriver
-- den i en deltransaktion. En deltransaktions XID är större än transaktionens; xid (32 bitar) görs till xid8 med
-- transaktionens epok, närmast transaktionens XID.
create or replace function zeus_ddl_egen_rad_314(p_xmin xid)
returns boolean language plpgsql stable set search_path = pg_catalog, pg_temp as $$
declare
  v_top bigint := pg_current_xact_id_if_assigned()::text::bigint;
  v_x bigint := p_xmin::text::bigint;
  v_full bigint;
begin
  if v_top is null or v_x is null then
    return false;
  end if;
  if v_x = v_top % 4294967296 then
    return true;
  end if;
  v_full := (v_top / 4294967296) * 4294967296 + v_x;
  if v_full < v_top - 2147483648 then
    v_full := v_full + 4294967296;
  elsif v_full > v_top + 2147483648 then
    v_full := v_full - 4294967296;
  end if;
  if v_full <= v_top then
    return false;
  end if;
  begin
    return pg_xact_status(v_full::text::xid8) = 'in progress';
  exception when others then
    return false;
  end;
end $$;
revoke all on function zeus_ddl_egen_rad_314(xid) from public, anon, authenticated, service_role;

create or replace function zeus_ddl_drift_kvitto_314()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_marke text := new.drift_marke;
  v_nr text;
  v_run text;
  v_rad text;
  v_ratt int := 0;
  v_antal int := 0;
  v_arende uuid;
  v_fel text;
begin
  -- 314 (Codex på #814, P2): kontrollen faller stängt. Ett fel i prövningen räknas som "inget kvitto" och ger
  -- ärendet; kan ärendet inte öppnas kastas felet vidare, så att transaktionen (och ändringen) inte committas.
  begin
    v_nr := substring(v_marke from '^([0-9]{3}) Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run [0-9]{1,20}$');
    v_run := substring(v_marke from '^[0-9]{3} Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run ([0-9]{1,20})$');
    if v_nr is not null and v_run is not null and new.app = 'mgmt-api' and new.session_roll = 'postgres'
       and to_regclass('supabase_migrations.schema_migrations') is not null then
      -- Markörraden som flödet skriver först i körtexten (scripts/zeus_drift_godkand.py, MARKORRAD).
      v_rad := format('select set_config(''zeus.drift_ja'', %L, true);', v_marke) || E'\n';
      select count(*) filter (where s.idempotency_key = 'zeus-drift-godkand-' || v_nr || '-' || v_run
                                and s.version = to_char(now(), 'YYYYMMDDHH24MISS')
                                and zeus_ddl_egen_rad_314(s.xmin)
                                and s.name ~ ('^' || v_nr || '_[a-z0-9_]+$')
                                and array_length(s.statements, 1) = 1
                                and left(s.statements[1], length(v_rad)) = v_rad),
             count(*)
        into v_ratt, v_antal
        from supabase_migrations.schema_migrations s
       where s.name like v_nr || '\_%' or s.idempotency_key like 'zeus-drift-godkand-' || v_nr || '-%';
    end if;
  exception when others then
    v_fel := sqlstate;
    v_ratt := 0;
  end;
  if v_fel is null and v_ratt = 1 and v_antal = 1 then
    update zeus_ddl_logg set utanfor_flodet = false where id = new.id;
    return null;
  end if;
  begin
      v_arende := zeus_arende_oppna(jsonb_build_object(
        'klass', 'incident', 'kalla', 'ddl_vakt',
        'signatur', coalesce('ddl:migration:' || substring(coalesce(v_marke, '') from '^([0-9]{3})(?: |$)'),
                             'ddl:session:' || new.pid || ':'
                             || coalesce((select extract(epoch from a.backend_start)::bigint::text from pg_stat_activity a
                                           where a.pid = new.pid), '0')),
        'rubrik', coalesce('Migration ' || v_nr || ' kördes utan driftflödets kvitto', 'Schemaändring utanför driftflödet'),
        'beskrivning', 'Databasen ändrades (' || new.kommando
            || coalesce(' ' || left(array_to_string(new.objekt, ', '), 200), '') || ') av ' || new.session_roll
            || ' från ' || coalesce(nullif(new.app, ''), 'okänt program')
            || ' med driftflödets markör, men supabase_migrations.schema_migrations har ingen ensam post för numret '
            || 'från samma transaktion med flödets nyckel (zeus-drift-godkand-NNN-<run>) och markörraden först '
            || '(314; ' || v_ratt || ' rätt av ' || v_antal || ' poster' || coalesce(', fel i prövningen ' || v_fel, '')
            || '). Alla ändringar i sessionen står i zeus_ddl_logg.',
        'ansvarig', 'claude', 'migration', v_nr,
        'nasta_atgard', 'Jämför ändringen med migrationerna på main och körningen av zeus-drift-godkand; föreslå '
                        || 'återställning om den saknar underlag. Ägaren frågas bara om ändringen kräver ett nytt mandat.',
        'underlag', jsonb_build_object('app', new.app, 'session', new.session_roll, 'marke', v_marke, 'pid', new.pid,
                                       'kommando', new.kommando, 'objekt', to_jsonb(new.objekt), 'logg', new.id,
                                       'kvitto_314', jsonb_build_object('ratt', v_ratt, 'poster', v_antal, 'fel', v_fel))));
      if v_arende is null then
        raise exception 'inget ärende';
      end if;
      update zeus_ddl_logg set arende_id = v_arende where id = new.id;
  exception when others then
    raise exception '314: kontrollen kunde inte öppna ärendet för en schemaändring utan driftflödets kvitto (% %); ändringen committas inte',
      sqlstate, left(sqlerrm, 200);
  end;
  return null;
end $$;
revoke all on function zeus_ddl_drift_kvitto_314() from public, anon, authenticated, service_role;

do $trigger314$
begin
  if exists (select 1 from pg_trigger where tgrelid = 'zeus_ddl_logg'::regclass and tgname = 'zeus_ddl_drift_kvitto_314') then
    if not exists (select 1 from pg_trigger t
                    where t.tgrelid = 'zeus_ddl_logg'::regclass and t.tgname = 'zeus_ddl_drift_kvitto_314'
                      and t.tgfoid = 'zeus_ddl_drift_kvitto_314()'::regprocedure and t.tgenabled = 'O'
                      and t.tgdeferrable and t.tginitdeferred and t.tgconstraint <> 0
                      and t.tgtype = 5
                      and position(' WHEN ((new.utanfor_flodet AND (new.arende_id IS NULL) AND (new.drift_marke IS NOT NULL))) '
                                   in pg_get_triggerdef(t.oid)) > 0) then
      raise exception '314: triggern zeus_ddl_drift_kvitto_314 finns men har en annan definition (%). Ingenting ändrat.',
        (select pg_get_triggerdef(oid) from pg_trigger where tgrelid = 'zeus_ddl_logg'::regclass and tgname = 'zeus_ddl_drift_kvitto_314');
    end if;
    raise notice '314: kontrolltriggern zeus_ddl_drift_kvitto_314 finns redan. Ingen ändring.';
    return;
  end if;
  create constraint trigger zeus_ddl_drift_kvitto_314 after insert on zeus_ddl_logg
    deferrable initially deferred for each row
    when (new.utanfor_flodet and new.arende_id is null and new.drift_marke is not null)
    execute function zeus_ddl_drift_kvitto_314();
end $trigger314$;

-- ================================================================ 2. vakten
do $vakt314$
declare
  v text;
  v_ny text := $ny314$create or replace function zeus_ddl_vakt()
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
  v_flode boolean;  -- 314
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
    -- 314 (Tobias 2026-11-14: "Stäng historiska + rätta vakten"): en körning från zeus-drift-godkand (markörens exakta
    -- form, programmet mgmt-api och sessionen postgres) får inget ärende här. Raden står utanför flödet tills
    -- kontrolltriggern zeus_ddl_drift_kvitto_314 vid commit har hittat flödets post i
    -- supabase_migrations.schema_migrations; saknas posten öppnar den ärendet. Är kontrolltriggern inte på öppnas
    -- ärendet här, som i 253.
    v_flode := coalesce(v_utanfor and v_app = 'mgmt-api' and v_session = 'postgres'
               and v_marke ~ '^[0-9]{3} Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run [0-9]{1,20}$'
               and exists (select 1 from pg_trigger t
                            where t.tgrelid = to_regclass('public.zeus_ddl_logg') and t.tgname = 'zeus_ddl_drift_kvitto_314'
                              and t.tgfoid = to_regprocedure('public.zeus_ddl_drift_kvitto_314()')
                              and t.tgenabled in ('O', 'A') and t.tgdeferrable and t.tginitdeferred), false);
    if v_utanfor and not v_flode then  -- 314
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
    -- 314 (Codex på #814): bär transaktionen driftflödets markör avbryts den, så att ingen schemaändring från flödet
    -- committas utan loggrad och kontroll. Utan markören gäller 253:s beteende (en varning, ändringen går igenom).
    if coalesce(current_setting('zeus.drift_ja', true), '') ~ '^[0-9]{3} Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run [0-9]{1,20}$' then
      raise;
    end if;
    begin
      raise warning 'zeus_ddl_vakt: larmet kunde inte skrivas (%)', sqlstate;
    exception when others then
      null;
    end;
  end;
end $$;
$ny314$;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure;
  if v = '909cff8e867a0ec8a318a84631e88409' then
    raise notice '314: zeus_ddl_vakt har redan 314:s tillägg (md5 %). Ingen ändring.', v;
    return;
  end if;
  if v <> '5799e0980585bc952648b25442762f36' then
    raise exception '314: zeus_ddl_vakt har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_ny;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure;
  if v <> '909cff8e867a0ec8a318a84631e88409' then
    raise exception '314: den nya zeus_ddl_vakt fick en oväntad källtext (md5 %)', v;
  end if;
end $vakt314$;
revoke all on function zeus_ddl_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 3. självtest
-- Kör: select * from zeus_selftest_larmvakt_314();  Allt rullas tillbaka (varje fall i en egen deltransaktion).
-- Varje fall gör en riktig schemaändring (create table) med en markör och ett program, skriver flödets post i
-- supabase_migrations.schema_migrations efter ändringen (som Management API) och kör sedan kontrolltriggern med
-- set constraints ... immediate. Finns inte supabase_migrations (testdatabasen) skapas den i fallet och rullas tillbaka.
create or replace function zeus_selftest_larmvakt_314()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  namn text[] := array[
    '1. vakten (314), kontrolltriggern (uppskjuten, efter insert) och händelsetriggern är installerade',
    '2. driftflödets körning med flödets post i samma transaktion räknas till flödet, inget ärende',
    '3. flödets markör utan post i supabase_migrations ger ärendet ddl:migration:NNN vid commit',
    '4. en post med en annan körnings nyckel (run-id) ger ärendet',
    '5. en post från en annan transaktion (annan version) ger ärendet',
    '6. en tidigare post för samma nummer (omkörning) ger ärendet',
    '7. en post där markörraden inte står först ger ärendet',
    '8. flödets markör från ett annat program (SQL-editorn) ger ärendet direkt, också med flödets post',
    '9. utan aktiv kontrolltrigger ger flödets markör ärendet direkt (som i 253)',
    '10. en markör som inte har flödets exakta form ger ärendet direkt',
    '11. en ändring utan markör ger ärendet direkt (ddl:session)',
    '12. kan kontrollen inte öppna ärendet avbryts transaktionen (ändringen committas inte)',
    '13. en trasig loggning i vakten avbryter transaktionen med driftflödets markör, men inte utan markör (253)',
    '14. 253:s prov (zeus_selftest_larm_217, ägarens ja på drift_migration) är grönt',
    '15. vakten, kontrollen och självtestet kan inte anropas av API-rollerna'];
  fel text[] := array_fill('ej körd'::text, array[15]);
  c record;
  r record;
  v_run text := '3140314';
  v_marke text;
  v_ver text;
  v_id bigint;
  v_fore_utanfor boolean;
  v_fore_arende uuid;
  v_utanfor boolean;
  v_arende uuid;
  v_sig text;
  v_text text;
  k int;
begin
  -- 1.
  fel[1] := (select case
    when not exists (select 1 from pg_event_trigger where evtname = 'zeus_ddl_vakt' and evtevent = 'ddl_command_end'
                       and evtenabled <> 'D' and evtfoid = 'zeus_ddl_vakt()'::regprocedure) then 'händelsetriggern zeus_ddl_vakt saknas eller är av'
    when position('-- 314 (Tobias 2026-11-14' in (select prosrc from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure)) = 0 then 'zeus_ddl_vakt saknar 314:s tillägg'
    when not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_ddl_logg'::regclass and t.tgname = 'zeus_ddl_drift_kvitto_314'
                       and t.tgfoid = 'zeus_ddl_drift_kvitto_314()'::regprocedure and t.tgenabled = 'O'
                       and t.tgdeferrable and t.tginitdeferred and t.tgconstraint <> 0 and t.tgtype = 5) then 'kontrolltriggern saknas, är av eller är inte uppskjuten'
    else null end);
  -- 2–11.
  for c in select * from (values
      (2, '901', 'mgmt-api', 'flode', true, true, true, true, false, false, 'godtas'),
      (3, '902', 'mgmt-api', 'flode', false, true, true, true, false, false, 'commit'),
      (4, '903', 'mgmt-api', 'flode', true, false, true, true, false, false, 'commit'),
      (5, '904', 'mgmt-api', 'flode', true, true, false, true, false, false, 'commit'),
      (6, '905', 'mgmt-api', 'flode', true, true, true, true, true, false, 'commit'),
      (7, '906', 'mgmt-api', 'flode', true, true, true, false, false, false, 'commit'),
      (8, '907', 'supabase/dashboard-query-editor', 'flode', true, true, true, true, false, false, 'direkt'),
      (9, '908', 'mgmt-api', 'flode', true, true, true, true, false, true, 'direkt'),
      (10, '909', 'mgmt-api', 'fel', true, true, true, true, false, false, 'direkt'),
      (11, '910', 'mgmt-api', 'ingen', false, true, true, true, false, false, 'direkt')
    ) as x(fall, nr, app, markor, kvitto, nyckel_ok, version_ok, forst, aldre, trigger_av, vantat)
  loop
    begin
      -- Väntande kontroller från anroparens transaktion (t.ex. torrkörningen) körs först, i den här deltransaktionen.
      set constraints zeus_ddl_drift_kvitto_314 immediate;
      set constraints zeus_ddl_drift_kvitto_314 deferred;
      if to_regclass('supabase_migrations.schema_migrations') is null then
        create schema supabase_migrations;
        create table supabase_migrations.schema_migrations (version text primary key, statements text[], name text,
                                                            created_by text, idempotency_key text unique, rollback text[]);
      end if;
      if c.trigger_av then
        begin
          alter table zeus_ddl_logg disable trigger zeus_ddl_drift_kvitto_314;
        exception when sqlstate '55006' then
          -- Anroparens transaktion har väntande kontroller (torrkörningen): triggern kan inte stängas av, så den döps
          -- om i stället (vakten letar efter namnet). Villkorets namn i pg_constraint står kvar.
          alter trigger zeus_ddl_drift_kvitto_314 on zeus_ddl_logg rename to zeus_ddl_drift_kvitto_314_prov;
        end;
      end if;
      v_marke := case c.markor
        when 'flode' then c.nr || ' Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run ' || v_run
        when 'fel' then c.nr || ' Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run ' || v_run || ' (prov)'
        end;
      perform set_config('zeus.drift_ja', coalesce(v_marke, ''), true);
      perform set_config('application_name', c.app, true);
      create table zeus_selftest_314_prov (a int);
      select l.id, l.utanfor_flodet, l.arende_id into v_id, v_fore_utanfor, v_fore_arende
        from zeus_ddl_logg l
       where l.pid = pg_backend_pid() and l.objekt @> array['public.zeus_selftest_314_prov']
       order by l.id desc limit 1;
      -- Posten efter ändringen, som Management API skriver den i samma transaktion.
      v_ver := to_char(now(), 'YYYYMMDDHH24MISS');
      if c.kvitto then
        update supabase_migrations.schema_migrations set version = version || '-st314' where version = v_ver;
        if c.aldre then
          insert into supabase_migrations.schema_migrations (version, statements, name, idempotency_key)
          values ('19990101000000', array['select 1;'], c.nr || '_aldre_prov', 'zeus-drift-godkand-' || c.nr || '-1');
        end if;
        v_text := format('select set_config(''zeus.drift_ja'', %L, true);', v_marke) || E'\n';
        insert into supabase_migrations.schema_migrations (version, statements, name, idempotency_key)
        values (case when c.version_ok then v_ver else '19990101000001' end,
                array[case when c.forst then v_text || '-- prov 314' else '-- prov 314' || E'\n' || v_text end],
                c.nr || '_prov_314',
                'zeus-drift-godkand-' || c.nr || '-' || case when c.nyckel_ok then v_run else '3140315' end);
      end if;
      set constraints zeus_ddl_drift_kvitto_314 immediate;
      select l.utanfor_flodet, l.arende_id into v_utanfor, v_arende from zeus_ddl_logg l where l.id = v_id;
      select a.signatur into v_sig from zeus_arende a where a.id = v_arende;
      fel[c.fall] := case
        when v_id is null then 'ingen rad i zeus_ddl_logg'
        when c.vantat = 'godtas' then
          case when v_fore_arende is not null or v_fore_utanfor is not true then 'raden fick ett ärende eller räknades till flödet före commit'
               when v_utanfor or v_arende is not null then 'raden räknades inte till flödet (utanfor ' || v_utanfor || ', ärende ' || coalesce(v_sig, '-') || ')'
               else null end
        when c.vantat = 'commit' then
          case when v_fore_arende is not null then 'ärendet öppnades före kontrollen'
               when v_utanfor is not true or v_arende is null then 'inget ärende vid commit (utanfor ' || v_utanfor || ')'
               when v_sig is distinct from 'ddl:migration:' || c.nr then 'fel signatur ' || coalesce(v_sig, '-')
               else null end
        else
          case when v_fore_arende is null or v_fore_utanfor is not true then 'inget ärende direkt (utanfor ' || v_fore_utanfor || ')'
               when v_utanfor is not true or v_arende is distinct from v_fore_arende then 'raden ändrades av kontrollen'
               when c.markor <> 'ingen' and v_sig is distinct from 'ddl:migration:' || c.nr then 'fel signatur ' || coalesce(v_sig, '-')
               when c.markor = 'ingen' and v_sig not like 'ddl:session:%' then 'fel signatur ' || coalesce(v_sig, '-')
               else null end
        end;
      set constraints zeus_ddl_drift_kvitto_314 deferred;
      raise exception using errcode = 'ZZ314', message = 'prov 314 rullas tillbaka';
    exception
      when sqlstate 'ZZ314' then null;
      when others then fel[c.fall] := 'fel: ' || sqlstate || ' ' || left(sqlerrm, 200);
    end;
  end loop;
  -- 12. zeus_arende_oppna kastar fel (ersatt i deltransaktionen): kontrollen ska kasta, inte svälja.
  begin
    set constraints zeus_ddl_drift_kvitto_314 immediate;
    set constraints zeus_ddl_drift_kvitto_314 deferred;
    perform set_config('zeus.drift_ja', '', true);
    execute replace(pg_get_functiondef('zeus_arende_oppna(jsonb)'::regprocedure), 'begin
  insert into zeus_arende', 'begin
  raise exception ''prov 314: ärendet går inte att öppna'';
  insert into zeus_arende');
    if position('prov 314: ärendet går inte att öppna' in pg_get_functiondef('zeus_arende_oppna(jsonb)'::regprocedure)) = 0 then
      fel[12] := 'zeus_arende_oppna kunde inte ersättas i provet';
    else
      perform set_config('zeus.drift_ja', '911 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run ' || v_run, true);
      perform set_config('application_name', 'mgmt-api', true);
      create table zeus_selftest_314_prov (a int);
      v_text := null;
      begin
        set constraints zeus_ddl_drift_kvitto_314 immediate;
      exception when others then
        v_text := sqlerrm;
      end;
      fel[12] := case when v_text is null then 'kontrollen svalde felet: inget fel vid commit'
                      when position('ändringen committas inte' in v_text) = 0 then 'fel av annat slag: ' || left(v_text, 200)
                      else null end;
    end if;
    raise exception using errcode = 'ZZ314', message = 'prov 314 rullas tillbaka';
  exception
    when sqlstate 'ZZ314' then null;
    when others then fel[12] := 'fel: ' || sqlstate || ' ' || left(sqlerrm, 200);
  end;
  -- 13. Vaktens insert i zeus_ddl_logg kastar (en tillfällig trigger i deltransaktionen).
  begin
    set constraints zeus_ddl_drift_kvitto_314 immediate;
    set constraints zeus_ddl_drift_kvitto_314 deferred;
    perform set_config('zeus.drift_ja', '', true);
    create function zeus_prov314_trasig_logg() returns trigger language plpgsql as $t$
    begin
      raise exception 'prov 314: loggningen går inte';
    end $t$;
    create trigger zeus_prov314_trasig_logg before insert on zeus_ddl_logg
      for each row execute function zeus_prov314_trasig_logg();
    perform set_config('application_name', 'mgmt-api', true);
    -- Utan markör: 253:s beteende, ändringen går igenom.
    v_text := null;
    begin
      create table zeus_selftest_314_prov (a int);
    exception when others then
      v_text := sqlerrm;
    end;
    if v_text is not null then
      fel[13] := 'utan markör avbröts ändringen: ' || left(v_text, 200);
    else
      perform set_config('zeus.drift_ja', '912 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run ' || v_run, true);
      begin
        create table zeus_selftest_314_prov2 (a int);
      exception when others then
        v_text := sqlerrm;
      end;
      fel[13] := case when v_text is null then 'med markören gick ändringen igenom utan loggrad'
                      when position('prov 314: loggningen går inte' in v_text) = 0 then 'fel av annat slag: ' || left(v_text, 200)
                      else null end;
    end if;
    raise exception using errcode = 'ZZ314', message = 'prov 314 rullas tillbaka';
  exception
    when sqlstate 'ZZ314' then null;
    when others then fel[13] := 'fel: ' || sqlstate || ' ' || left(sqlerrm, 200);
  end;
  -- 14.
  begin
    k := 0;
    v_text := null;
    for r in select * from zeus_selftest_larm_217() loop
      k := k + 1;
      if r.ok is not true then v_text := coalesce(v_text || '; ', '') || r.test; end if;
    end loop;
    fel[14] := case when k = 0 then 'inga rader' else left(v_text, 300) end;
  exception when others then
    fel[14] := 'fel: ' || sqlstate || ' ' || left(sqlerrm, 200);
  end;
  -- 15.
  fel[15] := (select case
    when has_function_privilege('anon', 'zeus_ddl_drift_kvitto_314()', 'execute')
      or has_function_privilege('authenticated', 'zeus_ddl_drift_kvitto_314()', 'execute')
      or has_function_privilege('service_role', 'zeus_ddl_drift_kvitto_314()', 'execute')
      or has_function_privilege('anon', 'zeus_ddl_egen_rad_314(xid)', 'execute')
      or has_function_privilege('authenticated', 'zeus_ddl_egen_rad_314(xid)', 'execute')
      or has_function_privilege('service_role', 'zeus_ddl_egen_rad_314(xid)', 'execute') then 'kontrollen kan anropas av en API-roll'
    when has_function_privilege('anon', 'zeus_ddl_vakt()', 'execute')
      or has_function_privilege('authenticated', 'zeus_ddl_vakt()', 'execute')
      or has_function_privilege('service_role', 'zeus_ddl_vakt()', 'execute') then 'vakten kan anropas av en API-roll'
    when has_function_privilege('anon', 'zeus_selftest_larmvakt_314()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_larmvakt_314()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_larmvakt_314()', 'execute') then 'självtestet kan köras av en API-roll'
    else null end);
  for k in 1 .. 15 loop
    test := namn[k];
    ok := fel[k] is null;
    detalj := coalesce(fel[k], 'ok');
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_larmvakt_314() from public, anon, authenticated, service_role;
