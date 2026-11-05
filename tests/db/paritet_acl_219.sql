-- 219: vyn zeus_prognos_utfall och zeus_projekt_export prövade som de riktiga rollerna (inte som postgres,
-- som går förbi RLS). Ägaren ser sitt projekt; en annan inloggad ser inga rader och får inte exportera;
-- anon får varken läsa vyn eller anropa funktionen. Allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  p1 uuid := '00000000-0000-4000-8000-000000000219'; p2 uuid := '00000000-0000-4000-8000-000000000220';
  n int; e jsonb; nekad boolean;
begin
  insert into board_projects (id, name, status) values (p1, 'acl-219 a', 'pausad'), (p2, 'acl-219 b', 'pausad');
  insert into zeus_forsok (project_id, uppgiftstyp, resultat, roll, verktyg, kostnad_sek, prognos_sek)
  values (p1, 'bygg', 'godkand', 'bygg', '{}', 12, 10), (p2, 'bygg', 'godkand', 'bygg', '{}', 5, 5);

  -- Ägaren.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  execute 'set local role authenticated';
  select count(*) into n from zeus_prognos_utfall where project_id in (p1, p2);
  if n <> 2 then raise exception '219 ACL: ägaren såg % celler i vyn, väntat 2', n; end if;
  if (select avvikelse_procent from zeus_prognos_utfall where project_id = p1) <> 20 then
    raise exception '219 ACL: avvikelsen för ägaren blev fel';
  end if;
  e := zeus_projekt_export(p1);
  if jsonb_array_length(e -> 'tabeller' -> 'forsok') <> 1 or (e -> 'projekt') ? 'stripe_account_id' then
    raise exception '219 ACL: ägarens export blev fel: %', e -> 'tabeller' -> 'forsok';
  end if;
  execute 'reset role';

  -- En annan inloggad.
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"selftest@example.invalid"}', true);
  execute 'set local role authenticated';
  select count(*) into n from zeus_prognos_utfall;
  if n <> 0 then raise exception '219 ACL: en annan inloggad såg % celler i vyn', n; end if;
  nekad := false;
  begin
    perform zeus_projekt_export(p1);
  exception when others then nekad := sqlerrm like 'zeus_spärr:%';
  end;
  if not nekad then raise exception '219 ACL: en annan inloggad fick exportera'; end if;
  execute 'reset role';

  -- anon.
  perform set_config('request.jwt.claims', '', true);
  execute 'set local role anon';
  nekad := false;
  begin
    perform 1 from zeus_prognos_utfall limit 1;
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '219 ACL: anon läste vyn'; end if;
  nekad := false;
  begin
    perform zeus_projekt_export(p1);
  exception when insufficient_privilege then nekad := true;
  end;
  if not nekad then raise exception '219 ACL: anon fick anropa exporten'; end if;
  execute 'reset role';
end $$;
-- Självtestet ska gå igenom också när platstaket är fullt, som i drift 2026-11-04 (torrkörningen föll på
-- board_projects_cap): testprojekten skapas som pausade och tar ingen plats.
do $$
declare i int := 0; r record;
begin
  while (select count(*) from board_projects where status = 'aktiv') < public.board_slot_cap() and i < 20 loop
    insert into board_projects (id, name) values (gen_random_uuid(), 'acl-219 fyller platstaket ' || i);
    i := i + 1;
  end loop;
  for r in select * from zeus_selftest_paritet_219() loop
    if not r.ok then raise exception '219: självtestet föll med fullt platstak: % (%)', r.test, r.detalj; end if;
  end loop;
end $$;
rollback;
\echo 'paritet_acl_219: ägaren, annan inloggad och anon ok; självtestet klarar fullt platstak'
