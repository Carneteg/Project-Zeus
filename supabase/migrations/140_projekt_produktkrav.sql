-- 140: ägarens produktkrav per projekt i byggunderlaget (Tobias 2026-10-20, #86).
--
-- Kraven i ett GitHub-ärende når inte bygget. Här sparar ägaren dem per projekt,
-- och byggaren, granskaren och systemkartan får dem via sina befintliga underlag.
--
--   zeus_projekt_produktkrav            Bara nya rader, en version per ändring och projekt.
--                                       bestallda = beställda krav (ska byggas),
--                                       acceptans = ägarens acceptans för kraven,
--                                       forslag   = obeställda kompletteringar (byggs inte
--                                       utan ett nytt beslut från ägaren).
--   zeus_projekt_satt_produktkrav(...)  Bara ägaren. Ett anrop gäller exakt ett projekt;
--                                       projekt slås aldrig ihop. Samma innehåll igen ger
--                                       ingen ny version.
--   zeus_projekt_produktkrav_underlag   Senaste versionen, i zeus_projekt_lage (byggare och
--                                       granskare) och zeus_systemkarta_underlag.
--
-- Mandatets låsta acceptanskriterier och designreferens (118) ändras aldrig här och
-- förblir granskningens bindande grind. granskning.py ändras inte.
-- Bara nya objekt och create or replace av två läsfunktioner; ingen data tas bort
-- eller skrivs över. Ingen seedning: ägaren sparar kraven efter installation.

create or replace function zeus_produktkrav_lista_giltig(p jsonb, p_min int)
returns boolean language sql immutable set search_path = public as $$
  select p is not null and jsonb_typeof(p) = 'array'
     and jsonb_array_length(p) between p_min and 30
     and not exists (select 1 from jsonb_array_elements(p) e
                     where jsonb_typeof(e) <> 'string' or length(btrim(e #>> '{}')) not between 10 and 1000
                        or e #>> '{}' <> btrim(e #>> '{}'))
     and (select count(distinct lower(e #>> '{}')) from jsonb_array_elements(p) e) = jsonb_array_length(p);
$$;

create table zeus_projekt_produktkrav (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  version int not null check (version >= 1),
  bestallda jsonb not null check (zeus_produktkrav_lista_giltig(bestallda, 1)),
  acceptans jsonb not null check (zeus_produktkrav_lista_giltig(acceptans, 0)),
  forslag jsonb not null check (zeus_produktkrav_lista_giltig(forslag, 0)),
  kalla text not null check (kalla ~ '^(agaren|github:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[1-9][0-9]{0,6})$'),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  unique (project_id, version),
  check (octet_length(bestallda::text) + octet_length(acceptans::text) + octet_length(forslag::text) <= 60000)
);
comment on table zeus_projekt_produktkrav is
  'Ägarens produktkrav per projekt (140): beställda krav, acceptans och obeställda förslag. Bara nya rader via zeus_projekt_satt_produktkrav; den senaste versionen gäller. Ändrar aldrig mandatets låsta kriterier.';

create or replace function zeus_projekt_produktkrav_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: produktkrav ändras eller tas aldrig bort; spara en ny version';
  end if;
  if coalesce(current_setting('zeus.produktkrav_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: produktkrav sparas bara med zeus_projekt_satt_produktkrav';
  end if;
  return new;
end $$;
create trigger zeus_projekt_produktkrav_guard before insert or update or delete on zeus_projekt_produktkrav
  for each row execute function zeus_projekt_produktkrav_guard();
create trigger zeus_projekt_produktkrav_trunc before truncate on zeus_projekt_produktkrav
  for each statement execute function zeus_projekt_produktkrav_guard();

alter table zeus_projekt_produktkrav enable row level security;
create policy zeus_projekt_produktkrav_agare on zeus_projekt_produktkrav for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_produktkrav from public, anon, authenticated, service_role;
grant select on zeus_projekt_produktkrav to authenticated;

create or replace function zeus_projekt_satt_produktkrav(p_projekt uuid, p_bestallda jsonb, p_acceptans jsonb,
                                                         p_forslag jsonb, p_kalla text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_acceptans jsonb := coalesce(p_acceptans, '[]'::jsonb);
  v_forslag jsonb := coalesce(p_forslag, '[]'::jsonb);
  v_sha text;
  v_senaste zeus_projekt_produktkrav;
  v_version int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren sparar ett projekts produktkrav';
  end if;
  if p_projekt is null or not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet har inget godkänt mandat';
  end if;
  if not zeus_produktkrav_lista_giltig(p_bestallda, 1) or not zeus_produktkrav_lista_giltig(v_acceptans, 0)
     or not zeus_produktkrav_lista_giltig(v_forslag, 0) then
    raise exception 'zeus_spärr: ange 1-30 beställda krav och högst 30 acceptanspunkter och förslag, 10-1000 tecken vardera, utan dubbletter eller kantblanksteg';
  end if;
  if p_kalla is null or p_kalla !~ '^(agaren|github:[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[1-9][0-9]{0,6})$' then
    raise exception 'zeus_spärr: källan ska vara agaren eller github:ägare/repo#nummer';
  end if;
  if octet_length(p_bestallda::text) + octet_length(v_acceptans::text) + octet_length(v_forslag::text) > 60000 then
    raise exception 'zeus_spärr: produktkraven är för långa';
  end if;
  v_sha := encode(sha256(convert_to(jsonb_build_object('bestallda', p_bestallda, 'acceptans', v_acceptans,
                                                       'forslag', v_forslag)::text, 'UTF8')), 'hex');
  -- En version åt gången per projekt, även vid samtidiga anrop.
  perform 1 from board_projects where id = p_projekt for update;
  select * into v_senaste from zeus_projekt_produktkrav where project_id = p_projekt order by version desc limit 1;
  if v_senaste.id is not null and v_senaste.sha256 = v_sha and v_senaste.kalla = p_kalla then
    return jsonb_build_object('project_id', p_projekt, 'version', v_senaste.version, 'ny', false, 'sha256', v_sha);
  end if;
  v_version := coalesce(v_senaste.version, 0) + 1;
  perform set_config('zeus.produktkrav_fn', '1', true);
  insert into zeus_projekt_produktkrav (project_id, version, bestallda, acceptans, forslag, kalla, sha256)
  values (p_projekt, v_version, p_bestallda, v_acceptans, v_forslag, p_kalla, v_sha);
  perform set_config('zeus.produktkrav_fn', '', true);
  insert into agent_events (event_type, data)
  values ('projekt_produktkrav_satt', jsonb_build_object('project_id', p_projekt, 'version', v_version, 'kalla', p_kalla,
          'bestallda', jsonb_array_length(p_bestallda), 'acceptans', jsonb_array_length(v_acceptans),
          'forslag', jsonb_array_length(v_forslag), 'sha256', v_sha));
  return jsonb_build_object('project_id', p_projekt, 'version', v_version, 'ny', true, 'sha256', v_sha);
end $$;

-- Underlaget för byggare, granskare och systemkarta: senaste versionen eller null.
create or replace function zeus_projekt_produktkrav_underlag(p_projekt uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'version', k.version, 'kalla', k.kalla, 'satt', k.created_at, 'sha256', k.sha256,
    'bestallda', k.bestallda, 'acceptans', k.acceptans, 'forslag_ej_beslutade', k.forslag,
    'regel', 'Beställda krav och acceptans är ägarens byggkrav och ska uppfyllas eller redovisas som hinder. '
             || 'Förslag är inte beslutade och byggs inte utan nytt beslut från ägaren. Mandatets låsta '
             || 'acceptanskriterier gäller oförändrat och är granskningens bindande grind.')
  from zeus_projekt_produktkrav k where k.project_id = p_projekt order by k.version desc limit 1;
$$;

revoke all on function zeus_produktkrav_lista_giltig(jsonb, int) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_produktkrav_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_satt_produktkrav(uuid, jsonb, jsonb, jsonb, text) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_satt_produktkrav(uuid, jsonb, jsonb, jsonb, text) to authenticated;
revoke all on function zeus_projekt_produktkrav_underlag(uuid) from public, anon, authenticated, service_role;

-- Samma underlag som 133 och 127, med produktkraven tillagda. Rättigheterna består.
create or replace function zeus_projekt_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  return (
    select jsonb_build_object(
      'projekt_id', p.id, 'namn', p.name, 'slug', b.slug, 'typ', t.projekt_typ, 'status', b.status,
      'url', b.url, 'domän', nullif(zeus_installning('projekt.doman') #>> '{}', ''),
      'mandat', to_jsonb(m.mandat), 'budget_bygge_sek', zeus_projekt_bygg_budget(p.id),
      'agarens_scope', (select jsonb_build_object('utanfor_scope', to_jsonb(sc.utanfor_scope), 'instruktion', sc.instruktion,
                                                  'satt', sc.created_at)
                        from zeus_projekt_scope sc where sc.project_id = p.id order by sc.id desc limit 1),
      'forbrukat_sek', round(zeus_projekt_forbrukat(p.id), 2), 'uppdragets_budget_sek', t.budget_sek,
      'ide', i.kort, 'board_utlatande', left(bd.utlatande, 4000), 'sammanfattning', b.sammanfattning,
      -- 118: ägarens låsta kriterier och designreferens; bygget ska uppfylla dem och granskaren pröva dem.
      'acceptanskriterier', m.acceptanskriterier, 'designreferens', m.designreferens,
      -- 140: ägarens beställda produktkrav (bindande byggkrav) skilda från obeställda förslag.
      'produktkrav', zeus_projekt_produktkrav_underlag(p.id),
      'senaste_granskning', (select jsonb_build_object('utlatande', g.utlatande, 'godkand', g.godkand,
                                                       'blockerande', g.blockerande, 'sammanfattning', g.sammanfattning,
                                                       'datum', g.created_at)
                             from zeus_granskningar g join agent_tasks x on x.id = g.task_id
                             where x.projekt_id = p.id order by g.created_at desc limit 1),
      'komponenter_tillats', zeus_projekt_komponenter_tillats(p.id),
      'komponentkandidater', coalesce((select jsonb_agg(jsonb_build_object('kandidat_id', c.id, 'repo', c.repo, 'status', c.status,
                                                                           'blockerare', c.blockerare, 'datum', c.created_at)
                                                        order by c.created_at desc)
                                       from (select * from zeus_komponentkandidater where project_id = p.id
                                             order by created_at desc limit 20) c), '[]'::jsonb),
      'tidigare', coalesce((select jsonb_agg(jsonb_build_object('typ', x.projekt_typ, 'status', x.status,
                                                                'resultat', left(x.result, 500), 'datum', x.created_at)
                                             order by x.created_at desc)
                            from (select * from agent_tasks where projekt_id = p.id and id <> t.id
                                  order by created_at desc limit 10) x), '[]'::jsonb))
    from board_projects p
    join zeus_projektbyggen b on b.project_id = p.id
    join zeus_projektmandat m on m.project_id = p.id
    join zeus_ideer i on i.id = m.ide_id
    join zeus_ide_bedomningar bd on bd.id = m.ide_bedomning_id
    where p.id = t.projekt_id);
end $$;

create or replace function zeus_systemkarta_underlag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_projekt uuid := zeus_systemkarta_projekt(p_task);
  v_ide uuid := zeus_systemkarta_ide(p_task);
begin
  if (v_projekt is null and v_ide is null) or not exists (select 1 from agent_tasks t where t.id = p_task
                                                          and t.status in ('claimed', 'running')) then
    raise exception 'zeus_spärr: uppdraget ritar ingen systemkarta just nu';
  end if;
  if v_ide is not null then
    return (select jsonb_build_object(
              'ide_id', i.id, 'project_id', null, 'ide', i.titel, 'kort', i.kort,
              'beslut', 'Idén väntar på ägarens beslut. Inget mandat eller budget är satt.',
              'inventering', zeus_systeminventering(null))
            from zeus_ideer i where i.id = v_ide);
  end if;
  return (select jsonb_build_object(
            'project_id', p.id, 'projekt', p.name,
            'kort', i.kort, 'mandat', to_jsonb(m.mandat), 'acceptanskriterier', m.acceptanskriterier,
            'designreferens', m.designreferens,
            'produktkrav', zeus_projekt_produktkrav_underlag(p.id),
            'budget_sek', m.budget_bygge_sek + m.budget_verktyg_sek + m.budget_annonser_sek
                          + coalesce(m.budget_utskick_sek, 0),
            'inventering', zeus_systeminventering(p.id))
          from board_projects p
          join zeus_projektmandat m on m.project_id = p.id
          join zeus_ideer i on i.id = m.ide_id
          where p.id = v_projekt);
end $$;

-- Kör: select * from zeus_selftest_projekt_produktkrav();  Allt rullas tillbaka.
create or replace function zeus_selftest_projekt_produktkrav()
returns table (test text, ok boolean, detalj text)
-- Inte security definer: testet byter roll för att pröva RLS som en vanlig användare.
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Lokala nyheter saknas i poddform.', 'malgrupp', 'Ortsbor och lokala annonsörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Få lokala poddar', 'intaktsmodell', 'Annonser', 'kostnad', 'Låg', 'risker', 'Få annonsörer',
    'stoppvillkor', 'Ingen annonsör efter 300 kr');
  kriterier jsonb := '["Avsnittet publiceras med verifierat kvitto", "Kund A kan aldrig läsa kund B:s material", "Granskaren kan återremittera inskickat material"]';
  bestallda jsonb := '["Separat kundportal med inloggning och filuppladdning", "Verifierad distribution till Spotify via RSS med mottagningskvitto"]';
  acceptans jsonb := '["Kund A kan inte läsa kund B:s material", "Publicering har kvitto eller tydligt hinder"]';
  forslag jsonb := '["Deadlinevarningar och stopp för inaktuella evenemang"]';
  svar jsonb; ide uuid; rad uuid; v_sha text; pa uuid; pb uuid; ta uuid; tb uuid; tk uuid; n int;
  krit_fore jsonb; ref_fore text; l jsonb;
  m text[] := array_fill(null::text, array[7]);
begin
  begin
    -- Två separata projekt med låsta kriterier.
    for n in 1..2 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_skapa('Lokal nyhetspodd 140 ' || n, kort, null);
      ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
      select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_godkann_kriterier(ide, v_sha, 0.5, 0, 0, 0, array['publicera'], kriterier, 'https://example.com/design', null);
      if n = 1 then pa := (svar ->> 'project_id')::uuid; else pb := (svar ->> 'project_id')::uuid; end if;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    select acceptanskriterier, designreferens into krit_fore, ref_fore from zeus_projektmandat where project_id = pa;
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[TEXTLÄGE] [PROJEKT] selftest 140 A', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, pa, 'bygg', 'running')
    returning id into ta;
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[TEXTLÄGE] [PROJEKT] selftest 140 B', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1, pb, 'bygg', 'running')
    returning id into tb;
    perform set_config('zeus.projekt_fn', '', true);

    -- 1. Bara ägaren sparar, och bara via funktionen.
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_projekt_satt_produktkrav(pa, bestallda, acceptans, forslag, 'github:Carneteg/Project-Zeus#86');
      m[1] := 'en annan användare sparade produktkrav';
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: bara ägaren sparar ett projekts produktkrav' then raise; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_projekt_produktkrav (project_id, version, bestallda, acceptans, forslag, kalla, sha256)
      values (pa, 1, bestallda, acceptans, forslag, 'agaren', repeat('a', 64));
      m[1] := coalesce(m[1], 'en direkt insert gick förbi funktionen');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: produktkrav sparas bara med zeus_projekt_satt_produktkrav' then raise; end if;
    end;

    -- 2. Versioner: samma innehåll ger ingen ny version, ändrat innehåll ger en ny.
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_projekt_satt_produktkrav(pa, bestallda, acceptans, forslag, 'github:Carneteg/Project-Zeus#86');
    if (svar ->> 'version')::int <> 1 or (svar ->> 'ny')::boolean is not true then m[2] := 'första versionen blev fel: ' || svar::text; end if;
    svar := zeus_projekt_satt_produktkrav(pa, bestallda, acceptans, forslag, 'github:Carneteg/Project-Zeus#86');
    if (svar ->> 'version')::int <> 1 or (svar ->> 'ny')::boolean is not false then m[2] := coalesce(m[2], 'samma krav gav en ny version'); end if;
    svar := zeus_projekt_satt_produktkrav(pa, bestallda || '["Körschema med ordning och tid per nyhetsdel"]'::jsonb, acceptans, forslag,
                                          'github:Carneteg/Project-Zeus#86');
    if (svar ->> 'version')::int <> 2 or (svar ->> 'ny')::boolean is not true then m[2] := coalesce(m[2], 'ändrade krav gav ingen ny version'); end if;
    begin
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.produktkrav_fn', '1', true);
      update zeus_projekt_produktkrav set kalla = 'agaren' where project_id = pa;
      m[2] := coalesce(m[2], 'en sparad version kunde ändras');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: produktkrav ändras eller tas aldrig bort; spara en ny version' then raise; end if;
    end;
    perform set_config('zeus.produktkrav_fn', '', true);

    -- 3. Ogiltiga krav nekas med exakt orsak.
    perform set_config('request.jwt.claims', owner_claims, true);
    for n in 1..6 loop
      begin
        case n
          when 1 then perform zeus_projekt_satt_produktkrav(pa, '[]', null, null, 'agaren');
          when 2 then perform zeus_projekt_satt_produktkrav(pa, '["Kundportal med inloggning", "kundportal med inloggning"]', null, null, 'agaren');
          when 3 then perform zeus_projekt_satt_produktkrav(pa, '["kort"]', null, null, 'agaren');
          when 4 then perform zeus_projekt_satt_produktkrav(pa, '" Kundportal med inloggning"', null, null, 'agaren');
          when 5 then perform zeus_projekt_satt_produktkrav(pa, bestallda, '[" Kund A kan inte läsa B"]', null, 'agaren');
          else perform zeus_projekt_satt_produktkrav(pa, bestallda, null, '[1]', 'agaren');
        end case;
        m[3] := coalesce(m[3], 'ogiltigt fall ' || n || ' sparades');
      exception when others then
        if sqlerrm not like 'zeus_spärr: ange 1-30 beställda krav%' then raise; end if;
      end;
    end loop;
    begin
      perform zeus_projekt_satt_produktkrav(pa, bestallda, null, null, 'https://example.com');
      m[3] := coalesce(m[3], 'en ogiltig källa sparades');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: källan ska vara agaren eller github:ägare/repo#nummer' then raise; end if;
    end;
    begin
      perform zeus_projekt_satt_produktkrav(gen_random_uuid(), bestallda, null, null, 'agaren');
      m[3] := coalesce(m[3], 'krav sparades för ett projekt utan mandat');
    exception when others then
      if sqlerrm is distinct from 'zeus_spärr: projektet har inget godkänt mandat' then raise; end if;
    end;

    -- 4. Projekten hålls isär i byggarens underlag.
    perform set_config('request.jwt.claims', '', true);
    l := zeus_projekt_lage(ta);
    if (l -> 'produktkrav' ->> 'version')::int is distinct from 2
       or jsonb_array_length(l -> 'produktkrav' -> 'bestallda') <> 3 then
      m[4] := 'projekt A:s underlag saknar senaste kraven';
    end if;
    if zeus_projekt_lage(tb) -> 'produktkrav' <> 'null'::jsonb then
      m[4] := coalesce(m[4], 'projekt B fick projekt A:s krav');
    end if;
    if (select count(*) from zeus_projekt_produktkrav where project_id = pb) <> 0 then
      m[4] := coalesce(m[4], 'projekt B fick rader');
    end if;

    -- 5. Förslag är märkta som obeslutade och skilda från beställda krav.
    if l -> 'produktkrav' -> 'forslag_ej_beslutade' is distinct from forslag
       or l -> 'produktkrav' -> 'bestallda' @> forslag
       or l -> 'produktkrav' -> 'acceptans' is distinct from acceptans
       or l -> 'produktkrav' ->> 'regel' not like '%Förslag är inte beslutade%' then
      m[5] := 'förslag och beställda krav blandas: ' || coalesce((l -> 'produktkrav')::text, 'null');
    end if;

    -- 6. Mandatets låsta kriterier och designreferens är oförändrade och följer med som förut.
    if (select acceptanskriterier from zeus_projektmandat where project_id = pa) is distinct from krit_fore
       or (select designreferens from zeus_projektmandat where project_id = pa) is distinct from ref_fore
       or l -> 'acceptanskriterier' is distinct from krit_fore or l ->> 'designreferens' is distinct from ref_fore
       or krit_fore is distinct from kriterier then
      m[6] := 'mandatets låsta kriterier ändrades eller saknas i underlaget';
    end if;
    -- Systemkartan får samma krav.
    select id into tk from agent_tasks where source = 'systemkarta' and goal like '%[SYSTEMKARTA] ' || pa || '%'
      order by created_at desc limit 1;
    if tk is null then
      m[6] := coalesce(m[6], 'inget kartuppdrag köades för projektet');
    else
      update agent_tasks set status = 'running' where id = tk;
      if (zeus_systemkarta_underlag(tk) -> 'produktkrav' ->> 'version')::int is distinct from 2
         or zeus_systemkarta_underlag(tk) -> 'acceptanskriterier' is distinct from krit_fore then
        m[6] := coalesce(m[6], 'systemkartans underlag saknar produktkraven eller kriterierna');
      end if;
    end if;

    -- 7. Rättigheter: ingen direkt skrivning, ingen läsning för andra.
    if has_table_privilege('authenticated', 'zeus_projekt_produktkrav', 'insert')
       or has_table_privilege('authenticated', 'zeus_projekt_produktkrav', 'update')
       or has_table_privilege('service_role', 'zeus_projekt_produktkrav', 'insert')
       or has_table_privilege('anon', 'zeus_projekt_produktkrav', 'select')
       or has_function_privilege('anon', 'zeus_projekt_satt_produktkrav(uuid, jsonb, jsonb, jsonb, text)', 'execute')
       or has_function_privilege('service_role', 'zeus_projekt_satt_produktkrav(uuid, jsonb, jsonb, jsonb, text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_produktkrav_underlag(uuid)', 'execute') then
      m[7] := 'rättigheterna är för vida';
    end if;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    if exists (select 1 from zeus_projekt_produktkrav) then m[7] := coalesce(m[7], 'en annan användare läste produktkraven'); end if;
    reset role;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    if (select count(*) from zeus_projekt_produktkrav where project_id = pa) <> 2 then m[7] := coalesce(m[7], 'ägaren ser inte sina versioner'); end if;
    reset role;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for n in 1..7 loop m[n] := coalesce(m[n], sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  for n in 1..7 loop
    test := (array['bara ägaren och bara via funktionen', 'versioner utan dubbletter, aldrig ändrade',
                   'ogiltiga krav nekas', 'projekten hålls isär', 'förslag skilda från beställda krav',
                   'låsta kriterier oförändrade, kartan får kraven', 'rättigheter'])[n];
    ok := m[n] is null; detalj := coalesce(m[n], 'ok'); return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_produktkrav() from public, anon, authenticated, service_role;
