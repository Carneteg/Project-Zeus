-- 331: en baslinje som databasgrinden nekar syns som underkänd, inte som klar (uppföljning av #864, Qodo H1).
--
-- Underlag: scratchpad-utredningen UTREDNING-PROJEKTANALYS-2026-11-17, granskningen GRANSKNING-PROJEKTANALYS-260895e9
-- (M1: en nekad baslinje blir completed och ser lyckad ut) och en SELECT-läsning i drift 2026-11-17. Beslut: Tobias
-- 2026-11-17 "kör enligt ditt förslag" (uppföljningarna av #864: M2 i workern, M3 som 328 och ett eget slutläge för en
-- nekad baslinje som inte hamnar i felkön).
--
-- Läget: sedan #864 (172667bb) avgör databasgrinden zeus_projektanalys_ur_uppdrag (319) baslinjen. Ett nekande skriver
-- händelsen projektanalys_nekad, men uppdraget blir completed (medvetet: completed når aldrig felkön, självläkningen,
-- modellbytet eller incidentflödet 261/269, och svepet begär inte om en omgång som redan har ett uppdrag). Det som
-- saknas är att en nekad baslinje inte syns som nekad: Kommandobryggan visar den som avslutad utan omdöme.
--
-- Val: ingen ny status. En ny status (b) kräver ny CHECK, ändrar 270:s fråga (som läser failed/cancelled/completed),
-- molnets avräkning och ett trettiotal klientställen, och ändrar Tobias beslut att nekad är completed. I stället (a)
-- läser 292:s utfallsvy (zeus_uppdrag_utfall, "avslutat är inte godkänt") baslinjegrindens händelse som ett fjärde
-- bevis: ett avslutat PROJEKTANALYS-uppdrag utan order, granskning och försök vars senaste grindhändelse är
-- projektanalys_nekad får utfall underkand med kalla baslinjegrind. Kommandobryggan (Zeus egna uppdrag) visar redan
-- underkand som "Avslutat, underkänt". En sparad baslinje ger inget godkännande här (ägarens Proceed är beslutet): den
-- förblir ej_bedomd utan källa, som före 331. Vid lika tidpunkt vinner nekad (som workerns logga_baslinje_provning).
--
-- Oförändrat: agent_tasks, statusvärdena, felkön, självläkningen, svepet, 270:s fråga, 319:s grind, molnets avräkning,
-- 292:s klassningsfunktion och summeringsvyn (den räknar underkanda ur samma vy). Inga nya rättigheter: vyn behåller
-- security_invoker och 292:s ACL (authenticated och service_role läser; agent_events läses med ägarens RLS). Ett
-- partiellt index på agent_events (bara grindens två händelser) gör uppslaget billigt.
--
-- Ordning:
--   1. Källkontroll före allt: 292:s vyer och klassning, agent_events; vyn är exakt 292:s (md5 e90150cc, samma på PG16
--      och i drift PG17) eller redan 331:s (jämförs med en temporär referensvy, oberoende av version).
--   2. Partiellt index agent_events_baslinjegrind_331.
--   3. zeus_uppdrag_utfall med baslinjegrinden som fjärde bevis (samma kolumner, samma ACL).
--   4. Självtest zeus_selftest_baslinje_utfall_331 (5 delar; skriver bara i en transaktion som rullas tillbaka).
--   5. Efterkontroll: vyn, indexet, rättigheterna och självtestet 5/5.
-- Driftordning: kräver 237, 292 och 319, som är i drift.
-- Prov: tests/db/baslinje_utfall_331.sh (i tests/db/selftest.sh) och tests/test_migration_331.py.
-- Återställning: supabase/rollback/331_baslinje_nekad_utfall.sql (292:s vy ordagrant).
-- Kör: select * from zeus_selftest_baslinje_utfall_331(); select * from zeus_selftest_uppdrag_utfall_292();

-- ================================================================ 1. källkontroll
create or replace temp view zeus_ref_331 as
select t.id as task_id, t.workspace_id, t.projekt_typ, t.completed_at,
       case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'underkand' else k.utfall end as utfall,
       case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'baslinjegrind' else k.kalla end as kalla
  from public.agent_tasks t
  left join lateral (select o.status from public.zeus_byggorder o where o.task_id = t.id
                      order by o.uppdaterad_at desc, o.created_at desc, o.id limit 1) o on true
  left join lateral (select g.godkand from public.zeus_granskningar g where g.task_id = t.id
                      order by g.created_at desc, g.id limit 1) g on true
  left join lateral (select f.resultat from public.zeus_forsok f where f.task_id = t.id
                      order by f.skapad_at desc, f.id desc limit 1) f on true
  left join lateral (select e.event_type from public.agent_events e
                      where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and e.task_id = t.id
                        and e.event_type in ('projektanalys_nekad', 'projektanalys_sparad')
                      order by e.created_at desc, (e.event_type = 'projektanalys_nekad') desc limit 1) b on true
  cross join lateral public.zeus_uppdrag_utfall_klass(o.status, g.godkand, f.resultat) k
 where t.status = 'completed'
   and (public.is_admin() or public.zeus_request_role() in ('service_role', ''));

do $kalla331$
declare
  v text;
begin
  if to_regclass('public.zeus_uppdrag_utfall') is null or to_regclass('public.zeus_leveranser_summering') is null
     or to_regprocedure('public.zeus_uppdrag_utfall_klass(text,boolean,text)') is null
     or to_regclass('public.agent_events') is null or to_regclass('public.agent_tasks') is null then
    raise exception 'zeus_spärr: 331 kräver 292 i drift (zeus_uppdrag_utfall, zeus_leveranser_summering och klassningen). Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_uppdrag_utfall_klass(text,boolean,text)');
  if v is distinct from '21186395ca3b9cd01f06e80f2fa52477' then
    raise exception 'zeus_spärr: 331: zeus_uppdrag_utfall_klass har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  v := md5(pg_get_viewdef('public.zeus_uppdrag_utfall'::regclass));
  if v is distinct from 'e90150cc3bfbec6183349899b25fe80e'
     and pg_get_viewdef('public.zeus_uppdrag_utfall'::regclass) is distinct from pg_get_viewdef('pg_temp.zeus_ref_331'::regclass) then
    raise exception 'zeus_spärr: 331: zeus_uppdrag_utfall har en okänd definition (md5 %). Ingenting ändrat.', v;
  end if;
  v := md5(pg_get_viewdef('public.zeus_leveranser_summering'::regclass));
  if v is distinct from '7129598027718dfe1b7a5908a0eb767a' then
    raise exception 'zeus_spärr: 331: zeus_leveranser_summering har en okänd definition (md5 %). Ingenting ändrat.', v;
  end if;
  -- ACL utan ägarens egna rader (PG17 har MAINTAIN, PG16 inte): bara SELECT för authenticated och service_role.
  if not exists (select 1 from pg_class c where c.oid = 'public.zeus_uppdrag_utfall'::regclass
                   and pg_get_userbyid(c.relowner) = 'postgres' and c.reloptions = array['security_invoker=true']
                   and (select string_agg(coalesce(nullif(a.grantee, 0)::regrole::text, 'PUBLIC') || ':' || a.privilege_type, ','
                                          order by 1)
                          from aclexplode(c.relacl) a where a.grantee <> c.relowner)
                       = 'authenticated:SELECT,service_role:SELECT') then
    raise exception 'zeus_spärr: 331: zeus_uppdrag_utfall har fel ägare, security_invoker eller ACL. Ingenting ändrat.';
  end if;
  select md5(prosrc) into v from pg_proc where oid = to_regprocedure('public.zeus_selftest_baslinje_utfall_331()');
  if v is distinct from 'a5364af4cbaaed90def864d8c6b5af64' and to_regprocedure('public.zeus_selftest_baslinje_utfall_331()') is not null then
    raise exception 'zeus_spärr: 331: zeus_selftest_baslinje_utfall_331() har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
end $kalla331$;

-- ================================================================ 2. index (bara grindens två händelser)
create index if not exists agent_events_baslinjegrind_331 on public.agent_events (task_id, created_at desc)
  where event_type in ('projektanalys_nekad', 'projektanalys_sparad');

-- ================================================================ 3. vyn: baslinjegrinden som fjärde bevis
create or replace view public.zeus_uppdrag_utfall with (security_invoker = true) as
select t.id as task_id, t.workspace_id, t.projekt_typ, t.completed_at,
       case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'underkand' else k.utfall end as utfall,
       case when k.kalla is null and b.event_type = 'projektanalys_nekad' then 'baslinjegrind' else k.kalla end as kalla
  from public.agent_tasks t
  left join lateral (select o.status from public.zeus_byggorder o where o.task_id = t.id
                      order by o.uppdaterad_at desc, o.created_at desc, o.id limit 1) o on true
  left join lateral (select g.godkand from public.zeus_granskningar g where g.task_id = t.id
                      order by g.created_at desc, g.id limit 1) g on true
  left join lateral (select f.resultat from public.zeus_forsok f where f.task_id = t.id
                      order by f.skapad_at desc, f.id desc limit 1) f on true
  left join lateral (select e.event_type from public.agent_events e
                      where t.goal like '[TEXTLÄGE] [PROJEKTANALYS %' and e.task_id = t.id
                        and e.event_type in ('projektanalys_nekad', 'projektanalys_sparad')
                      order by e.created_at desc, (e.event_type = 'projektanalys_nekad') desc limit 1) b on true
  cross join lateral public.zeus_uppdrag_utfall_klass(o.status, g.godkand, f.resultat) k
 where t.status = 'completed'
   and (public.is_admin() or public.zeus_request_role() in ('service_role', ''));
revoke all on public.zeus_uppdrag_utfall from public, anon, authenticated, service_role;
grant select on public.zeus_uppdrag_utfall to authenticated, service_role;

-- ================================================================ 4. självtest
-- Skriver bara i en transaktion som rullas tillbaka (ZK331). Kräver ingen viss version av grinden: nekandet skrivs av
-- zeus_projektanalys_ur_uppdrag (237/318/319) för ett svar utan JSON-block.
create or replace function public.zeus_selftest_baslinje_utfall_331()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  m text[] := array_fill(null::text, array[5]);
  rubriker text[] := array[
    '1. vyn läser baslinjegrinden; 292:s klassning, summering och rättigheter är orörda',
    '2. en nekad baslinje är completed, utanför felkön, och underkänd av baslinjegrind (summeringen räknar den)',
    '3. en senare sparad händelse ger inget godkännande: ej_bedomd utan källa',
    '4. nekad och sparad vid samma tidpunkt: nekad vinner',
    '5. ett uppdrag som inte är en baslinje rörs inte av samma händelse, och vyn har en rad per avslutat uppdrag'];
  ws uuid; p uuid; t uuid; t2 uuid; u record; n0 int; n1 int; v text;
begin
  -- 1. Källor och rättigheter (bara läsning).
  v := pg_get_viewdef('zeus_uppdrag_utfall'::regclass);
  if position('projektanalys_nekad' in v) = 0 or position('baslinjegrind' in v) = 0 then
    m[1] := 'vyn läser inte grindens händelse';
  elsif (select md5(prosrc) from pg_proc where oid = 'zeus_uppdrag_utfall_klass(text,boolean,text)'::regprocedure)
        is distinct from '21186395ca3b9cd01f06e80f2fa52477' then
    m[1] := '292:s klassning är ändrad';
  elsif md5(pg_get_viewdef('zeus_leveranser_summering'::regclass)) is distinct from '7129598027718dfe1b7a5908a0eb767a' then
    m[1] := 'summeringen är ändrad';
  elsif has_table_privilege('anon', 'zeus_uppdrag_utfall', 'select')
        or not has_table_privilege('authenticated', 'zeus_uppdrag_utfall', 'select')
        or not exists (select 1 from pg_class where oid = 'zeus_uppdrag_utfall'::regclass
                         and reloptions = array['security_invoker=true']) then
    m[1] := 'vyns rättigheter eller security_invoker är ändrade';
  elsif to_regclass('agent_events_baslinjegrind_331') is null then
    m[1] := 'indexet saknas';
  end if;

  begin
    perform set_config('request.jwt.claims', '', true);
    ws := (select id from zeus_workspaces where slug = 'zeus');
    insert into board_projects (name, thesis, status) values ('Prov 331', 'Prov för 331.', 'aktiv') returning id into p;
    select coalesce(sum(underkanda), 0) into n0 from zeus_leveranser_summering where workspace_id is not distinct from ws;

    -- 2. Ett svar utan JSON-block: grinden nekar, uppdraget blir completed utan felkö.
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into agent_tasks (goal, workspace_id)
    values ('[TEXTLÄGE] [PROJEKTANALYS ' || p || '] omgång 1 mall 3 Prov 331.', ws) returning id into t;
    perform set_config('zeus.forstaelse_fn', '', true);
    update agent_tasks set status = 'completed', result = 'Ingen rapport (prov 331).', completed_at = now() where id = t;
    select x.status, x.i_felko, u2.utfall, u2.kalla,
           exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'projektanalys_nekad') as nekad
      into u
      from agent_tasks x left join zeus_uppdrag_utfall u2 on u2.task_id = x.id where x.id = t;
    select coalesce(sum(underkanda), 0) into n1 from zeus_leveranser_summering where workspace_id is not distinct from ws;
    if not u.nekad then
      m[2] := 'provet är fel byggt: grinden skrev inget nekande';
    elsif u.status <> 'completed' or u.i_felko then
      m[2] := format('status %s, i_felko %s', u.status, u.i_felko);
    elsif u.utfall is distinct from 'underkand' or u.kalla is distinct from 'baslinjegrind' then
      m[2] := format('vyn gav %s (%s)', u.utfall, coalesce(u.kalla, 'ingen källa'));
    elsif n1 <> n0 + 1 then
      m[2] := format('summeringen räknade %s underkända före och %s efter', n0, n1);
    end if;

    -- 4. Samma tidpunkt (samma transaktion): nekad vinner.
    insert into agent_events (task_id, event_type, data)
    values (t, 'projektanalys_sparad', jsonb_build_object('project_id', p, 'prov', 331));
    select utfall, kalla into u from zeus_uppdrag_utfall where task_id = t;
    if u.utfall is distinct from 'underkand' or u.kalla is distinct from 'baslinjegrind' then
      m[4] := format('vid lika tid gav vyn %s (%s)', u.utfall, coalesce(u.kalla, 'ingen källa'));
    end if;

    -- 3. En senare sparad händelse: inget godkännande, ingen källa.
    insert into agent_events (task_id, event_type, data, created_at)
    values (t, 'projektanalys_sparad', jsonb_build_object('project_id', p, 'prov', 331), now() + interval '1 second');
    select utfall, kalla into u from zeus_uppdrag_utfall where task_id = t;
    if u.utfall is distinct from 'ej_bedomd' or u.kalla is not null then
      m[3] := format('efter sparad gav vyn %s (%s)', u.utfall, coalesce(u.kalla, 'ingen källa'));
    end if;

    -- 5. Ett vanligt uppdrag med samma händelse: oförändrat; en rad per avslutat uppdrag.
    insert into agent_tasks (goal, workspace_id) values ('Prov 331: inte en baslinje.', ws) returning id into t2;
    update agent_tasks set status = 'completed', result = 'klart', completed_at = now() where id = t2;
    insert into agent_events (task_id, event_type, data)
    values (t2, 'projektanalys_nekad', jsonb_build_object('kod', 'P0001', 'orsak', 'prov 331'));
    select utfall, kalla into u from zeus_uppdrag_utfall where task_id = t2;
    if u.utfall is distinct from 'ej_bedomd' or u.kalla is not null then
      m[5] := format('ett vanligt uppdrag gav %s (%s)', u.utfall, coalesce(u.kalla, 'ingen källa'));
    elsif (select count(*) from zeus_uppdrag_utfall) <> (select count(*) from agent_tasks where status = 'completed')
       or (select count(*) from zeus_uppdrag_utfall) <> (select count(distinct task_id) from zeus_uppdrag_utfall) then
      m[5] := 'vyn har inte exakt en rad per avslutat uppdrag';
    end if;
    raise exception using errcode = 'ZK331', message = 'prov 331 rullas tillbaka';
  exception
    when sqlstate 'ZK331' then null;
    when others then
      m[2] := coalesce(m[2], 'avbröts: ' || sqlerrm);
      m[3] := coalesce(m[3], 'avbröts');
      m[4] := coalesce(m[4], 'avbröts');
      m[5] := coalesce(m[5], 'avbröts');
  end;
  return query select rubriker[i], m[i] is null, coalesce(m[i], 'ok') from generate_series(1, 5) i;
end $$;
revoke all on function public.zeus_selftest_baslinje_utfall_331() from public, anon, authenticated, service_role;
grant execute on function public.zeus_selftest_baslinje_utfall_331() to service_role;

-- ================================================================ 5. efterkontroll
do $efter331$
declare
  v text;
begin
  if pg_get_viewdef('public.zeus_uppdrag_utfall'::regclass) is distinct from pg_get_viewdef('pg_temp.zeus_ref_331'::regclass) then
    raise exception 'zeus_spärr: 331: vyn blev inte 331:s';
  end if;
  if not exists (select 1 from pg_class c where c.oid = 'public.zeus_uppdrag_utfall'::regclass
                   and pg_get_userbyid(c.relowner) = 'postgres' and c.reloptions = array['security_invoker=true']
                   and (select string_agg(coalesce(nullif(a.grantee, 0)::regrole::text, 'PUBLIC') || ':' || a.privilege_type, ','
                                          order by 1)
                          from aclexplode(c.relacl) a where a.grantee <> c.relowner)
                       = 'authenticated:SELECT,service_role:SELECT') then
    raise exception 'zeus_spärr: 331: vyns security_invoker eller ACL ändrades';
  end if;
  if md5(pg_get_viewdef('public.zeus_leveranser_summering'::regclass)) is distinct from '7129598027718dfe1b7a5908a0eb767a' then
    raise exception 'zeus_spärr: 331: summeringen ändrades';
  end if;
  if has_function_privilege('anon', 'public.zeus_selftest_baslinje_utfall_331()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_selftest_baslinje_utfall_331()', 'execute') then
    raise exception 'zeus_spärr: 331: självtestet nås av API-rollerna';
  end if;
  select string_agg(test || ': ' || detalj, '; ') into v from public.zeus_selftest_baslinje_utfall_331() where not ok;
  if v is not null then
    raise exception 'zeus_spärr: 331: självtestet är rött: %', v;
  end if;
end $efter331$;
