-- Återställning av 314: zeus_ddl_vakt blir 253:s version ordagrant (en körning med driftflödets markör men utan ägarens
-- ja på drift_migration blir ett incidentärende direkt), med samma rättigheter. Kontrolltriggern
-- zeus_ddl_drift_kvitto_314, dess funktioner (zeus_ddl_drift_kvitto_314, zeus_ddl_egen_rad_314) och självtestet tas bort. Inga rader ändras och inga ärenden öppnas igen.
-- Den installerade källan kontrolleras först (md5 av prosrc): är den 314:s ersätts den med 253:s; är den redan 253:s
-- görs ingen ersättning; annars stannar återställningen och ingenting ändras. Efteråt kontrolleras att källan är 253:s.
-- Qodo på #814: före allt kontrolleras också de övriga 314-objekten. Finns zeus_ddl_egen_rad_314(xid),
-- zeus_ddl_drift_kvitto_314() eller zeus_selftest_larmvakt_314() ska källan (md5 av prosrc) vara exakt 314:s, och finns
-- kontrolltriggern ska dess definition (pg_get_triggerdef) vara exakt 314:s; annars stannar återställningen innan vakten
-- ändras eller något tas bort. Ett objekt som saknas godtas (delvis eller upprepad återställning).

do $kalla_ater314$
declare
  v text;
  v_def text;
begin
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_ddl_egen_rad_314(xid)');
  if v is distinct from 'c0ded0ec700b64234575ad59b62e3b33' and to_regprocedure('zeus_ddl_egen_rad_314(xid)') is not null then
    raise exception 'återställning 314: zeus_ddl_egen_rad_314 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_ddl_drift_kvitto_314()');
  if v is distinct from '1649c4070ce3c2ee2d77ef19e1117405' and to_regprocedure('zeus_ddl_drift_kvitto_314()') is not null then
    raise exception 'återställning 314: zeus_ddl_drift_kvitto_314 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_larmvakt_314()');
  if v is distinct from '0354ad92912141407bf233827505583d' and to_regprocedure('zeus_selftest_larmvakt_314()') is not null then
    raise exception 'återställning 314: zeus_selftest_larmvakt_314 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  -- pg_get_triggerdef skriver tabellen med schema och funktionen utan schema när den syns i search_path.
  for v, v_def in select pg_get_triggerdef(t.oid), quote_ident(n.nspname) || '.' || quote_ident(c.relname)
                   from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace
                  where t.tgrelid = to_regclass('zeus_ddl_logg') and t.tgname = 'zeus_ddl_drift_kvitto_314' loop
    v_def := 'CREATE CONSTRAINT TRIGGER zeus_ddl_drift_kvitto_314 AFTER INSERT ON ' || v_def
             || ' DEFERRABLE INITIALLY DEFERRED FOR EACH ROW WHEN ((new.utanfor_flodet AND (new.arende_id IS NULL)'
             || ' AND (new.drift_marke IS NOT NULL))) EXECUTE FUNCTION '
             || coalesce(to_regprocedure('zeus_ddl_drift_kvitto_314()')::regproc::text, '?') || '()';
    if v is distinct from v_def then
      raise exception 'återställning 314: triggern zeus_ddl_drift_kvitto_314 har en okänd källtext (%). Ingenting ändrat.', v;
    end if;
  end loop;
end $kalla_ater314$;

do $ater314$
declare
  v text;
  v_gammal text := $gammal314$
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
$gammal314$;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure;
  if v = '5799e0980585bc952648b25442762f36' then
    raise notice 'återställning 314: zeus_ddl_vakt är redan 253:s version (md5 %). Ingen ersättning.', v;
    return;
  end if;
  if v is distinct from '909cff8e867a0ec8a318a84631e88409' then
    raise exception 'återställning 314: zeus_ddl_vakt har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_gammal;
end $ater314$;
revoke all on function zeus_ddl_vakt() from public, anon, authenticated, service_role;

-- Kontroller som väntar i den här transaktionen körs innan triggern tas bort.
do $vantande314$
begin
  if exists (select 1 from pg_trigger where tgrelid = 'zeus_ddl_logg'::regclass and tgname = 'zeus_ddl_drift_kvitto_314') then
    execute 'set constraints zeus_ddl_drift_kvitto_314 immediate';
  end if;
end $vantande314$;
drop trigger if exists zeus_ddl_drift_kvitto_314 on zeus_ddl_logg;
drop function if exists zeus_ddl_drift_kvitto_314();
drop function if exists zeus_ddl_egen_rad_314(xid);
drop function if exists zeus_selftest_larmvakt_314();

do $efter314$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_ddl_vakt()'::regprocedure) <> '5799e0980585bc952648b25442762f36' then
    raise exception 'återställning 314: zeus_ddl_vakt är inte 253:s version';
  end if;
end $efter314$;
