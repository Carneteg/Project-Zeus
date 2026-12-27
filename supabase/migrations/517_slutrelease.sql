-- 517: en plan med flera delar kan levereras. Planens sista release ska ha fullt kvitto; tidigare delar är ersatta av den.
--
-- Felet: 390 kräver ett fullt leveranskvitto för varje del. Sedan 466 ingår publiceringskontrollen (K1) i kvittot, och den
-- läser hela sidan vid delens egen inläggning. Byggs kontaktsida, integritetssida, robots och sitemap i de sista delarna kan
-- de första delarna aldrig få fullt kvitto, och ett kvitto prövas inte om. Pants plan 12 har tio inlagda delar och inget
-- fullt kvitto. Projektet kan då aldrig räknas som levererat, hur färdig produkten än är.
--
-- 1. zeus_projektslut_kvitton_390: en tidigare del vars kvitto bara saknar prov av den publicerade sidan (publiceringsgrind,
--    webblasarprov, besoksrad, vercel_status, projekt_url) godtas när planens sista release har fullt kvitto. Den sista releasen innehåller
--    den tidigare. Den tidigare delen listas bland de klara med ersatt_av, utan besok_id och klar_at: de kan ändras när
--    kvittot bedöms om, och 392 jämför listan ordagrant. Granskning, PR, head, merge och adress krävs som förut för varje del.
--    390 krävde också att delarna låg direkt efter varandra i main. En teknisk rättning mellan två delar (Pant, mellan del 1
--    och 2) gav då ingen slutrelease. 517 godtar uppehållet när uppdragens tider visar ordningen: varje annan kedja var
--    inlagd och dess uppdrag avslutat innan den sista kedjans första uppdrag hämtades. Saknas en tid är ordningen okänd.
--    Har ägaren begärt en återställning av koden (210) efter planens start och före slutreleasens inläggning finns ingen
--    slutrelease, oavsett hur återställningen gick: 210 vet inte om dess PR lades in, och last_commit är den main som bygget
--    läste, inte mergens förälder. Har alla delar fullt kvitto i en obruten kedja gäller 390:s svar som förut. En
--    återställning för hand, utanför 210, syns inte i databasen.
--    Webbläsarprovet: saknas det, eller föll det, godtas delen bara när en senare del har ett godkänt prov med samma krav
--    (sidor, WEBBPROV, FLÖDE, priser och så vidare). Ett underkänt krav försvinner alltså inte för att nästa del är grön.
--    Både kvittots sparade krav och orderns krav nu räknas. Begränsning: en WEBBPROV- eller FLÖDE-rad står bara i sin egen
--    order. Föll den, eller kördes den inte, måste delen byggas om eller en senare del ha samma rad.
--    Ett formulär, en betalning eller en inloggning som föll i en tidigare del kan nekas även när den sista delen är grön:
--    dess krav godtar fler sidor, och kvittot visar inte vilken sida som klarade provet.
--    Saknas projektets adress (projekt_url) i den första delens kvitto, för att Vercel inte hunnit klart, godtas det också.
-- 2. zeus_projektbygge_slutrelease_517 (ny): projektbygget blir klart också när slutreleasen bär planen, med slutreleasens
--    commit. Annars nekar 390:s slutbevis. 388:s trigger anropar den när 388 svarar nej; 388 själv är orörd, eftersom 400:s
--    självtest vaktar dess källa och 409:s och 439:s vaktar 400:s.
-- 3. zeus_produktbevis_410 och zeus_fasgrind_status: antalet ersatta delar syns, så att kravet inte kallar dem fullt prövade.
--
-- Triggerfunktionen, 410 och vyn ändras på exakt text i den installerade källan. Varje källa kontrolleras med md5 före och
-- efter; en okänd källa stoppar allt. Rättigheter och security_invoker är oförändrade. Två nya funktioner utan API-roll:
-- punkt 2 och självtestet. Inga tabeller, nya triggrar, policyer, inställningar, cron-jobb eller rader. Kör i en
-- transaktion. Kräver 388, 390, 410 och 466.
-- Återställning: supabase/rollback/517_slutrelease.sql. Prov: tests/db/slutrelease_517.sql.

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
           when c.status <> 'klar' and not (cardinality(c.saknas) > 0
             and c.saknas <@ array['publiceringsgrind', 'webblasarprov', 'besoksrad', 'vercel_status', 'projekt_url'])
             then 'ofullstandigt_kvitto'
           when (c.pr_nummer = o.pr_nummer and c.head_sha = o.head_sha and c.granskad_sha = o.verifierad_sha
             and b.publicerad_at is not null and c.adress = rtrim(b.url, '/')
             and (c.projekt_url is null or rtrim(c.projekt_url, '/') = rtrim(b.url, '/'))) is not true then 'kvitto_matchar_inte_order_eller_projektadress'
      end as hinder,
      c.status = 'klar' as fullt,
      -- 517: tidigast lästes main när uppdraget hämtades, och senast var delen inlagd när uppdraget och kvittot fanns.
      t.claimed_at as start_at, case when t.completed_at is not null then greatest(t.completed_at, c.created_at) end as slut_at,
      case when jsonb_typeof(c.webblasarprov -> 'krav') = 'array' then c.webblasarprov -> 'krav' end as sparade_krav,
      exists (select 1 from public.zeus_moln_korningar q where q.byggorder_id = o.id
        and q.status in ('begard', 'startad')
        and coalesce(q.startad_at, q.dispatchad_at, q.begard_at) > now() - interval '30 minutes') as moln_aktivt
    from plan p cross join lateral generate_series(1, p.delar) d(nr)
    left join ordrar o on o.del_nr = d.nr
    left join public.agent_tasks t on t.id = o.task_id
    left join public.zeus_projekt_leveranskvitton c on c.order_id = o.id and c.project_id = p_projekt
    left join public.zeus_projektbyggen b on b.project_id = p_projekt
  ), rader as (
    -- 517: fulla kvitton och kvitton som bara saknar prov av den publicerade sidan. Ett senare fullt kvitto kan ersätta de proven.
    select * from delar where hinder is null
  ), kedja as (
    -- En kedja börjar där ingen del ligger direkt före. En tidigare del kan ha följts av en inläggning som inte är en del.
    select r.nr, r.last_commit, r.mergad_sha, r.fullt, r.start_at, r.slut_at, array[r.mergad_sha] as steg from rader r
    where not exists (select 1 from rader v where v.mergad_sha = r.last_commit)
    union all
    select r.nr, r.last_commit, r.mergad_sha, r.fullt, f.start_at, r.slut_at, f.steg || r.mergad_sha
    from kedja f join rader r on r.last_commit = f.mergad_sha
    where r.mergad_sha <> all(f.steg)
  ), andar as (
    select f.* from kedja f where not exists (select 1 from rader v where v.last_commit = f.mergad_sha)
  ), slut as (
    -- Slutreleasen: alla delar är inlagda på var sin commit, den sista releasen har fullt kvitto, varje annan kedja var
    -- avslutad innan dess kedja började, och ingen återställning av koden (210) kan ligga under slutreleasen. Högst en rad.
    select min(a.mergad_sha) as mergad_sha from andar a cross join plan p
    where a.fullt and (select count(distinct f.mergad_sha) = p.delar and count(distinct f.last_commit) = p.delar
        from kedja f)
      and not exists (select 1 from andar x where x.nr <> a.nr and (x.slut_at < a.start_at) is not true)
      and ((select bool_and(f.fullt) and count(distinct f.steg[1]) = 1 from kedja f)
        or not exists (select 1 from public.zeus_kod_aterstallningar k
          where k.project_id = p_projekt and (k.skapad_at < a.slut_at) is not false
            and coalesce(k.klar_at, 'infinity') >= (select min(coalesce(d.start_at, d.kvitto_at)) from delar d)))
      -- Ett webbläsarprov som saknas eller föll ersätts bara av en senare del vars godkända prov innehöll samma krav.
      -- Ett formulär, en betalning eller en inloggning får finnas på någon av sidorna: fler sidor är ett svagare krav.
      -- Föll provet också i den senare delen prövas kravet här för den delen, och måste då klaras av en ännu senare.
      and not exists (select 1 from delar d
        cross join lateral jsonb_array_elements(coalesce(d.sparade_krav, '[]')
          || coalesce(public.zeus_order_provkrav_400(d.order_id) -> 'krav', '[]')) e(krav)
        where not d.fullt and 'webblasarprov' = any(d.saknas)
          and not exists (select 1 from delar v cross join lateral jsonb_array_elements(v.sparade_krav) g(krav)
            -- Kvittot blir klart innan uppdraget avslutas, och då avgör triggern. Provet görs efter att kvittot har skrivits.
            where coalesce(v.slut_at, v.kvitto_at) > d.slut_at
              and case when e.krav ->> 'typ' in ('formular', 'betalning', 'inloggning')
                then g.krav - 'sidor' = e.krav - 'sidor'
                  and coalesce(g.krav -> 'sidor', '[]') <@ coalesce(e.krav -> 'sidor', '[]')
                when e.krav ->> 'typ' = 'flode' then g.krav = e.krav  -- stegens ordning är en del av kravet
                else g.krav @> e.krav end))
    having count(*) = 1
  ), bedomda as (
    select d.*, (select s.mergad_sha from slut s) as slut_sha,
      case when not d.fullt and (d.hinder is not null or not exists (select 1 from slut)) then 'ofullstandigt_kvitto'
           else d.hinder end as kvar
    from delar d
  )
  select jsonb_build_object('kravs', p.delar,
    'klara', coalesce((select jsonb_agg(jsonb_build_object('del_nr', k.nr, 'order_id', k.order_id,
      'pr_nummer', k.pr_nummer, 'head_sha', k.head_sha, 'last_commit', k.last_commit, 'mergad_sha', k.mergad_sha,
      'adress', k.adress)
      || case when k.fullt then jsonb_build_object('besok_id', k.besok_id, 'klar_at', k.klar_at)
              else jsonb_build_object('ersatt_av', k.slut_sha) end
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
     or md5(pg_get_functiondef('public.zeus_projektslut_kvitton_390(uuid,uuid)'::regprocedure)) <> 'c9ef83334db2983e9434e6c3f70e1613' then
    raise exception '517: fick inte den förväntade versionen av zeus_projektslut_kvitton_390';
  end if;
end $efter517$;

create function public.zeus_projektbygge_slutrelease_517(p_order uuid) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $slut517$
declare
  k zeus_projekt_leveranskvitton;
  pl zeus_byggplaner;
  b zeus_projektbyggen;
  v_kv jsonb;
  v_flagga text := coalesce(current_setting('zeus.projekt_fn', true), '');
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order and status = 'klar';
  if not found then
    return false;
  end if;
  -- Den aktiva planen, som i 388.
  select x.* into pl from zeus_byggplaner x
   where x.project_id = k.project_id and x.status in ('godkand', 'klar')
   order by x.version desc limit 1;
  if pl.id is null or pl.id is distinct from (select o.plan_id from zeus_byggorder o where o.id = p_order) then
    return false;
  end if;
  v_kv := zeus_projektslut_kvitton_390(k.project_id, pl.id);
  -- Bara när slutreleasen bär minst en ersatt del. Har alla delar fullt kvitto avgör 388.
  if v_kv ->> 'slutlig_mergad_sha' is null or jsonb_array_length(v_kv -> 'saknas') > 0
     or not exists (select 1 from jsonb_array_elements(v_kv -> 'klara') e where e ? 'ersatt_av') then
    return false;
  end if;
  select q.* into k from zeus_byggorder o join zeus_projekt_leveranskvitton q on q.order_id = o.id
   where o.plan_id = pl.id and q.status = 'klar' and q.mergad_sha = v_kv ->> 'slutlig_mergad_sha';
  select * into b from zeus_projektbyggen where project_id = k.project_id for update;
  if not found or (b.status = 'klar' and b.klar_at is not null and b.klar_at >= k.klar_at) then
    return false;
  end if;
  perform set_config('zeus.projekt_fn', '1', true);
  update zeus_projektbyggen
     set status = 'klar', senaste_commit = k.mergad_sha, klar_at = k.klar_at,
         sammanfattning = case when coalesce((k.webblasarprov ->> 'generiskt')::boolean, false)  -- som 400
                                then left('Klart med förbehåll (400): slutreleasen är prövad bara med det generiska provet; '
                                          || 'projektet saknar provbara kriterier. ' || coalesce(sammanfattning, ''), 2000)
                                else coalesce(sammanfattning, left('Slutreleasen har fullt leveranskvitto och bär alla '
                                          || (v_kv ->> 'kravs') || ' delar i byggplan v' || pl.version || ' (517); merge-commit '
                                          || k.mergad_sha || '.', 2000)) end
   where project_id = k.project_id;
  perform set_config('zeus.projekt_fn', v_flagga, true);
  insert into agent_events (event_type, data)
  values ('projektbygge_klar', jsonb_build_object('project_id', k.project_id, 'plan_id', pl.id, 'version', pl.version,
                                                  'delar', (v_kv ->> 'kravs')::int, 'mergad_sha', k.mergad_sha,
                                                  'order_id', p_order, 'migration', '517'));
  return true;
end $slut517$;
revoke all on function public.zeus_projektbygge_slutrelease_517(uuid) from public, anon, authenticated, service_role;

do $b388$
declare
  k text := pg_get_functiondef('public.zeus_projektbygge_klar_388_trigger()'::regprocedure);
  par text[];
begin
  if md5(k) <> '21f798dad080407fa2f95dc2736ce5c7' then
    raise exception '517: oväntad version av zeus_projektbygge_klar_388_trigger';
  end if;
  foreach par slice 1 in array array[
      array[$a$    perform zeus_projektbygge_klar_388(new.order_id);
$a$,
            $b$    if not zeus_projektbygge_klar_388(new.order_id) then
      perform zeus_projektbygge_slutrelease_517(new.order_id);
    end if;
$b$]] loop
    if (length(k) - length(replace(k, par[1], ''))) <> length(par[1]) then
      raise exception '517: texten finns inte exakt en gång i zeus_projektbygge_klar_388_trigger';
    end if;
    k := replace(k, par[1], par[2]);
  end loop;
  execute k;
  if md5(pg_get_functiondef('public.zeus_projektbygge_klar_388_trigger()'::regprocedure)) <> '2bb0ea8c29d729e437be261995e5f15d' then
    raise exception '517: fick inte den förväntade versionen av zeus_projektbygge_klar_388_trigger';
  end if;
end $b388$;

do $b410$
declare
  k text := pg_get_functiondef('public.zeus_produktbevis_410(uuid)'::regprocedure);
  par text[];
begin
  if md5(k) <> '53ee55247575c9eaa1d7c59c779828e9' then
    raise exception '517: oväntad version av zeus_produktbevis_410';
  end if;
  foreach par slice 1 in array array[
      array[$a$    'saknas', jsonb_array_length(coalesce(v_kv -> 'saknas', '[]'::jsonb)),
$a$,
            $b$    'saknas', jsonb_array_length(coalesce(v_kv -> 'saknas', '[]'::jsonb)),
    'ersatta', (select count(*) from jsonb_array_elements(v_kv -> 'klara') e where e ? 'ersatt_av'),
$b$]] loop
    if (length(k) - length(replace(k, par[1], ''))) <> length(par[1]) then
      raise exception '517: texten finns inte exakt en gång i zeus_produktbevis_410';
    end if;
    k := replace(k, par[1], par[2]);
  end loop;
  execute k;
  if md5(pg_get_functiondef('public.zeus_produktbevis_410(uuid)'::regprocedure)) <> 'b9294a2c7c3677a27e8db54cfbeff491' then
    raise exception '517: fick inte den förväntade versionen av zeus_produktbevis_410';
  end if;
end $b410$;

do $bvy$
declare
  k text := pg_get_viewdef('public.zeus_fasgrind_status'::regclass);
  par text[];
begin
  if md5(k) <> '27bd6960348925f391a9227a3a6159d4' then
    raise exception '517: oväntad version av zeus_fasgrind_status';
  end if;
  foreach par slice 1 in array array[
      array[$a$            pb.slutlig AS plan_slutlig,
$a$,
            $b$            pb.slutlig AS plan_slutlig,
            pb.ersatta AS plan_ersatta,
$b$],
      array[$a$                    (x.j ->> 'slutlig_mergad_sha'::text) AS slutlig
$a$,
            $b$                    (x.j ->> 'slutlig_mergad_sha'::text) AS slutlig,
                    ((x.j ->> 'ersatta'::text))::integer AS ersatta
$b$],
      array[$a$            f.plan_slutlig,
$a$,
            $b$            f.plan_slutlig,
            f.plan_ersatta,
$b$],
      array[$a$ || ' delar med fullt leveranskvitto'::text) ||
$a$,
            $b$ ||
            CASE
                WHEN (u.plan_ersatta > 0) THEN ((' delar levererade, '::text || u.plan_ersatta) || ' ersatta av slutreleasen'::text)
                ELSE ' delar med fullt leveranskvitto'::text
            END) ||
$b$]] loop
    if (length(k) - length(replace(k, par[1], ''))) <> length(par[1]) then
      raise exception '517: texten finns inte exakt en gång i zeus_fasgrind_status';
    end if;
    k := replace(k, par[1], par[2]);
  end loop;
  execute 'create or replace view public.zeus_fasgrind_status with (security_invoker = true) as ' || k;
  if md5(pg_get_viewdef('public.zeus_fasgrind_status'::regclass)) <> 'a94ce1a51cb6f572a465642c5e17b559' then
    raise exception '517: fick inte den förväntade versionen av zeus_fasgrind_status';
  end if;
end $bvy$;

create function public.zeus_selftest_slutrelease_517() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov517$
begin
  return query select '1. Ingen API-roll får funktionerna',
    not exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) r
                 cross join unnest(array['public.zeus_projektslut_kvitton_390(uuid,uuid)', 'public.zeus_projektbygge_slutrelease_517(uuid)', 'public.zeus_selftest_slutrelease_517()']) f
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
  return query select '4. 388:s trigger prövar slutreleasen när 388 svarar nej',
    position('zeus_projektbygge_slutrelease_517(new.order_id)' in pg_get_functiondef('public.zeus_projektbygge_klar_388_trigger()'::regprocedure)) > 0, null::text;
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
