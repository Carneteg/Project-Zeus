-- Återställning av 349: zeus_moln_dispatch blir 188:s kropp, ordagrant som före 349 (md5 f973ad44…, PG16-kedjan),
-- och hjälpfunktionen zeus_moln_dispatch_inputs och självtestet zeus_selftest_moln_dispatch_timeout_349 tas bort.
-- Ägare, ACL, security definer och search_path bevaras av create or replace och prövas efteråt. Inga data ändras.
-- Efter återställningen skickar dispatch bara korning_id igen; zeus-project-build.yml använder då sin default för
-- timeout_min (215 med #1002).
-- Kör: psql -1 -v ON_ERROR_STOP=1 -f supabase/rollback/349_moln_dispatch_timeout.sql (filen tål också körning utan -1;
-- dispatch ersätts före borttagningen av hjälpfunktionen).
-- Källkontroll först: dispatch är 349:s eller redan 188:s, och hjälpfunktionen och självtestet saknas eller är 349:s.
-- En andra körning ändrar ingenting.

do $kalla349r$
declare
  d text;
begin
  if to_regprocedure('public.zeus_moln_dispatch(uuid)') is null then
    raise exception 'zeus_spärr: återställning 349: zeus_moln_dispatch(uuid) saknas; ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure;
  if d is distinct from '623e293888efc99593bd14cf1681fdd0' and d is distinct from 'f973ad441b380ff2f0cc3e457a1ec0c7' then
    raise exception 'zeus_spärr: återställning 349: okänd källa för zeus_moln_dispatch(uuid) (md5 %); ingenting ändrat', d;
  end if;
  if to_regprocedure('public.zeus_moln_dispatch_inputs(uuid,text)') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_moln_dispatch_inputs(uuid,text)'))
         is distinct from 'aeef7853d5ae944c60efe3c239207aab' then
    raise exception 'zeus_spärr: återställning 349: okänd källa för zeus_moln_dispatch_inputs(uuid,text); ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_moln_dispatch_timeout_349()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_moln_dispatch_timeout_349()'))
         is distinct from '21032e1b7262d7f79bb3fdd987a2eeca' then
    raise exception 'zeus_spärr: återställning 349: okänd källa för zeus_selftest_moln_dispatch_timeout_349(); ingenting ändrat';
  end if;
end $kalla349r$;

-- 188:s zeus_moln_dispatch ordagrant (md5 f973ad441b380ff2f0cc3e457a1ec0c7).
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
          jsonb_build_object('ref', 'main', 'inputs', jsonb_build_object('korning_id', p_korning::text)),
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

revoke all on function public.zeus_moln_dispatch(uuid) from public, anon, authenticated, service_role;

drop function if exists public.zeus_selftest_moln_dispatch_timeout_349();
drop function if exists public.zeus_moln_dispatch_inputs(uuid, text);

do $efter349r$
begin
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_moln_dispatch(uuid)'::regprocedure
                   and md5(pg_get_functiondef(p.oid)) = 'f973ad441b380ff2f0cc3e457a1ec0c7'
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
                   and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
    raise exception 'återställning 349: zeus_moln_dispatch(uuid) har inte 188:s källa, ägare, ACL, security, volatilitet och search_path';
  end if;
  if to_regprocedure('public.zeus_moln_dispatch_inputs(uuid,text)') is not null
     or to_regprocedure('public.zeus_selftest_moln_dispatch_timeout_349()') is not null then
    raise exception 'återställning 349: hjälpfunktionen eller självtestet finns kvar';
  end if;
end $efter349r$;
