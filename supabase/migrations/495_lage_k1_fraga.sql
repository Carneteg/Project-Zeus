-- 495: projektkortet räknar ägarens obesvarade frågor om produktförslaget som väntande på ägaren.
-- Bakgrund (21/12, Tobias skärmbild av projektkorten): Kommunradar visade "Zeus arbetar · väntar på dig: 0" och
-- motsägelsen "markerat som väntande på dig, men inget beslut väntar". K1 (466, zeus_planvanta_466) hade 18/12 ställt
-- en fråga till ägaren i zeus_produktforslag_fraga och satt board_projects.waiting_on_owner. Planen väntar på svaret
-- (zeus_nasta_plan_hinder: "waiting_on_owner (466)"), men zeus_projektens_lage räknar bara beslutskön och ägarens
-- ärenden. Flaggan hade rätt och läget fel: projektet stod still på ägaren och korten sa att Zeus arbetade.
--
-- 495 gör ett exakt textbyte i zeus_projektens_lage(): det som väntar på ägaren tar också med projektets frågor i
-- zeus_produktforslag_fraga som saknar svar (kalla 'fraga', rubriken är frågan). Väntar något, blir läget
-- vantar_dig och nästa steg "Svara på: <frågan>" med samma regel som för beslut och ärenden. Inget annat ändras.
-- Funktionen läser bara; inga rader skrivs vid installationen. Originalkällan sparas i zeus_kalla_495 och återställs
-- av supabase/rollback/495_lage_k1_fraga.sql. Ägare, rättigheter och attribut bevaras (create or replace ur
-- pg_get_functiondef). Prov: zeus_selftest_lage_fraga_495() (8 delar) och tests/test_migration_495.py.
-- Tre självtester låser lägets källsumma i en kedja (367, och 424 och 427 som låser 367:s och 424:s). 495 byter de låsta
-- summorna mot de nya med samma källvakt och sparar källorna, så att 367, 424 och 427 förblir gröna.

do $sparr495$
begin
  if to_regprocedure('public.zeus_projektens_lage()') is null or to_regclass('public.zeus_produktforslag_fraga') is null then
    raise exception '495 kräver zeus_projektens_lage (308) och zeus_produktforslag_fraga (431)';
  end if;
  if to_regclass('public.zeus_kalla_495') is not null then
    raise exception '495: redan installerad';
  end if;
end $sparr495$;

create table public.zeus_kalla_495(fn text primary key, fore text not null, efter text not null);
alter table public.zeus_kalla_495 enable row level security;
revoke all on public.zeus_kalla_495 from public, anon, authenticated, service_role;

-- Tre självtester låser källsummor i en kedja: 367:s självtest låser zeus_projektens_lage, 424:s och 427:s låser 367:s,
-- och 427:s låser 424:s. Varje gammal summa byts mot den nya i samma ordning, med träffkontroll, och källorna sparas.
do $patch495$
declare
  fn text; fore text; efter text; gammal text; ny text;
  summor text[] := '{}';   -- par: gammal summa, ny summa, i den ordning funktionerna byts
  i int;
begin
  -- 1. Läget: obesvarade frågor om produktförslaget räknas som väntande (aliaset pf: q är en variabel i funktionen).
  fn := 'zeus_projektens_lage()';
  fore := pg_get_functiondef(('public.' || fn)::regprocedure);
  if position('zeus_produktforslag_fraga' in fore) > 0 then
    raise exception '495: läget läser redan zeus_produktforslag_fraga';
  end if;
  if cardinality(string_to_array(fore, $fore495$            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$fore495$)) <> 2 then
    raise exception '495: fel träffantal i zeus_projektens_lage()';
  end if;
  efter := replace(fore, $fore495$            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$fore495$, $efter495$            select 'fraga', pf.id, coalesce(nullif(btrim(pf.fraga), ''), 'Fråga om produktförslaget'), pf.skapad_at
              from zeus_produktforslag_fraga pf
             where pf.project_id = bp.id and pf.svar is null
            union all
            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$efter495$);
  execute efter;
  summor := summor || array[md5(fore), md5(pg_get_functiondef(('public.' || fn)::regprocedure))];
  insert into public.zeus_kalla_495 values (fn, fore, md5(pg_get_functiondef(('public.' || fn)::regprocedure)));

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
    insert into public.zeus_kalla_495 values (fn, fore, md5(pg_get_functiondef(('public.' || fn)::regprocedure)));
  end loop;
  -- 367:s självtest måste ha låst läget; annars är kedjan okänd och inget ändras.
  if not exists (select 1 from public.zeus_kalla_495 x where x.fn = 'zeus_selftest_stoppad_omplanering_367()')
     and to_regprocedure('public.zeus_selftest_stoppad_omplanering_367()') is not null then
    raise exception '495: 367:s självtest låser inte lägets källa som väntat';
  end if;
end $patch495$;

create function public.zeus_selftest_lage_fraga_495()
returns jsonb
language plpgsql stable set search_path = public, pg_temp as $prov495$
declare
  k public.zeus_kalla_495;
  kalla text := pg_get_functiondef('public.zeus_projektens_lage()'::regprocedure);
  ok int := 0;
begin
  select * into k from zeus_kalla_495 where fn = 'zeus_projektens_lage()';
  if k.fn is null then raise exception '495 prov 1: källan saknas'; end if;
  ok := ok + 1;
  if md5(kalla) <> k.efter then raise exception '495 prov 2: zeus_projektens_lage har ändrats efter 495'; end if;
  ok := ok + 1;
  if position('from zeus_produktforslag_fraga pf' in kalla) = 0 or position('pf.svar is null' in kalla) = 0 then
    raise exception '495 prov 3: läget läser inte obesvarade frågor';
  end if;
  ok := ok + 1;
  if (select p.prosecdef and p.provolatile = 's' from pg_proc p where p.oid = 'public.zeus_projektens_lage()'::regprocedure)
     is not true then
    raise exception '495 prov 4: läget ska vara security definer och stable';
  end if;
  ok := ok + 1;
  if replace(kalla, $e$            select 'fraga', pf.id, coalesce(nullif(btrim(pf.fraga), ''), 'Fråga om produktförslaget'), pf.skapad_at
              from zeus_produktforslag_fraga pf
             where pf.project_id = bp.id and pf.svar is null
            union all
$e$, '') <> k.fore then
    raise exception '495 prov 5: textbytet är inte det enda som ändrats';
  end if;
  ok := ok + 1;
  -- 6. Varje bytt funktion har kvar den summa 495 sparade (ingen senare ändring, kedjan är hel).
  if exists (select 1 from zeus_kalla_495 x where md5(pg_get_functiondef(('public.' || x.fn)::regprocedure)) <> x.efter) then
    raise exception '495 prov 6: en bytt funktion har ändrats efter 495';
  end if;
  ok := ok + 1;
  -- 7. Läget går att läsa, och varje projekts antal är lika med listans längd (granskningen av #1709: ett alias som
  --    krockar med en variabel i funktionen fäller hela läget).
  if exists (select 1 from jsonb_array_elements(zeus_projektens_lage()) x
              where (x ->> 'antal_vantar')::int <> jsonb_array_length(x -> 'vantar_pa_dig')) then
    raise exception '495 prov 7: antal och lista skiljer sig';
  end if;
  ok := ok + 1;
  -- 8. Varje obesvarad fråga står i sitt projekts lista som kalla fraga, och ingen besvarad fråga gör det.
  if exists (select 1 from zeus_produktforslag_fraga f join board_projects b on b.id = f.project_id and b.status <> 'dödad'
              where f.svar is null and not exists (
                select 1 from jsonb_array_elements(zeus_projektens_lage()) x, jsonb_array_elements(x -> 'vantar_pa_dig') v
                 where x ->> 'project_id' = f.project_id::text and v ->> 'kalla' = 'fraga' and v ->> 'id' = f.id::text))
     or exists (select 1 from jsonb_array_elements(zeus_projektens_lage()) x, jsonb_array_elements(x -> 'vantar_pa_dig') v
                 join zeus_produktforslag_fraga f on f.id::text = v ->> 'id'
                where v ->> 'kalla' = 'fraga' and f.svar is not null) then
    raise exception '495 prov 8: frågorna i läget stämmer inte med zeus_produktforslag_fraga';
  end if;
  ok := ok + 1;
  return jsonb_build_object('prov', 'zeus_selftest_lage_fraga_495', 'godkanda', ok, 'av', 8);
end $prov495$;
revoke all on function public.zeus_selftest_lage_fraga_495() from public, anon, authenticated, service_role;

select public.zeus_selftest_lage_fraga_495();
