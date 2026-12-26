-- 517: en plan med flera delar kan levereras. Planens sista release ska ha fullt kvitto; tidigare delar är ersatta av den.
--
-- Felet: 390 kräver ett fullt leveranskvitto för varje del. Sedan 466 ingår publiceringskontrollen (K1) i kvittot, och den
-- läser hela sidan vid delens egen inläggning. Byggs kontaktsida, integritetssida, robots och sitemap i de sista delarna kan
-- de första delarna aldrig få fullt kvitto, och ett kvitto prövas inte om. Pants plan 12 har tio inlagda delar och inget
-- fullt kvitto. Projektet kan då aldrig räknas som levererat, hur färdig produkten än är.
--
-- 517 godtar en tidigare del vars kvitto bara saknar prov av den publicerade sidan (publiceringsgrind, webblasarprov,
-- besoksrad, vercel_status) när en senare release av samma plan har fullt kvitto. Den senare releasen innehåller den
-- tidigare. Den tidigare delen listas bland de klara med ersatt_av och saknade_prov, så att det syns vad som inte provades.
-- Granskning, PR, head, merge och adress krävs som förut för varje del. Saknas en del, eller har den sista releasen inte
-- fullt kvitto, är svaret som förut.
--
-- 390 krävde också att delarna låg direkt efter varandra i main. En teknisk rättning mellan två delar (Pant, mellan del 1
-- och 2) gav då ingen slutrelease. 517 godtar uppehållet när kedjan före slutade innan nästa började. Ligger två kedjor
-- samtidigt är slutreleasen fortfarande okänd.
--
-- En funktion från 390 byts, med md5-kontroll före och efter. 392 och 410 läser den och ändras inte. En ny funktion:
-- självtestet, utan API-roll. Inga tabeller, triggrar, policyer, inställningar, cron-jobb eller rader. Kör i en transaktion.
-- Kräver 390 och 466. Återställning: supabase/rollback/517_slutrelease.sql. Prov: tests/db/slutrelease_517.sql.

do $fore517$
begin
  if to_regprocedure('public.zeus_projektslut_kvitton_390(uuid,uuid)') is null
     or md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure)) <> 'c0cdce3b80b4cc79e590fe1cf85f9667' then
    raise exception '517: oväntad version av zeus_projektslut_kvitton_390';
  end if;
end $fore517$;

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
      c.adress, c.besok_id, c.klar_at, c.saknas, c.vercel_status, c.korning, c.created_at as kvitto_at,
      case when o.id is null then 'godkand_order_saknas'
           when c.order_id is null then 'kvitto_for_order_och_projekt_saknas'
           when c.status <> 'klar' and not (c.last_commit is not null and cardinality(c.saknas) > 0
             and c.saknas <@ array['publiceringsgrind', 'webblasarprov', 'besoksrad', 'vercel_status'])
             then 'ofullstandigt_kvitto'
           when (c.pr_nummer = o.pr_nummer and c.head_sha = o.head_sha and c.granskad_sha = o.verifierad_sha
             and b.publicerad_at is not null and c.adress = rtrim(b.url, '/')
             and rtrim(c.projekt_url, '/') = rtrim(b.url, '/')) is not true then 'kvitto_matchar_inte_order_eller_projektadress'
      end as hinder,
      c.status = 'klar' as fullt,
      exists (select 1 from public.zeus_moln_korningar q where q.byggorder_id = o.id
        and q.status in ('begard', 'startad')
        and coalesce(q.startad_at, q.dispatchad_at, q.begard_at) > now() - interval '30 minutes') as moln_aktivt
    from plan p cross join lateral generate_series(1, p.delar) d(nr)
    left join ordrar o on o.del_nr = d.nr
    left join public.zeus_projekt_leveranskvitton c on c.order_id = o.id and c.project_id = p_projekt
    left join public.zeus_projektbyggen b on b.project_id = p_projekt
  ), rader as (
    -- 517: fulla kvitton och kvitton som bara saknar prov av den publicerade sidan. Ett senare fullt kvitto kan ersätta de proven.
    select * from delar where hinder is null
  ), kedja as (
    -- En kedja börjar där ingen del ligger direkt före. En tidigare del kan ha följts av en inläggning som inte är en del.
    select r.nr, r.last_commit, r.mergad_sha, r.fullt, r.kvitto_at, r.kvitto_at as start_at, array[r.mergad_sha] as steg from rader r
    where not exists (select 1 from rader v where v.mergad_sha = r.last_commit)
    union all
    select r.nr, r.last_commit, r.mergad_sha, r.fullt, r.kvitto_at, f.start_at, f.steg || r.mergad_sha
    from kedja f join rader r on r.last_commit = f.mergad_sha
    where r.mergad_sha <> all(f.steg)
  ), andar as (
    select f.* from kedja f where not exists (select 1 from rader v where v.last_commit = f.mergad_sha)
  ), slut as (
    -- Slutreleasen: alla delar är inlagda på var sin commit, den sista releasen har fullt kvitto och varje annan kedja
    -- slutade innan dess kedja började.
    select a.mergad_sha from andar a, plan p
    where a.fullt and (select count(*) = p.delar and count(distinct f.mergad_sha) = p.delar and count(distinct f.last_commit) = p.delar
        from kedja f)
      and not exists (select 1 from andar x where x.nr <> a.nr and x.kvitto_at >= a.start_at)
  ), bedomda as (
    select d.*, (select s.mergad_sha from slut s) as slut_sha,
      case when not d.fullt and (d.hinder is not null or not exists (select 1 from slut)) then 'ofullstandigt_kvitto'
           else d.hinder end as kvar
    from delar d
  )
  select jsonb_build_object('kravs', p.delar,
    'klara', coalesce((select jsonb_agg(jsonb_build_object('del_nr', k.nr, 'order_id', k.order_id,
      'pr_nummer', k.pr_nummer, 'head_sha', k.head_sha, 'last_commit', k.last_commit, 'mergad_sha', k.mergad_sha,
      'adress', k.adress, 'besok_id', k.besok_id, 'klar_at', k.klar_at)
      || case when k.fullt then '{}'::jsonb else jsonb_build_object('ersatt_av', k.slut_sha, 'saknade_prov', k.saknas) end
      order by k.nr) from bedomda k where k.kvar is null), '[]'::jsonb),
    'saknas', coalesce((select jsonb_agg(jsonb_build_object('del_nr', d.nr, 'order_id', d.order_id,
      'pr_nummer', d.pr_nummer, 'head_sha', d.head_sha, 'hinder', d.kvar, 'saknas', d.saknas,
      'vercel_status', d.vercel_status, 'mergad_sha', d.mergad_sha, 'korning', d.korning,
      'moln_aktivt', d.moln_aktivt) order by d.nr) from bedomda d where d.kvar is not null), '[]'::jsonb),
    'slutlig_mergad_sha', (select s.mergad_sha from slut s))
  from plan p;
$$;
revoke all on function public.zeus_projektslut_kvitton_390(uuid, uuid) from public, anon, authenticated, service_role;
do $efter517$
begin
  if to_regprocedure('public.zeus_projektslut_kvitton_390(uuid,uuid)') is null
     or md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure)) <> '13c89ae82c6b371eae05ca21a2b2a954' then
    raise exception '517: fick inte den förväntade versionen av zeus_projektslut_kvitton_390';
  end if;
end $efter517$;

create function public.zeus_selftest_slutrelease_517() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov517$
begin
  return query select '1. Ingen API-roll får funktionerna',
    not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r
                 cross join unnest(array['public.zeus_projektslut_kvitton_390(uuid,uuid)', 'public.zeus_selftest_slutrelease_517()']) f
                 where has_function_privilege(r, f, 'execute')), null::text;
  return query with k as (
      select p.id, public.zeus_projektslut_kvitton_390(p.project_id, p.id) v from public.zeus_byggplaner p
       where p.status in ('godkand', 'klar'))
    select '2. Varje del i en godkänd plan står antingen som klar eller med ett hinder',
      coalesce(bool_and(jsonb_array_length(v -> 'klara') + jsonb_array_length(v -> 'saknas') = (v ->> 'kravs')::int), true),
      count(*) || ' planer' from k;
  return query with k as (
      select public.zeus_projektslut_kvitton_390(p.project_id, p.id) v from public.zeus_byggplaner p
       where p.status in ('godkand', 'klar'))
    select '3. En del är ersatt bara av en slutrelease med fullt kvitto',
      coalesce(bool_and(v ->> 'slutlig_mergad_sha' is not null and d ->> 'ersatt_av' = v ->> 'slutlig_mergad_sha'
        and exists (select 1 from jsonb_array_elements(v -> 'klara') s
                     where s ->> 'mergad_sha' = v ->> 'slutlig_mergad_sha' and not s ? 'ersatt_av')), true),
      count(*) || ' ersatta delar'
    from k cross join lateral jsonb_array_elements(v -> 'klara') d where d ? 'ersatt_av';
end $prov517$;
revoke all on function public.zeus_selftest_slutrelease_517() from public, anon, authenticated, service_role;

do $slut517$
declare r record;
begin
  for r in select * from public.zeus_selftest_slutrelease_517() loop
    if r.ok is not true then
      raise exception '517: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut517$;
