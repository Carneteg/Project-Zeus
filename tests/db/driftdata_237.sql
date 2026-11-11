-- 237: självtestet med molnexekveraren på, som i drift. Torrkörningen av 237 mot drift 2026-11-07 (run 42331296532)
-- gav 21/22: i drift är exekverare.molnet, exekverare.via_vaxel och arbetaren zeus-cloud på, så varje väntande
-- textuppdrag som självtestet lägger begärde en molnkörning (zeus_moln_uppdrag_vantar). Körningen stod kvar som
-- begärd och spärrade byggbegäran i fall 19 (korning_pagar). I en tom databas är exekveraren av, så CI såg det inte.
--
-- Här körs självtestet två gånger, var gång i en savepoint ovanpå driftens inställningar:
--   (a) exekveraren på, ingen körning pågår;
--   (b) exekveraren på och en verklig textkörning som redan är begärd när testet börjar.
-- Båda ska ge 22/22. Allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'true'::jsonb where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel', 'bygge.molnet');
update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
update zeus_installningar set varde = '100'::jsonb where nyckel = 'moln.tak_sek_per_manad';
update zeus_installningar set varde = '8'::jsonb where nyckel = 'moln.ore_per_minut';
insert into agent_workers (name, enabled) values ('zeus-cloud', true) on conflict (name) do update set enabled = true;
update agent_workers set enabled = (name = 'zeus-cloud');
select set_config('zeus.moln_dispatch_av', '1', false);

create function pg_temp.kor(variant text) returns text language plpgsql as $$
declare r record; n int := 0; n_ok int := 0; fel text := '';
begin
  for r in select * from zeus_selftest_projektimport_237() loop
    n := n + 1;
    if r.ok then n_ok := n_ok + 1; else fel := fel || variant || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  raise notice 'driftdata 237 %: %/%', variant, n_ok, n;
  if n <> 22 then fel := fel || variant || ': ' || n || ' rader, inte 22; '; end if;
  return fel;
end $$;

-- (a) Exekveraren på, ingen körning pågår.
savepoint variant;
select pg_temp.kor('a') as fel_a \gset
rollback to savepoint variant;

-- (b) En verklig textkörning är redan begärd: ett väntande uppdrag med exekveraren på begär den själv.
savepoint variant;
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Driftdata 237: ett uppdrag som redan körs i molnet.',
                                                      (select id from zeus_workspaces where slug = 'zeus'));
do $$ begin
  if not exists (select 1 from zeus_moln_korningar where status = 'begard' and byggorder_id is null) then
    raise exception 'driftdata 237: fixturen gav ingen begärd textkörning';
  end if;
end $$;
select pg_temp.kor('b') as fel_b \gset
do $$ begin
  if not exists (select 1 from zeus_moln_korningar where status = 'begard' and byggorder_id is null) then
    raise exception 'driftdata 237: självtestet lämnade inte den verkliga körningen orörd';
  end if;
end $$;
rollback to savepoint variant;

create function pg_temp.krav(variadic fel text[]) returns void language plpgsql as $$
begin
  if array_to_string(fel, '') <> '' then
    raise exception 'driftdata 237: självtestet rött med driftens inställningar: %', array_to_string(fel, '');
  end if;
end $$;
select pg_temp.krav(:'fel_a', :'fel_b');
rollback;
