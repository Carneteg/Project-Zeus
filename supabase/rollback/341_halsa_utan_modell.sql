-- Återställning av 341: svepet, vyn, reglerna, städningen, registret, loggen, självtestet och inställningarna tas
-- bort, och hälsans öppna ärenden stängs. Inga befintliga funktioner ändrades av 341, så inget behöver återställas. Stängda ärenden (kalla halsa) och frågor som
-- 341 hann göra inaktuella står kvar som historik och öppnas inte igen. En inställning som ägaren har ändrat (varde
-- skilt från standard) står kvar. En andra körning ändrar ingenting.

-- Cronjobbet först, så att svepet inte körs mellan stegen. cron.job finns inte i CI:s stubbar.
do $cron341r$
begin
  if to_regprocedure('cron.unschedule(text)') is not null and to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-halsa-svep') then
      perform cron.unschedule('zeus-halsa-svep');
    end if;
  end if;
end $cron341r$;

-- Hälsans öppna ärenden stängs: ingen stänger dem annars (granskningen L4 på ee63d9d8).
update zeus_arende
   set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
       utfall = '341 återställd: hälsan följer inte längre upp ärendet.'
 where kalla = 'halsa' and status in ('oppen', 'pagar');

drop function if exists zeus_selftest_halsa_341();
drop view if exists zeus_halsa;
drop function if exists zeus_halsa_kor(timestamptz);
drop function if exists zeus_fraga_stada(int);
drop table if exists zeus_fraga_giltighet;
drop function if exists zeus_fraga_giltighet_kontroll_341();
drop function if exists zeus_fraga_giltig_cockpit272_341(uuid);
drop function if exists zeus_fraga_giltig_nasta_steg_341(uuid);
drop function if exists zeus_fraga_giltig_utredning269_341(uuid);
drop function if exists zeus_fraga_giltig_nyckel_341(uuid);
drop function if exists zeus_fraga_efter_nyckel_341(uuid);
drop function if exists zeus_halsa_fynd(timestamptz);
drop function if exists zeus_halsa_regel_natt(timestamptz);
drop function if exists zeus_halsa_regel_fel(timestamptz);
drop function if exists zeus_halsa_regel_hjarta(timestamptz);
drop function if exists zeus_halsa_regel_bygg(timestamptz);
drop function if exists zeus_halsa_regel_familj(timestamptz);
drop function if exists zeus_halsa_regel_ja(timestamptz);
drop function if exists zeus_halsa_regel_arende(timestamptz);
drop function if exists zeus_halsa_cron_jobb(timestamptz);
drop function if exists zeus_halsa_cron_minuter(text);
drop function if exists zeus_halsa_ar_fel(text);
drop function if exists zeus_halsa_rubrik(text);
drop function if exists zeus_halsa_regelnamn();
drop table if exists zeus_halsa_logg;
delete from zeus_installningar
 where nyckel in ('halsa.fel_antal', 'halsa.fel_timmar', 'halsa.bygg_timmar', 'halsa.familj_min', 'halsa.ja_timmar',
                  'halsa.arende_timmar', 'halsa.natt_timmar', 'halsa.max_nya_per_svep', 'halsa.max_stadade_per_svep')
   and varde = standard;
