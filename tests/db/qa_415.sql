-- 415: QA-rollens beteende i en transaktion som rullas tillbaka (tests/db/qa_415.sh, kastbar kopia).
-- Två projekt: Elpris (aktiv, en plan med tre ordrar och kvitton i driftens form) och Paus (pausat). Modellsvaret är en
-- fixtur; kön, kvittot, roll-loggen, ärendena och taket är riktiga databasvägar. Varje prov ger en rad "nr | text | t";
-- skriptet räknar raderna.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_qa415_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '415 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = '25' where nyckel in ('roller.kr_per_dygn', 'projektledare.kr_per_dygn');
update zeus_installningar set varde = '10' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = 'true' where nyckel = 'qa.automatisk';
create temp table prov415(nr int primary key, text text not null, ok boolean not null) on commit drop;

create function pg_temp.projekt(p_id uuid, p_namn text, p_status text) returns uuid
language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  ide uuid;
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-qa415-' || right(p_id::text, 2), p_namn || ': visa dagens elpris.', p_status, 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, p_namn, jsonb_build_object('problem', p_namn), 'tobias', 'godkand', p_id) returning id into ide;
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                  kommentar, kalla, acceptanskriterier)
  values (p_id, ide, 0, 0, 0, '{}', 'Isolerat mandat för 415.', 'import', '["Dagens timpriser visas i öre per kWh", "Sidan laddar på under tre sekunder", "Priskällan och tiden anges på sidan"]');
  return p_id;
end $$;

create function pg_temp.plan(p_projekt uuid) returns uuid
language plpgsql as $$
declare
  v uuid;
  d jsonb := (select jsonb_agg(jsonb_build_object('nr', n, 'titel', 'Del ' || n, 'mal', 'Del ' || n || ' i prov 415',
    'klart_nar', jsonb_build_array('Del ' || n || ' fungerar'), 'sokvagar', '["index.html"]'::jsonb,
    'uppskattad_sek', 10, 'klass', 'koda-liten', 'gap_steg', 1) order by n) from generate_series(1, 4) n);
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (p_projekt, 1, d, 40, encode(sha256(convert_to(p_projekt || '|1|' || d, 'UTF8')), 'hex'),
          'godkand', 'Godkänt underlag för prov 415.', now() - interval '2 hours')
  returning id into v;
  perform set_config('zeus.byggorder_fn', '', true);
  return v;
end $$;

-- En godkänd order med två klart-när-krav och ett leveranskvitto (klar eller ofullstandig) i driftens form.
create function pg_temp.order_kvitto(p_projekt uuid, p_plan uuid, p_del int, p_klar boolean) returns uuid
language plpgsql as $$
declare
  o uuid := gen_random_uuid();
  head text := repeat(to_hex(p_del), 40);
  adress text := 'https://zeus-prov-qa415-' || right(p_projekt::text, 2) || '.vercel.app';
  besok bigint;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (id, project_id, plan_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha)
  values (o, p_projekt, p_plan, p_del, (select count(*) from zeus_byggorder x where x.plan_id = p_plan and x.del_nr = p_del), 'Del ' || p_del || ': dagens timpriser', 'Startsidan visar dagens timpriser.',
          array['Startsidan visar 24 timpriser i öre per kWh', 'Sidan svarar med HTTP 200'], array['index.html'], 10,
          'granskas', 415 + p_del, head);
  update zeus_byggorder set status = 'godkand' where id = o;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
  values (p_projekt, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', 'lk-' || p_del),
          repeat('b', 64), now() - interval '5 minutes') returning id into besok;
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  if p_klar then
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha,
      mergad_sha, vercel_status, adress, webblasarprov, webblasarprov_at, prov_start_at, projekt_url, besok_id, korning,
      status, klar_at)
    values (o, p_projekt, 'lk-' || substr(replace(o::text, '-', ''), 1, 16), head, 415 + p_del, head, head, head, 'klar', adress,
      '{"gick":true,"priser":24,"fakta":{"http_status":200,"text_tecken":900}}', now() - interval '4 minutes',
      now() - interval '5 minutes', adress, besok, 'gick', 'klar', now() - interval '3 minutes');
  else
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, mergad_sha, adress, status, saknas)
    values (o, p_projekt, 'lk-' || substr(replace(o::text, '-', ''), 1, 16), head, adress, 'ofullstandig', '{webblasarprov}');
  end if;
  perform set_config('zeus.leveranskvitto_fn', '', true);
  return o;
end $$;

create function pg_temp.qa_uppdrag(p_order uuid) returns uuid language sql as $$
  select t.id from agent_tasks t join agent_events e on e.task_id = t.id and e.event_type = 'roll_vackt'
   where (e.data -> 'ref' ->> 'order_id')::uuid = p_order order by e.id desc limit 1
$$;

create function pg_temp.svara(p_task uuid, p_json text) returns void language plpgsql as $$
begin
  update agent_tasks set status = 'running', started_at = now() where id = p_task;
  update agent_tasks set status = 'completed', completed_at = now(),
         result = E'Provet är gjort.\n```json\n' || p_json || E'\n```' where id = p_task;
end $$;

do $prov$
declare
  p uuid := '41200000-0000-4000-8000-000000000001';
  pp uuid := '41200000-0000-4000-8000-000000000002';
  pl uuid;
  o1 uuid; o2 uuid; o3 uuid; o4 uuid; o5 uuid; o6 uuid;
  t uuid; t2 uuid;
  r jsonb;
  n int;
  g text;
  rader_fore int;
  orders_fore int;
  ok_godkand text := '{"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.priser=24"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}],"sammanfattning":"Båda kraven är uppfyllda."}';
  ok_underkand text := '{"utfall":"underkand","krav":[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser=24"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}],"fel":{"krav":"K1","steg":["Öppna startsidan på mobil","Läs prislistan"],"forvantat":"24 timpriser i öre per kWh","faktiskt":"Priserna visas i kr utan enhet"},"sammanfattning":"Enheten saknas."}';
begin
  perform pg_temp.projekt(p, 'Elpris 415', 'aktiv');
  perform pg_temp.projekt(pp, 'Paus 415', 'pausad');
  pl := pg_temp.plan(p);

  -- 1. Ett klart kvitto väcker QA; ett ofullständigt gör det inte.
  o1 := pg_temp.order_kvitto(p, pl, 1, true);
  o4 := pg_temp.order_kvitto(p, pl, 4, false);
  t := pg_temp.qa_uppdrag(o1);
  g := (select goal from agent_tasks where id = t);
  insert into prov415 values (1, 'Ett klart leveranskvitto väcker QA med rollens huvud, klassen granska, standardbudgeten, rollpaketets sha256 och orderns krav som K1 och K2; ett ofullständigt kvitto väcker inte QA',
    t is not null
    and g like '[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || p || '] Rollpaket (styrkontrakt, sha256 %'
    and g like '%"id": "K1", "text": "Startsidan visar 24 timpriser i öre per kWh"%'
    and g like '%"status": "klar"%'
    and (select budget_sek from agent_tasks where id = t) = 10
    and (select e.data ->> 'rollpaket_sha256' from agent_events e where e.task_id = t and e.event_type = 'roll_vackt')
        = encode(sha256(convert_to(zeus_qa_rollpaket_415(), 'UTF8')), 'hex')
    and pg_temp.qa_uppdrag(o4) is null);

  -- 2. Inget andra uppdrag för samma order medan det första är öppet.
  r := zeus_qa_vack_415(o1, 'svep');
  insert into prov415 values (2, 'Ett andra QA-uppdrag för samma order läggs inte medan det första är öppet',
    (r ->> 'lagt')::boolean is false and r ->> 'hinder' = 'ett QA-uppdrag för ordern pågår'
    and (select count(*) from agent_events e where e.event_type = 'roll_vackt' and (e.data -> 'ref' ->> 'order_id')::uuid = o1) = 1);

  -- 3. Godkänt svar: prov, roll-logg, inget ärende, inga nya ordrar.
  orders_fore := (select count(*) from zeus_byggorder);
  rader_fore := (select count(*) from zeus_arende);
  perform pg_temp.svara(t, ok_godkand);
  insert into prov415 values (3, 'Ett giltigt godkänt svar ger ett godkänt prov med kvittots läge, en rad i roll-loggen (qa, klar) och inget ärende, ingen order och inget nytt uppdrag',
    exists (select 1 from zeus_qa_prov q where q.task_id = t and q.utfall = 'godkand' and q.order_id = o1
              and q.kvitto_status = 'klar' and jsonb_array_length(q.krav) = 2 and cardinality(q.orsaker) = 0 and q.arende_id is null)
    and exists (select 1 from zeus_rollhandelse h where h.projekt_id = p and h.roll = 'qa' and h.status = 'klar'
                  and h.vad like 'Godkände leveransen Del 1%' and h.belagg like 'zeus_qa_prov %')
    and (select count(*) from zeus_arende) = rader_fore
    and (select count(*) from zeus_byggorder) = orders_fore
    and pg_temp.qa_uppdrag(o1) = t);

  -- 4. Samma kvittoläge provas inte igen, varken av väckningen eller svepet.
  r := zeus_qa_vack_415(o1, 'svep');
  perform zeus_roller_svep_415();
  insert into prov415 values (4, 'Ett redan provat kvitto väcks inte igen, varken direkt eller av svepet',
    (r ->> 'lagt')::boolean is false and r ->> 'hinder' like 'kvittot är redan provat%'
    and pg_temp.qa_uppdrag(o1) = t);

  -- 5. Underkänt med ett fel som går att återskapa: ärende hos zeus och roll-logg med hinder.
  o2 := pg_temp.order_kvitto(p, pl, 2, true);
  t2 := pg_temp.qa_uppdrag(o2);
  perform pg_temp.svara(t2, ok_underkand);
  insert into prov415 values (5, 'Ett underkänt svar med steg, förväntat och faktiskt ger ett underkänt prov, ett ärende (kalla qa, ansvarig zeus) med felet och nästa åtgärd, och roll-loggen hinder',
    exists (select 1 from zeus_qa_prov q join zeus_arende a on a.id = q.arende_id
             where q.task_id = t2 and q.utfall = 'underkand' and q.fel ->> 'faktiskt' = 'Priserna visas i kr utan enhet'
               and a.kalla = 'qa' and a.ansvarig = 'zeus' and a.status = 'oppen' and a.project_id = p and a.order_id = o2
               and a.rubrik like 'QA underkände Del 2%' and a.nasta_atgard like 'Projekt-vd beställer en rättning%')
    and exists (select 1 from zeus_rollhandelse h where h.projekt_id = p and h.roll = 'qa' and h.status = 'hinder'
                  and h.varfor = 'Priserna visas i kr utan enhet'));

  -- 6. Kontrollen nekar och listar alla fel på en gång; ärende; svepet väcker en gång till, sedan inte.
  o3 := pg_temp.order_kvitto(p, pl, 3, true);
  t := pg_temp.qa_uppdrag(o3);
  perform pg_temp.svara(t, '{"utfall":"godkand","krav":[{"id":"K1","utfall":"uppfyllt","belagg":"Jag såg priserna"}]}');
  perform zeus_roller_svep_415();
  t2 := pg_temp.qa_uppdrag(o3);
  perform pg_temp.svara(t2, 'inte json');
  perform zeus_roller_svep_415();
  insert into prov415 values (6, 'Ett svar med belägg utan källa och ett saknat krav nekas med båda orsakerna på en gång och ett ärende; svepet väcker QA en gång till, och efter två nekade svar för samma kvitto inte igen',
    exists (select 1 from zeus_qa_prov q where q.task_id = t and q.utfall = 'nekad' and q.krav is null
              and array_to_string(q.orsaker, '|') like '%pekar inte på underlaget%'
              and array_to_string(q.orsaker, '|') like '%varje krav i underlaget ska besvaras exakt en gång%'
              and q.arende_id is not null)
    and t2 is distinct from t
    and exists (select 1 from zeus_qa_prov q where q.task_id = t2 and q.utfall = 'nekad'
                  and q.orsaker = '{"svaret saknar ett JSON-block med provet"}')
    and pg_temp.qa_uppdrag(o3) = t2
    and (zeus_qa_vack_415(o3, 'svep') ->> 'hinder') like 'två QA-försök%');

  -- 7. Godkänt kräver ett klart kvitto; ofullständigt kräver kan_ej_provas.
  r := zeus_qa_vack_415(o4, 'agaren');
  t := (r ->> 'task_id')::uuid;
  perform pg_temp.svara(t, ok_godkand);
  r := jsonb_build_object('k', zeus_qa_kontroll_415(zeus_qa_underlag_415(o1),
         '{"utfall":"ofullstandigt","krav":[{"id":"K1","utfall":"kan_ej_provas","belagg":"kvitto.webblasarprov saknar enhet"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.webblasarprov.fakta.http_status=200"}]}'),
         'u', zeus_qa_kontroll_415(zeus_qa_underlag_415(o1),
         '{"utfall":"underkand","krav":[{"id":"K1","utfall":"ej_uppfyllt","belagg":"kvitto.webblasarprov.priser"},{"id":"K2","utfall":"uppfyllt","belagg":"kvitto.x"}],"fel":{"krav":"K2","steg":["Öppna"],"forvantat":"abc","faktiskt":"def"}}'));
  insert into prov415 values (7, 'Godkänt för ett ofullständigt kvitto nekas; ofullständigt med ett krav som inte kan provas godkänns av kontrollen; ett fel som pekar på ett uppfyllt krav nekas',
    exists (select 1 from zeus_qa_prov q where q.task_id = t and q.utfall = 'nekad'
              and 'godkänt kräver ett klart leveranskvitto (kvitto.status = klar)' = any(q.orsaker))
    and r -> 'k' ->> 'utfall' = 'ofullstandigt'
    and r -> 'u' ->> 'utfall' = 'nekad' and r -> 'u' -> 'orsaker' ? 'felet ska gälla ett krav som inte är uppfyllt (fel.krav)');

  -- 8. Taket: projektledarens anrop i dag räknas in; 0 kr stänger av; inget uppdrag läggs.
  o5 := pg_temp.order_kvitto(p, pl, 1, false);
  insert into agent_tasks (goal, workspace_id, status, completed_at)
  values ('[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p || '] [KRITISK] Prov 415.', (select id from zeus_workspaces where slug = 'zeus'),
          'completed', now()) returning id into t;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values ((select id from zeus_workspaces where slug = 'zeus'), t, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 16, 'prov');
  r := zeus_qa_vack_415(o5, 'agaren');
  update zeus_installningar set varde = '0' where nyckel = 'roller.kr_per_dygn';
  insert into prov415 values (8, 'Projektledarens 16 kr i dag räknas in i rollernas tak (9 kr kvar räcker inte för 10 kr); taket 0 ger 0 kr kvar; inget uppdrag läggs och väntan loggas',
    (r ->> 'lagt')::boolean is false and r ->> 'hinder' like 'dygnstaket: uppdragets budget 10 kr ryms inte i 9%'
    and (zeus_roll_kvar(p) ->> 'kvar')::numeric = 0
    and pg_temp.qa_uppdrag(o5) is null
    and exists (select 1 from agent_events e where e.event_type = 'roll_vantar' and e.data ->> 'project_id' = p::text));
  update zeus_installningar set varde = '25' where nyckel = 'roller.kr_per_dygn';

  -- 9. Nödstopp och pausat projekt.
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  r := zeus_qa_vack_415(o5, 'agaren');
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  o6 := pg_temp.order_kvitto(pp, pg_temp.plan(pp), 1, true);
  insert into prov415 values (9, 'Nödstoppet och ett pausat projekt lägger inget QA-uppdrag',
    r ->> 'hinder' = 'nödstoppet är på' and pg_temp.qa_uppdrag(o5) is null and pg_temp.qa_uppdrag(o6) is null
    and (zeus_qa_vack_415(o6, 'agaren') ->> 'hinder') = 'projektet är inte aktivt');

  -- 10. Rättigheter: bara service_role väcker; proven skrivs bara av triggern och ändras aldrig.
  n := 0;
  for g in select unnest(array['{"role":"anon"}', '{"role":"authenticated","email":"annan@example.com"}',
                               '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}']) loop
    begin
      perform set_config('request.jwt.claims', g, true);
      perform zeus_qa_vack_415(o5, 'agaren');
    exception when others then
      if sqlerrm = 'zeus_spärr: 415: bara Zeus väcker QA' then n := n + 1; end if;
    end;
  end loop;
  perform set_config('request.jwt.claims', '', true);
  begin
    insert into zeus_qa_prov (project_id, order_id, task_id, utfall) values (p, o5, t, 'godkand');
  exception when others then
    if sqlerrm = 'zeus_spärr: 415: QA:s prov skrivs bara av triggern' then n := n + 1; end if;
  end;
  begin
    update zeus_qa_prov set utfall = 'underkand' where order_id = o1;
  exception when others then
    if sqlerrm = 'zeus_spärr: 415: ett QA-prov ändras och tas aldrig bort' then n := n + 1; end if;
  end;
  insert into prov415 values (10, 'Anon, en inloggad och ägaren nekas väckningen; ett prov kan inte skrivas utan triggern eller ändras',
    n = 5
    and not has_function_privilege('authenticated', 'zeus_qa_vack_415(uuid,text)', 'execute')
    and has_function_privilege('service_role', 'zeus_qa_vack_415(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)', 'execute'));

  -- 11. Ett uppdrag med QA:s huvud som inte lades av väckningen ger inget prov.
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || p || '] Förfalskat uppdrag.',
    (select id from zeus_workspaces where slug = 'zeus')) returning id into t;
  perform pg_temp.svara(t, ok_godkand);
  insert into prov415 values (11, 'Ett uppdrag med QA:s huvud som inte lades av väckningen ger inget prov, bara qa_fel',
    not exists (select 1 from zeus_qa_prov where task_id = t)
    and exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'qa_fel'
                  and e.data ->> 'orsak' like '%lades inte av rollernas väckning%'));

  -- 12. Isolering: en väckning vars order hör till ett annat projekt ger inget prov.
  insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || p || '] Fel projekt.',
    (select id from zeus_workspaces where slug = 'zeus')) returning id into t;
  insert into agent_events (task_id, event_type, data)
  values (t, 'roll_vackt', jsonb_build_object('project_id', p, 'roll', 'qa', 'ref', jsonb_build_object('order_id', o6)));
  perform pg_temp.svara(t, ok_godkand);
  insert into prov415 values (12, 'Ett QA-uppdrag vars order hör till ett annat projekt ger inget prov',
    not exists (select 1 from zeus_qa_prov where task_id = t)
    and exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'qa_fel'
                  and e.data ->> 'orsak' like '%hör inte till projektet%'));

  -- 13. qa.automatisk false: ett klart kvitto väcker inte QA, och svepet gör inget.
  update zeus_installningar set varde = 'false' where nyckel = 'qa.automatisk';
  o5 := pg_temp.order_kvitto(p, pl, 3, true);
  insert into prov415 values (13, 'Med qa.automatisk false väcker ett klart kvitto inte QA och svepet hoppar över',
    pg_temp.qa_uppdrag(o5) is null and zeus_roller_svep_415() ->> 'hoppat' = 'qa.automatisk');

  -- 14. Misslyckade och avbrutna QA-uppdrag räknas: högst två per kvittoläge, sedan ett ärende hos zeus.
  update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  o4 := pg_temp.order_kvitto(p, pl, 4, true);
  r := zeus_qa_vack_415(o4, 'agaren');
  t := (r ->> 'task_id')::uuid;
  update agent_tasks set status = 'running', started_at = now() where id = t;
  update agent_tasks set status = 'failed', completed_at = now(), error = 'Växeln: ingen modell' where id = t;
  r := zeus_qa_vack_415(o4, 'agaren');
  t2 := (r ->> 'task_id')::uuid;
  update agent_tasks set status = 'cancelled', completed_at = now() where id = t2;
  r := zeus_qa_vack_415(o4, 'svep');
  insert into prov415 values (14, 'Ett misslyckat och ett avbrutet QA-uppdrag för samma kvitto räknas som två försök: ett tredje väcks inte, och ett ärende hos zeus (qa:forsok:<order>) säger varför',
    t is not null and t2 is not null and t2 <> t
    and r ->> 'hinder' = 'två QA-försök för samma kvitto; ärendet ligger hos zeus'
    and (select count(*) from agent_events e where e.event_type = 'roll_vackt' and e.data -> 'ref' ->> 'order_id' = o4::text) = 2
    and exists (select 1 from zeus_arende a where a.signatur = 'qa:forsok:' || o4 and a.ansvarig = 'zeus' and a.status = 'oppen'));
end $prov$;

select nr, text, ok from prov415 order by nr;
rollback;
