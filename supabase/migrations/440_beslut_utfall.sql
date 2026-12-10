-- 440: projektledaren ser om ett tidigare beslut blev utfört, och en omkörning som bara nattfönstret nekade prövas
-- igen när fönstret har stängt. Uppdrag: få Elpriskollen att röra sig igen (434:s första lyft 2026-12-09, ärendet
-- 540acf37, orsaken belagg_saknar_aktuell_stoppad_order; Tobias 2026-12-09 14:17 svensk tid: "Ja, databaskörningen i
-- CI får användas för rättningen. ... Kör."). Rättar en bugg som stoppar bygget (undantaget i frysningen 2026-12-09).
--
-- Läget i drift (läst med SELECT 2026-12-09 08:40–08:55 UTC). Elpriskollen (34892b56), plan 9221c2da v10, del 1
-- (order 66c2e36e, uppdrag 44d2597d) föll 01:55 UTC "Bygget stoppades: installation" (GitHub-appens token, ett
-- tillfälligt fel: felsignatur miljo, ordern står kvar som planerad). Projektledarens beslut 167 (02:19 UTC,
-- starta_om_korning, kontroll godkand) verkställdes 02:34 UTC och nekades av 425:s grind med detaljen "nattfönstret
-- 03:00–03:45 svensk tid" (orsak omkorning_nekad_425). 390:s steg satte nasta_at = uppföljningen (08:00 UTC), så
-- projektet låg still i fem och en halv timme. Beslut 190 (08:09 UTC) motiverade sedan: "Uppdrag 44d2597d har redan
-- körts om en gång (beslut 02:19)" och valde kalla_in_specialist. Det kan 390 inte verkställa på en planerad order
-- (belagg_saknar_aktuell_stoppad_order), och nästa beslut läggs 25 minuter senare: en slinga utan rörelse.
-- Rotorsaken: underlaget i 377:s projektledarmål (zeus_projektledare_mal, fältet tidigare_beslut) visar varje beslut
-- med kontroll godkand men inte om det blev utfört eller varför det nekades, så modellen tror att en nekad omkörning
-- är förbrukad. (Omkörningen verkställdes för hand 08:49 UTC efter Tobias ja på kortet i tråden.)
--
-- 440 gör, och inget annat:
--   1. zeus_projektledare_mal: varje rad i tidigare_beslut får id, verkstalld (425:s kolumn) och utfall för just det
--      beslutet och projektet: den senaste händelsen projektledare_agerar_425 (orsak och 425:s detalj, till exempel
--      nattfönstret), annars den senaste projektledare_steg_390 (390:s orsak), annars null; detalj högst 200 tecken.
--      425:s händelse går först, eftersom 390 skriver sin händelse i samma transaktion och utan detalj.
--      tidigare_beslut står efter resten av underlaget, alltid hela, på en egen rad ("Tidigare beslut (440; JSON, alltid
--      hela, nyast först): [...]"), och resten kapas vid 16 000 tecken i stället för 10 000. I drift 2026-12-09 (SELECT)
--      var Elpriskollens och Vattens underlag redan över 10 000 tecken, och tidigare_beslut, som jsonb lägger sist,
--      klipptes mitt i det andra beslutet (för Elpriskollen just det nekade beslutet 167). Raderna är högst tre, med mål
--      högst 300 tecken (377) och detalj högst 200, så den egna raden är begränsad. Granskningen på #1476 (Carneteg
--      7554149597) visade att ett tak på 20 000 inte räcker när ett annat fält är mycket långt.
--      En exakt textinsättning och en exakt ersättning av kapningen; inget annat i målet ändras.
--   2. zeus_projektledare_steg_390: när 425 nekar en omkörning (omkorning_nekad_425) medan nattfönstret är öppet
--      (zeus_felko_nattfonster_419) väcks projektledaren igen 03:46 svensk tid samma natt, eller vid uppföljningen om
--      den kommer först, i stället för först vid uppföljningen. Projektledaren får då ett nytt beslut med utfallet i
--      underlaget. 425:s grind räknar bara lyckade omstarter (korning_omstartad_425), så en omkörning som nattfönstret
--      nekade får göras en gång efteråt. Inga andra utfall ändras.
--   3. 410:s och 425:s självtester får 440:s md5 för zeus_projektledare_steg_390 (och 425:s självtest 410:s nya md5).
--      Inget annat ändras i dem.
--   4. zeus_selftest_beslut_utfall_440() (5 delar, läser bara schemat och kör 410:s och 425:s självtester).
-- Ersätter (md5(pg_get_functiondef), lika i drift och i den driftlika basen 2026-12-09):
--   zeus_projektledare_mal(uuid,text,jsonb)         4b93c49f9f0918cdf02be2280a91deaf -> 511525228294d589526c235c3bdcf238
--   zeus_projektledare_steg_390(uuid)               3ffadf93e257c9716f887aaf93d3fcbb -> 781ee3613e8cffcb56ab0a475722cd63
--   zeus_selftest_projektledare_fore_plan_410()     27f855b5349c3867dd0b5a7317d9cdf3 -> 6098a3e06209c300c8b6e3fadb9a12d3
--   zeus_selftest_projektledare_agerar_425()        f59a564bca68099f498418594ec60d98 -> 3cf38c650af2f93a3429bcb243e31586
-- Ägare, ACL, security, volatilitet och search_path är oförändrade. Inga nya tabeller, kolumner, index, rättigheter,
-- triggrar, inställningar, ägarkort eller cron-jobb. Ingen driftdata ändras. Kostnad: högst ett extra
-- projektledaruppdrag per nekad omkörning i nattfönstret, inom projektledarens dygnstak (428:s looppott).
-- Kräver 377, 390, 410 och 425 i drift. Kedjans bas i CI saknar 390 och 425, så 440 hoppas över i nummerloopen
-- (tests/db/selftest.sh) och prövas i slutprov 440 på 434:s driftlika bas.
-- Återställningsordning: 440 före 425 (425:s återställning kräver 425:s md5 för zeus_projektledare_steg_390).
-- Självtest: select * from zeus_selftest_beslut_utfall_440();
-- Återställning: supabase/rollback/440_beslut_utfall.sql. Prov: tests/db/beslut_utfall_440.sh och .sql (slutprov 440)
-- och tests/test_migration_440.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll440$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_beslut_utfall_440()') is not null then
    raise exception '440: redan installerad; ingenting ändrat.';
  end if;
  if to_regprocedure('public.zeus_selftest_projektledare_agerar_425()') is null
     or to_regprocedure('public.zeus_felko_nattfonster_419(timestamptz)') is null then
    raise exception '440 kräver 390, 410, 419 och 425. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_projektledare_mal(uuid,text,jsonb)', '4b93c49f9f0918cdf02be2280a91deaf',
       '{postgres=X/postgres}|postgres|true|s|search_path=public, pg_temp'),
      ('public.zeus_projektledare_steg_390(uuid)', '3ffadf93e257c9716f887aaf93d3fcbb',
       '{postgres=X/postgres,service_role=X/postgres}|postgres|true|v|search_path=public, pg_temp,lock_timeout=500ms'),
      ('public.zeus_selftest_projektledare_fore_plan_410()', '27f855b5349c3867dd0b5a7317d9cdf3',
       '{postgres=X/postgres}|postgres|true|v|search_path=public, pg_temp'),
      ('public.zeus_selftest_projektledare_agerar_425()', 'f59a564bca68099f498418594ec60d98',
       '{postgres=X/postgres}|postgres|true|v|search_path=public, pg_temp')) x(fn, fore, lage) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '440: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || p.provolatile::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn)) is distinct from r.lage then
      raise exception '440: oväntad ACL, ägare, security, volatilitet eller inställning för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kontroll440$;

-- ================================================================ 1. tidigare beslut bär sitt utfall
do $mal440$
declare
  f constant regprocedure := 'public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure;
  k_ankare constant text := $a$                                                 'uppfoljning', d.uppfoljning_at, 'tid', d.created_at) x$a$;
  k_ny constant text := $n$                                                 'id', d.id, 'verkstalld', d.verkstalld,
                                                 'utfall', (select jsonb_build_object('orsak', e.data ->> 'orsak',
                                                     'detalj', left(e.data ->> 'detalj', 200), 'tid', e.created_at)
                                                   from agent_events e
                                                  where e.event_type in ('projektledare_agerar_425', 'projektledare_steg_390')
                                                    and e.data ->> 'beslut' = d.id::text
                                                    and e.data ->> 'project_id' = p_project::text
                                                  order by e.event_type = 'projektledare_agerar_425' desc, e.created_at desc, e.id desc
                                                  limit 1),  -- 440
$n$;
  -- Underlaget kapades vid 10 000 tecken; i drift 2026-12-09 var Elpriskollens och Vattens underlag redan längre, och
  -- tidigare_beslut (jsonb sorterar nyckeln sist) klipptes mitt i det andra beslutet. Nu står tidigare_beslut för sig
  -- och alltid hela (högst tre rader med begränsade fält), och resten av underlaget kapas vid 16 000 tecken.
  k_tak constant text := $t$left(v_underlag::text, 10000)$t$;
  k_tak_ny constant text := $t$left((v_underlag - 'tidigare_beslut')::text, 16000)
      || coalesce(E'\nTidigare beslut (440; JSON, alltid hela, nyast först): ' || (v_underlag -> 'tidigare_beslut')::text, '')$t$;
  v_def text := pg_get_functiondef('public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure);
begin
  if (length(v_def) - length(replace(v_def, k_ankare, ''))) / length(k_ankare) <> 1 then
    raise exception '440: ankaret i zeus_projektledare_mal står inte exakt en gång. Ingenting ändrat.';
  end if;
  if (length(v_def) - length(replace(v_def, k_tak, ''))) / length(k_tak) <> 1 then
    raise exception '440: underlagets tak i zeus_projektledare_mal står inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(replace(v_def, k_ankare, k_ny || k_ankare), k_tak, k_tak_ny);
  if md5(pg_get_functiondef(f)) is distinct from '511525228294d589526c235c3bdcf238' then
    raise exception '440: oväntad zeus_projektledare_mal efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $mal440$;

-- ================================================================ 2. nekad i nattfönstret: väck när fönstret stängt
do $steg440$
declare
  f constant regprocedure := 'public.zeus_projektledare_steg_390(uuid)'::regprocedure;
  k_ankare constant text := $a$        a.orsak := public.zeus_projektledare_agera_425(p_projekt, p.id, d.id) ->> 'orsak';
        a.nasta_at := a.uppfoljning_at;
$a$;
  k_ny constant text := $n$        if a.orsak = 'omkorning_nekad_425' and public.zeus_felko_nattfonster_419(v_nu) then
          -- 440: nekad av nattfönstret; nytt beslut när fönstret har stängt, inte först vid uppföljningen.
          a.nasta_at := least(a.uppfoljning_at,
            ((v_nu at time zone 'Europe/Stockholm')::date + time '03:46') at time zone 'Europe/Stockholm');
        end if;
$n$;
  v_def text := pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure);
begin
  if (length(v_def) - length(replace(v_def, k_ankare, ''))) / length(k_ankare) <> 1 then
    raise exception '440: ankaret i zeus_projektledare_steg_390 står inte exakt en gång. Ingenting ändrat.';
  end if;
  execute replace(v_def, k_ankare, k_ankare || k_ny);
  if md5(pg_get_functiondef(f)) is distinct from '781ee3613e8cffcb56ab0a475722cd63' then
    raise exception '440: oväntad zeus_projektledare_steg_390 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $steg440$;

-- ================================================================ 3. 410:s och 425:s självtester: 440:s md5
do $sjalvtest440$
declare
  f regprocedure;
  v_def text;
begin
  f := 'public.zeus_selftest_projektledare_fore_plan_410()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if (length(v_def) - length(replace(v_def, '3ffadf93e257c9716f887aaf93d3fcbb', ''))) / 32 <> 1 then
    raise exception '440: 410:s självtest har inte den väntade md5 för steget';
  end if;
  execute replace(v_def, '3ffadf93e257c9716f887aaf93d3fcbb', '781ee3613e8cffcb56ab0a475722cd63');
  if md5(pg_get_functiondef(f)) is distinct from '6098a3e06209c300c8b6e3fadb9a12d3' then
    raise exception '440: oväntat zeus_selftest_projektledare_fore_plan_410 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;

  f := 'public.zeus_selftest_projektledare_agerar_425()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if (length(v_def) - length(replace(v_def, '3ffadf93e257c9716f887aaf93d3fcbb', ''))) / 32 <> 1
     or (length(v_def) - length(replace(v_def, '27f855b5349c3867dd0b5a7317d9cdf3', ''))) / 32 <> 1 then
    raise exception '440: 425:s självtest har inte de väntade md5-värdena';
  end if;
  execute replace(replace(v_def, '3ffadf93e257c9716f887aaf93d3fcbb', '781ee3613e8cffcb56ab0a475722cd63'),
                  '27f855b5349c3867dd0b5a7317d9cdf3', '6098a3e06209c300c8b6e3fadb9a12d3');
  if md5(pg_get_functiondef(f)) is distinct from '3cf38c650af2f93a3429bcb243e31586' then
    raise exception '440: oväntat zeus_selftest_projektledare_agerar_425 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $sjalvtest440$;

-- ================================================================ 4. självtest
create function public.zeus_selftest_beslut_utfall_440()
returns table(test text, ok boolean, detalj text)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  m text := pg_get_functiondef('public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure);
  s text := pg_get_functiondef('public.zeus_projektledare_steg_390(uuid)'::regprocedure);
  r record;
begin
  test := '1. källor';
  ok := md5(m) = '511525228294d589526c235c3bdcf238' and md5(s) = '781ee3613e8cffcb56ab0a475722cd63'
        and md5(pg_get_functiondef('public.zeus_selftest_projektledare_fore_plan_410()'::regprocedure)) = '6098a3e06209c300c8b6e3fadb9a12d3'
        and md5(pg_get_functiondef('public.zeus_selftest_projektledare_agerar_425()'::regprocedure)) = '3cf38c650af2f93a3429bcb243e31586';
  detalj := md5(m) || ' ' || md5(s);
  return next;

  test := '2. nattfönstrets väckning står direkt efter 425:s verkställande, en gång';
  ok := (length(s) - length(replace(s, '-- 440: nekad av nattfönstret', ''))) / length('-- 440: nekad av nattfönstret') = 1
        and strpos(s, 'a.nasta_at := a.uppfoljning_at;' || E'\n' || '        if a.orsak = ''omkorning_nekad_425'' and public.zeus_felko_nattfonster_419(v_nu) then') > 0;
  detalj := '';
  return next;

  test := '3. 410:s och 425:s självtester är gröna';
  select count(*) filter (where x.ok is true) as g, count(*) as a into r from public.zeus_selftest_projektledare_agerar_425() x;
  ok := r.a > 0 and r.g = r.a;
  detalj := '425 ' || r.g || '/' || r.a;
  select count(*) filter (where x.ok is true) as g, count(*) as a into r from public.zeus_selftest_projektledare_fore_plan_410() x;
  ok := ok and r.a > 0 and r.g = r.a;
  detalj := detalj || ', 410 ' || r.g || '/' || r.a;
  return next;

  test := '4. rättigheter: ingen API-roll kör självtestet';
  ok := not has_function_privilege('anon', 'public.zeus_selftest_beslut_utfall_440()', 'execute')
        and not has_function_privilege('authenticated', 'public.zeus_selftest_beslut_utfall_440()', 'execute')
        and not has_function_privilege('service_role', 'public.zeus_selftest_beslut_utfall_440()', 'execute');
  detalj := '';
  return next;

  test := '5. underlaget: id, verkstalld och utfall ur 425:s och 390:s händelser för just beslutet och projektet, en gång, och tidigare beslut alltid hela';
  ok := (length(m) - length(replace(m, '-- 440', ''))) / length('-- 440') = 1
        and strpos(m, $k$'id', d.id, 'verkstalld', d.verkstalld,$k$) > 0
        and strpos(m, $k$where e.event_type in ('projektledare_agerar_425', 'projektledare_steg_390')$k$) > 0
        and strpos(m, $k$and e.data ->> 'beslut' = d.id::text$k$) > 0
        and strpos(m, $k$and e.data ->> 'project_id' = p_project::text$k$) > 0
        and strpos(m, $k$order by e.event_type = 'projektledare_agerar_425' desc, e.created_at desc, e.id desc$k$) > 0
        and strpos(m, $k$left((v_underlag - 'tidigare_beslut')::text, 16000)$k$) > 0 and strpos(m, $k$left(v_underlag::text, 10000)$k$) = 0
        and strpos(m, $k$Tidigare beslut (440; JSON, alltid hela, nyast först): ' || (v_underlag -> 'tidigare_beslut')::text, '')$k$) > 0
        and strpos(m, $k$limit 1),  -- 440$k$)
            < strpos(m, $k$'uppfoljning', d.uppfoljning_at, 'tid', d.created_at) x$k$);
  detalj := '';
  return next;
end $fn$;
revoke all on function public.zeus_selftest_beslut_utfall_440() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter440$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_beslut_utfall_440() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '440: självtestet är inte 5/5 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter440$;
