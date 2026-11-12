-- Återställning av 301: provbänkens delade nycklar inaktiveras och funktionerna tas bort.
--
-- Bara raderna som 301 lade (zeus_secret_audit med aktor 'migration 301 …') inaktiveras. Vault-posten rörs inte,
-- eftersom den delas med zeus och de andra arbetsytorna. Inget raderas; loggen får en rad per inaktiverad nyckel.
-- Körs i en transaktion av ägaren (databasens ägare), efter ett ja från Tobias.

begin;

select set_config('zeus.secret_fn', '1', true);

with lagda as (
  select a.secret_id from zeus_secret_audit a
   where a.aktor = 'migration 301 (Tobias ja 2026-11-12)' and a.handling = 'kopierad till arbetsyta'
), av as (
  update zeus_secrets s set aktiv = false, updated_at = now()
    from lagda l where s.id = l.secret_id and s.aktiv
  returning s.id, s.kind, s.last4
)
insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
select id, 'inaktiverad', 'återställning 301', format('%s i provbank, slutade på %s; Vault-posten delas och är orörd', kind, last4)
  from av;

select set_config('zeus.secret_fn', '', true);

drop function if exists zeus_selftest_provbank_nycklar_301();
drop function if exists zeus_provbank_dela_nycklar();

commit;
