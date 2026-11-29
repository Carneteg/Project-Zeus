-- Återställning av 380 (leveranskvittots besöksfönster). Körs med psql -1.
-- Ger exakt före-läget: 376:s zeus_projekt_leveranskvitto_bedom (källan ordagrant ur 376, samma ägare, ACL, security
-- definer och search_path), och 380:s zeus_selftest_leveranskvitto_380 tas bort.
--   zeus_projekt_leveranskvitto_bedom(uuid)   33978c5d522c741bf1e1047f8a2b0a79 -> 350b477923b97dd789dc1d9e5b7b7f9b
--   zeus_selftest_leveranskvitto_380()        d765ef29a9662b3ea1ea1aa207711db6 -> finns inte
-- Inga rader ändras. Kvitton som 380:s bedömning har gjort klara står kvar (ett klart kvitto ändras aldrig). Efter
-- återställningen räknas åter ett besök till två minuter efter det senaste webbläsarprovet, också långt efter Vercels klar.

-- ================================================================ kontroll överst
do $kalla380r$
declare
  v text;
begin
  v := md5(pg_get_functiondef(to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)')));
  if v is distinct from '33978c5d522c741bf1e1047f8a2b0a79' and v is distinct from '350b477923b97dd789dc1d9e5b7b7f9b' then
    raise exception 'zeus_spärr: återställning 380: okänd källa för zeus_projekt_leveranskvitto_bedom (md5 %). Ingenting ändrat.',
      coalesce(v, 'saknas');
  end if;
  if to_regprocedure('public.zeus_selftest_leveranskvitto_380()') is not null
     and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_leveranskvitto_380()'))) is distinct from 'd765ef29a9662b3ea1ea1aa207711db6' then
    raise exception 'zeus_spärr: återställning 380: zeus_selftest_leveranskvitto_380 har en okänd källa. Ingenting ändrat.';
  end if;
end $kalla380r$;

-- ================================================================ 376:s bedömning, ordagrant
create or replace function public.zeus_projekt_leveranskvitto_bedom(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  o zeus_byggorder;
  v_url text;
  v_besok bigint;
  v_saknas text[] := '{}';
  v_granskad text;
  v_korning text;
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order for update;
  if k.order_id is null then
    raise exception 'zeus_spärr: ordern har inget leveranskvitto; registrera publiceringen först (376)';
  end if;
  if k.status <> 'klar' then
    select * into o from zeus_byggorder where id = p_order;
    select b.url into v_url from zeus_projektbyggen b where b.project_id = k.project_id;
    select x.id into v_besok from zeus_projekt_besok x
     where x.project_id = k.project_id and x.typ = 'sidvisning'
       and k.prov_start_at is not null and k.webblasarprov_at is not null
       and x.created_at >= k.prov_start_at and x.created_at <= k.webblasarprov_at + interval '2 minutes'
       and x.utm ->> 'source' = 'zeus-leveranskvitto' and x.utm ->> 'content' = k.nyckel
     order by x.id limit 1;
    v_granskad := case when o.status = 'godkand' and o.verifierad_sha = o.head_sha then o.verifierad_sha end;
    if k.last_commit is null then v_saknas := array_append(v_saknas, 'last_commit'); end if;
    if o.pr_nummer is null then v_saknas := array_append(v_saknas, 'pr_nummer'); end if;
    if o.head_sha is null then v_saknas := array_append(v_saknas, 'head_sha'); end if;
    if v_granskad is null then v_saknas := array_append(v_saknas, 'granskad_sha'); end if;
    if k.vercel_status is distinct from 'klar' then v_saknas := array_append(v_saknas, 'vercel_status'); end if;
    if k.webblasarprov is null or (k.webblasarprov ->> 'gick') is distinct from 'true'
       or coalesce((k.webblasarprov ->> 'priser')::int, 0) < 1 then
      v_saknas := array_append(v_saknas, 'webblasarprov');
    end if;
    if v_url is null or rtrim(v_url, '/') <> k.adress then v_saknas := array_append(v_saknas, 'projekt_url'); end if;
    if v_besok is null then v_saknas := array_append(v_saknas, 'besoksrad'); end if;
    v_korning := case when k.vercel_status = 'fel' or (k.webblasarprov ->> 'gick') = 'false' then 'fel'
                      when k.webblasarprov is not null then 'gick' else 'pagar' end;
    perform set_config('zeus.leveranskvitto_fn', '1', true);
    update zeus_projekt_leveranskvitton
       set pr_nummer = o.pr_nummer, head_sha = o.head_sha, granskad_sha = v_granskad, projekt_url = v_url,
           besok_id = v_besok, saknas = v_saknas, korning = v_korning,
           status = case when cardinality(v_saknas) = 0 then 'klar' else 'ofullstandig' end,
           klar_at = case when cardinality(v_saknas) = 0 then now() end
     where order_id = p_order
    returning * into k;
    perform set_config('zeus.leveranskvitto_fn', '', true);
  end if;
  return jsonb_build_object('order_id', k.order_id, 'project_id', k.project_id, 'nyckel', k.nyckel,
                            'status', k.status, 'korning', k.korning, 'saknas', to_jsonb(k.saknas),
                            'url_registrerad', k.url_registrerad, 'adress', k.adress,
                            'varden', jsonb_build_object('last_commit', k.last_commit, 'pr_nummer', k.pr_nummer,
                                                         'head_sha', k.head_sha, 'granskad_sha', k.granskad_sha,
                                                         'mergad_sha', k.mergad_sha, 'vercel_status', k.vercel_status,
                                                         'adress', k.adress, 'webblasarprov', k.webblasarprov,
                                                         'projekt_url', k.projekt_url, 'besok_id', k.besok_id),
                            'klar_at', k.klar_at);
end $$;

revoke all on function public.zeus_projekt_leveranskvitto_bedom(uuid) from public, anon, authenticated, service_role;
drop function if exists public.zeus_selftest_leveranskvitto_380();

-- ================================================================ kontroll efteråt
do $efter380r$
begin
  if md5(pg_get_functiondef(to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)'))) is distinct from '350b477923b97dd789dc1d9e5b7b7f9b'
     or (select p.proacl::text from pg_proc p where p.oid = to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)'))
        is distinct from '{postgres=X/postgres}'
     or to_regprocedure('public.zeus_selftest_leveranskvitto_380()') is not null then
    raise exception 'zeus_spärr: återställning 380: före-läget nåddes inte';
  end if;
end $efter380r$;
