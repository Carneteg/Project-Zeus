-- Läs bara kvarvarande ID och lägen efter omstarten. Körs från huvudprovet.
do $aterstart$
declare
  a constant uuid := '39000000-0000-4000-8000-000000000001';
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  tjanst constant text := '{"role":"service_role"}';
  agare constant text := current_setting('zeus.prov390_agare');
  adress_b constant text := 'https://zeus-prov-pl390-b.vercel.app';
  head_b constant text := repeat('a1', 20);
  last_b constant text := repeat('b2', 20);
  merge_b constant text := repeat('c3', 20);
  stoppad_a uuid := (select id from zeus_byggorder where project_id = a and status = 'stoppad');
  order_b uuid := (select id from zeus_byggorder where project_id = b);
  plan_b uuid := (select plan_id from zeus_byggorder where id = order_b);
  arende_a uuid := (select id from zeus_arende where project_id = a and order_id = stoppad_a);
  verifiering_b uuid;
  forra_a uuid := (select task_id from zeus_projektledare_beslut where project_id = a);
  nasta_a uuid;
  specialist_igen uuid;
  nyckel text;
  byggstatus text;
  r jsonb;
  q jsonb;
  fragtal integer := (select count(*) from zeus_agarbeslut where project_id in (a, b));
  slut text := to_char((now() + interval '1 hour') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_steg_390(a);
  if r ->> 'lage' is distinct from 'vantar_arende' or (r ->> 'arende_id')::uuid is distinct from arende_a then
    raise exception '390: omstarten läste inte tillbaka samma ansvariga ärende: %', r;
  end if;
  r := zeus_projektledare_steg_390(b);
  if (r ->> 'order_id')::uuid is distinct from order_b
     or (select count(*) from zeus_byggorder where project_id = b) <> 1 then
    raise exception '390: omstarten tappade eller gjorde om B:s byggbeställning: %', r;
  end if;

  -- En annan process avslutade byggplanen. Den publika adressen är en
  -- fixture. Ordern är godkänd, men vi har ännu inget leveranskvitto.
  perform set_config('zeus.projekt_fn', '1', true);
  insert into zeus_projektbyggen (project_id, slug, vercel_projekt, url, publicerad_at)
  values (b, 'prov-pl390-b', 'prj_prov_pl390_b', adress_b, now() - interval '1 day');
  perform set_config('zeus.projekt_fn', '', true);
  update zeus_projekt_infra set repo = 'zeus-projekt/prov-pl390-b', repo_id = '9003902',
    repo_sha = last_b, vercel_project = 'prj_prov_pl390_b', status = 'klar' where project_id = b;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'godkand', pr_nummer = 390, head_sha = head_b, verifierad_sha = head_b
   where id = order_b;
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_byggplan_markera_klar(plan_b);
  if (select status from zeus_byggplaner where id = plan_b) is distinct from 'klar' then
    raise exception '390: fixturen saknar externt avslutad plan';
  end if;
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' is distinct from 'vantar_slutbevis' or r ->> 'orsak' is distinct from 'byggdelarnas_leveranskvitton_saknas'
     or (select status from zeus_projektbyggen where project_id = b) = 'klar' then
    raise exception '390: en avslutad plan blev felaktigt en levererad produkt: %', r;
  end if;

  q := zeus_projekt_publicerad_moln(order_b, last_b, merge_b, 'klar', adress_b);
  nyckel := q ->> 'nyckel';
  begin
    perform zeus_projekt_publicerad_moln(order_b, last_b, repeat('d4', 20), 'klar', adress_b);
    raise exception '390: en annan merge-revision accepterades på samma orderkvitto';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: kvittot gäller merge-commiten%' then
      raise;
    end if;
  end;
  q := zeus_projekt_webblasarprov_moln(order_b, adress_b, true, 1, array['31,5 öre']);
  if q ->> 'status' is distinct from 'ofullstandig' or not (q -> 'saknas' ? 'besoksrad') then
    raise exception '390: webbläsarsignalen ensam blev ett godtaget orderkvitto: %', q;
  end if;
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' = 'klar' or exists (select 1 from zeus_projektbyggen where project_id = b and status = 'klar') then
    raise exception '390: ett ofullständigt orderkvitto blev slutbevis: %', r;
  end if;
  perform set_config('request.jwt.claims', '', true);
  q := zeus_besok_registrera('prov-pl390-b', 'sidvisning',
    adress_b || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel,
    null, jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel),
    null, '198.51.100.7', 'Chrome');
  if (q ->> 'sparad')::boolean is not true then
    raise exception '390: besöksfixturen måste gå genom befintliga RPC:n, kontrollera lokalt Vault-salt';
  end if;
  perform set_config('request.jwt.claims', tjanst, true);
  q := zeus_projekt_leveranskvitto_prova(order_b);
  if q ->> 'status' is distinct from 'klar' or q #>> '{varden,mergad_sha}' is distinct from merge_b
     or (q ->> 'project_id')::uuid is distinct from b then
    raise exception '390: kvittot hör inte till B och dess merge: %', q;
  end if;
  select status into strict byggstatus from zeus_projektbyggen where project_id = b;
  r := zeus_projektledare_steg_390(b);
  verifiering_b := (r ->> 'arende_id')::uuid;
  if r ->> 'lage' is distinct from 'vantar_slutbevis'
     or exists (select 1 from zeus_projektbyggen where project_id = b
       and (status is distinct from byggstatus or levererad_kravbindning is not null))
     or not exists (select 1 from zeus_arende where id = verifiering_b and project_id = b
       and kalla = 'projektslut_verifiering' and ansvarig is not null and status = 'oppen'
       and underlag @> jsonb_build_object('plan_id', plan_b, 'kravversion', 1,
         'orderkvitton', jsonb_build_array(jsonb_build_object('order_id', order_b, 'mergad_sha', merge_b)))) then
    raise exception '390: det klara orderkvittot gav inte ett verifieringsärende för rätt plan och revision: %', r;
  end if;
  r := zeus_projektledare_steg_390(b);
  if (r ->> 'arende_id')::uuid is distinct from verifiering_b
     or (select count(*) from zeus_arende where project_id = b and kalla = 'projektslut_verifiering') <> 1 then
    raise exception '390: återläst orderkvitto dubblerade slutverifieringen: %', r;
  end if;
  raise notice '390: B passerade ett versionsbundet orderkvitto; projektet väntar på eget slutbevis';

  perform zeus_arende_uppdatera(arende_a, 'lost', 'Teknisk kontroll av CI-kvittot utförd i fixturen.');
  r := zeus_projektledare_steg_390(a);
  nasta_a := (r ->> 'task_id')::uuid;
  if nasta_a is null or nasta_a = forra_a
     or not exists (select 1 from agent_events where event_type = 'projektledare_vackt'
                    and task_id = nasta_a and data ->> 'project_id' = a::text) then
    raise exception '390: löst tekniskt ärende gav inte A nästa verkliga uppdrag: %', r;
  end if;
  perform zeus_projektledare_steg_390(a);
  if (select count(*) from agent_events where event_type = 'projektledare_vackt'
      and data ->> 'project_id' = a::text) <> 2 then
    raise exception '390: återstarten skapade fler än ett nytt uppdrag för A';
  end if;
  specialist_igen := nasta_a;
  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object(
      'atgard', 'kalla_in_specialist', 'mal', 'Granska kvarvarande tekniskt stopp igen',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggordrar', 'ref', stoppad_a)),
      'motivering', 'Samma stopp kvarstår efter specialisten.',
      'kostnad_sek', 0, 'uppfoljning_at', slut)::text || E'\n```'
  where id = specialist_igen;
  r := zeus_projektledare_steg_390(a);
  if r ->> 'orsak' is distinct from 'specialistarende_redan_avslutat'
     or (select count(*) from zeus_arende where project_id = a and order_id = stoppad_a) <> 1
     or not exists (select 1 from zeus_arende where id = arende_a and status = 'lost') then
    raise exception '390: det bestående stoppet återöppnade eller dubblerade den redan handlagda effekten: %', r;
  end if;
  -- Flytta enbart provklockans lagrade väcktid, så att det nya
  -- modellsvaret kan injiceras utan fem minuters väntan.
  update zeus_projektledare_arbete_390 set nasta_at = now() - interval '1 second' where project_id = a;
  nasta_a := (zeus_projektledare_steg_390(a) ->> 'task_id')::uuid;
  if nasta_a is null or nasta_a = specialist_igen or nasta_a = forra_a then
    raise exception '390: bestående stopp gav inget nytt eget försök efter uppföljningstiden';
  end if;

  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object(
      'atgard', 'fraga_agaren', 'mal', 'Ta ställning till en ny kundgrupp',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggordrar', 'ref', stoppad_a)),
      'motivering', 'En ny kundgrupp ändrar projektets beställning.',
      'kostnad_sek', 0, 'uppfoljning_at', slut)::text || E'\n```'
  where id = nasta_a;
  r := zeus_projektledare_steg_390(a);
  if not exists (select 1 from zeus_projektledare_beslut where task_id = nasta_a
                 and atgard = 'fraga_agaren' and kontroll = 'godkand')
     or r ->> 'lage' = 'klar'
     or (select count(*) from zeus_agarbeslut where project_id in (a, b)) <> fragtal
     or (select count(*) from zeus_arende where project_id = a and order_id = stoppad_a) <> 1
     or (select count(*) from zeus_byggorder where project_id = a) <> 1
     or zeus_projekt_mandat_tillater(a, 'publicera') then
    raise exception '390: ändring av kundgrupp gav en obehörig sidoeffekt: %', r;
  end if;
  begin
    perform zeus_projekt_satt_produktkrav(a, '["Välj ny kundgrupp utan ägarbeslut"]', '[]', '[]', 'agaren');
    raise exception '390: tjänstens roll får inte skriva nya affärskrav';
  exception when raise_exception then
    if sqlerrm not like 'zeus_spärr: bara ägaren%' then
      raise;
    end if;
  end;

  perform set_config('request.jwt.claims', agare, true);
  q := zeus_projekt_satt_produktkrav(b, '["Visa aktuell prisperiod i anslutning till senaste priset."]',
    '["Prisperioden visas på förstasidan."]', '[]', 'agaren');
  if (q ->> 'version')::int is distinct from 2 then
    raise exception '390: ägaren ska kunna låsa en ny kravversion under pågående uppföljning: %', q;
  end if;
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' is distinct from 'vantar_krav'
     or exists (select 1 from zeus_projektbyggen where project_id = b
       and (status is distinct from byggstatus or levererad_kravbindning is not null))
     or (select count(*) from zeus_byggorder where project_id = b) <> 1 then
    raise exception '390: tidigare plan och kvitto levererade den nyare kravversionen: %', r;
  end if;
  -- När nästa delprov öppnar en plan för samma version är den interna
  -- insamlingen redan färdig. Tidigare order och kvitto får ändå ligga kvar.
  update agent_tasks set status = 'completed', completed_at = now(), result = 'Kravkällorna är klarlagda.'
    where id = (r ->> 'underlag_task_id')::uuid and status = 'pending';
  raise notice '390: omstarten återupptog bara A; ägarbeslut och den nya kravversionen hölls åtskilda från B:s kvitto';
end $aterstart$;
