-- Återställning av 340: zeus_utredning_mal blir 261:s kropp och zeus_utredning_svep 269:s kropp, ordagrant som i drift
-- (md5 93878d7d och 183d3ed3), och självtestet zeus_selftest_utredning_markering_340 tas bort. Ägare, ACL och search_path
-- bevaras av create or replace och prövas efteråt. Loggraderna (agent_events utredning_261_fel, del svep_arende) står
-- kvar; inga data ändras. Efter återställningen faller svepet igen på ett ärende med en märkning i texten (driftens
-- läge 2026-11-20).
-- Kör: psql -1 -v ON_ERROR_STOP=1 -f supabase/rollback/340_utredning_markering.sql (filen tål också körning utan -1;
-- varje sats ersätter bara en definition).
-- Källkontroll först: varje funktion är 340:s eller redan driftens, och självtestet saknas eller är 340:s. En andra
-- körning ändrar ingenting.

do $kalla340r$
declare
  f record;
  d text;
begin
  for f in select * from (values
      ('zeus_utredning_mal(zeus_arende,integer,integer)', 'b24725c284e773c21b70aae38fe04db3', '93878d7d73d7c92f59ebec56dbb7f72a'),
      ('zeus_utredning_svep()', 'd311b7fdba3d120df45b9ca3f47df821', '183d3ed3cbe5e9449327f82766df9643')
    ) v(sig, egen, drift)
  loop
    if to_regprocedure('public.' || f.sig) is null then
      raise exception 'zeus_spärr: återställningen av 340: % saknas; ingenting ändrat', f.sig;
    end if;
    select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = to_regprocedure('public.' || f.sig);
    if d is distinct from f.egen and d is distinct from f.drift then
      raise exception 'zeus_spärr: återställningen av 340: okänd källa för % (md5 %); ingenting ändrat', f.sig, d;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_utredning_markering_340()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_utredning_markering_340()'))
         is distinct from 'b48c5d01cbe761279658598699e8af09' then
    raise exception 'zeus_spärr: återställningen av 340: okänd källa för zeus_selftest_utredning_markering_340(); ingenting ändrat';
  end if;
end $kalla340r$;

-- 261:s zeus_utredning_mal ordagrant (md5 93878d7d73d7c92f59ebec56dbb7f72a).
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
    || zeus_miljo_underlag('Ärende ' || a.id || ' (' || a.klass || ', ' || a.kalla || ', ' || a.signatur || '): ' || a.rubrik
                           || '. ' || a.beskrivning || coalesce(' Nästa åtgärd: ' || a.nasta_atgard, '')
                           || coalesce(' Order: ' || a.order_id, '') || coalesce(' Uppdrag: ' || a.task_id, ''))
    || E'\n\nAvsluta svaret med exakt två rader:\nÅTGÄRD: KÖR_IGEN (orsaken är borta eller tillfällig), VÄNTA (orsaken är '
    || 'känd och måste rättas i Zeus först), AVFÄRDA (uppdraget är fel), STÄNG (inget att göra) eller ÄGAREN\n'
    || 'ORSAK: TEKNISK, BUDGET (över det gemensamma månadstaket), NYCKEL (en nyckel eller ett konto saknas) eller '
    || 'RIKTNING (projektets riktning). ÄGAREN gäller bara med BUDGET, NYCKEL eller RIKTNING.', 6000)
$function$;

-- 269:s zeus_utredning_svep ordagrant (md5 183d3ed3cbe5e9449327f82766df9643).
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
  for r in
    select a.id from zeus_arende a
     where a.status = 'oppen' and a.klass in ('incident', 'arbete') and a.ansvarig <> 'agaren'
       and (a.klass = 'incident' or a.ansvarig = 'zeus')
       and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status in ('pagar', 'klar', 'avbruten'))
       and (select count(*) from zeus_utredning u where u.arende_id = a.id)
           < least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3)
     order by a.skapad_at limit 10
  loop
    if zeus_utredning_starta(r.id, 'svep') is not null then
      v_startade := v_startade + 1;
    end if;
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
                            'sammanfattning', v_sammanf);
end $function$;

drop function if exists public.zeus_selftest_utredning_markering_340();

do $efter340r$
declare
  f record;
begin
  for f in select * from (values
      ('zeus_utredning_mal(zeus_arende,integer,integer)', '93878d7d73d7c92f59ebec56dbb7f72a', false, '{postgres=X/postgres}', 's'),
      ('zeus_utredning_svep()', '183d3ed3cbe5e9449327f82766df9643', true, '{postgres=X/postgres,service_role=X/postgres}', 'v')
    ) v(sig, drift, secdef, acl, vol)
  loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and md5(pg_get_functiondef(p.oid)) = f.drift and pg_get_userbyid(p.proowner) = 'postgres'
                     and p.proacl::text = f.acl and p.prosecdef = f.secdef and p.provolatile::text = f.vol
                     and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: återställningen av 340: % blev inte driftens version', f.sig;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_utredning_markering_340()') is not null then
    raise exception 'zeus_spärr: återställningen av 340: självtestet finns kvar';
  end if;
end $efter340r$;
