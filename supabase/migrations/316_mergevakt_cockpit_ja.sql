-- 315: mergevakten godtar ägarens Cockpit-ja för exakt den mergade headen plus grön CI på samma head, utan krav på
-- kvalitetsbevis (Tobias 2026-11-14: "Ja i Cockpit + följdmigration").
--
-- Alla merger görs av det delade kontot Carneteg, så merged_by skiljer inte ägaren från Zeus. 277:s väg (ett
-- headbundet Cockpit-ja) kräver också ett giltigt kvalitetsbevis (zeus_kvalitet_giltig), och en PR med en fil i
-- C-listan klassas alltid som kritisk, vars kontroller isolerad_provning och rollback aldrig kan bevisas från CI.
-- Därför fäller kvalitetskontrollen varje C-listad merge, och vakten öppnar ett incidentärende också när ägaren
-- har sagt ja. 315 lägger till en väg efter 277:s, i övrigt är vakten 277:s text ordagrant:
--
-- 1. zeus_cockpit_agarja_315(pr, merge_sha, merge_identity): ett ja i beslutskön som
--    - gäller PR:en: pr_nummer = PR-numret, typ ovrigt, fragat_av cockpit_atgard (272:s producent);
--    - gäller exakt headen: bunt = 'cockpit272:<pr>:<head_sha>', där head_sha kommer ur GitHubs mergebevis
--      (277:s zeus_merge_identitet_277: repo, base main, pr, head_sha, merge_sha = den mergade sha:n, merged_at);
--    - är ägarens eget svar: svar = 'ja' och svar_av = 'tobias.carneteg@gmail.com'. svar och svar_av sätts bara av
--      253:s trigger zeus_agarbeslut_svar_spara, när ägaren (is_admin()) svarar på en väntande fråga, och ändras
--      aldrig efter det; status ja eller verkstalld;
--    - gavs före mergen: skapad_at <= besvarad_at < merged_at, och inte förfallen vid mergen.
--    Samma villkor som 277:s zeus_cockpit_merge_ja_277, plus att svar_av är ägaren.
-- 2. zeus_merge_vakt: när 277:s väg inte gav något godkännande och GitHub-bedömningen (auto_bevis) säger grön CI för
--    PR:en, den mergade sha:n och samma head som mergebeviset, godtas ett ja enligt 1 utan kvalitetsbevis. Mergen
--    räknas då som via ägaren (via_verkstallare, fraga_id = ja:et) och blir inget ärende. Allt annat är oförändrat:
--    merge_pr, 277:s väg med kvalitet, leveranskvitton (253), BK-A (246), väntan och ärendena.
-- 3. zeus_selftest_mergevakt_cockpit_ja_315 (16 delar), rullas tillbaka.
--
-- 315 kräver 246, 253, 272, 274 och 277. Den installerade källan kontrolleras överst (md5 av prosrc), innan något
-- skapas: bara 277:s version (fda35687a0849e1e4a1745b1a4347e50) eller 315:s egen (c6026a6fbf166da06564b6007efa8a5e)
-- godtas, annars ändras ingenting. Är 315:s version redan installerad byts vakten inte. Inga rader ändras.
-- Mutationsprov: tests/db/mergevakt_cockpit_ja_315.sql. Återställning: supabase/rollback/315_mergevakt_cockpit_ja.sql.

-- ================================================================ kontroll överst, innan något skapas
do $kontroll315$
declare
  v text;
begin
  if to_regprocedure('zeus_merge_vakt()') is null or to_regclass('zeus_merge_rapport') is null
     or to_regprocedure('zeus_cockpit_merge_ja_277(integer,text,jsonb)') is null
     or to_regprocedure('zeus_merge_identitet_277(jsonb,integer,text)') is null
     or to_regprocedure('zeus_cockpit_rapportera_272(jsonb)') is null
     or to_regprocedure('zeus_kvalitet_giltig(jsonb,text)') is null
     or to_regprocedure('zeus_agarbeslut_svar_spara()') is null then
    raise exception '315 kräver 246 (zeus_merge_rapport), 253, 272, 274 och 277 (zeus_merge_vakt). Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure;
  if v is distinct from 'fda35687a0849e1e4a1745b1a4347e50' and v is distinct from 'c6026a6fbf166da06564b6007efa8a5e' then
    raise exception '315: zeus_merge_vakt har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  -- Bindningen till ägaren vilar på 253:s svarstrigger och is_admin(): båda ska vara de kända.
  if (select md5(prosrc) from pg_proc where oid = 'zeus_agarbeslut_svar_spara()'::regprocedure)
       is distinct from '4a54a209e3af2d74113d332362fa8448'
     or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass
                     and t.tgname = 'zeus_agarbeslut_svar_spara' and t.tgenabled = 'O'
                     and t.tgfoid = 'zeus_agarbeslut_svar_spara()'::regprocedure) then
    raise exception '315: 253:s svarstrigger zeus_agarbeslut_svar_spara är ändrad eller avstängd. Ingenting ändrat.';
  end if;
  if position('''tobias.carneteg@gmail.com''' in (select prosrc from pg_proc where oid = 'is_admin()'::regprocedure)) = 0 then
    raise exception '315: is_admin() känner inte ägarens adress. Ingenting ändrat.';
  end if;
end $kontroll315$;

-- ================================================================ 1. ägarens headbundna Cockpit-ja
create or replace function zeus_cockpit_agarja_315(p_pr int, p_merge text, p_bevis jsonb)
returns uuid language plpgsql stable set search_path = public as $$
declare
  aid uuid;
  at timestamptz;
begin
  -- 277:s exakta GitHub-identitet: repo, base main, pr, head_sha, merge_sha = den mergade sha:n och merged_at.
  if not zeus_merge_identitet_277(p_bevis, p_pr, p_merge) then
    return null;
  end if;
  at := (p_bevis ->> 'merged_at')::timestamptz;
  select a.id into aid from zeus_agarbeslut a
   where a.pr_nummer = p_pr and a.typ = 'ovrigt' and a.fragat_av = 'cockpit_atgard'
     and a.bunt = 'cockpit272:' || p_pr || ':' || (p_bevis ->> 'head_sha')
     and a.status in ('ja', 'verkstalld') and a.svar = 'ja'
     -- Ägarens eget svar: 253:s trigger sätter svar_av till ägarens adress när is_admin() svarar.
     and a.svar_av = 'tobias.carneteg@gmail.com'
     and a.skapad_at is not null and a.besvarad_at is not null
     and a.skapad_at <= a.besvarad_at and a.besvarad_at < at
     and (a.forfaller_at is null or a.forfaller_at >= at)
   order by a.besvarad_at desc, a.id limit 1;
  return aid;
end $$;
revoke all on function zeus_cockpit_agarja_315(int, text, jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 2. mergevakten
do $fore315$
declare
  v text;
  v_ny text := $ny315$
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
    -- 277: manual merge efter ett äkta headbundet ja; identitet ensam är inte kvalitet.
    if not v_via and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}'
      and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha') then
      v_fraga:=zeus_cockpit_merge_ja_277(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
      v_via:=v_fraga is not null;
    end if;
    -- 315 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"): ägarens Cockpit-ja för exakt den mergade headen och
    -- grön CI på samma head räcker; kvalitetsbeviset krävs inte. Ja:et ska vara ägarens eget svar (svar_av).
    if not v_via and r.pr_nummer is not null and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}' then
      v_fraga:=zeus_cockpit_agarja_315(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
      v_via:=v_fraga is not null;
    end if;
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
$ny315$;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure;
  if v = 'c6026a6fbf166da06564b6007efa8a5e' then
    raise notice '315: zeus_merge_vakt har redan 315:s väg (md5 %). Ingen ändring.', v;
    return;
  end if;
  if v is distinct from 'fda35687a0849e1e4a1745b1a4347e50' then
    raise exception '315: zeus_merge_vakt har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_ny;
  select md5(prosrc) into v from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure;
  if v <> 'c6026a6fbf166da06564b6007efa8a5e' then
    raise exception '315: den nya zeus_merge_vakt fick en oväntad källtext (md5 %)', v;
  end if;
end $fore315$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 3. självtest
create or replace function zeus_selftest_mergevakt_cockpit_ja_315()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  zeus text := '{"role":"service_role"}';
  namn text[] := array[
    '1. den installerade vakten är 315:s (277:s text plus ägarvägen), och is_admin() har samma ägaradress',
    '2. ägarens Cockpit-ja för den mergade headen och grön CI godtas utan kvalitetsbevis (C-listad, kritisk), också verkställt',
    '3. ett ja som inte är ägarens eget svar (svar_av) godtas inte',
    '4. ett ja för en annan head godtas inte',
    '5. ett ja för ett annat PR-nummer godtas inte',
    '6. ett ja som gavs vid eller efter mergen, eller före frågan, godtas inte',
    '7. CI som inte är grön (kör, röd, okänd) godtas inte',
    '8. en CI-bedömning för en annan head, en annan PR eller en annan sha godtas inte',
    '9. ett mergebevis som saknas eller gäller en annan merge-commit godtas inte',
    '10. ett nej godtas inte, inte heller när frågans status sedan ändrats till verkställd',
    '11. status ja utan ägarens svar (som Zeus beslut inom mandat, 286) godtas inte',
    '12. en fråga från en annan producent eller av en annan typ godtas inte',
    '13. en fråga som avslutats (inaktuell, misslyckad) godtas inte',
    '14. ett ja som förföll före mergen godtas inte',
    '15. 277:s väg är oförändrad: ett giltigt kvalitetsbevis och ett ja med svar godtas som förut',
    '16. rättigheter: vakten och hjälpfunktionen nås inte av API-rollerna, självtestet bara av postgres'];
  fel text[] := array_fill(null::text, array[16]);
  fall text[] := array['agarja', 'verkstalld', 'annan_svarare', 'annan_head', 'annat_pr', 'sent_svar', 'samma_sekund',
    'skapad_efter_svar', 'ci_kor', 'ci_rod', 'ci_okand', 'ci_annan_head', 'ci_annat_pr', 'ci_annan_sha', 'bevis_saknas',
    'bevis_annan_merge', 'nej', 'nej_verkstalld', 'utan_svar', 'annan_producent', 'annan_typ', 'inaktuell', 'misslyckad',
    'forfallen', 'vag_277'];
  del int[] := array[2, 2, 3, 4, 5, 6, 6, 6, 7, 7, 7, 8, 8, 8, 9, 9, 10, 10, 11, 12, 12, 13, 13, 14, 15];
  rid bigint[] := '{}';
  qid uuid[] := '{}';
  s text;
  i int;
  nr int;
  head text;
  sha text;
  annan text := repeat('e', 40);
  at timestamptz;
  q uuid;
  bevis jsonb;
  auto jsonb;
  kval jsonb;
  m zeus_merge_rapport;
  v_src text;
  godta boolean;
  v16 text;
begin
  begin
    -- 1: källan och ägaradressen.
    select prosrc into v_src from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure;
    fel[1] := case
      when md5(v_src) <> 'c6026a6fbf166da06564b6007efa8a5e' then 'vakten är inte 315:s (md5 ' || md5(v_src) || ')'
      when position('''tobias.carneteg@gmail.com''' in (select prosrc from pg_proc where oid = 'is_admin()'::regprocedure)) = 0
        or position('and a.svar_av = ''tobias.carneteg@gmail.com'''
                    in (select prosrc from pg_proc where oid = 'zeus_cockpit_agarja_315(integer,text,jsonb)'::regprocedure)) = 0
        then 'hjälpfunktionen och is_admin() har inte samma ägaradress'
      else 'ok' end;

    -- 2-15: en fråga och en mergerapport per fall (eget PR-nummer, egen head och sha), sedan ett varv av vakten.
    at := date_trunc('second', now()) - interval '1 minute';
    for i in 1 .. array_length(fall, 1) loop
      s := fall[i];
      nr := 990315000 + i;
      head := md5('315-head-' || i) || left(md5('315-head2-' || i), 8);
      sha := md5('315-merge-' || i) || left(md5('315-merge2-' || i), 8);
      perform set_config('request.jwt.claims', zeus, true);
      q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 315: skyddad merge #' || nr,
        'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 315, rullas tillbaka.',
        'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
        'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
        'vid_nej', 'Ingen merge beställs.'));
      if q is null then
        raise exception 'frågan för % hamnade inte i kön', s;
      end if;
      if s in ('annan_svarare', 'vag_277') then
        -- Ett svar som inte kommer från ägarens session: bara 253:s historikflagga kan skriva det (rullas tillbaka).
        perform set_config('zeus.svar_backfill', '1', true);
        update zeus_agarbeslut set status = 'ja', svar = 'ja', svar_av = 'historik före 253', besvarad_at = now() where id = q;
        perform set_config('zeus.svar_backfill', '', true);
      elsif s = 'utan_svar' then
        update zeus_agarbeslut set status = 'ja', besvarad_at = now(), kommentar = 'Zeus beslutade inom mandat' where id = q;
      else
        -- Ägarens väg: is_admin() i ägarens session och zeus_agarbeslut_svara, som Cockpit anropar.
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, case when s like 'nej%' then 'nej' else 'ja' end, null);
        perform set_config('request.jwt.claims', zeus, true);
      end if;
      update zeus_agarbeslut set skapad_at = at - interval '2 minutes', besvarad_at = at - interval '1 minute', forfaller_at = null
       where id = q;
      case s
        when 'verkstalld', 'nej_verkstalld' then update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now() where id = q;
        when 'annan_head' then update zeus_agarbeslut set bunt = 'cockpit272:' || nr || ':' || annan where id = q;
        when 'annat_pr' then update zeus_agarbeslut set pr_nummer = nr + 1000 where id = q;
        when 'sent_svar' then update zeus_agarbeslut set besvarad_at = at + interval '1 second' where id = q;
        when 'samma_sekund' then update zeus_agarbeslut set besvarad_at = at where id = q;
        when 'skapad_efter_svar' then update zeus_agarbeslut set skapad_at = at - interval '30 seconds' where id = q;
        when 'annan_producent' then update zeus_agarbeslut set fragat_av = 'codex' where id = q;
        when 'annan_typ' then update zeus_agarbeslut set typ = 'merge_pr' where id = q;
        when 'inaktuell' then update zeus_agarbeslut set status = 'inaktuell' where id = q;
        when 'misslyckad' then update zeus_agarbeslut set status = 'misslyckad', verkstalld_at = now() where id = q;
        when 'forfallen' then update zeus_agarbeslut set forfaller_at = at - interval '1 second' where id = q;
        else null;
      end case;
      bevis := jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
        'head_sha', head, 'merge_sha', sha, 'merged_at', to_char(at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
      if s = 'bevis_annan_merge' then
        bevis := bevis || jsonb_build_object('merge_sha', annan);
      end if;
      -- Som scripts/kvalitet.py (fran_ci) för en C-listad PR: kritisk, utan isolerad prövning och rollback, aldrig giltig.
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', false, 'rollback', false),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      if s = 'vag_277' then
        kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'lag',
          'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true), 'riskdokumentation', '',
          'blockerande_fynd', false);
      end if;
      auto := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', head, 'squash', true,
        'ci', 'gron', 'c_lista', jsonb_build_array('supabase/migrations/315_mergevakt_cockpit_ja.sql'),
        'skal', jsonb_build_array('filer i C-listan', 'Kritisk kvalitetsrisk kräver separat ägarbeslut'),
        'kvalitet', kval, 'merge_identity', case when s = 'bevis_saknas' then null else bevis end);
      case s
        when 'ci_kor' then auto := auto || '{"ci": "kor"}'::jsonb;
        when 'ci_rod' then auto := auto || '{"ci": "rod"}'::jsonb;
        when 'ci_okand' then auto := auto || '{"ci": "okand"}'::jsonb;
        when 'ci_annan_head' then auto := auto || jsonb_build_object('head_sha', annan);
        when 'ci_annat_pr' then auto := auto || jsonb_build_object('pr', nr + 1);
        when 'ci_annan_sha' then auto := auto || jsonb_build_object('sha', annan);
        else null;
      end case;
      rid := rid || zeus_merge_rapportera(sha, nr, 'Carneteg', auto);
      qid := qid || q;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = any (rid);
    perform zeus_merge_vakt();
    for i in 1 .. array_length(fall, 1) loop
      select * into m from zeus_merge_rapport where id = rid[i];
      godta := fall[i] in ('agarja', 'verkstalld', 'vag_277');
      if m.id is null or m.kontrollerad_at is null then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': rapporten kontrollerades inte';
      elsif godta and (m.via_verkstallare is not true or m.fraga_id is distinct from qid[i] or m.arende_id is not null) then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': godtogs inte (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', ärende ' || coalesce(m.arende_id::text, 'inget') || ')';
      elsif not godta and (m.via_verkstallare is not false or m.fraga_id is not null or m.arende_id is null) then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': godtogs (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(m.fraga_id::text, 'ingen') || ')';
      end if;
    end loop;
    for i in 2 .. 15 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 15 loop
        if fel[i] is null or fel[i] = 'ok' then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 16: rättigheter, ägare, security definer och search_path.
  select case
    when has_function_privilege('anon', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('authenticated', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('service_role', 'zeus_merge_vakt()', 'execute') then 'en API-roll kan köra zeus_merge_vakt'
    when not p.prosecdef or p.proowner::regrole::text <> 'postgres' or p.proconfig is distinct from array['search_path=public']
      or p.prorettype <> 'jsonb'::regtype then 'vaktens security definer, ägare, search_path eller svarstyp ändrades'
    when has_function_privilege('anon', 'zeus_cockpit_agarja_315(integer,text,jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_agarja_315(integer,text,jsonb)', 'execute')
      or has_function_privilege('service_role', 'zeus_cockpit_agarja_315(integer,text,jsonb)', 'execute') then 'en API-roll kan köra hjälpfunktionen'
    when (select x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_agarja_315(integer,text,jsonb)'::regprocedure) then 'hjälpfunktionen är security definer eller saknar search_path'
    when has_function_privilege('anon', 'zeus_selftest_mergevakt_cockpit_ja_315()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_mergevakt_cockpit_ja_315()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_mergevakt_cockpit_ja_315()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x
               where x.oid = 'zeus_selftest_mergevakt_cockpit_ja_315()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end
    into v16
    from pg_proc p where p.oid = 'zeus_merge_vakt()'::regprocedure;
  fel[16] := coalesce(v16, 'zeus_merge_vakt saknas');

  for i in 1 .. 16 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_mergevakt_cockpit_ja_315() from public, anon, authenticated, service_role;
