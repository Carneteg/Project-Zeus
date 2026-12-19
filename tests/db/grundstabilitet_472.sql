-- X7:s kastbara bas. Kontrollera självtestet, en mutation och rollback inom samma transaktion.
begin;
\ir fordelning_grind_480.sql
\ir reservgrind_473.sql
do $$
declare
  n int;
  t bigint := (select count(*) from agent_tasks);
  b bigint := (select count(*) from zeus_fordelning_bild);
  a bigint := (select count(*) from zeus_arende);
begin
  select count(*) into n from zeus_selftest_grundstabilitet_472() where ok;
  if n<>20 or t<>(select count(*) from agent_tasks) or b<>(select count(*) from zeus_fordelning_bild)
     or a<>(select count(*) from zeus_arende) then raise exception '472: %/20 eller fixturläckage',n; end if;
  raise notice '472: %/20',n;
end $$;
-- Endast i den kastbara basen. 501 träffar 261 men inte 042.
savepoint svep;
do $$
declare
  t uuid;
begin
  update zeus_installningar set varde='3' where nyckel='utredning.tillfalligt_max';
  insert into agent_tasks(goal,workspace_id,status,error,i_felko,felko_at)
    select 'G1 reservväg',id,'failed','HTTP 501',true,now() from zeus_workspaces where slug='zeus'
    returning id into t;
  for i in 1..3 loop
    perform zeus_utredning_tillfalligt_svep();
    if (select status from agent_tasks where id=t)<>(case when i<=2 then 'pending' else 'failed' end) then
      raise exception '472: fel antal omtag i 261 vid svep %',i;
    end if;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',i_felko=true,felko_at=clock_timestamp() where id=t;
    perform set_config('zeus.uppdrag_fn','',true);
  end loop;
end $$;
rollback to svep;
savepoint mutation;
alter table zeus_vaxel_log disable trigger zeus_styrflagga_472;
do $$
begin
  if not exists(select from zeus_selftest_grundstabilitet_472() where test='hela styrflaggan' and not ok)
    then raise exception '472: missad mutation'; end if;
end $$;
rollback to mutation;
alter table board_projects disable trigger avsluta_projektledare_472;
do $$
begin
  if not exists(select from zeus_selftest_grundstabilitet_472() where test='390 avslutad utan steg' and not ok)
    then raise exception '472: missad mutation av projektavslut'; end if;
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
-- Begränsad ACL ska klara installation och rollback utan nya rättigheter.
revoke delete,truncate on public.zeus_fordelning_forslag from service_role;
revoke execute on function public.zeus_budget_begar(numeric,text,uuid) from service_role;
\ir projektavslut_472.sql
\ir ../../supabase/rollback/472_grundstabilitet.sql
do $$
begin
  if not exists(select from pg_attribute where attrelid='zeus_projektledare_arbete_390'::regclass
                and attname='nasta_at' and attnotnull)
     or (select count(*) from zeus_projektledare_arbete_390 a join fall472 f on f.pid=a.project_id
          where f.namn in ('ny','gammal') and a.lage='inaktiv')<>2 then
    raise exception '472: fel tidsregel eller återstart efter rollback';
  end if;
  if has_table_privilege('service_role','zeus_fordelning_forslag','DELETE,TRUNCATE')
     or has_function_privilege('service_role','zeus_budget_begar(numeric,text,uuid)','execute')
    then raise exception '472: breddad ACL efter rollback'; end if;
end $$;
rollback;
