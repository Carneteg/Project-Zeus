-- 123: systemkarta efter godkännandet (Tobias 2026-10-19: "när ett förslag är
-- godkänt skall Zeus beräkna vilka system och lösningar som krävs genom att rita en
-- systemkarta samt vilka lösningar som redan finns på plats och vad som saknas").
--
-- Beslut av Tobias: kartan är information och stoppar inte bygget; Zeus jämför mot
-- sina egna delar, godkända komponenter och tidigare projekt.
--
--   zeus_systeminventering(projekt)  Vad Zeus redan har, bara metadata: plattformen,
--                                    moduler, leverantörer och om en nyckel finns
--                                    (aldrig värden eller siffror ur nyckeln), Stripe-
--                                    konton, rådets skills, prövade komponenter och
--                                    tidigare projekt.
--   zeus_systemkarta_koa(projekt)    Köar ett textuppdrag [SYSTEMKARTA]. Körs av en
--                                    trigger när ett mandat sparas, och av ägarens
--                                    knapp Rita om kartan.
--   zeus_systemkarta_underlag(task)  Workern hämtar idékortet, mandatet och inventeringen.
--   zeus_systemkarta_spara(task, k)  Agenten sparar kartan; databasen prövar formen.
--   zeus_systemkarta_status          Vyn för Kommandobryggan: senaste kartan per projekt.
--
-- Bara nya objekt; ingen data tas bort eller skrivs över.

create table zeus_systemkartor (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  task_id uuid not null references agent_tasks (id),
  version int not null check (version >= 1),
  karta jsonb not null check (jsonb_typeof(karta) = 'object' and length(karta::text) <= 60000),
  created_at timestamptz not null default now(),
  unique (project_id, version),
  unique (task_id)
);
comment on table zeus_systemkartor is
  'Systemkarta per projekt (123): komponenter med lager och status (finns, delvis, saknas), kopplingar och vad som saknas. Skapas av agenten via zeus_systemkarta_spara; ändras eller tas aldrig bort. En ny version ersätter i vyn.';
alter table zeus_systemkartor enable row level security;
create policy zeus_systemkartor_agare on zeus_systemkartor for select to authenticated using (public.is_admin());
revoke all on zeus_systemkartor from anon;
revoke insert, update, delete on zeus_systemkartor from authenticated, service_role;

create or replace function zeus_systemkarta_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: en systemkarta ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.systemkarta_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: en systemkarta sparas bara av zeus_systemkarta_spara';
  end if;
  return new;
end $$;
create trigger zeus_systemkarta_guard before insert or update or delete on zeus_systemkartor
  for each row execute function zeus_systemkarta_guard();

-- Märkningen [SYSTEMKARTA] används bara av uppdrag som databasen skapar.
create or replace function zeus_uppdrag_systemkarta_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.goal !~ '\[SYSTEMKARTA\]' then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if old.goal !~ '\[SYSTEMKARTA\]' then
      raise exception 'zeus_spärr: märkningen [SYSTEMKARTA] används bara av kartuppdrag';
    end if;
    return new;
  end if;
  if coalesce(current_setting('zeus.systemkarta_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: märkningen [SYSTEMKARTA] används bara av kartuppdrag';
  end if;
  return new;
end $$;
create trigger zeus_uppdrag_systemkarta_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_systemkarta_guard();

-- Vad Zeus redan har. Bara namn och lägen, aldrig hemligheter eller projektinnehåll.
create or replace function zeus_systeminventering(p_projekt uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'plattform', jsonb_build_array(
      jsonb_build_object('id', 'vaxeln', 'namn', 'Modellväxeln (AI-anrop med budget och reservleverantörer)'),
      jsonb_build_object('id', 'databas', 'namn', 'Supabase-databas med inloggning och lagring'),
      jsonb_build_object('id', 'github', 'namn', 'GitHub-repo för projektets kod'),
      jsonb_build_object('id', 'publicering', 'namn', 'Publicering av statiska sidor på Vercel (bygge och grind)'),
      jsonb_build_object('id', 'betalflode', 'namn', 'Stripe Checkout och verifierade intäkter'),
      jsonb_build_object('id', 'utskick', 'namn', 'Kalla e-postutskick via Instantly (med granskning)'),
      jsonb_build_object('id', 'kommandobryggan', 'namn', 'Kommandobryggan: beslut, uppföljning och kostnader'),
      jsonb_build_object('id', 'exekverare', 'namn', 'Exekverare för agentuppdrag (PC eller moln)')),
    'moduler', coalesce((select jsonb_agg(jsonb_build_object('modul', m.modul, 'namn', m.namn,
                                                             'adaptrar', to_jsonb(m.adaptrar),
                                                             'pa', coalesce(w.pa, false), 'adapter', w.adapter)
                                          order by m.modul)
                         from zeus_moduler m
                         left join zeus_workspace_moduler w on w.modul = m.modul
                          and w.workspace_id = (select id from zeus_workspaces where slug = 'zeus')), '[]'),
    'leverantorer', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'namn', p.namn, 'aktiv', p.aktiv)
                                               order by p.id) from zeus_providers p), '[]'),
    'nycklar', coalesce((select jsonb_agg(distinct s.kind) from zeus_secrets s where s.aktiv), '[]'),
    'stripe_konton', (select count(*) from board_stripe_accounts a where a.active),
    'skills', coalesce((select jsonb_agg(jsonb_build_object('namn', k.namn, 'roll', k.roll) order by k.namn)
                        from zeus_rad_katalog k where k.aktiv), '[]'),
    'komponenter', coalesce((select jsonb_agg(jsonb_build_object('repo', c.repo, 'licens', c.licens,
                                                                 'funktion', c.bedomning ->> 'funktion',
                                                                 'status', c.status) order by c.repo)
                             from zeus_komponentkandidater c where c.status in ('provas', 'integrerad')), '[]'),
    'projekt', coalesce((select jsonb_agg(jsonb_build_object('namn', p.name, 'slug', p.slug, 'status', p.status,
                                                             'bygg', b.status, 'publicerad', b.publicerad_at is not null)
                                          order by p.created_at desc)
                         from board_projects p left join zeus_projektbyggen b on b.project_id = p.id
                         where p.id is distinct from p_projekt), '[]'))
$$;

-- Köa ett kartuppdrag för ett projekt med mandat (en åt gången per projekt).
create or replace function zeus_systemkarta_koa(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_task uuid;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  if not exists (select 1 from zeus_projektmandat m where m.project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet har inget godkänt mandat';
  end if;
  if exists (select 1 from agent_tasks t where t.source = 'systemkarta'
             and t.goal like '%[SYSTEMKARTA] ' || p_projekt || '%'
             and t.status in ('pending', 'claimed', 'running')) then
    raise exception 'zeus_spärr: en systemkarta ritas redan för projektet';
  end if;
  perform set_config('zeus.systemkarta_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [SYSTEMKARTA] ' || p_projekt || ' Ett förslag är godkänt. Rita projektets systemkarta: '
          || 'vilka system och lösningar som krävs för att leverera det och nå acceptanskriterierna. Idékortet, '
          || 'mandatet och inventeringen av det Zeus redan har står efter målet. Markera varje komponent som finns '
          || '(peka på inventeringen), delvis eller saknas (med åtgärd). Spara kartan med systemkarta_spara. '
          || 'Hitta aldrig på att något finns; finns det inte i inventeringen saknas det. Inget byggs eller köps.',
          v_ws, 'systemkarta')
  returning id into v_task;
  perform set_config('zeus.systemkarta_fn', '', true);
  return v_task;
end $$;

-- Kartan ritas när ett mandat sparas. Ett fel här får aldrig stoppa godkännandet.
create or replace function zeus_systemkarta_efter_mandat()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  begin
    perform zeus_systemkarta_koa(new.project_id);
  exception when others then
    insert into agent_events (event_type, data)
    values ('systemkarta_koades_inte', jsonb_build_object('project_id', new.project_id, 'fel', left(sqlerrm, 300)));
  end;
  return new;
end $$;
create trigger zeus_systemkarta_efter_mandat after insert on zeus_projektmandat
  for each row execute function zeus_systemkarta_efter_mandat();

-- Projektet ur kartuppdragets mål, eller null.
create or replace function zeus_systemkarta_projekt(p_task uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select substring(t.goal from '\[SYSTEMKARTA\] ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})')::uuid
  from agent_tasks t where t.id = p_task and t.source = 'systemkarta'
$$;

create or replace function zeus_systemkarta_underlag(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_projekt uuid := zeus_systemkarta_projekt(p_task);
begin
  if v_projekt is null or not exists (select 1 from agent_tasks t where t.id = p_task
                                      and t.status in ('claimed', 'running')) then
    raise exception 'zeus_spärr: uppdraget ritar ingen systemkarta just nu';
  end if;
  return (select jsonb_build_object(
            'project_id', p.id, 'projekt', p.name,
            'kort', i.kort, 'mandat', to_jsonb(m.mandat), 'acceptanskriterier', m.acceptanskriterier,
            'designreferens', m.designreferens,
            'budget_sek', m.budget_bygge_sek + m.budget_verktyg_sek + m.budget_annonser_sek
                          + coalesce(m.budget_utskick_sek, 0),
            'inventering', zeus_systeminventering(p.id))
          from board_projects p
          join zeus_projektmandat m on m.project_id = p.id
          join zeus_ideer i on i.id = m.ide_id
          where p.id = v_projekt);
end $$;

-- Kartans form. Null när den är giltig, annars en kort orsak som agenten kan rätta.
create or replace function zeus_systemkarta_fel(p_karta jsonb)
returns text language plpgsql immutable set search_path = public as $$
declare
  k jsonb;
  e jsonb;
  ids text[] := '{}';
begin
  if jsonb_typeof(p_karta) <> 'object' then return 'kartan ska vara ett objekt'; end if;
  if jsonb_typeof(p_karta -> 'sammanfattning') <> 'string'
     or length(btrim(p_karta ->> 'sammanfattning')) not between 10 and 1000 then
    return 'sammanfattning ska vara 10–1000 tecken';
  end if;
  if jsonb_typeof(p_karta -> 'komponenter') <> 'array'
     or jsonb_array_length(p_karta -> 'komponenter') not between 1 and 40 then
    return 'komponenter ska vara 1–40 st';
  end if;
  for k in select * from jsonb_array_elements(p_karta -> 'komponenter') loop
    if jsonb_typeof(k) <> 'object' or coalesce(k ->> 'id', '') !~ '^[a-z0-9_-]{1,40}$' then
      return 'varje komponent behöver ett id (a-z, 0-9, _ och -)';
    end if;
    if (k ->> 'id') = any(ids) then return 'komponent-id ' || (k ->> 'id') || ' finns två gånger'; end if;
    ids := ids || (k ->> 'id');
    if length(btrim(coalesce(k ->> 'namn', ''))) not between 2 and 80 then
      return 'komponent ' || (k ->> 'id') || ': namn ska vara 2–80 tecken';
    end if;
    if coalesce(k ->> 'lager', '') not in ('anvandare', 'gransnitt', 'logik', 'data', 'betalning',
                                          'distribution', 'drift', 'extern') then
      return 'komponent ' || (k ->> 'id') || ': okänt lager';
    end if;
    if coalesce(k ->> 'status', '') not in ('finns', 'delvis', 'saknas') then
      return 'komponent ' || (k ->> 'id') || ': status ska vara finns, delvis eller saknas';
    end if;
    -- Utförandeläge (Tobias 2026-10-19): agentens förslag per komponent. Det beslutade läget
    -- (manuellt godkänt) är ett ägarbeslut och sätts aldrig av kartan.
    if coalesce(k ->> 'utforande', '') not in ('automatiskt', 'manuellt', 'blockerat') then
      return 'komponent ' || (k ->> 'id') || ': utforande ska vara automatiskt, manuellt eller blockerat';
    end if;
    if (k ->> 'status') = 'saknas' and (k ->> 'utforande') = 'automatiskt' then
      return 'komponent ' || (k ->> 'id') || ': det som saknas kan inte vara automatiskt';
    end if;
    if (k ->> 'utforande') = 'manuellt' and length(btrim(coalesce(k ->> 'manuellt_varfor', ''))) < 10 then
      return 'komponent ' || (k ->> 'id') || ': manuellt kräver manuellt_varfor (vad, varför och hur ofta)';
    end if;
    if length(coalesce(k ->> 'behov', '')) > 300 or length(coalesce(k ->> 'kalla', '')) > 200
       or length(coalesce(k ->> 'atgard', '')) > 300 or length(coalesce(k ->> 'manuellt_varfor', '')) > 300 then
      return 'komponent ' || (k ->> 'id') || ': för lång text';
    end if;
    if (k ->> 'status') = 'finns' and length(btrim(coalesce(k ->> 'kalla', ''))) < 2 then
      return 'komponent ' || (k ->> 'id') || ': finns kräver en källa i inventeringen';
    end if;
    if (k ->> 'status') in ('delvis', 'saknas') and length(btrim(coalesce(k ->> 'atgard', ''))) < 5 then
      return 'komponent ' || (k ->> 'id') || ': delvis och saknas kräver en åtgärd';
    end if;
  end loop;
  if p_karta ? 'kanter' then
    if jsonb_typeof(p_karta -> 'kanter') <> 'array' or jsonb_array_length(p_karta -> 'kanter') > 80 then
      return 'kanter ska vara högst 80 st';
    end if;
    for e in select * from jsonb_array_elements(p_karta -> 'kanter') loop
      if not ((e ->> 'fran') = any(ids) and (e ->> 'till') = any(ids)) or (e ->> 'fran') = (e ->> 'till') then
        return 'en koppling pekar på en komponent som inte finns';
      end if;
      if length(coalesce(e ->> 'text', '')) > 80 then return 'kopplingens text är för lång'; end if;
    end loop;
  end if;
  return null;
end $$;

create or replace function zeus_systemkarta_spara(p_task uuid, p_karta jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_projekt uuid := zeus_systemkarta_projekt(p_task);
  v_fel text := zeus_systemkarta_fel(p_karta);
  v_version int;
  v_id uuid;
begin
  if v_projekt is null or not exists (select 1 from agent_tasks t where t.id = p_task and t.status = 'running') then
    raise exception 'zeus_spärr: uppdraget ritar ingen systemkarta just nu';
  end if;
  if v_fel is not null then
    raise exception 'zeus_spärr: kartan nekades: %', v_fel;
  end if;
  if exists (select 1 from zeus_systemkartor s where s.task_id = p_task) then
    raise exception 'zeus_spärr: uppdraget har redan sparat sin karta';
  end if;
  v_version := coalesce((select max(s.version) from zeus_systemkartor s where s.project_id = v_projekt), 0) + 1;
  perform set_config('zeus.systemkarta_fn', '1', true);
  insert into zeus_systemkartor (project_id, task_id, version, karta)
  values (v_projekt, p_task, v_version, p_karta) returning id into v_id;
  perform set_config('zeus.systemkarta_fn', '', true);
  return jsonb_build_object('systemkarta_id', v_id, 'version', v_version,
    'saknas', (select count(*) from jsonb_array_elements(p_karta -> 'komponenter') c where c ->> 'status' = 'saknas'));
end $$;

-- Ägarens knapp: rita om kartan (till exempel när något har kopplats in sedan sist).
create or replace function zeus_systemkarta_rita_om(p_projekt uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ritar om en systemkarta';
  end if;
  return jsonb_build_object('project_id', p_projekt, 'task_id', zeus_systemkarta_koa(p_projekt), 'status', 'pending');
end $$;

create or replace view zeus_systemkarta_status with (security_invoker = true) as
select p.id as project_id, p.name as projekt,
       s.version, s.karta, s.created_at as ritad_at,
       t.status as uppdrag_status, t.created_at as uppdrag_skapat
from board_projects p
join zeus_projektmandat m on m.project_id = p.id
left join lateral (select x.* from zeus_systemkartor x where x.project_id = p.id order by x.version desc limit 1) s on true
left join lateral (select y.status, y.created_at from agent_tasks y where y.source = 'systemkarta'
                   and y.goal like '%[SYSTEMKARTA] ' || p.id || '%' order by y.created_at desc limit 1) t on true;

revoke all on function zeus_systemkarta_guard() from public, anon, authenticated;
revoke all on function zeus_uppdrag_systemkarta_guard() from public, anon, authenticated;
revoke all on function zeus_systemkarta_efter_mandat() from public, anon, authenticated;
revoke all on function zeus_systeminventering(uuid) from public, anon, authenticated;
revoke all on function zeus_systemkarta_koa(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_systemkarta_projekt(uuid) from public, anon, authenticated;
revoke all on function zeus_systemkarta_underlag(uuid) from public, anon, authenticated;
revoke all on function zeus_systemkarta_fel(jsonb) from public, anon, authenticated;
revoke all on function zeus_systemkarta_spara(uuid, jsonb) from public, anon, authenticated;
revoke all on function zeus_systemkarta_rita_om(uuid) from public, anon, service_role;
grant execute on function zeus_systemkarta_underlag(uuid) to service_role;
grant execute on function zeus_systemkarta_spara(uuid, jsonb) to service_role;
grant execute on function zeus_systemkarta_rita_om(uuid) to authenticated;
grant select on zeus_systemkarta_status to authenticated;
revoke all on zeus_systemkarta_status from anon;

-- Kör: select * from zeus_selftest_systemkarta();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_systemkarta()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  bra jsonb := jsonb_build_object(
    'sammanfattning', 'En landningssida med betalning; utskick saknas.',
    'komponenter', jsonb_build_array(
      jsonb_build_object('id', 'sida', 'namn', 'Landningssida', 'lager', 'gransnitt', 'status', 'finns', 'kalla', 'plattform.publicering', 'utforande', 'automatiskt'),
      jsonb_build_object('id', 'betalning', 'namn', 'Stripe Checkout', 'lager', 'betalning', 'status', 'finns', 'kalla', 'plattform.betalflode', 'utforande', 'manuellt', 'manuellt_varfor', 'Stripe-kontot skapas en gång av ägaren'),
      jsonb_build_object('id', 'nyhetsbrev', 'namn', 'Nyhetsbrev', 'lager', 'distribution', 'status', 'saknas', 'atgard', 'Koppla in Resend', 'utforande', 'blockerat')),
    'kanter', jsonb_build_array(jsonb_build_object('fran', 'sida', 'till', 'betalning', 'text', 'köp')));
  inv jsonb;
  msg text;
  v_projekt uuid; v_task uuid; svar jsonb;
begin
  -- 1. Formen prövas: luckor kräver åtgärd, finns kräver källa, kopplingar pekar rätt.
  msg := case
    when zeus_systemkarta_fel(bra) is not null then 'en giltig karta nekades: ' || zeus_systemkarta_fel(bra)
    when zeus_systemkarta_fel(jsonb_set(bra, '{komponenter,2,atgard}', '""')) is null then 'saknas utan åtgärd godtogs'
    when zeus_systemkarta_fel(jsonb_set(bra, '{komponenter,0,kalla}', '""')) is null then 'finns utan källa godtogs'
    when zeus_systemkarta_fel(jsonb_set(bra, '{kanter,0,till}', '"okand"')) is null then 'en koppling till okänd komponent godtogs'
    when zeus_systemkarta_fel(jsonb_set(bra, '{komponenter,1,lager}', '"rymden"')) is null then 'ett okänt lager godtogs'
    when zeus_systemkarta_fel(jsonb_set(bra, '{komponenter,1,id}', '"sida"')) is null then 'ett dubblerat id godtogs'
    when zeus_systemkarta_fel(jsonb_set(bra, '{komponenter,2,utforande}', '"automatiskt"')) is null then 'något som saknas godtogs som automatiskt'
    when zeus_systemkarta_fel(jsonb_set(bra, '{komponenter,1,manuellt_varfor}', '""')) is null then 'manuellt utan motivering godtogs'
    when zeus_systemkarta_fel(bra #- '{komponenter,0,utforande}') is null then 'en komponent utan utförandeläge godtogs'
  end;
  test := 'kartans form: finns kräver källa, delvis och saknas kräver åtgärd, utförandeläge per komponent, kopplingar pekar på komponenter';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Inventeringen bär aldrig hemligheter.
  inv := zeus_systeminventering(null);
  msg := case
    when not (inv ? 'plattform' and inv ? 'moduler' and inv ? 'leverantorer' and inv ? 'nycklar'
              and inv ? 'komponenter' and inv ? 'projekt' and inv ? 'skills') then 'inventeringen saknar en del'
    when inv::text ~ '(vault_secret_id|last4|thesis)' then 'inventeringen bär hemligheter eller projektinnehåll'
  end;
  test := 'inventeringen: plattform, moduler, leverantörer, nycklar (bara att de finns), komponenter, skills och projekt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Kartuppdraget köas av databasen, sparas en gång och ändras aldrig.
  msg := null;
  begin
    insert into board_projects (name, thesis, status) values ('selftest-123', 'selftest', 'aktiv') returning id into v_projekt;
    begin
      perform zeus_systemkarta_koa(v_projekt);
      msg := 'ett projekt utan mandat fick en karta';
    exception when others then null;
    end;
    begin
      insert into agent_tasks (goal, workspace_id, source)
      values ('[TEXTLÄGE] [SYSTEMKARTA] ' || v_projekt, (select id from zeus_workspaces where slug = 'zeus'), 'systemkarta');
      msg := coalesce(msg, 'märkningen [SYSTEMKARTA] gick att skapa direkt');
    exception when others then null;
    end;
    if msg is null then
      perform set_config('zeus.systemkarta_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, source, status)
      values ('[TEXTLÄGE] [SYSTEMKARTA] ' || v_projekt || ' selftest', (select id from zeus_workspaces where slug = 'zeus'),
              'systemkarta', 'running') returning id into v_task;
      perform set_config('zeus.systemkarta_fn', '', true);
      svar := zeus_systemkarta_spara(v_task, bra);
      if (svar ->> 'version')::int <> 1 or (svar ->> 'saknas')::int <> 1 then
        msg := 'fel version eller antal luckor: ' || svar::text;
      end if;
      begin
        perform zeus_systemkarta_spara(v_task, bra);
        msg := coalesce(msg, 'samma uppdrag sparade två kartor');
      exception when others then null;
      end;
      begin
        update zeus_systemkartor set karta = '{}' where task_id = v_task;
        msg := coalesce(msg, 'en karta kunde ändras');
      exception when others then null;
      end;
      begin
        perform zeus_systemkarta_spara(v_task, jsonb_set(bra, '{komponenter,2,atgard}', '""'));
        msg := coalesce(msg, 'en ogiltig karta sparades');
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'kartuppdraget skapas bara av databasen; kartan sparas en gång per uppdrag och ändras aldrig';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Godkännandet köar kartan, och rättigheterna är stängda.
  msg := case
    when not exists (select 1 from pg_trigger where tgname = 'zeus_systemkarta_efter_mandat'
                     and tgrelid = 'zeus_projektmandat'::regclass) then 'mandatet köar ingen karta'
    when has_function_privilege('authenticated', 'zeus_systemkarta_spara(uuid, jsonb)'::regprocedure, 'execute')
      or has_function_privilege('anon', 'zeus_systemkarta_rita_om(uuid)'::regprocedure, 'execute')
      or has_function_privilege('authenticated', 'zeus_systeminventering(uuid)'::regprocedure, 'execute')
      then 'en funktion är öppen för fel roll'
    when position('public.is_admin()' in pg_get_functiondef('zeus_systemkarta_rita_om(uuid)'::regprocedure)) = 0
      then 'Rita om prövar inte ägaren'
    when has_table_privilege('authenticated', 'zeus_systemkartor', 'insert') then 'tabellen är skrivbar'
  end;
  test := 'godkännandet köar kartan; bara agenten sparar och bara ägaren ritar om';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_systemkarta() from public, anon, authenticated;
