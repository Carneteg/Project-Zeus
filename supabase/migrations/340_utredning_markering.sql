-- 340: utredningens mål citerar ärendet utan hakparentesmärkningar, och ett ärende som felar stoppar inte svepet.
-- [Rött i drift (R1-undantag): nattpasset 2026-11-20 är rött. Ingen ny tabell, inga nya rättigheter, inga nya
-- inställningar. Drift-ja från Tobias bundet till filens sha256 i DRIFT_JA.json (inte i den här ändringen).]
--
-- Läget i drift (zxxxmxrhvhxpvgqebqhb, bara SELECT, 2026-11-20 03:30-03:50 UTC):
--   * Nattpasset 2026-11-20: zeus_selftest_underlagshinder_306 1/10, "avbröts: zeus_spärr: märkningen [RÅD används bara
--     av rådets uppdrag". Del 5 anropar zeus_utredning_svep() direkt, och svepet faller.
--   * Orsaken: ärende c9652452-82bd-422f-87c0-083de521adeb (incident, stoppvakt, öppen, ansvarig zeus, skapat
--     2026-11-19 06:20 UTC) har rubriken "Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: ...", eftersom rådsuppdraget
--     768b213a ligger i felkön. zeus_utredning_svep() -> zeus_utredning_starta(id, 'svep') -> insert into agent_tasks
--     (goal = zeus_utredning_mal(...)) -> 049:s trigger zeus_uppdrag_rad_guard: "new.rad_id is null and new.goal ~
--     '\[RÅD'". 261:s zeus_utredning_mal citerar ärendets rubrik, beskrivning och nästa åtgärd ordagrant i
--     zeus_miljo_underlag(...).
--   * Ärende 6852cf21-f412-4f20-a9d2-25098139a8c4 i samma kö har rubriken "Zeus har stannat: [TEXTLÄGE] [SYSTEMKARTA]
--     ..." och skulle på samma sätt fällas av zeus_uppdrag_systemkarta_guard ("[SYSTEMKARTA] används bara av
--     kartuppdrag"). Fler spärrar på agent_tasks läser märkningar var som helst i målet: [BYGGE], [PROJEKT],
--     [IDÉUNDERLAG] (och [IDÉBEVAKNING] ändrar budgeten).
--   * zeus_stoppvakt() fångar felet och loggar agent_events utredning_261_fel (del svep): 128 gånger från 2026-11-19
--     06:20 UTC till 2026-11-20 03:30 UTC, var tionde minut. Hela svepet rullas då tillbaka, inte bara del d): ingen
--     utredning har startats sedan 2026-11-18 03:50 UTC, och ingen dagssammanfattning har lagts sedan 2026-11-18 23:00 UTC.
--
-- 340 ändrar två funktioner (samma signatur, ägare, ACL, säkerhet, volatilitet och search_path):
--   1. zeus_utredning_mal (261; md5 93878d7d i drift): den citerade delen (ärendets id, klass, källa, signatur, rubrik,
--      beskrivning, nästa åtgärd, order och uppdrag) går genom translate(..., '[]', '［］'). Tecknen [ och ] blir
--      helbreddstecknen ［ och ］ (U+FF3B, U+FF3D): läsbara, samma längd, och ingen märkning i ärendets text kan längre
--      matcha en spärr ([RÅD, [SYSTEMKARTA], [BYGGE], [PROJEKT], [IDÉUNDERLAG], [KLASS:, [UTREDNING ...) eller workerns
--      läsning av målet. Huvudet "[TEXTLÄGE] [KLASS:skriva] [UTREDNING <id>] ..." och svarsformatet är oförändrade, och
--      en text utan hakparenteser ger samma mål som förut.
--   2. zeus_utredning_svep (269; md5 183d3ed3 i drift), bara del d): varje start körs i en egen subtransaktion. Ett fel
--      för ett ärende rullar tillbaka just det försöket, och svepet fortsätter med nästa ärende och med del e).
--      Felet loggas som agent_events utredning_261_fel med del svep_arende, ärendets id, felkod och fel (högst 300
--      tecken), högst en gång per ärende och rullande dygn. Ett ärende som har felat det senaste dygnet prövas igen i
--      varje svep (ett tillfälligt fel rättar sig självt), men sorteras efter de andra, så att ärenden som alltid felar
--      aldrig tar alla tio platserna. Ett misslyckat försök skriver inget annat (modellvalets loggrad och ärendets
--      ändringar rullas tillbaka med försöket). Svaret får nyckeln felade (antal ärenden som felade i svepet).
--      query_canceled (statement_timeout) fångas inte av "others" och avbryter svepet som förut.
-- Inte ändrat: 049:s spärr (den är rätt), zeus_utredning_starta (269/284 i drift, 335 på main), zeus_stoppvakt (339),
-- zeus_miljo_underlag (249; används också av andra mål), routningen, valet, taken och budgetspärrarna.
--
-- Källkontroll före allt: zeus_utredning_mal och zeus_utredning_svep har driftens md5(pg_get_functiondef) (lästa med
-- SELECT i drift 2026-11-20, lika med PG16-kedjan) eller redan 340:s, med driftens ägare, ACL, säkerhet, volatilitet och
-- search_path; ett befintligt 340-självtest har 340:s källa. Annars stannar migrationen innan något ändras. En andra
-- körning ändrar ingenting.
-- Självtest: zeus_selftest_utredning_markering_340() (6 delar, rullas tillbaka, ingen API-roll; nattpasset tar det
-- med via zeus_natt.catalog()). Efterkontrollen kör det.
-- Prov: tests/db/utredning_markering_340.sh (i tests/db/selftest.sh) och tests/test_migration_340.py.
-- Återställning: supabase/rollback/340_utredning_markering.sql (driftens två kroppar ordagrant, självtestet bort;
-- loggraderna står kvar).
-- Driftordning: kräver 049, 249, 261, 269, 284 och 306 (i drift). Oberoende av 335 (installeras före och efter), 338
-- och 339 (rör inte zeus_utredning_starta eller zeus_stoppvakt).
-- Kör: select * from zeus_selftest_utredning_markering_340();

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla340$
declare
  f record;
  d text;
begin
  if to_regprocedure('public.zeus_uppdrag_rad_guard()') is null or to_regprocedure('public.zeus_miljo_underlag(text)') is null
     or to_regprocedure('public.zeus_utredning_starta(uuid,text)') is null
     or to_regprocedure('public.zeus_utredning_agarfraga_svep_269()') is null
     or to_regprocedure('public.zeus_utredning_undantagen(text)') is null
     or to_regprocedure('public.zeus_selftest_underlagshinder_306()') is null then
    raise exception 'zeus_spärr: 340 kräver 049, 249, 261, 269, 284 och 306; ingenting ändrat';
  end if;
  for f in select * from (values
      ('zeus_utredning_mal(zeus_arende,integer,integer)', '93878d7d73d7c92f59ebec56dbb7f72a', 'b24725c284e773c21b70aae38fe04db3', false, '{postgres=X/postgres}', 's'),
      ('zeus_utredning_svep()', '183d3ed3cbe5e9449327f82766df9643', 'd311b7fdba3d120df45b9ca3f47df821', true, '{postgres=X/postgres,service_role=X/postgres}', 'v')
    ) v(sig, drift, egen, secdef, acl, vol)
  loop
    if to_regprocedure('public.' || f.sig) is null then
      raise exception 'zeus_spärr: 340: % saknas; ingenting ändrat', f.sig;
    end if;
    select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = to_regprocedure('public.' || f.sig);
    if d is distinct from f.drift and d is distinct from f.egen then
      raise exception 'zeus_spärr: 340: okänd källa för % (md5 %); ingenting ändrat', f.sig, d;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = f.acl and p.prosecdef = f.secdef
                     and p.provolatile::text = f.vol and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 340: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', f.sig;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_utredning_markering_340()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_utredning_markering_340()'))
         is distinct from 'b48c5d01cbe761279658598699e8af09' then
    raise exception 'zeus_spärr: 340: okänd källa för zeus_selftest_utredning_markering_340(); ingenting ändrat';
  end if;
end $kalla340$;

-- ================================================================ 2. zeus_utredning_mal (261 med 340:s ändring)
-- md5 93878d7d73d7c92f59ebec56dbb7f72a -> b24725c284e773c21b70aae38fe04db3. Ägare, ACL och search_path bevaras av create or replace.
CREATE OR REPLACE FUNCTION public.zeus_utredning_mal(a zeus_arende, p_forsok integer, p_max integer)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select left('[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök '
    || p_forsok || ' av ' || p_max || '. '
    || case when a.kalla = 'system_ci'
            then 'Samma röda CI-jobb kommer igen i flera ordrar och hos flera byggare. Pröva båda möjligheterna: att felet ligger i Zeus egen byggkedja (molnbygget, cloud/projektpr.py), projektmallen eller CI, och att det ligger i byggarnas kod. Säg vilket bevisen visar. '
            when a.kalla = 'samma_fel'
            then 'Samma fel har kommit två gånger i samma byggdel. Ta reda på orsaken innan något körs igen: läs felen, jämför försöken och avgör om felet ligger i ordern, koden, mallen, byggkedjan eller miljön. '
            when a.kalla = 'stoppvakt'
            then 'Ett uppdrag ligger i felkön. Avgör om felet är tillfälligt (kör igen), ligger i uppdraget (avfärda) eller i Zeus. '
            else 'Utred händelsen, påverkan och orsaken. ' end
    || 'Ändra ingen kod, mergea inget och fråga ingen människa. Ärendet finns i blocket nedan.'
    -- 340: den citerade ärendetexten får inga hakparenteser. [ och ] blir helbreddstecknen ［ och ］, så att ingen
    -- märkning i texten ([RÅD, [SYSTEMKARTA], [BYGGE], [KLASS:, [UTREDNING ...) matchar en spärr eller en läsare av
    -- målet. Huvudet ovan och svarsformatet nedan är oförändrade.
    || zeus_miljo_underlag(translate('Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik
                           || '. ' || a.beskrivning || coalesce(' Nästa åtgärd: ' || a.nasta_atgard, '')
                           || coalesce(' Order: ' || a.order_id, '') || coalesce(' Uppdrag: ' || a.task_id, ''), '[]', '［］'))
    || E'\n\nAvsluta svaret med exakt två rader:\nÅTGÄRD: KÖR_IGEN (orsaken är borta eller tillfällig), VÄNTA (orsaken är '
    || 'känd och måste rättas i Zeus först), AVFÄRDA (uppdraget är fel), STÄNG (inget att göra) eller ÄGAREN\n'
    || 'ORSAK: TEKNISK, BUDGET (över det gemensamma månadstaket), NYCKEL (en nyckel eller ett konto saknas) eller '
    || 'RIKTNING (projektets riktning). ÄGAREN gäller bara med BUDGET, NYCKEL eller RIKTNING.', 6000)
$function$;
-- Samma rättigheter som 261 (ingen API-roll); ACL:en är oförändrad (efterkontrollen prövar den).
revoke all on function public.zeus_utredning_mal(zeus_arende, integer, integer) from public, anon, authenticated, service_role;

-- ================================================================ 3. zeus_utredning_svep (269 med 340:s ändring i del d)
-- md5 183d3ed3cbe5e9449327f82766df9643 -> d311b7fdba3d120df45b9ca3f47df821. Ägare, ACL och search_path bevaras av create or replace.
CREATE OR REPLACE FUNCTION public.zeus_utredning_svep()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  v jsonb;
  v_stangda int := 0;
  v_avslutade int := 0;
  v_slappta int := 0;
  v_startade int := 0;
  v_felade int := 0;
  v_felade_fore text[];  -- 340: ärenden vars start har felat det senaste dygnet
  v_timmar int := greatest(coalesce((zeus_installning('utredning.sammanfattning_timmar') #>> '{}')::int, 24), 1);
  v_dag text := to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM-DD');
  v_sammanf uuid;
  v_text text;
  v_antal int;
begin
  if zeus_incident_261_av() then
    return jsonb_build_object('av', true);
  end if;
  perform zeus_utredning_agarfraga_svep_269();
  -- a) Mergeärenden som GitHubs rapport (246) redan visar är i ordning stängs utan modellanrop: 246:s bedömning är
  --    godkänd (auto_godkand), CI grön, squash av samma sha och tom C-lista, och rapporten hör till ärendet.
  for r in
    select a.id from zeus_arende a join zeus_merge_rapport m on m.arende_id = a.id
     where a.kalla = 'merge_vakt' and a.status in ('oppen', 'pagar')
       and m.auto_godkand is true  -- 246:s bedömning godkände mergen (Qodo på #625: ett underkänt underlag stängs inte)
       and m.auto_bevis ->> 'ci' = 'gron' and m.auto_bevis -> 'squash' = 'true'::jsonb
       and coalesce(m.auto_bevis ->> 'sha', m.sha) = m.sha
       and jsonb_typeof(m.auto_bevis -> 'c_lista') = 'array' and jsonb_array_length(m.auto_bevis -> 'c_lista') = 0
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status = 'pagar')
  loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = 'verifierad: grön CI, ej C-listad, squash av samma sha (261, utan modellanrop)'
     where id = r.id;
    perform zeus_utredning_logga('utredning', null, 'stangd:' || r.id, 'oppen', 'stangd',
      'Mergeärendet stängdes utan modellanrop: GitHubs rapport visar grön CI, squash och ingen fil i C-listan (261).',
      jsonb_build_object('arende', r.id));
    v_stangda := v_stangda + 1;
  end loop;
  -- b) Utredningar vars uppdrag har slutat.
  for r in
    select u.id, t.status as t_status, t.result, t.error from zeus_utredning u join agent_tasks t on t.id = u.task_id
     where u.status = 'pagar' and t.status in ('completed', 'failed', 'cancelled', 'done_test')
       and not (t.status = 'failed' and not t.i_felko and t.nasta_forsok_at is not null)  -- 042 försöker igen
  loop
    if r.t_status = 'completed' then
      v := zeus_utredning_tolka(r.result);
      perform zeus_utredning_avsluta(r.id, 'klar', v ->> 'atgard', v ->> 'orsak', v ->> 'sammanfattning');
    elsif coalesce(r.error, '') ~* 'gemensamt månadstak' then
      -- Det gemensamma månadstaket stoppade utredningen: budget över taket är ägarens, direkt (inga fler försök).
      perform zeus_utredning_avsluta(r.id, 'klar', 'agaren', 'budget', 'Det gemensamma månadstaket stoppade utredningen: ' || r.error);
    else
      perform zeus_utredning_avsluta(r.id, 'misslyckad', null, null, coalesce(r.error, 'uppdraget ' || r.t_status));
    end if;
    v_avslutade := v_avslutade + 1;
  end loop;
  -- c) Ärenden som är lösta (av utredningen, Claude eller molnet) släpper det som väntade på dem, och en begärd
  --    släppning som väntade på att uppdraget skulle sluta köras görs nu (också efter STÄNG).
  for r in
    select h.id from zeus_utredning_hall h join zeus_arende a on a.id = h.arende_id
     where h.slappt_at is null
       and ((a.status = 'lost' and h.typ <> 'riktning' and h.skapad_at <= a.stangd_at)
            or h.slapp_begard_at is not null)  -- en begärd släppning (KÖR_IGEN, STÄNG) som väntade på uppdraget
  loop
    if not coalesce((zeus_utredning_slapp(r.id, coalesce((select x.slapp_begard_hur from zeus_utredning_hall x where x.id = r.id), 'ärendet är löst'),
                       (select a.utfall from zeus_arende a join zeus_utredning_hall h on h.arende_id = a.id where h.id = r.id)) ->> 'kvar')::boolean, false) then
      v_slappta := v_slappta + 1;
    end if;
  end loop;
  -- d) Nya utredningar för öppna ärenden (högst 10 per svep).
  --    340: ett fel för ett ärende stoppar inte svepet. Försöket för ärendet rullas tillbaka och svepet fortsätter med
  --    nästa. Felet loggas som utredning_261_fel (del svep_arende) med ärendets id, högst en gång per ärende och
  --    rullande dygn. Ett ärende som har felat det senaste dygnet prövas igen varje svep, men efter de andra, så att
  --    ärenden som alltid felar aldrig tar alla tio platserna.
  v_felade_fore := array(select distinct e.data ->> 'arende' from agent_events e
                          where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep_arende'
                            and e.data ->> 'arende' is not null
                            and e.created_at > now() - interval '24 hours');
  for r in
    select a.id from zeus_arende a
     where a.status = 'oppen' and a.klass in ('incident', 'arbete') and a.ansvarig <> 'agaren'
       and (a.klass = 'incident' or a.ansvarig = 'zeus')
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status in ('pagar', 'klar', 'avbruten'))
       and (select count(*) from zeus_utredning u where u.arende_id = a.id)
           < least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3)
     order by a.id::text = any(v_felade_fore), a.skapad_at limit 10
  loop
    begin
      if zeus_utredning_starta(r.id, 'svep') is not null then
        v_startade := v_startade + 1;
      end if;
    exception when others then
      v_felade := v_felade + 1;
      if not r.id::text = any(v_felade_fore) then
        insert into agent_events (event_type, data)
        values ('utredning_261_fel', jsonb_build_object('del', 'svep_arende', 'arende', r.id, 'felkod', sqlstate,
                                                        'fel', left(sqlerrm, 300)));
      end if;
    end;
  end loop;
  -- e) En sammanfattning om dagen av det som står öppet äldre än gränsen. En äldre sammanfattning stängs när dagen
  --    byter, också när inget står öppet längre (Qodo på #625); en ny läggs bara när det finns något att beskriva.
  for r in select id from zeus_arende where kalla = 'arende_sammanfattning' and status in ('oppen', 'pagar')
                                         and signatur <> 'sammanfattning:' || v_dag loop
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(), utfall = 'Ersatt av en nyare dag (261).'
     where id = r.id;
  end loop;
  if not exists (select 1 from zeus_arende where kalla = 'arende_sammanfattning' and signatur = 'sammanfattning:' || v_dag) then
    select count(*), string_agg('- ' || left(a.rubrik, 120) || ' (' || a.klass || ', ' || a.kalla || ', ' || a.status
                                || case when a.ansvarig = 'agaren' then ', behöver ägaren' else '' end
                                || coalesce(': ' || left(a.utfall, 160), '') || ')', E'\n' order by a.skapad_at)
      into v_antal, v_text
      from zeus_arende a
     where a.status in ('oppen', 'pagar') and a.klass <> 'info' and a.skapad_at < now() - make_interval(hours => v_timmar);
    if v_antal > 0 then
      v_sammanf := zeus_arende_oppna(jsonb_build_object(
        'klass', 'info', 'kalla', 'arende_sammanfattning', 'signatur', 'sammanfattning:' || v_dag, 'ansvarig', 'zeus',
        'rubrik', left('Ärenden som står öppna: ' || v_antal || ' (' || v_dag || ')', 200),
        'beskrivning', left('Sammanfattning (261) av öppna tekniska ärenden äldre än ' || v_timmar || ' timmar. Zeus utreder dem '
                            || 'själv; de som behöver ägaren är märkta. Ingen fråga per ärende.' || E'\n' || coalesce(v_text, ''), 4000),
        'nasta_atgard', 'Information till ägaren; inget att svara på.'));
    end if;
  end if;
  return jsonb_build_object('stangda', v_stangda, 'avslutade', v_avslutade, 'slappta', v_slappta, 'startade', v_startade,
                            'felade', v_felade, 'sammanfattning', v_sammanf);
end $function$;
-- Samma rättigheter som 261 (utöver ägaren bara service_role); ACL:en är oförändrad (efterkontrollen prövar den).
revoke all on function public.zeus_utredning_svep() from public, anon, authenticated;

-- ================================================================ 4. självtest
create or replace function public.zeus_selftest_utredning_markering_340()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna: målet och svepet har driftens ägare, rättigheter, säkerhet och search_path, och 049:s spärr för [RÅD står kvar',
    '2. målet: huvudet och svarsformatet är oförändrade, den citerade ärendetexten har ［ och ］ i stället för hakparenteser, och en text utan hakparenteser citeras ordagrant',
    '3. svepet startar en utredning för ett ärende med [RÅD-DOMARE] och ett med [SYSTEMKARTA] i rubriken, med neutraliserad text och utan spärr',
    '4. ett ärende som felar stoppar inte svepet: nästa ärende får sin utredning, felet loggas en gång med ärendets id, och ett andra svep loggar inte igen',
    '5. stoppvakten loggar inget svepfel (utredning_261_fel, del svep) med ett [RÅD-ärende i datat',
    '6. 306:s självtest är grönt med ett [RÅD-ärende i datat'];
  m text[] := array_fill(null::text, array[6]);
  del int;
  wsz uuid;
  a zeus_arende;
  x1 uuid;
  x2 uuid;
  g text;
  v_huvud text;
  v_citat text;
  v_format text := E'\n\nAvsluta svaret med exakt två rader:\nÅTGÄRD: KÖR_IGEN (orsaken är borta eller tillfällig), VÄNTA (orsaken är '
    || 'känd och måste rättas i Zeus först), AVFÄRDA (uppdraget är fel), STÄNG (inget att göra) eller ÄGAREN\n'
    || 'ORSAK: TEKNISK, BUDGET (över det gemensamma månadstaket), NYCKEL (en nyckel eller ett konto saknas) eller '
    || 'RIKTNING (projektets riktning). ÄGAREN gäller bara med BUDGET, NYCKEL eller RIKTNING.';
  v_markor text := '[RÅD-DOMARE] [RÅD:ekonom] [STYRELSE] [BYGGE] [PROJEKT] [SYSTEMKARTA] [IDÉUNDERLAG] [UTSKICK] '
    || '[KLASS:koda-stor] [UTREDNING 00000000-0000-0000-0000-000000000340] [TEXTLÄGE] BYGGE';
  r jsonb;
  n int;
  n0 int;
  u record;
  st record;
begin
  -- 1. Bara läsning.
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_utredning_mal(zeus_arende,integer,integer)'::regprocedure
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and not p.prosecdef
                   and p.provolatile = 's' and p.proconfig = array['search_path=public']) then
    m[1] := 'zeus_utredning_mal har fel ägare, rättigheter, säkerhet, volatilitet eller search_path';
  elsif not exists (select 1 from pg_proc p where p.oid = 'public.zeus_utredning_svep()'::regprocedure
                      and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                      and p.prosecdef and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
    m[1] := 'zeus_utredning_svep har fel ägare, rättigheter, säkerhet, volatilitet eller search_path';
  elsif position('new.rad_id is null and new.goal ~ ''\[RÅD'' then' in
                 (select p.prosrc from pg_proc p where p.oid = 'public.zeus_uppdrag_rad_guard()'::regprocedure)) = 0 then
    m[1] := '049:s spärr för märkningen [RÅD är ändrad eller saknas';
  elsif has_function_privilege('anon', 'public.zeus_selftest_utredning_markering_340()', 'execute')
        or has_function_privilege('authenticated', 'public.zeus_selftest_utredning_markering_340()', 'execute')
        or has_function_privilege('service_role', 'public.zeus_selftest_utredning_markering_340()', 'execute') then
    m[1] := 'en API-roll kan köra självtestet';
  end if;

  -- 2-6: arbetsytan zeus med två anropbara leverantörer och färska kvitton (som 261:s självtest), helt i en
  -- subtransaktion som rullas tillbaka; varje del i en egen subtransaktion inuti den.
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = standard where nyckel in ('utredning.tak_sek', 'utredning.max_forsok');
    wsz := (select id from zeus_workspaces where slug = 'zeus');
    update zeus_workspaces set status = 'aktiv', vaxel_pa = true,
           tillatna_leverantorer = array(select distinct y from unnest(tillatna_leverantorer || array['anthropic', 'openai']) y)
     where id = wsz;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), wsz, k, 'selftest 340', gen_random_uuid(), 'xxxx', 'fungerar'
      from unnest(array['anthropic', 'openai']) k
     where not exists (select 1 from zeus_secrets s where s.workspace_id = wsz and s.kind = k and s.aktiv
                         and s.status not in ('fel_nyckel', 'saldo_slut'));
    perform set_config('zeus.secret_fn', '', true);
    if to_regprocedure('public.zeus_testhjalp_modellbevis_279(text)') is not null then
      perform zeus_testhjalp_modellbevis_279('zeus');
    end if;
    if zeus_utredning_valj_modell(jsonb_build_object('leverantorer', '[]'::jsonb, 'modeller', '[]'::jsonb)) is null then
      raise exception 'selftest 340: ingen modell kan väljas för en utredning i arbetsytan zeus';
    end if;

    for del in 2..6 loop
      begin
        if del = 2 then
          -- Ett ärende med alla märkningar i rubrik, beskrivning och nästa åtgärd, och ett utan hakparenteser.
          x1 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'selftest340:mal',
                  'ansvarig', 'zeus', 'rubrik', left('Zeus har stannat: ' || v_markor, 200),
                  'beskrivning', 'Uppdraget ' || v_markor || ' ligger i felkön ] [ (självtest 340).',
                  'nasta_atgard', 'Zeus utreder stoppet [IDÉBEVAKNING] (261).'));
          select * into a from zeus_arende where id = x1;
          g := zeus_utredning_mal(a, 1, 2);
          v_huvud := '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök 1 av 2. '
                     || 'Ett uppdrag ligger i felkön. Avgör om felet är tillfälligt (kör igen), ligger i uppdraget (avfärda) eller i Zeus. '
                     || 'Ändra ingen kod, mergea inget och fråga ingen människa. Ärendet finns i blocket nedan.';
          v_citat := 'Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik || '. '
                     || a.beskrivning || ' Nästa åtgärd: ' || a.nasta_atgard;
          if left(g, length(v_huvud)) is distinct from v_huvud then
            m[2] := 'huvudet är ändrat: ' || left(g, 300);
          elsif right(g, length(v_format)) is distinct from v_format then
            m[2] := 'svarsformatet är ändrat';
          elsif g is distinct from v_huvud || zeus_miljo_underlag(translate(v_citat, '[]', '［］')) || v_format then
            m[2] := 'den citerade texten är inte ärendets text med ［ och ］: ' || left(substr(g, length(v_huvud) + 1), 300);
          elsif length(g) - length(replace(g, '[', '')) <> 3 or length(g) - length(replace(g, ']', '')) <> 3
                or substr(g, length(v_huvud) + 1) ~ '[][]' then
            m[2] := 'målet har hakparenteser utanför huvudet';
          elsif position('［RÅD-DOMARE］' in g) = 0 or position('［SYSTEMKARTA］' in g) = 0 then
            m[2] := 'märkningarna syns inte läsbart i den citerade texten';
          end if;
          x2 := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'selftest', 'signatur', 'selftest340:vanlig',
                  'ansvarig', 'zeus', 'rubrik', 'Självtest 340: ett vanligt ärende (utan märkning)',
                  'beskrivning', 'Fixtur för självtest 340. Rullas tillbaka.'));
          select * into a from zeus_arende where id = x2;
          g := zeus_utredning_mal(a, 2, 3);
          v_citat := 'Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik || '. '
                     || a.beskrivning || ' Nästa åtgärd: ' || a.nasta_atgard;
          if g is distinct from '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || a.id || '] Utred ett tekniskt ärende i Zeus (261), försök 2 av 3. '
                                || 'Utred händelsen, påverkan och orsaken. Ändra ingen kod, mergea inget och fråga ingen människa. '
                                || 'Ärendet finns i blocket nedan.' || zeus_miljo_underlag(v_citat) || v_format then
            m[2] := coalesce(m[2] || '; ', '') || 'ett ärende utan hakparenteser citeras inte ordagrant: ' || left(g, 300);
          end if;

        elsif del = 3 then
          x1 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'selftest340:rad',
                  'ansvarig', 'zeus', 'rubrik', 'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: självtest 340',
                  'beskrivning', 'Ett uppdrag ligger i felkön (självtest 340).', 'nasta_atgard', 'Zeus utreder stoppet (261).'));
          x2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'selftest340:karta',
                  'ansvarig', 'zeus', 'rubrik', 'Zeus har stannat: [TEXTLÄGE] [SYSTEMKARTA] IDE självtest 340',
                  'beskrivning', 'Ett uppdrag ligger i felkön (självtest 340).', 'nasta_atgard', 'Zeus utreder stoppet (261).'));
          -- Först i svepets ordning (högst tio per svep).
          update zeus_arende set skapad_at = '2000-01-01T00:00:00Z' where id in (x1, x2);
          r := zeus_utredning_svep();
          for u in select x.id, x.n, '[TEXTLÄGE] [KLASS:skriva] [UTREDNING ' || x.id || ']' as huvud, t.goal,
                          t.rad_id is null and t.workspace_id = wsz as vag
                     from (values (x1, '[RÅD-DOMARE]'), (x2, '[SYSTEMKARTA]')) x(id, n)
                     left join zeus_utredning z on z.arende_id = x.id and z.status = 'pagar'
                     left join agent_tasks t on t.id = z.task_id loop
            if u.goal is null then
              m[3] := coalesce(m[3] || '; ', '') || 'ingen utredning startades för ärendet med ' || u.n;
            elsif left(u.goal, length(u.huvud)) is distinct from u.huvud
                  or position(translate(u.n, '[]', '［］') in u.goal) = 0 or substr(u.goal, length(u.huvud) + 1) ~ '[][]'
                  or not coalesce(u.vag, false) then
              m[3] := coalesce(m[3] || '; ', '') || 'uppdraget för ärendet med ' || u.n || ' har fel mål eller väg: ' || left(u.goal, 200);
            end if;
          end loop;
          if exists (select 1 from agent_events e where e.event_type = 'utredning_261_fel' and e.data ->> 'arende' in (x1::text, x2::text)) then
            m[3] := coalesce(m[3] || '; ', '') || 'svepet loggade ett fel för ett av ärendena';
          end if;

        elsif del = 4 then
          -- Ärendet som felar: ett misslyckat försök 2 utan försök 1, så att starta (försök 2) krockar med det unika
          -- villkoret (arende_id, forsok) efter att uppdraget har lagts. Nästa ärende i ordningen är vanligt.
          x1 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest340:fel',
                  'ansvarig', 'zeus', 'rubrik', 'Självtest 340: ett ärende vars start felar',
                  'beskrivning', 'Fixtur för självtest 340. Rullas tillbaka.'));
          x2 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest340:nasta',
                  'ansvarig', 'zeus', 'rubrik', 'Självtest 340: nästa ärende',
                  'beskrivning', 'Fixtur för självtest 340. Rullas tillbaka.'));
          update zeus_arende set skapad_at = '2000-01-01T00:00:00Z' where id = x1;
          update zeus_arende set skapad_at = '2000-01-02T00:00:00Z' where id = x2;
          insert into zeus_utredning (arende_id, forsok, status, leverantor, modell, tak_sek, utfall, avslutad_at)
          values (x1, 2, 'misslyckad', 'selftest', 'selftest-340', 20, 'Självtest 340: försök 2 utan försök 1.', now());
          r := zeus_utredning_svep();
          n := (select count(*) from agent_events e where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep_arende'
                   and e.data ->> 'arende' = x1::text and e.data ->> 'felkod' = '23505');
          if not exists (select 1 from zeus_utredning z where z.arende_id = x2 and z.status = 'pagar') then
            m[4] := 'svepet fortsatte inte till nästa ärende: ' || coalesce(r::text, 'inget svar');
          elsif (select count(*) from zeus_utredning z where z.arende_id = x1) <> 1
                or exists (select 1 from agent_tasks t where t.goal like '%[UTREDNING ' || x1 || ']%') then
            m[4] := 'det felande försöket rullades inte tillbaka';
          elsif n <> 1 then
            m[4] := 'felet loggades ' || n || ' gånger med ärendets id och felkod 23505 (ska vara 1)';
          elsif coalesce((r ->> 'felade')::int, 0) < 1 then
            m[4] := 'svaret räknar inte det felande ärendet: ' || r::text;
          else
            -- Alla andra ärenden som svepet kan välja räknas som nyss felade, så att det felande ärendet (äldst) prövas
            -- först också i det andra svepet, oavsett hur många ärenden som står öppna.
            insert into agent_events (event_type, data)
            select 'utredning_261_fel', jsonb_build_object('del', 'svep_arende', 'arende', z.id, 'felkod', 'ZK340', 'fel', 'självtest 340 (ordningen)')
              from zeus_arende z
             where z.status = 'oppen' and z.klass in ('incident', 'arbete') and z.ansvarig <> 'agaren' and z.id <> x1;
            r := zeus_utredning_svep();
            n0 := (select count(*) from agent_events e where e.event_type = 'utredning_261_fel' and e.data ->> 'arende' = x1::text);
            if n0 <> 1 then
              m[4] := 'ett andra svep loggade felet igen (' || n0 || ' rader)';
            elsif coalesce((r ->> 'felade')::int, 0) < 1 then
              m[4] := 'det andra svepet prövade inte det felande ärendet: ' || r::text;
            end if;
          end if;

        elsif del = 5 then
          x1 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'selftest', 'signatur', 'selftest340:stoppvakt',
                  'ansvarig', 'zeus', 'rubrik', 'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: självtest 340',
                  'beskrivning', 'Ett uppdrag ligger i felkön (självtest 340).'));
          update zeus_arende set skapad_at = '2000-01-01T00:00:00Z' where id = x1;
          n0 := (select count(*) from agent_events e where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep');
          perform zeus_stoppvakt();
          n := (select count(*) from agent_events e where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep');
          if n <> n0 then
            m[5] := 'stoppvakten loggade ett svepfel: ' || coalesce((select e.data ->> 'fel' from agent_events e
                      where e.event_type = 'utredning_261_fel' and e.data ->> 'del' = 'svep' order by e.id desc limit 1), '?');
          elsif not exists (select 1 from zeus_utredning z where z.arende_id = x1 and z.status = 'pagar') then
            m[5] := 'stoppvaktens svep startade ingen utredning för [RÅD-ärendet';
          end if;

        elsif del = 6 then
          x1 := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt', 'signatur', 'selftest340:306',
                  'ansvarig', 'zeus', 'rubrik', 'Zeus har stannat: [RÅD-DOMARE] IDÉ ATT BEDÖMA: självtest 340',
                  'beskrivning', 'Ett uppdrag ligger i felkön (självtest 340).'));
          update zeus_arende set skapad_at = '2000-01-01T00:00:00Z' where id = x1;
          select count(*) filter (where s.ok is true) as gron, count(*) as alla,
                 string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
            into st from zeus_selftest_underlagshinder_306() s;
          if st.alla <> 10 or st.gron <> 10 then
            m[6] := '306: ' || st.gron || '/' || st.alla || ': ' || left(coalesce(st.roda, ''), 400);
          end if;
        end if;
        raise exception using errcode = 'ZK340', message = 'prov 340 rullas tillbaka';
      exception
        when sqlstate 'ZK340' then null;
        when others then m[del] := left(coalesce(m[del] || '; ', '') || 'avbröts: ' || sqlerrm, 500);
      end;
    end loop;
    raise exception using errcode = 'ZK340', message = 'prov 340 rullas tillbaka';
  exception
    when sqlstate 'ZK340' then null;
    when others then
      for del in 2..6 loop
        m[del] := left(coalesce(m[del] || '; ', '') || 'avbröts: ' || sqlerrm, 500);
      end loop;
  end;

  for del in 1..6 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_utredning_markering_340() from public, anon, authenticated, service_role;

-- ================================================================ 5. efterkontroll
do $efter340$
declare
  f record;
  st record;
begin
  for f in select * from (values
      ('zeus_utredning_mal(zeus_arende,integer,integer)', 'b24725c284e773c21b70aae38fe04db3', false, '{postgres=X/postgres}', 's'),
      ('zeus_utredning_svep()', 'd311b7fdba3d120df45b9ca3f47df821', true, '{postgres=X/postgres,service_role=X/postgres}', 'v')
    ) v(sig, egen, secdef, acl, vol)
  loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and md5(pg_get_functiondef(p.oid)) = f.egen
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = f.acl and p.prosecdef = f.secdef
                     and p.provolatile::text = f.vol and p.proconfig = array['search_path=public']) then
      raise exception '340: % har inte 340:s källa, ägare, ACL, security, volatilitet och search_path', f.sig;
    end if;
  end loop;
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = 'public.zeus_selftest_utredning_markering_340()'::regprocedure)
       is distinct from 'b48c5d01cbe761279658598699e8af09'
     or has_function_privilege('anon', 'public.zeus_selftest_utredning_markering_340()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_selftest_utredning_markering_340()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_selftest_utredning_markering_340()', 'execute') then
    raise exception '340: självtestet har en annan källa eller kan köras av en API-roll';
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_utredning_markering_340() s;
  if st.alla <> 6 or st.gron <> 6 then
    raise exception '340: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter340$;
