-- 187: Zeus väljer modell för varje byggorder (steg 1c i docs/plan/MOLN-BYGGVAG-PROJEKT-2026-10-31.md).
--
-- Tobias 2026-10-31: "växeln skall vara på alla projekt och värderas utefter effektivitet och kostnad men
-- zeus skall bestämma varje gång". Varje byggorder får en byggare (leverantör och modell) och en granskare
-- som Zeus väljer, med en motivering som loggas. Valet måste finnas i växelns routning (zeus_routing) för
-- klassen och vara tillåtet för arbetsytan projekt. Granskaren kommer från en annan leverantör än byggaren
-- när granskning.annan_leverantor är på. En order kan inte starta utan ett val.
--
-- Underlaget för valet är zeus_modell_effektivitet: per klass och modell antal avslutade ordrar, andel
-- godkända, snitt rättningar, kostnad per godkänd order och mediantid. zeus_modell_forslag rangordnar:
-- billigast per godkänd order bland modeller med minst bygge.modell_min_ordrar avslutade ordrar och minst
-- bygge.modell_min_andel procent godkända; utan underlag gäller växelns routningsordning. Zeus provar en
-- annan modell i ungefär bygge.modell_utforska_procent procent av ordrarna, så att jämförelsen hålls ärlig.
-- Gränserna ändras i Kommandobryggan. Inget anropas och ingenting startar här.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('bygge.modell_min_ordrar', '3', '3', 'heltal', 1, 50, null, 'ordrar',
   'Minsta antal avslutade byggordrar innan en modells andel godkända räknas i Zeus modellval (187).'),
  ('bygge.modell_min_andel', '70', '70', 'heltal', 0, 100, null, 'procent',
   'Minsta andel godkända byggordrar för att en modell ska väljas på kostnad (187).'),
  ('bygge.modell_utforska_procent', '10', '10', 'heltal', 0, 50, null, 'procent',
   'Ungefär så stor andel av byggordrarna går till en annan modell än den billigaste, för en ärlig jämförelse (187).')
on conflict (nyckel) do nothing;

alter table zeus_byggorder
  add column klass text check (klass is null or klass in ('koda-liten', 'koda-stor')),
  add column bygg_leverantor text,
  add column bygg_modell text,
  add column granskare_leverantor text,
  add column granskare_modell text,
  add column valmotivering text check (valmotivering is null or length(valmotivering) between 10 and 1000),
  add column vald_at timestamptz;

-- En modell är valbar för klassen om den finns i växelns routning och leverantören är tillåten för projekt.
create or replace function zeus_modell_valbar(p_klass text, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_routing r where r.klass = p_klass and r.provider = p_provider and r.model = p_model)
     and exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p_provider = any(w.tillatna_leverantorer))
$$;

-- Zeus val för en planerad order. Kan göras om tills ordern startar; varje val loggas.
create or replace function zeus_byggorder_valj_modell(p_order uuid, p_klass text, p_bygg_leverantor text,
  p_bygg_modell text, p_granskare_leverantor text, p_granskare_modell text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_motiv text := btrim(coalesce(p_motivering, ''));
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus väljer modell för en byggorder';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'planerad' then
    raise exception 'zeus_spärr: modell väljs bara för en planerad order';
  end if;
  if coalesce(p_klass, '') not in ('koda-liten', 'koda-stor') then
    raise exception 'zeus_spärr: klassen ska vara koda-liten eller koda-stor';
  end if;
  if length(v_motiv) not between 10 and 1000 then
    raise exception 'zeus_spärr: motivera valet (10–1000 tecken)';
  end if;
  if not zeus_modell_valbar(p_klass, p_bygg_leverantor, p_bygg_modell) then
    raise exception 'zeus_spärr: byggaren %/% finns inte i växelns routning för % eller är inte tillåten för projekt',
      p_bygg_leverantor, p_bygg_modell, p_klass;
  end if;
  if not zeus_modell_valbar('granska', p_granskare_leverantor, p_granskare_modell) then
    raise exception 'zeus_spärr: granskaren %/% finns inte i växelns routning för granska eller är inte tillåten',
      p_granskare_leverantor, p_granskare_modell;
  end if;
  if coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true)
     and p_granskare_leverantor = p_bygg_leverantor then
    raise exception 'zeus_spärr: granskaren ska komma från en annan leverantör än byggaren';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set klass = p_klass, bygg_leverantor = p_bygg_leverantor, bygg_modell = p_bygg_modell,
         granskare_leverantor = p_granskare_leverantor, granskare_modell = p_granskare_modell,
         valmotivering = v_motiv, vald_at = now(), uppdaterad_at = now()
   where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  insert into agent_events (event_type, data) values ('byggorder_modellval', jsonb_build_object(
    'order', o.id, 'project_id', o.project_id, 'klass', p_klass,
    'bygg', p_bygg_leverantor || '/' || p_bygg_modell, 'granskare', p_granskare_leverantor || '/' || p_granskare_modell,
    'motivering', v_motiv));
  return jsonb_build_object('order', o.id, 'klass', p_klass, 'bygg_modell', p_bygg_modell, 'granskare_modell', p_granskare_modell);
end $$;

-- 185:s start kräver nu ett modellval.
create or replace function zeus_byggorder_starta(p_order uuid, p_task uuid default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus startar en byggorder';
  end if;
  if exists (select 1 from zeus_byggorder where id = p_order and status = 'planerad' and bygg_modell is null) then
    raise exception 'zeus_spärr: Zeus har inte valt modell för ordern';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'byggs', task_id = coalesce(p_task, task_id), uppdaterad_at = now()
   where id = p_order and status = 'planerad';
  if not found then
    raise exception 'zeus_spärr: ordern är inte planerad';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;

-- Effektivitet per klass och byggmodell, ur avslutade ordrar (godkänd, underkänd eller stoppad).
create or replace view zeus_modell_effektivitet with (security_invoker = true) as
select o.klass, o.bygg_leverantor as leverantor, o.bygg_modell as modell,
       count(*) as ordrar,
       count(*) filter (where o.status = 'godkand') as godkanda,
       round(100.0 * count(*) filter (where o.status = 'godkand') / count(*), 1) as andel_godkanda,
       round(avg(o.forsok)::numeric, 2) as snitt_rattning,
       round(sum(coalesce(o.kostnad_sek, 0)) / nullif(count(*) filter (where o.status = 'godkand'), 0), 2)
         as kostnad_per_godkand_sek,
       percentile_cont(0.5) within group (order by extract(epoch from (o.uppdaterad_at - o.created_at)))
         as median_sekunder
from zeus_byggorder o
where o.status in ('godkand', 'underkand', 'stoppad') and o.bygg_modell is not null
  and (public.is_admin() or zeus_request_role() in ('service_role', ''))
group by o.klass, o.bygg_leverantor, o.bygg_modell;
revoke all on zeus_modell_effektivitet from public, anon;
grant select on zeus_modell_effektivitet to authenticated, service_role;

-- Rangordning för Zeus val: kvalificerade modeller billigast först, sedan växelns routningsordning.
create or replace function zeus_modell_forslag(p_klass text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  min_ordrar int := coalesce((zeus_installning('bygge.modell_min_ordrar') #>> '{}')::int, 3);
  min_andel numeric := coalesce((zeus_installning('bygge.modell_min_andel') #>> '{}')::numeric, 70);
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    raise exception 'zeus_spärr: bara Zeus och ägaren ser modellförslagen';
  end if;
  return jsonb_build_object(
    'klass', p_klass,
    'utforska_procent', coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10),
    'kandidater', coalesce((
      select jsonb_agg(jsonb_build_object(
               'leverantor', r.provider, 'modell', r.model, 'routning', r.ordning,
               'ordrar', coalesce(e.ordrar, 0), 'andel_godkanda', e.andel_godkanda,
               'kostnad_per_godkand_sek', e.kostnad_per_godkand_sek,
               'kvalificerad', coalesce(e.ordrar, 0) >= min_ordrar and coalesce(e.andel_godkanda, 0) >= min_andel)
             order by (coalesce(e.ordrar, 0) >= min_ordrar and coalesce(e.andel_godkanda, 0) >= min_andel) desc,
                      case when coalesce(e.ordrar, 0) >= min_ordrar and coalesce(e.andel_godkanda, 0) >= min_andel
                           then e.kostnad_per_godkand_sek end asc nulls last,
                      r.ordning)
      from zeus_routing r
      join zeus_workspaces w on w.slug = 'projekt' and r.provider = any(w.tillatna_leverantorer)
      left join zeus_modell_effektivitet e on e.klass = r.klass and e.leverantor = r.provider and e.modell = r.model
      where r.klass = p_klass), '[]'::jsonb));
end $$;

revoke all on function zeus_modell_valbar(text, text, text) from public, anon, authenticated;
revoke all on function zeus_byggorder_valj_modell(uuid, text, text, text, text, text, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_valj_modell(uuid, text, text, text, text, text, text) to service_role;
revoke all on function zeus_byggorder_starta(uuid, uuid) from public, anon, authenticated;
grant execute on function zeus_byggorder_starta(uuid, uuid) to service_role;
revoke all on function zeus_modell_forslag(text) from public, anon;
grant execute on function zeus_modell_forslag(text) to authenticated, service_role;

-- ================================================================ 185:s självtest med modellval

-- Kör: select * from zeus_selftest_byggorder();  Allt rullas tillbaka.
create or replace function zeus_selftest_byggorder()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  p uuid;
  ide uuid;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön', 'Sidan svarar 200'),
                       'sokvagar', jsonb_build_array('index.html', 'tests/*'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Schema', 'mal', 'Strikt JSON-schema för DNA-grafen.',
                       'klart_nar', jsonb_build_array('Schemaprov gröna'),
                       'sokvagar', jsonb_build_array('src/schema/*'), 'uppskattad_sek', 10));
  r jsonb;
  r2 jsonb;
  o1 uuid;
  o2 uuid;
  nekad text;
  res jsonb;
  n int;
  publik boolean;
  fragor int;
  bl text; bm text; gl text; gm text;
begin
  begin
    -- 187: varje order behöver Zeus modellval innan den startar.
    select x.provider, x.model into bl, bm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'koda-liten' and x.provider = any(w.tillatna_leverantorer) order by x.ordning limit 1;
    select x.provider, x.model into gl, gm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'granska' and x.provider = any(w.tillatna_leverantorer) and x.provider <> bl order by x.ordning limit 1;
    -- Ett privat projekt: byggbudget men inget publicera i mandatet (samma väg som 133:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Privat prototyp för byggorder 185', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/185')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    p := (r ->> 'project_id')::uuid;

    -- 1. En plan över budgeten nekas.
    nekad := null;
    begin
      perform zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'För dyr',
        'mal', 'Allt på en gång, för mycket.', 'klart_nar', jsonb_build_array('x'),
        'sokvagar', jsonb_build_array('src/*'), 'uppskattad_sek', 1000)), 'Selftest: för dyr plan.');
    exception when others then nekad := sqlerrm; end;
    test := 'en plan över byggbudgeten nekas'; ok := nekad like 'zeus_spärr: planen kostar%'; detalj := nekad; return next;

    -- 2. En otillåten sökväg nekas.
    nekad := null;
    begin
      perform zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Fel väg',
        'mal', 'Försöker skriva utanför.', 'klart_nar', jsonb_build_array('x'),
        'sokvagar', jsonb_build_array('../zeus/secret'), 'uppskattad_sek', 1)), 'Selftest: fel sökväg.');
    exception when others then nekad := sqlerrm; end;
    test := 'en sökväg med .. nekas'; ok := nekad like '%otillåten sökväg%'; detalj := nekad; return next;

    -- 3. Ett förslag ger ingen order förrän ägaren godkänt.
    r := zeus_byggplan_foresla(p, delar, 'Selftest: plan med två delar.');
    test := 'ingen order utan godkänd plan';
    ok := zeus_byggorder_nasta(p) is null and not exists (select 1 from zeus_byggorder where project_id = p);
    detalj := null; return next;

    -- 4. Bara ägaren godkänner, och bara rätt sha.
    nekad := null;
    begin perform zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256');
    exception when others then nekad := sqlerrm; end;
    test := 'bara ägaren godkänner'; ok := nekad like 'zeus_spärr: bara ägaren%'; detalj := nekad; return next;

    perform set_config('request.jwt.claims', owner_claims, true);
    nekad := null;
    begin perform zeus_byggplan_godkann((r ->> 'plan_id')::uuid, repeat('0', 64));
    exception when others then nekad := sqlerrm; end;
    test := 'fel sha nekas'; ok := nekad like '%har ändrats sedan%'; detalj := nekad; return next;

    res := zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256');
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    o1 := (res ->> 'forsta_order')::uuid;
    test := 'godkänd plan ger första ordern (del 1), även utan publicera';
    ok := o1 is not null and (select del_nr = 1 and status = 'planerad' from zeus_byggorder where id = o1)
          and not zeus_projekt_mandat_tillater(p, 'publicera');
    detalj := coalesce(o1::text, 'ingen order'); return next;

    test := 'uppdragets mål skrivs ut från ordern';
    ok := zeus_byggorder_mal(o1) like '[BYGGORDER %] Del 1: Skelett%Ändra bara: index.html, tests/*%';
    detalj := null; return next;

    -- 5. Underkänt två gånger ger två rättningar, tredje gången stopp och en fråga i beslutskön.
    o2 := o1;
    for n in 1..3 loop
      perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 185: modellval.');
      perform zeus_byggorder_starta(o2);
      perform zeus_byggorder_inlamnad(o2, 1);
      res := zeus_byggorder_granskad(o2, false, 'Selftest: CI röd, försök ' || n || '.');
      o2 := (res ->> 'rattning')::uuid;
      exit when o2 is null;
    end loop;
    select count(*) into fragor from zeus_agarbeslut where rubrik = 'Byggorder stoppad: Skelett' and status = 'vantar';
    test := 'högst två rättningar, sedan stopp och fråga till ägaren';
    ok := res ->> 'status' = 'stoppad'
          and (select count(*) from zeus_byggorder where project_id = p and del_nr = 1) = 3
          and (select max(forsok) from zeus_byggorder where project_id = p) = 2
          and fragor = 1;
    detalj := res::text; return next;

    test := 'en stoppad del ger ingen ny order';
    ok := zeus_byggorder_nasta(p) is null; detalj := null; return next;

    -- 6. En ny planversion kräver ett nytt godkännande; den gamla gäller tills dess.
    r2 := zeus_byggplan_foresla(p, delar, 'Selftest: ny version efter stopp.');
    test := 'nytt förslag ändrar inte den godkända planen';
    ok := (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'godkand'
          and (select status from zeus_byggplaner where id = (r2 ->> 'plan_id')::uuid) = 'forslag';
    detalj := null; return next;

    perform set_config('request.jwt.claims', owner_claims, true);
    res := zeus_byggplan_godkann((r2 ->> 'plan_id')::uuid, r2 ->> 'sha256');
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    o1 := (res ->> 'forsta_order')::uuid;
    test := 'ny godkänd version ersätter den gamla och börjar om';
    ok := (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'ersatt'
          and (select plan_id from zeus_byggorder where id = o1) = (r2 ->> 'plan_id')::uuid;
    detalj := null; return next;

    -- 7. Godkänt ger nästa del; när alla delar är godkända ges ingen order.
    perform zeus_byggorder_valj_modell(o1, 'koda-liten', bl, bm, gl, gm, 'Selftest 185: modellval.');
    perform zeus_byggorder_starta(o1);
    perform zeus_byggorder_inlamnad(o1, 2);
    res := zeus_byggorder_granskad(o1, true, 'Selftest: CI grön och sidan svarar.');
    o2 := (res ->> 'nasta_order')::uuid;
    test := 'godkänt ger nästa del';
    ok := (select del_nr from zeus_byggorder where id = o2) = 2; detalj := res::text; return next;

    perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 185: modellval.');
    perform zeus_byggorder_starta(o2);
    perform zeus_byggorder_inlamnad(o2, 3);
    res := zeus_byggorder_granskad(o2, true, 'Selftest: schemaproven gröna.');
    test := 'alla delar godkända ger ingen fler order';
    ok := res ->> 'nasta_order' is null; detalj := null; return next;

    -- 8. Tabellerna går inte att skriva direkt, och en vanlig inloggad användare kan inte föreslå.
    nekad := null;
    begin update zeus_byggorder set status = 'godkand' where id = o1;
    exception when others then nekad := sqlerrm; end;
    test := 'direkt skrivning nekas'; ok := nekad like 'zeus_spärr: byggplaner och byggorder ändras bara%'; detalj := nekad; return next;

    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com"}', true);
    nekad := null;
    begin perform zeus_byggplan_foresla(p, delar, 'Selftest: fel roll.');
    exception when others then nekad := sqlerrm; end;
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    test := 'en inloggad användare kan inte föreslå en plan'; ok := nekad like 'zeus_spärr: bara Zeus%'; detalj := nekad; return next;

    -- 9. Utan publicera nekas publicering som förut (081/085).
    publik := zeus_projekt_mandat_tillater(p, 'publicera');
    test := 'privat plan ger ingen rätt att publicera'; ok := not publik; detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.ide_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_byggorder() from public, anon, authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_modellval();  Allt rullas tillbaka.
create or replace function zeus_selftest_modellval()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; o uuid; nekad text; f jsonb;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Schema', 'mal', 'Strikt JSON-schema för grafen.',
                       'klart_nar', jsonb_build_array('Schemaprov gröna'), 'sokvagar', jsonb_build_array('src/*'), 'uppskattad_sek', 5));
begin
  begin
    -- En byggare och en granskare från växelns routning, från olika leverantörer.
    select x.provider, x.model into bl, bm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'koda-liten' and x.provider = any(w.tillatna_leverantorer) order by x.ordning limit 1;
    select x.provider, x.model into gl, gm from zeus_routing x join zeus_workspaces w on w.slug = 'projekt'
     where x.klass = 'granska' and x.provider = any(w.tillatna_leverantorer) and x.provider <> bl order by x.ordning limit 1;
    if bl is null or gl is null then
      test := 'routningen har en byggare och en granskare från olika leverantörer'; ok := false;
      detalj := coalesce(bl, 'ingen byggare') || ' / ' || coalesce(gl, 'ingen granskare'); return next; return;
    end if;

    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 187', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/187')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 187: två delar.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);

    -- 1. Ingen start utan modellval.
    nekad := null;
    begin perform zeus_byggorder_starta(o); exception when others then nekad := sqlerrm; end;
    test := 'en order startar inte utan modellval'; ok := nekad like '%inte valt modell%'; detalj := nekad; return next;

    -- 2. Modell utanför routningen nekas.
    nekad := null;
    begin perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, 'finns-inte-187', gl, gm, 'Selftest: fel modell.');
    exception when others then nekad := sqlerrm; end;
    test := 'en modell utanför växelns routning nekas'; ok := nekad like '%finns inte i växelns routning%'; detalj := nekad; return next;

    -- 3. Granskare från samma leverantör nekas.
    nekad := null;
    begin perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, bl, bm, 'Selftest: samma leverantör.');
    exception when others then nekad := sqlerrm; end;
    test := 'granskaren kan inte vara samma leverantör som byggaren';
    ok := nekad like '%granskaren%'; detalj := nekad; return next;

    -- 4. Ett giltigt val loggas och ordern kan starta.
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest: billigast utan underlag, routningens första.');
    test := 'giltigt val sparas och loggas';
    ok := (select bygg_modell = bm and granskare_leverantor = gl and valmotivering like 'Selftest:%' from zeus_byggorder where id = o)
          and exists (select 1 from agent_events where event_type = 'byggorder_modellval' and data ->> 'order' = o::text);
    detalj := null; return next;

    -- 5. Utfallet syns i effektiviteten och i förslaget.
    perform zeus_byggorder_starta(o);
    perform zeus_byggorder_inlamnad(o, 4);
    r := zeus_byggorder_granskad(o, true, 'Selftest: CI grön.');
    test := 'utfallet räknas i zeus_modell_effektivitet';
    ok := exists (select 1 from zeus_modell_effektivitet where klass = 'koda-liten' and leverantor = bl and modell = bm
                    and ordrar >= 1 and godkanda >= 1);
    detalj := null; return next;

    f := zeus_modell_forslag('koda-liten');
    test := 'förslaget listar routningens modeller med underlag';
    ok := jsonb_array_length(f -> 'kandidater') >= 1
          and exists (select 1 from jsonb_array_elements(f -> 'kandidater') k where k ->> 'modell' = bm and (k ->> 'ordrar')::int >= 1);
    detalj := left(f::text, 300); return next;

    -- 6. En startad order kan inte få nytt modellval.
    nekad := null;
    begin perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest: för sent.');
    exception when others then nekad := sqlerrm; end;
    test := 'modellval bara för planerad order'; ok := nekad like '%planerad order%'; detalj := nekad; return next;

    -- 7. En inloggad användare kan inte välja modell.
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"nagon@example.com"}', true);
    nekad := null;
    begin perform zeus_byggorder_valj_modell((r ->> 'nasta_order')::uuid, 'koda-liten', bl, bm, gl, gm, 'Selftest: fel roll.');
    exception when others then nekad := sqlerrm; end;
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    test := 'en inloggad användare kan inte välja modell'; ok := nekad like 'zeus_spärr: bara Zeus%'; detalj := nekad; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_modellval() from public, anon, authenticated, service_role;
