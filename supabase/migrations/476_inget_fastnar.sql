insert into public.zeus_agarko_klass (bunt_prefix, klass, motivering, ansvarig, avstamning_403, agarens_arende, nasta_atgard) values
  ('overlamning476', 'agarundantag', 'Ägaren avgör prioritering vid utebliven OM-kvittens eller nått tak för en överlämning enligt L1.0.', 'codex', false, false, null);

-- L1.0. Samma leverans och kvittens som i 475. Första tidsgränsen gäller även äldre ärendetyper.
alter table public.zeus_arende
  add column frist_476 timestamptz,
  add column steg_476 int not null default 0 check(steg_476 between 0 and 3),
  add column varv_476 int not null default 0 check(varv_476 between 0 and 3),
  add column bevis_476 text,
  add column gren_476 text,
  add column skrivare_476 text,
  add column om_sedan_476 timestamptz,
  drop constraint zeus_arende_ansvarig_check,
  add constraint zeus_arende_ansvarig_check check(ansvarig ~ '^[a-z_-]{2,40}$'
    or (kalla='overlamning' and ansvarig ~ '^teammate:[a-z_-]{2,30}$'));

create unique index zeus_gren_476 on public.zeus_arende(gren_476)
  where gren_476 is not null and status in ('oppen','pagar');

alter table public.zeus_agarnotis
  drop constraint zeus_agarnotis_typ_check,
  add constraint zeus_agarnotis_typ_check check(typ in
    ('forslag_klart','fraga','uppgift_klar','overlamning','om_vantar','om_svarar_inte','akut','vakt')),
  add column larmdag_476 date,
  add column plats_476 smallint,
  add column bunt_476 uuid,
  add column skickat_476 timestamptz,
  add constraint zeus_plats_476 check((larmdag_476 is null and plats_476 is null) or
    (larmdag_476 is not null and plats_476 is not null and
      ((typ='om_svarar_inte' and plats_476=1) or (typ='akut' and plats_476 in (1,2)))));
create unique index zeus_larmtak_476 on public.zeus_agarnotis(larmdag_476,typ,plats_476);
create unique index zeus_kort_476 on public.zeus_agarnotis(typ,ref_id)
  where typ in ('overlamning','om_vantar','om_svarar_inte','akut');

create function public.zeus_reserv_476(roll text) returns text
language sql immutable set search_path=public,pg_temp as $$
  select case when roll='om' then 'agaren' when roll='agaren' then 'om'
    when roll='codex' then 'claude' when roll='claude' then 'codex'
    when roll ~ '^teammate:[a-z_-]{2,30}$' and roll !~* 'gamble' then 'codex' end
$$;

create function public.zeus_register_476() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if tg_op='INSERT' then
    new.frist_476:=coalesce(new.frist_476,now()+interval '24 hours');
    if new.frist_476>now()+interval '24 hours' then raise exception 'Frist över ett dygn'; end if;
  elsif old.kalla='overlamning' and (new.kalla,new.skapad_at,new.signatur,new.gren_476,new.skrivare_476)
      is distinct from (old.kalla,old.skapad_at,old.signatur,old.gren_476,old.skrivare_476) then
    raise exception 'Låst överlämning';
  end if;
  if new.kalla<>'overlamning' then return new; end if;
  if new.skrivare_476 is null or zeus_reserv_476(new.ansvarig) is null or new.klass<>'arbete'
    or to_jsonb(new)::text ~* 'gamble|@' or new.frist_476 is null
    or new.frist_476>now()+interval '24 hours' then raise exception 'Ogiltig överlämning'; end if;
  if new.status in ('lost','stangd') and not coalesce(new.bevis_476 ~
    '^(sha:[0-9a-f]{40}|(ci|kommentar|pr):[1-9][0-9]{0,18}|rad:[a-z_][a-z_0-9]*:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$',false)
    then raise exception 'Kontrollerbart bevis krävs' using errcode='23514'; end if;
  if tg_op='UPDATE' and (old.status in ('lost','stangd') or new.steg_476<old.steg_476
      or new.varv_476<old.varv_476) then raise exception 'Avslutat eller sänkt räknare'; end if;
  if new.ansvarig='om' and (tg_op='INSERT' or old.ansvarig<>'om') then new.om_sedan_476:=now(); end if;
  if new.kvittens_av_475='om' or new.status in ('lost','stangd') then new.om_sedan_476:=null; end if;
  return new;
end $$;
create trigger zz_register_476 before insert or update on public.zeus_arende
  for each row execute function public.zeus_register_476();

create view public.zeus_stopplista_476 with (security_invoker=true) as
  select id,ansvarig,now()-rorelse as alder,rubrik as orsak,nasta_atgard,frist_476,pr_nummer
  from public.zeus_arende a cross join lateral
    (select greatest(case when a.kalla='overlamning' and a.pr_nummer is not null then a.senast_sedd_at
      else a.leverans_sedan_475 end,a.kvitterad_at_475,a.skapad_at) rorelse) r
  where status in ('oppen','pagar') and rorelse<=now()-interval '24 hours'
  order by rorelse,id;
revoke all on public.zeus_stopplista_476 from public,anon,authenticated,service_role;
grant select on public.zeus_stopplista_476 to authenticated,service_role;

-- Gregoriansk påskdag (Meeus). Räkna tid i lokal väggklocka, aldrig UTC-dagar.
create function public.zeus_arbetsdag_476(d date) returns boolean
language plpgsql immutable set search_path=public,pg_temp as $$
declare
  y int:=extract(year from d); a int:=y%19; b int:=y/100; c int:=y%100;
  h int:=(19*a+b-b/4-(b-(b+8)/25+1)/3+15)%30;
  l int:=(32+2*(b%4)+2*(c/4)-h-c%4)%7;
  n int:=h+l-7*((a+11*h+22*l)/451)+114;
  pask date:=make_date(y,n/31,n%31+1);
begin
  return extract(isodow from d)<6 and d not in
    (make_date(y,1,1),make_date(y,1,6),pask-2,pask+1,make_date(y,5,1),pask+39,
     make_date(y,6,6),make_date(y,12,25),make_date(y,12,26));
end $$;

create function public.zeus_arbetstid_476(fran timestamptz,till timestamptz) returns interval
language sql stable set search_path=public,pg_temp as $$
  with t as (select fran at time zone 'Europe/Stockholm' f,till at time zone 'Europe/Stockholm' s)
  select coalesce(sum(greatest(interval '0',least(s,d+interval '18 hours')-greatest(f,d+interval '8 hours'))),interval '0')
  from t, lateral generate_series(f::date::timestamp,s::date::timestamp,interval '1 day') d
  where zeus_arbetsdag_476(d::date)
$$;

-- Anrop aktiveras separat efter ägarens publiceringsbeslut. Ingen nyckel i kod eller svar.
create function public.zeus_ring_476() returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare token text;
begin
  if to_regclass('vault.decrypted_secrets') is null or to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') is null
    or current_setting('zeus.agarlarm_aktiv',true) is distinct from 'ja' then return; end if;
  execute 'select decrypted_secret from vault.decrypted_secrets where name=$1' into token using 'service_role_key';
  if token is not null then
    execute 'select net.http_post(url:=$1,headers:=$2,body:=$3)'
      using 'https://zxxxmxrhvhxpvgqebqhb.supabase.co/functions/v1/agarlarm',
        jsonb_build_object('Authorization','Bearer '||token),'{}'::jsonb;
  end if;
end $$;

create function public.zeus_notis_476(ref uuid,slag text,titel text) returns boolean
language plpgsql security definer set search_path=public,pg_temp as $$
declare tidigare text:=current_setting('zeus.produktforslag_fn',true); skapad boolean;
begin
  perform set_config('zeus.produktforslag_fn','1',true);
  insert into zeus_agarnotis(typ,ref_id,text) values(slag,ref,titel) on conflict do nothing;
  skapad:=found;
  perform set_config('zeus.produktforslag_fn',coalesce(tidigare,''),true);
  if skapad and slag in ('om_vantar','overlamning') and not exists(
    select from zeus_agarbeslut where bunt='overlamning476:'||ref) then
    perform zeus_agarbeslut_skapa_v2(jsonb_build_object('typ','ovrigt','fragat_av','zeus','prioritet','hog',
      'kategori','riktning','bunt','overlamning476:'||ref,'rubrik',titel,'forklaring','Ärende '||ref,
      'rekommendation','Prioritera manuell uppföljning.','risk','Arbetet står still.',
      'alternativ',jsonb_build_array('Prioritera uppföljning','Behåll stoppet'),
      'vid_ja','Följ upp manuellt.','vid_nej','Arbetet väntar.'));
  end if;
  if skapad and slag='akut' then perform zeus_ring_476(); end if;
  return skapad;
end $$;

create function public.zeus_akut_476(p_ref uuid,p_orsak text) returns boolean
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if p_ref is null or p_orsak is null or p_orsak not in ('drift_nere','sakerhetsfynd','stripe_live_positiv','datalacka')
    then raise exception 'Ogiltigt akutlarm'; end if;
  return zeus_notis_476(p_ref,'akut','Akut larm i Zeus');
end $$;

-- Reservera före nätanrop. Vid okänd leverans återanvänds samma Resend-nyckel under dagen.
create function public.zeus_agarlarm_476(p_typ text,p_kvitto uuid default null) returns jsonb
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  dag date:=(now() at time zone 'Europe/Stockholm')::date;
  tidigare text:=current_setting('zeus.produktforslag_fn',true);
  nyckel uuid; plats int; antal int; ids uuid[];
begin
  if p_typ is null or p_typ not in ('akut','om_svarar_inte') then raise exception 'Fel larm'; end if;
  perform pg_advisory_xact_lock(476,1);
  perform set_config('zeus.produktforslag_fn','1',true);
  if p_kvitto is not null then
    update zeus_agarnotis set skickat_476=now() where id=p_kvitto and typ=p_typ and plats_476 is not null;
  else
    select id into nyckel from zeus_agarnotis where larmdag_476=dag and typ=p_typ and skickat_476 is null;
    if found and p_typ='om_svarar_inte' and not exists(
      select from zeus_agarnotis n join zeus_arende a on a.id=n.ref_id
      where n.bunt_476=nyckel and a.om_sedan_476 is not null) then
      nyckel:=null;
    elsif not found then
      select count(*)+1 into plats from zeus_agarnotis where larmdag_476=dag and typ=p_typ;
      if plats<=(case when p_typ='akut' then 2 else 1 end) then
        select array_agg(n.id order by n.id) into ids from zeus_agarnotis n where typ=p_typ and bunt_476 is null
          and (p_typ='akut' or exists(select from zeus_arende where id=n.ref_id
              and status in ('oppen','pagar') and om_sedan_476 is not null));
        nyckel:=ids[1];
        update zeus_agarnotis set bunt_476=nyckel where id=any(ids);
        update zeus_agarnotis set larmdag_476=dag,plats_476=plats where id=nyckel;
      end if;
    end if;
  end if;
  perform set_config('zeus.produktforslag_fn',coalesce(tidigare,''),true);
  if nyckel is null then return null; end if;
  select count(*) into antal from zeus_agarnotis where bunt_476=nyckel;
  return jsonb_build_object('id',nyckel,'antal',antal);
end $$;

create function public.zeus_beslut_476(ref uuid) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  update zeus_arende set ansvarig='agaren',steg_476=3,eskalerad_at_475=now(),
    nasta_atgard='Invänta ägarbeslut',uppdaterad_at=now()
    where id=ref and steg_476<3 and status in ('oppen','pagar');
  if found then perform zeus_notis_476(ref,'overlamning','Överlämning behöver ditt beslut'); end if;
end $$;

-- PR-observationer får bara flytta aktivitetstiden framåt med en verklig GitHub-tid.
create function public.zeus_overlamna_476(p_nyckel text,p_roll text,p_steg text,p_frist timestamptz,
  p_gren text default null,p_pr int default null,p_tid timestamptz default null,p_varv int default 0)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare a zeus_arende; tid timestamptz:=coalesce(p_tid,now());
begin
  if p_varv is null or tid>now() or not isfinite(tid) or p_frist is null or not isfinite(p_frist)
    or p_frist>now()+interval '24 hours' or p_varv<0 or zeus_reserv_476(p_roll) is null
    or concat_ws(' ',p_nyckel,p_steg,p_gren) ~* 'gamble|@' or length(trim(p_steg))<3
    or (p_pr is not null and (p_nyckel is distinct from 'pr:'||p_pr or p_gren is null))
    or (p_gren is not null and (length(p_gren) not between 1 and 255
      or (split_part(p_gren,'/',1) in ('codex','claude','om') and split_part(p_gren,'/',1)<>p_roll)))
    then raise exception 'Ogiltig leverans'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_nyckel,476));
  select * into a from zeus_arende where kalla='overlamning' and signatur=p_nyckel
    and status in ('oppen','pagar') for update;
  if not found then
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,ansvarig,nasta_atgard,frist_476,
      gren_476,skrivare_476,pr_nummer,skapad_at,senast_sedd_at,varv_476)
    values('arbete','overlamning',p_nyckel,left(p_steg,200),p_steg,p_roll,p_steg,p_frist,
      p_gren,p_roll,p_pr,tid,tid,least(p_varv,3)) returning * into a;
  else
    if (p_roll,p_gren,p_pr) is distinct from (a.skrivare_476,a.gren_476,a.pr_nummer)
      then raise exception 'Annan skrivägare'; end if;
    update zeus_arende set varv_476=greatest(varv_476,least(p_varv,3)),
      rubrik=case when p_tid>senast_sedd_at then left(p_steg,200) else rubrik end,
      nasta_atgard=case when p_tid>senast_sedd_at and steg_476<3 then p_steg else nasta_atgard end,
      frist_476=case when p_tid>senast_sedd_at and steg_476<3
        then least(p_frist,skapad_at+interval '48 hours') else frist_476 end,
      leverans_sedan_475=greatest(leverans_sedan_475,p_tid),senast_sedd_at=greatest(senast_sedd_at,p_tid)
      where id=a.id;
  end if;
  if p_varv>3 or a.skapad_at<=now()-interval '48 hours' then perform zeus_beslut_476(a.id); end if;
  return a.id;
end $$;

create function public.zeus_avsluta_476(p_id uuid,p_bevis text) returns boolean
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  update zeus_arende set bevis_476=p_bevis,utfall=p_bevis,status='lost',stangd_at=now(),uppdaterad_at=now()
    where id=p_id and kalla='overlamning' and status in ('oppen','pagar');
  return found;
end $$;

-- En utestående OM-leverans får kvitteras även när beslutet redan ligger hos ägaren.
-- Den sena kvittensen gäller bara den exakta OM-leveransen och kvitterar aldrig ägarens kort.
create function public.zeus_om_kvitto_476(p_id uuid,p_sedan timestamptz) returns boolean
language plpgsql security definer set search_path=public,pg_temp as $$
declare a zeus_arende;
begin
  select * into a from zeus_arende where id=p_id and kalla='overlamning' and status in ('oppen','pagar')
    and om_sedan_476=p_sedan for update;
  if not found then return false; end if;
  if a.ansvarig='om' then return zeus_leveranskvittens_475(a.id,'om',a.leverans_sedan_475); end if;
  if a.ansvarig<>'agaren' then return false; end if;
  update zeus_arende set om_sedan_476=null where id=p_id;
  insert into agent_events(event_type,data) values('leveranskvittens_475',
    jsonb_build_object('arende',a.id,'ansvarig','om','sedan',p_sedan,'sen',true));
  return true;
end $$;

-- Händelsedrivna körningar mäter bara faktiska 475-kvittenser. Ingen puls från ett tomt svep.
create function public.zeus_om_puls_476(p_kalla text,p_run bigint) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if p_kalla is null or p_run is null or p_kalla not in ('pull_request_target','workflow_run') or p_run<=0 then raise exception 'Fel händelse'; end if;
  perform pg_advisory_xact_lock(476,2);
  insert into agent_events(event_type,data)
    select 'om_puls_476',jsonb_build_object('via',p_kalla,'run',p_run,'id',e.id,'tid',e.created_at,
      'sekunder',extract(epoch from e.created_at-(e.data->>'sedan')::timestamptz))
    from agent_events e where e.event_type='leveranskvittens_475' and e.data->>'ansvarig'='om'
    and not exists(select from agent_events x where x.event_type='om_puls_476' and x.data->>'id'=e.id::text);
end $$;

create function public.zeus_r6_476(a public.zeus_arende,tid timestamptz,verifierad boolean) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare arbetstid interval; incident uuid;
begin
  if a.om_sedan_476 is null then return; end if;
  arbetstid:=zeus_arbetstid_476(a.om_sedan_476,tid);
  if verifierad and arbetstid>=interval '4 hours' then
    if zeus_notis_476(a.id,'om_vantar','OM har inte kvitterat överlämningen') then
      incident:=zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','om_timeout',
      'signatur','om:'||a.id,'rubrik','Utebliven OM-kvittens','beskrivning','Överlämning '||a.id,
      'ansvarig','zeus','nasta_atgard','Utred utebliven leverans'));
      perform zeus_utredning_starta(incident,'svep');
    end if;
  end if;
  if arbetstid>=interval '10 hours' then
    perform zeus_notis_476(a.id,'om_svarar_inte','OM saknar kvittens efter en arbetsdag');
  end if;
end $$;

create function public.zeus_vakt_476(p_id uuid default null) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare a zeus_arende; reserv text; verifierad boolean;
begin
  verifierad:=current_setting('zeus.om_verifierad',true)='ja'
    and exists(select from agent_events where event_type='om_puls_476' and (data->>'sekunder')::numeric>=0);
  for a in select * from zeus_arende where kalla='overlamning' and status in ('oppen','pagar')
    and (p_id is null or id=p_id) order by id for update
  loop
    perform zeus_r6_476(a,now(),verifierad);
    if a.steg_476=3 then continue; end if;
    if a.skapad_at<=now()-interval '48 hours' or zeus_leveranssteg_475(a)='kort'
      or (a.varv_476>=3 and a.frist_476<=now())
      or exists(select from zeus_kodhandelse k where k.gren=a.gren_476 and k.handelse='pushad'
        and k.tid>=a.skapad_at and k.aktor_part<>a.skrivare_476) then
      perform zeus_beslut_476(a.id);
    elsif a.frist_476<=now() then
      reserv:=case when a.steg_476=0 then zeus_reserv_476(a.ansvarig) else 'om' end;
      if a.ansvarig in ('om','agaren') or a.steg_476=2 then
        perform zeus_beslut_476(a.id);
      else
        update zeus_arende set ansvarig=reserv,steg_476=steg_476+1,varv_476=varv_476+1,
          frist_476=least(now()+case when reserv='om' then interval '24 hours' else interval '8 hours' end,
            skapad_at+interval '48 hours'),uppdaterad_at=now()
          where id=a.id;
      end if;
    end if;
  end loop;
  if p_id is null then
    if exists(select from zeus_agarnotis where typ in ('akut','om_svarar_inte') and bunt_476 is null)
      or exists(select from zeus_agarnotis where larmdag_476=(now() at time zone 'Europe/Stockholm')::date
        and skickat_476 is null) then perform zeus_ring_476(); end if;
    insert into agent_events(event_type,data) values('vakt_476',jsonb_build_object('stopp',(select count(*) from zeus_stopplista_476)));
  end if;
end $$;

create function public.zeus_action_puls_476() returns void
language sql security definer set search_path=public,pg_temp as $$
  insert into agent_events(event_type,data) values('action_puls_476','{}')
$$;

create function public.zeus_morgonrapport_476() returns jsonb
language sql stable security definer set search_path=public,pg_temp as $$
  select jsonb_build_object('larm',coalesce(max(created_at) filter(where event_type='vakt_476')<=now()-interval '2 hours',true),
    'action_larm',coalesce(max(created_at) filter(where event_type='action_puls_476')<=now()-interval '2 hours',true),
    'om_sekunder',extract(epoch from now()-max((data->>'tid')::timestamptz) filter(where event_type='om_puls_476')),
    'stopp',(select count(*) from zeus_stopplista_476),
    'oppna',coalesce((select jsonb_agg(jsonb_build_object('pr',pr_nummer,'id',id,'tid',senast_sedd_at)) from zeus_arende
      where kalla='overlamning' and status in ('oppen','pagar') and pr_nummer is not null),'[]'::jsonb))
  from agent_events where event_type in ('vakt_476','om_puls_476','action_puls_476')
$$;

create function public.zeus_morgonvakt_476() returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare rapport jsonb:=zeus_morgonrapport_476();
begin
  insert into agent_events(event_type,data) values('morgonrapport_476',rapport-'oppna');
  if (rapport->>'action_larm')::boolean then perform zeus_notis_476(gen_random_uuid(),'vakt','GitHub-vakten har stannat'); end if;
  if (rapport->>'larm')::boolean then perform zeus_notis_476(gen_random_uuid(),'vakt','Timsvepet har stannat'); end if;
end $$;

do $$
begin
  if to_regprocedure('cron.schedule(text,text,text)') is not null then
    perform cron.schedule('zeus-vakt-476','7 * * * *','select public.zeus_vakt_476()');
    perform cron.schedule('zeus-morgon-476','17 6 * * *','select public.zeus_morgonvakt_476()');
  end if;
end $$;

create function public.zeus_selftest_inget_fastnar_476()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public,pg_temp as $$
declare
  s text:='prov-'||gen_random_uuid(); ref uuid; a zeus_arende; prov boolean[];
begin
  begin
    perform set_config('zeus.agarlarm_aktiv','nej',true);
    ref:=zeus_overlamna_476(s,'codex','Pröva fristen',now(),s);
    perform zeus_vakt_476(ref);
    select * into a from zeus_arende where id=ref;
    prov[1]:=a.ansvarig='claude' and a.skrivare_476='codex' and a.steg_476=1;
    prov[2]:=zeus_leveranskvittens_475(ref,'claude',a.leverans_sedan_475);
    prov[3]:=false;
    begin
      perform zeus_avsluta_476(ref,'klart');
    exception when check_violation then prov[3]:=true;
    end;
    perform zeus_overlamna_476(s,'codex','Fjärde varvet',now(),s,null,null,4);
    prov[4]:=exists(select from zeus_agarnotis where ref_id=ref and typ='overlamning')
      and exists(select from zeus_agarko_klass where bunt_prefix='overlamning476' and klass='agarundantag')
      and exists(select from zeus_agarbeslut where bunt='overlamning476:'||ref and status='vantar');
    prov[5]:=zeus_avsluta_476(ref,'pr:476');
    ref:=zeus_overlamna_476('pr:2147483646','om','Stannad PR',now(),s||'-pr',2147483646,now()-interval '25 hours');
    prov[6]:=exists(select from zeus_stopplista_476 where id=ref);
    select * into a from zeus_arende where id=ref;
    a.om_sedan_476:='2026-04-02 16:00+02';
    perform zeus_r6_476(a,'2026-04-07 09:59+02',true);
    prov[7]:=not exists(select from zeus_agarnotis where ref_id=ref);
    perform zeus_r6_476(a,'2026-04-07 10:00+02',true);
    prov[8]:=exists(select from zeus_agarnotis where ref_id=ref and typ='om_vantar')
      and exists(select from zeus_arende where signatur='om:'||ref);
    perform zeus_r6_476(a,'2026-04-07 16:00+02',true);
    prov[9]:=exists(select from zeus_agarnotis where ref_id=ref and typ='om_svarar_inte');
    prov[10]:=zeus_akut_476(ref,'datalacka') and exists(select from zeus_arende where id=ref);
    prov[11]:=not has_function_privilege('authenticated','public.zeus_akut_476(uuid,text)','execute')
      and not has_function_privilege('anon','public.zeus_agarlarm_476(text,uuid)','execute')
      and not has_function_privilege('service_role','public.zeus_selftest_inget_fastnar_476()','execute');
    raise exception using errcode='Z0476';
  exception when sqlstate 'Z0476' then null;
  end;
  return query select namn,coalesce(prov[i],false),i||'/11' from unnest(array[
    'reserv','kvittens','bevis','fjärde varvet','stängning','stopplista','påsk','fyra timmar',
    'arbetsdag','akut','rättigheter']) with ordinality t(namn,i);
end $$;
-- API-gräns
revoke all on function public.zeus_reserv_476(text) from public,anon,authenticated,service_role;
revoke all on function public.zeus_register_476() from public,anon,authenticated,service_role;
revoke all on function public.zeus_arbetsdag_476(date) from public,anon,authenticated,service_role;
revoke all on function public.zeus_arbetstid_476(timestamptz,timestamptz) from public,anon,authenticated,service_role;
revoke all on function public.zeus_ring_476() from public,anon,authenticated,service_role;
revoke all on function public.zeus_notis_476(uuid,text,text) from public,anon,authenticated,service_role;
revoke all on function public.zeus_akut_476(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.zeus_akut_476(uuid,text) to service_role;
revoke all on function public.zeus_agarlarm_476(text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.zeus_agarlarm_476(text,uuid) to service_role;
revoke all on function public.zeus_beslut_476(uuid) from public,anon,authenticated,service_role;
revoke all on function public.zeus_overlamna_476(text,text,text,timestamptz,text,int,timestamptz,int) from public,anon,authenticated,service_role;
grant execute on function public.zeus_overlamna_476(text,text,text,timestamptz,text,int,timestamptz,int) to service_role;
revoke all on function public.zeus_avsluta_476(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.zeus_avsluta_476(uuid,text) to service_role;
revoke all on function public.zeus_om_kvitto_476(uuid,timestamptz) from public,anon,authenticated,service_role;
grant execute on function public.zeus_om_kvitto_476(uuid,timestamptz) to service_role;
revoke all on function public.zeus_om_puls_476(text,bigint) from public,anon,authenticated,service_role;
grant execute on function public.zeus_om_puls_476(text,bigint) to service_role;
revoke all on function public.zeus_r6_476(public.zeus_arende,timestamptz,boolean) from public,anon,authenticated,service_role;
revoke all on function public.zeus_vakt_476(uuid) from public,anon,authenticated,service_role;
revoke all on function public.zeus_action_puls_476() from public,anon,authenticated,service_role;
grant execute on function public.zeus_action_puls_476() to service_role;
revoke all on function public.zeus_morgonrapport_476() from public,anon,authenticated,service_role;
grant execute on function public.zeus_morgonrapport_476() to service_role;
revoke all on function public.zeus_morgonvakt_476() from public,anon,authenticated,service_role;
revoke all on function public.zeus_selftest_inget_fastnar_476() from public,anon,authenticated,service_role;
