-- Mutationsprov för 227: slås ett av de nya villkoren ut ska zeus_selftest_trappan_227() bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna.
-- Prövas inte: v_egen := false efter en utforskning (utforskningen på det egna valets nivå väljer i provet samma
-- modell) och statusen planerad i väntan (188:s trigger sätter den redan när uppdraget blir pending).
\set ON_ERROR_STOP 1

create function pg_temp.mutera(p_fn regprocedure, p_gammal text, p_ny text, p_test text)
returns text language plpgsql as $$
declare
  v_def text := pg_get_functiondef(p_fn);
  v_fall text;
begin
  if (length(v_def) - length(replace(v_def, p_gammal, ''))) / length(p_gammal) <> 1 then
    raise exception 'mutationen hittar inte texten exakt en gång i %: %', p_fn, p_gammal;
  end if;
  execute replace(v_def, p_gammal, p_ny);
  select string_agg(test, ' | ') into v_fall from zeus_selftest_trappan_227() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen "%" i % fångades inte av "%": röda prov %', p_gammal, p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ': ' || p_gammal || ' fångas av ' || p_test;
end $$;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'perform pg_advisory_xact_lock(hashtext(''zeus_forbedomning_projekt''), hashtext(o.project_id::text));',
  'null;', 'låset');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if k.model is not null and k.provider = any(v_upptagna) then',
  'if false then', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'\n         and not f.provider = any(v_upptagna)\n       order by per_godkand',
  E'\n       order by per_godkand', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'\n       where f.vag = ''api'' and f.niva = k.niva and p.prognos is not null\n         and exists',
  E'\n       where f.vag = ''api'' and f.niva >= k.niva and p.prognos is not null\n         and exists', 'orderns eget val behålls');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'and zeus_modell_anropbar(f.provider, f.model)\n           and not f.provider = any(v_upptagna);',
  'and zeus_modell_anropbar(f.provider, f.model);', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'and f.niva >= k.niva and p.prognos',
  'and p.prognos', 'orderns eget val behålls');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'if v_vanta is not null then\n      insert into zeus_byggorder_forbedomning',
  E'if false then\n      insert into zeus_byggorder_forbedomning', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'set status = ''pending'', nasta_forsok_at = now() + interval ''5 minutes'',',
  'set nasta_forsok_at = now() + interval ''5 minutes'',', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'interval ''5 minutes''',
  'interval ''0 minutes''', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'utfall = left(''Väntar på en ledig leverantör (227): '' || v_vanta, 2000),',
  '', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  '(p_task, ''byggorder_forbedomning_vantar'',',
  '(p_task, ''byggorder_annat'',', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_val := v_val || jsonb_build_object(''upptagna'', to_jsonb(v_upptagna));',
  'null;', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if cardinality(v_upptagna) > 0 then',
  'if true then', 'utan syskon som kör');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_val := v_val || jsonb_build_object(''upptagen_billigast'', v_upptagen_billigast, ''egen_modell'', v_egen);',
  'null;', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'a.project_id = o.project_id and a.id <> o.id\n       and (a.status',
  E'a.id <> o.id\n       and (a.status', 'en order i ett annat projekt');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'a.project_id = o.project_id and a.id <> o.id\n       and (a.status',
  E'a.project_id = o.project_id\n       and (a.status', 'ordern själv är inget syskon');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'\n       and (a.status in (''byggs'', ''granskas'') or km.id is not null);',
  E'\n       and (a.status in (''byggs'', ''granskas''));', 'ett syskon med en aktiv körning');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  E'\n                               and k.orsak is distinct from ''vantar_leverantor''  -- 227: förbedömningen väntade',
  '', 'urvalet startar uppdraget igen');
rollback;
