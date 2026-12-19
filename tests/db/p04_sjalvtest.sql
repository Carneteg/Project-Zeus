-- Körs enbart i nattprovens kastbara kopior. Ändra ett verkligt villkor i underprovet.
begin;
select set_config('p04.suite', :'suite', true), set_config('p04.antal', :'antal', true);
do $$
declare
  fn text := current_setting('p04.suite');
  n int := current_setting('p04.antal')::int;
  f regprocedure := ('public.' || fn || '()')::regprocedure;
  alla int;
  grona int;
begin
  if not exists (select from pg_proc where oid = f and prosecdef
                 and proconfig = array['search_path=public, pg_temp'])
     or exists (select from unnest(array['anon','authenticated','service_role']) r
                where has_function_privilege(r, f, 'EXECUTE')) then
    raise exception 'Fel behörigheter för %', fn;
  end if;
  execute format('select count(*), count(*) filter(where ok) from public.%I()', fn) into alla, grona;
  if alla <> n or grona <> n then raise exception '% gav %/% (väntat %)', fn, grona, alla, n; end if;
  raise notice '% %/%', fn, grona, alla;
end $$;
select replace(pg_get_functiondef(('public.' || :'mal' || '()')::regprocedure), :'fore', :'efter') \gexec
do $$
declare
  fn text := current_setting('p04.suite');
  rod boolean;
begin
  execute format('select exists(select from public.%I() where left(test,2) = ''1.'' and ok is false)', fn) into rod;
  if not rod then raise exception '% missade mutationen', fn; end if;
  raise notice '% upptäckte mutationen', fn;
end $$;
rollback;
