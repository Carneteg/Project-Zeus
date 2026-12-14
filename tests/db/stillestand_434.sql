-- 434: beteendet i en transaktion som rullas tillbaka (tests/db/stillestand_434.sh, kastbar kopia).
-- Projekt i driftens form 2026-12-08 (läst med SELECT): Vatten och Elpriskollen väntar på ett ärende hos codex,
-- Pant avvaktar medan ärenden ligger hos claude, projektledaren faller på kvoten, byggkön har ett kallhinder eller alla
-- delar beställda. Tiden p_nu skickas in (now() är fast i transaktionen), så "en timme senare" är p_nu = now() + 2 h.
-- Varje prov ger en rad "nr | text | t".
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_st434_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '434 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto');
update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
create temp table prov434(nr int primary key, text text not null, ok boolean not null) on commit drop;

create function pg_temp.projekt(p_id uuid, p_namn text) returns uuid
language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  ide uuid;
  krav text := p_namn || ': visa dagens värde med källa och tid.';
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-st434-' || right(p_id::text, 2), krav, 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, krav, jsonb_build_object('problem', krav), 'tobias', 'godkand', p_id) returning id into ide;
  perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (p_id, ide, 500, 0, 0, '{}', 'Isolerat mandat för 434.', 'import');
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_projekt_satt_produktkrav(p_id, jsonb_build_array(krav), jsonb_build_array(krav), '[]', 'agaren');
  perform set_config('request.jwt.claims', '', true);
  perform zeus_projektledare_start_410(p_id);
  return p_id;
end $$;

create function pg_temp.plan(p_projekt uuid, p_delar jsonb) returns uuid
language plpgsql as $$
declare
  v uuid;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (p_projekt, 1, p_delar, 10, encode(sha256(convert_to(p_projekt || '|1|' || p_delar, 'UTF8')), 'hex'), 'godkand',
          'Godkänt underlag för prov 434.', now() - interval '2 hours')
  returning id into v;
  perform set_config('zeus.byggorder_fn', '', true);
  return v;
end $$;

create function pg_temp.order(p_projekt uuid, p_plan uuid, p_status text) returns uuid
language plpgsql as $$
declare
  o uuid;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, uppdaterad_at)
  values (p_plan, p_projekt, 1, 'Del 1', 'Del 1 i prov 434', array['Del 1 fungerar'], array['index.html'], 10, p_status,
          now() - interval '1 minute')
  returning id into o;
  perform set_config('zeus.byggorder_fn', '', true);
  return o;
end $$;

create function pg_temp.lage(p_projekt uuid, p_lage text, p_orsak text, p_arende uuid default null) returns void
language plpgsql as $$
begin
  update zeus_projektledare_arbete_390 set lage = p_lage, orsak = p_orsak, arende_id = p_arende, task_id = null,
         agarbeslut_id = null, order_id = null, nasta_at = now() + interval '5 minutes', vackt_av = 'tidsgrans'
   where project_id = p_projekt;
end $$;

create function pg_temp.arende(p_projekt uuid, p_ansvarig text, p_kalla text) returns uuid
language sql as $$
  select zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', p_kalla, 'signatur', 'prov434:' || p_projekt,
    'rubrik', 'Återställ saknade leveranskvitton för byggplanens delar', 'ansvarig', p_ansvarig,
    'nasta_atgard', 'Prov 434.', 'project_id', p_projekt));
$$;

create function pg_temp.pl_fel(p_projekt uuid, p_fel text, p_tid timestamptz default now()) returns void
language plpgsql as $$
declare
  t uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  insert into agent_tasks (goal, workspace_id, created_at)
  values ('[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p_projekt || '] [KRITISK] Prov 434.', ws, p_tid) returning id into t;
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'failed', completed_at = p_tid, error = p_fel where id = t;
  perform set_config('zeus.uppdrag_fn', '', true);
end $$;

-- 390 lägger ett projektledaruppdrag: läget vantar_beslut med ett väntande uppdrag (varannan femminut i en loop).
create function pg_temp.pl_lagt(p_projekt uuid) returns void
language plpgsql as $$
declare
  t uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  insert into agent_tasks (goal, workspace_id)
  values ('[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p_projekt || '] [KRITISK] Prov 434 väntar.', ws) returning id into t;
  update zeus_projektledare_arbete_390 a set lage = 'vantar_beslut', orsak = 'projektledaruppdrag_lagt', task_id = t,
         arende_id = null, order_id = null, nasta_at = now() + interval '5 minutes',
         plan_id = b.id, plan_sha = b.sha256, kravversion = 0, kriterie_sha = 'prov434'
    from zeus_byggplaner b
   where a.project_id = p_projekt and b.project_id = p_projekt and b.status = 'godkand';
end $$;

-- Ett godkänt beslut att beställa nästa order, fattat efter senaste rörelsen.
create function pg_temp.bestall(p_projekt uuid, p_plan uuid) returns void
language plpgsql as $$
declare
  t uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  insert into agent_tasks (goal, workspace_id, created_at)
  values ('[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p_projekt || '] [KRITISK] Prov 434 beslut.', ws,
          now() - interval '3 hours') returning id into t;
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks set status = 'completed', completed_at = now() where id = t;
  perform set_config('zeus.uppdrag_fn', '', true);
  perform set_config('zeus.projektledare_fn', '1', true);
  insert into zeus_projektledare_beslut (project_id, task_id, vackt_av, atgard, belagg, kostnad_sek, uppfoljning_at,
                                         kontroll, created_at)
  values (p_projekt, t, 'tidsgrans', 'bestall_byggorder', jsonb_build_array(jsonb_build_object('kalla', 'byggplan', 'ref', p_plan)),
          1, now() + interval '1 hour', 'godkand', now() + interval '1 minute');
  perform set_config('zeus.projektledare_fn', '', true);
end $$;

-- ---------------------------------------------------------------- fixturerna
select pg_temp.projekt('00000000-0000-4000-8000-000000434001', 'Prov 434 vatten') \gset
select pg_temp.projekt('00000000-0000-4000-8000-000000434002', 'Prov 434 kvot') \gset
select pg_temp.projekt('00000000-0000-4000-8000-000000434003', 'Prov 434 kallhinder') \gset
select pg_temp.projekt('00000000-0000-4000-8000-000000434004', 'Prov 434 alla beställda') \gset
select pg_temp.projekt('00000000-0000-4000-8000-000000434005', 'Prov 434 okänd') \gset
select pg_temp.projekt('00000000-0000-4000-8000-000000434006', 'Prov 434 pant') \gset

-- 1: Vatten: alla delar godkända, väntar på slutbeviset, ärendet hos codex orört.
select pg_temp.plan('00000000-0000-4000-8000-000000434001',
  '[{"nr": 1, "titel": "Del 1", "mal": "m", "klart_nar": ["k"], "sokvagar": ["index.html"], "uppskattad_sek": 10, "klass": "koda-liten", "gap_steg": 1}]') as plan1 \gset
select pg_temp.order('00000000-0000-4000-8000-000000434001', :'plan1', 'godkand') as _o \gset
select pg_temp.arende('00000000-0000-4000-8000-000000434001', 'codex', 'projektslut_orderkvitto') as arende1 \gset
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434001', 'vantar_slutbevis', 'orderkvittoarende_aktivt', :'arende1');

-- 2: projektledaren faller på kvoten.
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434002', 'vantar_tid', 'inget_godkant_beslut');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434002', 'växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet. Se Växelns logg.',
                                   now() + interval '119 minutes');

-- 3: byggkön har ett kallhinder. 250:s kallhinder kräver ett läst projektrepo; här står en stubbe i dess ställe (bara i
-- transaktionen) som ger hindret för delar med nyckeln prov434_kall, så att 434:s tolkning prövas, inte 250:s.
create or replace function public.zeus_byggdel_kallhinder(p_plan uuid, p_del jsonb) returns text
language sql stable security definer set search_path = public as $$
  select case when p_del ? 'prov434_kall' then 'ogiltig_sokvag: docs/a.md skapas i del 1 är ingen giltig sökväg' end
$$;
select pg_temp.plan('00000000-0000-4000-8000-000000434003',
  '[{"nr": 1, "titel": "Del 1", "mal": "m", "klart_nar": ["k"], "sokvagar": ["index.html"], "prov434_kall": true, "uppskattad_sek": 10, "klass": "koda-liten", "gap_steg": 1}]') as plan3 \gset
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434003', 'vantar_tid', 'ordinarie_byggko_saknar_korbar_del');

-- 4: alla delar har redan en order.
select pg_temp.plan('00000000-0000-4000-8000-000000434004',
  '[{"nr": 1, "titel": "Del 1", "mal": "m", "klart_nar": ["k"], "sokvagar": ["index.html"], "uppskattad_sek": 10, "klass": "koda-liten", "gap_steg": 1}]') as plan4 \gset
select pg_temp.order('00000000-0000-4000-8000-000000434004', :'plan4', 'godkand') as _o \gset
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434004', 'vantar_tid', 'ordinarie_byggko_saknar_korbar_del');

-- 5: ett läge som självdiagnosen inte känner igen (med en godkänd plan, så att planhindret inte är orsaken).
select pg_temp.plan('00000000-0000-4000-8000-000000434005',
  '[{"nr": 1, "titel": "Del 1", "mal": "m", "klart_nar": ["k"], "sokvagar": ["index.html"], "uppskattad_sek": 10, "klass": "koda-liten", "gap_steg": 1}]') as plan5 \gset
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434005', 'vantar_tid', 'prov_okant_434');

-- 6: Pant: projektledaren avvaktar medan ett ärende hos claude är öppet (inget ärende i arbetsraden).
select pg_temp.plan('00000000-0000-4000-8000-000000434006',
  '[{"nr": 1, "titel": "Del 1", "mal": "m", "klart_nar": ["k"], "sokvagar": ["index.html"], "uppskattad_sek": 10, "klass": "koda-liten", "gap_steg": 1}]') as plan6 \gset
select pg_temp.arende('00000000-0000-4000-8000-000000434006', 'claude', 'stoppad_del') as arende6 \gset
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434006', 'vantar_tid', 'avvaktar_enligt_beslut');

-- ---------------------------------------------------------------- 1–6: diagnosen
insert into prov434 select 1, 'diagnos: väntar på ärendet hos codex, ingrepp, lyft',
  d ->> 'still' = 'true' and d ->> 'orsak' = 'vantar_part' and d ->> 'vem' = 'codex' and d ->> 'ingrepp' = 'true'
  and d ->> 'atgard' = 'lyft' and d ->> 'arende_id' = :'arende1'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434001', now() + interval '2 hours') d) s;
insert into prov434 select 16, 'diagnos: avvaktar medan ärendet hos claude är orört, ingrepp',
  d ->> 'orsak' = 'vantar_part' and d ->> 'vem' = 'claude' and d ->> 'ingrepp' = 'true' and d ->> 'arende_id' = :'arende6'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434006', now() + interval '2 hours') d) s;
insert into prov434 select 2, 'diagnos: inom gränsen står projektet inte still',
  d ->> 'still' = 'false' and d ->> 'orsak' is null
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434001', now() + interval '30 minutes') d) s;
insert into prov434 select 3, 'diagnos: kvoten väntas ut till nästa Stockholmsmidnatt, inget ingrepp',
  d ->> 'orsak' = 'kvot' and d ->> 'atgard' = 'vanta_till' and d ->> 'ingrepp' = 'false'
  and (d ->> 'vanta_till')::timestamptz = (date_trunc('day', (now() + interval '2 hours') at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434002', now() + interval '2 hours') d) s;
insert into prov434 select 4, 'diagnos: byggkön har ett kallhinder hos claude, ingrepp',
  d ->> 'orsak' = 'byggko' and d ->> 'hinder' = 'kallhinder' and d ->> 'vem' = 'claude' and d ->> 'ingrepp' = 'true'
  and d ->> 'text' like 'Del 1 har ett kallhinder: %'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434003', now() + interval '2 hours') d) s;
insert into prov434 select 5, 'diagnos: alla delar beställda går till projektledaren utan ingrepp',
  d ->> 'orsak' = 'byggko' and d ->> 'hinder' = 'alla_delar_bestallda' and d ->> 'vem' = 'projektledare'
  and d ->> 'ingrepp' = 'false' and d ->> 'atgard' = 'lyft' and d ->> 'nasta' like 'Beställ inte samma order igen.%'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434004', now() + interval '2 hours') d) s;
insert into prov434 select 6, 'diagnos: ett okänt läge lyfts till claude och räknas',
  d ->> 'orsak' = 'okand' and d ->> 'vem' = 'claude' and d ->> 'ingrepp' = 'true'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434005', now() + interval '2 hours') d) s;

-- ---------------------------------------------------------------- 7–11: svepet
select zeus_stillestand_svep_434(now() + interval '2 hours') as nya \gset
insert into prov434 select 7, 'svepet: sex nya episoder och lika många händelser',
  :nya = 6 and (select count(*) from zeus_stillestand where slut_at is null) = 6
  and (select count(*) from agent_events where event_type = 'stillestand_434') = 6;
insert into prov434 select 8, 'svepet: lyftet är ett info-ärende hos codex som projektledaren ser',
  exists (select 1 from zeus_stillestand s join zeus_arende a on a.id = s.arende_id
           where s.project_id = '00000000-0000-4000-8000-000000434001' and s.atgard_gjord and a.klass = 'info'
             and a.kalla = 'stillestand' and a.ansvarig = 'codex' and a.status = 'oppen' and a.migration = '434'
             and a.rubrik like 'Zeus står still: Prov 434 vatten (vantar_part)%')
  and strpos(zeus_projektledare_mal('00000000-0000-4000-8000-000000434001', 'tidsgrans', null), 'Zeus står still: Prov 434 vatten') > 0;
insert into prov434 select 9, 'svepet: kvoten flyttar projektledarens nästa varv till midnatt, inget ärende',
  (select a.nasta_at from zeus_projektledare_arbete_390 a where a.project_id = '00000000-0000-4000-8000-000000434002')
    = (date_trunc('day', (now() + interval '2 hours') at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm'
  and exists (select 1 from zeus_stillestand s where s.project_id = '00000000-0000-4000-8000-000000434002'
                 and s.orsak = 'kvot' and s.atgard_gjord and s.arende_id is null);
select zeus_stillestand_svep_434(now() + interval '2 hours 10 minutes') as nya2 \gset
insert into prov434 select 10, 'svepet igen: samma orsak ger ingen ny episod och inget nytt ärende',
  :nya2 = 0 and (select count(*) from zeus_stillestand) = 6
  and (select min(antal_svep) from zeus_stillestand) = 2
  and (select count(*) from zeus_arende where kalla = 'stillestand') = 5
  and (select max(antal) from zeus_arende where kalla = 'stillestand') = 1;
insert into prov434 select 11, 'veckosiffran: fyra ingrepp (codex, claude pant, kallhinder och okänd) och fem lyft',
  (select sum(ingrepp) from zeus_stillestand_vecka) = 4 and (select sum(lyft) from zeus_stillestand_vecka) = 5
  and (select sum(ingrepp) from zeus_stillestand_vecka where vem = 'claude') = 3;

-- ---------------------------------------------------------------- 18–19: 390:s loop byter läge varje varv
-- Kallhinderprojektet: 390 har gått vidare till nästa projektledaruppdrag, så dess orsak är inte längre
-- ordinarie_byggko_saknar_korbar_del. 390:s logg sedan senaste rörelsen bär diagnosen. Det okända projektet ligger i
-- vantar_beslut. Ingen av episoderna får sluta, och inget nytt ärende eller ingrepp uppstår.
insert into agent_events (event_type, data, created_at)
values ('projektledare_steg_390', jsonb_build_object('project_id', '00000000-0000-4000-8000-000000434003',
        'lage', 'vantar_tid', 'orsak', 'ordinarie_byggko_saknar_korbar_del'), now() + interval '1 minute');
select 1 as _x from pg_temp.pl_lagt('00000000-0000-4000-8000-000000434003');
select 1 as _x from pg_temp.pl_lagt('00000000-0000-4000-8000-000000434005');
insert into prov434 select 18, 'diagnos: byggkön känns igen på 390:s logg även i vantar_beslut',
  coalesce(d ->> 'orsak' = 'byggko' and d ->> 'hinder' = 'kallhinder' and d ->> 'vem' = 'claude', false)
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434003', now() + interval '2 hours 20 minutes') d) s;
select zeus_stillestand_svep_434(now() + interval '2 hours 20 minutes') as nya5 \gset
insert into prov434 select 19, 'svepet: ett projektledaruppdrag i kön stänger inte episoden och ger inget nytt ärende',
  coalesce(:nya5 = 0 and (select count(*) from zeus_stillestand where slut_at is null) = 6
  and (select antal_svep from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434005') = 3
  and (select count(*) from zeus_arende where kalla = 'stillestand') = 5
  and (select count(*) from zeus_arende where kalla = 'stillestand' and status = 'oppen') = 5
  and (select sum(ingrepp) from zeus_stillestand_vecka) = 4, false);

-- 25: parten rör sitt ärende inom gränsen: episoden står kvar, ingen ny episod, inget nytt lyft.
update zeus_arende set uppdaterad_at = now() + interval '2 hours 25 minutes' where id = :'arende1';
select zeus_stillestand_svep_434(now() + interval '2 hours 30 minutes') as nya7 \gset
insert into prov434 select 25, 'svepet: ett nyss rört ärende hos parten är arbete, episoden står kvar utan nytt lyft',
  coalesce(:nya7 = 0
  and (select count(*) from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434001') = 1
  and (select orsak from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434001' and slut_at is null) = 'vantar_part'
  and (select count(*) from zeus_arende where kalla = 'stillestand') = 5, false);

-- 21: kvoten tar slut igen nästa dygn i samma episod: projektledaren väntar till nästa midnatt igen.
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434002', 'vantar_tid', 'inget_godkant_beslut');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434002', 'växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet. Se Växelns logg.',
                                   now() + interval '22 hours 59 minutes');
select zeus_stillestand_svep_434(now() + interval '23 hours') as nya6 \gset
insert into prov434 select 21, 'svepet: kvoten igen nästa dygn ger väntan till nästa midnatt i samma episod',
  coalesce(:nya6 = 0
  and (select a.nasta_at from zeus_projektledare_arbete_390 a where a.project_id = '00000000-0000-4000-8000-000000434002')
    = (date_trunc('day', (now() + interval '23 hours') at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm'
  and (select count(*) from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434002') = 1
  and (select vanta_till from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434002')
    = (date_trunc('day', (now() + interval '23 hours') at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm', false);

-- 23: kvoten nästa natt. Tre kvotfel före midnatt M, svepet M − 8 min väntar till M, svepet M + 2 min (före 390:s
-- varv, raden står kvar i vantar_tid) byter inte episod, lyfter inget och flyttar inte projektledaren ett dygn till.
select ((date_trunc('day', (now() + interval '23 hours') at time zone 'Europe/Stockholm') + interval '1 day')
         at time zone 'Europe/Stockholm') as m23 \gset
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434002', 'vantar_tid', 'inget_godkant_beslut');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434002', 'växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet.', :'m23'::timestamptz - interval '30 minutes');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434002', 'växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet.', :'m23'::timestamptz - interval '20 minutes');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434002', 'växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet.', :'m23'::timestamptz - interval '10 minutes');
select zeus_stillestand_svep_434(:'m23'::timestamptz - interval '8 minutes') as _s \gset
select zeus_stillestand_svep_434(:'m23'::timestamptz + interval '2 minutes') as _s \gset
insert into prov434 select 23, 'svepet strax efter midnatt: samma kvotepisod, inget lyft, väntan inte ett dygn till',
  coalesce((select a.nasta_at from zeus_projektledare_arbete_390 a where a.project_id = '00000000-0000-4000-8000-000000434002') = :'m23'::timestamptz
  and (select count(*) from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434002') = 1
  and (select orsak from zeus_stillestand where project_id = '00000000-0000-4000-8000-000000434002' and slut_at is null) = 'kvot'
  and not exists (select 1 from zeus_arende where kalla = 'stillestand' and project_id = '00000000-0000-4000-8000-000000434002'), false);

-- 24: byggkön är kvar som orsak när projektledaren avvaktar efter lyftet (ingen växling byggkö/okänd).
update zeus_projektledare_arbete_390 set lage = 'vantar_tid', orsak = 'avvaktar_enligt_beslut', task_id = null,
       plan_id = null, plan_sha = null, kravversion = null, kriterie_sha = null
 where project_id = '00000000-0000-4000-8000-000000434003';
insert into prov434 select 24, 'diagnos: byggkön är kvar som orsak medan projektledaren avvaktar',
  coalesce(d ->> 'orsak' = 'byggko' and d ->> 'hinder' = 'kallhinder', false)
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434003', now() + interval '2 hours 20 minutes') d) s;

-- ---------------------------------------------------------------- 12–15: slut, vakt och brytare
select zeus_stillestand_svep_434(now() + interval '30 minutes') as nya3 \gset
insert into prov434 select 12, 'rörelse inom gränsen: episoderna slutar och lyftens ärenden blir lösta',
  (select count(*) from zeus_stillestand where slut_at is null) = 0
  and (select count(*) from zeus_stillestand where slut_hur = 'rorelse') = 6
  and not exists (select 1 from zeus_arende where kalla = 'stillestand' and status in ('oppen', 'pagar'))
  and (select count(*) from zeus_arende where kalla = 'stillestand' and status = 'lost'
         and utfall like 'Självdiagnosen (434): projektet rör sig igen%' and lost_av = 'zeus') = 5;
do $vakt$
begin
  update zeus_stillestand set text = 'ändrad';
  insert into prov434 values (13, 'vakten: en episod ändras inte utanför svepet', false);
exception when others then
  insert into prov434 values (13, 'vakten: en episod ändras inte utanför svepet',
                              sqlerrm like 'zeus_spärr: stilleståndsepisoderna skrivs bara av svepet%');
end $vakt$;
update zeus_installningar set varde = 'false' where nyckel = 'stillestand.aktiv';
select zeus_stillestand_svep_434(now() + interval '3 hours') as nya4 \gset
insert into prov434 select 14, 'brytaren av: svepet gör ingenting',
  :nya4 = 0 and (select count(*) from zeus_stillestand) = 6;
update zeus_installningar set varde = 'true' where nyckel = 'stillestand.aktiv';
update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
insert into prov434 select 15, 'nödstoppet: orsaken är ägarens, inget lyft och inget ingrepp',
  d ->> 'orsak' = 'nodstopp' and d ->> 'vem' = 'agaren' and d ->> 'atgard' = 'ingen' and d ->> 'ingrepp' = 'false'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434001', now() + interval '3 hours') d) s;

update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
update zeus_arende set uppdaterad_at = now() + interval '90 minutes' where id = :'arende6';
insert into prov434 select 17, 'diagnos: ett ärende som rörts inom gränsen är arbete, ingen stillastående väntan',
  coalesce(d ->> 'still' = 'false' and d ->> 'arbetar' = 'true' and d ->> 'orsak' is null, false)
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434006', now() + interval '2 hours') d) s;

-- 22: ett godkänt beställningsbeslut som 390 inte kunde verkställa (fel belägg) är inget byggköhinder.
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434005', 'vantar_tid', 'atgard_eller_belagg_stods_inte_av_verkstallaren');
select 1 as _x from pg_temp.bestall('00000000-0000-4000-8000-000000434005', gen_random_uuid());
insert into prov434 select 22, 'diagnos: ett beslut som inte gick att verkställa lyfts som okänt, inte som byggkö',
  coalesce(d ->> 'orsak' = 'okand' and d ->> 'ingrepp' = 'true', false)
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434005', now() + interval '2 hours') d) s;

-- 20: projektledarens tre senaste uppdrag föll på annat än kvoten.
select 1 as _x from pg_temp.lage('00000000-0000-4000-8000-000000434005', 'vantar_tid', 'inget_godkant_beslut');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434005', 'svaret saknar fältet atgard (377)');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434005', 'svaret saknar fältet atgard (377)');
select 1 as _x from pg_temp.pl_fel('00000000-0000-4000-8000-000000434005', 'svaret saknar fältet atgard (377)');
insert into prov434 select 20, 'diagnos: tre fallna projektledaruppdrag lyfts till claude och räknas',
  d ->> 'orsak' = 'projektledaren_nekas' and d ->> 'vem' = 'claude' and d ->> 'ingrepp' = 'true' and d ->> 'atgard' = 'lyft'
  from (select zeus_stillestand_diagnos_434('00000000-0000-4000-8000-000000434005', now() + interval '2 hours') d) s;

select nr, text, ok from prov434 order by nr;
rollback;
