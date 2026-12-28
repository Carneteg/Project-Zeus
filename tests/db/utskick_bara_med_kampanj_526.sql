-- Prov för 526 efter migrationen, i en transaktion som rullas tillbaka. Fel ger RAISE.
\set ON_ERROR_STOP on
begin;
-- Fixturerna läggs in utan triggrar; schemaläggaren körs med dem.
set local session_replication_role = replica;
create temp table p526 as select gen_random_uuid() projekt, gen_random_uuid() kampanj;
insert into board_projects (id, name, status) select projekt, 'prov526', 'aktiv' from p526;
do $p$
declare k uuid := (select kampanj from p526); p uuid := (select projekt from p526); avvikelse text;
begin
  if zeus_utskick_har_arbete_526() then raise exception '526: basen har redan en kampanj'; end if;
  insert into zeus_utskick_kampanjer (id, project_id, status) values (k, p, 'utkast');
  if not zeus_utskick_har_arbete_526() then raise exception '526: ett utkast räknas inte'; end if;
  set local session_replication_role = origin;
  -- Självtestet kör schemaläggaren på riktigt: med en kampanj ska uppdraget skapas.
  select string_agg(detalj, '; ') into avvikelse from zeus_selftest_utskick_kampanj_526() where status <> 'OK';
  if avvikelse is not null then raise exception '526: med kampanj: %', avvikelse; end if;
  if (select detalj from zeus_selftest_utskick_kampanj_526() limit 1) <> 'kampanj t, uppdrag t' then
    raise exception '526: uppdraget skapades inte fast en kampanj väntar';
  end if;
  set local session_replication_role = replica;
  update board_projects set status = 'pausad' where id = p;
  if zeus_utskick_har_arbete_526() then raise exception '526: ett pausat projekt räknas'; end if;
  update board_projects set status = 'aktiv' where id = p;
  update zeus_utskick_kampanjer set status = 'aktiv' where id = k;
  if zeus_utskick_har_arbete_526() then raise exception '526: en aktiv kampanj utan granskning och mandat räknas'; end if;
end $p$;
select 'utskick 526: ok';
rollback;
