-- Kör mot en kastbar databas med 332, 337 och 345. Syntetisk reproduktion av Mingle #903.
-- Sätt zeus.prov_krav_autonomi till '1' i samma psql-session för den strikta K2-grinden.
begin;
select set_config('zeus.moln_dispatch_av','1',true);
create temp table fixtur_k2(p uuid,b uuid,r jsonb,f jsonb,g jsonb) on commit drop;
do $setup$
declare
 p uuid; b uuid; r jsonb; f jsonb; g jsonb;
begin
  update zeus_installningar set varde='false' where nyckel in ('nodstopp','exekverare.molnet');
  update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
  insert into board_projects(name,thesis,status) values('ZK332','Syntetiskt startunderlag för isolerat prov.','aktiv') returning id into p;
  perform set_config('zeus.forstaelse_fn','1',true);
  insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'svep') on conflict do nothing;
  insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,retry_at) values(p,false,1,now()+interval '1 day')
    on conflict(project_id) do update set behovs=false,omgang=1,retry_at=now()+interval '1 day';
  insert into zeus_projekt_utdrag(project_id,omgang,kalla,sokvag,sha,text,last) values
    (p,1,'repo','README.md',repeat('a',40),'Projektet har en fungerande lokal testsvit. Kund och intäktsmodell är inte beslutade.',true),
    (p,1,'struktur','(struktur)',null,E'README.md\ntests/smoke.py',true);
  perform set_config('zeus.forstaelse_fn','',true);
  r:=jsonb_build_object('format','kort_v1','projektets_namn','ZK332','nulage',jsonb_build_object('finns',jsonb_build_array(
    jsonb_build_object('text','Lokala tester finns.','kallor',jsonb_build_array(jsonb_build_object('sokvag','README.md','citat','Projektet har en fungerande lokal testsvit.'))))),
    'action_plan',jsonb_build_array(jsonb_build_object('nr',1,'text','Verifiera testsviten; klart när utfallet är dokumenterat.')),
    'oppna_fragor',jsonb_build_array('Vem är kunden?','Hur ska projektet tjäna pengar?'),
    'agarens_avsikt',(select jsonb_object_agg(nyckel,'okänt – fråga ägaren') from zeus_avsikt_nycklar()));
  f:=jsonb_build_object('format','kort_v1','malkund','okänt – fråga ägaren','intaktsmodell',jsonb_build_object(
    'vem_betalar','okänt – fråga ägaren','for_vad','okänt – fråga ägaren','pris_ungefar','okänt – fråga ägaren'),
    'intakt_3m_sek',null,'intakt_12m_sek',null,'aldrig',jsonb_build_array('Inga externa effekter utan godkännande.'),'karaktar','Kompletteras av ägaren.');
  g:=jsonb_build_array(
    jsonb_build_object('nr',1,'steg','Inventera befintliga tester','utfall','Testläget dokumenterat','flyttar','validering','typ','bygg','klass','A','arbetsform','isolerad','kraver','[]'::jsonb,'avsikt','[]'::jsonb,'vantar_pa','[]'::jsonb),
    jsonb_build_object('nr',2,'steg','Välj kundens pris','utfall','Priset är valt','flyttar','intakt','typ','agare','klass','B','arbetsform','agarbeslut','kraver','[]'::jsonb,'avsikt','["intaktsmodell"]'::jsonb,'vantar_pa','[2]'::jsonb),
    jsonb_build_object('nr',3,'steg','Dokumentera testkommandot','utfall','Testkommandot är dokumenterat','flyttar','validering','typ','bygg','klass','A','arbetsform','isolerad','kraver','[]'::jsonb,'avsikt','[]'::jsonb,'vantar_pa','[]'::jsonb));

  -- Ett tidigare verkställt ägar-ja är förutsättningen för 337.
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_underlag_ko set begaran=1 where project_id=p;
  insert into agent_tasks(goal,workspace_id,status)
    select '[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 mall 3 tidigare misslyckat försök',id,'cancelled'
    from zeus_workspaces where slug='zeus';
  perform set_config('zeus.forstaelse_fn','',true);
  b:=zeus_baslinjehinder_fraga_270(p);
  if b is null then raise exception 'Saknar första ägarfrågan i fixturen'; end if;
  insert into fixtur_k2 values(p,b,r,f,g);
end
$setup$;
grant select on fixtur_k2 to authenticator;
grant execute on function zeus_agarbeslut_svara(uuid,text,text) to authenticator;
set local session authorization authenticator;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
select zeus_agarbeslut_svara(b,'ja',null) from fixtur_k2;
reset session authorization;
select set_config('request.jwt.claims','',true);
do $prov$
declare
 p uuid; t uuid; a uuid; r jsonb; f jsonb; g jsonb; j jsonb;
 event_data jsonb; d jsonb; senare uuid; plan uuid; fragor integer; tidigare_uppdrag integer;
begin
  select x.p,x.r,x.f,x.g into strict p,r,f,g from fixtur_k2 x;
  perform set_config('zeus.forstaelse_fn','1',true);
  update zeus_projekt_underlag_ko set behovs=false,omgang=1,pagaende_omgang=null where project_id=p;
  perform set_config('zeus.forstaelse_fn','',true);
  select count(*) into fragor from zeus_agarbeslut where project_id=p;
  g:=jsonb_set(g,'{1}',g->2||'{"nr":2,"kraver":[1]}');
  g:=jsonb_set(g,'{2}',g->1||'{"nr":3,"klass":"B","typ":"agare","arbetsform":"agarbeslut","avsikt":["intaktsmodell"],"vantar_pa":[1,2],"kraver":["agarsvar"]}');
  j:=jsonb_build_object('rapport',r,'framtid',f,'gap',g);
  t:=zeus_projektanalys_begar(p,null);
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='completed',completed_at=clock_timestamp(),result='```json'||jsonb_pretty(j)||'```' where id=t;
  select data into strict event_data from agent_events where task_id=t and event_type='projektanalys_nekad';
  if event_data->>'format' is distinct from 'kort_v1' then raise exception 'Fixturen utlöste inte kort rapportgrind'; end if;

  select count(*) into tidigare_uppdrag from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS '||p||']%';
  perform zeus_baslinjehinder_svep_270();
  perform zeus_baslinjehinder_fraga_270(p);
  if (select count(*) from zeus_baslinjehinder_arenden_337 where project_id=p and task_id=t)<>1 then
    raise exception '337 skapade inte exakt ett tekniskt ärende';
  end if;
  if (select count(*) from zeus_agarbeslut where project_id=p)<>fragor then
    raise exception 'Nekandet skapade en ny ägarfråga';
  end if;
  select id into a from zeus_projektanalys where task_id=t;
  raise notice 'ACCEPTANS nekad: ärenden=1, nya ägarfrågor=0, sparat startunderlag=%, startklart=%, nya analysuppdrag=%, fel=%',
    a is not null, zeus_startklar_332(p),
    (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS '||p||']%')-tidigare_uppdrag,
    event_data->'orsaker';

  d:='{"nr":1,"gap_steg":1,"titel":"Inventera tester","mal":"Dokumentera testernas verkliga utfall.","sokvagar":["tests/"],"klart_nar":["Utfallet dokumenterat"],"uppskattad_sek":1,"beror_pa":[]}';
  if current_setting('zeus.prov_krav_autonomi',true)='1' then
    if a is not null or not zeus_startklar_332(p)
       or not zeus_startdel_332(p,t,d)
       or zeus_startdel_332(p,t,jsonb_set(d,'{gap_steg}','2'))
       or zeus_startdel_332(p,t,jsonb_set(d,'{gap_steg}','3'))
       or zeus_projekt_baslinje_godkand(p) then
      raise exception 'K2: bara validerade oberoende steg ska vara startklara utan en godkänd baslinje';
    end if;
    perform set_config('zeus.byggorder_fn','1',true);
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering)
      values(p,1,jsonb_build_array(d),1,repeat('b',64),'forslag','[BASELINE '||t||'] Oberoende startplan.')
      returning id into plan;
    if plan is null then raise exception 'Riktiga plangrinden godkände inte steget'; end if;
    perform set_config('zeus.byggorder_fn','',true);
  end if;

  -- Positiv kontroll: samma underlag med giltigt steg 3 genom verklig rapporttrigger.
  senare:=zeus_projektanalys_begar(p,null);
  if current_setting('zeus.prov_krav_autonomi',true)='1' and zeus_startdel_332(p,t,d) then
    raise exception 'Ett nyare försök lämnade den äldre startprofilen aktiv';
  end if;
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='completed',completed_at=clock_timestamp(),
    result='```json'||jsonb_set(j,'{gap,2,kraver}','[]')::text||'```' where id=senare;
  select id into strict a from zeus_projektanalys where task_id=senare;
  if not zeus_startdel_332(p,a,d) or zeus_startdel_332(p,a,jsonb_set(d,'{gap_steg}','3')) then
    raise exception 'Positiv kontroll: isolerat steg ska gå vidare, ägarsteget ska vänta';
  end if;
  perform zeus_baslinjehinder_fraga_270(p);
  if not exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and status='lost') then
    raise exception 'Ärendet avslutades inte efter sparat underlag';
  end if;
  raise notice 'ACCEPTANS korrigerad: underlag sparat, isolerat steg startklart, ägarsteget väntar, ärendet löst';
end
$prov$;
rollback;
