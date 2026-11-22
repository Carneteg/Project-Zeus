-- 349: molnets dispatch skickar körningens tidsgräns till projektbygget (timeout_min). Uppföljning av fyndet M i #1002
-- (343 L1: GitHub-jobbets tidsgräns ska följa Zeus tidsgräns för körningen).
--
-- ******************************************************************************************************************
-- DRIFTSPÄRR: 349 får INTE driftsättas förrän PR #1002 är mergad, alltså förrän .github/workflows/zeus-project-build.yml
-- på main har indata timeout_min (workflow_dispatch.inputs.timeout_min). GitHub nekar en workflow_dispatch med en indata
-- som workflowet inte känner till (HTTP 422). Med 349 i drift före #1002 startar alltså inget projektbygge alls:
-- begäran blir kvar som begärd och svepet avbryter den efter 15 minuter (start_uteblev).
-- Spärren i repot: tests/test_migration_349.py hoppar över workflowprovet med ett tydligt meddelande så länge
-- indatan saknas på main, men fäller CI om 349 står i DRIFT_JA.json eller under i_drift i STATUS.json utan indatan.
-- Driftflödet (scripts/zeus_drift_godkand.py) kör inget nummer som saknas i DRIFT_JA.json, och 349 är C-listad
-- (ersätter en befintlig funktion), så posten kräver Tobias eget ja. Villkoret står också i STATUS.json.
-- ******************************************************************************************************************
--
-- Läget före 349: zeus_moln_dispatch (172, ersatt av 188; ingen senare migration ersätter den) skickar bara
-- korning_id. GitHub-jobbet i zeus-project-build.yml har en fast tidsgräns (240 min på main före #1002), medan Zeus
-- bokför och svepet avbryter en körning vid zeus_moln_korning_timeout_min (207: max(30, tid_tak(godkand_min) + 15),
-- högst 215 eftersom tid_tak är högst 200). En hängd körning kunde då gå längre i GitHub än Zeus räknar med.
--
-- 349 ändrar:
--   1. Ny hjälpfunktion zeus_moln_dispatch_inputs(körning, workflow): dispatchens inputs som jsonb.
--      zeus-project-build.yml: {"korning_id": "<uuid>", "timeout_min": "<zeus_moln_korning_timeout_min(körning)>"},
--      som text (workflow_dispatch-inputs är strängar; #1002 tar heltal 1..215, med default 215).
--      Varje annat workflow (zeus-cloud-run.yml): {"korning_id": "<uuid>"} som förut; zeus-cloud-run.yml har ingen
--      indata timeout_min, och GitHub skulle neka en okänd indata.
--      Inte security definer (anropas bara av dispatch, som är det), stable, search_path public; ingen API-roll får köra den.
--   2. zeus_moln_dispatch (188; md5(pg_get_functiondef) f973ad44… i en PG16-kedja): en rad ändrad, inputs kommer från
--      hjälpfunktionen. Allt annat är 188:s text rad för rad: signaturen, security definer, search_path public, ägaren,
--      ACL:en (bara ägaren postgres), spärren zeus.moln_dispatch_av, pg_net- och tokenkontrollen, URL:en, huvudena,
--      tidsgränsen för anropet och uppdateringen av körningen. create or replace behåller ägare och ACL; revoke-satsen
--      är 188:s.
--   3. Självtest zeus_selftest_moln_dispatch_timeout_349() (5 delar, rullas tillbaka, gör inget HTTP-anrop: dispatch
--      prövas bara med zeus.moln_dispatch_av = '1', och inputs prövas genom hjälpfunktionen för en fixturkörning).
-- Inte ändrat: zeus_moln_workflow, zeus_moln_korning_timeout_min, zeus_moln_order_timeout_min (207), begäran,
-- svepet, avslutet och alla tabeller, inställningar och cron-jobb. Inga data ändras.
--
-- Källkontroll före allt: zeus_moln_dispatch har 188:s md5 eller redan 349:s, med ägare postgres, ACL
-- {postgres=X/postgres}, security definer, volatile och search_path public; hjälpfunktionen och självtestet saknas
-- eller har 349:s källa. Annars stannar migrationen innan något ändras. En andra körning ändrar ingenting.
-- Efterkontroll: källorna, rättigheterna och självtestet 5/5.
-- Prov: tests/db/moln_dispatch_timeout_349.sh (i tests/db/selftest.sh) och tests/test_migration_349.py.
-- Återställning: supabase/rollback/349_moln_dispatch_timeout.sql (188:s dispatch ordagrant, hjälpfunktionen och
-- självtestet bort; inga data ändras).
-- Driftordning: kräver 188 och 207 (i drift) och PR #1002 mergad (se driftspärren ovan). Advisors oförändrade
-- (inga nya funktioner för API-rollerna, inga tabeller).
-- Kör: select * from zeus_selftest_moln_dispatch_timeout_349();

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla349$
declare
  d text;
begin
  if to_regprocedure('public.zeus_moln_workflow(uuid)') is null
     or to_regprocedure('public.zeus_moln_korning_timeout_min(uuid)') is null
     or to_regclass('public.zeus_moln_korningar') is null then
    raise exception 'zeus_spärr: 349 kräver 188 och 207; ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_moln_dispatch(uuid)') is null then
    raise exception 'zeus_spärr: 349: zeus_moln_dispatch(uuid) saknas; ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure;
  if d is distinct from 'f973ad441b380ff2f0cc3e457a1ec0c7' and d is distinct from '623e293888efc99593bd14cf1681fdd0' then
    raise exception 'zeus_spärr: 349: okänd källa för zeus_moln_dispatch(uuid) (md5 %); ingenting ändrat', d;
  end if;
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
                   and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 349: oväntad ägare, ACL, security, volatilitet eller search_path för zeus_moln_dispatch(uuid); ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_moln_dispatch_inputs(uuid,text)') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_moln_dispatch_inputs(uuid,text)'))
         is distinct from 'aeef7853d5ae944c60efe3c239207aab' then
    raise exception 'zeus_spärr: 349: okänd källa för zeus_moln_dispatch_inputs(uuid,text); ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_moln_dispatch_timeout_349()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_moln_dispatch_timeout_349()'))
         is distinct from '21032e1b7262d7f79bb3fdd987a2eeca' then
    raise exception 'zeus_spärr: 349: okänd källa för zeus_selftest_moln_dispatch_timeout_349(); ingenting ändrat';
  end if;
end $kalla349$;

-- ================================================================ 2. dispatchens inputs (ny)
-- Projektbygget får körningens tidsgräns (207) som text; zeus-cloud-run.yml har ingen sådan indata och får bara körningen.
create or replace function public.zeus_moln_dispatch_inputs(p_korning uuid, p_flode text)
returns jsonb language sql stable set search_path = public as $$
  select case when p_flode = 'zeus-project-build.yml'
              then jsonb_build_object('korning_id', p_korning::text,
                                      'timeout_min', zeus_moln_korning_timeout_min(p_korning)::text)
              else jsonb_build_object('korning_id', p_korning::text) end
$$;
revoke all on function public.zeus_moln_dispatch_inputs(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ 3. zeus_moln_dispatch (188 med inputs från hjälpfunktionen)
-- md5 f973ad441b380ff2f0cc3e457a1ec0c7 -> 623e293888efc99593bd14cf1681fdd0. Ägare, ACL och search_path bevaras av create or replace.
CREATE OR REPLACE FUNCTION public.zeus_moln_dispatch(p_korning uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_token text;
  v_req bigint;
  v_flode text := zeus_moln_workflow(p_korning);
begin
  -- Självtestet stänger av dispatch i sin egen transaktion: inget riktigt anrop till GitHub från ett prov.
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    return false;
  end if;
  if v_flode is null then
    return false;
  end if;
  if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
    perform zeus_moln_logga('moln_dispatch_saknas', jsonb_build_object('orsak', 'pg_net saknas'));
    return false;
  end if;
  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'zeus_github_dispatch' limit 1;
  if v_token is null or length(v_token) < 20 then
    perform zeus_moln_logga('moln_dispatch_saknas', jsonb_build_object('orsak', 'token saknas i Vault'));
    return false;
  end if;
  execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 10000)'
    into v_req
    using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/' || v_flode || '/dispatches',
          jsonb_build_object('ref', 'main', 'inputs', zeus_moln_dispatch_inputs(p_korning, v_flode)),
          '{}'::jsonb,
          jsonb_build_object('Authorization', 'Bearer ' || v_token,
                             'Accept', 'application/vnd.github+json',
                             'X-GitHub-Api-Version', '2022-11-28',
                             'User-Agent', 'zeus-moln-188',
                             'Content-Type', 'application/json');
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set dispatch_id = v_req, dispatchad_at = now() where id = p_korning and status = 'begard';
  perform set_config('zeus.moln_korning_fn', '', true);
  return true;
end $function$;
-- Samma rättigheter som 188: bara ägaren (begäran och svepet anropar den som security definer).
revoke all on function public.zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. självtest
-- Kör: select * from zeus_selftest_moln_dispatch_timeout_349();  Allt rullas tillbaka. Inget HTTP-anrop: dispatch
-- anropas bara med zeus.moln_dispatch_av = '1', och inputs prövas genom zeus_moln_dispatch_inputs.
create or replace function public.zeus_selftest_moln_dispatch_timeout_349()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. dispatch tar inputs från zeus_moln_dispatch_inputs och har 188:s rättigheter, security definer och search_path',
    '2. projektbygget får timeout_min = zeus_moln_korning_timeout_min(körningen) som text, heltal 1..215',
    '3. tidsgränsen följer ordern: utan godkänd tid 30, 1 min 30, 100 min 135, 180 min 215',
    '4. zeus-cloud-run.yml och ett okänt workflow får bara korning_id',
    '5. med zeus.moln_dispatch_av görs inget anrop och körningen ändras inte'];
  m text[] := array[null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  src text;
  p uuid; pl uuid; o uuid; tk uuid; k uuid;
  inp jsonb;
  g numeric;
  vantat int;
  fore jsonb;
  del int;
begin
  -- 1 (bara katalogen)
  select p2.prosrc into src from pg_proc p2 where p2.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure;
  if src is null
     or (length(src) - length(replace(src, 'zeus_moln_dispatch_inputs(p_korning, v_flode)', ''))) / length('zeus_moln_dispatch_inputs(p_korning, v_flode)') <> 1
     or strpos(src, 'jsonb_build_object(''ref'', ''main'', ''inputs'', zeus_moln_dispatch_inputs(p_korning, v_flode))') = 0
     or strpos(src, '''korning_id''') > 0
     or strpos(src, 'zeus.moln_dispatch_av') = 0 then
    m[1] := 'dispatchens källa bygger inte inputs genom hjälpfunktionen';
  elsif not exists (select 1 from pg_proc p2 where p2.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure
                      and pg_get_userbyid(p2.proowner) = 'postgres' and p2.proacl::text = '{postgres=X/postgres}' and p2.prosecdef
                      and p2.provolatile = 'v' and p2.proconfig = array['search_path=public']) then
    m[1] := 'dispatch har fått andra rättigheter, security, volatilitet eller search_path än 188';
  elsif exists (select 1 from pg_proc p2 where p2.oid = 'public.zeus_moln_dispatch_inputs(uuid,text)'::regprocedure
                  and (p2.prosecdef or p2.provolatile <> 's'))
        or has_function_privilege('anon', 'public.zeus_moln_dispatch_inputs(uuid,text)', 'execute')
        or has_function_privilege('authenticated', 'public.zeus_moln_dispatch_inputs(uuid,text)', 'execute')
        or has_function_privilege('service_role', 'public.zeus_moln_dispatch_inputs(uuid,text)', 'execute')
        or has_function_privilege('anon', 'public.zeus_moln_dispatch(uuid)', 'execute')
        or has_function_privilege('authenticated', 'public.zeus_moln_dispatch(uuid)', 'execute')
        or has_function_privilege('service_role', 'public.zeus_moln_dispatch(uuid)', 'execute') then
    m[1] := 'hjälpfunktionen eller dispatch kan köras av en API-roll, eller hjälpfunktionen är security definer';
  end if;

  -- 2-5: en egen fixturkörning med byggorder, i ett block som rullas tillbaka.
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    -- Driftens pågående byggen får inte fälla fixturens körning: parallellspärren (212) räknar alla aktiva körningar
    -- globalt, så taket sätts till sitt högsta tillåtna värde (20) i blocket. Taket per projekt rörs inte: projektet är nytt.
    update zeus_installningar set varde = '20' where nyckel = 'bygge.max_parallel_globalt';
    insert into board_projects (name, status, phase) values ('Självtest 349: dispatchens tidsgräns', 'pausad', 'Bygge')
    returning id into p;
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (p, 1, '[]'::jsonb, 1, repeat('9', 64), 'godkand', 'Självtest 349: fixturplan för dispatchens tidsgräns.')
    returning id into pl;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, godkand_min)
    values (pl, p, 1, 'Fixtur 349', 'Självtest 349: tidsgränsen i dispatchens inputs.', array['CI grön'], array['index.html'], 1, 100)
    returning id into o;
    perform set_config('zeus.byggorder_fn', '', true);
    insert into agent_tasks (goal, workspace_id, status)
    values ('Självtest 349: dispatchens tidsgräns',
            coalesce((select id from zeus_workspaces where slug = 'projekt'), (select id from zeus_workspaces where slug = 'zeus')),
            'cancelled')
    returning id into tk;
    perform set_config('zeus.moln_korning_fn', '1', true);
    insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o) returning id into k;
    perform set_config('zeus.moln_korning_fn', '', true);

    -- 2
    inp := zeus_moln_dispatch_inputs(k, zeus_moln_workflow(k));
    if zeus_moln_workflow(k) is distinct from 'zeus-project-build.yml' then
      m[2] := 'fixturkörningen går inte till zeus-project-build.yml';
    elsif inp is null or jsonb_typeof(inp) <> 'object'
          or (select array_agg(x order by x) from jsonb_object_keys(inp) x) is distinct from array['korning_id', 'timeout_min']
          or jsonb_typeof(inp -> 'korning_id') <> 'string' or inp ->> 'korning_id' <> k::text
          or jsonb_typeof(inp -> 'timeout_min') <> 'string'
          or inp ->> 'timeout_min' !~ '^[1-9][0-9]{0,2}$'
          or (inp ->> 'timeout_min')::int not between 1 and 215
          or inp ->> 'timeout_min' <> zeus_moln_korning_timeout_min(k)::text then
      m[2] := 'inputs ' || coalesce(inp::text, 'null') || ', väntade timeout_min ' || coalesce(zeus_moln_korning_timeout_min(k)::text, 'null');
    end if;

    -- 3
    perform set_config('zeus.byggorder_fn', '1', true);
    foreach g in array array[null, 1, 100, 180]::numeric[] loop
      vantat := case when g is null then 30 when g = 1 then 30 when g = 100 then 135 else 215 end;
      update zeus_byggorder set godkand_min = g where id = o;
      inp := zeus_moln_dispatch_inputs(k, 'zeus-project-build.yml');
      if inp ->> 'timeout_min' is distinct from vantat::text
         or inp ->> 'timeout_min' is distinct from zeus_moln_korning_timeout_min(k)::text then
        m[3] := coalesce(m[3] || '; ', '') || 'godkänd tid ' || coalesce(g::text, 'ingen') || ' gav ' || coalesce(inp ->> 'timeout_min', 'null')
                || ', väntade ' || vantat;
      end if;
    end loop;
    update zeus_byggorder set godkand_min = 100 where id = o;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 4
    if zeus_moln_dispatch_inputs(k, 'zeus-cloud-run.yml') is distinct from jsonb_build_object('korning_id', k::text)
       or zeus_moln_dispatch_inputs(k, 'annat.yml') is distinct from jsonb_build_object('korning_id', k::text)
       or zeus_moln_dispatch_inputs(k, null) is distinct from jsonb_build_object('korning_id', k::text) then
      m[4] := 'zeus-cloud-run.yml fick ' || coalesce(zeus_moln_dispatch_inputs(k, 'zeus-cloud-run.yml')::text, 'null');
    end if;

    -- 5
    select to_jsonb(x) into fore from zeus_moln_korningar x where x.id = k;
    if zeus_moln_dispatch(k) is distinct from false then
      m[5] := 'dispatch svarade inte false med zeus.moln_dispatch_av';
    elsif (select to_jsonb(x) from zeus_moln_korningar x where x.id = k) is distinct from fore
          or fore ->> 'dispatch_id' is not null or fore ->> 'status' <> 'begard' then
      m[5] := 'körningen ändrades av dispatch med zeus.moln_dispatch_av';
    end if;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for del in 2..5 loop
        m[del] := coalesce(m[del], 'fixturen föll: ' || sqlerrm);
      end loop;
    end if;
  end;

  for del in 1..5 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_moln_dispatch_timeout_349() from public, anon, authenticated, service_role;

-- ================================================================ 5. efterkontroll
do $efter349$
declare
  st record;
begin
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure
                   and md5(pg_get_functiondef(p.oid)) = '623e293888efc99593bd14cf1681fdd0'
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
                   and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
    raise exception '349: zeus_moln_dispatch(uuid) har inte 349:s källa, ägare, ACL, security, volatilitet och search_path';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_moln_dispatch_inputs(uuid,text)'::regprocedure
                   and md5(pg_get_functiondef(p.oid)) = 'aeef7853d5ae944c60efe3c239207aab'
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and not p.prosecdef
                   and p.provolatile = 's' and p.proconfig = array['search_path=public']) then
    raise exception '349: zeus_moln_dispatch_inputs(uuid,text) har inte 349:s källa, ägare, ACL, security, volatilitet och search_path';
  end if;
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = 'public.zeus_selftest_moln_dispatch_timeout_349()'::regprocedure)
       is distinct from '21032e1b7262d7f79bb3fdd987a2eeca'
     or has_function_privilege('anon', 'public.zeus_selftest_moln_dispatch_timeout_349()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_selftest_moln_dispatch_timeout_349()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_selftest_moln_dispatch_timeout_349()', 'execute') then
    raise exception '349: självtestet har en annan källa eller kan köras av en API-roll';
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_moln_dispatch_timeout_349() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '349: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter349$;
