-- 517 på den driftlika basen: planens sista release bär leveransen. Installerar och återställer 517 själv; allt rullas tillbaka.
-- Körs från tests/db/incidentprov_907.sh.
\set ON_ERROR_STOP on
begin;
create function pg_temp.sha(p text) returns text language sql as $f$ select encode(sha256(convert_to(p, 'UTF8')), 'hex')::char(40)::text $f$;

-- En plan med lika många delar som p_delar. Varje del: last, merge, minut och vad kvittot saknar (null = fullt kvitto).
create function pg_temp.plan517(p_delar jsonb) returns uuid language plpgsql as $f$
declare
  pid uuid := gen_random_uuid();
  plan uuid := gen_random_uuid();
  adress text := 'https://zeus-prov-517.vercel.app';
  d jsonb; nr int := 0; o uuid; brist text[];
begin
  perform set_config('session_replication_role', 'replica', true);
  insert into board_projects (id, name, thesis, status, phase, next_action) values (pid, 'Prov 517 ' || pid, 'Prov 517.', 'aktiv', 'Validering', 'Prov 517.');
  insert into zeus_projektbyggen (project_id, slug, status, url, publicerad_at) values (pid, 'prov-517-' || left(pid::text, 8), 'bygger', adress, now());
  insert into zeus_byggplaner (id, project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (plan, pid, 1, p_delar, 10, repeat('5', 64), 'klar', 'Prov 517: planen.', now());
  for d in select * from jsonb_array_elements(p_delar) loop
    nr := nr + 1;
    o := gen_random_uuid();
    insert into zeus_byggorder (id, plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha, verifierad_sha)
    values (o, plan, pid, nr, 'Provdel ' || nr, 'Prov 517: en sida.', array['CI är grön'], array['ett/a'], 10, 'godkand', nr, pg_temp.sha('h' || nr), pg_temp.sha('h' || nr));
    continue when d ? 'utan_kvitto';
    brist := case when d ? 'saknas' then array(select jsonb_array_elements_text(d -> 'saknas')) else '{}' end;
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha, mergad_sha,
      vercel_status, adress, webblasarprov, projekt_url, besok_id, korning, status, saknas, created_at, klar_at)
    values (o, pid, 'lk-' || left(replace(o::text, '-', ''), 16), pg_temp.sha(d ->> 'last'), nr, coalesce(pg_temp.sha(d ->> 'head'), pg_temp.sha('h' || nr)),
      coalesce(pg_temp.sha(d ->> 'head'), pg_temp.sha('h' || nr)), pg_temp.sha(d ->> 'merge'), 'klar', adress, '{"gick":true}', adress, 1, 'gick',
      case when d ? 'saknas' then 'ofullstandig' else 'klar' end, brist, now() - interval '1 day' + make_interval(mins => (d ->> 'min')::int),
      case when d ? 'saknas' then null else now() end);
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  return plan;
end $f$;
create temp table fall517 (namn text primary key, plan uuid, slut text, klara int, ersatta int) on commit drop;
insert into fall517 select x.namn, pg_temp.plan517(x.delar::jsonb), pg_temp.sha(x.slut), x.klara, x.ersatta from (values
  ('alla fulla', '[{"last":"0","merge":"a","min":1},{"last":"a","merge":"b","min":2}]', 'b', 2, 0),
  -- Pants läge: del 1 följs av en teknisk rättning (x), del 3 läggs in efter del 4, och bara den sista releasen har fullt kvitto.
  ('sista bär', '[{"last":"0","merge":"a","min":1,"saknas":["publiceringsgrind"]},
     {"last":"x","merge":"b","min":3,"saknas":["vercel_status","publiceringsgrind","webblasarprov","besoksrad"]},
     {"last":"d","merge":"c","min":5},{"last":"b","merge":"d","min":4,"saknas":["publiceringsgrind","webblasarprov"]}]', 'c', 4, 3),
  ('sista saknar publiceringskontrollen', '[{"last":"0","merge":"a","min":1},{"last":"a","merge":"b","min":2,"saknas":["publiceringsgrind"]}]', null, 1, 0),
  ('mittendelen är full, den sista inte', '[{"last":"0","merge":"a","min":1,"saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":2},
     {"last":"b","merge":"c","min":3,"saknas":["publiceringsgrind"]}]', null, 1, 0),
  ('ogranskad del', '[{"last":"0","merge":"a","min":1,"saknas":["granskad_sha","publiceringsgrind"]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('annan head', '[{"last":"0","merge":"a","min":1,"head":"annan","saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('okänt ursprung', '[{"merge":"a","min":1,"saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('del utan kvitto', '[{"utan_kvitto":1},{"last":"a","merge":"b","min":2,"saknas":["publiceringsgrind"]},{"last":"b","merge":"c","min":3}]', null, 1, 0),
  ('två grenar från samma bas', '[{"last":"0","merge":"a","min":1},{"last":"0","merge":"b","min":2}]', null, 2, 0),
  ('två kedjor samtidigt', '[{"last":"0","merge":"a","min":1},{"last":"a","merge":"b","min":4},{"last":"x","merge":"c","min":2},{"last":"c","merge":"d","min":5}]', null, 4, 0),
  ('samma release två gånger', '[{"last":"0","merge":"a","min":1},{"last":"0","merge":"a","min":2}]', null, 2, 0),
  ('ring', '[{"last":"b","merge":"a","min":1},{"last":"a","merge":"b","min":2}]', null, 2, 0)) x(namn, delar, slut, klara, ersatta);
create function pg_temp.lage517() returns table(namn text, v jsonb, f fall517) language sql as $f$
  select f.namn, zeus_projektslut_kvitton_390(p.project_id, p.id), f from fall517 f join zeus_byggplaner p on p.id = f.plan $f$;
create temp table fore517 on commit drop as select namn, v from pg_temp.lage517();

\ir ../../supabase/migrations/517_slutrelease.sql
do $prov$
declare r record;
begin
  for r in select * from pg_temp.lage517() loop
    if r.v ->> 'slutlig_mergad_sha' is distinct from (r.f).slut or jsonb_array_length(r.v -> 'klara') <> (r.f).klara
       or (select count(*) from jsonb_array_elements(r.v -> 'klara') k where k ? 'ersatt_av') <> (r.f).ersatta
       or jsonb_array_length(r.v -> 'klara') + jsonb_array_length(r.v -> 'saknas') <> (r.v ->> 'kravs')::int then
      raise exception '517: fel utfall för "%": %', r.namn, r.v;
    end if;
  end loop;
  -- Utan en ny slutrelease är svaret ordagrant som före 517.
  select l.namn into r from pg_temp.lage517() l join fore517 f using (namn)
   where l.namn <> 'sista bär' and l.v is distinct from f.v limit 1;
  if found then raise exception '517: "%" ändrades', r.namn; end if;
  if (select v ->> 'slutlig_mergad_sha' from fore517 where namn = 'sista bär') is not null then
    raise exception '517: provet visar inte felet före 517';
  end if;
  if (select v #> '{klara,1,saknade_prov}' from pg_temp.lage517() where namn = 'sista bär')
       <> '["vercel_status","publiceringsgrind","webblasarprov","besoksrad"]' then
    raise exception '517: den ersatta delen visar inte vad som inte provades';
  end if;
end $prov$;

\ir ../../supabase/rollback/517_slutrelease.sql
\ir ../../supabase/rollback/517_slutrelease.sql
do $ater$
begin
  if exists (select 1 from pg_temp.lage517() l join fore517 f using (namn) where l.v is distinct from f.v)
     or to_regprocedure('public.zeus_selftest_slutrelease_517()') is not null then
    raise exception '517: återställningen gav inte 390:s läsning';
  end if;
end $ater$;
rollback;
\echo '517 OK: tolv fall, självtest och återställning'
