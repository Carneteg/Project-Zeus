-- 299: molnet slås på (åtgärdsplanen K2).
--
-- Ägarbeslut Tobias 2026-11-12: "Molnet skall slås på". Molnet stängdes av 2026-11-10 08:03 svensk tid och har
-- sedan dess hållits av medan 285, 271, 270, 287, 292, 294 och 295 installerades. Alla är nu i drift.
--
-- Den här migrationen sätter bara exekverare.molnet till true. Ändringen loggas av zeus_installningar_logg
-- (zeus_installning_logg) och kan ångras med zeus_installning_angra eller genom att sätta värdet till false igen.
-- Inga spärrar, tak, behörigheter eller andra inställningar ändras. Taken som gäller oförändrat: moln.tak_sek_per_manad,
-- budget.manadstak_totalt_sek och vaxel.manadstak_sek. zeus_moln_hinder avgör som förut om en körning får starta.
--
-- Vad som händer efteråt: molnsvepet (varje minut) begär en körning för nästa väntande uppdrag i arbetsytan zeus, en
-- körning i taget. Startvägen för kvittona (287/295) börjar lägga kontrollprov för byggvägar utan färskt kvitto.
--
-- Återställning: update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet'.

do $ordning299$ begin
  if to_regprocedure('zeus_moln_hinder(uuid)') is null
     or to_regprocedure('zeus_kvitto_startvag_schemalagd_295(text)') is null then
    raise exception '299 kräver 252 och 295';
  end if;
  if not exists (select 1 from zeus_installningar where nyckel = 'exekverare.molnet') then
    raise exception '299: inställningen exekverare.molnet saknas';
  end if;
end $ordning299$;

update zeus_installningar set varde = 'true'
 where nyckel = 'exekverare.molnet' and varde is distinct from 'true'::jsonb;

-- ================================================================ självtest
-- Läser bara. Två delar.
create or replace function zeus_selftest_molnet_299()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v text;
begin
  test := '1. exekverare.molnet är på';
  ok := coalesce((zeus_installning('exekverare.molnet') #>> '{}')::boolean, false);
  detalj := case when ok then 'på' else 'av' end; return next;

  test := '2. molnets hinder är inte längre molnet_av';
  v := zeus_moln_hinder();
  ok := v is distinct from 'molnet_av';
  detalj := coalesce(v, 'inget hinder'); return next;
end $$;
revoke all on function zeus_selftest_molnet_299() from public, anon, authenticated, service_role;
