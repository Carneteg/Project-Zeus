-- 399: driftens läge 2026-12-02 återskapat. Körs av tests/db/avstamning_399.sh med -v fore=1 (före 399, i en kastbar
-- kopia) och -v fore=0 (efter 399). Allt i en transaktion som rullas tillbaka.
-- Arbetsytan har en Anthropic-nyckel. claude-opus-5-5 står i reconcile efter ett anrop som fick HTTP 200 men vars
-- bokföring föll (264 släppte raden som osaker efter 67 minuter, uppdraget failed). claude-sonnet-5-5 är tillgänglig.
\set ON_ERROR_STOP on
begin;
create temporary table prov399(k text primary key, v text) on commit drop;
create function pg_temp.ok399(p_ok boolean, p_namn text) returns void language plpgsql as $$
begin
  if p_ok is not true then raise exception '399 FEL: %', p_namn; end if;
  raise notice '399 OK: %', p_namn;
end $$;
create function pg_temp.v(p_k text) returns uuid language sql as $$ select v::uuid from prov399 where k = p_k $$;
create function pg_temp.grind(p_model text, p_intern boolean default false) returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  r := case when p_intern then zeus_modellanslutning_gate_intern_279(pg_temp.v('w'), 'anthropic', p_model)
            else zeus_modellanslutning_gate(pg_temp.v('w'), 'anthropic', p_model) end;
  perform set_config('request.jwt.claims', '', true);
  return r;
end $$;

do $fixtur$
declare
  w uuid; s record; t uuid; l uuid; gv record; slug text := 'prov-399-' || left(gen_random_uuid()::text, 8);
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  select version, sha256 into gv from zeus_styrkontrakt_aktiv();
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform zeus_testhjalp_projekt_nycklar();
  insert into zeus_workspaces(slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (slug, '399 prov', 'autonom', 100, 'aktiv', true, true, array['anthropic']) returning id into w;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_secret_save('anthropic', '399 prov', 'synthetic-never-used-399', array[slug]);
  perform set_config('request.jwt.claims', '', true);
  select id, grupp_id, nyckel_satt_den into s from zeus_secrets where workspace_id = w and kind = 'anthropic' and aktiv
   order by nyckel_satt_den desc, id limit 1;
  insert into agent_tasks (goal, status, workspace_id) values ('[TEXTLÄGE] prov 399', 'failed', w) returning id into t;
  insert into zeus_vaxel_log(workspace_id, task_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                             styrkontrakt_version, styrkontrakt_sha256, created_at)
    values (w, t, 'skriva', 'anthropic', 'claude-opus-5-5', 'reserverad', 4.4430, 'prov-399:' || gen_random_uuid(), 'selftest',
            gv.version, gv.sha256, now() - interval '23 hours') returning id into l;
  -- Tidpunkten sätts av databasen vid insert; anropet är från 03:33 UTC, raden släpptes 67 minuter senare.
  alter table zeus_vaxel_log disable trigger user;
  update zeus_vaxel_log set created_at = now() - interval '23 hours' where id = l;
  alter table zeus_vaxel_log enable trigger user;
  update zeus_vaxel_log set status = 'osaker',
         fel = 'claude-opus-5-5: bokforing_misslyckades; reservation behålls; HTTP 200; 264: släppt som osaker'
   where id = l;
  insert into zeus_modellanslutningar(workspace_id, provider, model, klass, capability, status, reason, secret_id, secret_group,
                                      secret_set_at, last_anrop_id, affected_tasks, blocked_step)
    values (w, 'anthropic', 'claude-opus-5-5', 'skriva', 'tools', 'reconcile', 'temporary', s.id, s.grupp_id, s.nyckel_satt_den,
            l, array[t], 'Avstämning av möjlig verkställighet eller kostnad');
  insert into zeus_modellanslutningar(workspace_id, provider, model, klass, capability, status, reason, secret_id, secret_group,
                                      secret_set_at)
    values (w, 'anthropic', 'claude-sonnet-5-5', 'skriva', 'tools', 'available', 'temporary', s.id, s.grupp_id, s.nyckel_satt_den);
  update zeus_modellanslutningar set updated_at = now() - interval '23 hours' where workspace_id = w;
  insert into prov399 values ('w', w), ('t', t), ('l', l),
    ('c', (select id from zeus_modellanslutningar where workspace_id = w and model = 'claude-opus-5-5'));
end $fixtur$;

\if :fore
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'false'
                     and pg_temp.grind('claude-sonnet-5-5') ->> 'status' = 'reconcile'
                     and pg_temp.grind('claude-sonnet-5-5', true) ->> 'allowed' = 'false',
  'före 399: Opus i reconcile stänger ute Sonnet med samma nyckel (driftens läge 2/12, 23 timmar)');
rollback;
\quit
\endif

-- ---------------------------------------------------------------- efter 399
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'true'
                     and pg_temp.grind('claude-sonnet-5-5') ->> 'status' = 'available'
                     and pg_temp.grind('claude-sonnet-5-5', true) ->> 'allowed' = 'true',
  'Sonnet med samma nyckel släpps när Opus osäkerhet är avgränsad (båda grindarna)');
select pg_temp.ok399(pg_temp.grind('claude-opus-5-5') ->> 'allowed' = 'false'
                     and pg_temp.grind('claude-opus-5-5') ->> 'status' = 'reconcile'
                     and (select status from zeus_vaxel_log where id = pg_temp.v('l')) = 'osaker'
                     and (select kostnad_sek from zeus_vaxel_log where id = pg_temp.v('l')) = 4.4430,
  'Opus själv får inget arbete, och den osäkra raden står kvar med hela beloppet tills ägaren stämt av');
select pg_temp.ok399(pg_temp.grind('obekant-syskon') ->> 'allowed' = 'true',
  'en ospårad modell med samma nyckel spärras inte heller av det avgränsade läget');

-- Varje gräns spärrar som före 399 (en i taget, återställd efteråt).
savepoint g;
alter table zeus_vaxel_log disable trigger user;
update zeus_vaxel_log set created_at = now() - interval '30 minutes' where id = pg_temp.v('l');
alter table zeus_vaxel_log enable trigger user;
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'false', 'ett osäkert anrop yngre än 60 minuter spärrar syskonen');
rollback to savepoint g;
do $$ begin perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'running' where id = pg_temp.v('t'); end $$;
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'false', 'ett osäkert anrop i ett pågående uppdrag spärrar syskonen');
rollback to savepoint g;
alter table zeus_vaxel_log disable trigger user;
insert into zeus_vaxel_log(workspace_id, klass, provider, model, status, kostnad_sek, idempotency_key, exekverare,
                           styrkontrakt_version, styrkontrakt_sha256)
  select pg_temp.v('w'), 'skriva', 'anthropic', 'claude-opus-5-5', 'reserverad', 0.5, 'prov-399-levande', 'selftest', version, sha256
    from zeus_styrkontrakt_aktiv();
alter table zeus_vaxel_log enable trigger user;
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'false', 'ett levande anrop (reserverad) spärrar syskonen');
rollback to savepoint g;
update zeus_modellanslutningar set reason = 'credits' where id = pg_temp.v('c');
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'false', 'kreditorsak spärrar syskonen');
rollback to savepoint g;
alter table zeus_modellanslutning_prov disable trigger user;
insert into zeus_modellanslutning_prov(connection_id, status, automatic, connection_version, reason)
  values (pg_temp.v('c'), 'reconcile', true, 1, 'lease_expired');
alter table zeus_modellanslutning_prov enable trigger user;
select pg_temp.ok399(pg_temp.grind('claude-sonnet-5-5') ->> 'allowed' = 'false', 'ett kontrollprov i reconcile spärrar syskonen');
rollback to savepoint g;

-- Svepet: ett ärende hos claude för reconcile äldre än en timme, ett per anslutning och anrop, stängt när läget är över.
select zeus_avstamning_baslinje_svep_399();
select zeus_avstamning_baslinje_svep_399();
select pg_temp.ok399((select count(*) from zeus_arende where kalla = 'vaxel_avstamning' and status = 'oppen'
                        and ansvarig = 'claude' and underlag ->> 'connection_id' = pg_temp.v('c')::text) = 1,
  'reconcile äldre än en timme blir ett ärende hos claude, och ett andra svep öppnar inget nytt');
update zeus_modellanslutningar set status = 'unavailable' where id = pg_temp.v('c');
select zeus_avstamning_baslinje_svep_399();
select pg_temp.ok399((select status from zeus_arende where kalla = 'vaxel_avstamning'
                        and underlag ->> 'connection_id' = pg_temp.v('c')::text) = 'lost',
  'ärendet stängs när anslutningen inte längre står i reconcile');
update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
select pg_temp.ok399(zeus_avstamning_baslinje_svep_399() = 0, 'nödstoppet stoppar svepet');
update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
-- ---------------------------------------------------------------- baslinjen: två projekt parallellt
-- Projekt A:s analys faller på Växelns 409 ingen_modell (tekniskt fel), projekt B:s på ett vanligt fel. A:s fel förbrukar
-- inget försök och ger ingen tät loop; 399:s svep beställer om A i lugn takt och stänger A:s 386-ärende. B hanteras av
-- 386 som förut och påverkas inte av A. (Hanteringen anropas direkt: 386:s trigger lämnar uppdrag som skapats i samma
-- transaktion åt svepet.)
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
update agent_tasks set status = 'cancelled' where status = 'pending' and goal like '[TEXTLÄGE] [PROJEKTANALYS %';
create function pg_temp.projekt399(p_namn text) returns uuid language plpgsql as $$
declare p uuid;
begin
  insert into board_projects (name, thesis, status) values ('Prov 399 ' || p_namn, 'Prov för 399. Rullas tillbaka.', 'aktiv')
  returning id into p;
  insert into prov399 values ('p' || p_namn, p);
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'svep') on conflict (project_id) do nothing;
  insert into zeus_projekt_underlag_ko (project_id, behovs, omgang, retry_at) values (p, false, 1, now() + interval '1 day')
    on conflict (project_id) do update set behovs = false, omgang = 1, retry_at = now() + interval '1 day';
  insert into zeus_projekt_utdrag (project_id, omgang, kalla, sokvag, sha, text, last) values
   (p, 1, 'ide', 'ide/kort', repeat('a', 64), 'Projektets godkända idé. Inget repo och inga ägarfiler.', true);
  perform set_config('zeus.forstaelse_fn', '', true);
  return p;
end $$;
create function pg_temp.falla399(p_task uuid, p_fel text) returns void language plpgsql as $$
begin
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'failed', error = p_fel, i_felko = true, felko_at = now(),
         felko_orsak = 'Felet går inte att lösa genom att köra igen.' where id = p_task;
  perform set_config('zeus.uppdrag_fn', '', true);
end $$;
create function pg_temp.antal399(p uuid) returns int language sql as $$
  select count(*)::int from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
$$;
select pg_temp.projekt399('A'), pg_temp.projekt399('B');
insert into prov399 values ('a1', zeus_projektanalys_begar(pg_temp.v('pA'), null)), ('b1', zeus_projektanalys_begar(pg_temp.v('pB'), null));
select pg_temp.falla399(pg_temp.v('a1'), 'växeln HTTP 409 ingen_modell: ingen kandidat har förmåga, tillgänglighet och kostnad; en modell som inte har kvitterat sitt senaste arbete får inget mer (driftstörning)');
select pg_temp.falla399(pg_temp.v('b1'), 'Modellsvaret nådde max_tokens.');
select pg_temp.ok399(zeus_baslinje_omforsok_hantera_386(pg_temp.v('a1')) is null and pg_temp.antal399(pg_temp.v('pA')) = 1
                     and zeus_baslinje_omforsok_hantera_386(pg_temp.v('b1')) = 'omforsok' and pg_temp.antal399(pg_temp.v('pB')) = 2,
  'A:s tekniska fel ger ingen omedelbar omkörning i 386; B:s vanliga fel görs om av 386 som förut');
-- Driftens läge: 386 hade redan öppnat sitt ärende för A ("Baslinjeanalysen nekades igen").
select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'baslinje_omforsok',
  'signatur', 'baslinje386:' || pg_temp.v('pA') || ':1', 'ansvarig', 'claude', 'project_id', pg_temp.v('pA'),
  'migration', '386', 'rubrik', 'Baslinjeanalysen nekades igen: Prov 399 A'));
select zeus_avstamning_baslinje_svep_399();
select pg_temp.ok399(pg_temp.antal399(pg_temp.v('pA')) = 2 and pg_temp.antal399(pg_temp.v('pB')) = 2
                     and exists (select 1 from agent_events e where e.task_id = pg_temp.v('a1') and e.event_type = 'baslinje_omforsok_399')
                     and (select status from zeus_arende where kalla = 'baslinje_omforsok' and project_id = pg_temp.v('pA')) = 'lost'
                     and (select not i_felko from agent_tasks where id = pg_temp.v('a1')),
  'svepet beställer om A, stänger A:s 386-ärende och avfärdar originalet ur felkön; B rörs inte');
-- A:s nya uppdrag faller också tekniskt: inget nytt försök inom 55 minuter.
select pg_temp.falla399((select id from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || pg_temp.v('pA') || ']%'
                           and status = 'pending'), 'växeln HTTP 409 ingen_modell: x');
select zeus_avstamning_baslinje_svep_399();
select pg_temp.ok399(pg_temp.antal399(pg_temp.v('pA')) = 2, 'högst ett tekniskt omförsök per 55 minuter (ingen tät loop)');
-- Sex försök på ett dygn: ett ärende hos claude är slutsteget, inget nytt uppdrag.
update agent_events set created_at = now() - interval '2 hours' where event_type = 'baslinje_omforsok_399';
insert into agent_events (event_type, data, created_at)
  select 'baslinje_omforsok_399', jsonb_build_object('project_id', pg_temp.v('pA')), now() - interval '3 hours' from generate_series(1, 5);
-- 386 hann öppna ett nytt ärende för A (omgång 2); vid taket ska det stängas så att A har ett öppet ärende, inte två.
select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'baslinje_omforsok',
  'signatur', 'baslinje386:' || pg_temp.v('pA') || ':2', 'ansvarig', 'claude', 'project_id', pg_temp.v('pA'),
  'migration', '386', 'rubrik', 'Baslinjeanalysen nekades igen: Prov 399 A'));
select zeus_avstamning_baslinje_svep_399();
select pg_temp.ok399(pg_temp.antal399(pg_temp.v('pA')) = 2
                     and exists (select 1 from zeus_arende where kalla = 'baslinje_tekniskt' and project_id = pg_temp.v('pA')
                                   and status = 'oppen' and ansvarig = 'claude'),
  'efter sex tekniska försök på ett dygn blir det ett ärende hos claude och inget nytt uppdrag');
select pg_temp.ok399((select count(*) from zeus_arende where project_id = pg_temp.v('pA') and status in ('oppen', 'pagar')
                        and kalla in ('baslinje_omforsok', 'baslinje_tekniskt')) = 1
                     and not exists (select 1 from zeus_arende where kalla = 'baslinje_omforsok' and project_id = pg_temp.v('pA')
                                       and status in ('oppen', 'pagar')),
  'vid taket stängs A:s öppna 386-ärende (lost): ett ärende för projektet, inte två');

rollback;
