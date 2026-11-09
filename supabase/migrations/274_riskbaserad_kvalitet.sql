-- 274: Ägarbeslut #681, 2026-11-09. Riskbaserad kvalitet ersätter generell AI-ACK.
-- Kandidat för ordinarie testgren/torrkörning/release; inga drift-ja eller flaggor skapas.
-- Ingen ändring av mandatklasser, C-lista, budget, hemligheter, RLS eller auth.
-- Källfunktioner kopieras från senaste main-definitioner: 246 och 253 samt 272.
-- Versionsbundet kvalitetsunderlag kommer enbart från befintliga betrodda producenter.
-- AI-utlåtande, PR-text och ett saknat AI-svar är aldrig ett kvalitetskvitto.
-- Kvalitetsberedskap auktoriserar inte verkställighet; kritisk risk kräver ägarbeslut.

create or replace function zeus_kvalitet_giltig(p jsonb, p_head text)
returns boolean language plpgsql immutable set search_path=public as $$
declare
  risk text; krav text[]:=array['ci','relevanta_tester']; k text;
begin
  if jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>12000
    or p->'version' is distinct from '1'::jsonb
    or p->>'version' is distinct from '1'
    or p->>'policy_version' is distinct from '681-v1'
    or coalesce(p_head,'')!~'^[0-9a-f]{40}$'
    or p->>'head_sha' is distinct from p_head
    or jsonb_typeof(p->'kontroller') is distinct from 'object'
    or p->'blockerande_fynd' is distinct from 'false'::jsonb then return false;end if;
  risk:=p->>'riskklass';
  if risk is null or risk not in ('lag','medel','hog','kritisk') then return false;end if;
  if risk in ('medel','hog','kritisk') then
    krav:=krav||array['funktionstester','kodanalys'];
  end if;
  if risk in ('hog','kritisk') then
    krav:=krav||array['sakerhetstester','negativa_tester'];
    if jsonb_typeof(p->'riskdokumentation') is distinct from 'string'
      or length(btrim(p->>'riskdokumentation',E' \t\r\n\013\f')) not between 10 and 4000 then return false;end if;
  end if;
  if risk='kritisk' then krav:=krav||array['isolerad_provning','rollback'];end if;
  foreach k in array krav loop
    -- JSON-strängen "true", null och ett saknat värde är aldrig ett positivt testbevis.
    if p->'kontroller'->k is distinct from 'true'::jsonb then return false;end if;
  end loop;
  return true;
end $$;
revoke all on function zeus_kvalitet_giltig(jsonb,text) from public,anon,authenticated,service_role;
grant execute on function zeus_kvalitet_giltig(jsonb,text) to service_role;

-- Ren verifiering utan modell-, kö-, budget- eller ägarskrivning; ingår i nattens självtester.
create or replace function zeus_selftest_riskbaserad_kvalitet_274()
returns table(test text,ok boolean,detalj text) language plpgsql set search_path=public as $$
declare
  risk text; h text:=repeat('a',40); q jsonb; bad jsonb; fel boolean:=false;
begin
  q:=jsonb_build_object('version',1,'policy_version','681-v1','head_sha',h,
    'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true,'funktionstester',true,
      'kodanalys',true,'sakerhetstester',true,'negativa_tester',true,'isolerad_provning',true,'rollback',true),
    'riskdokumentation','Syntetiskt underlag: alla kontroller körda i isolerad provmiljö.',
    'blockerande_fynd',false);
  foreach risk in array array['lag','medel','hog','kritisk'] loop
    test:='Kvalitet274: '||risk||' med exakta versionsbundna bevis utan AI-ACK';
    ok:=zeus_kvalitet_giltig(q||jsonb_build_object('riskklass',risk),h);
    detalj:=case when ok then 'ok; kvalitetsberedskap är inte verkställighetsmandat' else 'giltigt underlag nekades' end;
    return next;
  end loop;
  q:=q||jsonb_build_object('riskklass','kritisk');
  foreach bad in array array[q-'version',q-'blockerande_fynd',q||'{"version":true}',
    q||'{"version":"1"}',q||'{"policy_version":"okand"}',q||'{"blockerande_fynd":true}',
    q||'{"riskdokumentation":"kort"}',q||jsonb_build_object('riskdokumentation',repeat('x',4001)),
    jsonb_set(q,'{kontroller,ci}','false'::jsonb),
    jsonb_set(q,'{kontroller,negativa_tester}','"true"'::jsonb),
    jsonb_set(q,'{kontroller,isolerad_provning}','false'::jsonb),
    jsonb_set(q,'{kontroller,rollback}','false'::jsonb),
    jsonb_set(q,'{head_sha}',to_jsonb(repeat('b',40)))] loop
    fel:=fel or zeus_kvalitet_giltig(bad,h);
  end loop;
  test:='Kvalitet274: fel version/head, osäkra fynd och saknade kritiska kontroller nekas';
  ok:=not fel;detalj:=case when ok then 'ok' else 'ogiltigt underlag godtogs' end;return next;
  test:='Kvalitet274: bara betrodd producent når verifieringsfunktionen';
  ok:=not has_function_privilege('anon','zeus_kvalitet_giltig(jsonb,text)','execute')
    and not has_function_privilege('authenticated','zeus_kvalitet_giltig(jsonb,text)','execute')
    and has_function_privilege('service_role','zeus_kvalitet_giltig(jsonb,text)','execute')
    and not has_function_privilege('anon','zeus_selftest_riskbaserad_kvalitet_274()','execute')
    and not has_function_privilege('authenticated','zeus_selftest_riskbaserad_kvalitet_274()','execute');
  detalj:=case when ok then 'ok' else 'felaktig åtkomst' end;return next;
end $$;
revoke all on function zeus_selftest_riskbaserad_kvalitet_274() from public,anon,authenticated,service_role;
grant execute on function zeus_selftest_riskbaserad_kvalitet_274() to service_role;

create or replace function zeus_merge_rapportera(p_sha text, p_pr int, p_merged_by text, p_auto jsonb)
returns bigint language plpgsql security definer set search_path = public as $$
declare
  v_id bigint;
  v_sha text := lower(p_sha);
  v_bevis jsonb := p_auto;
  v_auto boolean;
begin
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara mergevakten rapporterar';
  end if;
  if p_sha is null or v_sha !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: sha ska vara 40 hexadecimala tecken';
  end if;
  if v_bevis is not null and (jsonb_typeof(v_bevis) <> 'object' or octet_length(v_bevis::text) > 20000) then
    v_bevis := jsonb_build_object('auto', false, 'skal', jsonb_build_array('bedömningen har fel form eller är för stor'));
  end if;
  v_auto := coalesce(
    p_pr is not null
    and v_bevis -> 'auto' = 'true'::jsonb
    and v_bevis ->> 'pr' = p_pr::text
    and v_bevis ->> 'sha' = v_sha
    and coalesce(v_bevis ->> 'head_sha', '') ~ '^[0-9a-f]{40}$'
    and zeus_kvalitet_giltig(v_bevis->'kvalitet',v_bevis->>'head_sha')
    and v_bevis#>>'{kvalitet,riskklass}' <> 'kritisk'
    and v_bevis -> 'squash' = 'true'::jsonb
    and v_bevis ->> 'ci' = 'gron'
    and v_bevis -> 'c_lista' = '[]'::jsonb
    and v_bevis -> 'skal' = '[]'::jsonb, false);
  insert into zeus_merge_rapport (sha, pr_nummer, merged_by, auto_godkand, auto_bevis)
  values (v_sha, p_pr, nullif(left(btrim(coalesce(p_merged_by, '')), 100), ''), v_auto, v_bevis)
  on conflict (sha) do nothing
  returning id into v_id;
  if v_id is null then
    select id into v_id from zeus_merge_rapport where sha = v_sha;
  end if;
  return v_id;
end $$;
revoke all on function zeus_merge_rapportera(text,int,text,jsonb) from public,anon,authenticated,service_role;
grant execute on function zeus_merge_rapportera(text,int,text,jsonb) to service_role;


create or replace function zeus_merge_vakt()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_merge_rapport;
  v_via boolean;
  v_fraga uuid;
  v_sjalv bigint;  -- 246
  v_kvitto bigint;  -- 253
  v_arende uuid;  -- 253
  v_c_lista boolean;  -- 253
  v_motsagd boolean;  -- 253
  n_prov int := 0;
  n_fragor int := 0;
  n_auto int := 0;  -- 246
  n_kvitto int := 0;  -- 253
  n_arenden int := 0;  -- 253
begin
  for r in select * from zeus_merge_rapport
            where kontrollerad_at is null and rapporterad_at < now() - interval '5 minutes'
            order by id for update skip locked loop
    v_fraga := null;
    v_sjalv := null;  -- 246
    v_kvitto := null;  -- 253
    v_arende := null;  -- 253
    v_via := r.pr_nummer is not null
             and exists (select 1 from zeus_agarbeslut a
                          where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'verkstalld');
    v_motsagd := false;  -- 253
    -- 253: en merge med leveranskvitto för exakt den mergade sha:n loggas, ingen fråga och inget ärende.
    if not v_via and r.pr_nummer is not null then
      v_kvitto := zeus_leveranskvitto_for_merge(r.sha, r.pr_nummer);
    end if;
    -- 253: kvittot godtas bara om 246:s egen bedömning från GitHub (auto_bevis) inte motsäger det: finns bedömningen
    -- ska hela den aktuella kvalitetsbedömningen vara giltig. Ett äldre kvitto
    -- får aldrig dölja röd CI, kvarstående fynd eller felaktig squash/kvalitet.
    -- Äldre kvitton utan en aktuell bedömning behåller sin befintliga väg.
    if v_kvitto is not null and r.auto_bevis is not null then
      select r.auto_bevis -> 'c_lista' is distinct from '[]'::jsonb
             or r.auto_godkand is distinct from true
             or (r.auto_bevis ->> 'head_sha' is not null and lower(r.auto_bevis ->> 'head_sha') <> k.head_sha)
        into v_motsagd
        from zeus_leveranskvitto k where k.id = v_kvitto;
      if v_motsagd then
        v_kvitto := null;
      end if;
    end if;
    if v_kvitto is not null then
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      select 'merge', null, 'merge:pr:' || r.pr_nummer, k.head_sha, r.sha,
             left('Merge inom mandat (253): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') från head '
                  || left(k.head_sha, 7) || ', byggd av ' || k.byggare_leverantor || ' och granskad av '
                  || k.granskare_leverantor || ', grön CI på samma head, ingen fil i C-listan, mandat ' || k.mandat_id
                  || '. Leveranskvitto ' || k.id || '. Ångras med en revert-PR.', 2000),
             jsonb_build_object('merge_rapport', r.id, 'kvitto', k.id, 'mandat', k.mandat_id, 'policy', k.policy_version,
                                'kvitto_head', k.head_sha, 'kvitto_c_lista', to_jsonb(k.c_lista),
                                'github_bevis', r.auto_bevis)
        from zeus_leveranskvitto k where k.id = v_kvitto
      returning id into v_sjalv;
      n_kvitto := n_kvitto + 1;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv, kvitto_id = v_kvitto
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- 246: en BK-A-merge (docs/zeus/AUTONOMI.md) som mergevakten rapporterade med full bevisning ger ingen fråga;
    -- den loggas i zeus_sjalvandring. Ångras med en revert-PR.
    if not v_via and r.pr_nummer is not null and r.auto_godkand is true
       and not v_motsagd then  -- 253: ett motsagt kvitto blir ett ärende, också med 246:s bedömning
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('merge', null, 'merge:pr:' || r.pr_nummer, null, r.sha,
              left('BK-A-merge (246): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
                   || coalesce(r.merged_by, 'okänd') || ' som squash av head '
                   || left(coalesce(r.auto_bevis ->> 'head_sha', ''), 7) || ', med grön CI och '
                   || case when r.auto_bevis ? 'kvalitet'
                        then 'riskbaserad verifiering '||coalesce(r.auto_bevis#>>'{kvalitet,riskklass}','okänd')||' enligt681-v1'
                        else 'äldre versionsbundet granskningsunderlag' end
                   || ' på samma head och ingen fil i C-listan. '
                   || 'Ingen fråga ställdes. Ångras med en revert-PR.', 2000),
              coalesce(r.auto_bevis, '{}'::jsonb) || jsonb_build_object('merge_rapport', r.id))
      returning id into v_sjalv;
      n_auto := n_auto + 1;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- Verkställaren har mergat men inte hunnit skriva verkstalld: vänta, högst 30 minuter.
    if not v_via and r.pr_nummer is not null and r.rapporterad_at > now() - interval '30 minutes'
       and exists (select 1 from zeus_agarbeslut a
                    where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'ja') then
      continue;
    end if;
    if not v_via then
      -- 253: ett incidentärende i stället för zeus_larm_fraga.
      v_c_lista := exists (select 1 from zeus_leveranskvitto k where k.merge_sha = r.sha and cardinality(k.c_lista) > 0)
                   or jsonb_typeof(r.auto_bevis -> 'c_lista') = 'array' and jsonb_array_length(r.auto_bevis -> 'c_lista') > 0;
      if r.pr_nummer is not null then
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:pr:' || r.pr_nummer,
          'rubrik', 'Merge utan leveranskvitto: PR #' || r.pr_nummer,
          'beskrivning', 'PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
            || coalesce(r.merged_by, 'okänd')
            || case when v_c_lista then ' med en fil i C-listan, utan ägarens verkställda ja i beslutskön.'
                    else ' utan ett leveranskvitto för den mergade sha:n och utan ett verkställt ja i beslutskön.' end
            || case when v_motsagd then ' Kvittot motsägs av mergevaktens bedömning från GitHub (C-listan eller head).'
                    else '' end,
          'ansvarig', 'claude', 'pr_nummer', r.pr_nummer, 'head_sha', r.sha,
          'nasta_atgard', 'Utred diffen, påverkan och mandatet. Saknas underlag: återställ med en revert-PR. '
                          || 'Ägaren frågas bara om ändringen kräver ett nytt mandat.',
          'underlag', jsonb_build_object('merge_rapport', r.id, 'merged_by', r.merged_by, 'c_lista', v_c_lista,
                                         'kvitto_motsagt', v_motsagd, 'github_bevis', r.auto_bevis)));
      else
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'merge_vakt', 'signatur', 'merge:push:' || r.sha,
          'rubrik', 'Push till main utan PR: ' || left(r.sha, 7),
          'beskrivning', 'Main ändrades (' || left(r.sha, 7) || ') av en push som inte hör till någon PR.',
          'ansvarig', 'claude', 'head_sha', r.sha,
          'nasta_atgard', 'Utred pushen och återställ den med en revert-PR om den saknar underlag.',
          'underlag', jsonb_build_object('merge_rapport', r.id, 'merged_by', r.merged_by)));
      end if;
      n_arenden := n_arenden + 1;
    end if;
    update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = v_via, fraga_id = v_fraga,
                                  arende_id = v_arende  -- 253
     where id = r.id;
    n_prov := n_prov + 1;
  end loop;
  return jsonb_build_object('provade', n_prov, 'fragor', n_fragor, 'bk_a', n_auto,  -- 246: bk_a
                            'kvitto', n_kvitto, 'arenden', n_arenden);  -- 253
end $$;
revoke all on function zeus_merge_vakt() from public,anon,authenticated,service_role;


create or replace function zeus_selftest_merge_auto_246()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  agent_claims text := '{"role":"service_role"}';
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  msg text;
  n0 int;
  r1 bigint;
  m zeus_merge_rapport;
  s zeus_sjalvandring;
  sha_a text := repeat('a', 39) || '6';
  sha_b text := repeat('b', 39) || '6';
  sha_c text := repeat('c', 39) || '6';
  sha_d text := repeat('d', 39) || '6';
  head text := repeat('e', 39) || '6';
  bevis jsonb;
  fel jsonb;
  k text;
  i int;
  shas text[] := '{}';
begin
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_agarbeslut set status = 'inaktuell', besvarad_at = coalesce(besvarad_at, now())
     where fragat_av = 'merge_vakt' and status = 'vantar';
    -- Rapporter som väntar i drift prövas inte av självtestet (allt rullas tillbaka ändå).
    update zeus_merge_rapport set kontrollerad_at = now() where kontrollerad_at is null;

    -- 0. Objekten: kolumnerna, den nya rapportfunktionen, 'merge' i självändringen, 217:s cron-jobb oförändrat.
    msg := null;
    if (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'zeus_merge_rapport'
          and column_name in ('auto_godkand', 'auto_bevis', 'sjalvandring_id')) <> 3 then
      msg := 'kolumnerna saknas';
    end if;
    if to_regprocedure('zeus_merge_rapportera(text,int,text,jsonb)') is null
       or to_regprocedure('zeus_merge_rapportera(text,int,text)') is null then
      msg := coalesce(msg || '; ', '') || 'en av rapportfunktionerna saknas';
    end if;
    if not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                     and pg_get_constraintdef(oid) like '%''merge''%' and pg_get_constraintdef(oid) like '%''fas''%'
                     and pg_get_constraintdef(oid) like '%''budget''%' and pg_get_constraintdef(oid) like '%''autonomi''%') then
      msg := coalesce(msg || '; ', '') || 'zeus_sjalvandring_vad_check saknar merge eller ett tidigare värde';
    end if;
    if to_regclass('cron.job') is not null then
      execute $q$select exists (select 1 from cron.job where jobname = 'zeus-merge-vakt' and schedule = '*/10 * * * *')$q$ into ok;
      if not ok then msg := coalesce(msg || '; ', '') || 'cron-jobbet zeus-merge-vakt saknas'; end if;
    end if;
    test := 'kolumnerna, zeus_merge_rapportera med p_auto, självändringen merge och cron-jobbet finns';
    ok := msg is null; detalj := msg; return next;

    -- 1. BK-A-merge med full bevisning: ingen fråga, en rad i zeus_sjalvandring.
    msg := null;
    bevis := jsonb_build_object('version', 1, 'auto', true, 'pr', 999246, 'sha', sha_a, 'head_sha', head,
                                'squash', true, 'ci', 'gron', 'ci_antal', 4, 'c_lista', '[]'::jsonb, 'kvalitet',
                                jsonb_build_object('version',1,'policy_version','681-v1','head_sha',head,'riskklass','lag',
                                  'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true),
                                  'riskdokumentation','','blockerande_fynd',false),'skal','[]'::jsonb);
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_a, 999246, 'Carneteg', bevis);
    perform set_config('request.jwt.claims', '', true);
    select * into m from zeus_merge_rapport where id = r1;
    if m.auto_godkand is not true or m.auto_bevis is distinct from bevis then
      msg := 'rapporten fick inte auto_godkand: ' || row_to_json(m)::text;
    end if;
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    select * into s from zeus_sjalvandring where id = m.sjalvandring_id;
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'BK-A-mergen gav en fråga';
    end if;
    if m.kontrollerad_at is null or m.fraga_id is not null or m.via_verkstallare is not false or s.id is null
       or s.vad <> 'merge' or s.nyckel <> 'merge:pr:999246' or s.till <> sha_a or s.fran is not null
       or (s.bevis ->> 'merge_rapport')::bigint <> r1 or s.bevis->'kvalitet' is distinct from bevis->'kvalitet'
       or s.motivering not like 'BK-A-merge (246): PR #999246%'
       or (select count(*) from zeus_sjalvandring where nyckel = 'merge:pr:999246') <> 1 then
      msg := coalesce(msg || '; ', '') || 'fel logg: ' || row_to_json(m)::text || ' ' || coalesce(row_to_json(s)::text, 'ingen självändring');
    end if;
    test := 'BK-A-merge (auto, full bevisning): ingen fråga, en rad i zeus_sjalvandring, en gång';
    ok := msg is null; detalj := msg; return next;

    -- 2. Rapport utan bedömning (217:s tre argument): ett incidentärende (253), ingen fråga.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_b, 999247, 'Carneteg');
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    if m.auto_godkand is not null or m.sjalvandring_id is not null or m.via_verkstallare is not false
       or (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0  -- 253
       or m.fraga_id is not null
       or not exists (select 1 from zeus_arende where id = m.arende_id and status = 'oppen' and klass = 'incident'
                        and rubrik = 'Merge utan leveranskvitto: PR #999247') then
      msg := 'fel för rapporten utan bedömning: ' || row_to_json(m)::text;
    end if;
    test := 'rapport utan bedömning (tre argument): ett incidentärende "Merge utan leveranskvitto" (253), ingen fråga';
    ok := msg is null; detalj := msg; return next;

    -- 3. Bedömning som inte håller (varje villkor för sig, och auto false): auto_godkand false och ett ärende (253).
    msg := null;
    i := 0;
    foreach k in array array['auto', 'pr', 'sha', 'head_sha', 'kvalitet', 'squash', 'ci', 'c_lista', 'skal', 'form'] loop
      i := i + 1;
      shas := shas || lpad(i::text, 40, '9');
      fel := bevis || jsonb_build_object('pr', 999300 + i, 'sha', shas[i]);
      fel := case k
        when 'auto' then fel || jsonb_build_object('auto', false)
        when 'pr' then fel || jsonb_build_object('pr', 1)
        when 'sha' then fel || jsonb_build_object('sha', sha_a)
        when 'head_sha' then fel - 'head_sha'
        when 'kvalitet' then jsonb_set(fel,'{kvalitet,head_sha}',to_jsonb(repeat('f',40)))
        when 'squash' then fel || jsonb_build_object('squash', false)
        when 'ci' then fel || jsonb_build_object('ci', 'vantar')
        when 'c_lista' then fel || jsonb_build_object('c_lista', jsonb_build_array('.github/workflows/x.yml: C-listan'))
        when 'skal' then fel || jsonb_build_object('skal', jsonb_build_array('CI på head är rod'))
        else '[true]'::jsonb end;
      perform set_config('request.jwt.claims', agent_claims, true);
      r1 := zeus_merge_rapportera(shas[i], 999300 + i, 'Carneteg', fel);
      perform set_config('request.jwt.claims', '', true);
      if (select auto_godkand from zeus_merge_rapport where id = r1) is not false then
        msg := coalesce(msg || '; ', '') || k || ' gav auto_godkand';
      end if;
    end loop;
    -- Push utan PR med en bedömning som säger auto: ändå frågan.
    perform set_config('request.jwt.claims', agent_claims, true);
    perform zeus_merge_rapportera(sha_c, null, null, bevis || jsonb_build_object('sha', sha_c));
    perform set_config('request.jwt.claims', '', true);
    if (select auto_godkand from zeus_merge_rapport where sha = sha_c) is not false then
      msg := coalesce(msg || '; ', '') || 'pushen utan PR gav auto_godkand';
    end if;
    -- Mergevakten själv: en push utan PR ger frågan även om raden skulle säga auto.
    update zeus_merge_rapport set auto_godkand = true where sha = sha_c;
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes'
     where sha = sha_c or sha = any (shas);
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    -- 253: inga frågor; ett incidentärende per rapport.
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 then
      msg := coalesce(msg || '; ', '') || 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') - n0) || ', inte 0';
    end if;
    if exists (select 1 from zeus_merge_rapport where (sha = sha_c or sha = any (shas))
                 and (arende_id is null or fraga_id is not null or sjalvandring_id is not null)) then
      msg := coalesce(msg || '; ', '') || 'en rapport som inte höll fick inget ärende eller loggades som BK-A';
    end if;
    if (select count(distinct arende_id) from zeus_merge_rapport where sha = sha_c or sha = any (shas)) <> 11 then
      msg := coalesce(msg || '; ', '') || 'inte ett ärende per rapport';
    end if;
    if not exists (select 1 from zeus_arende a join zeus_merge_rapport x on x.arende_id = a.id
                    where x.sha = sha_c and a.rubrik like 'Push till main utan PR%') then
      msg := coalesce(msg || '; ', '') || 'pushen utan PR fick fel ärende';
    end if;
    test := 'bedömning som inte håller (auto, pr, sha, head, kvalitet, squash, CI, C-lista, skäl, form) och push utan PR: ett ärende (253)';
    ok := msg is null; detalj := msg; return next;

    -- 4. Samma sha igen ändrar inget: en rapport utan auto blir inte BK-A av en senare rapport.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_d, 999248, 'Carneteg');
    -- Anropet i en egen sats: en fråga i samma sats ser inte vad funktionen skrev.
    n0 := zeus_merge_rapportera(upper(sha_d), 999248, 'Carneteg', bevis || jsonb_build_object('pr', 999248, 'sha', sha_d));
    if n0 <> r1
       or (select auto_godkand from zeus_merge_rapport where id = r1) is not null
       or (select count(*) from zeus_merge_rapport where sha = sha_d) <> 1 then
      msg := 'en andra rapport för samma sha ändrade raden';
    end if;
    perform set_config('request.jwt.claims', '', true);
    test := 'samma sha igen (med auto) ändrar inte den första rapporten';
    ok := msg is null; detalj := msg; return next;

    -- 5. Bara service_role sätter auto; anon och authenticated kör ingen av funktionerna; ingen app-roll skriver.
    msg := null;
    foreach detalj in array array[owner_claims, '{"role":"anon"}', '{"role":"authenticated"}', ''] loop
      perform set_config('request.jwt.claims', detalj, true);
      begin
        perform zeus_merge_rapportera(repeat('8', 40), 999249, 'x', bevis || jsonb_build_object('pr', 999249, 'sha', repeat('8', 40)));
        msg := coalesce(msg || '; ', '') || 'auto godtogs med ' || coalesce(nullif(detalj, ''), 'direkt SQL');
      exception when others then
        if sqlerrm not like '%bara mergevakten rapporterar%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    if has_function_privilege('anon', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or has_function_privilege('public', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or not has_function_privilege('service_role', 'zeus_merge_rapportera(text,int,text,jsonb)', 'execute')
       or has_function_privilege('anon', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_rapportera(text,int,text)', 'execute')
       or has_function_privilege('anon', 'zeus_merge_vakt()', 'execute')
       or has_function_privilege('authenticated', 'zeus_merge_vakt()', 'execute')
       or has_function_privilege('service_role', 'zeus_merge_vakt()', 'execute')
       or has_function_privilege('anon', 'zeus_selftest_merge_auto_246()', 'execute')
       or has_function_privilege('authenticated', 'zeus_selftest_merge_auto_246()', 'execute') then
      msg := coalesce(msg || '; ', '') || 'fel rätt att köra en funktion';
    end if;
    foreach k in array array['anon', 'authenticated', 'service_role'] loop
      if has_table_privilege(k, 'zeus_merge_rapport', 'insert') or has_table_privilege(k, 'zeus_merge_rapport', 'update')
         or has_table_privilege(k, 'zeus_merge_rapport', 'delete')
         or has_column_privilege(k, 'zeus_merge_rapport', 'auto_godkand', 'update')
         or has_column_privilege(k, 'zeus_merge_rapport', 'auto_godkand', 'insert') then
        msg := coalesce(msg || '; ', '') || k || ' kan skriva zeus_merge_rapport';
      end if;
    end loop;
    test := 'bara service_role sätter auto; anon och authenticated kör ingen funktion; ingen app-roll skriver rapporten';
    ok := msg is null; detalj := msg; return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_merge_auto_246() from public,anon,authenticated;
grant execute on function zeus_selftest_merge_auto_246() to service_role;


create or replace function zeus_cockpit_rapportera_272(p jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  nr int; sha text; v_bunt text; aid uuid; q zeus_agarbeslut; a zeus_arende;
  grupp text:='vantar'; blockerare text; ansvarig text:='Zeus'; nasta text;
  behov boolean:=false; giltigt_ja boolean:=false; skapat boolean:=false; verifierat boolean:=false;
  meta jsonb; at timestamptz; url text; resultat text;
begin
  if zeus_request_role() is distinct from 'service_role' then
    raise exception '272: bara det betrodda synkjobbet rapporterar';
  end if;
  if jsonb_typeof(p) is distinct from 'object' or p->>'version' is distinct from '1'
    or length(p::text)>16000 then raise exception '272: ogiltigt underlag'; end if;
  nr:=(p->>'pr')::int; sha:=p->>'head_sha'; at:=(p->>'kontrollerad_at')::timestamptz;
  url:='https://github.com/Carneteg/Project-Zeus/pull/'||nr;
  if nr is null or nr<1 or sha is null or sha!~'^[0-9a-f]{40}$'
    or at is null or at>now()+interval '1 minute' or at<now()-interval '10 minutes'
    or p->>'lank' is distinct from url
    or p->>'ci_url' is distinct from 'https://github.com/Carneteg/Project-Zeus/commit/'||sha||'/checks'
    or coalesce(p->>'rubrik','')='' or length(p->>'rubrik')>180
    or coalesce(p->>'ci','') not in ('gron','rod','kor','okand')
    or coalesce(p->>'granskning','') not in ('klar','saknas','fynd','okand')
    or coalesce(p->>'pr_lage','') not in ('oppen','mergad','stangd')
    or jsonb_typeof(p->'kallor_ok') is distinct from 'boolean'
    or jsonb_typeof(p->'redo') is distinct from 'boolean'
    or jsonb_typeof(p->'agare_kravs') not in ('boolean','null')
    or (p->>'granskning'='klar' and coalesce(p->>'granskning_url','')!~
      ('^https://github\.com/Carneteg/Project-Zeus/pull/'||nr||'#pullrequestreview-[0-9]+$')) then
    raise exception '272: underlaget saknar giltig version, tid eller källbindning';
  end if;
  -- En källa per PR och atomisk avstämning även om två producenter sammanfaller.
  perform pg_advisory_xact_lock(hashtextextended('cockpit272:pr:'||nr,0));
  select * into a from zeus_arende where kalla='cockpit_arbetslage' and signatur='pr:'||nr
    order by uppdaterad_at desc limit 1 for update;
  if a.id is not null and (a.underlag->>'kontrollerad_at')::timestamptz>at then
    raise exception '272: en nyare kontroll finns redan';
  end if;
  v_bunt:='cockpit272:'||nr||':'||sha;
  select * into q from zeus_agarbeslut where pr_nummer=nr
    and (status in ('vantar','ja') or bunt=v_bunt)
    order by (status in ('vantar','ja')) desc,skapad_at desc limit 1 for update;
  giltigt_ja:=coalesce(q.id is not null and q.bunt=v_bunt and q.status='ja' and q.typ='ovrigt' and q.fragat_av='cockpit_atgard'
    and q.svar='ja' and q.besvarad_at is not null and q.svar_av is not null,false);
  if not (p->>'kallor_ok')::boolean then
    grupp:='kommande';blockerare:='Underlag kunde inte läsas eller ändrades under kontrollen';
    nasta:='Zeus läser om källorna. Inga beslut eller nollvärden antas.';
  elsif p->>'pr_lage'='mergad' then
    verifierat:=p->>'merge_ci'='gron' and coalesce(p->>'merge_sha','')~'^[0-9a-f]{40}$';
    if verifierat then
      grupp:='lost';blockerare:='';
      nasta:='Merge verifierad på '||(p->>'merge_sha')||'. Drift och projektleverans verifieras separat.';
    else blockerare:='Mergad kod saknar grönt resultatkvitto';nasta:='Zeus verifierar CI på den faktiska merge-commiten.';end if;
  elsif p->>'pr_lage'='stangd' then
    blockerare:='PR stängd utan verifierad merge';nasta:='Zeus stämmer av avbrutet arbete; det markeras inte löst.';
  elsif coalesce((p->>'utkast')::boolean,false) then
    grupp:='kommande';blockerare:='Förslaget är ännu ett utkast';nasta:='Zeus färdigställer underlaget innan något beslut behövs.';
  elsif p->>'ci'='rod' then
    blockerare:='CI är röd';nasta:='Zeus rättar och verifierar felet innan leveransen kan gå vidare.';
  elsif p->>'granskning'='fynd' then
    blockerare:='Granskningsfynd återstår';
    nasta:='Zeus rättar blockerande fynd och verifierar rättningen på aktuell head.';
  elsif not zeus_kvalitet_giltig(p->'kvalitet',sha) then
    blockerare:='Riskbaserat kvalitetsunderlag saknas eller är ogiltigt';
    nasta:='Zeus kompletterar tester och bevis för aktuell riskklass och head. AI-ACK krävs inte.';
  elsif p->>'ci'<>'gron' or not (p->>'redo')::boolean then
    blockerare:='Kontroller eller beroenden återstår';nasta:='Zeus slutför CI och synkar basgrenen; därefter nytt exakt granskningsunderlag.';
  elsif jsonb_typeof(p->'agare_kravs') is distinct from 'boolean' then
    grupp:='kommande';blockerare:='Beslutets omfattning är okänd';nasta:='Zeus verifierar vilka skyddade filer som berörs.';
  elsif not (p->>'agare_kravs')::boolean and p#>>'{kvalitet,riskklass}'<>'kritisk' then
    blockerare:='Inväntar Zeus leverans';nasta:='Zeus följer befintligt mandat och leveransgrindar. Ingen ny ägarfråga.';
  elsif q.id is not null and q.bunt is distinct from v_bunt then
    blockerare:='Tidigare beslut behöver stämmas av mot aktuell kodversion';
    nasta:='Zeus verifierar det tidigare godkännandets omfattning. Inget svar skrivs över och ingen ny dubblettfråga skapas.';
  elsif q.id is not null and (q.status='nej' or q.svar='nej') then
    blockerare:='Du har avböjt denna kodversion';nasta:='Zeus hanterar avslaget. Samma beslut frågas inte igen.';
  elsif q.id is not null and q.status not in ('vantar','ja') then
    blockerare:='Den tidigare frågan är avslutad och kan inte besvaras igen';
    nasta:='Zeus stämmer av det tidigare utfallet och säkerställer ett giltigt nästa steg. Inget nytt ja antas.';
  else
    grupp:='nu';ansvarig:='Du';blockerare:='';
    nasta:=case when giltigt_ja then 'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'
                else 'Läs granskningsunderlaget och ta ställning till den skyddade mergen i GitHub.' end;
    behov:=q.id is null;
    if behov then
      aid:=zeus_agarbeslut_skapa_v2(jsonb_build_object(
        'typ','ovrigt','kategori','mandat','fragat_av','cockpit_atgard','pr_nummer',nr,'bunt',v_bunt,
        'rubrik','Skyddad merge: #'||nr||' '||left(p->>'rubrik',140),
        'forklaring','Exakt kodversion: '||sha||chr(10)||'CI: '||(p->>'ci_url')||chr(10)
          ||'Riskbaserad verifiering:681-v1, riskklass '||(p#>>'{kvalitet,riskklass}')||chr(10)
          ||'Frivillig AI-granskning: '||coalesce(p->>'granskning_url','ej utförd')||chr(10)||'Åtgärd: '||url,
        'rekommendation','Läs underlaget och merga själv om du godkänner ändringen.',
        'risk','Skyddad ändring. Modell- och driftkostnad är okänd här; inga pengar eller produktion ändras av svaret.',
        'alternativ',jsonb_build_array('Godkänn manuell merge','Avstå'),
        'vid_ja','Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.',
        'vid_nej','Ingen merge beställs. Zeus hanterar ditt avslag och bevarar underlaget.'));
      if aid is null then raise exception '272: ägarfrågan hamnade inte i kön';end if;
      skapat:=true;
    else aid:=q.id;end if;
  end if;
  if aid is null then aid:=q.id;end if;
  meta:=p||jsonb_build_object('grupp',grupp,'ansvarig',ansvarig,'blockerare',blockerare,'nasta',nasta,
    'konsekvens',case when grupp='lost' then 'Endast mergen är verifierad; driftsättning ingår inte i detta kvitto.'
      else 'Leveransen och dess efterföljande steg väntar tills hindret är hanterat.' end,
    'beslut_id',aid,'saknat_koarende',behov,'koarende_skapat',skapat,'giltigt_ja',giltigt_ja,'resultat_verifierat',verifierat);
  select * into a from zeus_arende where kalla='cockpit_arbetslage' and signatur='pr:'||nr
    order by uppdaterad_at desc limit 1 for update;
  if a.id is null or (a.status in ('lost','stangd') and not verifierat) then
    aid:=zeus_arende_oppna(jsonb_build_object('klass','info','kalla','cockpit_arbetslage','signatur','pr:'||nr,
      'rubrik','Merge #'||nr||': '||left(p->>'rubrik',160),'ansvarig','zeus','pr_nummer',nr,'head_sha',sha,
      'beskrivning',blockerare,'nasta_atgard',nasta,'underlag',meta));
  else aid:=a.id;end if;
  update zeus_arende set head_sha=sha,underlag=meta,beskrivning=coalesce(nullif(blockerare,''),'Merge verifierad'),
    nasta_atgard=nasta,uppdaterad_at=now(),senast_sedd_at=now(),
    status=case when verifierat then 'lost' else 'oppen' end,
    stangd_at=case when verifierat then coalesce(stangd_at,now()) else null end,
    utfall=case when verifierat then nasta else null end where id=aid and kalla='cockpit_arbetslage';
  -- Endast den här producentens exakt bundna fråga får avslutas mot verifierad merge.
  if verifierat and q.id is not null and q.bunt=v_bunt and q.fragat_av='cockpit_atgard' and q.typ='ovrigt'
    and q.status in ('vantar','ja') then
    update zeus_agarbeslut set status=case when q.status='ja' then 'verkstalld' else 'inaktuell' end,
      verkstalld_at=now(),resultat=nasta where id=q.id;
  end if;
  return jsonb_build_object('head_sha',sha,'arende_id',aid,'grupp',grupp,'beslut_id',meta->'beslut_id',
    'giltigt_ja',giltigt_ja,'koarende_skapat',skapat);
end $$;
revoke all on function zeus_cockpit_rapportera_272(jsonb) from public,anon,authenticated,service_role;
grant execute on function zeus_cockpit_rapportera_272(jsonb) to service_role;


create or replace function zeus_selftest_cockpit_atgarder_272()
returns table(test text,ok boolean,detalj text) language plpgsql set search_path=public as $$
declare p jsonb; r jsonb; b uuid; a uuid; msg text; slutstatus text;
begin
  begin
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    p:=jsonb_build_object('version',1,'pr',990272,'head_sha',repeat('a',40),'rubrik','Syntetiskt Cockpit-prov',
      'kontrollerad_at',now(),'lank','https://github.com/Carneteg/Project-Zeus/pull/990272',
      'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||repeat('a',40)||'/checks',
      'ci','gron','granskning','saknas','granskning_url',null,'agare_kravs',true,
      'kallor_ok',true,'redo',false,'pr_lage','oppen','merge_sha',null,'merge_ci','okand');
    r:=zeus_cockpit_rapportera_272(p);a:=(r->>'arende_id')::uuid;
    if r->>'grupp'<>'vantar' or exists(select 1 from zeus_agarbeslut where pr_nummer=990272) then
      raise exception 'Saknat kvalitetsunderlag blev en ägarfråga';end if;
    p:=p||jsonb_build_object('redo',true,'kvalitet',jsonb_build_object(
      'version',1,'policy_version','681-v1','head_sha',repeat('a',40),'riskklass','lag',
      'kontroller',jsonb_build_object('ci',true,'relevanta_tester',true),
      'riskdokumentation','','blockerande_fynd',false));
    r:=zeus_cockpit_rapportera_272(p);b:=(r->>'beslut_id')::uuid;
    if r->>'grupp'<>'nu' or b is null or not (r->>'koarende_skapat')::boolean then
      raise exception 'Saknad fråga upptäcktes inte';end if;
    r:=zeus_cockpit_rapportera_272(p);
    if (select count(*) from zeus_agarbeslut where pr_nummer=990272)<>1
      or (r->>'koarende_skapat')::boolean then raise exception 'Dubblettfråga skapades';end if;
    foreach slutstatus in array array['misslyckad','inaktuell','verkstalld'] loop
      update zeus_agarbeslut set status=slutstatus where id=b;
      r:=zeus_cockpit_rapportera_272(p);
      if r->>'grupp'<>'vantar' or exists(select 1 from zeus_beslutsko where id=b) then
        raise exception 'Avslutad fråga % presenterades som svarbar',slutstatus;end if;
      update zeus_agarbeslut set status='vantar' where id=b;
    end loop;
    -- Bara syntetiska testdata; inget verkligt ägarsvar skapas eller körs.
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    perform zeus_agarbeslut_svara(b,'ja',null);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    r:=zeus_cockpit_rapportera_272(p);
    if not (r->>'giltigt_ja')::boolean or (r->>'beslut_id')::uuid<>b then
      raise exception 'Giltigt befintligt ja återanvändes inte';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('head_sha',repeat('b',40),
      'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||repeat('b',40)||'/checks',
      'kvalitet',jsonb_set(p->'kvalitet','{head_sha}',to_jsonb(repeat('b',40)))));
    if r->>'grupp'<>'vantar' or (r->>'giltigt_ja')::boolean then raise exception 'Ja flyttades till ny head';end if;
    r:=zeus_cockpit_rapportera_272(p||'{"kallor_ok":false}');
    if r->>'grupp'<>'kommande' then raise exception 'Läsfel blev svarbart';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40)));
    if (select status from zeus_arende where id=a)='lost' then raise exception 'Merge ensam blev löst';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40),'merge_ci','gron'));
    if r->>'grupp'<>'lost' or (select status from zeus_arende where id=a)<>'lost' then
      raise exception 'Verifierat mergeresultat saknas';end if;
    if (select status from zeus_agarbeslut where id=b)<>'verkstalld' then raise exception 'Frågan saknar verifierat utfall';end if;
    perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
    begin
      perform zeus_cockpit_rapportera_272(p);
      raise exception 'Klienten fick rapportera';
    exception when others then
      if sqlerrm='Klienten fick rapportera' then raise;end if;
      if sqlerrm not like '272: bara det betrodda%' then raise;end if;
    end;
    raise exception 'cockpit272_rollback';
  exception when others then
    if sqlerrm<>'cockpit272_rollback' then msg:=sqlerrm;end if;
  end;
  test:='Cockpit: riskbaserad kvalitet utan AI-ACK, tre lägen, saknad köfråga, dubblett, befintligt ja, ändrad head, läsfel och verifierat mergeutfall';
  ok:=msg is null;detalj:=coalesce(msg,'ok');return next;
  test:='Cockpit: bara service_role rapporterar, infoärenden ger ingen modellutredning';
  ok:=has_function_privilege('service_role','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('authenticated','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('anon','zeus_cockpit_rapportera_272(jsonb)','execute');
  detalj:=case when ok then 'ok' else 'felaktig åtkomst' end;return next;
end $$;
revoke all on function zeus_selftest_cockpit_atgarder_272() from public,anon,authenticated,service_role;
grant execute on function zeus_selftest_cockpit_atgarder_272() to service_role;

