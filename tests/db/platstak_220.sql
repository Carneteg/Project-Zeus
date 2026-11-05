-- 220: självtesterna aterstallning, leveranssteg och driftstatus med full portfölj, som i drift
-- 2026-11-05 (3 av 3 platser upptagna). Före 220 föll aterstallning och leveranssteg på platstaket.
-- Provet visar först att portföljen verkligen är full, sedan att alla tre självtester är gröna och att
-- inställningarna och portföljen är oförändrade efteråt. Allt rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  aktiva int; fore text; efter text; r record; fel text := '';
begin
  insert into board_projects (name, thesis, status) values ('platstak-220 fyllnad', 'prov', 'pausad');
  update board_projects set status = 'aktiv' where name = 'platstak-220 fyllnad';
  select count(*) into aktiva from board_projects where status = 'aktiv';
  update zeus_installningar set varde = to_jsonb(aktiva) where nyckel in ('boardos.platser_fran_start', 'boardos.platser_max');
  begin
    insert into board_projects (name, thesis, status) values ('platstak-220 över', 'prov', 'aktiv');
    raise exception '220: portföljen var inte full; provet prövade inget';
  exception when others then
    if sqlerrm not like 'Platstaket är nått%' then raise; end if;
  end;

  select md5(coalesce((select string_agg(x.id::text || x.status, '|' order by x.id) from board_projects x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into fore;
  for r in select 'aterstallning' f, t.* from zeus_selftest_aterstallning() t
           union all select 'leveranssteg', t.* from zeus_selftest_leveranssteg() t
           union all select 'driftstatus', t.* from zeus_selftest_driftstatus() t loop
    if not r.ok then fel := fel || r.f || ': ' || r.test || ' (' || r.detalj || '); '; end if;
  end loop;
  select md5(coalesce((select string_agg(x.id::text || x.status, '|' order by x.id) from board_projects x), '')
          || coalesce((select string_agg(x.nyckel || x.varde::text, '|' order by x.nyckel) from zeus_installningar x), ''))
    into efter;
  if fel <> '' then raise exception '220: självtest rött med full portfölj: %', fel; end if;
  if fore <> efter then raise exception '220: självtesterna lämnade ändrade projekt eller inställningar efter sig'; end if;
end $$;
rollback;
