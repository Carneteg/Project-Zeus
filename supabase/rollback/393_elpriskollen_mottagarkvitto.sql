-- Återställ den exakta 392-funktionen. Kvittotabellen innehåller bara det syntetiska provspåret.
do $aterstall393$
declare
  fn constant regprocedure := 'public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)'::regprocedure;
  ddl text;
  src text;
begin
  select prosrc into src from pg_proc where oid = fn;
  if encode(sha256(convert_to(src,'UTF8')),'hex') is distinct from '61a13e8beac069167b6bae421df14ce464f637e8ba2bcf3528777dc8429845db' then
    raise exception 'aterstall393: oväntad källa för 392:s rapportfunktion';
  end if;
  ddl := pg_get_functiondef(fn);
  ddl := replace(ddl, $kalla$     (code<>'produktprov_klart' and w.forsok>=3 and w.resultat->>'code'=code) then$kalla$, $ny$     (w.forsok>=3 and w.resultat->>'code'=code) then$ny$);
  ddl := replace(ddl, $kalla$    nasta_at=case when code='produktprov_klart' then 'infinity'::timestamptz
                 else clock_timestamp()+least(w.forsok,12)*interval '5 minutes' end
$kalla$, $ny$    nasta_at=clock_timestamp()+least(w.forsok,12)*interval '5 minutes'
$ny$);
  ddl := replace(ddl, $kalla$                    when har_mottagarkvitto then 'produktprov_klart'
                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;$kalla$, $ny$                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;$ny$);
  ddl := replace(ddl, $kalla$      if idx=3 and e->>'status'='pass' then
        if code <> 'produktprov_klart'
           or (public.zeus_besok_prov_las_393(p_arende,p_lease,(p_rapport->>'kvitto_id')::uuid,release)->>'code')
               is distinct from 'received' then
          raise exception '393: K4 saknar aktuell betrodd mottagarrad';
        end if;
        har_mottagarkvitto := true;
      end if;
      har_fel:=har_fel or e->>'status'='fail';$kalla$, $ny$      har_fel:=har_fel or e->>'status'='fail';$ny$);
  ddl := replace(ddl, $kalla$         or jsonb_typeof(e->'detail') is distinct from 'string'$kalla$, $ny$         or (idx=3 and e->>'status'='pass') or jsonb_typeof(e->'detail') is distinct from 'string'$ny$);
  ddl := replace(ddl, $kalla$  if code in ('produktkrav_underkant','produktprov_ofullstandigt','mottagarkvitto_saknas','produktprov_klart') then$kalla$, $ny$  if code in ('produktkrav_underkant','produktprov_ofullstandigt','mottagarkvitto_saknas') then$ny$);
  ddl := replace(ddl, $kalla$     or (p_rapport-array['code','fynd','nasta','bindning','release','kvitto_id']) <> '{}'::jsonb
     or ((p_rapport ? 'kvitto_id') is distinct from (p_rapport->>'code' = 'produktprov_klart'))
     or ((p_rapport ? 'kvitto_id') and coalesce(p_rapport->>'kvitto_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')$kalla$, $ny$     or (p_rapport-array['code','fynd','nasta','bindning','release']) <> '{}'::jsonb$ny$);
  ddl := replace(ddl, $kalla$  har_fel boolean := false;
  har_mottagarkvitto boolean := false;
$kalla$, $ny$  har_fel boolean := false;
$ny$);
  execute ddl;
  select prosrc into src from pg_proc where oid = fn;
  if encode(sha256(convert_to(src,'UTF8')),'hex') is distinct from 'cfc02e7b9941c11ae1736694e0cc2e6523900e595bf59b21887f316ecd53b80c' then
    raise exception 'aterstall393: rapportfunktionens nya källa avviker';
  end if;
end $aterstall393$;

-- Bevara de tekniska mottagarraderna i den befintliga revisionsloggen.
lock table public.zeus_besok_prov_393 in access exclusive mode;
insert into public.agent_events(event_type,data)
select 'besok_prov_aterstallt_393', jsonb_build_object('kvitto_id',id,'arende_id',arende_id,
  'project_id',project_id,'release',release,'mottagna',mottagna,'mottagen_at',mottagen_at)
from public.zeus_besok_prov_393 where mottagna > 0;
drop function public.zeus_selftest_elpriskollen_mottagarkvitto_393();
drop function public.zeus_besok_prov_las_393(uuid,uuid,uuid,jsonb);
drop function public.zeus_besok_prov_motta_393(text,text,text,text);
drop function public.zeus_besok_prov_forbered_393(uuid,uuid,jsonb,text);
drop function public.zeus_besok_prov_bindning_393(uuid,uuid);
drop table public.zeus_besok_prov_393;
drop function public.zeus_besok_prov_ateruppta_393(uuid);
drop table public.zeus_besok_prov_mal_393;
alter table public.zeus_projektslut_prov_392 drop column mottagaromtag_393;
