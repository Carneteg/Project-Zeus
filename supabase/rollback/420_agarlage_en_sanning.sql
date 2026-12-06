-- Återställ 420: källan zeus_agarlage(), hjälpfunktionerna zeus_agarlage_vantar(), zeus_agarlage_tid(timestamptz),
-- zeus_agarlage_klass(text, jsonb) och zeus_agarlage_motsagelse(text, text) och självtestet zeus_selftest_agarlage_420()
-- tas bort. 420 ändrade inga andra funktioner, vyer, tabeller eller rader, så inget annat återställs och inga rader
-- skrivs. Kommandobryggan visar då talen som okända ("?", "okänt"), aldrig 0, tills 420 installeras igen.
-- Kan köras igen.
do $ater420$
begin
  drop function if exists public.zeus_selftest_agarlage_420();
  drop function if exists public.zeus_agarlage();
  drop function if exists public.zeus_agarlage_vantar();
  drop function if exists public.zeus_agarlage_klass(text, jsonb);
  drop function if exists public.zeus_agarlage_motsagelse(text, text);
  drop function if exists public.zeus_agarlage_tid(timestamptz);
end $ater420$;
