-- Endast kastbar X7-databas. Återskapa decemberkostnaden utan nätanrop.
begin;
set local zeus.moln_dispatch_av = '1';
set local zeus.moln_korning_fn = '1';
with t as (
  insert into agent_tasks(workspace_id,goal,status) values ((select id from zeus_workspaces where slug='zeus'),'[TEXTLÄGE] kostnadsprov 519','completed') returning id
)
insert into zeus_moln_korningar(task_id,forsok,reservation_sek_315)
select id,1,406.75 from t returning id as korning \gset
update zeus_moln_korningar set status='avbruten', klar_at=now() where id=:'korning';
set local zeus.moln_korning_fn = '';
\ir ../../supabase/migrations/519_nattprov.sql
\ir ../../supabase/rollback/519_nattprov.sql
\ir ../../supabase/migrations/519_nattprov.sql

do $prov$
declare r record; n int; fel text;
begin
  if not exists (select from zeus_moln_korningar where kostnad_sek=406.75) then
    raise exception '519: fixturen saknas';
  end if;
  for r in select * from (values
    ('moln_kokopplad',13), ('moln_bygge',10), ('granskare_valfri_276',12),
    ('natt_moln_460',4), ('tekniskt_stopp_424',6), ('omplanering_baslinje_427',6),
    ('lage_fraga_496',8), ('nattprov_519',7)
  ) t(namn,antal) loop
    execute format('select count(*), string_agg(test || coalesce(detalj, ''''), '' / '') filter (where ok is not true)
                    from public.%I()', 'zeus_selftest_'||r.namn) into n,fel;
    if n<>r.antal or fel is not null then
      raise exception '519: % (% rader) %',r.namn,n,fel;
    end if;
    raise notice '519: % %/%', r.namn,n,n;
  end loop;
end $prov$;
rollback;
