-- 317: mutationsprov för frysningen av ägarens beslut efter svaret (Tobias: "Ja, frys i 316").
-- Självtestet zeus_selftest_frys_agarbeslut_317 ska vara grönt i alla 16 delar. Varje mutation tar bort ett skydd i
-- triggerfunktionen (zeus_agarbeslut_frys_317), constraint-triggern (zeus_agarbeslut_frys_317) eller rättigheterna,
-- och ska ge rött i just det fallet; selftest.sh räknar raderna "... fångas av ...". Varje
-- mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh som postgres.
\set ON_ERROR_STOP on
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_frys_agarbeslut_317() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '317: självtestet är rött: %', fel; end if;
  if n <> 16 then raise exception '317: självtestet gav % rader, väntade 16', n; end if;
end $$;

create function pg_temp.rott(p_mutation text, p_fall int[]) returns text language plpgsql as $$
declare v_rott int[];
begin
  select array_agg(n::int order by n) into v_rott
    from zeus_selftest_frys_agarbeslut_317() with ordinality t(test, ok, detalj, n) where ok is not true;
  if v_rott is null or not (v_rott @> p_fall) then
    raise exception '317: mutationen (%) fångades inte: röda fall %, väntade %', p_mutation, coalesce(v_rott::text, 'inga'), p_fall;
  end if;
  return p_mutation || ' fångas av ' || p_fall::text;
end $$;
create function pg_temp.mutera317(p_fn text, p_gammal text, p_ny text, p_fall int[], p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn::regprocedure);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  if position(p_gammal in substr(v_def, position(p_gammal in v_def) + 1)) > 0 then
    raise exception 'mutationen (%) hittar texten mer än en gång', p_namn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott(p_namn, p_fall);
end $$;
create function pg_temp.trigger317(p_sql text, p_fall int[], p_namn text) returns text language plpgsql as $$
begin
  execute p_sql;
  return pg_temp.rott(p_namn, p_fall);
end $$;

-- 1. typ fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.typ is distinct from old.typ then ''typ''\n', '',
                         array[4], 'typ fryses inte');
rollback;
-- 2. id fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.id is distinct from old.id then ''id''\n', '',
                         array[4], 'id fryses inte');
rollback;
-- 3. bunt fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.bunt is distinct from old.bunt then ''bunt''\n', '',
                         array[5, 12], 'bunt fryses inte');
rollback;
-- 4. pr_nummer fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.pr_nummer is distinct from old.pr_nummer then ''pr_nummer''\n', '',
                         array[6, 13], 'pr_nummer fryses inte');
rollback;
-- 5. migration fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.migration is distinct from old.migration then ''migration''\n', '',
                         array[6], 'migration fryses inte');
rollback;
-- 6. fragat_av fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.fragat_av is distinct from old.fragat_av then ''fragat_av''\n', '',
                         array[7], 'fragat_av fryses inte');
rollback;
-- 7. skapad_at fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.skapad_at is distinct from old.skapad_at then ''skapad_at''\n', '',
                         array[8], 'skapad_at fryses inte');
rollback;
-- 8. besvarad_at fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.besvarad_at is distinct from old.besvarad_at then ''besvarad_at''\n', '',
                         array[8], 'besvarad_at fryses inte');
rollback;
-- 9. besvarad_at får sättas till null (bara ändringar mellan två tider stoppas).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when new.besvarad_at is distinct from old.besvarad_at then',
                         'when new.besvarad_at is not null and new.besvarad_at <> old.besvarad_at then',
                         array[8], 'besvarad_at får bli null');
rollback;
-- 10. forfaller_at fryses inte.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.forfaller_at is distinct from old.forfaller_at then ''forfaller_at''\n', '',
                         array[8], 'forfaller_at fryses inte');
rollback;
-- 11. verkstalld_at kan ändras när den är satt.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()',
                         E'    when old.verkstalld_at is not null and new.verkstalld_at is distinct from old.verkstalld_at then ''verkstalld_at''\n', '',
                         array[9], 'verkstalld_at sätts mer än en gång');
rollback;
-- 12. omklassificerad_at kan ändras när den är satt.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()',
                         E'    when old.omklassificerad_at is not null and new.omklassificerad_at is distinct from old.omklassificerad_at\n      then ''omklassificerad_at''\n', '',
                         array[9], 'omklassificerad_at sätts mer än en gång');
rollback;
-- 13. verkstalld_at fryses helt, också från null: ja -> verkstalld stoppas.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'when old.verkstalld_at is not null and new.verkstalld_at', 'when new.verkstalld_at',
                         array[10], 'verkställandet stoppas');
rollback;
-- 14. Statusen fryses också: alla övergångar efter svaret stoppas.
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'    when new.typ is distinct from old.typ then ''typ''\n',
                         E'    when new.typ is distinct from old.typ then ''typ''\n    when new.status is distinct from old.status then ''status''\n',
                         array[10, 11], 'statusövergångarna stoppas');
rollback;
-- 15. Felet saknar zeus_spärr och fältet (ett allmänt fel räknas inte som frysningen).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', 'raise exception ''zeus_spärr: % ändras inte efter ägarens svar (317, fråga %)'', f, old.id;',
                         'raise exception ''fel'';', array[4, 12], 'felet säger inte vad som är fryst');
rollback;
-- 16. Bara frågor med svaret ja fryses (ett nej och en omklassificerad fråga går att ändra).
begin;
select pg_temp.mutera317('zeus_agarbeslut_frys_317()', E'  if old.svar is null then\n    return null;',
                         E'  if old.svar is null or old.status <> ''ja'' then\n    return null;', array[9, 13], 'bara ja fryses');
rollback;
-- 17. Triggern är avstängd.
begin;
select pg_temp.trigger317('alter table zeus_agarbeslut disable trigger zeus_agarbeslut_frys_317', array[1, 4, 5],
                          'triggern är avstängd');
rollback;
-- 18. Triggern saknas.
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut', array[1, 4, 8],
                          'triggern saknas');
rollback;
-- 19. Triggern fryser också frågor utan ägarens svar (status ja med besvarad_at, Zeus inom mandat).
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut; '
                          || 'create constraint trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut '
                          || 'deferrable initially deferred for each row '
                          || 'when (old.svar is not null or old.besvarad_at is not null) execute function zeus_agarbeslut_frys_317()',
                          array[1], 'triggern har ett annat villkor');
rollback;
-- 20. Triggern prövar bara uppdateringar av status (en sats som bara byter bunt prövas inte).
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut; '
                          || 'create constraint trigger zeus_agarbeslut_frys_317 after update of status on zeus_agarbeslut '
                          || 'deferrable initially deferred for each row '
                          || 'when (old.svar is not null) execute function zeus_agarbeslut_frys_317()',
                          array[1, 5], 'triggern prövar bara statusändringar');
rollback;
-- 21. Triggern går inte att skjuta upp (prövar vid satsen, inte vid commit).
begin;
select pg_temp.trigger317('drop trigger zeus_agarbeslut_frys_317 on zeus_agarbeslut; '
                          || 'create constraint trigger zeus_agarbeslut_frys_317 after update on zeus_agarbeslut '
                          || 'not deferrable for each row '
                          || 'when (old.svar is not null) execute function zeus_agarbeslut_frys_317()',
                          array[1, 16], 'triggern är inte uppskjuten');
rollback;
-- 22. 253:s svarstrigger är avstängd.
begin;
select pg_temp.trigger317('alter table zeus_agarbeslut disable trigger zeus_agarbeslut_svar_spara', array[1, 3],
                          '253:s svarstrigger är avstängd');
rollback;
-- 23. Triggerfunktionen kan köras av en API-roll.
begin;
select pg_temp.trigger317('grant execute on function zeus_agarbeslut_frys_317() to authenticated', array[15],
                          'triggerfunktionen nås av authenticated');
rollback;
-- 24. Triggerfunktionen är security definer.
begin;
select pg_temp.trigger317('alter function zeus_agarbeslut_frys_317() security definer', array[15],
                          'triggerfunktionen är security definer');
rollback;
-- 25. Självtestet kan köras av service_role.
begin;
select pg_temp.trigger317('grant execute on function zeus_selftest_frys_agarbeslut_317() to service_role', array[15],
                          'självtestet nås av service_role');
rollback;
