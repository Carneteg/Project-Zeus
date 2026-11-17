-- Återställning av 327: zeus_byggplan_planeringsmal tillbaka till driftens definition ordagrant (230, md5
-- 1b3666d86815e6f31a63d78d4e16c9a4, läst med SELECT i drift 2026-11-17), med samma ägare, ACL, security och search_path.
-- Triggern zeus_byggplan_utan_repo, dess funktion, zeus_byggplan_repo_orsak, källkontrollens hjälpare och självtestet tas
-- bort. Händelser byggplan_utan_repo som redan skrivits står kvar som historik. En andra körning ändrar ingenting.
-- Efter återställningen ber BYGGPLAN för Zeus åter om att läsa Carneteg/Project-Zeus, som inte kan bindas (felet före 327).

do $kalla327r$
declare d text; a text; s boolean; c text;
begin
  if to_regprocedure('public.zeus_byggplan_planeringsmal(uuid)') is null then
    raise exception 'zeus_spärr: 327-återställning: zeus_byggplan_planeringsmal saknas; ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)), pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, ''), p.prosecdef,
         array_to_string(p.proconfig, ',')
    into d, a, s, c
    from pg_proc p where p.oid = 'public.zeus_byggplan_planeringsmal(uuid)'::regprocedure;
  if d is distinct from '7d58d41e5f233302ccb7b3a6e96cdef2' and d is distinct from '1b3666d86815e6f31a63d78d4e16c9a4' then
    raise exception 'zeus_spärr: 327-återställning: okänd källa för zeus_byggplan_planeringsmal (md5 %); ingenting ändrat', d;
  end if;
  if a is distinct from 'postgres {postgres=X/postgres,service_role=X/postgres}' or not s or c is distinct from 'search_path=public' then
    raise exception 'zeus_spärr: 327-återställning: oväntad ägare, ACL, security eller search_path (%); ingenting ändrat', a;
  end if;
end $kalla327r$;

CREATE OR REPLACE FUNCTION public.zeus_byggplan_planeringsmal(p_projekt uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  p board_projects;
  pl zeus_byggplaner;
  v_repo text;
  v_uppfoljning boolean;
  v_foregaende text;
begin
  select * into p from board_projects where id = p_projekt;
  if p.id is null then
    return null;
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  v_uppfoljning := coalesce(pl.status = 'klar', false);
  select nullif(i.repo, '') into v_repo from zeus_projekt_infra i where i.project_id = p_projekt;
  if v_uppfoljning then
    select string_agg((d ->> 'nr') || '. ' || left(d ->> 'titel', 200) || ': '
                      || coalesce(left(regexp_replace(o.utfall, '\s+', ' ', 'g'), 300), 'godkänd utan utfallstext')
                      || coalesce(' (' || round(o.kostnad_sek, 2) || ' kr)', '')
                      || coalesce(' PR #' || o.pr_nummer, ''), E'\n' order by (d ->> 'nr')::int)
      into v_foregaende
      from jsonb_array_elements(pl.delar) d
      left join lateral (select x.utfall, x.kostnad_sek, x.pr_nummer from zeus_byggorder x
                          where x.plan_id = pl.id and x.del_nr = (d ->> 'nr')::int and x.status = 'godkand'
                          order by x.uppdaterad_at desc limit 1) o on true;
  end if;
  return left('[TEXTLÄGE] [BYGGPLAN ' || p.id || '] '
      || case when v_uppfoljning
              then 'Föreslå nästa byggplan för projektet "' || p.name || '". Det är en uppföljande plan: plan v'
                   || pl.version || ' är klar, alla ' || jsonb_array_length(pl.delar) || ' delar är godkända.'
              else 'Föreslå en byggplan för projektet "' || p.name || '".' end
      || coalesce(E'\n\nTes: ' || left(p.thesis, 600), '')
      || coalesce(E'\nMål: ' || left(p.goal_metric, 300), '')
      || coalesce(E'\nStoppvillkor: ' || left(p.stop_criteria, 300), '')
      || coalesce(E'\nFas: ' || p.phase, '')
      || case when v_uppfoljning then
           E'\n\nFöregående plan v' || pl.version || ' (klar ' || coalesce(to_char(pl.klar_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD'), '') || '): '
           || left(pl.motivering, 600)
           || coalesce(E'\nUtfall per del:\n' || v_foregaende, '')
         else '' end
      || case when v_repo is not null then
           E'\n\nUnderlag: läs projektets underlag i repot ' || v_repo || ' innan du föreslår delarna: '
           || 'docs/*/UNDERLAG.md (för Polymorphic docs/poly/UNDERLAG.md) om filen finns, och README.md. '
           || 'Planen ska bygga vidare på det som redan finns i repot.'
         else '' end
      || coalesce(E'\n\nKrav (senaste versionen):\n' || (
           select string_agg('- ' || left(k.bar_text, 400), E'\n')
             from zeus_projekt_krav_innehall k
            where k.project_id = p.id
              and k.version = (select max(version) from zeus_projekt_krav_innehall where project_id = p.id)), '')
      || E'\n\nByggbudget kvar: ' || round(zeus_byggplan_kvar(p.id), 2) || ' kr. Summan av delarna får inte vara högre.'
      || coalesce(E'\n\nÄgarens kommentar till förra förslaget: ' || (
           select left(b.kommentar, 600) from zeus_agarbeslut b join zeus_byggplaner x on x.id = b.byggplan_id
            where x.project_id = p.id and b.kommentar is not null order by b.besvarad_at desc nulls last limit 1), '')
      || coalesce(E'\n\nLärdomar från tidigare byggordrar (alla projekt):\n' || zeus_bygg_lardomar(null, 5), '')
      || case when v_uppfoljning
              then E'\n\nRegler: 1–20 delar i ordning. Skelettet finns redan: bygg vidare på det som är klart och'
                   || ' upprepa inte delar som redan är godkända. Varje del har titel, mål, 1–10 prov för när den är'
                   || ' klar, 1–20 tillåtna'
              else E'\n\nRegler: 1–20 delar i ordning. Del 1 är alltid ett skelett: minsta sida från början till slut med'
                   || ' CI och förhandsvisning. Varje del har titel, mål, 1–10 prov för när den är klar, 1–20 tillåtna' end
      || ' sökvägar (relativa, utan .. och utan .github), en uppskattad kostnad i kronor och klassen koda-liten'
      || ' eller koda-stor. Ingenting publiceras.'
      || E'\n\nSvara med en kort motivering och sist ett enda JSON-block mellan ```json och ```:\n'
      || '{"motivering": "...", "delar": [{"nr": 1, "titel": "...", "mal": "...", "klart_nar": ["..."],'
      || ' "sokvagar": ["..."], "uppskattad_sek": 50, "klass": "koda-liten"}]}', 8000);  -- 229: 50 kr
end $function$
;

drop trigger if exists zeus_byggplan_utan_repo on agent_tasks;
drop function if exists zeus_byggplan_utan_repo_327();
drop function if exists zeus_selftest_byggplan_repo_327();
drop function if exists zeus_byggplan_repo_orsak(uuid);
drop function if exists zeus_byggplan_kalla_327(jsonb);

do $efter327r$
begin
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_byggplan_planeringsmal(uuid)'::regprocedure
                   and md5(pg_get_functiondef(p.oid)) = '1b3666d86815e6f31a63d78d4e16c9a4'
                   and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}' and p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 327-återställning: planeringsmålet blev inte driftens definition';
  end if;
  if to_regprocedure('public.zeus_byggplan_repo_orsak(uuid)') is not null
     or exists (select 1 from pg_trigger where tgrelid = 'agent_tasks'::regclass and tgname = 'zeus_byggplan_utan_repo') then
    raise exception 'zeus_spärr: 327-återställning: 327:s objekt står kvar';
  end if;
end $efter327r$;
