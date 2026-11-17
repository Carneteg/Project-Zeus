-- Återställning av 327: zeus_byggplan_planeringsmal och zeus_byggplan_ur_uppdrag tillbaka till driftens definitioner
-- ordagrant (230, md5 1b3666d86815e6f31a63d78d4e16c9a4 och 349be111eb156a98d5e7b5efaffe808a, lästa med SELECT i drift
-- 2026-11-17), med samma ägare, ACL, security och search_path. Triggrarna zeus_byggplan_utan_repo och
-- zeus_byggplaner_repo_orsak, deras funktioner, orsaks- och raderhjälparna, källkontrollens hjälpare och självtestet tas
-- bort. Kolumnen zeus_byggplaner.repo_orsak och händelser byggplan_utan_repo som redan skrivits står kvar som historik
-- (kolumnen läses inte av något efter återställningen; en ny 327 använder den igen). En andra körning ändrar ingenting.
-- Efter återställningen ber BYGGPLAN för Zeus åter om att läsa Carneteg/Project-Zeus, som inte kan bindas (felet före 327).

do $kalla327r$
declare d text; a text; s boolean; c text; du text; au text;
begin
  if to_regprocedure('public.zeus_byggplan_planeringsmal(uuid)') is null or to_regprocedure('public.zeus_byggplan_ur_uppdrag()') is null then
    raise exception 'zeus_spärr: 327-återställning: zeus_byggplan_planeringsmal eller zeus_byggplan_ur_uppdrag saknas; ingenting ändrat';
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
  select md5(pg_get_functiondef(p.oid)),
         pg_get_userbyid(p.proowner) || ' ' || coalesce(p.proacl::text, '') || ' ' || p.prosecdef || ' ' || array_to_string(p.proconfig, ',')
    into du, au
    from pg_proc p where p.oid = 'public.zeus_byggplan_ur_uppdrag()'::regprocedure;
  if du is distinct from 'ac7c51febdbd5e3c1392e09658250047' and du is distinct from '349be111eb156a98d5e7b5efaffe808a' then
    raise exception 'zeus_spärr: 327-återställning: okänd källa för zeus_byggplan_ur_uppdrag (md5 %); ingenting ändrat', du;
  end if;
  if au is distinct from 'postgres {postgres=X/postgres} true search_path=public' then
    raise exception 'zeus_spärr: 327-återställning: oväntad ägare, ACL, security eller search_path för zeus_byggplan_ur_uppdrag (%); ingenting ändrat', au;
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

CREATE OR REPLACE FUNCTION public.zeus_byggplan_ur_uppdrag()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_projekt uuid;
  v_json jsonb;
  r jsonb;
  v_fraga uuid;
  v_namn text;
begin
  begin
    v_projekt := substring(new.goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f-]{36})\]')::uuid;
    v_json := substring(new.result from '```json\s*(\{.*\})\s*```')::jsonb;
    if v_projekt is null or v_json is null then
      raise exception 'zeus_spärr: svaret saknar ett JSON-block med planen';
    end if;
    r := zeus_byggplan_foresla(v_projekt, v_json -> 'delar', v_json ->> 'motivering', new.id);
    select name into v_namn from board_projects where id = v_projekt;
    v_fraga := zeus_agarbeslut_skapa('ovrigt',
      left('Godkänn byggplanen för ' || v_namn || ' (version ' || (r ->> 'version') || ')', 200),
      left('Zeus föreslår ' || jsonb_array_length(v_json -> 'delar') || ' delar för totalt ' || (r ->> 'total_sek')
           || ' kr. Motivering: ' || coalesce(v_json ->> 'motivering', '') || E'\n\nDelar: '
           || (select string_agg((x ->> 'nr') || '. ' || (x ->> 'titel') || ' (' || (x ->> 'uppskattad_sek') || ' kr)', '; ')
                 from jsonb_array_elements(v_json -> 'delar') x), 4000),
      'Planen godkänns direkt i exakt den här versionen. Zeus ger första ordern och bygger del för del inom budgeten.',
      'Planen avslås. Med en kommentar föreslår Zeus en ny inom ett dygn, med kommentaren som underlag; utan kommentar väntar Zeus 7 dagar.',  -- 230
      null, null, (r ->> 'total_sek')::numeric, 'zeus');
    update zeus_agarbeslut set byggplan_id = (r ->> 'plan_id')::uuid where id = v_fraga;
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_foreslagen', jsonb_build_object('plan_id', r ->> 'plan_id', 'fraga', v_fraga));
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (new.id, 'byggplan_forslag_nekat', jsonb_build_object('orsak', left(sqlerrm, 300)));
  end;
  return null;
end $function$
;

drop trigger if exists zeus_byggplan_utan_repo on agent_tasks;
drop trigger if exists zeus_byggplaner_repo_orsak on zeus_byggplaner;
drop function if exists zeus_byggplan_utan_repo_327();
drop function if exists zeus_byggplan_repo_orsak_satt_327();
drop function if exists zeus_selftest_byggplan_repo_327();
drop function if exists zeus_byggplan_plan_repo_orsak(uuid, uuid);
drop function if exists zeus_byggplan_repo_obs(text, jsonb);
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
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_byggplan_ur_uppdrag()'::regprocedure
                   and md5(pg_get_functiondef(p.oid)) = '349be111eb156a98d5e7b5efaffe808a'
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 327-återställning: ägarfrågans funktion blev inte driftens definition';
  end if;
  if to_regprocedure('public.zeus_byggplan_repo_orsak(uuid)') is not null
     or exists (select 1 from pg_trigger where tgname in ('zeus_byggplan_utan_repo', 'zeus_byggplaner_repo_orsak')
                  and tgrelid in ('agent_tasks'::regclass, 'zeus_byggplaner'::regclass)) then
    raise exception 'zeus_spärr: 327-återställning: 327:s objekt står kvar';
  end if;
end $efter327r$;
