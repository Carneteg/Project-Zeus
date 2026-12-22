-- 499 i X7:s driftlika bas: beslutskön och projektens läge med riktiga rader, och varvet installera, återställ,
-- installera igen. Allt rullas tillbaka.
begin;
do $$
begin
  if (select count(*) from zeus_selftest_beslutsko_forslag_499() where ok) <> 6 then
    raise exception '499: självtestet föll: %', (select string_agg(test, ', ') from zeus_selftest_beslutsko_forslag_499() where ok is not true);
  end if;
end $$;

-- Fixturer: ett förslag i ett projekt som är igång, ett pausat, ett avvecklat och ett redan besvarat. Triggrarna
-- (vakten 431 och kravet 466) gäller hur förslag skrivs, inte hur kön läser dem.
set local session_replication_role = replica;
insert into board_projects (id, name, thesis, status, phase) values
  ('00000000-0000-4000-8000-000000499001', 'Prov 499 igång', 'Prov', 'aktiv', 'Validering'),
  ('00000000-0000-4000-8000-000000499002', 'Prov 499 pausat', 'Prov', 'aktiv', 'Pausat'),
  ('00000000-0000-4000-8000-000000499003', 'Prov 499 dödat', 'Prov', 'dödad', 'Validering'),
  ('00000000-0000-4000-8000-000000499004', 'Prov 499 besvarat', 'Prov', 'aktiv', 'Validering');
insert into zeus_produktforslag (id, project_id, version, status, vad, for_vem, funktioner, krav, ytor, team, kostnad_sek, tid_dagar)
select ('00000000-0000-4000-8000-00000049910' || n)::uuid, ('00000000-0000-4000-8000-00000049900' || n)::uuid, 3,
       case n when 4 then 'avslagen' else 'forslag' end, 'En sida med dagens badvatten', 'Badgäster', '["Visa senaste prov"]',
       '[{"text": "Sidan visar tre platser", "matt": "Räkna"}]', '[{"yta": "hemsida", "mockup": "https://example.test/x"}]',
       '[{"roll": "pm", "rad": "Två dagar"}]', case n when 1 then 40 end, 2
  from generate_series(1, 4) n;
set local session_replication_role = origin;

do $$
declare k zeus_beslutsko; l jsonb;
begin
  if (select count(*) from zeus_beslutsko where project_id::text like '00000000-0000-4000-8000-00000049900%') <> 1 then
    raise exception '499: fel urval i kön';
  end if;
  select * into strict k from zeus_beslutsko where project_id = '00000000-0000-4000-8000-000000499001';
  if (k.kalla, k.id, k.niva, k.projekt, k.rubrik, k.beskrivning, k.prioritet, k.belopp_sek, k.svar)
     is distinct from ('produktforslag', '00000000-0000-4000-8000-000000499101'::uuid, 'projekt', 'Prov 499 igång',
       'Produktförslag version 3', 'En sida med dagens badvatten', 'normal', 40::numeric, 'zeus_produktforslag_svara')
     or k.forfaller_at is not null or k.skapad_at is null then
    raise exception '499: raden är fel: %', to_jsonb(k);
  end if;
  -- Projektets läge räknar förslaget som väntande på ägaren.
  select x into strict l from jsonb_array_elements(zeus_projektens_lage()) x
   where x ->> 'project_id' = '00000000-0000-4000-8000-000000499001';
  if l ->> 'lage' <> 'vantar_dig' or (l ->> 'antal_vantar')::int <> 1 or l -> 'vantar_pa_dig' -> 0 ->> 'kalla' <> 'produktforslag' then
    raise exception '499: projektets läge räknar inte förslaget: %', l;
  end if;
  if (select count(*) from zeus_selftest_beslutsko_forslag_499() where ok) <> 6 then
    raise exception '499: självtestet föll med rader i kön';
  end if;
  -- Antalet på Idag (420) räknar förslaget som ett beslut, en gång.
  if (select count(*) from jsonb_array_elements(zeus_agarlage_vantar() -> 'poster') p
       where p ->> 'nyckel' like '%00000000-0000-4000-8000-000000499101' and p ->> 'klass' = 'beslut') <> 1 then
    raise exception '499: antalet på Idag räknar inte förslaget exakt en gång';
  end if;
end $$;

-- Ägaren läser raden med sin egen inloggning (RLS), och en annan inloggad ser den inte.
create function pg_temp.ser499(epost text) returns bigint language plpgsql as $f$
declare n bigint;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email', epost, 'sub', '00000000-0000-0000-0000-000000000000')::text, true);
  set local role authenticated;
  select count(*) into n from zeus_beslutsko where id = '00000000-0000-4000-8000-000000499101';
  reset role;
  return n;
end $f$;
do $$
declare agare text := (select (regexp_match(p.prosrc, '''([^'']+@[^'']+)'''))[1] from pg_proc p where p.oid = 'public.is_admin()'::regprocedure);
begin
  if pg_temp.ser499(agare) <> 1 then raise exception '499: ägaren ser inte förslaget i kön'; end if;
  if pg_temp.ser499('annan@example.test') <> 0 then raise exception '499: en annan inloggad ser förslaget i kön'; end if;
  perform set_config('request.jwt.claims', '', true);
end $$;

-- Mutation: en vy som också tar pausade projekt fälls av självtestets del 5.
savepoint mutation;
do $m$ begin
  execute 'create or replace view zeus_beslutsko with (security_invoker = true) as '
    || replace(rtrim(pg_get_viewdef('public.zeus_beslutsko'::regclass), '; ' || chr(10)), '''Pausat''', '''Pausad''');
  if exists (select 1 from zeus_selftest_beslutsko_forslag_499() where test like '5.%' and ok) then
    raise exception '499: mutationen i urvalet fångades inte';
  end if;
end $m$;
rollback to mutation;

-- Varvet: återställningen ger exakt vyn före 499 (grenen bort, resten ordagrant), och 499 går att installera igen.
create temp table fore499 on commit drop as select pg_get_viewdef('public.zeus_beslutsko'::regclass) as def;
\ir ../../supabase/rollback/499_beslutsko_forslag.sql
do $$
declare nu text := rtrim(pg_get_viewdef('public.zeus_beslutsko'::regclass), '; ' || chr(10));
begin
  if position('produktforslag' in nu) > 0 or position(nu in (select def from fore499)) <> 1
     or not (select c.reloptions @> array['security_invoker=true'] from pg_class c where c.oid = 'public.zeus_beslutsko'::regclass)
     or not has_table_privilege('authenticated', 'public.zeus_beslutsko', 'select')
     or to_regprocedure('public.zeus_selftest_beslutsko_forslag_499()') is not null then
    raise exception '499: återställningen gav inte läget före';
  end if;
end $$;
\ir ../../supabase/rollback/499_beslutsko_forslag.sql
\ir ../../supabase/migrations/499_beslutsko_forslag.sql
do $$ begin
  if pg_get_viewdef('public.zeus_beslutsko'::regclass) <> (select def from fore499) then
    raise exception '499: ominstallationen gav en annan vy';
  end if;
end $$;
rollback;
