-- 346: K2. Byggbara startsteg ur det nekade uppdraget. Kräver 337 och 345.
do $start346$
declare
  fn regprocedure := 'public.zeus_startprofil_332(uuid)'::regprocedure;
  fore text := (select prosrc from pg_catalog.pg_proc where oid=fn);
  efter text := $profil346$
declare m zeus_malprofil; a zeus_projektanalys;
  t agent_tasks;
  hinder zeus_baslinjehinder_arenden_337;
  omgang integer;
  mall integer;
  svar jsonb;
  steg jsonb;
  gap jsonb;
  for_validering jsonb;
  framtid jsonb;
  index_fel integer;
  diagnos text;
begin
 select * into m from zeus_malprofil where project_id=p and status='gallande';
 if m.id is not null then return m; end if;
 select x.* into a from zeus_projektanalys x join zeus_projekt_underlag_ko k on k.project_id=x.project_id
 where x.project_id=p and x.status='vantar_svar' and x.mall_version>=4
   and x.rapport->>'format'='kort_v1' and x.omgang=k.omgang
 order by x.version desc limit 1;
 if a.id is not null then
  m.id:=a.id; m.project_id:=p; m.version:=a.version; m.status:='utkast';
  m.profil:=a.framtid; m.gap:=a.gap; m.analys_id:=a.id;
  return m;
 end if;

 -- Bara ett aktivt tekniskt ärende med tidigare verkställt ja och aktuell mall får ge en startprofil.
 select * into hinder from zeus_baslinjehinder_arenden_337 h
  where h.project_id=p and h.status='oppen' and h.kallsignatur=zeus_baslinjehinder_signatur_337();
 if not found then return null; end if;
 select k.omgang into omgang from zeus_projekt_underlag_ko k
  where k.project_id=p and not k.behovs and k.pagaende_omgang is null;
 if not found then return null; end if;
 mall := (zeus_promptmall('projekt_baseline')).version;
 select u.* into t from agent_tasks u where u.id=hinder.task_id and u.status='completed'
  and u.goal like '[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång '||omgang||' mall '||mall||' [KORT_STARTUNDERLAG_332] %'
  and not exists (
    select 1 from agent_events ny join agent_events gammal on gammal.id=hinder.event_id
    where ny.event_type='projektanalys_begard' and ny.data->>'project_id'=p::text
      and ny.id>gammal.id and ny.task_id is distinct from u.id);
 if not found or length(t.result)>12000 then return null; end if;
 select e.data->'orsaker'->>0 into diagnos from agent_events e
  where e.id=hinder.event_id and e.task_id=t.id and e.event_type='projektanalys_nekad'
    and e.data->>'project_id'=p::text and e.data->>'format'='kort_v1'
    and e.data->>'omgang'=omgang::text and e.data->>'mall'=mall::text
    and jsonb_typeof(e.data->'orsaker')='array' and jsonb_array_length(e.data->'orsaker')=1;
 index_fel := substring(diagnos from '^zeus_spärr: steg ([1-5]): kraver ska innehålla heltal för tidigare steg[.] Ange ägarfrågans nummer i vantar_pa[.]$')::int - 1;
 if index_fel is null then return null; end if;

 begin
  svar := substring(t.result from '(?s)```json\s*(\{.*\})\s*```')::jsonb;
  if svar is null or array(select k from jsonb_object_keys(svar) k order by k) is distinct from
    array['framtid','gap','rapport']::text[] then return null; end if;
  steg := svar->'gap'->index_fel;
  if steg->'kraver' is distinct from '["agarsvar"]'::jsonb or steg->>'typ' is distinct from 'agare'
     or steg->>'klass' is distinct from 'B' or steg->>'arbetsform' is distinct from 'agarbeslut'
     or jsonb_typeof(steg->'vantar_pa') is distinct from 'array'
     or jsonb_array_length(steg->'vantar_pa')=0 then return null; end if;
  framtid := (svar->'framtid') - 'agarens_direktiv' - 'agarens_ord';
  -- Tillfällig kopia för validering. Ägarsteget sparas eller används aldrig som byggunderlag.
  for_validering := jsonb_set(svar->'gap', array[index_fel::text,'kraver'], '[]');
  perform zeus_kort_rapport_kontroll_332(p,omgang,svar->'rapport');
  perform zeus_kort_framtid_kontroll_332(framtid,for_validering);
  perform zeus_avsikt_kontroll(p,omgang,svar->'rapport',framtid);
  if exists (select 1 from jsonb_array_elements(for_validering) x,
             jsonb_array_elements(x->'vantar_pa') q
             where (q#>>'{}')::int>jsonb_array_length(svar#>'{rapport,oppna_fragor}')) then return null; end if;
  select jsonb_agg(x order by ord) into gap from jsonb_array_elements(svar->'gap') with ordinality as s(x,ord)
   where x->>'typ'='bygg' and x->>'klass'='A' and x->>'arbetsform'='isolerad'
     and x->'kraver'='[]' and x->'vantar_pa'='[]';
 exception when raise_exception or data_exception then
  return null;
 end;
 if gap is null then return null; end if;
 m.id:=t.id; m.project_id:=p; m.version:=mall; m.status:='utkast';
 m.profil:=framtid; m.gap:=gap; m.analys_id:=t.id;
 return m;
end $profil346$;
begin
  if md5(fore) = 'efc498ff8831fbcca19d30889df79b05' then return; end if;
  if md5(fore) is distinct from '0adce1b0349ad21b7beff38e46dcb004' then
    raise exception '346: okänd startprofil';
  end if;
  if to_regclass('public.zeus_baslinjehinder_arenden_337') is null
     or to_regprocedure('public.zeus_baslinjehinder_signatur_337()') is null
     or (select md5(prosrc) from pg_catalog.pg_proc
         where oid=to_regprocedure('public.zeus_kort_framtid_kontroll_332(jsonb,jsonb)'))
        is distinct from 'edfb9c4d15df321f9c0e779a41ec5a52' then
    raise exception '346: kräver den granskade 337/345-kedjan';
  end if;
  execute replace(pg_get_functiondef(fn), fore, efter);
end
$start346$;

create or replace function public.zeus_selftest_k2_346()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path=public as $prov$
 select 'startprofil utan projekt stängd',
  public.zeus_startprofil_332(null) is null
  and not has_function_privilege('authenticated','public.zeus_startprofil_332(uuid)','execute')
  and not has_function_privilege('anon','public.zeus_startprofil_332(uuid)','execute'), null::text;
$prov$;
revoke all on function public.zeus_selftest_k2_346() from public,anon,authenticated,service_role;
