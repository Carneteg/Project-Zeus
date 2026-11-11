-- 247: Jev (TypeSafe AI) i växeln, bara för typade beslut. Regelverket: docs/specs/MODELLROLLER.md avsnitt 4c.
--
-- Tobias 2026-11-06: "yes, it is a working key. Yes to production" (bygget och driftsättningen).
--
-- Vad: Jev är TypeSafes tjänst för typade beslut (POST https://api.typesafe.ai/v1/systemone, docs/jev/PROVPLAN.md).
-- Den tar en kontext och returnerar ett beslut som är låst till ett i förväg givet schema: en dataomvandlare, inte
-- en resonerande kodare. Växeln (supabase/functions/vaxel, samma PR) får en Jev-adapter som bara nås från en ny
-- klass, typat_beslut. Anropet bär ett JSON Schema; svaret måste vara ren JSON som stämmer exakt mot schemat.
--
-- Varför: rena typade beslut där ostrukturerad text måste tvingas in i ett strikt kontrakt innan den går till ett
-- externt API, och mycket specifik dataklassning där resultatet bara får vara en giltig datastruktur.
-- ALDRIG: Jev validerar inte uppdrag och granskar inte andra agenters utdata (valideringen i Zeus är deterministisk
-- mot contracts/uppdrag/uppdrag.v1.schema.json och kod/CI), och Jev skriver ingen källkod, refaktorerar inga
-- repofiler och bygger ingen applogik. Därför får Jev aldrig stå i någon annan klass, och klassen typat_beslut finns
-- inte bland uppdragens klasser.
--
-- 1. Kontrollerna av klass i zeus_klasser, zeus_routing, zeus_model_locks och zeus_vaxel_log får typat_beslut.
--    Alla befintliga värden finns kvar (zeus_routing har också topp).
-- 2. zeus_klasser: typat_beslut med tak 4 000 tokens (taket gäller bara reservationens uppskattning; Jevs
--    utdatatokens är gratis enligt prisraden från 114).
-- 3. zeus_vaxel_log.beslutsschema_sha256: avtrycket (sha256 över kanonisk JSON) av anropets schema.
-- 4. Spärren zeus_jev_typat_beslut_guard på zeus_routing, zeus_model_locks och zeus_vaxel_log (utom hoppade rader):
--    jev nekas i varje annan klass (också ett lås utan klass, som gäller alla klasser), typat_beslut nekas hos varje
--    annan leverantör, och en reservation i typat_beslut utan schemats avtryck nekas. Gäller även ägaren.
-- 5. zeus_routing: en enda rad, jev / jev-1.13.0 (modellnamnet i zeus_model_prices i drift, kontrollerat 2026-11-06).
--    Ingen reserv.
-- 6. zeus_vaxel_implementerade(): samma lista som IMPLEMENTERADE i supabase/functions/vaxel/contract.ts, med jev
--    (kontraktstestet jämför dem), med 191:s fasta search_path. 191:s och 244:s självtest får den nya listan.
-- 7. jev.prov_per_dygn: 200 anrop per arbetsyta och Stockholmsdygn (också anrop som blev fel), max 200. Taket prövas
--    som förut i reservationsgrinden (114/146). 0 stänger Jev.
-- 8. zeus_providers.anteckning för jev beskriver rollen. Arbetsytan projekt får jev där den saknas (241:s regel: varje
--    leverantör som växeln kan anropa); i drift har både zeus och projekt redan jev. Leverantören aktiveras inte här.
-- 9. 114:s självtest zeus_selftest_jev_grind provade Jev i klassen klassa, som spärren nu nekar: kopierad i sin
--    helhet med klassen typat_beslut och ett schemaavtryck (märkt 247).
-- 10. zeus_selftest_jev_247(): körs av postgres, rullas tillbaka. Mutationsprov: tests/db/jev_typat_beslut_247.sql.
-- 3b. Styrkontraktets undantag (granskningen av 247): Jev får aldrig styrkontraktet, så Jevs rader i växelns logg
--    bär inte stämpeln (styrkontrakt_version och styrkontrakt_sha256 är null) utan styrkontrakt_undantag =
--    'jev_typat_beslut', som bara godtas för jev i typat_beslut och krävs där. Undantaget står i
--    contracts/zeus/governance.undantag.v1.json (Tobias Jev-profil 2026-11-06; Tobias 2026-11-06: "580 skriv in
--    undantaget"); governance.v1.json och dess sha256
--    är oförändrade. 169:s zeus_vaxel_styrkontrakt_guard kopieras i sin helhet med undantaget först (märkt 247);
--    ett uppdrag bakom en sådan rad måste finnas och bära växelns styrkontrakt.
--
-- Driftordning: migrationen först, sedan växeln (supabase/functions/vaxel) driftsatt om från samma commit. Mellan
-- de två stegen är allt stängt för Jev: den gamla växeln känner inte klassen typat_beslut (400 okänd klass) och
-- hoppar över jev med "växeln saknar kod för leverantören än" (dess IMPLEMENTERADE saknar jev). Växeln driftsätts
-- aldrig före migrationen: den nya koden skriver beslutsschema_sha256, som inte finns före 247.
-- Kräver 114, 223 och 244 (spärr överst). Inga data raderas. Ingen nyckel läggs in eller läses.

-- Spärr: 247 bygger på 114 (Jevs pris och dygnstak), 223 (klasskontrollerna med las-stor) och 244 (listan med openai).
-- Saknas något, eller finns redan en Jev-rad som spärren skulle neka, avbryts migrationen här, innan något ändras.
do $$
begin
  if not exists (select 1 from zeus_model_prices where provider = 'jev' and model = 'jev-1.13.0')
     or not exists (select 1 from zeus_installningar where nyckel = 'jev.prov_per_dygn') then
    raise exception '247 kräver 114 (priset jev/jev-1.13.0 och inställningen jev.prov_per_dygn): kör 114 först';
  end if;
  if not exists (select 1 from zeus_klasser where klass = 'las-stor') then
    raise exception '247 kräver 223 (klassen las-stor): kör 223 först';
  end if;
  if not ('openai' = any(zeus_vaxel_implementerade())) then
    raise exception '247 kräver 244 (zeus_vaxel_implementerade med openai): kör 244 först';
  end if;
  if to_regprocedure('public.zeus_vaxel_styrkontrakt_guard()') is null
     or pg_get_functiondef(to_regprocedure('public.zeus_vaxel_styrkontrakt_guard()'))
        not like '%zeus-governance-v2%9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd%' then
    raise exception '247 kräver 163 och 169 (zeus_vaxel_styrkontrakt_guard bunden till zeus-governance-v2): kör dem först';
  end if;
  if exists (select 1 from zeus_routing where provider = 'jev' and klass <> 'typat_beslut')
     or exists (select 1 from zeus_model_locks where provider = 'jev' and klass is distinct from 'typat_beslut') then
    raise exception '247: jev står redan i en annan klass i zeus_routing eller zeus_model_locks; ägaren tar bort raden först';
  end if;
end $$;

-- ================================================================ 1. kontrollerna av klass

alter table zeus_klasser drop constraint if exists zeus_klasser_klass_check;
alter table zeus_klasser add constraint zeus_klasser_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'las-stor', 'typat_beslut'));

alter table zeus_routing drop constraint if exists zeus_routing_klass_check;
alter table zeus_routing add constraint zeus_routing_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'topp', 'las-stor', 'typat_beslut'));

alter table zeus_model_locks drop constraint if exists zeus_model_locks_klass_check;
alter table zeus_model_locks add constraint zeus_model_locks_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'las-stor', 'typat_beslut'));

alter table zeus_vaxel_log drop constraint if exists zeus_vaxel_log_klass_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_klass_check
  check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska',
                   'research', 'bild/media', 'las-stor', 'typat_beslut'));

-- ================================================================ 2. klassen

insert into zeus_klasser (klass, beskrivning, max_tokens_tak) values
  ('typat_beslut', 'Typade beslut: text in, ett beslut låst till anropets JSON Schema ut. Bara Jev, ingen reserv. Aldrig validering av uppdrag, granskning eller kod', 4000)
on conflict (klass) do nothing;

-- ================================================================ 3. schemats avtryck

alter table zeus_vaxel_log add column if not exists beslutsschema_sha256 text;
alter table zeus_vaxel_log drop constraint if exists zeus_vaxel_log_beslutsschema_sha256_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_beslutsschema_sha256_check
  check (beslutsschema_sha256 is null or beslutsschema_sha256 ~ '^[0-9a-f]{64}$');
comment on column zeus_vaxel_log.beslutsschema_sha256 is
  '247: sha256 (hex) över kanonisk JSON av anropets beslutsschema i klassen typat_beslut. Krävs för en reservation där.';

-- ================================================================ 3b. styrkontraktets undantag

-- Tobias Jev-profil 2026-11-06 (docs/specs/MODELLROLLER.md avsnitt 4c): Jev är bara för typade beslut, aldrig
-- validering eller kod, och får aldrig styrkontraktet (växeln skickar bara modell, kontext och frågor). Raden visar
-- det: ingen stämpel, och undantaget i stället. Undantaget: contracts/zeus/governance.undantag.v1.json.
-- Kontrollen gäller alla roller och alla rader (också hoppade): undantaget krävs för jev i typat_beslut, godtas
-- bara där och bara utan stämpel. Leverantör och klass kan inte ändras på en loggad rad (164), så inte heller
-- undantaget. Det finns inga rader i typat_beslut före 247.
alter table zeus_vaxel_log add column if not exists styrkontrakt_undantag text;
alter table zeus_vaxel_log drop constraint if exists zeus_vaxel_log_styrkontrakt_undantag_check;
alter table zeus_vaxel_log add constraint zeus_vaxel_log_styrkontrakt_undantag_check
  check ((styrkontrakt_undantag is not null) = (provider = 'jev' and klass = 'typat_beslut')
         and (styrkontrakt_undantag is null
              or (styrkontrakt_undantag = 'jev_typat_beslut'
                  and styrkontrakt_version is null and styrkontrakt_sha256 is null)));
comment on column zeus_vaxel_log.styrkontrakt_undantag is
  '247: jev_typat_beslut när styrkontraktet inte levererades (Jev i typat_beslut, contracts/zeus/governance.undantag.v1.json). Annars null.';

-- 169:s version, kopierad i sin helhet; bara undantaget först är nytt (märkt 247).
create or replace function public.zeus_vaxel_styrkontrakt_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- 247: Jev i typat_beslut får aldrig styrkontraktet. Raden bär undantaget i stället för stämpeln
  -- (zeus_vaxel_log_styrkontrakt_undantag_check binder det till jev och typat_beslut). Ett uppdrag bakom raden
  -- prövas ändå: det ska finnas och bära växelns styrkontrakt, eftersom raden själv saknar stämpeln.
  if new.styrkontrakt_undantag = 'jev_typat_beslut' and new.provider = 'jev' and new.klass = 'typat_beslut'
     and new.styrkontrakt_version is null and new.styrkontrakt_sha256 is null then
    if new.task_id is not null and not exists (
      select 1 from public.agent_tasks t
      join public.zeus_styrkontrakt k
        on (k.version, k.sha256) =
           (t.styrkontrakt_version, t.styrkontrakt_sha256)
      where t.id = new.task_id
        and (t.styrkontrakt_version, t.styrkontrakt_sha256) =
            ('zeus-governance-v2'::text, '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'::text)
    ) then
      raise exception 'vaxel_spärr: uppdraget bakom Jevs undantag saknar växelns styrkontrakt (247)';
    end if;
    return new;
  end if;
  if new.styrkontrakt_version is null and new.styrkontrakt_sha256 is null
     and public.zeus_request_role() = '' then
    return new;
  end if;
  if (new.styrkontrakt_version, new.styrkontrakt_sha256) is distinct from
     ('zeus-governance-v2'::text, '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'::text) then
    raise exception 'vaxel_spärr: växelns styrkontrakt saknas eller har fel version/hash';
  end if;
  if new.task_id is null then
    return new;
  end if;
  if not exists (
    select 1 from public.agent_tasks t
    join public.zeus_styrkontrakt k
      on (k.version, k.sha256) =
         (t.styrkontrakt_version, t.styrkontrakt_sha256)
    where t.id = new.task_id
      and (t.styrkontrakt_version, t.styrkontrakt_sha256) =
          (new.styrkontrakt_version, new.styrkontrakt_sha256)
  ) then
    raise exception 'vaxel_spärr: uppdragets styrkontrakt matchar inte växelns version/hash';
  end if;
  return new;
end $$;
revoke all on function public.zeus_vaxel_styrkontrakt_guard() from public, anon, authenticated, service_role;

-- ================================================================ 4. spärren

create or replace function zeus_jev_typat_beslut_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.provider = 'jev' and new.klass is distinct from 'typat_beslut' then
    raise exception 'zeus_spärr: jev används bara i klassen typat_beslut (247)';
  end if;
  if new.klass = 'typat_beslut' and new.provider is distinct from 'jev' then
    raise exception 'zeus_spärr: typat_beslut går bara till jev (247)';
  end if;
  if tg_table_name = 'zeus_vaxel_log' and new.klass = 'typat_beslut'
     and (to_jsonb(new) ->> 'beslutsschema_sha256') is null then
    raise exception 'zeus_spärr: typat_beslut kräver ett beslutsschema (247)';
  end if;
  return new;
end $$;
revoke all on function zeus_jev_typat_beslut_guard() from public, anon, authenticated, service_role;

drop trigger if exists zeus_routing_jev_typat_beslut on zeus_routing;
create trigger zeus_routing_jev_typat_beslut before insert or update on zeus_routing
  for each row execute function zeus_jev_typat_beslut_guard();
drop trigger if exists zeus_model_locks_jev_typat_beslut on zeus_model_locks;
create trigger zeus_model_locks_jev_typat_beslut before insert or update on zeus_model_locks
  for each row execute function zeus_jev_typat_beslut_guard();
-- Växelns logg: en reservation (och varje ändring av den) prövas. En hoppad rad (0 kr) är loggen över att växeln
-- vägrade en väg, till exempel jev i routningen för en annan klass; den ska skrivas så att vägran syns.
drop trigger if exists zeus_vaxel_log_jev_typat_beslut on zeus_vaxel_log;
create trigger zeus_vaxel_log_jev_typat_beslut before insert or update on zeus_vaxel_log
  for each row when (new.status is distinct from 'hoppad') execute function zeus_jev_typat_beslut_guard();

-- ================================================================ 5. routningen

-- En enda rad och ingen reserv. Läggs bara till om klassen saknar rader.
insert into zeus_routing (klass, ordning, provider, model, verktyg)
select 'typat_beslut', 1, 'jev', 'jev-1.13.0', '{}'::text[]
where not exists (select 1 from zeus_routing where klass = 'typat_beslut');

-- ================================================================ 6. växelns kod

-- Samma lista som IMPLEMENTERADE i supabase/functions/vaxel/contract.ts (kontraktstestet jämför dem).
-- Fast tomt search_path som i 191 (create or replace tar bort den annars).
create or replace function zeus_vaxel_implementerade()
returns text[] language sql immutable set search_path = '' as $$
  select array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo']
$$;
revoke all on function zeus_vaxel_implementerade() from public, anon, authenticated;

-- 191:s självtest (244:s version) med den nya listan.
create or replace function zeus_selftest_search_path_konstanter()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
begin
  test := 'de tre konstantfunktionerna har search_path satt';
  ok := (select count(*) from pg_proc p
          where p.pronamespace = 'public'::regnamespace
            and p.proname in ('zeus_vaxel_implementerade', 'zeus_moln_timeout_min', 'zeus_moln_omforsokbar')
            and 'search_path=""' = any(p.proconfig)) = 3;
  detalj := (select string_agg(p.proname || '=' || coalesce(array_to_string(p.proconfig, ','), '-'), '; ' order by p.proname)
               from pg_proc p where p.pronamespace = 'public'::regnamespace
                and p.proname in ('zeus_vaxel_implementerade', 'zeus_moln_timeout_min', 'zeus_moln_omforsokbar'));
  return next;

  test := 'resultaten är oförändrade';
  ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo']  -- 247
        and zeus_moln_timeout_min() = 30
        and zeus_moln_omforsokbar('start_uteblev') and zeus_moln_omforsokbar('stoppad_fore_start:order_stoppad')
        and not zeus_moln_omforsokbar('runtime_fel') and not zeus_moln_omforsokbar(null);
  detalj := null;
  return next;
end $$;
revoke all on function zeus_selftest_search_path_konstanter() from public, anon, authenticated, service_role;

-- 244:s självtest med den nya listan. Kopierad från 244 i sin helhet; bara listan i prov 1 är ändrad (märkt 247).
create or replace function zeus_selftest_openai_aistudio_244()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  n int;
  r record;
  pws uuid;
  k text;
  val jsonb;
  ovriga text[];
begin
  begin
    -- 1. Växelns kod: listan är exakt kodens, med de två nya.
    test := 'zeus_vaxel_implementerade har openai och gemini_aistudio, i kodens ordning';
    ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo'];  -- 247
    detalj := case when ok then 'ok' else zeus_vaxel_implementerade()::text end; return next;

    -- 2. Priserna: aktiva, med cachepriser och faktor för långt underlag; gpt-6.1-sol exakt; AI Studio med cacheträff.
    msg := null;
    for r in select v.model, p.aktiv, p.sek_per_mtok_in, p.sek_per_mtok_out, p.sek_per_mtok_cache_las, p.sek_per_mtok_cache_skriv,
                    p.lang_kontext_troskel, p.lang_kontext_faktor
               from (values ('gpt-6-luna'), ('gpt-6.1-sol'), ('gpt-6-astra')) v(model)
               left join zeus_model_prices_idag p on p.provider = 'openai' and p.model = v.model loop
      if r.aktiv is not true or r.sek_per_mtok_in is null or r.sek_per_mtok_out is null or r.sek_per_mtok_cache_las is null
         or r.sek_per_mtok_cache_skriv is null then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar aktivt pris eller cachepris';
      end if;
      if r.lang_kontext_troskel is distinct from 272000 or r.lang_kontext_faktor is distinct from 2.00 then
        msg := coalesce(msg || '; ', '') || r.model || ' saknar faktorn för långt underlag';
      end if;
    end loop;
    if not exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'gpt-6.1-sol'
                    and (sek_per_mtok_in, sek_per_mtok_out, sek_per_mtok_cache_las, sek_per_mtok_cache_skriv) = (22.00, 110.00, 1.10, 27.50)) then
      msg := coalesce(msg || '; ', '') || 'gpt-6.1-sol har inte 22/110/1,10/27,50 kr';
    end if;
    if not exists (select 1 from zeus_model_prices_idag where provider = 'gemini_aistudio' and model = 'gemini-3.8-flash'
                    and aktiv and sek_per_mtok_in is not null and sek_per_mtok_cache_las is not null) then
      msg := coalesce(msg || '; ', '') || 'gemini-3.8-flash (AI Studio) saknar aktivt pris med cacheträff';
    end if;
    if exists (select 1 from zeus_model_prices where provider = 'openai' and model = 'codex' and tier <> 'abonnemang') then
      msg := coalesce(msg || '; ', '') || 'codex är inte längre abonnemang';
    end if;
    test := 'priserna för gpt-6-luna, gpt-6.1-sol och gpt-6-astra är aktiva med cache och långt underlag; AI Studio med cacheträff';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen: byggarklasserna har de nya modellerna, ingen av dem först, och DeepSeek och MiMo står kvar sist.
    msg := null;
    for r in select * from (values ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'), ('koda-liten', 'openai', 'gpt-6.1-sol'),
                                   ('koda-stor', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                   ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
      select count(*) into n from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model;
      if n <> 1 then msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' i ' || r.klass || ': ' || n || ' rader'; end if;
      if exists (select 1 from zeus_routing x where x.klass = r.klass and x.provider = r.provider and x.model = r.model
                  and x.ordning = (select min(y.ordning) from zeus_routing y where y.klass = r.klass)) then
        msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' står först i ' || r.klass;
      end if;
    end loop;
    for r in select x.klass, x.provider from zeus_routing x
              where x.provider in ('deepseek', 'xiaomi_mimo')
                and x.ordning < (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')) loop
      msg := coalesce(msg || '; ', '') || r.provider || ' står inte sist i ' || r.klass;
    end loop;
    test := 'routningen: de nya i koda-liten och koda-stor, aldrig först; deepseek och xiaomi_mimo kvar sist';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: bara Vertex EU, och spärren nekar de nya leverantörerna.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['openai', 'gemini_aistudio'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 51, k, case k when 'openai' then 'gpt-6.1-sol' else 'gemini-3.8-flash' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar openai och gemini_aistudio';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Förmågan: api-väg och rätt nivå för trappan.
    select count(*) into n from zeus_modell_formaga f
     where f.vag = 'api' and ((f.provider, f.model, f.niva) in (('openai', 'gpt-6.1-sol', 2), ('openai', 'gpt-6-astra', 3),
                                                                 ('gemini_aistudio', 'gemini-3.8-flash', 2)));
    test := 'förmågan: gpt-6.1-sol nivå 2, gpt-6-astra nivå 3, gemini-3.8-flash (AI Studio) nivå 2, alla api';
    ok := n = 3; detalj := case when ok then 'ok' else n || ' av 3' end; return next;

    -- 6. Anropbarhetskontrollen: utan nyckel i projekt är ingen av dem valbar som byggare.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('openai', 'gemini_aistudio');
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6-astra'),
                                     ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if zeus_modell_anropbar(r.provider, r.model) or zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' valbar utan nyckel';
        end if;
      end loop;
    end if;
    test := 'utan nyckel i projekt är openai och gemini_aistudio inte valbara som byggare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Med en fungerande nyckel i projekt: valbara i båda byggarklasserna och i trappan; abonnemangen fortfarande inte.
    msg := null;
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
      update zeus_providers set aktiv = true where id in ('openai', 'gemini_aistudio') and not aktiv;
      foreach k in array array['openai', 'gemini_aistudio'] loop
        update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array[k]
         where id = pws and not (k = any(tillatna_leverantorer));
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), pws, k, 'självtest 244', gen_random_uuid(), 'zzzz', 'fungerar');
      end loop;
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6.1-sol'),
                                     ('koda-stor', 'openai', 'gpt-6-astra'), ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'),
                                     ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if not zeus_modell_valbar(r.klass, r.provider, r.model) then
          msg := coalesce(msg || '; ', '') || r.provider || '/' || r.model || ' inte valbar i ' || r.klass;
        end if;
      end loop;
      if zeus_modell_anropbar('openai', 'codex') or zeus_modell_anropbar('gemini_aistudio', 'jules') then
        msg := coalesce(msg || '; ', '') || 'en abonnemangsagent blev anropbar';
      end if;
      -- Trappan (227): med alla andra leverantörer upptagna väljer nivå 2 en av de nya, och nivå 3 gpt-6-astra.
      if to_regprocedure('zeus_byggorder_fri_modell(integer,bigint,bigint,text[],numeric)') is not null then
        select array_agg(p.id) into ovriga from zeus_providers p where p.id not in ('openai', 'gemini_aistudio');
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 2, 20000::bigint, 4000::bigint, ovriga;
        if val is null or not (val ->> 'provider') in ('openai', 'gemini_aistudio') then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 2 valde ' || coalesce(val::text, 'ingen');
        end if;
        execute 'select zeus_byggorder_fri_modell($1, $2, $3, $4, null)' into val using 3, 20000::bigint, 4000::bigint, ovriga;
        if val is null or val ->> 'model' <> 'gpt-6-astra' then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 3 valde ' || coalesce(val::text, 'ingen');
        end if;
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är de valbara som byggare i koda-liten och koda-stor och i trappan';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_openai_aistudio_244() from public, anon, authenticated, service_role;

-- ================================================================ 7. dygnstaket

-- Ägarens beslut 2026-11-06: 200 Jev-anrop per arbetsyta och dygn. max höjs först, så att värdet ryms.
update zeus_installningar
   set max = 200, standard = '200', varde = '200',
       beskrivning = 'Högst så här många Jev-anrop per arbetsyta och dygn (Stockholm), också anrop som blev fel (114). Jev används bara i klassen typat_beslut (247). 0 stänger Jev.'
 where nyckel = 'jev.prov_per_dygn' and (max is distinct from 200 or varde is distinct from '200'::jsonb
                                        or standard is distinct from '200'::jsonb);

-- ================================================================ 8. leverantören och arbetsytan projekt

update zeus_providers
   set anteckning = '247: bara klassen typat_beslut genom växeln. Typade beslut: text in, ett beslut låst till anropets JSON Schema ut (dataomvandlare, inte resonerande kodare). Aldrig validering av uppdrag, granskning av andra agenters utdata, källkod, refaktorering eller applogik (docs/specs/MODELLROLLER.md). Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228).'
 where id = 'jev' and anteckning not like '247:%';

-- 241:s regel (Tobias 2026-11-06: "alla modeller kan hantera polymorphic"): projekt har varje leverantör som växeln kan
-- anropa. Sist och bara där den saknas.
update zeus_workspaces set tillatna_leverantorer = tillatna_leverantorer || array['jev']
 where slug = 'projekt' and not ('jev' = any(tillatna_leverantorer));

-- ================================================================ 9. 114:s självtest (klassen typat_beslut)

-- Kopierad från 114 i sin helhet. Prov 2 reserverar Jev i klassen typat_beslut med ett schemaavtryck (247: spärren
-- nekar Jev i klassa); övrigt oförändrat.
create or replace function zeus_selftest_jev_grind()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  msg text;
  rad uuid;
  avtryck text := repeat('ab', 32);  -- 247
begin
  -- Gemensamt för fallen: zeus är aktiv, tillåter anthropic och
  -- jev, har budget och inget modellås; nödstoppet är av och Jev har tak 1.
  -- 1. Nödstoppet nekar en reservation men inte en överhoppad modell.
  msg := null;
  begin
    perform zeus_jev_grind_testlage(ws);
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare)
    values (ws, 'klassa', 'anthropic', 'claude-haiku-5-5', 'hoppad', 0, 'självtest', 'selftest');
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
      values (ws, 'klassa', 'anthropic', 'claude-haiku-5-5', 'reserverad', 0.01, 'selftest');
      msg := 'en reservation gick igenom med nödstoppet på';
    exception when others then
      if sqlerrm !~ 'nödstoppet' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nödstoppet nekar reservationer i databasen; överhoppade modeller loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Jev: ett anrop per dygn, också när det första blev fel; 0 stänger.
  msg := null;
  begin
    perform zeus_jev_grind_testlage(ws);
    -- Dygnets riktiga Jev-anrop räknas med: taket sätts över dem.
    update zeus_installningar set varde = to_jsonb((select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date) + 1)
     where nyckel = 'jev.prov_per_dygn';
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)  -- 247
    values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'owner-jev-trial', avtryck, 'jev_typat_beslut')
    returning id into rad;
    update zeus_vaxel_log set status = 'fel', fel = 'självtest', kostnad_sek = 0 where id = rad;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)  -- 247
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'owner-jev-trial', avtryck, 'jev_typat_beslut');
      msg := 'ett andra Jev-anrop samma dygn gick igenom efter ett fel';
    exception when others then
      if sqlerrm !~ 'Jev-tak' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    if msg is null then
      update zeus_installningar set varde = '0' where nyckel = 'jev.prov_per_dygn';
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)  -- 247
        values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'owner-jev-trial', avtryck, 'jev_typat_beslut');
        msg := 'taket 0 stängde inte Jev';
      exception when others then
        if sqlerrm !~ 'Jev-tak' then msg := 'fel orsak vid tak 0: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'Jev: högst jev.prov_per_dygn anrop per dygn, också efter fel; 0 stänger';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Vanliga reservationer går igenom som förut.
  msg := null;
  begin
    perform zeus_jev_grind_testlage(ws);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare)
    values (ws, 'klassa', 'anthropic', 'claude-haiku-5-5', 'reserverad', 0.01, 'selftest');
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en vanlig reservation går igenom';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_jev_grind() from public, anon, authenticated;

-- ================================================================ 10. självtestet

-- Kör: select * from zeus_selftest_jev_247();  Allt rullas tillbaka.
create or replace function zeus_selftest_jev_247()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  k record;
  n int;
  ws uuid;
  annan record;
  v text;
  rad uuid;
  avtryck text := repeat('cd', 32);
  gamla text[] := array['klassa', 'sammanfatta', 'skriva', 'koda-liten', 'koda-stor', 'granska', 'research', 'bild/media', 'las-stor'];
begin
  begin
    -- 1. Klassen finns, är aktiv och har taket 4 000.
    select * into k from zeus_klasser where klass = 'typat_beslut';
    test := 'klassen typat_beslut finns, är aktiv och har tak 4000';
    ok := k.klass is not null and k.aktiv and k.max_tokens_tak = 4000;
    detalj := case when ok then 'ok' else coalesce(row_to_json(k)::text, 'klassen saknas') end; return next;

    -- 2. Exakt en routningsrad, och den är jev / jev-1.13.0; jev finns inte i någon annan klass.
    select count(*) into n from zeus_routing where klass = 'typat_beslut';
    select * into k from zeus_routing where klass = 'typat_beslut' order by ordning limit 1;
    test := 'routningen för typat_beslut har exakt en rad: jev / jev-1.13.0, och jev står i ingen annan klass';
    ok := n = 1 and k.provider = 'jev' and k.model = 'jev-1.13.0' and k.ordning = 1
          and not exists (select 1 from zeus_routing where provider = 'jev' and klass <> 'typat_beslut');
    detalj := case when ok then 'ok' else n || ' rader, första ' || coalesce(k.provider || '/' || k.model, 'ingen') end; return next;

    -- 3. Växelns kod: listan är exakt kodens, med jev.
    test := 'zeus_vaxel_implementerade har jev, i kodens ordning';
    ok := zeus_vaxel_implementerade() = array['anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'mistral', 'jev', 'deepseek', 'xiaomi_mimo'];
    detalj := case when ok then 'ok' else zeus_vaxel_implementerade()::text end; return next;

    -- En annan leverantör med ett pris (främmande nyckeln kräver det).
    select provider, model into annan from zeus_model_prices
     where provider <> 'jev' order by (provider = 'anthropic') desc, provider, model limit 1;

    -- 4. Spärren i zeus_routing: jev i en annan klass och en annan leverantör i typat_beslut nekas.
    msg := null;
    if annan.provider is null then msg := 'ingen annan leverantör att pröva med'; end if;
    foreach v in array array['koda-liten', 'koda-stor', 'granska', 'skriva', 'klassa', 'topp'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model) values (v, 97, 'jev', 'jev-1.13.0');
        msg := coalesce(msg || '; ', '') || 'jev godtogs i ' || v;
      exception when others then
        if sqlerrm not like 'zeus_spärr: jev används bara i klassen typat_beslut%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    begin
      update zeus_routing set klass = 'koda-liten', ordning = 96 where klass = 'typat_beslut';
      if found then msg := coalesce(msg || '; ', '') || 'jev-raden kunde flyttas till koda-liten'; end if;
    exception when others then
      if sqlerrm not like 'zeus_spärr: jev används bara i klassen typat_beslut%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      update zeus_routing set provider = 'jev', model = 'jev-1.13.0'
       where id = (select id from zeus_routing where klass = 'koda-liten' order by ordning limit 1);
      if found then msg := coalesce(msg || '; ', '') || 'en rad i koda-liten kunde ändras till jev'; end if;
    exception when others then
      if sqlerrm not like 'zeus_spärr: jev används bara i klassen typat_beslut%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      insert into zeus_routing (klass, ordning, provider, model) values ('typat_beslut', 2, annan.provider, annan.model);
      msg := coalesce(msg || '; ', '') || annan.provider || ' godtogs i typat_beslut';
    exception when others then
      if sqlerrm not like 'zeus_spärr: typat_beslut går bara till jev%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    -- Motprov: jev-raden i typat_beslut kan ändras, så att spärren inte nekar allt.
    begin
      update zeus_routing set ordning = 5 where klass = 'typat_beslut' and provider = 'jev';
      if not found then msg := coalesce(msg || '; ', '') || 'jev-raden i typat_beslut saknas'; end if;
    exception when others then msg := coalesce(msg || '; ', '') || 'jev nekades i typat_beslut: ' || sqlerrm;
    end;
    test := 'zeus_routing: jev nekas i varje annan klass, typat_beslut nekar varje annan leverantör, jev godtas där';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Spärren i zeus_model_locks: ett lås till jev utan klass eller i en annan klass, och ett lås i typat_beslut
    --    till en annan leverantör, nekas.
    msg := null;
    select id into ws from zeus_workspaces where slug = 'zeus';
    if ws is null then msg := 'arbetsytan zeus saknas'; end if;
    delete from zeus_model_locks where workspace_id = ws;  -- återrullas med självtestet
    foreach v in array array['koda-liten', 'granska', '*'] loop
      begin
        insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
        values (ws, nullif(v, '*'), 'jev', 'jev-1.13.0', 'självtest 247');
        msg := coalesce(msg || '; ', '') || 'ett lås till jev godtogs i ' || v;
      exception when others then
        if sqlerrm not like 'zeus_spärr: jev används bara i klassen typat_beslut%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
      values (ws, 'typat_beslut', annan.provider, annan.model, 'självtest 247');
      msg := coalesce(msg || '; ', '') || 'ett lås i typat_beslut till ' || annan.provider || ' godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: typat_beslut går bara till jev%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      insert into zeus_model_locks (workspace_id, klass, provider, model, orsak)
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'självtest 247');
    exception when others then msg := coalesce(msg || '; ', '') || 'ett lås till jev i typat_beslut nekades: ' || sqlerrm;
    end;
    begin
      update zeus_model_locks set klass = null where workspace_id = ws and klass = 'typat_beslut';
      if found then msg := coalesce(msg || '; ', '') || 'låset kunde gälla alla klasser'; end if;
    exception when others then
      if sqlerrm not like 'zeus_spärr: jev används bara i klassen typat_beslut%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'zeus_model_locks: jev bara i typat_beslut (inte utan klass), typat_beslut bara till jev';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Spärren i zeus_vaxel_log: reservationer prövas, hoppade rader skrivs.
    msg := null;
    perform zeus_jev_grind_testlage(ws);
    -- Taket sätts över dygnets riktiga Jev-anrop plus det giltiga provet nedan (taket prövas i prov 7).
    update zeus_installningar set varde = to_jsonb((select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date) + 1)
     where nyckel = 'jev.prov_per_dygn';
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare)
      values (ws, 'koda-liten', 'jev', 'jev-1.13.0', 'hoppad', 0, 'självtest 247: Jev används bara i klassen typat_beslut', 'selftest');
    exception when others then msg := coalesce(msg || '; ', '') || 'en hoppad jev-rad nekades: ' || sqlerrm;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256)
      values (ws, 'klassa', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck);
      msg := coalesce(msg || '; ', '') || 'en reservation hos jev i klassa godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: jev används bara i klassen typat_beslut%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, styrkontrakt_undantag)
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', 'jev_typat_beslut');
      msg := coalesce(msg || '; ', '') || 'en reservation i typat_beslut utan schema godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: typat_beslut kräver ett beslutsschema%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', 'inte-ett-avtryck', 'jev_typat_beslut');
      msg := coalesce(msg || '; ', '') || 'ett ogiltigt schemaavtryck godtogs';
    exception when check_violation then null;
    when others then msg := coalesce(msg || '; ', '') || sqlerrm;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256)
      values (ws, 'typat_beslut', annan.provider, annan.model, 'reserverad', 0.01, 'selftest', avtryck);
      msg := coalesce(msg || '; ', '') || 'en reservation i typat_beslut hos ' || annan.provider || ' godtogs';
    exception when others then
      if sqlerrm not like 'zeus_spärr: typat_beslut går bara till jev%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck, 'jev_typat_beslut') returning id into rad;
      update zeus_vaxel_log set status = 'klar', kostnad_sek = 0.0002, tokens_in = 318, tokens_out = 34 where id = rad;
    exception when others then msg := coalesce(msg || '; ', '') || 'en giltig reservation i typat_beslut nekades: ' || sqlerrm;
    end;
    test := 'zeus_vaxel_log: jev bara i typat_beslut, typat_beslut kräver schemats avtryck, hoppade rader skrivs';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Dygnstaket: 200, max 200; taket räknas som förut.
    msg := null;
    select * into k from zeus_installningar where nyckel = 'jev.prov_per_dygn';
    if k.nyckel is null or k.standard <> '200'::jsonb or k.max <> 200 or k.min <> 0 or k.typ <> 'heltal' then
      msg := 'jev.prov_per_dygn: ' || coalesce(row_to_json(k)::text, 'saknas');
    end if;
    update zeus_installningar set varde = to_jsonb((select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date) + 1)
     where nyckel = 'jev.prov_per_dygn';
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck, 'jev_typat_beslut');
    exception when others then msg := coalesce(msg || '; ', '') || 'anropet inom taket nekades: ' || sqlerrm;
    end;
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
      values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck, 'jev_typat_beslut');
      msg := coalesce(msg || '; ', '') || 'ett anrop över taket godtogs';
    exception when others then
      if sqlerrm !~ 'Jev-tak' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'jev.prov_per_dygn har standard 200 och max 200, och taket nekar anropet över det';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 8. De befintliga klasserna finns kvar, och alla fyra kontrollerna tar både dem och typat_beslut.
    msg := null;
    select count(*) into n from zeus_klasser where klass = any (gamla);
    if n <> 9 then msg := n || ' av 9 befintliga klasser i zeus_klasser'; end if;
    for k in select c.conname, pg_get_constraintdef(c.oid) d from pg_constraint c
              where c.conname in ('zeus_klasser_klass_check', 'zeus_routing_klass_check',
                                  'zeus_model_locks_klass_check', 'zeus_vaxel_log_klass_check') loop
      foreach v in array gamla || array['typat_beslut'] loop
        if position('''' || v || '''' in k.d) = 0 then msg := coalesce(msg || '; ', '') || k.conname || ' saknar ' || v; end if;
      end loop;
      if k.conname = 'zeus_routing_klass_check' and position('''topp''' in k.d) = 0 then
        msg := coalesce(msg || '; ', '') || 'zeus_routing_klass_check saknar topp';
      end if;
    end loop;
    select count(*) into n from pg_constraint
     where conname in ('zeus_klasser_klass_check', 'zeus_routing_klass_check', 'zeus_model_locks_klass_check', 'zeus_vaxel_log_klass_check');
    if n <> 4 then msg := coalesce(msg || '; ', '') || n || ' av 4 kontroller av klass'; end if;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := coalesce(msg || '; ', '') || 'las-stor har ändrats';
    end if;
    test := 'befintliga klasser oförändrade (las-stor kvar i Vertex EU); kontrollerna tar dem och typat_beslut';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 9. Leverantören: anteckningen beskriver rollen, projekt tillåter jev, och jev kan inte väljas som byggare
    --    eller granskare (ingen routning i byggarklasserna och ingen förmåga i trappan).
    msg := null;
    if not exists (select 1 from zeus_providers where id = 'jev' and anteckning like '247: bara klassen typat_beslut%') then
      msg := 'anteckningen för jev saknar rollen';
    end if;
    if not exists (select 1 from zeus_workspaces where slug = 'projekt' and 'jev' = any(tillatna_leverantorer)) then
      msg := coalesce(msg || '; ', '') || 'projekt tillåter inte jev';
    end if;
    foreach v in array array['koda-liten', 'koda-stor', 'granska'] loop
      if zeus_modell_valbar(v, 'jev', 'jev-1.13.0') then msg := coalesce(msg || '; ', '') || 'jev valbar i ' || v; end if;
    end loop;
    if exists (select 1 from zeus_modell_formaga where provider = 'jev') then
      msg := coalesce(msg || '; ', '') || 'jev har en förmåga i trappan';
    end if;
    test := 'jev: anteckningen beskriver rollen, projekt tillåter jev, aldrig valbar som byggare eller granskare';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 10. Rättigheter.
    test := 'rättigheter: spärren och självtestet nås inte av API-rollerna';
    ok := not has_function_privilege('anon', 'zeus_jev_typat_beslut_guard()', 'execute')
          and not has_function_privilege('authenticated', 'zeus_jev_typat_beslut_guard()', 'execute')
          and not has_function_privilege('service_role', 'zeus_jev_typat_beslut_guard()', 'execute')
          and not has_function_privilege('authenticated', 'zeus_selftest_jev_247()', 'execute')
          and not has_function_privilege('service_role', 'zeus_selftest_jev_247()', 'execute');
    detalj := null; return next;

    -- 11. Styrkontraktets undantag (3b): Jevs rader i typat_beslut bär undantaget och ingen stämpel, också som växeln
    --     skriver dem (service_role); undantaget godtas för ingen annan, och stämpeln krävs som förut för alla andra;
    --     ett uppdrag bakom Jevs rad ska finnas och bära växelns styrkontrakt. Två giltiga Jev-reservationer (taket +2).
    msg := null;
    perform zeus_jev_grind_testlage(ws);
    update zeus_installningar set varde = to_jsonb((select count(*) from zeus_vaxel_log l
        where l.workspace_id = ws and l.provider = 'jev' and l.status <> 'hoppad'
          and (l.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date) + 12)
     where nyckel = 'jev.prov_per_dygn';
    if pg_get_functiondef('zeus_vaxel_styrkontrakt_guard()'::regprocedure)
       not like '%zeus-governance-v2%9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd%' then
      msg := 'zeus_vaxel_styrkontrakt_guard är inte bunden till zeus-governance-v2';
    end if;
    -- Felaktiga rader: utan undantaget, med undantaget och stämpeln, undantaget hos en annan, en hoppad rad utan.
    for k in select * from (values
        ('jev i typat_beslut utan undantaget', 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', null::text, false),
        ('jev i typat_beslut med undantaget och stämpeln', 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 'jev_typat_beslut', true),
        ('jev i typat_beslut med ett annat undantag', 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 'annat', false),
        ('undantaget hos ' || annan.provider || ' i klassa', 'klassa', annan.provider, annan.model, 'reserverad', 'jev_typat_beslut', false),
        ('undantaget hos jev i koda-liten (hoppad)', 'koda-liten', 'jev', 'jev-1.13.0', 'hoppad', 'jev_typat_beslut', false),
        ('en hoppad jev-rad i typat_beslut utan undantaget', 'typat_beslut', 'jev', 'jev-1.13.0', 'hoppad', null::text, false))
        as x(namn, klass, provider, model, status, undantag, stampel) loop
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare, beslutsschema_sha256,
                                    styrkontrakt_undantag, styrkontrakt_version, styrkontrakt_sha256)
        values (ws, k.klass, k.provider, k.model, k.status, case when k.status = 'hoppad' then 0 else 0.01 end,
                case when k.status = 'hoppad' then 'självtest 247' end, 'selftest',
                case when k.klass = 'typat_beslut' then avtryck end, k.undantag,
                case when k.stampel then 'zeus-governance-v2' end,
                case when k.stampel then '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd' end);
        msg := coalesce(msg || '; ', '') || k.namn || ' godtogs';
      exception when check_violation then
        get stacked diagnostics v = constraint_name;
        if v <> 'zeus_vaxel_log_styrkontrakt_undantag_check' then msg := coalesce(msg || '; ', '') || k.namn || ': ' || v; end if;
      when others then msg := coalesce(msg || '; ', '') || k.namn || ': ' || sqlerrm;
      end;
    end loop;
    -- Som växeln (service_role): Jevs rad med undantaget godtas, en hoppad också; en annan leverantör utan stämpel
    -- nekas av styrkontraktets spärr som förut, med stämpeln godtas den.
    -- Ett uppdrag bakom Jevs rad prövas: det ska finnas och bära växelns styrkontrakt (det stämplas när det skapas).
    rad := null;
    begin
      insert into agent_tasks (goal, workspace_id) values ('självtest 247', ws) returning id into rad;
      if not exists (select 1 from agent_tasks where id = rad and styrkontrakt_version = 'zeus-governance-v2'
                       and styrkontrakt_sha256 = '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd') then
        msg := coalesce(msg || '; ', '') || 'självtestets uppdrag fick inte växelns styrkontrakt';
      end if;
    exception when others then msg := coalesce(msg || '; ', '') || 'självtestets uppdrag kunde inte skapas: ' || sqlerrm;
    end;
    begin
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
        values (ws, gen_random_uuid(), 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck, 'jev_typat_beslut');
        msg := coalesce(msg || '; ', '') || 'Jevs undantag godtogs med ett uppdrag som inte finns';
      exception when others then
        if sqlerrm not like 'vaxel_spärr: uppdraget bakom Jevs undantag saknar växelns styrkontrakt%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
        values (ws, rad, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck, 'jev_typat_beslut');
      exception when others then msg := coalesce(msg || '; ', '') || 'Jevs rad för ett stämplat uppdrag nekades: ' || sqlerrm;
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, exekverare, beslutsschema_sha256, styrkontrakt_undantag)
        values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'reserverad', 0.01, 'selftest', avtryck, 'jev_typat_beslut');
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare, styrkontrakt_undantag)
        values (ws, 'typat_beslut', 'jev', 'jev-1.13.0', 'hoppad', 0, 'självtest 247', 'selftest', 'jev_typat_beslut');
      exception when others then msg := coalesce(msg || '; ', '') || 'växelns Jev-rad med undantaget nekades: ' || sqlerrm;
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare)
        values (ws, 'klassa', annan.provider, annan.model, 'hoppad', 0, 'självtest 247', 'selftest');
        msg := coalesce(msg || '; ', '') || 'en rad utan stämpel godtogs från växeln';
      exception when others then
        if sqlerrm not like 'vaxel_spärr: växelns styrkontrakt saknas%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
      begin
        insert into zeus_vaxel_log (workspace_id, klass, provider, model, status, kostnad_sek, fel, exekverare,
                                    styrkontrakt_version, styrkontrakt_sha256)
        values (ws, 'klassa', annan.provider, annan.model, 'hoppad', 0, 'självtest 247', 'selftest',
                'zeus-governance-v2', '9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd');
      exception when others then msg := coalesce(msg || '; ', '') || 'en stämplad rad nekades: ' || sqlerrm;
      end;
      perform set_config('request.jwt.claims', '', true);
    exception when others then
      perform set_config('request.jwt.claims', '', true);
      msg := coalesce(msg || '; ', '') || sqlerrm;
    end;
    test := 'styrkontraktets undantag: jev i typat_beslut utan stämpel och med undantaget, ingen annan får undantaget';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $$;
revoke all on function zeus_selftest_jev_247() from public, anon, authenticated, service_role;
