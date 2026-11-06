-- Mutationsprov för 226: slås ett av de nya villkoren ut ska zeus_selftest_utforska_226() bli rött i rätt prov.
-- Varje mutation görs i en egen transaktion och rullas tillbaka. Körs av tests/db/selftest.sh efter självtesterna.
-- Texterna är så långa att de är unika även i 227:s funktion, som har fler urval med samma villkor. Listan över
-- upptagna leverantörer ligger sedan 227 i zeus_byggorder_upptagna.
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
  select string_agg(test, ' | ') into v_fall from zeus_selftest_utforska_226() where ok is not true;
  if v_fall is null or position(p_test in v_fall) = 0 then
    raise exception 'mutationen "%" i % fångades inte av "%": röda prov %', p_gammal, p_fn, p_test, coalesce(v_fall, 'inga');
  end if;
  return p_fn::text || ': ' || p_gammal || ' fångas av ' || p_test;
end $$;

-- Förbedömningen
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if v_tal < v_utforska',
  'if v_tal <= v_utforska', 'gränsen');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'substr(md5(o.id::text), 1, 7)',
  'substr(md5(o.id::text), 2, 7)', 'gränsen');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'and not exists (select 1 from zeus_forsok x where x.order_id in (o.id, o.foregaende) and x.resultat <> ''godkand'')',
  '', '(c) omförsök');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'x.order_id in (o.id, o.foregaende) and x.resultat <> ''godkand''',
  'x.order_id in (o.id, o.foregaende)', '(c) negativt');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'x.order_id in (o.id, o.foregaende)',
  'x.order_id = o.id', '(c) rättningsorder');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if (u.provider, u.model) is distinct from (k.provider, k.model) then',
  'if true then', 'fel och tidsgräns');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if (u.provider, u.model) is distinct from (k.provider, k.model) then',
  'if true then', '(f)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if u.prognos <= v_kvar and zeus_modell_inom_tak',
  'if zeus_modell_inom_tak', '(e) utforskningsmodellen över budget');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'if u.prognos <= v_kvar and zeus_modell_inom_tak',
  'if u.prognos < v_kvar and zeus_modell_inom_tak', '(e) gränsen');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'and zeus_modell_inom_tak(u.provider, u.model, u.prognos) then',
  'then', '(e) utforskningsmodellens månadstak');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'order by c.provade, c.per_godkand',
  'order by c.per_godkand', '(b) 100 %');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'order by c.provade, c.per_godkand, c.prognos',
  'order by c.provade, c.prognos', 'lika många');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  ' and x.uppgiftstyp = ''bygg''',
  '', '(b) 100 %');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'x.uppgiftstyp = ''bygg'') as provade',
  'x.uppgiftstyp = ''bygg'' and (x.resultat = ''godkand'' or zeus_forsok_underkant(x.resultat, x.felsignatur))) as provade', 'fel och tidsgräns');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  '               where f.vag = ''api'' and f.niva = k.niva',
  '               where f.niva = k.niva', 'samma villkor');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  '               where f.vag = ''api'' and f.niva = k.niva',
  '               where f.vag = ''api'' and f.niva >= k.niva', '(b) 100 %');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'r.klass in (''koda-liten'', ''koda-stor''))\n                 and zeus_modell_anropbar(f.provider, f.model)\n',
  E'r.klass in (''koda-liten'', ''koda-stor'') or true)\n                 and zeus_modell_anropbar(f.provider, f.model)\n', 'samma villkor');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'and zeus_modell_anropbar(f.provider, f.model)\n                 and not f.provider',
  'and not f.provider', '(b) 100 %');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'          k := u;\n',
  '', '(b) 100 %');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_val := v_val || jsonb_build_object(''utforskning'', v_utf);',
  'null;', '(a)');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'v_val := v_val || jsonb_build_object(''utforskning_avstod'', v_utf_avstod);',
  'null;', '(e) utforskningsmodellen över budget');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  '|| case when v_utf  -- 226',
  '|| case when false', '(b) utforskningen loggas');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  '''utforskning_billigast'', v_billigast',
  '''utforskning_billigast'', null', '(b) utforskningen loggas');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  E'\n                 and not f.provider = any(v_upptagna)) c',
  ') c', 'upptagen leverantör: ett syskon som bygger');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_upptagna(uuid)',
  '(values (a.bygg_leverantor), (ga.leverantor))',
  '(values (a.bygg_leverantor))', 'upptagen leverantör: syskonets ägarval');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_upptagna(uuid)',
  'and (a.status in (''byggs'', ''granskas'') or km.id is not null)',
  'and true', 'upptagen leverantör: syskonets ägarval');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'x.resultat <> ''godkand''',
  'x.resultat = ''underkand''', '(c) omförsök efter ett försök som slog i tidsgränsen');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'x.model = f.model and ',
  '', 'försöken räknas per modell');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  '''utforskning_procent'', v_utforska',
  '''utforskning_procent'', null', '(b) utforskningen loggas');
rollback;
-- Villkoret p.prognos is not null i utforskningens urval prövas inte här: zeus_modell_anropbar kräver priser, så en
-- anropbar modell har alltid en prognos och mutationen är ekvivalent. Villkoret står kvar som i det vanliga valet.
-- Inte heller o.bygg_modell is null i zeus_byggorder_byggare: zeus_modell_anropbar med en tom modell är falskt.
-- Molnets urval
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  'perform pg_advisory_xact_lock(hashtext(''zeus_forbedomning_projekt''), hashtext(o.project_id::text));',
  'null;', 'låset');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_forbedomning_spara(uuid,jsonb)',
  -- 245: taket får den valda modellen (zeus_forsok_tak med leverantör, modell och klass).
  E'o.id, k.provider, k.model, v_klass),  -- 245: den valda modellen\n                              ''granskare_leverantor'', gr ->> ''leverantor'', ''granskare_modell'', gr ->> ''modell'');  -- 226',
  'o.id, k.provider, k.model, v_klass));', '(b) utforskningen loggas');
rollback;
begin;
select pg_temp.mutera('zeus_moln_bygge_start(uuid,bigint)',
  'and zeus_byggorder_byggare(o.id) ->> ''leverantor'' in (a.bygg_leverantor, ga.leverantor)) then',
  'and false) then', 'molnet: ett ägarval som byts');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_starta(uuid,uuid)',
  E'valmotivering = case when b is null then valmotivering\n',
  E'valmotivering = case when true then valmotivering\n', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_starta(uuid,uuid)',
  'vald_at = case when b is null then vald_at else now() end',
  'vald_at = vald_at', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and hb.b is not null',
  'and true', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and hb.b is not null',
  'and true', 'molnet: ägarval till en modell som inte kan anropas');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'select hb.b ->> ''leverantor'' as leverantor',
  'select o.bygg_leverantor as leverantor', 'molnet: ägarval till en annan leverantör');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_byggare(uuid)',
  'from zeus_byggorder_agarval(o.id) g where g ->> ''modell'' is not null;',
  'from zeus_byggorder_agarval(o.id) g where false;', 'molnet: ägarval till en annan leverantör');
rollback;
begin;
-- 228 byter modellproven i zeus_byggorder_byggare mot cellvarianterna (zeus_modell_valbar_cell,
-- zeus_modell_anropbar_cell); mutationerna träffar samma rader.
select pg_temp.mutera('zeus_byggorder_byggare(uuid)',
  E'if not coalesce(zeus_modell_valbar_cell(o.id, v_klass, v_lev, v_mod), false) then\n    v_klass := case when v_klass = ''koda-liten'' then ''koda-stor'' else ''koda-liten'' end;\n    if not zeus_modell_valbar_cell(o.id, v_klass, v_lev, v_mod) then',
  E'if not coalesce(zeus_modell_valbar_cell(o.id, v_klass, v_lev, v_mod), false) then\n    v_klass := case when v_klass = ''koda-liten'' then ''koda-stor'' else ''koda-liten'' end;\n    if false then', 'molnet: ägarval till en modell som inte kan anropas');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_byggare(uuid)',
  'and o.granskare_leverantor <> v_lev',
  '', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_byggare(uuid)',
  E'       or not zeus_modell_anropbar_cell(o.id, o.bygg_leverantor, o.bygg_modell)\n',
  '', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_moln_bygge_start(uuid,bigint)',
  'if k.status = ''begard'' and o.status = ''planerad'' and zeus_byggorder_byggare(o.id) is null then',
  'if false then', 'molnet: går ägarens val inte att använda');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_starta(uuid,uuid)',
  E'    if b is null then\n      raise exception ''zeus_spärr: ägarens modellval för ordern kan inte användas'';',
  E'    if false then\n      raise exception ''zeus_spärr: ägarens modellval för ordern kan inte användas'';', 'molnet: går ägarens val inte att använda');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_starta(uuid,uuid)',
  'bygg_leverantor = coalesce(b ->> ''leverantor'', bygg_leverantor)',
  'bygg_leverantor = bygg_leverantor', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_starta(uuid,uuid)',
  'granskare_leverantor = coalesce(b ->> ''granskare_leverantor'', granskare_leverantor)',
  'granskare_leverantor = granskare_leverantor', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_byggorder_starta(uuid,uuid)',
  'insert into agent_events (event_type, data) values (''byggorder_agarval_startad'',',
  'insert into agent_events (event_type, data) values (''byggorder_annat'',', 'molnet: modellkravet');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  'and (a.status in (''byggs'', ''granskas'') or k.id is not null))',
  'and (a.status in (''granskas'') or k.id is not null))', 'molnet: samma leverantör som ett syskon som bygger');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  '(a.bygg_leverantor = eb.leverantor or ga.leverantor = eb.leverantor)',
  'coalesce(ga.leverantor, a.bygg_leverantor) = eb.leverantor', 'molnet: ett syskon som kör spärrar med sin faktiska');
rollback;
begin;
select pg_temp.mutera('zeus_moln_nasta_bygge()',
  ' or ga.leverantor = eb.leverantor',
  '', 'molnet: ett syskon som kör spärrar också');
rollback;
