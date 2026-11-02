-- 199: Zeus väljer själv den modell som passar uppgiften, byter modell när ett försök misslyckas och
-- bygger vidare på projektets byggjournal (Tobias 2026-11-02: "zeus skall kunna välja fable, sonnet eller
-- andra modeller utefter önskat resultat och effektivitet, det skall denna kunna avgöra själv", "Låta Zeus
-- bedöma storleken på uppgiften" och "Låta Zeus byta till en annan modell efter ett misslyckat försök":
-- "Instämmer").
--
-- 1. Alla Claude-modeller som växeln kan anropa finns i kodklasserna. koda-stor innehöll bara
--    abonnemangsprodukter (claude-code, codex, jules), som byggaren inte kan anropa, och Kimi K3, så stora
--    delar fick alltid Kimi. Nu: Opus 5.5, Fable 5.1 och Sonnet 5.5 före Kimi K3. Fable 5.1 får ett pris
--    (Anthropic listpris 10/50 USD per miljon token × 11 kr/USD, samma antagna kurs som övriga).
--    Med underlag väljer Zeus som förut den kvalificerade modell som kostat minst per godkänd order (189/190).
-- 2. zeus_byggorder_bedom_klass: Zeus bedömer själv om en del är liten eller stor utifrån målet, antalet
--    klart-när-krav och sökvägar och byggplanens bedömning. Ett tidigare misslyckat försök gör delen stor.
-- 3. zeus_byggorder_modellfel och triggern zeus_modellbyte_vid_fel: när ett bygge stannar av ett skäl som
--    en annan modell kan lösa (byggaren tappade tråden, varven, tiden eller budgeten tog slut, avklippta svar,
--    byggjournalen saknas) sparas vilken modell som misslyckades, och Zeus väljer genast en annan, starkare
--    modell för nästa försök. En modell som har misslyckats med ordern väljs inte igen för den. När byggaren
--    säger att ordern inte går att bygga (verktyget blockerad i cloud/projektbygge.py) byts ingen modell:
--    felet ligger i ordern, och stoppvakten (197) frågar ägaren.
-- 4. zeus_byggorder_valj_auto använder bedömningen och hoppar över modeller som redan misslyckats.
--    zeus_sjalvlakning (197) byter inte längre klass själv; det gör modellbytet, som körs före (triggrarna
--    körs i namnordning).
--
-- Byggjournalen (docs/zeus/BYGGJOURNAL.md i projektets repo) ligger i cloud/projektbygge.py och gäller från
-- merge: varje byggare får den med ordern och måste lägga till delens avsnitt innan klar godtas.
-- Inga befintliga data raderas. Budgettaken är oförändrade: en ny modell får bara den budget som finns kvar.

-- ================================================================ 1. modellerna

insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla, kontrollerad_den,
                               sek_per_mtok_cache_las, sek_per_mtok_cache_skriv)
values ('anthropic', 'claude-fable-5-1', 'topp', 110.00, 550.00, true,
        'Anthropic listpris 10/50 USD × 11 kr/USD (antagen kurs); cache läs 0,25 USD, skriv 12,50 USD', '2026-11-02',
        2.75, 137.50)
on conflict (provider, model) do nothing;

-- koda-stor: Kimi K3 (ordning 4–6) flyttas efter Claude-modellerna; ordningen gäller bara tills en modell har underlag.
do $$
begin
  if not exists (select 1 from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-opus-5-5') then
    update zeus_routing set ordning = ordning + 6, updated_at = now()
     where klass = 'koda-stor' and ordning between 4 and 6;
    insert into zeus_routing (klass, ordning, provider, model) values
      ('koda-stor', 4, 'anthropic', 'claude-opus-5-5'),
      ('koda-stor', 5, 'anthropic', 'claude-fable-5-1'),
      ('koda-stor', 6, 'anthropic', 'claude-sonnet-5-5');
  end if;
end $$;

-- ================================================================ 2. misslyckade modeller per order

create table if not exists zeus_byggorder_modellfel (
  id bigint generated always as identity primary key,
  order_id uuid not null references zeus_byggorder(id),
  task_id uuid,
  klass text not null,
  leverantor text not null,
  modell text not null,
  fel text not null,
  skapad_at timestamptz not null default now()
);
create index if not exists zeus_byggorder_modellfel_order on zeus_byggorder_modellfel (order_id);

alter table zeus_byggorder_modellfel enable row level security;
drop policy if exists zeus_byggorder_modellfel_agaren_laser on zeus_byggorder_modellfel;
create policy zeus_byggorder_modellfel_agaren_laser on zeus_byggorder_modellfel for select to authenticated
  using (public.is_admin());
revoke all on zeus_byggorder_modellfel from public, anon, authenticated;
grant select on zeus_byggorder_modellfel to authenticated;

-- Ett fel som en annan modell kan lösa. Ett fel i ordern ("ordern går inte att bygga"), i repot eller i
-- molnet byter ingen modell.
create or replace function zeus_modell_fel(p_fel text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_fel, '') !~* 'ordern går inte att bygga'
     and (zeus_sjalv_fel(p_fel)
          or coalesce(p_fel, '') ~* '(budget_sp|budget tog slut|max_tokens|byggjournalen)')
$$;

-- ================================================================ 3. Zeus bedömer storleken

create or replace function zeus_byggorder_bedom_klass(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_plan text;
  v_sig text[] := array[]::text[];
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null then
    return null;
  end if;
  if exists (select 1 from zeus_byggorder_modellfel f where f.order_id = o.id) then
    return jsonb_build_object('klass', 'koda-stor',
      'skal', 'ett tidigare försök misslyckades, så Zeus går upp till de starkare modellerna');
  end if;
  select nullif(x ->> 'klass', '') into v_plan
    from zeus_byggplaner pl, jsonb_array_elements(pl.delar) x
   where pl.id = o.plan_id and (x ->> 'nr')::int = o.del_nr;
  if v_plan = 'koda-stor' then
    return jsonb_build_object('klass', 'koda-stor', 'skal', 'byggplanen bedömer delen som stor');
  end if;
  if length(coalesce(o.mal, '')) > 1500 then
    v_sig := array_append(v_sig, 'långt mål (' || length(o.mal) || ' tecken)');
  end if;
  if coalesce(cardinality(o.klart_nar), 0) >= 5 then
    v_sig := array_append(v_sig, cardinality(o.klart_nar) || ' klart-när-krav');
  end if;
  if coalesce(cardinality(o.sokvagar), 0) >= 6 then
    v_sig := array_append(v_sig, cardinality(o.sokvagar) || ' sökvägar');
  end if;
  if (select count(*) from unnest(coalesce(o.sokvagar, array[]::text[])) s where s like '%/' or s like '%*%') >= 2 then
    v_sig := array_append(v_sig, 'flera mappar eller mönster');
  end if;
  if cardinality(v_sig) >= 2 then
    return jsonb_build_object('klass', 'koda-stor', 'skal', 'Zeus bedömer delen som stor: ' || array_to_string(v_sig, ', '));
  end if;
  return jsonb_build_object('klass', 'koda-liten', 'skal', 'Zeus bedömer delen som liten'
    || case when cardinality(v_sig) = 1 then ' (ett tecken på storlek: ' || v_sig[1] || ')' else '' end);
end $$;

-- ================================================================ 4. modellvalet (ersätter 190:s version)

create or replace function zeus_byggorder_valj_auto(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  bed jsonb;
  v_klass text;
  v_skal text;
  f jsonb;
  g jsonb := zeus_granskare_kandidater();
  b jsonb;
  gr jsonb;
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);
  v_annan boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  v_tal int;
  v_fel int;
  r jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  bed := zeus_byggorder_bedom_klass(o.id);
  v_klass := bed ->> 'klass';
  select count(*) into v_fel from zeus_byggorder_modellfel where order_id = o.id;
  -- Kandidaterna i klassen, utan modeller som redan misslyckats med ordern. Finns ingen kvar bland de små
  -- går Zeus upp till de stora.
  for i in 1..2 loop
    select coalesce(jsonb_agg(k order by n), '[]'::jsonb) into f
      from jsonb_array_elements(zeus_modell_forslag(v_klass) -> 'kandidater') with ordinality e(k, n)
     where not exists (select 1 from zeus_byggorder_modellfel m
                        where m.order_id = o.id and m.leverantor = k ->> 'leverantor' and m.modell = k ->> 'modell');
    exit when jsonb_array_length(f) > 0 or v_klass = 'koda-stor';
    v_klass := 'koda-stor';
    bed := jsonb_build_object('klass', v_klass, 'skal', (bed ->> 'skal') || '; ingen oprövad liten modell kvar');
  end loop;
  if jsonb_array_length(f) = 0 then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', case when v_fel > 0
        then 'alla modeller som växeln kan anropa har redan misslyckats med ordern'
        else 'ingen byggare för ' || v_klass || ' som växeln kan anropa (kod, aktivt pris och nyckel i arbetsytan projekt)' end));
    return null;
  end if;
  v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
  if v_fel = 0 and jsonb_array_length(f) > 1 and v_tal < v_utforska then
    select k into b from jsonb_array_elements(f) with ordinality e(k, n)
     where n > 1 order by (k ->> 'ordrar')::int, n limit 1;
    v_skal := 'utforskning (' || v_utforska || ' % av ordrarna prövar den minst prövade modellen)';
  else
    b := f -> 0;
    v_skal := case when (b ->> 'kvalificerad')::boolean
                   then 'billigast per godkänd order bland kvalificerade modeller ('
                        || coalesce(b ->> 'kostnad_per_godkand_sek', '?') || ' kr, '
                        || coalesce(b ->> 'andel_godkanda', '?') || ' % godkända)'
                   else 'växelns routningsordning (starkast först för stora delar); ingen modell har ännu tillräckligt underlag' end;
  end if;
  if v_fel > 0 then
    v_skal := v_skal || '; ' || v_fel || ' försök med andra modeller har misslyckats och de väljs inte igen';
  end if;
  select k into gr from jsonb_array_elements(g) with ordinality e(k, n)
   where not v_annan or k ->> 'leverantor' <> b ->> 'leverantor' order by n limit 1;
  if gr is null then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', 'ingen granskare från en annan leverantör än '
                         || (b ->> 'leverantor') || ' som växeln kan anropa (nyckel i arbetsytan projekt saknas?)'));
    return null;
  end if;
  perform set_config('zeus.modellval_auto', '1', true);
  r := zeus_byggorder_valj_modell(o.id, v_klass, b ->> 'leverantor', b ->> 'modell',
                                  gr ->> 'leverantor', gr ->> 'modell',
                                  left('Zeus automatiska val (190): ' || (bed ->> 'skal') || '; ' || v_skal || '. Granskare '
                                       || (gr ->> 'leverantor') || '/' || (gr ->> 'modell') || ' ur '
                                       || (gr ->> 'kalla') || ', annan leverantör än byggaren.', 1000));
  perform set_config('zeus.modellval_auto', '', true);
  return r;
end $$;

-- ================================================================ 5. modellbyte när ett försök misslyckas

create or replace function zeus_modellbyte_vid_fel()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  r jsonb;
  v_fran text;
  v_till text;
begin
  if not zeus_modell_fel(new.error)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false)
     or not coalesce((zeus_installning('bygge.modellval_auto') #>> '{}')::boolean, false) then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = new.id and status = 'planerad';
  if not found or o.bygg_modell is null then
    return null;
  end if;
  v_fran := o.bygg_leverantor || '/' || o.bygg_modell || ' (' || coalesce(o.klass, '?') || ')';
  insert into zeus_byggorder_modellfel (order_id, task_id, klass, leverantor, modell, fel)
  values (o.id, new.id, coalesce(o.klass, 'koda-liten'), o.bygg_leverantor, o.bygg_modell, left(coalesce(new.error, ''), 500));
  begin
    r := zeus_byggorder_valj_auto(o.id);
  exception when others then
    perform set_config('zeus.modellval_auto', '', true);
    r := null;
    insert into agent_events (task_id, event_type, data) values (new.id, 'byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', left(sqlerrm, 300)));
  end;
  if r is not null then
    select bygg_leverantor || '/' || bygg_modell || ' (' || klass || ')' into v_till from zeus_byggorder where id = o.id;
  end if;
  insert into agent_events (task_id, event_type, data) values (new.id,
    case when r is null then 'byggorder_modellbyte_saknas' else 'byggorder_modellbyte' end,
    jsonb_build_object('order', o.id, 'project_id', o.project_id, 'fran', v_fran, 'till', v_till,
                       'fel', left(coalesce(new.error, ''), 300)));
  return null;
end $$;

drop trigger if exists zeus_modellbyte_vid_fel on agent_tasks;
create trigger zeus_modellbyte_vid_fel after update on agent_tasks
  for each row when (new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed')
  execute function zeus_modellbyte_vid_fel();

-- 197:s självläkning utan eget klassbyte: modellbytet ovan har redan valt nästa modell när den här körs.
create or replace function zeus_sjalvlakning()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.sjalv_omforsok') #>> '{}')::int, 0);
  v_n int;
begin
  if v_max <= 0 or not zeus_sjalv_fel(new.error)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = new.id and status = 'planerad';
  if not found or zeus_byggplan_kvar(o.project_id) < o.budget_sek then
    return null;
  end if;
  select count(*) into v_n from agent_events where task_id = new.id and event_type = 'sjalv_omforsok';
  if v_n >= v_max then
    return null;
  end if;
  v_n := v_n + 1;

  -- Samma återställning som ägarens Kör igen (042); kostnaden från tidigare försök ligger kvar.
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
         claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
         tidigare_kostnad_sek = coalesce(cost_sek, 0),
         tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0),
         felko_orsak = left(coalesce(felko_orsak, '') || ' Zeus försöker själv igen (' || v_n || ' av ' || v_max || ').', 2000)
   where id = new.id and i_felko and status = 'failed';
  perform set_config('zeus.uppdrag_fn', '', true);
  -- 'felko_kor_igen' är gränsen som molnets urval (174/190) räknar körningar från.
  insert into agent_events (task_id, event_type, data) values
    (new.id, 'felko_kor_igen', jsonb_build_object('aktor', 'zeus-sjalv')),
    (new.id, 'sjalv_omforsok', jsonb_build_object('n', v_n, 'max', v_max, 'order', o.id, 'project_id', o.project_id,
                                                   'fel', left(new.error, 300),
                                                   'modell', (select bygg_leverantor || '/' || bygg_modell || ' (' || klass || ')'
                                                                from zeus_byggorder where id = o.id)));
  return null;
end $$;

revoke all on function zeus_modell_fel(text) from public, anon, authenticated;
revoke all on function zeus_byggorder_bedom_klass(uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_valj_auto(uuid) from public, anon, authenticated;
revoke all on function zeus_modellbyte_vid_fel() from public, anon, authenticated;
revoke all on function zeus_sjalvlakning() from public, anon, authenticated;
grant execute on function zeus_modell_fel(text) to service_role;
grant execute on function zeus_byggorder_bedom_klass(uuid) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_modellval_uppgift();  Allt rullas tillbaka.
create or replace function zeus_selftest_modellval_uppgift()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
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
        elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k where (k ->> 'kvalificerad')::boolean) and v not like '%claude-opus-5-5' then
          msg := 'utan underlag ska Opus 5.5 väljas först för en stor del, inte ' || v;
        elsif (select valmotivering from zeus_byggorder where id = o) not like '%Zeus bedömer delen som stor%' then
          msg := 'motiveringen säger inte varför delen är stor';
        end if;
      end if;
    end if;
    test := 'Zeus bedömer storleken själv: liten del liten, stor del stor och då den starkaste stora modellen (utan underlag Opus 5.5)';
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
           error = 'Bygget stoppades: växeln HTTP 402 budget_sparr: budget_spärr: uppdraget har förbrukat 5 av 5 kr' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if not exists (select 1 from zeus_byggorder_modellfel where order_id = o and leverantor = bl and modell = bm) then
      msg := 'den misslyckade modellen sparades inte';
    elsif v = bl || '/' || bm then
      msg := 'samma modell valdes igen efter budgetstoppet';
    elsif (select klass from zeus_byggorder where id = o) <> 'koda-stor' then
      msg := 'efter ett misslyckat försök gick Zeus inte upp till de starkare modellerna';
    elsif not exists (select 1 from agent_events where task_id = tk and event_type = 'byggorder_modellbyte'
                        and data ->> 'till' like v || '%') then
      msg := 'modellbytet loggades inte';
    end if;
    if msg is null then
      -- Ett andra fel med den nya modellen: ännu en annan modell, ingen av de två misslyckade.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: byggaren slutade utan att anropa klar' where id = tk;
      select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
      if v2 in (v, bl || '/' || bm) then
        msg := 'en modell som redan misslyckats valdes igen: ' || v2;
      elsif (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 2 then
        msg := 'fel antal sparade misslyckanden';
      end if;
    end if;
    test := 'ett misslyckat försök (också budgetstopp) byter till en starkare modell; en misslyckad modell väljs inte igen';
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
       or (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 2 then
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
end $$;

revoke all on function zeus_selftest_modellval_uppgift() from public, anon, authenticated;
grant execute on function zeus_selftest_modellval_uppgift() to service_role;
