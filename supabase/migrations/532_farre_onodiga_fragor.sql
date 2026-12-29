-- 532: färre frågor till ägaren som inte behövs (ärende 1720, ägarbeslut 2026-12-29).
--
--   Granskningsfrågor  En fråga om en överlämning (476, 497) stängs av den timvisa städningen (341) när ärendet är avslutat, det vill
--                      säga när ändringen är inlagd, stängd eller åter i arbete. Den låg kvar, eftersom 476 bara stänger ärendet.
--   Ägarens kommentar  Planeraren fick projektets senaste kommentar, även när den gällde en äldre plan. Nu får den bara
--                      kommentaren till den senaste planen, eller till den före om Zeus själv drog tillbaka den senaste. Texten
--                      rättas när uppdraget läggs, så målets låsta källa (327) är orörd.
--                      Undantag: 367 bygger om ett mål som kapats vid 8000 tecken och får då samma kommentar som förut.
--   Läget färdig       När alla krav i det godkända förslaget är byggda och ingen plan pågår beställer Zeus ingen ny plan. Ägaren ber
--                      om en ny genom en kommentar till en plan, en ny riktning, ett tillägg, ett nytt mål eller ett nytt förslag.
--                      Det gäller också det ägaren sa medan den senaste planen skrevs eller byggdes. Ett nej på ett nytt förslag är
--                      i sig ingen begäran; där är Ändra vägen. Ägarens egna beställningar går inte genom spärren, och ett omförsök av dem
--                      (356, 383, 400) släpps fram. En kundrapporterad bugg (423) rättas som förut.
--
-- Två funktioner byts: zeus_nasta_plan_hinder och zeus_projekt_planhinder_308. Sju självtester låser den förstas summa i en kedja och
-- följer med, som i 496 och 519. Självtesterna för 341 och 344 listar producenterna och får den femte. Fyra nya funktioner
-- utan API-roll, en trigger och en rad i zeus_fraga_giltighet. Inga tabeller, policyer, inställningar eller cron-jobb. Kör i
-- en transaktion.
-- Återställning: supabase/rollback/532_farre_onodiga_fragor.sql. Prov: tests/db/farre_onodiga_fragor_532.sql.

do $sparr532$
begin
  if to_regprocedure('public.zeus_projekt_fardigt_532(uuid)') is not null then
    raise exception '532: redan installerad';
  end if;
  if to_regprocedure('public.zeus_kort_arende_497(text)') is null or to_regprocedure('public.zeus_forslag_nytt_mal_505(uuid)') is null
     or to_regprocedure('public.zeus_forslag_kvarkrav_524(uuid)') is null or to_regprocedure('public.zeus_selftest_nattprov_519()') is null then
    raise exception '532 kräver 497, 505, 519 och 524';
  end if;
end $sparr532$;

-- 1. Skälet till att en fråga om en överlämning inte längre gäller, annars null.
create function public.zeus_fraga_giltig_overlamning_532(p_fraga uuid) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  select case when a.id is null then 'Ärendet finns inte längre.'
              when a.status in ('lost', 'stangd') then 'Ändringen är inlagd, stängd eller åter i arbete. Frågan behöver inget svar.' end
    from zeus_agarbeslut q
    left join zeus_arende a on a.id = zeus_kort_arende_497(q.bunt)
   where q.id = p_fraga and q.bunt like 'overlamning476:%' and zeus_kort_arende_497(q.bunt) is not null
$fn$;
revoke all on function public.zeus_fraga_giltig_overlamning_532(uuid) from public, anon, authenticated, service_role;

insert into public.zeus_fraga_giltighet (producent, ordning, funktion, beskrivning)
values ('overlamning476', 35, 'zeus_fraga_giltig_overlamning_532(uuid)',
        'En fråga om en överlämning gäller så länge ärendet är öppet (532).');

-- 2. Bara kommentaren till den senaste planen. Målet är 363:s text; kommentaren är högst 600 tecken.
create function public.zeus_planmal_kommentar_532() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_pid uuid := substring(new.goal from '^\[TEXTLÄGE\] \[BYGGPLAN ([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})\]')::uuid;
  v_rubrik constant text := E'\n\nÄgarens kommentar till förra förslaget: ';
  v_fick text;
  v_ratt text;
begin
  if v_pid is null or strpos(new.goal, v_rubrik) = 0 then
    return new;
  end if;
  -- 367 bygger om ett kapat mål och kräver då att det är orört.
  if coalesce(current_setting('zeus.omplanering_367', true), '') = v_pid::text
     and strpos(new.goal, '"uppskattad_sek": 50, "klass": "koda-liten"}]}') = 0 then
    return new;
  end if;
  select left(b.kommentar, 600) into v_fick from zeus_agarbeslut b join zeus_byggplaner x on x.id = b.byggplan_id
   where x.project_id = v_pid and b.kommentar is not null order by b.besvarad_at desc nulls last limit 1;
  select left(b.kommentar, 600) into v_ratt from zeus_agarbeslut b
   where b.byggplan_id = (
     select x.id from zeus_byggplaner x
      where x.project_id = v_pid
        -- En plan som föll utan att ägaren avvisade innehållet besvarar ingen kommentar: Zeus ersatte den innan något byggdes
        -- (383, 484), eller så fick den ägarens ja men inte budgeten (400). Har den en egen kommentar gäller den.
        and (exists (select 1 from zeus_agarbeslut q where q.byggplan_id = x.id and nullif(btrim(q.kommentar), '') is not null)
             or not (x.status = 'ersatt' and not exists (select 1 from zeus_byggorder o where o.plan_id = x.id)
                     or x.status = 'avslagen' and exists (select 1 from zeus_agarbeslut q where q.byggplan_id = x.id and q.svar = 'ja')))
      order by x.version desc limit 1)
     and nullif(btrim(b.kommentar), '') is not null order by b.besvarad_at desc nulls last limit 1;
  if v_fick is not null and v_ratt is distinct from v_fick then
    new.goal := replace(new.goal, v_rubrik || v_fick, coalesce(v_rubrik || v_ratt, ''));
  end if;
  return new;
end $fn$;
revoke all on function public.zeus_planmal_kommentar_532() from public, anon, authenticated, service_role;

create trigger a532_planmal_kommentar before insert on public.agent_tasks
  for each row when (new.goal like '[TEXTLÄGE] [BYGGPLAN %') execute function public.zeus_planmal_kommentar_532();

-- 3. Hindret när produkten är färdig, annars null.
create function public.zeus_projekt_fardigt_532(p_projekt uuid) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  k zeus_byggplaner;
  n zeus_byggplaner;
  v_sedan timestamptz;
  v_kontext text;
begin
  select * into k from zeus_byggplaner where project_id = p_projekt and status = 'klar' order by version desc limit 1;
  if k.id is null or zeus_forslag_kvarkrav_524(p_projekt) is distinct from '[]'::jsonb or zeus_forslag_nytt_mal_505(p_projekt) then
    return null;
  end if;
  -- Den senaste planen: en som väntar eller byggs, eller en som Zeus själv ersatte och ska skriva om (383), är inte färdig.
  select * into n from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  if n.status not in ('klar', 'avslagen') then
    return null;
  end if;
  -- Ägaren sa ja till planen men nej till en högre budget (400): Zeus har lovat en plan inom budgeten.
  if n.status = 'avslagen' and exists (select 1 from zeus_agarbeslut a where a.byggplan_id = n.id and a.svar = 'ja') then
    return null;
  end if;
  -- Ett beställt planförslag vars format nekades prövas om av 356.
  if coalesce((zeus_plan_omforsok_356(p_projekt) ->> 'nekad')::boolean, false) then
    return null;
  end if;
  -- Allt ägaren har sagt sedan den senaste planen beställdes är obesvarat: planen kan inte ha tagit hänsyn till det.
  v_sedan := coalesce((select t.created_at from agent_tasks t where t.id = n.foreslagen_av_task), n.created_at);
  if exists (select 1 from zeus_agarbeslut a join zeus_byggplaner b on b.id = a.byggplan_id
              where b.project_id = p_projekt and nullif(btrim(a.kommentar), '') is not null and a.besvarad_at > v_sedan)
     or exists (select 1 from zeus_overstyrningar o where o.project_id = p_projekt and o.kontroll = 'riktning' and o.skapad_at > v_sedan)
     or exists (select 1 from zeus_projekt_tillagg t where t.project_id = p_projekt and t.created_at > v_sedan)
     or exists (select 1 from zeus_meddelanden d where d.project_id = p_projekt and d.roll = 'agaren' and d.lage = 'planera'
                 and d.skapad_at > v_sedan)
     or exists (select 1 from zeus_malprofil m where m.project_id = p_projekt and m.status = 'gallande' and m.skapad_at > v_sedan) then
    return null;
  end if;
  get diagnostics v_kontext = pg_context;
  if v_kontext like '%function zeus_support_rattning_planera_423(%' or v_kontext like '%function public.zeus_support_rattning_planera_423(%' then
    return null;
  end if;
  return 'vantar: produkten är färdig: alla krav i det godkända förslaget är byggda, och nästa plan beställs när ägaren ber om den (532)';
end $fn$;
revoke all on function public.zeus_projekt_fardigt_532(uuid) from public, anon, authenticated, service_role;

-- 4. Hindret och projektets läge läser det. Självtesternas summor och 341:s lista följer med, i kedjans ordning.
do $byt532$
declare
  r record;
  s record;
  d text;
begin
  create temp table summor532 (n int, fn text, fore text, efter text) on commit drop;
  insert into summor532 values
    (1, 'zeus_nasta_plan_hinder(uuid)', '0b96e937de0bee3c709d29aae79fe14d', '43114881d0b0a0119eb5635c624beeef'),
    (2, 'zeus_projekt_planhinder_308(text,text)', 'adbe531f7e4240a3f09d005444ac8700', 'f50dae988a236657930a00046ba89930'),
    (3, 'zeus_selftest_halsa_341()', '8b7873bd9cfc6829c474da292aa47ab7', 'e11cddd55aeeb686423c0ffdb2d3a267'),
    (4, 'zeus_selftest_giltighet_text_344()', '32773180258500dbe5318bffdcc1f813', 'b554cf3d14c32658adea393451e5d9c2'),
    (5, 'zeus_selftest_rokprov_343()', '79d0a63c204fc99aee609692dee127ad', 'eacef91a0bacad4b05317b2aec12b98f'),
    (6, 'zeus_selftest_platstak_355()', '13ffa9e4c2bd055e8ad0873881a5df2b', '080f6f30448bf764c0a247d822e6c82b'),
    (7, 'zeus_selftest_stoppad_omplanering_367()', 'cd78ea1c57bc3ddff35db8bfef84a105', 'fcc3f5a4a6f91742ccd4e1d4cbd9cbae'),
    (8, 'zeus_selftest_tekniskt_stopp_424()', '6df74c06ac35e8d4f80397caed164bf7', '9f6a04d75fa43ad2d61340bdbf1cc47f'),
    (9, 'zeus_selftest_omplanering_baslinje_427()', 'e5bebf3162151402c3b1f90e27ede108', '276fa4361cb7551f47421c5e4d1b8f1c'),
    (10, 'zeus_selftest_lage_fraga_496()', 'd2fd5c1f8ee1eb2b730cd46864b20cc6', '43a2711bacfb7a8f44e226a76f6135bf'),
    (11, 'zeus_selftest_nattprov_519()', 'fc8a8acc19cc7d5b7f1230b419a0786f', 'd03e0aa9c1a8d91a4fc3bbe4c1e0db84');
  for r in select * from summor532 order by n loop
    d := pg_get_functiondef(('public.' || r.fn)::regprocedure);
    if md5(d) <> r.fore then
      raise exception '532: oväntad källa för %', r.fn;
    end if;
    if r.fn = 'zeus_nasta_plan_hinder(uuid)' then
      d := replace(d, $a$  if not exists (select 1 from zeus_projektmandat m where m.project_id = p_projekt and m.budget_bygge_sek > 0) then
    return 'budget: projektet har inget mandat med byggbudget';
$a$, $t$  -- 532: en färdig produkt får ingen ny plan förrän ägaren ber om den. Före budgeten, så att en slut budget inte ger en fråga.
  if zeus_projekt_fardigt_532(p_projekt) is not null then
    return zeus_projekt_fardigt_532(p_projekt);
  end if;
$t$ || $a$  if not exists (select 1 from zeus_projektmandat m where m.project_id = p_projekt and m.budget_bygge_sek > 0) then
    return 'budget: projektet har inget mandat med byggbudget';
$a$);
    elsif r.fn = 'zeus_projekt_planhinder_308(text,text)' then
      d := replace(d, $a$    -- Väntetider: inget planeringsuppdrag skapas förrän tiden har gått.
$a$, $t$    -- 532: alla krav är byggda och ägaren har inte bett om mer.
    when p_hinder like 'vantar: produkten är färdig%' then
      jsonb_build_object('lage', 'klar', 'vem', 'ingen', 'nasta', 'Produkten är färdig. Zeus planerar inget nytt förrän du ber om det',
                         'orsak', 'Alla krav i det godkända förslaget är byggda')
$t$ || $a$    -- Väntetider: inget planeringsuppdrag skapas förrän tiden har gått.
$a$);
    elsif r.fn in ('zeus_selftest_halsa_341()', 'zeus_selftest_giltighet_text_344()') then
      d := replace(replace(replace(d, $t$'utredning269'] then$t$, $t$'utredning269', 'overlamning476'] then$t$), $t$fyra producenter$t$, $t$fem producenter$t$), $t$fyra aktiva producenter$t$, $t$fem aktiva producenter$t$);
    else
      for s in select * from summor532 where n < r.n loop
        d := replace(d, s.fore, s.efter);
      end loop;
    end if;
    execute d;
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '532: fel slutkälla för %', r.fn;
    end if;
  end loop;
  drop table summor532;
end $byt532$;

create function public.zeus_selftest_farre_fragor_532() returns table (test text, ok boolean, detalj text)
language plpgsql stable set search_path = public, pg_temp as $prov532$
begin
  return query select '1. Ingen API-roll får de nya funktionerna'::text,
    (select count(*) = 4 and not bool_or(has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                                         or has_function_privilege('service_role', p.oid, 'execute'))
       from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_532$'), null::text;
  return query select '2. De bytta funktionerna och självtesterna har 532:s källa'::text, count(*) = 0, string_agg(x.fn, ', ') from (values
      ('zeus_nasta_plan_hinder(uuid)', '43114881d0b0a0119eb5635c624beeef'),
      ('zeus_projekt_planhinder_308(text,text)', 'f50dae988a236657930a00046ba89930'),
      ('zeus_selftest_halsa_341()', 'e11cddd55aeeb686423c0ffdb2d3a267'),
      ('zeus_selftest_giltighet_text_344()', 'b554cf3d14c32658adea393451e5d9c2'),
      ('zeus_selftest_rokprov_343()', 'eacef91a0bacad4b05317b2aec12b98f'),
      ('zeus_selftest_platstak_355()', '080f6f30448bf764c0a247d822e6c82b'),
      ('zeus_selftest_stoppad_omplanering_367()', 'fcc3f5a4a6f91742ccd4e1d4cbd9cbae'),
      ('zeus_selftest_tekniskt_stopp_424()', '9f6a04d75fa43ad2d61340bdbf1cc47f'),
      ('zeus_selftest_omplanering_baslinje_427()', '276fa4361cb7551f47421c5e4d1b8f1c'),
      ('zeus_selftest_lage_fraga_496()', '43a2711bacfb7a8f44e226a76f6135bf'),
      ('zeus_selftest_nattprov_519()', 'd03e0aa9c1a8d91a4fc3bbe4c1e0db84')) x(fn, summa)
   where md5(pg_get_functiondef(to_regprocedure('public.' || x.fn))) is distinct from x.summa;
  return query select '3. Städningen läser överlämningarnas frågor, och triggern är på'::text,
    exists (select 1 from zeus_fraga_giltighet g where g.producent = 'overlamning476' and g.aktiv
              and g.funktion = 'zeus_fraga_giltig_overlamning_532(uuid)')
      and exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'a532_planmal_kommentar'
                   and t.tgenabled = 'O'), null::text;
  return query select '4. Ett okänt projekt är inte färdigt, och en okänd fråga gäller'::text,
    zeus_projekt_fardigt_532(gen_random_uuid()) is null and zeus_fraga_giltig_overlamning_532(gen_random_uuid()) is null, null::text;
end $prov532$;
revoke all on function public.zeus_selftest_farre_fragor_532() from public, anon, authenticated, service_role;

do $slut532$
declare r record;
begin
  for r in select * from public.zeus_selftest_farre_fragor_532() loop
    if r.ok is not true then
      raise exception '532: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut532$;
