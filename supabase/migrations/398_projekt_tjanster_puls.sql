-- 398: projektpulsen och tjänsteregistret per projekt (scenario C, luckorna 5 och 1).
-- Ägarkrav (Tobias 2026-12-03, ordagrant via samordnaren): "denna fasen kan ha olika affärsprojekt, de får inte bli
-- blockade av diverse skäl … zeus klarar av att hantera diverse scenarion". Ägaren valde "Allt på en gång".
--
-- Läget i drift (läst med SELECT 2026-12-03 03:00–03:40 UTC, inget skrivet):
--   * 24 av 25 uppdrag som gick till felkön de senaste 7 dygnen har inget ärende kopplat med task_id.
--   * Firecrawl (941e3750) har en infrastrukturrad 'vantar' sedan 2026-11-24 med 0 försök: tyst.
--   * 8 osäkra reservationer (zeus_vaxel_log status osaker, 7 mimo 26/11, 1 opus 2/12) har ingen ägarfråga, och
--     zeus_vaxel_avstam går bara att köra som SQL: det finns ingen knapp.
--   * 4 leveranskvitton för rökprovets sandlåda står 'ofullstandig' utan uppföljning.
--   * Hemligheter finns bara per arbetsyta (zeus_secrets). Ett projekt som säljer, skickar e-post, har inloggning eller
--     behöver en API-nyckel har ingen väg att få en nyckel i sin Vercel-miljö; mandatet salja utan Stripe blir ett
--     tyst stopp, inte en ägarfråga.
--
-- 398 gör, och inget annat. Ingen befintlig funktion ersätts; ingen befintlig rad skrivs vid installationen.
--   1. Tjänsteregistret zeus_projekt_tjanst: en rad per projekt, typ (stripe, epost, supabase, doman,
--      extern_api_nyckel) och namn, med status (kravs, fragad, vantar_agare, klar, avbojd), källa, motivering,
--      uppskattad kostnad per månad, ägarfrågan och en Vault-referens (secret_id till zeus_secrets, aldrig hemligheten
--      själv). RLS med ägarens läspolicy som resten; skrivs bara genom 398:s funktioner (vakt med transaktionsflagga).
--   2. Kraven (zeus_projekt_tjanst_krav_398): mandatet salja ger stripe och utskick ger epost; den aktiva planens och
--      acceptanskriteriernas text ger epost (formulär, nyhetsbrev, väntelista, e-post), supabase (inloggning,
--      användarkonto, databas), doman (egen domän) och extern_api_nyckel (API-nyckel). Planeraren och molnet kan också
--      begära en tjänst uttryckligen (zeus_projekt_tjanst_begar_398, bara service_role).
--   3. Ägarfrågan (zeus_projekt_tjanst_fraga_398): en krävd tjänst blir en fråga i beslutskön med belopp per månad
--      (inställningen tjanst.kostnad_sek_man, annars fasta uppskattningar) och två tydliga val. Ja: ägaren skaffar
--      kontot eller nyckeln och kopplar den (zeus_projekt_tjanst_koppla_398); nej: tjänsten är avböjd och claude får
--      ett ärende att planera om utan den. Ingenting stoppas medan frågan väntar.
--   4. Vercel-miljön: molnet (cloud/provision.py) tar en kopplad tjänst (zeus_projekt_tjanst_ta_398, lease), läser
--      Vercel-nyckeln och hemligheten genom servern (zeus_projekt_tjanst_nyckel_398, zeus_projekt_tjanst_varde_398,
--      bara service_role, med lease, granskningsrad i zeus_secret_audit) och sätter miljövariabeln krypterad i projektets
--      Vercel-projekt. Resultatet (zeus_projekt_tjanst_resultat_398) bär bara en fast felkod. En roterad nyckel
--      (nyckel_satt_den) sätts om. Tre misslyckanden i rad blir ett ärende hos claude.
--   5. Avstämningen (zeus_avstamning_agare_398): ägarens knapp-/RPC-väg för en osäker reservation. Utan belopp bokförs
--      hela reservationen (övre gränsen, aldrig en gissning nedåt) genom zeus_vaxel_avstam; därefter begärs ett
--      kontrollprov för modellens anslutning i reconcile (zeus_modellanslutning_atgard probe_now), när ingen annan
--      osäker rad finns kvar. Bara ägaren (is_admin) eller SQL.
--   6. Projektpulsen (zeus_projektpuls_398, pg_cron varje timme minut 41): invarianten att varje aktivt projekt har en
--      senaste händelse inom projektpuls.tyst_timmar (24), ett väntande uppdrag, ett öppet ärende eller en väntande
--      ägarfråga; annars ett ärende hos claude. Dessutom uttryckligen: felkö utan ärende (efter 2 timmar),
--      infrastrukturrad 'vantar' över 2 timmar, osäker reservation utan ägarfråga (frågan erbjuder knappen ovan) och
--      ett senaste leveranskvitto 'ofullstandig' utan uppföljning (efter 30 minuter). Signatur per orsak och projekt
--      (eller uppdrag, tjänst, anrop), så att samma orsak räknar upp ett öppet ärende i stället för ett nytt; högst
--      projektpuls.max_nya (20) nya ärenden eller frågor per körning. 398:s ärenden stängs (lost) när orsaken är borta.
--      Andras specifika ärenden återanvänds: finns ett öppet ärende med uppdragets task_id, en stoppvaktsrad för
--      uppdraget eller ett öppet kvittoärende (kalla leveranskvitto eller leveranskvitto_prov, 400) öppnar 398 inget.
--   7. Svaren (triggern zeus_projektpuls_svar_398 på zeus_agarbeslut): ja på en avstämningsfråga kör knappen ovan; ja
--      på en tjänstefråga sätter vantar_agare; nej på en tjänstefråga sätter avbojd och öppnar planeringsärendet. Ett fel
--      i verkställandet blir en händelse och ett ärende hos claude, aldrig ett stoppat svar.
-- Kräver 033 (rollerna), 042 (felkön), 139/186 (infrastrukturen), 146/164 (zeus_vaxel_avstam), 253 (ärenden och
-- beslutsrouting), 273 (anslutningarna) och 376 (leveranskvittona) i drift. Kontrollen överst stoppar innan något ändras.
-- Självtest: zeus_selftest_projektpuls_398(). Prov: tests/db/projektpuls_398.sh och .sql, tests/test_migration_398.py,
-- cloud/test_provision_tjanst.py. Återställning: supabase/rollback/398_projekt_tjanster_puls.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll398$
declare
  f text;
begin
  if to_regclass('public.zeus_projekt_tjanst') is not null
     or to_regprocedure('public.zeus_projektpuls_398()') is not null then
    raise exception '398: redan installerad';
  end if;
  foreach f in array array[
      'public.zeus_arende_oppna(jsonb)', 'public.zeus_vaxel_avstam(uuid,numeric)',
      'public.zeus_modellanslutning_avstamd(uuid)',
      'public.zeus_modellanslutning_atgard(uuid,text,bigint,uuid,text,timestamp with time zone,numeric)',
      'public.zeus_installning(text)', 'public.zeus_request_role()', 'public.zeus_is_owner_or_sql()', 'public.is_admin()',
      'public.zeus_projekt_pausar(uuid)', 'public.zeus_kalluppdrag_projekt(text)'] loop
    if to_regprocedure(f) is null then
      raise exception '398: kräver %; ingenting ändrat', f;
    end if;
  end loop;
  foreach f in array array['public.zeus_projekt_infra', 'public.zeus_vaxel_log', 'public.zeus_modellanslutningar',
      'public.zeus_projekt_leveranskvitton', 'public.zeus_agarbeslut', 'public.zeus_arende', 'public.zeus_secrets',
      'public.zeus_secret_audit', 'public.zeus_stoppvakt', 'public.zeus_projektmandat', 'public.zeus_byggplaner',
      'vault.decrypted_secrets'] loop
    if to_regclass(f) is null then
      raise exception '398: kräver %; ingenting ändrat', f;
    end if;
  end loop;
end
$kontroll398$;

-- ================================================================ 1. tjänsteregistret
create table public.zeus_projekt_tjanst (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.board_projects(id) on delete cascade,
  typ text not null check (typ in ('stripe', 'epost', 'supabase', 'doman', 'extern_api_nyckel')),
  namn text not null default '' check (namn ~ '^[a-z0-9_-]{0,40}$'),
  env_namn text check (env_namn is null or env_namn ~ '^[A-Z][A-Z0-9_]{1,63}$'),
  status text not null default 'kravs' check (status in ('kravs', 'fragad', 'vantar_agare', 'klar', 'avbojd')),
  kalla text not null check (kalla in ('mandat', 'plan', 'zeus', 'agare')),
  motivering text not null check (length(motivering) between 3 and 1000),
  kostnad_sek_man numeric(10, 2) check (kostnad_sek_man is null or kostnad_sek_man >= 0),
  -- Vault-referensen: raden i zeus_secrets, vars vault_secret_id pekar på hemligheten. Hemligheten lagras aldrig här.
  secret_id uuid references public.zeus_secrets(id) on delete set null,
  agarbeslut_id uuid references public.zeus_agarbeslut(id) on delete set null,
  vercel_version timestamptz,
  vercel_satt_at timestamptz,
  vercel_forsok integer not null default 0 check (vercel_forsok >= 0),
  vercel_fel text check (vercel_fel is null or vercel_fel ~ '^[a-z_]{1,40}$'),
  lease uuid,
  lease_until timestamptz,
  lease_run bigint,
  created_at timestamptz not null default now(),
  uppdaterad_at timestamptz not null default now(),
  unique (project_id, typ, namn),
  check (status <> 'klar' or typ = 'doman' or secret_id is not null),
  check ((lease is null) = (lease_until is null))
);
create index zeus_projekt_tjanst_status on public.zeus_projekt_tjanst (status);

create function public.zeus_projekt_tjanst_guard_398()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(current_setting('zeus.tjanst_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: tjänsteregistret skrivs bara av 398:s funktioner';
  end if;
  if tg_op = 'UPDATE' then
    new.uppdaterad_at := clock_timestamp();
  end if;
  return coalesce(new, old);
end $$;
create trigger zeus_projekt_tjanst_guard_398 before insert or update or delete on public.zeus_projekt_tjanst
  for each row execute function public.zeus_projekt_tjanst_guard_398();

-- Uppskattad kostnad per månad i kronor (exklusive avgifter per köp eller per utskick). Inställningen
-- tjanst.kostnad_sek_man (ett objekt typ -> kronor) går före de fasta uppskattningarna.
create function public.zeus_projekt_tjanst_kostnad_398(p_typ text)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare
  v jsonb;
begin
  begin
    v := zeus_installning('tjanst.kostnad_sek_man') -> p_typ;
  exception when others then
    v := null;
  end;
  if v is not null and jsonb_typeof(v) = 'number' and (v #>> '{}')::numeric >= 0 then
    return (v #>> '{}')::numeric;
  end if;
  return case p_typ when 'stripe' then 0 when 'epost' then 0 when 'supabase' then 0
                    when 'doman' then 15 when 'extern_api_nyckel' then 0 end;
end $$;

create function public.zeus_projekt_tjanst_env_398(p_typ text, p_namn text)
returns text language sql immutable set search_path = public as $$
  select case p_typ when 'stripe' then 'STRIPE_SECRET_KEY' when 'epost' then 'EPOST_API_KEY'
                    when 'supabase' then 'SUPABASE_SECRET_KEY'
                    when 'extern_api_nyckel' then left(upper(regexp_replace(coalesce(nullif(p_namn, ''), 'extern'),
                                                    '[^a-z0-9]', '_', 'g')) || '_API_KEY', 64)
         end
$$;

create function public.zeus_projekt_tjanst_text_398(p_typ text)
returns text language sql immutable set search_path = public as $$
  select case p_typ when 'stripe' then 'Stripe (betalning)' when 'epost' then 'e-post (formulär och utskick)'
                    when 'supabase' then 'Supabase (databas och inloggning)' when 'doman' then 'egen domän'
                    when 'extern_api_nyckel' then 'nyckel till en extern tjänst' end
$$;

-- Lägger en krävd tjänst om den saknas. Returnerar radens id (befintlig eller ny).
create function public.zeus_projekt_tjanst_lagg_398(p_project uuid, p_typ text, p_namn text, p_kalla text,
                                                    p_motivering text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
begin
  select id into v_id from zeus_projekt_tjanst
   where project_id = p_project and typ = p_typ and namn = coalesce(p_namn, '');
  if v_id is not null then
    return v_id;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  insert into zeus_projekt_tjanst (project_id, typ, namn, env_namn, kalla, motivering, kostnad_sek_man)
  values (p_project, p_typ, coalesce(p_namn, ''), zeus_projekt_tjanst_env_398(p_typ, coalesce(p_namn, '')), p_kalla,
          left(p_motivering, 1000), zeus_projekt_tjanst_kostnad_398(p_typ))
  on conflict (project_id, typ, namn) do nothing
  returning id into v_id;
  perform set_config('zeus.tjanst_fn', '', true);
  if v_id is null then
    select id into v_id from zeus_projekt_tjanst
     where project_id = p_project and typ = p_typ and namn = coalesce(p_namn, '');
  end if;
  return v_id;
end $$;

-- 2. Kraven ur mandatet, den aktiva planen och acceptanskriterierna. Returnerar antalet tjänster projektet kräver.
create function public.zeus_projekt_tjanst_krav_398(p_project uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare
  m record;
  v_text text := '';
begin
  select mandat, coalesce(acceptanskriterier::text, '') as krit into m
    from zeus_projektmandat where project_id = p_project;
  if found then
    if 'salja' = any(m.mandat) then
      perform zeus_projekt_tjanst_lagg_398(p_project, 'stripe', '', 'mandat',
        'Mandatet salja: projektet får ta betalt, och betalningen kräver ett Stripe-konto med nyckel.');
    end if;
    if 'utskick' = any(m.mandat) then
      perform zeus_projekt_tjanst_lagg_398(p_project, 'epost', '', 'mandat',
        'Mandatet utskick: projektet får skicka e-post, och utskicket kräver en e-postleverantör med nyckel.');
    end if;
    v_text := m.krit;
  end if;
  -- En underfråga: utan plan ska texten ur kriterierna stå kvar (select into utan rad ger null).
  v_text := lower(coalesce(v_text, '') || ' ' || coalesce((select b.delar::text from zeus_byggplaner b
     where b.project_id = p_project and b.status in ('forslag', 'godkand', 'klar')
     order by b.version desc limit 1), ''));
  if v_text ~ '(kontaktformulär|formulär|nyhetsbrev|väntelista|e-post|epost|mejl)' then
    perform zeus_projekt_tjanst_lagg_398(p_project, 'epost', '', 'plan',
      'Planen eller kriterierna tar emot formulär eller skickar e-post; mottagningen behöver en e-postleverantör.');
  end if;
  if v_text ~ '(inloggning|logga in|användarkonto|databas|supabase)' then
    perform zeus_projekt_tjanst_lagg_398(p_project, 'supabase', '', 'plan',
      'Planen eller kriterierna kräver inloggning eller en databas; det kräver ett eget Supabase-projekt.');
  end if;
  if v_text ~ 'egen domän' then
    perform zeus_projekt_tjanst_lagg_398(p_project, 'doman', '', 'plan',
      'Planen eller kriterierna kräver en egen domän i stället för projektets vercel.app-adress.');
  end if;
  if v_text ~ 'api-?nyckel' then
    perform zeus_projekt_tjanst_lagg_398(p_project, 'extern_api_nyckel', '', 'plan',
      'Planen eller kriterierna kräver en extern tjänst med API-nyckel.');
  end if;
  return (select count(*) from zeus_projekt_tjanst where project_id = p_project);
end $$;

-- Planeraren eller molnet begär en tjänst uttryckligen. Bara service_role.
create function public.zeus_projekt_tjanst_begar_398(p_project uuid, p_typ text, p_namn text, p_motivering text)
returns uuid language plpgsql security definer set search_path = public as $$
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnet begär en tjänst (398)';
  end if;
  if p_typ is null or p_typ not in ('stripe', 'epost', 'supabase', 'doman', 'extern_api_nyckel')
     or coalesce(p_namn, '') !~ '^[a-z0-9_-]{0,40}$' or length(coalesce(p_motivering, '')) < 3
     or not exists (select 1 from board_projects where id = p_project) then
    raise exception 'zeus_spärr: okänd tjänst, ogiltigt namn eller okänt projekt (398)';
  end if;
  return zeus_projekt_tjanst_lagg_398(p_project, p_typ, coalesce(p_namn, ''), 'zeus', p_motivering);
end $$;

-- 3. Ägarfrågan för en krävd tjänst: belopp och två tydliga val. Returnerar frågans id.
create function public.zeus_projekt_tjanst_fraga_398(p_tjanst uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  v_namn text;
  v_text text;
  v_bunt text;
  v_id uuid;
  v_kostnad numeric;
begin
  select * into t from zeus_projekt_tjanst where id = p_tjanst for update;
  if t.id is null or t.status <> 'kravs' then
    return null;
  end if;
  v_bunt := 'projektpuls:tjanst:' || t.id;
  select id into v_id from zeus_agarbeslut where bunt = v_bunt and status in ('vantar', 'ja') limit 1;
  if v_id is null then
    select coalesce(name, 'projektet') into v_namn from board_projects where id = t.project_id;
    v_text := zeus_projekt_tjanst_text_398(t.typ);
    v_kostnad := coalesce(t.kostnad_sek_man, 0);
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id,
                                 prioritet, rekommendation, alternativ, bunt, kategori, detaljer)
    values ('ovrigt',
            left(v_namn || ': ' || v_text || ' behövs', 200),
            left('Projektet behöver ' || v_text || '. Skäl: ' || t.motivering || ' Uppskattad kostnad: '
                 || case when v_kostnad > 0 then v_kostnad || ' kr per månad' else 'ingen fast månadskostnad (gratisnivå)' end
                 || case t.typ when 'stripe' then ', plus Stripes avgift per köp.'
                               when 'epost' then '; större volymer kostar enligt leverantörens prislista.'
                               when 'supabase' then '; en betald nivå kostar cirka 270 kr per månad.'
                               when 'doman' then ' (cirka 150-200 kr per år).' else '.' end
                 || ' Inget annat i projektet stoppas medan frågan väntar.', 4000),
            left('Du skaffar kontot eller nyckeln, sparar den under Nycklar och kopplar den till projektet '
                 || '(zeus_projekt_tjanst_koppla_398). Zeus sätter den sedan i projektets Vercel-miljö, aldrig i repot.', 1000),
            'Tjänsten avböjs för projektet, och Claude får ett ärende att planera om projektet utan den.',
            case when v_kostnad > 0 then v_kostnad end, 'projektpuls', t.project_id, 'normal',
            left('Ja om projektet ska ' || case t.typ when 'stripe' then 'ta betalt' when 'epost' then 'ta emot formulär eller skicka e-post'
                 when 'supabase' then 'ha inloggning eller databas' when 'doman' then 'ha egen domän'
                 else 'använda den externa tjänsten' end || '; annars nej.', 500),
            jsonb_build_array(left('Ja: jag skaffar ' || v_text || ' och kopplar nyckeln', 200),
                              left('Nej: planera om utan ' || v_text, 200)),
            v_bunt, case when t.typ = 'extern_api_nyckel' then 'nyckel' else 'konto' end,
            left(jsonb_build_object('tjanst_id', t.id, 'typ', t.typ, 'kalla', t.kalla, 'env_namn', t.env_namn)::text, 20000))
    returning id into v_id;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  update zeus_projekt_tjanst set status = 'fragad', agarbeslut_id = coalesce(v_id, agarbeslut_id) where id = t.id;
  perform set_config('zeus.tjanst_fn', '', true);
  return v_id;
end $$;

-- Ägarens koppling av en sparad nyckel (zeus_secrets, Vault) till projektets tjänst. En domän har ingen nyckel.
create function public.zeus_projekt_tjanst_koppla_398(p_tjanst uuid, p_secret uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  s record;
  v_kind text;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren kopplar en nyckel till ett projekt (398)';
  end if;
  select * into t from zeus_projekt_tjanst where id = p_tjanst for update;
  if t.id is null then
    raise exception 'zeus_spärr: okänd tjänst (398)';
  end if;
  if t.typ = 'doman' then
    if p_secret is not null then
      raise exception 'zeus_spärr: en domän har ingen nyckel (398)';
    end if;
  else
    v_kind := case t.typ when 'stripe' then 'stripe' when 'supabase' then 'supabase' else 'annan' end;
    select z.id, z.kind, z.aktiv into s from zeus_secrets z where z.id = p_secret;
    if s.id is null or s.aktiv is not true or s.kind <> v_kind then
      raise exception 'zeus_spärr: nyckeln saknas, är inaktiv eller är av fel slag (väntat %) (398)', v_kind;
    end if;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  update zeus_projekt_tjanst
     set status = 'klar', secret_id = p_secret, vercel_version = null, vercel_forsok = 0, vercel_fel = null
   where id = t.id;
  perform set_config('zeus.tjanst_fn', '', true);
  if t.agarbeslut_id is not null then
    update zeus_agarbeslut set status = 'inaktuell' where id = t.agarbeslut_id and status = 'vantar';
  end if;
  insert into agent_events (event_type, data)
  values ('projekt_tjanst_kopplad_398', jsonb_build_object('tjanst_id', t.id, 'project_id', t.project_id, 'typ', t.typ));
  return jsonb_build_object('tjanst_id', t.id, 'status', 'klar');
end $$;

-- ================================================================ 4. Vercel-miljön (bara service_role, med lease)
create function public.zeus_projekt_tjanst_ta_398(p_run_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_lease uuid := gen_random_uuid();
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnet sätter projektets miljö (398)';
  end if;
  if p_run_id is null or p_run_id <= 0 then
    raise exception 'zeus_spärr: körningens id saknas (398)';
  end if;
  select t.id, t.project_id, t.env_namn, i.team_id, i.vercel_project into r
    from zeus_projekt_tjanst t
    join zeus_secrets s on s.id = t.secret_id and s.aktiv
    join zeus_projekt_infra i on i.project_id = t.project_id and i.status = 'klar'
   where t.status = 'klar' and t.typ <> 'doman' and t.env_namn is not null
     and i.vercel_project ~ '^prj_[A-Za-z0-9]+$' and i.team_id ~ '^team_[A-Za-z0-9]+$'
     and t.vercel_version is distinct from s.nyckel_satt_den
     and (t.lease_until is null or t.lease_until < now()) and t.vercel_forsok < 3
   order by t.uppdaterad_at, t.id
   limit 1
   for update of t skip locked;
  if r.id is null then
    return null;
  end if;
  perform set_config('zeus.tjanst_fn', '1', true);
  update zeus_projekt_tjanst set lease = v_lease, lease_until = now() + interval '10 minutes', lease_run = p_run_id
   where id = r.id;
  perform set_config('zeus.tjanst_fn', '', true);
  return jsonb_build_object('tjanst_id', r.id, 'project_id', r.project_id, 'team_id', r.team_id,
                            'vercel_project', r.vercel_project, 'env_namn', r.env_namn, 'lease', v_lease,
                            'run_id', p_run_id);
end $$;

create function public.zeus_projekt_tjanst_lease_398(p_tjanst uuid, p_lease uuid, p_run_id bigint)
returns zeus_projekt_tjanst language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnet sätter projektets miljö (398)';
  end if;
  select * into t from zeus_projekt_tjanst where id = p_tjanst;
  if t.id is null or t.lease is distinct from p_lease or t.lease_run is distinct from p_run_id
     or t.lease_until is null or t.lease_until < now() or t.status <> 'klar' then
    raise exception 'zeus_spärr: tjänstens lease gäller inte (398)';
  end if;
  return t;
end $$;

-- Vercel-nyckeln för exakt den här leasen (samma källa som infrastrukturens, zeus_edge_read_secret).
create function public.zeus_projekt_tjanst_nyckel_398(p_tjanst uuid, p_lease uuid, p_run_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
begin
  t := zeus_projekt_tjanst_lease_398(p_tjanst, p_lease, p_run_id);
  insert into agent_events (event_type, data) values ('projekt_tjanst_nyckel_398',
    jsonb_build_object('tjanst_id', t.id, 'project_id', t.project_id, 'run_id', p_run_id, 'kind', 'vercel'));
  return zeus_edge_read_secret('zeus', 'vercel');
end $$;

-- Hemligheten ur Vault för exakt den här leasen. Läsningen granskas i zeus_secret_audit (utan värdet).
create function public.zeus_projekt_tjanst_varde_398(p_tjanst uuid, p_lease uuid, p_run_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  vid uuid;
  v text;
begin
  t := zeus_projekt_tjanst_lease_398(p_tjanst, p_lease, p_run_id);
  select z.vault_secret_id into vid from zeus_secrets z where z.id = t.secret_id and z.aktiv;
  if vid is null then
    raise exception 'zeus_spärr: tjänstens nyckel är inaktiv (398)';
  end if;
  select decrypted_secret into v from vault.decrypted_secrets where id = vid;
  if v is null or length(v) < 8 then
    raise exception 'zeus_spärr: tjänstens nyckel kunde inte läsas (398)';
  end if;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  values (t.secret_id, 'läst för projektets Vercel-miljö', 'molnet (provision, 398)',
          left(t.project_id::text || ' ' || coalesce(t.env_namn, ''), 200));
  perform set_config('zeus.secret_fn', '', true);
  return v;
end $$;

create function public.zeus_projekt_tjanst_resultat_398(p_tjanst uuid, p_lease uuid, p_run_id bigint, p_resultat jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t zeus_projekt_tjanst;
  v_ok boolean := coalesce((p_resultat ->> 'ok')::boolean, false);
  v_kod text := coalesce(p_resultat ->> 'code', 'okand');
  v_version timestamptz;
  v_forsok int;
begin
  t := zeus_projekt_tjanst_lease_398(p_tjanst, p_lease, p_run_id);
  if v_kod !~ '^[a-z_]{1,40}$' then
    v_kod := 'okand';
  end if;
  select z.nyckel_satt_den into v_version from zeus_secrets z where z.id = t.secret_id;
  perform set_config('zeus.tjanst_fn', '1', true);
  if v_ok then
    update zeus_projekt_tjanst
       set vercel_version = v_version, vercel_satt_at = now(), vercel_forsok = 0, vercel_fel = null,
           lease = null, lease_until = null, lease_run = null
     where id = t.id;
  else
    update zeus_projekt_tjanst
       set vercel_forsok = vercel_forsok + 1, vercel_fel = v_kod, lease = null, lease_until = null, lease_run = null
     where id = t.id
    returning vercel_forsok into v_forsok;
  end if;
  perform set_config('zeus.tjanst_fn', '', true);
  insert into agent_events (event_type, data) values ('projekt_tjanst_vercel_398',
    jsonb_build_object('tjanst_id', t.id, 'project_id', t.project_id, 'ok', v_ok, 'kod', case when v_ok then null else v_kod end));
  if not v_ok and v_forsok >= 3 then
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:vercelenv:' || t.id,
      'ansvarig', 'claude', 'project_id', t.project_id, 'migration', '398',
      'rubrik', 'Projektets Vercel-miljö kunde inte sättas (' || t.typ || ')',
      'beskrivning', 'Tre försök att sätta ' || coalesce(t.env_namn, '?') || ' i projektets Vercel-projekt misslyckades; '
                     || 'senaste felkod ' || v_kod || '. Hemligheten finns kvar i Vault.',
      'nasta_atgard', 'Utred felkoden (behörighet, projekt-id eller Vercels svar) och nollställ försöken när orsaken är rättad.',
      'underlag', jsonb_build_object('tjanst_id', t.id, 'kod', v_kod)));
  end if;
  return jsonb_build_object('tjanst_id', t.id, 'status', case when v_ok then 'satt' else 'fel' end);
end $$;

-- ================================================================ 5. avstämningen (ägarens knapp-/RPC-väg)
create function public.zeus_avstamning_agare_398(p_anrop uuid, p_kostnad_sek numeric default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l record;
  c record;
  v_kostnad numeric;
  v_prov jsonb := '[]'::jsonb;
  v_svar jsonb;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren stämmer av ett osäkert anrop (398)';
  end if;
  select id, workspace_id, provider, model, kostnad_sek, status into l from zeus_vaxel_log where id = p_anrop;
  if l.id is null or l.status <> 'osaker' then
    raise exception 'zeus_spärr: anropet är inte osäkert (398)';
  end if;
  -- Utan belopp bokförs hela reservationen: den övre gränsen, aldrig en gissning nedåt.
  v_kostnad := coalesce(p_kostnad_sek, l.kostnad_sek);
  perform zeus_vaxel_avstam(p_anrop, v_kostnad);
  update zeus_agarbeslut set status = 'inaktuell'
   where bunt = 'projektpuls:avst:' || p_anrop and status = 'vantar';
  for c in select m.id, m.version from zeus_modellanslutningar m
            where m.workspace_id = l.workspace_id and m.provider = l.provider and m.model = l.model
              and m.access_path = 'vaxel' and m.status = 'reconcile' loop
    begin
      if zeus_modellanslutning_avstamd(c.id) then
        v_svar := zeus_modellanslutning_atgard(c.id, 'probe_now', c.version, gen_random_uuid(), null, null, null);
      else
        v_svar := jsonb_build_object('accepted', false, 'reason', 'reconciliation_required');
      end if;
    exception when others then
      v_svar := jsonb_build_object('accepted', false, 'reason', left(sqlerrm, 120));
    end;
    v_prov := v_prov || jsonb_build_object('anslutning', c.id, 'svar', v_svar);
  end loop;
  insert into agent_events (event_type, data) values ('avstamning_agare_398',
    jsonb_build_object('anrop_id', p_anrop, 'kostnad_sek', v_kostnad, 'reservation_sek', l.kostnad_sek, 'prov', v_prov));
  return jsonb_build_object('anrop_id', p_anrop, 'kostnad_sek', v_kostnad, 'anslutningar', v_prov);
end $$;

-- ================================================================ 6. projektpulsen
create function public.zeus_projektpuls_projekt_398(p_task_projekt uuid, p_board uuid, p_goal text)
returns uuid language sql stable security definer set search_path = public as $$
  select coalesce(p_task_projekt, p_board, zeus_kalluppdrag_projekt(coalesce(p_goal, '')),
                  (select p.id from board_projects p where strpos(coalesce(p_goal, ''), p.id::text) > 0
                    order by p.created_at limit 1))
$$;

-- Livstecken för ett projekt: väntande uppdrag, öppet ärende (utom 398:s egen stillhetsflagga), väntande ägarfråga
-- eller en händelse inom fönstret.
create function public.zeus_projektpuls_livstecken_398(p uuid, p_fonster interval)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from agent_tasks t
                  where t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                    and (t.projekt_id = p or t.board_project_id = p or strpos(coalesce(t.goal, ''), p::text) > 0))
      or exists (select 1 from zeus_arende a where a.project_id = p and a.status in ('oppen', 'pagar')
                    and a.signatur <> 'projektpuls:still:' || p)
      or exists (select 1 from zeus_agarbeslut b where b.project_id = p and b.status = 'vantar')
      or exists (select 1 from agent_tasks t
                  where greatest(t.created_at, coalesce(t.completed_at, t.created_at)) > now() - p_fonster
                    and (t.projekt_id = p or t.board_project_id = p or strpos(coalesce(t.goal, ''), p::text) > 0))
      or exists (select 1 from zeus_byggorder o where o.project_id = p and o.uppdaterad_at > now() - p_fonster)
$$;

create function public.zeus_projektpuls_398()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  p record;
  r record;
  v_fonster interval;
  v_max int;
  v_nya int := 0;
  v_stangda int := 0;
  v_fel int := 0;
  v_projekt uuid;
  v_bunt text;
  v_namn text;
begin
  begin
    v_fonster := make_interval(hours => greatest(1, least(168, coalesce((zeus_installning('projektpuls.tyst_timmar') #>> '{}')::int, 24))));
  exception when others then v_fonster := interval '24 hours';
  end;
  begin
    v_max := greatest(1, least(100, coalesce((zeus_installning('projektpuls.max_nya') #>> '{}')::int, 20)));
  exception when others then v_max := 20;
  end;

  -- a. Stäng 398:s ärenden vars orsak är borta.
  update zeus_arende z set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
         utfall = 'Orsaken är borta (398).'
   where z.kalla = 'projektpuls' and z.status in ('oppen', 'pagar') and (
         (z.signatur like 'projektpuls:still:%' and zeus_projektpuls_livstecken_398(z.project_id, v_fonster))
      or (z.signatur like 'projektpuls:felko:%' and not exists (select 1 from agent_tasks t
            where t.id = z.task_id and t.i_felko))
      or (z.signatur like 'projektpuls:infra:%' and not exists (select 1 from zeus_projekt_infra i
            where i.project_id = z.project_id and i.status = 'vantar'))
      or (z.signatur like 'projektpuls:kvitto:%' and not exists (select 1 from (
            select k.status from zeus_projekt_leveranskvitton k where k.project_id = z.project_id
             order by k.created_at desc limit 1) s where s.status = 'ofullstandig')));
  get diagnostics v_stangda = row_count;
  -- Frågor om avstämning för anrop som redan är avstämda blir inaktuella.
  update zeus_agarbeslut b set status = 'inaktuell'
   where b.bunt like 'projektpuls:avst:%' and b.status = 'vantar'
     and not exists (select 1 from zeus_vaxel_log l
                      where l.id::text = substring(b.bunt from 18) and l.status = 'osaker');

  -- b. Varje aktivt projekt: tjänster och invarianten.
  for p in select b.id, b.name from board_projects b
            where b.status = 'aktiv' and b.closed_at is null and not zeus_projekt_pausar(b.id)
              and not exists (select 1 from zeus_projekt_infra i where i.project_id = b.id and i.sjalv)
            order by b.created_at loop
    begin
      perform zeus_projekt_tjanst_krav_398(p.id);
      for r in select t.id from zeus_projekt_tjanst t where t.project_id = p.id and t.status = 'kravs' order by t.created_at loop
        exit when v_nya >= v_max;
        if zeus_projekt_tjanst_fraga_398(r.id) is not null then
          v_nya := v_nya + 1;
        end if;
      end loop;
      if v_nya < v_max and not zeus_projektpuls_livstecken_398(p.id, v_fonster) then
        perform zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:still:' || p.id, 'ansvarig', 'claude',
          'project_id', p.id, 'migration', '398',
          'rubrik', left('Projektet står utan nästa steg: ' || coalesce(p.name, p.id::text), 200),
          'beskrivning', 'Projektet har inget väntande uppdrag, inget öppet ärende, ingen väntande ägarfråga och ingen '
                         || 'händelse de senaste ' || extract(epoch from v_fonster)::int / 3600 || ' timmarna (398).',
          'nasta_atgard', 'Läs projektets läge och lägg nästa steg (uppdrag, plan eller ägarfråga) inom mandatet.',
          'underlag', jsonb_build_object('fonster_timmar', extract(epoch from v_fonster)::int / 3600)));
        v_nya := v_nya + 1;
      end if;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls398_fel', jsonb_build_object('project_id', p.id, 'del', 'projekt', 'fel', left(sqlerrm, 300)));
    end;
  end loop;

  -- c. Felkö utan ärende: inget öppet ärende med uppdragets task_id och ingen stoppvaktsrad för uppdraget.
  for r in select t.id, t.goal, t.felko_orsak, t.projekt_id, t.board_project_id from agent_tasks t
            where t.i_felko and t.felko_at between now() - interval '14 days' and now() - interval '2 hours'
              and not exists (select 1 from zeus_arende a where a.task_id = t.id and a.status in ('oppen', 'pagar'))
              and not exists (select 1 from zeus_stoppvakt s where s.task_id = t.id)
            order by t.felko_at loop
    exit when v_nya >= v_max;
    begin
      v_projekt := zeus_projektpuls_projekt_398(r.projekt_id, r.board_project_id, r.goal);
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:felko:' || r.id, 'ansvarig', 'claude',
        'project_id', v_projekt, 'task_id', r.id, 'migration', '398',
        'rubrik', left('Uppdrag i felkön utan ansvarig: ' || coalesce(substring(r.goal from 1 for 120), r.id::text), 200),
        'beskrivning', left('Uppdraget ligger i felkön sedan över två timmar utan ärende eller stoppvaktsfråga. Felköns orsak: '
                            || coalesce(r.felko_orsak, 'saknas'), 4000),
        'nasta_atgard', 'Läs felet i uppdragets agent_events och kör om, avfärda eller rätta orsaken; vid pengar, konto eller nyckel: ställ ägarfrågan.'));
      v_nya := v_nya + 1;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (task_id, event_type, data)
      values (r.id, 'projektpuls398_fel', jsonb_build_object('del', 'felko', 'fel', left(sqlerrm, 300)));
    end;
  end loop;

  -- d. Infrastrukturrad 'vantar' över två timmar.
  for r in select i.project_id, i.slug, i.repo, i.attempts from zeus_projekt_infra i
            where i.status = 'vantar' and coalesce(i.checked_at, i.created_at) < now() - interval '2 hours' loop
    exit when v_nya >= v_max;
    begin
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:infra:' || r.project_id, 'ansvarig', 'claude',
        'project_id', r.project_id, 'migration', '398',
        'rubrik', left('Projektets infrastruktur väntar sedan över två timmar: ' || r.slug, 200),
        'beskrivning', left('Infrastrukturraden för ' || coalesce(r.repo, '?') || ' står vantar med ' || coalesce(r.attempts, 0)
                            || ' försök. Ingen körning har tagit den.', 4000),
        'nasta_atgard', 'Kontrollera arbetsflödet zeus-project-infrastructure och radens lease; kör om eller rätta orsaken.'));
      v_nya := v_nya + 1;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls398_fel', jsonb_build_object('project_id', r.project_id, 'del', 'infra', 'fel', left(sqlerrm, 300)));
    end;
  end loop;

  -- e. Osäker reservation utan ägarfråga: en fråga per anrop, med knappen (svaret ja) och RPC-vägen.
  for r in select l.id, l.provider, l.model, l.kostnad_sek, l.created_at, t.id as task_id, t.goal, t.projekt_id,
                  t.board_project_id
             from zeus_vaxel_log l left join agent_tasks t on t.id = l.task_id
            where l.status = 'osaker'
              and not exists (select 1 from zeus_agarbeslut b where b.bunt = 'projektpuls:avst:' || l.id
                                and b.status <> 'inaktuell')
            order by l.created_at loop
    exit when v_nya >= v_max;
    begin
      v_projekt := zeus_projektpuls_projekt_398(r.projekt_id, r.board_project_id, r.goal);
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, kostnad_sek, fragat_av, project_id,
                                   prioritet, rekommendation, alternativ, bunt, kategori, detaljer)
      values ('ovrigt',
              left('Osäker modellkostnad att stämma av: ' || r.kostnad_sek || ' kr (' || r.provider || '/' || r.model || ')', 200),
              left('Ett modellanrop ' || to_char(r.created_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
                   || ' fick inget säkert kvitto, så hela reservationen (' || r.kostnad_sek || ' kr) står som osäker. '
                   || 'Så länge den står kvar spärras modellen för nya anrop och uppdraget kan inte göras om. '
                   || 'Ja bokför hela reservationen som kostnad (den övre gränsen) och begär ett kontrollprov av modellen. '
                   || 'Vet du det exakta beloppet: select zeus_avstamning_agare_398(''' || r.id || ''', <belopp>).', 4000),
              'Hela reservationen bokförs som kostnad, spärren hävs och modellen provas igen med ett kontrollprov.',
              'Ingenting bokförs; du stämmer av med exakt belopp med zeus_avstamning_agare_398 när du vet det.',
              r.kostnad_sek, 'projektpuls', v_projekt, 'hog',
              'Ja, om du inte har ett exakt belopp från leverantören: reservationen är den övre gränsen.',
              jsonb_build_array(left('Ja: bokför ' || r.kostnad_sek || ' kr och häv spärren', 200),
                                'Nej: jag stämmer av med exakt belopp själv'),
              'projektpuls:avst:' || r.id, 'pengar_ut',
              left(jsonb_build_object('anrop_id', r.id, 'task_id', r.task_id, 'provider', r.provider, 'model', r.model,
                                      'rpc', 'zeus_avstamning_agare_398(anrop_id, kostnad_sek)')::text, 20000));
      v_nya := v_nya + 1;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls398_fel', jsonb_build_object('anrop_id', r.id, 'del', 'avstamning', 'fel', left(sqlerrm, 300)));
    end;
  end loop;

  -- f. Senaste leveranskvittot 'ofullstandig' utan uppföljning (400:s kvittoärenden återanvänds).
  for r in select s.project_id, s.order_id, s.saknas from (
             select distinct on (k.project_id) k.project_id, k.order_id, k.saknas, k.status, k.created_at
               from zeus_projekt_leveranskvitton k
              order by k.project_id, k.created_at desc) s
            where s.status = 'ofullstandig' and s.created_at between now() - interval '14 days' and now() - interval '30 minutes'
              and not exists (select 1 from zeus_arende a where a.project_id = s.project_id and a.status in ('oppen', 'pagar')
                                and a.kalla in ('leveranskvitto', 'leveranskvitto_prov')) loop
    exit when v_nya >= v_max;
    begin
      perform zeus_arende_oppna(jsonb_build_object(
        'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:kvitto:' || r.project_id, 'ansvarig', 'claude',
        'project_id', r.project_id, 'migration', '398',
        'order_id', (select o.id from zeus_byggorder o where o.id = r.order_id),
        'rubrik', 'Leveranskvittot är ofullständigt utan uppföljning',
        'beskrivning', left('Projektets senaste leveranskvitto står ofullständigt. Saknas: '
                            || coalesce(array_to_string(r.saknas, ', '), 'okänt') || '.', 4000),
        'nasta_atgard', 'Pröva kvittot igen eller rätta det som saknas (provet, besöksraden eller adressen).'));
      v_nya := v_nya + 1;
    exception when others then
      v_fel := v_fel + 1;
      insert into agent_events (event_type, data)
      values ('projektpuls398_fel', jsonb_build_object('project_id', r.project_id, 'del', 'kvitto', 'fel', left(sqlerrm, 300)));
    end;
  end loop;

  insert into agent_events (event_type, data)
  values ('projektpuls_398', jsonb_build_object('nya', v_nya, 'stangda', v_stangda, 'fel', v_fel, 'max', v_max));
  return jsonb_build_object('nya', v_nya, 'stangda', v_stangda, 'fel', v_fel);
end $$;

-- ================================================================ 7. svaren
create function public.zeus_projektpuls_svar_398()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_id uuid;
  t zeus_projekt_tjanst;
begin
  begin
    if new.bunt like 'projektpuls:avst:%' then
      if new.status = 'ja' then
        perform zeus_avstamning_agare_398(substring(new.bunt from 18)::uuid, null);
      end if;
    elsif new.bunt like 'projektpuls:tjanst:%' then
      v_id := substring(new.bunt from 20)::uuid;
      select * into t from zeus_projekt_tjanst where id = v_id;
      if t.id is not null and t.status in ('kravs', 'fragad') then
        perform set_config('zeus.tjanst_fn', '1', true);
        update zeus_projekt_tjanst set status = case when new.status = 'ja' then 'vantar_agare' else 'avbojd' end
         where id = t.id;
        perform set_config('zeus.tjanst_fn', '', true);
        if new.status = 'nej' then
          perform zeus_arende_oppna(jsonb_build_object(
            'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:avbojd:' || t.id, 'ansvarig', 'claude',
            'project_id', t.project_id, 'migration', '398',
            'rubrik', left('Planera om utan ' || zeus_projekt_tjanst_text_398(t.typ), 200),
            'beskrivning', 'Ägaren avböjde ' || zeus_projekt_tjanst_text_398(t.typ) || ' för projektet. Skäl till kravet: '
                           || t.motivering,
            'nasta_atgard', 'Föreslå en planändring som når projektets mål utan tjänsten, eller beskriv varför det inte går.'));
        end if;
      end if;
    end if;
  exception when others then
    insert into agent_events (event_type, data)
    values ('projektpuls398_svar_fel', jsonb_build_object('agarbeslut_id', new.id, 'bunt', new.bunt, 'fel', left(sqlerrm, 300)));
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'projektpuls', 'signatur', 'projektpuls:svarfel:' || new.id, 'ansvarig', 'claude',
      'project_id', new.project_id, 'migration', '398',
      'rubrik', 'Ägarens svar kunde inte verkställas (398)',
      'beskrivning', left('Svaret ' || new.status || ' på ' || new.rubrik || ' gav felet: ' || sqlerrm, 4000),
      'nasta_atgard', 'Verkställ svaret för hand och rätta orsaken.'));
  end;
  return null;
end $$;
create trigger zeus_projektpuls_svar_398 after update of status on public.zeus_agarbeslut
  for each row when (new.bunt like 'projektpuls:%' and old.status = 'vantar' and new.status in ('ja', 'nej'))
  execute function public.zeus_projektpuls_svar_398();

-- ================================================================ rättigheter
alter table public.zeus_projekt_tjanst enable row level security;
create policy zeus_projekt_tjanst_agare on public.zeus_projekt_tjanst
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projekt_tjanst from public, anon, authenticated, service_role;
grant select on public.zeus_projekt_tjanst to authenticated;

revoke all on function public.zeus_projekt_tjanst_guard_398() from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_kostnad_398(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_env_398(text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_text_398(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_lagg_398(uuid, text, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_krav_398(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_begar_398(uuid, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_fraga_398(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_koppla_398(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_ta_398(bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_lease_398(uuid, uuid, bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_nyckel_398(uuid, uuid, bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_varde_398(uuid, uuid, bigint) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_tjanst_resultat_398(uuid, uuid, bigint, jsonb) from public, anon, authenticated, service_role;
revoke all on function public.zeus_avstamning_agare_398(uuid, numeric) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_projekt_398(uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_livstecken_398(uuid, interval) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_398() from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektpuls_svar_398() from public, anon, authenticated, service_role;
-- Ägaren (Kommandobryggan) kopplar en nyckel och stämmer av; funktionerna prövar is_admin själva.
grant execute on function public.zeus_projekt_tjanst_koppla_398(uuid, uuid) to authenticated;
grant execute on function public.zeus_avstamning_agare_398(uuid, numeric) to authenticated;
-- Molnet: begära en tjänst och sätta projektets Vercel-miljö, alltid med lease.
grant execute on function public.zeus_projekt_tjanst_begar_398(uuid, text, text, text) to service_role;
grant execute on function public.zeus_projekt_tjanst_ta_398(bigint) to service_role;
grant execute on function public.zeus_projekt_tjanst_nyckel_398(uuid, uuid, bigint) to service_role;
grant execute on function public.zeus_projekt_tjanst_varde_398(uuid, uuid, bigint) to service_role;
grant execute on function public.zeus_projekt_tjanst_resultat_398(uuid, uuid, bigint, jsonb) to service_role;

do $cron398$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-projektpuls', '41 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_projektpuls_398()$c$);
  end if;
end $cron398$;

-- ================================================================ självtestet
-- Läser bara det installerade schemat. Beteendet prövas i tests/db/projektpuls_398.sql.
create function public.zeus_selftest_projektpuls_398()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $$
  select 'Tabell och RLS', exists (select 1 from pg_class c where c.oid = 'public.zeus_projekt_tjanst'::regclass
                                     and c.relrowsecurity)
         and exists (select 1 from pg_policies where tablename = 'zeus_projekt_tjanst'
                       and policyname = 'zeus_projekt_tjanst_agare' and cmd = 'SELECT')
         and not has_table_privilege('authenticated', 'public.zeus_projekt_tjanst', 'INSERT')
         and not has_table_privilege('service_role', 'public.zeus_projekt_tjanst', 'SELECT')
         and not has_table_privilege('anon', 'public.zeus_projekt_tjanst', 'SELECT'),
         'Tjänsteregistret har RLS med ägarens läspolicy och ingen skrivrätt för API-rollerna'
  union all
  select 'Ingen hemlighet i registret', not exists (select 1 from information_schema.columns
           where table_schema = 'public' and table_name = 'zeus_projekt_tjanst'
             and column_name ~ '(varde|value|nyckel$|token|hemlighet)'),
         'Registret bär bara Vault-referensen (secret_id), aldrig hemligheten'
  union all
  select 'Vakt', exists (select 1 from pg_trigger where tgname = 'zeus_projekt_tjanst_guard_398' and tgenabled = 'O'),
         'Registret skrivs bara av 398:s funktioner'
  union all
  select 'Molnets rättigheter', has_function_privilege('service_role', 'public.zeus_projekt_tjanst_varde_398(uuid,uuid,bigint)', 'EXECUTE')
         and not has_function_privilege('authenticated', 'public.zeus_projekt_tjanst_varde_398(uuid,uuid,bigint)', 'EXECUTE')
         and not has_function_privilege('anon', 'public.zeus_projekt_tjanst_varde_398(uuid,uuid,bigint)', 'EXECUTE')
         and not has_function_privilege('service_role', 'public.zeus_projektpuls_398()', 'EXECUTE')
         and not has_function_privilege('authenticated', 'public.zeus_projektpuls_398()', 'EXECUTE'),
         'Bara molnet läser en hemlighet med lease; pulsen körs bara av cron'
  union all
  select 'Ägarens väg', has_function_privilege('authenticated', 'public.zeus_avstamning_agare_398(uuid,numeric)', 'EXECUTE')
         and has_function_privilege('authenticated', 'public.zeus_projekt_tjanst_koppla_398(uuid,uuid)', 'EXECUTE')
         and not has_function_privilege('anon', 'public.zeus_avstamning_agare_398(uuid,numeric)', 'EXECUTE'),
         'Ägaren stämmer av och kopplar nycklar; funktionerna prövar is_admin'
  union all
  select 'Svaren', exists (select 1 from pg_trigger where tgname = 'zeus_projektpuls_svar_398'
                             and tgrelid = 'public.zeus_agarbeslut'::regclass and tgenabled = 'O'),
         'Ett svar på pulsens frågor verkställs av triggern'
  union all
  select 'Fast search_path', not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname ~ '_398$' and p.proconfig is null),
         'Alla 398:s funktioner har fast search_path'
$$;
revoke all on function public.zeus_selftest_projektpuls_398() from public, anon, authenticated, service_role;
