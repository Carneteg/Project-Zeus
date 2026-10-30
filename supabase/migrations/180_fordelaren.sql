-- 180: Fördelaren. AI föreslår kostnadsfördelningen, boarden beslutar och Tobias beviljar extra pengar.
--
-- Design: docs/plan/FORDELAREN-2026-10-30.md (#337). Tobias beslut 2026-10-30:
--   * boardens månadstak är 1 000 kr (boardos.manadstak_sek);
--   * boarden bestämmer inte vart pengarna går: den godkänner, avslår eller ändrar en rekommendation
--     från fördelaren (en AI-agent med riskkontroll som kan säga nej);
--   * mer pengar begärs med motivering; Tobias beviljar högst det begärda och kan sänka när han vill,
--     men inte under det som redan har förbrukats; ett beviljat belopp gäller bara den månaden;
--   * skuggläge i 4 veckor: förslagen sparas men flyttar inga pengar;
--   * handel ingår inte (bara inom ett projekt som Tobias har godkänt för det).
--
-- Effektivt tak: zeus_boardos_tal('boardos.manadstak_sek') = inställningen + månadens beviljade belopp.
-- Alla som läser taket (enforce_budget_caps, board_budget_status, zeus_bygg_godkann,
-- zeus_leveransrapport) läser det via zeus_boardos_tal och får därför det effektiva taket utan att
-- skrivas om. Det gemensamma taket budget.manadstak_totalt_sek (146, 2 500 kr) gäller som förut:
-- board_budget_status tar det lägsta av de två.
--
-- Den här migrationen sparar förslag, beslut, begäran och utfall. Att ett godkänt förslag i skarpt
-- läge styr pengar byggs i ett senare steg (designens leverans 3) och först efter skuggperioden.

-- ================================================================ inställningar

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('fordelning.lage', '"skugga"', '"skugga"', 'text', null, null, '^(av|skugga|skarp)$', null,
   'Fördelarens läge (180): av, skugga (förslag sparas men flyttar inga pengar) eller skarp. Skarp gäller först efter fordelning.skugga_till. Bara ägaren ändrar.'),
  ('fordelning.skugga_till', to_jsonb((current_date + 28)::text), to_jsonb((current_date + 28)::text), 'text', null, null, '^[0-9]{4}-[0-9]{2}-[0-9]{2}$', null,
   'Skuggperiodens slut (180). Före detta datum är fördelaren alltid i skuggläge, oavsett fordelning.lage.'),
  ('fordelning.begaran_max_sek', '2000', '2000', 'heltal', 1, 10000, null, 'kr',
   'Högsta belopp i en begäran om mer pengar (180). Tobias beviljar högst det begärda.')
on conflict (nyckel) do nothing;

-- ================================================================ tabeller

create table zeus_budgetbegaran (
  id uuid primary key default gen_random_uuid(),
  manad date not null check (manad = date_trunc('month', manad)::date),
  begart_sek numeric(10,2) not null check (begart_sek > 0),
  motivering text not null check (length(btrim(motivering)) between 40 and 4000),
  forslag_id uuid,
  status text not null default 'vantar' check (status in ('vantar', 'beviljad', 'avslagen', 'sankt')),
  beviljat_sek numeric(10,2) check (beviljat_sek >= 0 and beviljat_sek <= begart_sek),
  ursprungligt_beviljat_sek numeric(10,2) check (ursprungligt_beviljat_sek >= 0 and ursprungligt_beviljat_sek <= begart_sek),
  kommentar text check (kommentar is null or length(kommentar) <= 2000),
  beslutad_at timestamptz,
  skapad_at timestamptz not null default now(),
  check ((status = 'vantar') = (beviljat_sek is null)),
  check (status <> 'beviljad' or beviljat_sek > 0),
  check (status <> 'avslagen' or beviljat_sek = 0)
);
create unique index zeus_budgetbegaran_en_oppen on zeus_budgetbegaran (manad) where status = 'vantar';

create table zeus_fordelning_forslag (
  id uuid primary key default gen_random_uuid(),
  manad date not null check (manad = date_trunc('month', manad)::date),
  version integer not null check (version >= 1),
  lage text not null check (lage in ('skugga', 'skarp')),
  poster jsonb not null check (jsonb_typeof(poster) = 'array'),
  summa_sek numeric(10,2) not null check (summa_sek >= 0),
  tak_sek numeric(10,2) not null check (tak_sek >= 0),
  risk_beslut text not null check (risk_beslut in ('godkand', 'revidera', 'avvisad')),
  sammanfattning text not null check (length(btrim(sammanfattning)) between 20 and 8000),
  sha text not null check (sha ~ '^[0-9a-f]{64}$'),
  skapad_at timestamptz not null default now(),
  unique (manad, version)
);

alter table zeus_budgetbegaran
  add constraint zeus_budgetbegaran_forslag_fk foreign key (forslag_id) references zeus_fordelning_forslag (id);

create table zeus_fordelning_beslut (
  id uuid primary key default gen_random_uuid(),
  forslag_id uuid not null unique references zeus_fordelning_forslag (id),
  beslut text not null check (beslut in ('godkand', 'avslagen', 'andrad')),
  poster jsonb check (poster is null or jsonb_typeof(poster) = 'array'),
  motivering text not null check (length(btrim(motivering)) between 10 and 4000),
  beslutad_at timestamptz not null default now(),
  check ((beslut = 'andrad') = (poster is not null))
);

create table zeus_fordelning_utfall (
  id uuid primary key default gen_random_uuid(),
  forslag_id uuid not null references zeus_fordelning_forslag (id),
  project_id uuid not null references board_projects (id),
  forbrukat_sek numeric(10,2) not null check (forbrukat_sek >= 0),
  intakt_sek numeric(10,2) not null check (intakt_sek >= 0),
  leveranser integer not null check (leveranser >= 0),
  matt_at timestamptz not null default now(),
  unique (forslag_id, project_id)
);

alter table zeus_budgetbegaran enable row level security;
alter table zeus_fordelning_forslag enable row level security;
alter table zeus_fordelning_beslut enable row level security;
alter table zeus_fordelning_utfall enable row level security;
revoke all on zeus_budgetbegaran, zeus_fordelning_forslag, zeus_fordelning_beslut, zeus_fordelning_utfall from public, anon, authenticated;
grant select on zeus_budgetbegaran, zeus_fordelning_forslag, zeus_fordelning_beslut, zeus_fordelning_utfall to authenticated;
create policy zeus_budgetbegaran_agare on zeus_budgetbegaran for select to authenticated using (public.is_admin());
create policy zeus_fordelning_forslag_agare on zeus_fordelning_forslag for select to authenticated using (public.is_admin());
create policy zeus_fordelning_beslut_agare on zeus_fordelning_beslut for select to authenticated using (public.is_admin());
create policy zeus_fordelning_utfall_agare on zeus_fordelning_utfall for select to authenticated using (public.is_admin());

-- ================================================================ effektivt tak

create or replace function zeus_manad_nu()
returns date language sql stable set search_path = public as $$
  select date_trunc('month', now() at time zone 'Europe/Stockholm')::date
$$;

-- Månadens beviljade belopp. En ny månad börjar på noll av sig själv.
create or replace function zeus_budget_beviljat_manad()
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(beviljat_sek), 0) from zeus_budgetbegaran
   where manad = zeus_manad_nu() and status in ('beviljad', 'sankt')
$$;
revoke all on function zeus_budget_beviljat_manad() from public, anon, authenticated, service_role;

create or replace function zeus_boardos_tal(p_nyckel text)
returns numeric language sql stable security definer set search_path = public as $$
  select (zeus_installning(p_nyckel) #>> '{}')::numeric
       + case when p_nyckel = 'boardos.manadstak_sek' then zeus_budget_beviljat_manad() else 0 end
$$;

-- Före skuggperiodens slut är läget alltid skugga, även om inställningen säger skarp.
create or replace function zeus_fordelning_lage()
returns text language sql stable security definer set search_path = public as $$
  select case
    when coalesce(zeus_installning('fordelning.lage') #>> '{}', 'skugga') = 'av' then 'av'
    when coalesce(zeus_installning('fordelning.lage') #>> '{}', 'skugga') = 'skarp'
         and current_date >= (zeus_installning('fordelning.skugga_till') #>> '{}')::date then 'skarp'
    else 'skugga' end
$$;
revoke all on function zeus_fordelning_lage() from public, anon;
grant execute on function zeus_fordelning_lage() to authenticated, service_role;

-- Poster: [{project_id, belopp_sek, motivering}], varje projekt högst en gång. Returnerar summan.
create or replace function zeus_fordelning_prova_poster(p_poster jsonb)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare
  p jsonb; summa numeric := 0; sedda uuid[] := '{}'; pid uuid; belopp numeric;
begin
  if p_poster is null or jsonb_typeof(p_poster) <> 'array' then
    raise exception 'zeus_spärr: posterna måste vara en lista';
  end if;
  for p in select * from jsonb_array_elements(p_poster) loop
    begin
      pid := (p ->> 'project_id')::uuid;
      belopp := (p ->> 'belopp_sek')::numeric;
    exception when others then
      raise exception 'zeus_spärr: varje post behöver project_id och belopp_sek';
    end;
    if pid is null or belopp is null or belopp < 0 or belopp = 'NaN'::numeric then
      raise exception 'zeus_spärr: ogiltig post %', p;
    end if;
    if length(btrim(coalesce(p ->> 'motivering', ''))) < 10 then
      raise exception 'zeus_spärr: varje post behöver en motivering';
    end if;
    if not exists (select 1 from board_projects where id = pid) then
      raise exception 'zeus_spärr: okänt projekt %', pid;
    end if;
    if pid = any(sedda) then
      raise exception 'zeus_spärr: projektet % finns två gånger', pid;
    end if;
    sedda := sedda || pid;
    summa := summa + belopp;
  end loop;
  return summa;
end $$;
revoke all on function zeus_fordelning_prova_poster(jsonb) from public, anon, authenticated, service_role;

-- ================================================================ fördelaren och boarden (molnexekveraren)

create or replace function zeus_fordelning_spara_forslag(p_poster jsonb, p_risk_beslut text, p_sammanfattning text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_lage text := zeus_fordelning_lage();
  v_manad date := zeus_manad_nu();
  v_tak numeric := zeus_boardos_tal('boardos.manadstak_sek');
  v_summa numeric; v_version int; v_id uuid;
begin
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: bara molnexekveraren sparar fördelarens förslag';
  end if;
  if v_lage = 'av' then
    raise exception 'zeus_spärr: fördelaren är avstängd (fordelning.lage = av)';
  end if;
  v_summa := zeus_fordelning_prova_poster(p_poster);
  if v_summa > v_tak then
    raise exception 'zeus_spärr: förslaget (% kr) är större än månadens tak (% kr)', v_summa, v_tak;
  end if;
  perform pg_advisory_xact_lock(hashtext('zeus_fordelning_forslag'), hashtext(v_manad::text));
  select coalesce(max(version), 0) + 1 into v_version from zeus_fordelning_forslag where manad = v_manad;
  insert into zeus_fordelning_forslag (manad, version, lage, poster, summa_sek, tak_sek, risk_beslut, sammanfattning, sha)
  values (v_manad, v_version, v_lage, p_poster, v_summa, v_tak, p_risk_beslut, p_sammanfattning,
          encode(sha256(convert_to(p_poster::text || '|' || p_risk_beslut || '|' || p_sammanfattning, 'UTF8')), 'hex'))
  returning id into v_id;
  return v_id;
end $$;

-- Boarden godkänner, avslår eller ändrar. Riskkontrollens nej kan inte köras över.
create or replace function zeus_fordelning_besluta(p_forslag uuid, p_beslut text, p_poster jsonb, p_motivering text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  f zeus_fordelning_forslag; v_summa numeric; v_id uuid;
begin
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: bara boarden (molnexekveraren) beslutar om fördelningen';
  end if;
  select * into f from zeus_fordelning_forslag where id = p_forslag for update;
  if not found then
    raise exception 'zeus_spärr: okänt förslag';
  end if;
  if p_beslut in ('godkand', 'andrad') and f.risk_beslut <> 'godkand' then
    raise exception 'zeus_spärr: riskkontrollen har inte godkänt förslaget (%)', f.risk_beslut;
  end if;
  if p_beslut = 'andrad' then
    v_summa := zeus_fordelning_prova_poster(p_poster);
    if v_summa > zeus_boardos_tal('boardos.manadstak_sek') then
      raise exception 'zeus_spärr: den ändrade fördelningen (% kr) är större än månadens tak', v_summa;
    end if;
  elsif p_poster is not null then
    raise exception 'zeus_spärr: poster anges bara när boarden ändrar förslaget';
  end if;
  insert into zeus_fordelning_beslut (forslag_id, beslut, poster, motivering)
  values (p_forslag, p_beslut, p_poster, p_motivering) returning id into v_id;
  return v_id;
end $$;

create or replace function zeus_budget_begar(p_belopp numeric, p_motivering text, p_forslag uuid default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_max numeric := (zeus_installning('fordelning.begaran_max_sek') #>> '{}')::numeric;
  v_id uuid;
begin
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: bara boarden (molnexekveraren) begär mer pengar';
  end if;
  if p_belopp is null or p_belopp <= 0 or p_belopp = 'NaN'::numeric or p_belopp > v_max then
    raise exception 'zeus_spärr: beloppet måste vara över 0 och högst % kr', v_max;
  end if;
  begin
    insert into zeus_budgetbegaran (manad, begart_sek, motivering, forslag_id)
    values (zeus_manad_nu(), round(p_belopp, 2), p_motivering, p_forslag) returning id into v_id;
  exception when unique_violation then
    raise exception 'zeus_spärr: det finns redan en öppen begäran den här månaden';
  end;
  return v_id;
end $$;

create or replace function zeus_fordelning_utfall_spara(p_forslag uuid, p_project uuid, p_forbrukat numeric, p_intakt numeric, p_leveranser integer)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: bara molnexekveraren mäter utfall';
  end if;
  insert into zeus_fordelning_utfall (forslag_id, project_id, forbrukat_sek, intakt_sek, leveranser)
  values (p_forslag, p_project, p_forbrukat, p_intakt, p_leveranser)
  on conflict (forslag_id, project_id) do update
    set forbrukat_sek = excluded.forbrukat_sek, intakt_sek = excluded.intakt_sek,
        leveranser = excluded.leveranser, matt_at = now();
end $$;

revoke all on function zeus_fordelning_spara_forslag(jsonb, text, text) from public, anon, authenticated;
revoke all on function zeus_fordelning_besluta(uuid, text, jsonb, text) from public, anon, authenticated;
revoke all on function zeus_budget_begar(numeric, text, uuid) from public, anon, authenticated;
revoke all on function zeus_fordelning_utfall_spara(uuid, uuid, numeric, numeric, integer) from public, anon, authenticated;
grant execute on function zeus_fordelning_spara_forslag(jsonb, text, text) to service_role;
grant execute on function zeus_fordelning_besluta(uuid, text, jsonb, text) to service_role;
grant execute on function zeus_budget_begar(numeric, text, uuid) to service_role;
grant execute on function zeus_fordelning_utfall_spara(uuid, uuid, numeric, numeric, integer) to service_role;

-- ================================================================ ägaren (Kommandobryggan)

-- 0 kr är ett avslag. Bara den här månadens begäran kan beviljas.
create or replace function zeus_budget_besluta(p_id uuid, p_beviljat numeric, p_kommentar text default null)
returns void language plpgsql security definer set search_path = public as $$
declare b zeus_budgetbegaran;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren beviljar mer pengar';
  end if;
  select * into b from zeus_budgetbegaran where id = p_id for update;
  if not found or b.status <> 'vantar' then
    raise exception 'zeus_spärr: begäran finns inte eller är redan beslutad';
  end if;
  if b.manad <> zeus_manad_nu() then
    raise exception 'zeus_spärr: begäran gällde en tidigare månad';
  end if;
  if p_beviljat is null or p_beviljat < 0 or p_beviljat = 'NaN'::numeric or p_beviljat > b.begart_sek then
    raise exception 'zeus_spärr: beviljat belopp måste vara mellan 0 och det begärda (% kr)', b.begart_sek;
  end if;
  update zeus_budgetbegaran
     set status = case when p_beviljat = 0 then 'avslagen' else 'beviljad' end,
         beviljat_sek = round(p_beviljat, 2), ursprungligt_beviljat_sek = round(p_beviljat, 2),
         kommentar = p_kommentar, beslutad_at = now()
   where id = p_id;
end $$;

-- Sänker ett beviljat belopp. Taket får inte hamna under det som redan är förbrukat och reserverat.
create or replace function zeus_budget_sank(p_id uuid, p_nytt numeric, p_kommentar text default null)
returns void language plpgsql security definer set search_path = public as $$
declare b zeus_budgetbegaran; v_tak_efter numeric;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren sänker ett beviljat belopp';
  end if;
  perform zeus_budget_globalt_lasa();
  select * into b from zeus_budgetbegaran where id = p_id for update;
  if not found or b.status not in ('beviljad', 'sankt') or b.manad <> zeus_manad_nu() then
    raise exception 'zeus_spärr: bara ett beviljat belopp den här månaden kan sänkas';
  end if;
  if p_nytt is null or p_nytt < 0 or p_nytt = 'NaN'::numeric or p_nytt >= b.beviljat_sek then
    raise exception 'zeus_spärr: det nya beloppet måste vara lägre än % kr och minst 0', b.beviljat_sek;
  end if;
  v_tak_efter := zeus_boardos_tal('boardos.manadstak_sek') - b.beviljat_sek + p_nytt;
  if v_tak_efter < zeus_budget_global_total() then
    raise exception 'zeus_spärr: taket skulle hamna under det som redan är förbrukat (% kr)', round(zeus_budget_global_total());
  end if;
  update zeus_budgetbegaran
     set status = 'sankt', beviljat_sek = round(p_nytt, 2),
         kommentar = coalesce(p_kommentar, kommentar), beslutad_at = now()
   where id = p_id;
end $$;

revoke all on function zeus_budget_besluta(uuid, numeric, text) from public, anon;
revoke all on function zeus_budget_sank(uuid, numeric, text) from public, anon;
grant execute on function zeus_budget_besluta(uuid, numeric, text) to authenticated;
grant execute on function zeus_budget_sank(uuid, numeric, text) to authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_fordelning();  Allt rullas tillbaka.
create or replace function zeus_selftest_fordelning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan_claims text := '{"role":"authenticated","email":"nagon@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  motiv text := 'Prov: två projekt har verifierad efterfrågan och behöver mer bygge denna månad.';
  r_lage text; r_godkand boolean; r_veto text; r_okant text; r_dubbel text; r_annan text; r_over text;
  r_tak_fore numeric; r_tak_efter numeric; r_hojning text; r_sank numeric; r_forra numeric; r_max text;
  f1 uuid; f2 uuid; b1 uuid;
begin
  begin
    -- Fast utgångsläge: grundtak över det som redan är förbrukat (så att sänkningen i provet är
    -- tillåten oavsett månadens förbrukning) och en skuggperiod som inte har gått ut.
    update zeus_installningar set varde = to_jsonb(greatest(1000, ceil(zeus_budget_global_total()) + 100)::integer)
     where nyckel = 'boardos.manadstak_sek';
    update zeus_installningar set varde = '"skarp"' where nyckel = 'fordelning.lage';
    update zeus_installningar set varde = to_jsonb((current_date + 10)::text) where nyckel = 'fordelning.skugga_till';
    delete from zeus_budgetbegaran where manad = zeus_manad_nu();

    perform set_config('request.jwt.claims', agent_claims, true);
    f1 := zeus_fordelning_spara_forslag('[]'::jsonb, 'godkand', 'Prov: inget projekt får pengar den här månaden.');
    select lage into r_lage from zeus_fordelning_forslag where id = f1;
    perform zeus_fordelning_besluta(f1, 'godkand', null, 'Boarden godkänner provet.');
    r_godkand := exists (select 1 from zeus_fordelning_beslut where forslag_id = f1 and beslut = 'godkand');

    f2 := zeus_fordelning_spara_forslag('[]'::jsonb, 'avvisad', 'Prov: riskkontrollen sade nej till förslaget.');
    begin
      perform zeus_fordelning_besluta(f2, 'godkand', null, 'Boarden försöker godkänna ändå.');
      r_veto := 'boarden kunde köra över riskkontrollen';
    exception when others then r_veto := null;
    end;
    begin
      perform zeus_fordelning_spara_forslag(jsonb_build_array(jsonb_build_object(
        'project_id', gen_random_uuid(), 'belopp_sek', 10, 'motivering', 'Prov med okänt projekt.')), 'godkand', 'Prov: okänt projekt ska nekas.');
      r_okant := 'ett okänt projekt godtogs';
    exception when others then r_okant := null;
    end;

    b1 := zeus_budget_begar(100, motiv);
    begin
      perform zeus_budget_begar(50, motiv);
      r_dubbel := 'två öppna begäran godtogs';
    exception when others then r_dubbel := null;
    end;
    begin
      perform zeus_budget_begar(1000000, motiv);
      r_max := 'ett belopp över fordelning.begaran_max_sek godtogs';
    exception when others then r_max := null;
    end;

    perform set_config('request.jwt.claims', annan_claims, true);
    begin
      perform zeus_budget_besluta(b1, 50);
      r_annan := 'någon annan än ägaren kunde bevilja';
    exception when others then r_annan := null;
    end;

    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_budget_besluta(b1, 150);
      r_over := 'mer än det begärda beviljades';
    exception when others then r_over := null;
    end;
    r_tak_fore := zeus_boardos_tal('boardos.manadstak_sek');
    perform zeus_budget_besluta(b1, 60, 'Prov: beviljar mindre än begärt.');
    r_tak_efter := zeus_boardos_tal('boardos.manadstak_sek');
    begin
      perform zeus_budget_sank(b1, 80);
      r_hojning := 'en sänkning kunde höja beloppet';
    exception when others then r_hojning := null;
    end;
    perform zeus_budget_sank(b1, 20, 'Prov: sänker.');
    r_sank := zeus_boardos_tal('boardos.manadstak_sek');

    perform set_config('request.jwt.claims', '', true);
    insert into zeus_budgetbegaran (manad, begart_sek, motivering, status, beviljat_sek, ursprungligt_beviljat_sek, beslutad_at)
    values ((zeus_manad_nu() - interval '1 month')::date, 500, motiv, 'beviljad', 500, 500, now());
    r_forra := zeus_boardos_tal('boardos.manadstak_sek');

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next; return;
    end if;
  end;

  test := 'skuggläge gäller före skuggperiodens slut, även om inställningen säger skarp';
  ok := r_lage = 'skugga'; detalj := coalesce(r_lage, 'inget läge'); return next;
  test := 'boarden kan godkänna ett förslag som riskkontrollen godkänt';
  ok := coalesce(r_godkand, false); detalj := null; return next;
  test := 'riskkontrollens nej kan inte köras över';
  ok := r_veto is null; detalj := r_veto; return next;
  test := 'ett förslag med okänt projekt nekas';
  ok := r_okant is null; detalj := r_okant; return next;
  test := 'högst en öppen begäran per månad och högst begaran_max_sek';
  ok := r_dubbel is null and r_max is null; detalj := coalesce(r_dubbel, r_max); return next;
  test := 'bara ägaren beviljar, och aldrig mer än det begärda';
  ok := r_annan is null and r_over is null; detalj := coalesce(r_annan, r_over); return next;
  test := 'ett beviljat belopp höjer månadens tak';
  ok := r_tak_efter = r_tak_fore + 60; detalj := r_tak_fore || ' → ' || r_tak_efter; return next;
  test := 'ägaren kan sänka men inte höja via sänkning';
  ok := r_hojning is null and r_sank = r_tak_fore + 20; detalj := coalesce(r_hojning, 'tak ' || r_sank); return next;
  test := 'en tidigare månads beviljade belopp räknas inte';
  ok := r_forra = r_sank; detalj := 'tak ' || r_forra; return next;
  test := 'rättigheter: webbläsaren kan inte spara förslag, besluta som board eller begära pengar';
  ok := not has_function_privilege('authenticated', 'zeus_fordelning_spara_forslag(jsonb,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_fordelning_besluta(uuid,text,jsonb,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_budget_begar(numeric,text,uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_budget_besluta(uuid,numeric,text)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_budgetbegaran', 'insert')
    and not has_table_privilege('authenticated', 'zeus_budgetbegaran', 'update');
  detalj := case when ok then null else 'en rättighet är öppen' end; return next;
end $$;
revoke all on function zeus_selftest_fordelning() from public, anon, authenticated, service_role;
