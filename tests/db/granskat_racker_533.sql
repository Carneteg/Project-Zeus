-- 533 på den driftlika basen: före migrationen öppnar vakten ett ärende för en granskad merge, efter den bara när
-- något saknas. Mutationerna visar att varje villkor bär. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
create temp table kalla_fore on commit drop as select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as k, p.proacl::text as acl
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';
create function pg_temp.kolla(p_namn text, p_fick text, p_vantat text) returns void language plpgsql as $f$
begin
  if p_fick is distinct from p_vantat then raise exception '533: % gav [%], väntat [%]', p_namn, p_fick, p_vantat; end if;
  raise notice '533 OK: %', p_namn;
end $f$;
create function pg_temp.bevis(p_nr integer) returns jsonb language sql as $f$
  select jsonb_build_object('version', 1, 'auto', false, 'pr', p_nr, 'sha', repeat('a', 40), 'head_sha', repeat('b', 40), 'squash', true,
    'ci', 'gron', 'c_lista', jsonb_build_array('supabase/migrations/DRIFT_JA.json'), 'egen_kod', '[]'::jsonb, 'skal', jsonb_build_array('filer i C-listan'),
    'kvalitet', jsonb_build_object('head_sha', repeat('b', 40), 'riskklass', 'kritisk', 'blockerande_fynd', false),
    'granskning', jsonb_build_object('utfall', 'godkand', 'head_sha', repeat('b', 40), 'obligatoriska', true,
      'url', 'https://github.com/Carneteg/Project-Zeus/pull/' || p_nr || '#issuecomment-1', 'skriven_at', '2026-12-29T10:00:00Z'),
    'merge_identity', jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', p_nr,
      'head_sha', repeat('b', 40), 'merge_sha', repeat('a', 40), 'merged_at', '2026-12-29T10:05:00Z'))
$f$;
-- Rapporterar en merge, kör vakten 31 minuter senare och svarar med antalet ärenden. Rullar tillbaka.
create function pg_temp.vakt(p_nr integer) returns text language plpgsql as $f$
declare rid bigint; n text;
begin
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    rid := zeus_merge_rapportera(repeat('a', 40), p_nr, 'prov533', pg_temp.bevis(p_nr));
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = rid;
    perform zeus_merge_vakt();
    n := (select count(*)::text from zeus_arende x where x.kalla = 'merge_vakt' and x.signatur = 'merge:pr:' || p_nr);
    raise exception using errcode = 'ZZ533';
  exception when sqlstate 'ZZ533' then null;
  end;
  return n;
end $f$;

select pg_temp.kolla('före 533 öppnas ett ärende för en granskad merge', pg_temp.vakt(990533001), '1');
\ir ../../supabase/migrations/533_granskat_racker.sql
select pg_temp.kolla('efter 533 öppnas inget ärende', pg_temp.vakt(990533001), '0');
select pg_temp.kolla('självtestet', (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_granskat_racker_533()), '3/3');
select pg_temp.kolla('316, 320 och 395 är gröna', (select bool_and(ok)::text from (select ok from zeus_selftest_mergevakt_cockpit_ja_316()
  union all select ok from zeus_selftest_cockpit_fraga_320() union all select ok from zeus_selftest_agarkort_grans_395()) x), 'true');

-- Varje villkor bär: ett bevis där ett fält saknas eller är fel godtas inte.
select pg_temp.kolla(namn, zeus_merge_granskad_533(b, 990533001, repeat('a', 40))::text, vantat) from (
  select pg_temp.bevis(990533001) as g) x cross join lateral (values
  ('fullt bevis', g, 'true'),
  ('ingen granskning', g - 'granskning', 'false'),
  ('granskning null', jsonb_set(g, '{granskning}', 'null'), 'false'),
  ('utfallet är ett nej', jsonb_set(g, '{granskning,utfall}', '"underkand"'), 'false'),
  ('granskning av en annan version', jsonb_set(g, '{granskning,head_sha}', to_jsonb(repeat('c', 40))), 'false'),
  ('granskning samtidigt som mergen', jsonb_set(g, '{granskning,skriven_at}', '"2026-12-29T10:05:00Z"'), 'false'),
  ('granskning med oläslig tid', jsonb_set(g, '{granskning,skriven_at}', '"0"'), 'false'),
  ('granskning på en annan PR', jsonb_set(g, '{granskning,url}', '"https://github.com/Carneteg/Project-Zeus/pull/9905330011#issuecomment-1"'), 'false'),
  ('ett obligatoriskt prov saknas', jsonb_set(g, '{granskning,obligatoriska}', 'false'), 'false'),
  ('röda prov', jsonb_set(g, '{ci}', '"rod"'), 'false'),
  ('väntande prov', jsonb_set(g, '{ci}', '"vantar"'), 'false'),
  ('vaktens egen kod', jsonb_set(g, '{egen_kod}', '["scripts/merge_vakt.py"]'), 'false'),
  ('egen kod okänd', g - 'egen_kod', 'false'),
  ('allvarligt fynd', jsonb_set(g, '{kvalitet,blockerande_fynd}', 'true'), 'false'),
  ('fynd okänt', g #- '{kvalitet,blockerande_fynd}', 'false'),
  ('kvalitet för en annan version', jsonb_set(g, '{kvalitet,head_sha}', to_jsonb(repeat('c', 40))), 'false'),
  ('mergebeviset saknas', g - 'merge_identity', 'false'),
  ('fel merge', jsonb_set(g, '{merge_identity,merge_sha}', to_jsonb(repeat('d', 40))), 'false'),
  ('tomt bevis', '{}'::jsonb, 'false')) f(namn, b, vantat);
select pg_temp.kolla('inget bevis', zeus_merge_granskad_533(null, 990533001, repeat('a', 40))::text, 'false');

-- Ägarens nej stoppar även utan Cockpits märkning, men inte när det gäller en äldre version av samma PR.
savepoint n;
set local session_replication_role = replica;
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, pr_nummer, bunt, status, svar, fragat_av)
  values ('ovrigt', 'Prov 533', 'Prov 533: en syntetisk fråga som rullas tillbaka.', 'Ja.', 'Nej.', 990533001, 'cockpit272:990533001:' || repeat('c', 40), 'nej', 'nej', 'zeus');
select pg_temp.kolla('ett nej till en äldre version stoppar inte', zeus_merge_granskad_533(pg_temp.bevis(990533001), 990533001, repeat('a', 40))::text, 'true');
insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, pr_nummer, status, svar, fragat_av)
  values ('ovrigt', 'Prov 533', 'Prov 533: en syntetisk fråga som rullas tillbaka.', 'Ja.', 'Nej.', 990533001, 'nej', 'nej', 'zeus');
select pg_temp.kolla('ett nej utan märkning stoppar', zeus_merge_granskad_533(pg_temp.bevis(990533001), 990533001, repeat('a', 40))::text, 'false');
rollback to n;

-- Mutation: en prövning som alltid säger ja, eller alltid nej, ska fälla självtestet.
savepoint m;
create or replace function public.zeus_merge_granskad_533(p_bevis jsonb, p_pr integer, p_sha text) returns boolean
  language sql stable security definer set search_path = public, pg_temp as 'select true';
select pg_temp.kolla('mutationen alltid ja upptäcks', (select bool_and(ok)::text from zeus_selftest_granskat_racker_533()), 'false');
rollback to m;
create or replace function public.zeus_merge_granskad_533(p_bevis jsonb, p_pr integer, p_sha text) returns boolean
  language sql stable security definer set search_path = public, pg_temp as 'select false';
select pg_temp.kolla('mutationen alltid nej upptäcks', (select bool_and(ok)::text from zeus_selftest_granskat_racker_533()), 'false');
rollback to m;

-- Återställningen ger exakt källorna före, tål en andra körning, och 533 går att lägga in igen.
\ir ../../supabase/rollback/533_granskat_racker.sql
\ir ../../supabase/rollback/533_granskat_racker.sql
select pg_temp.kolla('återställningen', (select count(*)::text from (
  (select fn, k, acl from kalla_fore except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), p.proacl::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')
  union all
  (select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), p.proacl::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' except select fn, k, acl from kalla_fore)) x), '0');
select pg_temp.kolla('ärendet är tillbaka efter återställningen', pg_temp.vakt(990533001), '1');
\ir ../../supabase/migrations/533_granskat_racker.sql
select pg_temp.kolla('självtestet efter ominstallation', (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_granskat_racker_533()), '3/3');
rollback;
