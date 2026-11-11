-- 284: merge- och installationslarm utreds inte automatiskt (ägarbeslut Tobias 2026-11-11, åtgärdsplanen K1).
-- Kräver 261. C-listad: ändrar vad som följer på larmen i 217/253/277 och kräver ägarens ja.
--
-- Varför: sedan 2026-11-07 har stoppvaktens svep lagt ett betalt utredningsuppdrag per larm om en merge eller en
-- installation. 161 utredningar på fyra dygn, 102 misslyckade, och kön fylldes av dem
-- (docs/granskning/ZEUS_GRANSKNING.md, B07 och B08).
--
-- Vad som ändras:
--   1. zeus_utredning_undantagen(kalla): sant för merge_vakt och ddl_vakt. Hårdkodad med avsikt: en ändring ska
--      vara en granskad migrering, inte en inställning.
--   2. zeus_utredning_starta får ETT tillägg direkt efter sin första kontroll. Ett öppet ärende från en undantagen
--      källa får ingen utredning. Det blir en öppen loggrad (klass info) och väljs därmed inte av svepet igen.
--      Tillägget sätts in i den definition som är installerad, i stället för att hela funktionen skrivs om:
--      261 är i drift, men 269 (ännu inte i drift) skriver om samma funktion. Båda får samma tillägg, och ingen
--      av dem skrivs över. Saknas den väntade raden att sätta in efter stoppar migreringen utan ändring.
--   3. Engångsstädning: köade utredningar för de två källorna avbryts, och deras öppna ärenden stängs. Ärenden
--      som ligger hos ägaren, har en utredning som körs eller håller en order väntande lämnas orörda.
--
-- Vad som inte ändras: larmen själva (zeus_merge_vakt, zeus_ddl_vakt) öppnar och loggar ärenden som förut. Svepet
-- (zeus_utredning_svep) är orört, också dess billiga stängning av mergeärenden som GitHubs rapport godkänner.
-- Andra källor (stoppvakt, beteendevakt med flera) utreds som förut. Inget raderas.
--
-- En senare migrering som skriver om zeus_utredning_starta utan tillägget tar bort undantaget. Driftflödet kör
-- bara de självtester som den installerade filen själv skapar, så självtestet nedan stoppar inte en sådan
-- installation. Därför har 269 en egen spärr överst: den stannar, innan något ändras, om 284 är installerad.
--
-- Återställning: supabase/rollback/284_larm_utreds_inte_automatiskt.sql tar bort tillägget ur den installerade
-- definitionen. Stängda ärenden och avbrutna utredningar finns kvar som historik och öppnas inte.

do $ordning284$ begin
  if to_regprocedure('zeus_utredning_starta(uuid,text)') is null
     or to_regprocedure('zeus_utredning_avbryt_uppdrag(uuid,text)') is null
     or to_regclass('zeus_utredning_hall') is null then
    raise exception '284 kräver 261';
  end if;
end $ordning284$;

create or replace function zeus_utredning_undantagen(p_kalla text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_kalla in ('merge_vakt', 'ddl_vakt'), false)
$$;
revoke all on function zeus_utredning_undantagen(text) from public, anon, authenticated, service_role;

-- Tillägget i zeus_utredning_starta. Rättigheter, ägare och övrig text i funktionen bevaras av create or replace.
do $tillagg284$
declare
  v_def text := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
  v_fore text := (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_utredning_starta(uuid,text)'::regprocedure);
  v_ankare text := $ankare$  if a.id is null or a.status <> 'oppen' or a.klass = 'info' or a.ansvarig = 'agaren'
     or (a.klass = 'arbete' and a.ansvarig <> 'zeus') then
    return null;
  end if;
$ankare$;
  v_tillagg text := $tillagg$  -- 284 (ägarbeslut 2026-11-11): merge- och installationslarm utreds inte automatiskt. Larmet står kvar som en
  -- öppen loggrad (klass info), så att svepet inte väljer det igen. Ingen utredning, inget uppdrag, ingen fråga.
  if zeus_utredning_undantagen(a.kalla) then
    update zeus_arende
       set klass = 'info', uppdaterad_at = now(),
           nasta_atgard = 'Loggat larm (284): utreds inte automatiskt. Köägaren går igenom det i sitt pass.',
           underlag = underlag || jsonb_build_object('undantag_284', to_char(now() at time zone 'utc', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'))
     where id = a.id;
    return null;
  end if;
$tillagg$;
  n int;
begin
  if position(v_tillagg in v_def) > 0 then
    raise notice '284: zeus_utredning_starta har redan tillägget (md5 %). Ingen ändring.', v_fore;
    return;
  end if;
  if position('zeus_utredning_undantagen' in v_def) > 0 then
    raise exception '284: zeus_utredning_starta nämner undantaget men har inte tilläggets exakta text (md5 %). Ingenting ändrat.', v_fore;
  end if;
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '284: zeus_utredning_starta har en okänd källtext (md5 %): raden att sätta in efter finns % gånger. Ingenting ändrat.', v_fore, n;
  end if;
  execute replace(v_def, v_ankare, v_ankare || v_tillagg);
  raise notice '284: zeus_utredning_starta fick tillägget (md5 före %, efter %)', v_fore,
    (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_utredning_starta(uuid,text)'::regprocedure);
end $tillagg284$;

-- ================================================================ engångsstädning
do $stadning284$
declare
  r record;
  v_utr int := 0;
  v_ar int := 0;
begin
  -- Köade utredningar för de undantagna källorna. Bara uppdrag som väntar eller har fallit avbryts; ett uppdrag
  -- som körs får gå klart.
  for r in
    select u.id, u.task_id
      from zeus_utredning u join zeus_arende a on a.id = u.arende_id
     where u.status = 'pagar' and zeus_utredning_undantagen(a.kalla)
       and not exists (select 1 from agent_tasks t
                        where t.id = u.task_id and t.status in ('claimed', 'running', 'waiting_approval'))
     order by u.skapad_at
     for update of u
  loop
    if r.task_id is not null then
      perform zeus_utredning_avbryt_uppdrag(r.task_id, 'Avbruten enligt ägarbeslut 2026-11-11 (284).');
    end if;
    update zeus_utredning
       set status = 'avbruten', avslutad_at = now(),
           utfall = 'Avbruten i klump enligt ägarbeslut 2026-11-11 (284): merge- och installationslarm utreds inte automatiskt.'
     where id = r.id;
    v_utr := v_utr + 1;
  end loop;
  -- Öppna ärenden från de två källorna stängs. Undantag: ärenden hos ägaren, ärenden med en utredning som
  -- fortfarande körs och ärenden som en order väntar på.
  update zeus_arende a
     set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
         utfall = left(coalesce(a.utfall || ' ', '')
                       || 'Stängt i klump enligt ägarbeslut 2026-11-11 (284). Ärendet utreddes inte automatiskt.', 2000)
   where a.status in ('oppen', 'pagar') and zeus_utredning_undantagen(a.kalla) and a.ansvarig <> 'agaren'
     and not exists (select 1 from zeus_utredning u where u.arende_id = a.id and u.status = 'pagar')
     and not exists (select 1 from zeus_utredning_hall h where h.arende_id = a.id and h.slappt_at is null);
  get diagnostics v_ar = row_count;
  raise notice '284: % köade utredningar avbrutna, % ärenden stängda', v_utr, v_ar;
end $stadning284$;

-- ================================================================ självtest
create or replace function zeus_selftest_larm_utreds_inte_284()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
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
end $$;
revoke all on function zeus_selftest_larm_utreds_inte_284() from public, anon, authenticated, service_role;
