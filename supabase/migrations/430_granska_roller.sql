-- 430: rolluppdrag i klassen granska får en behörig modell i Växeln (QA 415, rådslaget 416, supportchefen 417).
--
-- Läget i drift (läst med SELECT 2026-12-08 05:22–05:35 UTC, inget skrivet): Elpriskollens (34892b56) QA-uppdrag
-- ([ROLL:qa ...], klass granska) har fallit 18 gånger sedan 2026-12-07 06:10 UTC med "växeln HTTP 409 ingen_modell:
-- 3x saknad rollbehörighet", och supportchefens uppdrag 99c0464a (testärendet 84952be0, 2026-12-08 05:12 UTC) föll
-- likadant. Orsak: Växeln (supabase/functions/vaxel/index.ts, "r.klass === 'granska'") prövar varje rutt i klassen
-- granska med zeus_modellanslutning_kandidat (373, md5 31099423ff07119f5320d3477c9a141e). För granska kräver den en
-- zeus_byggorder med task_id = uppdraget i status granskas, med head_sha och bygg_leverantor och en annan modellfamilj
-- än byggarens. Ett rolluppdrag från 415:s zeus_roll_vack_415 har ingen sådan order, så alla tre rutterna nekas och
-- inget QA-prov, inget rådslag och inget supportchefsutlåtande kan bli av. 423 kan därför aldrig stänga ett supportärende.
--
-- 430 gör, och inget annat:
--   1. zeus_roll_granska_430(uppdrag, leverantör): sant när uppdraget lades av 415:s rollväg i klassen granska (en
--      händelse roll_vackt med task_id = uppdraget och data.klass = granska, och uppdragets mål börjar med rollhuvudet
--      "[TEXTLÄGE] [KLASS:granska] [ROLL:<roll> <projekt>] " ur samma händelse) och, när händelsen bär ett familjelås
--      (416:s data.familjer), leverantörens modellfamilj finns i låset. Security invoker, ingen API-roll får köra den.
--   2. zeus_modellanslutning_kandidat (exakt textersättning, källkontroll före och efter): i klassen granska gäller
--      orderkravet som förut när uppdraget har en order i granskas eller inte är ett rolluppdrag. Ett rolluppdrag utan
--      order prövas mot zeus_roll_granska_430 i stället. Allt annat i grinden (godkännande för klassen, provversion,
--      pris i dag, leverantör och arbetsyta, rutt, ett tidigare klart anrop, uppdragets arbetsyta) gäller oförändrat.
--      md5(pg_get_functiondef) 31099423ff07119f5320d3477c9a141e -> se kontrollen efteråt.
--   3. zeus_selftest_granska_roller_430() (4 delar, rullas tillbaka): källan, rättigheterna, rollvillkoret och
--      373:s självtest.
-- Ägare, ACL, security och search_path oförändrade. Inga nya tabeller, kolumner, rader, inställningar, triggrar,
-- ägarkort eller cron-jobb. Kodgranskningen av byggordrar (familjekravet mot byggaren) är oförändrad.
-- Kräver 273/373 (kandidatgrinden) och 415 (rollvägen) i drift. Rör inte 429:s funktioner.
-- Prov: tests/db/granska_roller_430.sh och .sql, tests/test_migration_430.py.
-- Återställning: supabase/rollback/430_granska_roller.sql (373:s källa ordagrant, 430:s funktioner bort).

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll430$
begin
  if to_regprocedure('public.zeus_roll_granska_430(uuid,text)') is not null
     or to_regprocedure('public.zeus_selftest_granska_roller_430()') is not null then
    raise exception 'zeus_spärr: 430: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)') is null
     or to_regprocedure('public.zeus_modellanslutning_familj(text)') is null
     or to_regprocedure('public.zeus_roll_vack_415(uuid,text,text,text[],text,jsonb,text)') is null
     or to_regprocedure('public.zeus_selftest_granskarprov_368()') is null
     or to_regclass('public.agent_events') is null or to_regclass('public.agent_tasks') is null then
    raise exception 'zeus_spärr: 430 kräver 273/373 (kandidatgrinden) och 415 (rollvägen). Ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure))
       is distinct from '31099423ff07119f5320d3477c9a141e' then
    raise exception 'zeus_spärr: 430: okänd källa för zeus_modellanslutning_kandidat (md5 %). Ingenting ändrat.',
      md5(pg_get_functiondef('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure));
  end if;
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure
                   and p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 430: oväntad ägare, ACL, security eller search_path för zeus_modellanslutning_kandidat. Ingenting ändrat.';
  end if;
end $kontroll430$;

-- ================================================================ 1. rollvillkoret
create function public.zeus_roll_granska_430(p_task uuid, p_provider text)
returns boolean language sql stable set search_path = public, pg_temp as $$
  select p_task is not null and p_provider is not null and exists (
    select 1
      from agent_tasks t
      join agent_events e on e.task_id = t.id and e.event_type = 'roll_vackt'
     where t.id = p_task
       and e.data ->> 'klass' = 'granska'
       and nullif(e.data ->> 'roll', '') is not null
       and nullif(e.data ->> 'project_id', '') is not null
       and left(t.goal, length('[TEXTLÄGE] [KLASS:granska] [ROLL:' || (e.data ->> 'roll') || ' ' || (e.data ->> 'project_id') || '] '))
           = '[TEXTLÄGE] [KLASS:granska] [ROLL:' || (e.data ->> 'roll') || ' ' || (e.data ->> 'project_id') || '] '
       -- Utan lås (JSON null, saknas eller tom lista) godtas varje familj; med lås bara låsets familjer. CASE i stället
       -- för OR, eftersom Postgres inte lovar att OR utvärderas från vänster (en skalär får aldrig nå array-funktionerna).
       and case when jsonb_typeof(e.data -> 'familjer') is distinct from 'array' or e.data -> 'familjer' = '[]'::jsonb then true
                else exists (select 1 from jsonb_array_elements_text(e.data -> 'familjer') f
                              where zeus_modellanslutning_familj(f) = zeus_modellanslutning_familj(p_provider)) end)
$$;
comment on function public.zeus_roll_granska_430(uuid, text) is
  '430: sant för ett rolluppdrag i klassen granska ur 415:s rollväg (roll_vackt), och för en leverantör i rådslagets familjelås när ett sådant finns. Läses av zeus_modellanslutning_kandidat.';
revoke all on function public.zeus_roll_granska_430(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ 2. kandidatgrinden
do $kandidat430$
declare
  f constant regprocedure := 'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
      and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
  end if;
$g$;
  s_ny constant text := $n$  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    if o.id is null and zeus_roll_granska_430(p_task, p_provider) then
      -- 430: ett rolluppdrag i klassen granska (415:s rollväg: QA, rådslaget, supportchefen) har ingen byggorder.
      eligible:=eligible;
    else
      eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
        and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
    end if;
  end if;
$n$;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '430: kandidatgrindens granska-gren finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
end $kandidat430$;

-- ================================================================ 3. självtestet
create function public.zeus_selftest_granska_roller_430()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v text;
  ws uuid;
  pid uuid := gen_random_uuid();
  t_qa uuid;
  t_las uuid;
  t_utan uuid;
  t_skriva uuid;
  t_falsk uuid;
  st record;
  fel text[] := array[null, null]::text[];
  rulla constant text := '430: självtestet rullas tillbaka';
begin
  test := '1. källan: kandidatgrinden prövar rolluppdrag utan order mot zeus_roll_granska_430 och kodgranskningen som förut';
  v := pg_get_functiondef('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure);
  ok := position('if o.id is null and zeus_roll_granska_430(p_task, p_provider) then' in v) > 0
        and position('zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider)' in v) > 0
        and position('and l.model=p_model and l.status=''klar'' and l.kostnad_sek is not null and l.tokens_out>0' in v) > 0;
  detalj := case when ok then 'ok' else 'källan saknar 430:s gren eller grindens övriga villkor' end;
  return next;

  test := '2. rättigheterna: grinden som förut (postgres och service_role), rollvillkoret utan API-roll';
  ok := (select p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}' and p.prosecdef
                and p.proconfig = array['search_path=public']
           from pg_proc p where p.oid = 'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure)
        and (select p.proacl::text = '{postgres=X/postgres}' and not p.prosecdef
               from pg_proc p where p.oid = 'public.zeus_roll_granska_430(uuid,text)'::regprocedure);
  detalj := case when ok then 'ok' else 'oväntade rättigheter' end;
  return next;

  begin
    select id into ws from zeus_workspaces where slug = 'zeus';
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || pid || '] Självtest 430', ws)
      returning id into t_qa;
    insert into agent_events (task_id, event_type, data)
      values (t_qa, 'roll_vackt', jsonb_build_object('project_id', pid, 'roll', 'qa', 'klass', 'granska', 'familjer', null));
    insert into agent_tasks (goal, workspace_id)
      values ('[TEXTLÄGE] [KLASS:granska] [ROLL:radslag ' || pid || '] [FAMILJ:openai] Självtest 430', ws) returning id into t_las;
    insert into agent_events (task_id, event_type, data)
      values (t_las, 'roll_vackt', jsonb_build_object('project_id', pid, 'roll', 'radslag', 'klass', 'granska',
                                                      'familjer', jsonb_build_array('openai')));
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || pid || '] Utan händelse', ws)
      returning id into t_utan;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [KLASS:skriva] [ROLL:supportagent ' || pid || '] Skriva', ws)
      returning id into t_skriva;
    insert into agent_events (task_id, event_type, data)
      values (t_skriva, 'roll_vackt', jsonb_build_object('project_id', pid, 'roll', 'supportagent', 'klass', 'skriva'));
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Självtest 430: annat mål', ws) returning id into t_falsk;
    insert into agent_events (task_id, event_type, data)
      values (t_falsk, 'roll_vackt', jsonb_build_object('project_id', pid, 'roll', 'qa', 'klass', 'granska'));
    if not zeus_roll_granska_430(t_qa, 'anthropic') then fel[1] := 'QA-uppdraget godtogs inte'; end if;
    if not zeus_roll_granska_430(t_las, 'openai') then fel[1] := coalesce(fel[1] || '; ', '') || 'låst familj godtogs inte'; end if;
    if zeus_roll_granska_430(t_las, 'anthropic') then fel[1] := coalesce(fel[1] || '; ', '') || 'annan familj än låset godtogs'; end if;
    if zeus_roll_granska_430(t_utan, 'anthropic') then fel[1] := coalesce(fel[1] || '; ', '') || 'uppdrag utan roll_vackt godtogs'; end if;
    if zeus_roll_granska_430(t_skriva, 'anthropic') then fel[1] := coalesce(fel[1] || '; ', '') || 'rolluppdrag i skriva godtogs'; end if;
    if zeus_roll_granska_430(t_falsk, 'anthropic') then fel[1] := coalesce(fel[1] || '; ', '') || 'mål utan rollhuvud godtogs'; end if;
    if zeus_roll_granska_430(null, 'anthropic') or zeus_roll_granska_430(t_qa, null) then
      fel[1] := coalesce(fel[1] || '; ', '') || 'null godtogs';
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[1] := coalesce(fel[1], 'fixturen: ' || sqlerrm); end if;
  end;
  test := '3. rollvillkoret: QA och låst familj godtas; annan familj, utan händelse, skriva, fel mål och null nekas';
  ok := fel[1] is null; detalj := coalesce(fel[1], 'ok');
  return next;

  begin
    -- 373:s del 2 räknar exakt ett prov på granskarens anslutning. I drift finns redan ett riktigt granskarprov
    -- (29/11), så del 2 blir röd av driftdata, inte av en ändring. Bara det fallet godtas: del 2 röd med just den
    -- detaljen och ett befintligt prov på en granska-anslutning i arbetsytan zeus; alla andra delar ska vara gröna.
    select count(*) filter (where s.ok is true) as gron, count(*) as alla,
           bool_and(s.ok is true or (s.test like '2.%'
             and s.detalj like 'en beställning under ett pågående prov ändrade något: %"reason": "prov_pagar"%')) as bara_del2
      into st from public.zeus_selftest_granskarprov_368() s;
    if st.alla <> 9 or (st.gron <> 9 and not (st.gron = 8 and st.bara_del2 and exists (
         select 1 from zeus_modellanslutning_prov y join zeus_modellanslutningar x on x.id = y.connection_id
           join zeus_workspaces w on w.id = x.workspace_id and w.slug = 'zeus'
          where x.klass = 'granska'))) then
      fel[2] := '373:s självtest ' || st.gron || '/' || st.alla;
    end if;
  exception when others then fel[2] := '373:s självtest: ' || sqlerrm;
  end;
  test := '4. kodgranskningen: 373:s självtest (granskaren i en annan familj än byggaren) 9/9, eller 8/9 bara av ett tidigare riktigt granskarprov i drift';
  ok := fel[2] is null; detalj := coalesce(fel[2], 'ok');
  return next;
end $$;
revoke all on function public.zeus_selftest_granska_roller_430() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter430$
declare
  st record;
begin
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)'::regprocedure
                   and p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 430: grindens ägare, ACL, security eller search_path ändrades';
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_granska_roller_430() s;
  if st.alla <> 4 or st.gron <> 4 then
    raise exception 'zeus_spärr: 430: självtestet är inte 4/4 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter430$;
