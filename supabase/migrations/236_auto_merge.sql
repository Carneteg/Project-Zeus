-- 236: auto-merge av BK-A-PR:er i verkställaren (docs/zeus/AUTONOMI.md, fas 2 steg 5; Tobias 2026-11-05:
-- "jag skall inte behöva göra detta, utan det skall du kunna verifiera och merga", och ja till att mergen sker
-- efter ACK och grön CI).
--
-- Zeus mergar en självbyggd PR (211) utan ägarens klick när alla villkor i AUTONOMI.md håller. GitHub-delen
-- (grön CI på exakt head, ingen fil i C-listan, inte draft, mergeable, inte efter main) prövas i
-- scripts/auto_merge.py. Databasdelen prövas här, i samma transaktion som beslutet, så att skriptet inte kan
-- besluta förbi den:
--
-- 1. ACK från en annan leverantör än byggaren, bunden till granskningen. ACK:en är raden i zeus_sjalvbygge_pr
--    (211): ingen roll kan skriva tabellen, bara zeus_sjalv_granskad (security definer, service_role) som
--    molnbygget anropar efter granskarens godkända utlåtande på exakt den head som CI var grön på. Dessutom krävs:
--    ett försök i zeus_forsok (209) med resultat godkand för exakt den headen (saknas det: nej); byggorderns
--    bygg_leverantor och granskare_leverantor (224) finns och är olika; försöksloggen visar inte samma leverantör;
--    och i växelns logg (zeus_vaxel_log) för just det godkända försöket (samma uppdrag, efter förra försöket och
--    senast när det godkända loggades) har granskaren (klass granska, status klar) faktiskt svarat, från en annan
--    leverantör än varje byggaranrop (koda-liten, koda-stor) i samma fönster och än bygg_leverantor.
--    zeus_automerge_besluta kräver också att headen är den granskade eller en som grinden har verifierat som den
--    med main intagen (zeus_automerge_head), och att grenen är zeus/s-<orderns första 8 tecken>-<körning>.
-- 2. Ingen skyddsregel (F36, zeus_skyddsbrott, 203) har slagit till för ordern eller dess uppdrag, varken
--    varna eller blockera.
-- 3. Nödstoppet (nodstopp) är av, inställningen automerge.pa är på (av från start; Tobias slår på efter första
--    övervakade körningen) och auto-merge är inte pausad.
-- 4. En i taget: inget annat beslut står kvar utan merge, och ingen auto-merge väntar på CI på main.
--
-- Funktionerna (alla bara service_role utom kvittera):
--   zeus_automerge_hinder(fraga)          null om databasens villkor håller, annars orsaken i klartext
--   zeus_automerge_kandidater()           väntande merge_pr-frågor från självbygget med hindret för var och en
--   zeus_automerge_besluta(fraga, head, motivering)
--                                         prövar hindret igen och sätter frågan till ja med "Zeus beslutade
--                                         (BK-A)". Frågan blir verkstalld efter mergen (zeus_agarbeslut_verkstall),
--                                         och mergevakten (217) känner då igen mergen som verkställd: inget larm
--                                         och ingen fråga till Tobias. 217 ändras inte.
--   zeus_automerge_atergang(id, orsak)    mergen gick inte: frågan blir väntande igen (bara ett beslut utan merge)
--   zeus_automerge_mergad(id, sha)        mergen loggas i zeus_sjalvandring (vad 'merge') med vad, varför och
--                                         hur den ångras (en revert-PR)
--   zeus_automerge_main_ci(id, lage, revert_pr, text)
--                                         CI på main efter mergen. Röd (eller ingen CI inom två timmar) pausar
--                                         auto-merge och ger en fråga: merge_pr för revert-PR:en om den kunde
--                                         skapas, annars en informationsfråga. Texten blir en rad på högst 300
--                                         tecken, och går frågan ändå inte att skapa gäller pausen. Pausen loggas
--                                         i zeus_sjalvandring.
--   zeus_automerge_gron_igen(id, sha)     main är grön igen på en commit efter mergen.
--   zeus_automerge_kvittera(id)           bara ägaren: en människa har tittat. Ett svar (ja eller nej) på
--                                         larmfrågan räknas också (triggern zeus_automerge_larm_svar). Pausen hävs
--                                         först när en människa har tittat OCH main är grön igen.
--   zeus_automerge_verifierad_head(fraga, head)
--                                         grinden har verifierat headen som den granskade med main intagen.
--
-- zeus_sjalv_mergad (211, kopierad i sin helhet) skriver "Zeus mergade" i orderns utfall efter en auto-merge, annars
-- som förut "Ägaren mergade". Spärren zeus_byggorder_sjalv_guard (211) ändras inte.
--
-- zeus_sjalvandring får vad 'merge' och 'automerge'. zeus_sjalvandring_angra ångrar inte en merge (det görs
-- med revert-PR:en); den nekar som förut allt utom autonomi och BRIEF.
--
-- Den här migrationen är C-listad (scripts/auto_merge.py C_EXTRA): den mergas aldrig som BK-A.
-- Inga befintliga rader ändras eller tas bort. Kör: select * from zeus_selftest_automerge();

-- ================================================================ 1. logg och inställning

alter table zeus_sjalvandring drop constraint if exists zeus_sjalvandring_vad_check;
alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check
  check (vad in ('autonomi', 'modellval', 'prognos', 'delning', 'kontext', 'merge', 'automerge'));

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('automerge.pa', 'false', 'false', 'bool', null, null, null, null,
   'Av från start; Tobias slår på efter första övervakade körningen. På: Zeus mergar självbyggda PR:er (BK-A) när CI är grön på exakt head, en granskare från en annan leverantör har sagt ja, ingen skyddsregel slog till och ingen fil i C-listan ändras (236). Av: ägaren mergar i beslutskön.')
on conflict (nyckel) do nothing;

create table if not exists zeus_automerge (
  id bigint generated always as identity primary key,
  fraga_id uuid not null references zeus_agarbeslut(id),
  order_id uuid not null references zeus_byggorder(id),
  pr_nummer int not null check (pr_nummer > 0),
  granskad_head text not null check (granskad_head ~ '^[0-9a-f]{40}$'),
  head_sha text not null check (head_sha ~ '^[0-9a-f]{40}$'),
  bygg_leverantor text not null,
  granskare_leverantor text not null,
  motivering text not null check (length(motivering) between 10 and 2000),
  status text not null default 'beslutad' check (status in ('beslutad', 'mergad', 'atergang')),
  orsak text check (orsak is null or length(orsak) <= 2000),
  merge_sha text check (merge_sha is null or merge_sha ~ '^[0-9a-f]{40}$'),
  main_ci text check (main_ci is null or main_ci in ('vantar', 'gron', 'rod', 'saknas')),
  revert_pr int check (revert_pr is null or revert_pr > 0),
  larm_fraga uuid references zeus_agarbeslut(id),
  sjalvandring_id bigint references zeus_sjalvandring(id),
  skapad_at timestamptz not null default now(),
  mergad_at timestamptz,
  ci_at timestamptz,
  kvitterad_at timestamptz,
  gron_igen_sha text check (gron_igen_sha is null or gron_igen_sha ~ '^[0-9a-f]{40}$'),
  gron_igen_at timestamptz,
  check (status <> 'mergad' or (merge_sha is not null and main_ci is not null))
);
create unique index if not exists zeus_automerge_ett_beslut on zeus_automerge (fraga_id) where status = 'beslutad';
create index if not exists zeus_automerge_main_ci on zeus_automerge (id) where main_ci = 'vantar';
alter table zeus_automerge enable row level security;
drop policy if exists zeus_automerge_agaren_laser on zeus_automerge;
create policy zeus_automerge_agaren_laser on zeus_automerge for select to authenticated using (public.is_admin());
-- Bara funktionerna nedan skriver; ägaren och verkställaren (service_role) läser.
revoke all on zeus_automerge from public, anon, authenticated, service_role;
grant select on zeus_automerge to authenticated, service_role;

-- Heads som grinden själv har verifierat som den granskade headen med main intagen (Gren.verifiera). Bara en
-- sådan head, eller exakt den granskade, kan beslutas.
create table if not exists zeus_automerge_head (
  id bigint generated always as identity primary key,
  fraga_id uuid not null references zeus_agarbeslut(id),
  granskad_head text not null check (granskad_head ~ '^[0-9a-f]{40}$'),
  head_sha text not null check (head_sha ~ '^[0-9a-f]{40}$'),
  skapad_at timestamptz not null default now(),
  unique (fraga_id, granskad_head, head_sha)
);
alter table zeus_automerge_head enable row level security;
drop policy if exists zeus_automerge_head_agaren_laser on zeus_automerge_head;
create policy zeus_automerge_head_agaren_laser on zeus_automerge_head for select to authenticated using (public.is_admin());
revoke all on zeus_automerge_head from public, anon, authenticated, service_role;
grant select on zeus_automerge_head to authenticated, service_role;

-- ================================================================ 2. villkoren i databasen

-- Pausad: en auto-merge gav röd (eller ingen) CI på main, och antingen har ingen människa tittat (svar på frågan
-- eller kvittering) eller så är main inte grön igen på en senare commit (zeus_automerge_gron_igen). Båda krävs.
create or replace function zeus_automerge_paus()
returns zeus_automerge language sql stable security definer set search_path = public as $$
  select * from zeus_automerge where main_ci in ('rod', 'saknas') and (kvitterad_at is null or gron_igen_at is null)
   order by id limit 1
$$;
revoke all on function zeus_automerge_paus() from public, anon, authenticated, service_role;

create or replace function zeus_automerge_hinder(p_fraga uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  a zeus_agarbeslut;
  s zeus_sjalvbygge_pr;
  o zeus_byggorder;
  p zeus_automerge;
  fk zeus_forsok;
  v_regel text;
  v_fran timestamptz;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren prövar auto-merge';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nödstoppet är på';
  end if;
  if coalesce((zeus_installning('automerge.pa') #>> '{}')::boolean, false) is not true then
    return 'auto-merge är avstängd (automerge.pa)';
  end if;
  p := zeus_automerge_paus();
  if p.id is not null then
    return 'auto-merge är pausad: main blev ' || case p.main_ci when 'rod' then 'röd' else 'utan CI' end
           || ' efter PR #' || p.pr_nummer || '; '
           || case when p.kvitterad_at is null then 'ingen människa har tittat' else 'main är inte grön igen' end;
  end if;
  -- En i taget: ett beslut som inte är mergat, eller en merge vars CI på main inte är klar, stoppar nästa.
  select * into p from zeus_automerge where status = 'beslutad' and fraga_id <> p_fraga order by id limit 1;
  if p.id is not null then
    return 'ett annat beslut (PR #' || p.pr_nummer || ') är inte mergat eller återgånget';
  end if;
  select * into p from zeus_automerge where status = 'mergad' and main_ci = 'vantar' order by id limit 1;
  if p.id is not null then
    return 'väntar på CI på main efter PR #' || p.pr_nummer;
  end if;
  select * into a from zeus_agarbeslut where id = p_fraga;
  if a.id is null or a.typ <> 'merge_pr' or a.fragat_av <> 'sjalvbygge' then
    return 'frågan är ingen merge_pr från självbygget';
  end if;
  if a.status <> 'vantar' then
    return 'frågan är inte väntande (' || a.status || ')';
  end if;
  select * into s from zeus_sjalvbygge_pr where agarbeslut_id = a.id;
  if s.id is null then
    return 'ingen granskning (ACK) är registrerad för frågan';
  end if;
  select * into o from zeus_byggorder where id = s.order_id;
  if o.id is null or not exists (select 1 from zeus_projekt_infra i where i.project_id = o.project_id and i.sjalv
                                    and i.repo = 'Carneteg/Project-Zeus') then
    return 'ordern hör inte till Zeus egen cell';
  end if;
  if o.status <> 'granskas' then
    return 'ordern granskas inte (' || o.status || ')';
  end if;
  if s.pr_nummer <> a.pr_nummer then
    return 'granskningen gäller en annan PR';
  end if;
  if nullif(btrim(coalesce(o.bygg_leverantor, '')), '') is null
     or nullif(btrim(coalesce(o.granskare_leverantor, '')), '') is null then
    return 'byggarens eller granskarens leverantör saknas på ordern';
  end if;
  if lower(btrim(o.bygg_leverantor)) = lower(btrim(o.granskare_leverantor)) then
    return 'granskaren (' || o.granskare_leverantor || ') är från samma leverantör som byggaren';
  end if;
  -- ACK:en ska höra till ett godkänt försök för exakt den granskade headen (zeus_forsok, 209). Saknas det: nej.
  select x.* into fk from zeus_forsok x
   where x.order_id = o.id and x.head_sha = s.head_sha and x.resultat = 'godkand' order by x.id desc limit 1;
  if fk.id is null then
    return 'inget godkänt försök i zeus_forsok för den granskade headen';
  end if;
  if exists (select 1 from zeus_forsok f
              where f.order_id = o.id and f.head_sha = s.head_sha and f.provider is not null and f.granskare is not null
                and (lower(f.provider) = lower(split_part(f.granskare, '/', 1))
                     or lower(f.provider) = lower(btrim(o.granskare_leverantor)))) then
    return 'försöksloggen visar samma leverantör för byggaren och granskaren';
  end if;
  -- Leverantören som faktiskt svarade: växelns logg för just det godkända försöket (samma uppdrag, efter förra
  -- försöket för uppdraget och senast när det godkända loggades), klass granska, mot byggarens anrop i samma fönster.
  if fk.task_id is null then
    return 'försöket saknar uppdrag; växelns logg kan inte prövas';
  end if;
  v_fran := coalesce((select max(x.skapad_at) from zeus_forsok x where x.task_id = fk.task_id and x.id < fk.id),
                     '-infinity'::timestamptz);
  if not exists (select 1 from zeus_vaxel_log l where l.task_id = fk.task_id and l.klass = 'granska' and l.status = 'klar'
                    and l.created_at > v_fran and l.created_at <= fk.skapad_at) then
    return 'växelns logg har inget svar från granskaren för det godkända försöket';
  end if;
  if exists (select 1 from zeus_vaxel_log g where g.task_id = fk.task_id and g.klass = 'granska' and g.status = 'klar'
                and g.created_at > v_fran and g.created_at <= fk.skapad_at
                and (lower(g.provider) = lower(btrim(o.bygg_leverantor))
                     or exists (select 1 from zeus_vaxel_log b where b.task_id = fk.task_id and b.status = 'klar'
                                   and b.created_at > v_fran and b.created_at <= fk.skapad_at
                                   and b.klass in ('koda-liten', 'koda-stor') and lower(b.provider) = lower(g.provider)))) then
    return 'växelns logg visar att granskaren svarade från samma leverantör som byggaren';
  end if;
  select b.regel into v_regel from zeus_skyddsbrott b
   where b.order_id = o.id or (o.task_id is not null and b.task_id = o.task_id)
   order by b.id limit 1;
  if v_regel is not null then
    return 'skyddsregeln ' || v_regel || ' (F36) slog till för ordern';
  end if;
  return null;
end $$;
revoke all on function zeus_automerge_hinder(uuid) from public, anon, authenticated;
grant execute on function zeus_automerge_hinder(uuid) to service_role;

create or replace function zeus_automerge_kandidater()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren läser kandidaterna';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'fraga', a.id, 'pr_nummer', a.pr_nummer, 'granskad_head', s.head_sha, 'order_id', s.order_id,
             'bygg_leverantor', o.bygg_leverantor, 'granskare_leverantor', o.granskare_leverantor,
             'hinder', zeus_automerge_hinder(a.id)) order by a.skapad_at)
      from zeus_agarbeslut a
      join zeus_sjalvbygge_pr s on s.agarbeslut_id = a.id
      join zeus_byggorder o on o.id = s.order_id
     where a.typ = 'merge_pr' and a.status = 'vantar' and a.fragat_av = 'sjalvbygge'), '[]'::jsonb);
end $$;
revoke all on function zeus_automerge_kandidater() from public, anon, authenticated;
grant execute on function zeus_automerge_kandidater() to service_role;

-- Läget för hela körningen: på, nödstopp, paus och auto-merges som väntar på CI på main eller på mergen.
create or replace function zeus_automerge_lage()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p zeus_automerge;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren läser läget';
  end if;
  p := zeus_automerge_paus();
  return jsonb_build_object(
    'pa', coalesce((zeus_installning('automerge.pa') #>> '{}')::boolean, false),
    'nodstopp', coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false),
    'pausad', p.id is not null, 'paus_pr', p.pr_nummer,
    'pausade', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'pr_nummer', m.pr_nummer,
                                                             'merge_sha', m.merge_sha, 'gron_igen', m.gron_igen_at is not null)
                                          order by m.id)
                           from zeus_automerge m where m.main_ci in ('rod', 'saknas') and m.gron_igen_at is null), '[]'::jsonb),
    'bevaka', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'pr_nummer', m.pr_nummer,
                                                            'merge_sha', m.merge_sha, 'mergad_at', m.mergad_at)
                                         order by m.id)
                          from zeus_automerge m where m.status = 'mergad' and m.main_ci = 'vantar'), '[]'::jsonb),
    'beslutade', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'pr_nummer', m.pr_nummer,
                                                               'fraga', m.fraga_id, 'order_id', m.order_id,
                                                               'granskad_head', m.granskad_head, 'head_sha', m.head_sha,
                                                               'bygg_leverantor', m.bygg_leverantor,
                                                               'granskare_leverantor', m.granskare_leverantor)
                                            order by m.id)
                             from zeus_automerge m where m.status = 'beslutad'), '[]'::jsonb));
end $$;
revoke all on function zeus_automerge_lage() from public, anon, authenticated;
grant execute on function zeus_automerge_lage() to service_role;

-- ================================================================ 3. beslutet och mergen

create or replace function zeus_automerge_besluta(p_fraga uuid, p_head text, p_gren text, p_motivering text)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  a zeus_agarbeslut;
  s zeus_sjalvbygge_pr;
  o zeus_byggorder;
  v_hinder text;
  v_motiv text := btrim(regexp_replace(coalesce(p_motivering, ''), '\s+', ' ', 'g'));
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren beslutar en auto-merge';
  end if;
  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: head ska vara 40 tecken hex';
  end if;
  if length(v_motiv) not between 10 and 2000 then
    raise exception 'zeus_spärr: motivera beslutet (10–2000 tecken)';
  end if;
  select * into a from zeus_agarbeslut where id = p_fraga for update;
  v_hinder := zeus_automerge_hinder(p_fraga);
  if v_hinder is not null then
    raise exception 'zeus_spärr: auto-merge nekas: %', v_hinder;
  end if;
  select * into s from zeus_sjalvbygge_pr where agarbeslut_id = a.id;
  select * into o from zeus_byggorder where id = s.order_id;
  -- ACK:en gäller exakt den granskade headen, eller en head som grinden har verifierat som den med main intagen.
  if p_head <> s.head_sha and not exists (select 1 from zeus_automerge_head h where h.fraga_id = a.id
                                            and h.granskad_head = s.head_sha and h.head_sha = p_head) then
    raise exception 'zeus_spärr: auto-merge nekas: headen % är inte den granskade och inte verifierad', left(p_head, 7);
  end if;
  -- Grenen ska vara självbyggets gren för just den här ordern (cloud/sjalvbygge.branch).
  if p_gren is null or p_gren !~ ('^zeus/s-' || left(o.id::text, 8) || '-[1-9][0-9]{0,19}$') then
    raise exception 'zeus_spärr: auto-merge nekas: grenen hör inte till ordern';
  end if;
  insert into zeus_automerge (fraga_id, order_id, pr_nummer, granskad_head, head_sha, bygg_leverantor,
                              granskare_leverantor, motivering)
  values (a.id, o.id, a.pr_nummer, s.head_sha, p_head, o.bygg_leverantor, o.granskare_leverantor, v_motiv)
  returning id into v_id;
  update zeus_agarbeslut
     set status = 'ja', besvarad_at = now(),
         kommentar = left('Zeus beslutade (BK-A, auto-merge 236): ' || v_motiv, 1000)
   where id = a.id;
  return v_id;
end $$;
revoke all on function zeus_automerge_besluta(uuid, text, text, text) from public, anon, authenticated;
grant execute on function zeus_automerge_besluta(uuid, text, text, text) to service_role;

-- Grinden har verifierat att p_head är den granskade headen med main intagen (Gren.verifiera eller Gren.uppdatera).
create or replace function zeus_automerge_verifierad_head(p_fraga uuid, p_head text)
returns void language plpgsql security definer set search_path = public as $$
declare s zeus_sjalvbygge_pr;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren registrerar en verifierad head';
  end if;
  if p_head is null or p_head !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: head ska vara 40 tecken hex';
  end if;
  select * into s from zeus_sjalvbygge_pr where agarbeslut_id = p_fraga;
  if s.id is null then
    raise exception 'zeus_spärr: ingen granskning för frågan';
  end if;
  insert into zeus_automerge_head (fraga_id, granskad_head, head_sha) values (p_fraga, s.head_sha, p_head)
  on conflict do nothing;
end $$;
revoke all on function zeus_automerge_verifierad_head(uuid, text) from public, anon, authenticated;
grant execute on function zeus_automerge_verifierad_head(uuid, text) to service_role;

-- Mergen gick inte (GitHub nekade, headen ändrades): frågan blir väntande igen och kan prövas vid nästa körning.
create or replace function zeus_automerge_atergang(p_id bigint, p_orsak text)
returns void language plpgsql security definer set search_path = public as $$
declare m zeus_automerge;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren ångrar ett beslut';
  end if;
  select * into m from zeus_automerge where id = p_id for update;
  if m.id is null or m.status <> 'beslutad' then
    raise exception 'zeus_spärr: beslutet finns inte eller är redan mergat';
  end if;
  update zeus_agarbeslut set status = 'vantar', besvarad_at = null, kommentar = null
   where id = m.fraga_id and status = 'ja';
  update zeus_automerge set status = 'atergang', orsak = left(coalesce(nullif(btrim(p_orsak), ''), 'okänd orsak'), 2000)
   where id = m.id;
end $$;
revoke all on function zeus_automerge_atergang(bigint, text) from public, anon, authenticated;
grant execute on function zeus_automerge_atergang(bigint, text) to service_role;

create or replace function zeus_automerge_mergad(p_id bigint, p_merge_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  m zeus_automerge;
  v_projekt uuid;
  v_logg bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren rapporterar en auto-merge';
  end if;
  if p_merge_sha is null or p_merge_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 tecken hex';
  end if;
  select * into m from zeus_automerge where id = p_id for update;
  if m.id is null then
    raise exception 'zeus_spärr: beslutet finns inte';
  end if;
  if m.status = 'mergad' and m.merge_sha = p_merge_sha then
    return jsonb_build_object('id', m.id, 'redan', true, 'sjalvandring', m.sjalvandring_id);
  end if;
  if m.status <> 'beslutad' then
    raise exception 'zeus_spärr: beslutet är inte väntande (%)', m.status;
  end if;
  select project_id into v_projekt from zeus_byggorder where id = m.order_id;
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('merge', v_projekt, 'pr:' || m.pr_nummer, m.head_sha, p_merge_sha,
          left('Zeus beslutade (BK-A): PR #' || m.pr_nummer || ' squash-mergad som ' || left(p_merge_sha, 7)
               || ' efter grön CI på ' || left(m.head_sha, 7) || ' och ACK från ' || m.granskare_leverantor
               || ' (byggare ' || m.bygg_leverantor || '). ' || m.motivering
               || ' Ångras med en revert-PR av ' || left(p_merge_sha, 7) || '.', 2000),
          jsonb_build_object('pr_nummer', m.pr_nummer, 'fraga', m.fraga_id, 'order_id', m.order_id,
                             'granskad_head', m.granskad_head, 'head_sha', m.head_sha, 'merge_sha', p_merge_sha,
                             'bygg_leverantor', m.bygg_leverantor, 'granskare_leverantor', m.granskare_leverantor,
                             'angra', 'revert-PR av ' || p_merge_sha))
  returning id into v_logg;
  update zeus_automerge
     set status = 'mergad', merge_sha = p_merge_sha, mergad_at = now(), main_ci = 'vantar', sjalvandring_id = v_logg
   where id = m.id;
  return jsonb_build_object('id', m.id, 'sjalvandring', v_logg);
end $$;
revoke all on function zeus_automerge_mergad(bigint, text) from public, anon, authenticated;
grant execute on function zeus_automerge_mergad(bigint, text) to service_role;

-- ================================================================ 4. CI på main efter mergen

create or replace function zeus_automerge_main_ci(p_id bigint, p_lage text, p_revert_pr int, p_text text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  m zeus_automerge;
  v_projekt uuid;
  v_fraga uuid;
  -- Ett stycke utan radbrytningar och högst 300 tecken: frågans femradersgräns får aldrig stoppa pausen.
  v_text text := left(btrim(regexp_replace(coalesce(p_text, ''), '\s+', ' ', 'g')), 300);
  v_fel text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren rapporterar CI på main';
  end if;
  if p_lage not in ('gron', 'rod', 'saknas') then
    raise exception 'zeus_spärr: läget är gron, rod eller saknas';
  end if;
  if p_revert_pr is not null and (p_revert_pr <= 0 or p_lage = 'gron') then
    raise exception 'zeus_spärr: en revert-PR hör bara till röd CI';
  end if;
  select * into m from zeus_automerge where id = p_id for update;
  if m.id is null or m.status <> 'mergad' then
    raise exception 'zeus_spärr: ingen auto-merge med det id:t';
  end if;
  if m.main_ci <> 'vantar' then
    return jsonb_build_object('id', m.id, 'main_ci', m.main_ci, 'redan', true);
  end if;
  if p_lage = 'gron' then
    update zeus_automerge set main_ci = 'gron', ci_at = now() where id = m.id;
    return jsonb_build_object('id', m.id, 'main_ci', 'gron');
  end if;
  select project_id into v_projekt from zeus_byggorder where id = m.order_id;
  -- Pausen sätts först; frågan skapas sedan i ett eget block. Går frågan inte att skapa gäller pausen ändå.
  update zeus_automerge set main_ci = p_lage, ci_at = now(), revert_pr = p_revert_pr where id = m.id;
  begin
  if p_revert_pr is not null then
    v_fraga := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'merge_pr', 'fragat_av', 'automerge', 'prioritet', 'hog', 'pr_nummer', p_revert_pr,
      'project_id', v_projekt,
      'rubrik', left('Main röd efter auto-merge av PR #' || m.pr_nummer || ': merga återställningen #' || p_revert_pr, 200),
      'forklaring', left('Zeus mergade PR #' || m.pr_nummer || ' (' || left(m.merge_sha, 7) || ') som BK-A, och CI på main blev röd.'
                         || chr(10) || 'Revert-PR #' || p_revert_pr || ' tar bort ändringen. Auto-merge är pausad tills du har svarat.'
                         || case when v_text <> '' then chr(10) || v_text else '' end, 4000),
      'vid_ja', 'PR #' || p_revert_pr || ' squash-mergas när CI är grön, och auto-merge slås på igen.',
      'vid_nej', 'Revert-PR:en lämnas öppen och auto-merge slås på igen. Claude rättar main i en egen PR.',
      'rekommendation', 'Ja – merga återställningen om CI är grön på den.',
      'risk', 'Låg. Återställningen är en ny commit på main; historiken ändras inte.',
      'alternativ', jsonb_build_array('Ja: merga återställningen', 'Nej: Claude rättar main i stället')));
  else
    v_fraga := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'automerge', 'prioritet', 'hog', 'project_id', v_projekt,
      'rubrik', left('Auto-merge pausad efter PR #' || m.pr_nummer || ': ' ||
                     case p_lage when 'rod' then 'main blev röd' else 'ingen CI på main' end, 200),
      'forklaring', left('Zeus mergade PR #' || m.pr_nummer || ' (' || left(m.merge_sha, 7) || ') som BK-A, och CI på main '
                         || case p_lage when 'rod' then 'blev röd' else 'kom inte igång inom två timmar' end
                         || '. Ingen revert-PR kunde skapas automatiskt.'
                         || case when v_text <> '' then chr(10) || v_text else '' end, 4000),
      'vid_ja', 'Känt. Auto-merge slås på igen; Claude återställer eller rättar main i en egen PR.',
      'vid_nej', 'Auto-merge slås på igen, och Claude utreder och föreslår en återställning i en ny fråga.',
      'rekommendation', 'Nej – låt Claude utreda och föreslå återställningen.',
      'risk', 'Main kan vara röd tills den är rättad. Svaret ändrar inget i koden.',
      'alternativ', jsonb_build_array('Ja: känt', 'Nej: Claude utreder')));
  end if;
  update zeus_agarbeslut set lank = 'https://github.com/Carneteg/Project-Zeus/pull/' || coalesce(p_revert_pr, m.pr_nummer)
   where id = v_fraga;
  update zeus_automerge set larm_fraga = v_fraga where id = m.id;
  exception when others then
    v_fraga := null;
    v_fel := left(sqlerrm, 300);
  end;
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('automerge', v_projekt, 'automerge.paus', 'på', 'pausad',
          left('Auto-merge pausad: CI på main ' || case p_lage when 'rod' then 'blev röd' else 'saknas' end
               || ' efter PR #' || m.pr_nummer || ' (' || left(m.merge_sha, 7) || ')'
               || coalesce('; revert-PR #' || p_revert_pr, '; ingen revert-PR')
               || coalesce('; frågan kunde inte skapas: ' || v_fel, '')
               || '. Hävs när en människa har tittat och main är grön igen.', 2000),
          jsonb_build_object('automerge', m.id, 'pr_nummer', m.pr_nummer, 'merge_sha', m.merge_sha,
                             'revert_pr', p_revert_pr, 'fraga', v_fraga, 'fragefel', v_fel));
  return jsonb_build_object('id', m.id, 'main_ci', p_lage, 'pausad', true, 'fraga', v_fraga, 'revert_pr', p_revert_pr,
                            'fragefel', v_fel);
end $$;
revoke all on function zeus_automerge_main_ci(bigint, text, int, text) from public, anon, authenticated;
grant execute on function zeus_automerge_main_ci(bigint, text, int, text) to service_role;

-- Main är grön igen på en commit efter den röda mergen (grinden har prövat att commiten ligger efter mergecommiten
-- och att de obligatoriska kontrollerna är gröna på den). Pausen hävs när också en människa har tittat.
create or replace function zeus_automerge_gron_igen(p_id bigint, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare m zeus_automerge;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren rapporterar att main är grön igen';
  end if;
  if p_sha is null or p_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 tecken hex';
  end if;
  select * into m from zeus_automerge where id = p_id for update;
  if m.id is null or m.main_ci not in ('rod', 'saknas') then
    raise exception 'zeus_spärr: ingen pausad auto-merge med det id:t';
  end if;
  if p_sha = m.merge_sha then
    raise exception 'zeus_spärr: main ska vara grön på en senare commit än mergen';
  end if;
  if m.gron_igen_at is null then
    update zeus_automerge set gron_igen_sha = p_sha, gron_igen_at = now() where id = m.id;
  end if;
  return jsonb_build_object('id', m.id, 'gron_igen', p_sha, 'pausad', (zeus_automerge_paus()).id is not null);
end $$;
revoke all on function zeus_automerge_gron_igen(bigint, text) from public, anon, authenticated;
grant execute on function zeus_automerge_gron_igen(bigint, text) to service_role;

-- En människa har tittat. Pausen hävs när main också är grön igen. Bara ägaren (eller SQL).
create or replace function zeus_automerge_kvittera(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare m zeus_automerge;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren kvitterar en pausad auto-merge';
  end if;
  select * into m from zeus_automerge where id = p_id for update;
  if m.id is null or m.main_ci not in ('rod', 'saknas') then
    raise exception 'zeus_spärr: ingen pausad auto-merge med det id:t';
  end if;
  if m.kvitterad_at is null then
    update zeus_automerge set kvitterad_at = now() where id = m.id;
  end if;
  return jsonb_build_object('id', m.id, 'kvitterad', true, 'pausad', (zeus_automerge_paus()).id is not null);
end $$;
revoke all on function zeus_automerge_kvittera(bigint) from public, anon, service_role;
grant execute on function zeus_automerge_kvittera(bigint) to authenticated;

-- Ägarens svar på larmfrågan (ja eller nej, med besvarad_at) är att en människa har tittat. Ett ja eller nej utan
-- besvarad_at räknas inte (239 gör zeus_agarbeslut_svara till enda vägen). Det häver inte pausen ensamt: main ska
-- också vara grön igen.
create or replace function zeus_automerge_larm_svar()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update zeus_automerge set kvitterad_at = now() where larm_fraga = new.id and kvitterad_at is null;
  return null;
end $$;
revoke all on function zeus_automerge_larm_svar() from public, anon, authenticated, service_role;
-- TODO (P3-1, uppföljning efter 239 i drift): varje människo-ja eller -nej som auto-mergen litar på ska kräva
-- besvarad_via = 'svara', alltså ett svar via zeus_agarbeslut_svara. I dag är det bara kvitteringen här (triggerns
-- villkor); zeus_sjalv_mergad (211, kopierad ovan) litar på ett ja som zeus_automerge_besluta själv har satt. Görs
-- i en egen migration efter 239. Obs: även besvarad_via går att förfalska med direkt SQL eller med falska claims
-- (request.jwt.claims) tills spärren på session_user = 'authenticator' finns (pågår i #557).
drop trigger if exists zeus_automerge_larm_svar on zeus_agarbeslut;
create trigger zeus_automerge_larm_svar after update of status on zeus_agarbeslut
  for each row when (new.fragat_av = 'automerge' and new.status in ('ja', 'nej') and old.status = 'vantar'
                     and new.besvarad_at is not null)
  execute function zeus_automerge_larm_svar();

-- ================================================================ 5. texten på ordern

-- 211:s zeus_sjalv_mergad, kopierad i sin helhet. Enda ändringen: utfallet säger "Zeus mergade" när mergen är en
-- auto-merge (en rad i zeus_automerge med status mergad för samma fråga och granskade head), annars som förut
-- "Ägaren mergade". Villkoren (ägarens ja, exakt den granskade headen) och spärren zeus_byggorder_sjalv_guard är
-- oförändrade. Verkställaren rapporterar auto-mergen (zeus_automerge_mergad) före zeus_sjalv_mergad.
create or replace function zeus_sjalv_mergad(p_order uuid, p_sha text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o zeus_byggorder;
  s zeus_sjalvbygge_pr;
  v_svar text;
  v_nasta uuid;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara verkställaren rapporterar en merge';
  end if;
  if p_sha is null or p_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 tecken hex';
  end if;
  select * into o from zeus_byggorder where id = p_order for update;
  if o.id is null then
    raise exception 'zeus_spärr: ordern finns inte';
  end if;
  if not exists (select 1 from zeus_projekt_infra i where i.project_id = o.project_id and i.sjalv
                   and i.repo = 'Carneteg/Project-Zeus') then
    raise exception 'zeus_spärr: ordern hör inte till Zeus egen cell';
  end if;
  -- Samma merge rapporterad igen (verkställaren körde om efter ett avbrott): ingenting ändras.
  if o.status = 'godkand' and o.verifierad_sha = p_sha then
    return jsonb_build_object('status', 'godkand', 'verifierad_sha', o.verifierad_sha, 'redan', true);
  end if;
  if o.status <> 'granskas' then
    raise exception 'zeus_spärr: ordern granskas inte (%)', o.status;
  end if;
  select x.* into s from zeus_sjalvbygge_pr x where x.order_id = o.id order by x.id desc limit 1;
  select a.status into v_svar from zeus_agarbeslut a where a.id = s.agarbeslut_id;
  if s.id is null or v_svar is distinct from 'ja' then
    raise exception 'zeus_spärr: ägaren har inte sagt ja till merge av ordern';
  end if;
  if s.head_sha <> p_sha then
    raise exception 'zeus_spärr: den mergade headen är inte den som granskades';
  end if;
  perform set_config('zeus.byggorder_fn', '1', true);
  perform set_config('zeus.sjalv_mergad_fn', '1', true);
  update zeus_byggorder
     set status = 'godkand', pr_nummer = s.pr_nummer, head_sha = p_sha, uppdaterad_at = now(),
         utfall = left(case when exists (select 1 from zeus_automerge m where m.order_id = o.id and m.fraga_id = s.agarbeslut_id
                                           and m.granskad_head = p_sha and m.status = 'mergad')
                            then 'Zeus mergade' else 'Ägaren mergade' end
                       || ' PR #' || s.pr_nummer || ' efter grön CI på ' || left(p_sha, 7) || '. '
                       || coalesce(o.utfall, ''), 2000)
   where id = o.id;
  perform set_config('zeus.sjalv_mergad_fn', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  v_nasta := zeus_byggorder_nasta(o.project_id);
  return jsonb_build_object('status', 'godkand',
                            'verifierad_sha', (select verifierad_sha from zeus_byggorder where id = o.id),
                            'nasta_order', v_nasta);
end $$;
revoke all on function zeus_sjalv_mergad(uuid, text) from public, anon, authenticated;
grant execute on function zeus_sjalv_mergad(uuid, text) to service_role;

-- ================================================================ 6. självtest

-- Testhjälp: ett godkänt försök för headen och växelns logg (byggaren och granskaren) för uppdraget.
create or replace function zeus_testhjalp_automerge_ack(p_task uuid, p_head text, p_bl text, p_bm text, p_gl text, p_gm text)
returns void language plpgsql set search_path = public as $$
declare ws uuid := (select workspace_id from agent_tasks where id = p_task);
begin
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
  values (ws, p_task, 'koda-liten', p_bl, p_bm, 0.01, 'selftest-236-bygg-' || left(p_head, 6)),
         (ws, p_task, 'granska', p_gl, p_gm, 0.01, 'selftest-236-granska-' || left(p_head, 6));
  update zeus_vaxel_log set status = 'klar' where task_id = p_task and trace_id like 'selftest-236-%';
end $$;
revoke all on function zeus_testhjalp_automerge_ack(uuid, text, text, text, text, text) from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_automerge();  Allt rullas tillbaka.
create or replace function zeus_selftest_automerge()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  zc uuid; o uuid; o2 uuid; v_task uuid; v_task2 uuid; v_moln uuid; q uuid; q2 uuid; larm uuid;
  r jsonb; msg text; h text; am bigint; am2 bigint; am3 bigint; rid bigint;
  bl text; bm text; gl text; gm text; g1 text; g2 text;
  sha1 text := repeat('1', 40);
  sha2 text := repeat('2', 40);
  msha text := repeat('3', 40);
  sha4 text := repeat('4', 40);
  sha5 text := repeat('5', 40);
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Prov ett', 'mal', 'En rad i en dokumentfil om auto-merge.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('docs/plan/automerge-prov.md'),
                       'uppskattad_sek', 5),
    jsonb_build_object('nr', 2, 'titel', 'Prov två', 'mal', 'En rad till i samma dokumentfil.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('docs/plan/automerge-prov.md'),
                       'uppskattad_sek', 5));
begin
  begin
    -- Utgångsläge som i 211: Zeus egen cell aktiv med en plan i två delar, molnet på, inga riktiga anrop.
    select i.project_id into zc from zeus_projekt_infra i where i.sjalv;
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where enabled;
    select id into v_moln from agent_workers where name = 'zeus-cloud';
    if v_moln is null then
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud']);
    else
      update agent_workers set enabled = true where id = v_moln;
    end if;
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
    update zeus_installningar set varde = 'false'
     where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet', 'sjalvbygge.pa', 'bygge.planera_auto');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    -- Inga auto-merges från drift påverkar provet (allt rullas tillbaka).
    update zeus_automerge set kvitterad_at = now(), gron_igen_at = now(), gron_igen_sha = repeat('0', 40)
     where main_ci in ('rod', 'saknas');
    update zeus_automerge set main_ci = 'gron' where main_ci = 'vantar';
    update zeus_automerge set status = 'atergang' where status = 'beslutad';
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
    update board_projects set status = 'aktiv' where id = zc;
    r := zeus_byggplan_foresla(zc, delar, 'Selftest 236: två små delar i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 236: modellval.');
    select task_id into v_task from zeus_byggorder where id = o;
    if v_task is null then
      insert into agent_tasks (goal, workspace_id, status) values ('selftest 236 del ett',
        (select id from zeus_workspaces where slug = 'zeus'), 'running') returning id into v_task;
    end if;
    perform zeus_byggorder_starta(o, v_task);
    perform zeus_byggorder_inlamnad(o, 1.5);
    perform set_config('request.jwt.claims', agent_claims, true);
    q := (zeus_sjalv_granskad(o, 4721, sha1, 'Selftest 236: granskaren godkände och CI är grön.') ->> 'fraga')::uuid;
    g1 := 'zeus/s-' || left(o::text, 8) || '-42';

    -- 0. Av från start: automerge.pa är av tills Tobias slår på.
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = standard where nyckel = 'automerge.pa';
    perform set_config('request.jwt.claims', agent_claims, true);
    test := 'automerge.pa är av från start (standard false) och ger hinder';
    ok := (select standard = 'false'::jsonb from zeus_installningar where nyckel = 'automerge.pa')
          and coalesce(zeus_automerge_hinder(q), '') like '%avstängd%';
    detalj := zeus_automerge_hinder(q); return next;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'automerge.pa';
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 1. ACK:en binds till granskningen: utan godkänt försök för headen och utan granskarens svar i växelns logg
    --    nekas den; sedan håller den.
    msg := null;
    if coalesce(zeus_automerge_hinder(q), '') not like 'inget godkänt försök%' then
      msg := 'utan försök: ' || coalesce(zeus_automerge_hinder(q), 'inget hinder');
    end if;
    perform zeus_forsok_logga(v_task, jsonb_build_object('resultat', 'underkand', 'leverantor', bl, 'modell', bm,
      'granskare', gl || '/' || gm, 'head_sha', sha1, 'pr_nummer', 4721, 'minuter', 1, 'fel', 'selftest 236'));
    if coalesce(zeus_automerge_hinder(q), '') not like 'inget godkänt försök%' then
      msg := coalesce(msg || '; ', '') || 'underkänt försök godtogs';
    end if;
    perform set_config('request.jwt.claims', '', true);
    update zeus_forsok set skapad_at = now() - interval '2 hours' where task_id = v_task;   -- ett tidigare försök
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_forsok_logga(v_task, jsonb_build_object('resultat', 'godkand', 'leverantor', bl, 'modell', bm,
      'granskare', gl || '/' || gm, 'head_sha', sha1, 'pr_nummer', 4721, 'minuter', 1));
    if coalesce(zeus_automerge_hinder(q), '') not like 'växelns logg har inget svar%' then
      msg := coalesce(msg || '; ', '') || 'utan växellogg: ' || coalesce(zeus_automerge_hinder(q), 'inget hinder');
    end if;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_testhjalp_automerge_ack(v_task, sha1, bl, bm, gl, gm);
    -- Växelns anrop (created_at = now()) ligger efter det godkända försöket: de hör inte till det.
    update zeus_forsok set skapad_at = now() - interval '1 hour' where task_id = v_task and resultat = 'godkand';
    perform set_config('request.jwt.claims', agent_claims, true);
    if coalesce(zeus_automerge_hinder(q), '') not like 'växelns logg har inget svar från granskaren för det godkända%' then
      msg := coalesce(msg || '; ', '') || 'ett svar utanför försökets fönster godtogs: ' || coalesce(zeus_automerge_hinder(q), 'inget');
    end if;
    perform set_config('request.jwt.claims', '', true);
    update zeus_forsok set skapad_at = now() + interval '1 minute' where task_id = v_task and resultat = 'godkand';
    perform set_config('request.jwt.claims', agent_claims, true);
    if zeus_automerge_hinder(q) is not null then msg := coalesce(msg || '; ', '') || 'hinder: ' || zeus_automerge_hinder(q); end if;
    test := 'ACK:en kräver ett godkänt försök för exakt headen och granskarens svar i växelns logg för det försöket';
    ok := msg is null; detalj := msg; return next;

    -- 2. Beslutet: fel gren och en overifierad head nekas; rätt ger ja med "Zeus beslutade", bara en gång.
    msg := null;
    begin
      perform zeus_automerge_besluta(q, sha1, 'zeus/s-00000000-42', 'Selftest 236: fel gren ska nekas.');
      msg := 'fel gren godtogs';
    exception when others then
      if sqlerrm not like '%grenen hör inte till ordern%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_automerge_besluta(q, sha4, g1, 'Selftest 236: overifierad head ska nekas.');
      msg := coalesce(msg || '; ', '') || 'overifierad head godtogs';
    exception when others then
      if sqlerrm not like '%inte verifierad%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    if not exists (select 1 from jsonb_array_elements(zeus_automerge_kandidater()) k
                    where k ->> 'fraga' = q::text and k ->> 'granskad_head' = sha1 and k -> 'hinder' = 'null'::jsonb) then
      msg := coalesce(msg || '; ', '') || 'frågan saknas bland kandidaterna';
    end if;
    am := zeus_automerge_besluta(q, sha1, g1, 'Selftest 236: CI grön på exakt head, ingen C-fil.');
    if not exists (select 1 from zeus_agarbeslut where id = q and status = 'ja' and kommentar like 'Zeus beslutade (BK-A%'
                     and besvarad_at is not null) then
      msg := coalesce(msg || '; ', '') || 'frågan blev inte ja med Zeus beslutade';
    end if;
    begin
      perform zeus_automerge_besluta(q, sha1, g1, 'Selftest 236: samma fråga två gånger.');
      msg := coalesce(msg || '; ', '') || 'samma fråga kunde beslutas två gånger';
    exception when others then
      if sqlerrm not like '%inte väntande%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'beslutet: fel gren och overifierad head nekas; rätt ger ja ("Zeus beslutade"), bara en gång';
    ok := msg is null; detalj := msg; return next;

    -- 3. Mergen loggas, ordern får "Zeus mergade" och mergevakten (217) larmar inte.
    msg := null;
    r := zeus_automerge_mergad(am, msha);
    perform zeus_sjalv_mergad(o, sha1);
    perform zeus_agarbeslut_verkstall(q, 'verkstalld', 'Selftest 236: mergad av auto-merge.');
    if not exists (select 1 from zeus_sjalvandring where id = (r ->> 'sjalvandring')::bigint and vad = 'merge'
                     and nyckel = 'pr:4721' and till = msha and motivering like 'Zeus beslutade (BK-A)%revert-PR%') then
      msg := 'mergen loggades inte i zeus_sjalvandring';
    end if;
    if not coalesce((zeus_automerge_mergad(am, msha) ->> 'redan')::boolean, false) then
      msg := coalesce(msg || '; ', '') || 'samma merge två gånger var inte en no-op';
    end if;
    if (select status <> 'godkand' or utfall not like 'Zeus mergade PR #4721 %' from zeus_byggorder where id = o) then
      msg := coalesce(msg || '; ', '') || 'ordern blev inte godkänd med "Zeus mergade": '
             || coalesce((select left(utfall, 80) from zeus_byggorder where id = o), 'ingen');
    end if;
    rid := zeus_merge_rapportera(msha, 4721, 'zeus-byggare[bot]');
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = rid;
    perform zeus_merge_vakt();
    if (select via_verkstallare is not true or fraga_id is not null from zeus_merge_rapport where id = rid) then
      msg := coalesce(msg || '; ', '') || 'mergevakten larmade för en auto-merge';
    end if;
    perform set_config('request.jwt.claims', agent_claims, true);
    test := 'auto-merge loggas i zeus_sjalvandring, ordern får "Zeus mergade" och mergevakten (217) larmar inte';
    ok := msg is null; detalj := msg; return next;

    -- Del två: en ny väntande fråga för de negativa fallen.
    o2 := (select id from zeus_byggorder where plan_id = (select plan_id from zeus_byggorder where id = o) and del_nr = 2
            order by created_at desc limit 1);
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 236: modellval del två.');
    select task_id into v_task2 from zeus_byggorder where id = o2;
    if v_task2 is null then
      insert into agent_tasks (goal, workspace_id, status) values ('selftest 236 del två',
        (select workspace_id from agent_tasks where id = v_task), 'running') returning id into v_task2;
    end if;
    perform zeus_byggorder_starta(o2, v_task2);
    perform zeus_byggorder_inlamnad(o2, 1.0);
    perform set_config('request.jwt.claims', agent_claims, true);
    q2 := (zeus_sjalv_granskad(o2, 4722, sha2, 'Selftest 236: granskaren godkände del två.') ->> 'fraga')::uuid;
    g2 := 'zeus/s-' || left(o2::text, 8) || '-43';
    perform zeus_forsok_logga(v_task2, jsonb_build_object('resultat', 'godkand', 'leverantor', bl, 'modell', bm,
      'granskare', gl || '/' || gm, 'head_sha', sha2, 'pr_nummer', 4722, 'minuter', 1));
    perform set_config('request.jwt.claims', '', true);
    perform zeus_testhjalp_automerge_ack(v_task2, sha2, bl, bm, gl, gm);
    update zeus_forsok set skapad_at = now() + interval '1 minute' where task_id = v_task2;
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 4. En i taget: en merge vars CI på main inte är klar stoppar nästa beslut.
    test := 'en i taget: CI på main efter förra auto-mergen väntar, då beslutas ingen ny';
    ok := coalesce(zeus_automerge_hinder(q2), '') like 'väntar på CI på main efter PR #4721%';
    detalj := zeus_automerge_hinder(q2); return next;
    perform set_config('request.jwt.claims', '', true);
    update zeus_automerge set main_ci = 'gron' where id = am;     -- för fallen 5–9; tillbaka i fall 10
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 5. Samma leverantör: på ordern, utan granskare, eller i växelns logg (den som faktiskt svarade).
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set granskare_leverantor = upper(bygg_leverantor) where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      if coalesce(zeus_automerge_hinder(q2), '') not like '%samma leverantör%' then
        msg := 'samma leverantör på ordern gav inget hinder: ' || coalesce(zeus_automerge_hinder(q2), 'inget');
      end if;
      begin
        perform zeus_automerge_besluta(q2, sha2, g2, 'Selftest 236: ska nekas.');
        msg := coalesce(msg || '; ', '') || 'beslutet godtogs med samma leverantör';
      exception when others then
        if sqlerrm not like '%samma leverantör%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set granskare_leverantor = null where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      if coalesce(zeus_automerge_hinder(q2), '') not like '%leverantör saknas%' then
        msg := coalesce(msg || '; ', '') || 'saknad granskare gav inget hinder';
      end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    begin
      perform set_config('request.jwt.claims', '', true);
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek, trace_id)
      values ((select workspace_id from agent_tasks where id = v_task2), v_task2, 'granska', bl, bm, 0.01, 'selftest-236-samma');
      update zeus_vaxel_log set status = 'klar' where trace_id = 'selftest-236-samma';
      perform set_config('request.jwt.claims', agent_claims, true);
      if coalesce(zeus_automerge_hinder(q2), '') not like 'växelns logg visar%' then
        msg := coalesce(msg || '; ', '') || 'granskarens svar från byggarens leverantör gav inget hinder';
      end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    test := 'samma leverantör på ordern, i växelns logg eller utan granskare: hinder, inget beslut';
    ok := msg is null and zeus_automerge_hinder(q2) is null; detalj := coalesce(msg, zeus_automerge_hinder(q2)); return next;

    -- 6. En skyddsregel (F36) slog till för ordern: hinder.
    msg := null;
    begin
      insert into zeus_skyddsbrott (regel, project_id, order_id, plats, utfall)
      values ('prov236', zc, o2, 'output', 'varna');
      if coalesce(zeus_automerge_hinder(q2), '') not like 'skyddsregeln prov236%' then
        msg := 'skyddsbrottet gav inget hinder';
      end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'en träff på en skyddsregel (F36) för ordern: hinder';
    ok := msg is null; detalj := msg; return next;

    -- 7. Nödstoppet eller automerge.pa av: hinder.
    msg := null;
    begin
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      perform set_config('request.jwt.claims', agent_claims, true);
      if coalesce(zeus_automerge_hinder(q2), '') <> 'nödstoppet är på' then msg := 'nödstoppet gav inget hinder'; end if;
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      update zeus_installningar set varde = 'false' where nyckel = 'automerge.pa';
      perform set_config('request.jwt.claims', agent_claims, true);
      if coalesce(zeus_automerge_hinder(q2), '') not like '%avstängd%' then msg := coalesce(msg || '; ', '') || 'automerge.pa av gav inget hinder'; end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    test := 'nödstoppet på eller automerge.pa av: hinder';
    ok := msg is null and zeus_automerge_hinder(q2) is null; detalj := coalesce(msg, zeus_automerge_hinder(q2)); return next;

    -- 8. Bara service_role beslutar och prövar.
    msg := null;
    foreach h in array array[owner_claims, '{"role":"anon"}'] loop
      perform set_config('request.jwt.claims', h, true);
      begin
        perform zeus_automerge_besluta(q2, sha2, g2, 'Selftest 236: ska nekas för fel roll.');
        msg := coalesce(msg || '; ', '') || 'beslutet godtogs med ' || h;
      exception when others then
        if sqlerrm not like '%bara verkställaren%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
      begin
        perform zeus_automerge_verifierad_head(q2, sha4);
        msg := coalesce(msg || '; ', '') || 'en head verifierades med ' || h;
      exception when others then null;
      end;
    end loop;
    perform set_config('request.jwt.claims', agent_claims, true);
    if has_function_privilege('authenticated', 'zeus_automerge_besluta(uuid,text,text,text)', 'execute')
       or has_function_privilege('anon', 'zeus_automerge_hinder(uuid)', 'execute')
       or has_table_privilege('service_role', 'zeus_automerge', 'insert')
       or has_table_privilege('service_role', 'zeus_automerge', 'update')
       or has_table_privilege('service_role', 'zeus_automerge_head', 'insert')
       or has_function_privilege('service_role', 'zeus_automerge_kvittera(bigint)', 'execute') then
      msg := coalesce(msg || '; ', '') || 'en roll har för stora rättigheter';
    end if;
    test := 'bara verkställaren (service_role) beslutar; ingen roll skriver zeus_automerge direkt';
    ok := msg is null; detalj := msg; return next;

    -- 9. En verifierad head (main intagen) kan beslutas; en merge som inte gick återgår och ett beslut stoppar nästa.
    msg := null;
    perform zeus_automerge_verifierad_head(q2, sha4);
    am2 := zeus_automerge_besluta(q2, sha4, g2, 'Selftest 236: verifierad head med main intagen.');
    if (select head_sha from zeus_automerge where id = am2) <> sha4 then msg := 'den verifierade headen sparades inte'; end if;
    perform zeus_automerge_atergang(am2, 'GitHub nekade mergen (prov)');
    if (select status from zeus_agarbeslut where id = q2) <> 'vantar'
       or (select status from zeus_automerge where id = am2) <> 'atergang'
       or zeus_automerge_hinder(q2) is not null then
      msg := coalesce(msg || '; ', '') || 'frågan blev inte väntande igen';
    end if;
    begin
      perform zeus_automerge_mergad(am2, msha);
      msg := coalesce(msg || '; ', '') || 'ett återgånget beslut kunde rapporteras som mergat';
    exception when others then null;
    end;
    am2 := zeus_automerge_besluta(q2, sha2, g2, 'Selftest 236: beslut som håller nästa.');
    -- Hindret för en annan fråga: q2:s beslut är varken mergat eller återgånget.
    if coalesce(zeus_automerge_hinder(gen_random_uuid()), '') not like 'ett annat beslut (PR #4722)%' then
      msg := coalesce(msg || '; ', '') || 'ett öppet beslut stoppade inte nästa: '
             || coalesce(zeus_automerge_hinder(gen_random_uuid()), 'inget');
    end if;
    perform zeus_automerge_atergang(am2, 'prov: tillbaka');
    test := 'verifierad head kan beslutas; nekad merge återgår; ett öppet beslut stoppar nästa';
    ok := msg is null; detalj := msg; return next;

    -- 10. Röd main: pausen sätts även när texten har många rader; ett nej häver den inte, bara nej och grön main.
    msg := null;
    perform set_config('request.jwt.claims', '', true);
    update zeus_automerge set main_ci = 'vantar' where id = am;
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_automerge_main_ci(am, 'rod', 999236,
           'rad 1' || chr(10) || 'rad 2' || chr(10) || 'rad 3' || chr(10) || 'rad 4' || chr(10) || 'rad 5'
           || chr(10) || 'rad 6' || chr(10) || repeat('x', 5000));
    larm := (r ->> 'fraga')::uuid;
    if larm is null or not exists (select 1 from zeus_agarbeslut where id = larm and typ = 'merge_pr' and pr_nummer = 999236
                                     and fragat_av = 'automerge' and status = 'vantar' and length(forklaring) < 1000) then
      msg := 'revert-PR:en fick ingen fråga merge_pr: ' || coalesce(r ->> 'fragefel', '');
    end if;
    if coalesce(zeus_automerge_hinder(q2), '') not like 'auto-merge är pausad%' then
      msg := coalesce(msg || '; ', '') || 'auto-merge pausades inte';
    end if;
    begin
      perform zeus_automerge_kvittera(am);
      msg := coalesce(msg || '; ', '') || 'verkställaren kunde kvittera pausen';
    exception when others then null;
    end;
    -- Ett nej utan besvarad_at (inte via zeus_agarbeslut_svara) räknas inte som att en människa har tittat.
    begin
      perform set_config('request.jwt.claims', '', true);
      update zeus_agarbeslut set status = 'nej' where id = larm;
      if (select kvitterad_at from zeus_automerge where id = am) is not null then
        msg := coalesce(msg || '; ', '') || 'ett nej utan besvarad_at kvitterade';
      end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_agarbeslut_svara(larm, 'nej', 'Claude rättar main.');
    perform set_config('request.jwt.claims', agent_claims, true);
    if coalesce(zeus_automerge_hinder(q2), '') not like '%main är inte grön igen%' then
      msg := coalesce(msg || '; ', '') || 'ett nej hävde pausen: ' || coalesce(zeus_automerge_hinder(q2), 'inget hinder');
    end if;
    begin
      perform zeus_automerge_gron_igen(am, msha);
      msg := coalesce(msg || '; ', '') || 'grön på samma commit som mergen godtogs';
    exception when others then null;
    end;
    perform zeus_automerge_gron_igen(am, sha5);
    if zeus_automerge_hinder(q2) is not null then
      msg := coalesce(msg || '; ', '') || 'pausen hävdes inte när main var grön igen: ' || zeus_automerge_hinder(q2);
    end if;
    test := 'röd main: fråga trots många rader, ett nej häver inte pausen, bara svar och grön main';
    ok := msg is null; detalj := msg; return next;

    -- 11. Frågan går inte att skapa (en öppen fråga om samma revert-PR finns): pausen sätts ändå.
    msg := null;
    perform zeus_agarbeslut_skapa('merge_pr', 'Prov 236 öppen', 'Självtest: en öppen fråga om revert-PR:en.',
                                  'PR:en mergas när CI är grön.', 'PR:en lämnas öppen.', 999237);
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_automerge (fraga_id, order_id, pr_nummer, granskad_head, head_sha, bygg_leverantor,
                                granskare_leverantor, motivering, status, merge_sha, main_ci, mergad_at)
    values (q2, o2, 4722, sha2, sha2, bl, gl, 'Selftest 236: mergad för fall 11.', 'mergad', sha4, 'vantar', now())
    returning id into am3;
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_automerge_main_ci(am3, 'rod', 999237, 'Röd på main.');
    if r ->> 'fraga' is not null or coalesce(r ->> 'fragefel', '') = '' then
      msg := 'frågan skapades eller felet syns inte: ' || r::text;
    end if;
    if (select main_ci from zeus_automerge where id = am3) <> 'rod'
       or coalesce(zeus_automerge_hinder(gen_random_uuid()), '') not like 'auto-merge är pausad%PR #4722%' then
      msg := coalesce(msg || '; ', '') || 'pausen sattes inte när frågan inte gick att skapa';
    end if;
    test := 'frågan kan inte skapas: pausen sätts ändå';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.sjalv_mergad_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_automerge() from public, anon, authenticated;
grant execute on function zeus_selftest_automerge() to service_role;
