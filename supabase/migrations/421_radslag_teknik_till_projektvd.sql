-- 421: en oenighet i rådslaget (416) i en fråga som inte är en affärsfråga går till samma projekts projekt-vd, inte
-- till ägaren.
-- Bakgrund: 416 lade ett ägarkort för varje oenighet, också i kategorierna teknik, innehall, kvalitet och support
-- (zeus_radslag_avgor_416; 416:s självtest del 5 krävde det för en oenig teknikfråga). Det strider mot den gällande
-- ordningen att tekniska hinder aldrig går till Tobias (AGENTS.md, OPERATIVT-MANDAT.md: tekniskt hinder → projekt-vd →
-- Zeus). Tobias status 2026-12-07 (via samordnaren): "Före drift behöver vi också rätta att en teknisk oenighet i 416
-- kan hamna hos dig."
--
-- Vad 421 gör (exakt textersättning, källkontroll före och efter):
--   1. zeus_radslag_avgor_416(uuid): två giltiga svar med olika val, en kategori som inte är en affärsfråga (pris,
--      kanal, kund, pengar, juridik, publicering) och en handling inom projektledarens rollmandat (eller ingen handling)
--      ger status ofullstandigt utan resultat och ett ärende hos samma projekts projekt-vd (zeus_arende, klass arbete,
--      kalla radslag, signatur radslag:<id>, ansvarig zeus, project_id = rådslagets) med båda linjerna och
--      motiveringarna. Inget ägarkort, ingen åtgärd verkställs. Källan läser utfallet som förut: 417:s support lämnar
--      då frågan till projekt-vd utan svar till testpersonen (zeus_support_till_projektvd_417).
--      Oförändrat: eniga inom mandatet ger enig; en affärsfråga (enig eller oenig) och en handling utanför mandatet ger
--      ägarkortet; ett nekat eller misslyckat svar ger ofullstandigt med ärende hos zeus.
--      md5(pg_get_functiondef) 8fae86caf01cd3d37408fd0450918946 -> 0418f546f9275fbd73b3974b9461dccc.
--   2. zeus_selftest_radslag_416(): del 5 och 6 prövade ägarkortet med en oenig teknikfråga; de prövar nu samma sak
--      med en oenig affärsfråga (kanal). md5 2fc2def79e5317473daeac694cb4e2b9 -> 3752d42ab377740ca0eb59884892fc57.
--   3. Nytt självtest zeus_selftest_radslag_teknik_421() (3 delar): källorna, rättigheterna och 416:s självtest 6/6.
-- Ägare, ACL, security och search_path oförändrade. Inga nya rättigheter, ingen ny tabell, inga rader.
-- Kräver 416 (driftordning 416, 421, 417; 417 kräver bara 416 och fungerar med båda).
-- Prov: tests/db/radslag_teknik_421.sh och .sql, tests/test_migration_421.py.
-- Återställning: supabase/rollback/421_radslag_teknik_till_projektvd.sql (416:s två källor ordagrant, självtestet
-- bort). Återställ 421 före 416.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll421$
declare
  r record;
begin
  if to_regprocedure('public.zeus_selftest_radslag_teknik_421()') is not null then
    raise exception 'zeus_spärr: 421: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.zeus_radslag') is null or to_regprocedure('public.zeus_radslag_avgor_416(uuid)') is null
     or to_regprocedure('public.zeus_selftest_radslag_416()') is null or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null then
    raise exception 'zeus_spärr: 421 kräver 416 (rådslaget) och 253 (ärendena). Ingenting ändrat.';
  end if;
  for r in select * from (values ('public.zeus_radslag_avgor_416(uuid)', '8fae86caf01cd3d37408fd0450918946'),
                                 ('public.zeus_selftest_radslag_416()', '2fc2def79e5317473daeac694cb4e2b9')) v(fn, md5) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.md5 then
      raise exception 'zeus_spärr: 421: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || p.prosecdef::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn)) is distinct from '{postgres=X/postgres}|true|search_path=public, pg_temp' then
      raise exception 'zeus_spärr: 421: oväntad ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kontroll421$;

-- ================================================================ 1. avgörandet
do $avgor421$
declare
  f constant regprocedure := 'public.zeus_radslag_avgor_416(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$  elsif ka ->> 'val' = kb ->> 'val' and not v_affar and v_mandat then
    v_status := 'enig';
    v_res := ka ->> 'val';
  else
$g$;
  s_ny constant text := $n$  elsif ka ->> 'val' = kb ->> 'val' and not v_affar and v_mandat then
    v_status := 'enig';
    v_res := ka ->> 'val';
  elsif not v_affar and v_mandat then
    -- 421: oeniga i en fråga som inte är en affärsfråga, inom mandatet: samma projekts projekt-vd avgör, inte ägaren.
    v_status := 'ofullstandigt';
    v_orsaker := v_orsaker || ('oeniga: A valde ' || (ka ->> 'val') || ', B valde ' || (kb ->> 'val'));
    select x ->> 'text' into v_alt_a from jsonb_array_elements(r.alternativ) x where x ->> 'id' = ka ->> 'val';
    select x ->> 'text' into v_alt_b from jsonb_array_elements(r.alternativ) x where x ->> 'id' = kb ->> 'val';
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'radslag', 'signatur', 'radslag:' || r.id,
      'rubrik', left('Rådslaget är oenigt (' || r.kategori || '): ' || (r.fraga ->> 'rubrik'), 200),
      'beskrivning', left((r.fraga ->> 'beskrivning') || E'\n\nLinje A (' || r.familjer[1] || '): ' || coalesce(v_alt_a, '-')
                          || E'\nA motiverar: ' || coalesce(zeus_roll_svar_415(ta.id) -> 'svar' ->> 'motivering', '-')
                          || E'\nLinje B (' || r.familjer[2] || '): ' || coalesce(v_alt_b, '-')
                          || E'\nB motiverar: ' || coalesce(zeus_roll_svar_415(tb.id) -> 'svar' ->> 'motivering', '-'), 4000),
      'ansvarig', 'zeus',
      'nasta_atgard', 'Projekt-vd avgör frågan inom projektets mandat; det är ingen ägarfråga. Rådslaget verkställer inget.',
      'project_id', r.project_id, 'task_id', r.task_a,
      'underlag', jsonb_build_object('radslag', r.id, 'kategori', r.kategori, 'val_a', ka ->> 'val', 'val_b', kb ->> 'val',
                                     'orsaker', to_jsonb(v_orsaker))));
  else
$n$;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '421: avgörandets gren för eniga finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
end $avgor421$;

-- ================================================================ 2. 416:s självtest prövar ägarkortet med en affärsfråga
do $sjalvtest421$
declare
  f constant regprocedure := 'public.zeus_selftest_radslag_416()'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$zeus_radslag_starta(pid, 'teknik', fr, alt, 'zeus', 'selftest:2', null)$g$;
  s_ny constant text := $n$zeus_radslag_starta(pid, 'kanal', fr, alt, 'zeus', 'selftest:2', null)$n$;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '421: självtestets oeniga teknikfråga finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
end $sjalvtest421$;

-- ================================================================ 3. självtestet
create function public.zeus_selftest_radslag_teknik_421()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v text;
  st record;
begin
  test := '1. källorna: avgörandet har 421:s gren för oeniga utanför affärsfrågor, och 416:s självtest prövar ägarkortet med kanal';
  v := pg_get_functiondef('public.zeus_radslag_avgor_416(uuid)'::regprocedure);
  ok := position('  elsif not v_affar and v_mandat then' in v) > 0
        and position('Projekt-vd avgör frågan inom projektets mandat' in v) > 0
        and position($q$zeus_radslag_starta(pid, 'kanal', fr, alt, 'zeus', 'selftest:2', null)$q$
                     in pg_get_functiondef('public.zeus_selftest_radslag_416()'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else 'källan saknar 421:s ändring' end;
  return next;

  test := '2. rättigheterna: avgörandet, 416:s och 421:s självtest kan inte köras av en API-roll och är security definer';
  ok := not exists (
    select 1 from unnest(array['public.zeus_radslag_avgor_416(uuid)', 'public.zeus_selftest_radslag_416()',
                               'public.zeus_selftest_radslag_teknik_421()']) fn
     where (select coalesce(p.proacl::text, '') || '|' || p.prosecdef::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
              from pg_proc p where p.oid = to_regprocedure(fn)) is distinct from '{postgres=X/postgres}|true|search_path=public, pg_temp');
  detalj := case when ok then 'ok' else 'fel ACL, security eller search_path' end;
  return next;

  test := '3. 416:s självtest är 6/6 med 421';
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_radslag_416() s;
  ok := st.alla = 6 and st.gron = 6;
  detalj := case when ok then 'ok' else st.gron || '/' || st.alla || ': ' || coalesce(st.roda, '') end;
  return next;
end $$;
revoke all on function public.zeus_selftest_radslag_teknik_421() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter421$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_radslag_teknik_421() s;
  if st.alla <> 3 or st.gron <> 3 then
    raise exception 'zeus_spärr: 421: självtestet är inte 3/3 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter421$;
