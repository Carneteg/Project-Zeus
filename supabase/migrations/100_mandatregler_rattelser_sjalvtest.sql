-- 100: Självtestet för rättelserna i 099. Använder 086:s hjälp för ett godkänt
-- bygge. Rullas tillbaka. Samtidiga anrop prövas med två sessioner i
-- tests/db/samtidighet_099.sh (lokalt och i CI), eftersom ett självtest kör i en enda session.

-- Kör: select * from zeus_selftest_mandatregel_rattelser();
create or replace function zeus_selftest_mandatregel_rattelser()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  tid uuid;
  r1 uuid;
begin
  -- _ och % i ägarens prefix är vanliga tecken, inte jokertecken.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_mandatregel_spara(null, 'write_file', array['foo_/', '%/', 'docs/'], 50, 'Bokstavliga prefix');
    perform zeus_mandatregel_spara(null, 'run_shell', array['npm%', 'pytest', 'python -m unittest'], 50, 'Kommandon med ordgräns');
    perform set_config('request.jwt.claims', agent_claims, true);
    if (zeus_regel_besluta(tid, 'write_file', '{"path": "fooX/index.html"}') ->> 'tillat')::boolean then
      msg := '_ i ett prefix fungerade som jokertecken';
    elsif (zeus_regel_besluta(tid, 'write_file', '{"path": "anything/index.html"}') ->> 'tillat')::boolean then
      msg := '% i ett prefix fungerade som jokertecken';
    elsif not (zeus_regel_besluta(tid, 'write_file', '{"path": "foo_/index.html"}') ->> 'tillat')::boolean
       or not (zeus_regel_besluta(tid, 'write_file', '{"path": "docs/a.md"}') ->> 'tillat')::boolean then
      msg := 'ett bokstavligt prefix matchade inte';
    elsif (zeus_regel_besluta(tid, 'write_file', '{"path": "docsX/a.md"}') ->> 'tillat')::boolean then
      msg := 'ett sökvägsprefix matchade utan mappgräns';
    elsif (zeus_regel_besluta(tid, 'run_shell', '{"command": "npm test"}') ->> 'tillat')::boolean
       or (zeus_regel_besluta(tid, 'run_shell', '{"command": "npmx"}') ->> 'tillat')::boolean then
      msg := '% i ett kommandoprefix fungerade som jokertecken';
    elsif (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytestx -q"}') ->> 'tillat')::boolean
       or (zeus_regel_besluta(tid, 'run_shell', '{"command": "python -m unittestx"}') ->> 'tillat')::boolean then
      msg := 'ett kommando matchade utan ordgräns';
    elsif not (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest"}') ->> 'tillat')::boolean
       or not (zeus_regel_besluta(tid, 'run_shell', '{"command": "python -m unittest discover -s tests"}') ->> 'tillat')::boolean then
      msg := 'ett kommando med ordgräns matchade inte';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'prefix: _ och % är bokstavliga, sökvägar kräver mappgräns och kommandon ordgräns';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- En stängd regel gäller inte; taket räknar loggade ja.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    perform set_config('request.jwt.claims', owner_claims, true);
    r1 := (zeus_mandatregel_spara(null, 'run_shell', array['pytest'], 1, 'Ett per dygn') ->> 'regel_id')::uuid;
    perform set_config('request.jwt.claims', agent_claims, true);
    if not (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest"}') ->> 'tillat')::boolean then
      msg := 'det första beslutet blev nej';
    elsif (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest"}') ->> 'tillat')::boolean then
      msg := 'taket på ett per dygn höll inte';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_mandatregel_spara(null, 'run_shell', array['pytest'], 5, 'Fem per dygn', r1);
      perform zeus_mandatregel_stang((select id from zeus_mandatregler where ersatter = r1));
      perform set_config('request.jwt.claims', agent_claims, true);
      if (zeus_regel_besluta(tid, 'run_shell', '{"command": "pytest"}') ->> 'tillat')::boolean then
        msg := 'en stängd regel gällde fortfarande';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'tak och stängning: taket räknar loggade ja, en stängd regel gäller inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'beslutet låser den valda regeln och matchar utan LIKE';
  ok := pg_get_functiondef('zeus_regel_besluta(uuid,text,jsonb)'::regprocedure) like '%for update%'
    and pg_get_functiondef('zeus_regel_besluta(uuid,text,jsonb)'::regprocedure) not like '% like p %'
    and pg_get_functiondef('zeus_regel_besluta(uuid,text,jsonb)'::regprocedure) like '%zeus_regel_matchar%';
  detalj := case when ok then 'ok' else 'låset saknas eller LIKE finns kvar' end; return next;
end $$;

revoke execute on function zeus_selftest_mandatregel_rattelser() from public, anon, authenticated;
grant execute on function zeus_selftest_mandatregel_rattelser() to service_role;
