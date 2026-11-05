-- Mutationsprov för 232: tas beslutet i klass A, verkställningen, taken, klassningen av B och C, spärrarna,
-- markören eller ångra bort ska zeus_selftest_beslut_232() bli rött i rätt fall. Varje mutation görs i en egen
-- transaktion och rullas tillbaka. Körs av tests/db/selftest.sh.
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
  select string_agg(left(test, 2), ',') into v_fall from zeus_selftest_beslut_232() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen i % (%) fångades inte av %: röda fall %', p_fn, left(p_gammal, 60), p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ' fångas av ' || p_test;
end $$;

-- En fråga i klass A blir en ägarfråga som förut.
begin;
select pg_temp.mutera('zeus_agarbeslut_bk_a()', 'if v ->> ''hinder'' is null then', 'if false then', '1.');
rollback;
-- Kör igen görs inte, görs innan uppdraget ligger i felkön, eller utan tak.
begin;
select pg_temp.mutera('zeus_beslut_zeus_verkstall(uuid)',
  'perform zeus_beslut_kor_igen(t.id, p_id);
      v_till := ''verkstalld'';
      v_res := ''uppdraget körs', 'v_till := ''verkstalld'';
      v_res := ''uppdraget körs', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_zeus_verkstall(uuid)',
  'if t.i_felko and t.status = ''failed'' then
      perform zeus_beslut_kor_igen', 'if true then
      perform zeus_beslut_kor_igen', '1.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_zeus_bedom(zeus_agarbeslut)', '>= v_max
      then ''taket', '>= 99
      then ''taket', '1.');
rollback;
-- Dela avgörs inte.
begin;
select pg_temp.mutera('zeus_beslut_atgard(text,text)', 'then ''dela''', 'then null', '2.');
rollback;
-- Tiden: gränsen prövas inte, eller tiden sätts inte.
begin;
select pg_temp.mutera('zeus_beslut_zeus_bedom(zeus_agarbeslut)', 'or v_min > v_tidmax)', ')', '3.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_zeus_verkstall(uuid)',
  'update zeus_byggorder set godkand_min = tb.minuter, uppdaterad_at = now() where id = tb.order_id;', 'null;', '3.');
rollback;
-- B och C blir A.
begin;
select pg_temp.mutera('zeus_beslutsklass(text,text,text)', 'then ''B''', 'then ''A''', '4.');
rollback;
begin;
select pg_temp.mutera('zeus_beslutsklass(text,text,text)', 'then ''C''', 'then ''A''', '4.');
rollback;
begin;
select pg_temp.mutera('zeus_beslutsklass(text,text,text)',
  'when coalesce(p_typ, '''') in (''merge_pr'', ''drift_migration'')', 'when false', '4.');
rollback;
-- Spärrarna, en i taget.
begin;
select pg_temp.mutera('zeus_beslut_zeus_bedom(zeus_agarbeslut)',
  'when not coalesce((zeus_installning(''beslut.zeus_a_auto'') #>> ''{}'')::boolean, false) then', 'when false then', '5.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_zeus_bedom(zeus_agarbeslut)',
  'when coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then', 'when false then', '5.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_zeus_bedom(zeus_agarbeslut)',
  'when bp.status is distinct from ''aktiv'' or bp.phase in (''Pausat'', ''Avvecklat'') or zeus_projekt_pausar(bp.id)',
  'when false', '5.');
rollback;
-- Gamla frågor stängs utan markör, eller också C-frågor.
begin;
select pg_temp.mutera('zeus_beslut_a_stang_gamla(text)', 'if coalesce(p_markor, '''') !~ ''^232 '' then', 'if false then', '6.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_a_stang_gamla(text)', 'continue when v ->> ''hinder'' is not null;', 'null;', '6.');
rollback;
-- Ångra: uppdraget går inte tillbaka till felkön, eller beslutet tas om.
begin;
select pg_temp.mutera('zeus_beslut_zeus_angra(zeus_sjalvandring)',
  'update agent_tasks set status = ''failed'', i_felko = true,', 'update agent_tasks set status = ''pending'', i_felko = false,', '7.');
rollback;
begin;
select pg_temp.mutera('zeus_beslut_zeus_angra(zeus_sjalvandring)',
  'update zeus_beslut_zeus set status = ''angrad'',', 'update zeus_beslut_zeus set status = ''vantar'',', '7.');
rollback;
