-- 499: beslutskön tar med produktförslag som väntar på ägaren.
-- Bakgrund (Tobias 2026-12-22, ja till att det som väntar på honom samlas under Beslut): ett produktförslag (431)
-- som väntar på svar stod bara på projektets egen sida. Kommandobryggan visar sedan #1726 förslagen under Beslut, men
-- antalet på Idag (420) och projektens läge (308) räknar vyn zeus_beslutsko, där förslagen saknades.
--
-- 499 lägger en gren sist i zeus_beslutsko: kalla produktforslag, en rad per förslag med status forslag i ett projekt
-- som är igång (status aktiv och fas varken Pausat eller Avvecklat, samma urval som fibIgang i 67b-forslag-i-beslut.js).
-- Svaret går som förut via zeus_produktforslag_svara. De befintliga grenarna tas ordagrant ur vyns källa.
-- Vyn är security_invoker och läses av ägaren (authenticated, RLS) och av funktioner med postgres rättigheter. Båda
-- läser redan zeus_produktforslag (431), så inga rättigheter ändras. service_role kan inte läsa vyn i dag heller
-- (zeus_leveranssteg_status). Inga rader ändras.
-- Kräver att klienten i #1726 är ute: äldre klienter godtar inte den nya kallan.
-- Återställning: supabase/rollback/499_beslutsko_forslag.sql. Prov: zeus_selftest_beslutsko_forslag_499() (6 delar),
-- tests/db/beslutsko_forslag_499.sql och tests/test_migration_499.py.

do $vy499$
declare fore text;
begin
  if to_regclass('public.zeus_beslutsko') is null or to_regclass('public.zeus_produktforslag') is null then
    raise exception '499 kräver zeus_beslutsko (192) och zeus_produktforslag (431)';
  end if;
  fore := rtrim(pg_get_viewdef('public.zeus_beslutsko'::regclass), '; ' || chr(10));
  if position('zeus_produktforslag' in fore) > 0 then
    raise exception '499: beslutskön läser redan produktförslagen';
  end if;
  execute 'create or replace view public.zeus_beslutsko with (security_invoker = true) as ' || fore || $gren499$
union all
select 'produktforslag'::text, f.id, 'projekt'::text, f.project_id, bp.name, 'Produktförslag version '::text || f.version,
       f.vad, 'normal'::text, null::timestamptz, f.kostnad_sek, f.skapad_at, 'zeus_produktforslag_svara'::text
  from public.zeus_produktforslag f
  join public.board_projects bp on bp.id = f.project_id
 where f.status = 'forslag' and bp.status = 'aktiv'
   and coalesce(bp.phase, '') not in ('Pausat', 'Avvecklat')$gren499$;
end $vy499$;

create function public.zeus_selftest_beslutsko_forslag_499()
returns table(test text, ok boolean, detalj text)
language plpgsql stable set search_path = public, pg_temp as $prov499$
declare fel text;
begin
  return query select '1. Vyn är security_invoker'::text,
    coalesce((select c.reloptions @> array['security_invoker=true'] from pg_class c
               where c.oid = 'public.zeus_beslutsko'::regclass), false), null::text;
  return query select '2. Ägaren läser vyn och förslagen, anon ingetdera'::text,
    has_table_privilege('authenticated', 'public.zeus_beslutsko', 'select')
    and has_table_privilege('authenticated', 'public.zeus_produktforslag', 'select')
    and not has_table_privilege('anon', 'public.zeus_beslutsko', 'select')
    and not has_table_privilege('anon', 'public.zeus_produktforslag', 'select'), null::text;
  return query select '3. Ingen API-roll skriver förslagen'::text,
    not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r, unnest(array['insert', 'update', 'delete']) x
                 where has_table_privilege(r, 'public.zeus_produktforslag', x)), null::text;
  select string_agg(f.id::text, ', ') into fel
    from zeus_produktforslag f join board_projects b on b.id = f.project_id
   where f.status = 'forslag' and b.status = 'aktiv' and coalesce(b.phase, '') not in ('Pausat', 'Avvecklat')
     and (select count(*) from zeus_beslutsko k where k.kalla = 'produktforslag' and k.id = f.id) <> 1;
  return query select '4. Varje förslag som väntar i ett projekt som är igång står i kön exakt en gång'::text, fel is null, fel;
  select string_agg(k.id::text, ', ') into fel
    from zeus_beslutsko k
   where k.kalla = 'produktforslag'
     and not exists (select 1 from zeus_produktforslag f join board_projects b on b.id = f.project_id
                      where f.id = k.id and f.project_id = k.project_id and f.status = 'forslag' and b.status = 'aktiv'
                        and coalesce(b.phase, '') not in ('Pausat', 'Avvecklat')
                        and k.beskrivning = f.vad and k.belopp_sek is not distinct from f.kostnad_sek
                        and k.niva = 'projekt' and k.svar = 'zeus_produktforslag_svara');
  return query select '5. Inget annat förslag står i kön, och raden bär förslagets innehåll'::text, fel is null, fel;
  return query select '6. Självtestet saknar API-roll'::text,
    not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r
                 where has_function_privilege(r, 'public.zeus_selftest_beslutsko_forslag_499()', 'execute')), null::text;
end $prov499$;
revoke all on function public.zeus_selftest_beslutsko_forslag_499() from public, anon, authenticated, service_role;

do $slut499$
declare r record;
begin
  for r in select * from public.zeus_selftest_beslutsko_forslag_499() loop
    if r.ok is not true then
      raise exception '499: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut499$;
