-- Avtrycket för basbilden (tests/db/selftest.sh, SELFTEST_BASBILD): körs i varje databas i den byggda och den
-- återställda klustret och ska ge samma rader. Inte pg_dumps text: återställningen skriver om vyers och
-- CHECK-villkors uttryck (AND-kedjor plattas ut), så samma innehåll ger annan text. Här räknas roller, namn,
-- kolumner och typer, villkorens slag, funktionernas källtext (sparas ordagrant), rättigheter (en tom lista som standardrättigheterna, eftersom
-- återställningen kan skriva ut ägarens rätt uttryckligen), policyer,
-- triggrar, tillägg, sekvensernas läge och varje tabells rader. Sortering med "C" så att klustrets språk inte spelar in.
with s as (
  select oid from pg_namespace
  where nspname not in ('pg_catalog', 'information_schema') and nspname !~ '^pg_toast' and nspname !~ '^pg_temp'
), d as (
  select 'roll ' || r.rolname || ' ' || r.rolsuper::text || r.rolinherit::text || r.rolcreaterole::text || r.rolcreatedb::text || r.rolcanlogin::text || r.rolbypassrls::text
         || ' ' || coalesce((select string_agg(g.rolname, ',' order by g.rolname collate "C")
                             from pg_auth_members m join pg_roles g on g.oid = m.roleid where m.member = r.oid), '') as x
    from pg_roles r where r.rolname !~ '^pg_'
  union all
  select 'rel ' || n.nspname || '.' || c.relname || ' ' || c.relkind::text || ' ' || c.relrowsecurity::text || ' '
         || array_to_string(coalesce(c.relacl, acldefault((case c.relkind when 'S' then 's' else 'r' end)::"char", c.relowner)), ',')
    from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.oid in (select oid from s)
  union all
  select 'kol ' || c.oid::regclass || '.' || a.attname || ' ' || format_type(a.atttypid, a.atttypmod) || ' '
         || a.attnotnull::text || ' ' || a.attnum
    from pg_attribute a join pg_class c on c.oid = a.attrelid
   where c.relnamespace in (select oid from s) and a.attnum > 0 and not a.attisdropped
  union all
  select 'vill ' || coalesce(conrelid::regclass::text, '') || ' ' || conname || ' ' || contype::text
    from pg_constraint where connamespace in (select oid from s)
  union all
  select 'fun ' || p.oid::regprocedure || ' ' || md5(coalesce(p.prosrc, '')) || ' ' || p.prosecdef::text || ' '
         || array_to_string(coalesce(p.proacl, acldefault('f'::"char", p.proowner)), ',') || ' ' || coalesce(array_to_string(p.proconfig, ','), '')
    from pg_proc p where p.pronamespace in (select oid from s)
  union all
  select 'pol ' || polrelid::regclass || ' ' || polname || ' ' || polcmd::text from pg_policy
  union all
  select 'trig ' || tgrelid::regclass || ' ' || tgname || ' ' || tgenabled::text from pg_trigger where not tgisinternal
  union all
  select 'ext ' || extname || ' ' || extversion from pg_extension
  union all
  select 'sek ' || schemaname || '.' || sequencename || ' ' || coalesce(last_value::text, '') from pg_sequences
)
select 'katalog ' || md5(string_agg(x, E'\n' order by x collate "C")) from d;

select format(
         'select %L || '' '' || coalesce(md5(string_agg(t::text, E''\n'' order by t::text collate "C")), ''tom'') from %s t',
         c.oid::regclass::text, c.oid::regclass)
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
 where c.relkind in ('r', 'p')
   and n.nspname not in ('pg_catalog', 'information_schema') and n.nspname !~ '^pg_toast' and n.nspname !~ '^pg_temp'
 order by c.oid::regclass::text collate "C"
\gexec
