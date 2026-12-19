-- 460 P0.4: Månadskostnad och molnkö. Installation.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_moln_kokopplad()', '196287639f793e256dc252cbe3b07419', 'df70778540643d2c095117a798b8f268'),
    (1, 'public.zeus_selftest_moln_bygge()', '5934bf9fa4f6cfc95abe56e973b8a4ba', '87af7aaf152b0984afbbd3ee41fc0513'),
    (2, 'public.zeus_selftest_granskare_valfri_276()', '93795aa8162f5cff32e7cbd3a98d268d', 'cfc03a4a75b18b0606237e9313978129')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '460: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$  v_k uuid;$g$, $ny$  v_k uuid;
  v_bas numeric;
  v_rader bigint;$ny$);
        d := replace(d, $g$  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update zeus_installningar set varde = '8'$g$, $ny$  update zeus_installningar set varde = '8'$ny$);
        d := replace(d, $g$  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172'$g$, $ny$  perform set_config('zeus.moln_korning_fn', '', true);
  select coalesce(sum(kostnad_sek), 0) into v_bas from zeus_moln_korningar
   where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  -- Inställningen kräver heltal. Avrunda nedåt så att provet aldrig får mer utrymme.
  v_bas := floor(v_bas);
  update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172'$ny$);
        d := replace(d, $g$v_k := zeus_moln_begar();$g$, $ny$v_k := zeus_moln_begar();
  if v_k is null then
    test := 'begäran om molnkörning';
    ok := false; detalj := coalesce(zeus_moln_hinder(), 'ingen körning utan känt hinder');
    return next;
    raise exception 'zeus_selftest_rollback';
  end if;$ny$);
        d := replace(d, $g$update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers$g$, $ny$update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers$ny$);
        d := replace(d, $g$update zeus_installningar set varde = '2' where nyckel = 'moln.tak_sek_per_manad';$g$, $ny$update zeus_installningar set varde = to_jsonb(2 + v_bas) where nyckel = 'moln.tak_sek_per_manad';$ny$);
        d := replace(d, $g$tak_sek = 100)$g$, $ny$tak_sek = 100 + v_bas)$ny$);
        d := replace(d, $g$msg := coalesce(msg || '; ', '') || 'en direkt update gick igenom';$g$, $ny$get diagnostics v_rader = row_count;
    msg := coalesce(msg || '; ', '') || case when v_rader = 0 then 'ingen rad att pröva'
      else 'en direkt update gick igenom' end;$ny$);
        d := replace(d, $g$msg := coalesce(msg || '; ', '') || 'en delete gick igenom';$g$, $ny$get diagnostics v_rader = row_count;
    msg := coalesce(msg || '; ', '') || case when v_rader = 0 then 'ingen rad att pröva'
      else 'en delete gick igenom' end;$ny$);
      when 1 then
        d := replace(d, $g$  v_k uuid;$g$, $ny$  v_k uuid;
  v_bas numeric;$ny$);
        d := replace(d, $g$    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8'$g$, $ny$    update zeus_installningar set varde = '8'$ny$);
        d := replace(d, $g$    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status$g$, $ny$    perform set_config('zeus.moln_korning_fn', '', true);
    select coalesce(sum(kostnad_sek), 0) into v_bas from zeus_moln_korningar
     where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
         = date_trunc('month', now() at time zone 'Europe/Stockholm');
    -- Inställningen kräver heltal. Avrunda nedåt så att provet aldrig får mer utrymme.
    v_bas := floor(v_bas);
    update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
    update agent_tasks set status$ny$);
        d := replace(d, $g$v_k := zeus_moln_begar_intern();$g$, $ny$v_k := zeus_moln_begar_intern();
    if v_k is null then
      test := 'begäran om molnkörning';
      ok := false; detalj := coalesce(zeus_moln_bygghinder(), 'ingen körning utan känt hinder');
      return next;
      raise exception 'zeus_selftest_rollback';
    end if;$ny$);
      when 2 then
        d := replace(d, $g$  v_k uuid;$g$, $ny$  v_k uuid;
  v_bas numeric;$ny$);
        d := replace(d, $g$    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8'$g$, $ny$    update zeus_installningar set varde = '8'$ny$);
        d := replace(d, $g$    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status$g$, $ny$    perform set_config('zeus.moln_korning_fn', '', true);
    select coalesce(sum(kostnad_sek), 0) into v_bas from zeus_moln_korningar
     where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
         = date_trunc('month', now() at time zone 'Europe/Stockholm');
    -- Inställningen kräver heltal. Avrunda nedåt så att provet aldrig får mer utrymme.
    v_bas := floor(v_bas);
    update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
    update agent_tasks set status$ny$);
        d := replace(d, $g$v_k := zeus_moln_begar_intern();$g$, $ny$v_k := zeus_moln_begar_intern();
    if v_k is null then
      test := 'begäran om molnkörning';
      ok := false; detalj := coalesce(zeus_moln_bygghinder(), 'ingen körning utan känt hinder');
      return next;
      raise exception 'zeus_selftest_rollback';
    end if;$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '460: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

-- P0.4: kontrollera även villkor som en tom bas inte kan skilja från den gamla källan.
create function public.zeus_selftest_natt_moln_460()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $nattprov$
declare
  d text := pg_get_functiondef('public.zeus_selftest_moln_kokopplad()'::regprocedure);
begin
  return query select '1. Månadsbas, null-vakt och radantal i molnproven',
    not exists (
      select from unnest(array['public.zeus_selftest_moln_kokopplad()'::regprocedure,
                               'public.zeus_selftest_moln_bygge()'::regprocedure,
                               'public.zeus_selftest_granskare_valfri_276()'::regprocedure]) f
       where pg_get_functiondef(f) not like '%into v_bas%coalesce(klar_at, begard_at)%to_jsonb(100 + v_bas)%if v_k is null%'
    ) and d like '%to_jsonb(2 + v_bas)%tak_sek = 100 + v_bas%'
      and array_length(string_to_array(d, 'get diagnostics v_rader = row_count;'), 1) = 3, 'Källkontroll 460';

  -- Kör de ändrade proven och återställ även om ett underprov skulle lämna rader.
  begin
    -- Köprovet använder SET ROLE som PostgreSQL nekar i SECURITY DEFINER.
    -- Kontrollera hela källan här. Nattprov 460 kör även köprovet direkt (13/13).
    return query select '2. Köprovets källa inklusive rollbyte och månadsvy',
      md5(d) = 'df70778540643d2c095117a798b8f268', md5(d);
    return query select '3. moln_bygge', count(*) = 10 and count(*) filter (where t.ok is true) = 10,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_moln_bygge() t;
    return query select '4. granskare_valfri_276', count(*) = 12 and count(*) filter (where t.ok is true) = 12,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_granskare_valfri_276() t;
    raise sqlstate 'Z0460' using message = 'Återställ nattprovet';
  exception when sqlstate 'Z0460' then null;
  end;
end $nattprov$;
revoke all on function public.zeus_selftest_natt_moln_460() from public, anon, authenticated, service_role;
