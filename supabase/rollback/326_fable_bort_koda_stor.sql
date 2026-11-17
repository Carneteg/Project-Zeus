-- Återställning av 326 (Fable ur koda-stor). Körs bara på ägarens beslut, genom det vanliga flödet.
-- Fable-raden läggs tillbaka i koda-stor med samma id, och koda-stors ordningsläge (ordning och updated_at per rad) sätts
-- ur kopian zeus_fable_borttag_326, så att Fable åter står på sin plats (ordning 5 i drift). En rad som lagts till i
-- koda-stor efter 326 hamnar sist i samma inbördes ordning; en ändring av koda-stors ordning efter 326 skrivs över och
-- får göras om. 325:s zeus_selftest_modellval_uppgift återställs ordagrant (md5 1ef1b060efb1240328e3abadb282ef25) och
-- 326:s självtest tas bort. Kopian står kvar (som 303:s), så att 326 kan köras igen. Kortet, priser och historik rördes
-- aldrig av 326.
-- Kontrollen först: kopian ska finnas och bära Fable-raden, och zeus_selftest_modellval_uppgift ska vara 326:s eller redan
-- 325:s; en okänd källa stoppar innan något ändras. En andra körning ändrar ingenting.
-- Ingen transaktionskontroll i filen: grinden kör den i en transaktion.

do $ater326$
declare d text; fid uuid;
begin
  if to_regclass('public.zeus_fable_borttag_326') is null
     or not exists (select 1 from zeus_fable_borttag_326 where tabell = 'zeus_routing_ordning') then
    raise exception 'zeus_spärr: återställning 326: kopian zeus_fable_borttag_326 saknas; ingenting ändrat';
  end if;
  select (e ->> 'id')::uuid into fid
    from zeus_fable_borttag_326 k, jsonb_array_elements(k.rader) e
   where k.tabell = 'zeus_routing' and e ->> 'klass' = 'koda-stor' and e ->> 'provider' = 'anthropic'
     and e ->> 'model' = 'claude-fable-5-1';
  if fid is null then
    raise exception 'zeus_spärr: återställning 326: kopian saknar Fable-raden; ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_modellval_uppgift()') is null then
    raise exception 'zeus_spärr: återställning 326: zeus_selftest_modellval_uppgift() saknas; ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p
   where p.oid = to_regprocedure('public.zeus_selftest_modellval_uppgift()');
  if d is distinct from '88ede4b694194c77024174db6efd86d0' and d is distinct from '1ef1b060efb1240328e3abadb282ef25' then
    raise exception 'zeus_spärr: återställning 326: okänd källa för zeus_selftest_modellval_uppgift() (md5 %); ingenting ändrat', d;
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_modellval_uppgift()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: återställning 326: oväntad ägare, ACL, security eller search_path för zeus_selftest_modellval_uppgift(); ingenting ändrat';
  end if;
  if not exists (select 1 from zeus_model_prices where provider = 'anthropic' and model = 'claude-fable-5-1') then
    raise exception 'zeus_spärr: återställning 326: Fable 5.1 saknar prisrad; ingenting ändrat';
  end if;
  if exists (select 1 from zeus_routing where provider = 'anthropic' and model = 'claude-fable-5-1'
               and (klass <> 'koda-stor' or id <> fid)) then
    raise exception 'zeus_spärr: återställning 326: Fable står i routningen med ett annat id eller i en annan klass; ingenting ändrat';
  end if;
end $ater326$;

-- Fable tillbaka (bara om den saknas): koda-stor skjuts förbi unikvillkoret, Fable-raden läggs in ur kopian och varje
-- rad i kopian får sin ordning och updated_at tillbaka; rader som lagts till efter 326 hamnar sist.
update zeus_routing set ordning = ordning + 10000
 where klass = 'koda-stor'
   and not exists (select 1 from zeus_routing f where f.klass = 'koda-stor' and f.provider = 'anthropic'
                     and f.model = 'claude-fable-5-1');
insert into zeus_routing
  select * from jsonb_populate_recordset(null::zeus_routing,
    (select rader from zeus_fable_borttag_326 where tabell = 'zeus_routing'))
on conflict (id) do nothing;
update zeus_routing r
   set ordning = (e.value ->> 'ordning')::int, updated_at = (e.value ->> 'updated_at')::timestamptz
  from (select jsonb_array_elements(rader) as value
          from zeus_fable_borttag_326 where tabell = 'zeus_routing_ordning') e
 where r.klass = 'koda-stor' and r.id = (e.value ->> 'id')::uuid
   and (r.ordning, r.updated_at) is distinct from ((e.value ->> 'ordning')::int, (e.value ->> 'updated_at')::timestamptz);
with n as (select q.id, (select coalesce(max(m.ordning), 0) from zeus_routing m where m.klass = 'koda-stor' and m.ordning < 10000)
                        + row_number() over (order by q.ordning, q.provider, q.model) as ny
             from zeus_routing q where q.klass = 'koda-stor' and q.ordning >= 10000)
update zeus_routing r set ordning = n.ny from n where r.id = n.id;

-- 325:s zeus_selftest_modellval_uppgift ordagrant (samma ägare, ACL, security och search_path behålls).
CREATE OR REPLACE FUNCTION public.zeus_selftest_modellval_uppgift()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  msg text;
  v text;
  v2 text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Modellerna: Fable 5.1 har ett pris, och koda-stor har Claude-modellerna före Kimi K3.
  msg := null;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'anthropic' and model = 'claude-fable-5-1'
                   and aktiv and sek_per_mtok_in = 110 and sek_per_mtok_out = 550) then
    msg := 'Fable 5.1 saknar pris';
  elsif (select string_agg(model, ',' order by ordning) from zeus_routing
          where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%')
        <> 'claude-opus-5-5,claude-fable-5-1,claude-sonnet-5-5' then
    msg := 'koda-stor saknar Opus 5.5, Fable 5.1 och Sonnet 5.5 i den ordningen';
  elsif (select min(ordning) from zeus_routing where klass = 'koda-stor' and model ilike '%kimi%')
        < (select max(ordning) from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%') then
    msg := 'Kimi K3 står före Claude-modellerna i koda-stor';
  elsif not zeus_modell_fel('Bygget stoppades: växeln HTTP 402 budget_sparr: slut')
     or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar')
     or zeus_modell_fel('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: motsägelse')
     or zeus_modell_fel('Bygget stoppades: repot är inte projektets eget repo') then
    msg := 'fel klassning av vilka fel som byter modell';
  end if;
  test := 'modellerna: Fable 5.1 har pris; Opus, Fable och Sonnet före Kimi i koda-stor; rätt fel byter modell';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    -- 325: projektets riktiga anslutningskort läggs undan inom provets rollback (access_path byts), så att provet inte
    -- beror på kortens läge i drift. Inget kort ändras utanför provet.
    update zeus_modellanslutningar set access_path = 'selftest325:' || access_path
     where workspace_id = (select id from zeus_workspaces where slug = 'projekt') and access_path = 'vaxel';
    -- 325: provets egen dyrare koda-stor-modell (fixtur), så att prisgränsen i test 3 prövas oberoende av driftens
    -- modeller och kort.
    insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla)
    values ('anthropic', 'selftest-325-dyr', 'topp', 2000, 10000, true, 'selftest 325');
    insert into zeus_routing (klass, ordning, provider, model)
    select 'koda-stor', coalesce(max(q.ordning), 0) + 1, 'anthropic', 'selftest-325-dyr' from zeus_routing q where q.klass = 'koda-stor';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 199', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/199')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 199: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- 2. Storleken: en liten del är liten; samma del med fem krav och många mappar är stor, och då väljs
    --    en stor modell före Kimi.
    if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-liten' then
      msg := 'en liten del bedömdes som stor: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
    end if;
    if msg is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder
         set klart_nar = array['a', 'b', 'c', 'd', 'e'],
             sokvagar = array['src/', 'tests/', 'docs/*.md', 'a.ts', 'b.ts', 'c.ts']
       where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-stor' then
        msg := 'en stor del bedömdes som liten: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
      else
        perform zeus_byggorder_valj_auto(o);
        select klass || ' ' || bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
        select 'koda-stor ' || (k ->> 'leverantor') || '/' || (k ->> 'modell') into v2
          from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k limit 1;
        if v is distinct from v2 then
          msg := 'den stora delen fick ' || coalesce(v, 'ingen modell') || ', inte ' || coalesce(v2, '?');
        elsif not zeus_modell_valbar('koda-stor',split_part(split_part(v,' ',2),'/',1),split_part(split_part(v,' ',2),'/',2)) then
          msg := 'den stora modellen saknar verifierad rollförmåga: '||v;
        elsif (select valmotivering from zeus_byggorder where id = o) not like '%Zeus bedömer delen som stor%' then
          msg := 'motiveringen säger inte varför delen är stor';
        end if;
      end if;
    end if;
    test := 'Zeus bedömer storleken själv och väljer verifierad rollförmåga med objektiv kostnad';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök byter modell; en modell som misslyckats väljs inte igen för ordern.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set klart_nar = array['CI grön'], sokvagar = array['index.html'] where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 199: modellval.');
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren blev inte klar på 40 varv' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if not exists (select 1 from zeus_byggorder_modellfel where order_id = o and leverantor = bl and modell = bm) then
      msg := 'den misslyckade modellen sparades inte';
    elsif v = bl || '/' || bm then
      msg := 'samma modell valdes igen efter ett misslyckat försök';
    elsif (select klass from zeus_byggorder where id = o) <> 'koda-stor' then
      msg := 'efter ett misslyckat försök gick Zeus inte upp till de starkare modellerna';
    elsif not exists (select 1 from agent_events where task_id = tk and event_type = 'byggorder_modellbyte'
                        and data ->> 'till' like v || '%') then
      msg := 'modellbytet loggades inte';
    end if;
    if msg is null then
      -- 200: ett budgetstopp med den nya modellen. Både en dyrare och en billigare oprövad modell finns
      -- kvar; Zeus väljer aldrig den dyrare.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: växeln HTTP 402 budget_sparr: budget_spärr: uppdraget har förbrukat 5 av 5 kr' where id = tk;
      select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
      if v2 in (v, bl || '/' || bm) then
        msg := 'en modell som redan misslyckats valdes igen: ' || v2;
      elsif (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v2)
          > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v) then
        msg := 'efter budgetstoppet valdes en dyrare modell: ' || v2 || ' i stället för ' || v;
      elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k
                          where (k ->> 'leverantor') || '/' || (k ->> 'modell') not in (v, coalesce(v2,''), bl || '/' || bm)
                            and (select p.sek_per_mtok_out from zeus_model_prices_idag p
                                  where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell')
                                > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v)) then
        msg := 'provet saknar en dyrare oprövad modell och prövar därför inte prisgränsen';
      elsif (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 2 then
        msg := 'fel antal sparade misslyckanden';
      end if;
    end if;
    test := 'ett misslyckat försök byter till en starkare modell; efter budgetstopp aldrig en dyrare (200); en misslyckad modell väljs inte igen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- A budget-exhausted selection correctly leaves no assigned builder.
    -- Establish an independent, explicit fixture attempt before testing
    -- a later non-budget failure; do not simulate a paid attempt with NULL model.
    if v2 is null then
      select k->>'leverantor',k->>'modell' into gl,gm from jsonb_array_elements(zeus_modell_forslag('koda-stor')->'kandidater') k
        where not exists(select 1 from zeus_byggorder_modellfel mf where mf.order_id=o and mf.leverantor=k->>'leverantor' and mf.modell=k->>'modell') limit 1;
      if gm is null then raise exception '199 fixture has no independent third model';end if;
      perform zeus_byggorder_valj_modell(o,'koda-stor',gl,gm,null,null,'Selftest279: explicit independent third fixture attempt.');
      v2:=gl||'/'||gm;
    end if;
    -- 3b. Ett modellfel därefter: Zeus byter igen, till en modell som inte prövats.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    v := v2;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren slutade utan att anropa klar' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
    if v2 = v or exists (select 1 from zeus_byggorder_modellfel f where f.order_id = o
                           and f.leverantor || '/' || f.modell = v2) then
      msg := 'en modell som redan misslyckats valdes igen: ' || v2;
    end if;
    test := 'ett nytt modellfel byter igen till en oprövad modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ordern går inte att bygga: ingen modell byts, inget sparas.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: klart-när kräver filer utanför sökvägarna'
     where id = tk;
    if (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o) <> v2
       or (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 3 then
      msg := 'ett fel i ordern bytte modell';
    elsif not (select i_felko from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 5. Rättigheter.
  test := 'rättigheter: ägaren läser misslyckandena, ingen skriver direkt, funktionerna är inte öppna för webben';
  ok := (select relrowsecurity from pg_class where oid = 'zeus_byggorder_modellfel'::regclass)
    and has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'select')
    and not has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'insert')
    and not has_table_privilege('anon', 'zeus_byggorder_modellfel', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_bedom_klass(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_modell_fel(text)', 'execute')
    and exists (select 1 from pg_trigger where tgname = 'zeus_modellbyte_vid_fel' and tgrelid = 'agent_tasks'::regclass);
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$
;

drop function if exists public.zeus_selftest_fable_koda_stor_326();

do $efterater326$
begin
  if not exists (select 1 from zeus_routing r join zeus_fable_borttag_326 k on k.tabell = 'zeus_routing'
                   cross join lateral jsonb_array_elements(k.rader) e
                  where r.id = (e ->> 'id')::uuid and r.klass = 'koda-stor' and r.model = 'claude-fable-5-1') then
    raise exception 'zeus_spärr: återställning 326: Fable kom inte tillbaka i koda-stor';
  end if;
  if exists (select 1 from (select ordning, row_number() over (order by ordning, provider, model) as ny
                              from zeus_routing where klass = 'koda-stor') x where x.ordning <> x.ny) then
    raise exception 'zeus_spärr: återställning 326: koda-stor är inte tät';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_modellval_uppgift()')
                   and md5(pg_get_functiondef(p.oid)) = '1ef1b060efb1240328e3abadb282ef25') then
    raise exception 'zeus_spärr: återställning 326: zeus_selftest_modellval_uppgift blev inte 325:s';
  end if;
end $efterater326$;
