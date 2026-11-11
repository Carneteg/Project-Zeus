-- 294: pausen av startvägen (287). Provet visar, i en transaktion som rullas tillbaka, att
--   A. kort som 287 har lagt och som ingenting har rört tas bort när 294 körs,
--   B. ett kort som har rörts (högre version) och ett kort med ett annat antagande ligger kvar,
--   C. självtestet zeus_selftest_startvag_paus_294 är grönt i alla tre delar efteråt,
--   D. en andra körning av 294 ändrar ingenting.
\set ON_ERROR_STOP on
begin;
create temp table prov_294 (slug text, w uuid) on commit drop;
do $$
declare
  slug text := 'prov-294-' || left(gen_random_uuid()::text, 20);
  w uuid;
  v_svar jsonb;
  v_prov text[];
  v_modell text[];
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
  insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
  values (slug, 'prov 294', 'autonom', 100, 'aktiv', true, true,
          array(select distinct t.provider from zeus_routing t where t.klass in ('koda-liten', 'koda-stor')))
  returning id into w;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
  select gen_random_uuid(), w, t.provider, 'prov 294', gen_random_uuid(), 'xxxx', 'fungerar'
    from (select distinct provider from zeus_routing where klass in ('koda-liten', 'koda-stor')) t;
  perform set_config('zeus.secret_fn', '', true);
  select array_agg(x.provider order by x.ordning, x.provider, x.model), array_agg(x.model order by x.ordning, x.provider, x.model)
    into v_prov, v_modell
    from (select t.provider, t.model, min(t.ordning) as ordning
            from (select y.* from zeus_modell_ranking(slug, 'koda-liten', true) y
                  union all
                  select y.* from zeus_modell_ranking(slug, 'koda-stor', true) y) t
           where t.reason = 'fresh_role_receipt_missing'
           group by t.provider, t.model) x;
  if coalesce(array_length(v_prov, 1), 0) < 3 then
    raise exception '294: provet kräver minst tre byggvägar som bara saknar kvitto';
  end if;
  set local session_replication_role = replica;
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, tokens_in, tokens_out, created_at)
  select w, 'klassa', v_prov[i], v_modell[i], 'klar', 0, 2, 2, now() - interval '2 days' from generate_series(1, 3) i;
  set local session_replication_role = origin;
  v_svar := zeus_kvitto_startvag_287(slug);
  if (v_svar ->> 'lagda')::int <> 3 then raise exception '294: fixturen lade inte tre startkort (%)', v_svar; end if;
  -- Kort 2 har rörts (som efter ett prov eller en åtgärd). Kort 3 bär ett annat antagande.
  update zeus_modellanslutningar set version = version + 1 where workspace_id = w and provider = v_prov[2] and model = v_modell[2];
  update zeus_modellanslutningar set assumption = 'Annat underlag' where workspace_id = w and provider = v_prov[3] and model = v_modell[3];
  insert into prov_294 values (slug, w);
end $$;
\ir ../../supabase/migrations/294_startvag_287_pausad.sql
do $$
declare
  w uuid := (select p.w from prov_294 p);
  r record; fel text := ''; n int := 0;
begin
  if (select count(*) from zeus_modellanslutningar c where c.workspace_id = w) <> 2 then
    raise exception '294: väntade två kort kvar i provarbetsytan, fann %', (select count(*) from zeus_modellanslutningar c where c.workspace_id = w);
  end if;
  if exists (select 1 from zeus_modellanslutningar c where c.workspace_id = w and c.version = 1 and c.assumption like 'Startprov (287):%') then
    raise exception '294: ett orört startkort ligger kvar';
  end if;
  if not exists (select 1 from zeus_modellanslutningar c where c.workspace_id = w and c.version = 2 and c.assumption like 'Startprov (287):%')
     or not exists (select 1 from zeus_modellanslutningar c where c.workspace_id = w and c.assumption = 'Annat underlag') then
    raise exception '294: ett rört kort eller ett kort med annat antagande togs bort';
  end if;
  for r in select * from zeus_selftest_startvag_paus_294() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' or n <> 3 then raise exception '294: självtestet är rött eller gav % rader: %', n, fel; end if;
end $$;
-- D. En andra körning ändrar ingenting.
create temp table fore_294 on commit drop as
  select (select count(*) from zeus_modellanslutningar) as kort,
         md5(pg_get_functiondef('zeus_selftest_startvag_paus_294()'::regprocedure)) as h;
\ir ../../supabase/migrations/294_startvag_287_pausad.sql
do $$
begin
  if (select kort from fore_294) <> (select count(*) from zeus_modellanslutningar)
     or (select h from fore_294) <> md5(pg_get_functiondef('zeus_selftest_startvag_paus_294()'::regprocedure)) then
    raise exception '294: en andra körning ändrade något';
  end if;
end $$;
rollback;
select '294: prov klart' as utfall;
