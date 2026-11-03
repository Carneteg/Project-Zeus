-- Mutationsprov för 210: tas ett av pausvillkoren, ägarvalet eller append-only-spärren bort ska
-- zeus_selftest_styrkontroller() bli rött i rätt fall. Varje mutation görs i en egen transaktion och rullas tillbaka.
-- Körs av tests/db/selftest.sh efter självtesterna.
\set ON_ERROR_STOP 1

create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i %', p_fn;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(left(test, 4), ',') into v_fall from zeus_selftest_styrkontroller() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % fångades inte av %: röda fall %', p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

begin;
select pg_temp.mutera('zeus_projekt_dispatch()',
  'and not zeus_projekt_pausar(b.project_id)', 'and true', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_uppdrag()',
  'and not (t.projekt_id is not null and zeus_projekt_pausar(t.projekt_id))', 'and true', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and not zeus_projekt_pausar(o.project_id)', 'and true', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_nasta(uuid)',
  'if zeus_projekt_pausar(p_projekt) then', 'if false then', '(c)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_agar := zeus_byggorder_agarval(o.id);', 'v_agar := null;', '(a)');
rollback;
begin;
select pg_temp.mutera('zeus_overstyrningar_guard()',
  'raise exception ''zeus_spärr: en överstyrning ändras aldrig; gör en ny som ersätter den'';', 'null;', '(b)');
rollback;
