-- Återställning 298: sätter tillbaka exakt de rader som återställningskopian
-- zeus_leverantorsborttag_298 fångade före borttaget, inklusive nyckelradernas
-- vault-referenser (vault-hemligheterna rördes aldrig, så nycklarna lever igen).
-- Spärrarna vidtas tillfälligt så att raderna kan läggas tillbaka, och dras åt igen
-- om rollbacken avbryts mitt i — tabellerna hamnar aldrig utan sin check.
-- Kräver att kopian finns; annars stoppas allt utan ändring.
do $rollback298$
declare
  saknad text;
begin
  select string_agg(t.tabell, ', ') into saknad
    from (values ('zeus_routing'), ('zeus_routing_ordning'), ('zeus_model_prices'), ('zeus_model_price_schedule'),
                 ('zeus_modell_budget'), ('zeus_modellanslutningar'), ('zeus_secrets'),
                 ('zeus_providers'), ('zeus_workspaces')) as t(tabell)
   where not exists (select 1 from zeus_leverantorsborttag_298 k where k.tabell = t.tabell);
  if saknad is not null then
    raise exception '298 rollback: återställningskopian saknar tabell(er): % — inget återställs', saknad;
  end if;
end $rollback298$;

alter table zeus_providers drop constraint if exists zeus_providers_id_check;
alter table zeus_providers add constraint zeus_providers_id_check
  check (id in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra',
                'nebius', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo'));
alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'mistral', 'jev',
                  'deepseek', 'xiaomi_mimo',
                  'composio', 'stripe', 'github', 'supabase', 'instantly', 'vercel', 'glasser', 'qodo', 'annan'));

insert into zeus_providers
  select * from jsonb_populate_recordset(null::zeus_providers,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_providers'))
on conflict (id) do nothing;

update zeus_workspaces w
   set tillatna_leverantorer = (select (k.rad ->> 'tillatna_leverantorer')::text[]
                                  from (select jsonb_array_elements(rader) as rad
                                          from zeus_leverantorsborttag_298 where tabell = 'zeus_workspaces') k
                                 where (k.rad ->> 'id')::uuid = w.id)
 where exists (select 1 from (select jsonb_array_elements(rader) as rad
                                from zeus_leverantorsborttag_298 where tabell = 'zeus_workspaces') k
                where (k.rad ->> 'id')::uuid = w.id);

insert into zeus_secrets
  select * from jsonb_populate_recordset(null::zeus_secrets,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_secrets'))
on conflict (id) do nothing;

insert into zeus_modellanslutningar
  select * from jsonb_populate_recordset(null::zeus_modellanslutningar,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_modellanslutningar'))
on conflict do nothing;

insert into zeus_modell_budget
  select * from jsonb_populate_recordset(null::zeus_modell_budget,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_modell_budget'))
on conflict (provider, model) do nothing;

insert into zeus_model_prices
  select * from jsonb_populate_recordset(null::zeus_model_prices,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_model_prices'))
on conflict do nothing;

insert into zeus_model_price_schedule
  select * from jsonb_populate_recordset(null::zeus_model_price_schedule,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_model_price_schedule'))
on conflict (provider, model, giltig_fran) do nothing;

-- Routingen: skjuv alla befintliga rader förbi unikvillkoret, lägg tillbaka de
-- borttagna, och återställ sedan samtliga raders ordning ur helhetsläget.
update zeus_routing set ordning = ordning + 10000;
insert into zeus_routing
  select * from jsonb_populate_recordset(null::zeus_routing,
    (select rader from zeus_leverantorsborttag_298 where tabell = 'zeus_routing'))
on conflict (id) do nothing;
do $ordning298b$
begin
  update zeus_routing r
     set ordning = (e.value ->> 'ordning')::int
    from (select jsonb_array_elements(rader) as value
            from zeus_leverantorsborttag_298 where tabell = 'zeus_routing_ordning') e
   where r.id = (e.value ->> 'id')::uuid;
end $ordning298b$;

drop function if exists zeus_selftest_leverantorsborttag_298();
drop table if exists zeus_leverantorsborttag_298;

-- 276:s självtest får tillbaka sin ursprungliga deepinfra-referens (leverantören finns igen).
do $anropbar298b$
declare d text;
begin
  if to_regprocedure('public.zeus_selftest_modellval_anropbar()') is not null then
    d := pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
    if position('qodo' in d) > 0 and position('deepinfra' in d) = 0 then
      execute replace(d, 'qodo', 'deepinfra');
    end if;
  end if;
end $anropbar298b$;
