-- 376: driftlikt prov av leveranskvittot (tests/db/leveranskvitto_376.sh, i en kastbar kopia av kedjan med 376).
-- Elpriskollens form i drift 2026-11-29 (läst med SELECT): projektbygget har redan adressen
-- https://zeus-<slug>.vercel.app (skriven av den gamla vägen, 081) och status vantar, och det finns äldre besöksrader
-- från ett tidigare prov utan markör. En order godkänns, mergas och Vercel är klar. Provet visar att ett lyckat
-- webbläsarprov utan en ny besöksrad inte ger klar, att den gamla adressen inte skrivs om, och att kvittot blir klart
-- först när sidvisningen med kvittots nyckel kommer via zeus_besok_registrera. Skriver ut en rad per steg; ett fel
-- avbryter med raise. Direktkörning rullar tillbaka. Det gemensamma rapportprovet läser om den namngivna kastbara klonen före borttagning.
begin;
do $driftlik376$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  tjanst constant text := '{"role":"service_role"}';
  ws uuid; pid uuid; ide uuid; plan uuid; o1 uuid; v_slug text := 'driftlik376'; v_adress text; r jsonb; nyckel text;
  head constant text := repeat('1a', 20); last constant text := repeat('2b', 20); merge constant text := repeat('3c', 20);
  publ timestamptz := now() - interval '1 day';
begin
  v_adress := 'https://zeus-' || v_slug || '.vercel.app';
  select id into ws from zeus_workspaces where slug = 'zeus';
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (name, thesis, status, phase, next_action, slug)
  values ('Driftlik 376', 'Elpriskollens form.', 'aktiv', 'Validering', 'Prov för 376.', v_slug) returning id into pid;
  perform set_config('request.jwt.claims', '', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values (ws, 'Driftlik 376', '{"sammanfattning":"Elpriskollens form."}'::jsonb, 'tobias', 'godkand', pid) returning id into ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
  values (pid, ide, 0, 0, 0, '{publicera}', 'Driftlik 376.', 'import');
  -- Den gamla vägens adress (081:s zeus_projekt_publicerad, ett 200-svar räckte) och status vantar.
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (pid, v_slug, 'prj_driftlik376', v_adress, publ);
  -- Två äldre besök utan markör, före kvittot.
  perform set_config('zeus.besok_fn', '1', true);
  insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
  values (pid, 'sidvisning', '/', '{}'::jsonb, repeat('a', 64), publ), (pid, 'sidvisning', '/', '{}'::jsonb, repeat('b', 64), publ);
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
  values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Driftlik 376","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
          10, repeat('e', 64), 'forslag', 'Driftlik 376.') returning id into plan;
  insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
  values (plan, pid, 1, 'Del 1', 'Driftlik 376: en liten ändring.', array['x'], array['index.html'], 10, 'granskas', head, 3)
  returning id into o1;
  update zeus_byggorder set status = 'godkand' where id = o1;
  perform set_config('zeus.byggorder_fn', '', true);

  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projekt_publicerad_moln(o1, last, merge, 'klar', v_adress);
  nyckel := r ->> 'nyckel';
  if (r ->> 'url_registrerad')::boolean or r ->> 'status' <> 'ofullstandig' then
    raise exception 'driftlik 376: den befintliga adressen skrevs om eller kvittot blev klart direkt: %', r;
  end if;
  raise notice 'driftlik 376: registrerad: status % saknas %', r ->> 'status', r -> 'saknas';
  r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 48, array['31,5 öre', '28 öre']);
  r := zeus_projekt_leveranskvitto_prova(o1);
  if r ->> 'status' <> 'ofullstandig' or r -> 'saknas' <> '["besoksrad"]'::jsonb or r ->> 'korning' <> 'gick' then
    raise exception 'driftlik 376: utan ny besöksrad blev kvittot %', r;
  end if;
  raise notice 'driftlik 376: utan besöksrad: status % korning % saknas %', r ->> 'status', r ->> 'korning', r -> 'saknas';
  if (select (url, publicerad_at, status) is distinct from (v_adress, publ, 'vantar'::text) from zeus_projektbyggen where project_id = pid) then
    raise exception 'driftlik 376: projektbygget ändrades';
  end if;
  -- Sajtens zeus-besok.js under webbläsarprovet, via Edge Function besok (utan API-roll).
  perform set_config('request.jwt.claims', '', true);
  r := zeus_besok_registrera(v_slug, 'sidvisning', v_adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel, null,
                             jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), null, '198.51.100.7', 'Chrome');
  if not coalesce((r ->> 'sparad')::boolean, false) then
    if exists (select 1 from vault.secrets where name = 'zeus/besok/salt') then
      raise exception 'driftlik 376: besöket sparades inte: %', r;
    end if;
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
    values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('c', 64));
    perform set_config('zeus.besok_fn', '', true);
    raise notice 'driftlik 376: kedjan har inget salt i Vault; besöksraden lades som 091 lägger den';
  end if;
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projekt_leveranskvitto_prova(o1);
  if r ->> 'status' <> 'klar' or (select count(*) from jsonb_each(r -> 'varden') e where e.value <> 'null'::jsonb) <> 10 then
    raise exception 'driftlik 376: med besöksraden blev kvittot %', r;
  end if;
  raise notice 'driftlik 376: med besöksraden: status % och % av 10 värden', r ->> 'status',
    (select count(*) from jsonb_each(r -> 'varden') e where e.value <> 'null'::jsonb);
  if (select status from zeus_projektbyggen where project_id = pid) <> 'vantar' then
    raise exception 'driftlik 376: projektbyggets status ändrades';
  end if;
  perform set_config('request.jwt.claims', '', true);
end $driftlik376$;
\if :{?klassificerat_urval}
  \ir projekt_besok_underlag_fixture.sql
  -- Rapportfixturen har sparats i 376-provets egen klon för nästa läsprocess.
  \quit
\endif
rollback;
