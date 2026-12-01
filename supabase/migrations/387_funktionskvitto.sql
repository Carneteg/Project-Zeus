-- 387 (B18). Byggorderns godkända klart_nar kan beställa kontroller av det
-- synliga innehållet på den publicerade sidan genom raderna:
--   WEBBPROV: <id> | text | <literal>
--   WEBBPROV: <id> | tal | <enhet>
-- Äldre ordrar utan prefixet behåller prisprovet. Ofullständig, ogiltig eller
-- tvetydig beställning ger inget kvitto. Ett klart kvitto ändras aldrig.
-- 376:s och 380:s bedömning godtas. Installera 380 först om båda ska införas
-- utan anpassning. 380:s egen källkontroll känner ännu inte till 387.
-- Återställning: supabase/rollback/387_funktionskvitto.sql.

do $kalla387$
declare
  fn regprocedure := to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)');
  kallhash text;
begin
  kallhash := md5(pg_get_functiondef(fn));
  if kallhash is null or kallhash not in ('350b477923b97dd789dc1d9e5b7b7f9b', '33978c5d522c741bf1e1047f8a2b0a79')
     or (select concat_ws('|', p.proacl::text, pg_get_userbyid(p.proowner), p.prosecdef::text, array_to_string(p.proconfig, ','))
           from pg_proc p where p.oid = fn) is distinct from '{postgres=X/postgres}|postgres|true|search_path=public, pg_temp' then
    raise exception 'zeus_spärr: 387 kräver 376:s eller 380:s leveransbedömning med oförändrade rättigheter (md5 %)',
      coalesce(kallhash, 'saknas');
  end if;
  if to_regprocedure('public.zeus_webbprov_krav_387(text[])') is not null
     or to_regprocedure('public.zeus_funktionsprov_kvitto_giltigt_387(jsonb,jsonb,text,timestamptz)') is not null
     or to_regprocedure('public.zeus_projekt_webblasarprov_funktion_moln(uuid,text,text,timestamptz,boolean,jsonb)') is not null
     or to_regprocedure('public.zeus_projekt_webblasarprov_funktion_moln(uuid,text,text,timestamptz,boolean,jsonb,jsonb)') is not null
     or to_regprocedure('public.zeus_selftest_funktionskvitto_387()') is not null then
    raise exception 'zeus_spärr: 387 finns redan helt eller delvis';
  end if;
end $kalla387$;

-- SQL NULL betyder prisprov som förut. Tomt objekt betyder ett beställt
-- funktionsprov med ogiltigt kontrakt. Annars är nycklarna de beställda id:na.
create function public.zeus_webbprov_krav_387(p_klart_nar text[])
returns jsonb language plpgsql immutable set search_path = public, pg_temp as $krav387$
declare
  rad text;
  delar text[];
  krav jsonb;
  antal integer := 0;
begin
  foreach rad in array coalesce(p_klart_nar, '{}'::text[]) loop
    rad := btrim(rad, E' \t\r\n\f' || chr(11));
    if left(rad, 9) is distinct from 'WEBBPROV:' then
      continue;
    end if;
    antal := antal + 1;
    delar := regexp_match(rad collate "C", '^WEBBPROV: ([a-z][a-z0-9_-]{0,62}) [|] (text|tal) [|] ([^|[:cntrl:]]{1,120})$');
    if antal > 5 or delar is null or krav ? delar[1] or btrim(delar[3], U&' \00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000') = ''
       or delar[3] collate "C" ~ U&'[\0080-\009F]'
       or (delar[2] = 'tal' and delar[3] collate "C" !~ '^[A-Za-z%°]{1,8}$') then
      return '{}'::jsonb;
    end if;
    krav := coalesce(krav, '{}'::jsonb) || jsonb_build_object(delar[1], jsonb_build_object('typ', delar[2], 'varde', delar[3]));
  end loop;
  return krav;
end $krav387$;

-- Bara serverns lagrade bedömning av exakt krav, merge och provomgång räknas.
create function public.zeus_funktionsprov_kvitto_giltigt_387(
  p_krav jsonb, p_prov jsonb, p_mergad_sha text, p_prov_start_at timestamptz
)
returns boolean language sql immutable set search_path = public, pg_temp as $giltigt387$
  select coalesce(p_krav <> '{}'::jsonb
    and p_prov -> 'gick' = 'true'::jsonb
    and p_prov #> '{funktion,version}' = '2'::jsonb
    and p_prov #>> '{funktion,krav_sha256}' = encode(sha256(convert_to(p_krav::text, 'UTF8')), 'hex')
    and p_prov #>> '{funktion,mergad_sha}' = p_mergad_sha
    and p_prov #>> '{funktion,release,sha}' = p_mergad_sha
    and p_prov #>> '{funktion,release,alias_revision_source}' = 'updatedAt'
    and p_prov #>> '{funktion,release,deployment_id}' collate "C" ~ '^dpl_[A-Za-z0-9]{1,120}$'
    and p_prov #> '{funktion,prov_start_epoch}' = to_jsonb(extract(epoch from p_prov_start_at))
    and p_prov #> '{funktion,utslag}' = (select jsonb_object_agg(id, true) from jsonb_object_keys(p_krav) as k(id)), false)
$giltigt387$;

-- Den betrodda byggarens observation knyts till projektets registrerade mål.
-- Innehållsprovets release lagras separat från 376:s sidvisnings-ID.
-- Det som syntes prövas mot orderns krav och sparas som booleska utslag.
create function public.zeus_projekt_webblasarprov_funktion_moln(
  p_order uuid, p_adress text, p_mergad_sha text, p_prov_start_at timestamptz,
  p_gick boolean, p_utslag jsonb, p_release jsonb default null
)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $prov387$
declare
  kvitto zeus_projekt_leveranskvitton;
  mal zeus_moln_deployment_mal;
  krav jsonb;
  observation record;
  utslag jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara molnet lämnar funktionsprovet (387)';
  end if;
  if p_gick is null or jsonb_typeof(p_utslag) is distinct from 'object' or octet_length(p_utslag::text) > 4096 then
    raise exception 'zeus_spärr: ogiltigt funktionsprov (387)';
  end if;
  select * into kvitto from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if not found or kvitto.vercel_status is distinct from 'klar'
     or p_adress is distinct from kvitto.adress
     or p_mergad_sha is distinct from kvitto.mergad_sha
     or p_prov_start_at is null or p_prov_start_at is distinct from kvitto.prov_start_at then
    raise exception 'zeus_spärr: funktionsprovet gäller inte kvittots adress, merge och aktuella Vercel-prov (387)';
  end if;
  select public.zeus_webbprov_krav_387(o.klart_nar) into krav
  from zeus_byggorder o join zeus_projektbyggen b on b.project_id = o.project_id
  where o.id = p_order and o.project_id = kvitto.project_id and rtrim(b.url, '/') = kvitto.adress;
  if not found or krav is null or krav = '{}'::jsonb
     or not public.zeus_projekt_mandat_tillater(kvitto.project_id, 'publicera') then
    raise exception 'zeus_spärr: ordern har ingen giltig beställning av funktionsprov för projektets adress (387)';
  end if;
  if p_gick then
    select * into mal from zeus_moln_deployment_mal
    where scope_key = kvitto.project_id::text and projekt_id = kvitto.project_id for share;
    if not found or mal.root_directory is not null or jsonb_typeof(p_release) is distinct from 'object'
       or octet_length(p_release::text) > 1024 then
      raise exception 'zeus_spärr: funktionsprovet saknar verifierad Vercel-driftsättning (387)';
    end if;
    if (select array_agg(k order by k collate "C") from jsonb_object_keys(p_release) k)
         is distinct from array['alias','alias_id','alias_revision_source','alias_updated_at','deployment_id','deployment_url',
                                'project_id','repo_id','rolling_release_revision','sha','team_id']::text[]
       or 'https://' || (p_release ->> 'alias') is distinct from kvitto.adress
       or (p_release ->> 'team_id', p_release ->> 'project_id', p_release ->> 'repo_id', p_release ->> 'sha')
          is distinct from (mal.team_id, mal.project_id, mal.repo_id, kvitto.mergad_sha)
       or not exists (select 1 from zeus_projektbyggen where project_id = kvitto.project_id and vercel_projekt = mal.project_id)
       or coalesce(p_release ->> 'deployment_id', '') collate "C" !~ '^dpl_[A-Za-z0-9]{1,120}$'
       or coalesce(p_release ->> 'deployment_url', '') collate "C" !~ '^https://[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?[.]vercel[.]app$'
       or p_release ->> 'deployment_url' = kvitto.adress
       or coalesce(p_release ->> 'alias_id', '') collate "C" !~ '^[A-Za-z0-9_-]{1,128}$'
       or p_release ->> 'alias_revision_source' is distinct from 'updatedAt'
       or jsonb_typeof(p_release -> 'alias_updated_at') is distinct from 'number'
       or coalesce(p_release ->> 'alias_updated_at', '') collate "C" !~ '^[1-9][0-9]{0,15}$'
       or (p_release ->> 'rolling_release_revision' is not null and
           p_release ->> 'rolling_release_revision' collate "C" !~ '^(ABORTED|COMPLETE):[1-9][0-9]{0,15}:[1-9][0-9]{0,15}$') then
      raise exception 'zeus_spärr: funktionsprovet gäller inte projektets registrerade Vercel-driftsättning (387)';
    end if;
  elsif p_release is not null then
    raise exception 'zeus_spärr: ett misslyckat funktionsprov får inget releasebevis (387)';
  end if;
  for observation in select key, value from jsonb_each(p_utslag) loop
    if not krav ? observation.key or jsonb_typeof(observation.value) is distinct from 'string'
       or length(observation.value #>> '{}') not between 1 and 160
       or (observation.value #>> '{}') collate "C" ~ U&'[[:cntrl:]\0080-\009F]' then
      raise exception 'zeus_spärr: funktionsprovet har okänt id eller ogiltig observation (387)';
    end if;
  end loop;
  if kvitto.status = 'klar' then
    return public.zeus_projekt_leveranskvitto_bedom(p_order);
  end if;

  select jsonb_object_agg(k.id, coalesce(p_gick and case k.regel ->> 'typ'
    when 'text' then p_utslag ->> k.id = k.regel ->> 'varde'
    when 'tal' then right(p_utslag ->> k.id, length(k.regel ->> 'varde') + 1) = ' ' || (k.regel ->> 'varde')
      and left(p_utslag ->> k.id, -length(k.regel ->> 'varde') - 1) collate "C" ~ '^[+-]?[0-9]{1,9}([,.][0-9]{1,4})?$'
    else false end, false))
  into utslag from jsonb_each(krav) as k(id, regel);

  perform set_config('zeus.leveranskvitto_fn', '1', true);
  update zeus_projekt_leveranskvitton
     set webblasarprov = jsonb_build_object('gick', p_gick, 'funktion',
           jsonb_build_object('version', 2, 'krav_sha256', encode(sha256(convert_to(krav::text, 'UTF8')), 'hex'),
             'mergad_sha', kvitto.mergad_sha, 'prov_start_epoch', extract(epoch from kvitto.prov_start_at),
             'utslag', utslag, 'release', p_release)),
         webblasarprov_at = clock_timestamp()
   where order_id = p_order;
  perform set_config('zeus.leveranskvitto_fn', '', true);
  return public.zeus_projekt_leveranskvitto_bedom(p_order);
end $prov387$;

revoke all on function public.zeus_webbprov_krav_387(text[]) from public, anon, authenticated, service_role;
revoke all on function public.zeus_funktionsprov_kvitto_giltigt_387(jsonb, jsonb, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projekt_webblasarprov_funktion_moln(uuid, text, text, timestamptz, boolean, jsonb, jsonb) from public, anon, authenticated, service_role;
grant execute on function public.zeus_projekt_webblasarprov_funktion_moln(uuid, text, text, timestamptz, boolean, jsonb, jsonb) to service_role;

-- Ändra bara webbläsarkravet och kvittots yttre svar. Resten av den kända
-- funktionskällan, inklusive 380:s besöksfönster när det finns, bevaras.
do $bedom387$
declare
  kalla text := pg_get_functiondef('public.zeus_projekt_leveranskvitto_bedom(uuid)'::regprocedure);
  gamla text[] := array[
$old$  v_korning text;
begin$old$,
$old$    select * into o from zeus_byggorder where id = p_order;
$old$,
$old$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
$old$,
$old$                            'klar_at', k.klar_at);
$old$
  ];
  nya text[] := array[
$new$  v_korning text;
  v_funktionskrav jsonb;
begin$new$,
$new$    select * into o from zeus_byggorder where id = p_order;
    v_funktionskrav := public.zeus_webbprov_krav_387(o.klart_nar);
$new$,
$new$    if v_funktionskrav is not null then
      if not public.zeus_funktionsprov_kvitto_giltigt_387(v_funktionskrav, k.webblasarprov, k.mergad_sha, k.prov_start_at) then
        v_saknas := array_append(v_saknas, 'funktionsprov');
      end if;
    elsif k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
$new$,
$new$                            'klar_at', k.klar_at)
    || case when k.status = 'klar' or v_funktionskrav is null then '{}'::jsonb else jsonb_build_object(
        'prov_start_at', k.prov_start_at,
        'funktionskrav', (select coalesce(jsonb_agg(id order by id collate "C"), '[]'::jsonb)
                            from jsonb_object_keys(v_funktionskrav) as krav(id))) end;
$new$
  ];
  i integer;
begin
  for i in 1..cardinality(gamla) loop
    if cardinality(string_to_array(kalla, gamla[i])) <> 2 then
      raise exception 'zeus_spärr: 387 kunde inte entydigt lokalisera kvittots ändringspunkt %', i;
    end if;
    kalla := replace(kalla, gamla[i], nya[i]);
  end loop;
  execute kalla;
end $bedom387$;

create function public.zeus_selftest_funktionskvitto_387()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $sjalvtest387$
declare
  namn constant text[] := array[
    'kontrakt: äldre, giltigt, dubbelt, ogiltigt och fler än fem',
    'rättigheter: endast service_role får använda den nya porten',
    'Vercel-status och omgång: gammalt prov, fel URL eller merge nekas',
    'prisprovet kan inte ersätta ett beställt funktionsprov',
    'ogiltigt kontrakt blir aldrig klart',
    'saknade, felaktiga och okända observationer',
    'giltiga observationer väntar på provets sidvisning',
    'kvittot blir klart utan pris och innehåller enbart utslag',
    'klart kvitto lämnas oförändrat, annan specifikation räknas inte',
    '376:s självtest är fortfarande 10/10'];
  svar boolean[] := array_fill(false, array[10]);
  avbrott text;
  okand_nekad boolean := false;
  ogiltigt_nekat boolean := false;
  felbundna integer := 0;
  felrelease integer := 0;
  krav constant text[] := array['WEBBPROV: rubrik | text | Vattenstånd', 'WEBBPROV: matt | tal | cm'];
  felkrav constant text[] := array['WEBBPROV: matt | tal | cm', 'WEBBPROV: matt | tal | m'];
  sig constant text := 'public.zeus_projekt_webblasarprov_funktion_moln(uuid,text,text,timestamptz,boolean,jsonb,jsonb)';
  merge_sha constant text := repeat('ab', 20);
  data_ok constant jsonb := '{"matt":"+12,50 cm","rubrik":"Vattenstånd"}';
  ws uuid;
  projekt uuid;
  ide uuid;
  plan uuid;
  order_ok uuid;
  order_fel uuid;
  slug text := 'selftest-lk387-' || substr(gen_random_uuid()::text, 1, 8);
  adress text;
  release jsonb;
  r jsonb;
  sparat jsonb;
  klar_kvitto jsonb;
  nyckel text;
  start_at timestamptz;
  fel_start_at timestamptz;
  i integer;
begin
  svar[1] := public.zeus_webbprov_krav_387(array['Kontrollera vanlig text']) is null
    and public.zeus_webbprov_krav_387(krav) =
      '{"matt":{"typ":"tal","varde":"cm"},"rubrik":{"typ":"text","varde":"Vattenstånd"}}'::jsonb
    and public.zeus_webbprov_krav_387(felkrav) = '{}'::jsonb
    and public.zeus_webbprov_krav_387(array['WEBBPROV: matt | tal | cm2']) = '{}'::jsonb
    and public.zeus_webbprov_krav_387(array['WEBBPROV: matt | text |    ']) = '{}'::jsonb
    and public.zeus_webbprov_krav_387(array['WEBBPROV: matt | text | a' || chr(9) || 'b']) = '{}'::jsonb
    and public.zeus_webbprov_krav_387(array[E' \tWEBBPROV:']) = '{}'::jsonb
    and public.zeus_webbprov_krav_387(array[E' \tWEBBPROV: matt | tal | cm\r\n']) =
      '{"matt":{"typ":"tal","varde":"cm"}}'::jsonb
    and public.zeus_webbprov_krav_387(array(select 'WEBBPROV: a' || n || ' | tal | cm' from generate_series(1,6) n)) = '{}'::jsonb;
  svar[2] := has_function_privilege('service_role', sig, 'execute')
    and not has_function_privilege('anon', sig, 'execute')
    and not has_function_privilege('authenticated', sig, 'execute')
    and not has_function_privilege('service_role', 'public.zeus_webbprov_krav_387(text[])', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_funktionsprov_kvitto_giltigt_387(jsonb,jsonb,text,timestamptz)', 'execute')
    and not has_function_privilege('service_role', 'public.zeus_selftest_funktionskvitto_387()', 'execute');

  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    select id into strict ws from zeus_workspaces where zeus_workspaces.slug = 'zeus';
    adress := 'https://zeus-' || slug || '.vercel.app';
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 387', 'Kastbar fixtur för funktionskvitto.', 'aktiv', 'Validering', 'Prov 387.', slug)
    returning id into projekt;
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 387', '{"sammanfattning":"Kastbar fixtur för 387."}', 'tobias', 'godkand', projekt)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek,
                                    mandat, kommentar, kalla)
    values (projekt, ide, 0, 0, 0, array['publicera'], 'Kastbart provmandat.', 'import');
    -- En äldre registrerad adress kan ha avslutande snedstreck (376).
    insert into zeus_projektbyggen (project_id, slug, url, vercel_projekt) values (projekt, slug, adress || '/', 'prj_selftest387');
    perform set_config('zeus.deployment_fn', '1', true);
    insert into zeus_moln_deployment_mal(scope_key, projekt_id, team_id, project_id, repo_id, root_directory)
    values(projekt::text, projekt, 'team_selftest387', 'prj_selftest387', '387', null);
    perform set_config('zeus.deployment_fn', '', true);
    release := jsonb_build_object('alias', substr(adress, 9), 'alias_id', 'alias_selftest387',
      'alias_revision_source', 'updatedAt', 'alias_updated_at', 1,
      'deployment_id', 'dpl_selftest387', 'deployment_url', 'https://fast-selftest387.vercel.app',
      'project_id', 'prj_selftest387', 'repo_id', '387', 'rolling_release_revision', null,
      'sha', merge_sha, 'team_id', 'team_selftest387');
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (projekt, 1,
      '[{"nr":1,"titel":"Del 1","mal":"Fixtur","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10},
        {"nr":2,"titel":"Del 2","mal":"Fixtur","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]',
      20, repeat('d', 64), 'forslag', 'Kastbar provplan.') returning id into plan;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
    values (plan, projekt, 1, 'Del 1', 'Kastbar fixtur.', krav, array['index.html'], 10, 'granskas', repeat('a1', 20), 1)
    returning id into order_ok;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer)
    values (plan, projekt, 2, 'Del 2', 'Kastbar fixtur.', felkrav, array['index.html'], 10, 'granskas', repeat('a2', 20), 2)
    returning id into order_fel;
    update zeus_byggorder set status = 'godkand' where id in (order_ok, order_fel);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);

    perform zeus_projekt_publicerad_moln(order_ok, repeat('bc', 20), merge_sha, 'vantar', adress);
    begin
      perform zeus_projekt_webblasarprov_funktion_moln(order_ok, adress, merge_sha, now(), true, data_ok);
    exception when raise_exception then
      if sqlerrm not like '%aktuella Vercel-prov%' then raise; end if;
      felbundna := felbundna + 1;
    end;
    r := zeus_projekt_publicerad_moln(order_ok, repeat('bc', 20), merge_sha, 'klar', adress);
    start_at := (r ->> 'prov_start_at')::timestamptz;
    nyckel := r ->> 'nyckel';
    for i in 1..4 loop
      begin
        perform zeus_projekt_webblasarprov_funktion_moln(
          order_ok, case i when 1 then 'https://fel.invalid' when 4 then adress || '/' else adress end,
          case when i = 2 then repeat('de', 20) else merge_sha end,
          case when i = 3 then start_at - interval '1 second' else start_at end, true, data_ok);
      exception when raise_exception then
        if sqlerrm not like '%aktuella Vercel-prov%' then raise; end if;
        felbundna := felbundna + 1;
      end;
    end loop;
    for i in 1..5 loop
      begin
        perform zeus_projekt_webblasarprov_funktion_moln(order_ok, adress, merge_sha, start_at, true, data_ok,
          case i when 1 then null when 2 then release || jsonb_build_object('sha', repeat('de', 20))
            when 3 then release || jsonb_build_object('repo_id', '388')
            when 4 then release || jsonb_build_object('deployment_url', adress)
            else release || jsonb_build_object('team_id', 'team_other') end);
      exception when raise_exception then
        if sqlerrm not like '%Vercel-driftsättning%' then raise; end if;
        felrelease := felrelease + 1;
      end;
    end loop;
    svar[3] := felbundna = 5 and felrelease = 5 and start_at is not null and r -> 'funktionskrav' = '["matt","rubrik"]'::jsonb;
    r := zeus_projekt_webblasarprov_moln(order_ok, adress, true, 1, array['12 kr']);
    svar[4] := r ->> 'status' = 'ofullstandig' and r -> 'saknas' ? 'funktionsprov';

    r := zeus_projekt_publicerad_moln(order_fel, repeat('bc', 20), merge_sha, 'klar', adress);
    fel_start_at := (r ->> 'prov_start_at')::timestamptz;
    begin
      perform zeus_projekt_webblasarprov_funktion_moln(order_fel, adress, merge_sha, fel_start_at, true, '{}'::jsonb);
    exception when raise_exception then
      if sqlerrm not like '%ingen giltig beställning%' then raise; end if;
      ogiltigt_nekat := true;
    end;
    svar[5] := ogiltigt_nekat and r -> 'funktionskrav' = '[]'::jsonb
      and r ->> 'status' = 'ofullstandig' and r -> 'saknas' ? 'funktionsprov';

    begin
      perform zeus_projekt_webblasarprov_funktion_moln(order_ok, adress, merge_sha, start_at, true, '{"fremmande":"1 cm"}'::jsonb, release);
    exception when raise_exception then
      if sqlerrm not like '%okänt id%' then raise; end if;
      okand_nekad := true;
    end;
    r := zeus_projekt_webblasarprov_funktion_moln(order_ok, adress, merge_sha, start_at, true, '{"matt":"1234567890 cm"}', release);
    svar[6] := okand_nekad and r -> 'saknas' ? 'funktionsprov'
      and r #> '{varden,webblasarprov,funktion,utslag}' = '{"matt":false,"rubrik":false}'::jsonb;
    r := zeus_projekt_webblasarprov_funktion_moln(order_ok, adress, merge_sha, start_at, true, data_ok, release);
    svar[7] := r ->> 'status' = 'ofullstandig' and r -> 'saknas' = '["besoksrad"]'::jsonb;

    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare, created_at)
    values (projekt, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('c', 64), clock_timestamp());
    perform set_config('zeus.besok_fn', '', true);
    klar_kvitto := zeus_projekt_leveranskvitto_prova(order_ok);
    sparat := klar_kvitto #> '{varden,webblasarprov}';
    svar[8] := klar_kvitto ->> 'status' = 'klar' and klar_kvitto -> 'saknas' = '[]'::jsonb
      and sparat #> '{funktion,utslag}' = '{"matt":true,"rubrik":true}'::jsonb
      and sparat #> '{funktion,release}' = release
      and not sparat ? 'priser' and strpos(sparat::text, 'Vattenstånd') = 0 and strpos(sparat::text, '+12,50 cm') = 0
      and (select count(*) from jsonb_each(klar_kvitto -> 'varden')) = 10;
    r := zeus_projekt_webblasarprov_funktion_moln(order_ok, adress, merge_sha, start_at, false, '{}'::jsonb);
    svar[9] := r = klar_kvitto and not public.zeus_funktionsprov_kvitto_giltigt_387(
      public.zeus_webbprov_krav_387(array['WEBBPROV: rubrik | text | Annan titel', 'WEBBPROV: matt | tal | cm']),
      sparat, merge_sha, start_at);
    raise exception using errcode = 'PZ387', message = 'rulla tillbaka 387:s fixtur';
  exception
    when sqlstate 'PZ387' then null;
    when others then avbrott := sqlerrm;
  end;

  svar[10] := (select count(*) filter (where s.ok) = 10 and count(*) = 10
    from zeus_selftest_leveranskvitto_376() s);
  return query select n.rubrik, coalesce(svar[n.nr], false),
    case when svar[n.nr] is true then 'OK' else coalesce(avbrott, 'villkoret uppfylldes inte') end
  from unnest(namn) with ordinality n(rubrik, nr);
end $sjalvtest387$;

revoke all on function public.zeus_selftest_funktionskvitto_387() from public, anon, authenticated, service_role;
