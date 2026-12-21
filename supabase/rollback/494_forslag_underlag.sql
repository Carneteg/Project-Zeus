-- 494: rollpaketet och underlaget tillbaka till källorna före 494, förnyelsen och självtestet bort.
-- Stoppar om en senare migration har ändrat någon av funktionerna. Uppdrag som 494 har avbrutit och beställt om
-- står kvar (de är vanliga förslagsuppdrag). Kör i en transaktion.
do $ater494$
declare r record;
begin
  if to_regclass('public.zeus_kalla_494') is null then
    return;
  end if;
  for r in select * from public.zeus_kalla_494 loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '494: senare ändring i %, återställ den först', r.fn;
    end if;
  end loop;
  for r in select * from public.zeus_kalla_494 loop
    execute r.fore;
  end loop;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-produktforslag-fornya-494') then
      perform cron.unschedule('zeus-produktforslag-fornya-494');
    end if;
  end if;
end $ater494$;
drop function if exists public.zeus_selftest_forslag_underlag_494();
drop function if exists public.zeus_produktforslag_fornya_494();
drop function if exists public.zeus_forslag_kommentarer_494(uuid);
drop function if exists public.zeus_forslag_helhet_494(public.zeus_produktforslag);
drop table if exists public.zeus_kalla_494;
