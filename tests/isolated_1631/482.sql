-- Endast det privata, syntetiska 1631-klustret. Ingen migrationsfil.
do $$ begin
  if current_database() <> 'zeus_selftest_1631' or current_setting('listen_addresses') <> ''
     or current_user <> 'qa_local' then raise exception 'Endast lokalt prov'; end if;
end $$;

-- Låst ögonblicksbild från provutföraren före QA. Aldrig en del av QA-svaret.
create table public.provbindning_482(
  order_id uuid primary key, task_id uuid unique not null,
  bestallning jsonb not null, kvitto jsonb not null, provkrav jsonb not null,
  publicerad text not null, matning jsonb not null,
  kravversion int not null, kravhash text
);
alter table public.provbindning_482 enable row level security;
revoke all on public.provbindning_482 from public, anon, authenticated, service_role;

-- En enda tillåten källa härleds ur hela orderraden, oberoende av modellens svar.
create function public.radbevis_482(u jsonb, n int) returns jsonb
language plpgsql immutable set search_path=public,pg_temp as $$
declare
  t text := btrim(u#>>array['krav',(n-1)::text,'text']);
  f jsonb := u#>'{kvitto,webblasarprov,fakta}';
  m jsonb := u#>array['matning','K'||n];
  p jsonb := u#>'{provkrav,krav}';
  a text[]; path text; kr jsonb; id text; v jsonb; target jsonb := 'true';
  op text := '='; ok boolean; kind text;
  konflikt constant jsonb := '{"konflikt":true}';
  page boolean := m->>'sida'='/' and m->'last'='true';
begin
  if t ~* '\[[[:space:]]+QA' then return konflikt; end if;
  if t is null or t='' or jsonb_typeof(p) is distinct from 'array' then return null; end if;
  -- Läs kvittot först. En brist i radbindningen får inte radera en observation.
  if t ~ '^(FLÖDE|WEBBPROV):' then
    if t ~ '\[QA' then return null; end if;
    kr := case when t like 'FLÖDE:%' then zeus_flodesprov_regler_437(array[t])
               else zeus_webbprov_krav_400(array[t]) end -> 0;
    id := kr->>'id';
    kind := kr->>'typ';
    if id is null or id ~ '^qa_k'
       or (select count(*) from jsonb_array_elements(p) x where x->>'id'=id)<>1
       or not exists(select from jsonb_array_elements(p) x where x=kr)
       or (select count(*) from jsonb_array_elements(u->'krav') x
           where btrim(x->>'text') ~ ('^(WEBBPROV|FLÖDE): '||id||' [|]'))<>1
       then return null; end if;
    path := 'fakta.'||kind||'.'||id;
    v := f#>array[kind,id];
    if v is not null and (m->'bestallning' is distinct from kr
        or m->'observerat' is distinct from v) then return konflikt; end if;
    if kind='flode' then
      if v='true' then
        if m->'utforda' is distinct from kr->'steg' or (f->'flode_orsak') ? id then return null; end if;
      elsif v='false' then
        if m->>'feltyp' is distinct from 'produkt' or m->'upprepat' is distinct from 'true'
           or coalesce(m->>'steg','') !~ '^[1-8]$'
           or kr->'steg'->((m->>'steg')::int-1) is null
           or coalesce(f#>>array['flode_orsak',id],'') !~ '[[:alnum:]]'
           or f#>array['flode_orsak',id] is distinct from m->'avvikelse'
           or (m->>'avvikelse') ~* '(timeout|startfel|webbläsare|avstängd)' then return null; end if;
      end if;
    elsif v is not null and page is not true then return konflikt; end if;
  elsif t ~* '\[QA' then
    a := regexp_match(t,'^(.+) \[QA ([a-z0-9_.]+) (>=|<=|=|<|>) (true|false|-?(?:0|[1-9][0-9]{0,8}))\]$');
    if a is null or a[1] ~* '\[QA' then return null; end if;
    path := a[2]; op := a[3]; target := a[4]::jsonb;
    v := u#>(array['kvitto','webblasarprov']||string_to_array(path,'.'));
    if jsonb_typeof(target)='boolean' then
      if op<>'=' or n>5 or path<>'fakta.webbprov.qa_k'||n
         or a[1] !~ '^(HTML-(text|titel|beskrivning) / [|] [^[:space:]].*|HTTP-status /( status)?)$'
         or exists(select from jsonb_array_elements(p) x where x->>'id' ~ '^qa_k')
         then return null; end if;
    elsif path='fakta.http_status' then
      if a[1] !~ '^HTTP-status /( status)?$'
         or v::text !~ '^[1-5][0-9]{2}$' then return null; end if;
    elsif path in ('priser','fakta.priser') then
      if (a[1] !~ '^Priser /( antal)?$' and a[1]<>'Priser / '||target::text) or v::text !~ '^[0-9]+$'
         then return null; end if;
      -- Noll kan vara producentens standardvärde utan en räkning.
      if v='0' and m->'observerat'=v and m->>'rad'=t and not (m ? 'antal') then return null; end if;
      if v is not null and (m->'antal' is distinct from v or f->'priser' is distinct from v)
        then return konflikt; end if;
    else return null; end if;
    if v is not null and (page is not true or
         (path='fakta.http_status' and m->>'status_sida' is distinct from '/')) then
      return konflikt;
    end if;
  else
    if t ~* '^(flöde|webbprov)\s*:' then return null; end if;
    path := 'fakta.markorer.zeus-bevis-k'||n;
    v := f#>array['markorer','zeus-bevis-k'||n];
    target := to_jsonb('Zeus körde provet som visar hela kravet: grönt på mergad version'::text);
    if v is distinct from target or m->'andrad_provfil' is distinct from 'true'
       or m->'hela_raden' is distinct from 'true' or m->'gront_head' is distinct from u#>'{order,head}'
       or coalesce(m->>'head_trad','') !~ '^[a-f0-9]{40}$'
       or m->'head_trad' is distinct from m->'merge_trad' then return null; end if;
  end if;
  if v is null then return null; end if;
  if jsonb_typeof(v) is distinct from jsonb_typeof(target) or m->'observerat' is distinct from v
     or m->>'rad' is distinct from t or m->'konflikt' is distinct from 'false'
     or m->>'kalla' is distinct from 'kvitto.webblasarprov.'||path then return konflikt; end if;
  ok := case op when '=' then v=target when '>' then v>target when '<' then v<target
        when '>=' then v>=target when '<=' then v<=target end;
  if ok and position('[QA ' in t)>0 and (f->'markorer') ? ('qa-orsak-k'||n) then
    return konflikt;
  end if;
  return jsonb_build_object('belagg','kvitto.webblasarprov.'||path,'varde',v,
         'utfall',case when ok then 'uppfyllt' else 'ej_uppfyllt' end);
end $$;
revoke all on function public.radbevis_482(jsonb,int) from public,anon,authenticated,service_role;

create function public.zeus_qa_matfel_482(u jsonb,s jsonb) returns text[]
language plpgsql immutable set search_path=public,pg_temp as $$
declare
  r jsonb; e jsonb; k text; fel text[]:='{}';
begin
  if jsonb_typeof(u->'krav') is distinct from 'array' or jsonb_typeof(s->'krav') is distinct from 'array'
     or u->'bunden' is distinct from 'true' then return array['482: obundet underlag']; end if;
  if jsonb_array_length(u->'krav') not between 1 and 10
     or jsonb_array_length(u->'krav')<>jsonb_array_length(s->'krav') then return array['482: antal']; end if;
  for i in 1..jsonb_array_length(u->'krav') loop
    k := 'K'||i;
    select value into r from jsonb_array_elements(s->'krav') where value->>'id'=k;
    e := radbevis_482(u,i);
    if r is null or u->'krav'->(i-1)->>'id' is distinct from k then
      fel := array_append(fel,k||' saknas');
    elsif e ? 'konflikt' then
      fel := array_append(fel,k||' har motstridiga bevis');
    elsif e is null then
      if r->>'utfall' is distinct from 'kan_ej_provas' or r ? 'varde'
         or r->>'belagg' is distinct from 'krav['||(i-1)||'].text'
         or jsonb_typeof(r->'orsak') is distinct from 'string'
         or length(btrim(r->>'orsak')) not between 5 and 300 or r->>'orsak' !~ '[[:alnum:]]' then
        fel := array_append(fel,k||' behöver egen orsak utan värde');
      end if;
    elsif r ? 'orsak' or r->'varde' is distinct from e->'varde'
       or r->'belagg' is distinct from e->'belagg' or r->'utfall' is distinct from e->'utfall' then
      fel := array_append(fel,k||' fel källa, värde eller utfall');
    end if;
  end loop;
  return fel;
end $$;
revoke all on function public.zeus_qa_matfel_482(jsonb,jsonb) from public,anon,authenticated,service_role;

-- Samma lås före och efter ändring som i 482 för de tre oförändrade bytena.
do $$
declare src text;
begin
  src:=pg_get_functiondef('public.zeus_qa_underlag_415(uuid)'::regprocedure);
  if md5(src)<>'8f28f6aeddfc85a1cda6f68c13b00ab1' then raise exception '482: okänd källa zeus_qa_underlag_415(uuid)'; end if;
  src:=replace(src,$a$left(x.t, 300)$a$,$b$o.klart_nar[x.n]$b$);
  src:=replace(src,$a$unnest(coalesce(o.klart_nar, '{}')) with ordinality x(t, n)$a$,$b$generate_series(1,cardinality(o.klart_nar)) x(n)$b$);
  if md5(src)<>'75ba97391b9617b56b33c4efc5b25b10' then raise exception '482: fel byte zeus_qa_underlag_415(uuid)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_rollpaket_415()'::regprocedure);
  if md5(src)<>'7ff79c92363a38e0bc0072be0755f13a' then raise exception '482 kräver 541'; end if;
  src:=replace(src,'Markören zeus-bevis-k<n>',
    'Svara på varje krav i underlaget med exakt belagg och observerat varde från radbevis. Vid bortfall ange kan_ej_provas, belagg krav[i].text med index från noll och konkret orsak utan varde. Markören zeus-bevis-k<n>');
  if md5(src)<>'f36819727bc8d517354e28da97f3825e' then raise exception '482: rollpaket'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_vack_415(uuid,text)'::regprocedure);
  if md5(src)<>'9f59c9631915d1f9289c1f522c11fe64' then raise exception '482: okänd källa zeus_qa_vack_415(uuid,text)'; end if;
  src:=replace(src,$a$och belagg: en sökväg i underlaget och värdet, högst 200 tecken$a$,$b$och belagg som sökväg, högst 200 tecken, samt varde eller orsak enligt rollpaketet$b$);
  if md5(src)<>'f70547eabb4d0a48c910fd2d74f3ca5e' then raise exception '482: fel byte zeus_qa_vack_415(uuid,text)'; end if;
  execute src;
  src:=pg_get_functiondef('public.zeus_qa_kontroll_415(jsonb,jsonb)'::regprocedure);
  if md5(src)<>'9e34d4aae625b133cb7fd699e28c01af' then raise exception '482: okänd källa zeus_qa_kontroll_415(jsonb,jsonb)'; end if;
  src:=replace(src,$a$  return jsonb_build_object('godkand', cardinality(o)$a$,$b$  if cardinality(o)=0 then o:=zeus_qa_matfel_482(p_underlag,p_svar); end if;
  return jsonb_build_object('godkand', cardinality(o)$b$);
  if md5(src)<>'bafc52fea68de5555ec7c722532e9808' then raise exception '482: fel byte zeus_qa_kontroll_415(jsonb,jsonb)'; end if;
  execute src;
end $$;

alter function public.zeus_qa_underlag_415(uuid) rename to fulltext_482;
revoke all on function public.fulltext_482(uuid) from public,anon,authenticated,service_role;
create function public.zeus_qa_underlag_415(p_order uuid) returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare
  u jsonb := fulltext_482(p_order);
  o zeus_byggorder;
  k zeus_projekt_leveranskvitton;
  b provbindning_482;
begin
  select * into o from zeus_byggorder where id=p_order;
  select * into k from zeus_projekt_leveranskvitton where order_id=p_order;
  select * into b from provbindning_482 where order_id=p_order;
  if zeus_leveranskvitto_ersatt_400(p_order) or not exists(select from zeus_byggplaner pl
      where pl.id=o.plan_id and pl.project_id=o.project_id
      and pl.status in ('godkand','klar')) then return u; end if;
  if (b.bestallning=to_jsonb(o) and b.kvitto=to_jsonb(k) and b.provkrav=u->'provkrav'
      and k.project_id=o.project_id and o.plan_id is not null
      and exists(select from agent_tasks t where t.id=o.task_id and t.projekt_id=o.project_id
        and t.kravversion=b.kravversion and (t.kravversion=0)=(t.kravhash is null)
        and t.kravhash is not distinct from b.kravhash)
      and o.del_nr>0 and o.forsok>=0 and o.pr_nummer=k.pr_nummer and o.pr_nummer>0
      and o.status='godkand' and o.head_sha ~ '^[0-9a-f]{40}$'
      and o.head_sha=k.granskad_sha and k.head_sha=o.head_sha and k.last_commit is not null
      and b.publicerad=k.mergad_sha and b.publicerad ~ '^[0-9a-f]{40}$'
      and k.status in ('klar','ofullstandig') and (k.status<>'klar' or k.webblasarprov->'gick'='true')
      and k.vercel_status='klar' and k.adress=k.projekt_url and length(k.adress)>0
      and length(k.nyckel)>0 and k.uppdaterad_at>=k.webblasarprov_at
      and u#>'{kvitto,webblasarprov}'=k.webblasarprov
      and k.webblasarprov->'krav'=b.provkrav->'krav'
      and not exists(select from jsonb_array_elements(b.provkrav->'krav') x
                     where x->>'typ' in ('webbprov_ogiltig','flode_ogiltig') or x->>'id' ~ '^qa_k')
      and cardinality(o.klart_nar) between 1 and 10 and array_lower(o.klart_nar,1)=1
      and array_ndims(o.klart_nar)=1) is not true then return u; end if;
  u := u||jsonb_build_object('bunden',true,'matning',b.matning);
  u := u||jsonb_build_object('radbevis',(select jsonb_agg(radbevis_482(u,i) order by i)
      from generate_series(1,cardinality(o.klart_nar)) i));
  if length(u::text)>16000 then raise exception '482: för stort för 415'; end if;
  return u;
end $$;
revoke all on function public.zeus_qa_underlag_415(uuid) from public,anon,authenticated,service_role;

create function public.zeus_qa_skrivgrind_482() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
declare u jsonb; kontroll jsonb;
begin
  if new.utfall='nekad' then return new; end if;
  perform 1 from zeus_byggorder o join zeus_projekt_leveranskvitton k on k.order_id=o.id
    join zeus_byggplaner pl on pl.id=o.plan_id
    join agent_tasks t on t.id=o.task_id
    join provbindning_482 b on b.order_id=o.id
    where o.id=new.order_id and o.project_id=new.project_id and b.task_id=new.task_id
      and k.nyckel=new.kvitto_nyckel and k.status=new.kvitto_status
      and k.uppdaterad_at=new.kvitto_uppdaterad_at for share of o,k,b,pl,t;
  if not found then raise exception '482: inaktuellt QA-kvitto'; end if;
  u:=zeus_qa_underlag_415(new.order_id);
  kontroll:=zeus_qa_kontroll_415(u,jsonb_build_object('utfall',new.utfall,'krav',new.krav,'fel',new.fel));
  if kontroll->>'utfall' is distinct from new.utfall then raise exception '482: QA nekad'; end if;
  return new;
end $$;
revoke all on function public.zeus_qa_skrivgrind_482() from public,anon,authenticated,service_role;
create trigger zz_qa_skrivgrind_482 before insert on public.zeus_qa_prov
for each row execute function public.zeus_qa_skrivgrind_482();
