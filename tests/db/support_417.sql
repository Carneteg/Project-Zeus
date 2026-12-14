-- 417: supportens beteende i en transaktion som rullas tillbaka (tests/db/support_417.sh, kastbar kopia).
-- Två projekt: Elpris (aktiv) och Paus (pausat). Modellsvaren är fixturer; kön, rollernas väg, rådslaget, ägarkortet,
-- ärendena och roll-loggen är riktiga databasvägar. Varje prov ger en rad "nr | text | t"; skriptet räknar raderna.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_support417_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '417 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto', 'qa.automatisk');
update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = 'true' where nyckel in ('radslag.pa', 'support.pa');
create temp table prov417(nr int primary key, text text not null, ok boolean not null) on commit drop;

create function pg_temp.projekt(p_id uuid, p_namn text, p_status text) returns uuid
language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-support417-' || right(p_id::text, 2), p_namn || ': visa dagens elpris.', p_status, 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  return p_id;
end $$;

create function pg_temp.svara(p_task uuid, p_json text) returns void language plpgsql as $$
begin
  update agent_tasks set status = 'running', started_at = now() where id = p_task;
  update agent_tasks set status = 'completed', completed_at = now(), result = E'Klart.\n```json\n' || p_json || E'\n```' where id = p_task;
end $$;

create function pg_temp.agent(p_klass text, p_svar text) returns text language sql as $$
  select jsonb_build_object('klass', p_klass, 'svar', p_svar, 'intern_atgard', 'Ingen', 'eskalering', 'ingen')::text
$$;

create function pg_temp.agaren_svarar(p_kort uuid, p_svar text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  perform zeus_agarbeslut_svara(p_kort, p_svar, null);
  perform set_config('request.jwt.claims', '', true);
end $$;

create function pg_temp.ta_emot(p uuid, p_ref text, p_fraga text) returns uuid language sql as $$
  select (zeus_support_ta_emot(p, p_ref, p_fraga, true) ->> 'support_id')::uuid
$$;

do $prov$
declare
  p uuid := '41400000-0000-4000-8000-000000000001';
  pp uuid := '41400000-0000-4000-8000-000000000002';
  s zeus_support_arende;
  r jsonb;
  id1 uuid; id2 uuid; id3 uuid; id4 uuid; id5 uuid; id6 uuid; id7 uuid; id8 uuid;
  n int;
begin
  perform pg_temp.projekt(p, 'Elpris 417', 'aktiv');
  perform pg_temp.projekt(pp, 'Paus 417', 'pausad');

  -- 1. Mottagningen: kvitto, ärende, supportagentens uppdrag med rollens huvud och rollpaketet ordagrant.
  r := zeus_support_ta_emot(p, 'test-1', 'Varför saknas priset klockan 23?', true);
  id1 := (r ->> 'support_id')::uuid;
  select * into s from zeus_support_arende where id = id1;
  insert into prov417 values (1, 'En testpersons fråga ger ett kvitto, ett ärende i klassas och ett supportagentuppdrag (skriva) med rollens huvud, rollpaketet ordagrant och frågan som data',
    r ->> 'kvitto' like 'Tack!%' and s.status = 'klassas' and s.testperson
    and (select goal from agent_tasks where id = s.agent_task) like '[TEXTLÄGE] [KLASS:skriva] [ROLL:supportagent ' || p || '] Rollpaket (styrkontrakt, sha256 %'
    and (select goal from agent_tasks where id = s.agent_task) like '%# Supportagent — rollpaket v0.2%Varför saknas priset klockan 23?%');

  -- 2. En fråga (klass fraga) går till supportchefen; GODKANN ger klar med utkastet och två rader i roll-loggen.
  perform pg_temp.svara(s.agent_task, pg_temp.agent('fraga', 'Priserna för i morgon publiceras efter klockan 13.'));
  select * into s from zeus_support_arende where id = id1;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"GODKANN","motivering":"Sant enligt kraven."}');
  insert into prov417 values (2, 'Klass fraga väcker supportchefen (granska); GODKANN ger klar med utkastet som slutligt svar och rader i roll-loggen för supportagent och supportchef',
    (select goal from agent_tasks where id = s.chef_task) like '[TEXTLÄGE] [KLASS:granska] [ROLL:supportchef ' || p || '] %'
    and (select status || ':' || slutligt_svar from zeus_support_arende where id = id1) = 'klar:Priserna för i morgon publiceras efter klockan 13.'
    and exists (select 1 from zeus_rollhandelse h where h.projekt_id = p and h.roll = 'supportagent')
    and exists (select 1 from zeus_rollhandelse h where h.projekt_id = p and h.roll = 'supportchef' and h.status = 'klar'));

  -- 3. ANDRA ger chefens text; önskemål ger en rad hos pm.
  id2 := pg_temp.ta_emot(p, 'test-2', 'Kan ni visa priset i kronor?');
  select * into s from zeus_support_arende where id = id2;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('onskemal', 'Tack för förslaget, vi tar med det.'));
  select * into s from zeus_support_arende where id = id2;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"ANDRA","text":"Tack för förslaget!","motivering":"Lova inget."}');
  insert into prov417 values (3, 'ANDRA ger chefens text som slutligt svar; ett önskemål ger en planerad rad hos pm',
    (select status || ':' || slutligt_svar || ':' || utlatande from zeus_support_arende where id = id2) = 'klar:Tack för förslaget!:ANDRA'
    and exists (select 1 from zeus_rollhandelse h where h.projekt_id = p and h.roll = 'pm' and h.status = 'planerad'));

  -- 4. Pengar går direkt till Tobias (ingen chef); nej stänger.
  id3 := pg_temp.ta_emot(p, 'test-3', 'Jag vill ha pengarna tillbaka.');
  select * into s from zeus_support_arende where id = id3;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('pengar', 'Tjänsten är gratis och tar inte betalt.'));
  select * into s from zeus_support_arende where id = id3;
  insert into prov417 values (4, 'Klass pengar ger ett ägarkort (pengar_ut, bunt support:<id>, klass affar) utan supportchef; Tobias nej lämnar frågan till projekt-vd utan svar',
    s.status = 'agare' and s.chef_task is null
    and exists (select 1 from zeus_agarbeslut b where b.id = s.agarbeslut_id and b.kategori = 'pengar_ut' and b.status = 'vantar'
                  and b.bunt = 'support:' || id3 and b.project_id = p)
    and zeus_agarko_prefix_404('support:' || id3) = 'support');
  perform pg_temp.agaren_svarar(s.agarbeslut_id, 'nej');
  if (select x.status || ':' || coalesce(x.slutligt_svar, '-') || ':' || a.signatur || ':' || a.project_id::text
        from zeus_support_arende x join zeus_arende a on a.id = x.arende_id where x.id = id3)
     is distinct from 'projektvd:-:support:projektvd:' || id3 || ':' || p then
    raise exception 'nej lämnade inte pengarärendet till projekt-vd';
  end if;

  -- 5. Juridik går också till Tobias; ja ger klar med utkastet.
  id4 := pg_temp.ta_emot(p, 'test-4', 'Får ni visa elpriset utan avtal med börsen?');
  select * into s from zeus_support_arende where id = id4;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('juridik', 'Jag tar reda på det.'));
  select * into s from zeus_support_arende where id = id4;
  perform pg_temp.agaren_svarar(s.agarbeslut_id, 'ja');
  insert into prov417 values (5, 'Klass juridik ger ett ägarkort med kategorin juridik; ja ger klar med utkastet',
    (select kategori from zeus_agarbeslut where id = s.agarbeslut_id) = 'juridik'
    and (select status || ':' || slutligt_svar from zeus_support_arende where id = id4) = 'klar:Jag tar reda på det.');

  -- 6. Bugg: godkänt svar, ärende hos zeus (kalla support); ett stängt ärende räcker inte för klar (releasebevis saknas).
  id5 := pg_temp.ta_emot(p, 'test-5', 'Sidan visar fel timme för priset.');
  select * into s from zeus_support_arende where id = id5;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('bugg', 'Tack, vi tittar på det.'));
  select * into s from zeus_support_arende where id = id5;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"GODKANN","motivering":"Lovar inget datum."}');
  select * into s from zeus_support_arende where id = id5;
  n := (select case when s.status = 'bugg' and s.slutligt_svar = 'Tack, vi tittar på det.' then 1 else 0 end);
  update zeus_arende set status = 'lost', stangd_at = now(), utfall = 'Rättad i prov 417.' where id = s.arende_id;
  insert into prov417 values (6, 'En godkänd bugg ger status bugg och ett ärende hos zeus (kalla support, signatur support:bugg:<id>); när ärendet stängs står supportärendet kvar i bugg och väntar på en verifierad kundrelease',
    n = 1 and exists (select 1 from zeus_arende a where a.id = s.arende_id and a.ansvarig = 'zeus' and a.signatur = 'support:bugg:' || id5)
    and (select status || ':' || hinder from zeus_support_arende where id = id5) = 'bugg:Support inväntar verifierad rättning på exakt kundrelease');

  -- 7. STOPPA startar rådslaget (kategori support); enigt A1 ger klar med utkastet.
  id6 := pg_temp.ta_emot(p, 'test-6', 'Varför är priset så högt i dag?');
  select * into s from zeus_support_arende where id = id6;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('fraga', 'Priset följer elbörsen.'));
  select * into s from zeus_support_arende where id = id6;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"STOPPA","motivering":"Svaret saknar källa i kraven."}');
  select * into s from zeus_support_arende where id = id6;
  n := (select case when s.status = 'radslag' and exists (select 1 from zeus_radslag x where x.id = s.radslag_id
          and x.kalla = 'support' and x.handling is null and x.kategori = 'support'
          and x.alternativ -> 0 ->> 'text' = 'Svara med utkastet: Priset följer elbörsen.') then 1 else 0 end);
  perform pg_temp.svara((select task_a from zeus_radslag where id = s.radslag_id), '{"val":"A1","motivering":"Elbörsen är källan i kraven."}');
  perform pg_temp.svara((select task_b from zeus_radslag where id = s.radslag_id), '{"val":"A1","motivering":"Svaret är sant och kort."}');
  insert into prov417 values (7, 'STOPPA startar rådslaget (kategori support, ingen handling, A1 = utkastet); enigt A1 inom mandatet ger klar med utkastet',
    n = 1 and (select status || ':' || slutligt_svar from zeus_support_arende where id = id6) = 'klar:Priset följer elbörsen.');

  -- 8. STOPPA och oeniga rådgivare: kortet går till Tobias; nej (linje B, inget svar) stänger.
  id7 := pg_temp.ta_emot(p, 'test-7', 'Är elpriset inklusive moms?');
  select * into s from zeus_support_arende where id = id7;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('fraga', 'Ja, priset visas inklusive moms.'));
  select * into s from zeus_support_arende where id = id7;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"STOPPA","motivering":"Kraven säger inget om moms."}');
  select * into s from zeus_support_arende where id = id7;
  perform pg_temp.svara((select task_a from zeus_radslag where id = s.radslag_id), '{"val":"A1","motivering":"Sidan visar priset med moms."}');
  perform pg_temp.svara((select task_b from zeus_radslag where id = s.radslag_id), '{"val":"A2","motivering":"Kraven saknar uppgiften om moms."}');
  n := (select case when x.status = 'agare' then 1 else 0 end from zeus_radslag x where x.id = s.radslag_id);
  perform pg_temp.agaren_svarar((select agarbeslut_id from zeus_radslag where id = s.radslag_id), 'nej');
  insert into prov417 values (8, 'STOPPA med oeniga rådgivare ger Tobias kort; nej (linje B, A2) ger inget svar och ett öppet ärende hos samma projekts projekt-vd (kalla support, signatur support:projektvd:<id>); supportärendet väntar synligt i projektvd',
    n = 1 and exists (select 1 from zeus_support_arende x join zeus_arende a on a.id = x.arende_id
                       where x.id = id7 and x.status = 'projektvd' and x.slutligt_svar is null
                         and x.hinder like 'rådslaget gav inget svar (avgjord, A2)%väntar på projekt-vd:s kvittens'
                         and a.status = 'oppen' and a.kalla = 'support' and a.ansvarig = 'zeus' and a.project_id = p
                         and a.signatur = 'support:projektvd:' || id7 and a.underlag ->> 'support_id' = id7::text));

  -- 15. En omkörning ger samma ärende och ingen dubblett; inget skickas till testpersonen.
  select * into s from zeus_support_arende where id = id7;
  r := jsonb_build_object('fore', (select count(*) from zeus_arende where kalla = 'support' and signatur = 'support:projektvd:' || id7),
                          'uppdrag', (select count(*) from agent_tasks));
  insert into prov417 values (15, 'En omkörning av överlämningen till projekt-vd ger samma ärende, ingen dubblett, inga nya uppdrag och inget svar till testpersonen; rådslagets trigger på nytt rör inget',
    zeus_support_till_projektvd_417(id7, 'omkörning') = s.arende_id
    and (select count(*) from zeus_arende where kalla = 'support' and signatur = 'support:projektvd:' || id7) = 1
    and (r ->> 'fore')::int = 1 and (select count(*) from agent_tasks) = (r ->> 'uppdrag')::int
    and (select slutligt_svar is null and status = 'projektvd' from zeus_support_arende where id = id7));

  -- 16. Kvittensen: bara samma projekts ärende räknas. Flyttas ärendet till ett annat projekt stängs supportärendet inte.
  update zeus_arende set project_id = pp where id = s.arende_id;
  update zeus_arende set status = 'stangd', stangd_at = now(), utfall = 'Fel projekt.' where id = s.arende_id;
  n := (select case when x.status = 'projektvd' then 1 else 0 end from zeus_support_arende x where x.id = id7);
  update zeus_arende set status = 'oppen', stangd_at = null, utfall = null, project_id = p where id = s.arende_id;
  update zeus_arende set status = 'stangd', stangd_at = now(), utfall = 'Projekt-vd tog frågan.' where id = s.arende_id;
  insert into prov417 values (16, 'Ett annat projekts ärende kvitterar aldrig; när samma projekts projekt-vd stänger ärendet stängs supportärendet utan svar med kvittensen som hinder',
    n = 1 and (select status || ':' || coalesce(slutligt_svar, '-') || ':' || hinder from zeus_support_arende where id = id7)
              = 'stangd:-:projekt-vd kvitterade (stangd: Projekt-vd tog frågan.)');

  -- 9. Ett svar som inte följer formen (för långt, okänd klass) ger hinder; inget skickas.
  id8 := pg_temp.ta_emot(p, 'test-8', 'Hur ofta uppdateras priset?');
  select * into s from zeus_support_arende where id = id8;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('fraga', repeat('ord ', 61)));
  insert into prov417 values (9, 'Ett utkast på 61 ord nekas: hinder, ingen chef, inget slutligt svar',
    (select status || ':' || coalesce(chef_task::text, '-') || ':' || coalesce(slutligt_svar, '-') from zeus_support_arende where id = id8) = 'hinder:-:-');

  -- 10. Verkliga kunder och personuppgifter tas inte emot.
  n := 0;
  begin perform zeus_support_ta_emot(p, 'kund-1', 'Varför saknas priset?', false);
  exception when others then if sqlerrm like 'zeus_spärr: 417: bara testpersoner%' then n := n + 1; end if; end;
  begin perform zeus_support_ta_emot(p, 'test-9', 'Svara mig på anna.svensson@example.se', true);
  exception when others then if sqlerrm like '%zeus_support_arende_fraga_check%' then n := n + 1; end if; end;
  begin perform zeus_support_ta_emot(p, 'test-9', 'Ring 0701234567 tack', true);
  exception when others then if sqlerrm like '%zeus_support_arende_fraga_check%' then n := n + 1; end if; end;
  begin perform zeus_support_ta_emot(p, 'Anna Svensson', 'Varför saknas priset?', true);
  exception when others then if sqlerrm like '%zeus_support_arende_kund_ref_check%' then n := n + 1; end if; end;
  insert into prov417 values (10, 'En verklig kund, en e-postadress, ett mobilnummer och ett namn som kundreferens nekas',
    n = 4 and (select count(*) from zeus_support_arende where kund_ref in ('kund-1', 'test-9')) = 0);

  -- 11. Pausat projekt och support.pa av; ett datum i frågan är inget telefonnummer.
  n := 0;
  begin perform zeus_support_ta_emot(pp, 'test-1', 'Varför saknas priset?', true);
  exception when others then if sqlerrm = 'zeus_spärr: 417: projektet är inte aktivt' then n := n + 1; end if; end;
  update zeus_installningar set varde = 'false' where nyckel = 'support.pa';
  id8 := pg_temp.ta_emot(p, 'test-10', 'Priset 2026-12-05 kl 23 saknas, varför?');
  update zeus_installningar set varde = 'true' where nyckel = 'support.pa';
  insert into prov417 values (11, 'Ett pausat projekt nekas; med support.pa false tas frågan emot men ingen roll väcks (hinder); ett datum i frågan godtas',
    n = 1 and (select status || ':' || hinder || ':' || coalesce(agent_task::text, '-') from zeus_support_arende where id = id8) = 'hinder:support.pa är av:-');

  -- 12. Rättigheterna och spärren.
  n := 0;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  begin perform zeus_support_ta_emot(p, 'test-1', 'Varför saknas priset?', true);
  exception when others then if sqlerrm = 'zeus_spärr: 417: bara Zeus tar emot en kundfråga' then n := n + 1; end if; end;
  perform set_config('request.jwt.claims', '', true);
  begin update zeus_support_arende set slutligt_svar = 'Vi lovar återbetalning.' where id = id3;
  exception when others then if sqlerrm like 'zeus_spärr: 417: ett supportärende skrivs bara%' then n := n + 1; end if; end;
  insert into prov417 values (12, 'Ägaren nekas mottagningen (bara Zeus), ett supportärende ändras inte utanför funktionerna; API-rollerna saknar exekveringsrätt',
    n = 2 and not has_function_privilege('anon', 'public.zeus_support_ta_emot(uuid,text,text,boolean)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_support_ta_emot(uuid,text,text,boolean)', 'execute')
    and has_function_privilege('service_role', 'public.zeus_support_ta_emot(uuid,text,text,boolean)', 'execute'));

  -- 13. Ett falskt supportuppdrag (inte lagt av supporten) och ett uppdrag för fel projekt ändrar inget.
  insert into agent_tasks (id, goal, workspace_id)
  values ('41400000-0000-4000-8000-0000000000b1', '[TEXTLÄGE] [KLASS:skriva] [ROLL:supportagent ' || p || '] Falsk.',
          (select id from zeus_workspaces where slug = 'zeus'));
  perform pg_temp.svara('41400000-0000-4000-8000-0000000000b1', pg_temp.agent('fraga', 'Falskt svar.'));
  insert into prov417 values (13, 'Ett falskt supportagentuppdrag ger bara support_fel och ändrar inget supportärende',
    exists (select 1 from agent_events e where e.task_id = '41400000-0000-4000-8000-0000000000b1' and e.event_type = 'support_fel')
    and not exists (select 1 from zeus_support_arende where slutligt_svar = 'Falskt svar.' or utkast = 'Falskt svar.'));

  -- 14. Driftens värden (tak 25 kr/projekt/dygn, standardbudget 10 kr) med två frågor samtidigt: den andra frågans
  --     väntande uppdrag binder 10 kr, så rådslaget (två uppdrag, 20 kr) ryms inte efter chefens STOPPA och står som
  --     hinder; svepet startar det när taket räcker. Chefen som stoppades av support.pa väcks av svepet när support.pa
  --     slås på igen.
  perform pg_temp.projekt('41400000-0000-4000-8000-000000000003', 'Drift 417', 'aktiv');
  update zeus_installningar set varde = '25' where nyckel = 'roller.kr_per_dygn';
  update zeus_installningar set varde = '10' where nyckel = 'uppdrag.standardbudget_sek';
  id1 := pg_temp.ta_emot('41400000-0000-4000-8000-000000000003', 'test-14', 'Varför visas inget pris efter midnatt?');
  id3 := pg_temp.ta_emot('41400000-0000-4000-8000-000000000003', 'test-16', 'Varför är priset högre i dag?');
  select * into s from zeus_support_arende where id = id1;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('fraga', 'Priset för nästa dygn visas från midnatt.'));
  select * into s from zeus_support_arende where id = id1;
  perform pg_temp.svara(s.chef_task, '{"utlatande":"STOPPA","motivering":"Osäkert om midnatt stämmer."}');
  select * into s from zeus_support_arende where id = id1;
  n := case when s.status = 'hinder' and s.utlatande = 'STOPPA' and s.radslag_id is null
                 and s.hinder like 'rådslaget startade inte:%'
                 and (select status from zeus_support_arende where id = id3) = 'klassas' then 1 else 0 end;
  update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
  id2 := pg_temp.ta_emot('41400000-0000-4000-8000-000000000003', 'test-15', 'Kan jag se priset för elområde 3?');
  update zeus_installningar set varde = 'false' where nyckel = 'support.pa';
  select * into s from zeus_support_arende where id = id2;
  perform pg_temp.svara(s.agent_task, pg_temp.agent('fraga', 'Ja, välj elområde 3 i listan.'));
  n := n + case when (select status || ':' || klass || ':' || coalesce(chef_task::text, '-') from zeus_support_arende where id = id2)
                     = 'hinder:fraga:-' then 1 else 0 end;
  update zeus_installningar set varde = 'true' where nyckel = 'support.pa';
  perform zeus_support_svep_417();
  insert into prov417 values (14, 'Med driftens tak och budget och en andra fråga i kö stoppas rådslaget efter chefens STOPPA och står som hinder; svepet startar rådslaget (med chefens motivering) och väcker chefen som stoppades av support.pa',
    n = 2
    and exists (select 1 from zeus_support_arende x join zeus_radslag rs on rs.id = x.radslag_id
                 where x.id = id1 and x.status = 'radslag' and x.hinder is null
                   and rs.fraga ->> 'beskrivning' like 'Supportchefen stoppade utkastet: Osäkert om midnatt stämmer.%')
    and exists (select 1 from zeus_support_arende x where x.id = id2 and x.status = 'granskas' and x.chef_task is not null
                 and (select goal from agent_tasks where id = x.chef_task) like '%Utkast till kunden: Ja, välj elområde 3 i listan.%'));
end $prov$;

select nr, text, ok from prov417 order by nr;
rollback;
