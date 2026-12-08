-- 429: ett antagande i en byggdel får vara fritext och kräver ingen fil (Tobias 2026-12-08 03:09 svensk tid: "Fixa vatten
-- del 4, skall inte kräva fil").
--
-- Läget i drift (läst med SELECT 2026-12-08 01:00–02:15 UTC, inget skrivet): Vattens plan 07aa854b (v5, godkänd) del 4
-- har "antaganden": ["docs/zeus/LAGE-GAP3.md skapas i del 1"]. 250:s zeus_byggdel_kallhinder prövar varje antagande med
-- zeus_byggorder_sokvag_ok och ger "ogiltig_sokvag: docs/zeus/LAGE-GAP3.md skapas i del 1 är ingen giltig sökväg", så
-- zeus_byggdel_beroenden_klara är falsk och zeus_byggorder_nasta ger null. Projektledaren (390/425) väljer
-- bestall_byggorder varje varv och får "ordinarie_byggko_saknar_korbar_del"; omplaneringen fa7ff443 (00:23 UTC) och
-- byggplanen 9c33856e (01:55 UTC) ändrade inget. Utan antagandet är hindret null och delen körbar (samma SELECT).
--
-- 429 gör, och inget annat:
--   1. zeus_byggdel_kallhinder (en exakt textinsättning, före planläsningen): ett antagande som är en text med blanksteg
--      är fritext. Det tas bort ur delen innan 250:s kontroller körs, så det kräver ingen fil och ger inget hinder.
--      En sökväg kan aldrig innehålla blanksteg (185:s zeus_byggorder_sokvag_ok tillåter bara bokstäver, siffror och
--      _./*-), så ett antagande utan blanksteg prövas som förut: en ogiltig sökväg (till exempel [z-a]) ger fortfarande
--      ogiltig_sokvag, och en giltig sökväg ska finnas i repot eller bland delens nya filer. sokvagar och nya prövas som
--      förut. Antagandena läses inte av något annat (ingen skrivrätt, inget mönster byggs av dem).
--      Själva rensningen står i den nya zeus_byggdel_antaganden_429(jsonb) (immutable, sql), som kallhindret anropar.
--   2. Pantinsamlingens omplanering (88e3febe) nekades 2026-12-07 23:00 UTC av 185:s spärr "delarna numreras 1, 2, 3 …
--      i ordning (del 1 har nr 4)": 425:s byggstopp-stycke visar den godkända planens ej godkända delar som JSON med
--      deras nr, och modellen behöll nr 4. zeus_byggstopp_text_425 (en exakt textinsättning efter "… avgörs av ägaren."):
--      "Numrera delarna i den nya planen 1, 2, 3 … i ordning; nr nedan är den godkända planens." 425:s egna textstycken
--      står kvar ordagrant, så 425:s prov är gröna.
--   3. zeus_selftest_antaganden_fritext_429(): fem prov utan data (rensningen, kallhindrets och byggstopp-styckets källa).
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-08):
--   zeus_byggdel_kallhinder(uuid,jsonb)   5839e39881a11a0350c2f13124b8bec8 -> 8a04906de3a98472c84791bbf06d4990 (lokalt)
--   zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)   89d32dab1df9ac4683614522280b44b6 -> d35cc0d50e1120b43a1e3da00b9e7163 (lokalt)
-- Ingen annan migration md5-låser funktionen. 250:s självtest och mutationsprov (tests/db/kallatkomst_250.sql) bär på
-- textstycken som 429 lämnar orörda och på fall utan blanksteg, så de är gröna som förut.
-- Nya: zeus_byggdel_antaganden_429(jsonb) och zeus_selftest_antaganden_fritext_429(); ingen API-roll får köra dem.
-- Ägare, ACL, security, volatilitet och search_path är oförändrade (prövas överst). Inga nya rättigheter, tabeller,
-- kolumner, inställningar, triggrar, ägarkort eller cron-jobb. Ingen driftdata ändras; Vattens del 4 blir körbar vid
-- projektledarens nästa varv (var tionde minut) eftersom samma plan då ger en order.
-- Kräver 250 och 425 i drift (kedjans bas i CI saknar 425; där hoppas punkt 2 över och provet 5 räknar 425 som frånvarande). Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Självtest: select * from zeus_selftest_antaganden_fritext_429();
-- Återställning: supabase/rollback/429_antaganden_fritext.sql. Prov: tests/test_migration_429.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll429$
declare
  v text;
begin
  if to_regprocedure('public.zeus_selftest_antaganden_fritext_429()') is not null then
    raise exception '429: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_byggorder_sokvag_ok(text)') is null then
    raise exception '429 kräver zeus_byggorder_sokvag_ok (185). Ingenting ändrat.';
  end if;
  v := md5(pg_get_functiondef(to_regprocedure('public.zeus_byggdel_kallhinder(uuid,jsonb)')));
  if v is distinct from '5839e39881a11a0350c2f13124b8bec8' then
    raise exception '429: okänd källa för zeus_byggdel_kallhinder (md5 %). Ingenting ändrat.', coalesce(v, 'saknas');
  end if;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
             || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
        from pg_proc p where p.oid = 'public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure)
     is distinct from '{postgres=X/postgres}|postgres|true|s|search_path=public' then
    raise exception '429: oväntad ägare, ACL, security, volatilitet eller search_path för zeus_byggdel_kallhinder. Ingenting ändrat.';
  end if;
  -- 425 prövas bara där den finns: kedjans bas i CI har inte 425 (den prövas på en driftlik bas), drift har den.
  if to_regprocedure('public.zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)') is not null then
    v := md5(pg_get_functiondef(to_regprocedure('public.zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)')));
    if v is distinct from '89d32dab1df9ac4683614522280b44b6' then
      raise exception '429: okänd källa för zeus_byggstopp_text_425 (md5 %). Ingenting ändrat.', coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = 'public.zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)'::regprocedure)
       is distinct from '{postgres=X/postgres}|postgres|false|i|search_path=public, pg_temp' then
      raise exception '429: oväntad ägare, ACL, security, volatilitet eller search_path för zeus_byggstopp_text_425. Ingenting ändrat.';
    end if;
  end if;
end $kontroll429$;

-- ================================================================ 1. antaganden med blanksteg är fritext
create function public.zeus_byggdel_antaganden_429(p_del jsonb)
returns jsonb
language sql
immutable
set search_path = public
as $fn$
  -- 429: ett antagande med blanksteg är fritext och tas bort; allt annat i delen är oförändrat.
  select case when jsonb_typeof(p_del -> 'antaganden') = 'array'
              then jsonb_set(p_del, '{antaganden}',
                             coalesce((select jsonb_agg(a.e order by a.n)
                                         from jsonb_array_elements(p_del -> 'antaganden') with ordinality a(e, n)
                                        where not (jsonb_typeof(a.e) = 'string' and (a.e #>> '{}') ~ '\s')), '[]'::jsonb))
              else p_del end
$fn$;
revoke all on function public.zeus_byggdel_antaganden_429(jsonb) from public, anon, authenticated, service_role;

do $kallhinder429$
declare
  k_ankare constant text := E'  select * into pl from zeus_byggplaner where id = p_plan;\n';
  k_ny constant text :=
       E'  -- 429 (Tobias 2026-12-08: ett antagande ska inte kräva en fil): ett antagande med blanksteg är fritext och tas\n'
    || E'  -- bort innan kontrollerna. En sökväg har aldrig blanksteg (185), så andra antaganden prövas som förut.\n'
    || E'  p_del := zeus_byggdel_antaganden_429(p_del);\n';
  v_def text;
begin
  v_def := pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure);
  if (length(v_def) - length(replace(v_def, k_ankare, ''))) / length(k_ankare) <> 1 then
    raise exception '429: ankaret i zeus_byggdel_kallhinder står inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(v_def, k_ankare, k_ny || k_ankare);
end $kallhinder429$;

-- ================================================================ 2. delarna numreras från 1 i en ny plan
-- Ankaret är 425:s text med citattecknet som avslutar strängen i funktionens källa, så insättningen hamnar i samma sträng.
do $numrering429$
declare
  k_ankare constant text := 'krav eller gap_steg: det är en ändrad omfattning som avgörs av ägaren.''';
  k_ny constant text := 'krav eller gap_steg: det är en ändrad omfattning som avgörs av ägaren. Numrera delarna i den nya planen '
                        || '1, 2, 3 … i ordning; nr nedan är den godkända planens.''';
  v_def text;
begin
  if to_regprocedure('public.zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)') is null then
    return;  -- kedjans bas utan 425 (se kontrollen överst)
  end if;
  v_def := pg_get_functiondef('public.zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)'::regprocedure);
  if (length(v_def) - length(replace(v_def, k_ankare, ''))) / length(k_ankare) <> 1 then
    raise exception '429: ankaret i zeus_byggstopp_text_425 står inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(v_def, k_ankare, k_ny);
end $numrering429$;

-- ================================================================ 3. självtest
create function public.zeus_selftest_antaganden_fritext_429()
returns table(test text, ok boolean, detalj text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  d jsonb;
  k text := pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure);
begin
  d := zeus_byggdel_antaganden_429(jsonb_build_object('nr', 4, 'sokvagar', jsonb_build_array('docs/a b.md'),
         'antaganden', jsonb_build_array('docs/a.md skapas i del 1', 'src/x.js', '[z-a]', E'rad\tmed tabb', 7)));
  test := 'fritext tas bort, sökvägar och annat står kvar i ordning';
  ok := d -> 'antaganden' = '["src/x.js", "[z-a]", 7]'::jsonb; detalj := d::text; return next;
  test := 'sokvagar rörs inte (fritext där ger ogiltig_sokvag som förut)';
  ok := d -> 'sokvagar' = '["docs/a b.md"]'::jsonb; detalj := d::text; return next;
  d := zeus_byggdel_antaganden_429('{"nr": 1, "antaganden": "text"}'::jsonb);
  test := 'en del utan lista rörs inte';
  ok := d = '{"nr": 1, "antaganden": "text"}'::jsonb and zeus_byggdel_antaganden_429(null) is null
        and zeus_byggdel_antaganden_429('{"nr": 1, "antaganden": ["a b"]}'::jsonb) = '{"nr": 1, "antaganden": []}'::jsonb;
  detalj := d::text; return next;
  test := 'kallhindret tar bort fritexten före planläsningen, en gång';
  ok := (length(k) - length(replace(k, 'p_del := zeus_byggdel_antaganden_429(p_del);', ''))) / 44 = 1
        and strpos(k, 'p_del := zeus_byggdel_antaganden_429(p_del);') < strpos(k, 'select * into pl from zeus_byggplaner')
        and strpos(k, 'p_del := zeus_byggdel_antaganden_429(p_del);') > 0;
  detalj := ''; return next;
  test := 'byggstopp-stycket ber om delar numrerade från 1, och 425:s text står kvar';
  if to_regprocedure('public.zeus_byggstopp_text_425(text[],integer,text[],text[],integer,numeric,text,boolean)') is null then
    ok := true; detalj := '425 finns inte här (kedjans bas)';
  else
    execute $q$select public.zeus_byggstopp_text_425(array['stopp'], 1, array[]::text[], array[]::text[], 0, 0::numeric, null::text, false)
                 like '%Ta inte bort krav eller gap_steg: det är en ändrad omfattning som avgörs av ägaren. Numrera delarna i den nya planen 1, 2, 3 … i ordning; nr nedan är den godkända planens.%'$q$
      into ok;
    detalj := '';
  end if;
  return next;
end $fn$;
revoke all on function public.zeus_selftest_antaganden_fritext_429() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter429$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_antaganden_fritext_429() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '429: självtestet är inte 5/5 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter429$;
