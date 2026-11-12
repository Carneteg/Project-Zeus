-- 303 (#516): driftlikt underlag FÖRE migrationen, i en kastbar kopia av testdatabasen (selftest.sh).
-- Speglar driften 2026-11-12 (select): aktiva nycklar av typerna deepinfra, nebius och composio i arbetsytorna
-- zeus, projekt, refraim, aurefold och provbank (två med fel_nyckel), var och en med rader i zeus_secret_audit,
-- en modellbudget för deepinfra och nebius, och historik i zeus_provbank_resultat och zeus_modell_formaga.
-- Utöver driften: en redan inaktiv deepinfra-nyckel (ska lämnas orörd), en aktiv qodo-nyckel, en rad i prisschemat,
-- ett modellås som provbänken (293) kan lämna för en kandidat och ett godkännande; de två sista har FK mot
-- priserna utan ON DELETE och stoppar en migration som raderar priserna först.
-- Routing och priser för de två leverantörerna finns redan i replayen (038/225), som i drift.
-- Den gamla 298 (delete from zeus_secrets) stoppas här: av nyckelsidans spärr och av loggens FK.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
do $vakt303f$ begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception '303-fixturen kräver isolerad testdatabas'; end if;
end $vakt303f$;

select set_config('zeus.secret_fn', '1', false);
do $fixtur303$
declare
  r record;
  sid uuid;
  i int := 0;
begin
  for r in
    select * from (values
      ('zeus', 'deepinfra', 'Zeus', 'fungerar', true), ('zeus', 'deepinfra', 'Kimi3', 'fel_nyckel', true),
      ('zeus', 'deepinfra', 'Zeus gammal', 'fel_nyckel', true), ('zeus', 'deepinfra', 'Ersatt', 'fungerar', false),
      ('zeus', 'nebius', 'Zeus', 'fungerar', true),
      ('zeus', 'composio', 'Zeus', 'fungerar', true), ('zeus', 'composio', 'Zeus 2', 'fungerar', true),
      ('zeus', 'composio', 'Zeus 3', 'fungerar', true), ('zeus', 'composio', 'Zeus 4', 'fel_nyckel', true),
      ('projekt', 'deepinfra', 'Zeus (delad från zeus)', 'fungerar', true), ('projekt', 'nebius', 'Zeus (delad från zeus)', 'fungerar', true),
      ('refraim', 'deepinfra', 'Zeus (delad från zeus)', 'fungerar', true), ('refraim', 'nebius', 'Zeus (delad från zeus)', 'fungerar', true),
      ('aurefold', 'deepinfra', 'Zeus (delad från zeus)', 'fungerar', true), ('aurefold', 'nebius', 'Zeus (delad från zeus)', 'fungerar', true),
      ('provbank', 'deepinfra', 'Zeus', 'okontrollerad', true), ('provbank', 'nebius', 'Zeus', 'okontrollerad', true),
      ('zeus', 'qodo', 'Qodo (pilot)', 'okant', true),
      ('zeus', 'anthropic', 'Zeus (fixtur 303)', 'fungerar', true)
    ) as t(ws, kind, label, status, aktiv)
  loop
    i := i + 1;
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status, aktiv,
                              created_at, updated_at, nyckel_satt_den)
    values (gen_random_uuid(), (select id from zeus_workspaces where slug = r.ws), r.kind, r.label,
            vault.create_secret('fixtur-303-' || i), lpad(i::text, 4, '0'), r.status, r.aktiv,
            '2026-10-18 14:00+00', '2026-11-06 15:39+00', '2026-10-18 14:00+00')
    returning id into sid;
    insert into zeus_secret_audit (secret_id, handling, aktor, detalj, created_at) values
      (sid, 'skapad', 'Tobias', 'fixtur 303', '2026-10-18 14:00+00'),
      (sid, 'läst för kontroll', 'nyckelkontroll', null, '2026-11-06 15:39+00'),
      (sid, 'kontroll: ' || r.status, 'nyckelkontroll', null, '2026-11-06 15:39+00');
  end loop;
end $fixtur303$;
select set_config('zeus.secret_fn', '', false);

insert into zeus_modell_budget (provider, model, tak_sek_manad, uppdaterad_at) values
  ('deepinfra', 'moonshotai/Kimi-K3', 1000, '2026-11-02 12:54+00'),
  ('nebius', 'moonshotai/Kimi-K3', 1000, '2026-11-02 12:54+00')
on conflict do nothing;
insert into zeus_model_price_schedule (provider, model, giltig_fran, sek_per_mtok_in, sek_per_mtok_out, kalla)
values ('nebius', 'moonshotai/Kimi-K3', '2026-12-01', 33, 165, 'fixtur 303')
on conflict do nothing;
insert into zeus_provbank_resultat (korning, klass, provider, model, uppgift, utfall, orsak, provad)
select case k when 'koda-liten' then '303-1' else '303-2' end, k, p, 'moonshotai/Kimi-K3', 'liten-1-intervall', 'fel', 'fixtur 303', true
  from (values ('koda-liten'), ('koda-stor')) a(k), (values ('deepinfra'), ('nebius')) b(p);
insert into zeus_modell_formaga (provider, model, niva, vag, anteckning)
values ('deepinfra', 'moonshotai/Kimi-K3', 3, 'api', 'fixtur 303'), ('nebius', 'moonshotai/Kimi-K3', 3, 'api', 'fixtur 303')
on conflict do nothing;
insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
values ((select id from zeus_workspaces where slug = 'provbank'), 'koda-liten', 'nebius', 'moonshotai/Kimi-K3',
        'Provbänken (293): ett provanrop till exakt den här modellen', now() + interval '5 minutes'),
       ((select id from zeus_workspaces where slug = 'provbank'), 'koda-stor', 'deepinfra', 'moonshotai/Kimi-K3',
        'Provbänken (293): ett lås som gått ut', now() - interval '1 day');
insert into zeus_modell_godkannande (klass, provider, model, godkand, klarade, totalt, promptversion, kontrollerad_at)
values ('koda-liten', 'deepinfra', 'moonshotai/Kimi-K3', true, 9, 10, 'fixtur 303', '2026-11-06 15:00+00');
