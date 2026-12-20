-- Återställning av 489 (planerarens instruktion om FLÖDE-rader): tar bort insättningen i zeus_nasta_plan_lagg, så att
-- källan blir exakt som före 489 (md5 68f7b4c4d22a6dcb7028a8c7be78d5b8), och 489:s två funktioner. Ingen data ändrades av
-- 489. Kan köras flera gånger. Kör i en transaktion.
do $tillbaka489$
declare
  f constant regprocedure := 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure;
  nu text := pg_get_functiondef(f);
  b constant text :=
       E'  if coalesce(zeus_installning(''flodesprov.aktiv'') = ''true''::jsonb, false) then  -- 489\n'
    || E'    v_mal := v_mal || zeus_flodesprov_instruktion_489();\n'
    || E'  end if;\n';
begin
  if position(b in nu) > 0 then
    execute replace(nu, b, '');
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '68f7b4c4d22a6dcb7028a8c7be78d5b8' then
    raise exception '489 återställning: zeus_nasta_plan_lagg blev inte som före 489 (md5 %).', md5(pg_get_functiondef(f));
  end if;
end $tillbaka489$;
drop function if exists public.zeus_selftest_flodesprov_planerare_489();
drop function if exists public.zeus_flodesprov_instruktion_489();
