-- 201: Budget per modell (Tobias 2026-11-02: "zeus måste veta budgeten per ai modell", "ja 201 och jag menar
-- både det du skrev och det du undrade om budget per modell med").
--
-- 1. Prognos per modell. Innan Zeus väljer byggare räknar den ut vad ordern väntas kosta med varje modell:
--    tokenåtgång per körning ur växelns logg (de senaste byggkörningarna i samma klass, minst 3, annars ett
--    försiktigt standardvärde) gånger modellens pris i dag. Byggaren mellanlagrar samtalet sedan #415, så 70 %
--    av indata räknas till cachepris. Prognosen har 25 % marginal.
-- 2. Tak per modell och månad. Ägaren kan sätta ett tak (kr per kalendermånad, Stockholmstid) för varje modell,
--    till exempel Fable 5.1. Förbrukningen räknas ur växelns logg (alla uppdrag, inte bara byggen).
-- 3. Modellvalet (zeus_byggorder_valj_auto, 199/200) tar bara modeller vars prognos ryms i orderns
--    återstående budget och i modellens månadstak. Ryms ingen startar Zeus inte bygget: ägaren får en fråga i
--    beslutskön med prognosen per modell (fragat_av 'modellbudget'), en gång per order och dag.
-- 4. Vyn zeus_modell_budget_status visar per modell: pris, prognos för en liten och en stor del, tak,
--    förbrukat och kvar i månaden. Kommandobryggan visar den under Växeln och leverantörer.
-- Inga befintliga data ändras. Inga tak sätts av migrationen.

-- ================================================================ 1. tak per modell

create table if not exists zeus_modell_budget (
  provider text not null,
  model text not null,
  tak_sek_manad numeric check (tak_sek_manad is null or tak_sek_manad between 1 and 1000000),
  uppdaterad_at timestamptz not null default now(),
  primary key (provider, model)
);
alter table zeus_modell_budget enable row level security;
drop policy if exists zeus_modell_budget_agaren_laser on zeus_modell_budget;
create policy zeus_modell_budget_agaren_laser on zeus_modell_budget for select to authenticated using (public.is_admin());
revoke all on zeus_modell_budget from public, anon, authenticated;
grant select on zeus_modell_budget to authenticated;

-- Ägaren sätter eller tar bort (null) en modells månadstak. Ändringen loggas i agent_events.
create or replace function zeus_modell_budget_satt(p_provider text, p_model text, p_tak_sek_manad numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren sätter en modells budget';
  end if;
  if not exists (select 1 from zeus_model_prices_idag p where p.provider = p_provider and p.model = p_model) then
    raise exception 'zeus_spärr: modellen %/% har inget pris i växeln', p_provider, p_model;
  end if;
  if p_tak_sek_manad is not null and p_tak_sek_manad not between 1 and 1000000 then
    raise exception 'zeus_spärr: taket ska vara 1–1 000 000 kr i månaden, eller tomt för inget tak';
  end if;
  insert into zeus_modell_budget (provider, model, tak_sek_manad) values (p_provider, p_model, p_tak_sek_manad)
  on conflict (provider, model) do update set tak_sek_manad = excluded.tak_sek_manad, uppdaterad_at = now();
  insert into agent_events (event_type, data) values ('modell_budget_satt',
    jsonb_build_object('leverantor', p_provider, 'modell', p_model, 'tak_sek_manad', p_tak_sek_manad));
  return jsonb_build_object('leverantor', p_provider, 'modell', p_model, 'tak_sek_manad', p_tak_sek_manad);
end $$;

-- ================================================================ 2. prognos

-- Förbrukat denna kalendermånad (Stockholm) för en modell, alla uppdrag.
create or replace function zeus_modell_forbrukat_manad(p_provider text, p_model text)
returns numeric language sql stable set search_path = public as $$
  select coalesce(round(sum(l.kostnad_sek)::numeric, 2), 0)
    from zeus_vaxel_log l
   where l.provider = p_provider and l.model = p_model
     and l.created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')
$$;

-- Tokenåtgång per byggkörning i en klass: medel över de senaste 20 körningarna (en körning = uppdrag och
-- molnkörning, ur idempotensnyckeln), minst 3, annars standardvärden.
create or replace function zeus_bygg_tokenunderlag(p_klass text)
returns jsonb language sql stable set search_path = public as $$
  with korning as (
    select l.task_id, split_part(coalesce(l.idempotency_key, ''), ':', 4) as kor,
           sum(coalesce(l.tokens_in, 0)) as tin, sum(coalesce(l.tokens_out, 0)) as tout, max(l.created_at) as senast
      from zeus_vaxel_log l
     where l.klass = p_klass and l.status = 'klar' and l.prompt_version like 'zeus_projektbygge%'
     group by 1, 2
     order by senast desc
     limit 20
  ), s as (select count(*) as n, avg(tin) as tin, avg(tout) as tout from korning)
  select case when s.n >= 3
              then jsonb_build_object('tokens_in', round(s.tin), 'tokens_out', round(s.tout), 'korningar', s.n, 'kalla', 'logg')
              else jsonb_build_object('tokens_in', case when p_klass = 'koda-stor' then 800000 else 300000 end,
                                      'tokens_out', case when p_klass = 'koda-stor' then 60000 else 25000 end,
                                      'korningar', s.n, 'kalla', 'standardvärde')
         end
    from s
$$;

-- Prognos i kr för en körning med modellen i klassen: 70 % av indata till cachepris, 25 % marginal.
create or replace function zeus_modell_prognos_sek(p_provider text, p_model text, p_klass text)
returns numeric language sql stable set search_path = public as $$
  select round(((u.tin * (0.3 * p.sek_per_mtok_in + 0.7 * coalesce(p.sek_per_mtok_cache_las, p.sek_per_mtok_in * 0.1))
                 + u.tout * p.sek_per_mtok_out) / 1000000.0 * 1.25)::numeric, 2)
    from zeus_model_prices_idag p,
         lateral (select (zeus_bygg_tokenunderlag(p_klass) ->> 'tokens_in')::numeric as tin,
                         (zeus_bygg_tokenunderlag(p_klass) ->> 'tokens_out')::numeric as tout) u
   where p.provider = p_provider and p.model = p_model
     and p.sek_per_mtok_in is not null and p.sek_per_mtok_out is not null
$$;

-- Orderns återstående budget: orderns budget minus det som uppdraget redan kostat i växeln.
create or replace function zeus_byggorder_kvar_sek(p_order uuid)
returns numeric language sql stable set search_path = public as $$
  select greatest(0, o.budget_sek - coalesce((select sum(l.kostnad_sek) from zeus_vaxel_log l where l.task_id = o.task_id), 0))
    from zeus_byggorder o where o.id = p_order
$$;

-- Ryms modellen i orderns återstående budget och i sitt månadstak? Äldre självtester (190–200) bygger
-- ordrar på 5 kr; deras testhjälp slår av kontrollen inom provets transaktion (zeus.modellbudget_prov).
create or replace function zeus_modell_ryms(p_provider text, p_model text, p_klass text, p_kvar numeric)
returns boolean language sql stable set search_path = public as $$
  select coalesce(current_setting('zeus.modellbudget_prov', true), '') = '1'
     or (coalesce(zeus_modell_prognos_sek(p_provider, p_model, p_klass) <= p_kvar, false)
     and coalesce((select b.tak_sek_manad is null
                          or zeus_modell_forbrukat_manad(p_provider, p_model) + zeus_modell_prognos_sek(p_provider, p_model, p_klass)
                             <= b.tak_sek_manad
                     from zeus_modell_budget b where b.provider = p_provider and b.model = p_model), true))
$$;

-- 190:s testhjälp (modellnycklar i projektets arbetsyta) slår också av budgetkontrollen i provets
-- transaktion, så att äldre självtester med små ordrar prövar det de prövade förut.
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
  perform set_config('zeus.modellbudget_prov', '1', true);
end $$;
revoke all on function zeus_testhjalp_projekt_nycklar() from public, anon, authenticated, service_role;

-- Prognos för en order: alla modeller i dess klass, med om de ryms.
create or replace function zeus_byggorder_prognos(p_order uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_klass text := coalesce(zeus_byggorder_bedom_klass(p_order) ->> 'klass', 'koda-liten');
  v_kvar numeric := zeus_byggorder_kvar_sek(p_order);
begin
  return jsonb_build_object(
    'klass', v_klass, 'kvar_sek', v_kvar, 'underlag', zeus_bygg_tokenunderlag(v_klass),
    'modeller', coalesce((
      select jsonb_agg(jsonb_build_object(
               'leverantor', r.provider, 'modell', r.model,
               'prognos_sek', zeus_modell_prognos_sek(r.provider, r.model, v_klass),
               'tak_sek_manad', b.tak_sek_manad,
               'forbrukat_manad', zeus_modell_forbrukat_manad(r.provider, r.model),
               'ryms', zeus_modell_ryms(r.provider, r.model, v_klass, v_kvar))
             order by zeus_modell_prognos_sek(r.provider, r.model, v_klass))
        from (select distinct provider, model from zeus_routing where klass = v_klass) r
        left join zeus_modell_budget b on b.provider = r.provider and b.model = r.model
       where zeus_modell_anropbar(r.provider, r.model)), '[]'::jsonb));
end $$;

-- ================================================================ 3. modellvalet (ersätter 200:s version)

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
  v_maxpris numeric := nullif(current_setting('zeus.modellval_maxpris', true), '')::numeric;
  v_kvar numeric;
  v_prognos jsonb;
  r jsonb;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'planerad' then
    return null;
  end if;
  bed := zeus_byggorder_bedom_klass(o.id);
  v_klass := bed ->> 'klass';
  v_kvar := zeus_byggorder_kvar_sek(o.id);
  select count(*) into v_fel from zeus_byggorder_modellfel where order_id = o.id;
  -- Kandidaterna i klassen, utan modeller som redan misslyckats med ordern, efter budgetstopp inte dyrare
  -- (200), och bara de vars prognos ryms i orderns återstående budget och i modellens månadstak (201).
  -- Finns ingen kvar bland de små går Zeus upp till de stora.
  for i in 1..2 loop
    select coalesce(jsonb_agg(k order by n), '[]'::jsonb) into f
      from jsonb_array_elements(zeus_modell_forslag(v_klass) -> 'kandidater') with ordinality e(k, n)
     where not exists (select 1 from zeus_byggorder_modellfel m
                        where m.order_id = o.id and m.leverantor = k ->> 'leverantor' and m.modell = k ->> 'modell')
       and (v_maxpris is null or exists (select 1 from zeus_model_prices_idag p
                                          where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell'
                                            and p.sek_per_mtok_out <= v_maxpris))
       and zeus_modell_ryms(k ->> 'leverantor', k ->> 'modell', v_klass, v_kvar);
    exit when jsonb_array_length(f) > 0 or v_klass = 'koda-stor';
    v_klass := 'koda-stor';
    bed := jsonb_build_object('klass', v_klass, 'skal', (bed ->> 'skal') || '; ingen oprövad liten modell kvar som ryms');
  end loop;
  if jsonb_array_length(f) = 0 then
    v_prognos := zeus_byggorder_prognos(o.id);
    insert into agent_events (event_type, data) values ('byggorder_modellval_saknas',
      jsonb_build_object('order', o.id, 'prognos', v_prognos, 'orsak', case when v_fel > 0
        then 'ingen modell som inte redan misslyckats ryms i budgeten'
        else 'ingen modell ryms i orderns återstående budget (' || v_kvar || ' kr) eller i sitt månadstak' end));
    -- 201: fråga ägaren, en gång per order och dag.
    if not exists (select 1 from zeus_agarbeslut a where a.fragat_av = 'modellbudget' and a.status = 'vantar'
                     and a.forklaring like '%' || o.id || '%' and a.skapad_at > now() - interval '1 day') then
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
      values ('ovrigt',
              left('Budgeten räcker inte för Del ' || o.del_nr || ': ' || o.titel, 200),
              left('Order ' || o.id || '. Kvar av orderns budget: ' || v_kvar || ' kr av ' || o.budget_sek || ' kr.'
                   || chr(10) || 'Prognos per modell (' || (v_prognos ->> 'klass') || ', underlag: '
                   || (v_prognos -> 'underlag' ->> 'kalla') || '): '
                   || coalesce((select string_agg((m ->> 'leverantor') || '/' || (m ->> 'modell') || ' ≈ ' || (m ->> 'prognos_sek') || ' kr'
                                                  || case when m ->> 'tak_sek_manad' is not null
                                                          then ' (tak ' || (m ->> 'tak_sek_manad') || ' kr/mån, förbrukat ' || (m ->> 'forbrukat_manad') || ' kr)'
                                                          else '' end, '; ')
                                 from jsonb_array_elements(v_prognos -> 'modeller') m), 'ingen modell kan anropas'), 4000),
              'Claude höjer orderns budget så att den billigaste lämpliga modellen ryms och kör ordern igen.',
              'Ordern väntar; inget körs och inget kostar.',
              'modellbudget', o.project_id, 'hog',
              greatest(0, coalesce((select min((m ->> 'prognos_sek')::numeric) from jsonb_array_elements(v_prognos -> 'modeller') m), 0) - v_kvar));
    end if;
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
  v_skal := v_skal || '; prognos ' || zeus_modell_prognos_sek(b ->> 'leverantor', b ->> 'modell', v_klass)
            || ' kr av ' || v_kvar || ' kr kvar';
  if v_fel > 0 then
    v_skal := v_skal || '; ' || v_fel || ' försök med andra modeller har misslyckats och de väljs inte igen';
  end if;
  if v_maxpris is not null then
    v_skal := v_skal || '; efter budgetstoppet bara modeller som inte är dyrare (högst ' || v_maxpris || ' kr per miljon utdatatoken)';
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

-- ================================================================ 4. vyn

create or replace view zeus_modell_budget_status with (security_invoker = true) as
  select m.provider, m.model, p.sek_per_mtok_in, p.sek_per_mtok_out,
         zeus_modell_prognos_sek(m.provider, m.model, 'koda-liten') as prognos_liten_sek,
         zeus_modell_prognos_sek(m.provider, m.model, 'koda-stor') as prognos_stor_sek,
         b.tak_sek_manad,
         zeus_modell_forbrukat_manad(m.provider, m.model) as forbrukat_manad_sek,
         case when b.tak_sek_manad is null then null
              else greatest(0, b.tak_sek_manad - zeus_modell_forbrukat_manad(m.provider, m.model)) end as kvar_manad_sek
    from (select distinct provider, model from zeus_routing where klass in ('koda-liten', 'koda-stor')
          union select provider, model from zeus_modell_budget) m
    join zeus_model_prices_idag p on p.provider = m.provider and p.model = m.model
    left join zeus_modell_budget b on b.provider = m.provider and b.model = m.model
   where p.sek_per_mtok_in is not null and p.sek_per_mtok_out is not null;

revoke all on zeus_modell_budget_status from public, anon, authenticated;
grant select on zeus_modell_budget_status to authenticated;

revoke all on function zeus_modell_budget_satt(text, text, numeric) from public, anon;
grant execute on function zeus_modell_budget_satt(text, text, numeric) to authenticated;
revoke execute on function zeus_modell_budget_satt(text, text, numeric) from service_role;
revoke all on function zeus_modell_forbrukat_manad(text, text) from public, anon;
revoke all on function zeus_bygg_tokenunderlag(text) from public, anon;
revoke all on function zeus_modell_prognos_sek(text, text, text) from public, anon;
revoke all on function zeus_byggorder_kvar_sek(uuid) from public, anon, authenticated;
revoke all on function zeus_modell_ryms(text, text, text, numeric) from public, anon, authenticated;
revoke all on function zeus_byggorder_prognos(uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_valj_auto(uuid) from public, anon, authenticated;
grant execute on function zeus_modell_forbrukat_manad(text, text) to authenticated, service_role;
grant execute on function zeus_bygg_tokenunderlag(text) to authenticated, service_role;
grant execute on function zeus_modell_prognos_sek(text, text, text) to authenticated, service_role;
grant execute on function zeus_byggorder_kvar_sek(uuid) to service_role;
grant execute on function zeus_modell_ryms(text, text, text, numeric) to service_role;
grant execute on function zeus_byggorder_prognos(uuid) to service_role;

-- ================================================================ självtest

-- 190:s prov av modellvalets anropbarhet, oförändrat utom att budgetkontrollen (201) är av i provets transaktion.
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
  perform set_config('zeus.modellbudget_prov', '1', true);  -- 201: provet gäller modellval, inte budget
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


-- Kör: select * from zeus_selftest_modellbudget();  Allt rullas tillbaka.
create or replace function zeus_selftest_modellbudget()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  msg text;
  v text;
  ps numeric; po numeric; pf numeric;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('a', 'b', 'c', 'd', 'e'),
                       'sokvagar', jsonb_build_array('src/', 'tests/', 'docs/*.md', 'a.ts', 'b.ts', 'c.ts'), 'uppskattad_sek', 5));
begin
  -- 1. Prognosen följer priset: Fable > Opus > Sonnet för samma del; alla över noll.
  ps := zeus_modell_prognos_sek('anthropic', 'claude-sonnet-5-5', 'koda-stor');
  po := zeus_modell_prognos_sek('anthropic', 'claude-opus-5-5', 'koda-stor');
  pf := zeus_modell_prognos_sek('anthropic', 'claude-fable-5-1', 'koda-stor');
  test := 'prognos per modell: Fable > Opus > Sonnet > 0 (' || coalesce(pf::text, '?') || ' / ' || coalesce(po::text, '?')
          || ' / ' || coalesce(ps::text, '?') || ' kr för en stor del)';
  ok := ps > 0 and po > ps and pf > po; detalj := case when ok then 'ok' else 'prognosen följer inte priset' end; return next;

  msg := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.modellbudget_prov', '', true);  -- det här provet prövar budgetkontrollen
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellbudget självtest 201', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/201')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 201: en stor del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- 2. Orderns budget räcker bara till Sonnet: Opus och Fable väljs inte, motiveringen visar prognosen.
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = ps + 0.01 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_auto(o);
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if zeus_modell_prognos_sek(split_part(v, '/', 1), substr(v, length(split_part(v, '/', 1)) + 2), 'koda-stor') > ps + 0.01 then
      msg := 'en modell som inte ryms i budgeten valdes: ' || v;
    elsif v in ('anthropic/claude-opus-5-5', 'anthropic/claude-fable-5-1') then
      msg := 'Opus eller Fable valdes trots att bara Sonnet ryms: ' || v;
    elsif (select valmotivering from zeus_byggorder where id = o) not like '%prognos %kr kvar%' then
      msg := 'motiveringen visar inte prognosen';
    end if;
    test := 'orderns återstående budget: bara modeller vars prognos ryms väljs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Månadstak: ett tak på Sonnet som inte rymmer prognosen utesluter Sonnet; bara ägaren sätter tak.
    msg := null;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_modell_budget_satt('anthropic', 'claude-sonnet-5-5', 1);
      msg := 'någon annan än ägaren kunde sätta ett tak';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      perform zeus_modell_budget_satt('anthropic', 'claude-sonnet-5-5', 1);
      perform set_config('request.jwt.claims', '', true);
      if zeus_modell_ryms('anthropic', 'claude-sonnet-5-5', 'koda-stor', 1000000) then
        msg := 'Sonnet rymdes trots ett tak på 1 kr i månaden';
      elsif not zeus_modell_ryms('anthropic', 'claude-opus-5-5', 'koda-stor', 1000000) then
        msg := 'Opus rymdes inte trots inget tak och stor budget';
      elsif (select tak_sek_manad from zeus_modell_budget_status where provider = 'anthropic' and model = 'claude-sonnet-5-5') <> 1 then
        msg := 'vyn visar inte taket';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'månadstak per modell: ett tak som inte rymmer prognosen utesluter modellen; bara ägaren sätter tak';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ingen modell ryms: inget val, och ägaren får en fråga med prognosen (en gång).
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set budget_sek = 0.01, bygg_modell = null, bygg_leverantor = null where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    if zeus_byggorder_valj_auto(o) is not null then
      msg := 'en modell valdes trots att ingen ryms';
    elsif not exists (select 1 from zeus_agarbeslut where fragat_av = 'modellbudget' and status = 'vantar'
                        and forklaring like '%' || o || '%' and forklaring like '%Prognos per modell%') then
      msg := 'ägaren fick ingen fråga med prognosen';
    else
      perform zeus_byggorder_valj_auto(o);
      if (select count(*) from zeus_agarbeslut where fragat_av = 'modellbudget' and forklaring like '%' || o || '%') <> 1 then
        msg := 'frågan ställdes två gånger';
      end if;
    end if;
    test := 'ingen modell ryms: inget bygge, en fråga i beslutskön med prognosen per modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 5. Rättigheter.
  test := 'rättigheter: ägaren läser taken, ingen skriver direkt, anon kör inget';
  ok := (select relrowsecurity from pg_class where oid = 'zeus_modell_budget'::regclass)
    and has_table_privilege('authenticated', 'zeus_modell_budget', 'select')
    and not has_table_privilege('authenticated', 'zeus_modell_budget', 'insert')
    and not has_table_privilege('anon', 'zeus_modell_budget', 'select')
    and not has_table_privilege('anon', 'zeus_modell_budget_status', 'select')
    and not has_function_privilege('anon', 'zeus_modell_budget_satt(text,text,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_prognos(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
    and not exists (select 1 from zeus_modell_budget where provider = 'anthropic' and model = 'claude-sonnet-5-5' and tak_sek_manad = 1);
  detalj := case when ok then 'ok' else 'en rättighet är fel eller provet rullades inte tillbaka' end; return next;
end $$;

revoke all on function zeus_selftest_modellbudget() from public, anon, authenticated;
grant execute on function zeus_selftest_modellbudget() to service_role;
