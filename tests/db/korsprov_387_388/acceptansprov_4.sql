-- Observationshake i den pinnade tvåprojektsfixturens kastbara klon.
-- Varje försök att köa legacy-marknad och skriva veckorapport återställs.
select set_config('zeus.acceptansprov4_agare', :'agare', false) as agare \gset

create function pg_temp.acceptansprov_4_fas(p_fas text)
returns void language plpgsql as $prov$
declare
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  klon text := current_database();
  pilot public.zeus_projektledare_arbete_390;
  bygge public.zeus_projektbyggen;
  besoksgraf public.zeus_projekt_besok_7d;
  aktiv_uppdrag integer;
  granskat_uppdrag public.agent_tasks;
  legacy_efter_kvitterad_worker boolean;
  leverans public.zeus_projekt_kravbindning;
  nya_krav jsonb;
  ko_efter_kravbyte boolean;
  provbesok integer;
  agarko integer;
  vecka text;
  rapport_observerad boolean;
  legacy_id uuid;
  legacy_uppdrag boolean := false;
  exekverare_finns boolean;
  forvantad_pilot text;
begin
  if klon !~ '^zeus_selftest_pl390_[0-9]+$'
     or current_setting('zeus.moln_dispatch_av', true) is distinct from '1'
     or to_regclass('cron.job') is not null
     or to_regclass('public.zeus_planrepo_383') is null then
    raise exception 'acceptansprov 4 kräver pinnad, kastbar PG16-klon med 383';
  end if;
  select * into strict pilot from public.zeus_projektledare_arbete_390 where project_id = b;
  select * into strict bygge from public.zeus_projektbyggen where project_id = b and slug = 'prov-pl390-b';
  select * into strict besoksgraf from public.zeus_projekt_besok_7d where project_id = b;
  forvantad_pilot := case p_fas
    when 'fore_orderkvitto' then 'vantar_order'
    when 'efter_orderkvitto' then 'vantar_slutbevis'
    when 'efter_slutbevis_och_omstart' then 'klar'
  end;
  if forvantad_pilot is null or pilot.lage is distinct from forvantad_pilot
     or (bygge.levererad_kravbindning is not null) is distinct from (forvantad_pilot = 'klar')
     or (forvantad_pilot = 'klar' and pilot.orsak is distinct from 'aktuell_kravbindning_verifierad') then
    raise exception 'acceptansprov 4 kunde inte binda observationen % till rätt leveransfas: %, %',
      p_fas, pilot.lage, bygge.levererad_kravbindning;
  end if;
  select count(*) into provbesok from public.zeus_projekt_besok x
   where x.project_id = b and x.typ = 'sidvisning' and x.utm->>'source' = 'zeus-leveranskvitto';
  if provbesok <> (case when p_fas = 'fore_orderkvitto' then 0 else 1 end)
     or besoksgraf.sidvisningar is distinct from provbesok::bigint then
    raise exception 'acceptansprov 4 blandade en teknisk provrad med en annan sidvisning';
  end if;
  select count(*) into agarko from public.zeus_agarbeslut
   where project_id = b and status = 'vantar';
  select count(*) into aktiv_uppdrag from public.agent_tasks
   where projekt_id = b and status in ('pending','claimed','running','waiting_approval');
  if p_fas = 'efter_slutbevis_och_omstart' then
    select t.* into strict granskat_uppdrag
      from public.zeus_projekt_kravbindning k join public.agent_tasks t on t.id = k.task_id
     where k.id = bygge.levererad_kravbindning and t.projekt_id = b;
    if aktiv_uppdrag <> 1 or granskat_uppdrag.status <> 'running'
       or granskat_uppdrag.source <> 'projekt' or granskat_uppdrag.projekt_typ <> 'bygg'
       or granskat_uppdrag.claimed_by is null then
      raise exception 'acceptansprov 4: aktivt uppdrag var inte aktuell releases verifieringsuppdrag';
    end if;
  end if;
  if agarko <> 0 or not public.zeus_projekt_mandat_tillater(b, 'publicera')
     or public.zeus_projekt_mandat_tillater(b, 'organiskt')
     or public.zeus_projekt_mandat_tillater(b, 'salja')
     or public.zeus_projekt_mandat_tillater(b, 'annonser')
     or exists (select 1 from public.agent_tasks where projekt_id = b and projekt_typ = 'marknad')
     or exists (select 1 from public.zeus_projekt_erbjudanden where project_id = b)
     or exists (select 1 from public.zeus_utskick_kampanjer where project_id = b)
     or exists (select 1 from public.board_revenue where project_id = b) then
    raise exception 'acceptansprov 4 behövde B:s publiceringsmandat och ett ostört affärsläge';
  end if;
  exekverare_finns := public.zeus_projekt_exekverare_finns_364();
  if exekverare_finns is distinct from false then
    raise exception 'acceptansprov 4 förutsätter en avstängd legacy-exekverare';
  end if;

  begin
    -- Kör samma villkor och funktion som 364 sätter på 081:s ordinarie cron.
    perform public.zeus_projekt_dispatch() where public.zeus_projekt_exekverare_finns_364();
    if found then
      raise exception 'acceptansprov 4: vilande cron försökte dispatcha';
    end if;
    if public.zeus_projekt_uppdrag(b, 'marknad') is not null then
      raise exception 'acceptansprov 4: publiceringsmandat ensamt öppnade marknad';
    end if;

    -- Giltig ägarstämpel endast i den återställda alternativa mandatfixturen.
    -- Ingen exekverare kallas. Endast möjligheten att spara ett köutkast prövas.
    perform set_config('request.jwt.claims', current_setting('zeus.acceptansprov4_agare'), true);
    perform public.zeus_projektmandat_tillagg_lagg(b, array['organiskt'], 'Kastbar mandatfixtur i acceptansprov 4.');
    if not public.zeus_projekt_mandat_tillater(b, 'organiskt') then
      raise exception 'acceptansprov 4: det syntetiska mandatet blev aldrig giltigt';
    end if;
    legacy_id := public.zeus_projekt_uppdrag(b, 'marknad');
    if legacy_id is not null then
      legacy_uppdrag := exists (select 1 from public.agent_tasks
        where id = legacy_id and projekt_id = b and source = 'projekt'
          and projekt_typ = 'marknad' and status = 'pending' and budget_sek > 0);
      if not legacy_uppdrag or public.zeus_projekt_uppdrag(b, 'marknad') is not null then
        raise exception 'acceptansprov 4: legacy kön gav fel projekt eller dubbelt uppdrag';
      end if;
    end if;
    if bygge.status <> 'klar' and legacy_uppdrag then
      raise exception 'acceptansprov 4: legacy kön medgav marknad innan byggstatus klar';
    end if;

    if granskat_uppdrag.id is not null then
      if legacy_uppdrag then
        raise exception 'acceptansprov 4: legacy kön passerade ett ännu pågående uppdrag';
      end if;
      -- Samma separat kvitterade owner-guardade status som workern sparar efter 143.
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      update public.agent_tasks set status = 'completed', completed_at = now(),
        result = 'Isolerad fixture: 143 bekräftade samma leverans och claim.'
        where id = granskat_uppdrag.id and claimed_by = granskat_uppdrag.claimed_by and status = 'running';
      if not found then
        raise exception 'acceptansprov 4: provworkerns kvittens tappade sin claim';
      end if;
      -- Låt ägarens ordinarie kravväg ändra B efter 143. Återställ
      -- enbart detta sidoprov före jämförelsen med den aktuella leveransen.
      select * into strict leverans from public.zeus_projekt_kravbindning
        where id = bygge.levererad_kravbindning and task_id = granskat_uppdrag.id;
      begin
        perform set_config('request.jwt.claims', current_setting('zeus.acceptansprov4_agare'), true);
        nya_krav := public.zeus_projekt_satt_produktkrav(b,
          '["Visa morgondagens timmar i det valda elområdet."]', '[]', '[]', 'agaren');
        if (nya_krav->>'ny')::boolean is distinct from true
           or (nya_krav->>'version')::integer is distinct from leverans.kravversion + 1
           or nya_krav->>'sha256' is not distinct from leverans.kravhash
           or (select levererad_kravbindning from public.zeus_projektbyggen where project_id = b)
                is distinct from leverans.id then
          raise exception 'acceptansprov 4: kravbytet gav inte en ny version ovanpå samma 143-kvitto';
        end if;
        perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
        legacy_id := public.zeus_projekt_uppdrag(b, 'marknad');
        ko_efter_kravbyte := legacy_id is not null;
        if (select count(*) from public.agent_tasks where projekt_id = b and projekt_typ = 'marknad')
              <> ko_efter_kravbyte::integer
           or (ko_efter_kravbyte and not exists (
             select from public.agent_tasks where id = legacy_id and projekt_id = b
               and projekt_typ = 'marknad' and status = 'pending' and source = 'projekt'
               and kravversion = (nya_krav->>'version')::integer and kravhash = nya_krav->>'sha256')) then
          raise exception 'acceptansprov 4: köns svar och den sparade kravversionen stämmer inte';
        end if;
        raise exception using errcode = 'PZ005', message = 'återställ kravbytet och eventuell köpost';
      exception when sqlstate 'PZ005' then
        null;
      end;
      if (public.zeus_projekt_krav_senaste(b)).sha256 is distinct from leverans.kravhash
         or exists (select from public.agent_tasks where projekt_id = b and projekt_typ = 'marknad') then
        raise exception 'acceptansprov 4: kravbytet eller en köpost blev kvar';
      end if;
      legacy_id := public.zeus_projekt_uppdrag(b, 'marknad');
      legacy_efter_kvitterad_worker := exists (select 1 from public.agent_tasks
        where id = legacy_id and projekt_id = b and source = 'projekt'
          and projekt_typ = 'marknad' and status = 'pending' and budget_sek > 0);
      if not legacy_efter_kvitterad_worker or public.zeus_projekt_uppdrag(b, 'marknad') is not null then
        raise exception 'acceptansprov 4: legacy kön kunde inte skapa exakt ett uppdrag efter verifieringsworkerns kvittens';
      end if;
    end if;

    vecka := public.zeus_projektrapport_veckan();
    select exists (
      select 1 from public.agent_reports r, public.board_projects p
       where r.path = vecka and p.id = b and position('## ' || p.name || ' (' in r.content) > 0
    ) into rapport_observerad;
    if not rapport_observerad then
      raise exception 'acceptansprov 4: den ordinarie veckorapporten hittade inte B';
    end if;
    raise exception using errcode = 'PZ004', message = 'återställ passiva sidoprov';
  exception when sqlstate 'PZ004' then
    null;
  end;

  if public.zeus_projekt_mandat_tillater(b, 'organiskt')
     or exists (select 1 from public.agent_tasks where projekt_id = b and projekt_typ = 'marknad')
     or exists (select 1 from public.agent_reports where path = vecka)
     or (granskat_uppdrag.id is not null and
         (select status from public.agent_tasks where id = granskat_uppdrag.id) is distinct from granskat_uppdrag.status)
     or (select count(*) from public.zeus_agarbeslut where project_id = b and status = 'vantar') <> agarko then
    raise exception 'acceptansprov 4: observationen lämnade en ny aktivitet eller ägarfråga';
  end if;
  raise notice 'Acceptansprov 4 observation: %', jsonb_build_object(
    'fas', p_fas, 'pilot', pilot.lage, 'byggstatus', bygge.status, 'verifierad_kravbindning', bygge.levererad_kravbindning,
    'publicera', true, 'organiskt_i_ordinarie_fixtur', false, 'aktiva_ordinarie_uppdrag', aktiv_uppdrag,
    'legacy_kan_koa_med_giltigt_organiskt_fixturmandat', legacy_uppdrag, 'legacy_cron_redo', exekverare_finns,
    'aktivt_verifieringsuppdrag', granskat_uppdrag.id, 'aktivt_verifieringsuppdrag_status', granskat_uppdrag.status,
    'legacy_med_giltigt_fixturmandat_efter_worker_kvittens', legacy_efter_kvitterad_worker,
    'verifierad_kravversion', leverans.kravversion, 'ny_kravversion_i_sidoprov', nya_krav->'version',
    'legacy_ko_efter_kravbyte_fore_ny_143', ko_efter_kravbyte,
    'veckorapport_hittar_projekt', rapport_observerad, '091_sidvisningar', besoksgraf.sidvisningar,
    'tekniska_provbesok', provbesok, 'verifierat_kundutfall', null, 'vantar_pa_agaren', agarko);
end
$prov$;
