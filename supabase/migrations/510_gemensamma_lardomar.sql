-- 510, idékö 52 M2 (#1540). Kräver 343, 456 (M1) och 466.
-- Endast intern, begränsad kunskapsbank. Ingen bakgrundskörning, API-grant,
-- koppling till planeringsmål eller kopiering av fria texter. M3 kopplar in
-- behöriga anropare. Kör hela filen i en transaktion.
do $forutsattning$
begin
  if to_regprocedure('public.zeus_selftest_projektlardomar_456()') is null
     or to_regprocedure('public.zeus_bygg_lardomar(uuid,integer,uuid)') is null
     or to_regprocedure('public.zeus_byggplan_planeringsmal(uuid)') is null then
    raise exception '510 kräver 456';
  end if;
  if to_regprocedure('public.zeus_rokprov_projekt()') is null
     or to_regclass('public.zeus_rokprov') is null then
    raise exception '510 kräver 343:s röktestmarkörer';
  end if;
  if not exists (select from pg_attribute
    where attrelid='public.board_projects'::regclass
      and attname='projektklass' and not attisdropped) then
    raise exception '510 kräver 466:s projektklass';
  end if;
  if public.zeus_bygg_lardomar(null,5) is not null or exists (
    select from unnest(array['anon','authenticated','service_role']) r
    cross join unnest(array['public.zeus_bygg_lardomar(uuid,integer,uuid)',
                           'public.zeus_byggplan_planeringsmal(uuid)']) f
    where has_function_privilege(r,f,'EXECUTE')
  ) then
    raise exception '510: M1-isoleringen saknas';
  end if;
end $forutsattning$;

-- Privat belägg. Källan är en befintlig försöksrad; den refereras, aldrig
-- kopieras. Ingen FK mot källan: 510 ändrar inte källans livscykel. En saknad
-- eller förändrad källa faller ur sammanställningen. Samma ID räknas en gång.
create table public.zeus_lardom_belagg_510 (
  forsok_id bigint primary key check (forsok_id > 0),
  kod text not null check (kod in ('ci_verifiering','ci_infrastruktur','slutkvitto')),
  aktiv boolean not null default true
);
alter table public.zeus_lardom_belagg_510 enable row level security;
revoke all on public.zeus_lardom_belagg_510 from public, anon, authenticated, service_role;

-- Klassning: exakt, sluten lista av tekniska felklasser från försöksloggen.
-- Allt annat är privat/ej delningsbart (NULL); aldrig prefix eller fri text.
create function public.zeus_lardom_klass_510(p_resultat text, p_felsignatur text)
returns text language sql immutable set search_path = public, pg_temp as $klass$
  select case when p_resultat in ('fel','underkand') then
    case p_felsignatur
      when 'ci_rod' then 'ci_verifiering'
      when 'system_ci' then 'ci_infrastruktur'
      when 'avklippt' then 'slutkvitto'
      when 'ingen_klar' then 'slutkvitto'
      else null
    end
  else null end
$klass$;
revoke all on function public.zeus_lardom_klass_510(text,text) from public, anon, authenticated, service_role;

-- Generaliseringen är kodgranskad text, inte modelltext, sökord ur kunddata
-- eller maskning av original. Nya koder/texter kräver en egen kodändring.
create function public.zeus_lardom_regel_510(p_kod text)
returns text language sql immutable set search_path = public, pg_temp as $regel$
  select case p_kod
    when 'ci_verifiering' then 'Verifiera obligatorisk CI på den exakta kodversionen före leverans.'
    when 'ci_infrastruktur' then 'Skilj ett otillgängligt CI-system från ett underkänt bygge; kontrollera infrastrukturen före omtag.'
    when 'slutkvitto' then 'Avgränsa arbetet och verifiera ett fullständigt slutkvitto innan bygget räknas som klart.'
    else null
  end
$regel$;
revoke all on function public.zeus_lardom_regel_510(text) from public, anon, authenticated, service_role;

-- Säkerhetsgrinden: endast riktiga byggförsök med samma lagrade projekt i
-- försök, order, plan och uppdrag. Inget projekt-ID eller kod från anroparen.
-- En testlogg, en obunden order, ett annat projekt, okänd klass, eller en
-- avvikande källa ger ingen rad. Även vid läsning prövas källan på nytt.
create function public.zeus_lardom_kalla_510(p_forsok bigint)
returns table(kod text, projekt uuid, order_id uuid)
language sql stable set search_path = public, pg_temp as $kalla$
  select public.zeus_lardom_klass_510(f.resultat,f.felsignatur), o.project_id, o.id
    from public.zeus_forsok f
    join public.zeus_byggorder o on o.id=f.order_id and o.project_id=f.project_id
    join public.zeus_byggplaner b on b.id=o.plan_id and b.project_id=o.project_id
    join public.board_projects p on p.id=o.project_id and p.projektklass in ('prov','intakt')
    join public.agent_tasks t on t.id=f.task_id and t.id=o.task_id
                             and t.projekt_id=o.project_id and t.projekt_typ='bygg'
                             and t.status <> 'done_test'
   where f.id=p_forsok and f.uppgiftstyp='bygg' and f.roll='bygg'
     and f.testfall is false
     -- 343:s riktiga röktest använder vanliga byggorder med testfall=false.
     -- Den fasta identiteten spärras även när internt prov-GUC pekar om läsaren.
     and o.project_id <> 'c0a80343-7f3b-4d2e-9b1a-343000000001'::uuid
     and o.project_id <> public.zeus_rokprov_projekt()
     and not exists (select from public.zeus_rokprov r where r.project_id=o.project_id)
     and public.zeus_lardom_klass_510(f.resultat,f.felsignatur) is not null
$kalla$;
revoke all on function public.zeus_lardom_kalla_510(bigint) from public, anon, authenticated, service_role;

-- Registrering är uttrycklig och intern. Dubbletter och återkallade belägg
-- kan inte räknas upp igen. Inga ändringar på byggorder eller försökslogg.
create function public.zeus_lardom_registrera_510(p_forsok bigint)
returns boolean language plpgsql set search_path = public, pg_temp as $registrera$
begin
  insert into public.zeus_lardom_belagg_510(forsok_id,kod)
    select p_forsok,k.kod from public.zeus_lardom_kalla_510(p_forsok) k
    on conflict (forsok_id) do nothing;
  return found;
end $registrera$;
revoke all on function public.zeus_lardom_registrera_510(bigint) from public, anon, authenticated, service_role;

-- Om ett belägg visar sig felaktigt minskas stödet utan att radera historik.
-- Återkallelse är också intern; okända och redan återkallade ger false.
create function public.zeus_lardom_aterkalla_510(p_forsok bigint)
returns boolean language plpgsql set search_path = public, pg_temp as $aterkalla$
begin
  update public.zeus_lardom_belagg_510 set aktiv=false
    where forsok_id=p_forsok and aktiv;
  return found;
end $aterkalla$;
revoke all on function public.zeus_lardom_aterkalla_510(bigint) from public, anon, authenticated, service_role;

-- Ägar-/portföljunderlag, utan råtext. Räkna unika order och projekt,
-- inte antal omförsök. Ingen direkt API-läsning; M5 ansvarar för visningen.
create function public.zeus_lardom_stod_510()
returns table(kod text, projekt_antal bigint, order_antal bigint)
language sql stable set search_path = public, pg_temp as $stod$
  select b.kod, count(distinct k.projekt), count(distinct k.order_id)
    from public.zeus_lardom_belagg_510 b
    cross join lateral public.zeus_lardom_kalla_510(b.forsok_id) k
   where b.aktiv and b.kod=k.kod
   group by b.kod
$stod$;
revoke all on function public.zeus_lardom_stod_510() from public, anon, authenticated, service_role;

-- Den enda delningsprojektionen: fasta generiska råd. Minst två oberoende
-- projekt; starkast stöd först. Varken ID, källa, namn, antal, modell,
-- belopp, URL, tid eller originaltext får följa med till konsumenten.
-- Lämnas internt tills M3 har en projektbunden anropsväg.
create function public.zeus_lardom_gemensamma_510()
returns table(kod text, lardom text)
language sql stable set search_path = public, pg_temp as $gemensamma$
  select s.kod, public.zeus_lardom_regel_510(s.kod)
    from public.zeus_lardom_stod_510() s
   where s.projekt_antal >= 2 and public.zeus_lardom_regel_510(s.kod) is not null
   order by s.projekt_antal desc,s.order_antal desc,s.kod
$gemensamma$;
revoke all on function public.zeus_lardom_gemensamma_510() from public, anon, authenticated, service_role;

-- Driftens självtest läser bara schema och data; beteendeprovet använder
-- syntetiska projekt i lokal PG16 och rullar alltid tillbaka.
create function public.zeus_selftest_gemensamma_lardomar_510()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $test$
  select 'M1 bibehållen', public.zeus_bygg_lardomar(null,5) is null
    and not exists (select from unnest(array['anon','authenticated','service_role']) r
      cross join unnest(array['public.zeus_bygg_lardomar(uuid,integer,uuid)',
                             'public.zeus_byggplan_planeringsmal(uuid)']) f
      where has_function_privilege(r,f,'EXECUTE')), '456'
  union all
  select 'exakt klassning', public.zeus_lardom_klass_510('underkand','ci_rod') is not distinct from 'ci_verifiering'
    and public.zeus_lardom_klass_510('fel','system_ci') is not distinct from 'ci_infrastruktur'
    and public.zeus_lardom_klass_510('fel','avklippt') is not distinct from 'slutkvitto'
    and public.zeus_lardom_klass_510('underkand','ingen_klar') is not distinct from 'slutkvitto', 'fast lista'
  union all
  select 'okänd klass privat', public.zeus_lardom_klass_510('fel','ci_rod privat') is null
    and public.zeus_lardom_klass_510('fel',null) is null
    and public.zeus_lardom_klass_510('godkand','ci_rod') is null
    and public.zeus_lardom_klass_510('stoppad','ci_rod') is null
    and public.zeus_lardom_klass_510(null,'ci_rod') is null, 'standardnej'
  union all
  select 'privat tabell RLS och ägare', exists (select from pg_class c
    where c.oid='public.zeus_lardom_belagg_510'::regclass
      and c.relrowsecurity and pg_get_userbyid(c.relowner)='postgres'), 'RLS'
  union all
  select 'inga tabell- eller kolumngrants', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    where has_table_privilege(r,'public.zeus_lardom_belagg_510','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
       or has_any_column_privilege(r,'public.zeus_lardom_belagg_510','SELECT,INSERT,UPDATE,REFERENCES')), 'inga API-roller'
  union all
  select 'inga direkta funktionsanrop', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    cross join unnest(array['public.zeus_lardom_klass_510(text,text)',
      'public.zeus_lardom_regel_510(text)','public.zeus_lardom_kalla_510(bigint)',
      'public.zeus_lardom_registrera_510(bigint)','public.zeus_lardom_aterkalla_510(bigint)',
      'public.zeus_lardom_stod_510()','public.zeus_lardom_gemensamma_510()',
      'public.zeus_selftest_gemensamma_lardomar_510()']) f
    where has_function_privilege(r,f,'EXECUTE')
       or not exists (select from pg_proc p where p.oid=f::regprocedure
         and not p.prosecdef and pg_get_userbyid(p.proowner)='postgres')), 'endast internt'
  union all
  select 'okänd regel ger inget råd', public.zeus_lardom_regel_510('privat') is null
    and public.zeus_lardom_regel_510(null) is null, 'fast text'
  union all
  select 'delade råd har två oberoende projekt', not exists (
    select from public.zeus_lardom_gemensamma_510() g
    left join public.zeus_lardom_stod_510() s on s.kod=g.kod
    where s.projekt_antal is null or s.projekt_antal<2
       or g.lardom is distinct from public.zeus_lardom_regel_510(g.kod)), 'aggregering'
$test$;
revoke all on function public.zeus_selftest_gemensamma_lardomar_510() from public, anon, authenticated, service_role;

do $prov$
begin
  if (select count(*)=8 and count(*) filter (where ok is true)=8
      from public.zeus_selftest_gemensamma_lardomar_510()) is not true then
    raise exception '510: självtestet är inte 8/8';
  end if;
end $prov$;
