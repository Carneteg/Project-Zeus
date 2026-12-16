-- Inuti X7:s transaktion. Gå tillbaka till 473 innan dess eget prov.
-- 180:s gamla väg får inte lämna ett bildlöst utkast.
savepoint utan_bild;
update zeus_installningar set varde='"skugga"' where nyckel='fordelning.lage';
do $$
begin
  perform zeus_fordelning_spara_forslag('[]','godkand','Utkast utan bunden bild');
  raise exception '480: bildlöst utkast godtogs';
exception when check_violation then
  if sqlerrm not like '%fordelning_status_480%' then raise; end if;
end $$;
rollback to utan_bild;
do $$
begin
  if (select count(*) from zeus_selftest_fordelning_grind_480() where ok)<>8
     or (select count(*) from zeus_selftest_fordelning() where ok)<>10
     or (select count(*) from zeus_selftest_grundstabilitet_472() where ok)<>20
     then raise exception '480 eller tidigare kontrakt föll'; end if;
end $$;

savepoint sent;
drop trigger beslut_480 on zeus_fordelning_beslut;
create trigger beslut_480 after insert or update on zeus_fordelning_beslut
for each row execute function zeus_beslutsgrind_480();
do $$
begin
  if not exists(select from zeus_selftest_fordelning_grind_480() where test='före skrivning' and not ok)
    then raise exception 'missade sen verifiering'; end if;
end $$;
rollback to sent;

savepoint veto;
do $$
begin
  execute replace(pg_get_functiondef('zeus_kvitto_480(uuid,uuid)'::regprocedure),
    'and not exists','and true or false and not exists');
  if not exists(select from zeus_selftest_fordelning_grind_480() where test='negativ verifiering' and not ok)
    then raise exception 'missade borttaget veto'; end if;
end $$;
rollback to veto;

savepoint dubbel;
drop index en_bekraftad_480;
do $$
begin
  execute replace(pg_get_functiondef('zeus_forslagsgrind_480()'::regprocedure),
    'set status=''ersatt'' where','set status=''ersatt'' where false and');
  if not exists(select from zeus_selftest_fordelning_grind_480() where test='en per månad' and not ok)
    then raise exception 'missade dubbel version'; end if;
end $$;
rollback to dubbel;

\ir ../../supabase/rollback/480_fordelning_grind.sql
savepoint december;
-- Samma månad oavsett när CI kör. 180 bekräftar direkt utan verifiering.
create or replace function public.zeus_manad_nu() returns date language sql stable
set search_path=public as $$select date '2026-12-01'$$;
update zeus_installningar set varde='"skugga"' where nyckel='fordelning.lage';
select zeus_fordelning_spara_forslag('[]','godkand','December utan verifiering nr 1');
select zeus_fordelning_spara_forslag('[]','godkand','December utan verifiering nr 2');
\ir ../../supabase/migrations/480_fordelning_grind.sql
do $$
begin
  if (select count(*) from zeus_fordelning_forslag where status='bekraftad'
      and sammanfattning like 'December utan verifiering%')<>2 then raise exception 'historik ändrad'; end if;
  if (select count(*) from zeus_selftest_fordelning_grind_480() where ok)<>8
    then raise exception 'december'; end if;
  raise notice '480 8/8, 180 10/10, 472 20/20, tre mutationer, december och rollback';
end $$;
rollback to december;
