-- Kör i lokal kopia med psql -v ON_ERROR_STOP=1. Jämför varje uppdrag, även avbrutna.
begin;
create temp table avstamning as
\ir ../../scripts/felko_avstamning.sql
do $$
begin
  if exists((select id from agent_tasks where i_felko except all select id from avstamning)
      union all (select id from avstamning except all select id from agent_tasks where i_felko))
    or exists(select from avstamning where orsak is null or aktualitet is null or nasta is null) then
    raise exception 'Ofullständig avstämning';
  end if;
end $$;
rollback;
