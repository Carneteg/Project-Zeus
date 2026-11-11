-- Körs i samma transaktion före den oförändrade270-källfilen vid dokumenterad direkt MCP-drift.
-- Den generiska699-paketläsaren kör inte denna fil automatiskt. Ingen alternativ installationsväg skapas.
do $before270$ begin
 if exists(select 1 from supabase_migrations.schema_migrations where name like '270_%') then
  raise exception '270 already installed; stop';end if;
 if to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)') is not null
  or to_regprocedure('public.zeus_baslinjehinder_svep_270()') is not null
  or to_regprocedure('public.zeus_baslinjehinder_svar_270()') is not null
  or exists(select 1 from pg_trigger where tgrelid='public.zeus_agarbeslut'::regclass and tgname='zeus_baslinjehinder_svar_270') then
  raise exception '270 unexpected existing objects; stop';end if;
 if (select md5(prosrc) from pg_proc where oid=to_regprocedure('public.zeus_stoppvakt()'))
  is distinct from '66e8ddd0eca842898bb18477a7060608' then raise exception '270 unknown before body; stop';end if;
 if (select jsonb_build_array(pg_get_userbyid(proowner),proacl::text,proconfig,prosecdef,provolatile) from pg_proc where oid=to_regprocedure('public.zeus_stoppvakt()'))
  is distinct from '["postgres","{postgres=X/postgres}",["search_path=public"],true,"v"]'::jsonb then
  raise exception '270 unknown before metadata; stop';end if;
end $before270$;
