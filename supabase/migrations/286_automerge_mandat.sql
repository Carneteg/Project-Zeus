-- 286: verkställaren mergar en självbyggd PR inom mandat (#556, ombyggd efter #681). Tobias 2026-11-11: "ja, ta
-- över dem, granskare är codex" och valet "Bygg om enligt #681". Ersätter den parkerade 236 (aldrig i drift).
--
-- Varför ombyggd: 236 använde ACK från en annan AI-leverantör som kvalitetsbevis. Enligt ägarbeslutet #681 (274) är
-- ett AI-utlåtande aldrig ett kvalitetskvitto. 253 har sedan dess infört rätt grind för en verkställare: rutinmandatet
-- (zeus_mandat, åtgärden merge) och leveranskvittot (zeus_leveranskvitto), som mergevakten känner igen.
--
-- Zeus mergar en självbyggd PR (211) utan ägarens klick bara när allt håller:
--   databasen (zeus_automerge_hinder, prövas igen i samma transaktion som beslutet):
--     nödstoppet av; ett aktivt mandat med BÅDE åtgärden automerge och merge (zeus_automerge_mandat(), som bara
--     Tobias sätter och återkallar). Rutinmandatet från 253 har merge men inte automerge, så det räcker inte: inget
--     mergas automatiskt förrän Tobias ger ett nytt mandat med automerge (granskningen 2026-11-11 av driften: mandat 1
--     har merge sedan 2026-11-07);
--     auto-merge inte pausad; en i taget; frågan är en väntande merge_pr från självbygget; ordern hör till Zeus egen
--     cell och granskas; ingen skyddsregel (F36) har slagit till för ordern.
--   beslutet (zeus_automerge_besluta):
--     ett kvalitetskvitto enligt #681 för exakt headen (zeus_kvalitet_giltig), byggt av verkställaren ur CI på samma
--     head (scripts/kvalitet.fran_ci, aldrig ett AI-utlåtande); riskklassen högst automerge.max_risk (standard lag,
--     som i dag bara är dokument) och aldrig kritisk; headen är den granskade eller verifierad som den med main
--     intagen; grenen är zeus/s-<orderns första 8 tecken>-<körning>. Ett leveranskvitto registreras för headen
--     (zeus_leveranskvitto_registrera: mandatet, grön CI, tom C-lista; byggarens och granskarens leverantör står där
--     som spårbarhet, inte som kvalitetsbevis).
--   GitHub-delen (scripts/auto_merge.py): inga filer i C-listan och inga migrationer, grön obligatorisk CI på exakt
--     head, mergeable, squash.
-- Frågan blir status ja med kommentaren "Zeus beslutade inom mandat". Ägarens svar (svar, svar_av, 253) skrivs inte:
-- det sparas bara när ägaren själv svarar.
--
-- Efter mergen: zeus_automerge_mergad loggar i zeus_sjalvandring och sätter mergens sha på leveranskvittot, så att
-- mergevakten (253/274/277) ser en merge med kvitto och inte larmar. Blir CI på main röd (eller kommer ingen inom två
-- timmar) pausas auto-merge (zeus_automerge_main_ci): med en revert-PR blir det en fråga merge_pr till ägaren (253:
-- ägaråtgärd), annars en informationsfråga som routningen kan göra till ett ärende. Pausen hävs när en människa har
-- tittat (svar på frågan eller zeus_automerge_kvittera) och main är grön igen på en senare commit.
--
-- Funktioner som ersätts, kopierade ur sin senaste definition med ändringen märkt 286:
--   zeus_sjalv_mergad (229): utfallet säger "Zeus mergade" efter en auto-merge, annars som förut "Ägaren mergade".
-- Inställningar: automerge.max_risk (text, lag, medel eller hog). Den ändras bara av Tobias (C-listan).
-- zeus_sjalvandring_vad_check får 'automerge'; värdena som finns behålls (mönstret från 243, 253, 261 och 264).
-- Inga befintliga rader ändras eller tas bort. Kör: select * from zeus_selftest_automerge_286();
-- Driftordning: kräver 211, 229, 253 och 274.

do $ordning$
begin
  if to_regprocedure('public.zeus_mandat_aktivt(text,uuid)') is null
     or to_regprocedure('public.zeus_leveranskvitto_registrera(jsonb)') is null
     or to_regprocedure('public.zeus_kvalitet_giltig(jsonb,text)') is null
     or to_regprocedure('public.zeus_byggorder_budget_las(uuid)') is null
     or to_regclass('public.zeus_sjalvbygge_pr') is null
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check') then
    raise exception '286 kräver 211, 229, 253 och 274';
  end if;
end $ordning$;

-- ================================================================ 1. logg och inställning

do $vad$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_sjalvandring_vad_check' and c.conrelid = 'zeus_sjalvandring'::regclass;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(coalesce(v_def, ''), '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 or not ('autonomi' = any (v_vals)) or not ('merge' = any (v_vals)) then
    raise exception '286: zeus_sjalvandring_vad_check har oväntad form: %', v_def;
  end if;
  if 'automerge' = any (v_vals) then
    return;
  end if;
  v_vals := v_vals || 'automerge'::text;
  execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
  execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $vad$;

-- Åtgärden automerge i mandatet (253), till de åtgärder som finns när 286 körs (som vad-villkoret ovan).
do $atgard$
declare
  v_def text;
  v_vals text[];
begin
  select pg_get_constraintdef(c.oid) into v_def
    from pg_constraint c where c.conname = 'zeus_mandat_atgarder_check' and c.conrelid = 'zeus_mandat'::regclass;
  select array_agg(m[1] order by n) into v_vals
    from regexp_matches(coalesce(v_def, ''), '''([a-z_]+)''', 'g') with ordinality as x(m, n);
  if coalesce(array_length(v_vals, 1), 0) < 5 or not ('merge' = any (v_vals)) then
    raise exception '286: zeus_mandat_atgarder_check har oväntad form: %', v_def;
  end if;
  if 'automerge' = any (v_vals) then
    return;
  end if;
  v_vals := v_vals || 'automerge'::text;
  execute 'alter table zeus_mandat drop constraint zeus_mandat_atgarder_check';
  execute format('alter table zeus_mandat add constraint zeus_mandat_atgarder_check check (cardinality(atgarder) >= 1 '
                 || 'and atgarder <@ array[%s]::text[])',
                 (select string_agg(quote_literal(v), ', ' order by n) from unnest(v_vals) with ordinality as y(v, n)));
end $atgard$;

-- Mandatet för auto-merge: det senaste giltiga mandatet med både automerge och merge (merge behövs för 253:s
-- leveranskvitto). Rutinmandatet (bara merge) räcker inte.
create or replace function zeus_automerge_mandat()
returns bigint language sql stable security definer set search_path = public as $$
  select m.id from zeus_mandat m
   where zeus_mandat_giltigt(m.id, 'automerge') and zeus_mandat_giltigt(m.id, 'merge')
   order by m.id desc limit 1
$$;
revoke all on function zeus_automerge_mandat() from public, anon, authenticated, service_role;

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('automerge.max_risk', '"lag"', '"lag"', 'text', null, null, '^(lag|medel|hog)$', null,
   'Högsta kvalitetsrisk (#681) som Zeus mergar själv inom mandatet (286). lag = bara dokument. medel och hog kräver Tobias beslut; kritisk mergas aldrig automatiskt.')
on conflict (nyckel) do nothing;

create table if not exists zeus_automerge (
  id bigint generated always as identity primary key,
  fraga_id uuid not null references zeus_agarbeslut(id),
  order_id uuid not null references zeus_byggorder(id),
  pr_nummer int not null check (pr_nummer > 0),
  granskad_head text not null check (granskad_head ~ '^[0-9a-f]{40}$'),
  head_sha text not null check (head_sha ~ '^[0-9a-f]{40}$'),
  mandat_id bigint not null references zeus_mandat(id),
  kvitto_id bigint not null references zeus_leveranskvitto(id),
  kvalitet jsonb not null check (jsonb_typeof(kvalitet) = 'object' and octet_length(kvalitet::text) <= 12000),
  riskklass text not null check (riskklass in ('lag', 'medel', 'hog')),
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

-- Heads som grinden själv har verifierat som den granskade headen med main intagen (Gren.verifiera).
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

-- Pausad: en auto-merge gav röd (eller ingen) CI på main, och antingen har ingen människa tittat eller så är main
-- inte grön igen på en senare commit. Båda krävs för att pausen ska hävas.
create or replace function zeus_automerge_paus()
returns zeus_automerge language sql stable security definer set search_path = public, pg_temp as $$
  select * from zeus_automerge where main_ci in ('rod', 'saknas') and (kvitterad_at is null or gron_igen_at is null)
   order by id limit 1
$$;
revoke all on function zeus_automerge_paus() from public, anon, authenticated, service_role;

create or replace function zeus_automerge_max_risk()
returns text language sql stable security definer set search_path = public, pg_temp as $$
  select case when v in ('lag', 'medel', 'hog') then v else 'lag' end
    from (select coalesce(zeus_installning('automerge.max_risk') #>> '{}', 'lag') as v) x
$$;
revoke all on function zeus_automerge_max_risk() from public, anon, authenticated, service_role;

create or replace function zeus_automerge_hinder(p_fraga uuid)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  a zeus_agarbeslut;
  s zeus_sjalvbygge_pr;
  o zeus_byggorder;
  p zeus_automerge;
  v_regel text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren prövar auto-merge';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'nödstoppet är på';
  end if;
  if zeus_automerge_mandat() is null then
    return 'inget aktivt mandat för automerge (Tobias sätter det med zeus_mandat_satt; rutinmandatet räcker inte)';
  end if;
  p := zeus_automerge_paus();
  if p.id is not null then
    return 'auto-merge är pausad: main blev ' || case p.main_ci when 'rod' then 'röd' else 'utan CI' end
           || ' efter PR #' || p.pr_nummer || '; '
           || case when p.kvitterad_at is null then 'ingen människa har tittat' else 'main är inte grön igen' end;
  end if;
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
    return 'ingen PR är registrerad för frågan';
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
    return 'registreringen gäller en annan PR';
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
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren läser kandidaterna';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'fraga', a.id, 'pr_nummer', a.pr_nummer, 'granskad_head', s.head_sha, 'order_id', s.order_id,
             'bygg_leverantor', o.bygg_leverantor, 'bygg_modell', o.bygg_modell,
             'granskare_leverantor', o.granskare_leverantor, 'granskare_modell', o.granskare_modell,
             'hinder', zeus_automerge_hinder(a.id)) order by a.skapad_at)
      from zeus_agarbeslut a
      join zeus_sjalvbygge_pr s on s.agarbeslut_id = a.id
      join zeus_byggorder o on o.id = s.order_id
     where a.typ = 'merge_pr' and a.status = 'vantar' and a.fragat_av = 'sjalvbygge'), '[]'::jsonb);
end $$;
revoke all on function zeus_automerge_kandidater() from public, anon, authenticated;
grant execute on function zeus_automerge_kandidater() to service_role;

-- Läget för hela körningen: mandat, nödstopp, riskgräns, paus och auto-merges som väntar på CI på main eller mergen.
create or replace function zeus_automerge_lage()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare p zeus_automerge;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara verkställaren läser läget';
  end if;
  p := zeus_automerge_paus();
  return jsonb_build_object(
    'mandat', zeus_automerge_mandat(),
    'max_risk', zeus_automerge_max_risk(),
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
                                                               'granskad_head', m.granskad_head, 'head_sha', m.head_sha)
                                            order by m.id)
                             from zeus_automerge m where m.status = 'beslutad'), '[]'::jsonb));
end $$;
revoke all on function zeus_automerge_lage() from public, anon, authenticated;
grant execute on function zeus_automerge_lage() to service_role;

-- ================================================================ 3. beslutet och mergen

-- p_kvalitet: kvalitetskvittot enligt #681 för p_head, byggt av verkställaren ur CI på samma head
-- (scripts/kvalitet.fran_ci med C-listan som skyddade sökvägar). p_filer: PR:ens filer, som står i leveranskvittot.
create or replace function zeus_automerge_besluta(p_fraga uuid, p_head text, p_gren text, p_kvalitet jsonb,
                                                  p_filer text[], p_motivering text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a zeus_agarbeslut;
  s zeus_sjalvbygge_pr;
  o zeus_byggorder;
  v_hinder text;
  v_motiv text := btrim(regexp_replace(coalesce(p_motivering, ''), '\s+', ' ', 'g'));
  v_mandat bigint;
  v_risk text := p_kvalitet ->> 'riskklass';
  v_max text;
  v_kvitto bigint;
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
  if p_filer is null or cardinality(p_filer) = 0 or cardinality(p_filer) > 3000 then
    raise exception 'zeus_spärr: auto-merge nekas: PR:ens filer saknas';
  end if;
  select * into a from zeus_agarbeslut where id = p_fraga for update;
  v_hinder := zeus_automerge_hinder(p_fraga);
  if v_hinder is not null then
    raise exception 'zeus_spärr: auto-merge nekas: %', v_hinder;
  end if;
  -- #681: kvaliteten kommer från ett versionsbundet kvitto för exakt headen, aldrig från ett AI-utlåtande.
  if not coalesce(zeus_kvalitet_giltig(p_kvalitet, p_head), false) then
    raise exception 'zeus_spärr: auto-merge nekas: kvalitetskvittot (#681) gäller inte för headen %', left(p_head, 7);
  end if;
  v_max := zeus_automerge_max_risk();
  if v_risk is null or v_risk = 'kritisk'
     or array_position(array['lag', 'medel', 'hog'], v_risk) > array_position(array['lag', 'medel', 'hog'], v_max) then
    raise exception 'zeus_spärr: auto-merge nekas: riskklassen % är över gränsen % (automerge.max_risk)',
                    coalesce(v_risk, 'okänd'), v_max;
  end if;
  select * into s from zeus_sjalvbygge_pr where agarbeslut_id = a.id;
  select * into o from zeus_byggorder where id = s.order_id;
  if p_head <> s.head_sha and not exists (select 1 from zeus_automerge_head h where h.fraga_id = a.id
                                            and h.granskad_head = s.head_sha and h.head_sha = p_head) then
    raise exception 'zeus_spärr: auto-merge nekas: headen % är inte den granskade och inte verifierad', left(p_head, 7);
  end if;
  if p_gren is null or p_gren !~ ('^zeus/s-' || left(o.id::text, 8) || '-[1-9][0-9]{0,19}$') then
    raise exception 'zeus_spärr: auto-merge nekas: grenen hör inte till ordern';
  end if;
  v_mandat := zeus_automerge_mandat();
  -- Leveranskvittot (253): mandatet, grön CI och tom C-lista för exakt headen. Leverantörerna är spårbarhet.
  v_kvitto := zeus_leveranskvitto_registrera(jsonb_build_object(
    'repo', 'Carneteg/Project-Zeus', 'pr_nummer', a.pr_nummer, 'head_sha', p_head, 'atgard', 'merge',
    'byggare_leverantor', lower(btrim(coalesce(o.bygg_leverantor, ''))), 'byggare_modell', o.bygg_modell,
    'granskare_leverantor', lower(btrim(coalesce(o.granskare_leverantor, ''))), 'granskare_modell', o.granskare_modell,
    'ci_slutsats', 'gron', 'ci_sha', p_head, 'granskning_sha', p_head,
    'policy_version', '286 automerge inom mandat; kvalitet ' || coalesce(p_kvalitet ->> 'policy_version', '?'),
    'mandat_id', v_mandat, 'filer', to_jsonb(p_filer), 'c_lista', '[]'::jsonb));
  insert into zeus_automerge (fraga_id, order_id, pr_nummer, granskad_head, head_sha, mandat_id, kvitto_id, kvalitet,
                              riskklass, motivering)
  values (a.id, o.id, a.pr_nummer, s.head_sha, p_head, v_mandat, v_kvitto, p_kvalitet, v_risk, v_motiv)
  returning id into v_id;
  -- Ägarens svar (svar, svar_av) skrivs inte: 253:s trigger sparar det bara när ägaren själv svarar.
  update zeus_agarbeslut
     set status = 'ja', besvarad_at = now(),
         kommentar = left('Zeus beslutade inom mandat ' || v_mandat || ' (286, risk ' || v_risk || '): ' || v_motiv, 1000)
   where id = a.id;
  return v_id;
end $$;
revoke all on function zeus_automerge_besluta(uuid, text, text, jsonb, text[], text) from public, anon, authenticated;
grant execute on function zeus_automerge_besluta(uuid, text, text, jsonb, text[], text) to service_role;

create or replace function zeus_automerge_verifierad_head(p_fraga uuid, p_head text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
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
    raise exception 'zeus_spärr: ingen PR är registrerad för frågan';
  end if;
  insert into zeus_automerge_head (fraga_id, granskad_head, head_sha) values (p_fraga, s.head_sha, p_head)
  on conflict do nothing;
end $$;
revoke all on function zeus_automerge_verifierad_head(uuid, text) from public, anon, authenticated;
grant execute on function zeus_automerge_verifierad_head(uuid, text) to service_role;

-- Mergen gick inte (GitHub nekade, headen ändrades): frågan blir väntande igen och kan prövas vid nästa körning.
create or replace function zeus_automerge_atergang(p_id bigint, p_orsak text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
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
   where id = m.fraga_id and status = 'ja' and svar is null;
  update zeus_automerge set status = 'atergang', orsak = left(coalesce(nullif(btrim(p_orsak), ''), 'okänd orsak'), 2000)
   where id = m.id;
end $$;
revoke all on function zeus_automerge_atergang(bigint, text) from public, anon, authenticated;
grant execute on function zeus_automerge_atergang(bigint, text) to service_role;

create or replace function zeus_automerge_mergad(p_id bigint, p_merge_sha text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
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
  -- Mergens sha på leveranskvittot: mergevakten (zeus_leveranskvitto_for_merge) känner då igen mergen.
  perform zeus_leveranskvitto_registrera(jsonb_build_object('repo', 'Carneteg/Project-Zeus', 'pr_nummer', m.pr_nummer,
                                                            'head_sha', m.head_sha, 'merge_sha', p_merge_sha));
  select project_id into v_projekt from zeus_byggorder where id = m.order_id;
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('merge', v_projekt, 'pr:' || m.pr_nummer, m.head_sha, p_merge_sha,
          left('Zeus beslutade inom mandat ' || m.mandat_id || ': PR #' || m.pr_nummer || ' squash-mergad som '
               || left(p_merge_sha, 7) || ' efter grön CI och kvalitetskvitto (#681, risk ' || m.riskklass || ') på '
               || left(m.head_sha, 7) || '. ' || m.motivering
               || ' Ångras med en revert-PR av ' || left(p_merge_sha, 7) || '.', 2000),
          jsonb_build_object('pr_nummer', m.pr_nummer, 'fraga', m.fraga_id, 'order_id', m.order_id,
                             'granskad_head', m.granskad_head, 'head_sha', m.head_sha, 'merge_sha', p_merge_sha,
                             'mandat_id', m.mandat_id, 'kvitto_id', m.kvitto_id, 'riskklass', m.riskklass,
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
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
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
      'forklaring', left('Zeus mergade PR #' || m.pr_nummer || ' (' || left(m.merge_sha, 7) || ') inom mandat, och CI på main blev röd.'
                         || chr(10) || 'Revert-PR #' || p_revert_pr || ' tar bort ändringen. Auto-merge är pausad tills du har svarat.'
                         || case when v_text <> '' then chr(10) || v_text else '' end, 4000),
      'vid_ja', 'PR #' || p_revert_pr || ' squash-mergas när CI är grön, och auto-merge slås på igen när main är grön.',
      'vid_nej', 'Revert-PR:en lämnas öppen. Main rättas i en egen PR.',
      'rekommendation', 'Ja – merga återställningen om CI är grön på den.',
      'risk', 'Låg. Återställningen är en ny commit på main; historiken ändras inte.',
      'alternativ', jsonb_build_array('Ja: merga återställningen', 'Nej: rätta main i stället')));
  else
    v_fraga := zeus_agarbeslut_skapa_v2(jsonb_build_object(
      'typ', 'ovrigt', 'fragat_av', 'automerge', 'prioritet', 'hog', 'project_id', v_projekt,
      'rubrik', left('Auto-merge pausad efter PR #' || m.pr_nummer || ': ' ||
                     case p_lage when 'rod' then 'main blev röd' else 'ingen CI på main' end, 200),
      'forklaring', left('Zeus mergade PR #' || m.pr_nummer || ' (' || left(m.merge_sha, 7) || ') inom mandat, och CI på main '
                         || case p_lage when 'rod' then 'blev röd' else 'kom inte igång inom två timmar' end
                         || '. Ingen revert-PR kunde skapas automatiskt.'
                         || case when v_text <> '' then chr(10) || v_text else '' end, 4000),
      'vid_ja', 'Känt. Main återställs eller rättas i en egen PR.',
      'vid_nej', 'Ändringen utreds, och en återställning föreslås i en ny fråga.',
      'rekommendation', 'Nej – låt ändringen utredas och en återställning föreslås.',
      'risk', 'Main kan vara röd tills den är rättad. Svaret ändrar inget i koden.',
      'alternativ', jsonb_build_array('Ja: känt', 'Nej: utred')));
  end if;
  if v_fraga is not null then
    update zeus_agarbeslut set lank = 'https://github.com/Carneteg/Project-Zeus/pull/' || coalesce(p_revert_pr, m.pr_nummer)
     where id = v_fraga;
    update zeus_automerge set larm_fraga = v_fraga where id = m.id;
  end if;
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

-- Main är grön igen på en commit efter den röda mergen. Pausen hävs när också en människa har tittat.
create or replace function zeus_automerge_gron_igen(p_id bigint, p_sha text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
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
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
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

-- Ägarens eget svar på larmfrågan (svar satt av 253:s trigger, alltså ägarens session) är att en människa har tittat.
-- Det häver inte pausen ensamt: main ska också vara grön igen.
create or replace function zeus_automerge_larm_svar()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update zeus_automerge set kvitterad_at = now() where larm_fraga = new.id and kvitterad_at is null;
  return null;
end $$;
revoke all on function zeus_automerge_larm_svar() from public, anon, authenticated, service_role;
drop trigger if exists zeus_automerge_larm_svar on zeus_agarbeslut;
create trigger zeus_automerge_larm_svar after update of status on zeus_agarbeslut
  for each row when (new.fragat_av = 'automerge' and new.status in ('ja', 'nej') and old.status = 'vantar'
                     and new.svar is not null)
  execute function zeus_automerge_larm_svar();

-- ================================================================ 5. texten på ordern

-- 229:s zeus_sjalv_mergad, kopierad i sin helhet. Enda ändringen (märkt 286): utfallet säger "Zeus mergade" när
-- mergen är en auto-merge inom mandat, annars som förut "Ägaren mergade". Verkställaren rapporterar auto-mergen
-- (zeus_automerge_mergad) före zeus_sjalv_mergad.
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
  perform zeus_byggorder_budget_las(p_order);  -- 229: budgetlåset före orderns rad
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
         -- 286: "Zeus mergade" efter en auto-merge inom mandat.
         utfall = left(case when exists (select 1 from zeus_automerge m where m.order_id = o.id
                                           and m.fraga_id = s.agarbeslut_id and m.granskad_head = p_sha
                                           and m.status = 'mergad')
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

-- Testhjälp: ett syntetiskt kvalitetskvitto (#681) för en head och en riskklass, alla kontroller satta.
create or replace function zeus_testhjalp_kvalitet_286(p_head text, p_risk text)
returns jsonb language sql immutable set search_path = public, pg_temp as $$
  select jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', p_head, 'riskklass', p_risk,
    'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
                                     'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', true,
                                     'rollback', true),
    'riskdokumentation', 'Syntetiskt underlag för självtest 286; rullas tillbaka.', 'blockerande_fynd', false)
$$;
revoke all on function zeus_testhjalp_kvalitet_286(text, text) from public, anon, authenticated, service_role;

-- Kör: select * from zeus_selftest_automerge_286();  Allt rullas tillbaka. Utgångsläget är 211:s självtest.
create or replace function zeus_selftest_automerge_286()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  zc uuid; o uuid; o2 uuid; v_task uuid; v_task2 uuid; v_moln uuid; q uuid; q2 uuid; larm uuid; v_mandat bigint;
  r jsonb; msg text; h text; am bigint; am2 bigint; g1 text; g2 text;
  bl text; bm text; gl text; gm text;
  sha1 text := repeat('1', 40);
  sha2 text := repeat('2', 40);
  msha text := repeat('3', 40);
  sha4 text := repeat('4', 40);
  sha5 text := repeat('5', 40);
  filer text[] := array['docs/plan/automerge-prov.md'];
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
    update zeus_installningar set varde = standard where nyckel = 'automerge.max_risk';
    -- Inga auto-merges eller mandat från drift påverkar provet (allt rullas tillbaka).
    update zeus_automerge set kvitterad_at = now(), gron_igen_at = now(), gron_igen_sha = repeat('0', 40)
     where main_ci in ('rod', 'saknas');
    update zeus_automerge set main_ci = 'gron' where main_ci = 'vantar';
    update zeus_automerge set status = 'atergang' where status = 'beslutad';
    perform set_config('zeus.mandat_fn', '1', true);
    update zeus_mandat set aterkallad_at = now(), aterkallad_skal = 'självtest 286' where aterkallad_at is null;
    -- Som rutinmandatet i drift (253): merge men inte automerge. Det får aldrig räcka.
    insert into zeus_mandat (namn, atgarder, kontroller, policy_version, beslut_ref, skapad_av)
    values ('Självtest 286 rutin', array['merge', 'migration_icke_destruktiv', 'edge_deploy', 'omstart', 'modellbyte'],
            array['ci'], 'prov-286', 'Självtest 286, som rutinmandatet, rullas tillbaka.', 'självtest');
    perform set_config('zeus.mandat_fn', '', true);
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;
    update board_projects set status = 'aktiv' where id = zc;
    r := zeus_byggplan_foresla(zc, delar, 'Selftest 286: två små delar i Zeus egen kod.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 286: modellval.');
    select task_id into v_task from zeus_byggorder where id = o;
    perform zeus_byggorder_starta(o, v_task);
    perform zeus_byggorder_inlamnad(o, 1.5);
    perform set_config('request.jwt.claims', agent_claims, true);
    q := (zeus_sjalv_granskad(o, 4851, sha1, 'Selftest 286: granskaren godkände och CI är grön.') ->> 'fraga')::uuid;
    g1 := 'zeus/s-' || left(o::text, 8) || '-42';

    -- 0. Med bara rutinmandatet (merge utan automerge): hinder, och inget beslut.
    msg := null;
    if coalesce(zeus_automerge_hinder(q), '') not like 'inget aktivt mandat%' then
      msg := 'utan mandat: ' || coalesce(zeus_automerge_hinder(q), 'inget hinder');
    end if;
    begin
      perform zeus_automerge_besluta(q, sha1, g1, zeus_testhjalp_kvalitet_286(sha1, 'lag'), filer, 'Selftest 286: utan mandat.');
      msg := coalesce(msg || '; ', '') || 'beslutet godtogs utan mandat';
    exception when others then
      if sqlerrm not like '%inget aktivt mandat%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'bara rutinmandatet (merge utan automerge): hinder, inget beslut (inget aktiveras utan Tobias nya mandat)';
    ok := msg is null; detalj := msg; return next;

    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.mandat_fn', '1', true);
    insert into zeus_mandat (namn, atgarder, kontroller, policy_version, beslut_ref, skapad_av)
    values ('Självtest 286', array['merge', 'automerge'], array['ci'], 'prov-286', 'Självtest 286, rullas tillbaka.', 'självtest')
    returning id into v_mandat;
    perform set_config('zeus.mandat_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);

    -- 1. Kvaliteten (#681): kvittot ska gälla exakt headen, risken får inte överstiga gränsen och aldrig vara kritisk.
    msg := null;
    if zeus_automerge_hinder(q) is not null then msg := 'hinder med mandat: ' || zeus_automerge_hinder(q); end if;
    foreach h in array array['fel_head', 'medel', 'hog', 'kritisk', 'utan_tester', 'blockerande'] loop
      begin
        perform zeus_automerge_besluta(q, sha1, g1,
          case h when 'fel_head' then zeus_testhjalp_kvalitet_286(sha2, 'lag')
                 when 'utan_tester' then zeus_testhjalp_kvalitet_286(sha1, 'lag') || '{"kontroller":{"ci":true}}'::jsonb
                 when 'blockerande' then zeus_testhjalp_kvalitet_286(sha1, 'lag') || '{"blockerande_fynd":true}'::jsonb
                 else zeus_testhjalp_kvalitet_286(sha1, h) end,
          filer, 'Selftest 286: ska nekas (' || h || ').');
        msg := coalesce(msg || '; ', '') || h || ' godtogs';
      exception when others then
        if sqlerrm not like '%kvalitetskvittot%' and sqlerrm not like '%riskklassen%' then
          msg := coalesce(msg || '; ', '') || h || ': ' || sqlerrm;
        end if;
      end;
    end loop;
    if exists (select 1 from zeus_agarbeslut where id = q and status <> 'vantar') then
      msg := coalesce(msg || '; ', '') || 'frågan ändrades av ett nekat beslut';
    end if;
    test := 'kvalitetskvittot (#681): fel head, risk över lag, kritisk, saknade tester och blockerande fynd nekas';
    ok := msg is null; detalj := msg; return next;

    -- 2. Beslutet: fel gren och en overifierad head nekas; rätt ger ja ("Zeus beslutade inom mandat"), ett
    --    leveranskvitto och inget ägarsvar, bara en gång.
    msg := null;
    begin
      perform zeus_automerge_besluta(q, sha1, 'zeus/s-00000000-42', zeus_testhjalp_kvalitet_286(sha1, 'lag'), filer, 'Selftest 286: fel gren.');
      msg := 'fel gren godtogs';
    exception when others then
      if sqlerrm not like '%grenen hör inte till ordern%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_automerge_besluta(q, sha4, g1, zeus_testhjalp_kvalitet_286(sha4, 'lag'), filer, 'Selftest 286: overifierad head.');
      msg := coalesce(msg || '; ', '') || 'overifierad head godtogs';
    exception when others then
      if sqlerrm not like '%inte verifierad%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    if not exists (select 1 from jsonb_array_elements(zeus_automerge_kandidater()) k
                    where k ->> 'fraga' = q::text and k ->> 'granskad_head' = sha1 and k -> 'hinder' = 'null'::jsonb) then
      msg := coalesce(msg || '; ', '') || 'frågan saknas bland kandidaterna';
    end if;
    am := zeus_automerge_besluta(q, sha1, g1, zeus_testhjalp_kvalitet_286(sha1, 'lag'), filer, 'Selftest 286: CI grön på exakt head, bara dokument.');
    if not exists (select 1 from zeus_agarbeslut where id = q and status = 'ja' and svar is null and svar_av is null
                     and kommentar like 'Zeus beslutade inom mandat ' || v_mandat || '%' and besvarad_at is not null) then
      msg := coalesce(msg || '; ', '') || 'frågan blev inte ja med "Zeus beslutade inom mandat" (eller fick ett ägarsvar)';
    end if;
    if not exists (select 1 from zeus_automerge m join zeus_leveranskvitto k on k.id = m.kvitto_id
                    where m.id = am and k.head_sha = sha1 and k.mandat_id = v_mandat and k.pr_nummer = 4851
                      and cardinality(k.c_lista) = 0 and k.merge_sha is null and m.riskklass = 'lag') then
      msg := coalesce(msg || '; ', '') || 'leveranskvittot saknas eller är fel';
    end if;
    begin
      perform zeus_automerge_besluta(q, sha1, g1, zeus_testhjalp_kvalitet_286(sha1, 'lag'), filer, 'Selftest 286: samma fråga två gånger.');
      msg := coalesce(msg || '; ', '') || 'samma fråga kunde beslutas två gånger';
    exception when others then
      if sqlerrm not like '%inte väntande%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'beslutet: fel gren och overifierad head nekas; rätt ger ja, leveranskvitto och inget ägarsvar, en gång';
    ok := msg is null; detalj := msg; return next;

    -- 3. Mergen: loggas, mergevakten känner igen den genom kvittot och ordern får "Zeus mergade".
    msg := null;
    r := zeus_automerge_mergad(am, msha);
    if not exists (select 1 from zeus_sjalvandring where id = (r ->> 'sjalvandring')::bigint and vad = 'merge'
                     and nyckel = 'pr:4851' and till = msha and motivering like 'Zeus beslutade inom mandat%revert-PR%') then
      msg := 'mergen loggades inte i zeus_sjalvandring';
    end if;
    if zeus_leveranskvitto_for_merge(msha, 4851) is null then
      msg := coalesce(msg || '; ', '') || 'mergevaktens kvittouppslag hittar inte mergen';
    end if;
    if not coalesce((zeus_automerge_mergad(am, msha) ->> 'redan')::boolean, false) then
      msg := coalesce(msg || '; ', '') || 'samma merge två gånger var inte en no-op';
    end if;
    r := zeus_sjalv_mergad(o, sha1);
    perform zeus_agarbeslut_verkstall(q, 'verkstalld', 'Selftest 286: mergad inom mandat.');
    if (select status <> 'godkand' or utfall not like 'Zeus mergade PR #4851 %' from zeus_byggorder where id = o) then
      msg := coalesce(msg || '; ', '') || 'ordern blev inte godkänd med "Zeus mergade"';
    end if;
    test := 'mergen loggas, mergevakten hittar leveranskvittot och ordern får "Zeus mergade"';
    ok := msg is null; detalj := msg; return next;

    -- Del två: en ny väntande fråga för de negativa fallen.
    o2 := (r ->> 'nasta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o2, 'koda-liten', bl, bm, gl, gm, 'Selftest 286: modellval del två.');
    select task_id into v_task2 from zeus_byggorder where id = o2;
    perform zeus_byggorder_starta(o2, v_task2);
    perform zeus_byggorder_inlamnad(o2, 1.0);
    perform set_config('request.jwt.claims', agent_claims, true);
    q2 := (zeus_sjalv_granskad(o2, 4852, sha2, 'Selftest 286: granskaren godkände del två.') ->> 'fraga')::uuid;
    g2 := 'zeus/s-' || left(o2::text, 8) || '-43';

    -- 4. En i taget: CI på main efter förra auto-mergen väntar, då beslutas ingen ny.
    test := 'en i taget: CI på main efter förra auto-mergen väntar, då beslutas ingen ny';
    ok := coalesce(zeus_automerge_hinder(q2), '') like 'väntar på CI på main efter PR #4851%';
    detalj := zeus_automerge_hinder(q2); return next;
    perform zeus_automerge_main_ci(am, 'gron', null, null);

    -- 5. Riskgränsen höjs bara genom inställningen: medel godtas först när automerge.max_risk är medel.
    msg := null;
    begin
      perform zeus_automerge_besluta(q2, sha2, g2, zeus_testhjalp_kvalitet_286(sha2, 'medel'), filer, 'Selftest 286: medel över gränsen.');
      msg := 'medel godtogs med gränsen lag';
    exception when others then
      if sqlerrm not like '%riskklassen medel%' then msg := sqlerrm; end if;
    end;
    begin
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = '"medel"' where nyckel = 'automerge.max_risk';
      perform set_config('request.jwt.claims', agent_claims, true);
      am2 := zeus_automerge_besluta(q2, sha2, g2, zeus_testhjalp_kvalitet_286(sha2, 'medel'), filer, 'Selftest 286: medel inom gränsen.');
      if (select riskklass from zeus_automerge where id = am2) <> 'medel' then msg := coalesce(msg || '; ', '') || 'risken sparades fel'; end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    test := 'riskgränsen: medel nekas med lag och godtas först när automerge.max_risk är medel';
    ok := msg is null; detalj := msg; return next;

    -- 6. Skyddsregel, nödstopp och återkallat mandat: hinder.
    msg := null;
    begin
      insert into zeus_skyddsbrott (regel, project_id, order_id, plats, utfall)
      values ('prov286', zc, o2, 'output', 'varna');
      if coalesce(zeus_automerge_hinder(q2), '') not like 'skyddsregeln prov286%' then
        msg := 'skyddsbrottet gav inget hinder';
      end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform set_config('request.jwt.claims', '', true);
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      perform set_config('request.jwt.claims', agent_claims, true);
      if coalesce(zeus_automerge_hinder(q2), '') <> 'nödstoppet är på' then msg := coalesce(msg || '; ', '') || 'nödstoppet gav inget hinder'; end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      perform set_config('zeus.mandat_fn', '1', true);
      update zeus_mandat set aterkallad_at = now(), aterkallad_skal = 'självtest 286' where id = v_mandat;
      perform set_config('zeus.mandat_fn', '', true);
      if coalesce(zeus_automerge_hinder(q2), '') not like 'inget aktivt mandat%' then
        msg := coalesce(msg || '; ', '') || 'återkallat mandat gav inget hinder';
      end if;
      raise exception 'zeus_selftest_steg';
    exception when others then
      if sqlerrm <> 'zeus_selftest_steg' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('zeus.mandat_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    test := 'skyddsregel (F36), nödstopp och återkallat mandat: hinder';
    ok := msg is null and zeus_automerge_hinder(q2) is null; detalj := coalesce(msg, zeus_automerge_hinder(q2)); return next;

    -- 7. Bara service_role beslutar och prövar; ingen roll skriver tabellerna direkt.
    msg := null;
    foreach h in array array[owner_claims, '{"role":"anon"}'] loop
      perform set_config('request.jwt.claims', h, true);
      begin
        perform zeus_automerge_besluta(q2, sha2, g2, zeus_testhjalp_kvalitet_286(sha2, 'lag'), filer, 'Selftest 286: fel roll.');
        msg := coalesce(msg || '; ', '') || 'beslutet godtogs med ' || h;
      exception when others then
        if sqlerrm not like '%bara verkställaren%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', agent_claims, true);
    if has_function_privilege('authenticated', 'zeus_automerge_besluta(uuid,text,text,jsonb,text[],text)', 'execute')
       or has_function_privilege('anon', 'zeus_automerge_hinder(uuid)', 'execute')
       or has_table_privilege('service_role', 'zeus_automerge', 'insert')
       or has_table_privilege('service_role', 'zeus_automerge', 'update')
       or has_table_privilege('service_role', 'zeus_automerge_head', 'insert')
       or has_function_privilege('service_role', 'zeus_automerge_kvittera(bigint)', 'execute')
       or has_function_privilege('authenticated', 'zeus_automerge_max_risk()', 'execute') then
      msg := coalesce(msg || '; ', '') || 'en roll har för stora rättigheter';
    end if;
    test := 'bara verkställaren (service_role) beslutar; ingen roll skriver zeus_automerge direkt';
    ok := msg is null; detalj := msg; return next;

    -- 8. En verifierad head (main intagen) kan beslutas; en merge som inte gick återgår och ett beslut stoppar nästa.
    msg := null;
    perform zeus_automerge_verifierad_head(q2, sha4);
    am2 := zeus_automerge_besluta(q2, sha4, g2, zeus_testhjalp_kvalitet_286(sha4, 'lag'), filer, 'Selftest 286: verifierad head med main intagen.');
    if (select head_sha from zeus_automerge where id = am2) <> sha4 then msg := 'den verifierade headen sparades inte'; end if;
    if coalesce(zeus_automerge_hinder(gen_random_uuid()), '') not like 'ett annat beslut (PR #4852)%' then
      msg := coalesce(msg || '; ', '') || 'ett öppet beslut stoppade inte nästa';
    end if;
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
    test := 'verifierad head kan beslutas; ett öppet beslut stoppar nästa; nekad merge återgår';
    ok := msg is null; detalj := msg; return next;

    -- 9. Röd main: pausen och frågan om revert-PR:en; ägarens svar räcker inte, main ska också bli grön igen.
    msg := null;
    perform set_config('request.jwt.claims', '', true);
    update zeus_automerge set main_ci = 'vantar' where id = am;
    perform set_config('request.jwt.claims', agent_claims, true);
    r := zeus_automerge_main_ci(am, 'rod', 999286,
           'rad 1' || chr(10) || 'rad 2' || chr(10) || 'rad 3' || chr(10) || 'rad 4' || chr(10) || repeat('x', 5000));
    larm := (r ->> 'fraga')::uuid;
    if larm is null or not exists (select 1 from zeus_agarbeslut where id = larm and typ = 'merge_pr' and pr_nummer = 999286
                                     and fragat_av = 'automerge' and status = 'vantar' and length(forklaring) < 1000) then
      msg := 'revert-PR:en fick ingen fråga merge_pr: ' || coalesce(r ->> 'fragefel', r::text);
    end if;
    if coalesce(zeus_automerge_hinder(q2), '') not like 'auto-merge är pausad%' then
      msg := coalesce(msg || '; ', '') || 'auto-merge pausades inte';
    end if;
    begin
      perform zeus_automerge_kvittera(am);
      msg := coalesce(msg || '; ', '') || 'verkställaren kunde kvittera pausen';
    exception when others then null;
    end;
    if larm is not null then
      perform set_config('request.jwt.claims', owner_claims, true);
      perform zeus_agarbeslut_svara(larm, 'nej', 'Main rättas i en egen PR.');
      perform set_config('request.jwt.claims', agent_claims, true);
    end if;
    if coalesce(zeus_automerge_hinder(q2), '') not like '%main är inte grön igen%' then
      msg := coalesce(msg || '; ', '') || 'ägarens svar hävde pausen ensamt: ' || coalesce(zeus_automerge_hinder(q2), 'inget hinder');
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
    test := 'röd main: fråga om revert-PR:en och paus; svar och grön main krävs båda';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.sjalv_mergad_fn', '', true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.mandat_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_automerge_286() from public, anon, authenticated;
grant execute on function zeus_selftest_automerge_286() to service_role;
