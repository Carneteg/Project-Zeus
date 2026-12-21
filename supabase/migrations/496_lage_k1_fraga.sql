-- 496: projektkortet räknar ägarens obesvarade frågor om produktförslaget som väntande på ägaren.
-- Bakgrund (21/12, Tobias skärmbild av projektkorten): Kommunradar visade "Zeus arbetar · väntar på dig: 0" och
-- motsägelsen "markerat som väntande på dig, men inget beslut väntar". K1 (466, zeus_planvanta_466) hade 18/12 ställt
-- en fråga till ägaren i zeus_produktforslag_fraga och satt board_projects.waiting_on_owner. Planen väntar på svaret
-- (zeus_nasta_plan_hinder: "waiting_on_owner (466)"), men zeus_projektens_lage räknar bara beslutskön och ägarens
-- ärenden. Flaggan hade rätt och läget fel: projektet stod still på ägaren och korten sa att Zeus arbetade.
--
-- 496 gör ett exakt textbyte i zeus_projektens_lage(): det som väntar på ägaren tar också med projektets frågor i
-- zeus_produktforslag_fraga som saknar svar (kalla 'fraga', rubriken är frågan). Väntar något, blir läget
-- vantar_dig och nästa steg "Svara på: <frågan>" med samma regel som för beslut och ärenden. Inget annat ändras.
-- Funktionen läser bara; inga rader skrivs vid installationen. Originalkällan sparas i zeus_kalla_496 och återställs
-- av supabase/rollback/496_lage_k1_fraga.sql. Ägare, rättigheter och attribut bevaras (create or replace ur
-- pg_get_functiondef). Prov: zeus_selftest_lage_fraga_496() (8 delar) och tests/test_migration_496.py.
-- Tre självtester låser lägets källsumma i en kedja (367, och 424 och 427 som låser 367:s och 424:s). 496 byter de låsta
-- summorna mot de nya med samma källvakt och sparar källorna, så att 367, 424 och 427 förblir gröna.

do $sparr496$
begin
  if to_regprocedure('public.zeus_projektens_lage()') is null or to_regclass('public.zeus_produktforslag_fraga') is null then
    raise exception '496 kräver zeus_projektens_lage (308) och zeus_produktforslag_fraga (431)';
  end if;
  if to_regclass('public.zeus_kalla_496') is not null then
    raise exception '496: redan installerad';
  end if;
end $sparr496$;

create table public.zeus_kalla_496(fn text primary key, fore text not null, efter text not null);
alter table public.zeus_kalla_496 enable row level security;
revoke all on public.zeus_kalla_496 from public, anon, authenticated, service_role;

-- Tre självtester låser källsummor i en kedja: 367:s självtest låser zeus_projektens_lage, 424:s och 427:s låser 367:s,
-- och 427:s låser 424:s. Varje gammal summa byts mot den nya i samma ordning, med träffkontroll, och källorna sparas.
do $patch496$
declare
  fn text; fore text; efter text; gammal text; ny text;
  summor text[] := '{}';   -- par: gammal summa, ny summa, i den ordning funktionerna byts
  i int;
begin
  -- 1. Läget: obesvarade frågor om produktförslaget räknas som väntande (aliaset pf: q är en variabel i funktionen).
  fn := 'zeus_projektens_lage()';
  fore := pg_get_functiondef(('public.' || fn)::regprocedure);
  if position('zeus_produktforslag_fraga' in fore) > 0 then
    raise exception '496: läget läser redan zeus_produktforslag_fraga';
  end if;
  if cardinality(string_to_array(fore, $fore496$            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$fore496$)) <> 2 then
    raise exception '496: fel träffantal i zeus_projektens_lage()';
  end if;
  efter := replace(fore, $fore496$            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$fore496$, $efter496$            select 'fraga', pf.id, coalesce(nullif(btrim(pf.fraga), ''), 'Fråga om produktförslaget'), pf.skapad_at
              from zeus_produktforslag_fraga pf
             where pf.project_id = bp.id and pf.svar is null
            union all
            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$efter496$);
  execute efter;
  summor := summor || array[md5(fore), md5(pg_get_functiondef(('public.' || fn)::regprocedure))];
  insert into public.zeus_kalla_496 values (fn, fore, md5(pg_get_functiondef(('public.' || fn)::regprocedure)));

  -- 2–4. Självtesterna med låsta summor, i kedjans ordning.
  foreach fn in array array['zeus_selftest_stoppad_omplanering_367()', 'zeus_selftest_tekniskt_stopp_424()',
                             'zeus_selftest_omplanering_baslinje_427()'] loop
    if to_regprocedure('public.' || fn) is null then
      continue;
    end if;
    fore := pg_get_functiondef(('public.' || fn)::regprocedure);
    efter := fore;
    for i in 1..cardinality(summor) / 2 loop
      gammal := summor[2 * i - 1]; ny := summor[2 * i];
      efter := replace(efter, gammal, ny);
    end loop;
    if efter = fore then
      continue;
    end if;
    execute efter;
    summor := summor || array[md5(fore), md5(pg_get_functiondef(('public.' || fn)::regprocedure))];
    insert into public.zeus_kalla_496 values (fn, fore, md5(pg_get_functiondef(('public.' || fn)::regprocedure)));
  end loop;
  -- 367:s självtest måste ha låst läget; annars är kedjan okänd och inget ändras.
  if not exists (select 1 from public.zeus_kalla_496 x where x.fn = 'zeus_selftest_stoppad_omplanering_367()')
     and to_regprocedure('public.zeus_selftest_stoppad_omplanering_367()') is not null then
    raise exception '496: 367:s självtest låser inte lägets källa som väntat';
  end if;
end $patch496$;

create function public.zeus_selftest_lage_fraga_496()
returns table(test text, ok boolean, detalj text)
language plpgsql stable set search_path = public, pg_temp as $prov496$
declare
  k public.zeus_kalla_496;
  kalla text := pg_get_functiondef('public.zeus_projektens_lage()'::regprocedure);
  l jsonb;
begin
  select * into k from zeus_kalla_496 x where x.fn = 'zeus_projektens_lage()';
  return query select '1. Lägets källa före 496 är sparad'::text, k.fn is not null, null::text;
  return query select '2. Varje bytt funktion har kvar summan efter 496 (kedjan 367, 424, 427 är hel)'::text,
    not exists (select 1 from zeus_kalla_496 x where md5(pg_get_functiondef(('public.' || x.fn)::regprocedure)) <> x.efter),
    (select string_agg(x.fn, ', ') from zeus_kalla_496 x where md5(pg_get_functiondef(('public.' || x.fn)::regprocedure)) <> x.efter);
  return query select '3. Läget läser obesvarade frågor (alias pf)'::text,
    position('from zeus_produktforslag_fraga pf' in kalla) > 0 and position('pf.svar is null' in kalla) > 0, null::text;
  return query select '4. Läget är security definer och stable'::text,
    coalesce((select p.prosecdef and p.provolatile = 's' from pg_proc p where p.oid = 'public.zeus_projektens_lage()'::regprocedure), false),
    null::text;
  return query select '5. Textbytet är det enda som ändrats i läget'::text,
    k.fn is not null and replace(kalla, $e$            select 'fraga', pf.id, coalesce(nullif(btrim(pf.fraga), ''), 'Fråga om produktförslaget'), pf.skapad_at
              from zeus_produktforslag_fraga pf
             where pf.project_id = bp.id and pf.svar is null
            union all
$e$, '') = k.fore, null::text;
  -- 6–7: läget går att läsa (granskningen av #1709: ett alias som krockar med en variabel fällde hela läget).
  begin
    l := zeus_projektens_lage();
  exception when others then
    return query select '6. Läget går att läsa, och antal är listans längd'::text, false, left(sqlerrm, 300);
    return query select '7. Varje obesvarad fråga står som kalla fraga, ingen besvarad'::text, false, 'läget kunde inte läsas'::text;
    return;
  end;
  return query select '6. Läget går att läsa, och antal är listans längd'::text,
    not exists (select 1 from jsonb_array_elements(l) x where (x ->> 'antal_vantar')::int <> jsonb_array_length(x -> 'vantar_pa_dig')),
    null::text;
  return query select '7. Varje obesvarad fråga står som kalla fraga, ingen besvarad'::text,
    not exists (select 1 from zeus_produktforslag_fraga f join board_projects b on b.id = f.project_id and b.status <> 'dödad'
                 where f.svar is null and not exists (
                   select 1 from jsonb_array_elements(l) x, jsonb_array_elements(x -> 'vantar_pa_dig') v
                    where x ->> 'project_id' = f.project_id::text and v ->> 'kalla' = 'fraga' and v ->> 'id' = f.id::text))
    and not exists (select 1 from jsonb_array_elements(l) x, jsonb_array_elements(x -> 'vantar_pa_dig') v
                      join zeus_produktforslag_fraga f on f.id::text = v ->> 'id'
                     where v ->> 'kalla' = 'fraga' and f.svar is not null),
    (select count(*)::text || ' obesvarade frågor' from zeus_produktforslag_fraga f where f.svar is null);
  return query select '8. Självtestet och källtabellen saknar API-roll'::text,
    not has_function_privilege('authenticated', 'public.zeus_selftest_lage_fraga_496()', 'execute')
    and not has_table_privilege('authenticated', 'public.zeus_kalla_496', 'select'), null::text;
end $prov496$;
revoke all on function public.zeus_selftest_lage_fraga_496() from public, anon, authenticated, service_role;

do $slut496$
declare r record;
begin
  for r in select * from public.zeus_selftest_lage_fraga_496() loop
    if r.ok is not true then
      raise exception '496: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut496$;
