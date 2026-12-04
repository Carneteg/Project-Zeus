-- 409: beteendeprovet (tests/db/planstopp_409.sh kör filen i en transaktion som rullas tillbaka, med 409 installerad).
-- Varje del skriver "409 OK: ..." eller stoppar med ett fel. Inga nycklar, inga anrop utåt.
-- Fixturerna skriver bara det som ett stoppat planeringsuppdrag lämnar efter sig: uppdraget, dess händelser och Växelns
-- överhoppade rader (0 kr). Ett klart anrop finns bara som historik där 356:s och 273:s villkor kräver ett (ett nekat
-- planförslag i del 5 och reservens tidigare anrop i del 4); inget prov räknar ett sådant anrop som utfall, och ingen
-- order läggs av provet.
\set ON_ERROR_STOP 1
set client_min_messages = notice;
begin;

update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
alter table board_projects disable trigger board_projects_cap;
-- Bara provets egna projekt är aktiva, och bara provets egna fria modellval finns.
update board_projects set status = 'pausad' where status = 'aktiv';
delete from agent_events where event_type = 'modellval';

-- ---------------------------------------------------------------- hjälpare (bara i provets transaktion)
create function pg_temp.projekt(p_namn text, p_budget numeric default 500)
returns uuid language plpgsql as $$
declare
  pid uuid; ide uuid;
  v_slug text := 'p409-' || left(md5(p_namn || clock_timestamp()::text), 10);
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values (p_namn, 'Fixtur för prov 409.', 'aktiv', 'Bygge', 'Prov 409.', v_slug) returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), p_namn, '{"sammanfattning":"Fixtur för prov 409."}'::jsonb,
          'tobias', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat,
                                  kommentar, kalla, acceptanskriterier)
  values (pid, ide, p_budget, 0, 0, '{publicera}', 'Fixtur för prov 409.', 'import', null);
  update board_projects set created_at = now() - interval '2 days' where id = pid;
  return pid;
end $$;

-- Ett planeringsuppdrag som Växeln stoppade som 868433bb: modellvalet för Opus, ett hopp per kandidat, och arbetarens fel.
create function pg_temp.stopp(pid uuid, p_fel text, p_hopp text[], p_slut timestamptz default now(), p_via text default 'planera')
returns uuid language plpgsql as $$
declare
  t uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  h text;
  i int := 1;
begin
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 409.', 'pending', ws) returning id into t;
  insert into agent_events (task_id, event_type, data, created_at)
  values (t, 'byggplan_planering', jsonb_build_object('project_id', pid, 'via', p_via), p_slut - interval '2 minutes'),
         (t, 'modellval', jsonb_build_object('phase', 'attempt', 'klass', 'skriva', 'workspace_id', ws, 'locked', false,
                                             'selected', jsonb_build_object('provider', 'anthropic', 'model', 'claude-opus-5-5')),
          p_slut - interval '1 minute');
  foreach h in array p_hopp loop
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, exekverare, steg, topp)
    values (ws, t, 'skriva', split_part(h, ':', 1), split_part(h, ':', 2), 'hoppad', 0, split_part(h, ':', 3), 'selftest', i, true);
    i := i + 1;
  end loop;
  update agent_tasks set status = 'failed', error = p_fel, i_felko = true, felko_at = p_slut, completed_at = p_slut,
         created_at = p_slut - interval '3 minutes'
   where id = t;
  return t;
end $$;

create function pg_temp.ranking(p_provider text, p_model text)
returns void language sql as $$
  insert into agent_events (event_type, data, created_at)
  values ('modellval', jsonb_build_object('phase', 'ranking', 'klass', 'skriva', 'locked', false,
                                         'workspace_id', (select id from zeus_workspaces where slug = 'zeus'),
                                         'selected', jsonb_build_object('provider', p_provider, 'model', p_model)),
          clock_timestamp())
$$;

create temp table agar_fore as
select (select count(*) from zeus_agarbeslut) as fragor,
       (select count(*) from zeus_modell_godkannande) as godk,
       (select count(*) from zeus_projekt_budgethojningar) as hojningar,
       (select coalesce(string_agg(nyckel || '=' || varde::text, ',' order by nyckel), '') from zeus_installningar
         where nyckel in ('kritisk.kr_per_dygn', 'vaxel.manadstak_sek', 'budget.manadstak_totalt_sek', 'nodstopp')) as tak;

-- Vattenstoppet: ett kvothopp för Opus och sex policyhopp, som i zeus_vaxel_log för 868433bb.
create temp table vatten (pid uuid, t uuid);
insert into vatten select p, pg_temp.stopp(p, 'växeln HTTP 409 ingen_modell: 1x kvot, 6x okänd. Se Växelns logg.',
  array['anthropic:claude-opus-5-5:kvot', 'openai:gpt-6-luna:policy', 'xiaomi_mimo:mimo-v2.6-pro:policy',
        'deepseek:deepseek-flash:policy', 'anthropic:claude-sonnet-5-5:policy', 'openai:gpt-6-astra:policy',
        'mistral:mistral-small-2603:policy'])
  from (select pg_temp.projekt('Prov 409 vatten') p) x;

-- ---------------------------------------------------------------- 1. kvot utan behörig reserv: tekniskt vänteläge
do $kvot$
declare
  pid uuid := (select pid from vatten);
  t uuid := (select t from vatten);
  v jsonb;
  v2 jsonb;
  h text;
  midnatt timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm';
begin
  if zeus_plan_stopp_409(t) is distinct from 'kvot' or not zeus_plan_tekniskt_stopp_409(t) or not zeus_plan_formatfel_356(t) then
    raise exception '409: vattenstoppet klassades som % (formatfel %)', zeus_plan_stopp_409(t), zeus_plan_formatfel_356(t);
  end if;
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'nekad')::boolean or (v ->> 'tillats')::boolean or v ->> 'stopp' <> 'kvot'
     or (v -> 'misslyckade_familjer') <> '[]'::jsonb or v ->> 'reserv' is not null
     or v ->> 'blockerad' <> 'anthropic/claude-opus-5-5' or (v ->> 'nasta_provning')::timestamptz <> midnatt
     or v ->> 'orsak' not like 'tekniskt vänteläge (kvot): anthropic/claude-opus-5-5 nådde sin kvot eller dygnsram%' then
    raise exception '409: fel läge efter vattenstoppet: %', v;
  end if;
  h := zeus_nasta_plan_hinder(pid);
  if h not like 'vantar: tekniskt vänteläge (kvot)%' then
    raise exception '409: hindret efter vattenstoppet: %', h;
  end if;
  -- En annan cells färskare rankning (en annan familj, och samma familj) styr inte projektets läge.
  perform pg_temp.ranking('mistral', 'mistral-small-2603');
  v2 := zeus_plan_omforsok_356(pid);
  if v2 is distinct from v then raise exception '409: en färskare rankning (mistral) ändrade läget: %', v2; end if;
  perform pg_temp.ranking('anthropic', 'claude-opus-5-5');
  v2 := zeus_plan_omforsok_356(pid);
  if v2 is distinct from v then raise exception '409: en färskare rankning (anthropic) ändrade läget: %', v2; end if;
  -- Ingen blind loop: timplaneringen lägger inget nytt uppdrag för projektet.
  perform zeus_byggplan_planera();
  if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%') <> 1 then
    raise exception '409: timplaneringen lade ett nytt uppdrag under väntan';
  end if;
  raise notice '409 OK: vattenstoppet är kvot (inget nekat förslag, ingen misslyckad familj), väntar till % utan reserv; en annan cells färskare rankning ändrar inget; inget nytt uppdrag',
    to_char(midnatt at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI');
end $kvot$;

-- ---------------------------------------------------------------- 2. ärendet: samma ärende, hos zeus, utan utredning eller fråga
do $arende$
declare
  pid uuid := (select pid from vatten);
  a uuid;
  r zeus_arende;
  n_events int;
begin
  -- Som i drift: 356 öppnade ärendet hos claude (380ba15b) innan 409 fanns.
  a := zeus_plan_arende_356(pid, zeus_plan_omforsok_356(pid) - 'stopp', null);
  update zeus_arende set ansvarig = 'claude', klass = 'arbete' where id = a;
  perform zeus_byggplan_planera();
  select * into r from zeus_arende where id = a;
  if r.ansvarig <> 'zeus' or r.klass <> 'info' or r.status <> 'oppen' or r.rubrik not like '%tekniskt stopp hos Zeus (kvot)'
     or r.nasta_atgard not like 'Tekniskt vänteläge (409): tekniskt vänteläge (kvot)%prövar igen%svensk tid%'
     or r.nasta_atgard not like '%Ingen fråga till ägaren och ingen överlämning till Claude eller Codex.' then
    raise exception '409: ärendet efter timplaneringen: % % % % %', r.ansvarig, r.klass, r.status, r.rubrik, r.nasta_atgard;
  end if;
  if (select count(*) from zeus_arende where kalla = 'byggplan_omforsok' and project_id = pid) <> 1 then
    raise exception '409: ett andra ärende öppnades';
  end if;
  -- Idempotent: en andra körning ändrar inget och loggar inget.
  n_events := (select count(*) from agent_events where event_type = 'byggplan_tekniskt_stopp_409');
  perform zeus_byggplan_planera();
  if (select count(*) from agent_events where event_type = 'byggplan_tekniskt_stopp_409') <> n_events
     or (select uppdaterad_at from zeus_arende where id = a) <> r.uppdaterad_at then
    raise exception '409: en andra timplanering ändrade ärendet';
  end if;
  -- Samma synliga läge men inaktuellt underlag: underlaget skrivs om utan händelse och utan ny uppdateringstid.
  update zeus_arende set underlag = '{"inaktuellt": true}'::jsonb where id = a;
  perform zeus_byggplan_planera();
  if (select underlag from zeus_arende where id = a) is distinct from zeus_plan_omforsok_356(pid)
     or (select count(*) from agent_events where event_type = 'byggplan_tekniskt_stopp_409') <> n_events
     or (select uppdaterad_at from zeus_arende where id = a) <> r.uppdaterad_at then
    raise exception '409: underlaget hölls inte aktuellt utan händelse';
  end if;
  -- Ett vänteläge med känd omprövning startar ingen utredning (261 tar klass arbete hos zeus).
  perform zeus_utredning_svep();
  if exists (select 1 from zeus_utredning where arende_id = a) then
    raise exception '409: vänteläget fick en utredning';
  end if;
  raise notice '409 OK: samma ärende (som 380ba15b) går från claude till zeus med vänteläge och omprövningstid; idempotent; underlaget hålls aktuellt utan händelse; ingen utredning under väntan';
end $arende$;

-- ---------------------------------------------------------------- 3. ramen återställd: omtaget med samma familj, samma ärende
do $omtag$
declare
  pid uuid := (select pid from vatten);
  t uuid := (select t from vatten);
  ny uuid;
  v jsonb;
  a uuid := (select id from zeus_arende where kalla = 'byggplan_omforsok' and project_id = pid);
  gar timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') - interval '1 hour';
begin
  -- Stoppet skedde före dygnsskiftet (svensk tid): ramen har återställts.
  update agent_tasks set completed_at = gar, felko_at = gar, created_at = gar - interval '3 minutes' where id = t;
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean or v ->> 'orsak' is not null then
    raise exception '409: omtaget efter återställd ram tilläts inte: %', v;
  end if;
  ny := zeus_byggplan_planera();
  if ny is null or (select goal from agent_tasks where id = ny) not like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%' then
    raise exception '409: timplaneringen lade inget omtag (%), hinder %', ny, zeus_nasta_plan_hinder(pid);
  end if;
  if (select goal from agent_tasks where id = ny) not like
       '%Omförsök (356): förra planeringsuppdraget för projektet stoppades av ett tekniskt fel (kvot, 409); inget planförslag underkändes.%'
     or (select data ->> 'via' from agent_events where task_id = ny and event_type = 'byggplan_planering') <> 'omforsok_356' then
    raise exception '409: omtagets mål eller väg: %', right((select goal from agent_tasks where id = ny), 300);
  end if;
  -- Samma ärende står kvar tills planen finns; ett nytt planförslag stänger det (356:s timplanering).
  if (select status from zeus_arende where id = a) <> 'oppen' then raise exception '409: ärendet stängdes för tidigt'; end if;
  update agent_tasks set status = 'completed', completed_at = now() where id = ny;
  insert into agent_events (task_id, event_type, data) values (ny, 'byggplan_foreslagen', '{"prov": 409}'::jsonb);
  perform zeus_byggplan_planera();
  if (select status from zeus_arende where id = a) <> 'lost' then
    raise exception '409: ärendet stängdes inte efter planförslaget';
  end if;
  raise notice '409 OK: efter dygnsskiftet tillåts omtaget med samma familj i samma projekt (via omforsok_356, målet säger att inget förslag underkändes), och samma ärende stängs av planförslaget';
end $omtag$;

-- ---------------------------------------------------------------- 4. behörig reserv: omtaget tillåts direkt; reservvillkoren
do $reserv$
declare
  pid uuid := pg_temp.projekt('Prov 409 reserv');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  t uuid;
  n uuid;
  v jsonb;
begin
  t := pg_temp.stopp(pid, 'växeln HTTP 409 ingen_modell: 1x kvot, 1x okänd. Se Växelns logg.',
                     array['anthropic:claude-opus-5-5:kvot', 'openai:gpt-6-luna:policy']);
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean then raise exception '409: utan godkännande blev reserven behörig: %', v; end if;
  -- Ett godkännande för skriva (bara i provets transaktion) och ett tidigare anrop gör gpt-6-luna behörig som i 273.
  insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt, kontrollerad_at)
  values ('skriva', 'openai', 'gpt-6-luna', true, 1, 1, now());
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean then raise exception '409: reserven utan tidigare anrop blev behörig: %', v; end if;
  insert into agent_tasks (goal, status, workspace_id) values ('Prov 409: reservens tidigare anrop.', 'completed', ws) returning id into n;
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, n, 'skriva', 'openai', 'gpt-6-luna', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = n;
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean or v ->> 'reserv' <> 'openai/gpt-6-luna' then
    raise exception '409: den behöriga reserven gav inget omtag: %', v;
  end if;
  -- Leverantören är inte tillåten i uppdragets arbetsyta: ingen reserv.
  update zeus_workspaces set tillatna_leverantorer = array_remove(tillatna_leverantorer, 'openai') where id = ws;
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean then raise exception '409: en otillåten leverantör blev reserv: %', v; end if;
  update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || 'openai'::text where id = ws;
  -- Ett underkänt godkännande räknas inte.
  update zeus_modell_godkannande set godkand = false where klass = 'skriva' and provider = 'openai';
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean then raise exception '409: ett underkänt godkännande gav en reserv: %', v; end if;
  update zeus_modell_godkannande set godkand = true where klass = 'skriva' and provider = 'openai';
  -- En familj som fick ett planförslag nekat i projektet det senaste dygnet blir ingen reserv.
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 409 nekat.', 'pending', ws) returning id into n;
  update agent_tasks set status = 'completed', created_at = now() - interval '30 minutes' where id = n;
  insert into agent_events (task_id, event_type, data) values (n, 'byggplan_forslag_nekat', '{"orsak": "prov 409"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, n, 'skriva', 'openai', 'gpt-6-luna', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = n;
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or (v ->> 'senaste_task')::uuid <> t then
    raise exception '409: en familj med nekat förslag blev reserv: %', v;
  end if;
  update board_projects set status = 'pausad' where id = pid;
  delete from zeus_modell_godkannande where klass = 'skriva';
  raise notice '409 OK: en behörig reserv (godkännande, tidigare anrop, tillåten leverantör) ger omtaget direkt; utan någon av dem, eller med ett nekat förslag i familjen, väntar projektet';
end $reserv$;

-- ---------------------------------------------------------------- 5. ett faktiskt nekat planformat är inget kvotstopp
do $nekat$
declare
  pid uuid := pg_temp.projekt('Prov 409 nekat');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  t uuid;
  v jsonb;
  a uuid;
begin
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 409 nekat.', 'pending', ws) returning id into t;
  update agent_tasks set status = 'failed', error = 'Planeringsförslaget nekades (356): zeus_spärr: svaret saknar ett JSON-block med planen',
         created_at = now() - interval '5 minutes' where id = t;
  insert into agent_events (task_id, event_type, data)
  values (t, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: svaret saknar ett JSON-block med planen"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, t, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = t;
  -- Ett kvothopp i samma uppdrag gör det inte till ett kvotstopp.
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, exekverare)
  values (ws, t, 'skriva', 'anthropic', 'claude-opus-5-5', 'hoppad', 0, 'kvot', 'selftest');
  perform pg_temp.ranking('anthropic', 'claude-sonnet-5-5');
  if zeus_plan_stopp_409(t) is distinct from 'nekat' or zeus_plan_tekniskt_stopp_409(t) then
    raise exception '409: ett nekat planformat klassades som %', zeus_plan_stopp_409(t);
  end if;
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or v ->> 'stopp' <> 'nekat' or not (v -> 'misslyckade_familjer') ? 'anthropic'
     or v ? 'nasta_provning' or v ->> 'orsak' not like '%samma modellfamilj som fick planförslaget nekat' then
    raise exception '409: det nekade planformatet fick fel läge: %', v;
  end if;
  -- Ärendet går 356:s väg: hos claude, inget vänteläge från 409.
  a := zeus_plan_arende_356(pid, v, null);
  perform zeus_byggplan_planera();
  if (select ansvarig from zeus_arende where id = a) <> 'claude' or (select klass from zeus_arende where id = a) <> 'arbete' then
    raise exception '409: ärendet för ett nekat planformat flyttades';
  end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '409 OK: ett faktiskt nekat planformat är nekat (familjen spärras, 356:s orsak, ärendet hos claude), också med ett kvothopp i uppdraget';
end $nekat$;

-- ---------------------------------------------------------------- 6. policyspärr, otillgänglighet och verifieraren
do $policy$
declare
  pid uuid := pg_temp.projekt('Prov 409 policy');
  p2 uuid := pg_temp.projekt('Prov 409 otillganglig');
  p3 uuid := pg_temp.projekt('Prov 409 verifierare');
  p4 uuid := pg_temp.projekt('Prov 409 429');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  t uuid;
  v jsonb;
  a uuid;
  r zeus_arende;
begin
  t := pg_temp.stopp(pid, 'växeln HTTP 409 ingen_modell: 2x okänd. Se Växelns logg.',
                     array['anthropic:claude-opus-5-5:policy', 'openai:gpt-6-luna:policy']);
  v := zeus_plan_omforsok_356(pid);
  if zeus_plan_stopp_409(t) <> 'policy' or (v ->> 'tillats')::boolean or v ? 'nasta_provning' and v ->> 'nasta_provning' is not null
     or v ->> 'orsak' not like 'tekniskt stopp (policyspärr)%' then
    raise exception '409: policyspärren: % %', zeus_plan_stopp_409(t), v;
  end if;
  a := zeus_plan_arende_356(pid, v, null);
  update zeus_arende set ansvarig = 'claude' where id = a;
  perform zeus_plan_arenden_409();
  select * into r from zeus_arende where id = a;
  -- Utan tidsgräns: klass arbete hos zeus, som 261:s svep väljer (samma villkor som zeus_utredning_svep del d).
  if r.ansvarig <> 'zeus' or r.klass <> 'arbete' or r.nasta_atgard not like 'Tekniskt stopp (409):%Zeus utreder ärendet (261)%'
     or not (r.status = 'oppen' and r.klass in ('incident', 'arbete') and r.ansvarig <> 'agaren'
             and (r.klass = 'incident' or r.ansvarig = 'zeus')) then
    raise exception '409: policyärendet: % % %', r.ansvarig, r.klass, r.nasta_atgard;
  end if;
  -- Otillgänglig (5xx): en timme efter stoppet.
  t := pg_temp.stopp(p2, 'växeln HTTP 503 leverantören svarade inte', array[]::text[], now() - interval '10 minutes');
  v := zeus_plan_omforsok_356(p2);
  if zeus_plan_stopp_409(t) <> 'otillganglig' or (v ->> 'tillats')::boolean
     or (v ->> 'nasta_provning')::timestamptz <> (select completed_at from agent_tasks where id = t) + interval '1 hour' then
    raise exception '409: otillgängligheten: % %', zeus_plan_stopp_409(t), v;
  end if;
  update agent_tasks set completed_at = now() - interval '61 minutes' where id = t;
  if not (zeus_plan_omforsok_356(p2) ->> 'tillats')::boolean then raise exception '409: otillgängligheten släpptes inte efter en timme'; end if;
  -- 409 med anslutningshopp är otillgänglighet, 429 är kvot.
  t := pg_temp.stopp(p2, 'växeln HTTP 409 ingen_modell: 1x anslutning. Se Växelns logg.', array['anthropic:claude-opus-5-5:anslutning']);
  if zeus_plan_stopp_409(t) <> 'otillganglig' then raise exception '409: anslutningshoppet: %', zeus_plan_stopp_409(t); end if;
  t := pg_temp.stopp(p4, 'växeln HTTP 429 rate limit', array[]::text[]);
  if zeus_plan_stopp_409(t) <> 'kvot'
     or (zeus_plan_omforsok_356(p4) ->> 'nasta_provning')::timestamptz <> (select completed_at from agent_tasks where id = t) + interval '1 hour' then
    raise exception '409: 429: % %', zeus_plan_stopp_409(t), zeus_plan_omforsok_356(p4);
  end if;
  -- Verifieraren (400): 356:s läge med stopp verifierare; ärendet ligger hos zeus.
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || p3 || '] Prov 409 verifierare.', 'pending', ws) returning id into t;
  update agent_tasks set status = 'failed', created_at = now() - interval '5 minutes',
         error = 'Agenten blev inte godkänd i verifieringen: verifieraren kunde inte köras (RuntimeError).' where id = t;
  insert into agent_events (task_id, event_type, data) values (t, 'agent_verification_unavailable', '{}'::jsonb);
  v := zeus_plan_omforsok_356(p3);
  if v ->> 'stopp' <> 'verifierare' or zeus_plan_tekniskt_stopp_409(t) then raise exception '409: verifieraren: %', v; end if;
  if not (v ->> 'tillats')::boolean then
    a := zeus_plan_arende_356(p3, v, null);
    perform zeus_plan_arenden_409();
    if (select ansvarig from zeus_arende where id = a) <> 'zeus' then raise exception '409: verifierarens ärende hos claude'; end if;
  end if;
  update board_projects set status = 'pausad' where id in (pid, p2, p3, p4);
  raise notice '409 OK: policyspärr utan tidsgräns (klass arbete hos zeus, valbar för 261), otillgänglighet en timme, 409 med anslutning, 429 som kvot, verifieraren hos zeus';
end $policy$;

-- ---------------------------------------------------------------- 7. taket: ingen loop, också med reserv eller återställd ram
do $tak$
declare
  pid uuid := pg_temp.projekt('Prov 409 tak');
  t uuid;
  v jsonb;
  i int;
  max int := least(greatest(coalesce((zeus_installning('bygge.plan_omforsok_max') #>> '{}')::int, 3), 0), 5);
  forsta timestamptz;
begin
  for i in 1 .. max loop
    t := pg_temp.stopp(pid, 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.', array['anthropic:claude-opus-5-5:kvot'],
                       now() - interval '20 hours' + i * interval '1 minute', 'omforsok_356');
  end loop;
  forsta := (select min(t.created_at) from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%');
  -- Alla stopp skedde för 20 timmar sedan: ramen har återställts, men taket är nått.
  update agent_tasks set completed_at = completed_at - interval '2 days' where goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%';
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or (v ->> 'omforsok_dygn')::int <> max
     or (v ->> 'nasta_provning')::timestamptz <> forsta + interval '24 hours' or (v ->> 'upprepade')::int <> max
     or v ->> 'orsak' not like 'tekniskt vänteläge: ' || max || ' av högst ' || max || ' omförsök%; nästa omprövning %' then
    raise exception '409: taket släpptes: %', v;
  end if;
  if zeus_byggplan_planera() is not null and exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%'
                                                       and t.status = 'pending') then
    raise exception '409: timplaneringen lade ett uppdrag över taket';
  end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '409 OK: taket (% omförsök per dygn) håller också när ramen har återställts; nästa omprövning när det första faller ur fönstret', max;
end $tak$;

-- ---------------------------------------------------------------- 8. ägarreserverat är oförändrat
do $agare$
declare
  pid uuid := pg_temp.projekt('Prov 409 budget', 0);
  t uuid;
  gar timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') - interval '1 hour';
  h text;
  f agar_fore;
begin
  -- Ett kvotstopp vars ram har återställts, i ett projekt utan byggbudget: budgeten stoppar före 356/409, som förut.
  t := pg_temp.stopp(pid, 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.', array['anthropic:claude-opus-5-5:kvot'], gar);
  if not (zeus_plan_omforsok_356(pid) ->> 'tillats')::boolean then raise exception '409: budgetprovets ram återställdes inte'; end if;
  h := zeus_nasta_plan_hinder(pid);
  if h is distinct from 'budget: projektet har inget mandat med byggbudget' then
    raise exception '409: budgeten stoppade inte före omtaget: %', h;
  end if;
  if zeus_byggplan_planera() is not null and exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%'
                                                       and x.status = 'pending') then
    raise exception '409: ett omtag lades utan budget';
  end if;
  -- Nödstoppet stoppar också.
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_byggplan_planera() is not null then raise exception '409: timplaneringen gick under nödstoppet'; end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  -- Inga ägarfrågor, godkännanden, budgethöjningar eller ändrade tak av något prov ovan.
  select * into f from agar_fore;
  if (select count(*) from zeus_agarbeslut) <> f.fragor or (select count(*) from zeus_modell_godkannande) <> f.godk
     or (select count(*) from zeus_projekt_budgethojningar) <> f.hojningar
     or (select coalesce(string_agg(nyckel || '=' || varde::text, ',' order by nyckel), '') from zeus_installningar
          where nyckel in ('kritisk.kr_per_dygn', 'vaxel.manadstak_sek', 'budget.manadstak_totalt_sek', 'nodstopp')) <> f.tak then
    raise exception '409: något ägarreserverat ändrades (frågor %/% godkännanden %/% höjningar %/%)',
      (select count(*) from zeus_agarbeslut), f.fragor, (select count(*) from zeus_modell_godkannande), f.godk,
      (select count(*) from zeus_projekt_budgethojningar), f.hojningar;
  end if;
  if exists (select 1 from zeus_arende where kalla = 'byggplan_omforsok' and ansvarig in ('agaren', 'codex')) then
    raise exception '409: ett planärende gick till ägaren eller codex';
  end if;
  raise notice '409 OK: budget och nödstopp stoppar omtaget som förut; inga ägarfrågor, godkännanden, budgethöjningar eller ändrade tak';
end $agare$;

-- ---------------------------------------------------------------- 9. nekat förslag efter ett tekniskt stopp: 356:s ärende hos claude (H1)
do $nekat_efter$
declare
  pid uuid := pg_temp.projekt('Prov 409 nekat efter kvot');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  gar timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') - interval '1 hour';
  t uuid;
  ny uuid;
  a uuid;
  r zeus_arende;
  ref zeus_arende;
begin
  -- Kvot före dygnsskiftet, ärendet hos zeus, omtaget efter skiftet.
  t := pg_temp.stopp(pid, 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.', array['anthropic:claude-opus-5-5:kvot'], gar);
  a := zeus_plan_arende_356(pid, zeus_plan_omforsok_356(pid), null);
  perform zeus_plan_arenden_409();
  if (select ansvarig from zeus_arende where id = a) <> 'zeus' then raise exception '409: kvotärendet hamnade inte hos zeus'; end if;
  ny := zeus_byggplan_planera();
  if ny is null or (select goal from agent_tasks where id = ny) not like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%' then
    raise exception '409: inget omtag efter dygnsskiftet (%)', zeus_nasta_plan_hinder(pid);
  end if;
  -- Omtaget svarar, men förslaget nekas i sak (356:s trigger gör uppdraget failed och räknar upp ärendet).
  insert into agent_events (task_id, event_type, data)
  values (ny, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: svaret saknar ett JSON-block med planen"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, ny, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = ny;
  update agent_tasks set status = 'completed', completed_at = now() where id = ny;
  if zeus_plan_stopp_409(ny) <> 'nekat' then raise exception '409: omtagets nej klassades som %', zeus_plan_stopp_409(ny); end if;
  perform zeus_byggplan_planera();
  select * into r from zeus_arende where id = a;
  select * into ref from zeus_arende where kalla = 'byggplan_omforsok' and rubrik like 'Planeringen för Prov 409 nekat står still%';
  if r.status <> 'oppen' or r.ansvarig <> 'claude' or r.klass <> 'arbete'
     or r.rubrik <> 'Planeringen för Prov 409 nekat efter kvot står still: planförslaget nekades'
     or r.nasta_atgard <> ref.nasta_atgard or r.underlag ->> 'stopp' <> 'nekat' then
    raise exception '409: ärendet efter ett nekat omtag: % % % % %', r.status, r.ansvarig, r.klass, r.rubrik, r.nasta_atgard;
  end if;
  -- Ett ärende som 356 lade hos claude flyttas inte av ett nekande (block 5 står kvar).
  if ref.ansvarig <> 'claude' then raise exception '409: 356:s eget ärende flyttades'; end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '409 OK: kvot, omtag efter dygnsskiftet och ett nekat svar ger samma ärende tillbaka hos claude med 356:s klass, rubrik och åtgärd';
end $nekat_efter$;

-- ---------------------------------------------------------------- 10. upprepat kvotstopp (saldo, krediter): utreds, inget omtag varje dygn (M1)
do $upprepat$
declare
  pid uuid := pg_temp.projekt('Prov 409 upprepat');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  gar timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') - interval '1 hour';
  imorgon timestamptz := (date_trunc('day', now() at time zone 'Europe/Stockholm') + interval '1 day') at time zone 'Europe/Stockholm';
  t uuid;
  ny uuid;
  a uuid;
  v jsonb;
  r zeus_arende;
begin
  t := pg_temp.stopp(pid, 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.', array['anthropic:claude-opus-5-5:kvot'],
                     gar - interval '1 day');
  a := zeus_plan_arende_356(pid, zeus_plan_omforsok_356(pid), null);
  ny := zeus_byggplan_planera();
  if ny is null then raise exception '409: inget första omtag (%)', zeus_nasta_plan_hinder(pid); end if;
  -- Omtaget efter återställd ram stoppas i dag igen av kvot (saldo eller krediter, som Växeln också kallar kvot).
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, exekverare, steg, topp)
  values (ws, ny, 'skriva', 'anthropic', 'claude-opus-5-5', 'hoppad', 0, 'kvot', 'selftest', 1, true);
  update agent_tasks set status = 'failed', i_felko = true, felko_at = now(), completed_at = now(), created_at = now() - interval '2 minutes',
         error = 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.' where id = ny;
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or (v ->> 'nasta_provning')::timestamptz <> imorgon or (v ->> 'upprepade')::int <> 2
     or v ->> 'orsak' not like 'tekniskt stopp (upprepat): 2 planeringsuppdrag i rad%Zeus utreder; nästa omprövning %svensk tid' then
    raise exception '409: upprepat kvotstopp: %', v;
  end if;
  if zeus_byggplan_planera() is not null and exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid || ']%'
                                                       and x.status = 'pending') then
    raise exception '409: ett omtag lades före omprövningstiden';
  end if;
  select * into r from zeus_arende where id = a;
  if r.ansvarig <> 'zeus' or r.klass <> 'arbete'
     or r.nasta_atgard not like 'Tekniskt stopp (409): tekniskt stopp (upprepat)%Zeus utreder ärendet (261)%planeringen prövar igen %svensk tid.%'
     or not (r.status = 'oppen' and r.klass in ('incident', 'arbete') and r.ansvarig <> 'agaren'
             and (r.klass = 'incident' or r.ansvarig = 'zeus')) then
    raise exception '409: ärendet efter upprepat kvotstopp: % % %', r.ansvarig, r.klass, r.nasta_atgard;
  end if;
  -- Ingen frysning: när tiden har passerats (stoppet skedde före dygnsskiftet) får omtaget läggas inom taket, och
  -- ärendet står kvar som klass arbete hos zeus.
  update agent_tasks set felko_at = gar, completed_at = gar where id = ny;
  v := zeus_plan_omforsok_356(pid);
  if not (v ->> 'tillats')::boolean or (v ->> 'upprepade')::int <> 2 then raise exception '409: upprepat stopp frös: %', v; end if;
  perform zeus_plan_arenden_409();
  if (select klass from zeus_arende where id = a) <> 'arbete' then raise exception '409: upprepat stopp blev info'; end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '409 OK: två kvotstopp i rad (också efter återställd ram) ger klass arbete hos zeus för 261 och en omprövningstid (nästa dygn); efter den får omtaget läggas, ingen frysning';
end $upprepat$;

-- ---------------------------------------------------------------- 11. ett pausat projekts ärende rörs inte (L1, som Mingle 9baae363)
do $pausat$
declare
  pid uuid := pg_temp.projekt('Prov 409 pausat');
  t uuid;
  a uuid;
  r zeus_arende;
begin
  -- Som driftens 9baae363: "Server disconnected" (otillgänglig), ärendet hos claude, projektet pausat.
  t := pg_temp.stopp(pid, 'Server disconnected', array[]::text[], now() - interval '8 days');
  a := zeus_plan_arende_356(pid, zeus_plan_omforsok_356(pid) - 'stopp', null);
  update zeus_arende set ansvarig = 'claude', klass = 'arbete' where id = a;
  update board_projects set status = 'pausad', phase = 'Pausat' where id = pid;
  if zeus_plan_stopp_409(t) <> 'otillganglig' then raise exception '409: Server disconnected klassades som %', zeus_plan_stopp_409(t); end if;
  perform zeus_byggplan_planera();
  select * into r from zeus_arende where id = a;
  if r.ansvarig <> 'claude' or r.klass <> 'arbete' or r.rubrik like '%tekniskt stopp hos Zeus%' then
    raise exception '409: ett pausat projekts ärende ändrades: % % %', r.ansvarig, r.klass, r.rubrik;
  end if;
  raise notice '409 OK: ett pausat projekts ärende (som 9baae363) står kvar som det är; ingen text om att Zeus planerar om';
end $pausat$;

-- ---------------------------------------------------------------- 12. upprepad otillgänglighet och "i rad" (M2)
do $irad$
declare
  pid uuid := pg_temp.projekt('Prov 409 503');
  p2 uuid := pg_temp.projekt('Prov 409 nollstallt');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  t uuid;
  n uuid;
  a uuid;
  v jsonb;
begin
  -- Två 503 i rad: omprövning sex timmar efter det senaste, ärendet klass arbete hos zeus.
  t := pg_temp.stopp(pid, 'växeln HTTP 503 leverantören svarade inte', array[]::text[], now() - interval '3 hours');
  t := pg_temp.stopp(pid, 'växeln HTTP 503 leverantören svarade inte', array[]::text[], now() - interval '10 minutes');
  v := zeus_plan_omforsok_356(pid);
  if (v ->> 'tillats')::boolean or (v ->> 'upprepade')::int <> 2
     or (v ->> 'nasta_provning')::timestamptz <> (select completed_at from agent_tasks where id = t) + interval '6 hours'
     or v ->> 'orsak' not like 'tekniskt stopp (upprepat)%nästa omprövning %' then
    raise exception '409: två 503: %', v;
  end if;
  a := zeus_plan_arende_356(pid, v, null);
  perform zeus_plan_arenden_409();
  if (select klass from zeus_arende where id = a) <> 'arbete' or (select ansvarig from zeus_arende where id = a) <> 'zeus' then
    raise exception '409: ärendet efter två 503';
  end if;
  update agent_tasks set completed_at = now() - interval '7 hours' where id = t;
  if not (zeus_plan_omforsok_356(pid) ->> 'tillats')::boolean then raise exception '409: två 503 släpptes inte efter sex timmar'; end if;
  -- Kvot, sedan ett faktiskt nekat förslag, sedan kvot: inte i rad (räkningen nollställs), vanligt vänteläge.
  t := pg_temp.stopp(p2, 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.', array['anthropic:claude-opus-5-5:kvot'],
                     now() - interval '3 hours');
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || p2 || '] Prov 409 nekat emellan.', 'pending', ws) returning id into n;
  update agent_tasks set status = 'failed', created_at = now() - interval '2 hours', completed_at = now() - interval '2 hours',
         error = 'Planeringsförslaget nekades (356): prov 409' where id = n;
  insert into agent_events (task_id, event_type, data) values (n, 'byggplan_forslag_nekat', '{"orsak": "prov 409"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, n, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = n;
  t := pg_temp.stopp(p2, 'växeln HTTP 409 ingen_modell: 1x kvot. Se Växelns logg.', array['anthropic:claude-opus-5-5:kvot'],
                     now() - interval '10 minutes');
  v := zeus_plan_omforsok_356(p2);
  if (v ->> 'upprepade')::int <> 1 or v ->> 'orsak' not like 'tekniskt vänteläge (kvot)%' then
    raise exception '409: ett nekat förslag emellan nollställde inte räkningen: %', v;
  end if;
  a := zeus_plan_arende_356(p2, v, null);
  perform zeus_plan_arenden_409();
  if (select klass from zeus_arende where id = a) <> 'info' then raise exception '409: nollställt stopp blev inte info'; end if;
  update board_projects set status = 'pausad' where id in (pid, p2);
  raise notice '409 OK: två 503 i rad ger omprövning sex timmar efter det senaste och klass arbete; ett nekat förslag emellan nollställer räkningen';
end $irad$;

-- ---------------------------------------------------------------- 13. 409:s ärende känns igen på händelsen, inte rubriken (L5)
do $kannetecken$
declare
  pid uuid := pg_temp.projekt('Prov 409 kannetecken');
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  n uuid;
  a uuid;
begin
  insert into agent_tasks (goal, status, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 409 kännetecken.', 'pending', ws) returning id into n;
  update agent_tasks set status = 'failed', created_at = now() - interval '5 minutes', error = 'Planeringsförslaget nekades (356): prov 409'
   where id = n;
  insert into agent_events (task_id, event_type, data) values (n, 'byggplan_forslag_nekat', '{"orsak": "prov 409"}'::jsonb);
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values (ws, n, 'skriva', 'anthropic', 'claude-sonnet-5-5', 'reserverad', 0.5, 'selftest');
  update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.5, tokens_in = 10, tokens_out = 10 where task_id = n;
  a := zeus_plan_arende_356(pid, zeus_plan_omforsok_356(pid), null);
  -- 409:s rubrik utan 409:s händelse: ärendet rörs inte.
  update zeus_arende set ansvarig = 'zeus', rubrik = 'Planeringen för Prov 409 kannetecken har ett tekniskt stopp hos Zeus (kvot)'
   where id = a;
  perform zeus_plan_arenden_409();
  if (select ansvarig from zeus_arende where id = a) <> 'zeus' then raise exception '409: rubriken räckte som kännetecken'; end if;
  -- 409:s händelse med annan rubrik: 356:s ärende hos claude igen.
  update zeus_arende set rubrik = 'Annan rubrik' where id = a;
  insert into agent_events (task_id, event_type, data)
  values (n, 'byggplan_tekniskt_stopp_409', jsonb_build_object('arende', a, 'project_id', pid, 'ansvarig', 'zeus', 'klass', 'info'));
  perform zeus_plan_arenden_409();
  if (select ansvarig from zeus_arende where id = a) <> 'claude'
     or (select rubrik from zeus_arende where id = a) <> 'Planeringen för Prov 409 kannetecken står still: planförslaget nekades' then
    raise exception '409: händelsen räckte inte som kännetecken';
  end if;
  update board_projects set status = 'pausad' where id = pid;
  raise notice '409 OK: ett nekat förslag ger claude tillbaka bara när 409:s händelse för ärendet finns, oavsett rubrik';
end $kannetecken$;

rollback;
