-- 223: klassen las-stor. Självtestet zeus_selftest_las_stor_223 ska vara grönt i alla delar: klassen finns och
-- är aktiv, routningen har exakt en rad till gemini_vertex_eu, spärren nekar varje annan leverantör i
-- zeus_routing och zeus_model_locks, inställningen är 100 000 och de befintliga klasserna är oförändrade.
-- Provet kräver också att routningen och låsen är oförändrade efteråt. Allt rullas tillbaka. Körs av
-- tests/db/selftest.sh.
\set ON_ERROR_STOP on
begin;
do $$
declare
  r record; fel text := ''; n int := 0; fore text; efter text;
begin
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.workspace_id::text || coalesce(x.klass, '*') || x.provider, '|' order by x.id) from zeus_model_locks x), ''))
    into fore;
  for r in select * from zeus_selftest_las_stor_223() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  select md5(coalesce((select string_agg(x.klass || x.ordning || x.provider || x.model, '|' order by x.klass, x.ordning) from zeus_routing x), '')
          || coalesce((select string_agg(x.workspace_id::text || coalesce(x.klass, '*') || x.provider, '|' order by x.id) from zeus_model_locks x), ''))
    into efter;
  if fel <> '' then raise exception '223: självtestet är rött: %', fel; end if;
  if n <> 6 then raise exception '223: självtestet gav % rader, väntade 6', n; end if;
  if fore <> efter then raise exception '223: självtestet lämnade ändrad routning eller ändrade lås efter sig'; end if;
end $$;
rollback;
