-- 190: Zeus väljer bara modeller som växeln faktiskt kan anropa för projekt.
--
-- Första riktiga planen (Polymorphic, 2026-11-01) visade två fel i 187/189:s modellval:
--   1. Granskaren blev openai/gpt-6.1-sol. Växeln har ingen kod för OpenAI (IMPLEMENTERADE i
--      supabase/functions/vaxel/contract.ts) och modellen saknar aktivt pris. Valet gick inte att använda.
--   2. Arbetsytan projekt saknar modellnycklar. Ett val som växeln inte kan använda ska aldrig startas.
--
-- zeus_modell_anropbar(leverantör, modell) är sann bara om allt växeln prövar för arbetsytan projekt
-- håller: leverantören finns i växelns kod och är aktiv, modellen har ett aktivt pris som inte är ett
-- abonnemang, leverantören är tillåten i arbetsytan och arbetsytan har en aktiv nyckel av slaget som inte
-- senast avvisades eller saknade krediter.
--
--   Förslag     zeus_modell_forslag visar bara anropbara modeller.
--   Granskare   väljs ur routningen för granska, och finns där ingen anropbar från en annan leverantör
--               än byggaren, ur övriga klassers routning (billigast först). Växeln låser granskaren via
--               ordern (orderLock), så modellen behöver inte stå under granska i routningen.
--   Val         zeus_byggorder_valj_modell nekar en modell som inte är anropbar.
--   Urval       zeus_moln_nasta_bygge tar bara en order vars båda modeller är anropbara.
--   Omval       zeus_byggorder_omval() ger planerade ordrar utan giltigt val ett nytt val (pg_cron varje
--               timme och en gång nu). Utan anropbar modell väntar ordern med en händelse som säger varför.
--
-- Inga nycklar, flaggor eller routningar ändras. Befintliga ordrars val ändras bara för planerade
-- ordrar vars val inte går att använda.

-- ================================================================ anropbar

-- Leverantörerna i växelns kod: samma lista som IMPLEMENTERADE i supabase/functions/vaxel/contract.ts
-- (kontraktstestet jämför dem).
create or replace function zeus_vaxel_implementerade()
returns text[] language sql immutable as $$
  select array['anthropic', 'gemini_vertex_eu', 'moonshot', 'mistral']
$$;

create or replace function zeus_modell_anropbar(p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_provider = any(zeus_vaxel_implementerade()), false)
     and exists (select 1 from zeus_providers pr where pr.id = p_provider and pr.aktiv)
     and exists (select 1 from zeus_model_prices_idag m
                  where m.provider = p_provider and m.model = p_model and m.aktiv is not false
                    and coalesce(m.tier, '') <> 'abonnemang'
                    and m.sek_per_mtok_in is not null and m.sek_per_mtok_out is not null)
     and exists (select 1 from zeus_workspaces w
                  where w.slug = 'projekt' and w.status = 'aktiv' and p_provider = any(w.tillatna_leverantorer))
     and exists (select 1 from zeus_secrets s join zeus_workspaces w on w.id = s.workspace_id
                  where w.slug = 'projekt' and s.kind = p_provider and s.aktiv
                    and s.status not in ('fel_nyckel', 'saldo_slut'))
$$;

-- 187: valbar byggare kräver nu också att växeln kan anropa modellen.
create or replace function zeus_modell_valbar(p_klass text, p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_routing r where r.klass = p_klass and r.provider = p_provider and r.model = p_model)
     and exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p_provider = any(w.tillatna_leverantorer))
     and zeus_modell_anropbar(p_provider, p_model)
$$;

-- En granskare finns i växelns routning för någon klass och kan anropas.
create or replace function zeus_granskare_valbar(p_provider text, p_model text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from zeus_routing r where r.provider = p_provider and r.model = p_model)
     and zeus_modell_anropbar(p_provider, p_model)
$$;

-- 187:s förslag, bara anropbara modeller.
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
      where r.klass = p_klass and zeus_modell_anropbar(r.provider, r.model)), '[]'::jsonb));
end $$;

-- Granskarkandidater: först routningen för granska, sedan övriga klasser (billigast först per modell).
create or replace function zeus_granskare_kandidater()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('leverantor', x.provider, 'modell', x.model, 'kalla', x.kalla)
                            order by x.prio, x.pris, x.ordning), '[]'::jsonb)
  from (select distinct on (r.provider, r.model) r.provider, r.model, r.ordning,
               case when r.klass = 'granska' then 0 else 1 end prio,
               case when r.klass = 'granska' then 'granska' else 'annan klass (' || r.klass || ')' end kalla,
               coalesce((select m.sek_per_mtok_out from zeus_model_prices_idag m
                          where m.provider = r.provider and m.model = r.model limit 1), 1e9) pris
          from zeus_routing r
         where zeus_modell_anropbar(r.provider, r.model)
         order by r.provider, r.model, case when r.klass = 'granska' then 0 else 1 end, r.ordning) x
$$;

-- ================================================================ val

-- 189:s val, med granskaren prövad mot zeus_granskare_valbar och byggaren mot anropbarhet (via valbar).
create or replace function zeus_byggorder_valj_modell(p_order uuid, p_klass text, p_bygg_leverantor text,
  p_bygg_modell text, p_granskare_leverantor text, p_granskare_modell text, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_motiv text := btrim(coalesce(p_motivering, ''));
begin
  if zeus_request_role() not in ('service_role', '') and coalesce(current_setting('zeus.modellval_auto', true), '') <> '1' then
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
    raise exception 'zeus_spärr: byggaren %/% finns inte i växelns routning för %, är inte tillåten för projekt eller kan inte anropas av växeln',
      p_bygg_leverantor, p_bygg_modell, p_klass;
  end if;
  if not zeus_granskare_valbar(p_granskare_leverantor, p_granskare_modell) then
    raise exception 'zeus_spärr: granskaren %/% finns inte i växelns routning eller kan inte anropas av växeln',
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

-- 189:s automatiska val med anropbara kandidater och granskare ur zeus_granskare_kandidater.
create or replace function zeus_byggorder_valj_auto(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_klass text;
  f jsonb;
  g jsonb := zeus_granskare_kandidater();
  b jsonb;
  gr jsonb;
  v_utforska int := coalesce((zeus_installning('bygge.modell_utforska_procent') #>> '{}')::int, 10);
  v_tal int;
  v_skal text;
  v_annan boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  r jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  select coalesce(nullif(x ->> 'klass', ''), 'koda-liten') into v_klass
    from zeus_byggplaner pl, jsonb_array_elements(pl.delar) x
   where pl.id = o.plan_id and (x ->> 'nr')::int = o.del_nr;
  if v_klass is null or v_klass not in ('koda-liten', 'koda-stor') then
    v_klass := 'koda-liten';
  end if;
  f := zeus_modell_forslag(v_klass) -> 'kandidater';
  if jsonb_array_length(coalesce(f, '[]')) = 0 then
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'orsak', 'ingen byggare för ' || v_klass
                         || ' som växeln kan anropa (kod, aktivt pris och nyckel i arbetsytan projekt)'));
    return null;
  end if;
  v_tal := abs(('x' || substr(md5(o.id::text), 1, 7))::bit(28)::int) % 100;
  if jsonb_array_length(f) > 1 and v_tal < v_utforska then
    select k into b from jsonb_array_elements(f) with ordinality e(k, n)
     where n > 1 order by (k ->> 'ordrar')::int, n limit 1;
    v_skal := 'utforskning (' || v_utforska || ' % av ordrarna prövar den minst prövade modellen)';
  else
    b := f -> 0;
    v_skal := case when (b ->> 'kvalificerad')::boolean
                   then 'billigast per godkänd order bland kvalificerade modeller ('
                        || coalesce(b ->> 'kostnad_per_godkand_sek', '?') || ' kr, '
                        || coalesce(b ->> 'andel_godkanda', '?') || ' % godkända)'
                   else 'växelns routningsordning, ingen modell har ännu tillräckligt underlag' end;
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
                                  left('Zeus automatiska val (190): ' || v_skal || '. Granskare '
                                       || (gr ->> 'leverantor') || '/' || (gr ->> 'modell') || ' ur '
                                       || (gr ->> 'kalla') || ', annan leverantör än byggaren.', 1000));
  perform set_config('zeus.modellval_auto', '', true);
  return r;
end $$;

-- Planerade ordrar utan giltigt val (inget val, eller en modell som inte går att anropa) får ett nytt.
-- Körs varje timme; en order som redan har ett giltigt val rörs inte.
create or replace function zeus_byggorder_omval()
returns int language plpgsql security definer set search_path = public as $$
declare
  o record;
  n int := 0;
begin
  if not coalesce((zeus_installning('bygge.modellval_auto') #>> '{}')::boolean, false) then
    return 0;
  end if;
  for o in
    select x.id from zeus_byggorder x
     where x.status = 'planerad'
       and (x.bygg_modell is null or x.granskare_modell is null
            or not zeus_modell_anropbar(x.bygg_leverantor, x.bygg_modell)
            or not zeus_modell_anropbar(x.granskare_leverantor, x.granskare_modell))
     order by x.created_at
     limit 20
  loop
    begin
      if zeus_byggorder_valj_auto(o.id) is not null then
        n := n + 1;
      end if;
    exception when others then
      perform set_config('zeus.modellval_auto', '', true);
      insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
        jsonb_build_object('order', o.id, 'orsak', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $$;

-- ================================================================ urval

-- 188:s urval, med kravet att båda modellerna går att anropa.
create or replace function zeus_moln_nasta_bygge()
returns uuid language sql stable security definer set search_path = public as $$
  select o.id
  from zeus_byggorder o
  join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
  join board_projects p on p.id = o.project_id and p.status = 'aktiv'
  join zeus_projekt_infra i on i.project_id = o.project_id and i.status = 'klar'
   and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug)
  join zeus_workspaces w on w.slug = 'projekt' and w.status = 'aktiv'
  left join agent_tasks t on t.id = o.task_id
  where coalesce((zeus_installning('bygge.molnet') #>> '{}')::boolean, false)
    and o.status = 'planerad'
    and o.bygg_modell is not null and o.granskare_modell is not null
    and zeus_modell_anropbar(o.bygg_leverantor, o.bygg_modell)
    and zeus_modell_anropbar(o.granskare_leverantor, o.granskare_modell)
    and case
          when o.task_id is null then o.budget_sek >= 1 and o.budget_sek <= zeus_byggplan_kvar(o.project_id)
          else t.status = 'pending'
               and not coalesce(t.i_felko, false)
               and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
               and not exists (select 1 from zeus_moln_korningar k
                                where k.task_id = t.id and k.forsok = t.forsok and not zeus_moln_omforsokbar(k.orsak)
                                  and k.begard_at > coalesce((select max(e.created_at) from agent_events e
                                                               where e.task_id = t.id and e.event_type = 'felko_kor_igen'),
                                                              '-infinity'::timestamptz))
        end
  order by o.created_at
  limit 1
$$;

-- ================================================================ schemaläggning och rättigheter

select cron.schedule('zeus-byggorder-omval', '47 * * * *', $$select zeus_byggorder_omval()$$);

revoke all on function zeus_vaxel_implementerade() from public, anon, authenticated;
revoke all on function zeus_modell_anropbar(text, text) from public, anon, authenticated;
revoke all on function zeus_granskare_valbar(text, text) from public, anon, authenticated;
revoke all on function zeus_granskare_kandidater() from public, anon, authenticated;
revoke all on function zeus_byggorder_omval() from public, anon, authenticated, service_role;
revoke all on function zeus_modell_valbar(text, text, text) from public, anon, authenticated;
revoke all on function zeus_byggorder_valj_auto(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggorder_valj_modell(uuid, text, text, text, text, text, text) from public, anon, authenticated;
grant execute on function zeus_byggorder_valj_modell(uuid, text, text, text, text, text, text) to service_role;
revoke all on function zeus_moln_nasta_bygge() from public, anon, authenticated;
revoke all on function zeus_modell_forslag(text) from public, anon;
grant execute on function zeus_modell_forslag(text) to authenticated, service_role;

-- Planerade ordrar med ett val som inte går att använda får ett nytt nu (eller väntar med en händelse).
select zeus_byggorder_omval();

-- ================================================================ äldre självtester med anropbara modeller

-- Självtesternas modellnycklar för arbetsytan projekt (bara inom självtestets transaktion, som rullas
-- tillbaka). Utan dem kan inget modellval göras sedan 190, eftersom valet kräver en nyckel.
create or replace function zeus_testhjalp_projekt_nycklar()
returns void language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  k text;
begin
  perform set_config('zeus.secret_fn', '1', true);
  foreach k in array array['anthropic', 'moonshot', 'gemini_vertex_eu'] loop
    if not exists (select 1 from zeus_secrets where workspace_id = ws and kind = k and aktiv
                     and status not in ('fel_nyckel', 'saldo_slut')) then
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), ws, k, 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar');
    end if;
  end loop;
  perform set_config('zeus.secret_fn', '', true);
end $$;
revoke all on function zeus_testhjalp_projekt_nycklar() from public, anon, authenticated, service_role;

-- 187:s zeus_selftest_byggorder med modellnycklar och anropbart urval (190).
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
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    -- 187: varje order behöver Zeus modellval innan den startar.
    -- 190: bara modeller som växeln kan anropa; granskaren från en annan leverantör.
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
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

-- 188:s zeus_selftest_moln_bygge med modellnycklar och anropbart urval (190).
create or replace function zeus_selftest_moln_bygge()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  v_moln uuid;
  v_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  v_task uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  st jsonb;
  msg text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    -- Utgångsläge som i 172: bara zeus-cloud påslagen, molnet på, inget riktigt anrop till GitHub.
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where enabled;
    select id into v_moln from agent_workers where name = 'zeus-cloud';
    if v_moln is null then
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
      returning id into v_moln;
    else
      update agent_workers set enabled = true where id = v_moln;
    end if;
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    -- 190: bara modeller som växeln kan anropa; granskaren från en annan leverantör.
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    -- Ett privat projekt med godkänd plan, modellval och ett eget repo som provisioneringen har gjort klart.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Projektbygge självtest 188', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/188')),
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
    r := zeus_byggplan_foresla(p, delar, 'Selftest 188: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 188: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    -- Inga andra väntande uppdrag i zeus eller öppna körningar stör provet.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'startad';
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;

    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';

    -- 1. Av från start: ingen byggorder väljs.
    test := 'bygge.molnet av: ingen byggorder väljs';
    ok := zeus_moln_nasta_bygge() is null and zeus_moln_begar_intern() is null
          and not exists (select 1 from zeus_moln_korningar where byggorder_id = o);
    detalj := null; return next;

    -- 2. På: ordern väljs, får ett projektuppdrag och en begärd körning mot zeus-project-build.yml.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'ordern väljs och får uppdrag och körning mot projektflödet';
    ok := zeus_moln_nasta_bygge() = o;
    v_k := zeus_moln_begar_intern();
    select * into k from zeus_moln_korningar where id = v_k;
    select task_id into v_task from zeus_byggorder where id = o;
    ok := ok and k.byggorder_id = o and k.status = 'begard' and k.task_id = v_task
          and zeus_moln_workflow(v_k) = 'zeus-project-build.yml'
          and (select projekt_id = p and projekt_typ = 'bygg' and workspace_id = (select id from zeus_workspaces where slug = 'projekt')
                      and goal like '[BYGGORDER %' and budget_sek = 5 and status = 'pending'
                 from agent_tasks where id = v_task)
          and (select count(*) from zeus_moln_korningar where byggorder_id = o) = 1;
    detalj := coalesce(k.status, 'ingen körning'); return next;

    -- 3. Ett zeus-uppdrag går före byggordern men väljs aldrig av byggurvalet.
    test := 'urvalet för zeus är oförändrat och byggurvalet tar inte zeus-uppdrag';
    ok := zeus_moln_workflow(v_k) <> 'zeus-cloud-run.yml'
          and zeus_moln_nasta_uppdrag() is distinct from v_task
          and zeus_moln_nasta_bygge() is null;   -- en körning pågår och ordern har redan en
    detalj := null; return next;

    -- 4. Bara molnflödet startar; starten ger ordern, repot och modellerna.
    msg := null;
    begin
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_moln_bygge_start(v_k, 4242);
      msg := 'ägaren kunde starta bygget';
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    st := zeus_moln_bygge_start(v_k, 4242);
    if zeus_moln_bygge_start(v_k, 4242) ->> 'order_id' is distinct from o::text then
      msg := coalesce(msg || '; ', '') || 'samma start två gånger gav inte samma order';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'start: bara molnflödet; ordern byggs och uppdraget tas av zeus-cloud';
    ok := msg is null and st ->> 'order_id' = o::text and st ->> 'repo' like 'zeus-projekt-prov/%'
          and st #>> '{bygg,modell}' = bm and st #>> '{granskare,leverantor}' = gl
          and (select status from zeus_byggorder where id = o) = 'byggs'
          and (select status = 'running' and claimed_by = v_moln from agent_tasks where id = v_task)
          and (select status from zeus_moln_korningar where id = v_k) = 'startad';
    detalj := coalesce(msg, left(st::text, 200)); return next;

    -- 5. Ett misslyckat uppdrag (felkön) lämnar tillbaka ordern som planerad, och den väljs inte igen
    --    förrän ägaren kör igen.
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_moln_klar(v_k, 'misslyckad', 90, 'runtime_fel');
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'failed', completed_at = now(), error = 'zeus_spärr: provfel som inte är tillfälligt'
     where id = v_task;
    test := 'misslyckat uppdrag: ordern planerad igen, ingen ny körning utan Kör igen';
    ok := (select status from zeus_byggorder where id = o) = 'planerad'
          and (select i_felko from agent_tasks where id = v_task)
          and zeus_moln_nasta_bygge() is null;
    detalj := (select status || '/' || coalesce(utfall, '') from zeus_byggorder where id = o); return next;

    -- 6. Kör igen: samma order och samma uppdrag väljs igen.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(v_task, 'kor_igen');
    perform set_config('request.jwt.claims', '', true);
    test := 'efter Kör igen väljs ordern igen med samma uppdrag';
    ok := zeus_moln_nasta_bygge() = o;
    v_k2 := zeus_moln_begar_intern();
    ok := ok and (select task_id = v_task and byggorder_id = o from zeus_moln_korningar where id = v_k2);
    detalj := null; return next;

    -- 7. En order som stoppas efter begäran byggs aldrig: starten avbryter körningen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad', utfall = 'Selftest 188: stoppad.' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    st := zeus_moln_bygge_start(v_k2, 4343);
    perform set_config('request.jwt.claims', '', true);
    select * into k from zeus_moln_korningar where id = v_k2;
    test := 'en stoppad order avbryter körningen före start';
    ok := st is null and k.status = 'avbruten' and k.orsak = 'stoppad_fore_start:order_stoppad'
          and (select status from agent_tasks where id = v_task) = 'pending';
    detalj := k.status || '/' || coalesce(k.orsak, ''); return next;

    -- 8. Nödstopp ger inget val; budget som inte räcker ger inget val; utan modellval ingen order.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'planerad' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    msg := null;
    if zeus_moln_begar_intern() is not null then msg := 'nödstopp gav en körning'; end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = null, budget_sek = 100000 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'en order över budgeten valdes'; end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 5, bygg_modell = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'en order utan modellval valdes'; end if;
    test := 'nödstopp, budget som inte räcker och saknat modellval ger inget bygge'; ok := msg is null; detalj := msg; return next;

    -- 9. Utan klart eget repo väljs ingen order.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set bygg_modell = bm where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update zeus_projekt_infra set status = 'vantar' where project_id = p;
    msg := case when zeus_moln_nasta_bygge() is not null then 'en order utan klart repo valdes' end;
    update zeus_projekt_infra set status = 'klar', repo = 'Carneteg/zeus-produkter' where project_id = p;
    if zeus_moln_nasta_bygge() is not null then msg := coalesce(msg || '; ', '') || 'det delade repot godtogs'; end if;
    test := 'utan ett eget klart repo byggs inget'; ok := msg is null; detalj := msg; return next;

    -- 10. Avfärdar ägaren uppdraget stoppas ordern.
    update zeus_projekt_infra set repo = 'zeus-projekt-prov/' || slug where project_id = p;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = v_task where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'cancelled' where id = v_task;
    test := 'ett avfärdat uppdrag stoppar ordern';
    ok := (select status from zeus_byggorder where id = o) = 'stoppad'; detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;

-- 189:s zeus_selftest_modellval med modellnycklar och anropbart urval (190).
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
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    -- 189: provet väljer själv; Zeus automatiska val prövas i zeus_selftest_beslutsloop.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.modellval_auto';
    -- En byggare och en granskare från växelns routning, från olika leverantörer.
    -- 190: bara modeller som växeln kan anropa; granskaren från en annan leverantör.
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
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

-- 189:s zeus_selftest_beslutsloop med modellnycklar och anropbart urval (190).
create or replace function zeus_selftest_beslutsloop()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; o uuid; o2 uuid; res jsonb; t uuid; fraga uuid; pl uuid; msg text;
  f jsonb;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'),
                       'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Schema', 'mal', 'Strikt JSON-schema för grafen.',
                       'klart_nar', jsonb_build_array('Schemaprov gröna'), 'sokvagar', jsonb_build_array('src/*'),
                       'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    update zeus_installningar set varde = 'false' where nyckel in ('bygge.planera_auto', 'nodstopp');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beslutsloop självtest 189', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/189')),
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
    -- Andra projekt får inte stå före i planeringen under provet.
    update board_projects set created_at = '1990-01-01' where id = p;

    -- 1. Av från start: ingen planering.
    test := 'bygge.planera_auto av: inget planeringsuppdrag';
    ok := zeus_byggplan_planera() is null; detalj := null; return next;

    -- 2. På: projektet utan plan får ett planeringsuppdrag, bara ett per dygn.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
    t := zeus_byggplan_planera();
    test := 'planeringsuppdraget skapas en gång med projekt, budget, regler och svarsformat';
    ok := (select goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and goal like '%Byggbudget kvar: %'
                  and goal like '%Del 1 är alltid ett skelett%' and goal like '%```json%'
                  and status = 'pending' from agent_tasks where id = t);
    perform zeus_byggplan_planera();
    ok := ok and (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') = 1;
    detalj := coalesce(t::text, 'inget uppdrag'); return next;

    -- 3. Ett svar utan JSON-block nekas och loggas; uppdraget självt blir klart.
    insert into agent_tasks (goal, workspace_id) values (zeus_byggplan_planeringsmal(p),
      (select id from zeus_workspaces where slug = 'zeus')) returning id into o2;
    update agent_tasks set status = 'completed', result = 'Jag föreslår en plan i prosa.' where id = o2;
    test := 'ett svar utan JSON-block blir inget förslag';
    ok := exists (select 1 from agent_events where task_id = o2 and event_type = 'byggplan_forslag_nekat')
          and not exists (select 1 from zeus_byggplaner where project_id = p)
          and (select status from agent_tasks where id = o2) = 'completed';
    detalj := null; return next;

    -- 4. Ett giltigt svar blir ett planförslag och en fråga i beslutskön, bunden till planversionen.
    update agent_tasks set status = 'completed',
           result = E'Två delar, skelett först.\n```json\n' || jsonb_build_object('motivering', 'Skelett först, sedan schema.', 'delar', delar)::text || E'\n```'
     where id = t;
    select id into pl from zeus_byggplaner where project_id = p and status = 'forslag';
    select id into fraga from zeus_agarbeslut where byggplan_id = pl;
    test := 'svaret blir planförslag och en fråga i beslutskön';
    ok := pl is not null and fraga is not null
          and (select status = 'vantar' and typ = 'ovrigt' and fragat_av = 'zeus' and kostnad_sek = 10
                 from zeus_agarbeslut where id = fraga);
    detalj := coalesce(fraga::text, 'ingen fråga'); return next;

    -- 5. Ägarens ja i beslutskön godkänner exakt den versionen; första ordern får Zeus modellval direkt.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(fraga, 'ja', null);
    perform set_config('request.jwt.claims', '', true);
    select id into o from zeus_byggorder where plan_id = pl and del_nr = 1;
    f := zeus_modell_forslag('koda-liten') -> 'kandidater';
    test := 'ja i beslutskön godkänner planen och första ordern får modellval';
    ok := (select status from zeus_byggplaner where id = pl) = 'godkand'
          and (select status from zeus_agarbeslut where id = fraga) = 'verkstalld'
          and (select bygg_modell = f -> 0 ->> 'modell' and bygg_leverantor = f -> 0 ->> 'leverantor'
                      and granskare_leverantor <> bygg_leverantor and klass = 'koda-liten'
                      and valmotivering like 'Zeus automatiska val (190):%'
                 from zeus_byggorder where id = o);
    detalj := (select coalesce(bygg_leverantor, '-') || '/' || coalesce(bygg_modell, '-') || ' ' || coalesce(valmotivering, '')
                 from zeus_byggorder where id = o); return next;

    -- 6. Ett underkänt utfall återkopplas och blir en lärdom i nästa del.
    perform zeus_byggorder_starta(o, t);
    perform zeus_byggorder_inlamnad(o, 2);
    res := zeus_byggorder_granskad(o, false, 'Selftest 189: CI saknade testet för tom graf.');
    o2 := (res ->> 'rattning')::uuid;
    test := 'underkänt återkopplas, rättningen får modellval';
    ok := exists (select 1 from agent_events where event_type = 'byggorder_aterkoppling' and data ->> 'order' = o::text
                    and data ->> 'status' = 'underkand')
          and (select bygg_modell is not null from zeus_byggorder where id = o2);
    detalj := null; return next;

    perform zeus_byggorder_starta(o2);
    perform zeus_byggorder_inlamnad(o2, 2);
    res := zeus_byggorder_granskad(o2, true, 'Selftest 189: CI grön.');
    test := 'nästa del får lärdomen i sitt mål';
    ok := zeus_byggorder_mal((res ->> 'nasta_order')::uuid) like '%Lärdomar från tidigare ordrar i projektet:%CI saknade testet för tom graf%';
    detalj := left(zeus_byggorder_mal((res ->> 'nasta_order')::uuid), 300); return next;

    -- 7. Med automatiskt modellval avstängt väntar en ny order på ett val.
    update zeus_installningar set varde = 'false' where nyckel = 'bygge.modellval_auto';
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where project_id = p and status in ('planerad', 'byggs', 'granskas');
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
    values (pl, p, 2, 9, 'Prov', 'Selftest 189: utan automatiskt val.', array['x'], array['src/*'], 1)
    returning id into o2;
    perform set_config('zeus.byggorder_fn', '', true);
    test := 'automatiskt modellval av: ordern får inget val';
    ok := (select bygg_modell is null from zeus_byggorder where id = o2); detalj := null; return next;

    -- 8. Ett nej i beslutskön avslår planen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'stoppad' where id = o2;
    perform set_config('zeus.byggorder_fn', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 189: ny version.');
    fraga := zeus_agarbeslut_skapa('ovrigt', 'Prov 189: ny plan', 'Selftest 189: frågan om en ny version.',
                                   'Godkänns.', 'Avslås.', null, null, null, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = fraga;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(fraga, 'nej', 'Selftest 189: för stora delar.');
    perform set_config('request.jwt.claims', '', true);
    test := 'nej i beslutskön avslår planen och kommentaren följer med till nästa planering';
    ok := (select status from zeus_byggplaner where id = (r ->> 'plan_id')::uuid) = 'avslagen'
          and (select status from zeus_agarbeslut where id = fraga) = 'verkstalld'
          and zeus_byggplan_planeringsmal(p) like '%Ägarens kommentar till förra förslaget: Selftest 189: för stora delar.%';
    detalj := null; return next;

    -- 9. Rättigheter: inga nya interna funktioner nås av API-rollerna.
    test := 'rättigheter: de interna funktionerna nås inte av anon, authenticated eller service_role';
    ok := not has_function_privilege('authenticated', 'zeus_byggplan_godkann_intern(uuid,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggplan_godkann_intern(uuid,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggplan_planera()', 'execute')
          and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
          and has_function_privilege('authenticated', 'zeus_byggplan_godkann(uuid,text)', 'execute');
    detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_modellval_anropbar();  Allt rullas tillbaka.
create or replace function zeus_selftest_modellval_anropbar()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  o uuid;
  pl uuid;
  p uuid;
  ide uuid;
  r jsonb;
  nekad text;
  old_claims text := current_setting('request.jwt.claims', true);
begin
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel = 'bygge.modell_utforska_procent';
    -- Utgångsläge: inga modellnycklar i projekt.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws;
    perform set_config('zeus.secret_fn', '', true);

    -- 1. Utan nyckel, kod eller pris går ingen modell att anropa.
    test := 'utan nyckel i projekt, kod eller aktivt pris är modellen inte anropbar';
    ok := not zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5')
          and not zeus_modell_anropbar('openai', 'gpt-6.1-sol')
          and not zeus_modell_anropbar('anthropic', 'claude-code')
          and jsonb_array_length(zeus_modell_forslag('koda-liten') -> 'kandidater') = 0;
    detalj := null; return next;

    -- 2. Med nycklar för anthropic och moonshot blir de anropbara; openai aldrig (ingen kod i växeln).
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    values (gen_random_uuid(), ws, 'anthropic', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar'),
           (gen_random_uuid(), ws, 'moonshot', 'selftest 190', gen_random_uuid(), 'xxxx', 'okontrollerad'),
           (gen_random_uuid(), ws, 'openai', 'selftest 190', gen_random_uuid(), 'xxxx', 'fungerar');
    perform set_config('zeus.secret_fn', '', true);
    test := 'med nyckel blir anthropic och moonshot anropbara, openai och abonnemang aldrig';
    ok := zeus_modell_anropbar('anthropic', 'claude-sonnet-5-5') and zeus_modell_anropbar('moonshot', 'kimi-k3')
          and not zeus_modell_anropbar('openai', 'gpt-6.1-sol') and not zeus_modell_anropbar('anthropic', 'claude-code')
          and not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := (zeus_modell_forslag('koda-liten') -> 'kandidater')::text; return next;

    -- 3. Granskaren tas från en annan leverantör även när routningen för granska bara har byggarens.
    test := 'granskarkandidater är anropbara och finns från en annan leverantör än anthropic';
    ok := exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k where k ->> 'leverantor' <> 'anthropic')
          and not exists (select 1 from jsonb_array_elements(zeus_granskare_kandidater()) k
                           where not zeus_modell_anropbar(k ->> 'leverantor', k ->> 'modell'));
    detalj := zeus_granskare_kandidater()::text; return next;

    -- Ett godkänt projekt med en godkänd plan; första ordern får 189:s ogiltiga val (openai som granskare).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 190', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/190')),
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
    update board_projects set created_at = '1990-01-01' where id = p;
    r := zeus_byggplan_foresla(p, jsonb_build_array(jsonb_build_object('nr', 1, 'titel', 'Skelett',
           'mal', 'Minsta sida med CI och förhandsvisning.', 'klart_nar', jsonb_build_array('CI grön'),
           'sokvagar', jsonb_build_array('site/*'), 'uppskattad_sek', 5, 'klass', 'koda-liten')),
           'Selftest 190: skelett först.');
    pl := (r ->> 'plan_id')::uuid;
    r := zeus_byggplan_godkann_intern(pl, (select sha256 from zeus_byggplaner where id = pl));
    o := (r ->> 'forsta_order')::uuid;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'openai', granskare_modell = 'gpt-6.1-sol' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4. Urvalet tar inte en order vars granskare inte går att anropa.
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
    test := 'molnet väljer aldrig en order med en modell som växeln inte kan anropa';
    ok := zeus_moln_nasta_bygge() is distinct from o; detalj := null; return next;

    -- 5. Omvalet ger ordern en anropbar granskare från en annan leverantör.
    perform zeus_byggorder_omval();
    test := 'omvalet ger ordern en anropbar granskare från en annan leverantör';
    ok := (select granskare_leverantor <> bygg_leverantor and zeus_modell_anropbar(granskare_leverantor, granskare_modell)
                  and zeus_modell_anropbar(bygg_leverantor, bygg_modell) and valmotivering like 'Zeus automatiska val (190):%'
             from zeus_byggorder where id = o);
    detalj := (select bygg_leverantor || '/' || bygg_modell || ' + ' || granskare_leverantor || '/' || granskare_modell
                 from zeus_byggorder where id = o); return next;

    -- 6. Valet nekar en granskare som inte går att anropa.
    nekad := null;
    begin
      perform set_config('zeus.modellval_auto', '1', true);
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'anthropic', 'claude-sonnet-5-5', 'openai', 'gpt-6.1-sol',
                                         'Selftest 190: ogiltig granskare.');
    exception when others then
      nekad := sqlerrm;
    end;
    perform set_config('zeus.modellval_auto', '', true);
    test := 'valet nekar en granskare som växeln inte kan anropa';
    ok := nekad like '%kan inte anropas av växeln%'; detalj := nekad; return next;

    -- 7. Utan annan leverantörs nyckel väntar ordern med en händelse.
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = ws and kind = 'moonshot';
    perform set_config('zeus.secret_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set granskare_leverantor = 'openai', granskare_modell = 'gpt-6.1-sol' where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_omval();
    test := 'utan anropbar granskare väntar ordern med en händelse som säger varför';
    ok := (select granskare_leverantor = 'openai' from zeus_byggorder where id = o)
          and exists (select 1 from agent_events where event_type = 'byggorder_modellval_saknas'
                        and data ->> 'order' = o::text and data ->> 'orsak' like '%ingen granskare%');
    detalj := null; return next;

    -- 8. Rättigheter.
    test := 'rättigheter: interna funktioner nås inte av API-rollerna';
    ok := not has_function_privilege('authenticated', 'zeus_modell_anropbar(text,text)', 'execute')
          and not has_function_privilege('service_role', 'zeus_byggorder_omval()', 'execute')
          and not has_function_privilege('anon', 'zeus_granskare_kandidater()', 'execute');
    detalj := null; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.modellval_auto', '', true);
    perform set_config('zeus.secret_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_modellval_anropbar() from public, anon, authenticated, service_role;
