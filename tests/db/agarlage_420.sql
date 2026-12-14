-- 420: beteendet för källan zeus_agarlage() i en transaktion som rullas tillbaka (tests/db/agarlage_420.sh). Varje
-- prov skriver "420 OK: ..." som notice; ett fel avbryter. Syntetiska rader med prefixet prov420; inga nycklar.
\set ON_ERROR_STOP on
begin;
create temp table prov420_fore as select null::jsonb as v;

-- 1. Bara ägaren.
do $$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"annan@example.com"}', true);
  begin
    perform zeus_agarlage();
    raise exception '420: en annan inloggning fick läsa källan';
  exception when others then
    if sqlerrm not like 'zeus_spärr: bara ägaren läser ägarläget%' then raise; end if;
  end;
  raise notice '420 OK: 1 bara ägaren läser källan';
end $$;

do $$ begin perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true); end $$;
update prov420_fore set v = zeus_agarlage();

-- Syntetiska rader: tre beslut (ägarfråga, PR i arbetsläget, ärende om budget), tre som hanteras (skyddad merge,
-- startsignal, mergevaktens ärende), en teknisk fråga (som ägarkön omklassar, så den står inte i kön), en skyddad merge vars PR redan är mergad (avgjord), en PR i
-- arbetsläget som redan har en fråga i kön (räknas en gång), 60 uppdrag i felkön (fler än sidans gamla .limit(50))
-- och molnets köragent med pulsen 1970-01-01.
insert into zeus_agarbeslut (id, typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt, pr_nummer, beslutsklass)
values ('42000000-0000-4000-8000-0000000000a1', 'ovrigt', 'prov420 ägarfråga', 'Prov 420: en ägarfråga om pengar.', 'Ja tack', 'Nej tack', 'prov', null, null, null),
       ('42000000-0000-4000-8000-0000000000a2', 'merge_pr', 'prov420 skyddad merge', 'Prov 420: en skyddad merge.', 'Merga', 'Vänta', 'cockpit_atgard', 'cockpit272:9420:abc', 9420, null),
       ('42000000-0000-4000-8000-0000000000a3', 'ovrigt', 'prov420 teknisk', 'Prov 420: en teknisk fråga.', 'Gör så', 'Låt bli', 'prov', null, null, 'teknisk'),
       ('42000000-0000-4000-8000-0000000000a5', 'merge_pr', 'prov420 avgjord merge', 'Prov 420: PR:en är redan mergad.', 'Merga', 'Vänta', 'cockpit_atgard', 'cockpit272:9421:abc', 9421, null);
select set_config('zeus.arbetslage_fn', '1', true) \gset prov420_
insert into zeus_arbetslage (nyckel, typ, lage, sak, ansvarig, vantar_pa, pr, pr_lage, lank, ordning, kalla, andrad_at, synkad_at)
values ('prov420-pr', 'pr', 'vantar', 'prov420 PR', 'tobias', 'Ditt merge-ja', 9422, 'oppen', 'https://github.com/Carneteg/Project-Zeus/pull/9422', 1, 'prov420', now(), now()),
       ('prov420-steg', 'steg', 'vantar', 'prov420 steg', 'tobias', ' Ditt ja att starta ', null, null, null, 2, 'prov420', now(), now()),
       ('prov420-kopr', 'pr', 'vantar', 'prov420 PR i kön', 'tobias', 'Ditt merge-ja', 9420, 'oppen', 'https://github.com/Carneteg/Project-Zeus/pull/9420', 3, 'prov420', now(), now()),
       ('prov420-mergad', 'pr', 'klar', 'prov420 mergad', 'tobias', null, 9421, 'mergad', 'https://github.com/Carneteg/Project-Zeus/pull/9421', 4, 'prov420', now(), now());
select set_config('zeus.arbetslage_fn', '', true) \gset prov420_
insert into zeus_arende (id, klass, kalla, signatur, rubrik, beskrivning, ansvarig, nasta_atgard)
values ('42000000-0000-4000-8000-0000000000c1', 'arbete', 'prov', 'prov420:budget', 'prov420 budget', 'Prov 420.', 'agaren',
        'Behöver ägaren (261, budget): projektet behöver mer pengar.'),
       ('42000000-0000-4000-8000-0000000000c2', 'arbete', 'merge_vakt', 'prov420:vakt', 'prov420 vakt', 'Prov 420.', 'agaren',
        'Läs mergen.');
insert into agent_tasks (goal, status, i_felko, felko_at, felko_orsak, created_at, completed_at, workspace_id)
select 'prov420 felkö ' || g, 'failed', true, now() - make_interval(mins => g), 'prov420', now() - interval '2 hours',
       now() - interval '1 hour', (select id from zeus_workspaces where slug = 'zeus')
  from generate_series(1, 60) g;
insert into agent_workers (name, enabled, last_seen_at) values ('prov420-moln', true, '1970-01-01 00:00:00+00');

-- 2. Väntar: samma klassning som sidan, utan radtak.
do $$
declare
  f jsonb := (select v from prov420_fore);
  e jsonb := zeus_agarlage();
  p jsonb := e -> 'vantar' -> 'poster';
  klass text;
  -- Den tekniska frågan: med 404 (ägarkön) omklassas den och står inte i kön; utan 404 står den där och hanteras.
  v_a3 int := (select count(*) from zeus_agarbeslut where id = '42000000-0000-4000-8000-0000000000a3' and status = 'vantar');
begin
  if (e -> 'vantar' ->> 'antal')::int - (f -> 'vantar' ->> 'antal')::int <> 3 then
    raise exception '420: väntande beslut ökade med % i stället för 3', (e -> 'vantar' ->> 'antal')::int - (f -> 'vantar' ->> 'antal')::int;
  end if;
  if (e -> 'vantar' ->> 'hanteras')::int - (f -> 'vantar' ->> 'hanteras')::int <> 3 + v_a3 then
    raise exception '420: hanteras ökade med % i stället för %', (e -> 'vantar' ->> 'hanteras')::int - (f -> 'vantar' ->> 'hanteras')::int, 3 + v_a3;
  end if;
  if (e -> 'vantar' ->> 'avgjorda')::int - (f -> 'vantar' ->> 'avgjorda')::int <> 1 then
    raise exception '420: den avgjorda skyddade mergen räknades inte bort';
  end if;
  for klass in select x ->> 'klass' from jsonb_array_elements(p) x
                where x ->> 'nyckel' in ('ko-42000000-0000-4000-8000-0000000000a1', 'arbete-prov420-pr', 'arende-42000000-0000-4000-8000-0000000000c1') loop
    if klass <> 'beslut' then raise exception '420: ett beslut klassades som %', klass; end if;
  end loop;
  if (select count(*) from jsonb_array_elements(p) x where x ->> 'klass' = 'hanteras' and x ->> 'nyckel' in
       ('ko-42000000-0000-4000-8000-0000000000a2', 'arbete-prov420-steg', 'arende-42000000-0000-4000-8000-0000000000c2')) <> 3 then
    raise exception '420: procedur och teknik klassades inte som hanteras';
  end if;
  if exists (select 1 from jsonb_array_elements(p) x where x ->> 'nyckel' in ('arbete-prov420-kopr', 'arbete-prov420-mergad',
             'ko-42000000-0000-4000-8000-0000000000a5')) then
    raise exception '420: en PR som redan står i kön, en mergad PR eller en avgjord merge räknades';
  end if;
  if (select count(*) from jsonb_array_elements(p) x where x ->> 'nyckel' = 'ko-42000000-0000-4000-8000-0000000000a3'
       and x ->> 'klass' = 'hanteras') <> v_a3 then
    raise exception '420: den tekniska frågan räknades fel';
  end if;
  if (e -> 'vantar' ->> 'antal')::int <> (select count(*) from jsonb_array_elements(p) x
       where x ->> 'klass' = 'beslut' and not (x ->> 'osaker')::boolean) then
    raise exception '420: antalet är inte antalet beslut i posterna';
  end if;
  raise notice '420 OK: 2 väntar (3 beslut; skyddad merge, startsignal, vaktärende och teknisk fråga hanteras; en avgjord merge och en dubblett räknas inte; antalet är posternas)';
end $$;

-- 3. Felkön är count(*), inte en listlängd.
do $$
declare
  e jsonb := zeus_agarlage();
begin
  if (e -> 'felko' ->> 'antal')::bigint <> (select count(*) from zeus_felko) or (e -> 'felko' ->> 'antal')::bigint < 60 then
    raise exception '420: felkön % mot count(*) %', e -> 'felko' ->> 'antal', (select count(*) from zeus_felko);
  end if;
  if (e -> 'felko' -> 'per_arbetsyta' ->> 'zeus')::bigint <> (select count(*) from zeus_felko where arbetsyta = 'zeus') then
    raise exception '420: felkön per arbetsyta stämmer inte';
  end if;
  raise notice '420 OK: 3 felkön är count(*) (% rader, fler än 50)', e -> 'felko' ->> 'antal';
end $$;

-- 4. Pulsen 1970 är okänd, aldrig ett datum.
do $$
declare
  e jsonb := zeus_agarlage();
  d jsonb;
begin
  select x into d from jsonb_array_elements(e -> 'drift' -> 'delar') x
   where x ->> 'del' = 'worker' and x -> 'varde' ->> 'namn' = 'prov420-moln';
  if d is null then raise exception '420: köragenten saknas i driftdelarna'; end if;
  if d -> 'kontrollerad_at' <> 'null'::jsonb or d ->> 'puls' <> 'vilar_eller_okand' or d -> 'varde' -> 'puls' <> 'null'::jsonb then
    raise exception '420: pulsen 1970 skickades vidare: %', d;
  end if;
  if exists (select 1 from jsonb_array_elements(e -> 'drift' -> 'delar') x
              where x ->> 'kontrollerad_at' like '1970-%' or x -> 'varde' ->> 'puls' like '1970-%') then
    raise exception '420: en tid 1970 står kvar i driftdelarna';
  end if;
  raise notice '420 OK: 4 pulsen 1970 blir null med puls vilar_eller_okand';
end $$;

-- 5. Kostnad: två tak med var sitt namn, ur sina källor; okänt är null.
do $$
declare
  k jsonb := zeus_agarlage() -> 'kostnad';
begin
  if k -> 'totaltak' ->> 'etikett' <> 'Totaltak för hela Zeus' or k -> 'zeus_egen' ->> 'etikett' <> 'Zeus egen drift' then
    raise exception '420: takens namn: %', k;
  end if;
  if (k -> 'totaltak' ->> 'tak_sek')::numeric is distinct from
     (select (varde #>> '{}')::numeric from zeus_installningar where nyckel = 'budget.manadstak_totalt_sek') then
    raise exception '420: totaltaket är inte budget.manadstak_totalt_sek';
  end if;
  if (k -> 'zeus_egen' ->> 'budget_sek')::numeric is distinct from (select monthly_budget_sek from zeus_workspaces where slug = 'zeus') then
    raise exception '420: Zeus egen budget är inte zeus_workspaces.monthly_budget_sek';
  end if;
  if (k -> 'totaltak' ->> 'forbrukat_sek')::numeric is distinct from (select forbrukat_manad_sek from zeus_cell_ekonomi where niva = 'totalt')
     or k -> 'totaltak' ->> 'forbrukat_status' <> 'faktisk' then
    raise exception '420: förbrukat mot totaltaket är inte zeus_cell_ekonomi';
  end if;
  delete from zeus_installningar where nyckel = 'budget.manadstak_totalt_sek';
  k := zeus_agarlage() -> 'kostnad';
  if k -> 'totaltak' -> 'tak_sek' <> 'null'::jsonb or k -> 'totaltak' -> 'kvar_sek' <> 'null'::jsonb then
    raise exception '420: ett saknat tak blev %', k -> 'totaltak';
  end if;
  raise notice '420 OK: 5 totaltaket och Zeus egen drift med var sitt namn, saknat tak är null';
end $$;

-- 6. Projekten: station och fas under skilda namn; inga rader skrivs av källan.
do $$
declare
  e jsonb := zeus_agarlage();
  p jsonb;
begin
  for p in select x from jsonb_array_elements(e -> 'projekt') x loop
    if not (p ? 'station' and p ? 'station_nr' and p ? 'fas' and p ? 'fas_steg') then
      raise exception '420: ett projekt saknar station eller fas: %', p;
    end if;
    if p ->> 'station' is not null and (p ->> 'station_nr')::int is distinct from
       array_position(array['ide', 'baslinje', 'byggplan', 'bygg', 'mal'], p ->> 'station') then
      raise exception '420: stationens nummer stämmer inte: %', p;
    end if;
  end loop;
  if jsonb_typeof(e -> 'motsagelser') <> 'array' or jsonb_typeof(e -> 'omraden' -> 'vakter') <> 'object'
     or jsonb_typeof(e -> 'omraden' -> 'bygge') <> 'object' or jsonb_typeof(e -> 'omraden' -> 'granskning') <> 'object' then
    raise exception '420: motsägelser eller områden saknas';
  end if;
  if (e -> 'omraden' -> 'granskning' ->> 'oppna_pr')::int < 2 then
    raise exception '420: Granskning och PR räknar inte arbetslägets öppna PR:er';
  end if;
  raise notice '420 OK: 6 projekt med station och fas, områden och motsägelser';
end $$;

-- 7. En tid som inte går att tolka fäller inte källan (granskningen av #1389, LÅG 4). zeus_driftstatus byts bara i den
-- här transaktionen, som rullas tillbaka.
create or replace function public.zeus_driftstatus() returns jsonb language sql stable as $f$
  select jsonb_build_object('version', 1, 'genererad_at', now(), 'delar', jsonb_build_array(
    jsonb_build_object('del', 'worker', 'lage', 'inaktuell', 'kalla', 'prov', 'detalj', 'prov 420',
                       'kontrollerad_at', 'inte en tid', 'varde', jsonb_build_object('puls', 'inte heller en tid'))))
$f$;
do $$
declare
  d jsonb := zeus_agarlage() -> 'drift' -> 'delar' -> 0;
begin
  if d -> 'kontrollerad_at' <> 'null'::jsonb or d ->> 'puls' <> 'vilar_eller_okand' or d -> 'varde' -> 'puls' <> 'null'::jsonb then
    raise exception '420: en ogiltig tid blev %', d;
  end if;
  raise notice '420 OK: 7 en ogiltig tid blir null och fäller inte källan';
end $$;

rollback;
