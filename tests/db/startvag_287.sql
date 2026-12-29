-- 287: startväg för kvittona (ägarbeslut Tobias 2026-11-11, åtgärdsplanen K3). Provet visar att
--   A. självtestet zeus_selftest_kvitto_startvag_287 är grönt i alla sju delar,
--   B. tidsgränserna gäller med den riktiga klockan, på loggrader som är lagda bakåt i tiden: ett lyckat anrop för
--      29 dygn sedan räcker och ett för 31 dygn sedan räcker inte; ett anrop för 23 timmar sedan hindrar provet och
--      ett för 25 timmar sedan hindrar det inte,
--   C. migrationen är idempotent,
--   D. återställningen (supabase/rollback/287_...) tar bort funktionerna, och 287 går att lägga på igen,
--   E. varje försvagning av startvägen ger rött i rätt fall (tio mutationsprov; selftest.sh räknar raderna).
-- Varje del körs i en egen transaktion och rullas tillbaka.
\set ON_ERROR_STOP on

-- A. Självtestet.
begin;
do $$
declare r record; fel text := ''; n int := 0;
begin
  for r in select * from zeus_selftest_kvitto_startvag_287() loop
    n := n + 1;
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '287: självtestet är rött: %', fel; end if;
  if n <> 7 then raise exception '287: självtestet gav % rader, väntade 7', n; end if;
end $$;
rollback;

-- B. Tidsgränserna med den riktiga klockan. Loggraderna läggs utan triggrar (session_replication_role), eftersom
--    en loggrad annars alltid får tiden nu (033). Bara i den här transaktionen.
begin;
do $$
declare
  slug text := 'prov-287-' || left(gen_random_uuid()::text, 20);
  w uuid;
  par record;
  v_prov text[];
  v_modell text[];
  v_kand text;
  v_svar jsonb;
begin
  perform set_config('request.jwt.claims', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
  insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
  values (slug, 'prov 287 tidsgränser', 'autonom', 100, 'aktiv', true, true,
          array(select distinct t.provider from zeus_routing t where t.klass in ('koda-liten', 'koda-stor')))
  returning id into w;
  perform set_config('zeus.secret_fn', '1', true);
  insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
  select gen_random_uuid(), w, t.provider, 'prov 287', gen_random_uuid(), 'xxxx', 'fungerar'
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
  if coalesce(array_length(v_prov, 1), 0) < 4 then
    raise exception '287: provet kräver minst fyra byggvägar som bara saknar kvitto';
  end if;
  set local session_replication_role = replica;
  -- väg 1: lyckat anrop för 29 dygn sedan                        -> kandidat
  -- väg 2: lyckat anrop för 31 dygn sedan                        -> inte kandidat
  -- väg 3: lyckat för 29 dygn sedan och ett anrop för 23 timmar sedan -> inte kandidat
  -- väg 4: lyckat för 29 dygn sedan och ett anrop för 25 timmar sedan -> kandidat
  insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, tokens_in, tokens_out, created_at)
  values (w, 'klassa', v_prov[1], v_modell[1], 'klar', 0, 2, 2, now() - interval '29 days'),
         (w, 'klassa', v_prov[2], v_modell[2], 'klar', 0, 2, 2, now() - interval '31 days'),
         (w, 'klassa', v_prov[3], v_modell[3], 'klar', 0, 2, 2, now() - interval '29 days'),
         (w, 'klassa', v_prov[3], v_modell[3], 'fel', 0, null, null, now() - interval '23 hours'),
         (w, 'klassa', v_prov[4], v_modell[4], 'klar', 0, 2, 2, now() - interval '29 days'),
         (w, 'klassa', v_prov[4], v_modell[4], 'fel', 0, null, null, now() - interval '25 hours');
  set local session_replication_role = origin;
  select string_agg(k.provider || '/' || k.model, ', ' order by k.ordning, k.provider, k.model) into v_kand
    from zeus_kvitto_startvag_kandidater_287(slug) k;
  if v_kand is distinct from v_prov[1] || '/' || v_modell[1] || ', ' || v_prov[4] || '/' || v_modell[4] then
    raise exception '287: tidsgränserna gav kandidaterna (%), väntade väg 1 och väg 4 (%/% och %/%)',
      coalesce(v_kand, 'inga'), v_prov[1], v_modell[1], v_prov[4], v_modell[4];
  end if;
  -- Anropet och kontrollen är två satser: en fråga ser inte det som en funktion i samma sats har skrivit.
  v_svar := zeus_kvitto_startvag_287(slug);
  if (v_svar ->> 'lagda')::int <> 2
     or (select count(*) from zeus_modellanslutningar x
          where x.workspace_id = w and x.status = 'ready_to_probe'
            and (x.provider, x.model) in ((v_prov[1], v_modell[1]), (v_prov[4], v_modell[4]))) <> 2
     or (select count(*) from zeus_modellanslutningar x where x.workspace_id = w) <> 2 then
    raise exception '287: startvägen lade inte prov för just väg 1 och väg 4 (%)', v_svar;
  end if;
end $$;
rollback;

-- C. Idempotens: en andra körning ändrar ingen definition.
begin;
create temp table fore_287 as
  select md5(pg_get_functiondef('zeus_kvitto_startvag_kandidater_287(text,timestamptz)'::regprocedure)
             || pg_get_functiondef('zeus_kvitto_startvag_287(text,timestamptz)'::regprocedure)
             || pg_get_functiondef('zeus_selftest_kvitto_startvag_287()'::regprocedure)) as h;
\ir ../../supabase/migrations/287_startvag_for_kvitton.sql
do $$
begin
  if (select h from fore_287) <> md5(pg_get_functiondef('zeus_kvitto_startvag_kandidater_287(text,timestamptz)'::regprocedure)
             || pg_get_functiondef('zeus_kvitto_startvag_287(text,timestamptz)'::regprocedure)
             || pg_get_functiondef('zeus_selftest_kvitto_startvag_287()'::regprocedure)) then
    raise exception '287: en andra körning av migrationen ändrade något';
  end if;
end $$;
rollback;

-- D. Återställningen tar bort 287:s funktioner. Därefter går 287 att lägga på igen med grönt självtest.
begin;
\ir ../../supabase/rollback/287_startvag_for_kvitton.sql
do $$
begin
  if to_regprocedure('zeus_kvitto_startvag_287(text,timestamptz)') is not null
     or to_regprocedure('zeus_kvitto_startvag_kandidater_287(text,timestamptz)') is not null
     or to_regprocedure('zeus_selftest_kvitto_startvag_287()') is not null then
    raise exception '287: återställningen lämnade kvar 287:s funktioner';
  end if;
end $$;
\ir ../../supabase/migrations/287_startvag_for_kvitton.sql
do $$
declare r record; fel text := '';
begin
  for r in select * from zeus_selftest_kvitto_startvag_287() loop
    if r.ok is not true then fel := fel || r.test || ' (' || coalesce(r.detalj, '') || '); '; end if;
  end loop;
  if fel <> '' then raise exception '287: självtestet är rött efter återställning och ny körning: %', fel; end if;
end $$;
rollback;

-- E. Mutationsprov. Självtestets fall bygger på varandra, så efter det första röda fallet står resten som "ej körd".
--    Varje mutation ska därför ge sitt första röda fall på just det väntade stället.
create function pg_temp.rott287(p_mutation text, p_forsta int) returns text language plpgsql as $$
declare v_forsta int; v_detalj text;
begin
  select t.n::int, t.detalj into v_forsta, v_detalj
    from zeus_selftest_kvitto_startvag_287() with ordinality t(test, ok, detalj, n)
   where t.ok is not true order by t.n limit 1;
  if v_forsta is distinct from p_forsta then
    raise exception '287: mutationen (%) fångades inte på rätt ställe: första röda fall %, väntade % (%)',
      p_mutation, coalesce(v_forsta::text, 'inget'), p_forsta, coalesce(v_detalj, '');
  end if;
  return p_mutation || ' fångas av fall ' || p_forsta || ': ' || v_detalj;
end $$;
create function pg_temp.mutera287(p_fn regprocedure, p_gammal text, p_ny text, p_forsta int, p_namn text) returns text
language plpgsql as $$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if position(p_gammal in v_def) = 0 then raise exception 'mutationen (%) hittar inte texten', p_namn; end if;
  execute replace(v_def, p_gammal, p_ny);
  return pg_temp.rott287(p_namn, p_forsta);
end $$;

-- E1. Par med osäkert eller reserverat anrop släpps igenom: väg 4 får ett prov. Fall 4.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_kandidater_287(text,timestamptz)',
  'and l.status in (''reserverad'', ''osaker''))', 'and l.status in (''reserverad'', ''osaker'') and false)',
  4, 'osäkra anrop hindrar inte provet');
rollback;
-- E2. Dygnsgränsen borttagen: vägar med färska anrop får prov redan med den riktiga klockan. Fall 2.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_kandidater_287(text,timestamptz)',
  'and l.created_at > p_nu - interval ''24 hours'')', 'and l.created_at > p_nu - interval ''24 hours'' and false)',
  2, 'färska anrop hindrar inte provet');
rollback;
-- E3. Kravet på ett tidigare lyckat anrop borttaget: arbetsytan utan anrop får kandidater. Fall 4.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_kandidater_287(text,timestamptz)',
  'and l.status = ''klar'' and l.tokens_out > 0 and l.created_at > p_nu - interval ''30 days'')',
  'and l.status = ''klar'' and l.tokens_out > 0 and l.created_at > p_nu - interval ''30 days'') is not null',
  4, 'vägar som aldrig har fungerat får prov');
rollback;
-- E4. En redan valbar väg räknas som kandidat. Fall 3. Mutationen syns bara om väg 1 saknar kvitto också i sin andra
--     byggklass efter provet i den första. Vägar som bara finns i en byggklass ställs därför sist; efter 525 står
--     annars en sådan väg (claude-opus-5-5, bara koda-stor) först.
begin;
update zeus_routing r set ordning = r.ordning + 1000
 where r.klass in ('koda-liten', 'koda-stor')
   and not exists (select 1 from zeus_routing x where x.klass in ('koda-liten', 'koda-stor') and x.klass <> r.klass
                      and x.provider = r.provider and x.model = r.model);
-- Utan mutationen är självtestet grönt också med den ordningen, så att det är mutationen som fångas.
do $$
begin
  if exists (select 1 from zeus_selftest_kvitto_startvag_287() where ok is not true) then
    raise exception '287: självtestet är rött före mutation E4';
  end if;
end $$;
select pg_temp.mutera287('zeus_kvitto_startvag_kandidater_287(text,timestamptz)',
  'where not p.valbar and p.klass is not null', 'where p.klass is not null',
  3, 'en valbar väg får nytt prov');
rollback;
-- E5. Sämsta byggklassen väljs i stället för den bästa. Fall 1.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_kandidater_287(text,timestamptz)',
  'array_agg(r.klass order by r.ordning, r.klass)', 'array_agg(r.klass order by r.ordning desc, r.klass desc)',
  1, 'fel byggklass på kortet');
rollback;
-- E6. Ingen gräns på tre prov per körning. Fall 2.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_287(text,timestamptz)',
  'order by k.ordning, k.provider, k.model limit 3 loop', 'order by k.ordning, k.provider, k.model limit 30 loop',
  2, 'fler än tre prov per körning');
rollback;
-- E7. Kortet läggs som tillgängligt i stället för redo att provas: inget prov görs. Fall 2.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_287(text,timestamptz)',
  '''tools'', ''ready_to_probe'', ''temporary'', v_antagande,', '''tools'', ''available'', ''temporary'', v_antagande,',
  2, 'kortet läggs utan prov');
rollback;
-- E8. Ett tillgängligt kort med utgånget kvitto väcks inte. Fall 5.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_287(text,timestamptz)',
  'elsif c.status = ''available'' and zeus_modellanslutning_nyckel_gallande(c.id) then', 'elsif false then',
  5, 'utgånget kvitto väcker inte kortet');
rollback;
-- E9. Nödstoppet prövas inte. Fall 6.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_287(text,timestamptz)',
  'or coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) then',
  'or coalesce((zeus_installning(''nodstopp'') #>> ''{}'')::boolean, false) and false then',
  6, 'nödstoppet stänger inte av startvägen');
rollback;
-- E10. Brytaren för återprov prövas inte. Fall 6.
begin;
select pg_temp.mutera287('zeus_kvitto_startvag_287(text,timestamptz)',
  'if not coalesce((zeus_installning(''vaxel.connection_recovery.v1'') #>> ''{}'')::boolean, false)',
  'if false',
  6, 'brytaren stänger inte av startvägen');
rollback;
