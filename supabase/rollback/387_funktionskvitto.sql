-- Återställ 387:s fyra källändringar på den bedömning som var installerad.
-- Kvittorader och besöksrader lämnas orörda, även klara funktionskvitton.
do $ater387$
declare
  fn regprocedure := to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)');
  kalla text := pg_get_functiondef(fn);
  kallhash text;
  aterhash text;
  gamla text[] := array[
$old$  v_korning text;
begin$old$,
$old$    select * into o from zeus_byggorder where id = p_order;
$old$,
$old$    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
$old$,
$old$                            'klar_at', k.klar_at);
$old$
  ];
  nya text[] := array[
$new$  v_korning text;
  v_funktionskrav jsonb;
begin$new$,
$new$    select * into o from zeus_byggorder where id = p_order;
    v_funktionskrav := public.zeus_webbprov_krav_387(o.klart_nar);
$new$,
$new$    if v_funktionskrav is not null then
      if not public.zeus_funktionsprov_kvitto_giltigt_387(v_funktionskrav, k.webblasarprov, k.mergad_sha, k.prov_start_at) then
        v_saknas := array_append(v_saknas, 'funktionsprov');
      end if;
    elsif k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
$new$,
$new$                            'klar_at', k.klar_at)
    || case when k.status = 'klar' or v_funktionskrav is null then '{}'::jsonb else jsonb_build_object(
        'prov_start_at', k.prov_start_at,
        'funktionskrav', (select coalesce(jsonb_agg(id order by id collate "C"), '[]'::jsonb)
                            from jsonb_object_keys(v_funktionskrav) as krav(id))) end;
$new$
  ];
  i integer;
begin
  kallhash := md5(kalla);
  if kallhash in ('350b477923b97dd789dc1d9e5b7b7f9b', '33978c5d522c741bf1e1047f8a2b0a79')
     and to_regprocedure('public.zeus_webbprov_krav_387(text[])') is null
     and to_regprocedure('public.zeus_funktionsprov_kvitto_giltigt_387(jsonb,jsonb,text,timestamptz)') is null
     and to_regprocedure('public.zeus_projekt_webblasarprov_funktion_moln(uuid,text,text,timestamptz,boolean,jsonb,jsonb)') is null
     and to_regprocedure('public.zeus_selftest_funktionskvitto_387()') is null then
    return;
  end if;
  if kallhash is null or kallhash not in ('6f64a69542509973a48223520a0e10f6', '257897dd57e420693914b09fe94ff73c')
     or (select concat_ws('|', p.proacl::text, pg_get_userbyid(p.proowner), p.prosecdef::text, array_to_string(p.proconfig, ','))
           from pg_proc p where p.oid = fn) is distinct from '{postgres=X/postgres}|postgres|true|search_path=public, pg_temp' then
    raise exception 'zeus_spärr: återställning 387: okänd leveransbedömning eller ändrade rättigheter (md5 %)',
      coalesce(kallhash, 'saknas');
  end if;
  for i in reverse cardinality(nya)..1 loop
    if cardinality(string_to_array(kalla, nya[i])) <> 2 then
      raise exception 'zeus_spärr: återställning 387 kunde inte entydigt lokalisera ändringen %', i;
    end if;
    kalla := replace(kalla, nya[i], gamla[i]);
  end loop;
  aterhash := case kallhash when '6f64a69542509973a48223520a0e10f6'
    then '350b477923b97dd789dc1d9e5b7b7f9b' else '33978c5d522c741bf1e1047f8a2b0a79' end;
  if md5(kalla) is distinct from aterhash then
    raise exception 'zeus_spärr: återställning 387 återskapade inte originalkällan';
  end if;
  execute kalla;
end $ater387$;

drop function if exists public.zeus_selftest_funktionskvitto_387();
drop function if exists public.zeus_projekt_webblasarprov_funktion_moln(uuid,text,text,timestamptz,boolean,jsonb,jsonb);
drop function if exists public.zeus_funktionsprov_kvitto_giltigt_387(jsonb,jsonb,text,timestamptz);
drop function if exists public.zeus_webbprov_krav_387(text[]);
