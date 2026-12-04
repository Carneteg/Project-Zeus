-- 403: tekniska kort i ägarens beslutskö stängs av svepet, och små osäkra modellkostnader stäms av utan fråga.
-- Ägarkrav (Tobias 2026-12-03, ordagrant): "fortsätt och bygg den". Regeln (AGARBESLUT 2026-12-01): tekniska blockers
-- ägs av Zeus och Claude, affärsbeslut eskaleras.
--
-- Läget i drift (läst med SELECT 2026-12-03, inget skrivet): 15 väntande kort i zeus_agarbeslut, varav 4 affärsbeslut.
-- Resten är tekniska: Cockpits "Skyddad merge" (bunt cockpit272:<pr>:<sha>) står kvar tills 272:s rapport ser en
-- merge med grön CI på merge-commiten (inte när PR:en stängs, inte när headen byts och 316:s ersättning inte nås),
-- 269:s "Utredning behöver ditt beslut" (bunt utredning269:<ärende>) står kvar när orsaken är borta, och 401 frågar om
-- varje osäker modellkostnad (bunt projektpuls:avst:<anrop>, i drift 0,18–0,31 kr, klass skriva).
--
-- 403 gör, och inget annat:
--   1. Cockpitkort (zeus_cockpit_kort_403): ett väntande kort utan svar, fragat_av cockpit_atgard och bunt
--      cockpit272:<pr>:<sha>, blir inaktuellt när Cockpits senaste verifierade läsning av PR:en (zeus_arende kalla
--      cockpit_arbetslage, signatur pr:<pr>, underlaget som 272 sparar; kallor_ok true och samma PR-nummer) visar att
--      PR:en är mergad eller stängd, eller att headen är en annan än kortets. En öppen PR på samma head stängs aldrig.
--      272:s rapport (395:s text) ändras inte; mergevakten läser svaret (svar), inte status, så den påverkas inte.
--   2. Utredningskort (zeus_utredning_kort_403): ett väntande kort utan svar med bunt utredning269:<ärende> blir
--      inaktuellt när 269:s egen signal för frågan inte längre gäller: ärendet är löst (lost/stangd), finns inte eller är
--      ett loggat larm (klass info). Därtill orsakerna per källa: ett beteendeärende vars senaste kontroll är grön
--      (309:s regel), och ett stoppvaktsärende vars uppdrag alla har lämnat felkön (eller fått en ny felkötid). Ärendet
--      själv ändras inte; ett ärende som pågår (en ny utredning) lämnar kortet orört.
--   3. Avstämningen under tröskeln (zeus_avstamning_auto_403): inställningen projektpuls.avst_agartroskel_sek (heltal
--      kr, standard 5; 0 stänger av; oläslig ger 0, alltså ägarfrågan). Ett osäkert anrop med reservation under
--      tröskeln, utan tecken på credits eller quota (felraden eller modellens anslutning) och utan ägarens nej, stäms av
--      genom 401:s egen regel: zeus_avstamning_agare_401(anrop, null, false), alltså hela reservationen (den övre
--      gränsen, aldrig en gissning nedåt), väntande fråga inaktuell och kontrollprov för anslutningen. Ingen fråga
--      ställs. Vägen loggas i zeus_sjalvandring (vad reservation) och agent_events (avstamning_auto_403). Över tröskeln,
--      eller med credits-/quotatecken, blir det som förut en ägarfråga (401:s del c är oförändrad).
--      Varför det är säkert: reservationen är Växelns övre gräns för anropet (estimateCostSek: tecken/3 som tokens och
--      hela max_tokens; research och typat_beslut värsta fallet). Att bokföra den kan överskatta men aldrig dölja en
--      verklig kostnad inom gränsen, och beloppet är högst tröskeln.
--   4. Svepet zeus_tekniska_kort_403 kör 3, 1 och 2, var för sig i en egen felfångst, och anropas först i
--      projektpulsen (zeus_projektpuls_401, pg_cron minut 13). Pulsen ändras bara med ett tillägg vid ett exakt ankare
--      (mönstret från 309): md5 före är driftens, md5 efter kontrolleras. Ett fel i svepet blir en händelse
--      (tekniska_kort403_fel) och räknas i pulsens fel; resten av pulsen går som förut.
--
-- Inga rader i befintliga tabeller ändras av migrationen (ingen engångsstädning; inte heller för vattenbygget, som
-- står i G0): bara inställningens nya rad läggs in. Allt som stängs stängs av svepet, nästa gång pulsen går.
-- Rättigheter: alla nya funktioner är security definer och kan inte köras av public, anon, authenticated eller
-- service_role; pulsen körs av pg_cron som förut. Advisors väntas oförändrade (26/0/165/1).
-- Kräver 269, 272/395, 309 och 401 i drift. Kontrollen överst stoppar innan något ändras.
-- Självtest: zeus_selftest_tekniska_kort_403(). Prov: tests/db/tekniska_kort_403.sh och .sql, tests/test_migration_403.py.
-- Återställning: supabase/rollback/403_tekniska_kort_auto.sql.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kontroll403$
declare
  f record;
  v text;
begin
  if to_regprocedure('public.zeus_tekniska_kort_403()') is not null then
    raise exception '403: redan installerad';
  end if;
  foreach v in array array['public.zeus_arende_uppdatera(uuid,text,text,text,text)', 'public.zeus_installning(text)',
      'public.zeus_request_role()', 'public.zeus_cockpit_rapportera_272(jsonb)', 'public.zeus_utredning_agarfraga_269(uuid)',
      'public.zeus_beteende_fraga_inaktuell_309(uuid)'] loop
    if to_regprocedure(v) is null then
      raise exception '403: kräver %; ingenting ändrat', v;
    end if;
  end loop;
  foreach v in array array['public.zeus_agarbeslut', 'public.zeus_arende', 'public.zeus_vaxel_log',
      'public.zeus_modellanslutningar', 'public.zeus_stoppvakt', 'public.zeus_beteendevakt_logg',
      'public.zeus_sjalvandring', 'public.zeus_installningar', 'public.agent_tasks', 'public.agent_events'] loop
    if to_regclass(v) is null then
      raise exception '403: kräver %; ingenting ändrat', v;
    end if;
  end loop;
  foreach v in array array['zeus_arende.underlag', 'zeus_stoppvakt.arende_id', 'zeus_stoppvakt.felko_at',
      'zeus_modellanslutningar.reason', 'agent_tasks.i_felko', 'agent_tasks.felko_at'] loop
    if not exists (select 1 from information_schema.columns
                    where table_schema = 'public' and table_name = split_part(v, '.', 1)
                      and column_name = split_part(v, '.', 2)) then
      raise exception '403: kräver kolumnen %; ingenting ändrat', v;
    end if;
  end loop;
  -- Det som ersätts (pulsen) och det som anropas för pengar: exakt driftens källa.
  for f in select * from (values
      ('public.zeus_projektpuls_401()', '84b31b79d951ec5814edc6614e998c70'),
      ('public.zeus_avstamning_agare_401(uuid,numeric,boolean)', '72ceff265dd0b8c4514139d9a6d1f444'),
      ('public.zeus_vaxel_avstam(uuid,numeric)', '79f0898285749a529bd44ae44a7d4f8a')) x(sig, m) loop
    select md5(prosrc) into v from pg_proc where oid = to_regprocedure(f.sig);
    if v is distinct from f.m then
      raise exception '403: % har en okänd källtext (md5 %). Ingenting ändrat.', f.sig, coalesce(v, 'saknas');
    end if;
  end loop;
  if exists (select 1 from zeus_installningar where nyckel = 'projektpuls.avst_agartroskel_sek') then
    raise exception '403: inställningen projektpuls.avst_agartroskel_sek finns redan. Ingenting ändrat.';
  end if;
end
$kontroll403$;

-- ================================================================ inställningen
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('projektpuls.avst_agartroskel_sek', '5', '5', 'heltal', 0, 1000, null, 'kr',
   'Avstämningens ägartröskel (403): en osäker modellkostnad vars reservation är under så många kronor stäms av av projektpulsen utan ägarfråga, med hela reservationen som kostnad (401:s regel), när inget tecken på credits eller quota finns. Lika med eller över tröskeln blir det en ägarfråga. 0 stänger av den automatiska avstämningen (Tobias 2026-12-03: "fortsätt och bygg den").');

-- ================================================================ 3. avstämningen under tröskeln
-- Tröskeln i kronor. Oläslig eller negativ inställning ger 0: då frågas ägaren som förut (fail-closed).
create function public.zeus_avstamning_troskel_403()
returns numeric language plpgsql stable security definer set search_path = public as $$
declare
  v numeric;
begin
  begin
    v := (zeus_installning('projektpuls.avst_agartroskel_sek') #>> '{}')::numeric;
  exception when others then
    v := null;
  end;
  return case when v is null or v < 0 then 0 else v end;
end $$;

-- Skälet till att ett osäkert anrop INTE får stämmas av automatiskt, eller null när det får det.
create function public.zeus_avstamning_hinder_403(p_anrop uuid)
returns text language sql stable security definer set search_path = public as $$
  select case
    when l.id is null then 'anropet finns inte'
    when l.status <> 'osaker' then 'anropet är inte osäkert'
    when l.kostnad_sek is null or l.kostnad_sek < 0 then 'reservationen saknas'
    when l.kostnad_sek >= zeus_avstamning_troskel_403() then 'reservationen är lika med eller över ägartröskeln'
    when coalesce(l.fel, '') ~* '(insufficient|quota|kvot|credit|kredit|saldo|balance|billing|payment.?required|HTTP 402|HTTP 429|rate.?limit)'
      then 'felraden visar credits eller quota'
    when exists (select 1 from zeus_modellanslutningar m
                  where m.workspace_id = l.workspace_id and m.provider = l.provider and m.model = l.model
                    and m.reason in ('credits', 'quota'))
      then 'modellens anslutning visar credits eller quota'
    when exists (select 1 from zeus_agarbeslut b where b.bunt = 'projektpuls:avst:' || l.id
                   and (b.svar = 'nej' or b.status = 'nej'))
      then 'ägaren har svarat nej och stämmer av själv'
  end
  from (select 1) x left join zeus_vaxel_log l on l.id = p_anrop
$$;

-- Avstämning utan ägarprövning, bara för svepet (pg_cron, rollen tom). service_role och klienter nekas: Växelns
-- avstämning (zeus_vaxel_avstam) godtar bara ägaren eller SQL, och den här vägen ger ingen API-roll mer än förut.
create function public.zeus_avstamning_auto_403(p_anrop uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  l record;
  v_hinder text;
  v_svar jsonb;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: den automatiska avstämningen körs bara av svepet (403)';
  end if;
  select id, workspace_id, task_id, provider, model, kostnad_sek into l from zeus_vaxel_log where id = p_anrop for update;
  v_hinder := zeus_avstamning_hinder_403(p_anrop);
  if v_hinder is not null then
    return jsonb_build_object('anrop_id', p_anrop, 'avstamd', false, 'skal', v_hinder);
  end if;
  -- 401:s konservativa regel utan belopp: hela reservationen, frågan inaktuell, kontrollprov för anslutningen.
  v_svar := zeus_avstamning_agare_401(p_anrop, null, false);
  update zeus_agarbeslut
     set verkstalld_at = coalesce(verkstalld_at, now()),
         resultat = left('Avstämd av projektpulsen (403): reservationen ' || l.kostnad_sek || ' kr är under ägartröskeln '
                         || zeus_avstamning_troskel_403() || ' kr och bokförd i sin helhet; ingen fråga behövs.', 2000)
   where bunt = 'projektpuls:avst:' || p_anrop and status = 'inaktuell' and svar is null and resultat is null;
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('reservation', null, left('avstamning:' || p_anrop, 200), 'osaker', l.kostnad_sek::text,
          left('Osäker modellkostnad under ägartröskeln (403): hela reservationen ' || l.kostnad_sek || ' kr ('
               || l.provider || '/' || l.model || ') bokförd som kostnad utan ägarfråga, med 401:s regel.', 2000),
          jsonb_build_object('anrop_id', p_anrop, 'task_id', l.task_id, 'reservation_sek', l.kostnad_sek,
                             'troskel_sek', zeus_avstamning_troskel_403(), 'svar', v_svar));
  insert into agent_events (task_id, event_type, data)
  values (l.task_id, 'avstamning_auto_403', jsonb_build_object('anrop_id', p_anrop, 'kostnad_sek', l.kostnad_sek,
          'troskel_sek', zeus_avstamning_troskel_403(), 'provider', l.provider, 'model', l.model));
  return jsonb_build_object('anrop_id', p_anrop, 'avstamd', true, 'kostnad_sek', l.kostnad_sek);
end $$;

-- ================================================================ 1. Cockpits kort
-- Returnerar antalet kort som blev inaktuella.
create function public.zeus_cockpit_kort_403()
returns integer language plpgsql security definer set search_path = public as $$
declare
  q record;
  a record;
  v_nr int;
  v_sha text;
  v_skal text;
  n int := 0;
begin
  for q in select b.id, b.bunt, b.pr_nummer from zeus_agarbeslut b
            where b.status = 'vantar' and b.svar is null and b.fragat_av = 'cockpit_atgard' and b.typ = 'ovrigt'
              and b.bunt ~ '^cockpit272:[0-9]{1,9}:[0-9a-f]{40}$'
            order by b.skapad_at loop
    v_nr := split_part(q.bunt, ':', 2)::int;
    v_sha := split_part(q.bunt, ':', 3);
    continue when q.pr_nummer is distinct from v_nr;
    select c.id, c.underlag into a from zeus_arende c
     where c.kalla = 'cockpit_arbetslage' and c.signatur = 'pr:' || v_nr
     order by c.uppdaterad_at desc, c.skapad_at desc limit 1;
    -- Bara en verifierad läsning av samma PR räknas; okänt är aldrig ett skäl att stänga.
    continue when a.id is null or a.underlag ->> 'kallor_ok' is distinct from 'true'
               or a.underlag ->> 'pr' is distinct from v_nr::text
               or coalesce(a.underlag ->> 'head_sha', '') !~ '^[0-9a-f]{40}$';
    v_skal := case
      when a.underlag ->> 'pr_lage' = 'mergad' then 'PR #' || v_nr || ' är mergad'
      when a.underlag ->> 'pr_lage' = 'stangd' then 'PR #' || v_nr || ' är stängd utan merge'
      when a.underlag ->> 'pr_lage' = 'oppen' and a.underlag ->> 'head_sha' <> v_sha
        then 'PR #' || v_nr || ' har en ny head ' || (a.underlag ->> 'head_sha')
    end;
    continue when v_skal is null;
    update zeus_agarbeslut
       set status = 'inaktuell', verkstalld_at = coalesce(verkstalld_at, now()),
           resultat = left('Inaktuell (403): ' || v_skal || ' enligt Cockpits läsning '
                           || coalesce(a.underlag ->> 'kontrollerad_at', '?') || '; frågan om skyddad merge av head '
                           || v_sha || ' behövs inte.', 2000)
     where id = q.id and status = 'vantar' and svar is null;
    if found then
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- ================================================================ 2. utredningskorten
-- Skälet till att 269:s fråga om ärendet inte längre behövs, eller null när orsaken står kvar.
create function public.zeus_utredning_kort_skal_403(p_arende uuid)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  a record;
  v_kontroll text;
begin
  select z.id, z.status, z.klass, z.kalla, z.underlag into a from zeus_arende z where z.id = p_arende;
  if a.id is null then
    return 'ärendet finns inte';
  end if;
  if a.status in ('lost', 'stangd') then
    return 'ärendet är ' || case when a.status = 'lost' then 'löst' else 'stängt' end;
  end if;
  if a.status = 'pagar' then
    return null;  -- en ny utredning pågår; kortet står kvar tills den är klar
  end if;
  if a.klass = 'info' then
    return 'ärendet är ett loggat larm (klass info), som 269 inte frågar om';
  end if;
  -- 309: ett beteendeärende vars senaste kontroll är grön.
  if a.kalla = 'beteendevakt' then
    select l.status into v_kontroll from zeus_beteendevakt_logg l where l.kontroll = a.underlag ->> 'kontroll'
     order by l.kord_at desc, l.id desc limit 1;
    if v_kontroll = 'ok' then
      return 'beteendevaktens kontroll är grön igen (309)';
    end if;
  end if;
  -- Stoppvakten: varje uppdrag som ärendet gällde har lämnat felkön eller fått en ny felkötid.
  if a.kalla = 'stoppvakt' and exists (select 1 from zeus_stoppvakt s where s.arende_id = a.id)
     and not exists (select 1 from zeus_stoppvakt s where s.arende_id = a.id
                       and (s.typ <> 'felko' or s.task_id is null
                            or exists (select 1 from agent_tasks t where t.id = s.task_id and t.i_felko
                                         and t.felko_at is not distinct from s.felko_at))) then
    return 'uppdraget har lämnat felkön';
  end if;
  return null;
end $$;

-- Returnerar antalet kort som blev inaktuella. Ärendet ändras inte.
create function public.zeus_utredning_kort_403()
returns integer language plpgsql security definer set search_path = public as $$
declare
  q record;
  v_skal text;
  n int := 0;
begin
  for q in select b.id, b.bunt from zeus_agarbeslut b
            where b.status = 'vantar' and b.svar is null
              and b.bunt ~ '^utredning269:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            order by b.skapad_at loop
    v_skal := zeus_utredning_kort_skal_403(substring(q.bunt from 14)::uuid);
    continue when v_skal is null;
    update zeus_agarbeslut
       set status = 'inaktuell', verkstalld_at = coalesce(verkstalld_at, now()),
           resultat = left('Inaktuell (403): ' || v_skal || '; utredningens fråga behövs inte.', 2000)
     where id = q.id and status = 'vantar' and svar is null;
    if found then
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- ================================================================ 4. svepet
create function public.zeus_tekniska_kort_403()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v jsonb;
  v_avst int := 0;
  v_cockpit int := 0;
  v_utredning int := 0;
  v_fel int := 0;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: svepet för tekniska kort körs bara av pulsen (403)';
  end if;
  if zeus_avstamning_troskel_403() > 0 then
    for r in select l.id from zeus_vaxel_log l
              where l.status = 'osaker' and l.kostnad_sek < zeus_avstamning_troskel_403()
              order by l.created_at limit 50 loop
      begin
        v := zeus_avstamning_auto_403(r.id);
        if (v ->> 'avstamd')::boolean then
          v_avst := v_avst + 1;
        end if;
      exception when others then
        v_fel := v_fel + 1;
        insert into agent_events (event_type, data)
        values ('tekniska_kort403_fel', jsonb_build_object('del', 'avstamning', 'anrop_id', r.id, 'fel', left(sqlerrm, 300)));
      end;
    end loop;
  end if;
  begin
    v_cockpit := zeus_cockpit_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'cockpit', 'fel', left(sqlerrm, 300)));
  end;
  begin
    v_utredning := zeus_utredning_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'utredning', 'fel', left(sqlerrm, 300)));
  end;
  v := jsonb_build_object('avstamda', v_avst, 'cockpit', v_cockpit, 'utredning', v_utredning, 'fel', v_fel);
  if v_avst + v_cockpit + v_utredning + v_fel > 0 then
    insert into agent_events (event_type, data) values ('tekniska_kort_403', v);
  end if;
  return v;
end $$;

-- ================================================================ rättigheter (ingen API-roll)
revoke all on function public.zeus_avstamning_troskel_403() from public, anon, authenticated, service_role;
revoke all on function public.zeus_avstamning_hinder_403(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_avstamning_auto_403(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_cockpit_kort_403() from public, anon, authenticated, service_role;
revoke all on function public.zeus_utredning_kort_skal_403(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_utredning_kort_403() from public, anon, authenticated, service_role;
revoke all on function public.zeus_tekniska_kort_403() from public, anon, authenticated, service_role;

-- ================================================================ pulsen anropar svepet först (tillägg vid ankare)
do $puls403$
declare
  v_fn regprocedure := 'public.zeus_projektpuls_401()'::regprocedure;
  v_def text := pg_get_functiondef('public.zeus_projektpuls_401()'::regprocedure);
  v_ankare text := $ankare$  -- 0. Stäng 401:s ärenden vars orsak är borta.
$ankare$;
  v_tillagg text := $tillagg$  -- 403 (Tobias 2026-12-03, "fortsätt och bygg den"): först stängs tekniska kort vars orsak är borta, och små
  -- osäkra modellkostnader stäms av utan ägarfråga (zeus_tekniska_kort_403). Ett fel där stoppar inte pulsen.
  begin
    perform zeus_tekniska_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'svepet', 'fel', left(sqlerrm, 300)));
  end;

$tillagg$;
  n int;
  v text;
begin
  n := (length(v_def) - length(replace(v_def, v_ankare, ''))) / length(v_ankare);
  if n <> 1 then
    raise exception '403: zeus_projektpuls_401 har en okänd källtext: ankaret finns % gånger. Ingenting ändrat.', n;
  end if;
  execute replace(v_def, v_ankare, v_tillagg || v_ankare);
  select md5(prosrc) into v from pg_proc where oid = v_fn;
  if v is distinct from 'a7cdf6c3374ad10036240aefcaa38a3c' then
    raise exception '403: zeus_projektpuls_401 fick en oväntad källtext (md5 %) efter tillägget', v;
  end if;
end $puls403$;

-- ================================================================ självtestet
-- Läser bara det installerade schemat. Beteendet prövas i tests/db/tekniska_kort_403.sql.
create function public.zeus_selftest_tekniska_kort_403()
returns table(test text, ok boolean, detalj text)
language sql stable security definer set search_path = public, pg_temp as $$
  select 'Funktionerna', (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                           where n.nspname = 'public' and p.proname ~ '_403$' and p.proname !~ '^zeus_selftest_'
                             and p.prosecdef) = 7,
         'Sju security definer-funktioner med suffixet _403'
  union all
  select 'Ingen API-roll', not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace,
                                         unnest(array['anon', 'authenticated', 'service_role']) r
                                        where n.nspname = 'public' and p.proname ~ '_403$'
                                          and has_function_privilege(r, p.oid, 'EXECUTE')),
         'Ingen av 403:s funktioner kan köras av anon, authenticated eller service_role'
  union all
  select 'Fast search_path', not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname ~ '_403$' and p.proconfig is null),
         'Alla 403:s funktioner har fast search_path'
  union all
  select 'Inställningen', exists (select 1 from zeus_installningar where nyckel = 'projektpuls.avst_agartroskel_sek'
                                     and typ = 'heltal' and standard = '5'::jsonb and min = 0),
         'projektpuls.avst_agartroskel_sek finns med standard 5 kr'
  union all
  select 'Pulsen', (select md5(prosrc) from pg_proc where oid = 'public.zeus_projektpuls_401()'::regprocedure) = 'a7cdf6c3374ad10036240aefcaa38a3c'
         and (select prosecdef and proconfig is not null from pg_proc where oid = 'public.zeus_projektpuls_401()'::regprocedure)
         and not has_function_privilege('service_role', 'public.zeus_projektpuls_401()', 'EXECUTE')
         and not has_function_privilege('authenticated', 'public.zeus_projektpuls_401()', 'EXECUTE'),
         'Pulsen anropar svepet först (403:s källtext) och körs bara av cron'
  union all
  select 'Ägarens väg oförändrad',
         (select md5(prosrc) from pg_proc where oid = 'public.zeus_avstamning_agare_401(uuid,numeric,boolean)'::regprocedure)
           = '72ceff265dd0b8c4514139d9a6d1f444'
         and (select md5(prosrc) from pg_proc where oid = 'public.zeus_vaxel_avstam(uuid,numeric)'::regprocedure)
           = '79f0898285749a529bd44ae44a7d4f8a',
         'Avstämningen använder 401:s och Växelns oförändrade regel'
$$;
revoke all on function public.zeus_selftest_tekniska_kort_403() from public, anon, authenticated, service_role;
