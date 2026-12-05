-- 416: rådslagets beteende i en transaktion som rullas tillbaka (tests/db/radslag_416.sh, kastbar kopia).
-- Två projekt: Elpris (aktiv) och Paus (pausat). Modellsvaren är fixturer; kön, rollernas väg, ägarkortet, ärendena och
-- taket är riktiga databasvägar. Varje prov ger en rad "nr | text | t"; skriptet räknar raderna.
\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest.*_radslag416_[0-9]+(_[a-z0-9]+)?$' as lokal \gset
\if :lokal
\else
  \echo '416 kräver en kastbar kopia från provskriptet'
  select 1 / 0;
\endif

begin;
set local statement_timeout = '60s';
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.planera_auto', 'qa.automatisk');
update zeus_installningar set varde = '25' where nyckel in ('roller.kr_per_dygn', 'projektledare.kr_per_dygn');
update zeus_installningar set varde = '5' where nyckel = 'uppdrag.standardbudget_sek';
update zeus_installningar set varde = 'true' where nyckel = 'radslag.pa';
create temp table prov416(nr int primary key, text text not null, ok boolean not null) on commit drop;

create function pg_temp.projekt(p_id uuid, p_namn text, p_status text) returns uuid
language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  perform set_config('request.jwt.claims', agare, true);
  insert into board_projects (id, name, slug, thesis, status, phase)
  values (p_id, p_namn, 'prov-radslag416-' || right(p_id::text, 2), p_namn || ': visa dagens elpris.', p_status, 'Bygge');
  perform set_config('request.jwt.claims', '', true);
  return p_id;
end $$;

create function pg_temp.svara(p_task uuid, p_svar text) returns void language plpgsql as $$
begin
  update agent_tasks set status = 'running', started_at = now() where id = p_task;
  update agent_tasks set status = 'completed', completed_at = now(), result = p_svar where id = p_task;
end $$;

create function pg_temp.val(p_val text) returns text language sql as $$
  select E'Jag väljer så här.\n```json\n{"val":"' || p_val || E'","motivering":"Underlaget talar för detta alternativ.","risk":"Liten"}\n```'
$$;

create function pg_temp.agaren_svarar(p_kort uuid, p_svar text) returns void language plpgsql as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  perform set_config('request.jwt.claims', agare, true);
  perform zeus_agarbeslut_svara(p_kort, p_svar, null);
  perform set_config('request.jwt.claims', '', true);
end $$;

do $prov$
declare
  p uuid := '41300000-0000-4000-8000-000000000001';
  pp uuid := '41300000-0000-4000-8000-000000000002';
  fr jsonb := '{"rubrik":"Hur svarar vi testpersonen?","beskrivning":"Testpersonen frågar varför dagens pris saknas klockan 23.","underlag":{"sida":"/"}}';
  alt jsonb := '["Svara med standardsvaret om publiceringstiden", "Be om en skärmbild först", "Skicka frågan till ägaren"]';
  r jsonb;
  rs zeus_radslag;
  id1 uuid; id2 uuid; id3 uuid; id4 uuid; id5 uuid; id6 uuid; id7 uuid;
  n int;
  goal_a text; goal_b text;
begin
  perform pg_temp.projekt(p, 'Elpris 416', 'aktiv');
  perform pg_temp.projekt(pp, 'Paus 416', 'pausad');

  -- 1. Start: två uppdrag, var sin familj, rollens huvud, rollpaketets sha256, alternativen A1..A3.
  r := zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:1', null);
  id1 := (r ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id1;
  select goal into goal_a from agent_tasks where id = rs.task_a;
  select goal into goal_b from agent_tasks where id = rs.task_b;
  insert into prov416 values (1, 'Ett rådslag lägger två granska-uppdrag med rollens huvud, låsta till de två första familjerna i zeus_routing, med rollpaketets sha256 och alternativen A1-A3',
    (r ->> 'lagt')::boolean and rs.status = 'pagar'
    and rs.familjer = (select array_agg(x.provider order by x.o) from (select provider, min(ordning) o from zeus_routing
                         where klass = 'granska' group by provider order by min(ordning) limit 2) x)
    and goal_a like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag ' || p || '] [FAMILJ:' || rs.familjer[1] || '] Rollpaket (styrkontrakt, sha256 '
                    || encode(sha256(convert_to(zeus_radslag_rollpaket_416(), 'UTF8')), 'hex') || '%'
    and goal_b like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag ' || p || '] [FAMILJ:' || rs.familjer[2] || '] %'
    and goal_a like '%"id": "A3"%'
    and (select count(*) from agent_events e where e.event_type = 'roll_vackt' and e.task_id in (rs.task_a, rs.task_b)
           and e.data -> 'ref' ->> 'radslag_id' = id1::text) = 2
    and (select budget_sek from agent_tasks where id = rs.task_a) is not distinct from (select budget_sek from agent_tasks where id = rs.task_b));

  -- 2. Samma källa och referens medan rådslaget pågår ger samma rådslag och inga nya uppdrag.
  select count(*) into n from agent_tasks where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag %';
  r := zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:1', null);
  insert into prov416 values (2, 'Samma källa och referens medan rådslaget pågår ger samma rådslag och inga nya uppdrag',
    (r ->> 'radslag')::uuid = id1 and not (r ->> 'lagt')::boolean
    and (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag %') = n);

  -- 3. Ett svar räcker inte; eniga inom mandatet ger enig med resultatet och inget kort.
  perform pg_temp.svara(rs.task_a, pg_temp.val('A1'));
  select * into rs from zeus_radslag where id = id1;
  n := (select count(*) from zeus_agarbeslut where bunt like 'radslag:%');
  perform pg_temp.svara(rs.task_b, pg_temp.val('A1'));
  insert into prov416 values (3, 'Ett svar avgör inget; två eniga svar inom mandatet ger enig med resultatet A1, inget ägarkort och händelsen radslag_avgjort',
    rs.status = 'pagar'
    and (select status || ':' || resultat from zeus_radslag where id = id1) = 'enig:A1'
    and (select count(*) from zeus_agarbeslut where bunt like 'radslag:%') = n
    and exists (select 1 from agent_events e where e.event_type = 'radslag_avgjort' and e.data ->> 'radslag' = id1::text
                  and e.data ->> 'status' = 'enig'));

  -- 4. Oeniga: ett ägarkort med båda linjerna, bunt radslag:<id>, klass affar, hos ägaren.
  id2 := (zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:2', null) ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id2;
  perform pg_temp.svara(rs.task_a, pg_temp.val('A1'));
  perform pg_temp.svara(rs.task_b, pg_temp.val('A2'));
  select * into rs from zeus_radslag where id = id2;
  insert into prov416 values (4, 'Oeniga svar ger ett väntande ägarkort med båda linjerna (ja = A, nej = B), bunt radslag:<id>, klassat som affar',
    rs.status = 'agare' and rs.val_a = 'A1' and rs.val_b = 'A2'
    and exists (select 1 from zeus_agarbeslut b where b.id = rs.agarbeslut_id and b.status = 'vantar'
                  and b.bunt = 'radslag:' || id2 and b.vid_ja like 'Linje A: Svara med standardsvaret%'
                  and b.vid_nej like 'Linje B: Be om en skärmbild%' and b.project_id = p
                  and b.forklaring like '%oeniga%' and b.detaljer like '%"svar_b"%')
    and zeus_agarko_prefix_404('radslag:' || id2) = 'radslag');

  -- 14. Medan kortet väntar på ägaren startas inget nytt rådslag för samma källa och referens.
  n := (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag %');
  r := zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:2', null);
  insert into prov416 values (14, 'Ett rådslag som väntar på ägaren dubbleras inte: samma rådslag, inga nya uppdrag, inget nytt kort',
    (r ->> 'radslag')::uuid = id2 and not (r ->> 'lagt')::boolean
    and (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag %') = n
    and (select count(*) from zeus_radslag where kalla = 'support' and ref = 'prov:2') = 1);

  -- 5. Ägarens svar: nej på det oeniga kortet ger linje B.
  perform pg_temp.agaren_svarar(rs.agarbeslut_id, 'nej');
  insert into prov416 values (5, 'Nej på ett oenigt kort ger utfallet avgjord med linje B (A2)',
    (select status || ':' || resultat from zeus_radslag where id = id2) = 'avgjord:A2');

  -- 6. En enig affärsfråga (pris) går ändå till ägaren; ja ger valet, kategorin pengar_in.
  id3 := (zeus_radslag_starta(p, 'pris', fr, alt, 'zeus', 'prov:3', null) ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id3;
  perform pg_temp.svara(rs.task_a, pg_temp.val('A3'));
  perform pg_temp.svara(rs.task_b, pg_temp.val('A3'));
  select * into rs from zeus_radslag where id = id3;
  insert into prov416 values (6, 'En enig affärsfråga (pris) går till ägaren med kategorin pengar_in och ja = valet',
    rs.status = 'agare'
    and exists (select 1 from zeus_agarbeslut b where b.id = rs.agarbeslut_id and b.kategori = 'pengar_in'
                  and b.vid_ja like 'Gör A3:%' and b.forklaring like '%affärsfråga (pris)%'));
  perform pg_temp.agaren_svarar(rs.agarbeslut_id, 'ja');
  if (select status || ':' || resultat from zeus_radslag where id = id3) <> 'avgjord:A3' then
    raise exception 'ja på en enig fråga gav inte A3';
  end if;

  -- 7. En handling utanför projektledarens rollmandat går till ägaren även när rådgivarna är eniga.
  id4 := (zeus_radslag_starta(p, 'teknik', fr, alt, 'zeus', 'prov:4', 'radera_allt') ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id4;
  perform pg_temp.svara(rs.task_a, pg_temp.val('A1'));
  perform pg_temp.svara(rs.task_b, pg_temp.val('A1'));
  id5 := (zeus_radslag_starta(p, 'teknik', fr, alt, 'zeus', 'prov:5', 'bedom_leverans') ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id5;
  perform pg_temp.svara(rs.task_a, pg_temp.val('A2'));
  perform pg_temp.svara(rs.task_b, pg_temp.val('A2'));
  insert into prov416 values (7, 'Eniga om en handling utanför rollmandatet går till ägaren; en handling som projektledaren har (bedom_leverans) blir enig',
    (select status from zeus_radslag where id = id4) = 'agare'
    and (select b.forklaring from zeus_agarbeslut b join zeus_radslag r on r.agarbeslut_id = b.id where r.id = id4) like '%radera_allt ligger utanför mandatet%'
    and (select status || ':' || resultat from zeus_radslag where id = id5) = 'enig:A2');

  -- 8. Ett nekat och ett misslyckat svar: ofullstandigt med båda orsakerna och ett ärende hos zeus; inget kort.
  id6 := (zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:6', null) ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id6;
  perform pg_temp.svara(rs.task_a, E'```json\n{"val":"A7","motivering":"kort"}\n```');
  update agent_tasks set status = 'running', started_at = now() where id = rs.task_b;
  update agent_tasks set status = 'failed', completed_at = now(), error = 'Växeln: las_familjer lämnade ingen kandidat' where id = rs.task_b;
  id7 := (zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:7', null) ->> 'radslag')::uuid;
  select * into rs from zeus_radslag where id = id7;
  perform pg_temp.svara(rs.task_a, pg_temp.val('A1'));
  perform pg_temp.svara(rs.task_b, 'Inget JSON-block alls.');
  select * into rs from zeus_radslag where id = id6;
  insert into prov416 values (8, 'Ett nekat svar (okänt val, kort motivering) och ett misslyckat uppdrag ger ofullstandigt med alla orsaker och ett ärende hos zeus (kalla radslag), inget kort; ett giltigt och ett nekat svar ger också ofullstandigt',
    (select status || ':' || coalesce(resultat, '-') || ':' || cardinality(orsaker) from zeus_radslag where id = id7) = 'ofullstandigt:-:1'
    and rs.status = 'ofullstandigt' and rs.agarbeslut_id is null and cardinality(rs.orsaker) = 3
    and exists (select 1 from zeus_arende a where a.id = rs.arende_id and a.ansvarig = 'zeus' and a.kalla = 'radslag'
                  and a.signatur = 'radslag:' || id6));

  -- 9. Taket: två uppdrag måste rymmas. Projektledarens 16 kr i dag lämnar 9 kr; två à 5 kr ryms inte.
  insert into agent_tasks (id, goal, workspace_id, status, completed_at)
  values ('41300000-0000-4000-8000-0000000000a1', '[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p || '] [KRITISK] Prov 416.',
          (select id from zeus_workspaces where slug = 'zeus'), 'completed', now());
  insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare)
  values ((select id from zeus_workspaces where slug = 'zeus'), '41300000-0000-4000-8000-0000000000a1', 'skriva', 'anthropic',
          'claude-sonnet-5-5', 'reserverad', 16, 'prov');
  select count(*) into n from agent_tasks where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag %';
  r := zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:9', null);
  insert into prov416 values (9, 'Taket gäller båda uppdragen: med projektledarens 16 kr i dag ryms inte två à 5 kr; inget läggs, ingen rad, väntan loggas',
    not (r ->> 'lagt')::boolean and r ->> 'hinder' like 'dygnstaket: två uppdrag à 5 kr ryms inte i 9 kr kvar av 25 kr%'
    and (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag %') = n
    and not exists (select 1 from zeus_radslag where ref = 'prov:9')
    and exists (select 1 from agent_events e where e.event_type = 'radslag_vantar' and e.data ->> 'ref' = 'prov:9'));

  -- 10. Nödstoppet, ett pausat projekt och radslag.pa av lägger inget.
  update zeus_installningar set varde = '100' where nyckel = 'roller.kr_per_dygn';
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  r := zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:10', null);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  insert into prov416 values (10, 'Nödstoppet, ett pausat projekt och radslag.pa false lägger inget rådslag',
    r ->> 'hinder' = 'nödstoppet är på'
    and zeus_radslag_starta(pp, 'support', fr, alt, 'support', 'prov:10', null) ->> 'hinder' = 'projektet är inte aktivt'
    and (select set_config('zeus.x', '', true)) = ''
    and not exists (select 1 from zeus_radslag where ref = 'prov:10'));
  update zeus_installningar set varde = 'false' where nyckel = 'radslag.pa';
  if zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:10', null) ->> 'hinder' <> 'radslag.pa är av' then
    raise exception 'radslag.pa false stoppade inte';
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'radslag.pa';

  -- 11. Ogiltig indata: okänd kategori, ett enda alternativ, för lång rubrik; alla stoppas utan rad.
  n := 0;
  begin perform zeus_radslag_starta(p, 'okand', fr, alt, 'support', 'prov:11', null);
  exception when others then if sqlerrm like 'zeus_spärr: 416: okänd kategori%' then n := n + 1; end if; end;
  begin perform zeus_radslag_starta(p, 'support', fr, '["Bara ett"]', 'support', 'prov:11', null);
  exception when others then if sqlerrm like 'zeus_spärr: 416: 2-4 alternativ%' then n := n + 1; end if; end;
  begin perform zeus_radslag_starta(p, 'support', jsonb_set(fr, '{rubrik}', to_jsonb(repeat('x', 201))), alt, 'support', 'prov:11', null);
  exception when others then if sqlerrm like 'zeus_spärr: 416: frågan har rubrik%' then n := n + 1; end if; end;
  insert into prov416 values (11, 'Okänd kategori, ett enda alternativ och en för lång rubrik stoppas med var sin spärr',
    n = 3 and not exists (select 1 from zeus_radslag where ref = 'prov:11'));

  -- 12. Rättigheterna: anon, en inloggad och ägaren kan inte starta; tabellen skrivs inte utanför funktionerna.
  n := 0;
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  begin perform zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:12', null);
  exception when others then if sqlerrm = 'zeus_spärr: 416: bara Zeus startar ett rådslag' then n := n + 1; end if; end;
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}', true);
  begin perform zeus_radslag_starta(p, 'support', fr, alt, 'support', 'prov:12', null);
  exception when others then if sqlerrm = 'zeus_spärr: 416: bara Zeus startar ett rådslag' then n := n + 1; end if; end;
  perform set_config('request.jwt.claims', '', true);
  begin update zeus_radslag set resultat = 'A3' where id = id2;
  exception when others then if sqlerrm like 'zeus_spärr: 416: ett rådslag skrivs bara%' then n := n + 1; end if; end;
  insert into prov416 values (12, 'Anon och ägaren nekas starten (bara Zeus); ett rådslag ändras inte utanför funktionerna; API-rollerna saknar exekveringsrätt',
    n = 3 and not has_function_privilege('anon', 'public.zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)', 'execute')
    and has_function_privilege('service_role', 'public.zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)', 'execute'));

  -- 13. Ett uppdrag med rådslagets huvud som inte lades av rådslaget ändrar inget; ett inaktuellt kort stänger.
  insert into agent_tasks (id, goal, workspace_id)
  values ('41300000-0000-4000-8000-0000000000b1', '[TEXTLÄGE] [KLASS:granska] [ROLL:radslag ' || p || '] [FAMILJ:openai] Falsk.',
          (select id from zeus_workspaces where slug = 'zeus'));
  perform pg_temp.svara('41300000-0000-4000-8000-0000000000b1', pg_temp.val('A1'));
  select * into rs from zeus_radslag where id = id4;
  update zeus_agarbeslut set status = 'inaktuell' where id = rs.agarbeslut_id;
  insert into prov416 values (13, 'Ett falskt rådslagsuppdrag ändrar inget rådslag; ett kort som blir inaktuellt stänger rådslaget utan resultat',
    (select count(*) from zeus_radslag where status = 'pagar') = 0
    and (select status || ':' || coalesce(resultat, '-') from zeus_radslag where id = id4) = 'stangt:-');
end $prov$;

select nr, text, ok from prov416 order by nr;
rollback;
