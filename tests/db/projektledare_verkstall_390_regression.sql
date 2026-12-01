-- Ett tekniskt fel mitt i den riktiga orderkön. Försöket får inte lämna
-- kvar någon order. Högst ett internt ärende även vid upprepad signal.
create function pg_temp.pl390_avbryt_order() returns trigger language plpgsql as $$
begin
  raise exception using errcode = 'P0390', message = 'Isolerat fel i byggorderkön.';
end $$;

do $regression$
declare
  a constant uuid := '39000000-0000-4000-8000-000000000001';
  b constant uuid := '39000000-0000-4000-8000-000000000002';
  tjanst constant text := '{"role":"service_role"}';
  agare constant text := current_setting('zeus.prov390_agare');
  tidigare_commit constant text := repeat('a9', 20);
  k zeus_projekt_produktkrav := zeus_projekt_krav_senaste(b);
  plan uuid;
  planeringsuppdrag uuid;
  uppdrag uuid;
  fraga uuid;
  arende uuid;
  r jsonb;
  delar jsonb := '[
    {"nr":1,"titel":"Ny kontroll av prisperiod","mal":"Visa när prisperioden upphör.","klart_nar":["Prisperioden visas på förstasidan."],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten"},
    {"nr":2,"titel":"Nytt prisdataunderlag","mal":"Visa tidsgräns för publicerad prisdata.","klart_nar":["Prisperioden finns i data."],"sokvagar":["prisperiod.json"],"uppskattad_sek":10,"klass":"koda-liten"}
  ]';
  uppfoljning text := to_char((now() + interval '1 hour') at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"');
begin
  perform set_config('request.jwt.claims', tjanst, true);
  fraga := zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ', 'ovrigt', 'fragat_av', 'claude', 'project_id', a,
    'rubrik', 'Välj kundgrupp för A', 'forklaring', 'En annan kundgrupp ändrar inriktningen.',
    'rekommendation', 'Behåll den godkända kundgruppen.', 'risk', 'Byggandet kan behöva göras om.',
    'alternativ', '["Behåll nuvarande","Välj en ny"]'::jsonb,
    'vid_ja', 'Nuvarande kundgrupp står fast.', 'vid_nej', 'Zeus väntar på besked om annan grupp.', 'kategori', 'riktning'));
  r := zeus_projektledare_steg_390(a);
  if r ->> 'lage' is distinct from 'vantar_agare' or (r ->> 'agarbeslut_id')::uuid is distinct from fraga
     or not exists (select 1 from zeus_agarbeslut where id = fraga and project_id = a
       and beslutsklass = 'affar' and status = 'vantar' and svar is null) then
    raise exception '390: affärsbeslutet måste vänta i ägarens ordinarie kö: %', r;
  end if;

  -- En tidigare verklig leveranskedja representeras av dess minst
  -- nödvändiga sparade rader. Både plan v2 och det gamla kvittot gäller
  -- kravversion 2, men kvittot kan inte bevisa arbete på den nya planen.
  perform pg_temp.pl390_kravbindning(b, tidigare_commit, now() - interval '1 minute');

  planeringsuppdrag := pg_temp.pl390_planeringsuppdrag(b);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, foreslagen_av_task)
  values (b, 2, delar, 20, encode(sha256(convert_to(b || '|2|' || delar, 'UTF8')), 'hex'), 'godkand',
    'Ny godkänd plan och samma kravversion.', now(), planeringsuppdrag) returning id into plan;
  perform set_config('zeus.byggorder_fn', '', true);
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' = 'redo' then r := zeus_projektledare_steg_390(b); end if;
  uppdrag := (r ->> 'task_id')::uuid;
  if r ->> 'lage' is distinct from 'vantar_beslut' or uppdrag is null
     or (r ->> 'plan_id')::uuid is distinct from plan or r ->> 'kravhash' is distinct from k.sha256 then
    raise exception '390: en tidigare leverans med samma kravhash stängde den nya planen: %', r;
  end if;

  update agent_tasks set status = 'completed', completed_at = now(),
    result = E'```json\n' || jsonb_build_object(
      'atgard', 'bestall_byggorder', 'mal', 'Bygg B:s nya godkända del',
      'belagg', jsonb_build_array(jsonb_build_object('kalla', 'byggplan', 'ref', plan)),
      'motivering', 'Planen kan inte avslutas på en annan byggorders kvitto.',
      'kostnad_sek', 10, 'uppfoljning_at', uppfoljning)::text || E'\n```'
  where id = uppdrag;
  create trigger pl390_avbryt_order before insert on zeus_byggorder for each row
    when (new.project_id = '39000000-0000-4000-8000-000000000002') execute function pg_temp.pl390_avbryt_order();
  for forsok in 1..3 loop
    r := zeus_projektledare_steg_390(b);
    if (r ->> 'fel_i_rad')::int is distinct from forsok
       or exists (select 1 from zeus_byggorder where plan_id = plan) then
      raise exception '390: tekniska försök % sparade en ofullständig effekt eller tappade omförsöket: %', forsok, r;
    end if;
    if forsok < 3 then
      update zeus_projektledare_arbete_390 set nasta_at = now() - interval '1 second' where project_id = b;
    end if;
  end loop;
  arende := (r ->> 'arende_id')::uuid;
  r := zeus_projektledare_steg_390(b);
  if r ->> 'lage' is distinct from 'vantar_arende' or (r ->> 'arende_id')::uuid is distinct from arende
     or (select count(*) from zeus_arende where project_id = b and kalla = 'projektledare_fel'
          and status = 'oppen' and ansvarig is not null) <> 1
     or not exists (select 1 from agent_events where event_type = 'projektledare_steg_390'
          and data @> jsonb_build_object('project_id', b, 'plan_id', plan, 'arende_id', arende, 'sqlstate', 'P0390')) then
    raise exception '390: ett bestående köfel ska ha ett deduplicerat, spårbart tekniskt ärende: %', r;
  end if;
  if (zeus_projektledare_steg_390(a) ->> 'agarbeslut_id')::uuid is distinct from fraga then
    raise exception '390: B:s köfel ändrade A:s oberoende ägarbeslut';
  end if;
  drop trigger pl390_avbryt_order on zeus_byggorder;

  perform set_config('request.jwt.claims', agare, true);
  perform zeus_agarbeslut_svara(fraga, 'nej', 'Behåll nu godkänd omfattning.');
  perform set_config('request.jwt.claims', tjanst, true);
  r := zeus_projektledare_steg_390(a);
  if r ->> 'lage' is distinct from 'vantar_beslut' or (r ->> 'task_id')::uuid is null then
    raise exception '390: A återupptog inget arbete efter ägarens svar: %', r;
  end if;
  raise notice '390: äldre slutbevis stängde inte ny plan; tre fel gav ett internt ärende; A fortsatte efter ägarens svar';
end $regression$;
