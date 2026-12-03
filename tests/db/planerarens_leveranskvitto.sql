-- 400:s fixturhjälpare är laddade i samma session. Git, CI och HTTP är provdata.
-- Timspärren är konfigurerbar. Provet låter nästa planeringsomgång ske direkt.
update zeus_installningar set varde='0' where nyckel='bygge.nasta_plan_min_timmar';

create temporary table kvittofall (
  namn text primary key, fakta jsonb, brist text, projekt uuid, order_id uuid, arende_id uuid
);
insert into kvittofall (namn,fakta,brist) values
  ('vatten', '{"mall":true}', 'sidan är projektmallens orörda sida'),
  ('annat', '{"http_status":503}', 'adressen svarade 503, inte 200'),
  ('avslutat', '{"http_status":404}', 'adressen svarade 404, inte 200');

do $ordrar$
declare
  fall kvittofall;
  pid uuid;
  ord uuid;
  del jsonb := '[{"nr":1,"titel":"Internt skelett","mal":"Bygg tre lokala platshållarkort.",
    "klart_nar":["Tre kort visar saknad mätning"],"sokvagar":["site/*"],"uppskattad_sek":70}]';
begin
  for fall in select * from kvittofall loop
    pid := pg_temp.projekt('Planeringsprov ' || fall.namn,
      '["Visa källa vid varje badplats","Visa mättid per badplats","Visa besked vid saknad mätning"]', del, 500);
    ord := zeus_byggorder_nasta(pid);
    perform set_config('zeus.byggorder_fn','1',true);
    update zeus_byggorder set status='granskas', head_sha=repeat('ab',20), pr_nummer=7 where id=ord;
    perform set_config('zeus.byggorder_fn','',true);
    perform zeus_byggorder_granskad(ord,true,'Godkänd intern prototyp med tre platshållarkort.');
    if not exists (select from zeus_byggorder o join zeus_byggplaner p on p.id=o.plan_id
                    where o.id=ord and o.status='godkand' and p.status='klar') then
      raise exception 'Fixturen avslutade inte planen och ordern för %', fall.namn;
    end if;
    update kvittofall set projekt=pid, order_id=ord where namn=fall.namn;
  end loop;
end $ordrar$;

do $kvitton$
declare
  fall kvittofall;
  arende uuid;
  kvitto jsonb;
begin
  for fall in select * from kvittofall loop
    kvitto := pg_temp.leverera(fall.order_id, pg_temp.fakta(fall.fakta));
    arende := (zeus_projekt_leveranskvitto_arende_400(fall.order_id)->>'arende')::uuid;
    if kvitto->>'status' is distinct from 'ofullstandig' or not exists
       (select from zeus_arende where id=arende and project_id=fall.projekt and order_id=fall.order_id
         and status='oppen' and kalla='leveranskvitto' and underlag->'brister' ? fall.brist) then
      raise exception 'Fixturen saknar det öppna kvittoärendet med väntad brist för %', fall.namn;
    end if;
    if fall.namn='avslutat' then
      perform zeus_arende_uppdatera(arende,'lost','Åtgärdat i provet.');
      if (select status from zeus_arende where id=arende) is distinct from 'lost' then
        raise exception 'Fixturen avslutade inte ärendet';
      end if;
    end if;
    update kvittofall set arende_id=arende where namn=fall.namn;
  end loop;
end $kvitton$;

-- Separata transaktionstider låter oss kontrollera den sparade följden order, kvitto, uppdrag.
begin;
\if :{?plan400_motprov}
  create temporary table planprov_transaktion() on commit drop;
  \i /tmp/plan400-motprov.sql
  select from planprov_transaktion limit 0;
\endif
do $uppfoljning$
declare
  eget kvittofall;
  annat kvittofall;
  uppdrag uuid;
  mal text;
begin
  for eget in select * from kvittofall order by namn desc loop
    uppdrag := zeus_nasta_plan_lagg(eget.projekt,'planera');
    if uppdrag is null then
      raise exception 'Planeringen startade inte för % (%)', eget.namn, zeus_nasta_plan_hinder(eget.projekt);
    end if;
    select t.goal into strict mal from agent_tasks t join agent_events e on e.task_id=t.id
      join zeus_byggorder o on o.id=eget.order_id
      join zeus_arende a on a.id=eget.arende_id
      join zeus_projekt_leveranskvitton k on k.order_id=o.id
     where o.uppdaterad_at < k.webblasarprov_at and k.webblasarprov_at < t.created_at
       and a.senast_sedd_at < t.created_at and t.id=uppdrag
       and e.event_type='byggplan_planering' and e.data->>'uppfoljning'='true'
       and e.data->>'project_id'=eget.projekt::text and e.data->>'foregaende_plan'=o.plan_id::text;

    if strpos(mal,'Godkänd intern prototyp')=0 then
      raise exception 'Nästa uppdrag för % saknar den interna orderns godkännande', eget.namn;
    end if;
    for annat in select * from kvittofall where projekt<>eget.projekt loop
      if strpos(mal,annat.arende_id::text)>0 or strpos(mal,annat.order_id::text)>0
         or strpos(mal,annat.brist)>0 then
        raise exception 'Nästa uppdrag för % visar ett annat projekts kvittofel', eget.namn;
      end if;
    end loop;
    if eget.namn='avslutat' then
      if strpos(mal,eget.brist)>0 or strpos(mal,eget.arende_id::text)>0 then
        raise exception 'Nästa uppdrag visar det redan lösta ärendet';
      end if;
    elsif strpos(mal,eget.arende_id::text)=0 or strpos(mal,eget.order_id::text)=0
       or strpos(mal,eget.brist)=0 then
      raise exception 'PLAN400: nästa uppdrag för % saknar öppet ärende-id, order-id eller exakt brist', eget.namn;
    end if;
  end loop;
end $uppfoljning$;
select 'OK: sparade uppföljningsuppdrag för två öppna kvitton och ett löst, utan korsprojekt';
rollback;
