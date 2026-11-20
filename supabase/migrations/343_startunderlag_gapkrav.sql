-- 343: K2 (#903). Kräver 332. Promptversioner bevaras för sparade rapporter.
do $kontroll343$
declare
  validator regprocedure := 'public.zeus_kort_framtid_kontroll_332(jsonb,jsonb)'::regprocedure;
  current_body text := (select prosrc from pg_catalog.pg_proc where oid = validator);
  target_body text := $body343$
declare s jsonb; k jsonb; n integer:=0; t text;
begin
 if length(f::text||g::text)>5000 or jsonb_typeof(f->'intaktsmodell') is distinct from 'object' then
  raise exception 'zeus_spärr: kort startunderlag saknar kund och intäktsmodell'; end if;
 foreach t in array array['vem_betalar','for_vad','pris_ungefar'] loop
  if jsonb_typeof(f#>array['intaktsmodell',t]) is distinct from 'string'
     or length(btrim(f#>>array['intaktsmodell',t])) not between 2 and 200 then
   raise exception 'zeus_spärr: ange intäktsmodell eller okänt – fråga ägaren'; end if;
 end loop;
 if jsonb_typeof(f->'malkund') is distinct from 'string' or length(btrim(f->>'malkund')) not between 2 and 200 then
  raise exception 'zeus_spärr: ange kund eller okänt – fråga ägaren'; end if;
 foreach t in array array['intakt_3m_sek','intakt_12m_sek'] loop
  if not (f ? t) or (jsonb_typeof(f->t)<>'null' and
     (jsonb_typeof(f->t)<>'number' or (f->>t)::numeric<0 or (f->>t)::numeric='NaN'::numeric)) then
   raise exception 'zeus_spärr: okända intäktsmål är null, aldrig påhittad noll'; end if;
 end loop;
 if jsonb_typeof(f->'aldrig') is distinct from 'array' or jsonb_array_length(f->'aldrig')>5
    or exists(select 1 from jsonb_array_elements(f->'aldrig') a where jsonb_typeof(a)<>'string' or length(a#>>'{}') not between 3 and 200)
    or jsonb_typeof(f->'karaktar') is distinct from 'string' or length(btrim(f->>'karaktar')) not between 2 and 200 then
  raise exception 'zeus_spärr: ange kort karaktär och högst fem gränser'; end if;
 if jsonb_typeof(g) is distinct from 'array' or jsonb_array_length(g) not between 1 and 5 then
  raise exception 'zeus_spärr: kort startunderlag har 1–5 gapsteg'; end if;
 for s in select value from jsonb_array_elements(g) loop
  n:=n+1;
  if s->'nr' is distinct from to_jsonb(n) or jsonb_typeof(s->'steg') is distinct from 'string'
     or length(btrim(s->>'steg')) not between 5 and 200 or jsonb_typeof(s->'utfall') is distinct from 'string'
     or length(btrim(s->>'utfall')) not between 3 and 200 or coalesce(s->>'klass','') not in ('A','B')
     or coalesce(s->>'typ','') not in ('bygg','agare') or (s->>'typ'='agare' and s->>'klass'<>'B')
     or coalesce(s->>'flyttar','') not in ('validering','intakt')
     or coalesce(s->>'arbetsform','') not in ('isolerad','agarbeslut')
     or jsonb_typeof(s->'kraver') is distinct from 'array' or jsonb_typeof(s->'avsikt') is distinct from 'array'
     or jsonb_typeof(s->'vantar_pa') is distinct from 'array' then
   raise exception 'zeus_spärr: startsteget saknar klass, beroenden eller arbetsform'; end if;
  for k in select value from jsonb_array_elements(s->'kraver') loop
   if (case when jsonb_typeof(k) = 'number'
      then (k #>> '{}')::numeric <> trunc((k #>> '{}')::numeric) else true end) then
    raise exception 'zeus_spärr: steg %: kraver ska innehålla heltal för tidigare steg. Ange ägarfrågans nummer i vantar_pa.', n;
   end if;
   if not exists(select 1 from generate_series(1,n-1) tidigare(nr) where k=to_jsonb(tidigare.nr)) then
    raise exception 'zeus_spärr: ett steg får bara kräva tidigare steg'; end if;
  end loop;
  if exists(select 1 from jsonb_array_elements(s->'avsikt') as av(value) where jsonb_typeof(av.value)<>'string'
       or av.value#>>'{}' not in ('intaktsmodell','malgrupp','tillvaxtmal','exit_agande','marknadsposition','framgang','hemsida','adminsida','syfte')) then
   raise exception 'zeus_spärr: okänd avsiktsnyckel i startsteget'; end if;
  for k in select value from jsonb_array_elements(s->'vantar_pa') loop
   if jsonb_typeof(k)<>'number' or (k#>>'{}') !~ '^[1-6]$' then
    raise exception 'zeus_spärr: frågeberoenden anger frågans nummer 1–6'; end if;
  end loop;
 end loop;
end $body343$;
  sanitizer regprocedure := 'public.zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)'::regprocedure;
  sanitizer_body text := (select prosrc from pg_catalog.pg_proc where oid = sanitizer);
  target_sanitizer text;
  latest public.zeus_promptmallar;
  target_prompt text;
begin
  if md5(current_body) not in ('119af69716240fe32a71746751f8afff', 'edfb9c4d15df321f9c0e779a41ec5a52') then
    raise exception '343: okänd definition för kort startunderlag';
  end if;

  case md5(sanitizer_body)
    when 'ffa7882631a8e320439ed8c1c1719b6c' then
      target_sanitizer := replace(sanitizer_body, $fran343$  -- Fasta 332-orsaker kan visas ordagrant. Modellens text loggas aldrig.$fran343$, $till343$  if p_kod='P0001' and p_meddelande ~ '^zeus_spärr: steg [1-5]: kraver ska innehålla heltal för tidigare steg[.] Ange ägarfrågans nummer i vantar_pa[.]$' then
    return p_meddelande;
  end if;
  -- Fasta 332-orsaker kan visas ordagrant. Modellens text loggas aldrig.$till343$);
    when '347cdda1141487c50b0873b3c06e9eea' then
      target_sanitizer := sanitizer_body;
    else
      raise exception '343: okänd definition för filtrering av rapportfel';
  end case;

  lock table public.zeus_promptmallar in share row exclusive mode;
  select * into latest from public.zeus_promptmallar
    where namn = 'projekt_baseline' order by version desc limit 1;
  if encode(sha256(convert_to(latest.text, 'UTF8')), 'hex') = '432ab74fa53ef680443401164efa9c771e7445d2baf9bcbea058ac72c636a63b' then
    target_prompt := replace(latest.text, 'Gapsteg: ange vantar_pa med frågenummer och avsikt med de avsiktsnycklar steget kräver.', 'Gapsteg: kraver innehåller heltal för tidigare gapsteg (t.ex. [1] i steg 2) eller [] om steget saknar stegberoenden. Ange ägarfrågornas nummer i vantar_pa. Ange de avsiktsnycklar steget kräver i avsikt.');
    insert into public.zeus_promptmallar(namn, version, text, sha256, kalla)
      values ('projekt_baseline', latest.version + 1, target_prompt,
        encode(sha256(convert_to(target_prompt, 'UTF8')), 'hex'), '343: K2 (#903)');
  elsif encode(sha256(convert_to(latest.text, 'UTF8')), 'hex') is distinct from '1fbb271286e8dbb50654cc0201e4fe74bc9814fac320c306391cdb0d7308997c' then
    raise exception '343: okänd baslinjemall';
  end if;

  if current_body <> target_body then
    execute replace(pg_get_functiondef(validator), current_body, target_body);
  end if;
  if sanitizer_body <> target_sanitizer then
    execute replace(pg_get_functiondef(sanitizer), sanitizer_body, target_sanitizer);
  end if;
end
$kontroll343$;

create or replace function public.zeus_selftest_k2_343()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path=public as $prov$
 select 'säker gapdiagnos', public.zeus_projektanalys_nekad_orsak_319(null,1,'P0001',fel)=fel
 and public.zeus_projektanalys_nekad_orsak_319(null,1,'P0001',fel||' extern text') not like '%extern text%', null::text
 from (values ('zeus_spärr: steg 3: kraver ska innehålla heltal för tidigare steg. Ange ägarfrågans nummer i vantar_pa.')) v(fel);
$prov$;
revoke all on function public.zeus_selftest_k2_343() from public,anon,authenticated,service_role;
