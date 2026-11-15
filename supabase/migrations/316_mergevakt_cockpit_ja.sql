-- 316: ägarens Cockpit-ja för en skyddad merge: Cockpit frågar ägaren om en C-listad eller kritisk PR när CI är grön
-- på exakt headen, också innan det fullständiga kvalitetsbeviset finns, och mergevakten verkställer ägarens ja när
-- mergen har grön CI och giltig kritisk kvalitet på samma head. Ägarens ja ersätter aldrig kvalitetsbeviset.
-- (Tobias 2026-11-14: "Ja i Cockpit + följdmigration" och "Bygg ihop allt i 315"; numret 315 togs
-- av en annan migration, så den byggs som 316. Tobias 2026-11-15: "Följ Codex" (docs/zeus/KVALITET.md): vid
-- kvittering och verkställighet krävs zeus_kvalitet_giltig på exakt head, för kritisk risk med isolerad_provning
-- och rollback true.)
--
-- Alla merger görs av det delade kontot Carneteg, så merged_by skiljer inte ägaren från Zeus. 277:s väg (ett
-- headbundet Cockpit-ja) kräver ett giltigt kvalitetsbevis (zeus_kvalitet_giltig), och en PR med en fil i C-listan är
-- alltid kritisk, vars kontroller isolerad_provning och rollback inte bevisas från CI. Därför skapade Cockpit (272)
-- aldrig någon ägarfråga för en C-listad PR. 316 låter ägaren få frågan och svara före det fullständiga kvittot;
-- mergen godtas ändå först när isolerings- och återställningsbevisen finns (KVALITET.md: kritisk kräver isolerad
-- provning, fungerande återställningsväg och uttryckligt ägarbeslut före verkställighet).
--
-- 1. zeus_cockpit_agarja_316(pr, merge_sha, merge_identity), ny: ett ja i beslutskön som
--    - gäller PR:en: pr_nummer = PR-numret, typ ovrigt, fragat_av cockpit_atgard (272:s producent);
--    - gäller exakt headen: bunt = 'cockpit272:<pr>:<head_sha>', där head_sha kommer ur GitHubs mergebevis
--      (277:s zeus_merge_identitet_277: repo, base main, pr, head_sha, merge_sha = den mergade sha:n, merged_at);
--    - är ägarens eget svar: svar = 'ja' och svar_av = 'tobias.carneteg@gmail.com'. svar och svar_av sätts bara av
--      253:s trigger zeus_agarbeslut_svar_spara, när ägaren (is_admin()) svarar på en väntande fråga, och ändras
--      aldrig efter det; status ja eller verkstalld;
--    - gavs före mergen: skapad_at <= besvarad_at < merged_at, och inte förfallen vid mergen.
--    Samma villkor som 277:s zeus_cockpit_merge_ja_277, plus att svar_av är ägaren.
-- 2. zeus_merge_vakt: före 277:s väg, när GitHub-bedömningen (auto_bevis) säger grön CI för PR:en, den mergade
--    sha:n och samma head som mergebeviset, kvalitetsbedömningen uttryckligen saknar blockerande fynd
--    (blockerande_fynd = false) och är giltig för samma head enligt 274:s zeus_kvalitet_giltig (för kritisk risk
--    alltså också isolerad_provning och rollback true), godtas ett ja enligt 1. Mergen räknas som via ägaren
--    (via_verkstallare, fraga_id = ja:et), blir inget ärende, och frågan blir verkstalld. Ett fynd efter ja:et
--    (P0/P1-granskning, CHANGES_REQUESTED), en saknad bedömning eller en kontroll som saknas eller är false stoppar,
--    och då gäller 277:s väg och ärendena som förut. Allt annat är 277:s text ordagrant: merge_pr, 277:s väg,
--    leveranskvitton (253), BK-A (246), väntan och ärendena.
-- 3. zeus_cockpit_rapportera_272 (samma signatur, svar, rättigheter, security definer och search_path):
--    - mergeavstämningen är 277:s: en besvarad fråga verkställs mot en verifierad merge bara med grön CI, utan
--      granskningsfynd och med giltig kvalitet (zeus_kvalitet_giltig) på samma head; annars står den kvar som ja;
--    - en PR med agare_kravs (C-listad eller kritisk) får ägarfrågan före det fullständiga kvalitetsbeviset, när
--      kvalitetsbedömningen uttryckligen saknar blockerande fynd (blockerande_fynd = false; saknas fältet ställs ingen
--      fråga). Svaret gäller den headen; mergen godtas ändå bara med giltigt bevis enligt 2. Allt före och efter
--      gäller som förut: läsfel, mergad, stängd, utkast, röd CI och granskningsfynd (granskning = fynd) stoppar före,
--      och CI ska vara grön och PR:en redo efter;
--    - Cockpits egen fråga för en äldre head av samma PR (status vantar eller ja) blir inaktuell, och den nya headen
--      får en egen fråga. Ett svar på en annan producents fråga stoppar som förut;
--    - frågans förklaring tål en saknad riskklass och säger att mergen kräver giltigt kvalitetsbevis;
--    - ett ja med ogiltig kvalitet väntar på Zeus kvalitetsbevis (grupp vantar, ansvarig Zeus, ingen uppmaning att
--      merga); först när zeus_kvalitet_giltig är sann på samma head uppmanar Cockpit till merge. Frågans
--      rekommendation och vid_ja säger samma sak (Codex/Qodo på #827).
-- 4. zeus_selftest_cockpit_atgarder_272: steget med en ny head prövar 3 (egen fråga, ja:et inaktuellt och oflyttat).
-- 5. zeus_selftest_mergevakt_cockpit_ja_316 (25 delar), rullas tillbaka.
--
-- 316 kräver 246, 253, 272, 274 och 277. De installerade källorna kontrolleras överst (md5 av prosrc), innan något
-- skapas: för varje ersatt funktion godtas bara 277:s version eller 316:s egen, annars ändras ingenting. Är 316:s
-- version redan installerad byts funktionen inte. Inga rader ändras. Rättigheterna ändras inte.
-- 274:s zeus_kvalitet_giltig ska vara den kända (md5 1bb9fec4194da7ae95447a8aef8e0652, avstämd mot drift 2026-11-15).
-- 316:s egna objekt (zeus_cockpit_agarja_316 och självtestet) ska saknas eller vara exakt 316:s (md5), annars ändras
-- ingenting; en okänd version skrivs inte över.
-- Mutationsprov: tests/db/mergevakt_cockpit_ja_316.sql. Återställning: supabase/rollback/316_mergevakt_cockpit_ja.sql.

-- ================================================================ kontroll överst, innan något skapas
do $kontroll316$
declare
  f text;
  v text;
begin
  if to_regprocedure('zeus_merge_vakt()') is null or to_regclass('zeus_merge_rapport') is null
     or to_regprocedure('zeus_cockpit_merge_ja_277(integer,text,jsonb)') is null
     or to_regprocedure('zeus_merge_identitet_277(jsonb,integer,text)') is null
     or to_regprocedure('zeus_cockpit_rapportera_272(jsonb)') is null
     or to_regprocedure('zeus_selftest_cockpit_atgarder_272()') is null
     or to_regprocedure('zeus_kvalitet_giltig(jsonb,text)') is null
     or to_regprocedure('zeus_agarbeslut_svar_spara()') is null then
    raise exception '316 kräver 246 (zeus_merge_rapport), 253, 272, 274 och 277 (zeus_merge_vakt). Ingenting ändrat.';
  end if;
  foreach f in array array['zeus_merge_vakt()', 'zeus_cockpit_rapportera_272(jsonb)', 'zeus_selftest_cockpit_atgarder_272()'] loop
    select md5(prosrc) into v from pg_proc where oid = f::regprocedure;
    if not (f = 'zeus_merge_vakt()' and v in ('fda35687a0849e1e4a1745b1a4347e50', 'f766d5de6f6984acbdcd848ae7e52f29')
         or f = 'zeus_cockpit_rapportera_272(jsonb)' and v in ('1863c2c6cb1d36b06ff1af4881cbdeb5', 'ec16b816d863d0c880bd8ee116a9e63c')
         or f = 'zeus_selftest_cockpit_atgarder_272()' and v in ('2d12f3409377b9c2e1dd8962470fcfe3', '943027b2413229c07efc5729a4b8fd8b')) then
      raise exception '316: % har en okänd källtext (md5 %). Ingenting ändrat.', f, v;
    end if;
  end loop;
  -- 316:s egna objekt (hjälpfunktionen och självtestet): finns de ska de vara exakt 316:s, annars skrivs en okänd
  -- version inte över.
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_cockpit_agarja_316(integer,text,jsonb)');
  if to_regprocedure('zeus_cockpit_agarja_316(integer,text,jsonb)') is not null and v is distinct from 'c205dbbaaf73f66565885cd6f6f62967' then  -- egen316:agarja
    raise exception '316: zeus_cockpit_agarja_316(integer,text,jsonb) har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('zeus_selftest_mergevakt_cockpit_ja_316()');
  if to_regprocedure('zeus_selftest_mergevakt_cockpit_ja_316()') is not null and v is distinct from '7fe0565892f30002815faf0c1e3b16db' then  -- egen316:sjalvtest
    raise exception '316: zeus_selftest_mergevakt_cockpit_ja_316() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  -- Vakten och rapporten kräver 274:s kvalitetsregel: den ska vara den kända.
  if (select md5(prosrc) from pg_proc where oid = 'zeus_kvalitet_giltig(jsonb,text)'::regprocedure)
       is distinct from '1bb9fec4194da7ae95447a8aef8e0652' then
    raise exception '316: 274:s zeus_kvalitet_giltig har en okänd källtext. Ingenting ändrat.';
  end if;
  -- Bindningen till ägaren vilar på 253:s svarstrigger och is_admin(): båda ska vara de kända.
  if (select md5(prosrc) from pg_proc where oid = 'zeus_agarbeslut_svar_spara()'::regprocedure)
       is distinct from '4a54a209e3af2d74113d332362fa8448'
     or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass
                     and t.tgname = 'zeus_agarbeslut_svar_spara' and t.tgenabled = 'O'
                     and t.tgfoid = 'zeus_agarbeslut_svar_spara()'::regprocedure) then
    raise exception '316: 253:s svarstrigger zeus_agarbeslut_svar_spara är ändrad eller avstängd. Ingenting ändrat.';
  end if;
  if position('''tobias.carneteg@gmail.com''' in (select prosrc from pg_proc where oid = 'is_admin()'::regprocedure)) = 0 then
    raise exception '316: is_admin() känner inte ägarens adress. Ingenting ändrat.';
  end if;
end $kontroll316$;

-- ================================================================ 1. ägarens headbundna Cockpit-ja
create or replace function zeus_cockpit_agarja_316(p_pr int, p_merge text, p_bevis jsonb)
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
revoke all on function zeus_cockpit_agarja_316(int, text, jsonb) from public, anon, authenticated, service_role;

-- ================================================================ 2-4. mergevakten, Cockpits rapport och 272:s självtest
do $fore316$
declare
  f text;
  v text;
  v_fore text;
  v_ny text;
  v_text text;
  v_vakt text := $vakt316$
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
    -- 316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"; 2026-11-15: "Följ Codex"): ägarens Cockpit-ja för
    -- exakt den mergade headen verkställs när GitHub-bedömningen har grön CI, uttryckligen inga blockerande fynd och
    -- giltig kvalitet enligt 274 på samma head (kritisk: isolerad_provning och rollback true). Ägarens ja ersätter
    -- aldrig kvalitetsbeviset. Ja:et ska vara ägarens eget svar (svar_av). Saknas något gäller 277:s väg nedan.
    if not v_via and r.pr_nummer is not null and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis#>'{kvalitet,blockerande_fynd}'='false'::jsonb and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha')
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}' then
      v_fraga:=zeus_cockpit_agarja_316(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
      v_via:=v_fraga is not null;
      if v_via then
        update zeus_agarbeslut set status='verkstalld',verkstalld_at=coalesce(verkstalld_at,now()),
          resultat=left('Mergen godtogs av mergevakten (316): PR #'||r.pr_nummer||' mergades till main ('||left(r.sha,7)
            ||') från head '||left(r.auto_bevis->>'head_sha',7)||' med ägarens ja, grön CI och giltig kvalitet på samma head.',500)
         where id=v_fraga and status='ja';
      end if;
    end if;
    -- 277: manual merge efter ett äkta headbundet ja; identitet ensam är inte kvalitet.
    if not v_via and r.auto_bevis->>'ci'='gron'
      and r.auto_bevis->>'pr'=r.pr_nummer::text and r.auto_bevis->>'sha'=r.sha
      and r.auto_bevis->>'head_sha'=r.auto_bevis#>>'{merge_identity,head_sha}'
      and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha') then
      v_fraga:=zeus_cockpit_merge_ja_277(r.pr_nummer,r.sha,r.auto_bevis->'merge_identity');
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
$vakt316$;
  v_rapport text := $rapport316$
create or replace function zeus_cockpit_rapportera_272(p jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare
  nr int; sha text; v_bunt text; aid uuid; q zeus_agarbeslut; a zeus_arende;
  grupp text:='vantar'; blockerare text; ansvarig text:='Zeus'; nasta text;
  behov boolean:=false; giltigt_ja boolean:=false; skapat boolean:=false; verifierat boolean:=false;
  meta jsonb; at timestamptz; url text; resultat text;
  kval_ok boolean:=false;  -- 316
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
    verifierat:=p->>'merge_ci'='gron'
      and zeus_merge_identitet_277(p->'merge_identity',nr,p->>'merge_sha')
      and p->>'head_sha'=p#>>'{merge_identity,head_sha}';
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
  -- 316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"; KVALITET.md): en PR som kräver ägaren (C-listad eller
  -- kritisk) får ägarfrågan före det fullständiga kvalitetsbeviset, när kvalitetsbedömningen uttryckligen saknar
  -- blockerande fynd (blockerande_fynd = false; saknas fältet ställs ingen fråga). Granskningen ovan stoppar
  -- fortfarande, och CI ska vara grön på denna head (nästa villkor). Mergen kräver ändå giltig kvalitet (vakten).
  elsif not zeus_kvalitet_giltig(p->'kvalitet',sha)
    and not (p->'agare_kravs' is not distinct from 'true'::jsonb
             and p#>'{kvalitet,blockerande_fynd}' is not distinct from 'false'::jsonb) then  -- aldrig null: fail-closed
    blockerare:='Riskbaserat kvalitetsunderlag saknas eller är ogiltigt';
    nasta:='Zeus kompletterar tester och bevis för aktuell riskklass och head. AI-ACK krävs inte.';
  elsif p->>'ci'<>'gron' or not (p->>'redo')::boolean then
    blockerare:='Kontroller eller beroenden återstår';nasta:='Zeus slutför CI och synkar basgrenen; därefter nytt exakt granskningsunderlag.';
  elsif jsonb_typeof(p->'agare_kravs') is distinct from 'boolean' then
    grupp:='kommande';blockerare:='Beslutets omfattning är okänd';nasta:='Zeus verifierar vilka skyddade filer som berörs.';
  elsif not (p->>'agare_kravs')::boolean and p#>>'{kvalitet,riskklass}'<>'kritisk' then
    blockerare:='Inväntar Zeus leverans';nasta:='Zeus följer befintligt mandat och leveransgrindar. Ingen ny ägarfråga.';
  elsif q.id is not null and q.bunt is distinct from v_bunt
    and not (q.typ='ovrigt' and q.fragat_av='cockpit_atgard' and q.status in ('vantar','ja')
             and q.bunt like 'cockpit272:'||nr||':%') then  -- 316: Cockpits fråga för en äldre head ersätts nedan
    blockerare:='Tidigare beslut behöver stämmas av mot aktuell kodversion';
    nasta:='Zeus verifierar det tidigare godkännandets omfattning. Inget svar skrivs över och ingen ny dubblettfråga skapas.';
  elsif q.id is not null and (q.status='nej' or q.svar='nej') then
    blockerare:='Du har avböjt denna kodversion';nasta:='Zeus hanterar avslaget. Samma beslut frågas inte igen.';
  elsif q.id is not null and q.status not in ('vantar','ja') then
    blockerare:='Den tidigare frågan är avslutad och kan inte besvaras igen';
    nasta:='Zeus stämmer av det tidigare utfallet och säkerställer ett giltigt nästa steg. Inget nytt ja antas.';
  else
    -- 316 (Codex/Qodo på #827): ägaren får svara före det fullständiga kvalitetsbeviset, men Cockpit uppmanar till
    -- merge först när zeus_kvalitet_giltig är sann på denna head. Ett ja med ogiltig kvalitet väntar på Zeus bevis.
    kval_ok:=coalesce(zeus_kvalitet_giltig(p->'kvalitet',sha),false);
    if giltigt_ja and not kval_ok then
      grupp:='vantar';ansvarig:='Zeus';
      blockerare:='Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback) på denna head';
      nasta:='Ditt ja är sparat för denna head. Zeus tar fram kvalitetsbeviset; merga inte förrän Cockpit visar att det är giltigt.';
    else
      grupp:='nu';ansvarig:='Du';blockerare:='';
      nasta:=case when giltigt_ja then 'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'
                  when not kval_ok then 'Svara på frågan i Cockpit. Mergen väntar sedan på giltigt kvalitetsbevis (isolerad provning och rollback) på denna head.'
                  else 'Läs granskningsunderlaget och ta ställning till den skyddade mergen i GitHub.' end;
    end if;
    -- 316: Cockpits fråga för en äldre head av samma PR blir inaktuell och den nya headen får en egen fråga. Ägarens
    -- svar (svar, svar_av) står kvar och gäller bara den gamla headen.
    if q.id is not null and q.bunt is distinct from v_bunt then
      update zeus_agarbeslut set status='inaktuell',besvarad_at=coalesce(besvarad_at,now()),
        resultat='Ny kodversion '||sha||': frågan gällde en äldre head och blev inaktuell (316).'
       where id=q.id and status in ('vantar','ja');
      q:=null;
    end if;
    behov:=q.id is null;
    if behov then
      aid:=zeus_agarbeslut_skapa_v2(jsonb_build_object(
        'typ','ovrigt','kategori','mandat','fragat_av','cockpit_atgard','pr_nummer',nr,'bunt',v_bunt,
        'rubrik','Skyddad merge: #'||nr||' '||left(p->>'rubrik',140),
        'forklaring','Exakt kodversion: '||sha||chr(10)||'CI: '||(p->>'ci_url')||chr(10)
          ||'Riskbaserad verifiering:681-v1, riskklass '||coalesce(p#>>'{kvalitet,riskklass}','okänd')
          ||case when kval_ok then ''
                 else ' (ditt ja kan ges före det fullständiga kvalitetsbeviset, 316; mergen godtas först med giltig kvalitet på denna head, också isolerad provning och rollback)' end||chr(10)
          ||'Frivillig AI-granskning: '||coalesce(p->>'granskning_url','ej utförd')||chr(10)||'Åtgärd: '||url,
        'rekommendation',case when kval_ok then 'Läs underlaget och merga själv om du godkänner ändringen.'
          else 'Läs underlaget och svara. Merga inte förrän Cockpit visar giltigt kvalitetsbevis (isolerad provning och rollback) för denna head.' end,
        'risk','Skyddad ändring. Modell- och driftkostnad är okänd här; inga pengar eller produktion ändras av svaret.',
        'alternativ',jsonb_build_array('Godkänn manuell merge','Avstå'),
        'vid_ja',case when kval_ok then 'Ditt ja sparas för denna head. Du utför mergen själv i GitHub. Ingen automatmerge eller produktionsmigration startas.'
          else 'Ditt ja sparas för denna head. Mergen väntar på giltigt kvalitetsbevis (isolerad provning och rollback); Cockpit visar när du kan merga. Ingen automatmerge eller produktionsmigration startas.' end,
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
  -- 316 ("Följ Codex"): som i 277 verkställs ett ja här bara med grön CI, utan fynd och med giltig kvalitet på samma
  -- head; ägarens ja ersätter aldrig kvalitetsbeviset. Frågan är låst (for update) och bara status ja verkställs;
  -- vakten godtar sedan det verkställda ja:et utan att skriva om det (where status='ja').
  if verifierat and q.id is not null and q.bunt=v_bunt and q.fragat_av='cockpit_atgard' and q.typ='ovrigt'
    and (q.status='vantar' or (q.status='ja'
      and p->>'ci'='gron' and p->>'granskning'<>'fynd'
      and zeus_kvalitet_giltig(p->'kvalitet',sha)
      and zeus_cockpit_merge_ja_277(nr,p->>'merge_sha',p->'merge_identity')=q.id)) then
    update zeus_agarbeslut set status=case when q.status='ja' then 'verkstalld' else 'inaktuell' end,
      verkstalld_at=now(),resultat=nasta where id=q.id;
  end if;
  return jsonb_build_object('head_sha',sha,'arende_id',aid,'grupp',grupp,'beslut_id',meta->'beslut_id',
    'giltigt_ja',giltigt_ja,'koarende_skapat',skapat);
end $$;
$rapport316$;
  v_st272 text := $st316$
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
    -- 316: en ny head får en egen fråga; ja:et för den gamla headen blir inaktuellt och flyttas inte (prövas i en
    -- deltransaktion som rullas tillbaka, så att resten av provet gäller den första headen).
    begin
      r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('head_sha',repeat('b',40),
        'ci_url','https://github.com/Carneteg/Project-Zeus/commit/'||repeat('b',40)||'/checks',
        'kvalitet',jsonb_set(p->'kvalitet','{head_sha}',to_jsonb(repeat('b',40)))));
      if r->>'grupp'<>'nu' or (r->>'giltigt_ja')::boolean or (r->>'beslut_id')::uuid=b
        or (select status from zeus_agarbeslut where id=b)<>'inaktuell'
        or (select svar from zeus_agarbeslut where id=b)<>'ja'
        or not exists(select 1 from zeus_agarbeslut where id=(r->>'beslut_id')::uuid and status='vantar'
                        and bunt='cockpit272:990272:'||repeat('b',40)) then
        raise exception 'Ja flyttades till ny head eller ny head fick ingen egen fråga';end if;
      raise exception 'cockpit316_ny_head';
    exception when others then
      if sqlerrm<>'cockpit316_ny_head' then raise;end if;
    end;
    r:=zeus_cockpit_rapportera_272(p||'{"kallor_ok":false}');
    if r->>'grupp'<>'kommande' then raise exception 'Läsfel blev svarbart';end if;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40)));
    if (select status from zeus_arende where id=a)='lost' then raise exception 'Merge ensam blev löst';end if;
    -- Syntetiska tider i den alltid återställda testtransaktionen.
    update zeus_agarbeslut set skapad_at=now()-interval '2 minutes',besvarad_at=now()-interval '1 minute' where id=b;
    r:=zeus_cockpit_rapportera_272(p||jsonb_build_object('pr_lage','mergad','merge_sha',repeat('c',40),'merge_ci','gron',
      'merge_identity',jsonb_build_object('version',1,'repo','Carneteg/Project-Zeus','base','main',
        'pr',990272,'head_sha',repeat('a',40),'merge_sha',repeat('c',40),
        'merged_at',to_char((now()-interval '30 seconds') at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS"Z"'))));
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
  test:='Cockpit: riskbaserad kvalitet utan AI-ACK, tre lägen, saknad köfråga, dubblett, befintligt ja, ändrad head (egen fråga, 316), läsfel och verifierat mergeutfall';
  ok:=msg is null;detalj:=coalesce(msg,'ok');return next;
  test:='Cockpit: bara service_role rapporterar, infoärenden ger ingen modellutredning';
  ok:=has_function_privilege('service_role','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('authenticated','zeus_cockpit_rapportera_272(jsonb)','execute')
    and not has_function_privilege('anon','zeus_cockpit_rapportera_272(jsonb)','execute');
  detalj:=case when ok then 'ok' else 'felaktig åtkomst' end;return next;
end $$;
$st316$;
begin
  foreach f in array array['zeus_merge_vakt()', 'zeus_cockpit_rapportera_272(jsonb)', 'zeus_selftest_cockpit_atgarder_272()'] loop
    case f
      when 'zeus_merge_vakt()' then
        v_fore := 'fda35687a0849e1e4a1745b1a4347e50'; v_ny := 'f766d5de6f6984acbdcd848ae7e52f29'; v_text := v_vakt;
      when 'zeus_cockpit_rapportera_272(jsonb)' then
        v_fore := '1863c2c6cb1d36b06ff1af4881cbdeb5'; v_ny := 'ec16b816d863d0c880bd8ee116a9e63c'; v_text := v_rapport;
      else
        v_fore := '2d12f3409377b9c2e1dd8962470fcfe3'; v_ny := '943027b2413229c07efc5729a4b8fd8b'; v_text := v_st272;
    end case;
    select md5(prosrc) into v from pg_proc where oid = f::regprocedure;
    if v = v_ny then
      raise notice '316: % har redan 316:s version (md5 %). Ingen ändring.', f, v;
      continue;
    end if;
    if v is distinct from v_fore then
      raise exception '316: % har en okänd källtext (md5 %). Ingenting ändrat.', f, v;
    end if;
    execute v_text;
    select md5(prosrc) into v from pg_proc where oid = f::regprocedure;
    if v <> v_ny then
      raise exception '316: den nya % fick en oväntad källtext (md5 %)', f, v;
    end if;
  end loop;
end $fore316$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 5. självtest
create or replace function zeus_selftest_mergevakt_cockpit_ja_316()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  zeus text := '{"role":"service_role"}';
  namn text[] := array[
    '1. de installerade funktionerna är 316:s, och is_admin() har samma ägaradress som hjälpfunktionen',
    '2. ägarens Cockpit-ja för den mergade headen, grön CI och giltig kritisk kvalitet (isolerad_provning och rollback true) godtas, också verkställt',
    '3. ett ja som inte är ägarens eget svar (svar_av) verkställs inte av 316 (277:s väg godtar mergen som förut)',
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
    '16. en merge som godtas via ägarens ja gör frågan verkställd; 277:s väg och avvisade frågor ändras inte av vakten',
    '17. Cockpit skapar ägarfrågan för en C-listad, kritisk PR med grön CI före det fullständiga kvalitetsbeviset (head i bunt och text)',
    '18. blockerande fynd stoppar frågan: granskning fynd, eller blockerande_fynd i kvalitetsbedömningen',
    '19. övriga villkor gäller som förut: ingen ägarfråga utan agare_kravs, med CI som inte är grön, utan redo, som utkast eller utan kvalitetsbedömning',
    '20. en ny head: Cockpits fråga för den gamla headen (väntande eller ja) blir inaktuell, svaret står kvar, och en ny fråga skapas en gång',
    '21. rättigheter: vakten och hjälpfunktionen nås inte av API-rollerna, rapporten bara av service_role, självtestet bara av postgres',
    '22. blockerande fynd efter ägarens ja, eller en saknad kvalitetsbedömning, godtas inte och frågan blir inte verkställd',
    '23. Cockpit ser mergen före vakten: ett ja med giltig kvalitet verkställs av rapporten (som i 277), inte med fynd eller saknad bedömning, och vakten kör sedan utan dubbel effekt',
    '24. Följ Codex: isolerad_provning/rollback false/false, true/false eller false/true, en annan kontroll som saknas eller är false, saknad riskdokumentation eller fel policy ger ingen godkänd merge och ingen verkställd fråga',
    '25. ja med ogiltig kvalitet väntar på Zeus kvalitetsbevis (ingen merge-uppmaning, frågans text villkorad); med giltig kvalitet på samma head uppmanar Cockpit till merge'];
  fel text[] := array_fill(null::text, array[25]);
  e int;
  ix int;
  fall2 text[] := array['rapport_forst', 'rapport_fynd', 'rapport_kvalitet_saknas', 'rapport_fynd_saknas',
    'rapport_fynd_null', 'rapport_annan_svarare', 'iso:false:false', 'iso:true:false', 'iso:false:true'];
  rid2 bigint[] := '{}';
  qid2 uuid[] := '{}';
  res2 text[] := '{}';
  fall text[] := array['agarja', 'verkstalld', 'annan_svarare', 'annan_head', 'annat_pr', 'sent_svar', 'samma_sekund',
    'skapad_efter_svar', 'ci_kor', 'ci_rod', 'ci_okand', 'ci_annan_head', 'ci_annat_pr', 'ci_annan_sha', 'bevis_saknas',
    'bevis_annan_merge', 'nej', 'nej_verkstalld', 'utan_svar', 'annan_producent', 'annan_typ', 'inaktuell', 'misslyckad',
    'forfallen', 'vag_277', 'fynd_efter_ja', 'fynd_efter_ja_verkstalld', 'kvalitet_saknas', 'fynd_saknas', 'fynd_null',
    'iso:false:false', 'iso:true:false', 'iso:false:true',
    'false:ci', 'false:relevanta_tester', 'false:funktionstester', 'false:kodanalys', 'false:sakerhetstester', 'false:negativa_tester',
    'saknas:ci', 'saknas:relevanta_tester', 'saknas:funktionstester', 'saknas:kodanalys', 'saknas:sakerhetstester', 'saknas:negativa_tester', 'utan_riskdok', 'fel_policy'];
  del int[] := array[2, 2, 3, 4, 5, 6, 6, 6, 7, 7, 7, 8, 8, 8, 9, 9, 10, 10, 11, 12, 12, 13, 13, 14, 15, 22, 22, 22, 22, 22,
    24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24, 24];
  rid bigint[] := '{}';
  qid uuid[] := '{}';
  qstatus text[] := '{}';
  s text;
  i int;
  nr int;
  head text;
  head2 text;
  sha text;
  annan text := repeat('e', 40);
  at timestamptz;
  q uuid;
  q2 uuid;
  bevis jsonb;
  auto jsonb;
  kval jsonb;
  p jsonb;
  r jsonb;
  m zeus_merge_rapport;
  b zeus_agarbeslut;
  a2 zeus_arende;
  v_src text;
  godta boolean;
  v21 text;
begin
  begin
    -- 1: källorna och ägaradressen.
    fel[1] := case
      when (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure) <> 'f766d5de6f6984acbdcd848ae7e52f29'
        then 'vakten är inte 316:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) <> 'ec16b816d863d0c880bd8ee116a9e63c'
        then 'Cockpits rapport är inte 316:s'
      when (select md5(prosrc) from pg_proc where oid = 'zeus_selftest_cockpit_atgarder_272()'::regprocedure) <> '943027b2413229c07efc5729a4b8fd8b'
        then '272:s självtest är inte 316:s'
      when position('''tobias.carneteg@gmail.com''' in (select prosrc from pg_proc where oid = 'is_admin()'::regprocedure)) = 0
        or position('and a.svar_av = ''tobias.carneteg@gmail.com'''
                    in (select prosrc from pg_proc where oid = 'zeus_cockpit_agarja_316(integer,text,jsonb)'::regprocedure)) = 0
        then 'hjälpfunktionen och is_admin() har inte samma ägaradress'
      else 'ok' end;

    -- 2-16: en fråga och en mergerapport per fall (eget PR-nummer, egen head och sha), sedan ett varv av vakten.
    at := date_trunc('second', now()) - interval '1 minute';
    for i in 1 .. array_length(fall, 1) loop
      s := fall[i];
      nr := 990316000 + i;
      head := md5('316-head-' || i) || left(md5('316-head2-' || i), 8);
      sha := md5('316-merge-' || i) || left(md5('316-merge2-' || i), 8);
      perform set_config('request.jwt.claims', zeus, true);
      q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 316: skyddad merge #' || nr,
        'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 316, rullas tillbaka.',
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
        when 'verkstalld', 'nej_verkstalld', 'fynd_efter_ja_verkstalld' then update zeus_agarbeslut set status = 'verkstalld', verkstalld_at = now() where id = q;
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
      -- En C-listad PR är kritisk. Grunden är ett fullständigt kritiskt kvitto (isolerad prövning och rollback bevisade);
      -- fallen nedan tar bort en del av det.
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', true, 'rollback', true),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      if s = 'vag_277' then
        kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'lag',
          'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true), 'riskdokumentation', '',
          'blockerande_fynd', false);
      end if;
      auto := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', head, 'squash', true,
        'ci', 'gron', 'c_lista', jsonb_build_array('supabase/migrations/316_mergevakt_cockpit_ja.sql'),
        'skal', jsonb_build_array('filer i C-listan', 'Kritisk kvalitetsrisk kräver separat ägarbeslut'),
        'kvalitet', kval, 'merge_identity', case when s = 'bevis_saknas' then null else bevis end);
      case s
        when 'ci_kor' then auto := auto || '{"ci": "kor"}'::jsonb;
        when 'ci_rod' then auto := auto || '{"ci": "rod"}'::jsonb;
        when 'ci_okand' then auto := auto || '{"ci": "okand"}'::jsonb;
        -- Hela GitHub-bedömningen (CI och kvalitet) gäller en annan head än mergebeviset.
        when 'ci_annan_head' then auto := auto || jsonb_build_object('head_sha', annan, 'kvalitet', kval || jsonb_build_object('head_sha', annan));
        when 'ci_annat_pr' then auto := auto || jsonb_build_object('pr', nr + 1);
        when 'ci_annan_sha' then auto := auto || jsonb_build_object('sha', annan);
        -- 22: scripts/merge_vakt.py registrerar ett fynd efter ja:et (P0/P1, CHANGES_REQUESTED) som blockerande_fynd;
        -- kvalitet saknas när läsningen inte lyckades.
        when 'fynd_efter_ja', 'fynd_efter_ja_verkstalld' then
          auto := auto || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": true}'::jsonb);
        when 'kvalitet_saknas' then auto := auto - 'kvalitet';
        when 'fynd_saknas' then auto := auto || jsonb_build_object('kvalitet', kval - 'blockerande_fynd');
        when 'fynd_null' then auto := auto || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": null}'::jsonb);
        -- 24: saknad riskdokumentation eller en annan policy.
        when 'utan_riskdok' then auto := auto || jsonb_build_object('kvalitet', kval - 'riskdokumentation');
        when 'fel_policy' then auto := auto || jsonb_build_object('kvalitet', kval || '{"policy_version": "681-v0"}'::jsonb);
        else null;
      end case;
      -- 24 (Codex): isolerad_provning/rollback, och varje annan kontroll som är false eller saknas.
      if s like 'iso:%' then
        auto := auto || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller', (kval -> 'kontroller')
          || jsonb_build_object('isolerad_provning', split_part(s, ':', 2)::boolean, 'rollback', split_part(s, ':', 3)::boolean)));
      elsif s like 'false:%' then
        auto := auto || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller',
          (kval -> 'kontroller') || jsonb_build_object(split_part(s, ':', 2), false)));
      elsif s like 'saknas:%' then
        auto := auto || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller',
          (kval -> 'kontroller') - split_part(s, ':', 2)));
      end if;
      rid := rid || zeus_merge_rapportera(sha, nr, 'Carneteg', auto);
      qid := qid || q;
      qstatus := qstatus || (select a.status from zeus_agarbeslut a where a.id = q);
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = any (rid);
    perform zeus_merge_vakt();
    for i in 1 .. array_length(fall, 1) loop
      select * into m from zeus_merge_rapport where id = rid[i];
      select * into b from zeus_agarbeslut where id = qid[i];
      godta := fall[i] in ('agarja', 'verkstalld', 'annan_svarare', 'vag_277');
      if m.id is null or m.kontrollerad_at is null then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': rapporten kontrollerades inte';
      elsif godta and (m.via_verkstallare is not true or m.fraga_id is distinct from qid[i] or m.arende_id is not null) then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': godtogs inte (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', ärende ' || coalesce(m.arende_id::text, 'inget') || ')';
      elsif not godta and (m.via_verkstallare is not false or m.fraga_id is not null or m.arende_id is null) then
        fel[del[i]] := coalesce(fel[del[i]] || '; ', '') || fall[i] || ': godtogs (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(m.fraga_id::text, 'ingen') || ')';
      end if;
      -- 16: frågans status efter vakten.
      if fall[i] in ('agarja', 'verkstalld') then
        if b.status is distinct from 'verkstalld' or b.verkstalld_at is null or b.svar is distinct from 'ja'
           or (fall[i] = 'agarja' and position('Mergen godtogs av mergevakten (316)' in coalesce(b.resultat, '')) = 0) then
          fel[16] := coalesce(fel[16] || '; ', '') || fall[i] || ': frågan blev ' || coalesce(b.status, 'ingen');
        end if;
      elsif b.status is distinct from qstatus[i] then
        ix := case when del[i] = 15 then 16 else del[i] end;
        fel[ix] := coalesce(fel[ix] || '; ', '') || fall[i] || ': vakten ändrade frågan från ' || qstatus[i] || ' till ' || coalesce(b.status, 'ingen');
      end if;
    end loop;

    -- 17-20: Cockpits rapport (272) för en C-listad, kritisk PR. Underlaget som scripts/cockpit_atgarder.py skickar.
    perform set_config('request.jwt.claims', zeus, true);
    for i in 1 .. 12 loop
      nr := 990316100 + i;
      head := md5('316-cockpit-' || i) || left(md5('316-cockpit2-' || i), 8);
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', false, 'rollback', false),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 316 Cockpit ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', true,
        'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand', 'kvalitet', kval);
      case i
        when 2 then p := p || '{"granskning": "fynd"}'::jsonb || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": true}'::jsonb);
        when 3 then p := p || '{"granskning": "fynd"}'::jsonb;
        when 4 then p := p || jsonb_build_object('kvalitet', kval || '{"blockerande_fynd": true}'::jsonb);
        when 5 then p := p || '{"agare_kravs": false}'::jsonb;
        when 6 then p := p || '{"ci": "kor"}'::jsonb;
        when 7 then p := p || '{"ci": "okand"}'::jsonb;
        when 8 then p := p || '{"redo": false}'::jsonb;
        when 9 then p := p || '{"utkast": true}'::jsonb;
        when 10 then p := p - 'kvalitet';
        else null;
      end case;
      if i <= 10 then
        r := zeus_cockpit_rapportera_272(p);
        select * into b from zeus_agarbeslut where pr_nummer = nr;
        if i = 1 then
          if r ->> 'grupp' is distinct from 'nu' or not (r ->> 'koarende_skapat')::boolean or b.id is null
             or b.id is distinct from (r ->> 'beslut_id')::uuid or b.status <> 'vantar' or b.typ <> 'ovrigt'
             or b.fragat_av <> 'cockpit_atgard' or b.bunt is distinct from 'cockpit272:' || nr || ':' || head
             or b.rubrik not like 'Skyddad merge: #' || nr || ' %' or position(head in b.forklaring) = 0
             or position('mergen godtas först med giltig kvalitet' in b.forklaring) = 0 or b.svar is not null
             or not exists (select 1 from zeus_beslutsko k where k.id = b.id) then
            fel[17] := coalesce(fel[17] || '; ', '') || 'fall ' || i || ': grupp ' || coalesce(r ->> 'grupp', 'ingen')
              || ', fråga ' || coalesce(b.status || '/' || b.bunt, 'ingen');
          end if;
        elsif (r ->> 'grupp') = 'nu' or b.id is not null then
          fel[case when i <= 4 then 18 else 19 end] := coalesce(fel[case when i <= 4 then 18 else 19 end] || '; ', '')
            || 'fall ' || i || ': gav ' || coalesce(r ->> 'grupp', 'ingen') || ' och ' || coalesce(b.status, 'ingen fråga');
        end if;
      else
        -- 20: ny head. Fall 11: den gamla frågan har ägarens ja; fall 12: den gamla frågan väntar.
        r := zeus_cockpit_rapportera_272(p);
        q := (r ->> 'beslut_id')::uuid;
        if i = 11 then
          perform set_config('request.jwt.claims', agare, true);
          perform zeus_agarbeslut_svara(q, 'ja', null);
          perform set_config('request.jwt.claims', zeus, true);
        end if;
        head2 := md5('316-ny-head-' || i) || left(md5('316-ny-head2-' || i), 8);
        p := p || jsonb_build_object('head_sha', head2, 'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head2 || '/checks',
          'kvalitet', kval || jsonb_build_object('head_sha', head2));
        r := zeus_cockpit_rapportera_272(p);
        q2 := (r ->> 'beslut_id')::uuid;
        select * into b from zeus_agarbeslut where id = q;
        if r ->> 'grupp' is distinct from 'nu' or (r ->> 'giltigt_ja')::boolean or q2 is null or q2 = q
           or b.status is distinct from 'inaktuell' or position('Ny kodversion ' || head2 in coalesce(b.resultat, '')) = 0
           or (i = 11 and (b.svar is distinct from 'ja' or b.svar_av is distinct from 'tobias.carneteg@gmail.com'))
           or (i = 12 and b.svar is not null)
           or not exists (select 1 from zeus_agarbeslut x where x.id = q2 and x.status = 'vantar'
                           and x.bunt = 'cockpit272:' || nr || ':' || head2) then
          fel[20] := coalesce(fel[20] || '; ', '') || 'fall ' || i || ': grupp ' || coalesce(r ->> 'grupp', 'ingen')
            || ', gamla frågan ' || coalesce(b.status, 'ingen');
        end if;
        r := zeus_cockpit_rapportera_272(p);
        if (r ->> 'beslut_id')::uuid is distinct from q2 or (r ->> 'koarende_skapat')::boolean
           or (select count(*) from zeus_agarbeslut x where x.pr_nummer = nr and x.status = 'vantar') <> 1 then
          fel[20] := coalesce(fel[20] || '; ', '') || 'fall ' || i || ': den nya frågan dubblerades';
        end if;
      end if;
    end loop;

    -- 23: Cockpit (272) ser mergen före vakten. Ett ja med grön CI och giltig kvalitet på samma head verkställs av
    -- rapporten som i 277; vakten godtar sedan det verkställda ja:et utan att skriva om frågan. Fynd, saknad eller
    -- ofullständig bedömning (24: isolerad_provning/rollback som inte båda är true) står kvar som ja.
    at := date_trunc('second', now()) - interval '1 minute';
    for i in 1 .. array_length(fall2, 1) loop
      s := fall2[i];
      e := case when s like 'iso:%' then 24 else 23 end;
      nr := 990316200 + i;
      head := md5('316-rapport-head-' || i) || left(md5('316-rapport-head2-' || i), 8);
      sha := md5('316-rapport-merge-' || i) || left(md5('316-rapport-merge2-' || i), 8);
      perform set_config('request.jwt.claims', zeus, true);
      q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
        'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || head, 'rubrik', 'Självtest 316: rapport före vakt #' || nr,
        'forklaring', 'Exakt kodversion: ' || head || '. Syntetisk fråga i självtest 316, rullas tillbaka.',
        'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
        'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
        'vid_nej', 'Ingen merge beställs.'));
      if q is null then
        raise exception 'frågan för % hamnade inte i kön', s;
      end if;
      if s = 'rapport_annan_svarare' then
        perform set_config('zeus.svar_backfill', '1', true);
        update zeus_agarbeslut set status = 'ja', svar = 'ja', svar_av = 'historik före 253', besvarad_at = now() where id = q;
        perform set_config('zeus.svar_backfill', '', true);
      else
        perform set_config('request.jwt.claims', agare, true);
        perform zeus_agarbeslut_svara(q, 'ja', null);
        perform set_config('request.jwt.claims', zeus, true);
      end if;
      update zeus_agarbeslut set skapad_at = at - interval '2 minutes', besvarad_at = at - interval '1 minute', forfaller_at = null
       where id = q;
      bevis := jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
        'head_sha', head, 'merge_sha', sha, 'merged_at', to_char(at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'));
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', true, 'rollback', true),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      if s like 'iso:%' then
        kval := kval || jsonb_build_object('kontroller', (kval -> 'kontroller')
          || jsonb_build_object('isolerad_provning', split_part(s, ':', 2)::boolean, 'rollback', split_part(s, ':', 3)::boolean));
      end if;
      case s
        when 'rapport_fynd' then kval := kval || '{"blockerande_fynd": true}'::jsonb;
        when 'rapport_fynd_saknas' then kval := kval - 'blockerande_fynd';
        when 'rapport_fynd_null' then kval := kval || '{"blockerande_fynd": null}'::jsonb;
        else null;
      end case;
      -- Underlaget som scripts/cockpit_atgarder.py skickar för en mergad PR.
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 316 rapport före vakt ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', false,
        'pr_lage', 'mergad', 'utkast', false, 'merge_sha', sha, 'merge_identity', bevis, 'merge_ci', 'gron', 'kvalitet', kval);
      if s = 'rapport_kvalitet_saknas' then
        p := p - 'kvalitet';
      end if;
      r := zeus_cockpit_rapportera_272(p);
      select * into b from zeus_agarbeslut where id = q;
      if r ->> 'grupp' is distinct from 'lost' then
        fel[e] := coalesce(fel[e] || '; ', '') || s || ': mergen verifierades inte (' || coalesce(r ->> 'grupp', 'ingen') || ')';
      elsif s in ('rapport_forst', 'rapport_annan_svarare') and (b.status is distinct from 'verkstalld' or b.verkstalld_at is null
            or position('Merge verifierad på ' || sha in coalesce(b.resultat, '')) = 0) then
        fel[e] := coalesce(fel[e] || '; ', '') || s || ': rapporten verkställde inte ägarens ja (' || coalesce(b.status, 'ingen') || ')';
      elsif s not in ('rapport_forst', 'rapport_annan_svarare') and b.status is distinct from 'ja' then
        fel[e] := coalesce(fel[e] || '; ', '') || s || ': rapporten ändrade frågan till ' || coalesce(b.status, 'ingen');
      end if;
      res2 := res2 || b.resultat;
      auto := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', head, 'squash', true,
        'ci', 'gron', 'c_lista', jsonb_build_array('supabase/migrations/316_mergevakt_cockpit_ja.sql'),
        'skal', jsonb_build_array('filer i C-listan', 'Kritisk kvalitetsrisk kräver separat ägarbeslut'),
        'kvalitet', kval, 'merge_identity', bevis);
      if s = 'rapport_kvalitet_saknas' then
        auto := auto - 'kvalitet';
      end if;
      rid2 := rid2 || zeus_merge_rapportera(sha, nr, 'Carneteg', auto);
      qid2 := qid2 || q;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = any (rid2);
    perform zeus_merge_vakt();
    for i in 1 .. array_length(fall2, 1) loop
      e := case when fall2[i] like 'iso:%' then 24 else 23 end;
      select * into m from zeus_merge_rapport where id = rid2[i];
      select * into b from zeus_agarbeslut where id = qid2[i];
      if m.id is null or m.kontrollerad_at is null then
        fel[e] := coalesce(fel[e] || '; ', '') || fall2[i] || ': vakten kontrollerade inte rapporten';
      elsif fall2[i] in ('rapport_forst', 'rapport_annan_svarare') then
        if m.via_verkstallare is not true or m.fraga_id is distinct from qid2[i] or m.arende_id is not null
           or b.status is distinct from 'verkstalld' or b.resultat is distinct from res2[i]
           or position('Mergen godtogs av mergevakten (316)' in coalesce(b.resultat, '')) > 0 then
          fel[e] := coalesce(fel[e] || '; ', '') || fall2[i] || ': vakten gav dubbel effekt eller godtog inte (via '
            || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(b.status, 'ingen') || ')';
        end if;
      elsif m.via_verkstallare is not false or m.fraga_id is not null or m.arende_id is null or b.status is distinct from 'ja' then
        fel[e] := coalesce(fel[e] || '; ', '') || fall2[i] || ': vakten godtog (via '
          || coalesce(m.via_verkstallare::text, 'null') || ', fråga ' || coalesce(b.status, 'ingen') || ')';
      end if;
    end loop;

    for i in 2 .. 20 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    fel[22] := coalesce(fel[22], 'ok');
    fel[23] := coalesce(fel[23], 'ok');
    -- 25: Cockpit (272) med ägarens ja: ogiltig kvalitet väntar, giltig kvalitet på samma head ger merge-uppmaning.
    perform set_config('request.jwt.claims', zeus, true);
    for i in 1 .. 2 loop
      nr := 990316400 + i;
      head := md5('316-vantar-' || i) || left(md5('316-vantar2-' || i), 8);
      kval := jsonb_build_object('version', 1, 'policy_version', '681-v1', 'head_sha', head, 'riskklass', 'kritisk',
        'kontroller', jsonb_build_object('ci', true, 'relevanta_tester', true, 'funktionstester', true, 'kodanalys', true,
          'sakerhetstester', true, 'negativa_tester', true, 'isolerad_provning', i = 2, 'rollback', i = 2),
        'riskdokumentation', 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd', false);
      p := jsonb_build_object('version', 1, 'pr', nr, 'head_sha', head, 'rubrik', 'Självtest 316 väntar på bevis ' || i,
        'kontrollerad_at', now(), 'lank', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr,
        'ci_url', 'https://github.com/Carneteg/Project-Zeus/commit/' || head || '/checks',
        'ci', 'gron', 'granskning', 'saknas', 'granskning_url', null, 'agare_kravs', true, 'kallor_ok', true, 'redo', true,
        'pr_lage', 'oppen', 'utkast', false, 'merge_sha', null, 'merge_identity', null, 'merge_ci', 'okand', 'kvalitet', kval);
      r := zeus_cockpit_rapportera_272(p);
      q := (r ->> 'beslut_id')::uuid;
      select * into b from zeus_agarbeslut where id = q;
      -- Frågan ställs i båda fallen; texten uppmanar till merge bara med giltig kvalitet.
      if r ->> 'grupp' is distinct from 'nu' or b.id is null
         or (i = 1 and (position('Merga inte' in b.rekommendation) = 0 or position('väntar på giltigt kvalitetsbevis' in b.vid_ja) = 0
                        or position('Du utför mergen' in b.vid_ja) > 0))
         or (i = 2 and (position('merga själv' in b.rekommendation) = 0 or position('Du utför mergen själv' in b.vid_ja) = 0)) then
        fel[25] := coalesce(fel[25] || '; ', '') || 'fall ' || i || ': frågan (' || coalesce(r ->> 'grupp', 'ingen') || ') '
          || coalesce(b.rekommendation, 'ingen') || ' / ' || coalesce(b.vid_ja, 'ingen');
      end if;
      perform set_config('request.jwt.claims', agare, true);
      perform zeus_agarbeslut_svara(q, 'ja', null);
      perform set_config('request.jwt.claims', zeus, true);
      r := zeus_cockpit_rapportera_272(p);
      select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
      if i = 1 and (r ->> 'grupp' is distinct from 'vantar' or not (r ->> 'giltigt_ja')::boolean
           or a2.underlag ->> 'ansvarig' is distinct from 'Zeus'
           or position('väntar på giltigt kvalitetsbevis' in coalesce(a2.underlag ->> 'blockerare', '')) = 0
           or position('utför den skyddade mergen' in coalesce(a2.underlag ->> 'nasta', '')) > 0) then
        fel[25] := coalesce(fel[25] || '; ', '') || 'ja med ogiltig kvalitet: ' || coalesce(r ->> 'grupp', 'ingen') || ' / '
          || coalesce(a2.underlag ->> 'nasta', 'ingen');
      end if;
      if i = 1 then
        -- Samma head, nu med isolerad provning och rollback bevisade: merge-uppmaning.
        p := p || jsonb_build_object('kvalitet', kval || jsonb_build_object('kontroller', (kval -> 'kontroller')
          || '{"isolerad_provning": true, "rollback": true}'::jsonb));
        r := zeus_cockpit_rapportera_272(p);
        select * into a2 from zeus_arende where kalla = 'cockpit_arbetslage' and signatur = 'pr:' || nr;
      end if;
      if r ->> 'grupp' is distinct from 'nu' or not (r ->> 'giltigt_ja')::boolean or a2.underlag ->> 'ansvarig' is distinct from 'Du'
         or a2.underlag ->> 'nasta' is distinct from 'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'
         or (r ->> 'beslut_id')::uuid is distinct from q then
        fel[25] := coalesce(fel[25] || '; ', '') || 'fall ' || i || ', ja med giltig kvalitet: ' || coalesce(r ->> 'grupp', 'ingen')
          || ' / ' || coalesce(a2.underlag ->> 'nasta', 'ingen');
      end if;
    end loop;

    fel[24] := coalesce(fel[24], 'ok');
    fel[25] := coalesce(fel[25], 'ok');
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 25 loop
        if fel[i] is null or fel[i] = 'ok' then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 21: rättigheter, ägare, security definer och search_path.
  select case
    when has_function_privilege('anon', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('authenticated', 'zeus_merge_vakt()', 'execute')
      or has_function_privilege('service_role', 'zeus_merge_vakt()', 'execute') then 'en API-roll kan köra zeus_merge_vakt'
    when not p0.prosecdef or p0.proowner::regrole::text <> 'postgres' or p0.proconfig is distinct from array['search_path=public']
      or p0.prorettype <> 'jsonb'::regtype then 'vaktens security definer, ägare, search_path eller svarstyp ändrades'
    when has_function_privilege('anon', 'zeus_cockpit_agarja_316(integer,text,jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_agarja_316(integer,text,jsonb)', 'execute')
      or has_function_privilege('service_role', 'zeus_cockpit_agarja_316(integer,text,jsonb)', 'execute') then 'en API-roll kan köra hjälpfunktionen'
    when (select x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_agarja_316(integer,text,jsonb)'::regprocedure) then 'hjälpfunktionen är security definer eller saknar search_path'
    when has_function_privilege('anon', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or has_function_privilege('authenticated', 'zeus_cockpit_rapportera_272(jsonb)', 'execute')
      or not has_function_privilege('service_role', 'zeus_cockpit_rapportera_272(jsonb)', 'execute') then 'rapportens rättigheter ändrades'
    when (select not x.prosecdef or x.proconfig is distinct from array['search_path=public'] from pg_proc x
           where x.oid = 'zeus_cockpit_rapportera_272(jsonb)'::regprocedure) then 'rapporten är inte längre security definer med search_path'
    when has_function_privilege('anon', 'zeus_selftest_cockpit_atgarder_272()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_cockpit_atgarder_272()', 'execute') then '272:s självtest kan köras av anon eller authenticated'
    when has_function_privilege('anon', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute')
      or has_function_privilege('authenticated', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute')
      or has_function_privilege('service_role', 'zeus_selftest_mergevakt_cockpit_ja_316()', 'execute') then 'självtestet kan köras av en API-roll'
    when not (select x.prosecdef and x.proowner::regrole::text = 'postgres' from pg_proc x
               where x.oid = 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure) then 'självtestet är inte security definer som postgres'
    else 'ok' end
    into v21
    from pg_proc p0 where p0.oid = 'zeus_merge_vakt()'::regprocedure;
  fel[21] := coalesce(v21, 'zeus_merge_vakt saknas');

  for i in 1 .. 25 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_mergevakt_cockpit_ja_316() from public, anon, authenticated, service_role;
