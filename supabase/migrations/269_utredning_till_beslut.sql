-- 269: Tobias 2026-11-08, punkt 1. Sista försöket får aldrig försvinna i loggen.
-- Ingen ny modellkörning, ingen höjd budget/försöksgräns. Kräver 261 och 266.
-- C-listad produktionsmigration: Gemini-review, grenprov, rollback-prov och Tobias ja.
do $ordning$ begin
  if to_regprocedure('zeus_utredning_verktygskompatibel(text,text)') is null then
    raise exception '269 kräver 266';
  end if;
end $ordning$;
-- 284 (ägarbeslut Tobias 2026-11-11, omskrivning Tobias 2026-11-13 "ja till omskrivning av 131, 222, 269"): 269 skriver om
-- zeus_utredning_starta. Är 284 installerad (drift) läggs 284:s tillägg tillbaka direkt efter omskrivningen, med
-- 284:s egen ankarrad och exakta text (blocket $tillagg269$ nedan). Körs 269 före 284 (migrationskedjan) gör
-- blocket ingenting, och 284 lägger in tillägget själv. Så får funktionen samma innehåll i båda ordningarna.

create or replace function zeus_utredning_agarfraga_269(p_arende uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  a zeus_arende;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_id uuid; v_n int; v_orsak text; v_forslag text; v_kategori text;
begin
  select * into a from zeus_arende where id = p_arende for update;
  if a.id is null or a.status <> 'oppen' or a.klass = 'info' then return null; end if;
  if exists (select 1 from zeus_utredning where arende_id = a.id and status = 'pagar') then return null; end if;
  select count(*) into v_n from zeus_utredning where arende_id = a.id and status = 'misslyckad';
  if a.ansvarig <> 'agaren' and (v_max = 0 or v_n < v_max) then return null; end if;
  -- Låset på ärendet serialiserar både slutavräkning och backfill. Även besvarad fråga räknas:
  -- ett nej eller ett manuellt rättningsbeslut ger aldrig ett nytt betalt försök.
  select id into v_id from zeus_agarbeslut where bunt = 'utredning269:' || a.id order by skapad_at limit 1;
  if v_id is not null then return v_id; end if;
  -- Bevara en verklig äldre riktningsfråga för en byggorder; en loggrad utan fråga räcker inte.
  select b.id into v_id from zeus_sjalvandring s
    join zeus_agarbeslut b on b.id::text = s.bevis ->> 'fraga'
   where s.vad = 'utredning' and s.nyckel = 'riktning:' || a.id order by b.skapad_at limit 1;
  if v_id is not null then return v_id; end if;
  -- Fasta diagnoser: rå modelltext eller felmeddelanden kan innehålla hemligheter.
  v_orsak := case
    when exists (select 1 from zeus_utredning u join agent_tasks t on t.id=u.task_id
                  where u.arende_id=a.id and t.error like '%utredning_modell_otillganglig (taktgrans)%')
      then 'Leverantörens anropsgräns stoppade minst ett försök (429).'
    when exists (select 1 from zeus_utredning u join agent_tasks t on t.id=u.task_id
                  where u.arende_id=a.id and t.error like '%insufficient_balance%')
      then 'Leverantören nekade ett försök på grund av saldo (402).'
    when a.ansvarig='agaren' then 'Utredningen kräver en ägaråtgärd; se ärendets verifierade underlag.'
    else 'Utredningen gav inget godkänt resultat inom försöksgränsen.' end;
  v_kategori := case
    when exists(select 1 from zeus_utredning where arende_id=a.id and orsak='budget') then 'budget_over_mandat'
    when exists(select 1 from zeus_utredning where arende_id=a.id and orsak='nyckel')
      or a.nasta_atgard like 'Behöver ägaren (261, nyckel)%' then 'nyckel'
    else 'riktning' end;
  v_forslag := case v_kategori
    when 'nyckel' then 'Kontrollera och rätta anslutningen under Nycklar. Nyckelvärden skrivs bara där, aldrig i kommentaren.'
    when 'budget_over_mandat' then 'Ta ställning till det gemensamma taket eller behåll stoppet. Ett ja här ändrar ingen budget.'
    else 'Prioritera manuell rättning av Codex och nytt testbevis. Ingen automatisk omkörning eller utökad försöksgräns.' end;
  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ','ovrigt','fragat_av','zeus','project_id',a.project_id,'prioritet','hog','kategori',v_kategori,
    'bunt','utredning269:' || a.id,
    'rubrik','Utredning behöver ditt beslut: ' || left(a.rubrik,160),
    'forklaring','Ärende ' || a.id || '. ' || v_n || ' misslyckade försök. ' || v_orsak,
    'rekommendation',v_forslag,'risk','Ärendet är olöst och beroende arbete står kvar stoppat.',
    'alternativ',jsonb_build_array('Prioritera manuell rättning','Behåll stoppet'),
    'vid_ja','Ditt prioriteringsbeslut sparas. Åtgärden behöver sedan genomföras manuellt; inga uppdrag, modellförsök eller budgetändringar startas av svaret.',
    'vid_nej','Ärendet och beroende arbete står kvar stoppade; inga nya modellförsök.'));
  if v_id is null or not exists(select 1 from zeus_agarbeslut where id=v_id and status='vantar'
                                  and beslutsklass in ('affar','agaratgard')) then
    raise exception '269: ägarfrågan kunde inte verifieras';
  end if;
  perform zeus_utredning_logga('utredning',a.project_id,'agarfraga269:' || a.id,'oppen','beslut',
    v_orsak || ' ' || v_forslag,jsonb_build_object('arende',a.id,'fraga',v_id,'misslyckade_forsok',v_n));
  return v_id;
end $$;
revoke all on function zeus_utredning_agarfraga_269(uuid) from public, anon, authenticated, service_role;

-- Backfill vid det befintliga svepet. Endast frågor: inga uppdrag/reservationer/reruns.
create or replace function zeus_utredning_agarfraga_svep_269()
returns integer language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; v_id uuid;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int,2),0),3);
begin
  for r in select a.id from zeus_arende a where a.status='oppen' and a.klass<>'info'
    and (a.ansvarig='agaren' or (v_max>0 and
      (select count(*) from zeus_utredning u where u.arende_id=a.id and u.status='misslyckad') >=
        v_max))
    and not exists(select 1 from zeus_agarbeslut b where b.bunt='utredning269:' || a.id)
    and not exists(select 1 from zeus_utredning u where u.arende_id=a.id and u.status='pagar')
    and not exists(select 1 from zeus_sjalvandring s join zeus_agarbeslut b on b.id::text=s.bevis->>'fraga'
      where s.vad='utredning' and s.nyckel='riktning:' || a.id)
    order by a.skapad_at limit 50
  loop
    v_id := zeus_utredning_agarfraga_269(r.id);
    if v_id is not null then n := n+1; end if;
  end loop;
  return n;
end $$;
revoke all on function zeus_utredning_agarfraga_svep_269() from public, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.zeus_utredning_avsluta(p_utredning uuid, p_status text, p_atgard text, p_orsak text, p_utfall text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  u zeus_utredning;
  a zeus_arende;
  h record;
  o zeus_byggorder;
  v_max int := least(greatest(coalesce((zeus_installning('utredning.max_forsok') #>> '{}')::int, 2), 0), 3);
  v_atgard text := coalesce(p_atgard, 'vanta');
  v_orsak text := coalesce(p_orsak, 'teknisk');
  v_utfall text := left(coalesce(nullif(btrim(p_utfall), ''), 'utan utfall'), 1500);
  v_kostnad numeric;
  v_res jsonb := '{}'::jsonb;
begin
  if p_status not in ('klar', 'misslyckad') then
    raise exception 'zeus_spärr: en utredning avslutas som klar eller misslyckad';
  end if;
  select * into u from zeus_utredning where id = p_utredning for update;
  if u.id is null or u.status <> 'pagar' then
    return null;
  end if;
  select * into a from zeus_arende where id = u.arende_id for update;
  -- ÄGAREN gäller bara för budget över taket, nycklar och riktning (AUTONOMI); annars är det en teknisk väntan.
  if v_atgard = 'agaren' and v_orsak = 'teknisk' then
    v_atgard := 'vanta';
  end if;
  if p_status = 'klar' and v_orsak in ('budget', 'nyckel', 'riktning') then
    v_atgard := 'agaren';
  end if;
  select coalesce(sum(l.kostnad_sek), 0) into v_kostnad from zeus_vaxel_log l
   where l.task_id = u.task_id and l.status in ('reserverad', 'klar', 'fel', 'osaker');
  update zeus_utredning
     set status = p_status, atgard = case when p_status = 'klar' then v_atgard end,
         orsak = case when p_status = 'klar' then v_orsak end, utfall = v_utfall, kostnad_sek = v_kostnad, avslutad_at = now()
   where id = u.id;
  if a.status not in ('oppen', 'pagar') then
    return jsonb_build_object('utredning', u.id, 'arende', a.id, 'arende_status', a.status);
  end if;
  if p_status = 'misslyckad' then
    -- Uppdraget lämnar felkön: svepet räknar försöket, stoppvakten frågar inte om det.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set i_felko = false,
           felko_orsak = left(coalesce(felko_orsak, '') || ' Utredningens försök räknat av svepet (261).', 2000)
     where id = u.task_id and i_felko;
    perform set_config('zeus.uppdrag_fn', '', true);
    update zeus_arende
       set status = 'oppen', uppdaterad_at = now(),
           utfall = left('Utredning ' || u.forsok || ' av ' || v_max || ' misslyckades (261): ' || v_utfall, 2000),
           nasta_atgard = case when u.forsok < v_max then 'Zeus utreder igen med ett nytt försök (261).'
                               else 'Utredd ' || u.forsok || ' gånger utan resultat (261); står kvar som loggat ärende.' end
     where id = a.id;
    -- 251:s löfte: misslyckas utredningen alla gånger stannar Zeus och ställer en riktningsfråga för det som väntar
    -- (också ett systemfel), aldrig nya försök.
    if u.forsok >= v_max then
      for h in select * from zeus_utredning_hall where arende_id = a.id and slappt_at is null order by id limit 1 loop
        perform zeus_utredning_riktning(a.id, h.order_id,
          'Zeus utredning (261) av ärendet misslyckades ' || u.forsok || ' gånger: ' || v_utfall);
      end loop;
    end if;
    perform zeus_utredning_agarfraga_269(a.id);
    v_res := jsonb_build_object('arende_status', 'oppen');
  elsif v_atgard = 'agaren' then
    update zeus_arende
       set status = 'oppen', ansvarig = 'agaren', uppdaterad_at = now(), utfall = left(v_utfall, 2000),
           nasta_atgard = left('Behöver ägaren (261, ' || v_orsak || '): ' || v_utfall, 1000)
     where id = a.id;
    perform zeus_utredning_agarfraga_269(a.id);
    v_res := jsonb_build_object('arende_status', 'oppen', 'ansvarig', 'agaren');
  elsif v_atgard = 'kor_igen' then
    update zeus_arende set status = 'lost', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Utredd (261), kör igen: ' || v_utfall, 2000)
     where id = a.id;
    for h in select x.id from zeus_utredning_hall x where x.arende_id = a.id and x.slappt_at is null order by x.id loop
      perform zeus_utredning_slapp(h.id, 'utredningen: kör igen', v_utfall);
    end loop;
    v_res := jsonb_build_object('arende_status', 'lost', 'felko', zeus_utredning_felko(a.id, true));
  elsif v_atgard in ('avfarda', 'stang') then
    update zeus_arende set status = 'stangd', stangd_at = now(), uppdaterad_at = now(),
           utfall = left('Utredd (261), ' || case when v_atgard = 'avfarda' then 'avfärdad' else 'stängd' end || ': ' || v_utfall, 2000)
     where id = a.id;
    -- Inget lämnas stoppat i tysthet: STÄNG släpper det som väntade (inom 251:s gränser), AVFÄRDA ger en riktningsfråga.
    for h in select x.id, x.order_id from zeus_utredning_hall x where x.arende_id = a.id and x.slappt_at is null order by x.id loop
      if v_atgard = 'stang' then
        perform zeus_utredning_slapp(h.id, 'utredningen: stäng', v_utfall);
      else
        perform zeus_utredning_riktning(a.id, h.order_id, 'Zeus utredning (261) avfärdade ordern: ' || v_utfall);
      end if;
    end loop;
    v_res := jsonb_build_object('arende_status', 'stangd',
                                'felko', case when v_atgard = 'avfarda' then zeus_utredning_felko(a.id, false) else 0 end);
  else
    -- VÄNTA: orsaken är känd och rättas i Zeus först. Ärendet står öppet med utfallet; det som väntar väntar kvar.
    update zeus_arende set status = 'oppen', uppdaterad_at = now(), utfall = left('Utredd (261), väntar på rättning: ' || v_utfall, 2000),
           nasta_atgard = left('Rätta orsaken i Zeus och lös ärendet (zeus_utredning_klar eller zeus_arende_uppdatera): ' || v_utfall, 1000)
     where id = a.id;
    v_res := jsonb_build_object('arende_status', 'oppen');
  end if;
  insert into agent_events (task_id, event_type, data)
  values (u.task_id, 'utredning_261_klar', jsonb_build_object('arende', a.id, 'utredning', u.id, 'status', p_status,
                                                               'atgard', v_atgard, 'orsak', v_orsak, 'kostnad_sek', v_kostnad) || v_res);
  return jsonb_build_object('utredning', u.id, 'arende', a.id, 'status', p_status, 'atgard', v_atgard, 'orsak', v_orsak) || v_res;
end $function$;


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

-- 284:s tillägg i den nya zeus_utredning_starta när 284 redan är installerad. Samma ankare och samma text som i
-- supabase/migrations/284_larm_utreds_inte_automatiskt.sql (tests/test_migration_269_284.py håller dem lika).
do $tillagg269$
declare
  v_def text := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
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
  if to_regprocedure('zeus_utredning_undantagen(text)') is null then
    return;  -- 284 är inte installerad: 284 lägger själv in tillägget när den körs.
  end if;
  if position(v_tillagg in v_def) > 0 then
    return;
  end if;
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '269: ankarraden för 284:s tillägg finns % gånger i zeus_utredning_starta. Ingenting ändrat.', n;
  end if;
  execute replace(v_def, v_ankare, v_ankare || v_tillagg);
  if position(v_tillagg in pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure)) = 0 then
    raise exception '269: 284:s tillägg kunde inte läggas in i zeus_utredning_starta';
  end if;
end $tillagg269$;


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


-- Ägarbeslutet ändrar kontraktet i 261:3/13. Övriga 16 scenarier behålls.
do $testkontrakt$
declare v text := pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure);
begin
  if position('utredning269:' in v) > 0 then
    return;  -- redan ändrat (omkörning): en andra replace skulle lägga villkoret två gånger.
  end if;
  v := replace(v, 'from zeus_agarbeslut where status = ''vantar''',
                    'from zeus_agarbeslut where status = ''vantar'' and coalesce(bunt, '''') not like ''utredning269:%''');
  v := replace(v, 'or (select nasta_atgard from zeus_arende where id = a) not like ''Utredd 2 gånger utan resultat%''',
    'or not exists(select 1 from zeus_agarbeslut where bunt = ''utredning269:'' || a and status = ''vantar'' and beslutsklass = ''affar'')');
  v := replace(v, 'därefter loggat med utfallet, inte hos ägaren', 'därefter en verifierad ägarfråga utan tredje försök (269)');
  execute v;
end $testkontrakt$;

-- ================================================================ självtest
-- Driftflödet kör bara självtester som filen själv skapar (Codex på #786): 269:s egna funktioner, 284:s tillägg i
-- starta, 261:s ändrade kontrakt, och 261:s och (om installerad) 284:s självtester efter omskrivningen.
create or replace function zeus_selftest_utredning_till_beslut_269()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_def text := pg_get_functiondef('zeus_utredning_starta(uuid,text)'::regprocedure);
  v_rad text := 'if zeus_utredning_undantagen(a.kalla) then';
  n bigint; nfel bigint;
begin
  test := '1. 269:s två funktioner finns och kan inte anropas av anon, authenticated eller service_role';
  ok := to_regprocedure('zeus_utredning_agarfraga_269(uuid)') is not null
        and to_regprocedure('zeus_utredning_agarfraga_svep_269()') is not null
        and not has_function_privilege('anon', 'zeus_utredning_agarfraga_269(uuid)', 'execute')
        and not has_function_privilege('authenticated', 'zeus_utredning_agarfraga_269(uuid)', 'execute')
        and not has_function_privilege('service_role', 'zeus_utredning_agarfraga_269(uuid)', 'execute')
        and not has_function_privilege('anon', 'zeus_utredning_agarfraga_svep_269()', 'execute')
        and not has_function_privilege('authenticated', 'zeus_utredning_agarfraga_svep_269()', 'execute')
        and not has_function_privilege('service_role', 'zeus_utredning_agarfraga_svep_269()', 'execute');
  detalj := case when ok then 'ok' else 'en funktion saknas eller en rättighet är fel' end; return next;

  test := '2. zeus_utredning_starta har 284:s tillägg exakt en gång när 284 är installerad, annars inte alls';
  n := (length(v_def) - length(replace(v_def, v_rad, ''))) / length(v_rad);
  ok := n = case when to_regprocedure('zeus_utredning_undantagen(text)') is null then 0 else 1 end;
  detalj := case when ok then 'ok' else 'tillägget finns ' || n || ' gånger' end; return next;

  test := '3. 261:s självtest har 269:s kontrakt (ägarfrågan i stället för loggrad)';
  ok := position('utredning269:' in pg_get_functiondef('zeus_selftest_incidenter_261()'::regprocedure)) > 0;
  detalj := case when ok then 'ok' else '261:s självtest har inte 269:s villkor' end; return next;

  test := '4. zeus_selftest_incidenter_261 är grönt efter omskrivningen';
  select count(*), count(*) filter (where s.ok is not true) into n, nfel from zeus_selftest_incidenter_261() s;
  ok := n > 0 and nfel = 0;
  detalj := case when ok then n || '/' || n else (n - nfel) || '/' || n end; return next;

  test := '5. zeus_selftest_larm_utreds_inte_284 är grönt efter omskrivningen (om 284 är installerad)';
  if to_regprocedure('zeus_selftest_larm_utreds_inte_284()') is null then
    ok := true; detalj := '284 är inte installerad';
  else
    execute 'select count(*), count(*) filter (where s.ok is not true) from zeus_selftest_larm_utreds_inte_284() s' into n, nfel;
    ok := n > 0 and nfel = 0;
    detalj := case when ok then n || '/' || n else (n - nfel) || '/' || n end;
  end if;
  return next;
end $$;
revoke all on function zeus_selftest_utredning_till_beslut_269() from public, anon, authenticated, service_role;
