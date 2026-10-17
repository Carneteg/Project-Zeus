-- 079: Utskick del B, leveransen (Tobias val 2026-10-17: billiga vägen, bygg nu,
-- koppla in kontona sedan).
--
--   Mottagare     SCB:s företagsregister (gratis) och företagets egen allmänna
--                 adress från webbplatsen (info@, kontakt@ ...). Källan
--                 scb+webbplats kräver en rolladress på webbplatsens domän;
--                 personliga adresser nekas.
--   Sändning      Instantly från en separat utskicksdomän. Resend används inte:
--                 Resends villkor förbjuder kalla utskick.
--   Uppföljning   Zeus styr steg 2 och 3 själv (svar i samma tråd), så svar,
--                 avregistrering, budget och paus stoppar dem direkt.
--   Händelser     Instantlys webhook (hemligt huvud) ger skickad, studs,
--                 avregistrering och svar. Ett svar blir en rad i
--                 zeus_utskick_svar som Tobias hanterar själv.
--   Avregistrering  signerad länk (HMAC i databasen); nyckeln skapas här i
--                 Vault och lämnar aldrig databasen.
--
-- Inga data tas bort eller skrivs över: nya kolumner, en ny tabell, nya
-- funktioner, schemats mål får de nya stegen (update med where på namnet) och
-- villkoret för nyckelslag får instantly (drop/add av villkoret rör inga rader).

-- ================================================================ nyckelslag och kolumner

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'mistral', 'jev',
                  'composio', 'stripe', 'github', 'supabase', 'instantly', 'annan'));

alter table zeus_utskick_kampanjer add column provider_kampanj text
  check (provider_kampanj is null or length(provider_kampanj) between 1 and 100);
alter table zeus_utskick_mejl add column provider_konto text
  check (provider_konto is null or provider_konto ~ '^[^@\s]+@[^@\s]+$');
alter table zeus_utskick_mottagare add column webbplats text
  check (webbplats is null or webbplats ~ '^https?://[^/\s]+');

create table zeus_utskick_svar (
  id uuid primary key default gen_random_uuid(),
  mottagare_id uuid not null references zeus_utskick_mottagare (id),
  utdrag text not null check (length(utdrag) between 1 and 500),
  unibox_url text check (unibox_url is null or unibox_url ~ '^https://'),
  status text not null default 'oppen' check (status in ('oppen', 'hanterad')),
  created_at timestamptz not null default now(),
  hanterad_at timestamptz,
  check ((status = 'oppen') = (hanterad_at is null))
);
comment on table zeus_utskick_svar is
  'Svar på utskick (079). Utdraget är extern text från mottagaren: visas escapat för Tobias och utlöser ingen åtgärd. Tobias svarar själv och markerar som hanterat.';

create trigger zeus_utskick_guard before insert or update or delete on zeus_utskick_svar
  for each row execute function zeus_utskick_guard();

-- Leverantörens läge (Instantlys webhook-id); bara service_role.
create table zeus_utskick_leverantor (
  nyckel text primary key check (nyckel in ('instantly_webhook')),
  varde text not null check (length(varde) between 1 and 200),
  updated_at timestamptz not null default now()
);
comment on table zeus_utskick_leverantor is 'Utskickets läge hos leverantören (079), till exempel Instantlys webhook-id.';

create trigger zeus_utskick_guard before insert or update or delete on zeus_utskick_leverantor
  for each row execute function zeus_utskick_guard();

-- ================================================================ inställningarna

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('utskick.ore_per_mejl', '50', '50', 'heltal', 0, 1000, null, 'öre',
   'Vad ett skickat mejl räknas som mot projektets utskicksbudget (079). Täcker Instantly, domän och brevlådor; standard 50 öre.'),
  ('utskick.instantly_konton', '""', '""', 'text', null, null,
   '^$|^[^@\s,]+@[^@\s,]+(,[^@\s,]+@[^@\s,]+)*$', null,
   'Avsändarkonton i Instantly (kommaseparerade) som Zeus kampanjer skickar från (079). Brevlådorna ligger på utskicksdomänen, aldrig huvuddomänen.'),
  ('utskick.scb_bas_url', '""', '""', 'text', null, null,
   '^$|^https://[a-z0-9.-]*scb\.se(/.*)?$', null,
   'Adressen till SCB:s API för företagsregistret (079). Tom tills Tobias har åtkomst; bara scb.se godtas.');

-- ================================================================ spärren

-- Rolladresser som får användas när källan är företagets webbplats.
create or replace function zeus_utskick_rolladress(p_epost text)
returns boolean language sql immutable set search_path = public as $$
  select split_part(lower(p_epost), '@', 1) = any(array[
    'info', 'kontakt', 'hej', 'hello', 'order', 'kundtjanst', 'kundservice', 'support', 'salj', 'sales', 'office',
    'ekonomi', 'inkop', 'marknad', 'press', 'vd', 'ceo', 'reception', 'post', 'mail', 'kontoret'])
$$;

-- Webbplatsens värdnamn utan www.
create or replace function zeus_utskick_vard(p_url text)
returns text language sql immutable set search_path = public as $$
  select regexp_replace(lower(split_part(regexp_replace(coalesce(p_url, ''), '^https?://', ''), '/', 1)), '^www\.', '')
$$;

create or replace function zeus_utskick_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  dom text;
  vard text;
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if tg_table_name = 'zeus_sparrlista' and tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: spärrlistan ändras aldrig';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.utskick_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % ändras bara av databasens funktioner för utskick', tg_table_name;
  end if;
  if tg_table_name = 'zeus_utskick_mottagare' and tg_op = 'INSERT' then
    -- Enskild firma: organisationsnumret är ett personnummer (tredje siffran 0 eller 1).
    if substring(replace(new.orgnr, '-', '') from 3 for 1) in ('0', '1') then
      raise exception 'zeus_spärr: % är ett personnummer (enskild firma); utskick bara till juridiska personer', new.orgnr;
    end if;
    if lower(new.bolagsform) ~ 'enskild|privat' then
      raise exception 'zeus_spärr: utskick bara till juridiska personer, inte %', new.bolagsform;
    end if;
    if zeus_utskick_privat_doman(new.epost) then
      raise exception 'zeus_spärr: % är en privat adress; utskick bara till jobbadresser', split_part(new.epost, '@', 2);
    end if;
    if zeus_utskick_sparrad(new.epost) then
      raise exception 'zeus_spärr: adressen eller domänen står på spärrlistan';
    end if;
    -- 079: från företagets webbplats bara en allmän rolladress på webbplatsens egen domän.
    if new.kalla = 'scb+webbplats' then
      if new.webbplats is null then
        raise exception 'zeus_spärr: källan scb+webbplats kräver företagets webbplats';
      end if;
      if not zeus_utskick_rolladress(new.epost) then
        raise exception 'zeus_spärr: från webbplatsen tas bara en allmän adress (info@, kontakt@ ...), inte %', split_part(new.epost, '@', 1);
      end if;
      dom := split_part(new.epost, '@', 2);
      vard := zeus_utskick_vard(new.webbplats);
      if not (dom = vard or vard like '%.' || dom or dom like '%.' || vard) then
        raise exception 'zeus_spärr: adressens domän % hör inte till webbplatsen %', dom, vard;
      end if;
      if new.namn is not null then
        raise exception 'zeus_spärr: en allmän adress har inget personnamn';
      end if;
    end if;
  end if;
  if tg_table_name = 'zeus_utskick_kampanjer' and tg_op = 'UPDATE' then
    new.updated_at := now();
  end if;
  if tg_table_name = 'zeus_utskick_leverantor' and tg_op = 'UPDATE' then
    new.updated_at := now();
  end if;
  return coalesce(new, old);
end $$;

-- ================================================================ hemligheterna (bara i databasen)

do $$
begin
  if not exists (select 1 from vault.secrets where name = 'zeus/utskick/signering') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'zeus/utskick/signering',
                                'Signerar avregistreringslänkar (079). Skapad av migrationen; ingen människa ser den.');
  end if;
  if not exists (select 1 from vault.secrets where name = 'zeus/utskick/webhook') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'zeus/utskick/webhook',
                                'Hemligt huvud för Instantlys webhook (079). Skapad av migrationen.');
  end if;
end $$;

create or replace function zeus_utskick_hemlighet(p_namn text)
returns text language sql stable security definer set search_path = public as $$
  select decrypted_secret from vault.decrypted_secrets where name = 'zeus/utskick/' || p_namn
$$;

-- Signaturen i avregistreringslänken: HMAC-SHA256 av mottagarens id.
create or replace function zeus_utskick_sig(p_mottagare uuid)
returns text language sql stable security definer set search_path = public as $$
  select encode(extensions.hmac(convert_to(p_mottagare::text, 'UTF8'),
                                convert_to(zeus_utskick_hemlighet('signering'), 'UTF8'), 'sha256'), 'hex')
$$;

-- Webhookens hemliga huvud; Edge Function utskick registrerar det hos Instantly.
create or replace function zeus_utskick_webhook_huvud()
returns text language plpgsql stable security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function utskick läser webhookens huvud';
  end if;
  return zeus_utskick_hemlighet('webhook');
end $$;

-- ================================================================ workerns nya steg

-- Workern lägger ett företag från SCB med dess allmänna adress från webbplatsen.
create or replace function zeus_utskick_mottagare_webb(p_kampanj uuid, p_foretag text, p_orgnr text, p_bolagsform text,
                                                       p_epost text, p_webbplats text, p_task uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  perform zeus_utskick_krav_uppdrag(p_task);
  if not zeus_utskick_kampanj_ok(p_kampanj) then
    raise exception 'zeus_spärr: kampanjen är inte aktiv och granskad';
  end if;
  if exists (select 1 from zeus_utskick_mottagare where kampanj_id = p_kampanj
               and replace(orgnr, '-', '') = replace(btrim(coalesce(p_orgnr, '')), '-', '')) then
    raise exception 'zeus_spärr: företaget finns redan i kampanjen';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  insert into zeus_utskick_mottagare (kampanj_id, foretag, orgnr, bolagsform, epost, namn, roll, kalla, webbplats)
  values (p_kampanj, btrim(p_foretag), btrim(p_orgnr), btrim(p_bolagsform), lower(btrim(p_epost)), null, null,
          'scb+webbplats', btrim(p_webbplats))
  returning id into v_id;
  perform set_config('zeus.utskick_fn', '', true);
  return v_id;
end $$;

-- Workerns läge: förslag som väntar och aktiva kampanjer med dagens kvot,
-- SCB-filter, redan kontaktade företag och mottagare som ska följas upp.
create or replace function zeus_utskick_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  ore int := coalesce((zeus_installning('utskick.ore_per_mejl') #>> '{}')::int, 50);
begin
  perform zeus_utskick_krav_uppdrag(p_task);
  return jsonb_build_object(
    'forslag', coalesce((
      select jsonb_agg(jsonb_build_object(
               'kampanj_id', k.id, 'status', k.status, 'projekt', p.name,
               'granskning_kommentar', k.granskning_kommentar,
               'ide', i.kort, 'board_utlatande', left(b.utlatande, 4000)) order by k.created_at)
      from zeus_utskick_kampanjer k
      join board_projects p on p.id = k.project_id
      join zeus_projektmandat m on m.project_id = k.project_id
      join zeus_ideer i on i.id = m.ide_id
      join zeus_ide_bedomningar b on b.id = m.ide_bedomning_id
      where k.status = 'utkast' and p.status = 'aktiv'), '[]'::jsonb),
    'aktiva', coalesce((
      select jsonb_agg(jsonb_build_object(
               'kampanj_id', k.id, 'projekt', p.name, 'malgrupp', k.malgrupp, 'utkast', k.utkast,
               'avsandare', jsonb_build_object('namn', k.avsandare ->> 'namn', 'foretag', k.avsandare ->> 'foretag',
                                               'adress', k.avsandare ->> 'adress'),
               'kvar_idag', greatest(k.dagstak - (
                   select count(*) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
                   where x.kampanj_id = k.id and e.status in ('koad', 'skickad')
                     and (e.koad_at at time zone 'Europe/Stockholm')::date = idag), 0),
               'budget_kvar_sek', m.budget_utskick_sek - (
                   select coalesce(sum(e.kostnad_sek), 0) from zeus_utskick_mejl e
                   join zeus_utskick_mottagare x on x.id = e.mottagare_id where x.kampanj_id = k.id),
               'kostnad_per_mejl_sek', ore / 100.0,
               'kontaktade_orgnr', coalesce((select jsonb_agg(replace(x.orgnr, '-', '')) from zeus_utskick_mottagare x
                                             where x.kampanj_id = k.id), '[]'::jsonb),
               'nya', coalesce((
                   select jsonb_agg(jsonb_build_object('mottagare_id', x.id, 'foretag', x.foretag, 'epost', x.epost,
                                                       'webbplats', x.webbplats))
                   from zeus_utskick_mottagare x
                   where x.kampanj_id = k.id and x.status = 'ny'
                     and not exists (select 1 from zeus_utskick_mejl e where e.mottagare_id = x.id)), '[]'::jsonb),
               'uppfoljning', coalesce((
                   select jsonb_agg(jsonb_build_object('mottagare_id', x.id, 'foretag', x.foretag, 'epost', x.epost,
                                                       'steg', s.steg + 1))
                   from zeus_utskick_mottagare x
                   join lateral (select e.steg, e.skickad_at, e.provider_id from zeus_utskick_mejl e
                                 where e.mottagare_id = x.id order by e.steg desc limit 1) s on true
                   where x.kampanj_id = k.id and x.status = 'skickad' and s.steg < 3 and s.provider_id is not null
                     and s.skickad_at < now() - case when s.steg = 1 then interval '3 days' else interval '4 days' end),
                 '[]'::jsonb)) order by k.created_at)
      from zeus_utskick_kampanjer k
      join board_projects p on p.id = k.project_id
      join zeus_projektmandat m on m.project_id = k.project_id
      where zeus_utskick_kampanj_ok(k.id) and p.status = 'aktiv'), '[]'::jsonb));
end $$;

-- ================================================================ Edge Function utskick

-- Mejl som får skickas nu: kampanjen ok, mottagaren inte spärrad, uppföljning
-- bara när föregående mejl har ett id och avsändarkonto hos leverantören.
-- Kostnaden räknas inte här utan när mejlet lämnats (zeus_utskick_skickad).
create or replace function zeus_utskick_att_skicka(p_max int default 50)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function utskick hämtar mejl att skicka';
  end if;
  return coalesce((
    select jsonb_agg(r order by r ->> 'koad_at')
    from (
      select jsonb_build_object(
               'mejl_id', e.id, 'steg', e.steg, 'amne', e.amne, 'text', e.text, 'koad_at', e.koad_at,
               'mottagare_id', x.id, 'epost', x.epost, 'foretag', x.foretag, 'namn', x.namn, 'webbplats', x.webbplats,
               'kampanj_id', k.id, 'provider_kampanj', k.provider_kampanj, 'projekt', p.name,
               'avsandare', k.avsandare, 'sig', zeus_utskick_sig(x.id),
               'foregaende_provider_id', f.provider_id, 'foregaende_konto', f.provider_konto) as r
      from zeus_utskick_mejl e
      join zeus_utskick_mottagare x on x.id = e.mottagare_id
      join zeus_utskick_kampanjer k on k.id = x.kampanj_id
      join board_projects p on p.id = k.project_id
      left join zeus_utskick_mejl f on f.mottagare_id = x.id and f.steg = e.steg - 1
      where e.status = 'koad' and x.status in ('ny', 'skickad') and zeus_utskick_kampanj_ok(k.id)
        and not zeus_utskick_sparrad(x.epost)
        and (e.steg = 1 or (f.status = 'skickad' and f.provider_id is not null and f.provider_konto is not null))
      order by e.koad_at
      limit greatest(least(coalesce(p_max, 50), 200), 1)
    ) q), '[]'::jsonb);
end $$;

create or replace function zeus_utskick_provider_kampanj(p_kampanj uuid, p_id text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function utskick kopplar kampanjen till leverantören';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  update zeus_utskick_kampanjer set provider_kampanj = p_id where id = p_kampanj and provider_kampanj is null;
  perform set_config('zeus.utskick_fn', '', true);
end $$;

-- Leverantören har tagit emot mejlet. Steg 1: lead-id tills email_sent ger
-- mejlets id och konto; steg 2-3: svaret i tråden ger dem direkt.
create or replace function zeus_utskick_skickad(p_mejl uuid, p_provider_id text, p_konto text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  e zeus_utskick_mejl;
  ore int := coalesce((zeus_installning('utskick.ore_per_mejl') #>> '{}')::int, 50);
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function utskick markerar mejl som skickade';
  end if;
  select * into e from zeus_utskick_mejl where id = p_mejl for update;
  if not found or e.status <> 'koad' then
    return false;
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  update zeus_utskick_mejl
     set status = 'skickad', skickad_at = now(), provider_id = left(p_provider_id, 200),
         provider_konto = case when e.steg > 1 then p_konto else null end, kostnad_sek = ore / 100.0
   where id = p_mejl;
  update zeus_utskick_mottagare set status = 'skickad' where id = e.mottagare_id and status = 'ny';
  perform set_config('zeus.utskick_fn', '', true);
  return true;
end $$;

create or replace function zeus_utskick_webhook_registrerad(p_id text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function utskick registrerar webhooken';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  insert into zeus_utskick_leverantor (nyckel, varde) values ('instantly_webhook', p_id)
  on conflict (nyckel) do update set varde = excluded.varde;
  perform set_config('zeus.utskick_fn', '', true);
end $$;

-- ================================================================ Edge Function utskick-svar

-- En händelse från Instantly. Huvudet prövas här, mot nyckeln i Vault.
-- Svarets text är extern data: sparas som utdrag, utlöser ingen åtgärd.
create or replace function zeus_utskick_handelse(p_huvud text, p_event jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  typ text := p_event ->> 'event_type';
  v_epost text := lower(btrim(coalesce(p_event ->> 'lead_email', '')));
  x zeus_utskick_mottagare;
  n int := 0;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function utskick-svar tar emot händelser';
  end if;
  if p_huvud is null or p_huvud <> zeus_utskick_hemlighet('webhook') then
    raise exception 'zeus_spärr: händelsen saknar rätt huvud';
  end if;
  if v_epost !~ '^[^@\s]+@[^@\s]+$' then
    return jsonb_build_object('hanterad', false, 'orsak', 'ingen mottagare');
  end if;
  -- Mottagaren i den kampanj som händelsen gäller, annars den senaste med adressen.
  select m.* into x from zeus_utskick_mottagare m
    left join zeus_utskick_kampanjer k on k.id = m.kampanj_id
   where m.epost = v_epost
   order by (k.provider_kampanj is not distinct from p_event ->> 'campaign_id') desc, m.created_at desc
   limit 1;

  perform set_config('zeus.utskick_fn', '1', true);
  if typ = 'email_sent' and x.id is not null then
    update zeus_utskick_mejl
       set provider_id = coalesce(nullif(p_event ->> 'email_id', ''), provider_id),
           provider_konto = coalesce(nullif(lower(p_event ->> 'email_account'), ''), provider_konto),
           skickad_at = coalesce((p_event ->> 'timestamp')::timestamptz, skickad_at)
     where mottagare_id = x.id and steg = coalesce((p_event ->> 'step')::int, 1) and status = 'skickad';
    get diagnostics n = row_count;
  elsif typ = 'email_bounced' then
    perform set_config('zeus.utskick_fn', '', true);
    perform zeus_sparra(v_epost, 'studs');
    perform set_config('zeus.utskick_fn', '1', true);
    update zeus_utskick_mottagare set status = 'studsad' where zeus_utskick_mottagare.epost = v_epost and status in ('ny', 'skickad', 'avregistrerad');
    get diagnostics n = row_count;
  elsif typ = 'lead_unsubscribed' then
    perform set_config('zeus.utskick_fn', '', true);
    perform zeus_sparra(v_epost, 'avregistrering');
    n := 1;
  elsif typ = 'reply_received' and x.id is not null then
    update zeus_utskick_mottagare set status = 'svarat' where id = x.id and status in ('ny', 'skickad');
    update zeus_utskick_mejl set status = 'stoppad' where mottagare_id = x.id and status = 'koad';
    insert into zeus_utskick_svar (mottagare_id, utdrag, unibox_url)
    values (x.id,
            left(coalesce(nullif(btrim(p_event ->> 'reply_text_snippet'), ''), nullif(btrim(p_event ->> 'reply_text'), ''),
                          '(svar utan text)'), 500),
            case when p_event ->> 'unibox_url' ~ '^https://' then left(p_event ->> 'unibox_url', 500) end);
    n := 1;
  end if;
  perform set_config('zeus.utskick_fn', '', true);
  return jsonb_build_object('hanterad', n > 0, 'handelse', typ);
end $$;

-- ================================================================ Edge Function avregistrera

-- Avregistrering från länken: signaturen prövas här och adressen spärras
-- direkt. Svaret ger adressen (för leverantörens block list) och avsändaren.
create or replace function zeus_utskick_avregistrera(p_mottagare uuid, p_sig text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  x zeus_utskick_mottagare;
  k zeus_utskick_kampanjer;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function avregistrera tar emot avregistreringar';
  end if;
  select * into x from zeus_utskick_mottagare where id = p_mottagare;
  if not found or p_sig is null or p_sig <> zeus_utskick_sig(p_mottagare) then
    return jsonb_build_object('ok', false);
  end if;
  select * into k from zeus_utskick_kampanjer where id = x.kampanj_id;
  perform zeus_sparra(x.epost, 'avregistrering');
  return jsonb_build_object('ok', true, 'epost', x.epost, 'avsandare', k.avsandare ->> 'foretag');
end $$;

-- Integritetsinformationen för en mottagare (samma signatur som avregistreringen).
create or replace function zeus_utskick_integritet(p_mottagare uuid, p_sig text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  x zeus_utskick_mottagare;
  k zeus_utskick_kampanjer;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function avregistrera visar integritetsinformationen';
  end if;
  select * into x from zeus_utskick_mottagare where id = p_mottagare;
  if not found or p_sig is null or p_sig <> zeus_utskick_sig(p_mottagare) then
    return jsonb_build_object('ok', false);
  end if;
  select * into k from zeus_utskick_kampanjer where id = x.kampanj_id;
  return jsonb_build_object('ok', true, 'foretag', x.foretag, 'epost', x.epost, 'kalla', x.kalla,
                            'laglig_grund', x.laglig_grund, 'avsandare', k.avsandare - 'doman');
end $$;

-- ================================================================ svaren i Kommandobryggan

create view zeus_utskick_svar_oppna with (security_invoker = true) as
select s.id as svar_id, k.id as kampanj_id, p.name as projekt, x.foretag, x.epost, s.utdrag, s.unibox_url, s.created_at
from zeus_utskick_svar s
join zeus_utskick_mottagare x on x.id = s.mottagare_id
join zeus_utskick_kampanjer k on k.id = x.kampanj_id
join board_projects p on p.id = k.project_id
where s.status = 'oppen';

create or replace function zeus_utskick_svar_hanterad(p_svar uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren markerar ett svar som hanterat';
  end if;
  perform set_config('zeus.utskick_fn', '1', true);
  update zeus_utskick_svar set status = 'hanterad', hanterad_at = now() where id = p_svar and status = 'oppen';
  if not found then
    raise exception 'zeus_spärr: svaret finns inte eller är redan hanterat';
  end if;
  perform set_config('zeus.utskick_fn', '', true);
  return jsonb_build_object('svar_id', p_svar, 'status', 'hanterad');
end $$;

-- ================================================================ schemat

update agent_schedules
   set goal = '[TEXTLÄGE] [UTSKICK] Läs läget med utskick_lage. '
     || '1) För varje kampanj under forslag: föreslå en målgrupp (beskrivning med bransch, storlek och roll, land SE, bara '
     || 'juridiska personer, och gärna scb med sni, storlek och juridisk_form) och tre mejl (första mejlet och två uppföljningar) '
     || 'med utskick_forslag. Varje mejl är kort, personligt, ärligt om vem som skriver och varför, och innehåller {{foretag}}, '
     || 'avsändarens företag och postadress samt {{avregistrera}}. '
     || '2) För varje kampanj under aktiva, inom kvar_idag och budget_kvar_sek: följ först upp mottagarna under uppfoljning '
     || '(steg 2 eller 3, med utkastet som grund) med utskick_koa. Hämta sedan företag med utskick_kandidater, läs varje '
     || 'företags webbplats med fetch_url och ta bara en allmän adress (info@, kontakt@ ...) på webbplatsens egen domän, '
     || 'aldrig en personlig adress. Lägg företaget med utskick_mottagare och köa ett personligt första mejl med utskick_koa. '
     || '3) Avsluta med utskick_skicka. Lova inget produkten inte gör och hitta inte på kunder eller siffror.'
 where name = 'Utskick (daglig)';

-- ================================================================ RLS och rättigheter

alter table zeus_utskick_svar enable row level security;
alter table zeus_utskick_leverantor enable row level security;
create policy zeus_utskick_svar_agare on zeus_utskick_svar for select to authenticated using (public.is_admin());

revoke all on zeus_utskick_svar, zeus_utskick_leverantor from anon, authenticated, service_role;
grant select on zeus_utskick_svar to authenticated, service_role;
grant select on zeus_utskick_leverantor to service_role;
revoke all on zeus_utskick_svar_oppna from anon, service_role;
revoke insert, update, delete, truncate, references, trigger on zeus_utskick_svar_oppna from authenticated;

revoke execute on function zeus_utskick_rolladress(text) from public, anon;
revoke execute on function zeus_utskick_vard(text) from public, anon;
revoke execute on function zeus_utskick_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_utskick_hemlighet(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_utskick_sig(uuid) from public, anon, authenticated, service_role;
revoke execute on function zeus_utskick_webhook_huvud() from public, anon, authenticated;
grant execute on function zeus_utskick_webhook_huvud() to service_role;
revoke execute on function zeus_utskick_mottagare_webb(uuid, text, text, text, text, text, uuid) from public, anon, authenticated;
grant execute on function zeus_utskick_mottagare_webb(uuid, text, text, text, text, text, uuid) to service_role;
revoke execute on function zeus_utskick_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_utskick_lage(uuid) to service_role;
revoke execute on function zeus_utskick_att_skicka(int) from public, anon, authenticated;
grant execute on function zeus_utskick_att_skicka(int) to service_role;
revoke execute on function zeus_utskick_provider_kampanj(uuid, text) from public, anon, authenticated;
grant execute on function zeus_utskick_provider_kampanj(uuid, text) to service_role;
revoke execute on function zeus_utskick_skickad(uuid, text, text) from public, anon, authenticated;
grant execute on function zeus_utskick_skickad(uuid, text, text) to service_role;
revoke execute on function zeus_utskick_webhook_registrerad(text) from public, anon, authenticated;
grant execute on function zeus_utskick_webhook_registrerad(text) to service_role;
revoke execute on function zeus_utskick_handelse(text, jsonb) from public, anon, authenticated;
grant execute on function zeus_utskick_handelse(text, jsonb) to service_role;
revoke execute on function zeus_utskick_avregistrera(uuid, text) from public, anon, authenticated;
grant execute on function zeus_utskick_avregistrera(uuid, text) to service_role;
revoke execute on function zeus_utskick_integritet(uuid, text) from public, anon, authenticated;
grant execute on function zeus_utskick_integritet(uuid, text) to service_role;
revoke execute on function zeus_utskick_svar_hanterad(uuid) from public, anon, service_role;
grant execute on function zeus_utskick_svar_hanterad(uuid) to authenticated;
