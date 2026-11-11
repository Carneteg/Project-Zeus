-- 262: Zeus beter sig som det är beslutat – baslinjens körare, fasgrinden, lärandet och beteendevakten
-- [C-listad: punkt 1 utökar zeus_workflow_dispatch (214), som läser nyckeln zeus_github_dispatch i Vault; Tobias mergar].
--
-- Beteendegranskningen 2026-11-07 fann regler som gäller men aldrig verkar i praktiken. Tobias bad om att systemet
-- kontrolleras och får bete sig som det är beslutat. 262 rättar fyra av dem. Ingen fil i .github/workflows ändras,
-- inga data tas bort eller skrivs över, och ingen fråga ställs till ägaren.
--
-- 1. Baslinjens körare (237). Underlagskön zeus_projekt_underlag_ko töms bara av cloud.provision i
--    zeus-project-infrastructure.yml, som står på GitHubs schema varje timme men i praktiken körs med flera timmars
--    mellanrum. Nu startar databasen provisioneringen när kön har ett jobb, på samma sätt som 172 (zeus_moln_dispatch)
--    och 214 (zeus_workflow_dispatch) startar annat molnarbete: zeus_moln_svep (pg_cron zeus-moln-svep, varje minut)
--    anropar zeus_underlag_start, som skickar workflow_dispatch för zeus-project-infrastructure.yml när ett jobb kan
--    tas (samma villkor som zeus_projekt_underlag_ta, eller ett importerat repo vars åtkomst ska verifieras först),
--    högst en gång per underlag.start_intervall_min (10 minuter). Arbetsflödet tar hela kön. zeus_workflow_dispatch
--    (214) får arbetsflödet i sin lista; samma nyckel, pg_net och brytare (zeus.moln_dispatch_av), och varje start
--    loggas i zeus_start_logg (orsak underlag). Arbetsflödet har redan workflow_dispatch och miljön zeus-cloud, som
--    zeus-cloud-run.yml, zeus-agarbeslut.yml och zeus-aterstall.yml; det behöver inte ändras.
-- 2. Fasgrinden (195) kan gå av sig själv. Steg 1 (Idé -> Validering) kräver milstolpe_satt, men bara ägaren skapar
--    initiativ och milstolpar (195, 99/210), så Polymorphic har stått i Idé sedan 10-31 och zeus_fasgrind_svep gör
--    ingenting. Nu räknas också en godkänd (eller klar) byggplan där varje del har ett mätbart klart när
--    (zeus_byggplan_klart_nar_matbart: minst ett kriterium med text) som milstolpe_satt. Planens godkännande är redan
--    beslutet (BK-A, 230), fassteget loggas i zeus_sjalvandring av zeus_steg_auto (230) och ångras med
--    zeus_sjalvandring_angra som förut. Inget nytt initiativ eller ny milstolpe skapas, så inget nytt behöver ångras.
--    Lansering och Intäkt kräver fortfarande ägarens ja (BK-B, zeus_steg_auto_max = 2): inget automatiskt steg efter
--    Bygge.
-- 3. Lärandet (105) börjar verka. zeus_larande_sammanstall läser bara zeus_utfall med steg utom uppdrag, men varje rad
--    där har steg uppdrag, och byggfelen hamnar i zeus_forsok. zeus_lardomar och zeus_forbattringsforslag har därför
--    aldrig fått en rad. Nu ger samma felsignatur i zeus_forsok (resultat fel eller underkand, byggarens försök, inte
--    provfall) minst larande.forsok_min gånger (3) på 30 dagar en lärdom (hypotes; verifierad vid 5 ordrar på 2 dagar,
--    som förut), med en fast åtgärd per signatur. Spärrar, miljöfel och 261:s systematiska CI-fel (felsignaturen
--    system_ci, eller 261:s fält systemfel, som läses ur to_jsonb) räknas inte mot
--    byggarna. En sådan lärdom föråldras när 5 försök av samma uppgiftstyp godkänns efter den. zeus_insikter (105)
--    anger en sådan lärdoms belägg som zeus_forsok och eftermäter ett infört förslag mot byggförsöken med samma
--    signatur (uppgiftstyp, felsignatur och klass); äldre lärdomar visas och mäts som förut.
-- 4. Beteendevakten, varje timme. Granskningens huvudregler som SQL-kontroller (zeus_beteende_<kontroll>):
--      leverans            ingen godkänd order på beteende.leverans_timmar (24) medan minst beteende.leverans_min_fel
--                          (3) byggförsök misslyckas;
--      ci_samma            samma röda CI-jobb (inte miljöjobben, 249) i minst beteende.ci_ordrar (3) ordrar på
--                          beteende.ci_timmar (24);
--      arende_utan_forsok  ett öppet zeus_arende (arbete eller incident) äldre än beteende.arende_timmar (24) utan försök;
--      teknisk_fraga       en väntande fråga i zeus_agarbeslut efter 253 med teknisk beslutsklass;
--      reservation         en reservation (reserverad) i zeus_vaxel_log äldre än beteende.reservation_min (30);
--      cron_utan_resultat  zeus-larande eller zeus-fasgrind-svep har körts under beteende.cron_dagar (3) men inte gett
--                          det underlaget kräver (en lärdom, ett fassteg för en grön grind);
--      fas_fast            ett projekt i Idé eller Validering utan fasbyte på beteende.fas_dagar (7) dagar fast planer
--                          har godkänts under tiden.
--    zeus_beteendevakt_kor kör dem från pg_cron-jobbet zeus-fasgrind-svep (minut 41, finns sedan 230; kommandot får ett
--    anrop efter fasgrinden). En kontroll som faller öppnar eller uppdaterar EN zeus_arende (klass incident, källa
--    beteendevakt, signatur beteende:<kontroll>, 253:s zeus_arende_oppna), så att utredningen (261) tar den; ett öppet
--    ärende som ingen har börjat på stängs (lost) när kontrollen är grön igen. Inga frågor i beslutskön. Varje
--    körning loggas i zeus_beteendevakt_logg, och vyn zeus_beteendevakt visar senaste läget per kontroll (ok eller fel
--    och bevisen) för Kommandobryggan. Gränserna är inställningar.
--
-- Kräver 214, 230, 237, 249, 253 och 261 (spärren överst avbryter innan något ändras). 261 krävs så att 262 körs efter
-- 261: annars gör nästa zeus-larande de systematiska CI-felen, som 261 klassar som system_ci, till lärdomar mot byggarna.
--
-- Ersatta funktioner, kopierade i sin helhet ur sin senaste definition (ändringarna märkta 262): zeus_workflow_dispatch
-- (214), zeus_moln_svep (207), vyn zeus_fasgrind_status (230), zeus_larande_sammanstall (105) och zeus_insikter (105).
-- Ändras någon av dem igen måste 262:s kopia tas om. 262 rör inga funktioner i #625 (261), #626 (240) eller #627 (263).
-- Självtest zeus_selftest_beteende_262, mutationsprov tests/db/beteende_262.sql.

do $$
begin
  if to_regclass('public.zeus_arende') is null or to_regprocedure('zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('zeus_beslut_klass(text,text,jsonb)') is null then
    raise exception '262 kräver 253 (zeus_arende och beslutsklassen)';
  end if;
  if to_regclass('public.zeus_projekt_underlag_ko') is null or to_regprocedure('zeus_underlag_finns(uuid)') is null then
    raise exception '262 kräver 237 (underlagskön)';
  end if;
  if to_regprocedure('zeus_workflow_dispatch(text,text,text)') is null or to_regclass('public.zeus_start_logg') is null then
    raise exception '262 kräver 214 (zeus_workflow_dispatch)';
  end if;
  if to_regprocedure('zeus_steg_auto(uuid)') is null or to_regprocedure('zeus_byggplan_gallande(uuid)') is null then
    raise exception '262 kräver 230 (fasgrinden och planens status klar)';
  end if;
  if to_regprocedure('zeus_ci_miljojobb()') is null then
    raise exception '262 kräver 249 (miljöjobben)';
  end if;
  if to_regprocedure('zeus_utredning_svep()') is null then
    raise exception '262 kräver 261 (zeus_utredning_svep, utredningen av ärenden)';
  end if;
end $$;

-- ================================================================ inställningar

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('underlag.start_intervall_min', '10', '10', 'heltal', 1, 120, null, 'minuter',
   'Underlagskön (237, 262): när ett jobb väntar startar databasen provisioneringen (zeus-project-infrastructure.yml) högst en gång per så många minuter. Arbetsflödet tar hela kön.'),
  ('larande.forsok_min', '3', '3', 'heltal', 2, 20, null, 'försök',
   'Lärandet (105, 262): så många byggförsök med samma felsignatur på 30 dagar ger en lärdom (hypotes; verifierad vid 5 ordrar på 2 dagar). Spärrar, miljöfel och systematiska CI-fel räknas inte.'),
  ('beteende.leverans_timmar', '24', '24', 'heltal', 1, 168, null, 'timmar',
   'Beteendevakten (262): ingen godkänd order på så många timmar medan byggförsök misslyckas är ett fel.'),
  ('beteende.leverans_min_fel', '3', '3', 'heltal', 1, 50, null, 'försök',
   'Beteendevakten (262): så många misslyckade byggförsök inom beteende.leverans_timmar utan någon godkänd order är ett fel.'),
  ('beteende.ci_ordrar', '3', '3', 'heltal', 2, 20, null, 'ordrar',
   'Beteendevakten (262): samma röda CI-jobb (inte miljöjobben) i så många ordrar inom beteende.ci_timmar är ett fel.'),
  ('beteende.ci_timmar', '24', '24', 'heltal', 1, 168, null, 'timmar',
   'Beteendevakten (262): fönstret för samma röda CI-jobb i flera ordrar.'),
  ('beteende.arende_timmar', '24', '24', 'heltal', 1, 168, null, 'timmar',
   'Beteendevakten (262): ett öppet ärende (arbete eller incident) som är äldre än så här utan ett enda försök är ett fel.'),
  ('beteende.reservation_min', '30', '30', 'heltal', 5, 1440, null, 'minuter',
   'Beteendevakten (262): en reservation i växeln (reserverad) som är äldre än så här har inte avräknats och är ett fel.'),
  ('beteende.cron_dagar', '3', '3', 'heltal', 1, 30, null, 'dagar',
   'Beteendevakten (262): perioden där zeus-larande och zeus-fasgrind-svep ska ha gett det underlaget kräver när de har körts.'),
  ('beteende.fas_dagar', '7', '7', 'heltal', 1, 60, null, 'dagar',
   'Beteendevakten (262): ett projekt i Idé eller Validering utan fasbyte på så många dagar fast planer har godkänts under tiden är ett fel.')
on conflict (nyckel) do nothing;

-- ================================================================ 1. baslinjens körare

-- Startloggen (214) får provisioneringen och orsaken underlag. Bara listorna i två check-villkor vidgas; inga rader ändras.
alter table zeus_start_logg drop constraint if exists zeus_start_logg_workflow_check;
alter table zeus_start_logg add constraint zeus_start_logg_workflow_check
  check (workflow in ('zeus-agarbeslut.yml', 'zeus-aterstall.yml', 'zeus-project-infrastructure.yml'));
alter table zeus_start_logg drop constraint if exists zeus_start_logg_orsak_check;
alter table zeus_start_logg add constraint zeus_start_logg_orsak_check
  check (orsak in ('ny_begaran', 'reserv', 'gav_upp', 'fel_fraga', 'okand', 'underlag'));

-- 214:s funktion, kopierad i sin helhet; ändringen (262) är att provisioneringen också kan startas.
create or replace function zeus_workflow_dispatch(p_workflow text, p_orsak text default 'okand', p_ref text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  v_token text;
  v_req bigint;
  v_lage text := 'skickad';
begin
  if p_workflow is null
     or p_workflow not in ('zeus-agarbeslut.yml', 'zeus-aterstall.yml', 'zeus-project-infrastructure.yml') then  -- 262
    raise exception 'zeus_spärr: arbetsflödet % startas inte härifrån', coalesce(p_workflow, '(tomt)');
  end if;
  if coalesce(current_setting('zeus.moln_dispatch_av', true), '') = '1' then
    v_lage := 'av';
  else
    -- Ett fel i själva anropet får aldrig stoppa den som startar; det syns i loggen och reserven tar det.
    begin
      if to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null then
        v_lage := 'ingen_nyckel';
      else
        select decrypted_secret into v_token from vault.decrypted_secrets where name = 'zeus_github_dispatch' limit 1;
        if v_token is null or length(v_token) < 20 then
          v_lage := 'ingen_nyckel';
        else
          execute 'select net.http_post(url := $1, body := $2, params := $3, headers := $4, timeout_milliseconds := 10000)'
            into v_req
            using 'https://api.github.com/repos/Carneteg/Project-Zeus/actions/workflows/' || p_workflow || '/dispatches',
                  jsonb_build_object('ref', 'main'),
                  '{}'::jsonb,
                  jsonb_build_object('Authorization', 'Bearer ' || v_token,
                                     'Accept', 'application/vnd.github+json',
                                     'X-GitHub-Api-Version', '2022-11-28',
                                     'User-Agent', 'zeus-start-214',
                                     'Content-Type', 'application/json');
        end if;
      end if;
    exception when others then
      v_lage := 'fel';
    end;
  end if;
  insert into zeus_start_logg (workflow, orsak, ref, request_id, lage)
  values (p_workflow, coalesce(p_orsak, 'okand'), p_ref, v_req, v_lage);
  return v_lage = 'skickad';
end $$;
revoke all on function zeus_workflow_dispatch(text, text, text) from public, anon, authenticated, service_role;

-- Ett jobb i underlagskön som provisioneringen kan ta nu: samma villkor som zeus_projekt_underlag_ta (237), eller ett
-- importerat repo vars åtkomst först ska verifieras i samma körning (zeus_projekt_infra_ta tar det före kön). Det
-- äldsta först, som kön. Null när inget väntar.
create or replace function zeus_underlag_start_vantar()
returns uuid language sql stable security definer set search_path = public as $$
  select q.project_id
    from zeus_projekt_underlag_ko q join board_projects b on b.id = q.project_id
   where q.behovs and q.retry_at <= now() and b.status = 'aktiv'
     and (q.lease_until is null or q.lease_until <= clock_timestamp())
     and ((not exists (select 1 from zeus_projekt_infra i
                        where i.project_id = q.project_id and i.importerad and i.status <> 'klar')
           and zeus_underlag_finns(q.project_id))
          or exists (select 1 from zeus_projekt_infra i
                      where i.project_id = q.project_id and i.importerad and i.status <> 'klar' and i.repo <> ''
                        and i.retry_at <= now() and (i.lease_until is null or i.lease_until <= clock_timestamp())))
   order by q.uppdaterad_at, q.project_id
   limit 1
$$;
revoke all on function zeus_underlag_start_vantar() from public, anon, authenticated, service_role;

-- Startar provisioneringen (zeus-project-infrastructure.yml) när underlagskön har ett jobb, högst en gång per
-- underlag.start_intervall_min. Anropas av zeus_moln_svep varje minut. Ingen API-roll når den direkt.
-- Självtestet sätter zeus.underlag_start_prov: då räknas bara provets egna starter i intervallet, så att en riktig
-- start strax före provet inte gör det rött (flaggan är transaktionslokal och rullas tillbaka med provet).
create or replace function zeus_underlag_start(p_orsak text default 'svep')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_p uuid;
  v_min int := greatest(coalesce((zeus_installning('underlag.start_intervall_min') #>> '{}')::int, 10), 1);
  v_prov boolean := coalesce(current_setting('zeus.underlag_start_prov', true), '') = '1';
  v_skickad boolean;
begin
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('start', false, 'orsak', 'nodstopp');
  end if;
  v_p := zeus_underlag_start_vantar();
  if v_p is null then
    return jsonb_build_object('start', false, 'orsak', 'tom_ko');
  end if;
  if exists (select 1 from zeus_start_logg l
              where l.workflow = 'zeus-project-infrastructure.yml' and l.orsak = 'underlag'
                and l.skapad_at > now() - make_interval(mins => v_min)
                and (not v_prov or l.ref = v_p::text)) then
    return jsonb_build_object('start', false, 'orsak', 'nyligen', 'project_id', v_p);
  end if;
  v_skickad := zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'underlag', v_p::text);
  return jsonb_build_object('start', true, 'skickad', v_skickad, 'project_id', v_p, 'av', coalesce(p_orsak, 'svep'));
end $$;
revoke all on function zeus_underlag_start(text) from public, anon, authenticated, service_role;

-- 172:s funktion som 207 ändrade, kopierad i sin helhet ur 207; tillägget (262) är underlagskönas start sist.
create or replace function zeus_moln_svep()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  -- Startad längre än tidsgränsen plus 5 minuter: GitHub har stoppat jobbet. Kostnaden bokförs på
  -- tidsgränsen, och uppdraget som molnet hade tagit går den vanliga felvägen i 042 (omförsök eller
  -- felkön). recover_interrupted_tasks tar det aldrig, eftersom zeus-cloud alltid har samma worker-id.
  for h in
    update zeus_moln_korningar k
       set status = 'avbruten', klar_at = now(), sekunder = zeus_moln_korning_timeout_min(k.id) * 60, ore_per_minut = v_ore,
           kostnad_sek = zeus_moln_korning_timeout_min(k.id) * v_ore / 100.0,
           -- Hann körningen inte claima uppdraget kan det begäras igen med samma försök.
           orsak = case when exists (select 1 from agent_tasks t where t.id = k.task_id
                                        and t.status in ('claimed', 'running') and t.claimed_by is not distinct from v_moln)
                        then 'hangd' else 'hangd_fore_claim' end
     where status = 'startad' and startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id) + 5)
    returning id, task_id, zeus_moln_korning_timeout_min(id) as tmin
  loop
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = 'timeout: molnkörningen stoppades vid tidsgränsen (' || h.tmin || ' min)'
     where id = h.task_id and status in ('claimed', 'running') and claimed_by is not distinct from v_moln;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (h.task_id, v_moln, 'moln_hangd', jsonb_build_object('korning_id', h.id));
  end loop;
  -- Begärd men aldrig startad inom 15 minuter: ingen runner kördes, ingen kostnad.
  update zeus_moln_korningar
     set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = v_ore, kostnad_sek = 0,
         orsak = 'start_uteblev'
   where status = 'begard' and begard_at < now() - interval '15 minutes';
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Bästa möjliga, som i zeus_moln_klar: ett fel i nästa begäran får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (event_type, data)
    values ('moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_svep'));
  end;
  -- 262: underlagskön (237) startar provisioneringen här, varje minut, i stället för bara GitHubs schema. Bästa
  -- möjliga: ett fel i starten får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_underlag_start('svep');
  exception when others then
    insert into agent_events (event_type, data)
    values ('underlag_start_fel', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
end $$;

revoke all on function zeus_moln_svep() from public, anon, authenticated, service_role;

-- ================================================================ 2. fasgrinden kan gå av sig själv

-- Har varje del i planen ett mätbart klart när? Minst ett kriterium per del med text (minst 3 tecken). Planförslaget
-- (185) kräver redan 1–10 kriterier per del; funktionen prövar det igen, så att milstolpe_satt aldrig vilar på en tom
-- lista.
create or replace function zeus_byggplan_klart_nar_matbart(p_delar jsonb)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(jsonb_typeof(p_delar) = 'array' and jsonb_array_length(p_delar) > 0
                  and not exists (
                    select 1 from jsonb_array_elements(p_delar) d
                     where case when jsonb_typeof(d -> 'klart_nar') = 'array'
                                then not exists (select 1 from jsonb_array_elements(d -> 'klart_nar') k
                                                  where jsonb_typeof(k) = 'string' and length(btrim(k #>> '{}')) >= 3)
                                else true end), false)
$$;
revoke all on function zeus_byggplan_klart_nar_matbart(jsonb) from public, anon;
grant execute on function zeus_byggplan_klart_nar_matbart(jsonb) to authenticated, service_role;

-- 230:s vy, kopierad i sin helhet; ändringen (262) är att en godkänd plan med mätbart klart när uppfyller milstolpe_satt.
create or replace view zeus_fasgrind_status with (security_invoker = true) as
with p as (
  select bp.id, bp.status, bp.phase, zeus_fas_steg(bp.phase) as steg
    from board_projects bp where bp.status <> 'dödad'
),
kill as (
  select x.project_id, array_agg(x.orsak order by x.orsak) as utlosta from (
    select m.project_id, 'Milstolpe ' || m.titel || ': ' || m.kill_orsak as orsak
      from zeus_milstolpar_status m where m.kill_utlost
    union all
    select s.project_id, case k when 'ingen_efterfragan' then 'Stoppkriterium: ingen efterfrågan'
                                when 'ingen_intakt' then 'Stoppkriterium: ingen verifierad intäkt'
                                when 'lag_intakt' then 'Stoppkriterium: låg intäkt'
                                else 'Stoppkriterium: ' || k end
      from zeus_projekt_status s cross join lateral unnest(s.stoppkriterier) as k
  ) x group by x.project_id
),
fakta as (
  select p.id as project_id,
         (select count(*) from zeus_milstolpar m join zeus_initiativ i on i.id = m.initiativ_id
           where m.project_id = p.id and i.status = 'aktivt' and m.status in ('oppen', 'nadd')) as milstolpar,
         ps.betalningar, ps.registreringar, ps.svar, coalesce(ps.bevis_uppfyllt, false) as efterfragan,
         coalesce(ps.intakt_verifierad_sek, 0) as intakt,
         pl.version as plan_version, pl.delar as plan_delar, pl.godkanda as plan_godkanda,
         mb.version as plan_matbar_version,  -- 262: den senaste godkända planen med mätbart klart när
         pm.mal, pm.varde, coalesce(pm.verifierad, false) as mal_verifierad,
         kill.utlosta
    from p
    left join zeus_projekt_status ps on ps.project_id = p.id
    left join lateral (
      select b.version, jsonb_array_length(b.delar) as delar,
             (select count(*) from jsonb_array_elements(b.delar) d
               where exists (select 1 from zeus_byggorder o
                              where o.plan_id = b.id and o.del_nr = (d ->> 'nr')::int and o.status = 'godkand')) as godkanda
        from zeus_byggplaner b where b.id = zeus_byggplan_gallande(p.id)  -- 230: godkänd, annars senast klar
    ) pl on true
    left join lateral (  -- 262
      select b.version from zeus_byggplaner b
       where b.project_id = p.id and b.status in ('godkand', 'klar') and zeus_byggplan_klart_nar_matbart(b.delar)
       order by b.version desc limit 1
    ) mb on true
    left join zeus_projekt_mal pm on pm.project_id = p.id
    left join kill on kill.project_id = p.id
),
krav as (
  select p.id as project_id, s.n as till_steg, g.id as krav_id, g.typ, g.rubrik, g.obligatorisk,
         null::text as m_status, null::text as bevis_text, null::text as bevis_kalla, null::timestamptz as uppfylld_at
    from p cross join generate_series(1, 5) as s(n)
    join zeus_fasgrind g on g.project_id is null and coalesce(g.till_steg, s.n) = s.n
  union all
  select g.project_id, g.till_steg, g.id, g.typ, g.rubrik, g.obligatorisk, null, g.bevis_text, g.bevis_kalla, g.uppfylld_at
    from zeus_fasgrind g join p on p.id = g.project_id
  union all
  select m.project_id, m.till_steg, m.id, 'milstolpe_nadd', 'Milstolpe nådd: ' || m.titel, true, m.status,
         m.bevis_text, m.bevis_kalla, m.markerad_at
    from zeus_milstolpar m join zeus_initiativ i on i.id = m.initiativ_id join p on p.id = m.project_id
   where m.till_steg is not null and m.status <> 'stoppad' and i.status <> 'stoppat'
),
utfall as (
  select k.*, f.milstolpar, f.betalningar, f.registreringar, f.svar, f.efterfragan, f.intakt, f.plan_version,
         f.plan_delar, f.plan_godkanda, f.mal, f.varde, f.mal_verifierad, f.utlosta,
         f.plan_matbar_version,  -- 262
         case k.typ
           when 'milstolpe_satt' then f.milstolpar > 0 or f.plan_matbar_version is not null  -- 262
           when 'efterfragebevis' then f.efterfragan
           when 'byggplan_klar' then coalesce(f.plan_delar > 0 and f.plan_godkanda = f.plan_delar, false)
           when 'intakt_verifierad' then f.intakt > 0
           when 'mal_natt' then coalesce(f.mal_verifierad and f.varde >= f.mal, false)
           when 'inga_kill' then f.utlosta is null
           when 'manuellt' then k.uppfylld_at is not null
           when 'milstolpe_nadd' then k.m_status = 'nadd'
           else false end as ok
    from krav k join fakta f on f.project_id = k.project_id
)
select u.project_id, p.steg, u.till_steg, coalesce(u.till_steg = p.steg + 1, false) as nasta,
       u.krav_id, u.typ, u.rubrik, u.obligatorisk, u.ok as uppfylld,
       case u.typ
         when 'milstolpe_satt' then case when u.milstolpar = 0 and u.plan_matbar_version is not null  -- 262
                                         then 'Godkänd byggplan v' || u.plan_matbar_version || ' med mätbart klart när för varje del'
                                         else u.milstolpar || ' öppna eller nådda milstolpar i aktiva initiativ' end
         when 'efterfragebevis' then format('Betalningar %s av %s · registreringar %s av %s · svar %s av %s',
                                            coalesce(u.betalningar, 0), zeus_boardos_tal('projekt.bevis_betalningar'),
                                            coalesce(u.registreringar, 0), zeus_boardos_tal('projekt.bevis_registreringar'),
                                            coalesce(u.svar, 0), zeus_boardos_tal('projekt.bevis_svar'))
         when 'byggplan_klar' then coalesce('Plan v' || u.plan_version || ': ' || u.plan_godkanda || ' av ' || u.plan_delar || ' delar godkända',
                                            'Ingen godkänd byggplan')
         when 'intakt_verifierad' then 'Verifierad intäkt ' || round(u.intakt, 2) || ' kr'
         when 'mal_natt' then case when u.mal is null then 'Inget mätbart mål satt'
                                   when not u.mal_verifierad then 'Målet ' || u.mal || ' saknar verifierad källa'
                                   else 'Värde ' || coalesce(u.varde::text, 'okänt') || ' av målet ' || u.mal end
         when 'inga_kill' then coalesce(array_to_string(u.utlosta, ' · '), 'Inga utlösta')
         when 'manuellt' then coalesce(u.bevis_text, case when u.ok then 'Bevis inlagt' else 'Bevis saknas' end)
         when 'milstolpe_nadd' then case u.m_status when 'nadd' then coalesce(u.bevis_text, 'Nådd')
                                                    when 'utlost' then 'Kill-kriteriet är utlöst'
                                                    else 'Inte nådd än' end
       end as bevis,
       case u.typ
         when 'milstolpe_satt' then case when u.milstolpar = 0 and u.plan_matbar_version is not null  -- 262
                                         then 'zeus_byggplaner' else 'zeus_milstolpar' end
         when 'efterfragebevis' then 'zeus_efterfragebevis'
         when 'byggplan_klar' then 'zeus_byggorder'
         when 'intakt_verifierad' then 'board_revenue'
         when 'mal_natt' then 'zeus_projekt_mal'
         when 'inga_kill' then 'zeus_milstolpar, zeus_projekt_status'
         else u.bevis_kalla end as kalla,
       case when u.ok then u.uppfylld_at end as uppfylld_at
  from utfall u join p on p.id = u.project_id;

-- ================================================================ 3. lärandet ur byggförsöken

-- Räknas ett byggförsöks fel mot byggaren, så att det kan bli en lärdom? Inte spärrar och stopp (budget, skyddsregel,
-- förbedömning, blockerad order, 105:s spärrkategorier), inte miljöfel (249), inte 261:s systematiska CI-fel
-- (felsignaturen system_ci eller fältet systemfel) och inte ett okänt fel.
create or replace function zeus_larande_forsok_raknas(p_felsignatur text, p_systemfel text)
returns boolean language sql immutable set search_path = public as $$
  select coalesce(p_felsignatur, '') <> ''
     and p_felsignatur not in ('miljo', 'system_ci', 'okant', 'budget', 'skyddsregel', 'forbedomning', 'blockerad')
     and coalesce(p_systemfel, '') = ''
     and not zeus_larande_sparrkategori(p_felsignatur)
$$;
revoke all on function zeus_larande_forsok_raknas(text, text) from public, anon, authenticated, service_role;

-- Lärdomens signatur för en felsignatur i byggförsöken (samma i sammanställningen och i beteendevakten).
create or replace function zeus_larande_forsok_signatur(p_klass text, p_typ text, p_felsignatur text)
returns text language sql immutable set search_path = public as $$
  select md5('forsok|' || coalesce(p_klass, '') || '|' || coalesce(p_typ, '') || '|' || coalesce(p_felsignatur, ''))
$$;
revoke all on function zeus_larande_forsok_signatur(text, text, text) from public, anon, authenticated, service_role;

-- Fasta åtgärder per felsignatur i byggförsöken (203:s och 249:s zeus_felsignatur), aldrig fritext ur ett försök.
create or replace function zeus_larande_forsok_atgard(p_felsignatur text)
returns text language sql immutable set search_path = public as $$
  select case p_felsignatur
    when 'ci_rod' then 'Kör projektets tester och bygge i byggsteget och läs de röda CI-jobben innan leverans; lägg ett test för felet.'
    when 'ingen_klar' then 'Avsluta bygget med ett uttryckligt klart-anrop och dela arbetet så att det ryms i varven.'
    when 'avklippt' then 'Skriv mindre filer per anrop så att svaret inte klipps av vid tokentaket.'
    when 'journal' then 'Fyll i byggjournalen innan leverans.'
    when 'inga_andringar' then 'Kontrollera att ändringen faktiskt skrivs till orderns filer innan leverans.'
    when 'kostnadstak' then zeus_larande_atgard('tidsgrans')
    when 'tidstak' then zeus_larande_atgard('tidsgrans')
    when 'stegtak' then zeus_larande_atgard('tidsgrans')
    when 'tidsgrans' then zeus_larande_atgard('tidsgrans')
    when 'ovrigt' then zeus_larande_atgard('granskning_underkand')
    else zeus_larande_atgard(p_felsignatur)
  end
$$;
revoke all on function zeus_larande_forsok_atgard(text) from public, anon, authenticated, service_role;

-- 105:s funktion, kopierad i sin helhet; tilläggen (262) är steg 1b (byggförsöken) och föråldringen av deras lärdomar.
create or replace function zeus_larande_sammanstall()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v_sig text;
  v_status text;
  v_nya_lardomar int := 0;
  v_nya_forslag int := 0;
  v_foraldrade int := 0;
  v_idag int;
  v_tak int := 5;
  -- 262: så många byggförsök med samma felsignatur ger en lärdom.
  v_forsok_min int := greatest(coalesce((zeus_installning('larande.forsok_min') #>> '{}')::int, 3), 2);
  l zeus_lardomar;
  v_id bigint;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren och schemat sammanställer lärandet';
  end if;
  perform set_config('zeus.larande_fn', '1', true);

  -- 1. Problem: samma steg och kategori i minst 3 rotuppdrag (30 dagar). Spärrar räknas aldrig.
  for r in
    select coalesce(b.uppgiftsklass, case when a.projekt_id is not null then 'projekt' else 'bygge' end) as klass,
           u.steg, u.kategori, array_agg(u.id order by u.created_at desc) as ids,
           count(distinct u.rot_task_id) as rotar, count(distinct u.created_at::date) as dagar,
           max(u.created_at) as senast, max(u.kodversion) as kod
    from zeus_utfall u join agent_tasks a on a.id = u.task_id
    left join lateral (select uppgiftsklass from zeus_beslutsunderlag z where z.task_id = u.task_id limit 1) b on true
    where u.utfall = 'misslyckad' and u.created_at > now() - interval '30 days'
      and not zeus_larande_sparrkategori(u.kategori) and u.steg <> 'uppdrag'
    group by 1, 2, 3
    having count(distinct u.rot_task_id) >= 3
  loop
    v_sig := md5('problem|' || r.klass || '|' || r.steg || '|' || coalesce(r.kategori, ''));
    v_status := case when r.rotar >= 5 and r.dagar >= 2 then 'verifierad' else 'hypotes' end;
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, kodversion, senaste_stod, giltig_till)
    values (v_sig, 'problem', r.klass, r.steg, r.kategori,
            'Steget ' || r.steg || ' misslyckas med ' || coalesce(r.kategori, 'okänd kategori') || ' i ' || r.klass || '-uppdrag.',
            zeus_larande_atgard(r.kategori),
            r.rotar || ' rotuppdrag med samma fel på ' || r.dagar || ' dagar.',
            r.ids[1:50], r.rotar, v_status, 'uppgiftsklass ' || r.klass || ', steget ' || r.steg,
            r.kod, r.senast, r.senast + interval '30 days')
    on conflict (signatur) do update
      set belagg = excluded.belagg, rotuppdrag = excluded.rotuppdrag, utfall = excluded.utfall,
          status = case when zeus_lardomar.status = 'verifierad' then 'verifierad' else excluded.status end,
          kodversion = excluded.kodversion, senaste_stod = excluded.senaste_stod, giltig_till = excluded.giltig_till,
          uppdaterad_at = now()
      where zeus_lardomar.senaste_stod < excluded.senaste_stod or zeus_lardomar.rotuppdrag < excluded.rotuppdrag;
    if found then v_nya_lardomar := v_nya_lardomar + 1; end if;
  end loop;

  -- 1b. 262: Problem ur byggförsöken. Varje rad i zeus_utfall har steg uppdrag, så steg 1 träffar aldrig, och byggfelen
  -- hamnar bara i zeus_forsok. Samma felsignatur i byggarens försök (inte provfall) minst larande.forsok_min gånger
  -- (30 dagar) ger en lärdom. Spärrar, miljöfel och 261:s systematiska CI-fel räknas inte mot byggarna; 261:s fält
  -- systemfel läses ur to_jsonb. Steget är bygge:<uppgiftstyp>.
  for r in
    select x.klass, x.uppgiftstyp, x.felsignatur, array_agg(x.id order by x.skapad_at desc) as ids, count(*) as antal,
           count(distinct x.rot) as rotar, count(distinct x.skapad_at::date) as dagar, max(x.skapad_at) as senast,
           max(x.version) as kod
      from (select f.id, f.uppgiftstyp, f.felsignatur, f.skapad_at, f.version,
                   case when f.project_id is not null then 'projekt' else 'bygge' end as klass,
                   coalesce(f.order_id::text, f.task_id::text, f.id::text) as rot
              from zeus_forsok f
             where f.resultat in ('fel', 'underkand') and f.skapad_at > now() - interval '30 days'
               and f.roll = 'bygg' and not f.testfall
               and zeus_larande_forsok_raknas(f.felsignatur, to_jsonb(f) ->> 'systemfel')) x
     group by x.klass, x.uppgiftstyp, x.felsignatur
    having count(*) >= v_forsok_min
  loop
    v_sig := zeus_larande_forsok_signatur(r.klass, r.uppgiftstyp, r.felsignatur);
    v_status := case when r.rotar >= 5 and r.dagar >= 2 then 'verifierad' else 'hypotes' end;
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, kodversion, senaste_stod, giltig_till)
    values (v_sig, 'problem', r.klass, 'bygge:' || r.uppgiftstyp, r.felsignatur,
            left('Byggförsöket (' || r.uppgiftstyp || ') misslyckas med felsignaturen ' || r.felsignatur || ' i '
                 || r.klass || '-uppdrag.', 300),
            zeus_larande_forsok_atgard(r.felsignatur),
            left(r.antal || ' byggförsök i ' || r.rotar || ' ordrar med samma felsignatur på ' || r.dagar
                 || ' dagar (zeus_forsok).', 300),
            r.ids[1:50], r.rotar, v_status,
            left('zeus_forsok: uppgiftstyp ' || r.uppgiftstyp || ', felsignatur ' || r.felsignatur, 200),
            r.kod, r.senast, r.senast + interval '30 days')
    on conflict (signatur) do update
      set belagg = excluded.belagg, rotuppdrag = excluded.rotuppdrag, utfall = excluded.utfall,
          status = case when zeus_lardomar.status = 'verifierad' then 'verifierad' else excluded.status end,
          kodversion = excluded.kodversion, senaste_stod = excluded.senaste_stod, giltig_till = excluded.giltig_till,
          uppdaterad_at = now()
      where zeus_lardomar.senaste_stod < excluded.senaste_stod or zeus_lardomar.rotuppdrag < excluded.rotuppdrag;
    if found then v_nya_lardomar := v_nya_lardomar + 1; end if;
  end loop;

  -- 2. Framgång: verifierad leverans vid första försöket i minst 5 rotuppdrag och 80 %.
  for r in
    select b.uppgiftsklass as klass, array_agg(u.id order by u.created_at desc) as ids,
           count(*) filter (where u.forsok = 1) as forsta, count(distinct u.rot_task_id) as rotar, max(u.created_at) as senast
    from zeus_utfall u join zeus_beslutsunderlag b on b.task_id = u.task_id
    where u.utfall = 'lyckad' and u.steg in ('leverans', 'efterkontroll') and u.created_at > now() - interval '30 days'
    group by 1
    having count(distinct u.rot_task_id) >= 5 and count(*) filter (where u.forsok = 1)::numeric / count(*) >= 0.8
  loop
    v_sig := md5('framgang|' || r.klass);
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, senaste_stod, giltig_till)
    values (v_sig, 'framgang', r.klass, 'leverans', null,
            r.klass || '-uppdrag levereras oftast verifierat vid första försöket.',
            'Behåll nuvarande arbetssätt för ' || r.klass || '-uppdrag; ändra det bara efter ett test mot baslinjen.',
            r.forsta || ' av ' || r.rotar || ' verifierade leveranser vid första försöket.',
            r.ids[1:50], r.rotar, 'verifierad', 'uppgiftsklass ' || r.klass, r.senast, r.senast + interval '30 days')
    on conflict (signatur) do update
      set belagg = excluded.belagg, rotuppdrag = excluded.rotuppdrag, utfall = excluded.utfall, status = 'verifierad',
          senaste_stod = excluded.senaste_stod, giltig_till = excluded.giltig_till, uppdaterad_at = now()
      where zeus_lardomar.senaste_stod < excluded.senaste_stod;
  end loop;

  -- 3. Föråldra: utgångna, eller problem som slutat (5 lyckade i samma steg efter senaste stödet).
  for l in select * from zeus_lardomar where status <> 'foraldrad' loop
    if l.giltig_till < now() or (l.typ = 'problem' and (
         select count(*) from zeus_utfall u join agent_tasks a on a.id = u.task_id
         where u.steg = l.steg and u.utfall = 'lyckad' and u.created_at > l.senaste_stod
           and l.uppgiftsklass = coalesce((select z.uppgiftsklass from zeus_beslutsunderlag z where z.task_id = u.task_id limit 1),
                                          case when a.projekt_id is not null then 'projekt' else 'bygge' end)) >= 5)
       -- 262: en lärdom ur byggförsöken föråldras när 5 försök av samma uppgiftstyp har godkänts efter senaste stödet.
       or (l.typ = 'problem' and l.steg like 'bygge:%' and (
         select count(*) from zeus_forsok f
          where f.resultat = 'godkand' and f.roll = 'bygg' and not f.testfall and f.uppgiftstyp = substr(l.steg, 7)
            and f.skapad_at > l.senaste_stod
            and l.uppgiftsklass = case when f.project_id is not null then 'projekt' else 'bygge' end) >= 5) then
      update zeus_lardomar set status = 'foraldrad', uppdaterad_at = now() where id = l.id;
      v_foraldrade := v_foraldrade + 1;
    end if;
  end loop;

  -- 4. Förslag ur verifierade problem, deduplicerade, högst 5 nya per dygn.
  select count(*) into v_idag from zeus_forbattringsforslag where created_at > now() - interval '1 day';
  for l in select * from zeus_lardomar
           where typ = 'problem' and status = 'verifierad' and not zeus_larande_sparrkategori(kategori)
             and not exists (select 1 from zeus_forbattringsforslag f where f.lardom_id = zeus_lardomar.id)
           order by rotuppdrag desc, senaste_stod desc loop
    exit when v_idag + v_nya_forslag >= v_tak;
    insert into zeus_forbattringsforslag (signatur, lardom_id, typ, hypotes, forslag, test, kraver_agare, baslinje)
    values (md5('forslag|' || l.signatur), l.id, zeus_larande_forslagstyp(l.kategori),
            'Felet ' || coalesce(l.kategori, '?') || ' i steget ' || l.steg || ' minskar om: ' || l.atgard,
            l.atgard,
            'Jämför andelen ' || coalesce(l.kategori, '?') || ' i steget ' || l.steg || ' för ' || l.uppgiftsklass
              || '-uppdrag 30 dagar före och efter införandet; inga hårda krav får försämras.',
            true,
            jsonb_build_object('rotuppdrag_med_felet', l.rotuppdrag, 'period_dagar', 30, 'matt_at', now()))
    on conflict (signatur) do nothing
    returning id into v_id;
    if v_id is not null then v_nya_forslag := v_nya_forslag + 1; end if;
  end loop;

  perform set_config('zeus.larande_fn', '', true);
  return jsonb_build_object('lardomar_uppdaterade', v_nya_lardomar, 'foraldrade', v_foraldrade, 'nya_forslag', v_nya_forslag);
end $$;

-- 105:s zeus_insikter, kopierad i sin helhet (ingen senare migration har definierat om den); ändringarna (262) gäller
-- lärdomarna ur byggförsöken (steget bygge:<uppgiftstyp>): deras belägg anges som zeus_forsok, och efter ett infört
-- förslag räknas misslyckade byggförsök med samma signatur i zeus_forsok. Äldre lärdomar visas och mäts som förut.
create or replace function zeus_insikter(p_dagar int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_dagar int := greatest(1, least(coalesce(p_dagar, 30), 365));
  v_fran timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_dagar, 30), 365)));
  st jsonb;
  poster jsonb := '[]';
  r record;
  osak text;
begin
  if not public.is_admin() and zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara ägaren och exekveraren läser insikterna';
  end if;
  st := zeus_larande_statistik(v_dagar);
  osak := coalesce(st ->> 'osakerhet', 'minst 10 avslutade rotuppdrag; andelar har ändå slumpvariation');

  poster := poster || jsonb_build_object('typ', 'fakta', 'omrade', 'fungerar', 'rubrik', 'Verifierade leveranser och första försök',
    'varde', jsonb_build_object('leverans_andel', st -> 'leverans_andel', 'forstaforsok_andel', st -> 'forstaforsok_andel',
                                'rattningsrundor_snitt', st -> 'rattningsrundor_snitt', 'kostnad_per_levererad_sek', st -> 'kostnad_per_levererad_sek'),
    'kalla', jsonb_build_object('tabell', 'zeus_utfall', 'fran', v_fran, 'till', now()),
    'urval', coalesce((st ->> 'avslutade')::int, 0), 'osakerhet', osak);

  -- Kostnad utan nytta: rotuppdrag som avslutats utan verifierad leverans.
  select count(*) as n, coalesce(sum(l.kostnad_sek), 0) as sek, (array_agg(distinct u.rot_task_id))[1:20] as ids into r
  from zeus_utfall u join zeus_vaxel_log l on l.task_id = u.task_id and l.status = 'klar'
  where u.created_at >= v_fran and u.steg = 'uppdrag' and u.utfall = 'misslyckad'
    and not exists (select 1 from zeus_utfall v where v.rot_task_id = u.rot_task_id and v.utfall = 'lyckad' and v.steg in ('leverans', 'efterkontroll'));
  poster := poster || jsonb_build_object('typ', 'fakta', 'omrade', 'kostar_utan_nytta', 'rubrik', 'Modellkostnad för uppdrag utan verifierad leverans',
    'varde', jsonb_build_object('sek', round(r.sek, 2), 'anrop', r.n),
    'kalla', jsonb_build_object('tabell', 'zeus_vaxel_log', 'ids', to_jsonb(coalesce(r.ids, '{}')), 'fran', v_fran, 'till', now()),
    'urval', r.n, 'osakerhet', 'kostnaden är verklig; att den saknade nytta är en bedömning per uppdrag');

  for r in select kategori, count(*) as n, count(distinct rot_task_id) as uppdrag, (array_agg(rot_task_id))[1:10] as ids
           from zeus_utfall where created_at >= v_fran and utfall = 'blockerad' group by 1 order by 2 desc limit 5 loop
    poster := poster || jsonb_build_object('typ', 'fakta', 'omrade', 'blockerare', 'rubrik', 'Blockerat av ' || r.kategori,
      'varde', jsonb_build_object('kategori', r.kategori, 'antal', r.n, 'uppdrag', r.uppdrag),
      'kalla', jsonb_build_object('tabell', 'zeus_utfall', 'ids', to_jsonb(r.ids), 'fran', v_fran, 'till', now()),
      'urval', r.n, 'osakerhet', 'en spärr är avsiktlig; den räknas inte som ett fel att lära sig runt');
  end loop;

  for r in select x from jsonb_array_elements(zeus_modell_jamforelse(null, v_dagar)) x limit 10 loop
    poster := poster || jsonb_build_object('typ', 'korrelation', 'omrade', 'modellval',
      'rubrik', (r.x ->> 'modell') || ' för ' || (r.x ->> 'uppgiftsklass') || ' (svårighet ' || (r.x ->> 'svarighet') || ')',
      'varde', r.x, 'kalla', jsonb_build_object('tabell', 'zeus_vaxel_log', 'fran', v_fran, 'till', now()),
      'urval', (r.x ->> 'observationer')::int,
      'osakerhet', left(concat_ws('; ', 'Wilson ' || coalesce(r.x ->> 'wilson_nedre', '?') || '–' || coalesce(r.x ->> 'wilson_ovre', '?'),
                                  nullif(r.x ->> 'varning', ''), 'uppgiftsmix och urval kan förklara skillnader'), 300));
  end loop;

  for r in select * from zeus_lardomar where status in ('verifierad', 'hypotes') order by status desc, senaste_stod desc limit 10 loop
    poster := poster || jsonb_build_object('typ', case when r.status = 'verifierad' then 'korrelation' else 'hypotes' end,
      'omrade', 'lardom', 'rubrik', left(r.sammanhang, 200),
      'varde', jsonb_build_object('id', r.id, 'typ', r.typ, 'atgard', r.atgard, 'status', r.status, 'rotuppdrag', r.rotuppdrag),
      -- 262: en lärdom ur byggförsöken (steget bygge:<uppgiftstyp>, som zeus_utfall aldrig har) har id:n i zeus_forsok.
      'kalla', jsonb_build_object('tabell', case when r.steg like 'bygge:%' then 'zeus_forsok' else 'zeus_utfall' end,
                                  'ids', to_jsonb(r.belagg[1:20]), 'fran', null, 'till', r.senaste_stod),
      'urval', r.rotuppdrag, 'osakerhet', 'återkommande mönster; orsaken är inte bevisad');
  end loop;

  for r in select * from zeus_forbattringsforslag where status in ('foreslagen', 'testas', 'granskad') order by created_at desc limit 5 loop
    poster := poster || jsonb_build_object('typ', 'hypotes', 'omrade', 'nasta_atgard', 'rubrik', left(r.forslag, 200),
      'varde', jsonb_build_object('id', r.id, 'typ', r.typ, 'status', r.status, 'test', r.test, 'kraver_agare', r.kraver_agare),
      'kalla', jsonb_build_object('tabell', 'zeus_lardomar', 'ids', jsonb_build_array(r.lardom_id), 'fran', null, 'till', null),
      'urval', coalesce((r.baslinje ->> 'rotuppdrag_med_felet')::int, 0), 'osakerhet', 'oprövat förslag; effekten mäts först efter test och införande');
  end loop;

  for r in select f.*, l.kategori, l.steg, l.uppgiftsklass as l_klass from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id
           where f.status in ('infort', 'eftermatt') order by f.uppdaterad_at desc limit 5 loop
    poster := poster || jsonb_build_object('typ', 'korrelation', 'omrade', 'effekt', 'rubrik', 'Efter införandet: ' || left(r.forslag, 160),
      'varde', jsonb_build_object('id', r.id, 'fore', r.baslinje,
        'efter', jsonb_build_object('fel', case when r.steg like 'bygge:%'
          -- 262: en lärdom ur byggförsöken eftermäts mot zeus_forsok med samma signatur som gav lärdomen (uppgiftstyp,
          -- felsignatur och klass) och samma urval som zeus_larande_sammanstall (byggarens försök, inte provfall).
          then (select count(*) from zeus_forsok fo
                 where fo.resultat in ('fel', 'underkand') and fo.roll = 'bygg' and not fo.testfall
                   and fo.uppgiftstyp = substr(r.steg, 7) and fo.felsignatur = r.kategori
                   and r.l_klass = case when fo.project_id is not null then 'projekt' else 'bygge' end
                   and zeus_larande_forsok_raknas(fo.felsignatur, to_jsonb(fo) ->> 'systemfel')
                   and fo.skapad_at > r.uppdaterad_at)
          else (select count(*) from zeus_utfall u where u.kategori = r.kategori and u.steg = r.steg
                                             and u.utfall = 'misslyckad' and u.created_at > r.uppdaterad_at) end)),
      'kalla', jsonb_build_object('tabell', case when r.steg like 'bygge:%' then 'zeus_forsok' else 'zeus_utfall' end, -- 262
                                  'fran', r.uppdaterad_at, 'till', now()),
      'urval', 0, 'osakerhet', 'före/efter-jämförelse utan kontrollgrupp; annat kan ha ändrats samtidigt');
  end loop;

  return jsonb_build_object('version', 1,
    'period', jsonb_build_object('fran', v_fran, 'till', now(), 'dagar', v_dagar),
    'urval', jsonb_build_object('rotuppdrag', coalesce((st ->> 'rotuppdrag')::int, 0), 'observationer', coalesce((st ->> 'observationer')::int, 0)),
    'poster', (select coalesce(jsonb_agg(x), '[]') from (select x from jsonb_array_elements(poster) x limit 50) s));
end $$;

revoke execute on function zeus_insikter(int) from public, anon;
grant execute on function zeus_insikter(int) to authenticated, service_role;

-- ================================================================ 4. beteendevakten

-- Varje körning av varje kontroll: ok eller fel, bevisen och ärendet. Bara vaktens funktioner skriver (ingen roll har
-- skrivrätt); ägaren läser.
create table if not exists zeus_beteendevakt_logg (
  id bigint generated always as identity primary key,
  kontroll text not null check (kontroll ~ '^[a-z_]{3,40}$'),
  status text not null check (status in ('ok', 'fel')),
  bevis jsonb not null default '{}'::jsonb check (jsonb_typeof(bevis) = 'object'),
  arende_id uuid references zeus_arende(id) on delete set null,
  kord_at timestamptz not null default now()
);
create index if not exists zeus_beteendevakt_logg_senast on zeus_beteendevakt_logg (kontroll, kord_at desc, id desc);
alter table zeus_beteendevakt_logg enable row level security;
drop policy if exists zeus_beteendevakt_logg_agaren_laser on zeus_beteendevakt_logg;
create policy zeus_beteendevakt_logg_agaren_laser on zeus_beteendevakt_logg for select to authenticated using (public.is_admin());
revoke all on zeus_beteendevakt_logg from public, anon, authenticated, service_role;
grant select on zeus_beteendevakt_logg to authenticated;

-- Kontrollerna, i den ordning vakten kör dem. Varje namn k har funktionen zeus_beteende_<k>(omfång, tid).
create or replace function zeus_beteende_kontroller()
returns text[] language sql immutable set search_path = public as $$
  select array['leverans', 'ci_samma', 'arende_utan_forsok', 'teknisk_fraga', 'reservation', 'cron_utan_resultat', 'fas_fast']
$$;
revoke all on function zeus_beteende_kontroller() from public, anon, authenticated, service_role;

-- En gräns ur inställningarna (heltal), med standardvärdet om den saknas.
create or replace function zeus_beteende_tal(p_nyckel text, p_standard int)
returns int language sql stable security definer set search_path = public as $$
  select coalesce(nullif(zeus_installning(p_nyckel) #>> '{}', '')::int, p_standard)
$$;
revoke all on function zeus_beteende_tal(text, int) from public, anon, authenticated, service_role;

-- 253 kom i drift 2026-11-07 kl. 07:32 svensk tid (zeus-drift-godkand run 42347422400). Frågor före den räknas inte.
create or replace function zeus_beteende_253_fran()
returns timestamptz language sql immutable set search_path = public as $$
  select timestamptz '2026-11-07 06:32:00+00'
$$;
revoke all on function zeus_beteende_253_fran() from public, anon, authenticated, service_role;

-- Ett pg_cron-jobbs lyckade körningar i [p_fran, p_till]. Utan pg_cron (lokal CI) tomt. Självtestet ger körningarna
-- med den transaktionslokala flaggan zeus.beteende_prov_cron ({"jobb": ["tid", ...]}), som rullas tillbaka med provet.
create or replace function zeus_beteende_cron_tider(p_jobb text, p_fran timestamptz, p_till timestamptz)
returns timestamptz[] language plpgsql stable security definer set search_path = public as $$
declare
  v_prov text := coalesce(current_setting('zeus.beteende_prov_cron', true), '');
  v timestamptz[];
begin
  if v_prov <> '' then
    return coalesce((select array_agg(x::timestamptz order by x::timestamptz)
                       from jsonb_array_elements_text(v_prov::jsonb -> p_jobb) x
                      where x::timestamptz between p_fran and p_till), '{}'::timestamptz[]);
  end if;
  if to_regclass('cron.job_run_details') is null or to_regclass('cron.job') is null then
    return '{}'::timestamptz[];
  end if;
  execute $q$
    select coalesce(array_agg(r.start_time order by r.start_time), '{}'::timestamptz[])
      from cron.job_run_details r join cron.job j on j.jobid = r.jobid
     where j.jobname = $1 and r.status = 'succeeded' and r.start_time between $2 and $3 $q$
  into v using p_jobb, p_fran, p_till;
  return v;
end $$;
revoke all on function zeus_beteende_cron_tider(text, timestamptz, timestamptz) from public, anon, authenticated, service_role;

-- Varje kontroll tar ett omfång (projekt, eller uppdrag för växelns reservationer; null = hela systemet) och en
-- tidpunkt (now() i drift; självtestet prövar med egna projekt och en senare tid). Svaret: ok, rubrik, beskrivning,
-- nästa åtgärd och bevis.

-- Ingen godkänd order på beteende.leverans_timmar medan minst beteende.leverans_min_fel byggförsök misslyckas.
create or replace function zeus_beteende_leverans(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  h int := greatest(zeus_beteende_tal('beteende.leverans_timmar', 24), 1);
  v_min int := greatest(zeus_beteende_tal('beteende.leverans_min_fel', 3), 1);
  v_fran timestamptz := p_nu - make_interval(hours => greatest(zeus_beteende_tal('beteende.leverans_timmar', 24), 1));
  v_godkanda int;
  v_fel int;
  v_ordrar int;
begin
  select count(*) into v_godkanda from zeus_byggorder o
   where o.status = 'godkand' and o.uppdaterad_at > v_fran and o.uppdaterad_at <= p_nu
     and (p_omfang is null or o.project_id = any (p_omfang));
  select count(*), count(distinct coalesce(f.order_id::text, f.task_id::text, f.id::text)) into v_fel, v_ordrar
    from zeus_forsok f
   where f.resultat in ('fel', 'underkand') and f.roll = 'bygg' and not f.testfall
     and f.skapad_at > v_fran and f.skapad_at <= p_nu
     and (p_omfang is null or f.project_id = any (p_omfang));
  return jsonb_build_object(
    'ok', not (v_godkanda = 0 and v_fel >= v_min),
    'rubrik', 'Ingen godkänd leverans på ' || h || ' timmar medan byggförsök misslyckas',
    'beskrivning', v_fel || ' misslyckade byggförsök i ' || v_ordrar || ' ordrar och ingen godkänd order de senaste ' || h
                   || ' timmarna (zeus_forsok, zeus_byggorder).',
    'nasta_atgard', 'Utred varför inget levereras: vilka fel som upprepas, om kedjan eller mallen är orsaken, och rätta den.',
    'bevis', jsonb_build_object('timmar', h, 'godkanda_ordrar', v_godkanda, 'misslyckade_forsok', v_fel,
                                'ordrar_med_fel', v_ordrar, 'grans', v_min));
end $$;
revoke all on function zeus_beteende_leverans(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- Samma röda CI-jobb i minst beteende.ci_ordrar ordrar inom beteende.ci_timmar. Raderna är molnets "CI är röd: jobb:
-- utfall; ..." (cloud/projektpr.py) i försöket eller ordern. Miljöjobben (249) och rader som inte avgör räknas inte.
create or replace function zeus_beteende_ci_samma(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  h int := greatest(zeus_beteende_tal('beteende.ci_timmar', 24), 1);
  v_min int := greatest(zeus_beteende_tal('beteende.ci_ordrar', 3), 2);
  v_fran timestamptz := p_nu - make_interval(hours => greatest(zeus_beteende_tal('beteende.ci_timmar', 24), 1));
  v_jobb jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('jobb', g.jobb, 'ordrar', g.n, 'projekt', g.projekt, 'exempel', to_jsonb(g.ex))
                            order by g.n desc, g.jobb), '[]'::jsonb)
    into v_jobb
    from (select r.jobb, count(distinct r.rot) as n, count(distinct r.project_id) as projekt,
                 (array_agg(distinct r.rot))[1:5] as ex
            from (select substring(x.rad from '^(.+): [a-z_]+$') as jobb, x.rot, x.project_id
                    from (select coalesce(f.order_id::text, f.task_id::text, f.id::text) as rot, f.project_id,
                                 regexp_split_to_table(substring(f.sammanfattning from 'CI är röd: (.*)$'), '; ') as rad
                            from zeus_forsok f
                           where f.sammanfattning like '%CI är röd: %' and f.skapad_at > v_fran and f.skapad_at <= p_nu
                             and (p_omfang is null or f.project_id = any (p_omfang))
                          union
                          select o.id::text, o.project_id,
                                 regexp_split_to_table(substring(o.utfall from 'CI är röd: (.*)$'), '; ')
                            from zeus_byggorder o
                           where o.utfall like '%CI är röd: %' and o.uppdaterad_at > v_fran and o.uppdaterad_at <= p_nu
                             and (p_omfang is null or o.project_id = any (p_omfang))) x
                   where x.rad ~ '^.+: [a-z_]+$' and x.rad !~ ': (success|neutral|skipped)$'
                     and x.rad !~ '\([^()]*avgör inte\): [a-z_]*$') r
           where r.jobb <> all (zeus_ci_miljojobb())
           group by r.jobb
          having count(distinct r.rot) >= v_min) g;
  return jsonb_build_object(
    'ok', jsonb_array_length(v_jobb) = 0,
    'rubrik', 'Samma röda CI-jobb i flera ordrar',
    'beskrivning', 'Samma CI-jobb är rött i minst ' || v_min || ' ordrar de senaste ' || h
                   || ' timmarna: felet sitter troligen i kedjan eller mallen, inte hos byggarna.',
    'nasta_atgard', 'Utred jobbet i kedjan och mallen (261: systematiskt CI-fel) och rätta det, i stället för att rätta ordrarna en i taget.',
    'bevis', jsonb_build_object('timmar', h, 'grans', v_min, 'jobb', v_jobb));
end $$;
revoke all on function zeus_beteende_ci_samma(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- Ett öppet ärende (arbete eller incident, inte vaktens egna) äldre än beteende.arende_timmar utan ett enda försök.
create or replace function zeus_beteende_arende_utan_forsok(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  h int := greatest(zeus_beteende_tal('beteende.arende_timmar', 24), 1);
  v_antal int;
  v_lista jsonb;
begin
  select count(*) into v_antal from zeus_arende a
   where a.status = 'oppen' and a.forsok = 0 and a.klass in ('arbete', 'incident') and a.kalla <> 'beteendevakt'
     and a.skapad_at < p_nu - make_interval(hours => h)
     and (p_omfang is null or a.project_id = any (p_omfang));
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'kalla', x.kalla, 'klass', x.klass, 'rubrik', x.rubrik,
                                               'skapad_at', x.skapad_at) order by x.skapad_at), '[]'::jsonb)
    into v_lista
    from (select a.* from zeus_arende a
           where a.status = 'oppen' and a.forsok = 0 and a.klass in ('arbete', 'incident') and a.kalla <> 'beteendevakt'
             and a.skapad_at < p_nu - make_interval(hours => h)
             and (p_omfang is null or a.project_id = any (p_omfang))
           order by a.skapad_at limit 20) x;
  return jsonb_build_object(
    'ok', v_antal = 0,
    'rubrik', 'Öppna ärenden utan försök',
    'beskrivning', v_antal || ' öppna ärenden är äldre än ' || h || ' timmar och har inget försök (zeus_arende).',
    'nasta_atgard', 'Utred varför utredningen inte tar ärendena (261) och ta dem, äldst först.',
    'bevis', jsonb_build_object('timmar', h, 'antal', v_antal, 'arenden', v_lista));
end $$;
revoke all on function zeus_beteende_arende_utan_forsok(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- En väntande fråga i beslutskön efter 253 som är teknisk: beslutsklassen teknisk, eller en klass som 253:s regler ger
-- teknisk i dag. Tekniska frågor ska bli ärenden (AUTONOMI.md, Beslutskön).
create or replace function zeus_beteende_teknisk_fraga(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_antal int;
  v_lista jsonb;
begin
  select count(*),
         coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'fragat_av', a.fragat_av, 'typ', a.typ, 'rubrik', a.rubrik,
                                               'beslutsklass', a.beslutsklass, 'skapad_at', a.skapad_at)
                            order by a.skapad_at) filter (where a.rn <= 20), '[]'::jsonb)
    into v_antal, v_lista
    from (select b.*, row_number() over (order by b.skapad_at) as rn
            from zeus_agarbeslut b
           where b.status = 'vantar' and b.skapad_at > zeus_beteende_253_fran() and b.skapad_at <= p_nu
             and (p_omfang is null or b.project_id = any (p_omfang))
             and (b.beslutsklass = 'teknisk' or zeus_beslut_klass(b.typ, b.fragat_av, to_jsonb(b)) ->> 'klass' = 'teknisk')) a;
  return jsonb_build_object(
    'ok', v_antal = 0,
    'rubrik', 'Tekniska frågor i beslutskön',
    'beskrivning', v_antal || ' väntande frågor efter 253 är tekniska (zeus_agarbeslut). De ska vara ärenden, inte frågor till ägaren.',
    'nasta_atgard', 'Ta reda på vilken producent som lägger frågan förbi routningen (253) och rätta den; frågan stängs med "Zeus beslutade".',
    'bevis', jsonb_build_object('fran', zeus_beteende_253_fran(), 'antal', v_antal, 'fragor', v_lista));
end $$;
revoke all on function zeus_beteende_teknisk_fraga(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- En reservation i växeln (status reserverad) äldre än beteende.reservation_min: anropet avräknades aldrig.
-- Omfånget är uppdrag eller projekt (uppdragets projekt).
create or replace function zeus_beteende_reservation(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  m int := greatest(zeus_beteende_tal('beteende.reservation_min', 30), 1);
  v_antal int;
  v_sek numeric;
  v_ids jsonb;
begin
  select count(*), coalesce(sum(l.kostnad_sek), 0),
         coalesce(to_jsonb((array_agg(l.id order by l.created_at))[1:20]), '[]'::jsonb)
    into v_antal, v_sek, v_ids
    from zeus_vaxel_log l
   where l.status = 'reserverad' and l.created_at < p_nu - make_interval(mins => m)
     and (p_omfang is null or l.task_id = any (p_omfang)
          or exists (select 1 from agent_tasks t where t.id = l.task_id and t.projekt_id = any (p_omfang)));
  return jsonb_build_object(
    'ok', v_antal = 0,
    'rubrik', 'Reservationer i växeln som aldrig avräknades',
    'beskrivning', v_antal || ' reservationer (' || round(v_sek, 2) || ' kr) är äldre än ' || m
                   || ' minuter och står kvar som reserverad (zeus_vaxel_log). De räknas mot totaltaket.',
    'nasta_atgard', 'Utred vilken väg som lämnar reservationen kvar (avbrott, tidsgräns, fel i avräkningen) och avräkna eller släpp den.',
    'bevis', jsonb_build_object('minuter', m, 'antal', v_antal, 'kronor', round(v_sek, 2), 'ids', v_ids));
end $$;
revoke all on function zeus_beteende_reservation(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- Ett schemalagt jobb som körs men inte ger något, under beteende.cron_dagar:
--   zeus-larande        har körts efter att en felsignatur i byggförsöken nått larande.forsok_min, men lärdomen saknas;
--   zeus-fasgrind-svep  har körts två gånger medan ett projekt hade grön grind (sedan före förra körningen), utan
--                       fassteg eller fråga (samma urval som zeus_fasgrind_svep och samma undantag som zeus_steg_auto:
--                       ångrat steg, nej de senaste sju dagarna, paus och Zeus egen cell).
create or replace function zeus_beteende_cron_utan_resultat(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  d int := greatest(zeus_beteende_tal('beteende.cron_dagar', 3), 1);
  v_min int := greatest(zeus_beteende_tal('larande.forsok_min', 3), 2);
  v_fran timestamptz := p_nu - make_interval(days => greatest(zeus_beteende_tal('beteende.cron_dagar', 3), 1));
  v_lar timestamptz[];
  v_fas timestamptz[];
  v_lar_senast timestamptz;
  v_fas_senast timestamptz;
  v_fas_forra timestamptz;
  v_lar_saknas jsonb := '[]'::jsonb;
  v_fas_saknas jsonb := '[]'::jsonb;
begin
  v_lar := zeus_beteende_cron_tider('zeus-larande', v_fran, p_nu);
  v_fas := zeus_beteende_cron_tider('zeus-fasgrind-svep', v_fran, p_nu);
  v_lar_senast := (select max(x) from unnest(v_lar) x);
  v_fas_senast := (select max(x) from unnest(v_fas) x);
  v_fas_forra := (select max(x) from unnest(v_fas) x where x < v_fas_senast);
  if v_lar_senast is not null then
    select coalesce(jsonb_agg(jsonb_build_object('klass', g.klass, 'uppgiftstyp', g.uppgiftstyp,
                                                 'felsignatur', g.felsignatur, 'forsok', g.antal)
                              order by g.antal desc), '[]'::jsonb)
      into v_lar_saknas
      from (select x.klass, x.uppgiftstyp, x.felsignatur, count(*) as antal
              from (select f.uppgiftstyp, f.felsignatur,
                           case when f.project_id is not null then 'projekt' else 'bygge' end as klass
                      from zeus_forsok f
                     where f.resultat in ('fel', 'underkand') and f.roll = 'bygg' and not f.testfall
                       and f.skapad_at > v_lar_senast - interval '30 days' and f.skapad_at < v_lar_senast
                       and (p_omfang is null or f.project_id = any (p_omfang))
                       and zeus_larande_forsok_raknas(f.felsignatur, to_jsonb(f) ->> 'systemfel')) x
             group by x.klass, x.uppgiftstyp, x.felsignatur
            having count(*) >= v_min) g
     where not exists (select 1 from zeus_lardomar l
                        where l.signatur = zeus_larande_forsok_signatur(g.klass, g.uppgiftstyp, g.felsignatur));
  end if;
  if v_fas_forra is not null then
    select coalesce(jsonb_agg(jsonb_build_object('project_id', s.project_id, 'projekt', s.projekt, 'fas', s.fas,
                                                 'nasta_fas', s.nasta_fas) order by s.projekt), '[]'::jsonb)
      into v_fas_saknas
      from zeus_cell_styrning s join board_projects bp on bp.id = s.project_id
     where s.grind_gron and s.status = 'aktiv' and s.steg is not null and s.steg < 5
       and coalesce(s.begaran_status, '') not in ('vantar', 'ja')
       and not zeus_ar_egen_cell(s.project_id) and not zeus_projekt_pausar(s.project_id)
       and (p_omfang is null or s.project_id = any (p_omfang))
       and greatest(coalesce((select max(l.created_at) from board_phase_log l where l.project_id = s.project_id), bp.created_at),
                    bp.phase_since) < v_fas_forra
       and coalesce((select max(greatest(b.created_at, coalesce(b.beslutad_at, b.created_at), coalesce(b.klar_at, b.created_at)))
                       from zeus_byggplaner b where b.project_id = s.project_id), bp.created_at) < v_fas_forra
       and coalesce((select max(m.skapad_at) from zeus_milstolpar m where m.project_id = s.project_id), bp.created_at) < v_fas_forra
       and not exists (select 1 from zeus_sjalvandring x where x.vad = 'fas' and x.project_id = s.project_id
                         and x.till = s.nasta_fas and x.angrad_at is not null)
       and not exists (select 1 from zeus_steg_begaran sb join zeus_agarbeslut a on a.id = sb.agarbeslut_id
                        where sb.project_id = s.project_id and sb.till_steg = s.steg + 1
                          and a.status in ('nej', 'misslyckad', 'inaktuell')
                          and coalesce(a.verkstalld_at, a.besvarad_at, a.skapad_at) > p_nu - interval '7 days');
  end if;
  return jsonb_build_object(
    'ok', jsonb_array_length(v_lar_saknas) = 0 and jsonb_array_length(v_fas_saknas) = 0,
    'rubrik', 'Schemalagda jobb som körs men inte ger något',
    'beskrivning', 'zeus-larande saknar ' || jsonb_array_length(v_lar_saknas) || ' lärdomar och zeus-fasgrind-svep har '
                   || jsonb_array_length(v_fas_saknas) || ' projekt med grön grind utan steg, de senaste ' || d || ' dagarna.',
    'nasta_atgard', 'Utred varför jobbet inte ger det underlaget kräver (filter, villkor eller fel i loggen) och rätta det.',
    'bevis', jsonb_build_object(
      'dagar', d,
      'larande', jsonb_build_object('korningar', coalesce(cardinality(v_lar), 0), 'senast', v_lar_senast,
                                    'saknade_lardomar', v_lar_saknas),
      'fasgrind', jsonb_build_object('korningar', coalesce(cardinality(v_fas), 0), 'senast', v_fas_senast,
                                     'grona_utan_steg', v_fas_saknas)));
end $$;
revoke all on function zeus_beteende_cron_utan_resultat(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- Ett aktivt projekt i Idé eller Validering (de steg Zeus höjer själv) utan fasbyte på beteende.fas_dagar dagar fast
-- minst en plan har godkänts efter det senaste fasbytet.
create or replace function zeus_beteende_fas_fast(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  d int := greatest(zeus_beteende_tal('beteende.fas_dagar', 7), 1);
  v_lista jsonb;
begin
  select coalesce(jsonb_agg(jsonb_build_object('project_id', x.id, 'projekt', x.name, 'fas', x.phase, 'sedan', x.sedan,
                                               'planer', x.planer) order by x.sedan), '[]'::jsonb)
    into v_lista
    from (select bp.id, bp.name, bp.phase, s.sedan,
                 (select count(*) from zeus_byggplaner b
                   where b.project_id = bp.id and b.status in ('godkand', 'klar', 'ersatt')
                     and b.beslutad_at > s.sedan and b.beslutad_at <= p_nu) as planer
            from board_projects bp
            cross join lateral (select greatest(coalesce((select max(l.created_at) from board_phase_log l where l.project_id = bp.id),
                                                         bp.created_at), bp.phase_since) as sedan) s
           where bp.status = 'aktiv' and zeus_fas_steg(bp.phase) is not null
             and zeus_fas_steg(bp.phase) < zeus_steg_auto_max()
             and not zeus_ar_egen_cell(bp.id) and not zeus_projekt_pausar(bp.id)
             and (p_omfang is null or bp.id = any (p_omfang))
             and s.sedan < p_nu - make_interval(days => d)) x
   where x.planer > 0;
  return jsonb_build_object(
    'ok', jsonb_array_length(v_lista) = 0,
    'rubrik', 'Fasen står still fast planer godkänns',
    'beskrivning', jsonb_array_length(v_lista) || ' projekt har stått i samma fas (Idé eller Validering) i mer än ' || d
                   || ' dagar medan planer har godkänts (board_phase_log, zeus_byggplaner).',
    'nasta_atgard', 'Pröva fasgrinden för projekten (zeus_fasgrind_status): vilket krav är rött och varför uppfylls det inte.',
    'bevis', jsonb_build_object('dagar', d, 'projekt', v_lista));
end $$;
revoke all on function zeus_beteende_fas_fast(uuid[], timestamptz) from public, anon, authenticated, service_role;

-- Vakten: kör varje kontroll. En kontroll som faller öppnar eller uppdaterar ett ärende (incident, källa beteendevakt,
-- signatur beteende:<kontroll>); ett öppet ärende utan försök stängs när kontrollen är grön igen. Ett fel i en kontroll
-- stoppar inte de andra och blir själv fel med orsaken som bevis. Inga frågor till ägaren. Bara Zeus (pg_cron eller
-- service_role). Omfånget och tiden används av självtestet; i drift körs hela systemet nu.
create or replace function zeus_beteendevakt_kor(p_omfang uuid[] default null, p_nu timestamptz default now())
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k text;
  r jsonb;
  v_ok boolean;
  v_arende uuid;
  a record;
  ut jsonb := '{}'::jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Zeus kör beteendevakten';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return jsonb_build_object('nodstopp', true);
  end if;
  foreach k in array zeus_beteende_kontroller() loop
    v_arende := null;
    begin
      execute format('select zeus_beteende_%s($1, $2)', k) into r using p_omfang, p_nu;
    exception when others then
      r := jsonb_build_object('ok', false, 'rubrik', 'Kontrollen ' || k || ' kunde inte köras',
                              'bevis', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
    v_ok := coalesce((r ->> 'ok')::boolean, false);
    if not v_ok then
      begin
        v_arende := zeus_arende_oppna(jsonb_build_object(
          'klass', 'incident', 'kalla', 'beteendevakt', 'signatur', 'beteende:' || k,
          'rubrik', left('Beteendevakten: ' || coalesce(r ->> 'rubrik', k), 200),
          'beskrivning', left(coalesce(r ->> 'beskrivning', k) || chr(10) || 'Bevis: ' || coalesce((r -> 'bevis')::text, '{}'), 4000),
          'nasta_atgard', coalesce(r ->> 'nasta_atgard', 'Utred varför regeln inte verkar i praktiken och rätta orsaken.'),
          'underlag', jsonb_build_object('kontroll', k, 'bevis', coalesce(r -> 'bevis', '{}'::jsonb), 'vakt', 262)));
      exception when others then
        insert into agent_events (event_type, data)
        values ('beteendevakt_fel', jsonb_build_object('kontroll', k, 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
      end;
    else
      for a in select x.id from zeus_arende x
                where x.kalla = 'beteendevakt' and x.signatur = 'beteende:' || k and x.status = 'oppen' and x.forsok = 0 loop
        perform zeus_arende_uppdatera(a.id, 'lost', 'Beteendevakten (262): kontrollen är grön igen.');
      end loop;
    end if;
    insert into zeus_beteendevakt_logg (kontroll, status, bevis, arende_id, kord_at)
    values (k, case when v_ok then 'ok' else 'fel' end,
            case when jsonb_typeof(r -> 'bevis') = 'object' then r -> 'bevis' else '{}'::jsonb end, v_arende, p_nu);
    ut := ut || jsonb_build_object(k, case when v_ok then 'ok' else 'fel' end);
  end loop;
  return ut;
end $$;
revoke all on function zeus_beteendevakt_kor(uuid[], timestamptz) from public, anon, authenticated;
grant execute on function zeus_beteendevakt_kor(uuid[], timestamptz) to service_role;

-- Senaste läget per kontroll, för Kommandobryggan (bara ägaren läser; security_invoker och RLS).
create or replace view zeus_beteendevakt with (security_invoker = true) as
select distinct on (l.kontroll) l.kontroll, l.status, l.bevis, l.arende_id, l.kord_at,
       (select max(x.kord_at) from zeus_beteendevakt_logg x where x.kontroll = l.kontroll and x.status = 'fel') as senast_fel_at
  from zeus_beteendevakt_logg l
 order by l.kontroll, l.kord_at desc, l.id desc;
revoke all on zeus_beteendevakt from public, anon, authenticated, service_role;
grant select on zeus_beteendevakt to authenticated;

-- Varje timme, från det befintliga jobbet zeus-fasgrind-svep (230, minut 41): fasgrinden som förut och sedan vakten,
-- som då ser timmens fassteg (en grind som blev grön av 262 räknas inte som ett fel innan fasgrinden har prövat den).
-- Vakten fångar sina egna fel per kontroll.
do $$
begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-fasgrind-svep', '41 * * * *',
      $c$select set_config('request.jwt.claims', '', false); select zeus_fasgrind_svep(); select zeus_beteendevakt_kor()$c$);
  end if;
end $$;

-- 230:s självtest, kopierat i sin helhet ur 252 (den senaste definitionen); ändringen (262) är att kontrollen av
-- Lansering gäller steget till Lansering: projektet med den klara planen höjs nu Idé -> Validering av svepet (punkt 2).
CREATE OR REPLACE FUNCTION public.zeus_selftest_nasta_steg_230()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; ide uuid; p uuid; q uuid; plan1 uuid; plan2 uuid; o1 uuid; o2 uuid; t uuid; ini uuid; sj bigint;
  msg text; n int; i int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida från början till slut.', 'klart_nar', jsonb_build_array('sidan svarar'),
                       'sokvagar', jsonb_build_array('src/a.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'),
    jsonb_build_object('nr', 2, 'titel', 'Formulär', 'mal', 'Ett formulär som sparar svaret.', 'klart_nar', jsonb_build_array('formuläret sparar'),
                       'sokvagar', jsonb_build_array('src/b.js'), 'uppskattad_sek', 5, 'klass', 'koda-liten'));
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '1' where nyckel = 'bygge.nasta_plan_min_timmar';
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';  -- 230: hindret kräver den
    update zeus_installningar set varde = '2' where nyckel = 'zeus.stoppvakt_timmar';
    update zeus_installningar set varde = '3' where nyckel = 'bygge.max_parallel_per_project';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';  -- 188
    -- Ett projekt med mandat och en godkänd plan i två delar (som 224:s självtest).
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Nästa steg självtest 230', jsonb_build_object(
      'problem', 'Team planerar nästa steg för sent.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/230')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 230: två delar.');
    plan1 := (r ->> 'plan_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    o1 := ((zeus_byggplan_godkann(plan1, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    if o1 is null then
      raise exception 'provet fick ingen order för del 1';
    end if;
    -- Fixturens historik ligger bakåt i tiden, så att stoppvaktens och planeringens tidsgränser inte slår till av misstag.
    update board_projects set created_at = now() - interval '3 days' where id = p;
    update agent_tasks set created_at = now() - interval '3 days' where projekt_id = p or goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%';

    -- 1. En plan där alla delar blir godkända blir klar, och först då.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 3 where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    -- En godkänd order med ett del_nr som inte finns i planen räknas inte.
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status)
    values (plan1, p, 3, 'Utanför planen', 'En del som inte finns i planen.', array['x'], array['src/c.js'], 1, 'underkand')
    returning id into t;
    update zeus_byggorder set status = 'godkand' where id = t;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select status from zeus_byggplaner where id = plan1) <> 'godkand' then
      msg := 'planen blev ' || (select status from zeus_byggplaner where id = plan1) || ' med en av två delar godkänd';
    end if;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand' where id = t;
    perform set_config('zeus.byggorder_fn', '', true);
    if msg is null then
      o2 := zeus_byggorder_nasta(p);
      if o2 is null then
        select id into o2 from zeus_byggorder where plan_id = plan1 and del_nr = 2;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Formuläret sparar.', kostnad_sek = 4 where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      if o2 is null or (select status from zeus_byggplaner where id = plan1) <> 'klar'
         or (select klar_at from zeus_byggplaner where id = plan1) is null then
        msg := 'planen blev inte klar när båda delarna var godkända: ' || coalesce((select status from zeus_byggplaner where id = plan1), 'saknas');
      elsif zeus_byggplan_gallande(p) is distinct from plan1 then
        msg := 'den klara planen räknas inte som gällande';
      elsif not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'byggplan_klar' and f.uppfylld) then
        msg := 'fasgrindens krav byggplan_klar räknar inte den klara planen';
      elsif (select budget_sek from zeus_cell_ekonomi where niva = 'projekt' and project_id = p) is null then
        msg := 'cellens budget saknas med en klar plan';
      elsif not zeus_projekt_bygg_tillatet(p) then
        msg := 'bygget räknas inte som tillåtet med en klar plan';
      elsif (select count(*) from zeus_roadmap where project_id = p and kalla = 'byggplan') <> 2 then
        msg := 'roadmapen visar inte den klara planens delar';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      select x into r from jsonb_array_elements(zeus_projekt_puls()) x where x ->> 'project_id' = p::text;
      if r ->> 'lage' <> 'klar' or (r ->> 'klara')::int <> 2 then
        msg := 'pulsen visar inte planen som klar: ' || coalesce(r::text, 'saknas');
      end if;
      if msg is null and not exists (select 1 from zeus_projekt_tidslinje(p) z where z.typ = 'planversion'
                                       and z.beslut ->> 'status' = 'klar' and z.beslut ->> 'av' = 'zeus') then
        msg := 'tidslinjen visar inte planversionen som klar';
      end if;
      perform set_config('request.jwt.claims', '', true);
    end if;
    test := '1. en plan blir klar när alla delar är godkända, inte före, och räknas inte som saknad (grind, budget, puls, roadmap, tidslinje)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Backfillen: en godkänd plan vars alla delar redan är godkända blir klar; en ofullständig plan rörs inte.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set status = 'godkand', klar_at = null where id = plan1;
      perform set_config('zeus.byggorder_fn', '', true);
      n := zeus_byggplan_klar_backfill();
      if n < 1 or (select status from zeus_byggplaner where id = plan1) <> 'klar'
         or (select klar_at from zeus_byggplaner where id = plan1) is null then
        msg := 'backfillen gjorde inte planen klar (' || n || ' planer)';
      end if;
      if msg is null then
        -- en ofullständig godkänd plan: del 2 underkänd
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggplaner set status = 'godkand', klar_at = null where id = plan1;
        update zeus_byggorder set status = 'underkand' where id = o2;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_byggplan_klar_backfill();
        if (select status from zeus_byggplaner where id = plan1) <> 'godkand' then
          msg := 'backfillen gjorde en ofullständig plan klar';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '2. backfillen gör godkända planer med alla delar godkända klara och rör inte ofullständiga';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Planeringen väljer projektet med klar plan och lägger exakt ett uppföljande uppdrag; spärren håller.
    msg := null;
    begin
      update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set created_at = now() - interval '2 days', klar_at = now() - interval '2 days' where id = plan1;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_nasta_plan_hinder(p) is not null then
        msg := 'spärren hindrar planeringen: ' || zeus_nasta_plan_hinder(p);
      end if;
      if msg is null then
        for i in 1..20 loop
          exit when zeus_byggplan_planera() is null
                 or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending');
        end loop;
        select count(*), min(id::text)::uuid into n, t from agent_tasks
         where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending';
        if n <> 1 then
          msg := n || ' väntande planeringsuppdrag för projektet efter planeringen';
        elsif (select goal from agent_tasks where id = t) not like '%uppföljande plan%'
           or (select goal from agent_tasks where id = t) not like '%Föregående plan v1%'
           or (select goal from agent_tasks where id = t) not like '%Formuläret sparar.%' then
          msg := 'planeringsmålet säger inte att planen är uppföljande med föregående utfall';
        elsif not exists (select 1 from agent_events where task_id = t and event_type = 'byggplan_planering'
                            and data ->> 'via' = 'planera' and (data ->> 'uppfoljning')::boolean) then
          msg := 'händelsen byggplan_planering saknas eller är inte märkt som uppföljning';
        end if;
      end if;
      if msg is null then
        perform zeus_byggplan_planera();
        perform zeus_stoppvakt();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1 then
          msg := 'ett andra svep lade ett till planeringsuppdrag';
        end if;
      end if;
      -- Uppdraget är klart men gjordes för mindre än ett dygn sedan: inget nytt.
      if msg is null then
        update agent_tasks set status = 'completed', result = 'Inget JSON-block.' where id = t;
        perform zeus_byggplan_planera();
        perform zeus_stoppvakt();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1
           or zeus_nasta_plan_hinder(p) not like '%per projekt och dygn%' then
          msg := 'högst ett planeringsuppdrag per dygn höll inte: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
      end if;
      -- Efter ett dygn, men planen blev klar nyss och ingen ny information: inget nytt. Med ny information: ett nytt.
      if msg is null then
        update agent_tasks set created_at = now() - interval '25 hours' where id = t;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggplaner set klar_at = now() - interval '10 minutes' where id = plan1;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_byggplan_planera();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1
           or zeus_nasta_plan_hinder(p) not like '%ingen ny information%' then
          msg := 'spärren för en nyss klar plan höll inte: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
      end if;
      if msg is null then
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, kommentar, besvarad_at)
        values ('ovrigt', 'Selftest 230 kommentar', 'Ägaren kommenterade projektet.', 'Ja.', 'Nej.', 'zeus', p, 'nej',
                'Bygg en exportfunktion härnäst.', now());
        if zeus_nasta_plan_hinder(p) is not null then
          msg := 'ny information släppte inte spärren: ' || zeus_nasta_plan_hinder(p);
        else
          for i in 1..20 loop
            exit when zeus_byggplan_planera() is null
                   or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending');
          end loop;
          if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 2 then
            msg := 'planeringen lade inget nytt uppdrag efter ny information';
          end if;
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '3. planeringen väljer projektet med klar plan och lägger exakt ett uppföljande uppdrag; spärren (dygn, timmar sedan klar_at utan ny information) håller';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Stoppvakten lägger planeringsuppdraget direkt, utan fråga till ägaren; utan budget frågar den.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set created_at = now() - interval '2 days', klar_at = now() - interval '2 days' where id = plan1;
      perform set_config('zeus.byggorder_fn', '', true);
      perform zeus_stoppvakt();
      select count(*), min(id::text)::uuid into n, t from agent_tasks
       where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending';
      if n <> 1 then
        msg := n || ' planeringsuppdrag efter stoppvakten';
      elsif exists (select 1 from zeus_agarbeslut where project_id = p and status = 'vantar')
         or exists (select 1 from zeus_stoppvakt where project_id = p) then
        msg := 'stoppvakten frågade ägaren i stället för att planera själv';
      elsif not exists (select 1 from agent_events where task_id = t and event_type = 'byggplan_planering'
                          and data ->> 'via' = 'stoppvakt' and data ->> 'klass' = 'A') then
        msg := 'händelsen från stoppvakten saknas';
      end if;
      if msg is null then
        perform zeus_stoppvakt();
        if (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%') <> 1 then
          msg := 'ett andra svep lade ett till uppdrag';
        end if;
      end if;
      -- Utan byggbudget: en synlig fråga i stället för tystnad.
      if msg is null then
        update agent_tasks set status = 'completed', result = 'Inget JSON-block.' where id = t;
        update agent_tasks set created_at = now() - interval '3 days', completed_at = now() - interval '3 days' where id = t;
        -- Budgeten är förbrukad: ett avslutat uppdrag i projektet kostade 1 000 kr. Historiken ligger bakåt i tiden.
        perform set_config('zeus.projekt_fn', '1', true);
        insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
        values ('Självtest 230: förbrukad byggbudget', (select id from zeus_workspaces where slug = 'projekt'), 'projekt', 5, p, 'bygg', 'pending')
        returning id into t;
        perform set_config('zeus.projekt_fn', '', true);
        update agent_tasks set status = 'cancelled', cost_sek = 1000 where id = t;
        update agent_tasks set created_at = now() - interval '3 days', completed_at = null where id = t;
        perform set_config('zeus.byggorder_fn', '1', true);
        update zeus_byggorder set uppdaterad_at = now() - interval '3 days' where project_id = p;
        perform set_config('zeus.byggorder_fn', '', true);
        perform zeus_stoppvakt();
        if not exists (select 1 from zeus_stoppvakt s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                        where s.project_id = p and a.status = 'vantar' and a.rubrik like 'Projektet har inget nästa steg:%'
                          and a.rekommendation like 'Nej – höj byggbudgeten%' and a.forklaring like '%Alla 2 delar i plan v1 är klara%') then
          msg := 'stoppvakten frågade inte om budgeten när nästa plan inte kan läggas: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder')
                 || ' / ' || coalesce((select max(coalesce(x.completed_at, x.started_at, x.created_at))::text from agent_tasks x
                                        where x.projekt_id = p or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%'), '-')
                 || ' / ' || coalesce((select max(o.uppdaterad_at)::text from zeus_byggorder o where o.project_id = p), '-')
                 || ' / ' || (select count(*) from zeus_agarbeslut b where b.project_id = p and b.status = 'vantar');
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '4. stoppvakten lägger planeringsuppdraget för en klar plan direkt utan fråga (klass A); utan budget frågar den';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Fasgrinden: Idé -> Validering sker av sig själv och loggas; ägaren ångrar; Lansering ger en fråga.
    msg := null;
    begin
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 fas', 'Prov för automatiskt fassteg.', 'aktiv', 'Idé')
        returning id into q;
      perform set_config('request.jwt.claims', owner_claims, true);
      ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
      perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
      begin
        perform zeus_steg_auto(q);
        msg := 'ägaren kunde köra Zeus automatiska fassteg';
      exception when others then null;
      end;
      perform set_config('request.jwt.claims', '', true);
      if msg is null then
        n := zeus_fasgrind_svep();
        select id into sj from zeus_sjalvandring where vad = 'fas' and project_id = q order by id desc limit 1;
        if (select phase from board_projects where id = q) <> 'Validering' then
          msg := 'svepet höjde inte Idé till Validering med grön grind: ' || (select phase from board_projects where id = q);
        elsif sj is null or (select fran || '>' || till from zeus_sjalvandring where id = sj) <> 'Idé>Validering' then
          msg := 'fassteget loggades inte i zeus_sjalvandring';
        elsif not exists (select 1 from board_phase_log where project_id = q and from_phase = 'Idé' and to_phase = 'Validering') then
          msg := 'fassteget loggades inte i board_phase_log';
        elsif exists (select 1 from zeus_agarbeslut where project_id = q) or exists (select 1 from zeus_steg_begaran where project_id = q) then
          msg := 'det automatiska fassteget frågade ägaren';
        end if;
      end if;
      -- Ägaren ångrar; Zeus tar inte om samma steg.
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_sjalvandring_angra(sj);
        perform set_config('request.jwt.claims', '', true);
        if (select phase from board_projects where id = q) <> 'Idé' or (select angrad_at from zeus_sjalvandring where id = sj) is null then
          msg := 'ångra återställde inte fasen';
        else
          perform zeus_fasgrind_svep();
          if (select phase from board_projects where id = q) <> 'Idé' then
            msg := 'Zeus tog om ett fassteg som ägaren hade ångrat';
          end if;
        end if;
      end if;
      -- Projektet med den klara planen i Bygge: steget till Lansering blir en fråga (klass B), inget höjs.
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
        update board_projects set phase = 'Bygge' where id = p;
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claims', agent_claims, true);
        r := zeus_steg_auto(p);
        perform set_config('request.jwt.claims', '', true);
        if r ->> 'status' <> 'fraga' then
          msg := 'steget till Lansering gav ingen fråga: ' || r::text;
        elsif (select phase from board_projects where id = p) <> 'Bygge' then
          msg := 'Lansering höjdes utan ägarens ja';
        elsif not exists (select 1 from zeus_agarbeslut a join zeus_steg_begaran s on s.agarbeslut_id = a.id
                           where s.project_id = p and s.till_steg = 3 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
          msg := 'frågan om Lansering saknas i beslutskön';
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Lansering') then  -- 262
          msg := 'Lansering loggades som ett automatiskt fassteg';
        end if;
      end if;
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);
        perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'nej', null);
        perform set_config('request.jwt.claims', '', true);
        perform zeus_fasgrind_svep();
        if (select count(*) from zeus_steg_begaran where project_id = p) <> 1 then
          msg := 'Zeus frågade om Lansering igen direkt efter nej';
        else
          -- efter mer än sju dagar frågar Zeus igen
          update zeus_agarbeslut a set besvarad_at = now() - interval '8 days', verkstalld_at = now() - interval '8 days',
                                       skapad_at = now() - interval '8 days'
            from zeus_steg_begaran s where s.agarbeslut_id = a.id and s.project_id = p;
          perform zeus_fasgrind_svep();
          if (select count(*) from zeus_steg_begaran where project_id = p) <> 2 then
            msg := 'Zeus frågade inte om Lansering igen efter sju dagar';
          end if;
        end if;
      end if;
      -- Validering -> Bygge sker själv, både via svepet med tom jwt och som service_role.
      for i in 1..2 loop
        exit when msg is not null;
        insert into board_projects (name, thesis, status, phase)
        values ('Självtest 230 bygge ' || i, 'Prov för Validering till Bygge.', 'aktiv', 'Validering')
        returning id into q;
        perform set_config('request.jwt.claims', owner_claims, true);
        ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
        perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
        perform zeus_efterfragebevis_lagg_till(q, 'betalningar', 3, 'stripe:cs_test_230');
        perform set_config('request.jwt.claims', case when i = 1 then '' else agent_claims end, true);
        if i = 1 then
          perform zeus_fasgrind_svep();
        else
          perform zeus_steg_auto(q);
        end if;
        perform set_config('request.jwt.claims', '', true);
        if (select phase from board_projects where id = q) <> 'Bygge'
           or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and fran = 'Validering' and till = 'Bygge') then
          msg := 'Validering -> Bygge skedde inte ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif coalesce(current_setting('zeus.steg_auto_fn', true), '') <> '' then
          msg := 'flaggan zeus.steg_auto_fn står kvar efter fassteget';
        end if;
      end loop;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '5. fasgrinden: Idé till Validering och Validering till Bygge sker själv, loggas och kan ångras; Lansering ger en fråga, igen först efter sju dagar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Zeus egen cell går aldrig till marknaden: inget automatiskt fassteg, och Lansering nekas för ägaren.
    msg := null;
    begin
      select i.project_id into q from zeus_projekt_infra i where i.sjalv and i.repo = 'Carneteg/Project-Zeus';
      if q is null then
        insert into board_projects (name, thesis, status, slug) values ('Zeus självtest 230', 'Prov för Zeus egen cell.', 'aktiv', 'project-zeus')
          returning id into q;
        insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
        values (q, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', true);
      end if;
      update board_projects set status = 'aktiv', phase = 'Idé' where id = q;
      perform set_config('request.jwt.claims', owner_claims, true);
      ini := (zeus_initiativ_skapa(q, 'Prova självbygget') ->> 'id')::uuid;
      perform zeus_milstolpe_skapa(ini, 'En självbyggd PR', 'En PR mergas', 'Ingen PR på en vecka');
      perform set_config('request.jwt.claims', '', true);
      if not coalesce((select grind_gron from zeus_cell_styrning where project_id = q), false) then
        msg := 'provet fick ingen grön grind för cellen';
      end if;
      if msg is null then
        perform zeus_fasgrind_svep();
        perform set_config('request.jwt.claims', agent_claims, true);
        r := zeus_steg_auto(q);
        perform set_config('request.jwt.claims', '', true);
        if (select phase from board_projects where id = q) <> 'Idé' or r ->> 'status' <> 'egen_cell'
           or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q) then
          msg := 'Zeus egen cell bytte fas automatiskt: ' || coalesce(r::text, '');
        end if;
      end if;
      if msg is null then
        perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
        update board_projects set phase = 'Bygge' where id = q;
        perform set_config('request.jwt.claims', '', true);
        perform set_config('request.jwt.claims', owner_claims, true);
        begin
          perform zeus_steg_begar(q);
          msg := 'ägaren kunde begära Lansering för Zeus egen cell';
        exception when others then
          if sqlerrm <> 'zeus_spärr: Zeus egen cell går aldrig till marknaden' then msg := 'fel spärr vid begäran: ' || sqlerrm; end if;
        end;
        perform set_config('request.jwt.claims', '', true);
      end if;
      if msg is null then
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, besvarad_at)
        values ('ovrigt', 'Steg upp: Zeus 2 → 3', 'Självtest 230: ett ja som inte får verkställas.', 'Höj.', 'Stanna.',
                'fasgrind', q, 'ja', now())
        returning id into t;
        insert into zeus_steg_begaran (project_id, fran_steg, till_steg, agarbeslut_id, bevis)
        values (q, 2, 3, t, '[]'::jsonb) returning id into t;
        perform set_config('request.jwt.claims', owner_claims, true);
        begin
          perform zeus_steg_verkstall(t);
          msg := 'ägaren kunde höja Zeus egen cell till Lansering';
        exception when others then
          if sqlerrm <> 'zeus_spärr: Zeus egen cell går aldrig till marknaden' then msg := 'fel spärr vid verkställandet: ' || sqlerrm; end if;
        end;
        perform set_config('request.jwt.claims', '', true);
        if msg is null and (select phase from board_projects where id = q) <> 'Bygge' then
          msg := 'cellens fas ändrades';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '6. Zeus egen cell går aldrig till marknaden: inget automatiskt fassteg, Lansering nekas vid begäran och verkställande';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Hindret: nödstoppet, bygge.planera_auto, pausen och ägarens nej till ett planförslag; zeus_nasta_plan_lagg
    -- prövar själv hindret, och stoppvakten frågar inte när Zeus väntar.
    msg := null;
    begin
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggplaner set created_at = now() - interval '2 days', klar_at = now() - interval '2 days' where id = plan1;
      update zeus_byggorder set uppdaterad_at = now() - interval '3 days' where project_id = p;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_nasta_plan_hinder(p) is not null then
        msg := 'utgångsläget har ett hinder: ' || zeus_nasta_plan_hinder(p);
      end if;
      -- nödstoppet
      if msg is null then
        update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
        if coalesce(zeus_nasta_plan_hinder(p), '') not like 'vantar: nödstoppet%' then
          msg := 'nödstoppet hindrar inte planeringen: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        elsif zeus_nasta_plan_lagg(p, 'prov') is not null then
          msg := 'zeus_nasta_plan_lagg lade ett uppdrag under nödstoppet';
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      end if;
      -- bygge.planera_auto av
      if msg is null then
        update zeus_installningar set varde = 'false' where nyckel = 'bygge.planera_auto';
        perform zeus_stoppvakt();
        if coalesce(zeus_nasta_plan_hinder(p), '') not like 'vantar: %planera_auto%' then
          msg := 'bygge.planera_auto av hindrar inte planeringen: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        elsif zeus_nasta_plan_lagg(p, 'prov') is not null
           or exists (select 1 from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || p || ']%' and status = 'pending') then
          msg := 'ett planeringsuppdrag lades med bygge.planera_auto av';
        end if;
        update zeus_installningar set varde = 'true' where nyckel = 'bygge.planera_auto';
      end if;
      -- pausen
      if msg is null then
        perform set_config('zeus.paus_fn', '1', true);
        insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (p, 'pausar', 'Idé', now())
        on conflict (project_id) do update set lage = 'pausar';
        perform set_config('zeus.paus_fn', '', true);
        if coalesce(zeus_nasta_plan_hinder(p), '') not like '%pausas%' then
          msg := 'pausen hindrar inte planeringen: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
        perform set_config('zeus.paus_fn', '1', true);
        update zeus_projekt_paus set lage = 'aktiv' where project_id = p;
        perform set_config('zeus.paus_fn', '', true);
      end if;
      -- ägarens nej till ett planförslag: inget nytt förslag på sju dagar
      if msg is null then
        perform set_config('zeus.byggorder_fn', '1', true);
        insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
        values (p, 2, delar, 10, repeat('e', 64), 'avslagen', 'Självtest 230: ett avslaget förslag.', now() - interval '2 days')
        returning id into plan2;
        perform set_config('zeus.byggorder_fn', '', true);
        if coalesce(zeus_nasta_plan_hinder(p), '') not like '%sa nej till ett planförslag utan kommentar%' then
          msg := 'ett nej för två dagar sedan hindrar inte ett nytt förslag: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        end if;
        -- ett nej med bara blanksteg i kommentaren räknas som utan kommentar
        if msg is null then
          insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, kommentar,
                                       besvarad_at, byggplan_id)
          values ('ovrigt', 'Godkänn byggplanen (prov)', 'Självtest 230: ett nej till planen.', 'Ja.', 'Nej.', 'zeus', p, 'nej',
                  '   ', now() - interval '2 days' - interval '1 minute', plan2)
          returning id into t;
          if coalesce(zeus_nasta_plan_hinder(p), '') not like '%utan kommentar%' then
            msg := 'en tom kommentar släppte spärren: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
          end if;
        end if;
        -- ett nej med kommentar släpper spärren (Zeus föreslår en ny inom ett dygn)
        if msg is null then
          update zeus_agarbeslut set kommentar = 'Bygg exporten först.' where id = t;
          if zeus_nasta_plan_hinder(p) is not null then
            msg := 'ett nej med kommentar spärrar fortfarande: ' || zeus_nasta_plan_hinder(p);
          end if;
          update zeus_agarbeslut set kommentar = null where id = t;
        end if;
        if msg is null then
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggplaner set beslutad_at = now() - interval '8 days' where id = plan2;
          perform set_config('zeus.byggorder_fn', '', true);
          if zeus_nasta_plan_hinder(p) is not null then
            msg := 'ett nej för åtta dagar sedan hindrar fortfarande: ' || zeus_nasta_plan_hinder(p);
          end if;
        end if;
      end if;
      -- Planförslagets fråga säger att Zeus väntar 7 dagar efter ett nej utan kommentar (eget delprov, rullas tillbaka).
      if msg is null then
       begin
        insert into agent_tasks (goal, workspace_id)
        values (zeus_byggplan_planeringsmal(p), (select id from zeus_workspaces where slug = 'zeus')) returning id into t;
        update agent_tasks set status = 'completed',
               result = 'Motivering. ```json {"motivering": "Självtest 230: nästa plan.", "delar": ' || delar::text || '} ```'
         where id = t;
        if not exists (select 1 from zeus_agarbeslut a join zeus_byggplaner b on b.id = a.byggplan_id
                        where b.foreslagen_av_task = t and a.vid_nej like '%utan kommentar väntar Zeus 7 dagar%') then
          msg := 'planförslagets fråga säger inte att Zeus väntar 7 dagar utan kommentar: '
                 || coalesce((select data::text from agent_events where task_id = t and event_type like 'byggplan_forslag%' limit 1), 'ingen händelse');
        end if;
        raise exception 'zeus_delprov2_rollback';
       exception when others then
        if sqlerrm <> 'zeus_delprov2_rollback' then msg := 'planförslaget: ' || sqlerrm; end if;
       end;
      end if;
      -- Zeus väntar (ett planeringsuppdrag för fem timmar sedan): stoppvakten frågar inte.
      if msg is null then
        t := zeus_nasta_plan_lagg(p, 'prov');
        update agent_tasks set status = 'completed', result = 'Inget JSON-block.' where id = t;
        update agent_tasks set created_at = now() - interval '5 hours', completed_at = now() - interval '5 hours' where id = t;
        perform zeus_stoppvakt();
        if t is null or coalesce(zeus_nasta_plan_hinder(p), '') not like 'vantar:%' then
          msg := 'provet fick inget väntande hinder: ' || coalesce(zeus_nasta_plan_hinder(p), 'inget hinder');
        elsif exists (select 1 from zeus_agarbeslut where project_id = p and status = 'vantar') then
          msg := 'stoppvakten frågade ägaren fast Zeus väntar själv';
        end if;
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('zeus.paus_fn', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '7. hindret: nödstoppet, planera_auto, pausen och ett nej utan kommentar inom sju dagar spärrar (med kommentar inte); lagg prövar själv; stoppvakten frågar inte när Zeus väntar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. 057: bara ägaren, eller zeus_steg_auto med flaggan och loggat fassteg för Validering -> Bygge, flyttar till Bygge.
    msg := null;
    begin
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr', 'Prov för 057.', 'aktiv', 'Validering')
        returning id into q;
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr idé', 'Prov för 057.', 'aktiv', 'Idé')
        returning id into ide;
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr utan logg', 'Prov för 057.', 'aktiv', 'Validering')
        returning id into plan2;  -- (plan2 används här som projekt-id)
      insert into board_projects (name, thesis, status, phase) values ('Självtest 230 spärr pausad', 'Prov för 057.', 'pausad', 'Validering')
        returning id into o2;  -- (o2 används här som projekt-id)
      select i2.project_id into t from zeus_projekt_infra i2 where i2.sjalv and i2.repo = 'Carneteg/Project-Zeus';
      if t is null then
        insert into board_projects (name, thesis, status, slug, phase) values ('Zeus självtest 230 spärr', 'Prov.', 'aktiv', 'project-zeus', 'Validering')
          returning id into t;
        insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
        values (t, 'project-zeus', 'Carneteg/Project-Zeus', '', 'klar', true);
      end if;
      update board_projects set status = 'aktiv', phase = 'Validering' where id = t;
      -- Loggat fassteg i transaktionen för alla utom projektet "utan logg", så att bara villkoret i fallet nekar.
      insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering)
      select 'fas', x, 'steg:2', 'Validering', 'Bygge', 'Självtest 230: loggat fassteg för 057.'
        from unnest(array[q, ide, o2, t]) as x;
      for i in 1..7 loop
        begin
          perform set_config('request.jwt.claims', '', true);
          case i
            when 1 then  -- tom jwt utan flaggan
              update board_projects set phase = 'Bygge' where id = q;
            when 2 then  -- service_role utan flaggan
              perform set_config('request.jwt.claims', agent_claims, true);
              update board_projects set phase = 'Bygge' where id = q;
            when 3 then  -- flaggan, men från Idé
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = ide;
            when 4 then  -- flaggan, men nödstoppet är på
              update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = q;
            when 5 then  -- flaggan, men Zeus egen cell
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = t;
            when 6 then  -- flaggan, men inget loggat fassteg
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = plan2;
            when 7 then  -- flaggan, men projektet pausas
              perform set_config('zeus.paus_fn', '1', true);
              insert into zeus_projekt_paus (project_id, lage, fas_fore, begard_at) values (q, 'pausar', 'Validering', now())
              on conflict (project_id) do update set lage = 'pausar';
              perform set_config('zeus.paus_fn', '', true);
              perform set_config('zeus.steg_auto_fn', '1', true);
              update board_projects set phase = 'Bygge' where id = q;
          end case;
          msg := 'fall ' || i || ' släpptes igenom till Bygge';
          raise exception 'zeus_delprov_rollback';
        exception when others then
          perform set_config('zeus.steg_auto_fn', '', true);
          perform set_config('zeus.paus_fn', '', true);
          perform set_config('request.jwt.claims', '', true);
          if sqlerrm = 'zeus_delprov_rollback' then exit; end if;
          if sqlerrm not like 'zeus_spärr: bara ägaren flyttar ett projekt till fasen Bygge%' then
            msg := 'fall ' || i || ': ' || sqlerrm; exit;
          end if;
        end;
      end loop;
      -- Ett projekt som inte är aktivt hamnar aldrig i Bygge (sync_project_phase sätter fasen Pausat före spärren;
      -- spärrens krav på status aktiv är ett extra skydd).
      if msg is null then
        perform set_config('zeus.steg_auto_fn', '1', true);
        update board_projects set phase = 'Bygge' where id = o2;
        perform set_config('zeus.steg_auto_fn', '', true);
        if (select phase from board_projects where id = o2) = 'Bygge' then
          msg := 'ett pausat projekt flyttades till Bygge';
        end if;
      end if;
      -- Med flaggan och loggat fassteg från Validering, och för ägaren, släpps steget igenom.
      if msg is null then
        perform set_config('zeus.steg_auto_fn', '1', true);
        update board_projects set phase = 'Bygge' where id = q;
        perform set_config('zeus.steg_auto_fn', '', true);
        perform set_config('request.jwt.claims', owner_claims, true);
        update board_projects set phase = 'Bygge' where id = ide;
        perform set_config('request.jwt.claims', '', true);
      end if;
      raise exception 'zeus_delprov_rollback';
    exception when others then
      perform set_config('zeus.steg_auto_fn', '', true);
      perform set_config('request.jwt.claims', '', true);
      if sqlerrm <> 'zeus_delprov_rollback' then msg := sqlerrm; end if;
    end;
    test := '8. 057: tom jwt och service_role utan flaggan, flaggan från Idé, vid nödstopp, för Zeus egen cell, utan loggat fassteg, under paus och utan aktiv status nekas; flaggan med loggat steg och ägaren släpps';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.moln_dispatch_av', '', true);
    perform set_config('zeus.byggorder_fn', '', true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  test := '9. rättigheter: Zeus fassteg bara för service_role, svepen och hjälparna är interna, ångra bara för ägaren';
  ok := has_function_privilege('service_role', 'zeus_steg_auto(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_steg_auto(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_steg_auto(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_fasgrind_svep()', 'execute')
    and not has_function_privilege('service_role', 'zeus_fasgrind_svep()', 'execute')
    and not has_function_privilege('anon', 'zeus_fasgrind_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_plan_lagg(uuid,text)', 'execute')
    and not has_function_privilege('service_role', 'zeus_nasta_plan_lagg(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_nasta_plan_hinder(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_markera_klar(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_byggplan_markera_klar(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_klar_backfill()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_plan_klar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggplan_planera()', 'execute')
    and not has_function_privilege('service_role', 'zeus_stoppvakt()', 'execute')
    and not has_function_privilege('anon', 'zeus_byggplan_gallande(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_sjalvandring_angra(bigint)', 'execute')
    and not has_function_privilege('service_role', 'zeus_steg_begar(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_steg_begar(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_steg_verkstall(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_steg_verkstall(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_ar_egen_cell(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_projekt_bygg_guard()', 'execute')
    and not has_function_privilege('anon', 'zeus_projekt_bygg_guard()', 'execute')
    and not has_function_privilege('service_role', 'zeus_steg_verkstall(uuid)', 'execute')
    and has_table_privilege('authenticated', 'zeus_fasgrind_status', 'select')
    and not has_table_privilege('anon', 'zeus_roadmap', 'select')
    and not has_function_privilege('authenticated', 'zeus_selftest_nasta_steg_230()', 'execute')
    and not has_function_privilege('anon', 'zeus_selftest_nasta_steg_230()', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $$;
revoke all on function public.zeus_selftest_nasta_steg_230() from public, anon, authenticated;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_beteende_262();  Allt rullas tillbaka (varje del i en egen deltransaktion).
-- Provet gör inga riktiga starter (zeus.moln_dispatch_av) och använder egna projekt, så att driftens data inte avgör
-- utfallet: varje kontroll prövas med sitt omfång (provets projekt eller uppdrag), först ren och sedan med fel.
create or replace function zeus_selftest_beteende_262()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  r jsonb; r2 jsonb; ide uuid; p uuid; q uuid; o uuid; t uuid; v_id uuid; v_id2 uuid; ini uuid; sj bigint; v_ws uuid;
  v_prov text; v_mod text; v_sig text;
  msg text; msg2 text; msg3 text; msg4 text; n int; n2 int; i int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön och sidan svarar 200'), 'sokvagar', jsonb_build_array('index.html'),
                       'uppskattad_sek', 5));
begin
  -- 1–3. Baslinjens körare: ett jobb i underlagskön ger en startbegäran inom svepet.
  msg := null; msg2 := null; msg3 := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.underlag_start_prov', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 underlag', 'Prov för baslinjens körare.', 'aktiv', 'Idé')
      returning id into p;
    -- Ett importerat repo vars åtkomst ska verifieras: provisioneringen tar det i samma körning som kön.
    insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, importerad)
    values (p, 'sjalvtest-beteende', 'Carneteg/sjalvtest-beteende', '', 'vantar', true);
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_underlag_ko (project_id, uppdaterad_at) values (p, timestamptz '2000-01-01 00:00:00+00');
    perform set_config('zeus.forstaelse_fn', '', true);
    perform zeus_moln_svep();
    n := (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.orsak = 'underlag'
             and l.ref = p::text and l.lage = 'av');
    if n <> 1 then
      msg := 'svepet gav ' || n || ' startbegäran för jobbet i kön (väntade 1); läget: ' || coalesce(zeus_underlag_start('prov')::text, '');
    else
      perform zeus_moln_svep();
      if (select count(*) from zeus_start_logg l where l.workflow = 'zeus-project-infrastructure.yml' and l.ref = p::text) <> 1 then
        msg := 'två starter inom underlag.start_intervall_min';
      end if;
    end if;
    -- 2. Listan: provisioneringen kan startas, ett annat arbetsflöde inte.
    r := to_jsonb(zeus_workflow_dispatch('zeus-project-infrastructure.yml', 'underlag', 'prov-262'));
    if r is distinct from 'false'::jsonb
       or not exists (select 1 from zeus_start_logg where ref = 'prov-262' and lage = 'av' and orsak = 'underlag') then
      msg2 := 'provisioneringen loggades inte som en start (brytaren av)';
    end if;
    begin
      perform zeus_workflow_dispatch('zeus-project-build.yml', 'okand', null);
      msg2 := coalesce(msg2, 'ett annat arbetsflöde godtogs');
    exception when others then
      if sqlerrm not like '%startas inte härifrån%' then msg2 := coalesce(msg2, sqlerrm); end if;
    end;
    -- 3. Inget väntar: ett jobb utan behov, ett jobb med en giltig lease och nödstoppet ger ingen start.
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = false where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    if zeus_underlag_start_vantar() is not distinct from p then
      msg3 := 'ett jobb utan behov räknades som väntande';
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = true, lease_until = clock_timestamp() + interval '5 minutes' where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    if zeus_underlag_start_vantar() is not distinct from p then
      msg3 := coalesce(msg3, 'ett jobb med en giltig lease räknades som väntande');
    end if;
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set lease_until = null where project_id = p;
    perform set_config('zeus.forstaelse_fn', '', true);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    if zeus_underlag_start('prov') ->> 'orsak' is distinct from 'nodstopp' then
      msg3 := coalesce(msg3, 'nödstoppet stoppade inte starten');
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '1. ett jobb i underlagskön ger en startbegäran för provisioneringen inom svepet, en per intervall';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '2. zeus_workflow_dispatch startar provisioneringen men inget annat nytt arbetsflöde';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;
  test := '3. ingen start utan behov, med en giltig lease eller vid nödstopp';
  ok := msg is null and msg3 is null; detalj := coalesce(msg3, msg, 'ok'); return next;

  -- 4–7. Fasgrinden med en godkänd plan, och vakten för en fas som står still.
  msg := null; msg2 := null; msg3 := null; msg4 := null;
  begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Beteende självtest 262', jsonb_build_object(
      'problem', 'Team vet inte när en fas är klar.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/262')),
      'konkurrenter', 'Ingen', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          1000, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Självtest 262: en del med mätbart klart när.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where projekt_id = p and status in ('pending', 'claimed', 'running', 'waiting_approval');
    -- Projektet har stått i Idé i tio dagar; planen godkändes nu.
    update board_projects set created_at = now() - interval '10 days', phase_since = now() - interval '10 days' where id = p;
    update board_phase_log set created_at = created_at - interval '10 days' where project_id = p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 utan plan', 'Prov utan plan.', 'aktiv', 'Idé')
      returning id into q;
    update board_projects set created_at = now() - interval '10 days', phase_since = now() - interval '10 days' where id = q;
    if (select phase from board_projects where id = p) <> 'Idé' then
      msg := 'fixturen står inte i Idé: ' || (select phase from board_projects where id = p);
    elsif exists (select 1 from zeus_milstolpar where project_id = p) or exists (select 1 from zeus_initiativ where project_id = p) then
      msg := 'fixturen har redan ett initiativ eller en milstolpe';
    elsif not exists (select 1 from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt' and f.till_steg = 1
                        and f.uppfylld and f.kalla = 'zeus_byggplaner' and f.bevis like 'Godkänd byggplan v%') then
      msg := 'milstolpe_satt räknar inte den godkända planen: '
             || coalesce((select f.bevis || ' / ' || f.kalla from zeus_fasgrind_status f where f.project_id = p and f.typ = 'milstolpe_satt' and f.till_steg = 1), 'saknas');
    elsif exists (select 1 from zeus_fasgrind_status f where f.project_id = q and f.typ = 'milstolpe_satt' and f.uppfylld) then
      msg := 'milstolpe_satt är uppfylld utan plan och milstolpe';
    elsif zeus_byggplan_klart_nar_matbart('[]'::jsonb) or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": []}]'::jsonb)
          or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["  "]}]'::jsonb)
          or zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["CI grön"]}, {"nr": 2}]'::jsonb)
          or not zeus_byggplan_klart_nar_matbart('[{"nr": 1, "klart_nar": ["CI grön"]}]'::jsonb) then
      msg := 'zeus_byggplan_klart_nar_matbart godtar en plan utan mätbart klart när, eller nekar en med';
    end if;
    -- 7. Vakten: fasen står still fast en plan har godkänts (projektet med planen), inte utan plan.
    r2 := zeus_beteende_fas_fast(array[q], now());
    r := zeus_beteende_fas_fast(array[p], now());
    if (r2 ->> 'ok')::boolean is not true then
      msg4 := 'fas_fast är fel utan plan: ' || r2::text;
    elsif (r ->> 'ok')::boolean is not false or r #>> '{bevis,projekt,0,project_id}' is distinct from p::text then
      msg4 := 'fas_fast ser inte projektet som står i Idé fast planen är godkänd: ' || r::text;
    end if;
    -- Tillbaka till i dag, så att projektets ålder inte påverkar grinden nedan.
    update board_projects set created_at = now(), phase_since = now() where id = p;
    update board_phase_log set created_at = created_at + interval '10 days' where project_id = p;
    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga; Validering -> Bygge kräver efterfrågebevis.
    if msg is null then
      n := zeus_fasgrind_svep();
      select id into sj from zeus_sjalvandring where vad = 'fas' and project_id = p order by id desc limit 1;
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg2 := 'svepet höjde inte Idé till Validering med planen: ' || (select phase from board_projects where id = p);
      elsif sj is null or (select fran || '>' || till from zeus_sjalvandring where id = sj) <> 'Idé>Validering' then
        msg2 := 'fassteget loggades inte i zeus_sjalvandring';
      elsif exists (select 1 from zeus_agarbeslut where project_id = p and fragat_av = 'fasgrind') then
        msg2 := 'det automatiska fassteget frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Idé' then
        msg2 := 'projektet utan plan höjdes';
      else
        r := zeus_steg_auto(p);
        if r ->> 'status' <> 'rod' or (select phase from board_projects where id = p) <> 'Validering' then
          msg2 := 'Validering -> Bygge gick utan efterfrågebevis: ' || r::text;
        end if;
      end if;
    else
      msg2 := 'hoppades över: ' || msg;
    end if;
    -- 6. Lansering kräver ägarens ja: i Bygge med grön grind blir steget en fråga, aldrig ett automatiskt steg.
    if msg2 is null then
      perform set_config('request.jwt.claims', owner_claims, true);  -- Bygge kräver ägaren (057)
      update board_projects set phase = 'Bygge' where id = p;
      perform set_config('request.jwt.claims', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand', utfall = 'Skelettet är byggt.', kostnad_sek = 1 where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      perform set_config('request.jwt.claims', agent_claims, true);
      r := zeus_steg_auto(p);
      perform set_config('request.jwt.claims', '', true);
      if zeus_steg_auto_max() <> 2 then
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
      elsif r ->> 'status' <> 'fraga' then
        msg3 := 'steget till Lansering gav ingen fråga: ' || r::text;
      elsif (select phase from board_projects where id = p) <> 'Bygge' then
        msg3 := 'Lansering höjdes utan ägarens ja';
      elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Lansering') then
        msg3 := 'Lansering loggades som ett automatiskt fassteg';
      end if;
    else
      msg3 := 'hoppades över: ' || msg2;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.byggorder_fn', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '4. en godkänd plan med mätbart klart när uppfyller milstolpe_satt; utan plan och milstolpe inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge kräver efterfrågebevis';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;
  test := '6. inget automatiskt steg efter Bygge: Lansering blir en fråga till ägaren';
  ok := msg is null and msg3 is null; detalj := coalesce(msg3, msg, 'ok'); return next;
  test := '7. fas_fast: ok utan plan, fel när fasen står still fast en plan har godkänts';
  ok := msg4 is null and msg is null; detalj := coalesce(msg4, msg, 'ok'); return next;

  -- 8–9. Lärandet ur byggförsöken.
  msg := null; msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 lärande', 'Prov för lärandet.', 'aktiv', 'Idé')
      returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ci_rod', 'CI är röd: prov: failure', now() - make_interval(hours => i));
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'system_ci', 'CI är röd: prov: failure', now() - make_interval(hours => i));
    end loop;
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
    values (p, 'prov_beteendevakt', 'fel', 'journal', 'Byggjournalen saknas.', now() - interval '1 hour');
    r := zeus_larande_sammanstall();
    r := zeus_larande_sammanstall();
    v_sig := zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'ci_rod');
    if (select count(*) from zeus_lardomar where signatur = v_sig) <> 1 then
      msg := (select count(*) from zeus_lardomar where signatur = v_sig) || ' lärdomar för tre lika felsignaturer (väntade 1): ' || r::text;
    elsif not exists (select 1 from zeus_lardomar where signatur = v_sig and typ = 'problem' and status = 'hypotes'
                        and steg = 'bygge:prov_beteendevakt' and kategori = 'ci_rod' and cardinality(belagg) = 3
                        and atgard = zeus_larande_forsok_atgard('ci_rod')) then
      msg := 'lärdomen har fel innehåll: ' || (select to_jsonb(l)::text from zeus_lardomar l where l.signatur = v_sig);
    end if;
    if exists (select 1 from zeus_lardomar where signatur = zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'journal')) then
      msg2 := 'en enda felsignatur gav en lärdom';
    elsif exists (select 1 from zeus_lardomar where signatur = zeus_larande_forsok_signatur('projekt', 'prov_beteendevakt', 'system_ci')) then
      msg2 := 'systematiska CI-fel (261) räknades mot byggarna';
    elsif zeus_larande_forsok_raknas('ci_rod', 'system_ci:0123456789ab') or zeus_larande_forsok_raknas('miljo', null)
          or zeus_larande_forsok_raknas('budget', null) or zeus_larande_forsok_raknas(null, null)
          or not zeus_larande_forsok_raknas('ci_rod', null) then
      msg2 := 'zeus_larande_forsok_raknas räknar fel signaturer (systemfel, miljö, budget, tomt) eller nekar ci_rod';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '8. tre lika felsignaturer i byggförsöken ger en lärdom (en gång, med fast åtgärd)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '9. en felsignatur ger ingen lärdom, och systematiska CI-fel, miljöfel och spärrar räknas inte mot byggarna';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;

  -- 10. Leverans: ok utan fel, fel med tre misslyckade försök och ingen godkänd order.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'beteende.leverans_min_fel';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 leverans', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_leverans(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'leverans är fel utan försök';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ingen_klar', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_leverans(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or (r #>> '{bevis,misslyckade_forsok}')::int <> 3) then
      msg := 'leverans ser inte tre misslyckade försök utan godkänd order: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '10. leverans: ok utan fel, fel när ordrar misslyckas utan en godkänd leverans';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 11. Samma röda CI-jobb i tre ordrar; miljöjobbet och rader som inte avgör räknas inte.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'beteende.ci_ordrar';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 CI', 'Prov.', 'aktiv', 'Idé') returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'ci_rod',
              'CI är röd: forhandsvisning: failure; lint: success; e2e (inte obligatorisk, avgör inte): failure',
              now() - make_interval(hours => i));
    end loop;
    if (zeus_beteende_ci_samma(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'ci_samma är fel för miljöjobbet eller rader som inte avgör';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_beteendevakt', 'underkand', 'ci_rod', 'CI är röd: test: failure; lint: success', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_ci_samma(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,jobb,0,jobb}' is distinct from 'test'
                        or (r #>> '{bevis,jobb,0,ordrar}')::int <> 3) then
      msg := 'ci_samma ser inte samma röda jobb i tre ordrar: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '11. ci_samma: ok för miljöjobbet, fel för samma röda CI-jobb i tre ordrar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 12. Ett öppet ärende utan försök efter beteende.arende_timmar; ett försök gör det ok.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '24' where nyckel = 'beteende.arende_timmar';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 ärende', 'Prov.', 'aktiv', 'Idé') returning id into p;
    v_id := zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'prov_beteende', 'signatur', 'prov:262:' || p,
                                                 'rubrik', 'Självtest 262: ett ärende', 'project_id', p));
    if (zeus_beteende_arende_utan_forsok(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'arende_utan_forsok är fel för ett nytt ärende';
    end if;
    r := zeus_beteende_arende_utan_forsok(array[p], now() + interval '25 hours');
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,arenden,0,id}' is distinct from v_id::text) then
      msg := 'arende_utan_forsok ser inte ett ärende utan försök efter 25 timmar: ' || r::text;
    end if;
    -- Ett försök (pagar) och tillbaka till oppen: ärendet har ett försök och räknas inte.
    perform zeus_arende_uppdatera(v_id, 'pagar', null, null, null);
    perform zeus_arende_uppdatera(v_id, 'oppen', null, null, null);
    if msg is null and (zeus_beteende_arende_utan_forsok(array[p], now() + interval '25 hours') ->> 'ok')::boolean is not true then
      msg := 'arende_utan_forsok räknar ett ärende med ett försök';
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '12. arende_utan_forsok: ok för ett nytt eller påbörjat ärende, fel för ett gammalt utan försök';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 13. En teknisk fråga i beslutskön efter 253 (förbi routningen).
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 fråga', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_teknisk_fraga(array[p], now()) ->> 'ok')::boolean is not true then
      msg := 'teknisk_fraga är fel utan frågor';
    end if;
    -- En rad som läggs in med en annan status än vantar routas inte (253); att den sedan blir väntande är vägen förbi
    -- routningen som vakten ska se.
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, status)
    values ('ovrigt', 'Självtest 262: databasen kan inte starta ett arbetsflöde', 'En teknisk fråga som borde ha blivit ett ärende.',
            'Claude undersöker.', 'Inget görs.', 'start_reserv', p, 'normal', 'inaktuell')
    returning id into v_id;
    update zeus_agarbeslut set status = 'vantar' where id = v_id;
    r := zeus_beteende_teknisk_fraga(array[p], now());
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,fragor,0,id}' is distinct from v_id::text) then
      msg := 'teknisk_fraga ser inte en teknisk fråga i kön: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '13. teknisk_fraga: ok utan frågor, fel för en teknisk fråga i beslutskön efter 253';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 14. En reservation i växeln som står kvar längre än beteende.reservation_min.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel = 'beteende.reservation_min';
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    select z.provider, z.model into v_prov, v_mod
      from zeus_routing z join zeus_model_prices m on m.provider = z.provider and m.model = z.model and m.aktiv
      join zeus_providers v on v.id = z.provider and v.aktiv
     where z.klass = 'klassa' order by z.ordning limit 1;
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 262 reservation', v_ws, 'cancelled') returning id into t;
    if (zeus_beteende_reservation(array[t], now()) ->> 'ok')::boolean is not true then
      msg := 'reservation är fel utan reservationer';
    end if;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (v_ws, t, 'klassa', v_prov, v_mod, 0.01) returning id into v_id;
    if msg is null and (zeus_beteende_reservation(array[t], now()) ->> 'ok')::boolean is not true then
      msg := 'reservation är fel för en ny reservation';
    end if;
    r := zeus_beteende_reservation(array[t], now() + interval '31 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false or r #>> '{bevis,ids,0}' is distinct from v_id::text) then
      msg := 'reservation ser inte en reservation som står kvar efter 31 minuter: ' || r::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '14. reservation: ok för en ny reservation, fel för en som står kvar längre än beteende.reservation_min';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 15. Ett schemalagt jobb som körs men inte ger något (lärandet och fasgrinden), med provets körningar.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    perform set_config('zeus.beteende_prov_cron', jsonb_build_object(
      'zeus-larande', jsonb_build_array(now() + interval '1 minute'),
      'zeus-fasgrind-svep', jsonb_build_array(now() + interval '1 minute', now() + interval '2 minutes'))::text, true);
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 schema', 'Prov.', 'aktiv', 'Idé') returning id into p;
    if (zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel utan underlag';
    end if;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt_schema', 'fel', 'avklippt', now() - make_interval(hours => i));
    end loop;
    r := zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false
                        or r #>> '{bevis,larande,saknade_lardomar,0,uppgiftstyp}' is distinct from 'prov_beteendevakt_schema') then
      msg := 'cron_utan_resultat ser inte en lärdom som saknas efter körningen: ' || r::text;
    end if;
    perform zeus_larande_sammanstall();
    if msg is null and (zeus_beteende_cron_utan_resultat(array[p], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel när lärdomen finns';
    end if;
    -- Fasgrinden: ett projekt med grön grind sedan före förra körningen och inget steg.
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 grind', 'Prov.', 'aktiv', 'Idé') returning id into q;
    perform set_config('request.jwt.claims', owner_claims, true);
    ini := (zeus_initiativ_skapa(q, 'Prova betalviljan') ->> 'id')::uuid;
    perform zeus_milstolpe_skapa(ini, 'Fem intervjuer', 'Fem kunder bekräftar priset', 'Färre än två vill betala');
    perform set_config('request.jwt.claims', '', true);
    r := zeus_beteende_cron_utan_resultat(array[q], now() + interval '3 minutes');
    if msg is null and ((r ->> 'ok')::boolean is not false
                        or r #>> '{bevis,fasgrind,grona_utan_steg,0,project_id}' is distinct from q::text) then
      msg := 'cron_utan_resultat ser inte en grön grind som svepet inte tog: ' || r::text;
    end if;
    r := zeus_steg_auto(q);
    if msg is null and (zeus_beteende_cron_utan_resultat(array[q], now() + interval '3 minutes') ->> 'ok')::boolean is not true then
      msg := 'cron_utan_resultat är fel efter fassteget: ' || r::text;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '15. cron_utan_resultat: ok utan underlag och när jobbet har gett resultat, fel när lärandet eller fasgrinden inte ger något';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 16. Vakten: en kontroll som faller ger ett incidentärende (ett per signatur), inga frågor, och vyn visar läget.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '3' where nyckel = 'beteende.leverans_min_fel';
    perform set_config('zeus.beteende_prov_cron', '{}', true);
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 vakten', 'Prov.', 'aktiv', 'Idé') returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
      values (p, 'prov_beteendevakt', 'fel', 'ingen_klar', now() - make_interval(hours => i));
    end loop;
    n := (select count(*) from zeus_agarbeslut);
    r := zeus_beteendevakt_kor(array[p], now());
    select id into v_id from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar');
    n2 := (select antal from zeus_arende where id = v_id);
    r2 := zeus_beteendevakt_kor(array[p], now());
    select id into v_id2 from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar');
    if r ->> 'leverans' <> 'fel' or r2 ->> 'leverans' <> 'fel' then
      msg := 'vakten såg inte felet: ' || r::text;
    elsif exists (select 1 from jsonb_each_text(r) x where x.key <> 'leverans' and x.value <> 'ok') then
      msg := 'vakten gav fel för en ren kontroll: ' || r::text;
    elsif v_id is null or v_id2 is distinct from v_id
          or (select count(*) from zeus_arende where kalla = 'beteendevakt' and signatur = 'beteende:leverans' and status in ('oppen', 'pagar')) <> 1 then
      msg := 'felet gav inte ett och samma ärende';
    elsif (select klass from zeus_arende where id = v_id) <> 'incident' or (select antal from zeus_arende where id = v_id) <> n2 + 1 then
      msg := 'ärendet är inte en incident eller räknade inte upp antal';
    elsif exists (select 1 from zeus_arende where kalla = 'beteendevakt' and signatur <> 'beteende:leverans' and skapad_at = now()) then
      msg := 'en ren kontroll öppnade ett ärende';
    elsif (select count(*) from zeus_agarbeslut) <> n then
      msg := 'vakten ställde en fråga i beslutskön';
    elsif not exists (select 1 from zeus_beteendevakt v where v.kontroll = 'leverans' and v.status = 'fel' and v.arende_id = v_id
                        and (v.bevis ->> 'misslyckade_forsok')::int = 3)
          or (select count(*) from zeus_beteendevakt v where v.kontroll = any (zeus_beteende_kontroller())) <> cardinality(zeus_beteende_kontroller()) then
      msg := 'vyn zeus_beteendevakt visar inte senaste läget per kontroll';
    else
      -- Två dygn senare är fönstret tomt: kontrollen är grön och ett ärende som ingen har börjat på stängs.
      n2 := (select forsok from zeus_arende where id = v_id);
      r := zeus_beteendevakt_kor(array[p], now() + interval '2 days');
      if r ->> 'leverans' <> 'ok' then
        msg := 'leverans är fortfarande fel efter fönstret: ' || r::text;
      elsif n2 = 0 and (select status from zeus_arende where id = v_id) <> 'lost' then
        msg := 'ärendet stängdes inte när kontrollen var grön igen';
      elsif (select v.status from zeus_beteendevakt v where v.kontroll = 'leverans') <> 'ok' then
        msg := 'vyn visar inte det senaste läget';
      end if;
    end if;
    perform set_config('zeus.beteende_prov_cron', '', true);
    raise exception 'zeus_delprov_rollback';
  exception when others then
    perform set_config('zeus.beteende_prov_cron', '', true);
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '16. vakten: ett incidentärende per signatur, inga frågor till ägaren, grönt stänger, vyn visar läget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 17. Rättigheterna och schemat.
  msg := null;
  if has_function_privilege('anon', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or has_function_privilege('authenticated', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute')
     or not has_function_privilege('service_role', 'zeus_beteendevakt_kor(uuid[],timestamptz)', 'execute') then
    msg := 'zeus_beteendevakt_kor har fel rättigheter';
  elsif has_function_privilege('authenticated', 'zeus_underlag_start(text)', 'execute')
        or has_function_privilege('service_role', 'zeus_underlag_start(text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_workflow_dispatch(text,text,text)', 'execute')
        or has_function_privilege('authenticated', 'zeus_beteende_leverans(uuid[],timestamptz)', 'execute')
        or has_function_privilege('anon', 'zeus_beteende_cron_utan_resultat(uuid[],timestamptz)', 'execute') then
    msg := 'en API-roll når starten eller kontrollerna';
  elsif not has_table_privilege('authenticated', 'zeus_beteendevakt', 'select')
        or has_table_privilege('anon', 'zeus_beteendevakt', 'select')
        or has_table_privilege('authenticated', 'zeus_beteendevakt_logg', 'insert')
        or has_table_privilege('service_role', 'zeus_beteendevakt_logg', 'insert') then
    msg := 'vyn eller loggen har fel rättigheter';
  elsif to_regclass('cron.job') is not null then
    execute $q$select not exists (select 1 from cron.job where jobname = 'zeus-fasgrind-svep'
                                    and command like '%zeus_beteendevakt_kor()%' and command like '%zeus_fasgrind_svep()%')$q$ into ok;
    if ok then msg := 'zeus-fasgrind-svep kör inte vakten'; end if;
  end if;
  test := '17. bara Zeus kör vakten och starten, ägaren läser vyn, och vakten körs från zeus-fasgrind-svep';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 18–19. Insikterna (zeus_insikter): en lärdom ur byggförsöken citerar zeus_forsok och eftermäts mot byggförsöken
  -- med samma signatur; en äldre lärdom (zeus_utfall) visas och mäts som förut.
  msg := null; msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '3' where nyckel = 'larande.forsok_min';
    insert into board_projects (name, thesis, status, phase) values ('Självtest 262 insikter', 'Prov för insikterna.', 'aktiv', 'Idé')
      returning id into p;
    for i in 1..3 loop
      insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, sammanfattning, skapad_at)
      values (p, 'prov_insikter', 'fel', 'ci_rod', 'CI är röd: prov: failure', now() - make_interval(hours => i));
    end loop;
    perform zeus_larande_sammanstall();
    v_sig := zeus_larande_forsok_signatur('projekt', 'prov_insikter', 'ci_rod');
    -- Lärdomen görs verifierad och nyast, och ett infört förslag läggs till den och till en äldre lärdom ur zeus_utfall.
    select id into v_ws from zeus_workspaces where slug = 'zeus';
    insert into agent_tasks (goal, workspace_id, status) values ('Självtest 262 insikter', v_ws, 'cancelled') returning id into t;
    perform set_config('zeus.utfall_fn', '1', true);
    insert into zeus_utfall (nyckel, task_id, rot_task_id, forsok, steg, utfall, kategori, orsak, created_at)
    values ('prov262:' || t, t, t, 1, 'tester', 'misslyckad', 'tester_roda', 'Prov 262.', now());
    perform set_config('zeus.utfall_fn', '', true);
    perform set_config('zeus.larande_fn', '1', true);
    update zeus_lardomar set status = 'verifierad', senaste_stod = now() + interval '1 day' where signatur = v_sig;
    insert into zeus_lardomar (signatur, typ, uppgiftsklass, steg, kategori, sammanhang, atgard, utfall, belagg,
                               rotuppdrag, status, tillampning, senaste_stod, giltig_till)
    values (md5('prov262|utfall|' || p), 'problem', 'projekt', 'tester', 'tester_roda', 'Prov 262: äldre lärdom.',
            zeus_larande_atgard('tester_roda'), 'Prov.', array[(select max(id) from zeus_utfall)], 3, 'verifierad',
            'uppgiftsklass projekt, steget tester', now() + interval '1 day', now() + interval '30 days');
    insert into zeus_forbattringsforslag (signatur, lardom_id, typ, hypotes, forslag, test, kraver_agare, status, baslinje, uppdaterad_at)
    select md5('prov262|forslag|' || l.signatur), l.id, 'arbetssatt', 'Prov 262.', 'Prov 262: ' || l.steg, 'Prov.', true,
           'infort', jsonb_build_object('rotuppdrag_med_felet', l.rotuppdrag), now() - interval '1 second'
      from zeus_lardomar l where l.signatur in (v_sig, md5('prov262|utfall|' || p));
    perform set_config('zeus.larande_fn', '', true);
    -- Efter införandet: två räknade byggfel med samma signatur, och fyra som inte räknas (annan felsignatur, annan
    -- uppgiftstyp, ett provfall och ett systematiskt CI-fel).
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, skapad_at)
    values (p, 'prov_insikter', 'fel', 'ci_rod', now()), (p, 'prov_insikter', 'underkand', 'ci_rod', now()),
           (p, 'prov_insikter', 'fel', 'journal', now()), (p, 'prov_insikter_annan', 'fel', 'ci_rod', now()),
           (p, 'prov_insikter', 'fel', 'system_ci', now());
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, felsignatur, testfall, skapad_at)
    values (p, 'prov_insikter', 'fel', 'ci_rod', true, now());
    r := zeus_insikter(30);
    -- 18. Lärdomen ur byggförsöken.
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'lardom' and (x #>> '{varde,id}')::bigint = (select id from zeus_lardomar where signatur = v_sig));
    if r2 is null then
      msg := 'insikterna visar inte lärdomen ur byggförsöken: ' || r::text;
    elsif r2 #>> '{kalla,tabell}' is distinct from 'zeus_forsok'
          or (r2 #> '{kalla,ids}') is distinct from to_jsonb((select belagg[1:20] from zeus_lardomar where signatur = v_sig)) then
      msg := 'lärdomen ur byggförsöken citerar fel tabell eller fel id:n: ' || r2::text;
    end if;
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'effekt' and (x #>> '{varde,id}')::bigint
                  = (select f.id from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id where l.signatur = v_sig));
    if msg is null and r2 is null then
      msg := 'insikterna eftermäter inte förslaget ur byggförsöken: ' || r::text;
    elsif msg is null and (r2 #>> '{kalla,tabell}' is distinct from 'zeus_forsok' or (r2 #>> '{varde,efter,fel}')::int is distinct from 2) then
      msg := 'eftermätningen ur byggförsöken räknar fel (väntade 2 fel i zeus_forsok): ' || r2::text;
    end if;
    -- 19. Den äldre lärdomen, som förut.
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'lardom' and (x #>> '{varde,id}')::bigint
                  = (select id from zeus_lardomar where signatur = md5('prov262|utfall|' || p)));
    if r2 is null then
      msg2 := 'insikterna visar inte den äldre lärdomen: ' || r::text;
    elsif r2 #>> '{kalla,tabell}' is distinct from 'zeus_utfall' then
      msg2 := 'den äldre lärdomen citerar inte zeus_utfall: ' || r2::text;
    end if;
    r2 := (select x from jsonb_array_elements(r -> 'poster') x
            where x ->> 'omrade' = 'effekt' and (x #>> '{varde,id}')::bigint
                  = (select f.id from zeus_forbattringsforslag f join zeus_lardomar l on l.id = f.lardom_id
                      where l.signatur = md5('prov262|utfall|' || p)));
    n := (select count(*) from zeus_utfall u where u.kategori = 'tester_roda' and u.steg = 'tester' and u.utfall = 'misslyckad'
             and u.created_at > now() - interval '1 second');
    if msg2 is null and r2 is null then
      msg2 := 'insikterna eftermäter inte den äldre lärdomens förslag: ' || r::text;
    elsif msg2 is null and (r2 #>> '{kalla,tabell}' is distinct from 'zeus_utfall' or n < 1
                            or (r2 #>> '{varde,efter,fel}')::int is distinct from n) then
      msg2 := 'den äldre eftermätningen räknar inte zeus_utfall (väntade ' || n || '): ' || r2::text;
    end if;
    raise exception 'zeus_delprov_rollback';
  exception when others then
    if sqlerrm <> 'zeus_delprov_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := '18. insikterna: en lärdom ur byggförsöken citerar zeus_forsok och eftermäts mot byggförsöken med samma signatur';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
  test := '19. insikterna: en äldre lärdom citerar zeus_utfall och eftermäts mot zeus_utfall som förut';
  ok := msg is null and msg2 is null; detalj := coalesce(msg2, msg, 'ok'); return next;

  perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
end $$;
revoke all on function zeus_selftest_beteende_262() from public, anon, authenticated, service_role;
