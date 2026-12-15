-- 460 P0.4: Månadskostnad och molnkö. Återställning.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_moln_kokopplad()', 'df70778540643d2c095117a798b8f268', '196287639f793e256dc252cbe3b07419'),
    (1, 'public.zeus_selftest_moln_bygge()', '87af7aaf152b0984afbbd3ee41fc0513', '5934bf9fa4f6cfc95abe56e973b8a4ba'),
    (2, 'public.zeus_selftest_granskare_valfri_276()', 'cfc03a4a75b18b0606237e9313978129', '93795aa8162f5cff32e7cbd3a98d268d')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '460: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$get diagnostics v_rader = row_count;
    msg := coalesce(msg || '; ', '') || case when v_rader = 0 then 'ingen rad att pröva'
      else 'en delete gick igenom' end;$g$, $ny$msg := coalesce(msg || '; ', '') || 'en delete gick igenom';$ny$);
        d := replace(d, $g$get diagnostics v_rader = row_count;
    msg := coalesce(msg || '; ', '') || case when v_rader = 0 then 'ingen rad att pröva'
      else 'en direkt update gick igenom' end;$g$, $ny$msg := coalesce(msg || '; ', '') || 'en direkt update gick igenom';$ny$);
        d := replace(d, $g$tak_sek = 100 + v_bas)$g$, $ny$tak_sek = 100)$ny$);
        d := replace(d, $g$update zeus_installningar set varde = to_jsonb(2 + v_bas) where nyckel = 'moln.tak_sek_per_manad';$g$, $ny$update zeus_installningar set varde = '2' where nyckel = 'moln.tak_sek_per_manad';$ny$);
        d := replace(d, $g$update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers$g$, $ny$update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers$ny$);
        d := replace(d, $g$v_k := zeus_moln_begar();
  if v_k is null then
    test := 'begäran om molnkörning';
    ok := false; detalj := coalesce(zeus_moln_hinder(), 'ingen körning utan känt hinder');
    return next;
    raise exception 'zeus_selftest_rollback';
  end if;$g$, $ny$v_k := zeus_moln_begar();$ny$);
        d := replace(d, $g$  perform set_config('zeus.moln_korning_fn', '', true);
  select coalesce(sum(kostnad_sek), 0) into v_bas from zeus_moln_korningar
   where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
       = date_trunc('month', now() at time zone 'Europe/Stockholm');
  -- Inställningen kräver heltal. Avrunda nedåt så att provet aldrig får mer utrymme.
  v_bas := floor(v_bas);
  update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172'$g$, $ny$  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172'$ny$);
        d := replace(d, $g$  update zeus_installningar set varde = '8'$g$, $ny$  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update zeus_installningar set varde = '8'$ny$);
        d := replace(d, $g$  v_k uuid;
  v_bas numeric;
  v_rader bigint;$g$, $ny$  v_k uuid;$ny$);
      when 1 then
        d := replace(d, $g$v_k := zeus_moln_begar_intern();
    if v_k is null then
      test := 'begäran om molnkörning';
      ok := false; detalj := coalesce(zeus_moln_bygghinder(), 'ingen körning utan känt hinder');
      return next;
      raise exception 'zeus_selftest_rollback';
    end if;$g$, $ny$v_k := zeus_moln_begar_intern();$ny$);
        d := replace(d, $g$    perform set_config('zeus.moln_korning_fn', '', true);
    select coalesce(sum(kostnad_sek), 0) into v_bas from zeus_moln_korningar
     where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
         = date_trunc('month', now() at time zone 'Europe/Stockholm');
    -- Inställningen kräver heltal. Avrunda nedåt så att provet aldrig får mer utrymme.
    v_bas := floor(v_bas);
    update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
    update agent_tasks set status$g$, $ny$    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status$ny$);
        d := replace(d, $g$    update zeus_installningar set varde = '8'$g$, $ny$    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8'$ny$);
        d := replace(d, $g$  v_k uuid;
  v_bas numeric;$g$, $ny$  v_k uuid;$ny$);
      when 2 then
        d := replace(d, $g$v_k := zeus_moln_begar_intern();
    if v_k is null then
      test := 'begäran om molnkörning';
      ok := false; detalj := coalesce(zeus_moln_bygghinder(), 'ingen körning utan känt hinder');
      return next;
      raise exception 'zeus_selftest_rollback';
    end if;$g$, $ny$v_k := zeus_moln_begar_intern();$ny$);
        d := replace(d, $g$    perform set_config('zeus.moln_korning_fn', '', true);
    select coalesce(sum(kostnad_sek), 0) into v_bas from zeus_moln_korningar
     where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
         = date_trunc('month', now() at time zone 'Europe/Stockholm');
    -- Inställningen kräver heltal. Avrunda nedåt så att provet aldrig får mer utrymme.
    v_bas := floor(v_bas);
    update zeus_installningar set varde = to_jsonb(100 + v_bas) where nyckel = 'moln.tak_sek_per_manad';
    update agent_tasks set status$g$, $ny$    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status$ny$);
        d := replace(d, $g$    update zeus_installningar set varde = '8'$g$, $ny$    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8'$ny$);
        d := replace(d, $g$  v_k uuid;
  v_bas numeric;$g$, $ny$  v_k uuid;$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '460: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

drop function public.zeus_selftest_natt_moln_460();
