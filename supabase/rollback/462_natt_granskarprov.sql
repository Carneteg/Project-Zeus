-- 462 P0.4: Historiska granskarprov på samma anslutning. Återställning.
do $natt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    (0, 'public.zeus_selftest_granskarprov_368()', '03b843ef02a54c28ae546e20b34d1f0d', '00da5663bed1c8fdb6caaf423ca8196a')
  ) v(n, fn, fore, efter) order by n loop
    d := pg_get_functiondef(to_regprocedure(r.fn));
    if md5(d) is distinct from r.fore then
      raise exception '462: oväntad källa för % (%)', r.fn, md5(d);
    end if;
    case r.n
      when 0 then
        d := replace(d, $g$(select count(*) from zeus_modellanslutning_prov where connection_id = c) <> n_prov
           or (select count(*) from zeus_modellanslutning_prov where connection_id = c
                 and status in ('claimed', 'transport', 'reconcile')) <> 1 then$g$, $ny$(select count(*) from zeus_modellanslutning_prov where connection_id = c) <> 1 then$ny$);
        d := replace(d, $g$        select count(*) into n_prov from zeus_modellanslutning_prov where connection_id = c;
        n := (select version from zeus_modellanslutningar where id = c);$g$, $ny$        n := (select version from zeus_modellanslutningar where id = c);$ny$);
        d := replace(d, $g$n int; n_prov bigint; tk uuid;$g$, $ny$n int; tk uuid;$ny$);
    end case;
    execute d;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '462: fel slutkälla för %', r.fn;
    end if;
  end loop;
end $natt$;

drop function public.zeus_selftest_natt_granskarprov_462();
