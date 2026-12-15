-- 462 P0.4: Historiska granskarprov på samma anslutning. Installation.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_granskarprov_368()', '00da5663bed1c8fdb6caaf423ca8196a', '03b843ef02a54c28ae546e20b34d1f0d')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '462: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$n int; tk uuid;$g$, $ny$n int; n_prov bigint; tk uuid;$ny$);
        d := replace(d, $g$        n := (select version from zeus_modellanslutningar where id = c);$g$, $ny$        select count(*) into n_prov from zeus_modellanslutning_prov where connection_id = c;
        n := (select version from zeus_modellanslutningar where id = c);$ny$);
        d := replace(d, $g$(select count(*) from zeus_modellanslutning_prov where connection_id = c) <> 1 then$g$, $ny$(select count(*) from zeus_modellanslutning_prov where connection_id = c) <> n_prov
           or (select count(*) from zeus_modellanslutning_prov where connection_id = c
                 and status in ('claimed', 'transport', 'reconcile')) <> 1 then$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '462: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

-- P0.4: kontrollera även villkor som en tom bas inte kan skilja från den gamla källan.
create function public.zeus_selftest_natt_granskarprov_462()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $nattprov$
declare
  d text := pg_get_functiondef('public.zeus_selftest_granskarprov_368()'::regprocedure);
begin
  return query select '1. Samma antal på anslutningen och exakt ett aktivt prov',
    d like '%zeus_modellanslutning_claim(c)%into n_prov from zeus_modellanslutning_prov where connection_id = c;%zeus_granskarprov_bestall(gl, gm)%prov_pagar%where connection_id = c) <> n_prov%'
      and d like $prov$%where connection_id = c%and status in ('claimed', 'transport', 'reconcile')) <> 1%$prov$, 'Källkontroll 462';

  -- Kör de ändrade proven och återställ även om ett underprov skulle lämna rader.
  begin
    return query select '2. granskarprov_368', count(*) = 9 and count(*) filter (where t.ok is true) = 9,
      count(*) filter (where t.ok is true) || '/' || count(*) from public.zeus_selftest_granskarprov_368() t;
    raise sqlstate 'Z0462' using message = 'Återställ nattprovet';
  exception when sqlstate 'Z0462' then null;
  end;
end $nattprov$;
revoke all on function public.zeus_selftest_natt_granskarprov_462() from public, anon, authenticated, service_role;
