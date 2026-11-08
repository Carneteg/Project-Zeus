-- 266: verktygskompatibelt modellval för incidentutredningar.
\set ON_ERROR_STOP on

-- Pröva hela urvalet med riktiga pris-, routing-, workspace- och nyckelrader.
-- Alla fixturändringar sker i anroparens rollback, utan externa anrop.
create function pg_temp.val266() returns jsonb language plpgsql as $$
declare ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_providers set aktiv = true where id = 'openai';
  update zeus_model_prices set aktiv = true
   where provider = 'openai' and model in ('gpt-6-luna', 'gpt-6.1-sol', 'gpt-6-astra');
  update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
         tillatna_leverantorer = array['openai']::text[] where id = ws;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
  select gen_random_uuid(), ws, 'openai', 'selftest 266', gen_random_uuid(), 'xxxx', 'fungerar'
   where not exists (select 1 from zeus_secrets where workspace_id = ws and kind = 'openai'
                      and aktiv and status not in ('fel_nyckel', 'saldo_slut'));
  perform set_config('zeus.secret_fn', '', true);
  if not exists (select 1 from zeus_routing where klass = 'skriva'
                  and provider = 'openai' and model = 'gpt-6.1-sol') then
    raise exception '266: regressionsfixturen saknar den inkompatibla skriva-kandidaten';
  end if;
  return zeus_utredning_valj_modell('{}'::jsonb);
end $$;

begin;
do $$
declare v jsonb := pg_temp.val266();
begin
  if v ->> 'leverantor' is distinct from 'openai' or v ->> 'modell' is distinct from 'gpt-6-luna' then
    raise exception '266: verkligt modellval valde inte kompatibel luna: %', v;
  end if;
  update zeus_model_prices set aktiv = false where provider = 'openai' and model = 'gpt-6-luna';
  if zeus_utredning_valj_modell('{}'::jsonb) is not null then
    raise exception '266: urvalet valde en inkompatibel modell när luna inte var anropbar';
  end if;
end $$;
rollback;

begin;
do $$
begin
  if exists (select 1 from zeus_selftest_incidenter_261() where ok is not true) then
    raise exception '266: 261:s fullständiga självtest är rött efter kompatibilitetsgrinden';
  end if;
end $$;
rollback;

begin;
do $$
declare r record; n int := 0; fel text := '';
begin
  for r in select * from zeus_selftest_incidentverktyg_266() loop
    n := n + 1;
    if r.ok is not true then
      fel := fel || r.test || '; ';
    end if;
  end loop;
  if n <> 8 then raise exception '266: självtestet gav % rader, väntade 8', n; end if;
  if fel <> '' then raise exception '266: självtestet är rött: %', fel; end if;
end $$;
rollback;

-- Migrationen är idempotent.
begin;
\ir ../../supabase/migrations/266_incidentverktyg.sql
do $$
begin
  if exists (select 1 from zeus_selftest_incidentverktyg_266() where ok is not true) then
    raise exception '266: självtestet är rött efter en andra körning';
  end if;
end $$;
rollback;

-- Mutation A: alla OpenAI-modeller släpps igenom. De tre blockeringsproven ska bli röda.
begin;
create or replace function zeus_utredning_verktygskompatibel(p_provider text, p_model text)
returns boolean language sql immutable set search_path = public as $$
  select true
$$;
do $$
declare roda int[];
begin
  select array_agg(n::int order by n) into roda
    from zeus_selftest_incidentverktyg_266() with ordinality t(test, ok, detalj, n)
   where ok is not true;
  if roda is null or not (roda @> array[1,2,3]) then
    raise exception '266: mutationen alla modeller fångades inte: %', coalesce(roda::text, 'inga');
  end if;
end $$;
select 'alla OpenAI-modeller fångas av 1,2,3';
rollback;

-- Mutation B: även gpt-6-luna blockeras. Det uttryckliga kompatibilitetsprovet ska bli rött.
begin;
create or replace function zeus_utredning_verktygskompatibel(p_provider text, p_model text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_provider <> 'openai', false)
$$;
do $$
declare roda int[];
begin
  select array_agg(n::int order by n) into roda
    from zeus_selftest_incidentverktyg_266() with ordinality t(test, ok, detalj, n)
   where ok is not true;
  if roda is null or not (roda @> array[4]) then
    raise exception '266: mutationen luna blockerad fångades inte: %', coalesce(roda::text, 'inga');
  end if;
end $$;
select 'blockerad luna fångas av 4';
rollback;

-- Mutation C: hjälparen finns kvar men används inte av den riktiga grinden.
begin;
do $$
declare v_def text := pg_get_functiondef('zeus_utredning_anropbar(text,text)'::regprocedure);
begin
  execute replace(v_def, 'zeus_utredning_verktygskompatibel(p_provider, p_model)', 'true');
  if pg_temp.val266() ->> 'modell' is distinct from 'gpt-6.1-sol' then
    raise exception '266: bortkopplad kompatibilitetsgrind fångades inte av verkligt urval';
  end if;
end $$;
select 'bortkopplad grind fångas av verkligt modellval';
rollback;

-- Mutation D: okänd indata släpps igenom genom ett felaktigt coalesce-default.
begin;
do $$
declare v_def text := pg_get_functiondef('zeus_utredning_verktygskompatibel(text,text)'::regprocedure);
begin
  if position('end, false)' in v_def) = 0 then
    raise exception '266: mutationen saknar sitt coalesce-ankare';
  end if;
  execute replace(v_def, 'end, false)', 'end, true)');
  if (select ok from zeus_selftest_incidentverktyg_266()
       where test = 'saknad leverantör eller modell nekas') is not false then
    raise exception '266: coalesce true fångades inte';
  end if;
end $$;
select 'öppen null-standard fångas av 8';
rollback;
