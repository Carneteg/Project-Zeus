-- Prov för 525 efter migrationen: självtestet, återställningen och migrationen igen. Rullas tillbaka. Fel ger RAISE.
begin;
create temp table efter525 as select * from zeus_routing;
do $p$ begin
  if exists (select 1 from zeus_selftest_routning_agentrader_525() where status <> 'OK') then raise exception '525: självtestet föll'; end if;
end $p$;
\ir ../../supabase/rollback/525_routning_utan_agentrader.sql
do $p$ begin
  if (select string_agg(model, ',' order by ordning) from zeus_routing where klass = 'koda-stor' and ordning <= 3)
     is distinct from 'claude-code,codex,jules' then raise exception '525: återställningen lade inte tillbaka raderna'; end if;
end $p$;
\ir ../../supabase/migrations/525_routning_utan_agentrader.sql
do $p$ begin
  if exists ((table efter525 except table zeus_routing) union all (table zeus_routing except table efter525)) then
    raise exception '525: en annan rad ändrades';
  end if;
end $p$;
select '525: ok';
rollback;
