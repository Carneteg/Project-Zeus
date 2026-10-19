-- 091: Besök och köpklick på projektens sajter (ADR-002, tredje omgången).
--
-- Mönstret kommer från Umami (umami-software/umami, MIT; ingen kod kopierad):
-- inga cookies, ingen lagring i webbläsaren, ingen IP-adress sparas. En
-- besökare är sha256(dagens salt, datum, projekt, ip, webbläsare), och saltet
-- byts varje dag i praktiken (datumet ingår) och ligger i Vault. Ingen ny
-- tjänst: sajtens skript zeus-besok.js (lagt av workern) skickar till Edge
-- Function besok, som anropar zeus_besok_registrera.
--
--   zeus_projekt_besok     sidvisning eller köpklick, sökväg, hänvisande värd,
--                          UTM och klick-id. Ändras eller tas aldrig bort.
--   zeus_projekt_besok_7d  unika besökare, sidvisningar, köpklick, köp och köp
--                          som kom från ett klick (zeus_stripe_kopklick, 089).
--   veckorapporten (081)   en rad per projekt med siffrorna ovan.
--
-- Spärrar: bara aktiva projekt, bara projektets egna adresser, högst 60
-- händelser per besökare och timme och 20 000 per projekt och dygn.
-- Inga data tas bort eller skrivs över. Självtestet ligger i 092.

create table zeus_projekt_besok (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  typ text not null check (typ in ('sidvisning', 'kopklick')),
  sokvag text not null check (length(sokvag) between 1 and 300),
  hanvisare text check (hanvisare is null or length(hanvisare) <= 200),
  utm jsonb not null default '{}' check (jsonb_typeof(utm) = 'object'),
  klick_id text check (klick_id is null or klick_id ~ '^[A-Za-z0-9_-]{8,64}$'),
  besokare text not null check (besokare ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  check ((typ = 'kopklick') = (klick_id is not null))
);
create index zeus_projekt_besok_tid on zeus_projekt_besok (project_id, created_at desc);
create index zeus_projekt_besok_besokare on zeus_projekt_besok (besokare, created_at desc);

comment on table zeus_projekt_besok is
  'Besök och köpklick på projektens sajter (091). Ingen IP och inga cookies; besökaren är en hash med dagens salt. Skrivs bara av zeus_besok_registrera.';

create or replace function zeus_besok_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: ett besök ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.besok_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: besök sparas bara med zeus_besok_registrera';
  end if;
  return new;
end $$;

create trigger zeus_besok_guard before insert or update or delete on zeus_projekt_besok
  for each row execute function zeus_besok_guard();

-- Saltet skapas en gång och lämnar aldrig databasen.
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'zeus/besok/salt') then
    perform vault.create_secret(replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
                                'zeus/besok/salt', 'Salt för besökarnas hash (091). Lämnar aldrig databasen.');
  end if;
end $$;

-- Edge Function besok: en händelse från en projektsajt. Svarar alltid utan
-- detaljer om varför något inte sparades.
create or replace function zeus_besok_registrera(p_slug text, p_typ text, p_url text, p_hanvisare text,
                                                 p_utm jsonb, p_klick_id text, p_ip text, p_webblasare text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  b zeus_projektbyggen;
  v_vard text;
  v_doman text := nullif(zeus_installning('projekt.doman') #>> '{}', '');
  v_salt text := (select decrypted_secret from vault.decrypted_secrets where name = 'zeus/besok/salt');
  v_besokare text;
  v_utm jsonb := '{}';
  v_hanv text;
  k text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Edge Function besok sparar besök';
  end if;
  select x.* into b from zeus_projektbyggen x join board_projects p on p.id = x.project_id
  where x.slug = p_slug and p.status = 'aktiv';
  if b.project_id is null or v_salt is null or p_typ is null or p_typ not in ('sidvisning', 'kopklick') then
    return jsonb_build_object('sparad', false);
  end if;
  -- Bara projektets egna adresser: underdomänen, Vercels adress eller den publicerade.
  v_vard := lower(substring(coalesce(p_url, '') from '^https://([^/:?#]+)'));
  if v_vard is null or not (v_vard = 'zeus-' || b.slug || '.vercel.app'
                            or coalesce(v_vard = b.slug || '.' || v_doman, false)
                            or coalesce(v_vard = lower(substring(b.url from '^https://([^/:?#]+)')), false)) then
    return jsonb_build_object('sparad', false);
  end if;
  if p_typ = 'kopklick' and coalesce(p_klick_id, '') !~ '^[A-Za-z0-9_-]{8,64}$' then
    return jsonb_build_object('sparad', false);
  end if;
  v_besokare := encode(sha256(convert_to(v_salt || '|' || current_date || '|' || b.slug || '|' || coalesce(p_ip, '')
                                         || '|' || left(coalesce(p_webblasare, ''), 300), 'UTF8')), 'hex');
  if (select count(*) from zeus_projekt_besok where besokare = v_besokare and created_at > now() - interval '1 hour') >= 60
     or (select count(*) from zeus_projekt_besok where project_id = b.project_id and created_at > now() - interval '1 day') >= 20000 then
    return jsonb_build_object('sparad', false);
  end if;
  foreach k in array array['source', 'medium', 'campaign', 'content', 'term'] loop
    if jsonb_typeof(p_utm -> k) = 'string' and length(btrim(p_utm ->> k)) between 1 and 100 then
      v_utm := v_utm || jsonb_build_object(k, btrim(p_utm ->> k));
    end if;
  end loop;
  v_hanv := lower(substring(coalesce(p_hanvisare, '') from '^https?://([^/:?#]+)'));
  if v_hanv = v_vard then
    v_hanv := null;
  end if;
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, hanvisare, utm, klick_id, besokare)
  values (b.project_id, p_typ,
          left(coalesce(nullif(substring(p_url from '^https://[^/?#]+(/[^?#]*)'), ''), '/'), 300),
          left(v_hanv, 200), v_utm, case when p_typ = 'kopklick' then p_klick_id end, v_besokare);
  perform set_config('zeus.besok_fn', '', true);
  return jsonb_build_object('sparad', true);
end $$;

create view zeus_projekt_besok_7d with (security_invoker = true) as
select p.id as project_id, p.name as projekt, b.slug,
       (select count(distinct x.besokare) from zeus_projekt_besok x
         where x.project_id = p.id and x.created_at > now() - interval '7 days') as unika_besokare,
       (select count(*) from zeus_projekt_besok x
         where x.project_id = p.id and x.typ = 'sidvisning' and x.created_at > now() - interval '7 days') as sidvisningar,
       (select count(*) from zeus_projekt_besok x
         where x.project_id = p.id and x.typ = 'kopklick' and x.created_at > now() - interval '7 days') as kopklick,
       (select count(*) from board_revenue r
         where r.project_id = p.id and r.source like 'stripe:cs_%' and r.created_at > now() - interval '7 days') as kop,
       (select count(*) from board_revenue r join zeus_stripe_kopklick k on k.source = r.source
         join zeus_projekt_besok x on x.klick_id = k.klick_id and x.project_id = p.id
         where r.project_id = p.id and r.created_at > now() - interval '7 days') as kop_fran_klick,
       (select coalesce(jsonb_object_agg(kalla, antal), '{}') from (
          select coalesce(x.utm ->> 'source', x.hanvisare, 'direkt') as kalla, count(*) as antal
          from zeus_projekt_besok x where x.project_id = p.id and x.typ = 'sidvisning'
            and x.created_at > now() - interval '7 days'
          group by 1 order by 2 desc limit 5) s) as kallor
from board_projects p
join zeus_projektbyggen b on b.project_id = p.id;

-- 081:s veckorapport, med besök, köpklick och köp.
create or replace function zeus_projektrapport_skriv(p_till date)
returns text language plpgsql security definer set search_path = public as $$
declare
  vecka text := to_char(p_till, 'IYYY-"V"IW');
  v_path text := 'docs/rapporter/projekt-' || to_char(p_till, 'IYYY-"V"IW') || '.md';
  md text := '# Projektrapport ' || to_char(p_till, 'IYYY-"V"IW') || E'\n\nSkriven av databasen. Inga modellanrop, 0 kr.\n';
  r record;
  s zeus_projekt_besok_7d;
  n int := 0;
begin
  for r in select * from zeus_projekt_drift order by godkand_at loop
    n := n + 1;
    select * into s from zeus_projekt_besok_7d where project_id = r.project_id;
    md := md || E'\n## ' || r.projekt || ' (' || coalesce(r.slug, '–') || E')\n'
       || '- Läge: projektet ' || r.projekt_status || ', bygget ' || coalesce(r.bygg_status, 'ej startat')
       || coalesce(', ' || r.url, '') || E'\n'
       || '- Bygge: ' || r.forbrukat_bygge_sek || ' av ' || r.budget_bygge_sek || E' kr\n'
       || '- Utskick: ' || r.forbrukat_utskick_sek || ' av ' || r.budget_utskick_sek || E' kr\n'
       || '- Verifierade intäkter: ' || r.intakt_verifierad_sek || E' kr\n'
       || '- Senaste 7 dagarna: ' || coalesce(s.unika_besokare, 0) || ' besökare, ' || coalesce(s.sidvisningar, 0)
       || ' sidvisningar, ' || coalesce(s.kopklick, 0) || ' köpklick, ' || coalesce(s.kop, 0) || ' köp ('
       || coalesce(s.kop_fran_klick, 0) || ' från ett klick på sajten)'
       || case when coalesce(s.kallor, '{}') <> '{}' then '. Källor: ' || (select string_agg(key || ' ' || value, ', ')
                                                                          from jsonb_each_text(s.kallor)) else '' end || E'\n'
       || '- Stoppvillkor: ' || coalesce(r.stoppvillkor, '–') || E'\n';
    if r.projekt_status = 'aktiv' and r.budget_bygge_sek > 0 and r.forbrukat_bygge_sek >= 0.9 * r.budget_bygge_sek
       and r.intakt_verifierad_sek = 0 then
      md := md || E'- **Förslag: stoppa.** Byggbudgeten är nästan slut och inga intäkter är verifierade. Pausa i Kommandobryggan, eller godkänn mer budget med en ny idérond.\n';
    end if;
  end loop;
  if n = 0 then
    md := md || E'\nInga godkända projekt än.\n';
  end if;
  insert into agent_reports (path, title, content)
  values (v_path, 'Projektrapport ' || vecka, md)
  on conflict (path) do update set title = excluded.title, content = excluded.content, updated_at = now();
  return v_path;
end $$;

alter table zeus_projekt_besok enable row level security;
create policy zeus_projekt_besok_agare on zeus_projekt_besok for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_besok from anon, authenticated, service_role;
grant select on zeus_projekt_besok to authenticated;
revoke all on zeus_projekt_besok_7d from anon, service_role;
revoke insert, update, delete, truncate, references, trigger on zeus_projekt_besok_7d from authenticated;
grant select on zeus_projekt_besok_7d to authenticated;

revoke execute on function zeus_besok_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_besok_registrera(text, text, text, text, jsonb, text, text, text) from public, anon, authenticated;
grant execute on function zeus_besok_registrera(text, text, text, text, jsonb, text, text, text) to service_role;
revoke execute on function zeus_projektrapport_skriv(date) from public, anon, authenticated, service_role;
