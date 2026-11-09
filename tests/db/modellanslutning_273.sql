-- Executes the real recovery functions and reservation guards, never a model or external action.
\set ON_ERROR_STOP 1
begin;
create temp table resultat273 on commit drop as select * from zeus_selftest_modellanslutning_273();
do $$
begin
  if (select count(*) from resultat273)<>12 or exists(select 1 from resultat273 where not ok or detalj<>'ok') then
    raise exception '273 service/direct SQL: %',(select string_agg(test||': '||detalj,'; ') from resultat273 where not ok);
  end if;
end $$;
grant execute on function zeus_selftest_modellanslutning_273() to authenticator;
set local session authorization authenticator;
create temp table agare273 on commit drop as select * from zeus_selftest_modellanslutning_273();
reset session authorization;
do $$
begin
  if (select count(*) from agare273)<>12 or exists(select 1 from agare273 where not ok or detalj<>'ok') then
    raise exception '273 owner session: %',(select string_agg(test||': '||detalj,'; ') from agare273 where not ok);
  end if;
  raise notice '273: 24/24 kontrollfall med riktiga RPC- och reservationsgrindar';
end $$;
rollback;
