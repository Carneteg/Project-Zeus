-- 083: Steg 3 och 5 (Tobias beslut 2026-10-17): sälja och ta betalt, och
-- annonsbudgeten.
--
--   Sälja      Edge Function stripe skapar produkt, pris och betallänk i
--              Stripe när projektets mandat har salja. Nyckeln (slaget stripe)
--              ligger i Vault. Betalningar kommer via Edge Function
--              stripe-webhook; signaturen prövas här i databasen mot en
--              hemlighet som bara databasen ser. En betalning blir en
--              verifierad intäkt i board_revenue, en återbetalning en negativ.
--              Zeus flyttar aldrig pengar: utbetalningar sköter Stripe till
--              Tobias konto, och återbetalningar gör Tobias.
--   Annonser   en annons bokförs mot annonsbudgeten i mandatet; summan kan
--              aldrig gå över budgeten. Köpet hos annonsplattformen kommer i
--              del B när Tobias har annonskonton.
--
-- Inga data tas bort eller skrivs över.

-- ================================================================ tabellerna

create table zeus_projekt_erbjudanden (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  namn text not null check (length(btrim(namn)) between 3 and 120),
  pris_sek numeric(10,2) not null check (pris_sek >= 5 and pris_sek <= 50000),
  stripe_produkt text not null check (stripe_produkt ~ '^prod_[A-Za-z0-9]+$'),
  stripe_pris text not null check (stripe_pris ~ '^price_[A-Za-z0-9]+$'),
  betallank_id text not null unique check (betallank_id ~ '^plink_[A-Za-z0-9]+$'),
  betallank text not null check (betallank ~ '^https://'),
  created_at timestamptz not null default now()
);
comment on table zeus_projekt_erbjudanden is
  'Det ett projekt säljer (083): Stripe-produkt, pris och betallänk. Skapas bara av Edge Function stripe inom mandatet salja.';

create table zeus_projekt_annonser (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id),
  plattform text not null check (plattform in ('google', 'meta', 'linkedin', 'tiktok', 'annan')),
  belopp_sek numeric(10,2) not null check (belopp_sek > 0),
  beskrivning text not null check (length(btrim(beskrivning)) between 10 and 1000),
  status text not null default 'bokad' check (status in ('bokad', 'kopt')),
  task_id uuid references agent_tasks (id),
  created_at timestamptz not null default now()
);
comment on table zeus_projekt_annonser is
  'Annonser mot projektets annonsbudget (083). Summan kan aldrig gå över budget_annonser_sek; köpet hos plattformen kommer i del B.';

-- Stripes webhook-endpoint (id) hos leverantören; bara service_role.
create table zeus_stripe_lage (
  nyckel text primary key check (nyckel in ('webhook')),
  varde text not null check (length(varde) between 1 and 200),
  updated_at timestamptz not null default now()
);

create unique index board_revenue_stripe_kalla on board_revenue (source) where source like 'stripe:%';

create or replace function zeus_forsaljning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.salj_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % ändras bara av databasens funktioner', tg_table_name;
  end if;
  if tg_table_name = 'zeus_projekt_erbjudanden' and tg_op = 'UPDATE' then
    raise exception 'zeus_spärr: ett erbjudande ändras aldrig; skapa ett nytt';
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_forsaljning_guard before insert or update or delete on zeus_projekt_erbjudanden
  for each row execute function zeus_forsaljning_guard();
create trigger zeus_forsaljning_guard before insert or update or delete on zeus_projekt_annonser
  for each row execute function zeus_forsaljning_guard();
create trigger zeus_forsaljning_guard before insert or update or delete on zeus_stripe_lage
  for each row execute function zeus_forsaljning_guard();

-- ================================================================ Stripe

-- Vad Edge Function stripe behöver för ett projektuppdrag med salja.
create or replace function zeus_stripe_lage_for(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'salja') then
    raise exception 'zeus_spärr: projektet saknar salja i mandatet eller är inte aktivt';
  end if;
  if (select count(*) from zeus_projekt_erbjudanden where project_id = t.projekt_id) >= 5 then
    raise exception 'zeus_spärr: projektet har redan fem erbjudanden';
  end if;
  return jsonb_build_object('projekt_id', t.projekt_id, 'slug', (select slug from board_projects where id = t.projekt_id),
                            'webhook', (select varde from zeus_stripe_lage where nyckel = 'webhook'));
end $$;

create or replace function zeus_projekt_erbjudande_spara(p_task uuid, p_namn text, p_pris_sek numeric, p_produkt text,
                                                         p_pris text, p_lank_id text, p_lank text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
  v_id uuid;
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'salja') then
    raise exception 'zeus_spärr: projektet saknar salja i mandatet eller är inte aktivt';
  end if;
  perform set_config('zeus.salj_fn', '1', true);
  insert into zeus_projekt_erbjudanden (project_id, namn, pris_sek, stripe_produkt, stripe_pris, betallank_id, betallank)
  values (t.projekt_id, btrim(p_namn), p_pris_sek, p_produkt, p_pris, p_lank_id, p_lank)
  returning id into v_id;
  perform set_config('zeus.salj_fn', '', true);
  return jsonb_build_object('erbjudande_id', v_id, 'betallank', p_lank);
end $$;

-- Edge Function stripe har skapat webhook-endpointen och fått hemligheten:
-- den sparas i Vault och lämnar sedan aldrig databasen.
create or replace function zeus_stripe_webhook_registrera(p_endpoint text, p_hemlighet text)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_id uuid := (select id from vault.secrets where name = 'zeus/stripe/webhook');
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function stripe registrerar webhooken';
  end if;
  if coalesce(p_hemlighet, '') !~ '^whsec_[A-Za-z0-9]+$' then
    raise exception 'zeus_spärr: det är inte en Stripe-webhookhemlighet';
  end if;
  if v_id is null then
    perform vault.create_secret(p_hemlighet, 'zeus/stripe/webhook', 'Stripes signeringshemlighet för webhooken (083).');
  else
    perform vault.update_secret(v_id, p_hemlighet);
  end if;
  perform set_config('zeus.salj_fn', '1', true);
  insert into zeus_stripe_lage (nyckel, varde) values ('webhook', p_endpoint)
  on conflict (nyckel) do update set varde = excluded.varde, updated_at = now();
  perform set_config('zeus.salj_fn', '', true);
end $$;

-- En händelse från Stripe: signaturen (Stripe-Signature, t=...,v1=...)
-- prövas mot hemligheten i Vault, högst fem minuter gammal. Betalning blir
-- verifierad intäkt (stripe_object_id = betalningens payment_intent),
-- återbetalning negativ och kopplas via samma payment_intent. Samma händelse räknas en gång.
create or replace function zeus_stripe_handelse(p_signatur text, p_payload text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  hemlighet text := (select decrypted_secret from vault.decrypted_secrets where name = 'zeus/stripe/webhook');
  ts text := substring(coalesce(p_signatur, '') from 't=([0-9]+)');
  v1 text[];
  vantat text;
  e jsonb;
  o jsonb;
  erb zeus_projekt_erbjudanden;
  belopp numeric;
  n int;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function stripe-webhook tar emot händelser';
  end if;
  if hemlighet is null or ts is null then
    raise exception 'zeus_spärr: händelsen saknar giltig signatur';
  end if;
  if abs(extract(epoch from now()) - ts::bigint) > 300 then
    raise exception 'zeus_spärr: händelsen saknar giltig signatur (för gammal)';
  end if;
  vantat := encode(extensions.hmac(convert_to(ts || '.' || p_payload, 'UTF8'), convert_to(hemlighet, 'UTF8'), 'sha256'), 'hex');
  select array_agg(m[1]) into v1 from regexp_matches(p_signatur, 'v1=([0-9a-f]{64})', 'g') m;
  if v1 is null or not (vantat = any(v1)) then
    raise exception 'zeus_spärr: händelsen saknar giltig signatur';
  end if;
  e := p_payload::jsonb;
  o := e #> '{data,object}';
  if e ->> 'type' = 'checkout.session.completed' and o ->> 'payment_status' = 'paid' then
    select * into erb from zeus_projekt_erbjudanden where betallank_id = o ->> 'payment_link';
    if erb.id is null then
      return jsonb_build_object('hanterad', false, 'orsak', 'okänd betallänk');
    end if;
    if lower(coalesce(o ->> 'currency', '')) <> 'sek' then
      return jsonb_build_object('hanterad', false, 'orsak', 'annan valuta än SEK');
    end if;
    belopp := (o ->> 'amount_total')::numeric / 100;
    insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
    values (erb.project_id, belopp, 'verifierad', 'stripe:' || (o ->> 'id'), coalesce(o ->> 'payment_intent', o ->> 'id'))
    on conflict do nothing;
    get diagnostics n = row_count;
    return jsonb_build_object('hanterad', true, 'ny', n > 0, 'belopp_sek', belopp);
  elsif e ->> 'type' = 'charge.refunded' and lower(coalesce(o ->> 'currency', '')) = 'sek' then
    select r.project_id into erb.project_id from board_revenue r
     where r.source like 'stripe:cs_%' and r.stripe_object_id = o ->> 'payment_intent'
     limit 1;
    if erb.project_id is null then
      return jsonb_build_object('hanterad', false, 'orsak', 'återbetalningen hör inte till en känd betalning');
    end if;
    belopp := -(o ->> 'amount_refunded')::numeric / 100;
    insert into board_revenue (project_id, amount_sek, kind, source, stripe_object_id)
    values (erb.project_id, belopp, 'verifierad', 'stripe:aterbetalning:' || (o ->> 'id'), o ->> 'id')
    on conflict do nothing;
    return jsonb_build_object('hanterad', true, 'belopp_sek', belopp);
  end if;
  return jsonb_build_object('hanterad', false, 'handelse', e ->> 'type');
end $$;

-- ================================================================ annonser

create or replace function zeus_projekt_annons_boka(p_task uuid, p_plattform text, p_belopp_sek numeric, p_beskrivning text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
  budget numeric;
  bokat numeric;
  v_id uuid;
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'annonser') then
    raise exception 'zeus_spärr: projektet saknar annonser i mandatet eller är inte aktivt';
  end if;
  select budget_annonser_sek into budget from zeus_projektmandat where project_id = t.projekt_id for update;
  select coalesce(sum(belopp_sek), 0) into bokat from zeus_projekt_annonser where project_id = t.projekt_id;
  if coalesce(p_belopp_sek, 0) <= 0 or bokat + p_belopp_sek > budget then
    raise exception 'zeus_spärr: annonsen (% kr) får inte plats i annonsbudgeten (% av % kr bokat)', p_belopp_sek, bokat, budget;
  end if;
  perform set_config('zeus.salj_fn', '1', true);
  insert into zeus_projekt_annonser (project_id, plattform, belopp_sek, beskrivning, task_id)
  values (t.projekt_id, p_plattform, p_belopp_sek, btrim(p_beskrivning), t.id)
  returning id into v_id;
  perform set_config('zeus.salj_fn', '', true);
  return jsonb_build_object('annons_id', v_id, 'kvar_sek', budget - bokat - p_belopp_sek);
end $$;

-- ================================================================ uppföljningen visar försäljning och annonser

create or replace view zeus_projekt_drift with (security_invoker = true) as
select p.id as project_id, p.name as projekt, p.slug, p.status as projekt_status, p.phase,
       b.status as bygg_status, b.url, b.publicerad_at, b.klar_at, b.sammanfattning,
       m.mandat, m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.budget_utskick_sek,
       round(zeus_projekt_forbrukat(p.id), 2) as forbrukat_bygge_sek,
       coalesce((select sum(e.kostnad_sek) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
                 join zeus_utskick_kampanjer k on k.id = x.kampanj_id where k.project_id = p.id), 0) as forbrukat_utskick_sek,
       coalesce((select sum(r.amount_sek) from board_revenue r where r.project_id = p.id and r.kind = 'verifierad'), 0) as intakt_verifierad_sek,
       i.kort ->> 'stoppvillkor' as stoppvillkor,
       (select max(t.created_at) from agent_tasks t where t.projekt_id = p.id) as senaste_uppdrag,
       m.godkand_at,
       coalesce((select sum(a.belopp_sek) from zeus_projekt_annonser a where a.project_id = p.id), 0) as bokat_annonser_sek,
       (select count(*) from zeus_projekt_erbjudanden e where e.project_id = p.id) as erbjudanden
from board_projects p
join zeus_projektmandat m on m.project_id = p.id
join zeus_ideer i on i.id = m.ide_id
left join zeus_projektbyggen b on b.project_id = p.id;

-- ================================================================ RLS och rättigheter

alter table zeus_projekt_erbjudanden enable row level security;
alter table zeus_projekt_annonser enable row level security;
alter table zeus_stripe_lage enable row level security;
create policy zeus_projekt_erbjudanden_agare on zeus_projekt_erbjudanden for select to authenticated using (public.is_admin());
create policy zeus_projekt_annonser_agare on zeus_projekt_annonser for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_erbjudanden, zeus_projekt_annonser, zeus_stripe_lage from anon, authenticated, service_role;
grant select on zeus_projekt_erbjudanden, zeus_projekt_annonser to authenticated, service_role;
grant select on zeus_stripe_lage to service_role;
revoke all on zeus_projekt_drift from anon, service_role;
revoke insert, update, delete, truncate, references, trigger on zeus_projekt_drift from authenticated;

revoke execute on function zeus_forsaljning_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_stripe_lage_for(uuid) from public, anon, authenticated;
grant execute on function zeus_stripe_lage_for(uuid) to service_role;
revoke execute on function zeus_projekt_erbjudande_spara(uuid, text, numeric, text, text, text, text) from public, anon, authenticated;
grant execute on function zeus_projekt_erbjudande_spara(uuid, text, numeric, text, text, text, text) to service_role;
revoke execute on function zeus_stripe_webhook_registrera(text, text) from public, anon, authenticated;
grant execute on function zeus_stripe_webhook_registrera(text, text) to service_role;
revoke execute on function zeus_stripe_handelse(text, text) from public, anon, authenticated;
grant execute on function zeus_stripe_handelse(text, text) to service_role;
revoke execute on function zeus_projekt_annons_boka(uuid, text, numeric, text) from public, anon, authenticated;
grant execute on function zeus_projekt_annons_boka(uuid, text, numeric, text) to service_role;
