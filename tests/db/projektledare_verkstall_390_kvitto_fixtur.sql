-- Historiska rader från två redan existerande kvittovägar. Huvudprovet
-- provar 376:s riktiga RPC:er. Här behövs skilda tidsstämplar för att testa
-- hur projektledaren läser gamla, sena och samtidiga releasebevis.
create function pg_temp.pl390_kravbindning(p_projekt uuid, p_commit text, p_klar_at timestamptz,
  p_prover jsonb default null, p_blockerande jsonb default '[]')
returns bigint language plpgsql as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  k zeus_projekt_produktkrav := zeus_projekt_krav_senaste(p_projekt);
  uppdrag uuid;
  granskning uuid;
  bindning bigint;
  prover jsonb := p_prover;
begin
  if prover is null then
    select jsonb_agg(jsonb_build_object('kriterium', krav, 'uppfyllt', true,
        'belagg', 'Utfallet för detta krav är godkänt i provfixturen.')) into prover
    from (select distinct value as krav from jsonb_array_elements_text(
      coalesce(k.bestallda, '[]'::jsonb) || coalesce(k.acceptans, '[]'::jsonb)
      || coalesce((select acceptanskriterier from zeus_projektmandat where project_id = p_projekt), '[]'::jsonb))) d;
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, status, projekt_id, projekt_typ, source, completed_at)
  values ('[TEXTLÄGE] Tidigare verifierat projektbygge.', ws, 'completed', p_projekt, 'bygg', 'projekt', p_klar_at)
  returning id into uppdrag;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.granskning_fn', '1', true);
  insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, sammanfattning,
    granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion, kravhash)
  values (uppdrag, 'projekt', p_commit, 'godkann', coalesce(prover, '[]'), p_blockerande, 'Granskningen för slutbevisets provdata.',
    'openai', 'prov', array['anthropic'], true, true, coalesce(k.version, 0), k.sha256) returning id into granskning;
  perform set_config('zeus.granskning_fn', '', true);
  perform set_config('zeus.tillagg_fn', '1', true);
  insert into zeus_projekt_kravbindning (task_id, kravversion, kravhash, commit_sha, granskning_id, frusen_at)
  values (uppdrag, coalesce(k.version, 0), k.sha256, p_commit, granskning, p_klar_at)
  returning id into bindning;
  perform set_config('zeus.tillagg_fn', '', true);
  perform set_config('zeus.kravbindning_fn', '1', true);
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen set status = 'klar', klar_at = p_klar_at, senaste_commit = p_commit,
    levererad_kravbindning = bindning, sammanfattning = 'Verifierad leverans i provdatabasen.'
    where project_id = p_projekt;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.kravbindning_fn', '', true);
  return bindning;
end $$;

create function pg_temp.pl390_orderkvitto(p_projekt uuid, p_plan uuid, p_del int, p_last text, p_merge text, p_klar_at timestamptz)
returns uuid language plpgsql as $$
declare
  order_id uuid := gen_random_uuid();
  nyckel text := 'lk-' || substr(replace(order_id::text, '-', ''), 1, 16);
  head text := substring(p_merge from 2) || '0';
  adress text := (select url from zeus_projektbyggen where project_id = p_projekt);
  prov_at timestamptz := p_klar_at - interval '30 seconds';
  besok bigint;
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (id, project_id, plan_id, del_nr, titel, mal, klart_nar, sokvagar,
    budget_sek, status, pr_nummer, head_sha)
  values (order_id, p_projekt, p_plan, p_del, 'Godkänd testdel', 'Beställd kontrollpunkt visas.',
    array['Kontrollpunkten finns.'], array['index.html'], 10, 'granskas', 390 + p_del, head);
  update zeus_byggorder set status = 'godkand' where id = order_id;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
  values (p_projekt, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel),
    repeat('a', 64), prov_at) returning id into besok;
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.leveranskvitto_fn', '1', true);
  insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha,
    mergad_sha, vercel_status, adress, webblasarprov, webblasarprov_at, prov_start_at, projekt_url,
    besok_id, korning, status, created_at, klar_at)
  values (order_id, p_projekt, nyckel, p_last, 390 + p_del, head, head, p_merge, 'klar', adress,
    '{"gick":true,"priser":1,"exempel":["31,5 öre"]}', p_klar_at, prov_at, adress, besok, 'gick', 'klar', prov_at, p_klar_at);
  perform set_config('zeus.leveranskvitto_fn', '', true);
  return order_id;
end $$;

create function pg_temp.pl390_planrepo(p_plan uuid) returns void language plpgsql as $$
declare
  p_projekt uuid := (select project_id from zeus_byggplaner where id = p_plan);
  repo text := zeus_projekt_kallrepo(p_projekt);
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  uppdrag uuid;
  lasning uuid;
begin
  if repo is null then raise exception '390: fixturen saknar verifierat eget repo'; end if;
  insert into agent_tasks (goal, workspace_id, status)
  values ('[TEXTLÄGE] Tidigare repos läsbevis.', ws, 'completed') returning id into uppdrag;
  insert into zeus_repo_lasningar (task_id, project_id, repo, status, sha, gren, sokvagar)
  values (uppdrag, p_projekt, repo, 'ok', repeat('99', 20), 'main', array['index.html','prisperiod.json'])
  returning id into lasning;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggplaner set repo_lasning_id = lasning where id = p_plan;
  perform set_config('zeus.byggorder_fn', '', true);
end $$;
