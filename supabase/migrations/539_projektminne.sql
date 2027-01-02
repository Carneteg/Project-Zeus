-- #1243, krav 5, steg 2: rätt lärdom till rätt mottagare, bara inom samma projekt.
--   * Byggaren får fel som rör orderns filer, inte de tre senaste oavsett ämne. Passar inget får den inget.
--   * Bara samma del i samma plan undantas. Förut undantogs samma delnummer i alla planer.
--   * Fel i beställningen går till planeraren, och driftfel till ingen av dem.
--   * Ett arbetssätt som fungerat följer med först när granskaren har bekräftat det, och det försvinner vid motbevis.
-- Ingen befintlig rad ändras. Inget arbetssätt finns vid installationen.
do $kontroll539$
begin
  if to_regclass('public.zeus_projektlardom') is not null then
    raise exception 'zeus_spärr: 539: redan installerad; ingenting ändrat.';
  end if;
  if md5(pg_get_functiondef('public.zeus_byggorder_mal(uuid)'::regprocedure)) <> 'b2187cfb891eac19f1b22c7a2506444a'
     or md5(pg_get_functiondef('public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure)) <> '9817acc3bc327ce9edb814354ac07434'
     or md5(pg_get_functiondef('public.zeus_selftest_projektlardomar_456()'::regprocedure)) <> '393104c07669895bd059842253188c5d' then
    raise exception 'zeus_spärr: 539: oväntad källa för byggorder_mal, bygg_lardomar eller 456:s självtest; ingenting ändrat.';
  end if;
end $kontroll539$;

create table public.zeus_projektlardom (
  order_id uuid primary key references public.zeus_byggorder(id) on delete cascade,
  arbetssatt text not null check (length(btrim(arbetssatt)) between 20 and 250),
  bekraftad_at timestamptz not null default now(),
  aterkallad_at timestamptz,
  aterkallad_skal text,
  check ((aterkallad_at is null) = (aterkallad_skal is null))
);
comment on table public.zeus_projektlardom is
  '539: arbetssätt som fungerat i en godkänd order och som granskaren har bekräftat. Visas bara för byggare i samma projekt.';
alter table public.zeus_projektlardom enable row level security;
revoke all on public.zeus_projektlardom from public, anon, authenticated, service_role;
create policy zeus_projektlardom_539_agaren_laser on public.zeus_projektlardom
  for select to authenticated using (public.is_admin());
grant select on public.zeus_projektlardom to authenticated;

-- Felets namn. 'drift' och 'avslutad' är inga lärdomar. Ett fel som inte känns igen heter 'okand'.
create function public.zeus_lardom_orsak_539(p_utfall text) returns text language sql immutable
set search_path = pg_catalog, pg_temp as $$
  select case
    when p_utfall is null then null
    when p_utfall ~ '^(Planen ersattes|Ägaren avfärdade|PR #\d+ mergades eller stängdes)' then 'avslutad'
    when p_utfall ~ '^(Granskningshinder \(365\)|K1 kunde inte verifiera|Rökprovet:|371: granskningen|Budgeten räcker inte|Förbedömningen|Utredningsordern \(251\)|Godkänd men (PR #\d+ kunde inte mergas|GitHub svarade inte))' then 'drift'
    when p_utfall like 'Byggaren stoppade (424)%' then 'bestallning'
    -- Punkterna utan sidans adress: "avsändare /om, målytor" blir "k1: avsändare, målytor".
    when p_utfall like 'K1 stoppar publicering. %' then 'k1: ' || (
      select string_agg(distinct regexp_replace(btrim(p), '\s+/\S*$', ''), ', ')
        from regexp_split_to_table(substr(p_utfall, length('K1 stoppar publicering. ') + 1), ',') p)
    when p_utfall like 'Granskaren: Sakfel:%' then 'sakfel'
    when public.zeus_felsignatur(p_utfall) = 'miljo' then 'drift'
    when p_utfall like 'CI är röd%' then 'ci_rod'
    else 'okand' end
$$;

-- Hur nära två ordrars filer ligger: 3 samma fil (eller mönster och mapp, som i molnet), 2 samma sorts fil (601_upp.sql och
-- 12_upp.sql), 0 ingen träff. Filer som nästan alla ordrar listar räknas bara när felet själv nämner dem.
create function public.zeus_filtraff_539(p_order text[], p_lardom text[], p_utfall text) returns int language sql immutable
set search_path = pg_catalog, pg_temp as $$
  with f as (
    select x, lower(x) as l, replace(replace(replace(replace(replace(x, '\', '\\'), '%', '\%'), '_', '\_'), '*', '%'), '?', '_')
             || case when right(x, 1) = '/' then '%' else '' end as m, sida
      from (select unnest(p_order) as x, 1 as sida union all select unnest(p_lardom), 2) a
     where x !~ '^[*/]*$'
       and (x !~ '(^|/)(\.vercelignore|vercel\.json|package\.json|package-lock\.json|README\.md|ZEUS-PROJECT\.json)$'
            or strpos(coalesce(p_utfall, ''), x) > 0))
  select coalesce(max(case when a.x like b.m or b.x like a.m then 3
                           when regexp_replace(a.l, '[0-9]+', '#', 'g') = regexp_replace(b.l, '[0-9]+', '#', 'g') then 2
                           else 0 end), 0)
    from f a join f b on a.sida = 1 and b.sida = 2
$$;

-- Byggarens lärdomar: högst tre, närmast orderns filer först.
create function public.zeus_byggarens_lardomar_539(p_order uuid) returns text language sql stable
set search_path = pg_catalog, public, pg_temp as $$
  with o as (select * from public.zeus_byggorder where id = p_order),
  kandidat as (
    select case when k.status = 'godkand' then 'Fungerade: ' || l.arbetssatt else left(k.utfall, 300) end as rad,
           -- Ett K1-fel nämns en gång, med punkterna i det närmaste och senaste felet. Annars tar K1 alla tre platserna.
           case when k.status <> 'godkand' and public.zeus_lardom_orsak_539(k.utfall) like 'k1:%' then 'k1'
                else left(case when k.status = 'godkand' then l.arbetssatt else k.utfall end, 80) end as nyckel,
           k.uppdaterad_at, k.id,
           greatest(public.zeus_filtraff_539(o.sokvagar, k.sokvagar, k.utfall),
                    case when k.status <> 'godkand' and public.zeus_lardom_orsak_539(k.utfall) like 'k1:%'
                              and exists (select from unnest(o.sokvagar) s where s ~* '(\.(html?|css|jsx|tsx)|\*)$') then 1 else 0 end) as narhet
      from o
      join public.zeus_byggorder k on k.project_id = o.project_id and k.id <> o.id
                                  and (k.plan_id, k.del_nr) is distinct from (o.plan_id, o.del_nr)
      left join public.zeus_projektlardom l on l.order_id = k.id
     where case when k.status = 'godkand' then l.order_id is not null and l.aterkallad_at is null
                  -- Motbevis: ett bygge som startade när arbetssättet fanns fick ändå ett sakfel som nämner en av
                  -- dess filer eller samma sorts fil.
                  -- Starten räknas, eftersom byggarens text tas fram då. Uppdragets sparade mål kan vara äldre.
                  and not exists (
                    select from public.zeus_byggorder m
                     where m.project_id = k.project_id and m.status in ('underkand', 'stoppad')
                       and public.zeus_lardom_orsak_539(m.utfall) = 'sakfel'
                       and exists (select from public.zeus_moln_korningar s where s.byggorder_id = m.id and s.startad_at >= l.bekraftad_at)
                       and public.zeus_filtraff_539(m.sokvagar, k.sokvagar, null) > 0
                       and exists (select from unnest(m.sokvagar || k.sokvagar) f where strpos(m.utfall, f) > 0
                                     and public.zeus_filtraff_539(array[f], k.sokvagar, m.utfall) > 0))
                else k.status in ('underkand', 'stoppad')
                     and public.zeus_lardom_orsak_539(k.utfall) not in ('avslutad', 'drift', 'bestallning') end),
  unik as (select distinct on (nyckel) * from kandidat where narhet > 0
            order by nyckel, narhet desc, uppdaterad_at desc, id),
  valda as (select * from unik order by narhet desc, uppdaterad_at desc, id limit 3)
  select string_agg('- ' || rad, E'\n' order by narhet desc, uppdaterad_at desc, id) from valda
$$;

-- Spara ett arbetssätt. Databasen kräver en rättning som granskaren godkände utan sakfel. Att texten är granskarens egen
-- ansvarar molnkoden för.
create function public.zeus_projektlardom_spara_539(p_order uuid, p_arbetssatt text) returns boolean
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v_text text := btrim(regexp_replace(coalesce(p_arbetssatt, ''), '\s+', ' ', 'g'));
begin
  if public.zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: 539: bara Zeus granskning sparar ett arbetssätt';
  end if;
  if length(v_text) not between 20 and 250 then
    raise exception 'zeus_spärr: 539: arbetssättet ska ha 20–250 tecken';
  end if;
  -- Bara en godkänd rättning visar att något faktiskt löste ett fel. Ett grönt första försök räcker inte.
  perform 1 from public.zeus_byggorder o join public.zeus_byggorder f on f.id = o.foregaende
    where o.id = p_order and o.status = 'godkand' and o.utfall like 'CI grön och granskaren fann inget sakfel%' and f.project_id = o.project_id
      and public.zeus_lardom_orsak_539(f.utfall) not in ('avslutad', 'drift', 'bestallning');
  if not found then
    raise exception 'zeus_spärr: 539: ordern är ingen godkänd rättning av ett byggfel';
  end if;
  insert into public.zeus_projektlardom (order_id, arbetssatt) values (p_order, v_text) on conflict do nothing;
  return found;
end $$;

create function public.zeus_projektlardom_aterkalla_539(p_order uuid, p_skal text) returns boolean
language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  if public.zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: 539: bara Zeus återkallar ett arbetssätt';
  end if;
  if length(btrim(coalesce(p_skal, ''))) < 10 then
    raise exception 'zeus_spärr: 539: ange varför arbetssättet återkallas';
  end if;
  update public.zeus_projektlardom set aterkallad_at = now(), aterkallad_skal = left(btrim(p_skal), 500)
   where order_id = p_order and aterkallad_at is null;
  return found;
end $$;

-- Planerarens lärdomar: det senaste K1-felet, de två senaste felen i beställningen och sedan de
-- senaste felen oavsett sort. Samma fel nämns en gång.
create or replace function public.zeus_bygg_lardomar(p_projekt uuid, p_antal integer default 3, p_utom uuid default null)
returns text language sql stable set search_path = public, pg_temp as $$
  with kandidat as (
    select left(o.utfall, 300) as rad, o.uppdaterad_at, o.id,
           r.orsak,
           case when r.orsak like 'k1:%' then 'k1' else left(o.utfall, 80) end as nyckel
      from public.zeus_byggorder o
      join public.zeus_byggplaner b on b.id = o.plan_id and b.project_id = o.project_id
     cross join lateral (select public.zeus_lardom_orsak_539(o.utfall) as orsak) r
     where o.project_id = p_projekt and o.status in ('underkand', 'stoppad') and o.id is distinct from p_utom
       and r.orsak not in ('avslutad', 'drift')),
  unik as (select distinct on (nyckel) * from kandidat order by nyckel, uppdaterad_at desc, id desc),
  viktad as (select *, case when nyckel = 'k1' then 2
                            when orsak = 'bestallning' and row_number() over (partition by orsak order by uppdaterad_at desc, id desc) <= 2 then 1
                            else 0 end as vikt from unik),
  valda as (select * from viktad order by vikt desc, uppdaterad_at desc, id desc limit least(5, greatest(p_antal, 0)))
  select string_agg('- ' || rad, E'\n' order by vikt desc, uppdaterad_at desc, id desc) from valda
$$;

do $byt539$
declare
  d text := pg_get_functiondef('public.zeus_byggorder_mal(uuid)'::regprocedure);
  a int := strpos(d, E'                  || (select string_agg(''- '' || left(x.utfall, 300)');
  b int := strpos(d, E'limit 3) x), '''')');
begin
  if a = 0 or b < a then raise exception 'zeus_spärr: 539: urvalet i byggorder_mal hittades inte'; end if;
  execute left(d, a - 1) || '                  || public.zeus_byggarens_lardomar_539(o.id), '''')'
          || substr(d, b + length('limit 3) x), '''')'));
  execute replace(pg_get_functiondef('public.zeus_selftest_projektlardomar_456()'::regprocedure),
                  '9817acc3bc327ce9edb814354ac07434', md5(pg_get_functiondef('public.zeus_bygg_lardomar(uuid,integer,uuid)'::regprocedure)));
end $byt539$;

revoke all on function public.zeus_lardom_orsak_539(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_filtraff_539(text[], text[], text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_byggarens_lardomar_539(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektlardom_spara_539(uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_projektlardom_aterkalla_539(uuid, text) from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektlardom_spara_539(uuid, text) to service_role;
grant execute on function public.zeus_projektlardom_aterkalla_539(uuid, text) to service_role;

create function public.zeus_selftest_projektminne_539() returns table(test text, ok boolean, detalj text)
language sql stable set search_path = pg_catalog, public, pg_temp as $prov539$
  select 'Felen får namn', array(select public.zeus_lardom_orsak_539(u) from unnest(array[
      'K1 stoppar publicering. avsändare /kontakt, avsändare /om, målytor', 'Granskaren: Sakfel: a.js räknar fel',
      'Byggaren stoppade (424): kravet går inte att klara', 'Granskningshinder (365): ingen modell', 'Planen ersattes av version 2.',
      'CI är röd: test: failure', 'Godkänd men GitHub svarade inte', 'Något nytt']) with ordinality x(u, n) order by n)
    = array['k1: avsändare, målytor', 'sakfel', 'bestallning', 'drift', 'avslutad', 'ci_rod', 'drift', 'okand'], '539'
  union all
  select 'Byggarens uppdrag läser det nya urvalet',
    prosrc like '%zeus_byggarens_lardomar_539(o.id)%' and prosrc not like '%u.del_nr <> o.del_nr%', '539'
    from pg_proc where oid = 'public.zeus_byggorder_mal(uuid)'::regprocedure
  union all
  select '456 är grön', (select bool_and(s.ok) from public.zeus_selftest_projektlardomar_456() s), '456'
  union all
  select 'Ingen API-roll når minnet direkt', not exists (
    select from unnest(array['anon', 'authenticated', 'service_role']) r
     cross join unnest(array['zeus_lardom_orsak_539(text)', 'zeus_filtraff_539(text[],text[],text)', 'zeus_byggarens_lardomar_539(uuid)']) f
     where has_function_privilege(r, 'public.' || f, 'execute'))
    and not has_function_privilege('authenticated', 'public.zeus_projektlardom_spara_539(uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'public.zeus_projektlardom_aterkalla_539(uuid,text)', 'execute')
    and not has_table_privilege('service_role', 'public.zeus_projektlardom', 'insert')
    and not has_table_privilege('anon', 'public.zeus_projektlardom', 'select'), '539'
$prov539$;
revoke all on function public.zeus_selftest_projektminne_539() from public, anon, authenticated, service_role;

do $klart539$
begin
  if (select count(*) filter (where ok) from public.zeus_selftest_projektminne_539()) <> 4 then
    raise exception 'zeus_spärr: 539: självtestet är rött; ingenting ändrat.';
  end if;
end $klart539$;
