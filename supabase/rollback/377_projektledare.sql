-- Återställning av 377 (projektledaren i skuggläge). Körs med psql -1.
-- Ger exakt före-läget för schemat: triggern zeus_projektledare_ur_uppdrag på agent_tasks, tabellerna
-- zeus_projektledare_beslut (med index, policy, spärr och trigger), zeus_projektledare_atgarder (med policy) och
-- zeus_rollmandat (med policy och spärrens två triggrar), och 377:s nio funktioner tas bort, och inställningen projektledare.kr_per_dygn tas bort. 377 ersatte ingen funktion och ändrade
-- inga rättigheter på befintliga objekt, så inget återskapas. Bevis: tests/db/projektledare_377.sh jämför
-- schemaavtrycket (pg_dump --schema-only) före 377 och efter återställningen.
--   zeus_projektledare_beslut_guard()                         ea96ff044438e592a9a079a4368108d1 -> finns inte
--   zeus_projektledare_kvar(uuid)                             167b9b1690b37572800e7489accb7e94 -> finns inte
--   zeus_projektledare_mal(uuid,text,jsonb)                   0b2b74cbfead97c58dff0faf6a18896f -> finns inte
--   zeus_projektledare_vack(uuid,text,jsonb)                  8f0bc0b5a41bc9415b39889b1c76e01d -> finns inte
--   zeus_projektledare_kontroll(uuid,jsonb,timestamptz)       6f776002594708337ac52d7d7d1dcba8 -> finns inte
--   zeus_projektledare_ur_uppdrag()                           62ed8a55fa8e9a076ee0a3ea8244ad1c -> finns inte
--   zeus_selftest_projektledare_377()                         4746d04c889fe0b2a9a45186e031fb45 -> finns inte
--   zeus_rollmandat_guard()                                   e3c4be85ca5a9103dba2094e02e844e6 -> finns inte
--   zeus_rollmandat_tillater(text,text)                       38fa66ba235d9b9d14e3ba26805a7825 -> finns inte
-- Rollernas mandat försvinner med zeus_rollmandat. Återställ 378 först om den är i drift: 378 lägger QA:s rad där.
-- Data: besluten i zeus_projektledare_beslut försvinner med tabellen (läs ut dem med SELECT före återställningen om de
-- ska sparas). Projektledaruppdragen i agent_tasks och deras händelser i agent_events (projektledare_vackt,
-- projektledare_vantar, projektledare_beslut, projektledare_fel) står kvar; ett sådant uppdrag som blir klart efter
-- återställningen ger inget beslut. Inställningsloggen (zeus_installning_logg) får en rad om borttagningen.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kalla377r$
declare
  r record;
  v regclass;
  andra boolean := false;
begin
  for r in select * from (values
      ('public.zeus_projektledare_beslut_guard()', 'ea96ff044438e592a9a079a4368108d1'),
      ('public.zeus_projektledare_kvar(uuid)', '167b9b1690b37572800e7489accb7e94'),
      ('public.zeus_projektledare_mal(uuid,text,jsonb)', '0b2b74cbfead97c58dff0faf6a18896f'),
      ('public.zeus_projektledare_vack(uuid,text,jsonb)', '8f0bc0b5a41bc9415b39889b1c76e01d'),
      ('public.zeus_projektledare_kontroll(uuid,jsonb,timestamptz)', '6f776002594708337ac52d7d7d1dcba8'),
      ('public.zeus_projektledare_ur_uppdrag()', '62ed8a55fa8e9a076ee0a3ea8244ad1c'),
      ('public.zeus_selftest_projektledare_377()', '4746d04c889fe0b2a9a45186e031fb45'),
      ('public.zeus_rollmandat_guard()', 'e3c4be85ca5a9103dba2094e02e844e6'),
      ('public.zeus_rollmandat_tillater(text,text)', '38fa66ba235d9b9d14e3ba26805a7825')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.efter then
      raise exception 'zeus_spärr: återställning 377: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
  for v in select x from unnest(array[to_regclass('public.zeus_projektledare_beslut'),
                                      to_regclass('public.zeus_projektledare_atgarder'),
                                      to_regclass('public.zeus_rollmandat')]) x where x is not null loop
    if exists (select 1 from pg_depend d join pg_rewrite w on w.oid = d.objid
                where d.refobjid = v and d.classid = 'pg_rewrite'::regclass and w.ev_class <> v) then
      raise exception 'zeus_spärr: återställning 377: en vy läser %. Ingenting ändrat.', v;
    end if;
  end loop;
  if to_regclass('public.zeus_rollmandat') is not null then
    execute 'select exists (select 1 from public.zeus_rollmandat where roll <> ''projektledare'')' into andra;
  end if;
  if andra then
    raise exception 'zeus_spärr: återställning 377: zeus_rollmandat har rader för andra roller (återställ 378 först). Ingenting ändrat.';
  end if;
end $kalla377r$;

-- ================================================================ bort
drop trigger if exists zeus_projektledare_ur_uppdrag on public.agent_tasks;
drop function if exists public.zeus_selftest_projektledare_377();
drop function if exists public.zeus_projektledare_ur_uppdrag();
drop function if exists public.zeus_projektledare_vack(uuid, text, jsonb);
drop function if exists public.zeus_projektledare_mal(uuid, text, jsonb);
drop function if exists public.zeus_projektledare_kontroll(uuid, jsonb, timestamptz);
drop function if exists public.zeus_projektledare_kvar(uuid);
drop table if exists public.zeus_projektledare_beslut;
drop table if exists public.zeus_projektledare_atgarder;
drop function if exists public.zeus_projektledare_beslut_guard();
drop table if exists public.zeus_rollmandat;
drop function if exists public.zeus_rollmandat_tillater(text, text);
drop function if exists public.zeus_rollmandat_guard();
delete from public.zeus_installningar where nyckel = 'projektledare.kr_per_dygn';
