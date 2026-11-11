-- 292: avslutat är inte godkänt (ägarbeslut Tobias 2026-11-11; granskningen B15, åtgärdsplanen Ä5).
-- Kräver 085 (zeus_granskningar), 185 (zeus_byggorder) och 203 (zeus_forsok). Bara läsning: två vyer, en ren
-- klassningsfunktion och ett självtest. Inga tabeller, spärrar, tak, behörigheter eller larm ändras.
--
-- Varför: ett uppdrag blir `completed` när körningen tar slut, oavsett vad granskningen sade. Granskningen
-- 2026-11-11 hittade 262 avslutade uppdrag, varav 22 bar ett underkännande eller ett stopp. Räknar man avslutade
-- uppdrag mäter man aktivitet, inte levererat resultat.
--
-- Vad: zeus_uppdrag_utfall ger en rad per avslutat uppdrag med ett utfall som läses ur beviset, skilt från
-- körningens status. Mönstret (utfallsklasser ur bevis, inte ur körstatus) är hämtat från paperclip,
-- server/src/services/run-liveness.ts (MIT, commit 4529dfb77f2fe2716be18c7e49d8b0f10f775e64); koden är Zeus egen.
--
--   godkand     beviset säger godkänt
--   underkand   beviset säger underkänt (eller ett försök som slutade i fel)
--   stoppad     ordern stoppades
--   ej_bedomd   inget omdöme finns, eller ordern är inte färdigbedömd. Det är inte ett godkännande.
--
-- Beviset läses i den här ordningen, och det första som finns avgör:
--   1. uppdragets senaste byggorder (zeus_byggorder.status). Ordern är Zeus slutliga beslut om en byggdel.
--   2. uppdragets senaste granskning (zeus_granskningar.godkand).
--   3. uppdragets senaste försök (zeus_forsok.resultat).
-- Testuppdrag (done_test) räknas inte.
--
-- Återställning: drop view zeus_leveranser_summering; drop view zeus_uppdrag_utfall;
-- drop function zeus_uppdrag_utfall_klass(text, boolean, text); drop function zeus_selftest_uppdrag_utfall_292().

do $ordning292$ begin
  if to_regclass('zeus_granskningar') is null or to_regclass('zeus_byggorder') is null
     or to_regclass('zeus_forsok') is null then
    raise exception '292 kräver 085, 185 och 203';
  end if;
end $ordning292$;

-- Ren klassning: samma tre bevis in ger alltid samma utfall ut. null betyder att beviset saknas.
create or replace function zeus_uppdrag_utfall_klass(p_order_status text, p_granskning_godkand boolean,
                                                     p_forsok_resultat text)
returns table (utfall text, kalla text)
language sql immutable set search_path = public as $$
  select case
           when p_order_status = 'godkand' then 'godkand'
           when p_order_status = 'underkand' then 'underkand'
           when p_order_status = 'stoppad' then 'stoppad'
           when p_order_status is not null then 'ej_bedomd'   -- planerad, byggs, granskas: inte färdigbedömd
           when p_granskning_godkand is true then 'godkand'
           when p_granskning_godkand is false then 'underkand'
           when p_forsok_resultat = 'godkand' then 'godkand'
           when p_forsok_resultat in ('underkand', 'fel') then 'underkand'
           when p_forsok_resultat = 'stoppad' then 'stoppad'
           else 'ej_bedomd'
         end,
         case
           when p_order_status is not null then 'byggorder'
           when p_granskning_godkand is not null then 'granskning'
           when p_forsok_resultat in ('godkand', 'underkand', 'fel', 'stoppad') then 'forsok'
           else null
         end
$$;
revoke all on function zeus_uppdrag_utfall_klass(text, boolean, text) from public, anon;
grant execute on function zeus_uppdrag_utfall_klass(text, boolean, text) to authenticated, service_role;

create or replace view zeus_uppdrag_utfall with (security_invoker = true) as
select t.id as task_id, t.workspace_id, t.projekt_typ, t.completed_at, k.utfall, k.kalla
  from agent_tasks t
  left join lateral (select o.status from zeus_byggorder o where o.task_id = t.id
                      order by o.uppdaterad_at desc, o.created_at desc, o.id limit 1) o on true
  left join lateral (select g.godkand from zeus_granskningar g where g.task_id = t.id
                      order by g.created_at desc, g.id limit 1) g on true
  left join lateral (select f.resultat from zeus_forsok f where f.task_id = t.id
                      order by f.skapad_at desc, f.id desc limit 1) f on true
  cross join lateral zeus_uppdrag_utfall_klass(o.status, g.godkand, f.resultat) k
 where t.status = 'completed'
   and (public.is_admin() or zeus_request_role() in ('service_role', ''));
revoke all on zeus_uppdrag_utfall from public, anon, authenticated, service_role;
grant select on zeus_uppdrag_utfall to authenticated, service_role;

-- En rad per arbetsyta: hur många avslutade uppdrag som faktiskt är godkända.
create or replace view zeus_leveranser_summering with (security_invoker = true) as
select u.workspace_id,
       count(*)::int as avslutade,
       count(*) filter (where u.utfall = 'godkand')::int as godkanda,
       count(*) filter (where u.utfall = 'underkand')::int as underkanda,
       count(*) filter (where u.utfall = 'stoppad')::int as stoppade,
       count(*) filter (where u.utfall = 'ej_bedomd')::int as ej_bedomda,
       max(u.completed_at) filter (where u.utfall = 'godkand') as senaste_godkanda_at
  from zeus_uppdrag_utfall u
 group by u.workspace_id;
revoke all on zeus_leveranser_summering from public, anon, authenticated, service_role;
grant select on zeus_leveranser_summering to authenticated, service_role;

-- ================================================================ självtest
-- Läser bara. Klassningen prövas uttömmande som ren funktion; vyerna prövas mot databasen som den är.
create or replace function zeus_selftest_uppdrag_utfall_292()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_fel text;
  n_avslutade bigint;
  n_vy bigint;
  n_summa bigint;
begin
  -- 1. Ordern avgör, också när granskning och försök säger något annat.
  select string_agg(format('%s/%s/%s gav %s', s.o, s.g, s.f, k.utfall), '; ') into v_fel
    from (values ('godkand', false, 'underkand', 'godkand'), ('underkand', true, 'godkand', 'underkand'),
                 ('stoppad', true, 'godkand', 'stoppad'), ('planerad', true, 'godkand', 'ej_bedomd'),
                 ('byggs', true, 'godkand', 'ej_bedomd'), ('granskas', true, 'godkand', 'ej_bedomd'))
         as s(o, g, f, vantat)
    cross join lateral zeus_uppdrag_utfall_klass(s.o, s.g, s.f) k
   where k.utfall is distinct from s.vantat or k.kalla is distinct from 'byggorder';
  return query select '1. byggordern avgör före granskning och försök'::text, v_fel is null, coalesce(v_fel, 'ok');

  -- 2. Utan order avgör granskningen, sedan försöket.
  select string_agg(format('%s/%s gav %s (%s)', s.g, s.f, k.utfall, k.kalla), '; ') into v_fel
    from (values (true, 'underkand', 'godkand', 'granskning'), (false, 'godkand', 'underkand', 'granskning'),
                 (null::boolean, 'godkand', 'godkand', 'forsok'), (null, 'underkand', 'underkand', 'forsok'),
                 (null, 'fel', 'underkand', 'forsok'), (null, 'stoppad', 'stoppad', 'forsok'))
         as s(g, f, vantat, kalla)
    cross join lateral zeus_uppdrag_utfall_klass(null, s.g, s.f) k
   where k.utfall is distinct from s.vantat or k.kalla is distinct from s.kalla;
  return query select '2. utan order avgör granskningen, därefter försöket'::text, v_fel is null, coalesce(v_fel, 'ok');

  -- 3. Inget bevis är inte ett godkännande.
  return query
    select '3. utan bevis är uppdraget ej bedömt, aldrig godkänt'::text,
           k.utfall = 'ej_bedomd' and k.kalla is null, format('%s (%s)', k.utfall, coalesce(k.kalla, 'ingen källa'))
      from zeus_uppdrag_utfall_klass(null, null, null) k;

  -- 4. Varje utfall är en av de fyra klasserna, för alla kombinationer av tillåtna värden.
  select string_agg(distinct k.utfall, ', ') into v_fel
    from unnest(array[null, 'planerad', 'byggs', 'granskas', 'godkand', 'underkand', 'stoppad']) o
    cross join unnest(array[null, true, false]) g
    cross join unnest(array[null, 'godkand', 'underkand', 'fel', 'stoppad']) f
    cross join lateral zeus_uppdrag_utfall_klass(o, g, f) k
   where k.utfall not in ('godkand', 'underkand', 'stoppad', 'ej_bedomd') or k.utfall is null;
  return query select '4. klassningen ger bara de fyra utfallen'::text, v_fel is null, coalesce(v_fel, 'ok');

  -- 5. Vyn har exakt en rad per avslutat uppdrag, och summeringen räknar samma rader.
  perform set_config('request.jwt.claims', '', true);
  select count(*) into n_avslutade from agent_tasks where status = 'completed';
  select count(*), count(distinct task_id) into n_vy, n_summa from zeus_uppdrag_utfall;
  return query select '5. en rad per avslutat uppdrag (testuppdrag räknas inte)'::text,
                      n_vy = n_avslutade and n_summa = n_avslutade,
                      format('%s avslutade, %s rader, %s olika uppdrag', n_avslutade, n_vy, n_summa);
  select coalesce(sum(avslutade), 0), coalesce(sum(godkanda + underkanda + stoppade + ej_bedomda), 0)
    into n_vy, n_summa from zeus_leveranser_summering;
  return query select '6. summeringen går jämnt upp med de fyra utfallen'::text,
                      n_vy = n_avslutade and n_summa = n_avslutade,
                      format('%s avslutade, %s i summeringen, %s fördelade', n_avslutade, n_vy, n_summa);

  -- 7. Rättigheter: vyerna läses av inloggad ägare och databasen, aldrig anonymt.
  return query
    select '7. rättigheter: ingen anonym läsning'::text,
           not has_table_privilege('anon', 'zeus_uppdrag_utfall', 'select')
           and not has_table_privilege('anon', 'zeus_leveranser_summering', 'select')
           and has_table_privilege('authenticated', 'zeus_uppdrag_utfall', 'select')
           and has_table_privilege('authenticated', 'zeus_leveranser_summering', 'select')
           and not has_function_privilege('anon', 'zeus_uppdrag_utfall_klass(text, boolean, text)', 'execute'),
           'ok'::text;
end $$;
revoke all on function zeus_selftest_uppdrag_utfall_292() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_uppdrag_utfall_292() to service_role;
