-- 120: projektlistan i Kommandobryggan (QA-granskningen 2026-10-18, P1).
--
-- zeus_projekt_drift (083) och zeus_komponent_status (097) är security_invoker-
-- vyer och läses därför med ägarens rättigheter (authenticated). De anropar
-- zeus_projekt_forbrukat och zeus_projekt_komponenter_tillats, som 081 och 097
-- med rätta stängde för authenticated. Därför svarade PostgREST 403 ("permission
-- denied for function zeus_projekt_forbrukat") på varje läsning av projektlistan,
-- och Kommandobryggan visade "Projektlistan kunde inte hämtas".
--
-- De interna funktionerna förblir stängda. Vyerna får varsin smal läsfunktion
-- som bara svarar ägaren (is_admin), och självtestet prövar att ingen vy som
-- ägaren får läsa beror på en funktion eller tabell som ägaren inte får använda.
-- Bara nya funktioner och create or replace view med samma kolumner; ingen data
-- tas bort eller skrivs över.

create or replace function zeus_agare_projekt_forbrukat(p_projekt uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select case when public.is_admin() then round(zeus_projekt_forbrukat(p_projekt), 2) end
$$;

create or replace function zeus_agare_komponenter_tillats(p_projekt uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select case when public.is_admin() then zeus_projekt_komponenter_tillats(p_projekt) end
$$;

revoke execute on function zeus_agare_projekt_forbrukat(uuid) from public, anon, service_role;
revoke execute on function zeus_agare_komponenter_tillats(uuid) from public, anon, service_role;
grant execute on function zeus_agare_projekt_forbrukat(uuid) to authenticated;
grant execute on function zeus_agare_komponenter_tillats(uuid) to authenticated;

create or replace view zeus_projekt_drift with (security_invoker = true) as
select p.id as project_id, p.name as projekt, p.slug, p.status as projekt_status, p.phase,
       b.status as bygg_status, b.url, b.publicerad_at, b.klar_at, b.sammanfattning,
       m.mandat, m.budget_bygge_sek, m.budget_verktyg_sek, m.budget_annonser_sek, m.budget_utskick_sek,
       zeus_agare_projekt_forbrukat(p.id) as forbrukat_bygge_sek,
       coalesce((select sum(e.kostnad_sek) from zeus_utskick_mejl e join zeus_utskick_mottagare x on x.id = e.mottagare_id
                 join zeus_utskick_kampanjer k on k.id = x.kampanj_id where k.project_id = p.id), 0) as forbrukat_utskick_sek,
       coalesce((select sum(r.amount_sek) from board_revenue r where r.project_id = p.id and r.kind = 'verifierad'), 0) as intakt_verifierad_sek,
       i.kort ->> 'stoppvillkor' as stoppvillkor,
       (select max(t.created_at) from agent_tasks t where t.projekt_id = p.id) as senaste_uppdrag,
       m.godkand_at,
       coalesce((select sum(a.belopp_sek) from zeus_projekt_annonser a where a.project_id = p.id), 0) as bokat_annonser_sek,
       (select count(*) from zeus_projekt_erbjudanden e where e.project_id = p.id) as erbjudanden
from board_projects p
join zeus_projektmandat m on m.project_id = p.id
join zeus_ideer i on i.id = m.ide_id
left join zeus_projektbyggen b on b.project_id = p.id;

create or replace view zeus_komponent_status with (security_invoker = true) as
select c.id as kandidat_id, p.name as projekt, b.slug, c.repo, c.commit_sha, c.licens, c.licens_github, c.scorecard,
       c.status, c.blockerare, c.integrerad_commit, c.bedomning ->> 'funktion' as funktion,
       c.testresultat, c.task_id, c.created_at, c.updated_at,
       zeus_agare_komponenter_tillats(c.project_id) as komponenter_tillats
from zeus_komponentkandidater c
join board_projects p on p.id = c.project_id
left join zeus_projektbyggen b on b.project_id = c.project_id;

-- Vyer som ägaren läser men som beror på något ägaren inte får använda.
-- Kolumnrättigheter räknas (zeus_secrets_oversikt läser bara tillåtna kolumner).
create or replace function zeus_vyrattighet_brister()
returns table (vy text, beroende text)
language sql stable security definer set search_path = public as $$
  select distinct v.relname::text, 'funktion ' || p.oid::regprocedure::text
  from pg_class v
  join pg_namespace n on n.oid = v.relnamespace and n.nspname = 'public'
  join pg_rewrite r on r.ev_class = v.oid
  join pg_depend d on d.objid = r.oid and d.classid = 'pg_rewrite'::regclass and d.refclassid = 'pg_proc'::regclass
  join pg_proc p on p.oid = d.refobjid
  where v.relkind = 'v' and coalesce(v.reloptions::text, '') ~ 'security_invoker=(true|on)'
    and has_table_privilege('authenticated', v.oid, 'select')
    and not has_function_privilege('authenticated', p.oid, 'execute')
  union
  select distinct v.relname::text, 'tabell ' || t.relname::text
  from pg_class v
  join pg_namespace n on n.oid = v.relnamespace and n.nspname = 'public'
  join pg_rewrite r on r.ev_class = v.oid
  join pg_depend d on d.objid = r.oid and d.classid = 'pg_rewrite'::regclass and d.refclassid = 'pg_class'::regclass
  join pg_class t on t.oid = d.refobjid and t.oid <> v.oid
  where v.relkind = 'v' and coalesce(v.reloptions::text, '') ~ 'security_invoker=(true|on)'
    and has_table_privilege('authenticated', v.oid, 'select')
    and not has_any_column_privilege('authenticated', t.oid, 'select')
$$;
revoke all on function zeus_vyrattighet_brister() from public, anon, authenticated;

-- Kör: select * from zeus_selftest_vyrattigheter();
create or replace function zeus_selftest_vyrattigheter()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text;
begin
  select string_agg(b.vy || ' -> ' || b.beroende, '; ') into msg from zeus_vyrattighet_brister() b;
  test := 'ingen vy som ägaren läser beror på en funktion eller tabell som ägaren inte får använda';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  if has_function_privilege('authenticated', 'zeus_projekt_forbrukat(uuid)'::regprocedure, 'execute')
     or has_function_privilege('authenticated', 'zeus_projekt_komponenter_tillats(uuid)'::regprocedure, 'execute') then
    msg := 'en intern funktion öppnades för authenticated';
  elsif position('public.is_admin()' in pg_get_functiondef('zeus_agare_projekt_forbrukat(uuid)'::regprocedure)) = 0
     or position('public.is_admin()' in pg_get_functiondef('zeus_agare_komponenter_tillats(uuid)'::regprocedure)) = 0 then
    msg := 'en läsfunktion prövar inte ägaren';
  elsif zeus_agare_projekt_forbrukat(gen_random_uuid()) is not null then
    msg := 'läsfunktionen svarade utan ägarens inloggning';
  end if;
  test := 'de interna funktionerna förblir stängda; läsfunktionerna svarar bara ägaren';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_vyrattigheter() from public, anon, authenticated;
