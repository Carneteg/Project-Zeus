-- Återställning av 489 (planerarens instruktion om FLÖDE-rader): tar bort insättningen i zeus_nasta_plan_lagg, flyttar
-- tillbaka kontrollsummorna i 409:s och 439:s självtester och tar bort 489:s tre funktioner. Efteråt är källorna exakt
-- som före 489:
--   zeus_nasta_plan_lagg 68f7b4c4d22a6dcb7028a8c7be78d5b8, zeus_selftest_planstopp_409 631a5cf2cdc943bf1de8117176b9ff8c,
--   zeus_selftest_kritisk_omforsok_439 cc958088a2014522240e6178c1b32194.
-- Ingen data ändrades av 489. Kan köras flera gånger. Kör i en transaktion, och före 466:s återställning (466 stoppar
-- på en senare ändring i zeus_nasta_plan_lagg).
do $tillbaka489$
declare
  f constant regprocedure := 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure;
  nu text := pg_get_functiondef(f);
  b constant text :=
       E'  if coalesce(zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb, false) then  -- 489\n'
    || E'    v_mal := zeus_flodesprov_infoga_489(v_mal);\n'
    || E'  end if;\n';
  r record;
  k text;
begin
  if position(b in nu) > 0 then
    execute replace(nu, b, '');
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '68f7b4c4d22a6dcb7028a8c7be78d5b8' then
    raise exception '489 återställning: zeus_nasta_plan_lagg blev inte som före 489 (md5 %).', md5(pg_get_functiondef(f));
  end if;
  for r in select * from (values
      ('zeus_selftest_planstopp_409()', '631a5cf2cdc943bf1de8117176b9ff8c', '03ff9b66d515262d5d9539ea94ec61ad'),
      ('zeus_selftest_kritisk_omforsok_439()', 'cc958088a2014522240e6178c1b32194', '49a28882b926f8387cc39383b680be3a'))
      v(fn, fore, efter) loop
    if to_regprocedure('public.' || r.fn) is null then
      continue;
    end if;
    k := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(k) = r.efter then
      execute replace(replace(k, 'eab6ea8f96f68d73fe7658af33c75569', '68f7b4c4d22a6dcb7028a8c7be78d5b8'),
                      '03ff9b66d515262d5d9539ea94ec61ad', '631a5cf2cdc943bf1de8117176b9ff8c');
      k := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    end if;
    if md5(k) <> r.fore then
      raise exception '489 återställning: % blev inte som före 489 (md5 %).', r.fn, md5(k);
    end if;
  end loop;
end $tillbaka489$;
drop function if exists public.zeus_selftest_flodesprov_planerare_489();
drop function if exists public.zeus_flodesprov_infoga_489(text);
drop function if exists public.zeus_flodesprov_instruktion_489();
