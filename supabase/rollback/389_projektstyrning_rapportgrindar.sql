-- Återställning av 389: 040:s rapportvy och 044:s RPC-texter återställs. Självtestet tas bort.
do $kalla389r$
declare
  v text := md5(pg_get_viewdef(to_regclass('public.zeus_plan_grindar')));
  prov oid := to_regprocedure('public.zeus_selftest_rapportgrindar_389()');
  trappa regprocedure := to_regprocedure('public.board_ladder_status()');
  trappkalla text := (select md5(prosrc) from pg_proc where oid = trappa);
begin
  if v is distinct from '6ba7460a4afdc6b36f03bdc594d4fe3f'
     and v is distinct from '218b47459e4fabfaffb8816a3145ae4a' then
    raise exception '389 återställning: oväntad källa för zeus_plan_grindar (md5 %)', v;
  end if;
  if not exists (select 1 from pg_class c where c.oid = 'public.zeus_plan_grindar'::regclass
                 and c.reloptions = array['security_invoker=true']) then
    raise exception '389 återställning: oväntade alternativ för zeus_plan_grindar';
  end if;
  if prov is not null and (select md5(prosrc) from pg_proc where oid = prov)
     is distinct from 'e79807b44b73e104b503a50beaeee1a2' then
    raise exception '389 återställning: oväntad källa för självtestet';
  end if;
  if trappkalla is distinct from '02b3c0ea620569c3c6d7cc7fc6bdb50f'
     and trappkalla is distinct from '4a2a935bcccea9647f79e8d3e29d7efa' then
    raise exception '389 återställning: oväntad källa för board_ladder_status';
  end if;
  if trappkalla = '02b3c0ea620569c3c6d7cc7fc6bdb50f' then
    execute replace(replace(pg_get_functiondef(trappa),
      'Intäktstrappans steg 5: styrelsen föreslår själv ett kvartalsmål, ägaren godkänner',
      'Planens målnivå: styrelsen föreslår själv ett kvartalsmål, ägaren godkänner'),
      'Intäktstrappans steg 5 är nått. Styrelsen föreslår kvartalsmål, ägaren godkänner.',
      'Målnivån är nådd; styrelsen föreslår kvartalsmål, ägaren godkänner');
    if (select md5(prosrc) from pg_proc where oid = trappa) is distinct from '4a2a935bcccea9647f79e8d3e29d7efa' then
      raise exception '389 återställning: board_ladder_status fick oväntad källa';
    end if;
  end if;
end $kalla389r$;

create or replace view public.zeus_plan_grindar with (security_invoker = true) as
select 0 as fas, 'Stabilisera: 14 dygn i rad med stabil drift' as grind,
       public.zeus_dygn_i_rad()::numeric as matt, 14::numeric as krav, 'dygn' as enhet,
       public.zeus_dygn_i_rad() >= 14 as uppfylld
union all
select 1, 'Första intäkten: första verifierade kronan',
       coalesce((select sum(amount_sek) from public.board_revenue where kind = 'verifierad'), 0), 1, 'kr',
       coalesce((select sum(amount_sek) from public.board_revenue where kind = 'verifierad'), 0) > 0
union all
select 2, 'Säljmotor: ≥ 5 000 kr/mån tre hela månader i rad',
       public.zeus_manader_i_rad(5000)::numeric, 3, 'månader', public.zeus_manader_i_rad(5000) >= 3
union all
select 3, 'Semiautonomi: ≥ 25 000 kr/mån',
       coalesce((select max(netto_sek) from public.zeus_manad_netto_totalt(24) where hel_manad), 0), 25000, 'kr',
       coalesce((select max(netto_sek) from public.zeus_manad_netto_totalt(24) where hel_manad), 0) >= 25000
union all
select 4, 'Skala upp: ≥ 50 000 kr/mån tre hela månader i rad',
       public.zeus_manader_i_rad(50000)::numeric, 3, 'månader', public.zeus_manader_i_rad(50000) >= 3
union all
select 4, 'Målet: ≥ 75 000 kr/mån tre hela månader i rad',
       public.zeus_manader_i_rad(75000)::numeric, 3, 'månader', public.zeus_manader_i_rad(75000) >= 3
union all
select null, 'Villkor i alla faser: Tobias tid ≤ 300 min/vecka (snitt fyra veckor)',
       coalesce((select avg(minuter) from public.zeus_agartid_vecka
                 where vecka >= date_trunc('week', now() at time zone 'Europe/Stockholm')::date - 28
                   and vecka < date_trunc('week', now() at time zone 'Europe/Stockholm')::date), 0), 300, 'min/vecka',
       coalesce((select avg(minuter) from public.zeus_agartid_vecka
                 where vecka >= date_trunc('week', now() at time zone 'Europe/Stockholm')::date - 28
                   and vecka < date_trunc('week', now() at time zone 'Europe/Stockholm')::date), 0) <= 300;

drop function if exists public.zeus_selftest_rapportgrindar_389();
