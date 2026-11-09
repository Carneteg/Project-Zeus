-- 252: självtesterna med molnexekveraren på, som i drift. Provkörningen av kedjan 248–237 med driftens inställningar
-- 2026-11-07 (före torrkörningen av 252) gav zeus_selftest_inga_smatak_252 10/11: i drift är exekverare.molnet,
-- exekverare.via_vaxel och arbetaren zeus-cloud på, så varje väntande textuppdrag som självtestet lägger begärde en
-- molnkörning (zeus_moln_uppdrag_vantar). Körningen stod kvar som begärd och hindrade startprovet i fall 10
-- (korning_pagar), samma sak som i 237 (PR #606). Med en verklig körning som redan är begärd gav också 252:s kopia av
-- zeus_selftest_moln_kokopplad 2/5. I en tom databas är exekveraren av, så CI såg det inte. Migrationens logik är
-- oförändrad: spärren är avsedd.
--
-- Här körs de två självtesterna två gånger, var gång i en savepoint ovanpå driftens inställningar:
--   (a) exekveraren på, ingen körning pågår;
--   (b) exekveraren på och en verklig textkörning som redan är begärd när testet börjar.
-- Alla ska vara gröna. Allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
update zeus_installningar set varde = 'true'::jsonb where nyckel in ('exekverare.molnet', 'exekverare.via_vaxel', 'bygge.molnet',
                                                                     'bygge.planera_auto', 'sjalvbygge.pa');
update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
update zeus_installningar set varde = '100'::jsonb where nyckel = 'moln.tak_sek_per_manad';
update zeus_installningar set varde = '8'::jsonb where nyckel = 'moln.ore_per_minut';
update zeus_installningar set varde = '10000'::jsonb where nyckel = 'budget.manadstak_totalt_sek';
insert into agent_workers (name, enabled) values ('zeus-cloud', true) on conflict (name) do update set enabled = true;
update agent_workers set enabled = (name = 'zeus-cloud');
select set_config('zeus.moln_dispatch_av', '1', false);

create function pg_temp.kor(variant text) returns text language plpgsql as $$
declare t text; r record; n int; n_ok int; fel text := '';
begin
  foreach t in array array['zeus_selftest_inga_smatak_252', 'zeus_selftest_moln_kokopplad'] loop
    n := 0; n_ok := 0;
    for r in execute format('select * from %I()', t) loop
      n := n + 1;
      if r.ok then n_ok := n_ok + 1; else fel := fel || variant || ': ' || t || ': ' || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
    end loop;
    raise notice 'driftdata 252 % %: %/%', variant, t, n_ok, n;
    if n = 0 then fel := fel || variant || ': ' || t || ' gav inga rader; '; end if;
  end loop;
  return fel;
end $$;

-- (a) Exekveraren på, ingen körning pågår.
savepoint variant;
select pg_temp.kor('a') as fel_a \gset
rollback to savepoint variant;

-- (b) En verklig textkörning är redan begärd: ett väntande uppdrag med exekveraren på begär den själv.
savepoint variant;
insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Driftdata 252: ett uppdrag som redan körs i molnet.',
                                                      (select id from zeus_workspaces where slug = 'zeus'));
do $$ begin
  if not exists (select 1 from zeus_moln_korningar where status = 'begard' and byggorder_id is null) then
    raise exception 'driftdata 252: fixturen gav ingen begärd textkörning';
  end if;
end $$;
select pg_temp.kor('b') as fel_b \gset
do $$ begin
  if not exists (select 1 from zeus_moln_korningar where status = 'begard' and byggorder_id is null) then
    raise exception 'driftdata 252: självtesterna lämnade inte den verkliga körningen orörd';
  end if;
end $$;
rollback to savepoint variant;

create function pg_temp.krav(variadic fel text[]) returns void language plpgsql as $$
begin
  if array_to_string(fel, '') <> '' then
    raise exception 'driftdata 252: självtesterna röda med driftens inställningar: %', array_to_string(fel, '');
  end if;
end $$;
select pg_temp.krav(:'fel_a', :'fel_b');
rollback;
