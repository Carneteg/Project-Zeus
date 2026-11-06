-- 246: mergevakten frågar inte om en BK-A-merge, den loggas (Tobias 2026-11-06: "yes, build 246").
--
-- Varför: sedan 2026-11-06 mergar Claude själv PR:er som inte står i C-listan, efter ACK från en oberoende granskare
-- och grön CI, med squash och exakt head (docs/zeus/AUTONOMI.md, "Merge som BK-A"). Mergevakten i 217 gav ändå en
-- fråga "Merge utanför verkställaren: PR #N" för varje sådan merge (till exempel #575 fe11593 och #576 f542e5f), och
-- en BK-A-fråga i kön räknas som ett fel (AUTONOMI.md, "Beslutskön"). Tabellen "Dagens grindar" i AUTONOMI.md har
-- raden "fas 2: larmet ändras så att en BK-A-merge inte larmar"; det är den här migrationen.
--
-- Vad:
-- 1. zeus_merge_rapport får auto_godkand (null = rapporterad utan bedömning, som före 246), auto_bevis (bedömningen
--    som scripts/merge_vakt.py skickade) och sjalvandring_id (raden i zeus_sjalvandring när mergen loggades).
-- 2. zeus_merge_rapportera(p_sha, p_pr, p_merged_by, p_auto jsonb): ny, bara service_role (workflowet
--    zeus-merge-vakt). Databasen prövar bedömningen igen och sätter auto_godkand true bara när allt håller: PR-nummer,
--    auto true, samma PR och sha, en giltig head, squash, CI gron, ACK för exakt den head, tom C-lista och inga skäl.
--    Allt annat ger auto_godkand false och samma fråga som förut. Samma sha igen ändrar inget (den första rapporten
--    gäller, även om en senare skulle säga auto). 217:s zeus_merge_rapportera(text, int, text) är oförändrad och ger
--    auto_godkand null; skriptet faller tillbaka på den när 246 inte finns i databasen.
-- 3. zeus_sjalvandring.vad får värdet 'merge' (de värden som redan finns behålls, oavsett vilken migration som lagt
--    till dem).
-- 4. zeus_merge_vakt() kopierad i sin helhet från 217 med en ändring (märkt 246): en rapport med auto_godkand true
--    för en PR som inte gick via verkställaren ger ingen fråga utan en rad i zeus_sjalvandring (vad 'merge', nyckel
--    'merge:pr:N', till = sha, bevis = bedömningen). Den ångras med en revert-PR, inte med zeus_sjalvandring_angra.
--    Utan auto_godkand true är allt som i 217: via verkställaren ingen fråga, väntan på verkställaren i högst 30
--    minuter, annars frågan, och en push utan PR ger alltid en fråga. pg_cron-jobbet zeus-merge-vakt är oförändrat.
-- 5. zeus_selftest_merge_auto_246(), rullas tillbaka.
--
-- Larmet försvagas bara för en merge som service_role rapporterat som BK-A med full bevisning; den som har
-- service-nyckeln kunde redan före 246 låta bli att rapportera. 246 står själv i C-listan (larmen i 217): PR:en
-- mergas av Tobias, och driftsättningen kräver ett eget ja.
--
-- Driftordning: kräver 217 (spärr överst) och 203/229/230:s zeus_sjalvandring. Ingen ordning mot 245. Koden
-- (scripts/merge_vakt.py och workflowet, som får läsrätt till checks och statuses) kan mergas före eller efter
-- migrationen: utan 246 i databasen rapporterar skriptet med tre argument som förut och frågan ställs som i dag.
-- Inga data raderas eller skrivs över; befintliga rapporter får null i de nya kolumnerna.

-- Spärr: 246 bygger på 217:s mergevakt och 203:s självändringslogg. Saknas de avbryts migrationen här.
do $$
begin
  if to_regclass('public.zeus_merge_rapport') is null
     or to_regprocedure('public.zeus_merge_rapportera(text,int,text)') is null
     or to_regprocedure('public.zeus_merge_vakt()') is null
     or to_regprocedure('public.zeus_larm_fraga(text,text,text,text,text)') is null
     or to_regprocedure('public.zeus_selftest_larm_217()') is null
     or to_regclass('public.zeus_sjalvandring') is null
     or not exists (select 1 from pg_constraint where conname = 'zeus_sjalvandring_vad_check'
                      and conrelid = 'public.zeus_sjalvandring'::regclass) then
    raise exception '246 kräver 217 (zeus_merge_rapport, zeus_merge_rapportera, zeus_merge_vakt, zeus_larm_fraga) och 203 (zeus_sjalvandring): kör 217 först';
  end if;
end $$;

-- ================================================================ 1. kolumnerna

alter table zeus_merge_rapport add column if not exists auto_godkand boolean;
alter table zeus_merge_rapport add column if not exists auto_bevis jsonb;
alter table zeus_merge_rapport add column if not exists sjalvandring_id bigint references zeus_sjalvandring(id) on delete set null;
-- Tabellens rättigheter från 217 gäller också de nya kolumnerna: bara select för authenticated (ägaren via RLS) och
-- service_role, ingen app-roll skriver.
revoke all on zeus_merge_rapport from public, anon, authenticated, service_role;
grant select on zeus_merge_rapport to authenticated, service_role;

-- ================================================================ 3. självändringen 'merge'

-- Värdena som finns behålls (229: budget, 230: fas, och det en senare migration lagt till); 'merge' läggs sist.
do $$
declare
  v_def text := (select pg_get_constraintdef(oid) from pg_constraint
                  where conname = 'zeus_sjalvandring_vad_check' and conrelid = 'public.zeus_sjalvandring'::regclass);
  v_varden text[];
begin
  select array_agg(m[1] order by n) into v_varden from regexp_matches(v_def, '''([a-z_]+)''', 'g') with ordinality t(m, n);
  if v_varden is null or not ('autonomi' = any (v_varden)) then
    raise exception '246: zeus_sjalvandring_vad_check har oväntad form: %', v_def;
  end if;
  if not ('merge' = any (v_varden)) then
    execute 'alter table zeus_sjalvandring drop constraint zeus_sjalvandring_vad_check';
    execute format('alter table zeus_sjalvandring add constraint zeus_sjalvandring_vad_check check (vad in (%s))',
                   (select string_agg(quote_literal(x), ', ' order by n) from unnest(v_varden || 'merge'::text) with ordinality u(x, n)));
  end if;
end $$;

-- ================================================================ 2. rapporten med bedömningen

-- Bara workflowet zeus-merge-vakt (service-nyckeln). Bedömningen prövas igen här; auto_godkand true bara när allt
-- håller. Samma sha igen ger samma rad och ändrar inget.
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
    and v_bevis ->> 'ack_sha' = v_bevis ->> 'head_sha'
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
revoke all on function zeus_merge_rapportera(text, int, text, jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_merge_rapportera(text, int, text, jsonb) to service_role;

-- ================================================================ 4. mergevakten (217, kopierad i sin helhet)

create or replace function zeus_merge_vakt()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_merge_rapport;
  v_via boolean;
  v_fraga uuid;
  v_sjalv bigint;  -- 246
  n_prov int := 0;
  n_fragor int := 0;
  n_auto int := 0;  -- 246
begin
  for r in select * from zeus_merge_rapport
            where kontrollerad_at is null and rapporterad_at < now() - interval '5 minutes'
            order by id for update skip locked loop
    v_fraga := null;
    v_sjalv := null;  -- 246
    v_via := r.pr_nummer is not null
             and exists (select 1 from zeus_agarbeslut a
                          where a.typ = 'merge_pr' and a.pr_nummer = r.pr_nummer and a.status = 'verkstalld');
    -- 246: en BK-A-merge (docs/zeus/AUTONOMI.md) som mergevakten rapporterade med full bevisning ger ingen fråga;
    -- den loggas i zeus_sjalvandring. Ångras med en revert-PR.
    if not v_via and r.pr_nummer is not null and r.auto_godkand is true then
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('merge', null, 'merge:pr:' || r.pr_nummer, null, r.sha,
              left('BK-A-merge (246): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
                   || coalesce(r.merged_by, 'okänd') || ' som squash av head '
                   || left(coalesce(r.auto_bevis ->> 'head_sha', ''), 7) || ', med grön CI och ACK från '
                   || coalesce(r.auto_bevis ->> 'ack_av', 'okänd') || ' på samma head och ingen fil i C-listan. '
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
      if r.pr_nummer is not null then
        v_fraga := zeus_larm_fraga('merge_vakt', 'Merge utanför verkställaren: PR #' || r.pr_nummer,
          'PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') av '
            || coalesce(r.merged_by, 'okänd') || ' utan ett verkställt ja i beslutskön.',
          'merge_vakt:' || r.pr_nummer, 'https://github.com/Carneteg/Project-Zeus/pull/' || r.pr_nummer);
      else
        v_fraga := zeus_larm_fraga('merge_vakt', 'Push till main utan PR: ' || left(r.sha, 7),
          'Main ändrades (' || left(r.sha, 7) || ') av en push som inte hör till någon PR, förbi beslutskön.',
          'merge_vakt:push', 'https://github.com/Carneteg/Project-Zeus/commit/' || r.sha);
      end if;
      n_fragor := n_fragor + 1;
    end if;
    update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = v_via, fraga_id = v_fraga
     where id = r.id;
    n_prov := n_prov + 1;
  end loop;
  return jsonb_build_object('provade', n_prov, 'fragor', n_fragor, 'bk_a', n_auto);  -- 246: bk_a
end $$;
revoke all on function zeus_merge_vakt() from public, anon, authenticated, service_role;

-- ================================================================ 5. självtest

-- Kör: select * from zeus_selftest_merge_auto_246();  Allt rullas tillbaka.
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
                                'squash', true, 'ci', 'gron', 'ci_antal', 4, 'c_lista', '[]'::jsonb, 'ack_sha', head,
                                'ack_av', 'granskare', 'ack_url', 'https://github.com/x', 'skal', '[]'::jsonb);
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
       or (s.bevis ->> 'merge_rapport')::bigint <> r1 or s.bevis ->> 'ack_av' <> 'granskare'
       or s.motivering not like 'BK-A-merge (246): PR #999246%'
       or (select count(*) from zeus_sjalvandring where nyckel = 'merge:pr:999246') <> 1 then
      msg := coalesce(msg || '; ', '') || 'fel logg: ' || row_to_json(m)::text || ' ' || coalesce(row_to_json(s)::text, 'ingen självändring');
    end if;
    test := 'BK-A-merge (auto, full bevisning): ingen fråga, en rad i zeus_sjalvandring, en gång';
    ok := msg is null; detalj := msg; return next;

    -- 2. Rapport utan bedömning (217:s tre argument): frågan som förut.
    msg := null;
    perform set_config('request.jwt.claims', agent_claims, true);
    r1 := zeus_merge_rapportera(sha_b, 999247, 'Carneteg');
    perform set_config('request.jwt.claims', '', true);
    update zeus_merge_rapport set rapporterad_at = now() - interval '6 minutes' where id = r1;
    n0 := (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt');
    perform zeus_merge_vakt();
    select * into m from zeus_merge_rapport where id = r1;
    if m.auto_godkand is not null or m.sjalvandring_id is not null or m.via_verkstallare is not false
       or (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 + 1
       or not exists (select 1 from zeus_agarbeslut where id = m.fraga_id and status = 'vantar' and typ = 'ovrigt'
                        and rubrik = 'Merge utanför verkställaren: PR #999247') then
      msg := 'fel för rapporten utan bedömning: ' || row_to_json(m)::text;
    end if;
    test := 'rapport utan bedömning (tre argument): frågan "Merge utanför verkställaren" som i 217';
    ok := msg is null; detalj := msg; return next;

    -- 3. Bedömning som inte håller (varje villkor för sig, och auto false): auto_godkand false och frågan.
    msg := null;
    i := 0;
    foreach k in array array['auto', 'pr', 'sha', 'head_sha', 'ack_sha', 'squash', 'ci', 'c_lista', 'skal', 'form'] loop
      i := i + 1;
      shas := shas || lpad(i::text, 40, '9');
      fel := bevis || jsonb_build_object('pr', 999300 + i, 'sha', shas[i]);
      fel := case k
        when 'auto' then fel || jsonb_build_object('auto', false)
        when 'pr' then fel || jsonb_build_object('pr', 1)
        when 'sha' then fel || jsonb_build_object('sha', sha_a)
        when 'head_sha' then fel - 'head_sha'
        when 'ack_sha' then fel || jsonb_build_object('ack_sha', repeat('f', 40))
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
    if (select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') <> n0 + 11 then
      msg := coalesce(msg || '; ', '') || 'antal nya frågor ' || ((select count(*) from zeus_agarbeslut where fragat_av = 'merge_vakt') - n0) || ', inte 11';
    end if;
    if exists (select 1 from zeus_merge_rapport where (sha = sha_c or sha = any (shas))
                 and (fraga_id is null or sjalvandring_id is not null)) then
      msg := coalesce(msg || '; ', '') || 'en rapport som inte höll fick ingen fråga eller loggades som BK-A';
    end if;
    if not exists (select 1 from zeus_agarbeslut a join zeus_merge_rapport x on x.fraga_id = a.id
                    where x.sha = sha_c and a.rubrik like 'Push till main utan PR%') then
      msg := coalesce(msg || '; ', '') || 'pushen utan PR fick fel fråga';
    end if;
    test := 'bedömning som inte håller (auto, pr, sha, head, ACK, squash, CI, C-lista, skäl, form) och push utan PR: frågan';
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
revoke all on function zeus_selftest_merge_auto_246() from public, anon, authenticated;
grant execute on function zeus_selftest_merge_auto_246() to service_role;
