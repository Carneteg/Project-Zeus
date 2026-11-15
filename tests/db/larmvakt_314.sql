-- 314: mutationsprov för DDL-vaktens godkännande av driftflödet (Tobias 2026-11-14: "Stäng historiska + rätta vakten").
-- Självtestet zeus_selftest_larmvakt_314 ska vara grönt i alla 15 delar, också inne i en transaktion som redan har
-- väntande kontroller (som torrkörningen i zeus-drift-godkand). Varje mutation tar bort ett skydd i den installerade
-- vakten (zeus_ddl_vakt), kontrollen (zeus_ddl_drift_kvitto_314), kontrolltriggern eller rättigheterna och ska ge rött
-- i just det fallet; selftest.sh räknar raderna "... fångas av ...". Varje mutation görs i en egen transaktion och
-- rullas tillbaka. Körs av tests/db/selftest.sh som postgres.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_larmvakt_314() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '314: självtestet är rött: %', fel; end if;
  if n <> 15 then raise exception '314: självtestet gav % rader, väntade 15', n; end if;
end $$;

-- Som torrkörningen: flödets markör och en schemaändring som väntar på kontrollen när självtestet körs.
begin;
select set_config('zeus.drift_ja', '999 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 1', true) is not null as markor;
select set_config('application_name', 'mgmt-api', true) is not null as app;
create table zeus_prov_314_torr (a int);
do $$
declare r record; fel text := ''; n int := 0;
begin
  if not exists (select 1 from zeus_ddl_logg where drift_marke like '999 %' and utanfor_flodet and arende_id is null) then
    raise exception '314: ingen väntande rad före självtestet';
  end if;
  for r in select * from zeus_selftest_larmvakt_314() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' or n <> 15 then raise exception '314: självtestet med väntande kontroller: % (% rader)', fel, n; end if;
  -- Den väntande raden är kvar och prövas vid commit (här finns ingen post, så den får ärendet).
  set constraints zeus_ddl_drift_kvitto_314 immediate;
  if not exists (select 1 from zeus_ddl_logg l join zeus_arende a on a.id = l.arende_id
                  where l.drift_marke like '999 %' and l.utanfor_flodet and a.signatur = 'ddl:migration:999') then
    raise exception '314: den väntande raden prövades inte efter självtestet';
  end if;
end $$;
rollback;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_larmvakt_314() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '314: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera314(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- 1. Vakten prövar inte programmet: SQL-editorn med markören skjuts upp och godtas.
begin;
select pg_temp.mutera314('zeus_ddl_vakt()', 'v_app = ''mgmt-api'' and v_session', 'v_session', array[8],
                         'vakten prövar inte programmet');
rollback;
-- 2. Vakten skjuter upp också när kontrolltriggern är avstängd (raden blir varken godkänd eller ett ärende).
begin;
select pg_temp.mutera314('zeus_ddl_vakt()', 't.tgenabled in (''O'', ''A'')', 'true', array[9],
                         'vakten prövar inte att kontrolltriggern är på');
rollback;
-- 3. Vakten godtar vilken markör som helst med ett nummer först.
begin;
select pg_temp.mutera314('zeus_ddl_vakt()',
                         '''^[0-9]{3} Tobias ja i supabase/migrations/DRIFT_JA\.json, zeus-drift-godkand run [0-9]{1,20}$''',
                         '''^[0-9]{3} ''', array[10], 'vakten godtar en markör i fel form');
rollback;
-- 4. Utan coalesce blir en ändring utan markör inget ärende alls.
begin;
select pg_temp.mutera314('zeus_ddl_vakt()', 'v_flode := coalesce(v_utanfor and', 'v_flode := (v_utanfor and', array[11],
                         'ingen markör ger null');
rollback;
-- 5. 314:s tillägg borta: flödets körning blir ett ärende direkt, som i 253.
begin;
select pg_temp.mutera314('zeus_ddl_vakt()', 'if v_utanfor and not v_flode then  -- 314', 'if v_utanfor then', array[2],
                         'vakten skjuter inte upp flödets körning');
rollback;
-- 6. Kontrollen prövar inte nyckeln (run-id).
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', 's.idempotency_key = ''zeus-drift-godkand-'' || v_nr || ''-'' || v_run
                                and ', '', array[4], 'kontrollen prövar inte nyckeln');
rollback;
-- 7. Kontrollen prövar inte att posten är från samma transaktion.
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', 'and s.version = to_char(now(), ''YYYYMMDDHH24MISS'')', '', array[5],
                         'kontrollen prövar inte versionen');
rollback;
-- 8. Kontrollen godtar fler poster för samma nummer.
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', 'and v_ratt = 1 and v_antal = 1 then', 'and v_ratt = 1 then', array[6],
                         'kontrollen godtar en omkörning');
rollback;
-- 9. Kontrollen prövar inte att markörraden står först.
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', 'and left(s.statements[1], length(v_rad)) = v_rad', '', array[7],
                         'kontrollen prövar inte markörraden');
rollback;
-- 10. Kontrollen räknar inte en godkänd körning till flödet.
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', 'update zeus_ddl_logg set utanfor_flodet = false where id = new.id;',
                         'null;', array[2], 'kontrollen markerar inte raden');
rollback;
-- 11. Kontrollen godtar allt.
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', 'if v_fel is null and v_ratt = 1 and v_antal = 1 then', 'if true then', array[3],
                         'kontrollen godtar utan post');
rollback;
-- 12. Kontrolltriggern körs direkt (inte uppskjuten): posten som skrivs efter ändringen syns inte.
begin;
drop trigger zeus_ddl_drift_kvitto_314 on zeus_ddl_logg;
create constraint trigger zeus_ddl_drift_kvitto_314 after insert on zeus_ddl_logg
  not deferrable for each row
  when (new.utanfor_flodet and new.arende_id is null and new.drift_marke is not null)
  execute function zeus_ddl_drift_kvitto_314();
select pg_temp.rott('kontrolltriggern är inte uppskjuten', array[2]);
rollback;
-- 13. Kontrollen kan anropas av service_role.
begin;
grant execute on function zeus_ddl_drift_kvitto_314() to service_role;
select pg_temp.rott('kontrollen öppen för service_role', array[15]);
rollback;
-- 14. Kontrollen sväljer felet när ärendet inte kan öppnas (Codex på #814, P2).
begin;
select pg_temp.mutera314('zeus_ddl_drift_kvitto_314()', '    raise exception ''314: kontrollen kunde inte öppna ärendet',
                         '    raise warning ''314: kontrollen kunde inte öppna ärendet', array[12],
                         'kontrollen sväljer felet');
rollback;

-- 16. Vakten sväljer ett fel också med driftflödets markör (Codex på #814): ändringen committas utan loggrad.
begin;
select pg_temp.mutera314('zeus_ddl_vakt()', 'run [0-9]{1,20}$'' then
      raise;', 'run [0-9]{1,20}$'' then
      null;', array[13], 'vakten sväljer felet med markören');
rollback;

-- Codex på #814, P1: en post som en annan transaktion redan har committat, med rätt nyckel, run-id, namn, markörrad
-- och den här transaktionens sekund som version, får inte lånas. Posten committas först; transaktionen startar sedan i
-- just den sekunden (pg_sleep_until), så att bara xmin skiljer posten från en egen. Körs en gång som den är (ärende)
-- och en gång med xmin-villkoret borttaget (mutationen ska då godta posten).
do $$ begin
  if to_regclass('supabase_migrations.schema_migrations') is null then
    create schema supabase_migrations;
    create table supabase_migrations.schema_migrations (version text primary key, statements text[], name text,
                                                        created_by text, idempotency_key text unique, rollback text[]);
  end if;
end $$;
create function pg_temp.lanad_sekund(p text) returns text language plpgsql as $$
begin
  if to_char(now(), 'YYYYMMDDHH24MISS') <> p then
    raise exception '314: provet missade sekunden (% mot %)', to_char(now(), 'YYYYMMDDHH24MISS'), p;
  end if;
  return 'sekund ' || p;
end $$;
create function pg_temp.lanad_utfall() returns text language plpgsql as $$
declare v_utanfor boolean; v_arende uuid;
begin
  select l.utanfor_flodet, l.arende_id into v_utanfor, v_arende from zeus_ddl_logg l
   where l.pid = pg_backend_pid() and l.objekt @> array['public.zeus_prov_314_lanad'] order by l.id desc limit 1;
  return case when v_utanfor is null then 'ingen rad' when not v_utanfor and v_arende is null then 'godtagen'
              when v_utanfor and v_arende is not null then 'arende' else 'oklar' end;
end $$;
create function pg_temp.rott_lanad(p_mutation text) returns text language plpgsql as $$
begin
  if pg_temp.lanad_utfall() <> 'godtagen' then
    raise exception '314: mutationen (%) fångades inte: den lånade posten gav %', p_mutation, pg_temp.lanad_utfall();
  end if;
  return p_mutation || ' fångas av {lånad post}';
end $$;

select to_char(date_trunc('second', clock_timestamp()) + interval '2 s', 'YYYYMMDDHH24MISS') as mal314,
       (date_trunc('second', clock_timestamp()) + interval '2.05 s')::text as start314 \gset
insert into supabase_migrations.schema_migrations (version, statements, name, idempotency_key)
values (:'mal314', array[$m$select set_config('zeus.drift_ja', '911 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 3140314', true);
-- lånad post$m$], '911_lanad_314', 'zeus-drift-godkand-911-3140314');
select pg_sleep_until(:'start314'::timestamptz) is not null as vantat;
begin;
select pg_temp.lanad_sekund(:'mal314');
select set_config('zeus.drift_ja', '911 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 3140314', true) is not null as markor;
select set_config('application_name', 'mgmt-api', true) is not null as app;
create table zeus_prov_314_lanad (a int);
set constraints zeus_ddl_drift_kvitto_314 immediate;
do $$ begin
  if pg_temp.lanad_utfall() <> 'arende' then
    raise exception '314: en post från en annan transaktion under samma sekund gav %', pg_temp.lanad_utfall();
  end if;
  raise notice 'lånad post ger ärende';
end $$;
rollback;
delete from supabase_migrations.schema_migrations where name = '911_lanad_314';

-- 15. Kontrollen prövar inte att posten är transaktionens egen (xmin): den lånade posten godtas.
select to_char(date_trunc('second', clock_timestamp()) + interval '2 s', 'YYYYMMDDHH24MISS') as mal314,
       (date_trunc('second', clock_timestamp()) + interval '2.05 s')::text as start314 \gset
insert into supabase_migrations.schema_migrations (version, statements, name, idempotency_key)
values (:'mal314', array[$m$select set_config('zeus.drift_ja', '911 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 3140314', true);
-- lånad post$m$], '911_lanad_314', 'zeus-drift-godkand-911-3140314');
select pg_sleep_until(:'start314'::timestamptz) is not null as vantat;
begin;
select pg_temp.lanad_sekund(:'mal314');
do $$ begin
  execute replace(pg_get_functiondef('zeus_ddl_drift_kvitto_314()'::regprocedure),
                  '                                and zeus_ddl_egen_rad_314(s.xmin)
', '');
  if position('zeus_ddl_egen_rad_314' in pg_get_functiondef('zeus_ddl_drift_kvitto_314()'::regprocedure)) > 0 then
    raise exception 'mutationen (xmin) hittar inte texten';
  end if;
end $$;
select set_config('zeus.drift_ja', '911 Tobias ja i supabase/migrations/DRIFT_JA.json, zeus-drift-godkand run 3140314', true) is not null as markor;
select set_config('application_name', 'mgmt-api', true) is not null as app;
create table zeus_prov_314_lanad (a int);
set constraints zeus_ddl_drift_kvitto_314 immediate;
select pg_temp.rott_lanad('kontrollen prövar inte att posten är transaktionens egen');
rollback;
delete from supabase_migrations.schema_migrations where name = '911_lanad_314';
