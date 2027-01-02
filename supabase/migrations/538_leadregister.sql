-- 538: leadregistret, första delen av mottagningen av leads (ägarbeslut 2026-12-30).
--
-- Ett lead är någon som själv har hört av sig om en produkt och lämnat en kontaktväg. 538 lägger till registret och inget
-- annat: inget formulär, ingen mejl, ingen modell. Inget projekt tar emot något vid installationen, och ingen API-roll får
-- köra funktionerna. Formuläret, mejlen och ägarens sida får sin körrätt i de migrationer som bygger dem.
--
--   zeus_lead_projekt     läge per projekt (stangt, prov, oppet), säljpaus och det som måste finnas före öppning.
--   zeus_lead             ett lead: kontaktuppgifter, samtycke, överlämning, spärrsignaler och utfall.
--   zeus_lead_meddelande  det personen har skrivit och det som skrivs till personen, med fält för ägarens godkännande.
--   zeus_lead_handelse    vad som har hänt, som fasta koder. Aldrig namn, adress eller text.
--
-- Regler som databasen håller:
--   1. Leadets namn, adress och text finns bara i zeus_lead och zeus_lead_meddelande. Notisen till ägaren är en fast text, och
--      varje fel är en fast kod, så att inget av det hamnar i en annan tabell eller i loggen.
--   2. Stängt projekt som aldrig har varit öppet tar inte emot något. Prov tar bara emot adresser som ägaren har lagt in.
--      Har projektet varit öppet tas leads alltid emot, även vid paus, nödstopp och stängning, så att en begäran om radering
--      inte försvinner.
--   3. Öppet läge kräver ansvarig, integritetssida, granskade leverantörer och kvittotext. Bara ägaren ändrar läget.
--   4. Radering och gallring tar bort namn, adress, text och samtyckestext. Kvar blir datum, projekt, utfall och koder. Ett
--      meddelande som levereras en gång till efter raderingen återskapar inte leadet.
--   5. Gallringen tar leads utan köp vars senaste kontakt är mer än sex månader gammal, räknat i svenska datum. Den väntar
--      under nödstopp och tar igen det efteråt.
--
-- Fyra tabeller, åtta funktioner, ett självtest och ett dagligt jobb. Ingen befintlig funktion eller tabell ändras.
-- Kräver 077 (spärrlistan), 431 och 476 (ägarens notiser). Kör i en transaktion.
-- Återställning: supabase/rollback/538_leadregister.sql. Prov: tests/db/leadregister_538.sql.

do $sparr538$
begin
  if to_regclass('public.zeus_lead') is not null then
    raise exception '538: redan installerad';
  end if;
  if to_regprocedure('public.zeus_sparra(text,text)') is null or to_regprocedure('public.zeus_notis_476(uuid,text,text)') is null then
    raise exception '538: kräver 077, 431 och 476';
  end if;
end $sparr538$;

create table public.zeus_lead_projekt (
  project_id uuid primary key references public.board_projects(id),
  lage text not null default 'stangt' check (lage in ('stangt', 'prov', 'oppet')),
  forst_oppnad_at timestamptz,
  saljpaus_at timestamptz,
  ansvarig text check (length(btrim(ansvarig)) between 3 and 300),
  integritet_url text check (integritet_url ~ '^https://[^\s]{4,}$' and length(integritet_url) <= 300),
  leverantorer text[] check (cardinality(leverantorer) between 1 and 10 and array_position(leverantorer, null) is null
                                                            and array_position(leverantorer, '') is null),
  kvittotext text check (length(btrim(kvittotext)) between 20 and 2000),
  provadresser text[] not null default '{}' check (cardinality(provadresser) <= 10 and array_position(provadresser, null) is null),
  uppdaterad_at timestamptz not null default now(),
  check (lage <> 'oppet' or forst_oppnad_at is not null),
  -- Ett projekt som har varit öppet tar emot även som stängt, så uppgifterna måste finnas kvar.
  check (forst_oppnad_at is null or (ansvarig is not null and integritet_url is not null and leverantorer is not null and kvittotext is not null))
);
comment on table public.zeus_lead_projekt is
  '538: läge och förutsättningar för leads per projekt. Öppet läge kräver ansvarig, integritetssida, leverantörer och kvittotext.';

create table public.zeus_lead (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.zeus_lead_projekt(project_id),
  prov boolean not null,
  kalla text not null check (kalla in ('formular', 'mejl')),
  typ text not null check (typ in ('forening', 'foretag', 'privat', 'okand')),
  namn text,
  epost text,
  samtycke_text text,
  samtycke_at timestamptz,
  overlamnad_at timestamptz,
  nej_at timestamptz,
  klagomal_at timestamptz,
  studs_at timestamptz,
  utfall text check (utfall in ('kopt', 'nej', 'inget_svar', 'skrap')),
  utfall_at timestamptz,
  created_at timestamptz not null default now(),
  senaste_kontakt_at timestamptz not null default now(),
  avidentifierad_at timestamptz,
  avidentifierad_orsak text check (avidentifierad_orsak in ('begaran', 'gallring')),
  unique (id, project_id),
  check ((utfall is null) = (utfall_at is null)),
  check ((avidentifierad_at is null) = (avidentifierad_orsak is null)),
  check ((avidentifierad_at is null and epost is not null and (samtycke_text is null) = (samtycke_at is null))
         or (avidentifierad_at is not null and namn is null and epost is null and samtycke_text is null))
);
create index zeus_lead_gallras on public.zeus_lead (senaste_kontakt_at) where avidentifierad_at is null;
create index zeus_lead_per_projekt on public.zeus_lead (project_id, created_at desc);
comment on table public.zeus_lead is
  '538: personer som själva har hört av sig. Personuppgifter: bara ägaren läser. Gallras sex månader efter senaste kontakten.';

create table public.zeus_lead_meddelande (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null,
  project_id uuid not null,
  riktning text not null check (riktning in ('in', 'ut')),
  text text not null,
  status text not null check (status in ('mottaget', 'utkast', 'godkant', 'skickat', 'stoppat', 'oklart')),
  godkand_at timestamptz,
  godkand_text_sha256 text check (godkand_text_sha256 ~ '^[0-9a-f]{64}$'),
  godkand_mottagare_sha256 text check (godkand_mottagare_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  foreign key (lead_id, project_id) references public.zeus_lead (id, project_id),
  check ((riktning = 'in') = (status = 'mottaget')),
  check ((godkand_at is null) = (godkand_text_sha256 is null) and (godkand_at is null) = (godkand_mottagare_sha256 is null)),
  check (status not in ('godkant', 'skickat', 'oklart') or godkand_at is not null)
);
create index zeus_lead_meddelande_lead on public.zeus_lead_meddelande (lead_id, created_at);
comment on table public.zeus_lead_meddelande is
  '538: texten i dialogen med ett lead. Personuppgifter: bara ägaren läser. Raderas helt när leadet avidentifieras.';

create table public.zeus_lead_handelse (
  id bigint generated always as identity primary key,
  lead_id uuid not null,
  project_id uuid not null,
  handelse text not null check (handelse in ('mottaget', 'utfall', 'avidentifierat')),
  ref_sha256 text check (ref_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  foreign key (lead_id, project_id) references public.zeus_lead (id, project_id),
  check ((handelse = 'mottaget') = (ref_sha256 is not null))
);
create unique index zeus_lead_handelse_en_gang on public.zeus_lead_handelse (project_id, ref_sha256) where ref_sha256 is not null;
create index zeus_lead_handelse_lead on public.zeus_lead_handelse (lead_id);
comment on table public.zeus_lead_handelse is
  '538: händelser för ett lead som fasta koder. ref_sha256 är kontrollvärdet av leveransens slumpade id, så att samma leverans räknas en gång.';

do $rls538$
declare t text;
begin
  foreach t in array array['zeus_lead_projekt', 'zeus_lead', 'zeus_lead_meddelande', 'zeus_lead_handelse'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from public, anon, authenticated, service_role', t);
    execute format('grant select on table public.%I to authenticated', t);
  end loop;
  revoke all on sequence public.zeus_lead_handelse_id_seq from public, anon, authenticated, service_role;
end $rls538$;
-- Utskrivna en och en: förprovet scripts/advisors_kontrakt.py ser inte policyer som skapas i en slinga.
create policy zeus_lead_projekt_agare on public.zeus_lead_projekt for select to authenticated using (public.is_admin());
create policy zeus_lead_agare on public.zeus_lead for select to authenticated using (public.is_admin());
create policy zeus_lead_meddelande_agare on public.zeus_lead_meddelande for select to authenticated using (public.is_admin());
create policy zeus_lead_handelse_agare on public.zeus_lead_handelse for select to authenticated using (public.is_admin());

-- Det som måste finnas före öppning. Hela raden skrivs; null tar bort ett värde, utom när projektet har
-- öppnats, då tabellen nekar.
create function public.zeus_lead_uppgifter_538(p_project uuid, p_ansvarig text, p_integritet_url text, p_leverantorer text[],
                                               p_kvittotext text, p_provadresser text[]) returns void
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_prov text[];
  v_lev text[];
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: 538: bara_agaren';
  end if;
  if not exists (select 1 from board_projects where id = p_project) then
    raise exception 'zeus_spärr: 538: okant_projekt';
  end if;
  if p_leverantorer is not null then
    select coalesce(array_agg(btrim(x)), '{}') into v_lev from unnest(p_leverantorer) x;
  end if;
  select coalesce(array_agg(distinct lower(btrim(a))), '{}') into v_prov from unnest(p_provadresser) a;
  if exists (select 1 from unnest(v_prov) a where a is null or length(a) > 254 or a !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$') then
    raise exception 'zeus_spärr: 538: ogiltig_provadress';
  end if;
  begin
    insert into zeus_lead_projekt as l (project_id, ansvarig, integritet_url, leverantorer, kvittotext, provadresser)
    values (p_project, p_ansvarig, p_integritet_url, v_lev, p_kvittotext, v_prov)
    on conflict (project_id) do update set ansvarig = excluded.ansvarig, integritet_url = excluded.integritet_url,
      leverantorer = excluded.leverantorer, kvittotext = excluded.kvittotext, provadresser = excluded.provadresser, uppdaterad_at = now();
  exception when others then
    raise exception 'zeus_spärr: 538: ogiltiga_uppgifter (%)', sqlstate;
  end;
end $fn$;

create function public.zeus_lead_lage_538(p_project uuid, p_lage text) returns text
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  l zeus_lead_projekt;
  v_saknas text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: 538: bara_agaren';
  end if;
  if p_lage is null or p_lage not in ('stangt', 'prov', 'oppet') then
    raise exception 'zeus_spärr: 538: okant_lage';
  end if;
  select * into l from zeus_lead_projekt where project_id = p_project for update;
  if l.project_id is null then
    raise exception 'zeus_spärr: 538: uppgifter_saknas';
  end if;
  if p_lage = 'oppet' then
    v_saknas := concat_ws(',', case when l.ansvarig is null then 'ansvarig' end, case when l.integritet_url is null then 'integritet' end,
                          case when l.leverantorer is null then 'leverantorer' end, case when l.kvittotext is null then 'kvittotext' end);
    if v_saknas <> '' then
      raise exception 'zeus_spärr: 538: saknas: %', v_saknas;
    end if;
  end if;
  -- Ett öppnat projekt fortsätter ta emot alla, så det kan inte gå tillbaka till provets adresslista.
  if p_lage = 'prov' and l.forst_oppnad_at is not null then
    raise exception 'zeus_spärr: 538: redan_oppnat';
  end if;
  update zeus_lead_projekt set lage = p_lage, uppdaterad_at = now(),
         forst_oppnad_at = case when p_lage = 'oppet' then coalesce(forst_oppnad_at, now()) else forst_oppnad_at end
   where project_id = p_project;
  return p_lage;
end $fn$;

-- Säljpaus stoppar utskick, aldrig mottagning. Kön som läser fältet kommer i nästa del.
create function public.zeus_lead_saljpaus_538(p_project uuid, p_paus boolean) returns void
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: 538: bara_agaren';
  end if;
  update zeus_lead_projekt set saljpaus_at = case when p_paus then coalesce(saljpaus_at, now()) end, uppdaterad_at = now()
   where project_id = p_project and p_paus is not null;
  if not found then
    raise exception 'zeus_spärr: 538: uppgifter_saknas';
  end if;
end $fn$;

-- Tar emot ett meddelande. p_lead anges när det är ett svar i en befintlig dialog och måste då höra till samma projekt och
-- samma avsändare. p_ref är leveransens id från formuläret eller mejltjänsten. Svaret innehåller bara id och fasta koder.
-- Allt prövas före skrivningen, och ett oväntat fel byts mot en fast kod, så att ingen rad med innehåll hamnar i loggen.
-- Den som får körrätt måste anropa med bundna värden: databasen loggar hela satsen vid fel, och då följer inskrivna värden med.
create function public.zeus_lead_ta_emot_538(p_project uuid, p_kalla text, p_ref text, p_namn text, p_epost text, p_typ text,
                                             p_text text, p_samtycke_text text default null, p_lead uuid default null) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  l zeus_lead_projekt;
  d zeus_lead;
  v_epost text := lower(btrim(p_epost));
  v_namn text := nullif(btrim(p_namn), '');
  v_samtycke text := nullif(btrim(p_samtycke_text), '');
  v_ref text;
  v_lead uuid;
  v_kod text;
  v_marke text := current_setting('zeus.produktforslag_fn', true);
begin
  select * into l from zeus_lead_projekt where project_id = p_project for share;
  v_kod := case
    when l.project_id is null or (l.lage = 'stangt' and l.forst_oppnad_at is null) then 'stangt'
    when p_kalla is null or p_kalla not in ('formular', 'mejl') then 'okand_kalla'
    when p_typ is null or p_typ not in ('forening', 'foretag', 'privat', 'okand') then 'okand_typ'
    when p_ref is null or p_ref !~ '^[A-Za-z0-9_-]{16,200}$' then 'ogiltigt_id'
    when v_epost is null or length(v_epost) > 254 or v_epost !~ '^[^@\s<>,;]+@[^@\s<>,;]+\.[^@\s<>,;.]{2,}$' then 'ogiltig_adress'
    when length(v_namn) > 100 then 'for_langt_namn'
    when p_text is null or btrim(p_text, E' \t\r\n') = '' then 'tom_text'
    when length(p_text) > 5000 then 'for_lang_text'
    when length(v_samtycke) > 500 then 'for_lang_samtyckestext'
    when l.lage = 'prov' and not v_epost = any(l.provadresser) then 'inte_provadress' end;
  if v_kod is not null then
    raise exception 'zeus_spärr: 538: %', v_kod;
  end if;
  v_ref := encode(sha256(convert_to(p_ref, 'UTF8')), 'hex');
  perform pg_advisory_xact_lock(538, hashtext(p_project::text || v_ref));
  select lead_id into v_lead from zeus_lead_handelse where project_id = p_project and ref_sha256 = v_ref;
  if found then
    return jsonb_build_object('lead', v_lead, 'nytt', false);
  end if;
  if p_lead is not null then
    select * into d from zeus_lead where id = p_lead and project_id = p_project for update;
    if d.id is null or d.avidentifierad_at is not null or d.epost is distinct from v_epost then
      raise exception 'zeus_spärr: 538: okand_dialog';
    end if;
  end if;
  begin
    if d.id is null then
      insert into zeus_lead (project_id, prov, kalla, typ, namn, epost, samtycke_text, samtycke_at)
      values (p_project, l.lage = 'prov', p_kalla, p_typ, v_namn, v_epost, v_samtycke, case when v_samtycke is not null then now() end)
      returning id into v_lead;
    else
      v_lead := d.id;
      update zeus_lead set senaste_kontakt_at = now(), samtycke_text = coalesce(v_samtycke, samtycke_text),
             samtycke_at = case when v_samtycke is not null then now() else samtycke_at end where id = v_lead;
    end if;
    insert into zeus_lead_meddelande (lead_id, project_id, riktning, text, status) values (v_lead, p_project, 'in', p_text, 'mottaget');
    insert into zeus_lead_handelse (lead_id, project_id, handelse, ref_sha256) values (v_lead, p_project, 'mottaget', v_ref);
    -- En oläst notis per projekt räcker. Den säger bara att något väntar.
    if not exists (select 1 from zeus_agarnotis where project_id = p_project and typ = 'vakt' and text = 'Ett lead väntar på dig' and last_at is null) then
      perform set_config('zeus.produktforslag_fn', '1', true);
      insert into zeus_agarnotis (project_id, typ, text, ref_id) values (p_project, 'vakt', 'Ett lead väntar på dig', v_lead);
      perform set_config('zeus.produktforslag_fn', coalesce(v_marke, ''), true);
    end if;
  exception when others then
    raise exception 'zeus_spärr: 538: kunde_inte_sparas (%)', sqlstate;
  end;
  return jsonb_build_object('lead', v_lead, 'nytt', d.id is null);
end $fn$;

create function public.zeus_lead_utfall_538(p_project uuid, p_lead uuid, p_utfall text) returns void
language plpgsql security definer set search_path = public, pg_temp as $fn$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: 538: bara_agaren';
  end if;
  if p_utfall is null or p_utfall not in ('kopt', 'nej', 'inget_svar', 'skrap') then
    raise exception 'zeus_spärr: 538: okant_utfall';
  end if;
  update zeus_lead set utfall = p_utfall, utfall_at = now(), nej_at = case when p_utfall = 'nej' then coalesce(nej_at, now()) else nej_at end
   where id = p_lead and project_id = p_project and avidentifierad_at is null;
  if not found then
    raise exception 'zeus_spärr: 538: okant_lead';
  end if;
  insert into zeus_lead_handelse (lead_id, project_id, handelse) values (p_lead, p_project, 'utfall');
end $fn$;

-- Det enda stället som tar bort innehåll. Används av raderingen och gallringen. Falskt om leadet redan är avidentifierat.
create function public.zeus_lead_avidentifiera_538(p_lead uuid, p_orsak text) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_project uuid;
  v_epost text;
begin
  select project_id, epost into v_project, v_epost from zeus_lead where id = p_lead and avidentifierad_at is null for update;
  if not found then
    return false;
  end if;
  update zeus_lead set namn = null, epost = null, samtycke_text = null, avidentifierad_at = now(), avidentifierad_orsak = p_orsak
   where id = p_lead;
  update zeus_lead_projekt set provadresser = array_remove(provadresser, v_epost) where project_id = v_project and v_epost = any(provadresser);
  delete from zeus_lead_meddelande where lead_id = p_lead;
  insert into zeus_lead_handelse (lead_id, project_id, handelse) values (p_lead, v_project, 'avidentifierat');
  return true;
end $fn$;

-- Radering på personens begäran: alla leads i projektet med samma adress, inte bara det som pekas ut. Svaret är antalet. Med p_sparra läggs adressen först på den gemensamma spärrlistan, som bara sparar ett kontrollvärde.
create function public.zeus_lead_radera_538(p_project uuid, p_lead uuid, p_sparra boolean default false) returns int
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  d zeus_lead;
  r record;
  n int := 0;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: 538: bara_agaren';
  end if;
  -- Samma låsordning som mottagningen: projektet först, sedan leadet. Ingen ny leverans kommer in under raderingen.
  perform 1 from zeus_lead_projekt where project_id = p_project for update;
  select * into d from zeus_lead where id = p_lead and project_id = p_project for update;
  if d.id is null then
    raise exception 'zeus_spärr: 538: okant_lead';
  end if;
  if p_sparra and d.epost is not null then
    perform zeus_sparra(d.epost, 'agaren');
  end if;
  for r in select id from zeus_lead where project_id = p_project and epost = d.epost order by id for update loop
    if zeus_lead_avidentifiera_538(r.id, 'begaran') then
      n := n + 1;
    end if;
  end loop;
  return n;
end $fn$;

create function public.zeus_lead_gallra_538() returns int
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  r record;
  n int := 0;
begin
  if (select (varde #>> '{}') from zeus_installningar where nyckel = 'nodstopp') is distinct from 'false' then
    return 0;
  end if;
  perform 1 from zeus_lead_projekt order by project_id for update;
  for r in select id from zeus_lead
            where avidentifierad_at is null and utfall is distinct from 'kopt'
              and ((senaste_kontakt_at at time zone 'Europe/Stockholm')::date + interval '6 months')::date < (now() at time zone 'Europe/Stockholm')::date
            order by senaste_kontakt_at for update skip locked loop
    if zeus_lead_avidentifiera_538(r.id, 'gallring') then
      n := n + 1;
    end if;
  end loop;
  return n;
end $fn$;

revoke all on function public.zeus_lead_uppgifter_538(uuid, text, text, text[], text, text[]) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_lage_538(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_saljpaus_538(uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_ta_emot_538(uuid, text, text, text, text, text, text, text, uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_utfall_538(uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_avidentifiera_538(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_radera_538(uuid, uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function public.zeus_lead_gallra_538() from public, anon, authenticated, service_role;

-- 04.27 UTC ligger utanför nattfönstret 03.00–03.45 svensk tid både sommar och vinter.
do $jobb538$
begin
  if to_regclass('cron.job') is not null and to_regprocedure('cron.schedule(text,text,text)') is not null then
    perform cron.schedule('zeus-lead-gallra-538', '27 4 * * *', 'select public.zeus_lead_gallra_538()');
  end if;
end $jobb538$;

-- Kör registret i ett påhittat projekt och rullar tillbaka allt.
create function public.zeus_selftest_leadregister_538() returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  a constant text := 'selftest-538@example.com';
  pid uuid; pid2 uuid; l1 uuid; l2 uuid; r jsonb; j int; fel text;
  lagen text[] := '{}'; flode text[] := '{}'; gallrat text;
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
    values ('Självtest 538', 'Fixtur för självtest 538. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 538.', 'selftest-538-' || left(md5(random()::text), 6), 'prov')
    returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action, slug, projektklass)
    values ('Självtest 538 b', 'Fixtur för självtest 538. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 538.', 'selftest-538b-' || left(md5(random()::text), 6), 'prov')
    returning id into pid2;
    perform zeus_lead_uppgifter_538(pid, null, null, null, null, array[a]);
    perform zeus_lead_uppgifter_538(pid2, null, null, null, null, array[a]);
    perform zeus_lead_lage_538(pid2, 'prov');
    for j in 1..4 loop
      begin
        case j when 1 then perform zeus_lead_ta_emot_538(pid, 'formular', 'selftest-538-ref-0', 'Prov', a, 'forening', 'Hej');
               when 2 then perform zeus_lead_lage_538(pid, 'oppet');
               when 3 then perform zeus_lead_lage_538(pid, 'prov');
                           perform zeus_lead_ta_emot_538(pid, 'formular', 'selftest-538-ref-0', 'Prov', 'annan-' || a, 'forening', 'Hej');
               else perform set_config('request.jwt.claims', '', true);
                    perform zeus_lead_lage_538(pid, 'prov'); end case;
        lagen := lagen || 'släpptes'::text;
      exception when others then
        lagen := lagen || replace(left(sqlerrm, 200), 'zeus_spärr: 538: ', '');
      end;
      perform set_config('request.jwt.claims', agare, true);
    end loop;

    perform zeus_lead_lage_538(pid, 'prov');
    r := zeus_lead_ta_emot_538(pid, 'formular', 'selftest-538-ref-1', 'Prov', a, 'forening', 'Vad kostar det?', 'Ni får påminna mig en gång.');
    l1 := (r ->> 'lead')::uuid;
    flode := flode || (r ->> 'nytt') || (zeus_lead_ta_emot_538(pid, 'formular', 'selftest-538-ref-1', 'Prov', a, 'forening', 'Vad kostar det?') ->> 'nytt');
    begin
      perform zeus_lead_ta_emot_538(pid2, 'mejl', 'selftest-538-ref-2', null, a, 'okand', 'Svar', null, l1);
      flode := flode || 'släpptes'::text;
    exception when others then
      flode := flode || replace(left(sqlerrm, 200), 'zeus_spärr: 538: ', '');
    end;
    flode := flode || zeus_lead_radera_538(pid, l1)::text;
    flode := flode || (select (namn is null and epost is null and samtycke_text is null)::text from zeus_lead where id = l1)
      || (select count(*)::text from zeus_lead_meddelande where lead_id = l1);
    perform zeus_lead_uppgifter_538(pid, null, null, null, null, array[a]);
    flode := flode
      || (zeus_lead_ta_emot_538(pid, 'formular', 'selftest-538-ref-1', 'Prov', a, 'forening', 'Vad kostar det?') ->> 'nytt');
    flode := flode || (select count(*)::text from zeus_lead where project_id = pid and avidentifierad_at is null);

    l1 := (zeus_lead_ta_emot_538(pid, 'mejl', 'selftest-538-ref-3', null, a, 'okand', 'Gammalt') ->> 'lead')::uuid;
    l2 := (zeus_lead_ta_emot_538(pid, 'mejl', 'selftest-538-ref-4', null, a, 'okand', 'Ett dygn yngre') ->> 'lead')::uuid;
    update zeus_lead set senaste_kontakt_at = ((now() at time zone 'Europe/Stockholm')::date - interval '7 months') at time zone 'Europe/Stockholm' where id = l1;
    update zeus_lead set senaste_kontakt_at = ((now() at time zone 'Europe/Stockholm')::date - interval '5 months') at time zone 'Europe/Stockholm' where id = l2;
    perform zeus_lead_gallra_538();
    gallrat := (select string_agg(coalesce(avidentifierad_orsak, 'kvar'), ',' order by senaste_kontakt_at) from zeus_lead where id in (l1, l2));
    raise exception 'rulla_tillbaka_538';
  exception when others then
    if sqlerrm <> 'rulla_tillbaka_538' then fel := sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  test := '1 stängt projekt, öppning utan uppgifter, okänd provadress och annan än ägaren nekas';
  ok := (fel is null and lagen = array['stangt', 'saknas: ansvarig,integritet,leverantorer,kvittotext', 'inte_provadress', 'bara_agaren']) is true;
  detalj := coalesce(fel, array_to_string(lagen, ' | ')); return next;
  test := '2 ett lead tas emot en gång, nekas från ett annat projekt och går att radera utan att komma tillbaka';
  ok := (fel is null and flode = array['true', 'false', 'okand_dialog', '1', 'true', '0', 'false', '0']) is true;
  detalj := coalesce(fel, array_to_string(flode, ' | ')); return next;
  test := '3 gallringen tar det gamla leadet och lämnar det nya';
  ok := (fel is null and gallrat = 'gallring,kvar') is true;
  detalj := coalesce(fel, gallrat, 'inget svar'); return next;
end $fn$;
revoke all on function public.zeus_selftest_leadregister_538() from public, anon, authenticated, service_role;
