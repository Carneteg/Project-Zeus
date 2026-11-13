-- 309: ett gammalt tekniskt larm blir ingen fråga till ägaren (Tobias 2026-11-13: "Yes to build point 2").
--
-- När 269 installerades 13 nov 13:48 fick ägaren 13 frågor på en gång ("Utredning behöver ditt beslut: Beteendevakten:
-- ..."). Orsaken: beteendevakten (262/264) stänger sitt ärende när kontrollen blir grön igen bara om ingen utredning har
-- försökts (x.forsok = 0). Efter ett utredningsförsök stod ärendet öppet för alltid, också när regeln sedan var grön,
-- och 269:s svep gjorde varje sådant ärende med två misslyckade försök till en ägarfråga.
--
-- 1. zeus_beteendevakt_kor (264): ett öppet beteendeärende stängs när kontrollen är grön, oavsett tidigare försök
--    (ett ärende med en pågående utredning, status pagar, rörs inte). En väntande 269-fråga om ärendet blir inaktuell.
-- 2. zeus_utredning_agarfraga_269 (269): ett beteendeärende vars senaste kontroll i zeus_beteendevakt_logg är grön
--    blir ingen fråga; ärendet stängs i stället (lost). Gäller både 269:s svep och utredningens sista misslyckande.
-- 3. zeus_beteende_fraga_inaktuell_309(uuid): sätter en väntande ägarfråga med bunt utredning269:<ärende> till
--    inaktuell med resultat. Bara Zeus (ingen API-roll).
-- Tilläggen sätts in vid exakta ankare (mönstret från 284, 302, 306). Saknas ankaret eller finns det mer än en gång
-- stannar migrationen utan ändring; en andra körning ändrar ingenting.
-- Befintliga frågor och ärenden ändras inte av migrationen (städningen av de 13 görs separat, med ägarens ja).
-- Självtest zeus_selftest_gamla_larm_309 (6 delar), rullas tillbaka. Kräver 262, 264 och 269.
-- Återställning: supabase/rollback/309_gamla_larm_fragas_inte.sql.

do $ordning309$
begin
  if to_regprocedure('zeus_beteendevakt_kor(uuid[],timestamptz)') is null or to_regclass('zeus_beteendevakt_logg') is null
     or to_regprocedure('zeus_utredning_agarfraga_269(uuid)') is null then
    raise exception '309 kräver 262, 264 och 269';
  end if;
end $ordning309$;

create or replace function zeus_beteende_fraga_inaktuell_309(p_arende uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare n int;
begin
  update zeus_agarbeslut
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Beteendevakten (309): kontrollen är grön igen; ärendet är stängt och frågan behövs inte.'
   where bunt = 'utredning269:' || p_arende and status = 'vantar';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function zeus_beteende_fraga_inaktuell_309(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 1. beteendevakten stänger gröna ärenden
do $vakt309$
declare
  v_fn regprocedure := 'zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure;
  v_def text := pg_get_functiondef('zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure);
  v_fore text := (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_beteendevakt_kor(uuid[],timestamptz)'::regprocedure);
  v_ankare text := $ankare$                where x.kalla = 'beteendevakt' and x.signatur = 'beteende:' || k and x.status = 'oppen' and x.forsok = 0 loop
        perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (262): kontrollen är grön igen.');
$ankare$;
  v_ny text := $ny$                where x.kalla = 'beteendevakt' and x.signatur = 'beteende:' || k and x.status = 'oppen' loop
        -- 309 (Tobias 2026-11-13): stängs också efter ett utredningsförsök; en väntande 269-fråga blir inaktuell.
        perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (262): kontrollen är grön igen.');
        perform zeus_beteende_fraga_inaktuell_309(a.id);
$ny$;
  n int;
begin
  if position(v_ny in v_def) > 0 then
    raise notice '309: zeus_beteendevakt_kor har redan ändringen (md5 %). Ingen ändring.', v_fore;
    return;
  end if;
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '309: zeus_beteendevakt_kor har en okänd källtext (md5 %): ankaret finns % gånger. Ingenting ändrat.', v_fore, n;
  end if;
  execute replace(v_def, v_ankare, v_ny);
  if position(v_ny in pg_get_functiondef(v_fn)) = 0 then
    raise exception '309: ändringen i zeus_beteendevakt_kor syns inte efteråt';
  end if;
end $vakt309$;

-- ================================================================ 2. ingen fråga om ett grönt beteendeärende
do $fraga309$
declare
  v_fn regprocedure := 'zeus_utredning_agarfraga_269(uuid)'::regprocedure;
  v_def text := pg_get_functiondef('zeus_utredning_agarfraga_269(uuid)'::regprocedure);
  v_fore text := (select md5(p.prosrc) from pg_proc p where p.oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure);
  v_ankare text := $ankare$  if a.id is null or a.status <> 'oppen' or a.klass = 'info' then return null; end if;
$ankare$;
  v_tillagg text := $tillagg$  -- 309 (Tobias 2026-11-13): ett beteendeärende vars senaste kontroll är grön blir ingen fråga; det stängs.
  if a.kalla = 'beteendevakt'
     and (select l.status from zeus_beteendevakt_logg l where l.kontroll = a.underlag ->> 'kontroll'
           order by l.kord_at desc, l.id desc limit 1) = 'ok' then
    perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (309): kontrollen är grön igen; ingen fråga till ägaren.');
    return null;
  end if;
$tillagg$;
  n int;
begin
  if position(v_ankare || v_tillagg in v_def) > 0 then
    raise notice '309: zeus_utredning_agarfraga_269 har redan tillägget (md5 %). Ingen ändring.', v_fore;
    return;
  end if;
  if position('309 (Tobias 2026-11-13)' in v_def) > 0 then
    raise exception '309: zeus_utredning_agarfraga_269 nämner 309 men har inte tilläggets exakta text (md5 %). Ingenting ändrat.', v_fore;
  end if;
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '309: zeus_utredning_agarfraga_269 har en okänd källtext (md5 %): ankaret finns % gånger. Ingenting ändrat.', v_fore, n;
  end if;
  execute replace(v_def, v_ankare, v_ankare || v_tillagg);
  if position(v_ankare || v_tillagg in pg_get_functiondef(v_fn)) = 0 then
    raise exception '309: tillägget i zeus_utredning_agarfraga_269 syns inte efteråt';
  end if;
end $fraga309$;

-- ================================================================ självtest
create or replace function zeus_selftest_gamla_larm_309()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  namn text[] := array[
    '1. beteendevakten stänger ett öppet ärende med ett tidigare utredningsförsök när kontrollen är grön',
    '2. ägarfrågan om det stängda ärendet blir inaktuell, med 309 som orsak',
    '3. ett beteendeärende vars senaste kontroll är grön blir ingen ägarfråga; ärendet stängs',
    '4. ett beteendeärende vars senaste kontroll är röd blir fortfarande en ägarfråga',
    '5. ett ärende från en annan källa blir fortfarande en ägarfråga',
    '6. hjälpfunktionen kan inte anropas utifrån'];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd'];
  k text; r jsonb; v_a uuid; v_fraga uuid; v_id uuid; j int;
  v_status text; v_forsok int; v_svar text;
begin
  begin
    if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    end if;
    -- 1–2: en kontroll som är grön för ett projekt som inte finns (omfånget gör de flesta kontroller tomma).
    r := zeus_beteendevakt_kor(array[gen_random_uuid()], now());
    select key into k from jsonb_each_text(r) where value = 'ok' order by key limit 1;
    if k is null then
      fel[1] := 'ingen kontroll är grön i provets omfång: ' || left(r::text, 200);
      fel[2] := fel[1];
    else
      v_a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'beteendevakt', 'signatur', 'beteende:' || k,
               'rubrik', 'Självtest 309', 'beskrivning', 'Prov.', 'underlag', jsonb_build_object('kontroll', k, 'vakt', 262)));
      select status into v_status from zeus_arende where id = v_a;
      if v_status = 'pagar' then perform zeus_arende_uppdatera(v_a, 'oppen', 'Självtest 309.'); end if;
      if (select forsok from zeus_arende where id = v_a) = 0 then
        perform zeus_arende_uppdatera(v_a, 'pagar', 'Självtest 309: ett utredningsförsök.');
        perform zeus_arende_uppdatera(v_a, 'oppen', 'Självtest 309: försöket misslyckades.');
      end if;
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, prioritet, status, kostnad_sek, bunt)
      values ('ovrigt', 'Självtest 309 fråga', 'Prov för 309.', 'Ingenting startas.', 'Ingenting ändras.', 'zeus', 'normal',
              'vantar', 1, 'utredning269:' || v_a)
      returning id into v_fraga;
      select status, forsok into v_status, v_forsok from zeus_arende where id = v_a;
      if v_status <> 'oppen' or v_forsok < 1 then
        fel[1] := 'fixturen blev ' || v_status || '/' || v_forsok;
      else
        r := zeus_beteendevakt_kor(array[gen_random_uuid()], now());
        select status into v_status from zeus_arende where id = v_a;
        fel[1] := case when r ->> k <> 'ok' then 'kontrollen ' || k || ' blev röd i andra körningen'
                       when v_status = 'lost' then 'ok' else 'ärendet står kvar som ' || v_status end;
      end if;
      select case when status <> 'inaktuell' then 'frågan står kvar som ' || status
                  when coalesce(resultat, '') not like '%(309)%' then 'resultatet nämner inte 309'
                  when verkstalld_at is null then 'verkstalld_at saknas'
                  else 'ok' end
        into v_svar from zeus_agarbeslut where id = v_fraga;
      fel[2] := coalesce(v_svar, 'frågan saknas');
    end if;

    -- 3: äldre röd rad, nyare grön rad.
    v_a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'beteendevakt', 'signatur', 'beteende:st_trehundranio_a',
             'ansvarig', 'agaren', 'rubrik', 'Självtest 309 grön', 'beskrivning', 'Prov.',
             'underlag', jsonb_build_object('kontroll', 'st_trehundranio_a', 'vakt', 262)));
    insert into zeus_beteendevakt_logg (kontroll, status, kord_at) values ('st_trehundranio_a', 'fel', now() - interval '1 hour');
    insert into zeus_beteendevakt_logg (kontroll, status, kord_at) values ('st_trehundranio_a', 'ok', now() - interval '1 minute');
    v_id := zeus_utredning_agarfraga_269(v_a);
    select status into v_status from zeus_arende where id = v_a;
    fel[3] := case when v_id is not null then 'en fråga skapades'
                   when exists (select 1 from zeus_agarbeslut where bunt = 'utredning269:' || v_a) then 'en fråga finns'
                   when v_status <> 'lost' then 'ärendet står kvar som ' || v_status
                   else 'ok' end;

    -- 4: äldre grön rad, nyare röd rad.
    v_a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'beteendevakt', 'signatur', 'beteende:st_trehundranio_b',
             'ansvarig', 'agaren', 'rubrik', 'Självtest 309 röd', 'beskrivning', 'Prov.',
             'underlag', jsonb_build_object('kontroll', 'st_trehundranio_b', 'vakt', 262)));
    insert into zeus_beteendevakt_logg (kontroll, status, kord_at) values ('st_trehundranio_b', 'ok', now() - interval '1 hour');
    insert into zeus_beteendevakt_logg (kontroll, status, kord_at) values ('st_trehundranio_b', 'fel', now() - interval '1 minute');
    v_id := zeus_utredning_agarfraga_269(v_a);
    select status into v_status from zeus_arende where id = v_a;
    fel[4] := case when v_id is null then 'ingen fråga skapades'
                   when v_status <> 'oppen' then 'ärendet blev ' || v_status
                   else 'ok' end;

    -- 5: samma gröna kontroll, men ärendet kommer från en annan källa.
    v_a := zeus_arende_oppna(jsonb_build_object('klass', 'incident', 'kalla', 'sjalvtest_larm', 'signatur', 'st309:annan',
             'ansvarig', 'agaren', 'rubrik', 'Självtest 309 annan källa', 'beskrivning', 'Prov.',
             'underlag', jsonb_build_object('kontroll', 'st_trehundranio_a')));
    v_id := zeus_utredning_agarfraga_269(v_a);
    fel[5] := case when v_id is null then 'ingen fråga skapades' else 'ok' end;

    -- 6
    fel[6] := null;
    for j in 1 .. 3 loop
      if has_function_privilege((array['anon', 'authenticated', 'service_role'])[j], 'zeus_beteende_fraga_inaktuell_309(uuid)', 'execute') then
        fel[6] := coalesce(fel[6] || '; ', '') || (array['anon', 'authenticated', 'service_role'])[j] || ' kan köra hjälpfunktionen';
      end if;
    end loop;
    fel[6] := coalesce(fel[6], 'ok');

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      for j in 1 .. 6 loop
        if fel[j] in ('ok', 'ej körd') or fel[j] is null then fel[j] := 'avbröts: ' || sqlerrm; end if;
      end loop;
    end if;
  end;
  for j in 1 .. 6 loop
    test := namn[j]; ok := fel[j] = 'ok'; detalj := fel[j]; return next;
  end loop;
end $$;
revoke all on function zeus_selftest_gamla_larm_309() from public, anon, authenticated, service_role;
