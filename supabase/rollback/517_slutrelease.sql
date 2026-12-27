-- 517: källorna från 388, 390 och 410 läggs tillbaka. Inga rader ändras. Ett projekt som redan har avslutats står
-- kvar. Stoppar om en senare migration har ändrat någon av dem. Kör i en transaktion. En andra körning ändrar ingenting.
do $a388$
declare
  k text := pg_get_functiondef('public.zeus_projektbygge_klar_388_trigger()'::regprocedure);
  par text[];
begin
  if to_regprocedure('public.zeus_selftest_slutrelease_517()') is null then return; end if;
  if md5(k) <> '2bb0ea8c29d729e437be261995e5f15d' then
    raise exception '517: oväntad version av zeus_projektbygge_klar_388_trigger';
  end if;
  foreach par slice 1 in array array[
      array[$a$    if not zeus_projektbygge_klar_388(new.order_id) then
      perform zeus_projektbygge_slutrelease_517(new.order_id);
    end if;
$a$,
            $b$    perform zeus_projektbygge_klar_388(new.order_id);
$b$]] loop
    if (length(k) - length(replace(k, par[1], ''))) <> length(par[1]) then
      raise exception '517: texten finns inte exakt en gång i zeus_projektbygge_klar_388_trigger';
    end if;
    k := replace(k, par[1], par[2]);
  end loop;
  execute k;
  if md5(pg_get_functiondef('public.zeus_projektbygge_klar_388_trigger()'::regprocedure)) <> '21f798dad080407fa2f95dc2736ce5c7' then
    raise exception '517: fick inte den förväntade versionen av zeus_projektbygge_klar_388_trigger';
  end if;
end $a388$;

do $a410$
declare
  k text := pg_get_functiondef('public.zeus_produktbevis_410(uuid)'::regprocedure);
  par text[];
begin
  if to_regprocedure('public.zeus_selftest_slutrelease_517()') is null then return; end if;
  if md5(k) <> 'b9294a2c7c3677a27e8db54cfbeff491' then
    raise exception '517: oväntad version av zeus_produktbevis_410';
  end if;
  foreach par slice 1 in array array[
      array[$a$    'saknas', jsonb_array_length(coalesce(v_kv -> 'saknas', '[]'::jsonb)),
    'ersatta', (select count(*) from jsonb_array_elements(v_kv -> 'klara') e where e ? 'ersatt_av'),
$a$,
            $b$    'saknas', jsonb_array_length(coalesce(v_kv -> 'saknas', '[]'::jsonb)),
$b$]] loop
    if (length(k) - length(replace(k, par[1], ''))) <> length(par[1]) then
      raise exception '517: texten finns inte exakt en gång i zeus_produktbevis_410';
    end if;
    k := replace(k, par[1], par[2]);
  end loop;
  execute k;
  if md5(pg_get_functiondef('public.zeus_produktbevis_410(uuid)'::regprocedure)) <> '53ee55247575c9eaa1d7c59c779828e9' then
    raise exception '517: fick inte den förväntade versionen av zeus_produktbevis_410';
  end if;
end $a410$;

do $avy$
declare
  k text := pg_get_viewdef('public.zeus_fasgrind_status'::regclass);
  par text[];
begin
  if to_regprocedure('public.zeus_selftest_slutrelease_517()') is null then return; end if;
  if md5(k) <> 'a94ce1a51cb6f572a465642c5e17b559' then
    raise exception '517: oväntad version av zeus_fasgrind_status';
  end if;
  foreach par slice 1 in array array[
      array[$a$            pb.slutlig AS plan_slutlig,
            pb.ersatta AS plan_ersatta,
$a$,
            $b$            pb.slutlig AS plan_slutlig,
$b$],
      array[$a$                    (x.j ->> 'slutlig_mergad_sha'::text) AS slutlig,
                    ((x.j ->> 'ersatta'::text))::integer AS ersatta
$a$,
            $b$                    (x.j ->> 'slutlig_mergad_sha'::text) AS slutlig
$b$],
      array[$a$            f.plan_slutlig,
            f.plan_ersatta,
$a$,
            $b$            f.plan_slutlig,
$b$],
      array[$a$ ||
            CASE
                WHEN (u.plan_ersatta > 0) THEN ((' delar levererade, '::text || u.plan_ersatta) || ' ersatta av slutreleasen'::text)
                ELSE ' delar med fullt leveranskvitto'::text
            END) ||
$a$,
            $b$ || ' delar med fullt leveranskvitto'::text) ||
$b$]] loop
    if (length(k) - length(replace(k, par[1], ''))) <> length(par[1]) then
      raise exception '517: texten finns inte exakt en gång i zeus_fasgrind_status';
    end if;
    k := replace(k, par[1], par[2]);
  end loop;
  execute 'create or replace view public.zeus_fasgrind_status with (security_invoker = true) as ' || k;
  if md5(pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) <> '27bd6960348925f391a9227a3a6159d4' then
    raise exception '517: fick inte den förväntade versionen av zeus_fasgrind_status';
  end if;
end $avy$;

do $ater517$
begin
  if to_regprocedure('public.zeus_selftest_slutrelease_517()') is null then
    return;
  end if;
  if md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure)) <> 'c9ef83334db2983e9434e6c3f70e1613' then
    raise exception '517: oväntad version av zeus_projektslut_kvitton_390';
  end if;
  execute $kvitton390$
create or replace function public.zeus_projektslut_kvitton_390(p_projekt uuid, p_plan uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with recursive plan as (
    select p.id, jsonb_array_length(p.delar) as delar
    from public.zeus_byggplaner p where p.id = p_plan and p.project_id = p_projekt
  ), ordrar as (
    select distinct on (o.del_nr) o.* from public.zeus_byggorder o join plan p on p.id = o.plan_id
    where o.project_id = p_projekt and o.status = 'godkand' and o.del_nr between 1 and p.delar
    order by o.del_nr, o.forsok desc, o.created_at desc, o.id
  ), delar as (
    select d.nr, o.id as order_id, o.head_sha, o.pr_nummer, c.last_commit, c.mergad_sha,
      c.adress, c.besok_id, c.klar_at, c.saknas, c.vercel_status, c.korning,
      case when o.id is null then 'godkand_order_saknas'
           when c.order_id is null then 'kvitto_for_order_och_projekt_saknas'
           when c.status <> 'klar' then 'ofullstandigt_kvitto'
           when (c.pr_nummer = o.pr_nummer and c.head_sha = o.head_sha and c.granskad_sha = o.verifierad_sha
             and b.publicerad_at is not null and c.adress = rtrim(b.url, '/')
             and rtrim(c.projekt_url, '/') = rtrim(b.url, '/')) is not true then 'kvitto_matchar_inte_order_eller_projektadress'
      end as hinder,
      exists (select 1 from public.zeus_moln_korningar q where q.byggorder_id = o.id
        and q.status in ('begard', 'startad')
        and coalesce(q.startad_at, q.dispatchad_at, q.begard_at) > now() - interval '30 minutes') as moln_aktivt
    from plan p cross join lateral generate_series(1, p.delar) d(nr)
    left join ordrar o on o.del_nr = d.nr
    left join public.zeus_projekt_leveranskvitton c on c.order_id = o.id and c.project_id = p_projekt
    left join public.zeus_projektbyggen b on b.project_id = p_projekt
  ), kvitton as (
    select * from delar where hinder is null
  ), kedja as (
    select k.mergad_sha, array[k.mergad_sha] as steg from kvitton k
    where not exists (select 1 from kvitton v where v.mergad_sha = k.last_commit)
    union all
    select k.mergad_sha, f.steg || k.mergad_sha from kedja f join kvitton k on k.last_commit = f.mergad_sha
    where k.mergad_sha <> all(f.steg)
  )
  select jsonb_build_object('kravs', p.delar,
    'klara', coalesce((select jsonb_agg(jsonb_build_object('del_nr', k.nr, 'order_id', k.order_id,
      'pr_nummer', k.pr_nummer, 'head_sha', k.head_sha, 'last_commit', k.last_commit, 'mergad_sha', k.mergad_sha,
      'adress', k.adress, 'besok_id', k.besok_id, 'klar_at', k.klar_at) order by k.nr) from kvitton k), '[]'::jsonb),
    'saknas', coalesce((select jsonb_agg(jsonb_build_object('del_nr', d.nr, 'order_id', d.order_id,
      'pr_nummer', d.pr_nummer, 'head_sha', d.head_sha, 'hinder', d.hinder, 'saknas', d.saknas,
      'vercel_status', d.vercel_status, 'mergad_sha', d.mergad_sha, 'korning', d.korning,
      'moln_aktivt', d.moln_aktivt) order by d.nr) from delar d where d.hinder is not null), '[]'::jsonb),
    'slutlig_mergad_sha', (select case when count(*) = 1 then min(f.mergad_sha) end from kedja f
      where cardinality(f.steg) = p.delar))
  from plan p;
$$;
$kvitton390$;
  if md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure)) <> 'c0cdce3b80b4cc79e590fe1cf85f9667' then
    raise exception '517: fick inte 390:s version av zeus_projektslut_kvitton_390';
  end if;
  drop function public.zeus_projektbygge_slutrelease_517(uuid);
  drop function public.zeus_selftest_slutrelease_517();
end $ater517$;
