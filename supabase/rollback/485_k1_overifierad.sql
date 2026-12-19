-- 485: återställning. Kör före 466:s återställning. Lägger tillbaka 466:s exakta funktionskällor och stoppar om någon
-- av dem har ändrats efter 485. Händelser namnkontroll_ej_aktiv_485 och godkända förslag står kvar.
do $ater485$
declare r record;
begin
  if to_regclass('public.zeus_kalla_485') is null then return; end if;
  for r in select * from public.zeus_kalla_485 loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '485: senare ändring i %', r.fn;
    end if;
    execute r.fore;
  end loop;
end $ater485$;
drop function if exists public.zeus_selftest_k1_overifierad_485();
drop function if exists public.zeus_namnkontroll_aktiv_485();
drop function if exists public.zeus_forslagsrad_ok_485(jsonb);
drop table if exists public.zeus_kalla_485;
