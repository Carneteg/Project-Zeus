-- Återställning av 335: zeus_utredning_starta och zeus_selftest_larm_utreds_inte_284 blir driftens definitioner före
-- 335 ordagrant (md5 e10e2b77 och 1f218bf2), cronjobbet zeus-kvitto-startvag-skriva-335 avregistreras och 335:s
-- sex funktioner tas bort. Inställningarna kvitto.startvag_335_per_dygn och utredning.kontrollprov_timmar tas bort bara
-- om de står på standardvärdet (ett ändrat värde står kvar). Inga data rörs: startkort som 335 har lagt (Startprov (335)) sköts av 273 som andra
-- kort, loggraderna i zeus_sjalvandring (startvag335:*, kontrollprov:*) står kvar som historik, och ärenden som 335
-- har gett ansvarig claude står kvar; svepet tar dem igen och frågar då ägaren som före 335 (261, kategori nyckel) när
-- ingen modell kan väljas. Ägarfrågor som 335 har lagt vid tidsgränsen (kategori konto) står kvar.
-- Källkontroll först: definitionerna är 335:s eller redan driftens, och de nya funktionerna är 335:s eller saknas.
-- En andra körning ändrar ingenting.

do $kalla335r$
declare
  v text;
  r record;
begin
  v := md5(pg_get_functiondef('public.zeus_utredning_starta(uuid,text)'::regprocedure));
  if v not in ('e10e2b7752cbddf84d3b710592005303', '9197f245971f91070d4fba52c0f1a884') then
    raise exception 'zeus_spärr: återställning 335: zeus_utredning_starta har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  v := md5(pg_get_functiondef('public.zeus_selftest_larm_utreds_inte_284()'::regprocedure));
  if v not in ('1f218bf221dd035181d749c389d17556', '6f873f0e32a5d39cf9b3c4b42b97b140') then
    raise exception 'zeus_spärr: återställning 335: zeus_selftest_larm_utreds_inte_284 har en okänd källtext (md5 %). Ingenting ändrat.', v;
  end if;
  for r in select * from (values
      ('zeus_kvitto_startvag_kandidater_335(text)', 'd4df3f2a2105385a74b9c3369fbfe79c'),
      ('zeus_kvitto_startvag_skriva_335(text)', '8c267b62e7eb8c80936852d1848b1770'),
      ('zeus_utredning_kontrollprov_behovs_335(jsonb)', 'a9588a3c47b45c88953fe361e5a1b2f5'),
      ('zeus_utredning_kontrollprov_hinder_335(jsonb)', '676f13a02ec591f453559281286b1573'),
      ('zeus_utredning_kontrollprov_fraga_335(uuid,text,text)', '34edbcc7a4d7676f9347d6ded7d36897'),
      ('zeus_selftest_kontrollprov_335()', '964ce76f9d3cbbdfbb069a908cf9c1ff')) x(fn, md5) loop
    if to_regprocedure('public.' || r.fn) is not null
       and md5(pg_get_functiondef(to_regprocedure('public.' || r.fn))) is distinct from r.md5 then
      raise exception 'zeus_spärr: återställning 335: % har en okänd källtext. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kalla335r$;

-- Cronjobbet först, så att startvägen inte körs mellan stegen. cron.job finns inte i CI:s stubbar.
do $cron335r$
begin
  if to_regprocedure('cron.unschedule(text)') is not null and to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-kvitto-startvag-skriva-335') then
      perform cron.unschedule('zeus-kvitto-startvag-skriva-335');
    end if;
  end if;
end $cron335r$;

-- zeus_utredning_starta före 335 (261/269 med 284:s tillägg), ordagrant som pg_get_functiondef i drift.
CREATE OR REPLACE FUNCTION public.zeus_utredning_starta(p_arende uuid, p_via text DEFAULT 'svep'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a zeus_arende;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_tak numeric := least(greatest(coalesce((zeus_installning('utredning.tak_sek') #>> '{}')::numeric, 20), 1), 500);
  v_n int;
  v_inbl jsonb;
  v_val jsonb;
  v_task uuid;
  v_id uuid;
begin
  if zeus_incident_261_av() or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) or v_max = 0 then
    return null;
  end if;
  select * into a from zeus_arende where id = p_arende for update;
  if a.id is null or a.status <> 'oppen' or a.klass = 'info' or a.ansvarig = 'agaren'
     or (a.klass = 'arbete' and a.ansvarig <> 'zeus') then
    return null;
  end if;
  -- 284 (ägarbeslut 2026-11-11): merge- och installationslarm utreds inte automatiskt. Larmet står kvar som en
  -- öppen loggrad (klass info), så att svepet inte väljer det igen. Ingen utredning, inget uppdrag, ingen fråga.
  if zeus_utredning_undantagen(a.kalla) then
    update zeus_arende
       set klass = 'info', uppdaterad_at = now(),
           nasta_atgard = 'Loggat larm (284): utreds inte automatiskt. Köägaren går igenom det i sitt pass.',
           underlag = underlag || jsonb_build_object('undantag_284', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
     where id = a.id;
    return null;
  end if;
  -- Dedupe: en pågående per ärende, en klar eller ångrad startas aldrig om, högst v_max försök.
  if exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status in ('pagar', 'klar', 'avbruten')) then
    return null;
  end if;
  select count(*) into v_n from zeus_utredning u where u.arende_id = a.id;
  if v_n >= v_max then
    return null;
  end if;
  v_inbl := zeus_utredning_inblandade(a.id);
  v_val := zeus_utredning_valj_modell(v_inbl);
  if v_val is null then
    -- Ingen modell kan anropas i arbetsytan zeus: en nyckel saknas (BK-C). Ingen fråga; ärendet säger det.
    update zeus_arende
       set ansvarig = 'agaren', uppdaterad_at = now(),
           nasta_atgard = 'Behöver ägaren (261, nyckel): ingen modell kan anropas för utredningen i arbetsytan zeus. Lägg till en nyckel.',
           utfall = left(coalesce(utfall || ' ', '') || 'Utredningen kunde inte starta: ingen anropbar modell (261).', 2000)
     where id = a.id;
    perform zeus_utredning_logga('utredning', a.project_id, 'agaren:' || a.id, 'oppen', 'agaren',
      'Ärendet kan inte utredas: ingen modell kan anropas i arbetsytan zeus. Orsaken är en nyckel; ärendet behöver ägaren (261).',
      jsonb_build_object('arende', a.id, 'orsak', 'nyckel', 'inblandade', v_inbl));
    perform zeus_utredning_agarfraga_269(a.id);
    return null;
  end if;
  insert into agent_tasks (goal, workspace_id)
  values (zeus_utredning_mal(a, v_n + 1, v_max), (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_task;
  insert into zeus_utredning (arende_id, forsok, task_id, leverantor, modell, uteslutna, avslappad, tak_sek)
  values (a.id, v_n + 1, v_task, v_val ->> 'leverantor', v_val ->> 'modell',
          array(select jsonb_array_elements_text(v_inbl -> 'leverantorer')), (v_val ->> 'avslappad')::boolean, v_tak)
  returning id into v_id;
  update zeus_arende
     set status = 'pagar', forsok = forsok + 1, uppdaterad_at = now(),
         nasta_atgard = left('Utredning (261) ' || (v_n + 1) || ' av ' || v_max || ' pågår med ' || (v_val ->> 'leverantor') || '/'
                             || (v_val ->> 'modell') || ', tak ' || v_tak || ' kr.', 1000)
   where id = a.id;
  perform zeus_utredning_logga('utredning', a.project_id, 'utredning:' || v_id, a.status, 'pagar',
    'Zeus utreder ärendet själv (261) med ' || (v_val ->> 'leverantor') || '/' || (v_val ->> 'modell')
    || case when (v_val ->> 'avslappad')::boolean then ' (ingen annan leverantör kan anropas: en annan modell hos en inblandad leverantör)'
            else ', en annan leverantör än de inblandade' end
    || ', tak ' || v_tak || ' kr, försök ' || (v_n + 1) || ' av ' || v_max || '.',
    jsonb_build_object('arende', a.id, 'utredning', v_id, 'task', v_task, 'leverantor', v_val ->> 'leverantor',
                       'modell', v_val ->> 'modell', 'avslappad', (v_val ->> 'avslappad')::boolean, 'tak_sek', v_tak,
                       'inblandade', v_inbl, 'via', p_via));
  insert into agent_events (task_id, event_type, data)
  values (v_task, 'utredning_261_start', jsonb_build_object('arende', a.id, 'utredning', v_id, 'leverantor', v_val ->> 'leverantor',
                                                             'modell', v_val ->> 'modell', 'avslappad', (v_val ->> 'avslappad')::boolean,
                                                             'tak_sek', v_tak, 'via', p_via));
  return v_id;
end $function$;

-- 284:s självtest före 335, ordagrant som pg_get_functiondef i drift.
CREATE OR REPLACE FUNCTION public.zeus_selftest_larm_utreds_inte_284()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  v_arende uuid;
  v_utr uuid;
  a zeus_arende;
  n_uppdrag bigint;
  v_kalla text;
begin
  -- 1. Undantaget gäller de två larmkällorna och ingen annan.
  test := '1. undantaget gäller merge_vakt och ddl_vakt och ingen annan källa';
  ok := zeus_utredning_undantagen('merge_vakt') and zeus_utredning_undantagen('ddl_vakt')
        and not zeus_utredning_undantagen('stoppvakt') and not zeus_utredning_undantagen('beteendevakt')
        and not zeus_utredning_undantagen('') and not zeus_utredning_undantagen(null);
  detalj := case when ok then 'ok' else 'predikatet ger fel svar' end; return next;

  -- 2 och 3. Ett öppet larmärende får ingen utredning och inget uppdrag. Det blir en öppen loggrad, och ett
  --          andra anrop ändrar ingenting.
  foreach v_kalla in array array['merge_vakt', 'ddl_vakt'] loop
    msg := null;
    begin
      perform set_config('zeus.incident_261_prov', '', true);
      perform set_config('zeus.modellbudget_prov', '', true);
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', v_kalla,
        'signatur', 'selftest284:' || v_kalla, 'ansvarig', 'claude', 'rubrik', 'Självtest 284: larmärende',
        'beskrivning', 'Fixtur för självtest 284. Rullas tillbaka.'));
      select count(*) into n_uppdrag from agent_tasks;
      v_utr := zeus_utredning_starta(v_arende, 'selftest284');
      select * into a from zeus_arende where id = v_arende;
      if v_utr is not null then
        msg := 'larmärendet fick en utredning';
      elsif exists (select 1 from zeus_utredning u where u.arende_id = v_arende) then
        msg := 'en utredningsrad skapades';
      elsif (select count(*) from agent_tasks) <> n_uppdrag then
        msg := 'ett uppdrag lades';
      elsif a.status <> 'oppen' or a.klass <> 'info' or a.ansvarig <> 'claude' or a.forsok <> 0
            or a.nasta_atgard not like 'Loggat larm (284)%' or not (a.underlag ? 'undantag_284') then
        msg := 'ärendet blev inte en öppen loggrad: ' || a.status || '/' || a.klass || '/' || a.ansvarig;
      elsif zeus_utredning_starta(v_arende, 'selftest284') is not null
            or (select count(*) from agent_tasks) <> n_uppdrag then
        msg := 'ett andra anrop startade något';
      end if;
      raise exception 'zeus_selftest_rollback';
    exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
    end;
    test := case v_kalla when 'merge_vakt' then '2. ett mergelarm utreds inte och blir en öppen loggrad'
                         else '3. ett installationslarm utreds inte och blir en öppen loggrad' end;
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  end loop;

  -- 4. En annan källa går förbi undantaget. Antingen startar utredningen, eller så flyttas ärendet till ägaren
  --    för att ingen modell kan anropas. Båda utfallen visar att undantaget inte träffade.
  msg := null;
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'stoppvakt',
      'signatur', 'selftest284:annan', 'ansvarig', 'zeus', 'rubrik', 'Självtest 284: annat ärende',
      'beskrivning', 'Fixtur för självtest 284. Rullas tillbaka.'));
    v_utr := zeus_utredning_starta(v_arende, 'selftest284');
    select * into a from zeus_arende where id = v_arende;
    if a.klass <> 'incident' or a.underlag ? 'undantag_284' then
      msg := 'ett vanligt ärende behandlades som undantaget';
    elsif v_utr is null and not (a.ansvarig = 'agaren' and a.nasta_atgard like 'Behöver ägaren (261, nyckel)%') then
      msg := 'ett vanligt ärende stoppades utan skäl: ' || a.status || '/' || a.ansvarig;
    elsif v_utr is not null and a.status <> 'pagar' then
      msg := 'utredningen startade men ärendet är ' || a.status;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '4. andra källor utreds som förut'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Ett larmärende som redan ligger hos ägaren rörs inte.
  msg := null;
  begin
    perform set_config('zeus.incident_261_prov', '', true);
    perform set_config('zeus.modellbudget_prov', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    v_arende := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'merge_vakt',
      'signatur', 'selftest284:agaren', 'ansvarig', 'agaren', 'rubrik', 'Självtest 284: hos ägaren',
      'beskrivning', 'Fixtur för självtest 284. Rullas tillbaka.'));
    v_utr := zeus_utredning_starta(v_arende, 'selftest284');
    select * into a from zeus_arende where id = v_arende;
    if v_utr is not null or a.klass <> 'incident' or a.ansvarig <> 'agaren' or a.underlag ? 'undantag_284' then
      msg := 'ett ärende hos ägaren ändrades';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '5. ett larmärende hos ägaren rörs inte'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Rättigheterna är som i 261, och den nya funktionen kan inte anropas genom API:t.
  test := '6. rättigheterna är som i 261';
  ok := not has_function_privilege('anon', 'zeus_utredning_starta(uuid,text)', 'execute')
        and not has_function_privilege('authenticated', 'zeus_utredning_starta(uuid,text)', 'execute')
        and has_function_privilege('service_role', 'zeus_utredning_starta(uuid,text)', 'execute')
        and not has_function_privilege('anon', 'zeus_utredning_undantagen(text)', 'execute')
        and not has_function_privilege('authenticated', 'zeus_utredning_undantagen(text)', 'execute')
        and not has_function_privilege('service_role', 'zeus_utredning_undantagen(text)', 'execute')
        and not has_function_privilege('anon', 'zeus_selftest_larm_utreds_inte_284()', 'execute')
        and not has_function_privilege('authenticated', 'zeus_selftest_larm_utreds_inte_284()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$;

drop function if exists public.zeus_selftest_kontrollprov_335();
drop function if exists public.zeus_utredning_kontrollprov_fraga_335(uuid, text, text);
drop function if exists public.zeus_utredning_kontrollprov_hinder_335(jsonb);
drop function if exists public.zeus_utredning_kontrollprov_behovs_335(jsonb);
drop function if exists public.zeus_kvitto_startvag_skriva_335(text);
drop function if exists public.zeus_kvitto_startvag_kandidater_335(text);
-- Nycklarna införs av 335; en rad med dem kan bara komma från en installation av 335. Står värdet på standard tas raden
-- bort; ett ändrat värde (ägarens val) står kvar.
delete from zeus_installningar where nyckel in ('kvitto.startvag_335_per_dygn', 'utredning.kontrollprov_timmar') and varde = standard;

do $efter335r$
begin
  if md5(pg_get_functiondef('public.zeus_utredning_starta(uuid,text)'::regprocedure)) is distinct from 'e10e2b7752cbddf84d3b710592005303'
     or md5(pg_get_functiondef('public.zeus_selftest_larm_utreds_inte_284()'::regprocedure)) is distinct from '1f218bf221dd035181d749c389d17556' then
    raise exception 'zeus_spärr: återställning 335: definitionerna blev inte driftens före 335';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = 'public.zeus_utredning_starta(uuid,text)'::regprocedure
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}') then
    raise exception 'zeus_spärr: återställning 335: zeus_utredning_starta fick fel ACL';
  end if;
end $efter335r$;
