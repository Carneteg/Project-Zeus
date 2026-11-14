-- Återställning av 315: zeus_merge_vakt blir 277:s version ordagrant (ingen väg för ägarens Cockpit-ja utan
-- kvalitetsbevis), med samma rättigheter, och hjälpfunktionen zeus_cockpit_agarja_315 och självtestet tas bort.
-- Inga rader ändras. Den installerade källan kontrolleras först (md5 av prosrc): är den 315:s ersätts den med 277:s;
-- är den redan 277:s görs ingen ersättning; annars stannar återställningen och ingenting ändras. Efteråt kontrolleras
-- att källan är 277:s.

do $ater315$
declare
  v text;
  v_gammal text := $gammal315$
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
$gammal315$;
begin
  select md5(prosrc) into v from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure;
  if v = 'fda35687a0849e1e4a1745b1a4347e50' then
    raise notice 'återställning 315: zeus_merge_vakt är redan 277:s version (md5 %). Ingen ersättning.', v;
    return;
  end if;
  if v is distinct from 'c6026a6fbf166da06564b6007efa8a5e' then
    raise exception 'återställning 315: zeus_merge_vakt har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  execute v_gammal;
end $ater315$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

drop function if exists zeus_selftest_mergevakt_cockpit_ja_315();
drop function if exists zeus_cockpit_agarja_315(integer, text, jsonb);

do $efter315$
begin
  if (select md5(prosrc) from pg_proc where oid = 'zeus_merge_vakt()'::regprocedure) <> 'fda35687a0849e1e4a1745b1a4347e50' then
    raise exception 'återställning 315: zeus_merge_vakt är inte 277:s version';
  end if;
end $efter315$;
