-- Lock down pg_net after the production extension bootstrap.
--
-- Creating pg_net leaves EXECUTE available through PUBLIC by default. That
-- means anon/authenticated inherit outbound HTTP capability unless it is
-- explicitly revoked. Zeus does not use direct browser-role pg_net calls;
-- privileged database owners retain their implicit owner rights.

begin;

do $lockdown$
begin
  if to_regnamespace('net') is not null then
    execute 'revoke usage on schema net from public, anon, authenticated';
    execute 'revoke execute on all functions in schema net from public, anon, authenticated';
  end if;
end
$lockdown$;

do $selftest$
declare
  v_proc regprocedure;
begin
  if to_regnamespace('net') is null then
    return;
  end if;

  foreach v_proc in array array[
    to_regprocedure('net.http_get(text,jsonb,jsonb,integer)'),
    to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)'),
    to_regprocedure('net.http_delete(text,jsonb,jsonb,integer,jsonb)'),
    to_regprocedure('net.http_collect_response(bigint,boolean)')
  ]
  loop
    if v_proc is not null then
      if has_function_privilege('anon', v_proc, 'EXECUTE')
         or has_function_privilege('authenticated', v_proc, 'EXECUTE') then
        raise exception 'pg_net lockdown self-check: browser role can execute %', v_proc;
      end if;
    end if;
  end loop;

  if has_schema_privilege('anon', 'net', 'USAGE')
     or has_schema_privilege('authenticated', 'net', 'USAGE') then
    raise exception 'pg_net lockdown self-check: browser role has schema usage';
  end if;
end
$selftest$;

commit;
