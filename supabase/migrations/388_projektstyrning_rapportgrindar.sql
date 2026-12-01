-- 388: portföljmålen 75 000 kr och högst fem timmar ägartid tas ur planens rapportgrindar.
-- Den inbyggda auditrapporten läser samma vy och räknar därmed fem grindar.
-- Board OS behåller ekonomitrappans mandat. Två texter i RPC-svaret benämner nu trappans steg 5.
-- Kräver 040, 043 och 044. Återställning: supabase/rollback/388_projektstyrning_rapportgrindar.sql.
-- md5(pg_get_viewdef): 218b47459e4fabfaffb8816a3145ae4a -> 6ba7460a4afdc6b36f03bdc594d4fe3f.
-- md5(board_ladder_status prosrc): 4a2a935bcccea9647f79e8d3e29d7efa -> 02b3c0ea620569c3c6d7cc7fc6bdb50f.
do $kalla388$
declare
  v text := md5(pg_get_viewdef(to_regclass('public.zeus_plan_grindar')));
begin
  if v is distinct from '218b47459e4fabfaffb8816a3145ae4a' then
    raise exception '388: oväntad källa för zeus_plan_grindar (md5 %)', v;
  end if;
  if (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.board_ladder_status()'))
     is distinct from '4a2a935bcccea9647f79e8d3e29d7efa' then
    raise exception '388: oväntad källa för board_ladder_status';
  end if;
  if not exists (select 1 from pg_class c where c.oid = 'public.zeus_plan_grindar'::regclass
                 and c.reloptions = array['security_invoker=true'])
     or has_table_privilege('anon', 'public.zeus_plan_grindar', 'SELECT')
     or not has_table_privilege('authenticated', 'public.zeus_plan_grindar', 'SELECT')
     or not has_table_privilege('service_role', 'public.zeus_plan_grindar', 'SELECT') then
    raise exception '388: oväntade rättigheter för zeus_plan_grindar';
  end if;
  if to_regprocedure('public.zeus_selftest_rapportgrindar_388()') is not null then
    raise exception '388: självtestet finns redan';
  end if;
end $kalla388$;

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
       public.zeus_manader_i_rad(50000)::numeric, 3, 'månader', public.zeus_manader_i_rad(50000) >= 3;

do $efter388$
declare
  v text := md5(pg_get_viewdef('public.zeus_plan_grindar'::regclass));
  trappa regprocedure := 'public.board_ladder_status()'::regprocedure;
begin
  if v is distinct from '6ba7460a4afdc6b36f03bdc594d4fe3f' then
    raise exception '388: den nya vyn fick oväntad källa (md5 %)', v;
  end if;
  execute replace(replace(pg_get_functiondef(trappa),
    'Planens målnivå: styrelsen föreslår själv ett kvartalsmål, ägaren godkänner',
    'Intäktstrappans steg 5: styrelsen föreslår själv ett kvartalsmål, ägaren godkänner'),
    'Målnivån är nådd; styrelsen föreslår kvartalsmål, ägaren godkänner',
    'Intäktstrappans steg 5 är nått. Styrelsen föreslår kvartalsmål, ägaren godkänner.');
  if (select md5(prosrc) from pg_proc where oid = trappa) is distinct from '02b3c0ea620569c3c6d7cc7fc6bdb50f' then
    raise exception '388: board_ladder_status fick oväntad källa';
  end if;
end $efter388$;

create function public.zeus_selftest_rapportgrindar_388()
returns table(test text, ok boolean, detalj text)
language sql stable security invoker set search_path = public, pg_temp as $test388$
  select 'Rapportgrindar för faserna 0–4',
         (select array_agg(fas order by fas) = array[0, 1, 2, 3, 4] from public.zeus_plan_grindar),
         'En rapportgrind per fas'
  union all
  select 'Rapportvyns rättigheter',
         exists (select 1 from pg_class c where c.oid = 'public.zeus_plan_grindar'::regclass
                 and c.reloptions = array['security_invoker=true'])
           and not has_table_privilege('anon', 'public.zeus_plan_grindar', 'SELECT')
           and has_table_privilege('authenticated', 'public.zeus_plan_grindar', 'SELECT')
           and has_table_privilege('service_role', 'public.zeus_plan_grindar', 'SELECT'),
         'security_invoker och läsrätt enligt 043';
$test388$;

revoke all on function public.zeus_selftest_rapportgrindar_388() from public, anon, authenticated;
grant execute on function public.zeus_selftest_rapportgrindar_388() to service_role;
