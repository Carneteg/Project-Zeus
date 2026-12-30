-- 533: en granskad merge med gröna prov ger inget ärende, även när den ändrar en fil som bara Tobias får lägga in.
--
-- Tobias beslut 2026-12-29: "Nej, granskat räcker" på frågan om vakten ska fortsätta varna för filer som bara han får lägga in.
-- Vakten känner inte igen vem som gjorde en merge, eftersom Tobias och Claude delar GitHub-konto. Den prövar i stället beviset:
--   granskningen  scripts/merge_vakt.py läser det senaste fristående utlåtandet för exakt den mergade headen, skrivet före mergen.
--   proven        CI på headen är grön, och de fyra obligatoriska proven har kört och gått igenom.
-- Ärendet kommer som förut när något saknas: utlåtandet, ett prov, ett olöst allvarligt fynd, en ändring av mergevakten själv,
-- mergebeviset, eller när ägaren har svarat nej. Vem som får merga och driftsätta ändras inte.
--
-- En ny funktion utan API-roll. Fyra funktioner byts med md5-kontroll före och efter: vakten och de tre självtester som låser
-- dess källa (316, 320, 395). Inga tabeller, triggrar, policyer, inställningar eller cron-jobb. Kör i en transaktion.
-- Återställning: supabase/rollback/533_granskat_racker.sql. Prov: tests/db/granskat_racker_533.sql.

do $sparr533$
begin
  if to_regprocedure('public.zeus_merge_granskad_533(jsonb,integer,text)') is not null then
    raise exception '533: redan installerad';
  end if;
  if to_regprocedure('public.zeus_merge_identitet_277(jsonb,integer,text)') is null
     or to_regprocedure('public.zeus_selftest_agarkort_grans_395()') is null then
    raise exception '533 kräver 277 och 395';
  end if;
end $sparr533$;

-- Sant bara när bedömningen från GitHub styrker en fristående granskning av exakt den mergade versionen och gröna prov.
create function public.zeus_merge_granskad_533(p_bevis jsonb, p_pr integer, p_sha text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $fn$
  select coalesce(
    zeus_merge_identitet_277(p_bevis -> 'merge_identity', p_pr, p_sha)
    and p_bevis ->> 'pr' = p_pr::text and p_bevis ->> 'sha' = p_sha
    and p_bevis ->> 'head_sha' = p_bevis #>> '{merge_identity,head_sha}'
    and p_bevis ->> 'ci' = 'gron'
    and p_bevis -> 'egen_kod' = '[]'::jsonb
    and p_bevis #> '{kvalitet,blockerande_fynd}' = 'false'::jsonb
    and p_bevis #>> '{kvalitet,head_sha}' = p_bevis ->> 'head_sha'
    and p_bevis #>> '{granskning,utfall}' = 'godkand'
    and p_bevis #>> '{granskning,head_sha}' = p_bevis ->> 'head_sha'
    and p_bevis #> '{granskning,obligatoriska}' = 'true'::jsonb
    and p_bevis #>> '{granskning,url}' like 'https://github.com/Carneteg/Project-Zeus/pull/' || p_pr || '#%'
    and p_bevis #>> '{granskning,skriven_at}' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'
    and p_bevis #>> '{granskning,skriven_at}' < p_bevis #>> '{merge_identity,merged_at}'
    and not exists (select 1 from zeus_agarbeslut a where a.pr_nummer = p_pr and a.svar = 'nej'
                      -- Ett nej till en äldre version av samma PR hindrar inte den nya.
                      and (coalesce(a.bunt, '') not like 'cockpit272:%' or a.bunt = 'cockpit272:' || p_pr || ':' || (p_bevis ->> 'head_sha'))), false)
$fn$;
revoke all on function public.zeus_merge_granskad_533(jsonb, integer, text) from public, anon, authenticated, service_role;

create or replace function pg_temp.byt533(p_fn regprocedure, p_fore text, p_efter text, variadic p_par text[]) returns void
language plpgsql as $byt$
declare
  k text := pg_get_functiondef(p_fn);
begin
  if md5(k) <> p_fore then
    raise exception '533: oväntad version av %', p_fn;
  end if;
  for i in 1..cardinality(p_par) by 2 loop
    if (length(k) - length(replace(k, p_par[i], ''))) <> length(p_par[i]) then
      raise exception '533: textbyte % finns inte exakt en gång i %', (i + 1) / 2, p_fn;
    end if;
    k := replace(k, p_par[i], p_par[i + 1]);
  end loop;
  execute k;
  if md5(pg_get_functiondef(p_fn)) <> p_efter then
    raise exception '533: fick inte den förväntade versionen av % (%)', p_fn, md5(pg_get_functiondef(p_fn));
  end if;
end $byt$;

select pg_temp.byt533('public.zeus_merge_vakt()', '031081d1048249bc8281183a5f91d141', '9822e5239e5ad9349afbfd144a8b4047',
$a$    -- 395 (Tobias 2026-12-01, "Bygg hela lösningen nu"): en kritisk PR utan ägarkort$a$, $b$    -- 533 (Tobias 2026-12-29, "Nej, granskat räcker"): fristående GODKÄNN på exakt den mergade headen och gröna prov räcker,
    -- även för filer i C-listan. Ett motsagt leveranskvitto blir ett ärende som förut.
    if not v_via and not v_motsagd and r.pr_nummer is not null
       and zeus_merge_granskad_533(r.auto_bevis, r.pr_nummer, r.sha) then
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
      values ('merge', null, 'merge:pr:' || r.pr_nummer, r.auto_bevis->>'head_sha', r.sha,
              left('Granskad merge (533): PR #' || r.pr_nummer || ' mergades till main (' || left(r.sha, 7) || ') från head '
                   || left(r.auto_bevis->>'head_sha', 7) || ' med fristående GODKÄNN på exakt head ('
                   || (r.auto_bevis#>>'{granskning,url}') || ') och gröna prov. Ångras med en revert-PR.', 2000),
              r.auto_bevis || jsonb_build_object('merge_rapport', r.id))
      returning id into v_sjalv;
      update zeus_merge_rapport set kontrollerad_at = now(), via_verkstallare = false, fraga_id = null,
                                    sjalvandring_id = v_sjalv
       where id = r.id;
      n_prov := n_prov + 1;
      continue;
    end if;
    -- 395 (Tobias 2026-12-01, "Bygg hela lösningen nu"): en kritisk PR utan ägarkort$b$);
revoke all on function public.zeus_merge_vakt() from public, anon, authenticated, service_role;

select pg_temp.byt533('public.zeus_selftest_mergevakt_cockpit_ja_316()', '13193efab5f8a1e4aa9be08b2f7f4acd', '4414ecfdc53b29cc56a029a082811f7e',
$a$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee')$a$, $b$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee', 'e5daaab6261fddf5342b76ad6716a281')$b$);
revoke all on function public.zeus_selftest_mergevakt_cockpit_ja_316() from public, anon, authenticated, service_role;

select pg_temp.byt533('public.zeus_selftest_cockpit_fraga_320()', 'e4e6002ce3e3a61f06d779304e95769d', '1b20a51bc824f4d20579e91adc317f92',
$a$'e4371a03e8b22d8d3e8d3d49431efe32', '5fe440bf857547469989e00c818277a8')$a$, $b$'e4371a03e8b22d8d3e8d3d49431efe32', '5fe440bf857547469989e00c818277a8', '75e109144e0b5a674369f752d426c3d9')$b$,
$a$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee')$a$, $b$'f766d5de6f6984acbdcd848ae7e52f29', '52b5b324fbbbd4e3e9359ce6e107a8ee', 'e5daaab6261fddf5342b76ad6716a281')$b$);
revoke all on function public.zeus_selftest_cockpit_fraga_320() from public, anon, authenticated, service_role;

select pg_temp.byt533('public.zeus_selftest_agarkort_grans_395()', '7d0d952e09f0e9ace0b120ae367b0297', '372f63f8be1385238689176f960fcb78',
$a$<> '52b5b324fbbbd4e3e9359ce6e107a8ee'$a$, $b$<> 'e5daaab6261fddf5342b76ad6716a281'$b$,
$a$<> '5fe440bf857547469989e00c818277a8'$a$, $b$<> '75e109144e0b5a674369f752d426c3d9'$b$,
$a$<> '1f1db9d73a988f23bcfc52ad0162c2f8'$a$, $b$<> 'a2d0c057338c5f333e50a961fc311daf'$b$);
revoke all on function public.zeus_selftest_agarkort_grans_395() from public, anon, authenticated, service_role;

-- Självtest: en syntetisk merge per fall genom rapporten och vakten. Allt rullas tillbaka.
create function public.zeus_selftest_granskat_racker_533() returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  fall text[] := array['godta', 'ingen_granskning', 'annan_head', 'efter_merge', 'prov_saknas', 'ci_rod', 'fynd', 'egen_kod',
                       'egen_kod_okand', 'annan_pr', 'bevis_saknas', 'agarens_nej'];
  s text; i int; nr int; h text; sha text; b jsonb; rid bigint; m zeus_merge_rapport; n int; q uuid;
  fel_godta text := 'inte prövad'; fel_larm text := '';
  at timestamptz := date_trunc('second', now()) - interval '1 minute';
begin
  begin
    for i in 1 .. array_length(fall, 1) loop
      s := fall[i]; nr := 990533100 + i;
      h := md5('533-head-' || i) || left(md5('533-head2-' || i), 8);
      sha := md5('533-merge-' || i) || left(md5('533-merge2-' || i), 8);
      b := jsonb_build_object('version', 1, 'auto', false, 'pr', nr, 'sha', sha, 'head_sha', h, 'squash', true, 'ci', 'gron',
        'c_lista', jsonb_build_array('supabase/migrations/DRIFT_JA.json'), 'egen_kod', '[]'::jsonb,
        'skal', jsonb_build_array('filer i C-listan'),
        'kvalitet', jsonb_build_object('head_sha', h, 'riskklass', 'kritisk', 'blockerande_fynd', false),
        'granskning', jsonb_build_object('utfall', 'godkand', 'head_sha', h, 'obligatoriska', true,
          'url', 'https://github.com/Carneteg/Project-Zeus/pull/' || nr || '#issuecomment-533',
          'skriven_at', to_char((at - interval '9 minutes') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')),
        'merge_identity', jsonb_build_object('version', 1, 'repo', 'Carneteg/Project-Zeus', 'base', 'main', 'pr', nr,
          'head_sha', h, 'merge_sha', sha, 'merged_at', to_char(at at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"')));
      b := case s
        when 'ingen_granskning' then b || '{"granskning": null}'
        when 'annan_head' then jsonb_set(b, '{granskning,head_sha}', to_jsonb(repeat('e', 40)))
        when 'efter_merge' then jsonb_set(b, '{granskning,skriven_at}', b #> '{merge_identity,merged_at}')
        when 'prov_saknas' then jsonb_set(b, '{granskning,obligatoriska}', 'false')
        when 'ci_rod' then b || '{"ci": "rod"}'
        when 'fynd' then jsonb_set(b, '{kvalitet,blockerande_fynd}', 'true')
        when 'egen_kod' then b || '{"egen_kod": ["scripts/merge_vakt.py"]}'
        when 'egen_kod_okand' then b - 'egen_kod'
        when 'annan_pr' then jsonb_set(b, '{granskning,url}', '"https://github.com/Carneteg/Project-Zeus/pull/1#issuecomment-533"')
        when 'bevis_saknas' then b || '{"merge_identity": null}'
        else b end;
      if s = 'agarens_nej' then
        -- Samma väg som Cockpit: Zeus ställer frågan och ägarens session svarar.
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        q := zeus_agarbeslut_skapa_v2(jsonb_build_object('typ', 'ovrigt', 'kategori', 'mandat', 'fragat_av', 'cockpit_atgard',
          'pr_nummer', nr, 'bunt', 'cockpit272:' || nr || ':' || h, 'rubrik', 'Självtest 533: skyddad merge #' || nr,
          'forklaring', 'Exakt kodversion: ' || h || '. Syntetisk fråga i självtest 533, rullas tillbaka.',
          'rekommendation', 'Endast ett syntetiskt prov.', 'risk', 'Ingen extern effekt; provet rullas tillbaka.',
          'alternativ', jsonb_build_array('Godkänn manuell merge', 'Avstå'), 'vid_ja', 'Manuell merge av denna head.',
          'vid_nej', 'Ingen merge beställs.'));
        if q is null then raise exception '533: frågan hamnade inte i kön'; end if;
        perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email',
          (select substring(prosrc from '= ''([^'']+)''') from pg_proc where oid = 'public.is_admin()'::regprocedure))::text, true);
        perform zeus_agarbeslut_svara(q, 'nej', null);
      end if;
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      rid := zeus_merge_rapportera(sha, nr, 'prov533', b);
      perform set_config('request.jwt.claims', '', true);
      update zeus_merge_rapport set rapporterad_at = now() - interval '31 minutes' where id = rid;
      perform zeus_merge_vakt();
      select * into m from zeus_merge_rapport where id = rid;
      n := (select count(*) from zeus_arende x where x.kalla = 'merge_vakt' and x.signatur = 'merge:pr:' || nr);
      if s = 'godta' then
        fel_godta := case when m.kontrollerad_at is not null and m.arende_id is null and n = 0 and exists (
          select 1 from zeus_sjalvandring j where j.id = m.sjalvandring_id and j.till = sha and j.fran = h
             and position('533' in j.motivering) > 0) then 'ok' else 'ärenden ' || n end;
      elsif m.arende_id is null or m.sjalvandring_id is not null or n <> 1 then
        fel_larm := fel_larm || s || ' ';
      end if;
    end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      fel_larm := fel_larm || 'avbröts: ' || sqlerrm;
    end if;
  end;
  return query values
    ('533 granskad merge med gröna prov loggas utan ärende', fel_godta = 'ok', fel_godta),
    ('533 ärendet kommer när granskning, prov eller bevis saknas', fel_larm = '', coalesce(nullif(fel_larm, ''), 'ok')),
    ('533 ingen API-roll kan köra vakten, prövningen eller självtestet', not exists (
       select 1 from unnest(array['anon', 'authenticated', 'service_role']) r, unnest(array['public.zeus_merge_vakt()',
         'public.zeus_merge_granskad_533(jsonb,integer,text)', 'public.zeus_selftest_granskat_racker_533()']) f
        where has_function_privilege(r, f, 'execute')), 'ok');
end $fn$;
revoke all on function public.zeus_selftest_granskat_racker_533() from public, anon, authenticated, service_role;
