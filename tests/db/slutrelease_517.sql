-- 517 på den driftlika basen: planens sista release bär leveransen. Installerar och återställer 517 själv; allt rullas tillbaka.
-- Körs från tests/db/incidentprov_907.sh.
\set ON_ERROR_STOP on
begin;
create function pg_temp.sha(p text) returns text language sql as $f$ select encode(sha256(convert_to(p, 'UTF8')), 'hex')::char(40)::text $f$;

-- En plan med lika många delar som p_delar. Varje del: last, merge, min (kvittot skrivs) och saknas (utan den är kvittot fullt).
-- Uppdraget hämtas en halv minut före kvittot och avslutas samtidigt, om inte start och klar säger något annat.
create function pg_temp.plan517(p_delar jsonb) returns uuid language plpgsql as $f$
declare
  pid uuid := gen_random_uuid();
  plan uuid := gen_random_uuid();
  adress text := 'https://zeus-prov-517.vercel.app';
  d jsonb; nr int := 0; o uuid; t uuid; brist text[];
  bas timestamptz := now() - interval '1 day';
begin
  perform set_config('session_replication_role', 'replica', true);
  insert into board_projects (id, name, thesis, status, phase, next_action) values (pid, 'Prov 517 ' || pid, 'Prov 517.', 'aktiv', 'Validering', 'Prov 517.');
  insert into zeus_projektbyggen (project_id, slug, status, url, publicerad_at) values (pid, 'prov-517-' || left(pid::text, 8), 'bygger', adress,
    case when p_delar @? '$[*].opublicerad' then null else now() end);
  insert into zeus_byggplaner (id, project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (plan, pid, 1, p_delar, 10, repeat('5', 64), 'klar', 'Prov 517: planen.', now());
  for d in select * from jsonb_array_elements(p_delar) loop
    nr := nr + 1;
    o := gen_random_uuid();
    t := gen_random_uuid();
    insert into agent_tasks (id, goal, status, styrkontrakt_version, styrkontrakt_sha256, workspace_id, claimed_at, completed_at)
    values (t, 'Prov 517: del ' || nr, 'completed', 1, repeat('5', 64), (select w.id from zeus_workspaces w where w.slug = 'zeus'),
      case when d ? 'start' then bas + (d ->> 'start')::numeric * interval '1 minute' else bas + ((d ->> 'min')::numeric - 0.5) * interval '1 minute' end,
      case when d ? 'klar' then bas + (d ->> 'klar')::numeric * interval '1 minute' else bas + (d ->> 'min')::numeric * interval '1 minute' end);
    insert into zeus_byggorder (id, task_id, plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha, verifierad_sha)
    values (o, t, plan, pid, nr, 'Provdel ' || nr, 'Prov 517: en sida.', array[coalesce(d ->> 'klart', 'CI är grön')], array['ett/a'], 10, coalesce(d ->> 'order', 'godkand'), nr, pg_temp.sha('h' || nr), pg_temp.sha('h' || nr));
    continue when d ? 'utan_kvitto';
    brist := case when d ? 'saknas' then array(select jsonb_array_elements_text(d -> 'saknas')) else '{}' end;
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha, mergad_sha,
      vercel_status, adress, webblasarprov, projekt_url, besok_id, korning, status, saknas, created_at, klar_at)
    values (o, pid, 'lk-' || left(replace(o::text, '-', ''), 16), pg_temp.sha(d ->> 'last'), coalesce((d ->> 'pr')::int, nr), coalesce(pg_temp.sha(d ->> 'head'), pg_temp.sha('h' || nr)),
      coalesce(pg_temp.sha(d ->> 'head'), pg_temp.sha('h' || nr)), pg_temp.sha(d ->> 'merge'), 'klar', coalesce(d ->> 'adress', adress), jsonb_build_object('gick', true, 'krav', coalesce(d -> 'krav', '[{"typ":"sida"}]')), case when brist @> '{projekt_url}' then null else coalesce(d ->> 'projekt_url', adress) end, 1, 'gick',
      case when d ? 'saknas' then 'ofullstandig' else 'klar' end, brist, bas + (d ->> 'min')::numeric * interval '1 minute',
      case when d ? 'saknas' then null else now() end);
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  return plan;
end $f$;
create temp table fall517 (namn text primary key, plan uuid, slut text, klara int, ersatta int) on commit drop;
insert into fall517 select x.namn, pg_temp.plan517(x.delar::jsonb), pg_temp.sha(x.slut), x.klara, x.ersatta from (values
  ('alla fulla', '[{"last":"0","merge":"a","min":1},{"last":"a","merge":"b","min":2}]', 'b', 2, 0),
  ('alla fulla med uppehåll', '[{"last":"0","merge":"a","min":1},{"last":"x","merge":"b","min":3}]', 'b', 2, 0),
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
  -- Kvittona skrivna i omvänd ordning: del 1 lades in först men fick sitt kvitto sist. Kvittots tid får inte peka ut den.
  ('kvitton i omvänd ordning', '[{"last":"0","merge":"a","min":9,"start":1,"klar":2},{"last":"x","merge":"b","min":5}]', null, 2, 0),
  ('uppdraget avslutat i samma stund som nästa hämtades', '[{"last":"0","merge":"a","min":1},{"last":"x","merge":"b","min":5,"start":1}]', null, 2, 0),
  ('uppdraget före är inte avslutat', '[{"last":"0","merge":"a","min":1,"klar":null},{"last":"x","merge":"b","min":5}]', null, 2, 0),
  ('okänt när uppdraget hämtades', '[{"last":"0","merge":"a","min":1},{"last":"x","merge":"b","min":5,"start":null}]', null, 2, 0),
  -- Körs ett uppdrag igen kan tiderna korsa varandra. Två möjliga slutreleaser är ingen slutrelease, och inget fel.
  ('båda kedjorna ser ut att vara sist', '[{"last":"0","merge":"a","min":1,"start":9},{"last":"x","merge":"b","min":2,"start":8}]', null, 2, 0),
  ('ofullständigt utan angiven brist', '[{"last":"0","merge":"a","min":1,"saknas":[]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('delen är inte godkänd', '[{"last":"0","merge":"a","min":1,"order":"underkand"},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('annan PR', '[{"last":"0","merge":"a","min":1,"pr":99,"saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('annan adress', '[{"last":"0","merge":"a","min":1,"adress":"https://zeus-annan.vercel.app","saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('annan projektadress', '[{"last":"0","merge":"a","min":1,"projekt_url":"https://zeus-annan.vercel.app","saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":2}]', null, 1, 0),
  ('projektet är inte publicerat', '[{"last":"0","merge":"a","min":1,"saknas":["publiceringsgrind"],"opublicerad":1},{"last":"a","merge":"b","min":2}]', null, 0, 0),
  ('två delar på samma release', '[{"last":"0","merge":"a","min":1},{"last":"x","merge":"a","min":2}]', null, 2, 0),
  ('slutreleasen är inte sista delen', '[{"last":"0","merge":"a","min":1,"saknas":["publiceringsgrind"]},{"last":"b","merge":"c","min":3},{"last":"a","merge":"b","min":2}]', 'c', 3, 1),
  -- Granskningsrunda 2: del 1:s eget krav föll eller kördes inte. En senare del ersätter det bara om dess godkända prov hade kravet.
  ('underkänt krav som ingen senare del har', '[{"last":"0","merge":"a","min":1,"klart":"WEBBPROV: start | text | Starta spelet","saknas":["webblasarprov"]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"webbprov","id":"om","art":"text","varde":"Om oss"}]}]', null, 1, 0),
  ('underkänt krav som en senare del klarade', '[{"last":"0","merge":"a","min":1,"klart":"WEBBPROV: start | text | Starta spelet","saknas":["webblasarprov"]},
     {"last":"a","merge":"b","min":2,"saknas":["publiceringsgrind"],"krav":[{"typ":"sida"},{"typ":"webbprov","id":"start","art":"text","varde":"Starta spelet"}]},
     {"last":"b","merge":"c","min":3}]', 'c', 3, 2),
  ('kravet klarades bara före delen', '[{"last":"0","merge":"a","min":1,"krav":[{"typ":"sida"},{"typ":"webbprov","id":"start","art":"text","varde":"Starta spelet"}]},
     {"last":"a","merge":"b","min":2,"klart":"WEBBPROV: start | text | Starta spelet","saknas":["webblasarprov"]},{"last":"b","merge":"c","min":3}]', null, 2, 0),
  ('kravet föll också i den senare delen', '[{"last":"0","merge":"a","min":1,"klart":"WEBBPROV: start | text | Starta spelet","saknas":["webblasarprov"]},
     {"last":"a","merge":"b","min":2,"saknas":["webblasarprov"],"krav":[{"typ":"sida"},{"typ":"webbprov","id":"start","art":"text","varde":"Starta spelet"}]},
     {"last":"b","merge":"c","min":3}]', null, 1, 0),
  -- Granskningsrunda 3: fler sidor är ett svagare krav för formulär, betalning och inloggning, men ett starkare för sida.
  ('formuläret godkändes på en annan sida', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"formular","sidor":["/anmalan"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"formular","sidor":["/anmalan","/kontakt"]}]}]', null, 1, 0),
  ('köpet godkändes på en annan sida', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"betalning","sidor":["/kop"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"betalning","sidor":["/kop","/medlem"]}]}]', null, 1, 0),
  ('formuläret godkändes på samma sida', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"formular","sidor":["/anmalan"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"formular","sidor":["/anmalan"]}]}]', 'b', 2, 1),
  ('inloggningen fanns redan på startsidan', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"inloggning","sidor":["/konto"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"inloggning"}]}]', 'b', 2, 1),
  ('sidan svarade i den senare delen', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"sida","sidor":["/om"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"sida","sidor":["/om","/kontakt"]}]}]', 'b', 2, 1),
  ('sidan prövades inte i den senare delen', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"sida","sidor":["/om","/kontakt"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"sida","sidor":["/om"]}]}]', null, 1, 0),
  -- Kravet står bara i kvittot: orderns krav räknas nu utan det, till exempel sedan flödesprovet stängts av.
  ('flödet föll och räknas inte längre', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"flode","id":"kop"}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"priser"}]}]', null, 1, 0),
  -- Granskningsrunda 4: flödets steg i annan ordning är ett annat krav, och slutreleasens uppdrag pågår när kvittot blir klart.
  ('flödet hade stegen i annan ordning', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"],"krav":[{"typ":"flode","id":"kop","steg":["/a","/b"]}]},
     {"last":"a","merge":"b","min":2,"krav":[{"typ":"sida"},{"typ":"flode","id":"kop","steg":["/b","/a"]}]}]', null, 1, 0),
  ('uppdraget i slutreleasen pågår', '[{"last":"0","merge":"a","min":1,"saknas":["webblasarprov"]},{"last":"a","merge":"b","min":2,"klar":null}]', 'b', 2, 1),
  ('kvittot skrevs innan den underkända delen var klar', '[{"last":"0","merge":"a","min":1,"klar":3,"saknas":["webblasarprov"]},{"last":"a","merge":"b","min":2,"klar":null}]', null, 1, 0),
  ('adressen fanns inte vid del 1', '[{"last":"0","merge":"a","min":1,"saknas":["vercel_status","publiceringsgrind","webblasarprov","projekt_url","besoksrad"]},{"last":"a","merge":"b","min":2}]', 'b', 2, 1),
  ('obruten kedja', '[{"last":"0","merge":"a","min":1,"saknas":["publiceringsgrind"]},{"last":"a","merge":"b","min":3}]', 'b', 2, 1),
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
   where (l.f).ersatta = 0 and l.namn <> 'alla fulla med uppehåll' and l.v is distinct from f.v limit 1;
  if found then raise exception '517: "%" ändrades', r.namn; end if;
  if (select v ->> 'slutlig_mergad_sha' from fore517 where namn = 'sista bär') is not null then
    raise exception '517: provet visar inte felet före 517';
  end if;
  -- Den ersatta delen bär bara fält som inte ändras när kvittot bedöms om (392 jämför listan ordagrant).
  if (select array(select jsonb_object_keys(v #> '{klara,1}') order by 1) from pg_temp.lage517() where namn = 'sista bär')
       <> array['adress','del_nr','ersatt_av','head_sha','last_commit','mergad_sha','order_id','pr_nummer'] then
    raise exception '517: den ersatta delen har fel fält';
  end if;
  -- Projektbygget (388), produktbeviset (410) och fasgrinden följer slutreleasen.
  -- Planens sista kvitto blir klart som i drift, så att triggern avgör.
  create temp table svar517 on commit drop as
    select f.namn, p.project_id, (select q.order_id from zeus_byggorder o join zeus_projekt_leveranskvitton q on q.order_id = o.id
      where o.plan_id = p.id and q.status = 'klar' order by q.created_at desc limit 1) sist
    from fall517 f join zeus_byggplaner p on p.id = f.plan where f.namn in ('alla fulla', 'sista bär', 'slutreleasen är inte sista delen', 'mittendelen är full, den sista inte');
  perform set_config('session_replication_role', 'replica', true);
  update zeus_projekt_leveranskvitton set status = 'ofullstandig', klar_at = null, saknas = '{besoksrad}' where order_id in (select sist from svar517);
  -- Molnet skriver kvittot innan uppdraget avslutas (cloud/projektpr.py), så triggern körs medan uppdraget pågår.
  create temp table klart517 on commit drop as select t.id, t.completed_at from agent_tasks t
    join zeus_byggorder o on o.task_id = t.id where o.id in (select sist from svar517);
  update agent_tasks set status = 'running', completed_at = null where id in (select id from klart517);
  insert into zeus_projekt_besok (id, project_id, typ, sokvag, besokare) overriding system value
    select distinct q.besok_id, (select project_id from svar517 limit 1), 'sidvisning', '/', repeat('a', 64)
    from zeus_projekt_leveranskvitton q where q.order_id in (select sist from svar517) and q.besok_id is not null
    on conflict (id) do nothing;
  perform set_config('session_replication_role', 'origin', true);
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_projekt_leveranskvitton set status = 'klar', klar_at = now(), saknas = '{}' where order_id in (select sist from svar517);
  perform set_config('zeus.leveranskvitto_fn', '', true);
  for r in select v.namn, x.klar, x.ersatta, x.grind, (b.status, b.senaste_commit is not distinct from pg_temp.sha(x.slut),
               coalesce(b.sammanfattning, '') like x.text || '%', (zeus_produktbevis_410(v.project_id) ->> 'ersatta')::int,
               (select g.bevis || case when g.uppfylld then ' ja' else ' nej' end from zeus_fasgrind_status g
                 where g.project_id = v.project_id and g.kalla = 'zeus_projekt_leveranskvitton' limit 1))::text svar,
             (case when x.klar then 'klar' else 'bygger' end, true, true, x.ersatta, x.grind)::text ratt
           from svar517 v join zeus_projektbyggen b using (project_id) join (values
             ('alla fulla', true, 'b', 'Leveranskvitton klara för alla 2 delar', 0,
              'Plan v1: 2 av 2 delar med fullt leveranskvitto på release ' || left(pg_temp.sha('b'), 12) || ' ja'),
             ('sista bär', true, 'c', 'Slutreleasen har fullt leveranskvitto och bär alla 4 delar', 3,
              'Plan v1: 4 av 4 delar levererade, 3 ersatta av slutreleasen på release ' || left(pg_temp.sha('c'), 12) || ' ja'),
             ('slutreleasen är inte sista delen', true, 'c', 'Slutreleasen har fullt leveranskvitto och bär alla 3 delar', 1,
              'Plan v1: 3 av 3 delar levererade, 1 ersatta av slutreleasen på release ' || left(pg_temp.sha('c'), 12) || ' ja'),
             ('mittendelen är full, den sista inte', false, null, '', 0,
              'Plan v1: 1 av 3 delar med fullt leveranskvitto, ingen gemensam release nej')) x(namn, klar, slut, text, ersatta, grind) using (namn) loop
    if r.svar is distinct from r.ratt then raise exception '517: "%" gav % i stället för %', r.namn, r.svar, r.ratt; end if;
  end loop;
  perform set_config('session_replication_role', 'replica', true);
  update agent_tasks t set status = 'completed', completed_at = k.completed_at from klart517 k where k.id = t.id;
  -- Ägarens återställning av koden (210) under planen och före slutreleasen: ingen slutrelease, vilket utfall 210 än skrev.
  -- Före planen och efter slutreleasen ändrar den inget, och aldrig när alla delar har fullt kvitto. Tiderna är minuter in i planen.
  insert into zeus_kod_aterstallningar (project_id, overstyrning_id, order_id, repo, mal_sha, status, pr_nummer, ny_sha, skapad_at)
  select p.project_id, 1, (select o.id from zeus_byggorder o where o.plan_id = p.id limit 1), 'zeus-projekt/prov-517', repeat('a', 40), 'klar', 9,
         repeat('b', 40), now()
    from fall517 f join zeus_byggplaner p on p.id = f.plan where f.namn in ('sista bär', 'obruten kedja', 'alla fulla', 'alla fulla med uppehåll');
  for r in select * from (values ('före planen', 'klar', -9, -8, true), ('i uppehållet', 'klar', 1.5, 2, false),
             ('mellan inläggning och kvitto', 'klar', 0.6, 0.8, false), ('för hand', 'misslyckad', 1.5, 2, false),
             ('pågår', 'pagar', 1.5, null, false), ('begärd före planen, inte avslutad', 'begard', -9, null, false),
             ('medan den sista delen byggs', 'klar', 2.7, 2.8, false), ('efter slutreleasen', 'klar', 9, 10, true)) x(namn, status, fran, till, bar) loop
    update zeus_kod_aterstallningar set status = r.status, skapad_at = now() - interval '1 day' + r.fran * interval '1 minute',
           klar_at = now() - interval '1 day' + r.till * interval '1 minute' where repo = 'zeus-projekt/prov-517';
    if (select (v ->> 'slutlig_mergad_sha') is not null from pg_temp.lage517() where namn = 'sista bär') <> r.bar then
      raise exception '517: återställningen "%" gav fel slutrelease', r.namn;
    end if;
    if exists (select from pg_temp.lage517() where namn in ('obruten kedja', 'alla fulla med uppehåll')
                and ((v ->> 'slutlig_mergad_sha') is not null) <> r.bar) then
      raise exception '517: återställningen "%" gav fel slutrelease i en obruten kedja eller med alla delar fulla', r.namn;
    end if;
    if (select v ->> 'slutlig_mergad_sha' from pg_temp.lage517() where namn = 'alla fulla') is null then
      raise exception '517: återställningen "%" ändrade en plan där alla delar har fullt kvitto', r.namn;
    end if;
  end loop;
  delete from zeus_kod_aterstallningar where repo = 'zeus-projekt/prov-517';
  perform set_config('session_replication_role', 'origin', true);
end $prov$;

\ir ../../supabase/rollback/517_slutrelease.sql
\ir ../../supabase/rollback/517_slutrelease.sql
do $ater$
begin
  if exists (select 1 from pg_temp.lage517() l join fore517 f using (namn) where l.v is distinct from f.v)
     or to_regprocedure('public.zeus_selftest_slutrelease_517()') is not null
     or to_regprocedure('public.zeus_projektbygge_slutrelease_517(uuid)') is not null then
    raise exception '517: återställningen gav inte 390:s läsning';
  end if;
end $ater$;
rollback;
\echo '517 OK: fyrtiotvå fall, triggern, självtest och återställning'
