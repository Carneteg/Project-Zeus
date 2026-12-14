-- 421: en oenighet i rådslaget utanför affärsfrågorna går till samma projekts projekt-vd, i en transaktion som rullas
-- tillbaka (tests/db/radslag_teknik_421.sh, kastbar kopia med 415, 416, 417 och 421). Modellsvaren är fixturer; kön,
-- rådslaget, supporten, ägarkortet och ärendena är riktiga databasvägar. Varje prov ger en rad "nr | text | t".
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_radslag421_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '421 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto', 'qa.automatisk');
update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = 'true' where nyckel in ('radslag.pa', 'support.pa');
create temp table prov421(nr int primary key, text text not null, ok boolean not null) on commit drop;

create function pg_temp.projekt(p_id uuid, p_namn text) returns uuid
language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-radslag421-' || right(p_id::text, 2), p_namn || ': visa dagens elpris.', 'aktiv', 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  return p_id;
end $$;

create function pg_temp.svara(p_task uuid, p_json text) returns void language plpgsql as $$
begin
  update agent_tasks set status = 'running', started_at = now() where id = p_task;
  update agent_tasks set status = 'completed', completed_at = now(), result = E'Klart.\n```json\n' || p_json || E'\n```' where id = p_task;
end $$;

create function pg_temp.val(p_val text, p_mot text) returns text language sql as $$
  select jsonb_build_object('val', p_val, 'motivering', p_mot, 'risk', 'Liten')::text
$$;

-- Startar ett rådslag och låter A och B svara; returnerar rådslagets id.
create function pg_temp.radslag(p uuid, p_kat text, p_ref text, p_handling text, p_a text, p_b text) returns uuid
language plpgsql as $$
declare
  rs zeus_radslag;
  j jsonb;
begin
  -- Starten först i en variabel: i en where-sats körs funktionen en gång per rad.
  j := zeus_radslag_starta(p, p_kat, '{"rubrik":"Vilken cache ska sidan ha?","beskrivning":"Sidan laddar långsamt klockan 13.","underlag":{}}',
                                   '["Cacha en timme", "Cacha till nästa publicering", "Ingen cache"]', 'zeus', p_ref, p_handling);
  select * into rs from zeus_radslag where id = (j ->> 'radslag')::uuid;
  perform pg_temp.svara(rs.task_a, pg_temp.val(p_a, 'A ser att priset ändras en gång per dygn.'));
  perform pg_temp.svara(rs.task_b, pg_temp.val(p_b, 'B vill hålla sidan färsk vid publiceringen.'));
  return rs.id;
end $$;

do $prov$
declare
  p uuid := '42100000-0000-4000-8000-000000000001';
  rs zeus_radslag;
  a zeus_arende;
  s zeus_support_arende;
  id1 uuid; id2 uuid; id3 uuid; id4 uuid; id5 uuid; id6 uuid; id7 uuid;
  kort int;
  n int;
  r jsonb;
begin
  perform pg_temp.projekt(p, 'Elpris 421');
  kort := (select count(*) from zeus_agarbeslut);

  -- 1. Oenig teknikfråga inom mandatet: ofullstandigt, ett ärende hos samma projekts projekt-vd, inget ägarkort.
  id1 := pg_temp.radslag(p, 'teknik', 'prov:1', null, 'A1', 'A2');
  select * into rs from zeus_radslag where id = id1;
  select * into a from zeus_arende where id = rs.arende_id;
  insert into prov421 values (1, 'Oenig teknikfråga inom mandatet ger ofullstandigt utan resultat och ett öppet ärende (zeus, radslag, radslag:<id>) i samma projekt med båda linjerna och motiveringarna; inget ägarkort',
    rs.status = 'ofullstandigt' and rs.resultat is null and rs.agarbeslut_id is null
    and rs.orsaker[cardinality(rs.orsaker)] = 'oeniga: A valde A1, B valde A2'
    and a.status = 'oppen' and a.ansvarig = 'zeus' and a.kalla = 'radslag' and a.signatur = 'radslag:' || id1
    and a.project_id = p and a.rubrik = 'Rådslaget är oenigt (teknik): Vilken cache ska sidan ha?'
    and a.nasta_atgard like 'Projekt-vd avgör frågan inom projektets mandat; det är ingen ägarfråga.%'
    and a.beskrivning like '%Linje A (%): Cacha en timme%A motiverar: A ser att priset%Linje B (%): Cacha till nästa publicering%B motiverar: B vill hålla%'
    and a.underlag ->> 'val_a' = 'A1' and a.underlag ->> 'val_b' = 'A2' and a.underlag ->> 'kategori' = 'teknik'
    and (select count(*) from zeus_agarbeslut) = kort
    and exists (select 1 from agent_events e where e.event_type = 'radslag_avgjort' and e.data ->> 'radslag' = id1::text
                  and e.data ->> 'status' = 'ofullstandigt' and e.data ->> 'arende' = a.id::text));

  -- 2. Samma för innehall och kvalitet: ingen av dem är en affärsfråga.
  id2 := pg_temp.radslag(p, 'innehall', 'prov:2', null, 'A2', 'A3');
  id3 := pg_temp.radslag(p, 'kvalitet', 'prov:3', null, 'A1', 'A3');
  insert into prov421 values (2, 'Oeniga om innehall och kvalitet ger också ofullstandigt med ärende i projektet och inget ägarkort',
    (select count(*) from zeus_radslag x join zeus_arende y on y.id = x.arende_id
      where x.id in (id2, id3) and x.status = 'ofullstandigt' and x.agarbeslut_id is null and y.project_id = p
        and y.rubrik like 'Rådslaget är oenigt (%') = 2
    and (select count(*) from zeus_agarbeslut) = kort);

  -- 3. En oenig affärsfråga (kanal) går som förut till ägaren.
  id4 := pg_temp.radslag(p, 'kanal', 'prov:4', null, 'A1', 'A2');
  select * into rs from zeus_radslag where id = id4;
  insert into prov421 values (3, 'En oenig affärsfråga (kanal) ger som förut ett väntande ägarkort med båda linjerna och inget ärende',
    rs.status = 'agare' and rs.arende_id is null
    and exists (select 1 from zeus_agarbeslut b where b.id = rs.agarbeslut_id and b.status = 'vantar'
                  and b.vid_ja like 'Linje A: Cacha en timme%' and b.vid_nej like 'Linje B: Cacha till nästa%'));

  -- 4. En handling utanför projektledarens rollmandat går till ägaren även när en teknikfråga är oenig.
  id5 := pg_temp.radslag(p, 'teknik', 'prov:5', 'radera_allt', 'A1', 'A2');
  select * into rs from zeus_radslag where id = id5;
  insert into prov421 values (4, 'En oenig teknikfråga med en handling utanför rollmandatet (radera_allt) går till ägaren',
    rs.status = 'agare' and rs.arende_id is null and rs.agarbeslut_id is not null);

  -- 5. Eniga inom mandatet ger som förut enig; ett nekat svar ger som förut ofullstandigt med 416:s ärende.
  id6 := pg_temp.radslag(p, 'teknik', 'prov:6', 'bedom_leverans', 'A3', 'A3');
  id7 := pg_temp.radslag(p, 'teknik', 'prov:7', null, 'A1', 'A9');
  insert into prov421 values (5, 'Eniga inom mandatet ger enig med resultatet; ett ogiltigt svar ger 416:s ärende om två giltiga svar, inte 421:s',
    (select status || ':' || resultat from zeus_radslag where id = id6) = 'enig:A3'
    and (select y.rubrik from zeus_radslag x join zeus_arende y on y.id = x.arende_id where x.id = id7)
        like 'Rådslaget fick inte två giltiga svar:%');

  -- 6. Omkörning: avgörandet igen ändrar inget och ger ingen dubblett.
  n := (select count(*) from zeus_arende where signatur = 'radslag:' || id1);
  r := zeus_radslag_avgor_416(id1);
  insert into prov421 values (6, 'Avgörandet igen på ett avgjort rådslag ändrar inget: ett ärende, samma status, inget kort',
    n = 1 and not (r ->> 'avgjort')::boolean
    and (select count(*) from zeus_arende where signatur = 'radslag:' || id1) = 1
    and (select status from zeus_radslag where id = id1) = 'ofullstandigt'
    and (select count(*) from zeus_agarbeslut) = kort + 2);

  -- 7. Supporten (417): STOPPA och oeniga rådgivare går till samma projekts projekt-vd, inte till Tobias.
  id1 := (zeus_support_ta_emot(p, 'test-421', 'Är elpriset inklusive moms?', true) ->> 'support_id')::uuid;
  select * into s from zeus_support_arende where id = id1;
  perform pg_temp.svara(s.agent_task, jsonb_build_object('klass', 'fraga', 'svar', 'Ja, priset visas inklusive moms.',
                                                         'intern_atgard', 'Ingen', 'eskalering', 'ingen')::text);
  select * into s from zeus_support_arende where id = id1;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"STOPPA","motivering":"Kraven säger inget om moms."}');
  select * into s from zeus_support_arende where id = id1;
  perform pg_temp.svara((select task_a from zeus_radslag where id = s.radslag_id), '{"val":"A1","motivering":"Sidan visar priset med moms."}');
  perform pg_temp.svara((select task_b from zeus_radslag where id = s.radslag_id), '{"val":"A2","motivering":"Kraven saknar uppgiften om moms."}');
  select * into s from zeus_support_arende where id = id1;
  insert into prov421 values (7, 'Support med STOPPA och oeniga rådgivare: rådslaget ofullstandigt utan kort, supportärendet i projektvd med öppet ärende support:projektvd:<id> i samma projekt, inget svar till testpersonen',
    (select status from zeus_radslag where id = s.radslag_id) = 'ofullstandigt'
    and (select agarbeslut_id from zeus_radslag where id = s.radslag_id) is null
    and s.status = 'projektvd' and s.slutligt_svar is null and s.hinder like 'rådslaget gav inget svar (ofullstandigt)%'
    and exists (select 1 from zeus_arende y where y.id = s.arende_id and y.status = 'oppen' and y.project_id = p
                  and y.signatur = 'support:projektvd:' || id1)
    and (select count(*) from zeus_agarbeslut) = kort + 2);

  -- 8. Självtesterna: 421 3/3, 416 6/6, 417 6/6.
  insert into prov421 values (8, 'Självtesterna 421 (3/3), 416 (6/6) och 417 (6/6) är gröna',
    (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_radslag_teknik_421()) = '3/3'
    and (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_radslag_416()) = '6/6'
    and (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_support_417()) = '6/6');
end $prov$;

select nr, text, ok from prov421 order by nr;
rollback;
