-- X7:s kastbara bas. Kontrollera självtestet, en mutation och rollback inom samma transaktion.
begin;
do $$
declare
  n int;
  t bigint := (select count(*) from agent_tasks);
  b bigint := (select count(*) from zeus_fordelning_bild);
  a bigint := (select count(*) from zeus_arende);
begin
  select count(*) into n from zeus_selftest_grundstabilitet_472() where ok;
  if n<>18 or t<>(select count(*) from agent_tasks) or b<>(select count(*) from zeus_fordelning_bild)
     or a<>(select count(*) from zeus_arende) then raise exception '472: %/18 eller fixturläckage',n; end if;
  raise notice '472: %/18',n;
end $$;
savepoint mutation;
alter table zeus_vaxel_log disable trigger zeus_styrflagga_472;
do $$
begin
  if not exists(select from zeus_selftest_grundstabilitet_472() where test='hela styrflaggan' and not ok)
    then raise exception '472: missad mutation'; end if;
end $$;
rollback to mutation;
\ir ../../supabase/rollback/472_grundstabilitet.sql
do $$
begin
  if to_regprocedure('zeus_selftest_grundstabilitet_472()') is not null or
     to_regclass('zeus_fordelning_bild') is not null or
     zeus_tillfalligt_fel('HTTP 409 ingen_modell') or
     not has_function_privilege('service_role','zeus_fordelning_spara_forslag(jsonb,text,text)','execute')
    then raise exception '472: återställning misslyckades'; end if;
end $$;
rollback;
