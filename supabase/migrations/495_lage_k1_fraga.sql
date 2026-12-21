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
-- pg_get_functiondef). Prov: zeus_selftest_lage_fraga_495() och tests/test_migration_495.py.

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

do $patch495$
declare
  ursprung text := pg_get_functiondef('public.zeus_projektens_lage()'::regprocedure);
  ny text;
begin
  if position('zeus_produktforslag_fraga' in ursprung) > 0 then
    raise exception '495: läget läser redan zeus_produktforslag_fraga';
  end if;
  if cardinality(string_to_array(ursprung, $fore495$            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$fore495$)) <> 2 then
    raise exception '495: fel träffantal i zeus_projektens_lage()';
  end if;
  ny := replace(ursprung, $fore495$            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$fore495$, $efter495$            select 'fraga', q.id, coalesce(nullif(btrim(q.fraga), ''), 'Fråga om produktförslaget'), q.skapad_at
              from zeus_produktforslag_fraga q
             where q.project_id = bp.id and q.svar is null
            union all
            select 'arende', a.id, a.rubrik, a.skapad_at from zeus_arende a$efter495$);
  execute ny;
  insert into public.zeus_kalla_495
    values ('zeus_projektens_lage()', ursprung, md5(pg_get_functiondef('public.zeus_projektens_lage()'::regprocedure)));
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
  if position('from zeus_produktforslag_fraga q' in kalla) = 0 or position('q.svar is null' in kalla) = 0 then
    raise exception '495 prov 3: läget läser inte obesvarade frågor';
  end if;
  ok := ok + 1;
  if (select p.prosecdef and p.provolatile = 's' from pg_proc p where p.oid = 'public.zeus_projektens_lage()'::regprocedure)
     is not true then
    raise exception '495 prov 4: läget ska vara security definer och stable';
  end if;
  ok := ok + 1;
  if replace(kalla, $e$            select 'fraga', q.id, coalesce(nullif(btrim(q.fraga), ''), 'Fråga om produktförslaget'), q.skapad_at
              from zeus_produktforslag_fraga q
             where q.project_id = bp.id and q.svar is null
            union all
$e$, '') <> k.fore then
    raise exception '495 prov 5: textbytet är inte det enda som ändrats';
  end if;
  ok := ok + 1;
  return jsonb_build_object('prov', 'zeus_selftest_lage_fraga_495', 'godkanda', ok, 'av', 5);
end $prov495$;
revoke all on function public.zeus_selftest_lage_fraga_495() from public, anon, authenticated, service_role;

select public.zeus_selftest_lage_fraga_495();
