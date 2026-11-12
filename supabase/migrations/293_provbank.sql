-- 293: provbänken, steg K4 i åtgärdsplanen (ägarbeslut Tobias 2026-11-11; granskningen B04).
-- Kräver 033 och 038 (arbetsytor, routing, modellås). Rör inte modellvalet: zeus_modell_godkannande, zeus_routing,
-- 273 och 279 är oförändrade. Resultaten skrivs till en egen tabell och visas bara.
--
-- Varför: inget prov visar att en leverantör klarar en uppgiftstyp. Provbänken kör små kodningsuppgifter genom den
-- riktiga Växeln, en leverantör och modell i taget, och rättar svaren automatiskt (cloud/provbank).
--
-- Vad:
--   * Testarbetsytan `provbank` (is_test) med månadsbudgeten 50 kr. Taket upprätthålls av databasens vanliga
--     budgetgrind, inte av provbänkens egen räkning. Arbetsytan har inga nycklar förrän ägaren binder dem.
--   * zeus_provbank_kandidater(klass): vilka leverantörer och modeller som prövas.
--   * zeus_provbank_las / zeus_provbank_las_slapp: ett kort modellås i testarbetsytan, så att ett provanrop går till
--     exakt en modell. Det här är ett UNDANTAG från spärren "bara ägaren ändrar zeus_model_locks" (038), beslutat av
--     Tobias 2026-11-11 och avgränsat till arbetsytan `provbank`. Spärren gäller oförändrat för alla andra arbetsytor.
--   * zeus_provbank_resultat och zeus_provbank_registrera: utfallet per körning, uppgift och modell. Bara insert.
--   * zeus_provbank_senaste: senaste utfallet per klass och modell.
--
-- Återställning: drop view zeus_provbank_senaste; drop function zeus_provbank_registrera(jsonb),
-- zeus_provbank_las(text, text, text), zeus_provbank_las_slapp(), zeus_provbank_kandidater(text),
-- zeus_selftest_provbank_293(); drop table zeus_provbank_resultat; vyn zeus_vaxel_rekommendation från 038.
-- Arbetsytan `provbank` pausas av ägaren.

do $ordning293$ begin
  if to_regclass('zeus_model_locks') is null or to_regclass('zeus_routing') is null
     or to_regclass('zeus_workspaces') is null or to_regprocedure('zeus_styrning_guard()') is null then
    raise exception '293 kräver 033 och 038';
  end if;
end $ordning293$;

-- Testarbetsytan. Budgeten är taket för alla provkörningar under en månad.
insert into zeus_workspaces (slug, name, purpose, mandate, monthly_budget_sek, status, is_test, vaxel_pa,
                             tillatna_leverantorer)
select 'provbank', 'Provbänken', 'Provuppgifter per uppgiftstyp och modell (293). Inget riktigt arbete körs här.',
       'autonom', 50, 'aktiv', true, true,
       array(select p.id from zeus_providers p where p.aktiv order by p.id)
 where not exists (select 1 from zeus_workspaces where slug = 'provbank');

create table if not exists zeus_provbank_resultat (
  id bigint generated always as identity primary key,
  korning text not null check (korning ~ '^[0-9]{1,19}-[0-9]{1,4}$'),
  klass text not null check (klass in ('koda-liten', 'koda-stor')),
  provider text not null check (provider ~ '^[A-Za-z0-9][A-Za-z0-9._:/-]{0,119}$'),
  model text not null check (model ~ '^[A-Za-z0-9][A-Za-z0-9._:/-]{0,119}$'),
  uppgift text not null check (uppgift ~ '^[a-z0-9][a-z0-9-]{2,60}$'),
  utfall text not null check (utfall in ('godkand', 'underkand', 'fel')),
  orsak text not null check (length(orsak) between 1 and 200),
  tester int not null default 0 check (tester between 0 and 10000),
  kostnad_sek numeric(12,4) not null default 0 check (kostnad_sek between 0 and 1000),
  anrop_id uuid,
  -- Ett anrop skickades till Växeln, också om svaret aldrig kom (tidsgräns). Skiljer ett försök från "ej prövad".
  provad boolean not null default false,
  skapad_at timestamptz not null default now(),
  unique (korning, uppgift, provider, model)
);
create index if not exists zeus_provbank_resultat_par on zeus_provbank_resultat (klass, provider, model, skapad_at desc);
comment on table zeus_provbank_resultat is
  'Provbänkens utfall per körning, uppgift och modell (293). Skrivs bara av zeus_provbank_registrera. Styr inte modellvalet.';
alter table zeus_provbank_resultat enable row level security;
drop policy if exists zeus_provbank_resultat_owner_read on zeus_provbank_resultat;
create policy zeus_provbank_resultat_owner_read on zeus_provbank_resultat for select to authenticated
  using (public.is_admin());
revoke all on zeus_provbank_resultat from public, anon, authenticated, service_role;
grant select on zeus_provbank_resultat to authenticated, service_role;

-- Bara databasen och exekveraren (service_role) kör provbänkens funktioner.
create or replace function zeus_provbank_service()
returns void language plpgsql stable set search_path = public as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren kör provbänken (293)';
  end if;
end $$;
revoke all on function zeus_provbank_service() from public, anon, authenticated, service_role;

-- Kandidaterna för en klass: klassens egna vägar i routingen, och dessutom de Mistral- och Vertex-modeller som Zeus
-- redan använder i någon annan klass (granskningen pekar ut dem som de troligaste första alternativen till
-- Anthropic). Andra leverantörer först, så att ett nått tak inte går ut över dem.
create or replace function zeus_provbank_kandidater(p_klass text)
returns table (provider text, model text, ordning int)
language sql stable security definer set search_path = public as $$
  with egna as (
    select r.provider, r.model, min(r.ordning) as ordning from zeus_routing r
     where r.klass = p_klass and p_klass in ('koda-liten', 'koda-stor') group by r.provider, r.model
  ), extra as (
    select r.provider, r.model, 1000 + min(r.ordning) as ordning from zeus_routing r
     where p_klass in ('koda-liten', 'koda-stor') and r.provider in ('mistral', 'gemini_vertex_eu')
       and not exists (select 1 from egna e where (e.provider, e.model) = (r.provider, r.model))
     group by r.provider, r.model
  )
  select k.provider, k.model, k.ordning from (select * from egna union all select * from extra) k
   order by (k.provider = 'anthropic'), k.ordning, k.provider, k.model
$$;
revoke all on function zeus_provbank_kandidater(text) from public, anon, authenticated, service_role;
grant execute on function zeus_provbank_kandidater(text) to service_role;

-- Sätter klassens modellås i testarbetsytan till en kandidat, i högst fem minuter. Ett avbrutet prov läker alltså
-- sig självt. Låset skrivs som databasen själv (ägarspärren 038 släpper bara ägaren och databasen), och bara för
-- arbetsytan provbank: funktionen tar ingen arbetsyta som argument.
create or replace function zeus_provbank_las(p_klass text, p_provider text, p_model text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  w zeus_workspaces;
  v_claims text := current_setting('request.jwt.claims', true);
  v_till timestamptz := now() + interval '5 minutes';
begin
  perform zeus_provbank_service();
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'zeus_spärr: nödstoppet är på; provbänken kör inte';
  end if;
  select * into w from zeus_workspaces where slug = 'provbank';
  if w.id is null or not w.is_test or w.status <> 'aktiv' or not w.vaxel_pa then
    raise exception 'zeus_spärr: testarbetsytan provbank saknas, är pausad eller är inte en testyta';
  end if;
  if not exists (select 1 from zeus_provbank_kandidater(p_klass) k where (k.provider, k.model) = (p_provider, p_model)) then
    raise exception 'zeus_spärr: % / % är inte en kandidat för %', p_provider, p_model, p_klass;
  end if;
  perform pg_advisory_xact_lock(293, 1);
  perform set_config('request.jwt.claims', '', true);
  delete from zeus_model_locks where workspace_id = w.id;
  insert into zeus_model_locks (workspace_id, klass, provider, model, orsak, giltig_till)
  values (w.id, p_klass, p_provider, p_model, 'Provbänken (293): ett provanrop till exakt den här modellen', v_till);
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
  return jsonb_build_object('workspace', w.slug, 'klass', p_klass, 'provider', p_provider, 'model', p_model,
                            'giltig_till', v_till);
end $$;
revoke all on function zeus_provbank_las(text, text, text) from public, anon, authenticated, service_role;
grant execute on function zeus_provbank_las(text, text, text) to service_role;

create or replace function zeus_provbank_las_slapp()
returns int language plpgsql security definer set search_path = public as $$
declare
  v_claims text := current_setting('request.jwt.claims', true);
  n int;
begin
  perform zeus_provbank_service();
  perform set_config('request.jwt.claims', '', true);
  delete from zeus_model_locks l using zeus_workspaces w where w.id = l.workspace_id and w.slug = 'provbank' and w.is_test;
  get diagnostics n = row_count;
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
  return n;
end $$;
revoke all on function zeus_provbank_las_slapp() from public, anon, authenticated, service_role;
grant execute on function zeus_provbank_las_slapp() to service_role;

-- Tar emot rättningens resultat (cloud/provbank/ratta.py, schema zeus-provbank-resultat-v1). Allt eller inget:
-- en enda ogiltig rad stoppar hela körningen. Samma körning kan lämnas igen utan dubbletter.
create or replace function zeus_provbank_registrera(p jsonb)
returns int language plpgsql security definer set search_path = public as $$
declare
  r jsonb;
  n int := 0;
  m int;
begin
  perform zeus_provbank_service();
  if p is null or jsonb_typeof(p) <> 'object' or p ->> 'schema' is distinct from 'zeus-provbank-resultat-v1'
     or coalesce(p ->> 'korning', '') !~ '^[0-9]{1,19}-[0-9]{1,4}$'
     or jsonb_typeof(p -> 'rader') is distinct from 'array'
     or jsonb_array_length(p -> 'rader') not between 1 and 400 then
    raise exception 'zeus_spärr: provbänkens resultat har fel form';
  end if;
  for r in select * from jsonb_array_elements(p -> 'rader') loop
    if jsonb_typeof(r) <> 'object'
       or not exists (select 1 from zeus_provbank_kandidater(r ->> 'klass') k
                       where (k.provider, k.model) = (r ->> 'provider', r ->> 'model')) then
      raise exception 'zeus_spärr: en resultatrad gäller ingen kandidat (% / % / %)',
        r ->> 'klass', r ->> 'provider', r ->> 'model';
    end if;
    insert into zeus_provbank_resultat (korning, klass, provider, model, uppgift, utfall, orsak, tester, kostnad_sek, anrop_id,
                                        provad)
    values (p ->> 'korning', r ->> 'klass', r ->> 'provider', r ->> 'model', r ->> 'uppgift', r ->> 'utfall',
            left(coalesce(nullif(btrim(r ->> 'orsak'), ''), 'ingen orsak angiven'), 200),
            coalesce((r ->> 'tester')::int, 0), coalesce((r ->> 'kostnad_sek')::numeric, 0),
            case when r ->> 'anrop_id' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                 then (r ->> 'anrop_id')::uuid end,
            coalesce(r ->> 'provad', 'false') = 'true')
    on conflict (korning, uppgift, provider, model) do nothing;
    get diagnostics m = row_count;
    n := n + m;
  end loop;
  return n;
end $$;
revoke all on function zeus_provbank_registrera(jsonb) from public, anon, authenticated, service_role;
grant execute on function zeus_provbank_registrera(jsonb) to service_role;

-- Senaste körningen per klass och modell. `klarar` kräver att minst tre uppgifter rättades, att alla gick igenom
-- och att inget anrop föll. Ett anrop som föll är varken godkänt eller underkänt: modellen är då inte prövad.
-- Bara en körning där modellen faktiskt prövades räknas som senaste (ett svar rättades, ett anrop gjordes eller
-- ett anrop skickades utan svar).
-- Ett rökprov eller en stoppad körning som bara har "ej prövad" döljer alltså inte ett tidigare fullt resultat.
create or replace view zeus_provbank_senaste with (security_invoker = true) as
with senaste as (
  select distinct on (r.klass, r.provider, r.model) r.klass, r.provider, r.model, r.korning
    from zeus_provbank_resultat r
   where r.utfall in ('godkand', 'underkand') or r.anrop_id is not null or r.provad
   order by r.klass, r.provider, r.model, r.skapad_at desc, r.id desc
)
select r.klass, r.provider, r.model, r.korning,
       count(*) filter (where r.utfall = 'godkand')::int as godkanda,
       count(*) filter (where r.utfall = 'underkand')::int as underkanda,
       count(*) filter (where r.utfall = 'fel')::int as fel,
       count(*)::int as uppgifter,
       (count(*) filter (where r.utfall = 'godkand') >= 3 and count(*) filter (where r.utfall <> 'godkand') = 0) as klarar,
       round(sum(r.kostnad_sek), 4) as kostnad_sek,
       max(r.skapad_at) as provad_at
  from zeus_provbank_resultat r
  join senaste s on (s.klass, s.provider, s.model, s.korning) = (r.klass, r.provider, r.model, r.korning)
 where public.is_admin() or zeus_request_role() in ('service_role', '')
 group by r.klass, r.provider, r.model, r.korning;
revoke all on zeus_provbank_senaste from public, anon, authenticated, service_role;
grant select on zeus_provbank_senaste to authenticated, service_role;

-- Rekommendationen i Växeln (038) räknar kostnad per godkänt svar ur loggen. Provbänkens anrop har kostnad men
-- aldrig ett godkännande, så de skulle göra en modell dyrare än den är. Vyn är 038:s, ordagrant, utom att
-- arbetsytan provbank räknas bort. Kostnaden ligger kvar i arbetsytans budget.
create or replace view zeus_vaxel_rekommendation with (security_invoker = true) as
with stat as (
  select l.klass, l.provider, l.model,
         count(*) filter (where l.godkand) as godkanda,
         sum(l.kostnad_sek) / nullif(count(*) filter (where l.godkand), 0) as kpg,
         avg(l.latency_ms) as ms
  from zeus_vaxel_log l
  where l.status in ('klar', 'fel')
    and l.created_at > now() - make_interval(days => (zeus_installning('rekommendation.dagar') #>> '{}')::int)
    and l.workspace_id is distinct from (select w.id from zeus_workspaces w where w.slug = 'provbank')
  group by l.klass, l.provider, l.model),
nu as (
  select distinct on (r.klass) r.klass, r.provider, r.model
  from zeus_routing r where r.klass <> 'topp' order by r.klass, r.ordning)
select n.klass,
       n.provider as nuvarande_provider, n.model as nuvarande_model,
       sn.kpg as nuvarande_kostnad_per_godkant_sek,
       b.provider as rekommenderad_provider, b.model as rekommenderad_model,
       b.kpg as rekommenderad_kostnad_per_godkant_sek,
       b.godkanda as underlag_godkanda
from nu n
left join stat sn on (sn.klass, sn.provider, sn.model) = (n.klass, n.provider, n.model)
join lateral (
  select s.* from stat s
  join zeus_modell_godkannande g on (g.klass, g.provider, g.model) = (s.klass, s.provider, s.model) and g.godkand
  join zeus_routing r on (r.klass, r.provider, r.model) = (s.klass, s.provider, s.model)
  where s.klass = n.klass and (s.provider, s.model) <> (n.provider, n.model)
    and s.godkanda >= (zeus_installning('rekommendation.min_godkanda') #>> '{}')::int
    and (sn.kpg is null or s.kpg < sn.kpg)
  order by s.kpg, s.ms nulls last
  limit 1) b on true;

-- ================================================================ självtest
-- Körs i en egen transaktionsdel och rullas tillbaka. Inga anrop görs och inga nycklar läses.
create or replace function zeus_selftest_provbank_293()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  namn text[] := array[
    '1. kandidaterna är klassens vägar, andra leverantörer före Anthropic, och bara för kodklasserna',
    '2. låset sätts bara i testarbetsytan, för en kandidat, och ersätter ett tidigare provlås',
    '3. ägarspärren gäller som förut: exekveraren kan inte själv låsa en modell, varken här eller i en riktig arbetsyta',
    '4. nödstoppet och en pausad testyta stoppar låset',
    '5. resultaten tas emot allt eller inget, och samma körning ger inga dubbletter',
    '6. senaste körningen avgör, och ett anrop som föll är inte ett godkännande',
    '7. modellvalet är orört: provbänken skriver aldrig i godkännandetabellen eller routingen, och rekommendationen räknar bort den',
    '8. rättigheter: bara exekveraren kör provbänken, och ingen roll skriver i resultattabellen'];
  utfall boolean[] := array[false, false, false, false, false, false, false, false];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd', 'ej körd'];
  steg int := 1;
  w uuid;
  wz uuid;
  k record;
  k2 record;
  n int;
  n_godk bigint;
  n_rout bigint;
  v jsonb;
  s record;
  msg text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    select id into w from zeus_workspaces where slug = 'provbank';
    select id into wz from zeus_workspaces where slug = 'zeus';
    select count(*) into n_godk from zeus_modell_godkannande;
    select count(*) into n_rout from zeus_routing;

    -- 1
    msg := null;
    select * into k from zeus_provbank_kandidater('koda-liten') limit 1;
    if k.provider is null then msg := 'inga kandidater för koda-liten'; end if;
    if msg is null and exists (select 1 from zeus_provbank_kandidater('skriva')) then msg := 'en annan klass gav kandidater'; end if;
    if msg is null and exists (
         select 1 from (select c.provider, row_number() over () as rn from zeus_provbank_kandidater('koda-stor') c) a
          join (select c.provider, row_number() over () as rn from zeus_provbank_kandidater('koda-stor') c) b
            on b.rn > a.rn where a.provider = 'anthropic' and b.provider <> 'anthropic') then
      msg := 'Anthropic kom före en annan leverantör';
    end if;
    if msg is null and exists (select 1 from zeus_routing r where r.klass = 'koda-stor'
         and not exists (select 1 from zeus_provbank_kandidater('koda-stor') c where (c.provider, c.model) = (r.provider, r.model))) then
      msg := 'en väg i routingen saknas bland kandidaterna';
    end if;
    utfall[1] := msg is null; fel[1] := coalesce(msg, 'ok');

    -- 2
    steg := 2; msg := null;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    select * into k2 from zeus_provbank_kandidater('koda-liten') offset 1 limit 1;
    v := zeus_provbank_las('koda-liten', k.provider, k.model);
    v := zeus_provbank_las('koda-liten', coalesce(k2.provider, k.provider), coalesce(k2.model, k.model));
    if current_setting('request.jwt.claims', true) is distinct from '{"role":"service_role"}' then
      msg := 'anroparens roll återställdes inte efter låset';
    end if;
    perform set_config('request.jwt.claims', '', true);
    select count(*) into n from zeus_model_locks l where l.workspace_id = w;
    if msg is null and n <> 1 then msg := format('%s lås i testytan, väntade 1', n); end if;
    if msg is null and not exists (select 1 from zeus_model_locks l where l.workspace_id = w and l.klass = 'koda-liten'
         and (l.provider, l.model) = (coalesce(k2.provider, k.provider), coalesce(k2.model, k.model))
         and l.giltig_till <= now() + interval '5 minutes' and l.giltig_till > now()) then
      msg := 'låset pekar inte på den senaste kandidaten eller gäller för länge';
    end if;
    if msg is null and exists (select 1 from zeus_model_locks l where l.workspace_id is distinct from w
         and l.orsak like 'Provbänken (293)%') then msg := 'ett provlås hamnade i en annan arbetsyta'; end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_provbank_las('koda-liten', 'anthropic', 'finns-inte-293');
      msg := coalesce(msg, 'en modell som inte är kandidat låstes');
    exception when others then
      if sqlerrm not like 'zeus_spärr: % är inte en kandidat för %' then msg := coalesce(msg, sqlerrm); end if;
    end;
    begin
      perform zeus_provbank_las('skriva', k.provider, k.model);
      msg := coalesce(msg, 'en annan klass än kodning låstes');
    exception when others then
      if sqlerrm not like 'zeus_spärr: % är inte en kandidat för %' then msg := coalesce(msg, sqlerrm); end if;
    end;
    n := zeus_provbank_las_slapp();
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (n <> 1 or exists (select 1 from zeus_model_locks l where l.workspace_id = w)) then
      msg := 'låset släpptes inte';
    end if;
    utfall[2] := msg is null; fel[2] := coalesce(msg, 'ok');

    -- 3
    steg := 3; msg := null;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak) values (w, 'koda-liten', k.provider, k.model, 'direkt 293');
      msg := 'exekveraren kunde själv låsa en modell i testytan';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara ägaren ändrar zeus_model_locks%' then msg := sqlerrm; end if;
    end;
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak) values (wz, 'koda-liten', k.provider, k.model, 'direkt 293');
      msg := coalesce(msg, 'exekveraren kunde låsa en modell i en riktig arbetsyta');
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara ägaren ändrar zeus_model_locks%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    utfall[3] := msg is null; fel[3] := coalesce(msg, 'ok');

    -- 4
    steg := 4; msg := null;
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_provbank_las('koda-liten', k.provider, k.model);
      msg := 'låset sattes trots nödstopp';
    exception when others then
      if sqlerrm not like 'zeus_spärr: nödstoppet är på%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_workspaces set status = 'pausad' where id = w;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_provbank_las('koda-liten', k.provider, k.model);
      msg := coalesce(msg, 'låset sattes i en pausad testyta');
    exception when others then
      if sqlerrm not like 'zeus_spärr: testarbetsytan provbank saknas, är pausad%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set status = 'aktiv' where id = w;
    utfall[4] := msg is null; fel[4] := coalesce(msg, 'ok');

    -- 5
    steg := 5; msg := null;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    v := jsonb_build_object('schema', 'zeus-provbank-resultat-v1', 'korning', '293-1', 'rader', jsonb_build_array(
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-a', 'utfall', 'godkand', 'orsak', 'testerna gick igenom', 'tester', 6, 'kostnad_sek', 0.25),
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-b', 'utfall', 'godkand', 'orsak', 'testerna gick igenom', 'tester', 4, 'kostnad_sek', 0.25),
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-c', 'utfall', 'godkand', 'orsak', 'testerna gick igenom', 'tester', 4, 'kostnad_sek', 0.5)));
    n := zeus_provbank_registrera(v);
    if n <> 3 then msg := format('%s rader togs emot, väntade 3', n); end if;
    if msg is null and zeus_provbank_registrera(v) <> 0 then msg := 'samma körning gav dubbletter'; end if;
    begin
      perform zeus_provbank_registrera(jsonb_set(v, '{korning}', '"293-2"') || jsonb_build_object('rader', (v -> 'rader') ||
        jsonb_build_array(jsonb_build_object('klass', 'koda-liten', 'provider', 'anthropic', 'model', 'finns-inte-293', 'uppgift', 'prov-293-d', 'utfall', 'godkand', 'orsak', 'x'))));
      msg := coalesce(msg, 'en rad för en modell som inte är kandidat togs emot');
    exception when others then
      if sqlerrm not like 'zeus_spärr: en resultatrad gäller ingen kandidat%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if msg is null and exists (select 1 from zeus_provbank_resultat where korning = '293-2') then
      msg := 'en stoppad körning lämnade rader efter sig';
    end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    foreach v in array array['{"schema":"fel"}'::jsonb, '{"schema":"zeus-provbank-resultat-v1","korning":"../x","rader":[{}]}'::jsonb,
                             '{"schema":"zeus-provbank-resultat-v1","korning":"1-1","rader":[]}'::jsonb] loop
      begin
        perform zeus_provbank_registrera(v);
        msg := coalesce(msg, 'ett resultat med fel form togs emot');
      exception when others then
        if sqlerrm not like 'zeus_spärr: provbänkens resultat har fel form%' then msg := coalesce(msg, sqlerrm); end if;
      end;
    end loop;
    perform set_config('request.jwt.claims', '', true);
    utfall[5] := msg is null; fel[5] := coalesce(msg, 'ok');

    -- 6
    steg := 6; msg := null;
    select * into s from zeus_provbank_senaste where (klass, provider, model) = ('koda-liten', k.provider, k.model);
    if s.klarar is not true or s.godkanda <> 3 or s.uppgifter <> 3 or s.kostnad_sek <> 1.0 or s.korning <> '293-1' then
      msg := format('första körningen: %s', to_jsonb(s));
    end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_provbank_registrera(jsonb_build_object('schema', 'zeus-provbank-resultat-v1', 'korning', '293-3', 'rader', jsonb_build_array(
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-a', 'utfall', 'godkand', 'orsak', 'testerna gick igenom', 'tester', 6),
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-b', 'utfall', 'godkand', 'orsak', 'testerna gick igenom', 'tester', 4),
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-c', 'utfall', 'godkand', 'orsak', 'testerna gick igenom', 'tester', 4),
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-d', 'utfall', 'fel', 'orsak', 'leverantören nekade', 'tester', 0))));
    perform set_config('request.jwt.claims', '', true);
    select * into s from zeus_provbank_senaste where (klass, provider, model) = ('koda-liten', k.provider, k.model);
    if msg is null and (s.klarar is not false or s.korning <> '293-3' or s.fel <> 1 or s.godkanda <> 3 or s.uppgifter <> 4) then
      msg := format('andra körningen: %s', to_jsonb(s));
    end if;
    -- En senare körning där modellen inte prövades (bara fel utan anrop) döljer inte 293-3.
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_provbank_registrera(jsonb_build_object('schema', 'zeus-provbank-resultat-v1', 'korning', '293-4', 'rader', jsonb_build_array(
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-a', 'utfall', 'fel', 'orsak', 'ej prövad', 'tester', 0))));
    perform set_config('request.jwt.claims', '', true);
    select * into s from zeus_provbank_senaste where (klass, provider, model) = ('koda-liten', k.provider, k.model);
    if msg is null and s.korning is distinct from '293-3' then
      msg := format('en oprövad körning dolde den senaste prövade: %s', to_jsonb(s));
    end if;
    -- Ett anrop som skickades men aldrig fick svar (tidsgräns) är ett försök och blir senaste.
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    perform zeus_provbank_registrera(jsonb_build_object('schema', 'zeus-provbank-resultat-v1', 'korning', '293-5', 'rader', jsonb_build_array(
      jsonb_build_object('klass', 'koda-liten', 'provider', k.provider, 'model', k.model, 'uppgift', 'prov-293-a', 'utfall', 'fel', 'orsak', 'osäkert anrop', 'tester', 0, 'provad', true))));
    perform set_config('request.jwt.claims', '', true);
    select * into s from zeus_provbank_senaste where (klass, provider, model) = ('koda-liten', k.provider, k.model);
    if msg is null and (s.korning is distinct from '293-5' or s.klarar is not false) then
      msg := format('ett anrop utan svar räknades inte som försök: %s', to_jsonb(s));
    end if;
    utfall[6] := msg is null; fel[6] := coalesce(msg, 'ok');

    -- 7
    steg := 7; msg := null;
    if (select count(*) from zeus_modell_godkannande) <> n_godk then msg := 'godkännandetabellen ändrades'; end if;
    if msg is null and (select count(*) from zeus_routing) <> n_rout then msg := 'routingen ändrades'; end if;
    if msg is null and exists (select 1 from pg_proc p where p.proname like 'zeus\_provbank\_%'
         and p.prosrc ~* '(insert into|update|delete from)\s+(public\.)?(zeus_modell_godkannande|zeus_routing)') then
      msg := 'en provbänksfunktion skriver i godkännandetabellen eller routingen';
    end if;
    if msg is null and pg_get_viewdef('zeus_vaxel_rekommendation'::regclass) !~ 'provbank' then
      msg := 'rekommendationen räknar provbänkens anrop';
    end if;
    utfall[7] := msg is null; fel[7] := coalesce(msg, 'ok');

    -- 8
    steg := 8; msg := null;
    perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
    begin
      perform zeus_provbank_service();
      msg := 'en inloggad användare räknades som exekverare';
    exception when others then
      if sqlerrm not like 'zeus_spärr: bara exekveraren kör provbänken%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    if msg is null and (has_table_privilege('service_role', 'zeus_provbank_resultat', 'insert')
         or has_table_privilege('authenticated', 'zeus_provbank_resultat', 'insert')
         or has_table_privilege('anon', 'zeus_provbank_resultat', 'select')
         or has_table_privilege('anon', 'zeus_provbank_senaste', 'select')
         or has_function_privilege('authenticated', 'zeus_provbank_las(text, text, text)', 'execute')
         or has_function_privilege('anon', 'zeus_provbank_registrera(jsonb)', 'execute')
         or not has_function_privilege('service_role', 'zeus_provbank_las(text, text, text)', 'execute')) then
      msg := 'fel rättigheter på provbänkens tabell, vy eller funktioner';
    end if;
    utfall[8] := msg is null; fel[8] := coalesce(msg, 'ok');

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      fel[steg] := sqlerrm;
    end if;
  end;
  return query select namn[i], utfall[i], fel[i] from generate_series(1, 8) i;
end $$;
revoke all on function zeus_selftest_provbank_293() from public, anon, authenticated, service_role;
grant execute on function zeus_selftest_provbank_293() to service_role;
