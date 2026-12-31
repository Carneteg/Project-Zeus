-- 510, återställ före M1 och efter M3. Kör i en transaktion.
-- Ingen beläggshistorik får försvinna. M2 utan integrering har inga rader;
-- finns det data stoppas återställningen tills ett separat bevarande beslutats.
do $bevara$
begin
  if to_regclass('public.zeus_lardom_belagg_510') is not null then
    lock table public.zeus_lardom_belagg_510 in access exclusive mode;
    if exists (select from public.zeus_lardom_belagg_510) then
      raise exception '510: återställning stoppad; privata belägg måste bevaras';
    end if;
  end if;
end $bevara$;
drop function if exists public.zeus_selftest_gemensamma_lardomar_510();
drop function if exists public.zeus_lardom_gemensamma_510();
drop function if exists public.zeus_lardom_stod_510();
drop function if exists public.zeus_lardom_aterkalla_510(bigint);
drop function if exists public.zeus_lardom_registrera_510(bigint);
drop function if exists public.zeus_lardom_kalla_510(bigint);
drop function if exists public.zeus_lardom_regel_510(text);
drop function if exists public.zeus_lardom_klass_510(text,text);
drop table if exists public.zeus_lardom_belagg_510;
