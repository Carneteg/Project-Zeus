-- psql -X -v ON_ERROR_STOP=1 -d zeus_selftest_s1 -f tests/s1.sql
-- Kör efter 460 på en kastbar testbas med tests/db/supabase_stubs.sql.
begin;
do $$
begin
  if current_database() !~ '^zeus_selftest(_|$)' then
    raise exception 'S1 kräver en isolerad testdatabas';
  end if;
end $$;

create temp table s1 (nr int primary key, anrop text, fel text);
insert into s1 values
  (1, 'zeus_nyckel_byt_varde(null::uuid, null::text, null::text, null::uuid)', 'hanterar nycklar och tokens'),
  (2, 'zeus_nyckel_till_arbetsyta(null::uuid, null::uuid[], null::uuid, null::boolean)', 'hanterar nycklar och tokens'),
  (3, 'zeus_save_workspace_secret(null::text, null::text, null::uuid[], null::text, null::uuid)', 'hanterar nycklar och tokens'),
  (4, 'zeus_secret_save(null::text, null::text, null::text, null::text[], null::uuid)', 'hanterar nycklar och tokens'),
  (5, 'zeus_secret_disable(null::uuid)', 'hanterar nycklar och tokens'),
  (6, 'zeus_token_issue(null::text, null::text, null::text[])', 'hanterar nycklar och tokens'),
  (7, 'zeus_token_revoke(null::text)', 'hanterar nycklar och tokens'),
  (8, 'zeus_projekt_tjanst_koppla_401(null::uuid, null::uuid)', 'kopplar en nyckel till ett projekt (401)'),
  (9, 'zeus_routing_satt_forst(null::text, null::text, null::text)', 'hanterar nycklar och tokens'),
  (10, 'zeus_installning_angra(null::uuid)', 'hanterar nycklar och tokens'),
  (11, 'zeus_budget_besluta(null::uuid, null::numeric, null::text)', 'beviljar mer pengar'),
  (12, 'zeus_budget_sank(null::uuid, null::numeric, null::text)', 'sänker ett beviljat belopp'),
  (13, 'zeus_bygguppdrag_skapa(null::text, null::text, null::text, null::uuid)', 'hanterar nycklar och tokens'),
  (14, 'zeus_automerge_kvittera(null::bigint)', 'kvitterar en pausad auto-merge'),
  (15, 'zeus_kanvas_flytta(null::uuid, null::integer, null::text, null::text, null::integer)', 'styr ett kort på kanvasen'),
  (16, 'zeus_kanvas_pausa(null::uuid, null::integer, null::text)', 'styr ett kort på kanvasen'),
  (17, 'zeus_kanvas_stoppa(null::uuid, null::integer, null::text)', 'styr ett kort på kanvasen'),
  (18, 'zeus_kanvas_ateruppta(null::uuid, null::integer, null::text)', 'styr ett kort på kanvasen'),
  (19, 'zeus_v5_pilot_skapa(null::text, null::text, null::text, null::text)', 'skapar v5-piloten'),
  (20, 'zeus_v5_pilot_bind_bygge(null::text, null::uuid)', 'binder v5-bygget'),
  (21, 'zeus_key_ui_state()', 'hanterar nycklar och tokens'),
  (22, 'zeus_manad_netto(null::date)', 'ser mätningen'),
  (23, 'zeus_manad_netto_totalt(null::integer)', 'ser mätningen'),
  (24, 'schedules_waiting_for_worker()', 'ser mätningen'),
  (25, 'board_budget_status()', 'ser mätningen'),
  (26, 'board_month_net(null::date)', 'ser mätningen'),
  (27, 'board_step_threshold(null::integer)', 'ser mätningen'),
  (28, 'board_ladder_status()', 'ser mätningen'),
  (29, 'board_slot_cap()', 'ser mätningen'),
  (30, 'board_stripe_health(null::uuid, null::uuid)', 'ser mätningen'),
  (31, 'zeus_workspace_month_spend(null::uuid)', 'ser mätningen'),
  (32, 'zeus_ide_tak_sek(null::uuid)', 'ser mätningen'),
  (33, 'zeus_rad_kostnad_sek(null::uuid)', 'ser mätningen'),
  (34, 'zeus_boardos_tal(null::text)', 'ser mätningen');

grant select on s1 to authenticated, service_role;
set local role authenticated;
do $$
declare
  r record;
  claims text;
begin
  foreach claims in array array['{"role":"authenticated","email":"test@example.invalid"}','{}'] loop
    perform set_config('request.jwt.claims', claims, true);
    if public.is_admin() is not false or current_user <> 'authenticated' then
      raise exception 'Fel testroll';
    end if;
    for r in select * from s1 order by nr loop
      begin
        execute 'select * from public.' || r.anrop;
        raise exception 'S1: % släpptes igenom', r.anrop;
      exception when raise_exception then
        -- Inget valideringsfel eller annat oväntat fel får räknas som godkänt.
        if sqlerrm <> 'zeus_spärr: bara ägaren ' || r.fel then
          raise exception 'S1: % gav %', r.anrop, sqlerrm;
        end if;
      end;
    end loop;
    raise notice 'S1: 20 skrivare och 14 läsare nekade (%)', claims;
  end loop;
end $$;

reset role;
-- Hämta provägarens adress från 005 i den lokala testbasen.
select set_config('request.jwt.claims', jsonb_build_object('role','authenticated',
  'email', substring(prosrc from '[^'' ]+@[^'' ]+'))::text, true) is not null
from pg_proc where oid = 'public.is_admin()'::regprocedure;
set local role authenticated;
do $$
declare r record;
begin
  if public.is_admin() is not true or public.zeus_is_owner_or_sql() is not true then
    raise exception 'S1: ägarsession saknas';
  end if;
  for r in select * from s1 where nr >= 21 loop
    execute 'select * from public.' || r.anrop;
  end loop;
  raise notice 'S1: ägaren läste samtliga 14 rapporter';
end $$;

reset role;
set local role service_role;
set local request.jwt.claims = '{"role":"service_role"}';
do $$
declare r record;
begin
  for r in select * from s1 where nr >= 22 loop
    execute 'select * from public.' || r.anrop;
  end loop;
  raise notice 'S1: servern läste 13 rapporter';
end $$;
rollback;
