-- 361: Händelser i koden (Tobias 2026-11-25: "ja händelseloggen", docs/zeus/AGARBESLUT.md).
--
-- En rad per händelse i GitHub: en PR öppnad, stängd, öppnad igen, mergad eller uppdaterad med nya commits, och en
-- push till en gren. Raderna skickas av .github/workflows/zeus-kodhandelser.yml (scripts/kodhandelser.py) med
-- servicenyckeln. Kommandobryggan v3 (fliken Händelser i koden) läser vyerna med ägarens session.
--
-- 1. zeus_kodhandelse: tabellen. RLS: bara ägaren (public.is_admin()) läser. Ingen roll skriver direkt.
-- 2. zeus_kodhandelse_prefixpart(text): parten ur grenens prefix (claude/, codex/, cursor/, kimi/), annars null.
-- 3. zeus_kodhandelse_larm(bigint): larmen för en rad, ur tabellen. Kanon 2026-11-25 (AGENTS.md): grenprefixet och
--    uppdragsraden i RESERVATIONER.json avgör vems PR:en eller grenen är, aldrig GitHub-kontot.
--    - annan_parts_pr: en känd part stänger eller öppnar igen en annan parts PR.
--    - annan_parts_gren: en känd part pushar till en annan parts gren. Undantag: reserven (uppdragsradens reserv) när
--      ingen push från grenens part, eller utan känd part, finns i loggen de 4 timmarna före (kanon 2026-11-23 punkt 3).
--    - massstangning: samma aktör (konto och app) stänger fler än en PR inom 10 sekunder.
--    En merge larmar inte (kanon 2026-11-23 punkt 7 är oförändrad). Okänd part (null) larmar inte för annan part.
-- 4. zeus_kodhandelse_registrera(jsonb): security definer, bara service_role. Idempotent på GitHub-händelsens id
--    (github_id: pr:<run_id> eller push:<run_id>). Sätter larmen för den nya raden och räknar om raderna 10 sekunder
--    före till 4 timmar efter, så att ordningen raderna kommer i inte spelar roll.
-- 5. zeus_kodhandelser och zeus_kodhandelse_dygn: security invoker. Dygnet räknas i svensk tid (Europe/Stockholm).
-- 6. zeus_selftest_kodhandelse_361(): självtest, rullas tillbaka.
--
-- Källkontroll: is_admin() och zeus_request_role() har de kända källorna (md5 av pg_get_functiondef i en PG16-kedja),
-- och objekten som 361 skapar finns inte eller är märkta som 361:s. Annars stoppar filen innan något ändras.
-- Inga befintliga objekt, rader, inställningar eller rättigheter ändras.

do $kalla361$
begin
  if to_regprocedure('public.is_admin()') is null or to_regprocedure('public.zeus_request_role()') is null then
    raise exception '361 kräver public.is_admin() och public.zeus_request_role()';
  end if;
  if md5(pg_get_functiondef('public.is_admin()'::regprocedure)) <> 'cea8d0393e08d02127bc9daa4f993029' then
    raise exception '361: okänd källa i public.is_admin()';
  end if;
  if md5(pg_get_functiondef('public.zeus_request_role()'::regprocedure)) <> '4d2dcb5228d8caa4dfe88777e03a882f' then
    raise exception '361: okänd källa i public.zeus_request_role()';
  end if;
  if to_regclass('public.zeus_kodhandelse') is not null
     and coalesce(obj_description(to_regclass('public.zeus_kodhandelse'), 'pg_class'), '') not like '361:%' then
    raise exception '361: zeus_kodhandelse finns redan och är inte 361:s';
  end if;
  if exists (select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
              where n.nspname = 'public' and c.relname in ('zeus_kodhandelser', 'zeus_kodhandelse_dygn')
                and coalesce(obj_description(c.oid, 'pg_class'), '') not like '361:%') then
    raise exception '361: en vy med 361:s namn finns redan och är inte 361:s';
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public'
                and p.proname in ('zeus_kodhandelse_prefixpart', 'zeus_kodhandelse_larm', 'zeus_kodhandelse_registrera',
                                  'zeus_selftest_kodhandelse_361')
                and coalesce(obj_description(p.oid, 'pg_proc'), '') not like '361:%') then
    raise exception '361: en funktion med 361:s namn finns redan och är inte 361:s';
  end if;
end $kalla361$;

-- ================================================================ 1. tabellen

create table if not exists public.zeus_kodhandelse (
  id bigint generated always as identity primary key,
  github_id text not null unique check (github_id ~ '^(pr|push):[0-9]{1,20}$'),
  tid timestamptz not null,
  mottagen_at timestamptz not null default now(),
  repo text not null check (repo ~ '^[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}$'),
  pr integer check (pr is null or pr > 0),
  handelse text not null check (handelse in ('oppnad', 'stangd', 'oppnad_igen', 'mergad', 'pushad', 'uppdaterad')),
  aktor text not null check (length(aktor) between 1 and 100),
  aktor_part text check (aktor_part in ('claude', 'codex', 'cursor', 'kimi')),
  via_app text check (via_app is null or via_app ~ '^[a-z0-9][a-z0-9-]{0,99}$'),
  gren text check (gren is null or length(gren) between 1 and 255),
  gren_part text check (gren_part in ('claude', 'codex', 'cursor', 'kimi')),
  gren_kalla text not null check (gren_kalla in ('uppdrag', 'prefix', 'ingen')),
  gren_reserv text check (gren_reserv in ('claude', 'codex', 'cursor', 'kimi')),
  head_sha text check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$'),
  larm text[] not null default '{}'
    check (larm <@ array['annan_parts_pr', 'massstangning', 'annan_parts_gren']::text[]),
  constraint zeus_kodhandelse_pr_kravs check (handelse = 'pushad' or pr is not null),
  constraint zeus_kodhandelse_gren_kalla check ((gren_part is null) = (gren_kalla = 'ingen'))
);
comment on table public.zeus_kodhandelse is '361: händelser i koden (PR:er och pushar), en rad per GitHub-händelse.';
create index if not exists zeus_kodhandelse_tid on public.zeus_kodhandelse (tid desc);
create index if not exists zeus_kodhandelse_gren on public.zeus_kodhandelse (repo, gren, tid);
create index if not exists zeus_kodhandelse_aktor on public.zeus_kodhandelse (repo, aktor, handelse, tid);
alter table public.zeus_kodhandelse enable row level security;
drop policy if exists zeus_kodhandelse_agaren_laser on public.zeus_kodhandelse;
create policy zeus_kodhandelse_agaren_laser on public.zeus_kodhandelse for select to authenticated using (public.is_admin());
revoke all on public.zeus_kodhandelse from public, anon, authenticated, service_role;
grant select on public.zeus_kodhandelse to authenticated;

-- ================================================================ 2. parten ur prefixet

create or replace function public.zeus_kodhandelse_prefixpart(p_gren text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case when p_gren ~ '^(claude|codex|cursor|kimi)/.' then split_part(p_gren, '/', 1) end
$$;
revoke all on function public.zeus_kodhandelse_prefixpart(text) from public, anon, authenticated, service_role;
comment on function public.zeus_kodhandelse_prefixpart(text) is '361: parten ur grenens prefix.';

-- ================================================================ 3. larmen

create or replace function public.zeus_kodhandelse_larm(p_id bigint)
returns text[] language sql stable set search_path = public, pg_temp as $$
  select array_remove(array[
    case when h.handelse in ('stangd', 'oppnad_igen')
          and h.aktor_part is not null and h.gren_part is not null and h.aktor_part <> h.gren_part
         then 'annan_parts_pr' end,
    case when h.handelse = 'stangd'
          and exists (select 1 from zeus_kodhandelse o
                       where o.id <> h.id and o.repo = h.repo and o.handelse = 'stangd'
                         and o.aktor = h.aktor and o.via_app is not distinct from h.via_app
                         and o.pr is distinct from h.pr
                         and o.tid between h.tid - interval '10 seconds' and h.tid + interval '10 seconds')
         then 'massstangning' end,
    case when h.handelse in ('pushad', 'uppdaterad')
          and h.aktor_part is not null and h.gren_part is not null and h.aktor_part <> h.gren_part
          and not (h.gren_reserv is not null and h.aktor_part = h.gren_reserv
                   and not exists (select 1 from zeus_kodhandelse o
                                    where o.id <> h.id and o.repo = h.repo and o.gren = h.gren
                                      and o.handelse in ('pushad', 'uppdaterad')
                                      and (o.aktor_part is null or o.aktor_part = h.gren_part)
                                      and o.tid <= h.tid and o.tid > h.tid - interval '4 hours'))
         then 'annan_parts_gren' end
  ], null)
  from zeus_kodhandelse h where h.id = p_id
$$;
revoke all on function public.zeus_kodhandelse_larm(bigint) from public, anon, authenticated, service_role;
comment on function public.zeus_kodhandelse_larm(bigint) is '361: larmen för en händelse.';

-- ================================================================ 4. registreringen

create or replace function public.zeus_kodhandelse_registrera(p jsonb)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_tillatna constant text[] := array['github_id', 'tid', 'repo', 'pr', 'handelse', 'aktor', 'aktor_part', 'via_app',
                                       'gren', 'head_sha', 'uppdrag_part', 'uppdrag_reserv'];
  v_parter constant text[] := array['claude', 'codex', 'cursor', 'kimi'];
  v_nyckel text;
  v_gid text; v_tid timestamptz; v_repo text; v_pr integer; v_handelse text; v_aktor text; v_aktor_part text;
  v_app text; v_gren text; v_sha text; v_upart text; v_ureserv text; v_gren_part text; v_kalla text;
  v_id bigint;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara workflowet för kodhändelser registrerar';
  end if;
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'zeus_spärr: händelsen ska vara ett objekt';
  end if;
  for v_nyckel in select jsonb_object_keys(p) loop
    if not v_nyckel = any (v_tillatna) then
      raise exception 'zeus_spärr: okänt fält %', left(v_nyckel, 40);
    end if;
  end loop;
  for v_nyckel in select unnest(v_tillatna) loop
    if p ? v_nyckel and jsonb_typeof(p -> v_nyckel) not in ('string', 'null')
       and not (v_nyckel = 'pr' and jsonb_typeof(p -> v_nyckel) = 'number') then
      raise exception 'zeus_spärr: fel typ i %', v_nyckel;
    end if;
  end loop;
  v_gid := p ->> 'github_id';
  v_repo := p ->> 'repo';
  v_handelse := p ->> 'handelse';
  v_aktor := p ->> 'aktor';
  v_aktor_part := nullif(p ->> 'aktor_part', '');
  v_app := nullif(p ->> 'via_app', '');
  v_gren := nullif(p ->> 'gren', '');
  v_sha := nullif(p ->> 'head_sha', '');
  v_upart := nullif(p ->> 'uppdrag_part', '');
  v_ureserv := nullif(p ->> 'uppdrag_reserv', '');
  if v_gid is null or v_gid !~ '^(pr|push):[0-9]{1,20}$' then raise exception 'zeus_spärr: ogiltigt github_id'; end if;
  if v_repo is null or v_repo !~ '^[A-Za-z0-9_.-]{1,100}/[A-Za-z0-9_.-]{1,100}$' then
    raise exception 'zeus_spärr: ogiltigt repo';
  end if;
  if v_handelse is null or v_handelse not in ('oppnad', 'stangd', 'oppnad_igen', 'mergad', 'pushad', 'uppdaterad') then
    raise exception 'zeus_spärr: okänd händelse';
  end if;
  if v_aktor is null or length(v_aktor) not between 1 and 100 then raise exception 'zeus_spärr: aktör saknas'; end if;
  if (v_aktor_part is not null and not v_aktor_part = any (v_parter))
     or (v_upart is not null and not v_upart = any (v_parter))
     or (v_ureserv is not null and not v_ureserv = any (v_parter)) then
    raise exception 'zeus_spärr: okänd part';
  end if;
  if v_app is not null and v_app !~ '^[a-z0-9][a-z0-9-]{0,99}$' then raise exception 'zeus_spärr: ogiltig app'; end if;
  if v_gren is not null and length(v_gren) > 255 then raise exception 'zeus_spärr: för lång gren'; end if;
  if v_sha is not null and v_sha !~ '^[0-9a-f]{40}$' then raise exception 'zeus_spärr: ogiltig sha'; end if;
  if p ? 'pr' and jsonb_typeof(p -> 'pr') = 'number' then
    if (p ->> 'pr') !~ '^[0-9]{1,9}$' or (p ->> 'pr')::bigint < 1 then raise exception 'zeus_spärr: ogiltigt PR-nummer'; end if;
    v_pr := (p ->> 'pr')::integer;
  end if;
  if v_handelse <> 'pushad' and v_pr is null then raise exception 'zeus_spärr: PR-nummer saknas'; end if;
  begin
    v_tid := (p ->> 'tid')::timestamptz;
  exception when others then
    raise exception 'zeus_spärr: ogiltig tid';
  end;
  if v_tid is null or v_tid > now() + interval '10 minutes' or v_tid < timestamptz '2026-01-01 00:00:00+00' then
    raise exception 'zeus_spärr: tiden ligger utanför loggen';
  end if;
  -- Uppdragsraden går före prefixet (kanon 2026-11-25); utan gren finns ingen part.
  if v_gren is null then
    v_upart := null; v_ureserv := null;
  end if;
  v_gren_part := coalesce(v_upart, zeus_kodhandelse_prefixpart(v_gren));
  v_kalla := case when v_upart is not null then 'uppdrag' when v_gren_part is not null then 'prefix' else 'ingen' end;
  insert into zeus_kodhandelse (github_id, tid, repo, pr, handelse, aktor, aktor_part, via_app, gren, gren_part,
                                gren_kalla, gren_reserv, head_sha)
  values (v_gid, v_tid, v_repo, v_pr, v_handelse, v_aktor, v_aktor_part, v_app, v_gren, v_gren_part,
          v_kalla, v_ureserv, v_sha)
  on conflict (github_id) do nothing
  returning id into v_id;
  if v_id is null then
    select k.id into v_id from zeus_kodhandelse k where k.github_id = v_gid;
    return jsonb_build_object('id', v_id, 'ny', false);
  end if;
  update zeus_kodhandelse k set larm = zeus_kodhandelse_larm(k.id)
   where k.repo = v_repo
     and k.tid between v_tid - interval '10 seconds' and v_tid + interval '4 hours'
     and (k.id = v_id or k.handelse in ('stangd', 'pushad', 'uppdaterad'))
     and k.larm is distinct from zeus_kodhandelse_larm(k.id);
  return jsonb_build_object('id', v_id, 'ny', true,
                            'larm', (select to_jsonb(k.larm) from zeus_kodhandelse k where k.id = v_id));
end $$;
revoke all on function public.zeus_kodhandelse_registrera(jsonb) from public, anon, authenticated, service_role;
grant execute on function public.zeus_kodhandelse_registrera(jsonb) to service_role;
comment on function public.zeus_kodhandelse_registrera(jsonb) is '361: registrerar en kodhändelse (bara service_role).';

-- ================================================================ 5. vyerna

create or replace view public.zeus_kodhandelser with (security_invoker = true) as
select k.id, k.github_id, k.tid, k.repo, k.pr, k.handelse, k.aktor, k.aktor_part, k.via_app, k.gren, k.gren_part, k.gren_kalla,
       k.gren_reserv, k.head_sha, k.larm, k.mottagen_at
  from public.zeus_kodhandelse k;
comment on view public.zeus_kodhandelser is '361: kodhändelserna för Kommandobryggan (RLS: bara ägaren).';
revoke all on public.zeus_kodhandelser from public, anon, authenticated, service_role;
grant select on public.zeus_kodhandelser to authenticated;

create or replace view public.zeus_kodhandelse_dygn with (security_invoker = true) as
select (k.tid at time zone 'Europe/Stockholm')::date as dag,
       count(*)::integer as handelser,
       count(*) filter (where k.handelse = 'oppnad')::integer as oppnade,
       count(*) filter (where k.handelse = 'stangd')::integer as stangda,
       count(*) filter (where k.handelse = 'oppnad_igen')::integer as oppnade_igen,
       count(*) filter (where k.handelse = 'mergad')::integer as mergade,
       count(*) filter (where k.handelse = 'pushad')::integer as pushar,
       count(*) filter (where k.handelse = 'uppdaterad')::integer as uppdaterade,
       count(*) filter (where cardinality(k.larm) > 0)::integer as larm,
       count(*) filter (where 'annan_parts_pr' = any (k.larm))::integer as larm_annan_parts_pr,
       count(*) filter (where 'annan_parts_gren' = any (k.larm))::integer as larm_annan_parts_gren,
       count(*) filter (where 'massstangning' = any (k.larm))::integer as larm_massstangning,
       count(*) filter (where k.aktor_part = 'claude')::integer as av_claude,
       count(*) filter (where k.aktor_part = 'codex')::integer as av_codex,
       count(*) filter (where k.aktor_part = 'cursor')::integer as av_cursor,
       count(*) filter (where k.aktor_part = 'kimi')::integer as av_kimi,
       count(*) filter (where k.aktor_part is null)::integer as av_okand
  from public.zeus_kodhandelse k
 group by 1;
comment on view public.zeus_kodhandelse_dygn is '361: kodhändelserna per dygn i svensk tid (RLS: bara ägaren).';
revoke all on public.zeus_kodhandelse_dygn from public, anon, authenticated, service_role;
grant select on public.zeus_kodhandelse_dygn to authenticated;

-- ================================================================ 6. självtestet

create or replace function public.zeus_selftest_kodhandelse_361()
returns table (test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  old_claims text := current_setting('request.jwt.claims', true);
  owner_claims constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000361"}';
  other_claims constant text := '{"role":"authenticated","email":"selftest-361@example.invalid","sub":"00000000-0000-0000-0000-000000000362"}';
  service_claims constant text := '{"role":"service_role"}';
  r constant text := 'zeus-selftest/kod361';
  t0 constant timestamptz := timestamptz '2026-11-25 06:08:43+00';
  s jsonb; n integer; msg text; d record; nekad boolean;
  function_larm text;
begin
  begin
    -- 1. Registrering och idempotens.
    msg := null;
    perform set_config('request.jwt.claims', service_claims, true);
    set local role service_role;
    s := zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610001', 'tid', t0 - interval '1 hour',
           'repo', r, 'pr', 9361, 'handelse', 'oppnad', 'aktor', 'Carneteg', 'aktor_part', 'codex',
           'gren', 'codex/prov-361', 'head_sha', repeat('a', 40)));
    if (s ->> 'ny')::boolean is not true then msg := 'första registreringen gav ' || s::text; end if;
    s := zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610001', 'tid', t0,
           'repo', r, 'pr', 9361, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/prov-361'));
    if msg is null and (s ->> 'ny')::boolean is not false then msg := 'samma händelse-id gav en ny rad'; end if;
    reset role;
    select count(*) into n from zeus_kodhandelse where repo = r;
    if msg is null and n <> 1 then msg := 'raderna är ' || n || ', väntat 1'; end if;
    if msg is null and not exists (select 1 from zeus_kodhandelse where repo = r and handelse = 'oppnad'
                                     and gren_part = 'codex' and gren_kalla = 'prefix' and larm = '{}') then
      msg := 'raden fick fel part, källa eller larm';
    end if;
    test := 'registrering som service_role, idempotent på händelsens id';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. En annan parts PR: stängd och öppnad igen larmar, egen stängning, okänd part och merge gör det inte.
    msg := null;
    set local role service_role;
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610002', 'tid', t0 - interval '30 minutes',
              'repo', r, 'pr', 9362, 'handelse', 'stangd', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'codex/annan-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610003', 'tid', t0 - interval '29 minutes',
              'repo', r, 'pr', 9362, 'handelse', 'oppnad_igen', 'aktor', 'Carneteg', 'aktor_part', 'cursor', 'gren', 'codex/annan-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610004', 'tid', t0 - interval '28 minutes',
              'repo', r, 'pr', 9363, 'handelse', 'stangd', 'aktor', 'Carneteg', 'aktor_part', 'codex', 'gren', 'codex/egen-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610005', 'tid', t0 - interval '27 minutes',
              'repo', r, 'pr', 9364, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'cursor/okand-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610006', 'tid', t0 - interval '26 minutes',
              'repo', r, 'pr', 9365, 'handelse', 'mergad', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'codex/merge-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610007', 'tid', t0 - interval '25 minutes',
              'repo', r, 'pr', 9366, 'handelse', 'stangd', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'feature/x-361'));
    -- Uppdragsraden går före prefixet: grenen claude/… är Cursors när uppdragsraden säger det.
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610008', 'tid', t0 - interval '24 minutes',
              'repo', r, 'pr', 9367, 'handelse', 'stangd', 'aktor', 'Carneteg', 'aktor_part', 'claude',
              'gren', 'claude/uppdrag-361', 'uppdrag_part', 'cursor'));
    reset role;
    select string_agg(pr || ':' || handelse || '=' || array_to_string(larm, ','), ' ' order by id) into function_larm
      from zeus_kodhandelse where repo = r and github_id between 'pr:3610002' and 'pr:3610008';
    if function_larm is distinct from '9362:stangd=annan_parts_pr 9362:oppnad_igen=annan_parts_pr 9363:stangd= 9364:stangd= '
         || '9365:mergad= 9366:stangd= 9367:stangd=annan_parts_pr' then
      msg := 'larmen blev ' || coalesce(function_larm, 'inga');
    end if;
    if msg is null and not exists (select 1 from zeus_kodhandelse where github_id = 'pr:3610008' and gren_part = 'cursor'
                                     and gren_kalla = 'uppdrag') then
      msg := 'uppdragsraden gick inte före prefixet';
    end if;
    test := 'en annan parts PR larmar vid stängning och öppning igen; egen, okänd, merge och grenar utan part gör det inte';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Fler än en stängning inom 10 sekunder av samma aktör, i vilken ordning raderna än kommer.
    msg := null;
    set local role service_role;
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610013', 'tid', t0 + interval '5 seconds',
              'repo', r, 'pr', 9373, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'claude/a-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610011', 'tid', t0,
              'repo', r, 'pr', 9371, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/b-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610014', 'tid', t0 + interval '16 seconds',
              'repo', r, 'pr', 9374, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/c-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610015', 'tid', t0 + interval '6 seconds',
              'repo', r, 'pr', 9375, 'handelse', 'stangd', 'aktor', 'annan-361', 'gren', 'codex/d-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610016', 'tid', t0 + interval '7 seconds',
              'repo', r, 'pr', 9376, 'handelse', 'stangd', 'aktor', 'Carneteg', 'via_app', 'cursor', 'gren', 'codex/e-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610017', 'tid', t0 + interval '8 seconds',
              'repo', r, 'pr', 9373, 'handelse', 'mergad', 'aktor', 'Carneteg', 'gren', 'claude/a-361'));
    -- Samma PR stängd, öppnad igen och stängd inom 10 sekunder är inte fler PR:er.
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610018', 'tid', t0 + interval '30 seconds',
              'repo', r, 'pr', 9377, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/f-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610019', 'tid', t0 + interval '32 seconds',
              'repo', r, 'pr', 9377, 'handelse', 'oppnad_igen', 'aktor', 'Carneteg', 'gren', 'codex/f-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610020', 'tid', t0 + interval '35 seconds',
              'repo', r, 'pr', 9377, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/f-361'));
    -- Två stängningar i tidsordning: den första får larmet när den andra kommer.
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610021', 'tid', t0 + interval '60 seconds',
              'repo', r, 'pr', 9378, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/g-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610022', 'tid', t0 + interval '63 seconds',
              'repo', r, 'pr', 9379, 'handelse', 'stangd', 'aktor', 'Carneteg', 'gren', 'codex/h-361'));
    reset role;
    select string_agg(pr || '=' || array_to_string(larm, ','), ' ' order by pr, id) into function_larm
      from zeus_kodhandelse where repo = r and github_id between 'pr:3610011' and 'pr:3610022';
    if function_larm is distinct from '9371=massstangning 9373=massstangning 9373= 9374= 9375= 9376= 9377= 9377= 9377= '
         || '9378=massstangning 9379=massstangning' then
      msg := 'massstängningen blev ' || coalesce(function_larm, 'inga');
    end if;
    test := 'fler än en stängning inom 10 sekunder av samma aktör larmar, också när raderna kommer i fel ordning';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Push till en annan parts gren larmar; reservens push efter 4 timmar utan push gör det inte.
    msg := null;
    set local role service_role;
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610021', 'tid', t0 - interval '5 hours',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'codex', 'gren', 'codex/reserv-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610022', 'tid', t0,
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'codex/reserv-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610023', 'tid', t0 + interval '1 minute',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'cursor', 'gren', 'codex/reserv-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610024', 'tid', t0 - interval '3 hours',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'gren', 'codex/tidig-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610025', 'tid', t0,
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'codex/tidig-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610026', 'tid', t0 + interval '2 minutes',
              'repo', r, 'pr', 9381, 'handelse', 'uppdaterad', 'aktor', 'Carneteg', 'aktor_part', 'cursor', 'gren', 'claude/pr-361'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610027', 'tid', t0 + interval '3 minutes',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'main'));
    -- Grenens push efter reservens push gör den inte för tidig.
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610028', 'tid', t0 - interval '2 hours',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'codex', 'gren', 'codex/sen-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    reset role;
    set local role service_role;
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610029', 'tid', t0 - interval '5 hours',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'codex/sen-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    -- En push från grenens part som kommer in efteråt, med en tid före reservens push, gör reservens push för tidig.
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610030', 'tid', t0,
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'claude', 'gren', 'codex/sen2-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610031', 'tid', t0 - interval '1 hour',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'aktor_part', 'codex', 'gren', 'codex/sen2-361',
              'uppdrag_part', 'codex', 'uppdrag_reserv', 'claude'));
    reset role;
    select string_agg(github_id || '=' || array_to_string(larm, ','), ' ' order by github_id) into function_larm
      from zeus_kodhandelse where repo = r and github_id in ('push:3610021', 'push:3610022', 'push:3610023', 'push:3610024',
                                  'push:3610025', 'pr:3610026', 'push:3610027', 'push:3610029', 'push:3610030');
    if function_larm is distinct from 'pr:3610026=annan_parts_gren push:3610021= push:3610022= push:3610023=annan_parts_gren '
         || 'push:3610024= push:3610025=annan_parts_gren push:3610027= push:3610029= push:3610030=annan_parts_gren' then
      msg := 'pusharna blev ' || coalesce(function_larm, 'inga');
    end if;
    test := 'push till en annan parts gren larmar; reservens push efter 4 timmar utan push från grenens part gör det inte';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. De lagrade larmen är desamma som larmfunktionen ger nu.
    select count(*) into n from zeus_kodhandelse where repo = r and larm is distinct from zeus_kodhandelse_larm(id);
    test := 'de lagrade larmen stämmer med zeus_kodhandelse_larm';
    ok := n = 0; detalj := case when n = 0 then 'ok' else n || ' rader skiljer sig' end; return next;

    -- 6. Fel form nekas med zeus_spärr och skriver inget.
    msg := null;
    set local role service_role;
    foreach s in array array[
      jsonb_build_object('github_id', 'pr:3610041', 'tid', t0, 'repo', r, 'pr', 1, 'handelse', 'raderad', 'aktor', 'x'),
      jsonb_build_object('github_id', 'pr:3610042', 'tid', t0, 'repo', r, 'pr', 1, 'handelse', 'stangd', 'aktor', 'x', 'head_sha', 'abc'),
      jsonb_build_object('github_id', 'pr:3610043', 'tid', t0, 'repo', r, 'pr', 1, 'handelse', 'stangd', 'aktor', 'x', 'okant', 'y'),
      jsonb_build_object('github_id', 'pr:3610044', 'tid', t0, 'repo', r, 'handelse', 'stangd', 'aktor', 'x'),
      jsonb_build_object('github_id', 'pr:3610045', 'tid', t0, 'repo', r, 'pr', 1, 'handelse', 'stangd', 'aktor', 'x', 'aktor_part', 'gemini'),
      jsonb_build_object('github_id', 'pr:3610046', 'tid', now() + interval '1 day', 'repo', r, 'pr', 1, 'handelse', 'stangd', 'aktor', 'x'),
      jsonb_build_object('github_id', 'x:3610047', 'tid', t0, 'repo', r, 'pr', 1, 'handelse', 'stangd', 'aktor', 'x'),
      jsonb_build_object('github_id', 'pr:3610048', 'tid', t0, 'repo', 'utan-snedstreck', 'pr', 1, 'handelse', 'stangd', 'aktor', 'x'),
      jsonb_build_object('github_id', 'pr:3610049', 'tid', t0, 'repo', r, 'pr', -1, 'handelse', 'stangd', 'aktor', 'x'),
      jsonb_build_object('github_id', 'pr:3610050', 'tid', t0, 'repo', r, 'pr', 1, 'handelse', 'stangd', 'aktor', 'x', 'via_app', 'App Med Mellanslag'),
      '[]'::jsonb]
    loop
      begin
        perform zeus_kodhandelse_registrera(s);
        msg := coalesce(msg || '; ', '') || 'godtogs: ' || left(s::text, 80);
      exception when others then
        if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    reset role;
    if msg is null and exists (select 1 from zeus_kodhandelse where github_id between 'pr:3610041' and 'pr:3610050') then
      msg := 'en nekad händelse skrevs';
    end if;
    test := 'fel form, okänd händelse, okänd part, fel tid och okända fält nekas med zeus_spärr';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Bara ägaren läser; bara service_role registrerar; ingen roll skriver tabellen direkt.
    msg := null;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    select count(*) into n from zeus_kodhandelser where repo = r;
    if n < 20 then msg := 'ägaren såg ' || n || ' rader i vyn'; end if;
    nekad := false;
    begin
      perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610060', 'tid', t0, 'repo', r, 'pr', 1,
                'handelse', 'stangd', 'aktor', 'x'));
    exception when insufficient_privilege then nekad := true;
    end;
    if not nekad then msg := coalesce(msg || '; ', '') || 'ägaren fick anropa registreringen'; end if;
    nekad := false;
    begin
      update zeus_kodhandelse set larm = '{}' where repo = r;
    exception when insufficient_privilege then nekad := true;
    end;
    if not nekad then msg := coalesce(msg || '; ', '') || 'ägaren skrev tabellen direkt'; end if;
    reset role;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    select count(*) into n from zeus_kodhandelser;
    if n <> 0 then msg := coalesce(msg || '; ', '') || 'en annan inloggad såg ' || n || ' rader'; end if;
    select count(*) into n from zeus_kodhandelse_dygn;
    if n <> 0 then msg := coalesce(msg || '; ', '') || 'en annan inloggad såg ' || n || ' dygn'; end if;
    reset role;
    perform set_config('request.jwt.claims', '', true);
    set local role anon;
    nekad := false;
    begin
      perform 1 from zeus_kodhandelser limit 1;
    exception when insufficient_privilege then nekad := true;
    end;
    if not nekad then msg := coalesce(msg || '; ', '') || 'anon läste vyn'; end if;
    reset role;
    perform set_config('request.jwt.claims', service_claims, true);
    set local role service_role;
    nekad := false;
    begin
      insert into zeus_kodhandelse (github_id, tid, repo, pr, handelse, aktor, gren_kalla)
      values ('pr:3610061', t0, r, 1, 'stangd', 'x', 'ingen');
    exception when insufficient_privilege then nekad := true;
    end;
    if not nekad then msg := coalesce(msg || '; ', '') || 'service_role skrev tabellen direkt'; end if;
    reset role;
    perform set_config('request.jwt.claims', owner_claims, true);
    nekad := false;
    begin
      perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'pr:3610062', 'tid', t0, 'repo', r, 'pr', 1,
                'handelse', 'stangd', 'aktor', 'x'));
    exception when others then nekad := sqlerrm like 'zeus_spärr:%';
    end;
    if not nekad then msg := coalesce(msg || '; ', '') || 'ägarens anspråk registrerade utan service_role'; end if;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'public.zeus_kodhandelse_registrera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_kodhandelse_registrera(jsonb)', 'execute')
       or not has_function_privilege('service_role', 'public.zeus_kodhandelse_registrera(jsonb)', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_kodhandelse_larm(bigint)', 'execute')
       or has_table_privilege('authenticated', 'public.zeus_kodhandelse', 'insert')
       or has_table_privilege('authenticated', 'public.zeus_kodhandelse', 'update')
       or has_table_privilege('authenticated', 'public.zeus_kodhandelse', 'delete')
       or has_table_privilege('service_role', 'public.zeus_kodhandelse', 'insert')
       or has_table_privilege('service_role', 'public.zeus_kodhandelse', 'select')
       or has_table_privilege('anon', 'public.zeus_kodhandelse', 'select')
       or has_table_privilege('anon', 'public.zeus_kodhandelse_dygn', 'select')
       or has_table_privilege('anon', 'public.zeus_kodhandelser', 'select')
       or not has_table_privilege('authenticated', 'public.zeus_kodhandelse_dygn', 'select')
       or not (select relrowsecurity from pg_class where oid = 'public.zeus_kodhandelse'::regclass)
       or not (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'public.zeus_kodhandelser'::regclass)
       or not (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'public.zeus_kodhandelse_dygn'::regclass) then
      msg := coalesce(msg || '; ', '') || 'en roll har fel rättigheter';
    end if;
    test := 'bara ägaren läser; bara service_role registrerar; ingen roll skriver tabellen direkt';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. Dygnssummeringen räknas i svensk tid.
    msg := null;
    perform set_config('request.jwt.claims', service_claims, true);
    set local role service_role;
    perform zeus_kodhandelse_registrera(jsonb_build_object('github_id', 'push:3610070', 'tid', timestamptz '2026-01-14 23:30:00+00',
              'repo', r, 'handelse', 'pushad', 'aktor', 'Carneteg', 'gren', 'claude/natt-361'));
    reset role;
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    select * into d from zeus_kodhandelse_dygn where dag = date '2026-01-15';
    if d.dag is null then msg := 'händelsen 23:30 UTC hamnade inte på dygnet 15 januari (svensk tid)';
    elsif d.pushar < 1 or d.handelser < d.pushar or d.av_okand < 1 then msg := 'dygnet räknade fel: ' || row_to_json(d)::text;
    end if;
    select * into d from zeus_kodhandelse_dygn where dag = (t0 at time zone 'Europe/Stockholm')::date;
    if msg is null and (d.dag is null or d.larm < 9 or d.larm_massstangning < 2 or d.larm_annan_parts_gren < 1
                        or d.stangda < 8 or d.mergade < 2) then
      msg := 'larmdygnet räknade fel: ' || coalesce(row_to_json(d)::text, 'saknas');
    end if;
    reset role;
    test := 'dygnssummeringen räknas i svensk tid, med larm och händelser per typ';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function public.zeus_selftest_kodhandelse_361() from public, anon, authenticated, service_role;
comment on function public.zeus_selftest_kodhandelse_361() is '361: självtest för händelser i koden.';
