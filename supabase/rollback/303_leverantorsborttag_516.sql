-- Återställning 303: sätter tillbaka exakt det som återställningskopian zeus_leverantorsborttag_303 fångade
-- före borttaget. Styrraderna (providers, priser, prisschema, modellbudget, anslutningar, routing med hela
-- ordningsläget, arbetsytornas tillåtna leverantörer) läggs tillbaka; arbetsytornas updated_at sätts av
-- deras spärr (033) och blir tidpunkten för återställningen. Nyckelraderna raderades aldrig: de som
-- 303 inaktiverade återaktiveras (med sina tidigare updated_at), och varje återaktivering får en loggrad
-- ('återaktiverad', 'återställning 303'); loggen ändras aldrig bakåt, så 303:s 'inaktiverad'-rader står kvar.
-- Vault-hemligheterna rördes aldrig, så nycklarna lever igen. Spärrarna får tillbaka 225:s fulla listor (validerade).
-- Kräver att kopian finns; annars stoppas allt utan ändring. Ingen transaktionskontroll i filen: grinden kör den
-- i en transaktion.
do $rollback303$
declare
  saknad text;
begin
  if to_regclass('zeus_leverantorsborttag_303') is null then
    raise exception '303 rollback: återställningskopian zeus_leverantorsborttag_303 saknas — inget återställs';
  end if;
  select string_agg(t.tabell, ', ') into saknad
    from (values ('zeus_routing'), ('zeus_routing_ordning'), ('zeus_model_prices'), ('zeus_model_price_schedule'),
                 ('zeus_modell_budget'), ('zeus_modellanslutningar'), ('zeus_secrets'),
                 ('zeus_providers'), ('zeus_workspaces')) as t(tabell)
   where not exists (select 1 from zeus_leverantorsborttag_303 k where k.tabell = t.tabell);
  if saknad is not null then
    raise exception '303 rollback: återställningskopian saknar tabell(er): % — inget återställs', saknad;
  end if;
end $rollback303$;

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
    (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_providers'))
on conflict (id) do nothing;

update zeus_workspaces w
   set tillatna_leverantorer = array(select jsonb_array_elements_text(k.rad -> 'tillatna_leverantorer'))
  from (select jsonb_array_elements(rader) as rad
          from zeus_leverantorsborttag_303 where tabell = 'zeus_workspaces') k
 where (k.rad ->> 'id')::uuid = w.id;

-- Nycklarna: bara de rader som 303 inaktiverade, och bara om de fortfarande är inaktiva.
do $nycklar303b$
begin
  perform set_config('zeus.secret_fn', '1', true);
  with k as (
    select * from jsonb_populate_recordset(null::zeus_secrets,
      (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_secrets'))
  ), pa as (
    update zeus_secrets s set aktiv = true, updated_at = k.updated_at
      from k where s.id = k.id and not s.aktiv
    returning s.id, s.kind, s.last4, s.workspace_id
  )
  insert into zeus_secret_audit (secret_id, handling, aktor, detalj)
  select pa.id, 'återaktiverad', 'återställning 303',
         format('%s i %s, slutar på %s; 303 återställd, samma Vault-post', pa.kind, w.slug, pa.last4)
    from pa join zeus_workspaces w on w.id = pa.workspace_id;
  perform set_config('zeus.secret_fn', '', true);
end $nycklar303b$;

insert into zeus_modellanslutningar
  select * from jsonb_populate_recordset(null::zeus_modellanslutningar,
    (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_modellanslutningar'))
on conflict do nothing;

insert into zeus_modell_budget
  select * from jsonb_populate_recordset(null::zeus_modell_budget,
    (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_modell_budget'))
on conflict (provider, model) do nothing;

insert into zeus_model_prices
  select * from jsonb_populate_recordset(null::zeus_model_prices,
    (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_model_prices'))
on conflict do nothing;

insert into zeus_model_price_schedule
  select * from jsonb_populate_recordset(null::zeus_model_price_schedule,
    (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_model_price_schedule'))
on conflict (provider, model, giltig_fran) do nothing;

-- Routingen: skjuv de berörda klasserna förbi unikvillkoret, lägg tillbaka de borttagna, och återställ sedan
-- samtliga raders ordning och updated_at ur helhetsläget.
update zeus_routing set ordning = ordning + 10000
 where klass in (select r.rad ->> 'klass' from (select jsonb_array_elements(rader) as rad
                                                  from zeus_leverantorsborttag_303 where tabell = 'zeus_routing') r)
    or klass in (select x.klass from zeus_routing x
                   join (select jsonb_array_elements(rader) as value
                           from zeus_leverantorsborttag_303 where tabell = 'zeus_routing_ordning') e
                     on x.id = (e.value ->> 'id')::uuid
                  where x.ordning <> (e.value ->> 'ordning')::int);
insert into zeus_routing
  select * from jsonb_populate_recordset(null::zeus_routing,
    (select rader from zeus_leverantorsborttag_303 where tabell = 'zeus_routing'))
on conflict (id) do nothing;
update zeus_routing r
   set ordning = (e.value ->> 'ordning')::int, updated_at = (e.value ->> 'updated_at')::timestamptz
  from (select jsonb_array_elements(rader) as value
          from zeus_leverantorsborttag_303 where tabell = 'zeus_routing_ordning') e
 where r.id = (e.value ->> 'id')::uuid
   and (r.ordning, r.updated_at) is distinct from ((e.value ->> 'ordning')::int, (e.value ->> 'updated_at')::timestamptz);

-- 276:s självtest får tillbaka sin ursprungliga kropp: deepinfra (leverantören finns igen) och inaktiveringen av
-- alla nycklar i arbetsytan projekt.
do $anropbar303b$
declare d text;
begin
  if to_regprocedure('public.zeus_selftest_modellval_anropbar()') is not null then
    d := pg_get_functiondef('zeus_selftest_modellval_anropbar()'::regprocedure);
    if position('qodo' in d) > 0 and position('deepinfra' in d) = 0 then
      execute replace(replace(d, 'qodo', 'deepinfra'),
                      'set aktiv = false where workspace_id = ws and aktiv;', 'set aktiv = false where workspace_id = ws;');
    end if;
  end if;
end $anropbar303b$;

drop function if exists zeus_selftest_leverantorsborttag_303();
drop table if exists zeus_leverantorsborttag_303;
