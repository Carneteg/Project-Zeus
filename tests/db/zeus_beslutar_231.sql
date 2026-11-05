-- Mutationsprov för 231: tas en regel i planlinten, kravet på en granskare från en annan leverantör, godkännandet,
-- ångra, en spärr eller den nya versionen av en blockerad del bort ska zeus_selftest_zeus_beslutar_231() bli rött i
-- rätt fall. Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP 1

create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if position(p_gammal in v_def) = 0 then
    raise exception 'mutationen hittar inte texten i %: %', p_fn, left(p_gammal, 80);
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(left(test, 2), ',') into v_fall from zeus_selftest_zeus_beslutar_231() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % (%) fångades inte av %: röda fall %', p_fn, left(p_gammal, 60), p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

-- Planlinten, en regel i taget.
begin;
select pg_temp.mutera('zeus_byggplan_lint(jsonb,numeric,boolean)',
  'and zeus_klartnar_neg(v_kn[i]) % 2 <> zeus_klartnar_neg(v_kn[j]) % 2 then', 'and false then', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_lint(jsonb,numeric,boolean)',
  '''regel'', ''sokvag'', ''del'', v_nr,', '''regel'', ''ingen'', ''del'', v_nr,', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_lint(jsonb,numeric,boolean)',
  'if v_summa > coalesce(p_kvar, 0) then', 'if false then', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_lint(jsonb,numeric,boolean)',
  'if coalesce(p_sjalv, false) and (', 'if false and (', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_lint(jsonb,numeric,boolean)',
  '''regel'', ''bk_b'', ''del'', v_nr,', '''regel'', ''ingen_b'', ''del'', v_nr,', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_lint(jsonb,numeric,boolean)',
  'v_b := regexp_replace(v_text, ', 'v_b := v_text || regexp_replace('''', ', '1.');
rollback;
-- Granskaren väljs bland alla kandidater, även planerarens leverantör.
begin;
select pg_temp.mutera('zeus_byggplan_granskning_starta(uuid)',
  'where not ((g ->> ''leverantor'') = any (v_planerare)) limit 1;', 'limit 1;', '2.');
rollback;
-- Växelns logg prövas inte: en granskning från planerarens leverantör godtas.
begin;
select pg_temp.mutera('zeus_byggplan_granskning_klar()',
  'if cardinality(v_faktiska) = 0 or v_faktiska && g.planerare then', 'if cardinality(v_faktiska) = 0 then', '2.');
rollback;
-- Spärrarna, en i taget.
begin;
select pg_temp.mutera('zeus_byggplan_auto_hinder(uuid)', 'return ''nödstoppet är på'';', 'null;', '3.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_auto_hinder(uuid)', 'return ''bygge.planera_auto är av'';', 'null;', '3.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_auto_hinder(uuid)', 'return ''bygge.plan_auto_godkann är av'';', 'null;', '3.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_auto_hinder(uuid)', 'return ''projektet är inte aktivt eller pausas'';', 'null;', '3.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_auto_hinder(uuid)', 'return ''Zeus egen cell: sjalvbygge.pa är av (211)'';', 'null;', '3.');
rollback;
-- Godkännandet prövar inte spärrarna igen när granskningen är klar.
begin;
select pg_temp.mutera('zeus_byggplan_godkann_auto(bigint)', 'v_hinder := zeus_byggplan_auto_hinder(pl.id);', 'v_hinder := null;', '3.');
rollback;
-- Godkännandet görs inte, eller görs fast granskaren underkände.
begin;
select pg_temp.mutera('zeus_byggplan_granskning_klar()', 'perform zeus_byggplan_godkann_auto(g.id);', 'null;', '4.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_granskning_klar()',
  'if v_json is null or v_json ->> ''beslut'' is distinct from ''godkand'' then', 'if v_json is null then', '4.');
rollback;
-- Ägarfrågan står kvar som väntande.
begin;
select pg_temp.mutera('zeus_byggplan_godkann_auto(bigint)',
  'set status = ''verkstalld'', verkstalld_at = now(),', 'set verkstalld_at = now(),', '4.');
rollback;
-- Ångra: planen blir inte förslag, frågan öppnas inte, eller en påbörjad del godtas.
begin;
select pg_temp.mutera('zeus_byggplan_auto_angra(zeus_sjalvandring)',
  'update zeus_byggplaner set status = ''forslag'', beslutad_at = null where id = pl.id;', 'null;', '5.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_auto_angra(zeus_sjalvandring)',
  'update zeus_agarbeslut set status = ''vantar'', verkstalld_at = null, resultat = null',
  'update zeus_agarbeslut set verkstalld_at = null, resultat = null', '5.');
rollback;
begin;
select pg_temp.mutera('zeus_byggplan_auto_angra(zeus_sjalvandring)',
  'where o.plan_id = pl.id and o.status not in (''planerad'', ''stoppad''))', 'where false)', '5.');
rollback;
-- Blockerad del: ingen ny version, inget tak, eller stoppvaktens fråga står kvar.
begin;
select pg_temp.mutera('zeus_byggdel_blockerad()', 'if v_order is not null then', 'if false then', '6.');
rollback;
begin;
select pg_temp.mutera('zeus_byggdel_ny_version(uuid,text,text)', 'if n >= v_max then', 'if false then', '6.');
rollback;
begin;
select pg_temp.mutera('zeus_stoppvakt_ny_version()', 'if v_uppdrag is not null then', 'if false then', '6.');
rollback;
