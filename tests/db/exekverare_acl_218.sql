-- 218 (Codex R1): service_role, authenticated och anon kan inte skriva bytesdagen, hälsoproven eller
-- dygnsloggen, varken med INSERT, UPDATE, DELETE eller TRUNCATE. Körs av tests/db/selftest.sh.
\set ON_ERROR_STOP on
do $$
declare
  r text; op text; tbl text; nekad boolean;
begin
  foreach r in array array['service_role', 'authenticated', 'anon'] loop
    foreach tbl in array array['zeus_exekverare_matt', 'zeus_exekverare_prov', 'zeus_exekverare_dygnslogg'] loop
      foreach op in array array[
        case tbl when 'zeus_exekverare_matt' then 'insert into zeus_exekverare_matt (id, fran) values (true, date ''2000-01-01'')'
                 when 'zeus_exekverare_prov' then 'insert into zeus_exekverare_prov (hinder) values (null)'
                 else 'insert into zeus_exekverare_dygnslogg (dag, lage, underlag) values (date ''2000-01-01'', ''vilande'', ''{}'')' end,
        'update ' || tbl || ' set ' || case tbl when 'zeus_exekverare_matt' then 'fran = fran - 30'
                                                when 'zeus_exekverare_prov' then 'forsummat = false'
                                                else 'lage = ''vilande''' end,
        'delete from ' || tbl,
        'truncate ' || tbl] loop
        nekad := false;
        begin
          execute 'set local role ' || r;
          execute op;
        exception when insufficient_privilege then nekad := true;
        end;
        execute 'reset role';
        if not nekad then
          raise exception '218 ACL: % fick köra: %', r, op;
        end if;
      end loop;
    end loop;
  end loop;
end $$;
\echo 'exekverare_acl_218: 36/36'
