-- 325: driftläget 2026-11-16 (läst med SELECT i drift) som fixtur, bara i en kastbar kopia (tests/db/robusta_sjalvtester_325.sh).
-- Kort i projekt (fable unavailable, opus, sonnet och kimi ready_to_probe), provbankens gemini-kort i reconcile med en
-- delad nyckelgrupp (301), zeus mistral-kort i reconcile med en delad nyckelgrupp (nattpasset 377b8caa, 2026-11-17), Board OS-taket 1000 kr under en förbrukning på 1115 kr, en riktig kimi-PR med aktivitet för
-- fem timmar sedan, ägarens nyare merge-mandat (286) och ett aktivt projekt utan baslinjerapport (svepet i 270 lägger
-- en riktig ägarfråga). Med driftens självtester blir granskning, inga_smatak_252, projekt_tillagg, projektbygge,
-- budget, modellval_uppgift, modellval_anropbar, agentaktivitet_221, beslutsrouting_253, incidenter_261,
-- utredning_till_beslut_269, beteende_262, reservation_264, styrkontrakt och mistral röda; med 325:s gröna.
\set ON_ERROR_STOP on
begin;
do $f$
declare
  wp uuid := (select id from zeus_workspaces where slug = 'projekt');
  wz uuid := (select id from zeus_workspaces where slug = 'zeus');
  wb uuid := (select id from zeus_workspaces where slug = 'provbank');
  gs uuid := gen_random_uuid();   -- 301: delad gemini-grupp
  gm uuid := gen_random_uuid();   -- delad mistral-grupp (zeus, projekt, provbank)
  k text; s record;
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.secret_fn', '1', true);
  foreach k in array array['anthropic','moonshot','openai','deepseek','xiaomi_mimo','gemini_vertex_eu','jev'] loop
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
    values (gen_random_uuid(), wp, k, 'drift 325', gen_random_uuid(), 'xxxx', 'fungerar', now() - interval '15 days');
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
    values (gen_random_uuid(), wz, k, 'drift 325', gen_random_uuid(), 'xxxx', 'fungerar', now() - interval '20 days');
  end loop;
  insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
  select gs, w, 'gemini_aistudio', 'drift 325', gen_random_uuid(), 'xxxx', 'fungerar', now() - interval '29 days'
    from unnest(array[wp, wz, wb]) w;
  insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, nyckel_satt_den)
  select gm, w, 'mistral', 'drift 325', gen_random_uuid(), 'xxxx', 'fungerar', now() - interval '25 days'
    from unnest(array[wp, wz, wb]) w;
  perform set_config('zeus.secret_fn', '', true);
  -- Korten (287/295 i projekt, provbankens gemini i reconcile, zeus sonnet available).
  for s in select * from (values
      (wp, 'anthropic', 'claude-fable-5-1', 'koda-stor', 'unavailable'),
      (wp, 'anthropic', 'claude-opus-5-5', 'koda-stor', 'ready_to_probe'),
      (wp, 'anthropic', 'claude-sonnet-5-5', 'koda-liten', 'ready_to_probe'),
      (wp, 'moonshot', 'kimi-k3', 'koda-liten', 'ready_to_probe'),
      (wb, 'gemini_aistudio', 'gemini-3.8-flash', 'koda-liten', 'reconcile'),
      (wz, 'anthropic', 'claude-sonnet-5-5', 'skriva', 'available'),
      (wz, 'mistral', 'mistral-small-2603', 'skriva', 'reconcile')) v(w, prov, modell, klass, status)
  loop
    insert into zeus_modellanslutningar (workspace_id, provider, model, access_path, klass, capability, status, reason,
                                         secret_id, secret_group, secret_set_at, next_probe_at)
    select s.w, s.prov, s.modell, 'vaxel', s.klass, 'tools', s.status, 'temporary', x.id, x.grupp_id, x.nyckel_satt_den,
           case when s.status = 'ready_to_probe' then now() + interval '1 day' end
      from zeus_secrets x where x.workspace_id = s.w and x.kind = s.prov and x.aktiv order by x.nyckel_satt_den desc limit 1;
  end loop;
  -- Klassa-routningen som i drift: mistral/mistral-small-2603 först (läst med SELECT 2026-11-17).
  update zeus_routing set provider = 'mistral', model = 'mistral-small-2603' where klass = 'klassa' and ordning = 1;
  -- Board OS-taket 1000 kr och en förbrukning över det.
  update zeus_installningar set varde = '1000' where nyckel = 'boardos.manadstak_sek';
  insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('drift 325: månadens förbrukning', wz, 'cancelled', 1115);
  -- En riktig kimi-PR med aktivitet för fem timmar sedan.
  insert into zeus_agent_pr (pr_nummer, agent, gren, titel, tillstand, skapad_at, uppdaterad_at)
  values (822, 'kimi', 'koordinator/drift-325', 'drift 325', 'oppen', now() - interval '2 days', now() - interval '5 hours');
  -- Ägarens automerge-mandat (286), nyare än rutinmandatet BK-A.
  perform set_config('zeus.mandat_fn', '1', true);
  insert into zeus_mandat (namn, atgarder, omfang, projekt_ids, kostnadstak_nyckel, kontroller, policy_version, beslut_ref, skapad_av)
  select 'Automerge inom kvalitetsgränsen', array['merge','automerge'], omfang, projekt_ids, kostnadstak_nyckel, kontroller,
         policy_version, 'drift 325: ägarens mandat 8 (286)', skapad_av
    from zeus_mandat where id = 1;
  perform set_config('zeus.mandat_fn', '', true);
end $f$;
do $b$
declare p uuid; wz uuid := (select id from zeus_workspaces where slug = 'projekt');
begin
  perform set_config('request.jwt.claims', '', true);
  insert into board_projects (name, status, workspace_id, phase) values ('Drift 325 baslinje', 'aktiv', wz, 'Validering') returning id into p;
  perform set_config('zeus.forstaelse_fn', '1', true);
  insert into zeus_projekt_forstaelse (project_id, kalla) values (p, 'import');
  insert into zeus_projekt_underlag_ko (project_id, behovs, begaran) values (p, false, 1);
  -- Analysen avslutades utan sparad rapport (den verifierade luckan, som Polymorphic och Mingle).
  insert into agent_tasks (goal, workspace_id, status) values ('[TEXTLÄGE] [PROJEKTANALYS ' || p || '] drift 325', wz, 'failed');
  perform set_config('zeus.forstaelse_fn', '', true);
end $b$;
commit;
select 'driftlage:' || (select count(*) from zeus_modellanslutningar) || ':' || round(zeus_budget_global_total()) || ':'
       || zeus_mandat_aktivt('merge') || ':' || (select senaste_pr from zeus_agent_aktivitet where agent = 'kimi')
       || ':' || (select count(*) from board_projects where name = 'Drift 325 baslinje')
       || ':' || (select provider from zeus_routing where klass = 'klassa' and ordning = 1);
