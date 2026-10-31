-- 185: Zeus styr bygget med byggplan och byggorder.
--
-- Tobias 2026-10-31: "zeus behöver ju ha kontroll och kunna ge order för hur bygget sker". Han valde att
-- godkänna byggplanen en gång; därefter ger Zeus order fritt inom budgeten och han ser varje order i
-- efterhand (docs/plan/MOLN-BYGGVAG-PROJEKT-2026-10-31.md, steg 1).
--
-- Byggplan: Zeus föreslår en plan i delar (vad, i vilken ordning, vad som räknas som klart, tillåtna
-- sökvägar, uppskattad kostnad). Summan får inte överstiga projektets återstående byggbudget. Planen
-- har en version och en sha256; bara ägaren godkänner, och bara den sha han såg.
-- Byggorder: efter godkännandet ger Zeus en order i taget, alltid ur planens delar. Ett underkänt utfall
-- ger en rättningsorder, högst bygge.max_rattningar; därefter stoppas delen och frågan går till
-- beslutskön. Ett godkänt utfall ger nästa del.
--
-- Ett bygge startar från en godkänd plan, inte från mandatets publicera, så även ett privat projekt kan
-- byggas. Publicering styrs som förut av publicera (081, 085). Den här migrationen skapar inga uppdrag
-- och startar ingen körning: ordrar körs först när molnets projektbyggen finns (steg 2, migration 186).
-- Befintliga projekt, mandat och uppdrag ändras inte.

-- ================================================================ tabeller

create table zeus_byggplaner (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects(id),
  version int not null,
  delar jsonb not null,
  total_sek numeric not null check (total_sek > 0),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  status text not null default 'forslag' check (status in ('forslag', 'godkand', 'ersatt', 'avslagen')),
  motivering text not null check (length(motivering) between 10 and 2000),
  foreslagen_av_task uuid references agent_tasks(id),
  created_at timestamptz not null default now(),
  beslutad_at timestamptz,
  unique (project_id, version)
);
-- Högst en godkänd plan per projekt.
create unique index zeus_byggplaner_en_godkand on zeus_byggplaner(project_id) where status = 'godkand';

create table zeus_byggorder (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references zeus_byggplaner(id),
  project_id uuid not null references board_projects(id),
  del_nr int not null check (del_nr between 1 and 20),
  forsok int not null default 0 check (forsok >= 0),
  foregaende uuid references zeus_byggorder(id),
  titel text not null,
  mal text not null check (length(mal) between 10 and 4000),
  klart_nar text[] not null check (cardinality(klart_nar) between 1 and 10),
  sokvagar text[] not null check (cardinality(sokvagar) between 1 and 20),
  budget_sek numeric not null check (budget_sek > 0),
  status text not null default 'planerad'
    check (status in ('planerad', 'byggs', 'granskas', 'godkand', 'underkand', 'stoppad')),
  task_id uuid references agent_tasks(id),
  kostnad_sek numeric check (kostnad_sek is null or kostnad_sek >= 0),
  utfall text check (utfall is null or length(utfall) <= 2000),
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  unique (plan_id, del_nr, forsok)
);
-- Högst en öppen order per projekt: Zeus ger en order i taget.
create unique index zeus_byggorder_en_oppen on zeus_byggorder(project_id)
  where status in ('planerad', 'byggs', 'granskas');

alter table zeus_byggplaner enable row level security;
alter table zeus_byggorder enable row level security;
revoke all on zeus_byggplaner, zeus_byggorder from public, anon, authenticated, service_role;
grant select on zeus_byggplaner, zeus_byggorder to authenticated, service_role;
create policy zeus_byggplaner_agare on zeus_byggplaner for select to authenticated using (public.is_admin());
create policy zeus_byggorder_agare on zeus_byggorder for select to authenticated using (public.is_admin());

-- Bara funktionerna nedan skriver (flaggan sätts inuti dem).
create or replace function zeus_byggorder_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(current_setting('zeus.byggorder_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: byggplaner och byggorder ändras bara via Zeus funktioner (185)';
  end if;
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: byggplaner och byggorder raderas aldrig; de ersätts eller stoppas';
  end if;
  return new;
end $$;
revoke all on function zeus_byggorder_guard() from public, anon, authenticated, service_role;
create trigger zeus_byggplaner_guard before insert or update or delete on zeus_byggplaner
  for each row execute function zeus_byggorder_guard();
create trigger zeus_byggorder_guard before insert or update or delete on zeus_byggorder
  for each row execute function zeus_byggorder_guard();

-- ================================================================ hjälp

-- En tillåten sökväg är relativ, utan .. och utan dolda kataloger högst upp (.github, .git).
create or replace function zeus_byggorder_sokvag_ok(p text)
returns boolean language sql immutable set search_path = public as $$
  select p is not null and length(p) between 1 and 200
     and p ~ '^[A-Za-z0-9_][A-Za-z0-9_./*-]*$'
     and p !~ '(^|/)\.\.(/|$)' and p !~ '//'
$$;

-- Kontrollerar planens delar och returnerar summan. Nekar med en tydlig orsak.
create or replace function zeus_byggplan_kontroll(p_delar jsonb)
returns numeric language plpgsql immutable set search_path = public as $$
declare
  d jsonb;
  n int := 0;
  summa numeric := 0;
  x text;
begin
  if jsonb_typeof(p_delar) <> 'array' or jsonb_array_length(p_delar) not between 1 and 20 then
    raise exception 'zeus_spärr: en byggplan har 1–20 delar';
  end if;
  for d in select value from jsonb_array_elements(p_delar) loop
    n := n + 1;
    if (d ->> 'nr')::int is distinct from n then
      raise exception 'zeus_spärr: delarna numreras 1, 2, 3 … i ordning (del % har nr %)', n, d ->> 'nr';
    end if;
    if length(btrim(coalesce(d ->> 'titel', ''))) not between 3 and 200
       or length(btrim(coalesce(d ->> 'mal', ''))) not between 10 and 4000 then
      raise exception 'zeus_spärr: del % saknar titel eller mål', n;
    end if;
    if jsonb_typeof(d -> 'klart_nar') <> 'array' or jsonb_array_length(d -> 'klart_nar') not between 1 and 10 then
      raise exception 'zeus_spärr: del % ska ha 1–10 prov för när den är klar', n;
    end if;
    if jsonb_typeof(d -> 'sokvagar') <> 'array' or jsonb_array_length(d -> 'sokvagar') not between 1 and 20 then
      raise exception 'zeus_spärr: del % ska ha 1–20 tillåtna sökvägar', n;
    end if;
    for x in select jsonb_array_elements_text(d -> 'sokvagar') loop
      if not zeus_byggorder_sokvag_ok(x) then
        raise exception 'zeus_spärr: del % har en otillåten sökväg: %', n, x;
      end if;
    end loop;
    if jsonb_typeof(d -> 'uppskattad_sek') <> 'number' or (d ->> 'uppskattad_sek')::numeric <= 0 then
      raise exception 'zeus_spärr: del % saknar uppskattad kostnad', n;
    end if;
    summa := summa + (d ->> 'uppskattad_sek')::numeric;
  end loop;
  return summa;
end $$;

-- Det som återstår av projektets byggbudget (133: budget plus höjningar, minus förbrukat och reserverat).
create or replace function zeus_byggplan_kvar(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(zeus_projekt_bygg_budget(p_projekt), 0)
       - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt)
$$;

-- ================================================================ byggplan

-- Zeus föreslår en byggplan (anropas av workern med service_role, eller av Claude via SQL).
create or replace function zeus_byggplan_foresla(p_projekt uuid, p_delar jsonb, p_motivering text,
                                                 p_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  summa numeric;
  kvar numeric;
  v_version int;
  v_sha text;
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus föreslår en byggplan';
  end if;
  if not exists (select 1 from board_projects p join zeus_projektmandat m on m.project_id = p.id
                 where p.id = p_projekt and p.status = 'aktiv' and m.budget_bygge_sek > 0) then
    raise exception 'zeus_spärr: projektet är inte aktivt eller saknar byggbudget';
  end if;
  summa := zeus_byggplan_kontroll(p_delar);
  kvar := zeus_byggplan_kvar(p_projekt);
  if summa > kvar then
    raise exception 'zeus_spärr: planen kostar % kr men bara % kr återstår av byggbudgeten', summa, round(kvar, 2);
  end if;
  select coalesce(max(version), 0) + 1 into v_version from zeus_byggplaner where project_id = p_projekt;
  v_sha := encode(sha256(convert_to(p_projekt::text || '|' || v_version || '|' || p_delar::text, 'UTF8')), 'hex');
  perform set_config('zeus.byggorder_fn', '1', true);
  -- Ett äldre förslag som inte har beslutats ersätts. En godkänd plan gäller tills ägaren godkänner en ny.
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = p_projekt and status = 'forslag';
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering, foreslagen_av_task)
  values (p_projekt, v_version, p_delar, summa, v_sha, btrim(coalesce(p_motivering, '')), p_task)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return jsonb_build_object('plan_id', v_id, 'version', v_version, 'sha256', v_sha, 'total_sek', summa);
end $$;

-- Skapar nästa order ur den godkända planen, om ingen order är öppen och planen har delar kvar.
-- Returnerar orderns id eller null.
create or replace function zeus_byggorder_nasta(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  d jsonb;
  v_nr int;
  v_id uuid;
begin
  select * into pl from zeus_byggplaner where project_id = p_projekt and status = 'godkand';
  if pl.id is null then
    return null;
  end if;
  if exists (select 1 from zeus_byggorder where project_id = p_projekt
               and status in ('planerad', 'byggs', 'granskas', 'stoppad') and plan_id = pl.id) then
    return null;
  end if;
  select min((x ->> 'nr')::int) into v_nr
    from jsonb_array_elements(pl.delar) x
   where not exists (select 1 from zeus_byggorder o where o.plan_id = pl.id
                       and o.del_nr = (x ->> 'nr')::int and o.status = 'godkand');
  if v_nr is null then
    return null;
  end if;
  select x into d from jsonb_array_elements(pl.delar) x where (x ->> 'nr')::int = v_nr;
  if (d ->> 'uppskattad_sek')::numeric > zeus_byggplan_kvar(p_projekt) then
    return null;
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek)
  values (pl.id, p_projekt, v_nr, d ->> 'titel', d ->> 'mal',
          array(select jsonb_array_elements_text(d -> 'klart_nar')),
          array(select jsonb_array_elements_text(d -> 'sokvagar')),
          (d ->> 'uppskattad_sek')::numeric)
  returning id into v_id;
  perform set_config('zeus.byggorder_fn', '', true);
  return v_id;
end $$;

-- Ägaren godkänner exakt den plan (sha) han har sett. En tidigare godkänd plan ersätts; öppna
-- ordrar ur den stoppas. Därefter ger Zeus första ordern.
create or replace function zeus_byggplan_godkann(p_plan uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  pl zeus_byggplaner;
  v_order uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner en byggplan';
  end if;
  select * into pl from zeus_byggplaner where id = p_plan for update;
  if pl.id is null then
    raise exception 'zeus_spärr: byggplanen finns inte';
  end if;
  if pl.status <> 'forslag' then
    raise exception 'zeus_spärr: byggplanen är redan %', pl.status;
  end if;
  if pl.sha256 is distinct from p_sha then
    raise exception 'zeus_spärr: byggplanen har ändrats sedan du läste den; uppdatera och godkänn igen';
  end if;
  if pl.total_sek > zeus_byggplan_kvar(pl.project_id) then
    raise exception 'zeus_spärr: planen kostar mer än det som återstår av byggbudgeten';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = 'Planen ersattes av version ' || pl.version || '.',
         uppdaterad_at = now()
   where project_id = pl.project_id and status in ('planerad', 'byggs', 'granskas');
  update zeus_byggplaner set status = 'ersatt', beslutad_at = now()
   where project_id = pl.project_id and status = 'godkand';
  update zeus_byggplaner set status = 'godkand', beslutad_at = now() where id = pl.id;
  perform set_config('zeus.byggorder_fn', '', true);
  v_order := zeus_byggorder_nasta(pl.project_id);
  return jsonb_build_object('plan_id', pl.id, 'version', pl.version, 'forsta_order', v_order);
end $$;

-- Ägaren avslår ett förslag. Zeus kan föreslå en ny version.
create or replace function zeus_byggplan_avsla(p_plan uuid, p_sha text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren avslår en byggplan';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggplaner set status = 'avslagen', beslutad_at = now()
   where id = p_plan and status = 'forslag' and sha256 = p_sha;
  if not found then
    raise exception 'zeus_spärr: inget öppet förslag med den versionen';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;

-- ================================================================ orderns gång

-- planerad -> byggs (molnet har startat ordern; uppdraget binds här i steg 2).
create or replace function zeus_byggorder_starta(p_order uuid, p_task uuid default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus startar en byggorder';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'byggs', task_id = coalesce(p_task, task_id), uppdaterad_at = now()
   where id = p_order and status = 'planerad';
  if not found then
    raise exception 'zeus_spärr: ordern är inte planerad';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;

-- byggs -> granskas (byggaren har lämnat in; PR och CI finns).
create or replace function zeus_byggorder_inlamnad(p_order uuid, p_kostnad_sek numeric)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus lämnar in en byggorder';
  end if;
  if p_kostnad_sek is null or p_kostnad_sek < 0 then
    raise exception 'zeus_spärr: kostnaden ska anges';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'granskas', kostnad_sek = p_kostnad_sek, uppdaterad_at = now()
   where id = p_order and status = 'byggs';
  if not found then
    raise exception 'zeus_spärr: ordern byggs inte';
  end if;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;

-- granskas -> godkand (nästa del) eller underkand (rättningsorder, högst bygge.max_rattningar; därefter
-- stoppas delen och frågan går till beslutskön). Returnerar nästa order eller null.
create or replace function zeus_byggorder_granskad(p_order uuid, p_godkand boolean, p_motivering text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  v_max int := coalesce((zeus_installning('bygge.max_rattningar') #>> '{}')::int, 2);
  v_motiv text := btrim(coalesce(p_motivering, ''));
  v_nasta uuid;
  v_fraga uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus granskning beslutar om en byggorder';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera granskningen (10–2000 tecken)';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null or o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = case when p_godkand then 'godkand' else 'underkand' end,
         utfall = v_motiv, uppdaterad_at = now()
   where id = o.id;
  if p_godkand then
    perform set_config('zeus.byggorder_fn', '', true);
    v_nasta := zeus_byggorder_nasta(o.project_id);
    return jsonb_build_object('status', 'godkand', 'nasta_order', v_nasta);
  end if;
  if o.forsok < v_max and o.budget_sek <= zeus_byggplan_kvar(o.project_id) then
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar,
                                sokvagar, budget_sek)
    values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
            left(o.mal || E'\n\nRättning ' || (o.forsok + 1) || ' av ' || v_max || '. Granskningen underkände förra försöket: '
                 || v_motiv, 4000),
            o.klart_nar, o.sokvagar, o.budget_sek)
    returning id into v_nasta;
    perform set_config('zeus.byggorder_fn', '', true);
    return jsonb_build_object('status', 'underkand', 'rattning', v_nasta);
  end if;
  -- Rättningarna är slut (eller budgeten räcker inte): delen stoppas och ägaren tillfrågas.
  update zeus_byggorder set status = 'stoppad', uppdaterad_at = now() where id = o.id;
  perform set_config('zeus.byggorder_fn', '', true);
  begin
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Byggorder stoppad: ' || o.titel, 200),
      left('Del ' || o.del_nr || ' underkändes ' || (o.forsok + 1) || ' gånger. Senaste granskningen: ' || v_motiv, 4000),
      'Zeus föreslår en ny version av byggplanen för den här delen, som du godkänner.',
      'Delen ligger kvar stoppad. Inget mer byggs i projektet förrän du bestämmer något.',
      null, null, null, 'zeus');
  exception when others then
    v_fraga := null;  -- en redan öppen fråga räcker; stoppet står kvar ändå
  end;
  return jsonb_build_object('status', 'stoppad', 'fraga', v_fraga);
end $$;

-- Målet som bygguppdraget får, utskrivet från ordern (inte fri text).
create or replace function zeus_byggorder_mal(p_order uuid)
returns text language sql stable security definer set search_path = public as $$
  select '[BYGGORDER ' || o.id || '] Del ' || o.del_nr || ': ' || o.titel || E'\n\n' || o.mal
      || E'\n\nKlart när:\n- ' || array_to_string(o.klart_nar, E'\n- ')
      || E'\n\nÄndra bara: ' || array_to_string(o.sokvagar, ', ')
      || E'\nBudget: ' || o.budget_sek || ' kr. Allt utanför ordern nekas.'
  from zeus_byggorder o where o.id = p_order
$$;

-- För Kommandobryggan: projektets planer och ordrar (bara ägaren).
create or replace function zeus_byggplan_lage(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_admin() and zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara ägaren ser byggplanen';
  end if;
  return jsonb_build_object(
    'planer', coalesce((select jsonb_agg(jsonb_build_object(
        'id', p.id, 'version', p.version, 'status', p.status, 'delar', p.delar, 'total_sek', p.total_sek,
        'sha256', p.sha256, 'motivering', p.motivering, 'created_at', p.created_at, 'beslutad_at', p.beslutad_at)
        order by p.version desc) from zeus_byggplaner p where p.project_id = p_projekt), '[]'::jsonb),
    'ordrar', coalesce((select jsonb_agg(jsonb_build_object(
        'id', o.id, 'plan_id', o.plan_id, 'del_nr', o.del_nr, 'forsok', o.forsok, 'titel', o.titel,
        'status', o.status, 'budget_sek', o.budget_sek, 'kostnad_sek', o.kostnad_sek, 'utfall', o.utfall,
        'task_id', o.task_id, 'created_at', o.created_at, 'uppdaterad_at', o.uppdaterad_at)
        order by o.created_at) from zeus_byggorder o where o.project_id = p_projekt), '[]'::jsonb),
    'kvar_sek', round(zeus_byggplan_kvar(p_projekt), 2));
end $$;

revoke all on function zeus_byggorder_sokvag_ok(text) from public, anon, authenticated;
revoke all on function zeus_byggplan_kontroll(jsonb) from public, anon, authenticated;
revoke all on function zeus_byggplan_kvar(uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_nasta(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_byggplan_foresla(uuid, jsonb, text, uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_starta(uuid, uuid) from public, anon, authenticated;
revoke all on function zeus_byggorder_inlamnad(uuid, numeric) from public, anon, authenticated;
revoke all on function zeus_byggorder_granskad(uuid, boolean, text) from public, anon, authenticated;
revoke all on function zeus_byggorder_mal(uuid) from public, anon, authenticated;
grant execute on function zeus_byggplan_foresla(uuid, jsonb, text, uuid) to service_role;
grant execute on function zeus_byggorder_starta(uuid, uuid) to service_role;
grant execute on function zeus_byggorder_inlamnad(uuid, numeric) to service_role;
grant execute on function zeus_byggorder_granskad(uuid, boolean, text) to service_role;
grant execute on function zeus_byggorder_mal(uuid) to service_role;
revoke all on function zeus_byggplan_godkann(uuid, text) from public, anon;
revoke all on function zeus_byggplan_avsla(uuid, text) from public, anon;
revoke all on function zeus_byggplan_lage(uuid) from public, anon;
grant execute on function zeus_byggplan_godkann(uuid, text) to authenticated;
grant execute on function zeus_byggplan_avsla(uuid, text) to authenticated;
grant execute on function zeus_byggplan_lage(uuid) to authenticated, service_role;

-- ================================================================ självtest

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
begin
  begin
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
    perform zeus_byggorder_starta(o1);
    perform zeus_byggorder_inlamnad(o1, 2);
    res := zeus_byggorder_granskad(o1, true, 'Selftest: CI grön och sidan svarar.');
    o2 := (res ->> 'nasta_order')::uuid;
    test := 'godkänt ger nästa del';
    ok := (select del_nr from zeus_byggorder where id = o2) = 2; detalj := res::text; return next;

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
