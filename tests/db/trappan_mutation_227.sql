-- Mutationsprov för 227: slås ett av de nya villkoren ut ska zeus_selftest_trappan_227() bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna.
-- Prövas inte: statusen planerad i väntan (188:s trigger sätter den redan när uppdraget blir pending).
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
  'if k.model is not null and k.provider = any(v_upptagna) then',
  'if false then', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'if zeus_byggorder_vantetak(o.id) then\n        v_vantetak := true;',
  E'if false then\n        v_vantetak := true;', 'taket: efter bygge.vanta_max_antal');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_egen := coalesce((v_x ->> ''egen'')::boolean, false);',
  'v_egen := false;', 'orderns eget val behålls');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'          v_egen := false;  -- 227\n',
  '', 'utforskning på det egna valets nivå');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'if v_vanta is not null then\n      v_n :=',
  E'if false then\n      v_n :=', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'set status = ''pending'', nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),',
  'set nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'nasta_forsok_at = now() + zeus_byggorder_vantetid(v_n),',
  'nasta_forsok_at = now() + zeus_byggorder_vantetid(1),', 'väntetiden växer');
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
  '''vanta'', true, ''vanta_nr'', v_n,',
  '''vanta'', true, ''vanta_nr'', 1,', 'väntetiden växer');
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
  'jsonb_build_object(''upptagen_billigast'', v_upptagen_billigast,',
  'jsonb_build_object(''x'', v_upptagen_billigast,', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_upptagna := zeus_byggorder_upptagna(o.id);',
  'v_upptagna := ''{}'';', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'perform pg_advisory_xact_lock(hashtext(''zeus_forbedomning_projekt''), hashtext(o.project_id::text));',
  'null;', 'låset');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_upptagna(uuid)',
  'join zeus_byggorder a on a.project_id = o.project_id and a.id <> o.id',
  'join zeus_byggorder a on a.id <> o.id', 'en order i ett annat projekt');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_upptagna(uuid)',
  'join zeus_byggorder a on a.project_id = o.project_id and a.id <> o.id',
  'join zeus_byggorder a on a.project_id = o.project_id', 'ordern själv är inget syskon');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_upptagna(uuid)',
  'and (a.status in (''byggs'', ''granskas'') or km.id is not null)',
  'and (a.status in (''byggs'', ''granskas''))', 'ett syskon med en aktiv körning');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_fri_modell(int,bigint,bigint,text[],numeric)',
  E'             and not f.provider = any(coalesce(p_upptagna, ''{}''))\n',
  '', 'upptagen leverantör: trappan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_fri_modell(int,bigint,bigint,text[],numeric)',
  'where f.vag = ''api'' and f.niva = p_niva and p.prognos',
  'where f.vag = ''api'' and f.niva >= p_niva and p.prognos', 'orderns eget val behålls');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_fri_modell(int,bigint,bigint,text[],numeric)',
  '(p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos))',
  '(zeus_modell_inom_tak(f.provider, f.model, p.prognos))', 'budget: en ledig modell');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_fri_modell(int,bigint,bigint,text[],numeric)',
  '(p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos))',
  '(p.prognos <= p_kvar)', 'budget: en ledig modell');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_egen_modell(uuid,int,bigint,bigint,text[],numeric)',
  E'     and not f.provider = any(coalesce(p_upptagna, ''{}''))\n',
  '', 'ingen ledig modell på nivån');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_egen_modell(uuid,int,bigint,bigint,text[],numeric)',
  'and f.niva >= p_niva and p.prognos',
  'and p.prognos', 'orderns eget val behålls');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_egen_modell(uuid,int,bigint,bigint,text[],numeric)',
  '(p.prognos <= p_kvar and zeus_modell_inom_tak(f.provider, f.model, p.prognos))',
  '(zeus_modell_inom_tak(f.provider, f.model, p.prognos))', 'budget: orderns eget val');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantetid(int)',
  'least(60, 2 * power(2,',
  'least(60, 2 * power(1,', 'väntetiden växer');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantetid(int)',
  'least(60,',
  'least(600,', 'väntetiden växer');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantan(uuid)',
  'and f.id > coalesce((select max(g.id)',
  'and f.id > 0 * coalesce((select max(g.id)', 'budget: en ledig modell');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantetak(uuid)',
  E'return (v ->> ''antal'')::int >= v_antal\n      or',
  E'return false\n      or', 'taket: efter bygge.vanta_max_antal');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantetak(uuid)',
  'or now() - (v ->> ''forsta_at'')::timestamptz >= make_interval(hours => v_timmar);',
  'or false;', 'taket: efter bygge.vanta_max_timmar');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'if now() < (v ->> ''senaste_at'')::timestamptz + zeus_byggorder_vantetid((v ->> ''antal'')::int) then',
  'if false then', 'urvalet avgör väntan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'return zeus_byggorder_fri_modell((v ->> ''niva'')::int',
  'return false and zeus_byggorder_fri_modell((v ->> ''niva'')::int', 'urvalet avgör väntan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'if v is null or zeus_byggorder_vantetak(p_order) then',
  'if v is null then', 'urvalet avgör väntan');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and not zeus_byggorder_vantar(o.id)',
  'and true', 'urvalet avgör väntan');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  E'\n                               and k.orsak is distinct from ''vantar_leverantor''  -- 227: förbedömningen väntade',
  '', 'urvalet startar uppdraget igen');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_nasta(uuid)',
  'and not zeus_byggorder_vantar(id);  -- 227: en väntande order tar ingen plats',
  ';', 'platser');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  E'if not coalesce((zeus_installning(''bygge.vanta_pa'') #>> ''{}'')::boolean, false) then\n    return false;',
  E'if false then\n    return false;', 'bygge.vanta_pa av');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  'if zeus_byggorder_agarval(p_order) ->> ''modell'' is not null then',
  'if false then', 'ägarens modellval gäller före väntan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_vantar(uuid)',
  E'u,\n                                   zeus_byggorder_kvar_sek(p_order)) is null',
  E'u,\n                                   null) is null', 'urvalet avgör väntan');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'elsif not coalesce((zeus_installning(''bygge.vanta_pa'') #>> ''{}'')::boolean, false) then\n          v_vanta_av := true;',
  E'elsif false then\n          v_vanta_av := true;', 'bygge.vanta_pa av');
rollback;
