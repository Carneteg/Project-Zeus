-- 475. En tilldelning är inte en leverans. Tidigare kvittenser finns kvar i agent_events.
alter table public.zeus_arende
  add column leverans_sedan_475 timestamptz,
  add column kvittens_av_475 text,
  add column kvitterad_at_475 timestamptz,
  add column eskalerad_at_475 timestamptz;

create function public.zeus_leveransvakt_475() returns trigger
language plpgsql set search_path=public,pg_temp as $$
begin
  if new.status in ('oppen','pagar') and (
    new.kalla in ('styrflagga','governance_escalation') or new.underlag->>'felklass'='styrflagga'
    or concat_ws(' ',new.signatur,new.rubrik,new.beskrivning,new.underlag->>'flagga') ~* 'governance_escalation|\[GOVERNANCE_FLAG\]'
  ) then
    new.ansvarig:='agaren';
    new.eskalerad_at_475:=coalesce(new.eskalerad_at_475,now());
  end if;
  if tg_op='INSERT' then
    new.leverans_sedan_475:=new.skapad_at;
  elsif (new.ansvarig,new.status,new.task_id,new.utfall,new.nasta_atgard,new.forsok)
    is distinct from (old.ansvarig,old.status,old.task_id,old.utfall,old.nasta_atgard,old.forsok) then
    -- En upprepad observation (antal, senast_sedd_at) flyttar inte tidsgränsen.
    -- Att Zeus startar utredningen är ingen rörelse från mottagaren.
    if not (new.ansvarig=old.ansvarig and new.status='pagar' and new.nasta_atgard like 'Utredning (261) %') then
      new.leverans_sedan_475:=now();
    end if;
    if new.ansvarig<>old.ansvarig or old.status in ('lost','stangd') then
      new.kvittens_av_475:=null;
      new.kvitterad_at_475:=null;
      if new.ansvarig<>'agaren' then new.eskalerad_at_475:=null; end if;
    end if;
  end if;
  return new;
end $$;
revoke all on function public.zeus_leveransvakt_475() from public,anon,authenticated,service_role;
create trigger zeus_leveransvakt_475 before insert or update on public.zeus_arende
for each row execute function public.zeus_leveransvakt_475();

-- Före 475 skrev även rena upprepningar uppdaterad_at. Utgå då från öppningstiden.
update public.zeus_arende set leverans_sedan_475=case when uppdaterad_at>senast_sedd_at then uppdaterad_at else skapad_at end
 where status in ('oppen','pagar');

create function public.zeus_leveranskvittens_475(p_arende uuid,p_ansvarig text,p_sedan timestamptz)
returns boolean language plpgsql security definer set search_path=public,pg_temp as $$
declare a zeus_arende;
begin
  select * into a from zeus_arende where id=p_arende for update;
  if not found or a.status not in ('oppen','pagar') or a.ansvarig is distinct from p_ansvarig
    or a.leverans_sedan_475 is distinct from p_sedan or p_sedan is null then return false; end if;
  if a.kvittens_av_475=p_ansvarig then return true; end if;
  update zeus_arende set kvittens_av_475=p_ansvarig,kvitterad_at_475=now() where id=a.id;
  insert into agent_events(event_type,data) values('leveranskvittens_475',
    jsonb_build_object('arende',a.id,'ansvarig',p_ansvarig,'sedan',p_sedan));
  return true;
end $$;
revoke all on function public.zeus_leveranskvittens_475(uuid,text,timestamptz) from public,anon,authenticated;
grant execute on function public.zeus_leveranskvittens_475(uuid,text,timestamptz) to service_role;

create function public.zeus_leveranssteg_475(a public.zeus_arende) returns text
language sql stable set search_path=public,pg_temp as $$
  select case
    when a.status not in ('oppen','pagar') then null
    when a.klass='info' then case when a.skapad_at<=now()-interval '7 days' then 'stang' end
    when a.ansvarig in ('agaren','zeus') or a.kvittens_av_475=a.ansvarig then null
    when a.leverans_sedan_475<=now()-interval '48 hours' then 'kort'
    when a.leverans_sedan_475<=now()-interval '24 hours' then 'utred'
  end
$$;
revoke all on function public.zeus_leveranssteg_475(public.zeus_arende) from public,anon,authenticated,service_role;

create function public.zeus_leveranssvep_475(p_id uuid default null) returns integer
language plpgsql security definer set search_path=public,pg_temp as $$
declare a zeus_arende; n int:=0; steg text;
begin
  if zeus_incident_261_av() or zeus_installning('nodstopp')='true'::jsonb then return 0; end if;
  for a in select x.* from zeus_arende x
    where (p_id is null or x.id=p_id) and x.status in ('oppen','pagar') and zeus_leveranssteg_475(x) in ('stang','kort')
    order by x.signatur,x.id for update skip locked
  loop
    steg:=zeus_leveranssteg_475(a);
    if steg='stang' then
      perform zeus_arende_uppdatera(a.id,'stangd','Info avslutad efter sju dygn (475).');
    elsif steg='kort' then
      -- Ägarens ärenden passerar 426. Återanvänd 269:s kort och dess skydd för redan besvarade beslut.
      update zeus_arende set ansvarig='agaren',status='oppen',uppdaterad_at=now(),eskalerad_at_475=now(),
        nasta_atgard='Ingen leveranskvittens på 48 timmar. Ägarbeslut behövs (475).' where id=a.id;
      perform zeus_utredning_agarfraga_269(a.id);
    end if;
    n:=n+1;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_leveranssvep_475(uuid) from public,anon,authenticated,service_role;
do $$
declare r record; src text;
begin
  for r in select * from (values
    -- 335 och 426 låser källan för 269 och för 335:s egen kontroll.
    ('public.zeus_selftest_kontrollprov_335()','','eb87e62fb72de477895b4d920800aa21','9e1e13995b29795413b6c591d1e625f1'),
    ('public.zeus_selftest_teknisk_plan_426()','','15d1a358e62a9de8c1912ad8948185ab','fd6781169d2a6853786477e41a4d3737'),
    ('public.zeus_selftest_teknisk_plan_426()','','f5d8f587315c0935eaf0490ab53adf38','6b92c31145a7754e4b6c25faa4c9493a'),
    ('public.zeus_utredning_svep()','d311b7fdba3d120df45b9ca3f47df821',$a$perform zeus_utredning_agarfraga_svep_269();$a$,$b$perform zeus_leveranssvep_475();
  perform zeus_utredning_agarfraga_svep_269();$b$),
    ('public.zeus_utredning_svep()','',$a$where a.status = 'oppen' and a.klass in ('incident', 'arbete') and a.ansvarig <> 'agaren'
       and (a.klass = 'incident' or a.ansvarig = 'zeus')$a$,$b$where a.klass in ('incident', 'arbete') and ((a.status='oppen' and a.ansvarig='zeus')
       or zeus_leveranssteg_475(a)='utred')$b$),
    ('public.zeus_utredning_starta(uuid,text)','9197f245971f91070d4fba52c0f1a884',$a$a.status <> 'oppen' or a.klass = 'info' or a.ansvarig = 'agaren'
     or (a.klass = 'arbete' and a.ansvarig <> 'zeus')$a$,$b$a.klass = 'info' or a.ansvarig = 'agaren'
     or ((a.status <> 'oppen' or (a.klass = 'arbete' and a.ansvarig <> 'zeus'))
         and not coalesce(p_via='svep' and zeus_leveranssteg_475(a)='utred',false))$b$),
    ('public.zeus_utredning_starta(uuid,text)','',$a$v_val := zeus_utredning_valj_modell(v_inbl);$a$,$b$v_val := zeus_utredning_valj_modell(v_inbl);
  -- Ingen tidigare ägarfråga från 335 för olevererade ärenden.
  if v_val is null and zeus_leveranssteg_475(a)='utred' then return null; end if;$b$),
    ('public.zeus_utredning_agarfraga_269(uuid)','15d1a358e62a9de8c1912ad8948185ab',$a$if exists (select 1 from zeus_utredning where arende_id = a.id and status = 'pagar') then return null; end if;$a$,$b$if a.eskalerad_at_475 is not null then
    perform pg_advisory_xact_lock(hashtextextended(a.signatur,475));
    select b.id into v_id from zeus_arende x join zeus_agarbeslut b on b.bunt='utredning269:'||x.id
      where x.signatur=a.signatur and (x.status in ('oppen','pagar') or b.status='vantar')
      order by b.skapad_at limit 1;
    if found then
      if not exists(select from zeus_agarbeslut where id=v_id and bunt='utredning269:'||a.id)
        and not exists(select from zeus_sjalvandring where vad='utredning' and nyckel='riktning:'||a.id) then
        perform zeus_utredning_logga('utredning',a.project_id,'riktning:'||a.id,'oppen','beslut',
          'Befintligt ägarkort för samma signatur (475).',jsonb_build_object('arende',a.id,'fraga',v_id));
      end if;
      return v_id;
    end if;
  elsif exists (select 1 from zeus_utredning where arende_id = a.id and status = 'pagar') then return null;
  end if;$b$)
  ) v(fn,hash,fore,efter) loop
    src:=pg_get_functiondef(r.fn::regprocedure);
    if (r.hash<>'' and md5(src)<>r.hash) or strpos(src,r.fore)=0 then raise exception '475 okänd källa %',r.fn; end if;
    execute replace(src,r.fore,r.efter);
  end loop;
end $$;

create function public.zeus_selftest_leveranskvittens_475()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  prov boolean[]; a uuid; b uuid; c uuid; d uuid; e uuid; s text:='leverans-'||gen_random_uuid();
  sedan timestamptz;
begin
  begin
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at)
      values('arbete','stoppvakt',s,'Pant 1713f7f3','saknar uppdrag','claude','granska',now()-interval '25 hours')
      returning id,leverans_sedan_475 into a,sedan;
    update zeus_arende set antal=antal+1,uppdaterad_at=now(),senast_sedd_at=now() where id=a;
    prov:=array[exists(select from zeus_arende x where id=a and task_id is null and zeus_leveranssteg_475(x)='utred')];
    prov:=array_append(prov,not zeus_leveranskvittens_475(a,'codex',sedan)
      and zeus_leveranskvittens_475(a,'claude',sedan));
    perform zeus_leveranskvittens_475(a,'claude',sedan);
    prov:=array_append(prov,exists(select from zeus_arende x where id=a and zeus_leveranssteg_475(x) is null)
      and (select count(*)=1 from agent_events where event_type='leveranskvittens_475' and data->>'arende'=a::text));
    update zeus_arende set ansvarig='codex' where id=a;
    prov:=array_append(prov,exists(select from zeus_arende x where id=a and kvittens_av_475 is null
      and leverans_sedan_475=now() and zeus_leveranssteg_475(x) is null) and not zeus_leveranskvittens_475(a,'codex',sedan));
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at)
      values('arbete','qa',s||'b','Försenad leverans','utan kvittens','claude','granska',now()-interval '48 hours')
      returning id into b;
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at)
      values('incident','stoppvakt',s||'b','Samma signatur','utan kvittens','codex','granska',now()-interval '49 hours')
      returning id into c;
    perform zeus_leveranssvep_475(b);
    perform zeus_leveranssvep_475(c);
    perform zeus_leveranssvep_475(b);
    perform zeus_utredning_agarfraga_269(c);
    prov:=array_append(prov,(select count(*)=2 from zeus_arende where id in (b,c) and ansvarig='agaren')
      and (select count(*)=1 from zeus_agarbeslut where bunt in ('utredning269:'||b,'utredning269:'||c)));
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,skapad_at)
      values('info','prov',s||'d','Info','information','codex','läs',now()-interval '7 days') returning id into d;
    perform zeus_leveranssvep_475(d);
    prov:=array_append(prov,exists(select from zeus_arende where id=d and status='stangd' and stangd_at is not null)
      and zeus_leveranssvep_475(d)=0);
    e:=zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','felko','signatur',s||'e',
      'rubrik','Styrning','beskrivning','HTTP 409 governance_escalation','ansvarig','claude'));
    update zeus_arende set ansvarig='codex' where id=e;
    prov:=array_append(prov,exists(select from zeus_arende where id=e and ansvarig='agaren'));
    raise exception 'rollback 475';
  exception when raise_exception then if sqlerrm<>'rollback 475' then raise; end if; end;
  return query select namn,coalesce(prov[i],false),i||'/7' from unnest(array[
    '24 h även utan task','rätt mottagare','idempotent kvittens','byte och rörelse',
    '48 h ett kort per signatur','info sju dygn','governance till ägaren']) with ordinality u(namn,i);
end $$;
revoke all on function public.zeus_selftest_leveranskvittens_475() from public,anon,authenticated,service_role;
