-- körs efter: 145
-- 143: tillägg i pågående projekt och versionsgrinden (kontraktet docs/TILLAGG-KONTRAKT.md, FRYST rev 6, #123).
--
-- Ägaren lägger till ett krav i ett pågående projekt. Varje tillägg blir en ny version av
-- produktkraven (140). Byggare, granskare och slutgrindar binds till den version de faktiskt
-- hanterat, så att en äldre körning aldrig slutkvitterar en nyare version.
--
--   zeus_projekt_tillagg                 Tilläggen, bara nya rader (4.1).
--   zeus_projekt_krav_innehall           Vilka tillägg varje kravversion innehåller, med bärartext (4.2).
--   zeus_projekt_tillagg_handelser       Tilläggens händelser; status härleds ur dem (4.3).
--   zeus_projekt_kravbindning            Den frysta leveranstupeln (4.4).
--   zeus_projekt_krav_forslag            Zeus förslag om sammanslagning vid 30 krav (5.4).
--   zeus_projekt_krav_tillampning        Markerar en version skapad av en godkänd sammanslagning (4.2, R7).
--   agent_tasks.kravversion/kravhash     Versionen uppdraget arbetar mot (4.5, 7.1).
--   zeus_projektbyggen.levererad_kravbindning, zeus_granskningar.kravversion/kravhash/verifierade_tillagg (4.5).
--
--   zeus_projekt_lagg_till                     Ägaren: ett tillägg (5.1).
--   zeus_projekt_tillagg_status (vy)           Ägaren: status per tillägg (5.2).
--   zeus_projekt_forlopp (vy, utökad)          kravversion, levererad_kravversion, tillagg_vantar, vantar_pa (5.3).
--   zeus_projekt_sammanslagning_begar/spara/godkann/avvisa   Sammanslagning (5.4).
--   zeus_projekt_tillagg_vantar_pa             Varför inget har startat (6.2), utan sidoeffekt.
--   zeus_projekt_dispatch / zeus_projekt_uppdrag   Klart projekt med väntande tillägg får bygg (6.1).
--   zeus_projekt_lage                          Kraven för uppdragets version (7.1).
--   zeus_projekt_kravkontroll                  Ombindning före frysning (7.2).
--   zeus_granskning_spara (ny signatur)        Granskningen binds till versionen den läste (4.5, R5).
--   zeus_projekt_frys_kravbindning             PC: frysning före pushen (4.4, fas A).
--   zeus_projekt_kvitto / zeus_projekt_klar    PC: slutgrindar med p_kravbindning (7.3); gamla signaturer tas bort.
--   zeus_projekt_leverans_verifierad           PC: levererad och verifierad först efter positiv efterkontroll.
--   zeus_projekt_leveransavstamning (tabell)   R4: avstämningspunkt efter första externa effekten.
--   zeus_projekt_leverans_lage / _parkera      R4: osäkert slutkvitto parkerar uppdraget; omstart stämmer av.
--   zeus_projekt_klar_begar                    R4: agentens klart-begäran sparas beständigt.
--
-- Allt är additivt utom de två pensionerade PC-signaturerna (7.3). Ingen befintlig data tas bort
-- eller skrivs över; öppna projektuppdrag får senaste kravversionen. Moln- och publiceringsgrindarna
-- (134-137) och handlern för krav_sammanslagning kopplas av Codex (kontraktet 9.1).
--
-- Körordning: 145 ligger redan i drift och 143 körs efter den, i drift och i CI (raden "körs efter"
-- överst läses av tests/db/selftest.sh). 145 definierar om projektbyggets självtest; 143:s version ska gälla.

-- ================================================================ hjälpfunktioner

create or replace function zeus_krav_norm(p text)
returns text language sql immutable set search_path = public as $$
  select lower(btrim(p));
$$;

-- Produktkravens sha256 räknas som i 140.
create or replace function zeus_produktkrav_sha(p_bestallda jsonb, p_acceptans jsonb, p_forslag jsonb)
returns text language sql immutable set search_path = public as $$
  select encode(sha256(convert_to(jsonb_build_object('bestallda', p_bestallda, 'acceptans', p_acceptans,
                                                     'forslag', p_forslag)::text, 'UTF8')), 'hex');
$$;

-- Senaste kravversionen, eller null.
create or replace function zeus_projekt_krav_senaste(p_projekt uuid)
returns zeus_projekt_produktkrav language sql stable security definer set search_path = public as $$
  select * from zeus_projekt_produktkrav where project_id = p_projekt order by version desc limit 1;
$$;

-- ================================================================ 4.1 tilläggen

create table zeus_projekt_tillagg (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  request_id uuid not null,
  text text not null check (length(text) between 10 and 1000 and text = btrim(text)),
  bas_version int not null check (bas_version >= 0),
  kravversion int not null check (kravversion >= 1),
  created_at timestamptz not null default now(),
  unique (project_id, request_id)
);
comment on table zeus_projekt_tillagg is
  'Ägarens tillägg i ett pågående projekt (143, 4.1). Varje tillägg skapar en ny version av produktkraven. Bara nya rader via zeus_projekt_lagg_till.';

-- ================================================================ 4.2 kravversionens innehåll

create table zeus_projekt_krav_innehall (
  project_id uuid not null references board_projects (id),
  version int not null check (version >= 1),
  tillagg_id bigint not null references zeus_projekt_tillagg (id),
  bar_text text not null,
  primary key (project_id, version, tillagg_id)
);
comment on table zeus_projekt_krav_innehall is
  'Vilka tillägg varje kravversion innehåller, och vilken kravtext som bär dem (143, 4.2). Fylls av databasen; bara nya rader.';

-- ================================================================ 4.3 händelser

create table zeus_projekt_tillagg_handelser (
  id bigint generated always as identity primary key,
  tillagg_id bigint not null references zeus_projekt_tillagg (id),
  status text not null check (status in ('mottagen', 'inplanerad', 'byggs', 'verifierad', 'hinder', 'ersatt')),
  task_id uuid references agent_tasks (id),
  kravversion int,
  commit_sha text check (commit_sha is null or commit_sha ~ '^[0-9a-f]{40}$'),
  url text check (url is null or url ~ '^https://'),
  hinder text check (hinder is null or length(hinder) between 1 and 1000),
  created_at timestamptz not null default now(),
  check ((status = 'verifierad') = (commit_sha is not null)),
  check (url is null or status = 'verifierad'),
  check ((status = 'hinder') = (hinder is not null))
);
create index zeus_projekt_tillagg_handelser_tillagg on zeus_projekt_tillagg_handelser (tillagg_id, id desc);
comment on table zeus_projekt_tillagg_handelser is
  'Tilläggens händelser (143, 4.3). Status är den senaste händelsen; historiken skrivs aldrig över.';

-- ================================================================ 4.4 den frysta leveranstupeln

create table zeus_projekt_kravbindning (
  id bigint generated always as identity primary key,
  task_id uuid not null references agent_tasks (id),
  kravversion int not null check (kravversion >= 0),
  kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$'),
  commit_sha text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  paket_sha256 text check (paket_sha256 is null or paket_sha256 ~ '^[0-9a-f]{64}$'),
  run_id bigint,
  run_attempt bigint,
  granskning_id uuid not null references zeus_granskningar (id),
  frusen_at timestamptz not null default now(),
  check ((kravversion = 0) = (kravhash is null))
);
create unique index zeus_projekt_kravbindning_unik
  on zeus_projekt_kravbindning (task_id, commit_sha, coalesce(run_id, 0), coalesce(run_attempt, 0));
comment on table zeus_projekt_kravbindning is
  'Den frysta leveranstupeln (143, 4.4): uppdrag, kravversion, kravhash, commit och den godkända granskningen. Ändras aldrig.';

-- ================================================================ 5.4 sammanslagning

create table zeus_projekt_krav_forslag (
  id bigint generated always as identity primary key,
  project_id uuid not null references board_projects (id),
  request_id uuid not null,
  bas_version int not null check (bas_version >= 1),
  vantande_text text not null check (length(vantande_text) between 10 and 1000 and vantande_text = btrim(vantande_text)),
  task_id uuid references agent_tasks (id),
  grupper jsonb check (grupper is null or jsonb_typeof(grupper) = 'array'),
  status text not null default 'begard'
    check (status in ('begard', 'foreslagen', 'godkand', 'avvisad', 'inaktuell', 'hinder')),
  ny_version int,
  hinder text check (hinder is null or length(hinder) between 1 and 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (project_id, request_id),
  check ((status = 'foreslagen' or status = 'godkand') <= (grupper is not null)),
  check ((status = 'godkand') = (ny_version is not null))
);
create unique index zeus_projekt_krav_forslag_ett_oppet
  on zeus_projekt_krav_forslag (project_id) where status in ('begard', 'foreslagen');
comment on table zeus_projekt_krav_forslag is
  'Zeus förslag om att slå ihop krav när ett projekt har 30 (143, 5.4). Ägaren godkänner eller avvisar; inget slås ihop annars.';

create table zeus_projekt_krav_tillampning (
  project_id uuid not null references board_projects (id),
  version int not null check (version >= 1),
  forslag_id bigint not null references zeus_projekt_krav_forslag (id),
  created_at timestamptz not null default now(),
  primary key (project_id, version)
);
comment on table zeus_projekt_krav_tillampning is
  'En rad per kravversion som skapats av en godkänd sammanslagning (143, 4.2 och C2 R7). Skrivs före versionen.';

-- ================================================================ 4.5 nya kolumner

alter table agent_tasks add column kravversion int check (kravversion is null or kravversion >= 0);
alter table agent_tasks add column kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$');
alter table zeus_projektbyggen add column levererad_kravbindning bigint references zeus_projekt_kravbindning (id);
alter table zeus_granskningar add column kravversion int check (kravversion is null or kravversion >= 0);
alter table zeus_granskningar add column kravhash text check (kravhash is null or kravhash ~ '^[0-9a-f]{64}$');
alter table zeus_granskningar add column verifierade_tillagg bigint[] not null default '{}';

-- En ny granskning av en ombunden version (R5) är en ny rad för samma uppdrag. Granskningar utan
-- kravversion (byggen och äldre projektuppdrag) har som förut högst en rad per uppdrag.
alter table zeus_granskningar drop constraint zeus_granskningar_task_id_key;
create unique index zeus_granskningar_uppdrag_utan_version on zeus_granskningar (task_id) where kravversion is null;
create unique index zeus_granskningar_uppdrag_version on zeus_granskningar (task_id, kravversion) where kravversion is not null;

-- Öppna projektuppdrag arbetar mot den senaste versionen från och med nu (7.1).
update agent_tasks t
   set kravversion = coalesce(k.version, 0), kravhash = k.sha256
  from (select p.id as project_id, s.version, s.sha256
          from board_projects p
          left join lateral (select version, sha256 from zeus_projekt_produktkrav x
                              where x.project_id = p.id order by version desc limit 1) s on true) k
 where t.projekt_id = k.project_id and t.status in ('pending', 'claimed', 'running', 'waiting_approval');

-- ================================================================ spärrar

-- Tabellerna i 143 ändras bara av databasens funktioner och bara med nya rader.
create or replace function zeus_tillagg_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: % ändras eller tas aldrig bort', tg_table_name;
  end if;
  if coalesce(current_setting('zeus.tillagg_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av databasens funktioner', tg_table_name;
  end if;
  return new;
end $$;

create trigger zeus_projekt_tillagg_guard before insert or update or delete on zeus_projekt_tillagg
  for each row execute function zeus_tillagg_guard();
create trigger zeus_projekt_tillagg_trunc before truncate on zeus_projekt_tillagg
  for each statement execute function zeus_tillagg_guard();
create trigger zeus_projekt_krav_innehall_guard before insert or update or delete on zeus_projekt_krav_innehall
  for each row execute function zeus_tillagg_guard();
create trigger zeus_projekt_krav_innehall_trunc before truncate on zeus_projekt_krav_innehall
  for each statement execute function zeus_tillagg_guard();
create trigger zeus_projekt_tillagg_handelser_guard before insert or update or delete on zeus_projekt_tillagg_handelser
  for each row execute function zeus_tillagg_guard();
create trigger zeus_projekt_tillagg_handelser_trunc before truncate on zeus_projekt_tillagg_handelser
  for each statement execute function zeus_tillagg_guard();
create trigger zeus_projekt_kravbindning_guard before insert or update or delete on zeus_projekt_kravbindning
  for each row execute function zeus_tillagg_guard();
create trigger zeus_projekt_kravbindning_trunc before truncate on zeus_projekt_kravbindning
  for each statement execute function zeus_tillagg_guard();

-- Tillämpningsraden skrivs bara av godkännande-RPC:n (R7), med en egen flagga.
create or replace function zeus_krav_tillampning_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'zeus_spärr: en tillämpningsrad ändras eller tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.krav_tillampning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: en tillämpningsrad skrivs bara av zeus_projekt_sammanslagning_godkann';
  end if;
  return new;
end $$;
create trigger zeus_projekt_krav_tillampning_guard before insert or update or delete on zeus_projekt_krav_tillampning
  for each row execute function zeus_krav_tillampning_guard();
create trigger zeus_projekt_krav_tillampning_trunc before truncate on zeus_projekt_krav_tillampning
  for each statement execute function zeus_krav_tillampning_guard();

-- Förslagsraden: innehållet skrivs en gång, och status går bara framåt.
create or replace function zeus_krav_forslag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett sammanslagningsförslag tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.tillagg_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: sammanslagningsförslag skrivs bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if new.project_id is distinct from old.project_id or new.request_id is distinct from old.request_id
       or new.bas_version is distinct from old.bas_version or new.vantande_text is distinct from old.vantande_text
       or new.task_id is distinct from old.task_id or new.created_at is distinct from old.created_at
       or (old.grupper is not null and new.grupper is distinct from old.grupper) then
      raise exception 'zeus_spärr: ett sammanslagningsförslags innehåll ändras aldrig';
    end if;
    if new.status is distinct from old.status and not (
         (old.status = 'begard' and new.status in ('foreslagen', 'inaktuell', 'hinder'))
         or (old.status = 'foreslagen' and new.status in ('godkand', 'avvisad', 'inaktuell'))) then
      raise exception 'zeus_spärr: förslaget kan inte gå från % till %', old.status, new.status;
    end if;
    new.updated_at := now();
  end if;
  return new;
end $$;
create trigger zeus_projekt_krav_forslag_guard before insert or update or delete on zeus_projekt_krav_forslag
  for each row execute function zeus_krav_forslag_guard();
create trigger zeus_projekt_krav_forslag_trunc before truncate on zeus_projekt_krav_forslag
  for each statement execute function zeus_krav_forslag_guard();

-- Uppdragets kravversion sätts när ett projektuppdrag skapas och binds bara om enligt 7.2.
-- Security definer: kraven läses även när uppdraget skapas av en roll utan läsrätt på produktkraven.
create or replace function zeus_uppdrag_kravversion_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  k zeus_projekt_produktkrav;
begin
  if tg_op = 'INSERT' then
    if new.projekt_id is not null then
      k := zeus_projekt_krav_senaste(new.projekt_id);
      new.kravversion := coalesce(k.version, 0);
      new.kravhash := k.sha256;
    elsif new.kravversion is not null or new.kravhash is not null then
      raise exception 'zeus_spärr: bara projektuppdrag har en kravversion';
    end if;
    return new;
  end if;
  if (new.kravversion is distinct from old.kravversion or new.kravhash is distinct from old.kravhash)
     and coalesce(current_setting('zeus.kravbindning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: ett uppdrags kravversion binds bara om med zeus_projekt_kravkontroll';
  end if;
  return new;
end $$;
create trigger zeus_uppdrag_kravversion_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_kravversion_guard();

-- Den levererade tupeln sätts bara av databasens funktioner; projektbyggets guard (081) gäller också.
create or replace function zeus_projektbygge_leverans_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.levererad_kravbindning is distinct from old.levererad_kravbindning
     and coalesce(current_setting('zeus.kravbindning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: den levererade versionen sätts bara av en slutgrind';
  end if;
  return new;
end $$;
create trigger zeus_projektbygge_leverans_guard before update on zeus_projektbyggen
  for each row execute function zeus_projektbygge_leverans_guard();

-- ================================================================ 4.2 fyllning och ersättning

create or replace function zeus_projekt_tillagg_handelse(p_tillagg bigint, p_status text, p_task uuid,
                                                         p_kravversion int, p_commit text default null,
                                                         p_url text default null, p_hinder text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform set_config('zeus.tillagg_fn', '1', true);
  insert into zeus_projekt_tillagg_handelser (tillagg_id, status, task_id, kravversion, commit_sha, url, hinder)
  values (p_tillagg, p_status, p_task, p_kravversion, p_commit, p_url, p_hinder);
  perform set_config('zeus.tillagg_fn', '', true);
end $$;

-- Senaste status per tillägg.
create or replace function zeus_projekt_tillagg_senaste(p_tillagg bigint)
returns zeus_projekt_tillagg_handelser language sql stable security definer set search_path = public as $$
  select * from zeus_projekt_tillagg_handelser where tillagg_id = p_tillagg order by id desc limit 1;
$$;

-- Textregeln (4.2): ett tillägg ingår i version v om dess bärare i v-1 finns kvar ordagrant, annars om
-- dess egen text finns i v. Ett tillägg som ingick i v-1 men saknas i v får händelsen ersatt (v).
-- Idempotent: körs den igen skrivs inga nya rader eller händelser.
create or replace function zeus_projekt_krav_innehall_fyll(p_projekt uuid, p_version int)
returns void language plpgsql security definer set search_path = public as $$
declare
  k zeus_projekt_produktkrav;
  r record;
  v_bar text;
  v_texter text[];
begin
  select * into k from zeus_projekt_produktkrav where project_id = p_projekt and version = p_version;
  if not found then
    return;
  end if;
  select array_agg(zeus_krav_norm(e #>> '{}')) into v_texter from jsonb_array_elements(k.bestallda) e;
  perform set_config('zeus.tillagg_fn', '1', true);
  for r in select t.id, t.text, f.bar_text as foreg_bar
             from zeus_projekt_tillagg t
             left join zeus_projekt_krav_innehall f
               on f.project_id = t.project_id and f.version = p_version - 1 and f.tillagg_id = t.id
            where t.project_id = p_projekt and t.kravversion <= p_version loop
    v_bar := case when r.foreg_bar is not null and r.foreg_bar = any (v_texter) then r.foreg_bar
                  when zeus_krav_norm(r.text) = any (v_texter) then zeus_krav_norm(r.text) end;
    if v_bar is not null then
      insert into zeus_projekt_krav_innehall (project_id, version, tillagg_id, bar_text)
      values (p_projekt, p_version, r.id, v_bar) on conflict do nothing;
    elsif r.foreg_bar is not null
          and not exists (select 1 from zeus_projekt_tillagg_handelser h
                           where h.tillagg_id = r.id and h.status = 'ersatt' and h.kravversion = p_version) then
      insert into zeus_projekt_tillagg_handelser (tillagg_id, status, kravversion) values (r.id, 'ersatt', p_version);
    end if;
  end loop;
  perform set_config('zeus.tillagg_fn', '', true);
end $$;

-- Varje ny kravversion fylls av triggern, utom en version som en godkänd sammanslagning skapar:
-- där fyller godkännande-RPC:n själv från grupperingen (C2 R7).
create or replace function zeus_projekt_krav_innehall_trigger()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from zeus_projekt_krav_tillampning where project_id = new.project_id and version = new.version) then
    return null;
  end if;
  perform zeus_projekt_krav_innehall_fyll(new.project_id, new.version);
  return null;
end $$;
create trigger zeus_projekt_krav_innehall_fyll after insert on zeus_projekt_produktkrav
  for each row execute function zeus_projekt_krav_innehall_trigger();

-- Antal tillägg som ingår i senaste versionen men inte är verifierade (5.3).
create or replace function zeus_projekt_tillagg_vantar(p_projekt uuid)
returns int language sql stable security definer set search_path = public as $$
  select count(*)::int
    from zeus_projekt_krav_innehall i
   where i.project_id = p_projekt
     and i.version = (select max(version) from zeus_projekt_produktkrav where project_id = p_projekt)
     and coalesce((zeus_projekt_tillagg_senaste(i.tillagg_id)).status, 'mottagen') not in ('verifierad', 'ersatt');
$$;

-- ================================================================ 5.1 ägarens tillägg

-- Gemensam skrivväg för 5.1 steg 5-6 (anropas också av godkännandet i 5.4). Förutsätter projektlåset.
create or replace function zeus_projekt_tillagg_skriv(p_projekt uuid, p_text text, p_request_id uuid, p_bas_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_projekt_produktkrav := zeus_projekt_krav_senaste(p_projekt);
  v_version int := coalesce(k.version, 0) + 1;
  v_bestallda jsonb;
  v_acceptans jsonb := coalesce(k.acceptans, '[]'::jsonb);
  v_forslag jsonb := coalesce(k.forslag, '[]'::jsonb);
  v_id bigint;
begin
  v_bestallda := coalesce(k.bestallda, '[]'::jsonb) || to_jsonb(p_text);
  perform set_config('zeus.tillagg_fn', '1', true);
  insert into zeus_projekt_tillagg (project_id, request_id, text, bas_version, kravversion)
  values (p_projekt, p_request_id, p_text, p_bas_version, v_version) returning id into v_id;
  perform set_config('zeus.produktkrav_fn', '1', true);
  insert into zeus_projekt_produktkrav (project_id, version, bestallda, acceptans, forslag, kalla, sha256)
  values (p_projekt, v_version, v_bestallda, v_acceptans, v_forslag, 'agaren',
          zeus_produktkrav_sha(v_bestallda, v_acceptans, v_forslag));
  perform set_config('zeus.produktkrav_fn', '', true);
  -- Proveniensen beror inte på triggerns ordning (R4).
  perform zeus_projekt_krav_innehall_fyll(p_projekt, v_version);
  perform zeus_projekt_tillagg_handelse(v_id, 'mottagen', null, v_version);
  insert into agent_events (event_type, data)
  values ('projekt_tillagg_mottaget', jsonb_build_object('project_id', p_projekt, 'tillagg_id', v_id,
          'kravversion', v_version, 'bas_version', p_bas_version));
  return jsonb_build_object('tillagg_id', v_id, 'project_id', p_projekt, 'request_id', p_request_id,
                            'kravversion', v_version, 'bas_version', p_bas_version, 'status', 'mottagen', 'ny', true);
end $$;

-- Kontrollerna i 5.1 steg 1-4 och dubblettspärren. Gemensam för tillägg och begäran om sammanslagning.
create or replace function zeus_projekt_tillagg_forkontroll(p_projekt uuid, p_text text, p_bas_version int)
returns zeus_projekt_produktkrav language plpgsql security definer set search_path = public as $$
declare
  k zeus_projekt_produktkrav;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger till i ett projekt';
  end if;
  if p_projekt is null or not exists (select 1 from zeus_projektmandat where project_id = p_projekt) then
    raise exception 'zeus_spärr: projektet har inget godkänt mandat';
  end if;
  if (select status from board_projects where id = p_projekt) = 'dödad' then
    raise exception 'zeus_spärr: projektet är avslutat';
  end if;
  if p_text is null or length(p_text) not between 10 and 1000 then
    raise exception 'zeus_spärr: tillägget ska vara 10-1000 tecken';
  end if;
  if p_bas_version is null or p_bas_version < 0 then
    raise exception 'zeus_spärr: ange vilken kravversion du såg (0 om inga krav fanns)';
  end if;
  k := zeus_projekt_krav_senaste(p_projekt);
  if coalesce(k.version, 0) <> p_bas_version then
    raise exception 'zeus_konflikt: kraven har ändrats sedan du läste dem (version %)', coalesce(k.version, 0);
  end if;
  if k.id is not null and exists (select 1 from jsonb_array_elements(k.bestallda) e
                                   where zeus_krav_norm(e #>> '{}') = zeus_krav_norm(p_text)) then
    raise exception 'zeus_spärr: kravet finns redan';
  end if;
  return k;
end $$;

create or replace function zeus_projekt_lagg_till(p_projekt uuid, p_text text, p_request_id uuid, p_bas_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_text text := btrim(p_text);
  t zeus_projekt_tillagg;
  k zeus_projekt_produktkrav;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lägger till i ett projekt';
  end if;
  if p_request_id is null then
    raise exception 'zeus_spärr: request_id krävs';
  end if;
  perform 1 from board_projects where id = p_projekt for update;
  -- Idempotens: samma request_id ger samma svar utan ny rad eller sidoeffekt.
  select * into t from zeus_projekt_tillagg where project_id = p_projekt and request_id = p_request_id;
  if found then
    if t.text is distinct from v_text then
      raise exception 'zeus_konflikt: request_id används redan för ett annat tillägg';
    end if;
    return jsonb_build_object('tillagg_id', t.id, 'project_id', t.project_id, 'request_id', t.request_id,
                              'kravversion', t.kravversion, 'bas_version', t.bas_version,
                              'status', coalesce((zeus_projekt_tillagg_senaste(t.id)).status, 'mottagen'), 'ny', false);
  end if;
  k := zeus_projekt_tillagg_forkontroll(p_projekt, v_text, p_bas_version);
  if k.id is not null and jsonb_array_length(k.bestallda) >= 30 then
    raise exception 'zeus_spärr: projektet har 30 beställda krav'
      using detail = '{"sammanslagning_mojlig": true}',
            hint = 'Be Zeus föreslå en sammanslagning (zeus_projekt_sammanslagning_begar).';
  end if;
  return zeus_projekt_tillagg_skriv(p_projekt, v_text, p_request_id, p_bas_version);
end $$;

-- ================================================================ 6.2 varför inget har startat

-- Läsfunktion utan sidoeffekt. Den första orsaken som gäller, i kontraktets ordning.
create or replace function zeus_projekt_tillagg_vantar_pa(p_projekt uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  per_dygn int := (zeus_installning('projekt.uppdrag_per_dygn') #>> '{}')::int;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  v_idag int;
  v_kvar numeric;
  v_nasta timestamptz;
begin
  if zeus_request_role() not in ('service_role', '') and not public.is_admin() then
    return null;
  end if;
  if exists (select 1 from agent_tasks where projekt_id = p_projekt
               and status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    return jsonb_build_object('kod', 'aktivt_uppdrag',
      'forklaring', 'Ett uppdrag pågår; tillägget tas vid nästa säkra kontrollpunkt eller i nästa omgång.');
  end if;
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    return jsonb_build_object('kod', 'nodstopp', 'forklaring', 'Nödstoppet är på.');
  end if;
  if not zeus_projekt_mandat_tillater(p_projekt, 'publicera') then
    return jsonb_build_object('kod', 'mandat', 'forklaring',
      case when (select status from board_projects where id = p_projekt) <> 'aktiv'
           then 'Projektet är inte aktivt; ägaren behöver återuppta det.'
           else 'Mandatet tillåter inte publicering; ett nytt ägarbeslut behövs.' end);
  end if;
  select count(*) into v_idag from agent_tasks where projekt_id = p_projekt and projekt_typ = 'bygg'
     and (created_at at time zone 'Europe/Stockholm')::date = idag;
  if v_idag >= per_dygn then
    return jsonb_build_object('kod', 'kvot', 'forklaring',
      format('Dygnskvoten för bygguppdrag är förbrukad (%s av %s); nästa försök är vid nästa dispatch efter midnatt.',
             v_idag, per_dygn));
  end if;
  v_kvar := zeus_projekt_bygg_budget(p_projekt) - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt);
  if v_kvar < 1 then
    return jsonb_build_object('kod', 'budget', 'forklaring',
      format('Byggbudgeten räcker inte (%s kr kvar, minst 1 kr krävs); ett ägarbeslut behövs och budgeten höjs inte.',
             round(greatest(v_kvar, 0), 2)));
  end if;
  v_nasta := (idag + time '07:15') at time zone 'Europe/Stockholm';
  if v_nasta <= now() then
    v_nasta := ((idag + 1) + time '07:15') at time zone 'Europe/Stockholm';
  end if;
  return jsonb_build_object('kod', 'schema', 'nasta', v_nasta, 'forklaring',
    'Allt är tillåtet; väntar på nästa schemalagda dispatch (' ||
    to_char(v_nasta at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || ').');
end $$;

-- ================================================================ 5.2 statusvyn

create or replace view zeus_projekt_tillagg_status with (security_invoker = true) as
select t.id as tillagg_id, t.project_id, t.request_id, t.text, t.bas_version, t.kravversion,
       coalesce(h.status, 'mottagen') as status, h.hinder, h.task_id, h.commit_sha, h.url,
       t.created_at as mottagen_at, coalesce(h.created_at, t.created_at) as uppdaterad_at,
       case when coalesce(h.status, 'mottagen') in ('mottagen', 'hinder')
            then zeus_projekt_tillagg_vantar_pa(t.project_id) ->> 'kod' end as vantar_pa,
       case when coalesce(h.status, 'mottagen') in ('mottagen', 'hinder')
            then zeus_projekt_tillagg_vantar_pa(t.project_id) ->> 'forklaring' end as vantar_pa_forklaring
  from zeus_projekt_tillagg t
  left join lateral (select x.* from zeus_projekt_tillagg_handelser x where x.tillagg_id = t.id
                      order by x.id desc limit 1) h on true
 where public.is_admin();
comment on view zeus_projekt_tillagg_status is
  'Status per tillägg (143, 5.2): senaste händelsen och varför inget har startat. Bara ägaren.';

-- ================================================================ 5.3 förloppet

-- 133:s vy med nya kolumner sist; inget befintligt fält ändras.
create or replace view zeus_projekt_forlopp with (security_invoker = true) as
with u as (
  select t.projekt_id,
         count(*) filter (where t.projekt_typ = 'bygg') as bygg_uppdrag,
         count(*) filter (where t.projekt_typ = 'bygg' and t.status = 'completed') as bygg_klara,
         count(*) filter (where t.projekt_typ = 'bygg' and t.status = 'failed') as bygg_misslyckade,
         count(*) filter (where t.status in ('pending', 'claimed', 'running')) as pagaende,
         avg(t.cost_sek) filter (where t.projekt_typ = 'bygg' and t.status = 'completed' and t.cost_sek > 0) as snitt_per_bygg_sek,
         max(coalesce(t.completed_at, t.created_at)) as senast
  from agent_tasks t where t.projekt_id is not null group by t.projekt_id
), k as (
  select distinct on (s.project_id) s.project_id, s.karta, s.created_at
  from zeus_systemkartor s where s.project_id is not null order by s.project_id, s.version desc
), sc as (
  select distinct on (x.project_id) x.project_id, x.utanfor_scope, x.instruktion
  from zeus_projekt_scope x order by x.project_id, x.id desc
), kk as (
  select k.project_id, k.created_at as karta_ritad_at,
         count(*) filter (where c ->> 'status' = 'finns') as komponenter_finns,
         count(*) filter (where c ->> 'status' = 'delvis') as komponenter_delvis,
         count(*) filter (where c ->> 'status' = 'saknas') as komponenter_saknas,
         coalesce(jsonb_agg(jsonb_build_object('namn', c ->> 'namn', 'status', c ->> 'status', 'atgard', c ->> 'atgard')
                            order by case c ->> 'status' when 'saknas' then 0 when 'delvis' then 1 else 2 end)
                  filter (where c ->> 'status' in ('delvis', 'saknas')), '[]'::jsonb) as kvar
  from k
  left join sc on sc.project_id = k.project_id
  cross join lateral jsonb_array_elements(coalesce(k.karta -> 'komponenter', '[]'::jsonb)) c
  where not (coalesce(c ->> 'namn', '') = any(coalesce(sc.utanfor_scope, '{}')))
  group by k.project_id, k.created_at
), base as (
  select p.id as project_id, p.name as projekt, b.status as bygg_status, b.url,
         m.budget_bygge_sek + coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h where h.project_id = p.id), 0)
           as budget_bygge_sek,
         coalesce((select sum(h.belopp_sek) from zeus_projekt_budgethojningar h where h.project_id = p.id), 0) as hojningar_sek,
         zeus_agare_projekt_forbrukat(p.id) as forbrukat_bygge_sek,
         coalesce(u.bygg_uppdrag, 0) as bygg_uppdrag, coalesce(u.bygg_klara, 0) as bygg_klara,
         coalesce(u.bygg_misslyckade, 0) as bygg_misslyckade, coalesce(u.pagaende, 0) as pagaende,
         round(u.snitt_per_bygg_sek, 2) as snitt_per_bygg_sek, u.senast,
         kk.karta_ritad_at, coalesce(kk.komponenter_finns, 0) as komponenter_finns,
         coalesce(kk.komponenter_delvis, 0) as komponenter_delvis, coalesce(kk.komponenter_saknas, 0) as komponenter_saknas,
         coalesce(kk.kvar, '[]'::jsonb) as kvar,
         coalesce((select (x.varde #>> '{}')::numeric from zeus_installningar x where x.nyckel = 'projekt.uppdrag_budget_sek'), 25)
           as uppdrag_tak_sek,
         coalesce(to_jsonb(sc.utanfor_scope), '[]'::jsonb) as utanfor_scope, sc.instruktion as scope_instruktion,
         (select left(t.error, 300) from agent_tasks t where t.projekt_id = p.id and t.projekt_typ = 'bygg' and t.status = 'failed'
           order by t.created_at desc limit 1) as senaste_fel,
         -- Ett bygge som stoppades av kostnaden, utan något lyckat bygge efter det.
         exists (select 1 from agent_tasks f where f.projekt_id = p.id and f.projekt_typ = 'bygg' and f.status = 'failed'
                   and (f.error ilike '%budget%' or f.error ilike '%402%' or f.error ilike '%taket%')
                   and not exists (select 1 from agent_tasks c where c.projekt_id = p.id and c.projekt_typ = 'bygg'
                                     and c.status = 'completed' and c.created_at > f.created_at)) as stoppad_av_kostnad
  from board_projects p
  join zeus_projektmandat m on m.project_id = p.id
  left join zeus_projektbyggen b on b.project_id = p.id
  left join u on u.projekt_id = p.id
  left join kk on kk.project_id = p.id
  left join sc on sc.project_id = p.id
  where public.is_admin()
), est as (
  select base.*,
         case when bygg_status = 'klar' then 0 else greatest(1, komponenter_delvis + komponenter_saknas) end as uppdrag_kvar_uppskattning,
         coalesce(snitt_per_bygg_sek, uppdrag_tak_sek) as kostnad_per_uppdrag_uppskattning,
         round(budget_bygge_sek - coalesce(forbrukat_bygge_sek, 0), 2) as budget_kvar_sek
  from base
)
select est.*,
       round(coalesce(forbrukat_bygge_sek, 0) + uppdrag_kvar_uppskattning * kostnad_per_uppdrag_uppskattning, 2) as trolig_total_sek,
       -- Ägaren måste agera: höj budgeten eller minska scope.
       case when bygg_status = 'klar' then null
            when stoppad_av_kostnad then 'Senaste bygget stoppades av kostnadstaket.'
            when budget_kvar_sek < 1 then 'Budgeten räcker inte till nästa bygge.'
            when coalesce(forbrukat_bygge_sek, 0) + uppdrag_kvar_uppskattning * kostnad_per_uppdrag_uppskattning > budget_bygge_sek
              then 'Den troliga totalen är högre än budgeten.'
       end as kraver_atgard,
       -- 143: version och tillägg, skilt från det levererade.
       (select max(k.version) from zeus_projekt_produktkrav k where k.project_id = est.project_id) as kravversion,
       (select kb.kravversion from zeus_projektbyggen b join zeus_projekt_kravbindning kb on kb.id = b.levererad_kravbindning
         where b.project_id = est.project_id) as levererad_kravversion,
       zeus_projekt_tillagg_vantar(est.project_id) as tillagg_vantar,
       case when zeus_projekt_tillagg_vantar(est.project_id) > 0
            then zeus_projekt_tillagg_vantar_pa(est.project_id) ->> 'kod' end as vantar_pa
from est;

-- ================================================================ 6.1 dispatch och uppdragsgrind

-- 133:s uppdragsgrind; bara villkoret för klart projekt och inplaneringen av tillägg är nya.
create or replace function zeus_projekt_uppdrag(p_projekt uuid, p_typ text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  b zeus_projektbyggen;
  m zeus_projektmandat;
  v_ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  v_budget numeric;
  kvar numeric;
  per_dygn int := (zeus_installning('projekt.uppdrag_per_dygn') #>> '{}')::int;
  per_vecka int := (zeus_installning('projekt.marknad_per_vecka') #>> '{}')::int;
  komp_vecka int := (zeus_installning('komponent.per_vecka') #>> '{}')::int;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
  v_mal text;
  v_id uuid;
begin
  if p_typ not in ('bygg', 'marknad', 'komponent') then
    raise exception 'zeus_spärr: okänd typ av projektuppdrag %', p_typ;
  end if;
  select * into b from zeus_projektbyggen where project_id = p_projekt;
  select * into m from zeus_projektmandat where project_id = p_projekt;
  if b.project_id is null or m.project_id is null then
    return null;
  end if;
  if not zeus_projekt_mandat_tillater(p_projekt, case when p_typ = 'marknad' then 'organiskt' else 'publicera' end) then
    return null;
  end if;
  -- 143 (6.1): ett klart projekt får bygg bara när tillägg väntar. Den levererade versionen står kvar.
  if (p_typ = 'bygg' and b.status = 'klar' and zeus_projekt_tillagg_vantar(p_projekt) = 0)
     or (p_typ = 'marknad' and b.status <> 'klar')
     or (p_typ = 'komponent' and b.status = 'vantar') then
    return null;
  end if;
  if exists (select 1 from agent_tasks where projekt_id = p_projekt
               and status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    return null;
  end if;
  if p_typ = 'bygg' and (select count(*) from agent_tasks where projekt_id = p_projekt and projekt_typ = 'bygg'
                           and (created_at at time zone 'Europe/Stockholm')::date = idag) >= per_dygn then
    return null;
  end if;
  if p_typ = 'marknad' and (select count(*) from agent_tasks where projekt_id = p_projekt and projekt_typ = 'marknad'
                              and created_at > now() - interval '7 days') >= per_vecka then
    return null;
  end if;
  if p_typ = 'komponent' and (select count(*) from agent_tasks where projekt_id = p_projekt and projekt_typ = 'komponent'
                                and created_at > now() - interval '7 days') >= komp_vecka then
    return null;
  end if;
  kvar := zeus_projekt_bygg_budget(p_projekt) - zeus_projekt_forbrukat(p_projekt) - zeus_projekt_reserverat(p_projekt);
  v_budget := least((zeus_installning(case when p_typ = 'komponent' then 'komponent.uppdrag_budget_sek'
                                           else 'projekt.uppdrag_budget_sek' end) #>> '{}')::numeric, kvar, 500);
  if v_budget < 1 then
    return null;
  end if;
  v_mal := case p_typ
    when 'bygg' then '[TEXTLÄGE] [PROJEKT] Bygg vidare på projektet ' || b.slug || ' i mappen ' || b.slug
      || '/ med projekt_lage som underlag. Avsluta med projekt_klar när produkten är färdig att sälja.'
    when 'marknad' then '[TEXTLÄGE] [PROJEKT] Organisk marknadsföring för ' || b.slug || ': skriv eller förbättra sidor för sökmotorer '
      || 'och ett inlägg i mappen ' || b.slug || '/ med projekt_lage som underlag. Inga köpta listor, inga påhittade omdömen.'
    else '[TEXTLÄGE] [PROJEKT] [KOMPONENT] Komponentbevakning för ' || b.slug || ': hitta på GitHub högst tre små komponenter '
      || 'som konkret förbättrar sajten i mappen ' || b.slug || '/ (statisk HTML, CSS och JS utan byggsteg), bedöm dem och '
      || 'föreslå dem med projekt_komponent_foreslag. Prova högst en med projekt_komponent_hamta och integrera den i sajten.'
  end;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ)
  values (v_mal, v_ws, 'projekt', round(v_budget, 2), p_projekt, p_typ)
  returning id into v_id;
  perform set_config('zeus.projekt_fn', '', true);
  -- 143: väntande tillägg i uppdragets version blir inplanerade.
  if p_typ = 'bygg' then
    perform zeus_projekt_tillagg_handelse(i.tillagg_id, 'inplanerad', v_id, i.version)
       from zeus_projekt_krav_innehall i
      where i.project_id = p_projekt
        and i.version = (select kravversion from agent_tasks where id = v_id)
        and coalesce((zeus_projekt_tillagg_senaste(i.tillagg_id)).status, 'mottagen') in ('mottagen', 'hinder');
  end if;
  return v_id;
end $$;

-- 081:s dispatch: ett klart projekt med väntande tillägg får bygg, annars marknad som förut.
-- Mandat och budget som stoppar ett väntande tillägg skrivs som hinder, en gång per orsak och version.
create or replace function zeus_projekt_dispatch()
returns int language plpgsql security definer set search_path = public as $$
declare
  p record;
  n int := 0;
  v_vantar int;
  v_orsak jsonb;
  v_version int;
begin
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    return 0;
  end if;
  for p in select b.project_id, b.status from zeus_projektbyggen b
           join board_projects bp on bp.id = b.project_id where bp.status = 'aktiv' loop
    v_vantar := zeus_projekt_tillagg_vantar(p.project_id);
    if zeus_projekt_uppdrag(p.project_id, case when p.status = 'klar' and v_vantar = 0 then 'marknad' else 'bygg' end) is not null then
      n := n + 1;
    elsif v_vantar > 0 then
      v_orsak := zeus_projekt_tillagg_vantar_pa(p.project_id);
      if v_orsak ->> 'kod' in ('mandat', 'budget') then
        v_version := (select max(version) from zeus_projekt_produktkrav where project_id = p.project_id);
        perform zeus_projekt_tillagg_handelse(i.tillagg_id, 'hinder', null, v_version, null, null,
                                              '[' || (v_orsak ->> 'kod') || '] ' || (v_orsak ->> 'forklaring'))
           from zeus_projekt_krav_innehall i
          where i.project_id = p.project_id and i.version = v_version
            and coalesce((zeus_projekt_tillagg_senaste(i.tillagg_id)).status, 'mottagen') in ('mottagen', 'hinder')
            and not exists (select 1 from zeus_projekt_tillagg_handelser h
                             where h.tillagg_id = i.tillagg_id and h.status = 'hinder' and h.kravversion = v_version
                               and h.hinder like '[' || (v_orsak ->> 'kod') || ']%');
      end if;
    end if;
  end loop;
  return n;
end $$;

-- ================================================================ 7.1 kraven för uppdragets version

create or replace function zeus_projekt_produktkrav_underlag_version(p_projekt uuid, p_version int)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'version', k.version, 'kalla', k.kalla, 'satt', k.created_at, 'sha256', k.sha256,
    'bestallda', k.bestallda, 'acceptans', k.acceptans, 'forslag_ej_beslutade', k.forslag,
    'tillagg', coalesce((select jsonb_agg(jsonb_build_object('tillagg_id', i.tillagg_id, 'text', t.text,
                                                             'bar_text', i.bar_text) order by i.tillagg_id)
                         from zeus_projekt_krav_innehall i join zeus_projekt_tillagg t on t.id = i.tillagg_id
                         where i.project_id = k.project_id and i.version = k.version), '[]'::jsonb),
    'regel', 'Beställda krav och acceptans är ägarens byggkrav och ska uppfyllas eller redovisas som hinder. '
             || 'Förslag är inte beslutade och byggs inte utan nytt beslut från ägaren. Mandatets låsta '
             || 'acceptanskriterier gäller oförändrat och är granskningens bindande grind. Granskaren anger '
             || 'uttryckligen vilka tillägg (tillagg_id) som är uppfyllda.')
  from zeus_projekt_produktkrav k where k.project_id = p_projekt and k.version = p_version;
$$;

-- 140:s underlag, med kraven för uppdragets version i stället för den senaste.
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
      -- 143: kraven för uppdragets version (7.1), med tilläggens id för granskningens verifierade_tillagg.
      'produktkrav', zeus_projekt_produktkrav_underlag_version(p.id, coalesce(t.kravversion, 0)),
      'uppdragets_kravversion', t.kravversion, 'kravhash', t.kravhash,
      'senaste_kravversion', (select max(k.version) from zeus_projekt_produktkrav k where k.project_id = p.id),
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

-- ================================================================ 7.2 ombindning före frysning

create or replace function zeus_projekt_kravkontroll(p_task uuid, p_worker uuid, p_kravversion int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  k zeus_projekt_produktkrav;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren kontrollerar kraven';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.projekt_id is null or t.status <> 'running' or t.claimed_by is distinct from p_worker
     or p_kravversion is distinct from t.kravversion then
    raise exception 'zeus_spärr: inaktuell kravversion';
  end if;
  if exists (select 1 from zeus_projekt_kravbindning where task_id = p_task) then
    return jsonb_build_object('ombunden', false, 'orsak', 'fryst', 'kravversion', t.kravversion);
  end if;
  k := zeus_projekt_krav_senaste(t.projekt_id);
  if coalesce(k.version, 0) = t.kravversion then
    return jsonb_build_object('ombunden', false, 'orsak', 'aktuell', 'kravversion', t.kravversion);
  end if;
  perform set_config('zeus.kravbindning_fn', '1', true);
  update agent_tasks set kravversion = k.version, kravhash = k.sha256
   where id = p_task and kravversion = p_kravversion and kravhash is not distinct from t.kravhash;
  perform set_config('zeus.kravbindning_fn', '', true);
  perform zeus_projekt_tillagg_handelse(i.tillagg_id, 'byggs', p_task, k.version)
     from zeus_projekt_krav_innehall i
    where i.project_id = t.projekt_id and i.version = k.version
      and coalesce((zeus_projekt_tillagg_senaste(i.tillagg_id)).status, 'mottagen') in ('mottagen', 'inplanerad', 'hinder');
  return jsonb_build_object('ombunden', true, 'kravversion', k.version, 'kravhash', k.sha256,
                            'nya_krav', zeus_projekt_produktkrav_underlag_version(t.projekt_id, k.version));
end $$;

-- ================================================================ 4.5 granskningen binds till versionen (R5)

-- 085:s granskning som intern funktion; två ingångar: projekt (versionerad) och bygge (som förut).
create or replace function zeus_granskning_spara_intern(p_task uuid, p_commit text, p_utlatande text,
                                                        p_kriterier jsonb, p_blockerande jsonb,
                                                        p_forslag jsonb, p_sammanfattning text,
                                                        p_versionerad boolean, p_kravversion int,
                                                        p_kravhash text, p_verifierade_tillagg bigint[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_typ text;
  v_gr zeus_vaxel_log;
  v_bygg text[];
  v_krav boolean := coalesce((zeus_installning('granskning.annan_leverantor') #>> '{}')::boolean, true);
  v_ober boolean;
  v_godk boolean;
  v_id uuid;
  v_max int := coalesce((zeus_installning('projekt.max_underkanda') #>> '{}')::int, 2);
  v_i_rad int := 0;
  v_pausad boolean := false;
  r record;
  e jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sparar en granskning';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running') then
    raise exception 'zeus_spärr: en granskning gäller ett pågående uppdrag';
  end if;
  v_typ := case when t.bygg_godkannande_id is not null and t.source = 'bygge' then 'bygge'
                when t.projekt_id is not null then 'projekt' end;
  if v_typ is null then
    raise exception 'zeus_spärr: bara byggen och projektuppdrag granskas';
  end if;
  -- 143 (4.5, R5): en projektgranskning binds till versionen granskaren faktiskt läste.
  if v_typ = 'projekt' and not p_versionerad then
    raise exception 'zeus_spärr: en projektgranskning sparas med kravversion och kravhash (143)';
  end if;
  if v_typ = 'projekt' then
    if p_kravversion is distinct from t.kravversion or p_kravhash is distinct from t.kravhash then
      raise exception 'zeus_spärr: kraven har bundits om under granskningen; granska igen';
    end if;
    if exists (select 1 from unnest(coalesce(p_verifierade_tillagg, '{}')) v(id)
                where not exists (select 1 from zeus_projekt_krav_innehall i
                                   where i.project_id = t.projekt_id and i.version = t.kravversion and i.tillagg_id = v.id)) then
      raise exception 'zeus_spärr: verifierade tillägg ska ingå i uppdragets kravversion';
    end if;
  elsif p_versionerad then
    raise exception 'zeus_spärr: bara projektgranskningar har en kravversion';
  end if;
  if p_utlatande is null or p_utlatande not in ('godkann', 'andra', 'avsla') then
    raise exception 'zeus_spärr: utlåtandet är godkann, andra eller avsla';
  end if;
  if jsonb_typeof(p_kriterier) is distinct from 'array' or jsonb_typeof(p_blockerande) is distinct from 'array'
     or jsonb_typeof(coalesce(p_forslag, '[]')) <> 'array' then
    raise exception 'zeus_spärr: kriterier, blockerande och förslag är listor';
  end if;
  for e in select * from jsonb_array_elements(p_kriterier) loop
    if jsonb_typeof(e -> 'kriterium') is distinct from 'string' or jsonb_typeof(e -> 'uppfyllt') is distinct from 'boolean'
       or jsonb_typeof(e -> 'belagg') is distinct from 'string' then
      raise exception 'zeus_spärr: varje kriterium har kriterium, uppfyllt och belägg';
    end if;
  end loop;
  for e in select * from jsonb_array_elements(p_blockerande || coalesce(p_forslag, '[]')) loop
    if jsonb_typeof(e) <> 'string' or length(e #>> '{}') not between 1 and 1000 then
      raise exception 'zeus_spärr: fynd och förslag är texter på högst 1000 tecken';
    end if;
  end loop;

  -- Granskaren: det senaste anropet med klassen granska i uppdraget.
  select * into v_gr from zeus_vaxel_log
  where task_id = p_task and klass = 'granska' and status in ('reserverad', 'klar')
  order by created_at desc limit 1;
  if not found then
    raise exception 'zeus_spärr: granskningen gick inte via växeln';
  end if;
  select coalesce(array_agg(distinct provider order by provider), '{}') into v_bygg
  from zeus_vaxel_log where task_id = p_task and klass <> 'granska' and status in ('reserverad', 'klar');
  v_ober := not (v_gr.provider = any (v_bygg));
  v_godk := p_utlatande = 'godkann' and (v_ober or not v_krav);

  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                 granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand,
                                 kravversion, kravhash, verifierade_tillagg)
  values (p_task, v_typ, p_commit, p_utlatande, p_kriterier, p_blockerande, coalesce(p_forslag, '[]'),
          left(btrim(coalesce(p_sammanfattning, '')), 2000), v_gr.provider, v_gr.model, v_bygg, v_ober, v_godk,
          case when v_typ = 'projekt' then t.kravversion end, case when v_typ = 'projekt' then t.kravhash end,
          case when v_typ = 'projekt' then coalesce(p_verifierade_tillagg, '{}') else '{}' end)
  returning id into v_id;
  perform set_config('zeus.granskning_fn', '', true);

  -- Projekt: för många underkända i rad pausar projektet.
  if v_typ = 'projekt' and not v_godk then
    for r in select g.godkand from zeus_granskningar g join agent_tasks x on x.id = g.task_id
             where x.projekt_id = t.projekt_id order by g.created_at desc, g.id loop
      exit when r.godkand;
      v_i_rad := v_i_rad + 1;
    end loop;
    if v_i_rad >= v_max then
      update board_projects set status = 'pausad' where id = t.projekt_id and status = 'aktiv';
      v_pausad := found;
      if v_pausad then
        update agent_tasks set status = 'cancelled' where projekt_id = t.projekt_id and status = 'pending';
      end if;
    end if;
  end if;

  return jsonb_build_object('granskning_id', v_id, 'typ', v_typ,
                            'kravversion', case when v_typ = 'projekt' then t.kravversion end, 'utlatande', p_utlatande, 'godkand', v_godk,
                            'oberoende', v_ober, 'granskare', v_gr.provider, 'byggare', to_jsonb(v_bygg),
                            'underkanda_i_rad', v_i_rad, 'projekt_pausat', v_pausad);
end $$;

create or replace function zeus_granskning_spara(p_task uuid, p_commit text, p_utlatande text,
                                                 p_kriterier jsonb, p_blockerande jsonb,
                                                 p_forslag jsonb, p_sammanfattning text)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  return zeus_granskning_spara_intern(p_task, p_commit, p_utlatande, p_kriterier, p_blockerande, p_forslag,
                                      p_sammanfattning, false, null, null, null);
end $$;

create or replace function zeus_granskning_spara(p_task uuid, p_commit text, p_utlatande text,
                                                 p_kriterier jsonb, p_blockerande jsonb,
                                                 p_forslag jsonb, p_sammanfattning text,
                                                 p_kravversion int, p_kravhash text, p_verifierade_tillagg bigint[])
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  return zeus_granskning_spara_intern(p_task, p_commit, p_utlatande, p_kriterier, p_blockerande, p_forslag,
                                      p_sammanfattning, true, p_kravversion, p_kravhash, p_verifierade_tillagg);
end $$;

-- 101: en sparad granskning återanvänds bara för uppdragets nuvarande version.
create or replace function zeus_granskning_for(p_task uuid, p_commit text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  g zeus_granskningar;
  t agent_tasks;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser en granskning';
  end if;
  -- 143: för ett projektuppdrag gäller bara en granskning av uppdragets nuvarande version.
  select * into t from agent_tasks where id = p_task;
  if t.projekt_id is not null then
    select * into g from zeus_granskningar where task_id = p_task and kravversion = t.kravversion
       and kravhash is not distinct from t.kravhash;
  else
    select * into g from zeus_granskningar where task_id = p_task and kravversion is null;
  end if;
  if not found or coalesce(p_commit, '') !~ '^[0-9a-f]{7,40}$'
     or g.commit_sha <> left(p_commit, length(g.commit_sha)) then
    return null;
  end if;
  return jsonb_build_object('granskning_id', g.id, 'typ', g.typ, 'utlatande', g.utlatande, 'godkand', g.godkand,
                            'oberoende', g.oberoende, 'granskare', g.granskare_leverantor,
                            'byggare', to_jsonb(g.bygg_leverantorer), 'blockerande', g.blockerande,
                            'projekt_pausat', false, 'redan', true,
                            'kravversion', g.kravversion, 'verifierade_tillagg', to_jsonb(g.verifierade_tillagg));
end $$;

-- 085: publiceringen kräver en godkänd granskning av uppdragets nuvarande version.
create or replace function zeus_projekt_publicera_lage(p_task uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  t agent_tasks := zeus_projekt_krav_uppdrag(p_task);
begin
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  if coalesce((zeus_installning('granskning.projekt') #>> '{}')::boolean, true)
     and not exists (select 1 from zeus_granskningar g where g.task_id = p_task and g.godkand
                       and g.kravversion is not distinct from t.kravversion
                       and g.kravhash is not distinct from t.kravhash) then
    raise exception 'zeus_spärr: projektet publiceras bara efter en godkänd granskning';
  end if;
  return (select jsonb_build_object('projekt_id', b.project_id, 'slug', b.slug, 'vercel_projekt', b.vercel_projekt,
                                    'url', b.url, 'doman', nullif(zeus_installning('projekt.doman') #>> '{}', ''))
          from zeus_projektbyggen b where b.project_id = t.projekt_id);
end $$;

-- ================================================================ 4.4 och 7.3 PC: frysning och slutgrindar

-- Fas A: frysning direkt före pushen. Kräver aktuell claim och en godkänd granskning av samma
-- uppdrag, commit, kravversion och kravhash. Samma anrop igen ger samma tupel.
create or replace function zeus_projekt_frys_kravbindning(p_task uuid, p_worker uuid, p_commit text, p_granskning uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  g zeus_granskningar;
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren fryser en leverans';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.projekt_id is null or t.status <> 'running' or t.claimed_by is distinct from p_worker then
    raise exception 'zeus_spärr: frysningen kräver aktuell claim på ett pågående projektuppdrag';
  end if;
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    raise exception 'zeus_spärr: nödstoppet är på';
  end if;
  if not zeus_projekt_mandat_tillater(t.projekt_id, 'publicera') then
    raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
  end if;
  if coalesce(p_commit, '') !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: frysningen kräver hela commit-id:t';
  end if;
  select * into g from zeus_granskningar where id = p_granskning;
  if not found or g.task_id <> p_task or not g.godkand or p_commit not like g.commit_sha || '%' then
    raise exception 'zeus_spärr: frysningen kräver en godkänd granskning av samma uppdrag och commit';
  end if;
  if g.kravversion is distinct from t.kravversion or g.kravhash is distinct from t.kravhash then
    raise exception 'zeus_spärr: granskningen gäller en annan kravversion än uppdraget';
  end if;
  select id into v_id from zeus_projekt_kravbindning
   where task_id = p_task and commit_sha = p_commit and run_id is null and run_attempt is null;
  if v_id is not null then
    return jsonb_build_object('kravbindning_id', v_id, 'kravversion', t.kravversion, 'kravhash', t.kravhash, 'ny', false);
  end if;
  perform set_config('zeus.tillagg_fn', '1', true);
  insert into zeus_projekt_kravbindning (task_id, kravversion, kravhash, commit_sha, granskning_id)
  values (p_task, t.kravversion, t.kravhash, p_commit, g.id) returning id into v_id;
  perform set_config('zeus.tillagg_fn', '', true);
  return jsonb_build_object('kravbindning_id', v_id, 'kravversion', t.kravversion, 'kravhash', t.kravhash, 'ny', true);
end $$;

-- Sätter den levererade tupeln och skriver verifierad för tillägg med proveniens (7.4).
-- Anropas bara efter en positiv efterkontroll (C2 #148 R1). Den levererade versionen går aldrig bakåt.
create or replace function zeus_projekt_leverans_satt(p_kravbindning bigint, p_url text)
returns void language plpgsql security definer set search_path = public as $$
declare
  kb zeus_projekt_kravbindning;
  t agent_tasks;
  g zeus_granskningar;
  b zeus_projektbyggen;
begin
  select * into kb from zeus_projekt_kravbindning where id = p_kravbindning;
  select * into t from agent_tasks where id = kb.task_id;
  select * into g from zeus_granskningar where id = kb.granskning_id;
  select * into b from zeus_projektbyggen where project_id = t.projekt_id for update;
  if b.levererad_kravbindning is not null
     and (select kravversion from zeus_projekt_kravbindning where id = b.levererad_kravbindning) > kb.kravversion then
    return;
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  perform set_config('zeus.kravbindning_fn', '1', true);
  update zeus_projektbyggen set levererad_kravbindning = kb.id where project_id = t.projekt_id;
  perform set_config('zeus.kravbindning_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform zeus_projekt_tillagg_handelse(i.tillagg_id, 'verifierad', kb.task_id, kb.kravversion, kb.commit_sha, p_url)
     from zeus_projekt_krav_innehall i
    where i.project_id = t.projekt_id and i.version = kb.kravversion
      and i.tillagg_id = any (g.verifierade_tillagg)
      and coalesce((zeus_projekt_tillagg_senaste(i.tillagg_id)).status, 'mottagen') not in ('verifierad', 'ersatt');
end $$;

drop function zeus_projekt_kvitto(uuid, text, text[]);
drop function zeus_projekt_klar(uuid, text);

-- Fas B: kvittot efter pushen. Inget krav på running och uppdraget återupplivas aldrig; kvittot måste
-- gälla tupelns uppdrag och commit. Idempotent. En push är ingen leverans: den levererade versionen och
-- tilläggens verifierad sätts först av zeus_projekt_leverans_verifierad efter efterkontrollen (C2 #148 R1).
create or replace function zeus_projekt_kvitto(p_task uuid, p_commit text, p_filer text[], p_kravbindning bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  kb zeus_projekt_kravbindning;
  b zeus_projektbyggen;
  f text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren kvitterar en push';
  end if;
  select * into t from agent_tasks where id = p_task;
  select * into kb from zeus_projekt_kravbindning where id = p_kravbindning;
  if t.id is null or t.projekt_id is null or kb.id is null or kb.task_id <> p_task then
    raise exception 'zeus_spärr: kvittot gäller inte tupelns uppdrag';
  end if;
  if coalesce(p_commit, '') !~ '^[0-9a-f]{7,40}$' or kb.commit_sha not like p_commit || '%' then
    raise exception 'zeus_spärr: kvittot gäller inte tupelns commit';
  end if;
  select * into b from zeus_projektbyggen where project_id = t.projekt_id;
  foreach f in array coalesce(p_filer, '{}') loop
    if f !~ ('^' || b.slug || '/') or f ~ '(^|/)\.\.(/|$)' then
      raise exception 'zeus_spärr: % ligger utanför projektets mapp %/', f, b.slug;
    end if;
  end loop;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set senaste_commit = kb.commit_sha,
         status = case when status = 'vantar' then 'bygger' else status end
   where project_id = t.projekt_id;
  perform set_config('zeus.projekt_fn', '', true);
  return jsonb_build_object('projekt_id', t.projekt_id, 'slug', b.slug, 'commit', kb.commit_sha,
                            'kravbindning_id', kb.id, 'kravversion', kb.kravversion);
end $$;

-- Fas B: verifierad leverans. Bara efter kvittot för tupelns commit och en positiv efterkontroll av den
-- publicerade adressen (103). Först här blir versionen levererad och tilläggen verifierade. Idempotent.
create or replace function zeus_projekt_leverans_verifierad(p_task uuid, p_worker uuid, p_kravbindning bigint,
                                                            p_commit text, p_url text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  kb zeus_projekt_kravbindning;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren kvitterar en verifierad leverans';
  end if;
  select * into t from agent_tasks where id = p_task;
  select * into kb from zeus_projekt_kravbindning where id = p_kravbindning;
  if t.id is null or t.projekt_id is null or kb.id is null or kb.task_id <> p_task then
    raise exception 'zeus_spärr: leveransen gäller inte tupelns uppdrag';
  end if;
  -- R4: en parkerad eller överlämnad körning (gammal skrivare) kvitterar inget.
  if t.status <> 'running' or t.claimed_by is distinct from p_worker then
    raise exception 'zeus_spärr: den verifierade leveransen kräver aktuell claim på ett pågående projektuppdrag';
  end if;
  perform zeus_projekt_leverans_hinder_sparr(t.projekt_id);
  if coalesce(p_commit, '') !~ '^[0-9a-f]{7,40}$' or kb.commit_sha not like p_commit || '%' then
    raise exception 'zeus_spärr: leveransen gäller inte tupelns commit';
  end if;
  if (select senaste_commit from zeus_projektbyggen where project_id = t.projekt_id) is distinct from kb.commit_sha then
    raise exception 'zeus_spärr: pushen av tupelns commit är inte kvitterad';
  end if;
  if coalesce(p_url, '') !~ '^https://' then
    raise exception 'zeus_spärr: en verifierad leverans kräver den kontrollerade adressen';
  end if;
  perform zeus_projekt_leverans_satt(kb.id, p_url);
  return jsonb_build_object('projekt_id', t.projekt_id, 'kravbindning_id', kb.id, 'kravversion', kb.kravversion,
                            'levererad', (select levererad_kravbindning = kb.id from zeus_projektbyggen
                                           where project_id = t.projekt_id));
end $$;

-- Fas A: bygget markeras klart först när uppdragets nuvarande version är levererad.
create or replace function zeus_projekt_klar(p_task uuid, p_worker uuid, p_sammanfattning text, p_kravbindning bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  kb zeus_projekt_kravbindning;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren markerar ett bygge klart';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.projekt_id is null or t.status <> 'running' or t.claimed_by is distinct from p_worker then
    raise exception 'zeus_spärr: klart kräver aktuell claim på ett pågående projektuppdrag';
  end if;
  if t.projekt_typ <> 'bygg' then
    raise exception 'zeus_spärr: bara ett bygguppdrag markerar bygget som klart';
  end if;
  perform zeus_projekt_leverans_hinder_sparr(t.projekt_id);
  if length(btrim(coalesce(p_sammanfattning, ''))) < 20 then
    raise exception 'zeus_spärr: beskriv vad som är byggt (minst 20 tecken)';
  end if;
  select * into kb from zeus_projekt_kravbindning where id = p_kravbindning;
  if not found or kb.kravversion is distinct from t.kravversion or kb.kravhash is distinct from t.kravhash then
    raise exception 'zeus_spärr: inaktuell kravversion';
  end if;
  if (select levererad_kravbindning from zeus_projektbyggen where project_id = t.projekt_id) is distinct from kb.id
     or (select projekt_id from agent_tasks where id = kb.task_id) <> t.projekt_id then
    raise exception 'zeus_spärr: uppdragets kravversion är inte levererad';
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set status = 'klar', klar_at = now(), sammanfattning = left(btrim(p_sammanfattning), 2000)
   where project_id = t.projekt_id;
  perform set_config('zeus.projekt_fn', '', true);
  return jsonb_build_object('projekt_id', t.projekt_id, 'status', 'klar', 'kravversion', kb.kravversion);
end $$;

-- ================================================================ R4: avstämning efter extern effekt

-- C2 #148 R4: efter den första externa effekten (publicera, push) får ett osäkert slutkvitto aldrig
-- avsluta uppdraget. Raden här är avstämningspunkten: agentens klart-begäran och hur många gånger
-- uppdraget har parkerats. Pushens kvitto står i zeus_sidoeffekter ('projekt-push:<uppdrag>').
create table zeus_projekt_leveransavstamning (
  task_id uuid primary key references agent_tasks (id),
  kravbindning_id bigint references zeus_projekt_kravbindning (id),
  klar_sammanfattning text check (klar_sammanfattning is null or length(klar_sammanfattning) between 20 and 2000),
  parkeringar int not null default 0 check (parkeringar between 0 and 5),
  orsak text check (orsak is null or length(orsak) <= 300),
  uppdaterad timestamptz not null default now()
);
comment on table zeus_projekt_leveransavstamning is
  'Avstämningspunkten efter första externa effekten (143, C2 #148 R4). Skrivs bara av databasens funktioner.';

-- C2 #148 R6: färsk behörighet per skrivande operation (#132). En claim före en paus räcker inte:
-- verifierad leverans och klart nekas när nödstoppet är på eller projektet saknar publicera
-- (pausat, dödat eller återkallat mandat). Null betyder inget hinder.
create or replace function zeus_projekt_leverans_hinder(p_projekt uuid)
returns text language sql stable security definer set search_path = public as $$
  select case
    when (zeus_installning('nodstopp') #>> '{}')::boolean is true then 'nodstopp'
    when not zeus_projekt_mandat_tillater(p_projekt, 'publicera') then 'mandat'
  end
$$;

create or replace function zeus_projekt_leverans_hinder_sparr(p_projekt uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  case zeus_projekt_leverans_hinder(p_projekt)
    when 'nodstopp' then raise exception 'zeus_spärr: nödstoppet är på';
    when 'mandat' then raise exception 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt';
    else null;
  end case;
end $$;

-- Agentens projekt_klar sparas direkt, så att en omstart kan slutföra klart utan agenten.
create or replace function zeus_projekt_klar_begar(p_task uuid, p_worker uuid, p_sammanfattning text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sparar en klart-begäran';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.projekt_id is null or t.status <> 'running' or t.claimed_by is distinct from p_worker then
    raise exception 'zeus_spärr: klart-begäran kräver aktuell claim på ett pågående projektuppdrag';
  end if;
  if t.projekt_typ <> 'bygg' then
    raise exception 'zeus_spärr: bara ett bygguppdrag markerar bygget som klart';
  end if;
  if length(btrim(coalesce(p_sammanfattning, ''))) < 20 then
    raise exception 'zeus_spärr: beskriv vad som är byggt (minst 20 tecken)';
  end if;
  insert into zeus_projekt_leveransavstamning (task_id, klar_sammanfattning)
  values (p_task, left(btrim(p_sammanfattning), 2000))
  on conflict (task_id) do update set klar_sammanfattning = excluded.klar_sammanfattning, uppdaterad = now();
  return jsonb_build_object('task_id', p_task, 'klar_begard', true);
end $$;

-- Läget efter en omstart: den frysta tupeln, pushens kvitto, kvittot i databasen, leveransen och klart.
-- Exekveraren stämmer av mot detta innan något annat görs, och gör då ingen ny publicering eller push.
create or replace function zeus_projekt_leverans_lage(p_task uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  kb zeus_projekt_kravbindning;
  b zeus_projektbyggen;
  s zeus_sidoeffekter;
  a zeus_projekt_leveransavstamning;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren läser leveransens avstämning';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.projekt_id is null then
    raise exception 'zeus_spärr: avstämningen gäller ett projektuppdrag';
  end if;
  select * into kb from zeus_projekt_kravbindning where task_id = p_task order by id desc limit 1;
  select * into b from zeus_projektbyggen where project_id = t.projekt_id;
  select * into s from zeus_sidoeffekter where nyckel = 'projekt-push:' || p_task;
  select * into a from zeus_projekt_leveransavstamning where task_id = p_task;
  return jsonb_build_object(
    'kravbindning_id', kb.id, 'kravversion', kb.kravversion, 'commit', kb.commit_sha,
    'push', s.status, 'push_commit', s.resultat ->> 'sha', 'push_samma', (s.resultat -> 'samma') = 'true'::jsonb,
    'kvitterad', kb.id is not null and b.senaste_commit is not distinct from kb.commit_sha,
    'levererad', kb.id is not null and b.levererad_kravbindning is not distinct from kb.id,
    'klar', kb.id is not null and b.status = 'klar' and b.levererad_kravbindning is not distinct from kb.id
            and b.klar_at >= kb.frusen_at,
    'url', b.url, 'klar_sammanfattning', a.klar_sammanfattning, 'parkeringar', coalesce(a.parkeringar, 0),
    'hinder', zeus_projekt_leverans_hinder(t.projekt_id));
end $$;

-- Ett osäkert slutkvitto efter en extern effekt: uppdraget parkeras beständigt (väntande med
-- väntetid, aldrig completed). Claimen släpps, så att den gamla körningen inte kan slutkvittera.
-- Efter fem parkeringar nekas en sjätte; exekveraren lägger då uppdraget i felkön.
create or replace function zeus_projekt_leverans_parkera(p_task uuid, p_worker uuid, p_orsak text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_kb bigint;
  v_n int;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren parkerar en leverans';
  end if;
  select * into t from agent_tasks where id = p_task for update;
  if not found or t.projekt_id is null or t.status <> 'running' or t.claimed_by is distinct from p_worker then
    raise exception 'zeus_spärr: parkeringen kräver aktuell claim på ett pågående projektuppdrag';
  end if;
  select max(id) into v_kb from zeus_projekt_kravbindning where task_id = p_task;
  if v_kb is null or not exists (select 1 from zeus_sidoeffekter where nyckel = 'projekt-push:' || p_task) then
    raise exception 'zeus_spärr: uppdraget har ingen extern effekt att stämma av';
  end if;
  select coalesce((select parkeringar from zeus_projekt_leveransavstamning where task_id = p_task), 0) + 1 into v_n;
  if v_n > 5 then
    raise exception 'zeus_spärr: avstämningen har parkerats fem gånger; uppdraget går till felkön';
  end if;
  insert into zeus_projekt_leveransavstamning (task_id, kravbindning_id, parkeringar, orsak)
  values (p_task, v_kb, v_n, left(p_orsak, 300))
  on conflict (task_id) do update set kravbindning_id = excluded.kravbindning_id, parkeringar = excluded.parkeringar,
                                      orsak = excluded.orsak, uppdaterad = now();
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'pending', claimed_by = null, claimed_at = null, started_at = null,
         nasta_forsok_at = now() + make_interval(secs => 60 * v_n),
         tidigare_kostnad_sek = coalesce(cost_sek, 0), tidigare_tokens_in = coalesce(tokens_in, 0),
         tidigare_tokens_out = coalesce(tokens_out, 0)
   where id = p_task;
  perform set_config('zeus.uppdrag_fn', '', true);
  insert into agent_events (task_id, worker_id, event_type, data)
  values (p_task, p_worker, 'leverans_avstamning_parkerad',
          jsonb_build_object('kravbindning_id', v_kb, 'parkeringar', v_n, 'orsak', left(p_orsak, 300)));
  return jsonb_build_object('task_id', p_task, 'status', 'pending', 'parkeringar', v_n);
end $$;

-- ================================================================ 5.4 sammanslagning vid 30 krav

-- Kravlistan efter en sammanslagning: krav som står kvar behåller sin plats, och varje grupp står
-- på sin första källas plats. Index räknas från 0 i bas-versionens bestallda.
create or replace function zeus_krav_sammanslagen_lista(p_bestallda jsonb, p_grupper jsonb)
returns jsonb language plpgsql immutable set search_path = public as $$
declare
  ut jsonb := '[]'::jsonb;
  i int;
  g jsonb;
  v_forsta int;
begin
  for i in 0 .. jsonb_array_length(p_bestallda) - 1 loop
    select x into g from jsonb_array_elements(p_grupper) x
     where exists (select 1 from jsonb_array_elements_text(x -> 'kallor') k where k::int = i) limit 1;
    if g is null then
      ut := ut || jsonb_build_array(p_bestallda -> i);
    else
      select min(k::int) into v_forsta from jsonb_array_elements_text(g -> 'kallor') k;
      if v_forsta = i then
        ut := ut || jsonb_build_array(g -> 'ny_text');
      end if;
    end if;
  end loop;
  return ut;
end $$;

create or replace function zeus_projekt_sammanslagning_begar(p_projekt uuid, p_text text, p_request_id uuid,
                                                             p_bas_version int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_text text := btrim(p_text);
  f zeus_projekt_krav_forslag;
  k zeus_projekt_produktkrav;
  v_task uuid;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren begär en sammanslagning';
  end if;
  if p_request_id is null then
    raise exception 'zeus_spärr: request_id krävs';
  end if;
  perform 1 from board_projects where id = p_projekt for update;
  select * into f from zeus_projekt_krav_forslag where project_id = p_projekt and request_id = p_request_id;
  if found then
    if f.vantande_text is distinct from v_text then
      raise exception 'zeus_konflikt: request_id används redan för en annan begäran';
    end if;
    return jsonb_build_object('forslag_id', f.id, 'status', f.status, 'task_id', f.task_id, 'ny', false);
  end if;
  k := zeus_projekt_tillagg_forkontroll(p_projekt, v_text, p_bas_version);
  if k.id is null or jsonb_array_length(k.bestallda) < 30 then
    raise exception 'zeus_spärr: en sammanslagning behövs bara när projektet har 30 beställda krav';
  end if;
  if exists (select 1 from zeus_projekt_krav_forslag where project_id = p_projekt and status in ('begard', 'foreslagen')) then
    raise exception 'zeus_spärr: ett förslag om sammanslagning pågår redan för projektet';
  end if;
  -- Ingen direktstart (11.1): uppdraget hamnar i den vanliga kön. Det är inget bygguppdrag och
  -- räknas inte mot 133:s enda byggare eller dygnskvoten.
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [KRAVSAMMANSLAGNING] Föreslå vilka beställda krav i projekt ' || p_projekt
          || ' som kan slås ihop, så att högst 29 krav återstår. Spara förslaget med zeus_projekt_sammanslagning_spara.',
          (select id from zeus_workspaces where slug = 'projekt'), 'krav_sammanslagning')
  returning id into v_task;
  perform set_config('zeus.tillagg_fn', '1', true);
  insert into zeus_projekt_krav_forslag (project_id, request_id, bas_version, vantande_text, task_id)
  values (p_projekt, p_request_id, k.version, v_text, v_task) returning * into f;
  perform set_config('zeus.tillagg_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'projekt_krav_sammanslagning_begard', jsonb_build_object('project_id', p_projekt, 'forslag_id', f.id,
          'bas_version', k.version));
  return jsonb_build_object('forslag_id', f.id, 'status', 'begard', 'task_id', v_task, 'ny', true);
end $$;

-- Workerns svar. Valideringsfel kastas utan att något sparas; inaktuell bas är ett vanligt svar
-- och statusen ligger kvar efter commit (C2 R6).
create or replace function zeus_projekt_sammanslagning_spara(p_task uuid, p_worker uuid, p_forslag bigint,
                                                             p_grupper jsonb, p_hinder text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  f zeus_projekt_krav_forslag;
  k zeus_projekt_produktkrav;
  g jsonb;
  v_n int;
  v_index int[] := '{}';
  v_kallor int[];
  v_lista jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren sparar ett sammanslagningsförslag';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status <> 'running' or t.claimed_by is distinct from p_worker then
    raise exception 'zeus_spärr: förslaget sparas bara av uppdragets aktuella ägare';
  end if;
  select * into f from zeus_projekt_krav_forslag where id = p_forslag for update;
  if not found or f.task_id is distinct from p_task then
    raise exception 'zeus_spärr: förslaget hör inte till uppdraget';
  end if;
  if f.status = 'foreslagen' and f.grupper = p_grupper then
    return jsonb_build_object('status', 'foreslagen', 'forslag_id', f.id, 'ny', false);
  end if;
  if f.status <> 'begard' then
    raise exception 'zeus_spärr: förslaget är redan %', f.status;
  end if;
  perform 1 from board_projects where id = f.project_id for update;
  k := zeus_projekt_krav_senaste(f.project_id);
  if k.version is distinct from f.bas_version then
    perform set_config('zeus.tillagg_fn', '1', true);
    update zeus_projekt_krav_forslag set status = 'inaktuell' where id = f.id;
    perform set_config('zeus.tillagg_fn', '', true);
    return jsonb_build_object('status', 'inaktuell', 'senaste_version', coalesce(k.version, 0));
  end if;
  if p_hinder is not null then
    if length(btrim(p_hinder)) not between 1 and 1000 or p_grupper is not null then
      raise exception 'zeus_spärr: ett hinder har en kort förklaring och inga grupper';
    end if;
    perform set_config('zeus.tillagg_fn', '1', true);
    update zeus_projekt_krav_forslag set status = 'hinder', hinder = btrim(p_hinder) where id = f.id;
    perform set_config('zeus.tillagg_fn', '', true);
    return jsonb_build_object('status', 'hinder', 'forslag_id', f.id);
  end if;
  v_n := jsonb_array_length(k.bestallda);
  if jsonb_typeof(p_grupper) is distinct from 'array' or jsonb_array_length(p_grupper) < 1 then
    raise exception 'zeus_spärr: förslaget ska ha minst en grupp';
  end if;
  for g in select * from jsonb_array_elements(p_grupper) loop
    if jsonb_typeof(g) <> 'object' or jsonb_typeof(g -> 'kallor') is distinct from 'array'
       or jsonb_typeof(g -> 'ny_text') is distinct from 'string'
       or exists (select 1 from jsonb_object_keys(g) x where x not in ('kallor', 'ny_text')) then
      raise exception 'zeus_spärr: varje grupp har kallor (index) och ny_text';
    end if;
    if exists (select 1 from jsonb_array_elements(g -> 'kallor') x
                where jsonb_typeof(x) <> 'number' or (x #>> '{}') !~ '^[0-9]+$' or (x #>> '{}')::int >= v_n) then
      raise exception 'zeus_spärr: källindex ska vara heltal i bas-versionens krav (0-%)', v_n - 1;
    end if;
    select array_agg((x #>> '{}')::int) into v_kallor from jsonb_array_elements(g -> 'kallor') x;
    if cardinality(v_kallor) < 2 or cardinality(v_kallor) <> (select count(distinct u) from unnest(v_kallor) u) then
      raise exception 'zeus_spärr: en grupp slår ihop minst två olika krav';
    end if;
    if v_index && v_kallor then
      raise exception 'zeus_spärr: ett krav finns i två grupper';
    end if;
    v_index := v_index || v_kallor;
    if length(g ->> 'ny_text') not between 10 and 1000 or (g ->> 'ny_text') <> btrim(g ->> 'ny_text') then
      raise exception 'zeus_spärr: ny_text ska vara 10-1000 tecken utan kantblanksteg';
    end if;
    if zeus_krav_norm(g ->> 'ny_text') = zeus_krav_norm(f.vantande_text) then
      raise exception 'zeus_spärr: ny_text får inte vara det väntande tillägget';
    end if;
  end loop;
  v_lista := zeus_krav_sammanslagen_lista(k.bestallda, p_grupper);
  if jsonb_array_length(v_lista) > 29 then
    raise exception 'zeus_spärr: efter sammanslagningen ska högst 29 krav återstå (nu %)', jsonb_array_length(v_lista);
  end if;
  if not zeus_produktkrav_lista_giltig(v_lista, 1) then
    raise exception 'zeus_spärr: en ny text krockar med ett krav som står kvar';
  end if;
  perform set_config('zeus.tillagg_fn', '1', true);
  update zeus_projekt_krav_forslag set grupper = p_grupper, status = 'foreslagen' where id = f.id;
  perform set_config('zeus.tillagg_fn', '', true);
  return jsonb_build_object('status', 'foreslagen', 'forslag_id', f.id, 'antal_efter', jsonb_array_length(v_lista), 'ny', true);
end $$;

-- Ägarens godkännande: v (sammanslagen) och v+1 (det väntande tillägget) i samma transaktion.
create or replace function zeus_projekt_sammanslagning_godkann(p_forslag bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_projekt_krav_forslag;
  k zeus_projekt_produktkrav;
  v_version int;
  v_lista jsonb;
  r record;
  g jsonb;
  v_idx int;
  v_bar text;
  v_tillagg jsonb;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren godkänner en sammanslagning';
  end if;
  select * into f from zeus_projekt_krav_forslag where id = p_forslag;
  if not found then
    raise exception 'zeus_spärr: förslaget finns inte';
  end if;
  perform 1 from board_projects where id = f.project_id for update;
  select * into f from zeus_projekt_krav_forslag where id = p_forslag for update;
  if f.status = 'godkand' then
    return jsonb_build_object('status', 'godkand', 'forslag_id', f.id, 'ny_version', f.ny_version,
                              'tillagg_id', (select id from zeus_projekt_tillagg where project_id = f.project_id
                                              and request_id = f.request_id), 'ny', false);
  end if;
  if f.status <> 'foreslagen' then
    raise exception 'zeus_spärr: förslaget är %', f.status;
  end if;
  k := zeus_projekt_krav_senaste(f.project_id);
  if k.version is distinct from f.bas_version then
    perform set_config('zeus.tillagg_fn', '1', true);
    update zeus_projekt_krav_forslag set status = 'inaktuell' where id = f.id;
    perform set_config('zeus.tillagg_fn', '', true);
    return jsonb_build_object('status', 'inaktuell', 'konflikt', 'kraven har ändrats sedan förslaget togs fram',
                              'senaste_version', coalesce(k.version, 0));
  end if;
  v_version := k.version + 1;
  v_lista := zeus_krav_sammanslagen_lista(k.bestallda, f.grupper);
  -- (a0) Tillämpningsraden före v, så att triggern inte fyller v med textregeln (R7).
  perform set_config('zeus.krav_tillampning_fn', '1', true);
  insert into zeus_projekt_krav_tillampning (project_id, version, forslag_id) values (f.project_id, v_version, f.id);
  perform set_config('zeus.krav_tillampning_fn', '', true);
  -- (a) Version v; acceptans, förslag och låsta kriterier är orörda.
  perform set_config('zeus.produktkrav_fn', '1', true);
  insert into zeus_projekt_produktkrav (project_id, version, bestallda, acceptans, forslag, kalla, sha256)
  values (f.project_id, v_version, v_lista, k.acceptans, k.forslag, 'agaren',
          zeus_produktkrav_sha(v_lista, k.acceptans, k.forslag));
  perform set_config('zeus.produktkrav_fn', '', true);
  -- (b) Bärarna flyttas enligt grupperingen.
  perform set_config('zeus.tillagg_fn', '1', true);
  for r in select * from zeus_projekt_krav_innehall where project_id = f.project_id and version = k.version loop
    select (o - 1)::int into v_idx from jsonb_array_elements_text(k.bestallda) with ordinality e(x, o)
     where zeus_krav_norm(x) = r.bar_text limit 1;
    if v_idx is null then
      raise exception 'zeus_spärr: tillägg % saknar bärare i version %', r.tillagg_id, k.version;
    end if;
    select x into g from jsonb_array_elements(f.grupper) x
     where exists (select 1 from jsonb_array_elements_text(x -> 'kallor') c where c::int = v_idx) limit 1;
    v_bar := case when g is null then r.bar_text else zeus_krav_norm(g ->> 'ny_text') end;
    insert into zeus_projekt_krav_innehall (project_id, version, tillagg_id, bar_text)
    values (f.project_id, v_version, r.tillagg_id, v_bar);
    v_idx := null; g := null;
  end loop;
  perform set_config('zeus.tillagg_fn', '', true);
  -- (c) Det väntande tillägget som v+1, via samma väg som 5.1.
  v_tillagg := zeus_projekt_tillagg_skriv(f.project_id, f.vantande_text, f.request_id, v_version);
  -- (d)
  perform set_config('zeus.tillagg_fn', '1', true);
  update zeus_projekt_krav_forslag set status = 'godkand', ny_version = v_version where id = f.id;
  perform set_config('zeus.tillagg_fn', '', true);
  insert into agent_events (event_type, data)
  values ('projekt_krav_sammanslagna', jsonb_build_object('project_id', f.project_id, 'forslag_id', f.id,
          'bas_version', k.version, 'ny_version', v_version, 'tillagg_id', v_tillagg -> 'tillagg_id'));
  return jsonb_build_object('status', 'godkand', 'forslag_id', f.id, 'ny_version', v_version,
                            'tillagg_id', v_tillagg -> 'tillagg_id', 'tillagg_version', v_tillagg -> 'kravversion', 'ny', true);
end $$;

create or replace function zeus_projekt_sammanslagning_avvisa(p_forslag bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f zeus_projekt_krav_forslag;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren avvisar en sammanslagning';
  end if;
  select * into f from zeus_projekt_krav_forslag where id = p_forslag for update;
  if not found then
    raise exception 'zeus_spärr: förslaget finns inte';
  end if;
  if f.status = 'avvisad' then
    return jsonb_build_object('status', 'avvisad', 'forslag_id', f.id, 'ny', false);
  end if;
  if f.status <> 'foreslagen' then
    raise exception 'zeus_spärr: förslaget är %', f.status;
  end if;
  perform set_config('zeus.tillagg_fn', '1', true);
  update zeus_projekt_krav_forslag set status = 'avvisad' where id = f.id;
  perform set_config('zeus.tillagg_fn', '', true);
  return jsonb_build_object('status', 'avvisad', 'forslag_id', f.id, 'ny', true);
end $$;

-- ================================================================ rättigheter

alter table zeus_projekt_tillagg enable row level security;
alter table zeus_projekt_krav_innehall enable row level security;
alter table zeus_projekt_tillagg_handelser enable row level security;
alter table zeus_projekt_kravbindning enable row level security;
alter table zeus_projekt_krav_forslag enable row level security;
alter table zeus_projekt_krav_tillampning enable row level security;
alter table zeus_projekt_leveransavstamning enable row level security;
create policy zeus_projekt_tillagg_agare on zeus_projekt_tillagg for select to authenticated using (public.is_admin());
create policy zeus_projekt_krav_innehall_agare on zeus_projekt_krav_innehall for select to authenticated using (public.is_admin());
create policy zeus_projekt_tillagg_handelser_agare on zeus_projekt_tillagg_handelser for select to authenticated using (public.is_admin());
create policy zeus_projekt_kravbindning_agare on zeus_projekt_kravbindning for select to authenticated using (public.is_admin());
create policy zeus_projekt_krav_forslag_agare on zeus_projekt_krav_forslag for select to authenticated using (public.is_admin());
create policy zeus_projekt_krav_tillampning_agare on zeus_projekt_krav_tillampning for select to authenticated using (public.is_admin());
revoke all on zeus_projekt_tillagg, zeus_projekt_krav_innehall, zeus_projekt_tillagg_handelser, zeus_projekt_kravbindning,
              zeus_projekt_krav_forslag, zeus_projekt_krav_tillampning from public, anon, authenticated, service_role;
grant select on zeus_projekt_tillagg, zeus_projekt_krav_innehall, zeus_projekt_tillagg_handelser, zeus_projekt_kravbindning,
                zeus_projekt_krav_forslag, zeus_projekt_krav_tillampning to authenticated;
revoke all on zeus_projekt_leveransavstamning from public, anon, authenticated, service_role;
revoke all on zeus_projekt_tillagg_status from public, anon, authenticated, service_role;
grant select on zeus_projekt_tillagg_status to authenticated;

-- Interna funktioner: ingen roll anropar dem direkt.
revoke all on function zeus_krav_norm(text) from public, anon, authenticated, service_role;
revoke all on function zeus_produktkrav_sha(jsonb, jsonb, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_krav_senaste(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_tillagg_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_krav_tillampning_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_krav_forslag_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_uppdrag_kravversion_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_projektbygge_leverans_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_tillagg_handelse(bigint, text, uuid, int, text, text, text) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_tillagg_senaste(bigint) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_krav_innehall_fyll(uuid, int) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_krav_innehall_trigger() from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_tillagg_skriv(uuid, text, uuid, int) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_tillagg_forkontroll(uuid, text, int) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_leverans_satt(bigint, text) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_leverans_hinder(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_leverans_hinder_sparr(uuid) from public, anon, authenticated, service_role;
revoke all on function zeus_granskning_spara_intern(uuid, text, text, jsonb, jsonb, jsonb, text, boolean, int, text, bigint[])
  from public, anon, authenticated, service_role;
revoke all on function zeus_krav_sammanslagen_lista(jsonb, jsonb) from public, anon, authenticated, service_role;
revoke all on function zeus_projekt_produktkrav_underlag_version(uuid, int) from public, anon, authenticated, service_role;

-- Läsfunktioner i ägarens vyer (security_invoker) och för exekveraren.
revoke all on function zeus_projekt_tillagg_vantar(uuid) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_tillagg_vantar(uuid) to authenticated, service_role;
revoke all on function zeus_projekt_tillagg_vantar_pa(uuid) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_tillagg_vantar_pa(uuid) to authenticated, service_role;

-- Ägaren.
revoke all on function zeus_projekt_lagg_till(uuid, text, uuid, int) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_lagg_till(uuid, text, uuid, int) to authenticated;
revoke all on function zeus_projekt_sammanslagning_begar(uuid, text, uuid, int) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_sammanslagning_begar(uuid, text, uuid, int) to authenticated;
revoke all on function zeus_projekt_sammanslagning_godkann(bigint) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_sammanslagning_godkann(bigint) to authenticated;
revoke all on function zeus_projekt_sammanslagning_avvisa(bigint) from public, anon, authenticated, service_role;
grant execute on function zeus_projekt_sammanslagning_avvisa(bigint) to authenticated;

-- Exekveraren (service_role).
revoke all on function zeus_projekt_kravkontroll(uuid, uuid, int) from public, anon, authenticated;
grant execute on function zeus_projekt_kravkontroll(uuid, uuid, int) to service_role;
revoke all on function zeus_projekt_frys_kravbindning(uuid, uuid, text, uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_frys_kravbindning(uuid, uuid, text, uuid) to service_role;
revoke all on function zeus_projekt_kvitto(uuid, text, text[], bigint) from public, anon, authenticated;
grant execute on function zeus_projekt_kvitto(uuid, text, text[], bigint) to service_role;
revoke all on function zeus_projekt_leverans_verifierad(uuid, uuid, bigint, text, text) from public, anon, authenticated;
grant execute on function zeus_projekt_leverans_verifierad(uuid, uuid, bigint, text, text) to service_role;
revoke all on function zeus_projekt_klar_begar(uuid, uuid, text) from public, anon, authenticated;
grant execute on function zeus_projekt_klar_begar(uuid, uuid, text) to service_role;
revoke all on function zeus_projekt_leverans_lage(uuid) from public, anon, authenticated;
grant execute on function zeus_projekt_leverans_lage(uuid) to service_role;
revoke all on function zeus_projekt_leverans_parkera(uuid, uuid, text) from public, anon, authenticated;
grant execute on function zeus_projekt_leverans_parkera(uuid, uuid, text) to service_role;
revoke all on function zeus_projekt_klar(uuid, uuid, text, bigint) from public, anon, authenticated;
grant execute on function zeus_projekt_klar(uuid, uuid, text, bigint) to service_role;
revoke all on function zeus_granskning_spara(uuid, text, text, jsonb, jsonb, jsonb, text, int, text, bigint[]) from public, anon, authenticated;
grant execute on function zeus_granskning_spara(uuid, text, text, jsonb, jsonb, jsonb, text, int, text, bigint[]) to service_role;
revoke all on function zeus_projekt_sammanslagning_spara(uuid, uuid, bigint, jsonb, text) from public, anon, authenticated;
grant execute on function zeus_projekt_sammanslagning_spara(uuid, uuid, bigint, jsonb, text) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_projekt_tillagg();  Allt rullas tillbaka.
create or replace function zeus_selftest_projekt_tillagg()
returns table (test text, ok boolean, detalj text)
-- Inte security definer: testet byter roll för att pröva RLS som en vanlig användare (som 140).
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Småföretag saknar en enkel bokningssida.', 'malgrupp', 'Svenska småföretag',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  kriterier jsonb := '["Sidan laddar på mobil", "Bokningen sparas med kvitto", "Ingen kunddata läcker"]';
  krit jsonb := '[{"kriterium": "Sidan laddar på mobil", "uppfyllt": true, "belagg": "visuell granskning"}]';
  svar jsonb; ide uuid; rad uuid; v_sha text; n int; i int;
  pa uuid; pq uuid; pr uuid; w uuid; w2 uuid; t1 uuid; t2 uuid; tf uuid;
  ta1 bigint; ta2 bigint; ta3 bigint; tb bigint; tr bigint; kb bigint; kb2 bigint; g1 uuid; g2 uuid; fid bigint; fid2 bigint; fid3 bigint;
  h1 text; h2 text; sha text := repeat('ab', 20); v_det text; v_status text; v_lista jsonb; fore_hash text; efter_hash text;
  r1 uuid := gen_random_uuid(); r2 uuid := gen_random_uuid(); rq uuid := gen_random_uuid(); rq2 uuid := gen_random_uuid();
  rq3 uuid := gen_random_uuid();
  m text[] := array_fill(null::text, array[16]);
begin
  select md5(coalesce((select string_agg(x.id::text||x.status,'|' order by x.id) from board_projects x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_projekt_produktkrav x),'')
          || coalesce((select string_agg(x.id::text||x.status,'|' order by x.id) from agent_tasks x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into fore_hash;
  begin
    -- Fixturer inom rollback: plats för testets projekt, en exekverare och tre projekt med byggbudget.
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    insert into agent_workers (name) values ('selftest-143-a') returning id into w;
    insert into agent_workers (name) values ('selftest-143-b') returning id into w2;
    for n in 1..3 loop
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_skapa('Bokningssida 143 ' || n, kort, null);
      ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
      select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_godkann_kriterier(ide, v_sha, 50, 0, 0, 0, array['publicera'], kriterier, null, null);
      case n when 1 then pa := (svar ->> 'project_id')::uuid; when 2 then pq := (svar ->> 'project_id')::uuid;
             else pr := (svar ->> 'project_id')::uuid; end case;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id in (pa, pq, pr) and status = 'pending';
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, claimed_by)
    values ('[TEXTLÄGE] [PROJEKT] selftest 143', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 1,
            pa, 'bygg', 'running', w) returning id into t1;
    perform set_config('zeus.projekt_fn', '', true);

    -- 1. Tillägg före första kravet ger version 1, och tillägget ingår i sin egen version (R4).
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_projekt_lagg_till(pa, '  Kontaktformulär på startsidan med kvitto  ', r1, 0);
    ta1 := (svar ->> 'tillagg_id')::bigint;
    perform set_config('request.jwt.claims', '', true);
    if (svar ->> 'kravversion')::int <> 1 or (svar ->> 'ny')::boolean is not true or (svar ->> 'status') <> 'mottagen' then
      m[1] := 'första tillägget gav fel svar: ' || svar::text;
    elsif not exists (select 1 from zeus_projekt_krav_innehall where project_id = pa and version = 1 and tillagg_id = ta1
                       and bar_text = 'kontaktformulär på startsidan med kvitto') then
      m[1] := 'tillägget ingår inte i sin egen version';
    elsif (select bestallda from zeus_projekt_produktkrav where project_id = pa and version = 1)
          <> '["Kontaktformulär på startsidan med kvitto"]'::jsonb then
      m[1] := 'version 1 har fel krav';
    elsif (select kravversion from agent_tasks where id = t1) <> 0 then
      m[1] := 'ett pågående uppdrag bands om utan kontrollpunkt';
    end if;

    -- 2. Idempotens, konflikt och dubblett.
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_projekt_lagg_till(pa, 'Kontaktformulär på startsidan med kvitto', r1, 0);
    if (svar ->> 'ny')::boolean is not false or (svar ->> 'tillagg_id')::bigint <> ta1 then
      m[2] := 'samma request_id gav ett nytt tillägg';
    end if;
    for n in 1..3 loop
      begin
        case n
          when 1 then perform zeus_projekt_lagg_till(pa, 'Ett helt annat tillägg för samma nyckel', r1, 1);
          when 2 then perform zeus_projekt_lagg_till(pa, 'Ett tillägg mot en gammal version', gen_random_uuid(), 0);
          else perform zeus_projekt_lagg_till(pa, 'KONTAKTFORMULÄR på startsidan med kvitto', gen_random_uuid(), 1);
        end case;
        m[2] := coalesce(m[2], 'fall ' || n || ' sparades');
      exception when others then
        if (n = 1 and sqlerrm <> 'zeus_konflikt: request_id används redan för ett annat tillägg')
           or (n = 2 and sqlerrm <> 'zeus_konflikt: kraven har ändrats sedan du läste dem (version 1)')
           or (n = 3 and sqlerrm <> 'zeus_spärr: kravet finns redan') then
          m[2] := coalesce(m[2], 'fall ' || n || ': ' || sqlerrm);
        end if;
      end;
    end loop;
    if (select count(*) from zeus_projekt_produktkrav where project_id = pa) <> 1 then
      m[2] := coalesce(m[2], 'ett nekat tillägg skapade en version');
    end if;

    -- 3. Bara ägaren och bara via funktionerna.
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_projekt_lagg_till(pa, 'En annan användares tillägg i projektet', gen_random_uuid(), 1);
      m[3] := 'en annan användare lade till';
    exception when others then
      if sqlerrm <> 'zeus_spärr: bara ägaren lägger till i ett projekt' then m[3] := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    for n in 1..6 loop
      begin
        case n
          when 1 then insert into zeus_projekt_tillagg (project_id, request_id, text, bas_version, kravversion)
                      values (pa, gen_random_uuid(), 'Direkt insättning förbi funktionen', 1, 2);
          when 2 then insert into zeus_projekt_krav_innehall (project_id, version, tillagg_id, bar_text) values (pa, 1, ta1, 'x');
          when 3 then insert into zeus_projekt_tillagg_handelser (tillagg_id, status) values (ta1, 'byggs');
          when 4 then insert into zeus_projekt_krav_tillampning (project_id, version, forslag_id) values (pa, 9, 1);
          when 5 then update agent_tasks set kravversion = 1 where id = t1;
          else delete from zeus_projekt_tillagg_handelser where tillagg_id = ta1;
        end case;
        m[3] := coalesce(m[3], 'direkt skrivning ' || n || ' gick förbi funktionerna');
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then m[3] := coalesce(m[3], 'fall ' || n || ': ' || sqlerrm); end if;
      end;
    end loop;

    -- 4. R1: v1[A] -> tillägg v2[A,B] -> ägarsparning v3[A]: B ersatt (v3), aldrig väntande.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_satt_produktkrav(pq, '["Krav A finns från början i projektet"]', null, null, 'agaren');
    svar := zeus_projekt_lagg_till(pq, 'Krav B kommer som ett tillägg senare', gen_random_uuid(), 1);
    tb := (svar ->> 'tillagg_id')::bigint;
    if zeus_projekt_tillagg_vantar(pq) <> 1 then m[4] := 'B räknades inte som väntande i v2'; end if;
    perform zeus_projekt_satt_produktkrav(pq, '["Krav A finns från början i projektet"]', '["Kontrollerad av ägaren"]', null, 'agaren');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_projekt_tillagg_senaste(tb)).status is distinct from 'ersatt'
       or (zeus_projekt_tillagg_senaste(tb)).kravversion is distinct from 3 then
      m[4] := coalesce(m[4], 'B blev inte ersatt i v3');
    elsif zeus_projekt_tillagg_vantar(pq) <> 0 then
      m[4] := coalesce(m[4], 'ett ersatt tillägg räknades som väntande');
    end if;

    -- 5. Gamla versioner och andra projekt är orörda.
    if (select bestallda from zeus_projekt_produktkrav where project_id = pq and version = 1)
       <> '["Krav A finns från början i projektet"]'::jsonb
       or exists (select 1 from zeus_projekt_tillagg where project_id = pr)
       or exists (select 1 from zeus_projekt_produktkrav where project_id = pr) then
      m[5] := 'en gammal version eller ett annat projekt ändrades';
    end if;

    -- 6. Ombindning vid kontrollpunkt före frysning; den gamla versionen är en nekad fence.
    begin
      perform zeus_projekt_kravkontroll(t1, w, 1);
      m[6] := 'fel förväntad version godtogs';
    exception when others then
      if sqlerrm <> 'zeus_spärr: inaktuell kravversion' then m[6] := sqlerrm; end if;
    end;
    begin
      perform zeus_projekt_kravkontroll(t1, w2, 0);
      m[6] := coalesce(m[6], 'en annan exekverare band om');
    exception when others then
      if sqlerrm <> 'zeus_spärr: inaktuell kravversion' then m[6] := coalesce(m[6], sqlerrm); end if;
    end;
    svar := zeus_projekt_kravkontroll(t1, w, 0);
    if (svar ->> 'ombunden')::boolean is not true or (svar ->> 'kravversion')::int <> 1
       or (select kravversion from agent_tasks where id = t1) <> 1
       or (zeus_projekt_tillagg_senaste(ta1)).status <> 'byggs' then
      m[6] := coalesce(m[6], 'ombindningen gav fel resultat: ' || svar::text);
    end if;
    begin
      perform zeus_projekt_kravkontroll(t1, w, 0);
      m[6] := coalesce(m[6], 'den gamla versionen godtogs efter ombindning');
    exception when others then
      if sqlerrm <> 'zeus_spärr: inaktuell kravversion' then m[6] := coalesce(m[6], sqlerrm); end if;
    end;

    -- 7. R5: en granskning av N som sparas efter ombindning till N+1 nekas; en ny granskning av N+1 godtas.
    h1 := (select sha256 from zeus_projekt_produktkrav where project_id = pa and version = 1);
    perform set_config('request.jwt.claims', owner_claims, true);
    ta2 := (zeus_projekt_lagg_till(pa, 'Prislista som sida med tre paket', gen_random_uuid(), 1) ->> 'tillagg_id')::bigint;
    perform set_config('request.jwt.claims', '', true);
    h2 := (select sha256 from zeus_projekt_produktkrav where project_id = pa and version = 2);
    perform zeus_gr_test_anrop(t1, 'koda-liten', 1);
    perform zeus_gr_test_anrop(t1, 'granska', 2);
    perform zeus_projekt_kravkontroll(t1, w, 1);
    for n in 1..3 loop
      begin
        case n
          when 1 then perform zeus_granskning_spara(t1, sha, 'godkann', krit, '[]', '[]', 'Bra', 1, h1, array[ta1]);
          when 2 then perform zeus_granskning_spara(t1, sha, 'godkann', krit, '[]', '[]', 'Bra', 2, h2, array[999999]::bigint[]);
          else perform zeus_granskning_spara(t1, sha, 'godkann', krit, '[]', '[]', 'Bra');
        end case;
        m[7] := coalesce(m[7], 'fall ' || n || ' sparades');
      exception when others then
        if (n = 1 and sqlerrm <> 'zeus_spärr: kraven har bundits om under granskningen; granska igen')
           or (n = 2 and sqlerrm <> 'zeus_spärr: verifierade tillägg ska ingå i uppdragets kravversion')
           or (n = 3 and sqlerrm <> 'zeus_spärr: en projektgranskning sparas med kravversion och kravhash (143)') then
          m[7] := coalesce(m[7], 'fall ' || n || ': ' || sqlerrm);
        end if;
      end;
    end loop;
    svar := zeus_granskning_spara(t1, sha, 'godkann', krit, '[]', '[]', 'Bra', 2, h2, array[ta1]);
    g2 := (svar ->> 'granskning_id')::uuid;
    if (svar ->> 'godkand')::boolean is not true or (svar ->> 'kravversion')::int <> 2 then
      m[7] := coalesce(m[7], 'granskningen av N+1 godtogs inte: ' || svar::text);
    elsif (zeus_granskning_for(t1, sha) ->> 'granskning_id')::uuid is distinct from g2 then
      m[7] := coalesce(m[7], 'den sparade granskningen återanvänds inte för samma version');
    end if;

    -- 8. Frysning: kräver aktuell claim och granskningen av samma version; ingen ombindning efter frysning.
    begin
      perform zeus_projekt_frys_kravbindning(t1, w2, sha, g2);
      m[8] := 'en annan exekverare frös';
    exception when others then
      if sqlerrm <> 'zeus_spärr: frysningen kräver aktuell claim på ett pågående projektuppdrag' then m[8] := sqlerrm; end if;
    end;
    svar := zeus_projekt_frys_kravbindning(t1, w, sha, g2);
    kb := (svar ->> 'kravbindning_id')::bigint;
    if (svar ->> 'ny')::boolean is not true or (svar ->> 'kravversion')::int <> 2
       or (zeus_projekt_frys_kravbindning(t1, w, sha, g2) ->> 'kravbindning_id')::bigint <> kb then
      m[8] := coalesce(m[8], 'frysningen gav fel tupel: ' || svar::text);
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    ta3 := (zeus_projekt_lagg_till(pa, 'Öppettider i sidfoten på alla sidor', gen_random_uuid(), 2) ->> 'tillagg_id')::bigint;
    perform set_config('request.jwt.claims', '', true);
    svar := zeus_projekt_kravkontroll(t1, w, 2);
    if (svar ->> 'ombunden')::boolean is not false or svar ->> 'orsak' <> 'fryst'
       or (select kravversion from agent_tasks where id = t1) <> 2 then
      m[8] := coalesce(m[8], 'en sen ombindning efter frysning godtogs: ' || svar::text);
    end if;
    begin
      update zeus_projekt_kravbindning set kravversion = 3 where id = kb;
      m[8] := coalesce(m[8], 'tupeln kunde ändras');
    exception when others then
      if sqlerrm not like 'zeus_spärr:%' then m[8] := coalesce(m[8], sqlerrm); end if;
    end;

    -- 9. PC-slutgrindar med tupeln; verifierad kräver proveniens och granskningens lista (7.4).
    begin
      perform zeus_projekt_klar(t1, w, 'Bokningssidan är byggd med formulär och prislista.', kb);
      m[9] := 'klart godtogs före leveransen';
    exception when others then
      if sqlerrm <> 'zeus_spärr: uppdragets kravversion är inte levererad' then m[9] := sqlerrm; end if;
    end;
    begin
      perform zeus_projekt_kvitto(t1, repeat('cd', 20), array[]::text[], kb);
      m[9] := coalesce(m[9], 'ett kvitto för en annan commit godtogs');
    exception when others then
      if sqlerrm <> 'zeus_spärr: kvittot gäller inte tupelns commit' then m[9] := coalesce(m[9], sqlerrm); end if;
    end;
    svar := zeus_projekt_kvitto(t1, sha, array[(select slug from zeus_projektbyggen where project_id = pa) || '/index.html'], kb);
    -- C2 #148 R1: en push är ingen leverans. Utan positiv efterkontroll är inget levererat och klart nekas.
    if (select levererad_kravbindning from zeus_projektbyggen where project_id = pa) is not null
       or (zeus_projekt_tillagg_senaste(ta1)).status = 'verifierad' then
      m[9] := coalesce(m[9], 'kvittot för pushen satte leveransen före efterkontrollen');
    end if;
    begin
      perform zeus_projekt_klar(t1, w, 'Bokningssidan är byggd med formulär och prislista.', kb);
      m[9] := coalesce(m[9], 'klart godtogs före en verifierad leverans');
    exception when others then
      if sqlerrm <> 'zeus_spärr: uppdragets kravversion är inte levererad' then m[9] := coalesce(m[9], sqlerrm); end if;
    end;
    begin
      perform zeus_projekt_leverans_verifierad(t1, w, kb, sha, null);
      m[9] := coalesce(m[9], 'en leverans utan kontrollerad adress godtogs');
    exception when others then
      if sqlerrm <> 'zeus_spärr: en verifierad leverans kräver den kontrollerade adressen' then m[9] := coalesce(m[9], sqlerrm); end if;
    end;
    perform zeus_projekt_leverans_verifierad(t1, w, kb, sha, 'https://bokning.exempel.se');
    if (select levererad_kravbindning from zeus_projektbyggen where project_id = pa) is distinct from kb then
      m[9] := coalesce(m[9], 'den verifierade leveransen satte inte den levererade tupeln');
    elsif (zeus_projekt_tillagg_senaste(ta1)).status <> 'verifierad'
          or (zeus_projekt_tillagg_senaste(ta1)).commit_sha <> sha then
      m[9] := coalesce(m[9], 'tillägg 1 verifierades inte med commit');
    elsif (zeus_projekt_tillagg_senaste(ta2)).status = 'verifierad' then
      m[9] := coalesce(m[9], 'tillägg 2 verifierades utan att finnas i granskningens lista');
    elsif (zeus_projekt_tillagg_senaste(ta3)).status = 'verifierad' then
      m[9] := coalesce(m[9], 'tillägg 3 (v3) verifierades av en leverans av v2');
    end if;
    perform zeus_projekt_kvitto(t1, sha, array[]::text[], kb);
    perform zeus_projekt_leverans_verifierad(t1, w, kb, sha, 'https://bokning.exempel.se');
    if (select count(*) from zeus_projekt_tillagg_handelser where tillagg_id = ta1 and status = 'verifierad') <> 1 then
      m[9] := coalesce(m[9], 'ett upprepat kvitto eller en upprepad leverans skrev händelser igen');
    elsif (zeus_projekt_tillagg_senaste(ta1)).url is distinct from 'https://bokning.exempel.se' then
      m[9] := coalesce(m[9], 'verifierad saknar den kontrollerade adressen');
    end if;
    -- 16. C2 #148 R4: ett osäkert slutkvitto efter pushen parkerar uppdraget; omstarten stämmer av.
    -- (a) Databasen har sparat, men svaret tappades: samma verifierade kvitto igen ger samma svar.
    if (zeus_projekt_leverans_verifierad(t1, w, kb, sha, 'https://bokning.exempel.se') ->> 'levererad')::boolean is not true then
      m[16] := 'ett upprepat verifierat kvitto efter ett tappat svar gav inte levererad';
    end if;
    begin
      perform zeus_projekt_leverans_parkera(t1, w, 'osäkert svar');
      m[16] := coalesce(m[16], 'en parkering utan extern effekt godtogs');
    exception when others then
      if sqlerrm <> 'zeus_spärr: uppdraget har ingen extern effekt att stämma av' then m[16] := coalesce(m[16], sqlerrm); end if;
    end;
    insert into zeus_sidoeffekter (nyckel, task_id, typ, status, resultat, klar_at)
    values ('projekt-push:' || t1, t1, 'projekt_push', 'klar', jsonb_build_object('sha', sha, 'granskad', sha, 'samma', true), now());
    perform zeus_projekt_klar_begar(t1, w, 'Bokningssidan är byggd med formulär och prislista.');
    svar := zeus_projekt_leverans_lage(t1);
    if (svar ->> 'kravbindning_id')::bigint <> kb or svar ->> 'push' <> 'klar' or (svar ->> 'push_samma')::boolean is not true
       or (svar ->> 'kvitterad')::boolean is not true or (svar ->> 'levererad')::boolean is not true
       or (svar ->> 'klar')::boolean is not false or svar ->> 'url' is distinct from (select url from zeus_projektbyggen where project_id = pa)
       or svar ->> 'klar_sammanfattning' is null then
      m[16] := coalesce(m[16], 'avstämningsläget är fel: ' || svar::text);
    end if;
    -- (c) Slutligt klart gav inget säkert svar: parkerat, väntande med väntetid, aldrig completed.
    svar := zeus_projekt_leverans_parkera(t1, w, 'zeus_projekt_klar gav inget säkert svar');
    if (select status from agent_tasks where id = t1) <> 'pending' or (select claimed_by from agent_tasks where id = t1) is not null
       or (select nasta_forsok_at from agent_tasks where id = t1) <= now() or (svar ->> 'parkeringar')::int <> 1 then
      m[16] := coalesce(m[16], 'parkeringen lämnade uppdraget aktivt eller utan väntetid');
    end if;
    -- Den gamla skrivaren nekas: klart, verifierad, klart-begäran och en ny parkering.
    begin
      perform zeus_projekt_klar(t1, w, 'Bokningssidan är byggd med formulär och prislista.', kb);
      m[16] := coalesce(m[16], 'den gamla skrivaren markerade klart efter parkeringen');
    exception when others then
      if sqlerrm <> 'zeus_spärr: klart kräver aktuell claim på ett pågående projektuppdrag' then m[16] := coalesce(m[16], sqlerrm); end if;
    end;
    begin
      perform zeus_projekt_leverans_verifierad(t1, w, kb, sha, 'https://bokning.exempel.se');
      m[16] := coalesce(m[16], 'den gamla skrivaren kvitterade en verifierad leverans efter parkeringen');
    exception when others then
      if sqlerrm <> 'zeus_spärr: den verifierade leveransen kräver aktuell claim på ett pågående projektuppdrag' then
        m[16] := coalesce(m[16], sqlerrm);
      end if;
    end;
    begin
      perform zeus_projekt_leverans_parkera(t1, w, 'igen');
      m[16] := coalesce(m[16], 'den gamla skrivaren parkerade igen');
    exception when others then
      if sqlerrm <> 'zeus_spärr: parkeringen kräver aktuell claim på ett pågående projektuppdrag' then m[16] := coalesce(m[16], sqlerrm); end if;
    end;
    -- Omstart: ny claim; avstämningen slutför klart med den sparade begäran, utan ny push.
    update agent_tasks set status = 'running', claimed_by = w, claimed_at = now() where id = t1;
    -- R6: pausat projekt eller nödstopp efter pushen: varken klart eller verifierad, trots claim.
    update board_projects set status = 'pausad' where id = pa;
    if zeus_projekt_leverans_lage(t1) ->> 'hinder' is distinct from 'mandat' then
      m[16] := coalesce(m[16], 'avstämningsläget visar inte att projektet är pausat');
    end if;
    begin
      perform zeus_projekt_klar(t1, w, 'Bokningssidan är byggd med formulär och prislista.', kb);
      m[16] := coalesce(m[16], 'ett pausat projekt markerades klart');
    exception when others then
      if sqlerrm <> 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt' then m[16] := coalesce(m[16], sqlerrm); end if;
    end;
    begin
      perform zeus_projekt_leverans_verifierad(t1, w, kb, sha, 'https://bokning.exempel.se');
      m[16] := coalesce(m[16], 'ett pausat projekt fick en verifierad leverans');
    exception when others then
      if sqlerrm <> 'zeus_spärr: projektet saknar publicera i mandatet eller är inte aktivt' then m[16] := coalesce(m[16], sqlerrm); end if;
    end;
    update board_projects set status = 'aktiv' where id = pa;
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    begin
      perform zeus_projekt_klar(t1, w, 'Bokningssidan är byggd med formulär och prislista.', kb);
      m[16] := coalesce(m[16], 'klart godtogs med nödstoppet på');
    exception when others then
      if sqlerrm <> 'zeus_spärr: nödstoppet är på' then m[16] := coalesce(m[16], sqlerrm); end if;
    end;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    -- Uttryckligen återöppnat: avstämningen slutför utan dubbel effekt.
    svar := zeus_projekt_leverans_lage(t1);
    if svar ->> 'hinder' is not null then m[16] := coalesce(m[16], 'hinder kvar efter återöppning: ' || svar::text); end if;
    perform zeus_projekt_klar(t1, w, svar ->> 'klar_sammanfattning', (svar ->> 'kravbindning_id')::bigint);
    if (zeus_projekt_leverans_lage(t1) ->> 'klar')::boolean is not true
       or (select count(*) from zeus_sidoeffekter where task_id = t1) <> 1 then
      m[16] := coalesce(m[16], 'avstämningen slutförde inte klart, eller en andra sidoeffekt skrevs');
    end if;
    if (select status from zeus_projektbyggen where project_id = pa) <> 'klar' then
      m[9] := coalesce(m[9], 'bygget markerades inte klart');
    end if;
    -- Högst fem parkeringar; den sjätte nekas och uppdraget går till felkön.
    update zeus_projekt_leveransavstamning set parkeringar = 5 where task_id = t1;
    begin
      perform zeus_projekt_leverans_parkera(t1, w, 'sjätte');
      m[16] := coalesce(m[16], 'en sjätte parkering godtogs');
    exception when others then
      if sqlerrm <> 'zeus_spärr: avstämningen har parkerats fem gånger; uppdraget går till felkön' then
        m[16] := coalesce(m[16], sqlerrm);
      end if;
    end;
    if (select status from agent_tasks where id = t1) <> 'running' then
      m[16] := coalesce(m[16], 'en nekad parkering ändrade uppdraget');
    end if;

    -- 10. De gamla versionsfria signaturerna finns inte kvar.
    if to_regprocedure('zeus_projekt_klar(uuid,text)') is not null
       or to_regprocedure('zeus_projekt_kvitto(uuid,text,text[])') is not null
       or to_regprocedure('zeus_projekt_klar(uuid,uuid,text,bigint)') is null
       or to_regprocedure('zeus_projekt_kvitto(uuid,text,text[],bigint)') is null then
      m[10] := 'en versionsfri slutväg finns kvar eller den nya saknas';
    end if;

    -- 11. R2: ett klart projekt med väntande tillägg får bygg; leveransen står kvar; vantar_pa skiljer väntan.
    update agent_tasks set status = 'completed' where id = t1;
    if zeus_projekt_tillagg_vantar(pa) <> 2 then m[11] := 'väntande tillägg räknas fel: ' || zeus_projekt_tillagg_vantar(pa); end if;
    if zeus_projekt_tillagg_vantar_pa(pa) ->> 'kod' <> 'schema' then
      m[11] := coalesce(m[11], 'vantar_pa borde vara schema: ' || (zeus_projekt_tillagg_vantar_pa(pa))::text);
    end if;
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    if zeus_projekt_tillagg_vantar_pa(pa) ->> 'kod' <> 'nodstopp' then m[11] := coalesce(m[11], 'nödstoppet syns inte'); end if;
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '0' where nyckel = 'projekt.uppdrag_per_dygn';
    if zeus_projekt_tillagg_vantar_pa(pa) ->> 'kod' <> 'kvot' then m[11] := coalesce(m[11], 'kvoten syns inte'); end if;
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    perform zeus_projekt_dispatch();
    select id into t2 from agent_tasks where projekt_id = pa and status = 'pending';
    if t2 is null or (select projekt_typ from agent_tasks where id = t2) <> 'bygg' then
      m[11] := coalesce(m[11], 'dispatch valde inte bygg för klart projekt med väntande tillägg');
    elsif (select kravversion from agent_tasks where id = t2) <> 3 then
      m[11] := coalesce(m[11], 'det nya uppdraget fick fel kravversion');
    elsif (zeus_projekt_tillagg_senaste(ta3)).status <> 'inplanerad' then
      m[11] := coalesce(m[11], 'väntande tillägg blev inte inplanerade');
    elsif (select status from zeus_projektbyggen where project_id = pa) <> 'klar'
          or (select levererad_kravbindning from zeus_projektbyggen where project_id = pa) is distinct from kb then
      m[11] := coalesce(m[11], 'den levererade versionen ändrades när nästa omgång skapades');
    elsif zeus_projekt_tillagg_vantar_pa(pa) ->> 'kod' <> 'aktivt_uppdrag' then
      m[11] := coalesce(m[11], 'vantar_pa visar inte det aktiva uppdraget');
    elsif (select count(*) from agent_tasks where projekt_id = pa and status = 'pending') <> 1 then
      m[11] := coalesce(m[11], 'mer än en byggare skapades');
    end if;
    -- C2 #148 R1: nästa omgång pushar v3 men efterkontrollen lyckas inte. Föregående leverans (v2) står
    -- kvar, tillägg 3 blir inte verifierat och klart nekas.
    if m[11] is null then
      update agent_tasks set status = 'running', claimed_by = w where id = t2;
      perform zeus_gr_test_anrop(t2, 'koda-liten', 1);
      perform zeus_gr_test_anrop(t2, 'granska', 2);
      g1 := (zeus_granskning_spara(t2, repeat('ef', 20), 'godkann', krit, '[]', '[]', 'Bra', 3,
                                   (select kravhash from agent_tasks where id = t2), array[ta3]) ->> 'granskning_id')::uuid;
      kb2 := (zeus_projekt_frys_kravbindning(t2, w, repeat('ef', 20), g1) ->> 'kravbindning_id')::bigint;
      perform zeus_projekt_kvitto(t2, repeat('ef', 20), array[]::text[], kb2);
      if (select levererad_kravbindning from zeus_projektbyggen where project_id = pa) is distinct from kb
         or (zeus_projekt_tillagg_senaste(ta3)).status = 'verifierad' then
        m[11] := 'en push utan efterkontroll ersatte den levererade versionen';
      end if;
      begin
        perform zeus_projekt_klar(t2, w, 'Bokningssidan har nu öppettider i sidfoten.', kb2);
        m[11] := coalesce(m[11], 'klart godtogs utan verifierad leverans');
      exception when others then
        if sqlerrm <> 'zeus_spärr: uppdragets kravversion är inte levererad' then m[11] := coalesce(m[11], sqlerrm); end if;
      end;
    end if;

    -- 12. Sammanslagning vid 30 krav (5.4), med R6: inaktuell bas är ett svar, inte ett undantag.
    v_lista := (select jsonb_agg('Beställt krav nummer ' || lpad(x::text, 2, '0') || ' i testprojektet') from generate_series(1, 29) x);
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_satt_produktkrav(pr, v_lista, null, null, 'agaren');
    tr := (zeus_projekt_lagg_till(pr, 'Tillägg A som slås ihop med krav ett', gen_random_uuid(), 1) ->> 'tillagg_id')::bigint;
    begin
      perform zeus_projekt_lagg_till(pr, 'Tillägg nummer trettioett som inte får plats', gen_random_uuid(), 2);
      m[12] := 'tillägg 31 godtogs';
    exception when others then
      get stacked diagnostics v_det = pg_exception_detail;
      if sqlerrm <> 'zeus_spärr: projektet har 30 beställda krav' or v_det is distinct from '{"sammanslagning_mojlig": true}' then
        m[12] := 'tillägg 31 nekades med fel orsak: ' || sqlerrm || ' ' || coalesce(v_det, '');
      end if;
    end;
    svar := zeus_projekt_sammanslagning_begar(pr, 'Väntande tillägg efter sammanslagningen', rq, 2);
    fid := (svar ->> 'forslag_id')::bigint; tf := (svar ->> 'task_id')::uuid;
    if (zeus_projekt_sammanslagning_begar(pr, 'Väntande tillägg efter sammanslagningen', rq, 2) ->> 'ny')::boolean is not false then
      m[12] := coalesce(m[12], 'samma request_id gav ett nytt förslag');
    end if;
    if (select projekt_id from agent_tasks where id = tf) is not null then
      m[12] := coalesce(m[12], 'sammanslagningsuppdraget räknas som projektuppdrag');
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running', claimed_by = w where id = tf;
    for n in 1..5 loop
      begin
        case n
          when 1 then perform zeus_projekt_sammanslagning_spara(tf, w, fid, '[{"kallor": [0, 1], "ny_text": "Ett och två ihop"}, {"kallor": [1, 2], "ny_text": "Två och tre ihop i testet"}]');
          when 2 then perform zeus_projekt_sammanslagning_spara(tf, w, fid, '[{"kallor": [0], "ny_text": "Bara ett krav i gruppen"}]');
          when 3 then perform zeus_projekt_sammanslagning_spara(tf, w, fid, '[{"kallor": [0, 30], "ny_text": "Index utanför listan här"}]');
          when 4 then perform zeus_projekt_sammanslagning_spara(tf, w, fid, '[{"kallor": [0, 1], "ny_text": "Beställt krav nummer 03 i testprojektet"}]');
          else perform zeus_projekt_sammanslagning_spara(tf, w2, fid, '[{"kallor": [0, 29], "ny_text": "Sammanslaget krav ett och tillägg A"}]');
        end case;
        m[12] := coalesce(m[12], 'ogiltigt förslag ' || n || ' sparades');
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then m[12] := coalesce(m[12], 'fall ' || n || ': ' || sqlerrm); end if;
      end;
    end loop;
    if (select status from zeus_projekt_krav_forslag where id = fid) <> 'begard' then
      m[12] := coalesce(m[12], 'ett ogiltigt förslag ändrade status');
    end if;
    perform zeus_projekt_sammanslagning_spara(tf, w, fid, '[{"kallor": [0, 29], "ny_text": "Sammanslaget krav ett och tillägg A"}]');
    -- Ägaren ändrar kraven innan godkännandet: förslaget blir inaktuellt och statusen ligger kvar.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_satt_produktkrav(pr, (select bestallda from zeus_projekt_produktkrav where project_id = pr and version = 2),
                                          '["Ägaren har läst kraven"]', null, 'agaren');
    svar := zeus_projekt_sammanslagning_godkann(fid);
    perform set_config('request.jwt.claims', '', true);
    if svar ->> 'status' <> 'inaktuell' or (svar ->> 'senaste_version')::int <> 3 then
      m[12] := coalesce(m[12], 'inaktuellt godkännande gav fel svar: ' || svar::text);
    elsif (select status from zeus_projekt_krav_forslag where id = fid) <> 'inaktuell'
          or (select max(version) from zeus_projekt_produktkrav where project_id = pr) <> 3
          or exists (select 1 from zeus_projekt_tillagg where project_id = pr and request_id = rq)
          or exists (select 1 from zeus_projekt_krav_tillampning where project_id = pr) then
      m[12] := coalesce(m[12], 'ett inaktuellt godkännande skapade något eller sparade inte statusen');
    end if;

    -- 13. R7: v[A..] -> godkänd sammanslagning -> v+1 (tillägget); bärarna följer grupperingen.
    perform set_config('request.jwt.claims', owner_claims, true);
    fid2 := (zeus_projekt_sammanslagning_begar(pr, 'Väntande tillägg efter sammanslagningen', rq2, 3) ->> 'forslag_id')::bigint;
    perform set_config('request.jwt.claims', '', true);
    tf := (select task_id from zeus_projekt_krav_forslag where id = fid2);
    update agent_tasks set status = 'running', claimed_by = w where id = tf;
    perform zeus_projekt_sammanslagning_spara(tf, w, fid2, '[{"kallor": [0, 29], "ny_text": "Sammanslaget krav ett och tillägg A"}]');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_projekt_sammanslagning_godkann(fid2);
    v_status := zeus_projekt_sammanslagning_godkann(fid2) ->> 'ny';
    perform set_config('request.jwt.claims', '', true);
    if svar ->> 'status' <> 'godkand' or (svar ->> 'ny_version')::int <> 4 or (svar ->> 'tillagg_version')::int <> 5 then
      m[13] := 'godkännandet gav fel svar: ' || svar::text;
    elsif jsonb_array_length((select bestallda from zeus_projekt_produktkrav where project_id = pr and version = 4)) <> 29
          or jsonb_array_length((select bestallda from zeus_projekt_produktkrav where project_id = pr and version = 5)) <> 30 then
      m[13] := 'versionerna har fel antal krav';
    elsif (select bar_text from zeus_projekt_krav_innehall where project_id = pr and version = 4 and tillagg_id = tr)
            is distinct from 'sammanslaget krav ett och tillägg a'
          or (select bar_text from zeus_projekt_krav_innehall where project_id = pr and version = 5 and tillagg_id = tr)
            is distinct from 'sammanslaget krav ett och tillägg a' then
      m[13] := 'tillägg A följer inte med genom sammanslagningen';
    elsif exists (select 1 from zeus_projekt_tillagg_handelser where tillagg_id = tr and status = 'ersatt') then
      m[13] := 'ett sammanslaget tillägg blev ersatt';
    elsif (select count(*) from zeus_projekt_krav_innehall where project_id = pr and version = 4)
          <> (select count(*) from zeus_projekt_krav_innehall where project_id = pr and version = 3) then
      m[13] := 'triggern fyllde versionen från sammanslagningen';
    elsif v_status is distinct from 'false' then
      m[13] := 'ett upprepat godkännande skapade en ny version';
    end if;
    -- En efterföljande ägarsparning utan den sammanslagna texten ersätter tillägg A enligt textregeln.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_satt_produktkrav(pr, (select jsonb_agg(e) from jsonb_array_elements(
              (select bestallda from zeus_projekt_produktkrav where project_id = pr and version = 5)) e
              where e #>> '{}' <> 'Sammanslaget krav ett och tillägg A'), null, null, 'agaren');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_projekt_tillagg_senaste(tr)).status is distinct from 'ersatt' or (zeus_projekt_tillagg_senaste(tr)).kravversion <> 6 then
      m[13] := coalesce(m[13], 'tillägg A blev inte ersatt när ägaren tog bort det sammanslagna kravet');
    end if;
    -- Avvisning skapar ingen version.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_satt_produktkrav(pr, (select bestallda from zeus_projekt_produktkrav where project_id = pr and version = 5),
                                          null, null, 'agaren');
    fid3 := (zeus_projekt_sammanslagning_begar(pr, 'Ett annat väntande tillägg i projektet', rq3, 7) ->> 'forslag_id')::bigint;
    perform set_config('request.jwt.claims', '', true);
    tf := (select task_id from zeus_projekt_krav_forslag where id = fid3);
    update agent_tasks set status = 'running', claimed_by = w where id = tf;
    perform zeus_projekt_sammanslagning_spara(tf, w, fid3, '[{"kallor": [1, 2], "ny_text": "Krav två och tre sammanslagna här"}]');
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_projekt_sammanslagning_avvisa(fid3);
    perform set_config('request.jwt.claims', '', true);
    if (select status from zeus_projekt_krav_forslag where id = fid3) <> 'avvisad'
       or (select max(version) from zeus_projekt_produktkrav where project_id = pr) <> 7 then
      m[13] := coalesce(m[13], 'avvisningen skapade en version eller sparades inte');
    end if;

    -- 14. Ägarens vyer och rättigheter.
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    if (select count(*) from zeus_projekt_tillagg_status where project_id = pa) <> 3
       or (select status from zeus_projekt_tillagg_status where tillagg_id = ta1) <> 'verifierad' then
      m[14] := 'ägaren ser inte tilläggens status';
    elsif (select tillagg_vantar from zeus_projekt_forlopp where project_id = pa) <> 2
          or (select levererad_kravversion from zeus_projekt_forlopp where project_id = pa) <> 2
          or (select kravversion from zeus_projekt_forlopp where project_id = pa) <> 3 then
      m[14] := 'förloppet visar fel version eller antal väntande';
    end if;
    reset role;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    if exists (select 1 from zeus_projekt_tillagg_status) or exists (select 1 from zeus_projekt_tillagg) then
      m[14] := coalesce(m[14], 'en annan användare ser tilläggen');
    end if;
    reset role;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_projekt_lagg_till(uuid, text, uuid, integer)', 'execute')
       or has_function_privilege('service_role', 'zeus_projekt_lagg_till(uuid, text, uuid, integer)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_kvitto(uuid, text, text[], bigint)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_frys_kravbindning(uuid, uuid, text, uuid)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_kravkontroll(uuid, uuid, integer)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_leverans_verifierad(uuid, uuid, bigint, text, text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_leverans_parkera(uuid, uuid, text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_leverans_lage(uuid)', 'execute')
       or has_table_privilege('authenticated', 'zeus_projekt_leveransavstamning', 'select')
       or has_function_privilege('authenticated', 'zeus_projekt_sammanslagning_spara(uuid, uuid, bigint, jsonb, text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_projekt_tillagg_skriv(uuid, text, uuid, integer)', 'execute')
       or has_table_privilege('authenticated', 'zeus_projekt_tillagg', 'insert')
       or has_table_privilege('anon', 'zeus_projekt_tillagg_status', 'select') then
      m[14] := coalesce(m[14], 'rättigheterna är för vida');
    end if;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for n in 1..16 loop m[n] := coalesce(m[n], sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  select md5(coalesce((select string_agg(x.id::text||x.status,'|' order by x.id) from board_projects x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_projekt_produktkrav x),'')
          || coalesce((select string_agg(x.id::text||x.status,'|' order by x.id) from agent_tasks x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into efter_hash;
  if efter_hash is distinct from fore_hash then
    m[15] := coalesce(m[15], 'befintlig data ändrades trots rollback');
  end if;
  for n in 1..16 loop
    test := (array['tillägg ger ny version och egen proveniens (R4)', 'idempotens, konflikt och dubblett',
                   'bara ägaren och bara via funktionerna', 'R1: ersatt tillägg är aldrig väntande',
                   'gamla versioner och andra projekt orörda', 'ombindning före frysning, nekad gammal fence',
                   'R5: granskningen binds till versionen den läste', 'frysning och ingen ombindning efter frysning',
                   'PC-slutgrindar med tupel; verifierad kräver proveniens', 'inga versionsfria slutvägar',
                   'R2: klart projekt med väntande tillägg får bygg', 'sammanslagning vid 30 krav och R6',
                   'R7: bärare genom sammanslagning; avvisning', 'ägarens vyer och rättigheter',
                   'befintlig data opåverkad', 'R4: osäkert slutkvitto parkeras; omstart stämmer av'])[n];
    ok := m[n] is null; detalj := coalesce(m[n], 'ok'); return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_tillagg() from public, anon, authenticated, service_role;

-- ================================================================ äldre självtest och versionsgrinden

-- 143 tar bort de versionsfria PC-slutvägarna och binder granskning och byggunderlag till uppdragets
-- version. Tre äldre självtest anropade de gamla vägarna; här är de med samma fall, via de nya grindarna.

-- 145:s version av projektbyggets självtest (senaste), med de nya slutgrindarna.
CREATE OR REPLACE FUNCTION public.zeus_selftest_projektbygge()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer tappar bokningar.', 'malgrupp', 'Svenska frisörsalonger',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  tid uuid;
  t2 uuid;
  ws_budget numeric;
  v_slug text;
  w uuid;
  g uuid;
  kb bigint;
  krit jsonb := '[{"kriterium": "Sidan laddar", "uppfyllt": true, "belagg": "röktest"}]';
begin
  msg := null;
  begin
    ws_budget := (select monthly_budget_sek from zeus_workspaces where slug = 'projekt');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokningsapp för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 60, 0, 0, array['publicera', 'organiskt'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);

    -- Mandatet gav mapp, adress, arbetsytans budget och ett första bygguppdrag.
    v_slug := (select slug from board_projects where id = pid);
    if v_slug is distinct from 'bokningsapp-for-frisorer' then
      msg := 'projektet fick inte väntad mapp: ' || coalesce(v_slug, 'null');
    elsif (select monthly_budget_sek from zeus_workspaces where slug = 'projekt') <> ws_budget + 60 then
      msg := 'arbetsytan projekt fick inte byggbudgeten';
    end if;
    select id into tid from agent_tasks where projekt_id = pid;
    if msg is null and (tid is null or (select projekt_typ || '/' || budget_sek::text || '/' || source from agent_tasks where id = tid) <> 'bygg/25.00/projekt'
                        or (select w.slug from agent_tasks t join zeus_workspaces w on w.id = t.workspace_id where t.id = tid) <> 'projekt') then
      msg := 'första bygguppdraget saknas eller har fel budget, typ eller arbetsyta';
    end if;

    -- Bara ett öppet uppdrag per projekt, och bara databasen skapar dem.
    if msg is null and zeus_projekt_uppdrag(pid, 'bygg') is not null then
      msg := 'ett andra uppdrag skapades medan det första var öppet';
    end if;
    if msg is null then
      begin
        insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
        values ('[TEXTLÄGE] [PROJEKT] x', (select id from zeus_workspaces where slug = 'projekt'), pid, 'bygg');
        msg := 'ett projektuppdrag kunde skapas utan databasens funktion';
      exception when others then null;
      end;
    end if;

    -- Workerns steg: läge, kvitto bara inom mappen, klar kräver levererad tupel (143).
    insert into agent_workers (name) values ('selftest-082-143') returning id into w;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update agent_tasks set status = 'running', claimed_by = w where id = tid;
    if msg is null and (zeus_projekt_lage(tid) ->> 'slug') <> v_slug then
      msg := 'läget visar inte projektets mapp';
    end if;
    if msg is null then
      begin
        perform zeus_projekt_klar(tid, w, 'En färdig bokningssida med pris och kontakt.', null);
        msg := 'bygget kunde markeras klart utan commit';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_gr_test_anrop(tid, 'koda-liten', 1);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      g := (zeus_granskning_spara(tid, repeat('abc1234', 5) || 'abcde', 'godkann', krit, '[]', '[]', 'Bra.',
                                  (select kravversion from agent_tasks where id = tid),
                                  (select kravhash from agent_tasks where id = tid), '{}') ->> 'granskning_id')::uuid;
      kb := (zeus_projekt_frys_kravbindning(tid, w, repeat('abc1234', 5) || 'abcde', g) ->> 'kravbindning_id')::bigint;
      begin
        perform zeus_projekt_kvitto(tid, 'abc1234', array['annat-projekt/index.html'], kb);
        msg := 'ett kvitto med filer utanför mappen godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_projekt_kvitto(tid, 'abc1234', array[v_slug || '/index.html'], kb);
      perform zeus_projekt_publicerad(pid, 'prj_1', 'https://' || v_slug || '.exempel.se');
      perform zeus_projekt_leverans_verifierad(tid, w, kb, 'abc1234', 'https://' || v_slug || '.exempel.se');
      perform zeus_projekt_klar(tid, w, 'En färdig bokningssida med pris och kontakt.', kb);
      if (select status || ' ' || url from zeus_projektbyggen where project_id = pid) <> 'klar https://' || v_slug || '.exempel.se' then
        msg := 'kvitto, publicering eller klar sparades inte';
      end if;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed' where id = tid;

    -- Efter klar: ett marknadsuppdrag (organiskt), inget nytt bygguppdrag.
    if msg is null then
      t2 := zeus_projekt_uppdrag(pid, 'marknad');
      if t2 is null or zeus_projekt_uppdrag(pid, 'bygg') is not null then
        msg := 'efter klar skapades inte ett marknadsuppdrag, eller ett bygguppdrag skapades';
      end if;
      update agent_tasks set status = 'completed' where id = t2;
      if msg is null and zeus_projekt_uppdrag(pid, 'marknad') is not null then
        msg := 'ett andra marknadsuppdrag skapades samma vecka';
      end if;
    end if;

    -- Budgeten: när projektets budget är förbrukad skapas inga fler uppdrag.
    if msg is null then
      perform set_config('zeus.projekt_fn', '1', true);
      -- 143: granskningens två testanrop i växeln räknas också; summan blir exakt 60 som förut.
      update agent_tasks set cost_sek = 60 - (select coalesce(sum(kostnad_sek), 0) from zeus_vaxel_log where task_id = tid)
       where id = t2;
      perform set_config('zeus.projekt_fn', '', true);
      update zeus_projektbyggen set status = 'bygger' where project_id = pid;
      perform zeus_projekt_dispatch();
      if exists (select 1 from agent_tasks where projekt_id = pid and status = 'pending') then
        msg := 'ett uppdrag skapades trots att byggbudgeten var förbrukad';
      end if;
    end if;

    -- Uppföljning: vyn, rapporten med förslag att stoppa, och ägarens paus.
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null and (select forbrukat_bygge_sek from zeus_projekt_drift where project_id = pid) is distinct from 60 then
      msg := 'vyn visar inte förbrukningen';
    end if;
    if msg is null and position('Förslag: stoppa' in (select content from agent_reports where path = zeus_projektrapport_skriv(current_date))) = 0 then
      msg := 'rapporten föreslår inte stopp när budgeten är slut utan intäkter';
    end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    if msg is null then
      perform zeus_projekt_pausa(pid, true);
      if (select status from board_projects where id = pid) <> 'pausad' or zeus_projekt_mandat_tillater(pid, 'publicera') then
        msg := 'pausen stoppade inte projektet';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projektbygge: mandat ger mapp, budget och uppdrag; ett i taget; kvitto i mappen; klar; marknad; budgettak; rapport; paus';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'Zeus tak räknar inte arbetsytan projekt, och arbetsytan finns';
  ok := exists (select 1 from zeus_workspaces where slug = 'projekt' and status = 'aktiv')
    and position('projekt' in pg_get_functiondef('public.board_budget_status()'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else 'arbetsytan eller undantaget saknas' end; return next;

  test := 'rättigheter: bara exekveraren rör projektsteg, bara ägaren pausar, ingen skriver bygget direkt';
  ok := not has_function_privilege('authenticated', 'zeus_projekt_kvitto(uuid,text,text[],bigint)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_publicerad(uuid,text,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_uppdrag(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_projekt_pausa(uuid,boolean)', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_lage(uuid)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_projektbyggen', 'insert')
    and not has_table_privilege('anon', 'zeus_projekt_drift', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

create or replace function zeus_selftest_granskning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  krit jsonb := '[{"kriterium": "summa(a, b) returnerar a + b", "uppfyllt": true, "belagg": "app.py rad 3 och testet"}]';
  krit_nej jsonb := '[{"kriterium": "summa(a, b) returnerar a + b", "uppfyllt": false, "belagg": "returnerar a - b"}]';
  gron jsonb := '{"ok": true, "kommando": "unittest", "antal": 3, "misslyckade": 0}';
  rod jsonb := '{"ok": false, "kommando": "unittest", "antal": 3, "misslyckade": 1, "fel_tester": ["test_app.T.test_summa"], "utdrag": ["AssertionError: -1 != 5"]}';
  kort jsonb := jsonb_build_object(
    'problem', 'Frisörer missar bokningar.', 'malgrupp', 'Svenska frisörer',
    'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Frågor i forum', 'kalla', 'forum', 'url', 'https://example.com/a')),
    'konkurrenter', 'Två verktyg', 'intaktsmodell', 'Engångsköp', 'kostnad', 'Låg', 'risker', 'Få köpare',
    'stoppvillkor', 'Ingen försäljning efter 300 kr');
  msg text;
  svar jsonb;
  tid uuid;
  r1 uuid;
  r2 uuid;
  bid uuid;
  ide uuid;
  rad uuid;
  v_sha text;
  pid uuid;
  i int;
begin
  -- 1. Gröna tester och en godkänd granskning av en annan leverantör: levererad.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    bid := zeus_uppdrag_bestallning(tid);
    perform zeus_gr_test_anrop(tid, 'granska', 2);
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Rätt och testat.');
    if (svar ->> 'godkand')::boolean is not true or (svar ->> 'oberoende')::boolean is not true then
      msg := 'en oberoende godkänd granskning blev ' || svar::text;
    end if;
    if msg is null then
      svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
      if (svar ->> 'levererad')::boolean is not true or (select status from zeus_bestallningar where id = bid) <> 'levererad' then
        msg := 'gröna tester och godkänd granskning gav ' || svar::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bygge: gröna tester och en oberoende godkänd granskning ger levererad';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Granskaren begär ändringar → rättning 1; röda tester → rättning 2; röda igen → eskalering.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    bid := zeus_uppdrag_bestallning(tid);
    perform zeus_gr_test_anrop(tid, 'granska', 2);
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit_nej,
                                  '["app.py: summa returnerar a - b; ska vara a + b"]', '[]', 'Fel tecken.');
    svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
    r1 := (svar ->> 'rattning_task_id')::uuid;
    if r1 is null or (svar ->> 'levererad')::boolean then
      msg := 'en begäran om ändringar gav ingen rättning: ' || svar::text;
    elsif (select ratt_av from agent_tasks where id = r1) <> tid
          or (select goal from agent_tasks where id = r1) not like '%summa returnerar a - b%'
          or (select goal from agent_tasks where id = r1) not like '[BYGGE] Rätta bygget på grenen zeus/b-' || left(tid::text, 8) || '%' then
      msg := 'rättningen saknar ursprung eller fynd';
    elsif zeus_bygg_rattning_lage(r1) ->> 'fran_gren' <> 'zeus/b-' || left(tid::text, 8) then
      msg := 'rättningens läge pekar fel';
    elsif (select status from zeus_bestallningar where id = bid) <> 'bygge' then
      msg := 'beställningen lämnade bygget under rättningen';
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = tid;
      update agent_tasks set status = 'running' where id = r1;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_leverans_kvittera(r1, 'zeus/b-' || left(r1::text, 8), repeat('b', 40), array['app.py'], rod);
      r2 := (svar ->> 'rattning_task_id')::uuid;
      if r2 is null or (select goal from agent_tasks where id = r2) not like '%test_app.T.test_summa%' then
        msg := 'röda tester gav ingen andra rättning med testnamnen';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = r1;
      update agent_tasks set status = 'running' where id = r2;
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_leverans_kvittera(r2, 'zeus/b-' || left(r2::text, 8), repeat('c', 40), array['app.py'], rod);
      if svar ->> 'rattning_task_id' is not null
         or not exists (select 1 from zeus_eskaleringar_oppna where bestallning_id = bid and kod = 'tester_roda') then
        msg := 'den tredje gången blev inte en eskalering: ' || svar::text;
      elsif (select count(*) from agent_tasks where ratt_av is not null
             and bygg_godkannande_id = (select bygg_godkannande_id from agent_tasks where id = tid)) <> 2 then
        msg := 'fler än två rättningar';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bygge: ändringar och röda tester ger högst två rättningar på samma gren, sedan eskalering';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Samma leverantör, avslag och utebliven granskning: eskalering utan rättning.
  msg := null;
  begin
    for i in 1..3 loop
      exit when msg is not null;
      tid := zeus_gr_test_bygge(20);
      bid := zeus_uppdrag_bestallning(tid);
      perform set_config('request.jwt.claims', agent_claims, true);
      if i = 1 then
        perform zeus_gr_test_anrop(tid, 'granska', 1);
        svar := zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Ser bra ut.');
        if (svar ->> 'godkand')::boolean or (svar ->> 'oberoende')::boolean then
          msg := 'samma leverantör räknades som oberoende';
        end if;
      elsif i = 2 then
        perform zeus_gr_test_anrop(tid, 'granska', 2);
        perform zeus_granskning_spara(tid, repeat('a', 40), 'avsla', krit_nej,
                                      '["Angreppssättet löser fel problem."]', '[]', 'Fel angreppssätt.');
      end if;
      if msg is null then
        svar := zeus_leverans_kvittera(tid, 'zeus/b-' || left(tid::text, 8), repeat('a', 40), array['app.py'], gron);
        if (svar ->> 'levererad')::boolean or svar ->> 'rattning_task_id' is not null
           or not exists (select 1 from zeus_eskaleringar_oppna where bestallning_id = bid and kod = 'granskning_underkand') then
          msg := 'fall ' || i || ' gav ' || svar::text;
        end if;
      end if;
      if msg is null and i = 1 then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_eskalering_svara((svar ->> 'eskalering_id')::uuid, 'fortsatt');
        if (select status from zeus_bestallningar where id = bid) <> 'godkand' then
          msg := 'ägarens fortsätt efter en underkänd granskning gav inte godkand';
        end if;
      end if;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bygge: samma leverantör, avslag eller ingen granskning eskalerar utan rättning; ägaren kan fortsätta';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Spärrar: ingen sparar en granskning eller rättning direkt, granskningen måste gå via växeln.
  msg := null;
  begin
    tid := zeus_gr_test_bygge(20);
    for i in 1..5 loop
      exit when msg is not null;
      begin
        perform set_config('request.jwt.claims', agent_claims, true);
        case i
          when 1 then perform zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Utan växeln.');
          when 2 then insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, sammanfattning,
                                                     granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand)
                      values (tid, 'bygge', repeat('a', 40), 'godkann', '[]', '[]', 'x', 'a', 'b', '{}', true, true);
          when 3 then insert into agent_tasks (goal, workspace_id, source, ratt_av)
                      values ('Smyger in en rättning.', (select workspace_id from agent_tasks where id = tid), 'manual', tid);
          when 4 then
            perform zeus_gr_test_anrop(tid, 'granska', 2);
            perform zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit_nej, '[]', '[]', 'Ändra utan fynd.');
          when 5 then
            perform set_config('request.jwt.claims', owner_claims, true);
            perform zeus_granskning_spara(tid, repeat('a', 40), 'godkann', krit, '[]', '[]', 'Ägaren själv.');
        end case;
        msg := 'fall ' || i || ' släpptes igenom';
      exception when others then
        if sqlerrm not like '%zeus_spärr%' and sqlerrm not like '%violates check constraint%' then
          msg := 'fall ' || i || ': ' || sqlerrm;
        end if;
      end;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar: granskning bara via växeln och funktionen, ändra kräver fynd, rättningar bara från databasen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Projekt: publiceringen kräver godkänd granskning, läget visar fynden, två underkända i rad pausar.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '5' where nyckel = 'projekt.uppdrag_per_dygn';
    update zeus_installningar set varde = 'true' where nyckel = 'granskning.projekt';
    update zeus_installningar set varde = '2' where nyckel = 'projekt.max_underkanda';
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Bokning för frisörer', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_godkann(ide, v_sha, 100, 0, 0, array['publicera'], null, 0);
    pid := (svar ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    select id into tid from agent_tasks where projekt_id = pid;
    update agent_tasks set status = 'running' where id = tid;
    perform zeus_gr_test_anrop(tid, 'skriva', 1);
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_projekt_publicera_lage(tid);
      msg := 'ett projekt fick publiceras utan granskning';
    exception when others then if sqlerrm not like '%zeus_spärr%' then msg := sqlerrm; end if;
    end;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_granskning_spara(tid, repeat('a', 40), 'andra', krit_nej, '["index.html saknar bokningsknapp."]', '[]', 'Knappen saknas.',
                                    (select kravversion from agent_tasks where id = tid),
                                    (select kravhash from agent_tasks where id = tid), '{}');
      if (svar ->> 'projekt_pausat')::boolean then msg := 'en underkänd granskning pausade redan'; end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed' where id = tid;
      tid := zeus_projekt_uppdrag(pid, 'bygg');
      update agent_tasks set status = 'running' where id = tid;
      perform set_config('request.jwt.claims', agent_claims, true);
      if zeus_projekt_lage(tid) #>> '{senaste_granskning,blockerande,0}' is distinct from 'index.html saknar bokningsknapp.' then
        msg := 'läget visar inte senaste granskningens fynd';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', '', true);
      perform zeus_gr_test_anrop(tid, 'skriva', 1);
      perform zeus_gr_test_anrop(tid, 'granska', 2);
      perform set_config('request.jwt.claims', agent_claims, true);
      svar := zeus_granskning_spara(tid, repeat('b', 40), 'andra', krit_nej, '["Knappen saknas fortfarande."]', '[]', 'Samma fel.',
                                    (select kravversion from agent_tasks where id = tid),
                                    (select kravhash from agent_tasks where id = tid), '{}');
      if (svar ->> 'projekt_pausat')::boolean is not true or (select status from board_projects where id = pid) <> 'pausad' then
        msg := 'två underkända i rad pausade inte projektet: ' || svar::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'projekt: publicering kräver godkänd granskning, fynden går till nästa uppdrag, två underkända pausar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: bara exekveraren sparar granskningar, ingen skriver granskningar eller rättningar direkt';
  ok := has_function_privilege('service_role', 'zeus_granskning_spara(uuid,text,text,jsonb,jsonb,jsonb,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_granskning_spara(uuid,text,text,jsonb,jsonb,jsonb,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_granskning_spara(uuid,text,text,jsonb,jsonb,jsonb,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_bygg_rattning(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_bygg_rattning(uuid,text)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_granskningar', 'insert')
    and not has_table_privilege('service_role', 'zeus_granskningar', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;
revoke execute on function zeus_selftest_granskning() from public, anon, authenticated;
grant execute on function zeus_selftest_granskning() to service_role;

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
  krit_fore jsonb; ref_fore text; l jsonb; aktiva int; fore_hash text; efter_hash text;
  m text[] := array_fill(null::text, array[9]);
begin
  -- 9. Fingeravtryck av befintlig data som testet rör; jämförs efter rollback (bara stabila kolumner).
  select md5(coalesce((select string_agg(x.id::text||x.status||coalesce(x.slug,''),'|' order by x.id) from board_projects x),'')
          || coalesce((select string_agg(x::text,'|' order by x.project_id) from zeus_projektmandat x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_projekt_produktkrav x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into fore_hash;
  begin
    -- 8. Driftisolering mot platstaket (028/044): portföljen görs först full, som i drift, och ett
    --    godkännande nekas; sedan höjs taket inom rollback så att testets två projekt får plats.
    --    Inga verkliga projekt pausas eller ändras.
    perform set_config('request.jwt.claims', '', true);
    select count(*) into aktiva from board_projects where status = 'aktiv';
    if aktiva = 0 then
      perform set_config('request.jwt.claims', owner_claims, true);
      svar := zeus_ide_skapa('Utfyllnad full portfölj 142', kort, null);
      ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
      perform set_config('request.jwt.claims', '', true);
      update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
      select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_ide_godkann_kriterier(ide, v_sha, 0.5, 0, 0, 0, array['publicera'], kriterier, null, null);
      perform set_config('request.jwt.claims', '', true);
      aktiva := 1;
    end if;
    update zeus_installningar set varde = to_jsonb(least(aktiva, 30))
     where nyckel in ('boardos.platser_fran_start', 'boardos.platser_max');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_skapa('Full portfölj 142', kort, null);
    ide := (svar ->> 'ide_id')::uuid; rad := (svar ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = rad;
    select x.sha into v_sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      perform zeus_ide_godkann_kriterier(ide, v_sha, 0.5, 0, 0, 0, array['publicera'], kriterier, null, null);
      m[8] := 'portföljen var inte full; regressionen prövade inget';
    exception when others then
      if sqlerrm not like 'Platstaket är nått%' then raise; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');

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
    -- 143: underlaget visar uppdragets version; uppdraget skapades före kraven och binds här om till dem.
    perform set_config('zeus.kravbindning_fn', '1', true);
    update agent_tasks set kravversion = 2,
           kravhash = (select sha256 from zeus_projekt_produktkrav where project_id = pa and version = 2) where id = ta;
    perform set_config('zeus.kravbindning_fn', '', true);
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
      for n in 1..9 loop m[n] := coalesce(m[n], sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  select md5(coalesce((select string_agg(x.id::text||x.status||coalesce(x.slug,''),'|' order by x.id) from board_projects x),'')
          || coalesce((select string_agg(x::text,'|' order by x.project_id) from zeus_projektmandat x),'')
          || coalesce((select string_agg(x::text,'|' order by x.id) from zeus_projekt_produktkrav x),'')
          || coalesce((select string_agg(x.nyckel||x.varde::text,'|' order by x.nyckel) from zeus_installningar x),''))
    into efter_hash;
  if efter_hash is distinct from fore_hash then
    m[9] := coalesce(m[9], 'befintlig data ändrades trots rollback');
  end if;
  for n in 1..9 loop
    test := (array['bara ägaren och bara via funktionen', 'versioner utan dubbletter, aldrig ändrade',
                   'ogiltiga krav nekas', 'projekten hålls isär', 'förslag skilda från beställda krav',
                   'låsta kriterier oförändrade, kartan får kraven', 'rättigheter',
                   'full portfölj ger inget falskt rött', 'befintlig data opåverkad'])[n];
    ok := m[n] is null; detalj := coalesce(m[n], 'ok'); return next;
  end loop;
end $$;
revoke all on function zeus_selftest_projekt_produktkrav() from public, anon, authenticated, service_role;
