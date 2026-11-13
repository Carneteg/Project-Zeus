-- 306: ett tekniskt läshinder i underlagskön syns och loopar inte tyst (ägarbeslut Tobias 2026-11-13:
-- "ja till hinder-migrationen"). Kräver 237, 253, 270 och 284. C-listad: ändrar spärren för nästa plan och vad
-- stoppvakten frågar ägaren om.
--
-- Varför (läst i drift 2026-11-13): projektet Mingle har stått still sedan importen 2026-11-11. Underlagskön har
-- omgång 0, kod transport ("nätverket svarade inte") och 290 försök. Transport räknas som tekniskt hinder, så ingen
-- ägarfråga skapas (237) och felet syns inte. Spärren för nästa plan (zeus_nasta_plan_hinder) svarar att baslinjen
-- väntar på ägarens Proceed eller Adjust, fast ingen rapport finns att svara på. Stoppvakten (270) frågar varje dygn
-- "Projektet har inget nästa steg" med rekommendationen Ja, och ägarens ja blir misslyckat mot samma spärr
-- (Tobias svarade ja 11, 12 och 13 november).
--
-- Vad som ändras:
--   1. zeus_nasta_plan_hinder får ett tillägg före raden som svarar att baslinjen väntar på Proceed: har
--      underlagskön ingen lyckad omgång (omgång 0) och en felkod, och finns ingen rapport som väntar på svar, är
--      svaret "vantar: projektets underlag kunde inte läsas (<kod>): <hinder>".
--   2. zeus_stoppvakt får ett tillägg i grenen för projekt utan nästa steg: saknar projektet godkänd plan (inga
--      delar), är baslinjen inte godkänd och svarar spärren med "vantar:", väntar Zeus själv på läsningen eller på
--      Proceed, och ingen fråga "Projektet har inget nästa steg" skapas (ägarens ja stoppas då alltid av 237:s spärr;
--      270 frågar om baslinjen när det behövs). Budgetfallet ("budget:") och övriga hinder frågas som förut: med
--      bygge.planera_auto av fungerar ägarens ja (208:s självtest prövar det).
--   3. Ny zeus_underlag_larm_306(): ett incidentärende per projekt och begäran (källa underlag_vakt, ansvarig ägaren,
--      så att ingen modell utreder det: zeus_utredning_starta hoppar över ärenden hos ägaren) när underlagskön har en
--      felkod och minst underlag.larm_forsok försök (ny inställning, standard 12). Samma signatur ger aldrig ett nytt
--      ärende. Körs varje timme (pg_cron, zeus-underlag-larm).
--   4. Självtest zeus_selftest_underlagshinder_306 (6 delar), helt i en subtransaktion som rullas tillbaka.
--
-- Tilläggen 1 och 2 sätts in i den installerade definitionen med exakt ankartext (mönstret från 284 och 302), i
-- stället för att hela funktionerna skrivs om: då står andra migreringars tillägg kvar. Saknas ankaret, eller finns
-- det mer än en gång, stoppar migreringen utan ändring. En andra körning ändrar ingenting.
--
-- Vad som inte ändras: underlagskön och provisioneringen (cloud/provision.py rättas separat), 237:s regel att ett
-- tekniskt hinder inte blir en ägarfråga, 270:s baslinjefrågor, rättigheterna på de ändrade funktionerna.
-- Inget raderas.
--
-- Återställning: supabase/rollback/306_underlagshinder_larm.sql.

do $ordning306$ begin
  if to_regprocedure('zeus_nasta_plan_hinder(uuid)') is null
     or to_regprocedure('zeus_stoppvakt()') is null
     or to_regprocedure('zeus_baslinjehinder_svep_270()') is null
     or to_regclass('zeus_projekt_underlag_ko') is null then
    raise exception '306 kräver 237 och 270';
  end if;
  if to_regprocedure('zeus_arende_oppna(jsonb)') is null then
    raise exception '306 kräver 253';
  end if;
  if to_regprocedure('zeus_utredning_undantagen(text)') is null
     or to_regprocedure('zeus_utredning_starta(uuid,text)') is null then
    raise exception '306 kräver 261 och 284';
  end if;
  if position('a.ansvarig = ''agaren''' in pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure)) = 0 then
    raise exception '306: zeus_utredning_starta hoppar inte över ärenden hos ägaren; larmet skulle utredas av en modell';
  end if;
end $ordning306$;

-- ================================================================ 1. rätt orsak i spärren
do $hinder306$
declare
  v_fn regprocedure := 'zeus_nasta_plan_hinder(uuid)'::regprocedure;
  v_def text := pg_get_functiondef('zeus_nasta_plan_hinder(uuid)'::regprocedure);
  v_fore text := (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_nasta_plan_hinder(uuid)'::regprocedure);
  v_ankare text := $ankare$    return 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)';
$ankare$;
  v_tillagg text := $tillagg$    -- 306 (Tobias 2026-11-13): har underlaget aldrig kunnat läsas är det orsaken, inte ett Proceed som inget
    -- finns att svara på. Hindret är köns fasta text (provisioneringens orsak).
    if exists (select 1 from zeus_projekt_underlag_ko q where q.project_id = p_projekt and q.omgang < 1 and q.code is not null)
       and not exists (select 1 from zeus_projektanalys x where x.project_id = p_projekt and x.status = 'vantar_svar') then
      return (select 'vantar: projektets underlag kunde inte läsas (' || q.code || '): ' || coalesce(q.hinder, 'okänt hinder')
                from zeus_projekt_underlag_ko q where q.project_id = p_projekt);
    end if;
$tillagg$;
  n int;
begin
  if position(v_tillagg in v_def) > 0 then
    raise notice '306: zeus_nasta_plan_hinder har redan tillägget (md5 %). Ingen ändring.', v_fore;
    return;
  end if;
  if position('306 (Tobias 2026-11-13)' in v_def) > 0 then
    raise exception '306: zeus_nasta_plan_hinder nämner 306 men har inte tilläggets exakta text (md5 %). Ingenting ändrat.', v_fore;
  end if;
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '306: zeus_nasta_plan_hinder har en okänd källtext (md5 %): raden att sätta in före finns % gånger. Ingenting ändrat.', v_fore, n;
  end if;
  execute replace(v_def, v_ankare, v_tillagg || v_ankare);
  if position(v_tillagg || v_ankare in pg_get_functiondef(v_fn)) = 0 then
    raise exception '306: tillägget i zeus_nasta_plan_hinder syns inte efter ändringen';
  end if;
  raise notice '306: zeus_nasta_plan_hinder fick tillägget (md5 före %, efter %)', v_fore,
    (select md5(p.prosrc) from pg_proc p where p.oid = v_fn);
end $hinder306$;

-- ================================================================ 2. ingen meningslös fråga
do $stoppvakt306$
declare
  v_fn regprocedure := 'zeus_stoppvakt()'::regprocedure;
  v_def text := pg_get_functiondef('zeus_stoppvakt()'::regprocedure);
  v_fore text := (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_stoppvakt()'::regprocedure);
  v_ankare text := $ankare$      continue when v_hinder not like 'budget:%';
    end if;
$ankare$;
  v_tillagg text := $tillagg$    -- 306 (Tobias 2026-11-13): utan godkänd plan frågas inte "inget nästa steg" när Zeus själv väntar på projektets
    -- baslinje (läsningen eller Proceed): ägarens ja skulle bara stoppas av samma spärr (237). Budgetfallet och
    -- övriga hinder (till exempel bygge.planera_auto av, där ägarens ja fungerar) frågas som förut.
    continue when v_delar = 0 and not zeus_projekt_baslinje_godkand(p.id)
                  and coalesce(zeus_nasta_plan_hinder(p.id), '') like 'vantar:%';
$tillagg$;
  n int;
begin
  if position(v_ankare || v_tillagg in v_def) > 0 then
    raise notice '306: zeus_stoppvakt har redan tillägget (md5 %). Ingen ändring.', v_fore;
    return;
  end if;
  if position('306 (Tobias 2026-11-13)' in v_def) > 0 then
    raise exception '306: zeus_stoppvakt nämner 306 men har inte tilläggets exakta text (md5 %). Ingenting ändrat.', v_fore;
  end if;
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '306: zeus_stoppvakt har en okänd källtext (md5 %): raden att sätta in efter finns % gånger. Ingenting ändrat.', v_fore, n;
  end if;
  execute replace(v_def, v_ankare, v_ankare || v_tillagg);
  if position(v_ankare || v_tillagg in pg_get_functiondef(v_fn)) = 0 then
    raise exception '306: tillägget i zeus_stoppvakt syns inte efter ändringen';
  end if;
  raise notice '306: zeus_stoppvakt fick tillägget (md5 före %, efter %)', v_fore,
    (select md5(p.prosrc) from pg_proc p where p.oid = v_fn);
end $stoppvakt306$;

-- ================================================================ 3. larm vid upprepat tekniskt hinder
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('underlag.larm_forsok', '12', '12', 'heltal', 1, 1000, null, 'försök',
   'Underlagskön (237, 306): så många misslyckade läsförsök i följd med en felkod ger ett incidentärende hos ägaren (ett per projekt och begäran). Larmet utreds inte av en modell.')
on conflict (nyckel) do nothing;

create or replace function zeus_underlag_larm_306()
returns integer language plpgsql security definer set search_path = public as $$
declare
  v_grans int := greatest(coalesce((zeus_installning('underlag.larm_forsok') #>> '{}')::int, 12), 1);
  r record;
  v_sig text;
  n int := 0;
begin
  for r in
    select q.project_id, q.begaran, q.code, q.hinder, q.attempts, q.omgang, q.uppdaterad_at, bp.name, bp.created_at
      from zeus_projekt_underlag_ko q join board_projects bp on bp.id = q.project_id
     where bp.status = 'aktiv' and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)
       and q.code is not null and q.attempts >= v_grans
     order by bp.created_at, bp.id
  loop
    v_sig := 'underlag306:' || r.project_id || ':' || r.begaran;
    -- Ett ärende per projekt och begäran, oavsett status: ett stängt larm öppnas inte igen förrän en ny begäran.
    continue when exists (select 1 from zeus_arende a where a.kalla = 'underlag_vakt' and a.signatur = v_sig);
    perform zeus_arende_oppna(jsonb_build_object(
      'klass', 'incident', 'kalla', 'underlag_vakt', 'signatur', v_sig, 'ansvarig', 'agaren',
      'project_id', r.project_id,
      'rubrik', 'Repot kan inte läsas: ' || left(split_part(r.name, ':', 1), 150),
      'beskrivning', left('Läsningen av projektets underlag har misslyckats ' || r.attempts || ' gånger i följd.'
        || chr(10) || 'Kod: ' || r.code || '. Hinder (underlagskön): ' || coalesce(r.hinder, 'okänt hinder') || '.'
        || chr(10) || case when r.omgang < 1
             then 'Ingen lyckad läsning sedan projektet skapades '
                  || to_char(r.created_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || '.'
             else 'Senaste lyckade omgång: ' || r.omgang || '.' end
        || chr(10) || 'Senaste försök: ' || to_char(r.uppdaterad_at at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI') || '.'
        || chr(10) || 'Felet är tekniskt och blir därför ingen fråga i beslutskön (237). Projektet väntar tills läsningen lyckas.', 4000),
      'nasta_atgard', 'Kontrollera repots åtkomst och provisioneringen (cloud/provision.py). Zeus försöker läsa igen automatiskt; ärendet utreds inte av en modell (306).',
      'underlag', jsonb_build_object('code', r.code, 'hinder', r.hinder, 'attempts', r.attempts, 'omgang', r.omgang,
                                     'begaran', r.begaran, 'grans', v_grans)));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function zeus_underlag_larm_306() from public, anon, authenticated, service_role;

do $cron306$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-underlag-larm', '23 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_underlag_larm_306()$c$);
  end if;
end $cron306$;

-- ================================================================ 4. självtest
create or replace function zeus_selftest_underlagshinder_306()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  namn text[] := array[
    '1. spärren visar läsfelet när underlaget aldrig har kunnat läsas',
    '2. utan felkod, eller efter en lyckad omgång, gäller den gamla texten',
    '3. stoppvakten frågar inte "inget nästa steg" när Zeus väntar, men frågar fortfarande om budgeten',
    '4. larmet öppnar exakt ett ärende vid gränsen, inget under den och inget dubblett',
    '5. larmärendet ligger hos ägaren och startar ingen utredning',
    '6. rättigheterna och inställningen'];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', null];
  p uuid;
  pk uuid;
  v_grans int := greatest(coalesce((zeus_installning('underlag.larm_forsok') #>> '{}')::int, 12), 1);
  v_sig text;
  a zeus_arende;
  h text;
  n int;
  i int;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true'::jsonb where nyckel = 'bygge.planera_auto';
    update zeus_installningar set varde = 'false'::jsonb where nyckel = 'exekverare.molnet';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    -- Ett importerat projekt vars repo aldrig har kunnat läsas (som Mingle 2026-11-13), och ett vanligt projekt utan
    -- plan och mandat (budgetfallet), båda äldre än stoppvaktens gräns.
    insert into board_projects (name, thesis, status, phase)
    values ('Självtest 306 läshinder', 'Fixtur för självtest 306. Rullas tillbaka.', 'aktiv', 'Validering') returning id into p;
    insert into board_projects (name, thesis, status, phase)
    values ('Självtest 306 budget', 'Fixtur för självtest 306. Rullas tillbaka.', 'aktiv', 'Validering') returning id into pk;
    perform zeus_forstaelse_skriv_in(p, 'import');
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv, importerad)
    values (p, 'sjalvtest306-' || left(p::text, 8), 'Carneteg/sjalvtest306', 'team_sjalvtest306', 'vantar', false, true);
    perform set_config('zeus.projekt_fn', '1', true);
    update board_projects set created_at = '2000-01-01T00:00:00Z' where id in (p, pk);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko
       set omgang = 0, behovs = true, code = 'transport', hinder = 'nätverket svarade inte (självtest 306)',
           attempts = v_grans - 1, retry_at = now() + interval '1 day'
     where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);

    -- 1. läsfelet
    h := zeus_nasta_plan_hinder(p);
    fel[1] := case when h = 'vantar: projektets underlag kunde inte läsas (transport): nätverket svarade inte (självtest 306)'
                   then null else 'hindret är: ' || coalesce(h, 'inget') end;

    -- 2. utan felkod och efter en lyckad omgång: den gamla texten
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set code = null, hinder = null where project_id = p;
    h := zeus_nasta_plan_hinder(p);
    update zeus_projekt_underlag_ko set code = 'transport', hinder = 'nätverket svarade inte (självtest 306)', omgang = 1
     where project_id = p;
    fel[2] := case when h is distinct from 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)'
                   then 'utan felkod: ' || coalesce(h, 'inget') end;
    h := zeus_nasta_plan_hinder(p);
    if h is distinct from 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)' then
      fel[2] := coalesce(fel[2] || '; ', '') || 'efter en lyckad omgång: ' || coalesce(h, 'inget');
    end if;
    update zeus_projekt_underlag_ko set omgang = 0 where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);

    -- 3. stoppvakten
    perform zeus_stoppvakt();
    n := (select count(*) from zeus_agarbeslut b where b.project_id = p and b.rubrik like 'Projektet har inget nästa steg:%');
    fel[3] := case when n <> 0 then 'stoppvakten frågade "inget nästa steg" för ett projekt som väntar på läsningen' end;
    if coalesce(zeus_nasta_plan_hinder(pk), '') not like 'budget:%' then
      fel[3] := coalesce(fel[3] || '; ', '') || 'kontrollprojektet har inget budgethinder: ' || coalesce(zeus_nasta_plan_hinder(pk), 'inget');
    elsif not exists (select 1 from zeus_agarbeslut b where b.project_id = pk and b.status = 'vantar'
                        and b.rubrik like 'Projektet har inget nästa steg:%') then
      fel[3] := coalesce(fel[3] || '; ', '') || 'stoppvakten frågade inte om kontrollprojektet utan plan';
    end if;

    -- 4. larmet: under gränsen, vid gränsen och en andra körning
    v_sig := 'underlag306:' || p || ':' || (select begaran from zeus_projekt_underlag_ko where project_id = p);
    perform zeus_underlag_larm_306();
    n := (select count(*) from zeus_arende x where x.kalla = 'underlag_vakt' and x.project_id = p);
    fel[4] := case when n <> 0 then 'ett ärende öppnades under gränsen (' || (v_grans - 1) || ' försök)' end;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set attempts = v_grans where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    perform zeus_underlag_larm_306();
    perform zeus_underlag_larm_306();
    n := (select count(*) from zeus_arende x where x.kalla = 'underlag_vakt' and x.project_id = p);
    select * into a from zeus_arende x where x.kalla = 'underlag_vakt' and x.signatur = v_sig;
    if n <> 1 then
      fel[4] := coalesce(fel[4] || '; ', '') || n || ' ärenden vid gränsen efter två körningar';
    elsif a.id is null or a.klass <> 'incident' or a.status <> 'oppen' or a.antal <> 1
          or a.rubrik <> 'Repot kan inte läsas: Självtest 306 läshinder'
          or a.beskrivning not like '%' || v_grans || ' gånger%' or a.beskrivning not like '%transport%'
          or a.beskrivning not like '%nätverket svarade inte (självtest 306)%'
          or a.beskrivning not like '%sedan projektet skapades 2000-01-01%' then
      fel[4] := coalesce(fel[4] || '; ', '') || 'ärendet har fel innehåll: ' || coalesce(a.klass || '/' || a.status || '/' || a.antal || '/' || a.rubrik, 'saknas');
    end if;
    if exists (select 1 from zeus_arende x where x.kalla = 'underlag_vakt' and x.project_id = pk) then
      fel[4] := coalesce(fel[4] || '; ', '') || 'ett projekt utan läsfel fick ett larm';
    end if;

    -- 5. ingen utredning
    fel[5] := null;
    if a.id is null then
      fel[5] := 'inget ärende att pröva';
    else
      if zeus_utredning_starta(a.id, 'selftest306') is not null
         or exists (select 1 from zeus_utredning u where u.arende_id = a.id) then
        fel[5] := 'larmet fick en utredning';
      end if;
      select * into a from zeus_arende x where x.id = a.id;
      if a.ansvarig <> 'agaren' or a.klass <> 'incident' or a.status <> 'oppen' then
        fel[5] := coalesce(fel[5] || '; ', '') || 'ärendet ändrades: ' || a.ansvarig || '/' || a.klass || '/' || a.status;
      end if;
    end if;
    for i in 1 .. 5 loop fel[i] := coalesce(fel[i], 'ok'); end loop;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for i in 1 .. 5 loop
        if fel[i] in ('ok', 'ej körd') or fel[i] is null then fel[i] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;

  -- 6. rättigheter och inställning
  if has_function_privilege('anon', 'zeus_underlag_larm_306()', 'execute')
     or has_function_privilege('authenticated', 'zeus_underlag_larm_306()', 'execute')
     or has_function_privilege('service_role', 'zeus_underlag_larm_306()', 'execute')
     or has_function_privilege('anon', 'zeus_selftest_underlagshinder_306()', 'execute')
     or has_function_privilege('authenticated', 'zeus_selftest_underlagshinder_306()', 'execute')
     or has_function_privilege('service_role', 'zeus_selftest_underlagshinder_306()', 'execute')
     or has_function_privilege('anon', 'zeus_nasta_plan_hinder(uuid)', 'execute')
     or has_function_privilege('authenticated', 'zeus_nasta_plan_hinder(uuid)', 'execute')
     or has_function_privilege('anon', 'zeus_stoppvakt()', 'execute')
     or has_function_privilege('authenticated', 'zeus_stoppvakt()', 'execute') then
    fel[6] := 'en API-roll kan köra en av funktionerna';
  end if;
  if not exists (select 1 from zeus_installningar where nyckel = 'underlag.larm_forsok' and typ = 'heltal'
                   and (varde #>> '{}')::int between 1 and 1000) then
    fel[6] := coalesce(fel[6] || '; ', '') || 'inställningen underlag.larm_forsok saknas eller är ogiltig';
  end if;
  fel[6] := coalesce(fel[6], 'ok');

  for i in 1 .. 6 loop
    test := namn[i]; ok := fel[i] = 'ok'; detalj := fel[i]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_underlagshinder_306() from public, anon, authenticated, service_role;
