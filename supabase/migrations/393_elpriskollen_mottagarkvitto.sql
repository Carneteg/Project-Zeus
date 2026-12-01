-- 393: Elpriskollens kortlivade syntetiska mottagarkvitto för produktkrav K4.
-- En aktiv 392-lease och exakt registrerad release behövs vid alla tre stegen.
-- Raden bär endast tekniska uppgifter och ingår aldrig i 091:s besöksmätning.
-- Registreringen gäller endast den produkt vars ordinarie klient har den här
-- mottagaren. Rätt att anropa tjänstens RPC ger ingen rätt att lägga till mål.
create table public.zeus_besok_prov_mal_393 (slug text primary key);
alter table public.zeus_besok_prov_mal_393 enable row level security;
revoke all on public.zeus_besok_prov_mal_393 from public, anon, authenticated, service_role;
insert into public.zeus_besok_prov_mal_393 (slug) values ('elpriskollen');

create table public.zeus_besok_prov_393 (
  arende_id uuid primary key references public.zeus_arende(id),
  lease uuid not null,
  project_id uuid not null references public.board_projects(id),
  id uuid not null unique default gen_random_uuid(),
  bindning text not null,
  slug text not null,
  release jsonb not null,
  markor_hash bytea not null unique check (octet_length(markor_hash) = 32),
  skapad_at timestamptz not null default clock_timestamp(),
  forfaller_at timestamptz not null,
  mottagen_at timestamptz,
  mottagna smallint not null default 0 check (mottagna between 0 and 2),
  check (forfaller_at > skapad_at),
  check ((mottagen_at is null) = (mottagna = 0))
);
alter table public.zeus_besok_prov_393 enable row level security;
revoke all on public.zeus_besok_prov_393 from public, anon, authenticated, service_role;

-- Samma låsordning som 392, följd av den lokala kvittoraden vid skrivning.
create function public.zeus_besok_prov_bindning_393(p_arende uuid, p_lease uuid)
returns jsonb language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare
  w public.zeus_projektslut_prov_392;
  v jsonb;
  pid uuid;
  v_slug text;
begin
  if p_arende is null or p_lease is null then return null; end if;
  select project_id into pid from public.zeus_projektslut_prov_392 where arende_id = p_arende;
  v := public.zeus_projektslut_bindning_392(pid);
  if v is null or v->>'arende_id' is distinct from p_arende::text then return null; end if;
  select * into w from public.zeus_projektslut_prov_392 where arende_id = p_arende for share nowait;
  if w.lease is distinct from p_lease or w.lease_till <= clock_timestamp()
     or w.bindning is distinct from v->>'digest' then return null; end if;
  select b.slug into v_slug from public.zeus_projektbyggen b
    join public.zeus_besok_prov_mal_393 m on m.slug = b.slug
    where b.project_id = pid for share of m nowait;
  if v_slug is null then return null; end if;
  return v || jsonb_build_object('lease_till', w.lease_till, 'leased_at', w.startad_at, 'mottagar_slug', v_slug);
exception when lock_not_available then
  return null;
end $$;

create function public.zeus_besok_prov_forbered_393(p_arende uuid, p_lease uuid, p_release jsonb, p_markor text)
returns jsonb language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v jsonb;
  v_id uuid;
  v_pid uuid;
  v_slug text;
  v_fore timestamptz;
  v_nu timestamptz;
  v_frist timestamptz;
  v_hash bytea;
begin
  if coalesce(p_markor, '') !~ '^[a-f0-9]{32}\.[a-f0-9]{64}$'
     or left(p_markor,32) is distinct from left(encode(sha256(convert_to(p_lease::text,'UTF8')),'hex'),32)
     or jsonb_typeof(p_release) is distinct from 'object' then
    return jsonb_build_object('code','inconclusive');
  end if;
  v := public.zeus_besok_prov_bindning_393(p_arende, p_lease);
  if v is null
     or not (p_release ?& array['deployment_id','sha','before_at','alias','project_id','repo_id','team_id','deployment_url'])
     or p_release - array['deployment_id','sha','before_at','alias','project_id','repo_id','team_id','deployment_url'] <> '{}'::jsonb
     or coalesce(p_release->>'deployment_id', '') !~ '^dpl_[A-Za-z0-9]{1,120}$'
     or coalesce(p_release->>'deployment_url','') !~ '^https://[a-z0-9][a-z0-9-]*\.vercel\.app$'
     or p_release->>'deployment_url' = v#>>'{underlag,produktionsadress}'
     or p_release->>'alias' is distinct from substring(v#>>'{underlag,produktionsadress}' from 9)
     or coalesce(p_release->>'alias','') !~ '^[a-z0-9][a-z0-9-]*\.vercel\.app$'
     or exists (select 1 from jsonb_each(p_release) r where jsonb_typeof(r.value) is distinct from 'string')
     or p_release->>'sha' is distinct from v#>>'{underlag,slutlig_mergad_sha}'
     or coalesce(p_release->>'sha','') !~ '^[a-f0-9]{40}$'
     or p_release->>'project_id' is distinct from v#>>'{underlag,vercel_projekt}'
     or p_release->>'repo_id' is distinct from v#>>'{underlag,repo_id}'
     or p_release->'team_id' is distinct from v->'team_id'
     or coalesce(p_release->>'project_id','') !~ '^prj_[A-Za-z0-9]{1,120}$'
     or coalesce(p_release->>'repo_id','') !~ '^[1-9][0-9]{0,18}$'
     or coalesce(p_release->>'team_id','') !~ '^team_[A-Za-z0-9]{1,120}$'
     or coalesce(p_release->>'before_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z$' then
    return jsonb_build_object('code','inconclusive');
  end if;
  v_nu := clock_timestamp();
  v_fore := (p_release->>'before_at')::timestamptz;
  v_frist := least((v->>'lease_till')::timestamptz, v_nu + interval '2 minutes');
  if v_fore < (v->>'leased_at')::timestamptz or v_fore > v_nu or v_frist <= v_nu then
    return jsonb_build_object('code','inconclusive');
  end if;
  v_pid := (v->>'project_id')::uuid;
  v_slug := v->>'mottagar_slug';
  if p_release->>'deployment_url' = 'https://zeus-' || v_slug || '.vercel.app'
     or p_release->>'deployment_url' = 'https://' || v_slug || '.' ||
           nullif(public.zeus_installning('projekt.doman') #>> '{}','') then
    return jsonb_build_object('code','inconclusive');
  end if;
  v_hash := sha256(convert_to(p_markor, 'UTF8'));
  insert into public.zeus_besok_prov_393 as p
    (arende_id, lease, project_id, bindning, slug, release, markor_hash, skapad_at, forfaller_at)
    values (p_arende, p_lease, v_pid, v->>'digest', v_slug, p_release, v_hash, v_nu, v_frist)
    on conflict (arende_id) do update set
      id = excluded.id, lease = excluded.lease, project_id = excluded.project_id, bindning = excluded.bindning,
      slug = excluded.slug, release = excluded.release, markor_hash = excluded.markor_hash,
      skapad_at = excluded.skapad_at, forfaller_at = excluded.forfaller_at, mottagen_at = null, mottagna = 0
    where p.lease is distinct from excluded.lease
    returning id into v_id;
  if v_id is null then
    select id into v_id from public.zeus_besok_prov_393
    where arende_id = p_arende and lease = p_lease and project_id = v_pid and bindning = v->>'digest'
      and release = p_release and markor_hash = v_hash and forfaller_at > clock_timestamp();
  end if;
  return case when v_id is null then jsonb_build_object('code','inconclusive')
         else jsonb_build_object('code','armed','kvitto_id',v_id) end;
exception when unique_violation or invalid_datetime_format or datetime_field_overflow then
  return jsonb_build_object('code','inconclusive');
end $$;

-- Edge skickar bara den på förhand bundna URL:en, ursprung och markör.
-- En annan adress eller markör skapar inget kvitto. Ett replay får aldrig grönt.
create function public.zeus_besok_prov_motta_393(p_slug text, p_origin text, p_url text, p_markor text)
returns boolean language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  p public.zeus_besok_prov_393;
  v jsonb;
begin
  if coalesce(p_markor,'') !~ '^[a-f0-9]{32}\.[a-f0-9]{64}$' then return false; end if;
  select * into p from public.zeus_besok_prov_393
    where markor_hash = sha256(convert_to(p_markor,'UTF8')) and forfaller_at > clock_timestamp();
  if not found or p.slug is distinct from p_slug or p.release->>'deployment_url' is distinct from p_origin
     or p_url is distinct from (p_origin || '/?utm_source=zeus-helhetsprov-v1&utm_content=' || p_markor) then
    return false;
  end if;
  v := public.zeus_besok_prov_bindning_393(p.arende_id, p.lease);
  if v is null or v->>'digest' is distinct from p.bindning or v->>'project_id' is distinct from p.project_id::text
     or v->>'mottagar_slug' is distinct from p.slug then
    return false;
  end if;
  update public.zeus_besok_prov_393 as r
    set mottagen_at = coalesce(r.mottagen_at, clock_timestamp()), mottagna = least(r.mottagna + 1, 2)
    where r.arende_id = p.arende_id and r.id = p.id and r.lease = p.lease and r.bindning = p.bindning
      and r.forfaller_at > clock_timestamp() and r.mottagna < 2;
  return found;
end $$;

create function public.zeus_besok_prov_las_393(p_arende uuid, p_lease uuid, p_kvitto uuid, p_release jsonb)
returns jsonb language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  p public.zeus_besok_prov_393;
  v jsonb;
  v_efter timestamptz;
begin
  if jsonb_typeof(p_release) is distinct from 'object'
     or coalesce(p_release->>'after_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z$' then
    return jsonb_build_object('code','inconclusive');
  end if;
  v := public.zeus_besok_prov_bindning_393(p_arende, p_lease);
  if v is null then return jsonb_build_object('code','inconclusive'); end if;
  select * into p from public.zeus_besok_prov_393
    where id = p_kvitto and arende_id = p_arende and lease = p_lease and bindning = v->>'digest'
      and project_id::text = v->>'project_id' and slug = v->>'mottagar_slug' and forfaller_at > clock_timestamp();
  v_efter := (p_release->>'after_at')::timestamptz;
  if p.id is null or p_release - 'after_at' is distinct from p.release or p.mottagna <> 1
     or p.mottagen_at < (p.release->>'before_at')::timestamptz
     or p.mottagen_at > v_efter or v_efter > clock_timestamp() then
    return jsonb_build_object('code','inconclusive');
  end if;
  return jsonb_build_object('code','received','kvitto_id',p.id,'mottagen_at',p.mottagen_at);
exception when invalid_datetime_format or datetime_field_overflow then
  return jsonb_build_object('code','inconclusive');
end $$;

revoke all on function public.zeus_besok_prov_bindning_393(uuid,uuid),
  public.zeus_besok_prov_forbered_393(uuid,uuid,jsonb,text), public.zeus_besok_prov_motta_393(text,text,text,text),
  public.zeus_besok_prov_las_393(uuid,uuid,uuid,jsonb) from public, anon, authenticated, service_role;
grant execute on function public.zeus_besok_prov_forbered_393(uuid,uuid,jsonb,text),
  public.zeus_besok_prov_motta_393(text,text,text,text), public.zeus_besok_prov_las_393(uuid,uuid,uuid,jsonb) to service_role;

-- Den nya arbetaren får återöppna en redan blockerad mottagning en gång per
-- aktuell versionsbindning. Den tidigare rapporten och ärendehistoriken bevaras.
alter table public.zeus_projektslut_prov_392
  add column mottagaromtag_393 text[] not null default array[]::text[];

create function public.zeus_besok_prov_ateruppta_393(p_projekt uuid)
returns jsonb language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_bindning_392(p_projekt);
  v_arende uuid;
begin
  if v is null or not exists (
    select 1 from public.zeus_projektbyggen b
    join public.zeus_besok_prov_mal_393 m on m.slug = b.slug
    where b.project_id = p_projekt
  ) then
    return jsonb_build_object('code','idle');
  end if;
  v_arende := (v->>'arende_id')::uuid;
  perform 1 from public.zeus_projektslut_prov_392 where arende_id = v_arende for update nowait;
  update public.zeus_projektslut_prov_392 w
     set nasta_at = clock_timestamp(), mottagaromtag_393 = array_append(w.mottagaromtag_393, w.bindning)
   where w.arende_id = v_arende and w.project_id = p_projekt and w.bindning = v->>'digest'
     and (w.lease is null or w.lease_till <= clock_timestamp())
     and w.resultat->>'code' = 'mottagarkvitto_saknas' and w.nasta_at = 'infinity'::timestamptz
     and not (w.bindning = any(w.mottagaromtag_393));
  return jsonb_build_object('code',case when found then 'reopened' else 'idle' end);
exception when lock_not_available then
  return jsonb_build_object('code','idle');
end $$;
revoke all on function public.zeus_besok_prov_ateruppta_393(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_besok_prov_ateruppta_393(uuid) to service_role;

-- 392 godtar K4 endast med verifierad kvittorad i samma DB-transaktion.
do $installera393$
declare
  fn constant regprocedure := 'public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)'::regprocedure;
  ddl text;
  src text;
begin
  select prosrc into src from pg_proc where oid = fn;
  if encode(sha256(convert_to(src,'UTF8')),'hex') is distinct from 'cfc02e7b9941c11ae1736694e0cc2e6523900e595bf59b21887f316ecd53b80c' then
    raise exception 'installera393: oväntad källa för 392:s rapportfunktion';
  end if;
  ddl := pg_get_functiondef(fn);
  ddl := replace(ddl, $kalla$  har_fel boolean := false;
$kalla$, $ny$  har_fel boolean := false;
  har_mottagarkvitto boolean := false;
$ny$);
  ddl := replace(ddl, $kalla$     or (p_rapport-array['code','fynd','nasta','bindning','release']) <> '{}'::jsonb$kalla$, $ny$     or (p_rapport-array['code','fynd','nasta','bindning','release','kvitto_id']) <> '{}'::jsonb
     or ((p_rapport ? 'kvitto_id') is distinct from (p_rapport->>'code' = 'produktprov_klart'))
     or ((p_rapport ? 'kvitto_id') and coalesce(p_rapport->>'kvitto_id','') !~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$')$ny$);
  ddl := replace(ddl, $kalla$  if code in ('produktkrav_underkant','produktprov_ofullstandigt','mottagarkvitto_saknas') then$kalla$, $ny$  if code in ('produktkrav_underkant','produktprov_ofullstandigt','mottagarkvitto_saknas','produktprov_klart') then$ny$);
  ddl := replace(ddl, $kalla$         or (idx=3 and e->>'status'='pass') or jsonb_typeof(e->'detail') is distinct from 'string'$kalla$, $ny$         or jsonb_typeof(e->'detail') is distinct from 'string'$ny$);
  ddl := replace(ddl, $kalla$      har_fel:=har_fel or e->>'status'='fail';$kalla$, $ny$      if idx=3 and e->>'status'='pass' then
        if code <> 'produktprov_klart'
           or (public.zeus_besok_prov_las_393(p_arende,p_lease,(p_rapport->>'kvitto_id')::uuid,release)->>'code')
               is distinct from 'received' then
          raise exception '393: K4 saknar aktuell betrodd mottagarrad';
        end if;
        har_mottagarkvitto := true;
      end if;
      har_fel:=har_fel or e->>'status'='fail';$ny$);
  ddl := replace(ddl, $kalla$                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;$kalla$, $ny$                    when har_mottagarkvitto then 'produktprov_klart'
                    else 'mottagarkvitto_saknas' end) then raise exception '392: fel sammanvägning'; end if;$ny$);
  ddl := replace(ddl, $kalla$    nasta_at=clock_timestamp()+least(w.forsok,12)*interval '5 minutes'
$kalla$, $ny$    nasta_at=case when code='produktprov_klart' then 'infinity'::timestamptz
                 else clock_timestamp()+least(w.forsok,12)*interval '5 minutes' end
$ny$);
  ddl := replace(ddl, $kalla$     (w.forsok>=3 and w.resultat->>'code'=code) then$kalla$, $ny$     (code<>'produktprov_klart' and w.forsok>=3 and w.resultat->>'code'=code) then$ny$);
  execute ddl;
  select prosrc into src from pg_proc where oid = fn;
  if encode(sha256(convert_to(src,'UTF8')),'hex') is distinct from '61a13e8beac069167b6bae421df14ce464f637e8ba2bcf3528777dc8429845db' then
    raise exception 'installera393: rapportfunktionens nya källa avviker';
  end if;
end $installera393$;

create function public.zeus_selftest_elpriskollen_mottagarkvitto_393()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = pg_catalog, public, pg_temp as $$
  select 'Mottagaren skriver genom tjänste-RPC',
    has_function_privilege('service_role','public.zeus_besok_prov_motta_393(text,text,text,text)','execute')
    and not has_function_privilege('anon','public.zeus_besok_prov_motta_393(text,text,text,text)','execute')
    and not has_function_privilege('authenticated','public.zeus_besok_prov_motta_393(text,text,text,text)','execute'),
    null::text
  union all
  select 'Provtabellen och hjälparna är privata',
    not has_table_privilege('service_role','public.zeus_besok_prov_393','select,insert,update,delete')
    and not has_table_privilege('authenticated','public.zeus_besok_prov_393','select')
    and not exists (
      select 1 from unnest(array['anon','authenticated','service_role']) as r(roll)
      where has_table_privilege(r.roll::name,'public.zeus_besok_prov_mal_393','select,insert,update,delete,truncate')
    )
    and not has_function_privilege('service_role','public.zeus_besok_prov_bindning_393(uuid,uuid)','execute'),
    null::text
  union all
  select 'Rapportgrinden läser den riktiga mottagarraden',
    position('public.zeus_besok_prov_las_393' in
      pg_get_functiondef('public.zeus_projektslut_rapportera_392(uuid,uuid,jsonb)'::regprocedure)) > 0,
    null::text;
$$;
revoke all on function public.zeus_selftest_elpriskollen_mottagarkvitto_393() from public, anon, authenticated, service_role;
