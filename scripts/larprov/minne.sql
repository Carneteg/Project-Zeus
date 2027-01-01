-- Provversion av det projektminne som byggaren får (#1243, krav 1 och 5). Körs bara i provets tillfälliga databas.
-- Blir en migration först efter simuleringen, efter 535 och med eget drift-ja.
--
-- Skillnad mot zeus_byggorder_mal i drift, som tar projektets tre senaste fel oavsett vad ordern gäller:
--   * bara lärdomar som rör samma filer, eller K1-fel när ordern ändrar en sida; annars ingen alls
--   * bara ordern själv och dess egna försök i samma plan undantas, inte samma delnummer i en äldre plan
--   * fel i beställningen (424) och hinder i granskningen (365) går inte till byggaren, som inte kan rätta dem
--   * arbetssätt som fungerat följer med, men bara från en godkänd order och efter bekräftelse
--   * en lärdom kan återkallas, och samma fel nämns en gång
create table public.zeus_projektlardom (
  order_id uuid primary key references public.zeus_byggorder(id),
  arbetssatt text,
  bekraftad_at timestamptz,
  aterkallad_at timestamptz
);

-- 601_upp.sql och 12_upp.sql är samma sorts fil.
create function public.zeus_filsort(p text) returns text language sql immutable
set search_path = pg_catalog, pg_temp as $$ select regexp_replace(lower(p), '[0-9]+', '#', 'g') $$;

create function public.zeus_byggarens_lardomar(p_order uuid) returns text language sql stable
set search_path = pg_catalog, public, pg_temp as $$
  with o as (select * from public.zeus_byggorder where id = p_order),
  kandidat as (
    select left(case when k.status = 'godkand' then 'Fungerade: ' || l.arbetssatt else k.utfall end, 300) as rad,
           k.uppdaterad_at, k.id,
           case when k.sokvagar && o.sokvagar then 3
                when exists (select from unnest(k.sokvagar) a join unnest(o.sokvagar) b
                               on public.zeus_filsort(a) = public.zeus_filsort(b)) then 2
                when k.utfall like 'K1 stoppar%' and exists (select from unnest(o.sokvagar) s where s ~* '\.(html?|css)$')
                  then 1
                else 0 end as narhet
      from o
      join public.zeus_byggorder k on k.project_id = o.project_id and k.id <> o.id
                                  and (k.plan_id, k.del_nr) is distinct from (o.plan_id, o.del_nr)
      left join public.zeus_projektlardom l on l.order_id = k.id
     where l.aterkallad_at is null
       and case when k.status = 'godkand' then l.arbetssatt is not null and l.bekraftad_at is not null
                else k.status in ('underkand', 'stoppad') and k.utfall is not null
                     and k.utfall !~ '^(Planen ersattes|Ägaren avfärdade|Byggaren stoppade \(424\)|Granskningshinder \(365\))'
           end),
  unik as (select distinct on (left(rad, 80)) * from kandidat where narhet > 0
            order by left(rad, 80), narhet desc, uppdaterad_at desc, id),
  valda as (select * from unik order by narhet desc, uppdaterad_at desc, id limit 3)
  select string_agg('- ' || rad, E'\n' order by narhet desc, uppdaterad_at desc, id) from valda
$$;
