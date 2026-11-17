-- Återställning av 330: zeus_projekt_kallrepo (250), zeus_repo_for_uppdrag (250) och zeus_byggplan_kalla_327 (327)
-- tillbaka till driftens definitioner ordagrant (md5(pg_get_functiondef) f0fd69b549dac2f285f6e280f7dd8215,
-- e96be54ad80544859bc8264e155ea7da och f9850cd03d32491c6c6ec4420fb1dfff, lästa med SELECT i drift 2026-11-17), med
-- samma ägare, ACL, security och search_path. Hjälparen zeus_projekt_kallrepo_import och självtestet
-- zeus_selftest_kallrepo_import_330 tas bort. Inga rader rörs. En andra körning ändrar ingenting.
-- Efter återställningen kan planeraren åter inte läsa Carneteg/Mingle (kallrepo null, repo_orsak organisation_utesluten).

do $kalla330r$
declare v_fel text;
begin
  if to_regprocedure('public.zeus_projekt_kallrepo(uuid)') is null or to_regprocedure('public.zeus_repo_for_uppdrag(uuid,uuid)') is null
     or to_regprocedure('public.zeus_byggplan_kalla_327(jsonb)') is null then
    raise exception 'zeus_spärr: 330-återställning: en av funktionerna saknas; ingenting ändrat';
  end if;
  select case
    when md5(pg_get_functiondef(p.oid)) not in ('43d873ed4eebb1575adfe22750d59f5e', 'f0fd69b549dac2f285f6e280f7dd8215')
      then 'okänd källa för zeus_projekt_kallrepo (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
    when pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, '') || ' ' || p.prosecdef || ' ' || coalesce(array_to_string(p.proconfig, ','), '')
         <> 'postgres {postgres=X/postgres} true search_path=public'
      then 'oväntad ägare, ACL, security eller search_path för zeus_projekt_kallrepo'
    end into v_fel
    from pg_proc p where p.oid = 'public.zeus_projekt_kallrepo(uuid)'::regprocedure;
  if v_fel is null then
    select case
      when md5(pg_get_functiondef(p.oid)) not in ('7eb59d51a21efee82df5947fce4aca7d', 'e96be54ad80544859bc8264e155ea7da')
        then 'okänd källa för zeus_repo_for_uppdrag (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
      when pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, '') || ' ' || p.prosecdef || ' ' || coalesce(array_to_string(p.proconfig, ','), '')
           <> 'postgres {postgres=X/postgres,service_role=X/postgres} true search_path=public'
        then 'oväntad ägare, ACL, security eller search_path för zeus_repo_for_uppdrag'
      end into v_fel
      from pg_proc p where p.oid = 'public.zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure;
  end if;
  if v_fel is null then
    select case
      when md5(pg_get_functiondef(p.oid)) not in ('5fd4c8e9997537df45d8f2e9fa06b3f5', 'f9850cd03d32491c6c6ec4420fb1dfff')
        then 'okänd källa för zeus_byggplan_kalla_327 (md5 ' || md5(pg_get_functiondef(p.oid)) || ')'
      when pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, '') || ' ' || p.prosecdef || ' ' || coalesce(array_to_string(p.proconfig, ','), '')
           <> 'postgres {postgres=X/postgres} false search_path=public'
        then 'oväntad ägare, ACL, security eller search_path för zeus_byggplan_kalla_327'
      end into v_fel
      from pg_proc p where p.oid = 'public.zeus_byggplan_kalla_327(jsonb)'::regprocedure;
  end if;
  if v_fel is not null then
    raise exception 'zeus_spärr: 330-återställning: %; ingenting ändrat', v_fel;
  end if;
end $kalla330r$;

CREATE OR REPLACE FUNCTION public.zeus_projekt_kallrepo(p_projekt uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.repo from zeus_projekt_infra i
   where i.project_id = p_projekt and i.status = 'klar' and not coalesce(i.sjalv, false)
     and i.repo <> 'Carneteg/zeus-produkter' and zeus_projekt_repo_giltigt(i.repo, i.slug)
$function$
;

CREATE OR REPLACE FUNCTION public.zeus_repo_for_uppdrag(p_task uuid, p_worker uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare u jsonb := zeus_kalluppdrag_las(p_task, p_worker); v_repo text := u ->> 'repo';
begin
  return jsonb_build_object('project_id', u ->> 'project_id', 'repo', v_repo,
                            'org', case when v_repo is not null then split_part(v_repo, '/', 1) end,
                            'slug', case when v_repo is not null then split_part(v_repo, '/', 2) end);
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_byggplan_kalla_327(p_ers jsonb DEFAULT '{}'::jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  if to_regprocedure('public.zeus_byggplan_planeringsmal(uuid)') is null
     or to_regprocedure('public.zeus_byggplan_ur_uppdrag()') is null
     or to_regprocedure('public.zeus_projekt_kallrepo(uuid)') is null
     or to_regprocedure('public.zeus_projekt_repo_giltigt(text,text)') is null
     or to_regprocedure('public.zeus_kalluppdrag_projekt(text)') is null
     or to_regclass('public.zeus_projekt_infra') is null or to_regclass('public.agent_events') is null
     or to_regclass('public.zeus_byggplaner') is null or to_regclass('public.zeus_repo_lasningar') is null then
    return 'kräver 230 och 250';
  end if;
  select jsonb_build_object(
           'md5', md5(pg_get_functiondef(p.oid)), 'agare', pg_get_userbyid(p.proowner), 'acl', p.proacl::text,
           'secdef', p.prosecdef, 'volatil', p.provolatile::text, 'config', array_to_string(p.proconfig, ','),
           'kall_md5', md5(pg_get_functiondef('public.zeus_projekt_kallrepo(uuid)'::regprocedure)))
    into v
    from pg_proc p where p.oid = 'public.zeus_byggplan_planeringsmal(uuid)'::regprocedure;
  select v || jsonb_build_object(
           'u_md5', md5(pg_get_functiondef(p.oid)), 'u_agare', pg_get_userbyid(p.proowner), 'u_acl', p.proacl::text,
           'u_secdef', p.prosecdef, 'u_config', array_to_string(p.proconfig, ','))
    into v
    from pg_proc p where p.oid = 'public.zeus_byggplan_ur_uppdrag()'::regprocedure;
  v := v || coalesce(p_ers, '{}'::jsonb);
  return case
    when v ->> 'md5' is distinct from '1b3666d86815e6f31a63d78d4e16c9a4' and v ->> 'md5' is distinct from '7d58d41e5f233302ccb7b3a6e96cdef2'
      then 'okänd källa för zeus_byggplan_planeringsmal (md5 ' || coalesce(v ->> 'md5', '?') || ')'
    when v ->> 'agare' is distinct from 'postgres' or v ->> 'acl' is distinct from '{postgres=X/postgres,service_role=X/postgres}'
      then 'oväntad ägare eller ACL för zeus_byggplan_planeringsmal (' || coalesce(v ->> 'agare', '?') || ', ' || coalesce(v ->> 'acl', '?') || ')'
    when v ->> 'secdef' is distinct from 'true' or v ->> 'volatil' is distinct from 's' or v ->> 'config' is distinct from 'search_path=public'
      then 'oväntad security, volatilitet eller search_path för zeus_byggplan_planeringsmal'
    when v ->> 'u_md5' is distinct from '349be111eb156a98d5e7b5efaffe808a' and v ->> 'u_md5' is distinct from 'ac7c51febdbd5e3c1392e09658250047'
      then 'okänd källa för zeus_byggplan_ur_uppdrag (md5 ' || coalesce(v ->> 'u_md5', '?') || ')'
    when v ->> 'u_agare' is distinct from 'postgres' or v ->> 'u_acl' is distinct from '{postgres=X/postgres}'
         or v ->> 'u_secdef' is distinct from 'true' or v ->> 'u_config' is distinct from 'search_path=public'
      then 'oväntad ägare, ACL, security eller search_path för zeus_byggplan_ur_uppdrag (' || coalesce(v ->> 'u_agare', '?') || ', ' || coalesce(v ->> 'u_acl', '?') || ')'
    when v ->> 'kall_md5' is distinct from 'f0fd69b549dac2f285f6e280f7dd8215'
      then 'okänd källa för zeus_projekt_kallrepo (md5 ' || coalesce(v ->> 'kall_md5', '?') || ')'
    else null end;
end $function$
;

drop function if exists public.zeus_selftest_kallrepo_import_330();
drop function if exists public.zeus_projekt_kallrepo_import(uuid);

do $efter330r$
begin
  if md5(pg_get_functiondef('public.zeus_projekt_kallrepo(uuid)'::regprocedure)) <> 'f0fd69b549dac2f285f6e280f7dd8215'
     or md5(pg_get_functiondef('public.zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure)) <> 'e96be54ad80544859bc8264e155ea7da'
     or md5(pg_get_functiondef('public.zeus_byggplan_kalla_327(jsonb)'::regprocedure)) <> 'f9850cd03d32491c6c6ec4420fb1dfff'
     or to_regprocedure('public.zeus_projekt_kallrepo_import(uuid)') is not null
     or to_regprocedure('public.zeus_selftest_kallrepo_import_330()') is not null then
    raise exception 'zeus_spärr: 330-återställning: läget blev inte driftens';
  end if;
  if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'public.zeus_projekt_kallrepo(uuid)'::regprocedure) <> '{postgres=X/postgres}'
     or (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'public.zeus_repo_for_uppdrag(uuid,uuid)'::regprocedure)
        <> '{postgres=X/postgres,service_role=X/postgres}' then
    raise exception 'zeus_spärr: 330-återställning: oväntade rättigheter';
  end if;
end $efter330r$;
