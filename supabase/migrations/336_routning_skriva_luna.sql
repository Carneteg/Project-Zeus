-- 336: routningsdata i klassen skriva (M1). openai/gpt-6-luna läggs till sist, och openai/gpt-6.1-sol tas bort.
-- [C-listad: modellroutning. Kräver Tobias eget ja i DRIFT_JA.json innan drift.]
--
-- Underlag: scratchpad-utredningen UTREDNING-ROUTNING-M1M2 (2026-11-20, bara SELECT i drift), avsnitt 2 och 6A, och en
-- ny SELECT-läsning i drift 2026-11-20. gpt-6.1-sol tar inte verktyg i Chat Completions (den kräver Responses API, v19
-- 2026-11-07: HTTP 400). Växeln hoppar därför över den i förprövningen (core.ts: provider openai med verktyg och en modell
-- utanför OPENAI_CHAT_VERKTYG), och 279:s rankning ger den skälet tools_incompatible. I drift: 317 hopp i skriva på 7 dygn
-- med "tar inte verktyg i Chat Completions" (raden 64f73e3f-6bed-425c-a3a9-ebd7a52726a6, skriva ordning 2 sedan
-- 2026-10-11). gpt-6-luna är den enda OpenAI-modellen i OPENAI_CHAT_VERKTYG och i 266:s lista
-- (zeus_utredning_verktygskompatibel), har aktivt pris (1,10/5,50 kr per Mtok, tier billig) och står redan i klassa och
-- sammanfatta (ordning 4), men inte i skriva.
--
-- Bara data och självtester. Ingen produktionsfunktion ändras, Växeln (Edge) behöver ingen ändring (den läser routningen
-- per klass vid varje anrop, och luna har redan reasoning_effort none med verktyg), och 266:s lista ändras inte. Ingen ny
-- EXECUTE (244:s självtest har två sedan tidigare, ordagrant). Pris, kort, nycklar, kontrollprov och historik
-- (zeus_vaxel_log) står kvar. gpt-6.1-sol står kvar i granska, koda-liten och koda-stor; övriga klasser rörs inte.
--
-- Effekt: hoppen "tar inte verktyg i Chat Completions" i skriva upphör. Luna får inget kvitto av den här migrationen.
-- 279:s rankning ger luna skälet fresh_role_receipt_missing i skriva tills ett kvitto finns, och 335:s startväg
-- (zeus_kvitto_startvag_kandidater_335, cron hh:41) kan då lägga ett kontrollprov för luna i arbetsytan zeus: luna står i
-- skriva, har aktivt pris, openai-nyckeln har status fungerar, och provets värsta fall är 0,0198 kr (tak 0,05 kr). När
-- kontrollprovet gett ett kvitto rankas luna efter förväntad kostnad, före Mistral och Sonnet.
--
-- Ordning:
--   1. Källkontroll innan något ändras: routningen, priset för luna, 266:s lista (luna kompatibel, sol inte), 279:s
--      rankning, 303:s och 335:s funktioner finns; zeus_selftest_nya_leverantorer_225 (303:s version, md5
--      c75db63e6d1c349f0f4abd1838519775), zeus_selftest_openai_aistudio_244 (md5 8d0cea0b8d0fa5d673aaeb3fc6545b94) och
--      zeus_selftest_utan_sparr_241 (md5 3901606676b8c8d1a8ef20a5cc3e3efd) är exakt driftens eller redan 336:s, med
--      ägare postgres, ACL {postgres=X/postgres}, invoker och search_path=public; sol står i skriva exakt en gång och
--      luna inte alls, eller sol saknas, luna står där en gång och 336:s kopia finns (omkörning); självtestet finns inte
--      utan kopian.
--   2. Återställningskopian zeus_routning_skriva_336 (RLS, alla API-rättigheter återkallade): sol-raden och skrivas hela
--      ordningsläge (id, ordning, updated_at), skrivna bara vid första körningen. Varje körning skriver sin kontrollpunkt
--      (övriga klassers routning och skrivas ordning utan sol) som efterkontrollen jämför med.
--   3. sol tas bort ur skriva, skriva täts (1..N) med samma inbördes ordning (som 303 och 326: bara rader vars ordning
--      ändras skjuts förbi unikvillkoret (klass, ordning)), och luna läggs sist (N+1) om den saknas.
--   4. Tre självtester som kräver att deepseek står sist i varje klass ersätts, så att luna får stå direkt efter deepseek
--      i skriva; bara det villkoret ändras. Samma signatur, ägare, ACL, security och search_path.
--      zeus_selftest_nya_leverantorer_225 (303:s version): md5 bba5ed7c425043ad5693cd8a874e6a36 efter 336.
--      zeus_selftest_openai_aistudio_244 (test 3): md5 7a71a81a73b0e0dd15ce9d442e13d211 efter 336.
--      zeus_selftest_utan_sparr_241 (test 3): md5 4553b1388d5e32aa406a69ee4cdb2d91 efter 336.
--   5. Nytt självtest zeus_selftest_routning_skriva_336 (6 delar; bara läsning utom en del som rullas tillbaka).
--   6. Efterkontroll: sol saknas i skriva, luna står sist en gång, skriva är tät med samma inbördes ordning, övriga
--      klasser oförändrade, självtesternas källor och rättigheter.
--
-- Driftordning: kräver 225, 241, 244, 266, 273, 279, 303 och 335 (i drift). Oberoende av 339, 340 och 341.
-- Självtest: zeus_selftest_routning_skriva_336 (6/6), zeus_selftest_nya_leverantorer_225,
-- zeus_selftest_openai_aistudio_244 (7/7) och zeus_selftest_utan_sparr_241 (7/7); 303:s
-- zeus_selftest_leverantorsborttag_303 och 335:s zeus_selftest_kontrollprov_335 förblir gröna.
-- Prov: tests/db/routning_skriva_336.sh (i tests/db/selftest.sh) och tests/test_migration_336.py.
-- Återställning: supabase/rollback/336_routning_skriva_luna.sql (luna ur skriva, sol tillbaka med samma id på sin plats,
-- skrivas ordningsläge ur kopian, 225:s, 241:s och 244:s självtester ordagrant som i drift, 336:s självtest bort).

-- ================================================================ 1. källkontroll
do $kalla336$
declare d text; nsol int; nluna int;
begin
  if to_regclass('public.zeus_routing') is null or to_regclass('public.zeus_model_prices') is null
     or to_regclass('public.zeus_model_prices_idag') is null or to_regclass('public.zeus_modellanslutningar') is null
     or to_regprocedure('public.zeus_modell_ranking(text,text,boolean)') is null
     or to_regprocedure('public.zeus_utredning_verktygskompatibel(text,text)') is null
     or to_regprocedure('public.zeus_kvitto_startvag_kandidater_335(text)') is null
     or to_regprocedure('public.zeus_selftest_leverantorsborttag_303()') is null
     or to_regprocedure('public.zeus_selftest_nya_leverantorer_225()') is null
     or to_regprocedure('public.zeus_selftest_openai_aistudio_244()') is null
     or to_regprocedure('public.zeus_selftest_utan_sparr_241()') is null then
    raise exception 'zeus_spärr: 336 kräver 225, 241, 244, 266, 273, 279, 303 och 335; ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p
   where p.oid = to_regprocedure('public.zeus_selftest_nya_leverantorer_225()');
  if d is distinct from 'c75db63e6d1c349f0f4abd1838519775' and d is distinct from 'bba5ed7c425043ad5693cd8a874e6a36' then
    raise exception 'zeus_spärr: 336: okänd källa för zeus_selftest_nya_leverantorer_225() (md5 %); 303 ska vara installerad; ingenting ändrat', d;
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_nya_leverantorer_225()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: oväntad ägare, ACL, security eller search_path för zeus_selftest_nya_leverantorer_225(); ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p
   where p.oid = to_regprocedure('public.zeus_selftest_openai_aistudio_244()');
  if d is distinct from '8d0cea0b8d0fa5d673aaeb3fc6545b94' and d is distinct from '7a71a81a73b0e0dd15ce9d442e13d211' then
    raise exception 'zeus_spärr: 336: okänd källa för zeus_selftest_openai_aistudio_244() (md5 %); ingenting ändrat', d;
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_openai_aistudio_244()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: oväntad ägare, ACL, security eller search_path för zeus_selftest_openai_aistudio_244(); ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p
   where p.oid = to_regprocedure('public.zeus_selftest_utan_sparr_241()');
  if d is distinct from '3901606676b8c8d1a8ef20a5cc3e3efd' and d is distinct from '4553b1388d5e32aa406a69ee4cdb2d91' then
    raise exception 'zeus_spärr: 336: okänd källa för zeus_selftest_utan_sparr_241() (md5 %); ingenting ändrat', d;
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_utan_sparr_241()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: oväntad ägare, ACL, security eller search_path för zeus_selftest_utan_sparr_241(); ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_routning_skriva_336()') is not null
     and to_regclass('public.zeus_routning_skriva_336') is null then
    raise exception 'zeus_spärr: 336: självtestet finns men inte kopian; ingenting ändrat';
  end if;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'openai' and model = 'gpt-6-luna' and aktiv) then
    raise exception 'zeus_spärr: 336: gpt-6-luna saknar aktivt pris; ingenting ändrat';
  end if;
  if not zeus_utredning_verktygskompatibel('openai', 'gpt-6-luna')
     or zeus_utredning_verktygskompatibel('openai', 'gpt-6.1-sol') then
    raise exception 'zeus_spärr: 336: 266:s lista säger inte att luna tar verktyg och sol inte; ingenting ändrat';
  end if;
  select count(*) filter (where model = 'gpt-6.1-sol'), count(*) filter (where model = 'gpt-6-luna') into nsol, nluna
    from zeus_routing where klass = 'skriva' and provider = 'openai';
  if nsol > 1 or nluna > 1 then
    raise exception 'zeus_spärr: 336: sol står % och luna % gånger i skriva; ingenting ändrat', nsol, nluna;
  end if;
  if to_regclass('public.zeus_routning_skriva_336') is null and not (nsol = 1 and nluna = 0) then
    raise exception 'zeus_spärr: 336: skriva ska ha sol en gång och luna inte alls före 336 (sol %, luna %); ingenting ändrat', nsol, nluna;
  end if;
  if to_regclass('public.zeus_routning_skriva_336') is not null and nsol = 1 and nluna = 1 then
    raise exception 'zeus_spärr: 336: skriva har både sol och luna; ingenting ändrat';
  end if;
end $kalla336$;

-- ================================================================ 2. återställningskopian
create table if not exists zeus_routning_skriva_336 (
  tabell text primary key,
  rader jsonb not null
);
comment on table zeus_routning_skriva_336 is
  'Före-tillståndet för 336 (sol ur skriva, luna sist i skriva), för supabase/rollback/336_routning_skriva_luna.sql.';
alter table zeus_routning_skriva_336 enable row level security;
drop policy if exists zeus_routning_skriva_336_owner_read on zeus_routning_skriva_336;
create policy zeus_routning_skriva_336_owner_read on zeus_routning_skriva_336 for select to authenticated
  using (public.is_admin());
revoke all on zeus_routning_skriva_336 from public, anon, authenticated, service_role;

do $kopia336$
begin
  -- Före-tillståndet skrivs bara vid första körningen (en omkörning eller en ny körning efter återställningen behåller
  -- det ursprungliga läget, som 303 och 326).
  if not exists (select 1 from zeus_routning_skriva_336 where tabell = 'zeus_routing') then
    insert into zeus_routning_skriva_336 (tabell, rader)
    select 'zeus_routing', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
      from zeus_routing r where r.klass = 'skriva' and r.provider = 'openai' and r.model = 'gpt-6.1-sol';
    insert into zeus_routning_skriva_336 (tabell, rader)
    select 'zeus_routing_ordning',
           coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'ordning', r.ordning, 'updated_at', r.updated_at)
                              order by r.ordning), '[]'::jsonb)
      from zeus_routing r where r.klass = 'skriva';
  end if;
  -- Den här körningens kontrollpunkt för efterkontrollen.
  insert into zeus_routning_skriva_336 (tabell, rader)
  select 'kontroll',
         jsonb_build_object(
           'ovriga', (select md5(coalesce(string_agg(q.klass || ':' || q.ordning || ':' || q.provider || '/' || q.model || ':' || q.id,
                                                      ',' order by q.klass, q.ordning), ''))
                        from zeus_routing q where q.klass <> 'skriva'),
           'skriva', (select coalesce(jsonb_agg(q.id order by q.ordning), '[]'::jsonb) from zeus_routing q
                       where q.klass = 'skriva' and not (q.provider = 'openai' and q.model in ('gpt-6.1-sol', 'gpt-6-luna'))))
  on conflict (tabell) do update set rader = excluded.rader;
end $kopia336$;

-- ================================================================ 3. sol ur skriva, ordningen täts, luna sist
delete from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6.1-sol';
-- Först en skjuv förbi unikvillkoret (klass, ordning) för de rader vars ordning ändras, sedan 1..N.
update zeus_routing set ordning = ordning + 10000
 where klass = 'skriva'
   and id in (select x.id from (select q.id, q.ordning, row_number() over (order by q.ordning, q.provider, q.model) as ny
                                  from zeus_routing q where q.klass = 'skriva') x
               where x.ordning <> x.ny);
with n as (select q.id, row_number() over (order by q.ordning, q.provider, q.model) as ny
             from zeus_routing q where q.klass = 'skriva')
update zeus_routing r set ordning = n.ny from n where r.id = n.id and r.ordning is distinct from n.ny;
-- luna sist, bara om den saknas (en omkörning lägger ingen andra rad).
insert into zeus_routing (klass, ordning, provider, model)
select 'skriva', coalesce(max(q.ordning), 0) + 1, 'openai', 'gpt-6-luna' from zeus_routing q where q.klass = 'skriva'
having not exists (select 1 from zeus_routing x where x.klass = 'skriva' and x.provider = 'openai' and x.model = 'gpt-6-luna');

-- ================================================================ 4. 225:s, 241:s och 244:s självtester, deepseek sist utom luna i skriva
CREATE OR REPLACE FUNCTION public.zeus_selftest_nya_leverantorer_225()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  msg text;
  n int;
  r record;
  ws uuid;
  pws uuid;
  k text;
begin
  begin
    -- 1. Leverantörerna finns, i OpenAI-format, med personuppgifter_ok = true (241, Tobias 2026-11-06: inga begränsningar).
    select count(*) into n from zeus_providers
     where id in ('deepseek', 'xiaomi_mimo') and api = 'openai_chat' and nyckelformat = 'api_nyckel'
       and personuppgifter_ok and aktiv and anteckning like '%MODELLROLLER.md%';
    test := 'deepseek och xiaomi_mimo finns: OpenAI-format, API-nyckel, personuppgifter_ok true (241), roll i anteckningen';
    ok := n = 2; detalj := case when ok then 'ok' else n || ' av 2' end; return next;

    -- 2. Routningen: bara de avsedda klasserna, sist, med aktivt pris och cachepris.
    msg := null;
    for r in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass) as sist,
                    p.aktiv as paktiv, p.sek_per_mtok_cache_las as cache
               from zeus_routing x left join zeus_model_prices p using (provider, model)
              where x.provider in ('deepseek', 'xiaomi_mimo') loop
      if r.ordning = r.forst then msg := coalesce(msg || '; ', '') || r.provider || ' är först i ' || r.klass; end if;
      -- 336: i skriva står gpt-6-luna sist, direkt efter deepseek (luna kom till skriva efter 225).
      if r.ordning <> r.sist and not (r.klass = 'skriva' and r.provider = 'deepseek' and r.ordning = r.sist - 1
                                       and exists (select 1 from zeus_routing y where y.klass = 'skriva' and y.ordning = r.sist
                                                     and y.provider = 'openai' and y.model = 'gpt-6-luna')) then
        msg := coalesce(msg || '; ', '') || r.provider || ' är inte sist i ' || r.klass;
      end if;
      if r.paktiv is not true or r.cache is null then msg := coalesce(msg || '; ', '') || r.provider || ' saknar aktivt pris i ' || r.klass; end if;
      if not ((r.provider = 'deepseek' and r.klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten'))
              or (r.provider = 'xiaomi_mimo' and r.klass in ('koda-stor', 'granska'))) then
        msg := coalesce(msg || '; ', '') || r.provider || ' i en klass utanför rollen: ' || r.klass;
      end if;
    end loop;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 6 then msg := coalesce(msg || '; ', '') || n || ' av 6 routningsrader'; end if;
    test := 'routningen: deepseek i klassa/sammanfatta/skriva/koda-liten, mimo i koda-stor/granska, sist och med pris';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de nya leverantörerna.
    msg := null;
    select count(*) into n from zeus_routing where klass = 'las-stor';
    if n <> 1 or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 50, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Adresserna: standardvärdet och bara leverantörens egna adresser.
    msg := null;
    if (select standard #>> '{}' from zeus_installningar where nyckel = 'leverantor.deepseek.bas_url') is distinct from 'https://api.deepseek.com'
       or (select standard #>> '{}' from zeus_installningar where nyckel = 'leverantor.xiaomi_mimo.bas_url') is distinct from 'https://api.xiaomimimo.com/v1' then
      msg := 'standardadressen saknas eller är fel';
    end if;
    update zeus_installningar set varde = '"https://api.deepseek.com/v1"' where nyckel = 'leverantor.deepseek.bas_url';
    for r in select * from (values ('leverantor.deepseek.bas_url', 'https://evil.example/v1'),
                                   ('leverantor.deepseek.bas_url', 'https://api.deepseek.com.evil.example'),
                                   ('leverantor.xiaomi_mimo.bas_url', 'https://token-plan-cn.xiaomimimo.com/v1'),
                                   ('leverantor.xiaomi_mimo.bas_url', 'http://api.xiaomimimo.com/v1')) v(nyckel, adress) loop
      begin
        update zeus_installningar set varde = to_jsonb(r.adress) where nyckel = r.nyckel;
        msg := coalesce(msg || '; ', '') || r.adress || ' godtogs';
      exception when others then
        if sqlerrm not like '%otillåtet värde%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'adresserna: leverantörens egna från start, andra värdar nekas';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. Nycklarna kan sparas: deepseek och xiaomi_mimo i zeus, qodo som verktygsnyckel. 241: de två är tillåtna i
    --    varje arbetsyta som har en leverantörslista (zeus, projekt, refraim, mingle, aurefold).
    msg := null;
    ws := (select id from zeus_workspaces where slug = 'zeus');
    pws := (select id from zeus_workspaces where slug = 'projekt');
    if ws is null then msg := 'arbetsytan zeus saknas'; end if;
    if exists (select 1 from zeus_workspaces w where cardinality(w.tillatna_leverantorer) > 0
               and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo'])) then
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i: ' || (select string_agg(w.slug, ', ' order by w.slug) from zeus_workspaces w
                                                                  where cardinality(w.tillatna_leverantorer) > 0
                                                                    and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']));
    end if;
    perform set_config('zeus.secret_fn', '1', true);
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4)
        values (gen_random_uuid(), ws, k, 'självtest 225', gen_random_uuid(), 'xxxx');
      exception when others then msg := coalesce(msg || '; ', '') || k || ': ' || sqlerrm;
      end;
    end loop;
    test := 'nycklar för deepseek och xiaomi_mimo kan sparas; leverantörerna tillåtna i alla arbetsytor med leverantörslista (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Växelns kod och modellvalet: implementerade, men inte anropbara utan nyckel i projekt.
    msg := null;
    if not (zeus_vaxel_implementerade() @> array['deepseek', 'xiaomi_mimo']) then msg := 'saknas i zeus_vaxel_implementerade'; end if;
    if pws is not null then
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('deepseek', 'xiaomi_mimo');
      if zeus_modell_anropbar('deepseek', 'deepseek-flash') or zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro') then
        msg := coalesce(msg || '; ', '') || 'anropbar utan nyckel';
      end if;
    end if;
    if exists (select 1 from zeus_vaxel_implementerade() x where 'qodo' = any(x)) then
      msg := coalesce(msg || '; ', '') || 'qodo går genom växeln';
    end if;
    test := 'växeln kan anropa dem, men inte utan nyckel; qodo går aldrig genom växeln';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. 241 (Tobias 2026-11-06): med en aktiv, fungerande nyckel i projekt är de anropbara för byggordrar, som alla andra.
    msg := null;
    if pws is null then
      msg := 'arbetsytan projekt saknas';
    else
      perform set_config('zeus.secret_fn', '1', true);
      update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
      foreach k in array array['deepseek', 'xiaomi_mimo'] loop
        insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
        values (gen_random_uuid(), pws, k, 'självtest 225 positivt', gen_random_uuid(), 'yyyy', 'fungerar');
      end loop;
      if not zeus_modell_anropbar('deepseek', 'deepseek-flash') then msg := 'deepseek-flash är inte anropbar för byggordrar'; end if;
      if not zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro') then
        msg := coalesce(msg || '; ', '') || 'mimo-v2.6-pro är inte anropbar för byggordrar';
      end if;
    end if;
    test := 'med en aktiv nyckel i projekt är båda anropbara för byggordrar, som övriga leverantörer (241)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_openai_aistudio_244()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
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
                -- 336: gpt-6-luna står sist i skriva, efter deepseek (luna kom till skriva efter 244).
                and x.ordning < (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')
                                   and not (y.klass = 'skriva' and y.provider = 'openai' and y.model = 'gpt-6-luna')) loop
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
      perform zeus_testhjalp_modellbevis_279('projekt');
      for r in select * from (values ('koda-liten', 'openai', 'gpt-6.1-sol'), ('koda-stor', 'openai', 'gpt-6.1-sol'),
                                     ('koda-stor', 'openai', 'gpt-6-astra'), ('koda-liten', 'gemini_aistudio', 'gemini-3.8-flash'),
                                     ('koda-stor', 'gemini_aistudio', 'gemini-3.8-flash')) v(klass, provider, model) loop
        if zeus_modell_valbar(r.klass,r.provider,r.model) is distinct from zeus_utredning_verktygskompatibel(r.provider,r.model) then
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
        if val is not null then
          msg := coalesce(msg || '; ', '') || 'trappan nivå 3 valde ' || coalesce(val::text, 'ingen');
        end if;
      end if;
    end if;
    test := '279: nyckel och färskt rollbevis krävs; verktygsinkompatibla OpenAI-modeller väljs aldrig';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_utan_sparr_241()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  beslut constant text := 'Kunddata och personuppgifter är tillåtna enligt Tobias beslut 2026-11-06 (241).';
  r jsonb; ide uuid; p uuid; o uuid; x uuid; pws uuid; msg text; k text; v record; n int;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  begin
    -- 1. Flaggan och anteckningen: personuppgifter_ok = true för de två och beslutsraden i deras anteckningar (bara det,
    --    så att en ägaredit inte ger rött). Anteckningsfunktionen prövas på fasta texter.
    msg := null;
    if exists (select 1 from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and not personuppgifter_ok) then
      msg := 'personuppgifter_ok är false för deepseek eller xiaomi_mimo';
    end if;
    if (select count(*) from zeus_providers where id in ('deepseek', 'xiaomi_mimo') and position(beslut in coalesce(anteckning, '')) > 0) <> 2 then
      msg := coalesce(msg || '; ', '') || 'beslutsraden (241) saknas i en anteckning';
    end if;
    for v in select * from (values
        ('deepseek', 'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). Aldrig kunddata eller nycklar och aldrig las-stor.',
         'OpenAI-format. Spärren för personuppgifter är borttagen enligt Tobias beslut 2026-11-05 (228). ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('xiaomi_mimo', 'Aldrig kunddata eller nycklar och aldrig las-stor. Ägarens rad.', beslut || ' Aldrig nycklar och aldrig las-stor. Ägarens rad.'),
        ('deepseek', 'Ägarens rad. Aldrig nycklar.', 'Ägarens rad. Aldrig nycklar. ' || beslut),
        ('xiaomi_mimo', 'Ägarens rad.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', null, beslut || ' Aldrig nycklar och aldrig las-stor.'),
        ('deepseek', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.', 'Ägarens rad. ' || beslut || ' Aldrig nycklar.'),
        ('moonshot', 'Aldrig kunddata eller nycklar och aldrig las-stor.', 'Aldrig kunddata eller nycklar och aldrig las-stor.'),
        ('anthropic', null, null)) t(id, fore, vantat) loop
      k := zeus_kunddata_anteckning_241(v.id, v.fore);
      if k is distinct from v.vantat then
        msg := coalesce(msg || '; ', '') || v.id || ' (' || coalesce(v.fore, 'null') || '): fick ' || coalesce(k, 'null');
      end if;
    end loop;
    test := 'deepseek och xiaomi_mimo: personuppgifter_ok true, beslutsraden (Tobias 2026-11-06) i anteckningen; funktionen byter bara 228:s exakta mening och behåller kravet om nycklar';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 2. Arbetsytorna: båda tillåtna i varje arbetsyta med leverantörslista, däribland projekt, mingle och aurefold;
    --    228:s check finns inte, och ingen check på zeus_workspaces nämner dem.
    msg := null;
    for v in select w.slug from zeus_workspaces w
              where cardinality(w.tillatna_leverantorer) > 0 and not (w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) loop
      msg := coalesce(msg || '; ', '') || 'inte tillåtna i ' || v.slug;
    end loop;
    foreach k in array array['zeus', 'projekt', 'mingle', 'aurefold'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = k and w.tillatna_leverantorer @> array['deepseek', 'xiaomi_mimo']) then
        msg := coalesce(msg || '; ', '') || k || ' saknar dem';
      end if;
    end loop;
    if exists (select 1 from pg_constraint c where c.conrelid = 'zeus_workspaces'::regclass
                and (c.conname = 'zeus_workspaces_kunddata_check' or pg_get_constraintdef(c.oid) ~ 'deepseek|xiaomi_mimo')) then
      msg := coalesce(msg || '; ', '') || 'en check på zeus_workspaces spärrar dem';
    end if;
    test := 'deepseek och xiaomi_mimo tillåtna i alla arbetsytor med leverantörslista (zeus, projekt, mingle, aurefold ...), ingen kunddatacheck';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Routningen är oförändrad: sex rader, sist i sina klasser och aldrig först (ingen ordning flyttas fram).
    msg := null;
    select count(*) into n from zeus_routing where provider in ('deepseek', 'xiaomi_mimo');
    if n <> 6 then msg := n || ' av 6 routningsrader'; end if;
    for v in select x.klass, x.provider, x.ordning,
                    (select min(y.ordning) from zeus_routing y where y.klass = x.klass) as forst,
                    -- 336: gpt-6-luna står sist i skriva, efter deepseek (luna kom till skriva efter 241).
                    (select max(y.ordning) from zeus_routing y where y.klass = x.klass and y.provider not in ('deepseek', 'xiaomi_mimo')
                       and not (y.klass = 'skriva' and y.provider = 'openai' and y.model = 'gpt-6-luna')) as ovriga
               from zeus_routing x where x.provider in ('deepseek', 'xiaomi_mimo') loop
      if v.ordning = v.forst then msg := coalesce(msg || '; ', '') || v.provider || ' är först i ' || v.klass; end if;
      if v.ovriga is not null and v.ordning < v.ovriga then msg := coalesce(msg || '; ', '') || v.provider || ' står före en annan leverantör i ' || v.klass; end if;
    end loop;
    test := 'routningen oförändrad: deepseek och xiaomi_mimo sist i sina klasser, aldrig först';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. las-stor är oförändrad: en rad, Vertex EU, och spärren nekar de två.
    msg := null;
    if (select count(*) from zeus_routing where klass = 'las-stor') <> 1
       or exists (select 1 from zeus_routing where klass = 'las-stor' and provider <> 'gemini_vertex_eu') then
      msg := 'las-stor har ändrats';
    end if;
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      begin
        insert into zeus_routing (klass, ordning, provider, model)
        values ('las-stor', 52, k, case k when 'deepseek' then 'deepseek-flash' else 'mimo-v2.6-pro' end);
        msg := coalesce(msg || '; ', '') || k || ' godtogs i las-stor';
      exception when others then
        if sqlerrm not like 'zeus_spärr: las-stor går bara till gemini_vertex_eu%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
      end;
    end loop;
    test := 'las-stor är kvar bara i Vertex EU och nekar deepseek och xiaomi_mimo (223 oförändrad)';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 5. En kunduppdrag i projekt (ett vanligt projekt, inte Zeus egen cell; uppdraget är kund) med nycklar i projekt:
    --    DeepSeek och MiMo är anropbara och valbara, Zeus modellval och ägarens val godtar dem, och den effektiva
    --    byggaren (som dispatch och starten använder) blir den valda.
    msg := null;
    pws := (select id from zeus_workspaces where slug = 'projekt');
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_workspaces set status = 'aktiv' where id = pws and status <> 'aktiv';
    foreach k in array array['deepseek', 'xiaomi_mimo'] loop
      insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
      values (gen_random_uuid(), pws, k, 'självtest 241', gen_random_uuid(), 'u241', 'fungerar');
    end loop;
    perform set_config('zeus.secret_fn', '', true);
      perform zeus_testhjalp_modellbevis_279('projekt');
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    delete from zeus_modell_budget;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Kunddata självtest 241', jsonb_build_object(
      'problem', 'Kunder väntar länge på svar.', 'malgrupp', 'Små företag',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/241')),
      'konkurrenter', 'Zendesk', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select b.sha from zeus_ide_bedomningar b where b.ide_id = ide order by b.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 241: en del med kunddata.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    if o is null then raise exception 'provet fick ingen order'; end if;
    if zeus_ar_egen_cell(p) then msg := 'provets projekt räknas som Zeus egen cell'; end if;
    -- Uppdraget skapas som i byggets väg och är kund (datakategorin styr inte valet).
    x := zeus_byggorder_uppdrag(o);
    if (select datakategori from agent_tasks where id = x) is distinct from 'kund' then
      msg := coalesce(msg || '; ', '') || 'kunduppdraget är inte kund';
    end if;
    if not (zeus_modell_anropbar('deepseek', 'deepseek-flash') and zeus_modell_anropbar('xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara med nyckel i projekt';
    end if;
    if not (zeus_modell_anropbar_cell(o, 'deepseek', 'deepseek-flash') and zeus_modell_valbar_cell(o, 'koda-liten', 'deepseek', 'deepseek-flash')
            and zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') and zeus_modell_valbar_cell(o, 'granska', 'xiaomi_mimo', 'mimo-v2.6-pro')) then
      msg := coalesce(msg || '; ', '') || 'inte anropbara och valbara för kundens order';
    end if;
    -- Zeus modellval: DeepSeek bygger, MiMo granskar.
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: DeepSeek bygger och MiMo granskar ett kunduppdrag.');
      select * into v from zeus_byggorder where id = o;
      if v.bygg_leverantor is distinct from 'deepseek' or v.granskare_leverantor is distinct from 'xiaomi_mimo' then
        msg := coalesce(msg || '; ', '') || 'modellvalet gav ' || coalesce(v.bygg_leverantor, 'ingen') || ' och ' || coalesce(v.granskare_leverantor, 'ingen');
      end if;
    exception when others then
      msg := coalesce(msg || '; ', '') || 'modellvalet: ' || sqlerrm;
    end;
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'deepseek' then
      msg := coalesce(msg || '; ', '') || 'den effektiva byggaren blev ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    -- Ägarens val: MiMo som byggare för samma kunduppdrag.
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_beslut_overstyr('byggorder', o::text, jsonb_build_object('leverantor', 'xiaomi_mimo', 'modell', 'mimo-v2.6-pro'),
                                 'Självtest 241: ägaren väljer MiMo för ett kunduppdrag.');
    perform set_config('request.jwt.claims', '', true);
    if (zeus_byggorder_byggare(o) ->> 'leverantor') is distinct from 'xiaomi_mimo' then
      msg := coalesce(msg || '; ', '') || 'ägarens val gav ' || coalesce(zeus_byggorder_byggare(o) ->> 'leverantor', 'ingen');
    end if;
    test := 'ett kunduppdrag i projekt (inte cellen) med nycklar: DeepSeek och MiMo anropbara och valbara; modellvalet, ägarens val och den effektiva byggaren godtar dem';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 6. Utan nyckel i projekt gäller samma prov som för alla leverantörer: inte anropbara, och modellvalet nekar.
    msg := null;
    perform set_config('zeus.secret_fn', '1', true);
    update zeus_secrets set aktiv = false where workspace_id = pws and kind in ('deepseek', 'xiaomi_mimo');
    perform set_config('zeus.secret_fn', '', true);
      perform zeus_testhjalp_modellbevis_279('projekt');
    if zeus_modell_anropbar('deepseek', 'deepseek-flash') or zeus_modell_anropbar_cell(o, 'xiaomi_mimo', 'mimo-v2.6-pro') then
      msg := 'anropbar utan nyckel';
    end if;
    begin
      perform zeus_byggorder_valj_modell(o, 'koda-liten', 'deepseek', 'deepseek-flash', 'xiaomi_mimo', 'mimo-v2.6-pro',
                                         'Självtest 241: utan nyckel.');
      msg := coalesce(msg || '; ', '') || 'modellvalet godtog DeepSeek utan nyckel';
    exception when others then
      if sqlerrm not like 'zeus_spärr: byggaren deepseek/deepseek-flash%' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
    end;
    test := 'utan nyckel i projekt: inte anropbara och modellvalet nekar, som för övriga leverantörer';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 7. Tobias 2026-11-06: "alla modeller kan hantera polymorphic". Arbetsytan projekt har varje leverantör som
    --    växeln kan anropa eller som är tillåten i en annan arbetsyta, även Mistral; las-stor är oförändrad (prov 4).
    msg := null;
    for v in select p.id from zeus_providers p
              where (p.id = any(zeus_vaxel_implementerade())
                     or exists (select 1 from zeus_workspaces o where o.slug <> 'projekt' and p.id = any(o.tillatna_leverantorer)))
                and not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and p.id = any(w.tillatna_leverantorer))
              order by p.id loop
      msg := coalesce(msg || ', ', 'saknas i projekt: ') || v.id;
    end loop;
    foreach k in array array['mistral', 'anthropic', 'gemini_vertex_eu', 'moonshot', 'deepseek', 'xiaomi_mimo'] loop
      if not exists (select 1 from zeus_workspaces w where w.slug = 'projekt' and k = any(w.tillatna_leverantorer)) then
        msg := coalesce(msg || '; ', '') || k || ' inte tillåten i projekt';
      end if;
    end loop;
    if exists (select 1 from zeus_workspaces w where w.slug = 'projekt'
                and cardinality(w.tillatna_leverantorer) <> (select count(distinct lev) from unnest(w.tillatna_leverantorer) lev)) then
      msg := coalesce(msg || '; ', '') || 'en leverantör står två gånger i projekt';
    end if;
    test := 'arbetsytan projekt (Polymorphic): alla leverantörer som växeln kan anropa eller som är tillåtna någon annanstans, även Mistral';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;
end $function$
;

-- ================================================================ 5. självtest
create or replace function zeus_selftest_routning_skriva_336()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  n int;
  w uuid;
  v_slug text;
  sol constant text := 'gpt-6.1-sol';
  luna constant text := 'gpt-6-luna';
begin
  -- 1. sol står inte i skriva.
  select count(*) into n from zeus_routing where klass = 'skriva' and provider = 'openai' and model = sol;
  test := 'gpt-6.1-sol står inte i skriva (tar inte verktyg i Chat Completions)';
  ok := n = 0; detalj := n || ' rader'; return next;

  -- 2. luna står i skriva exakt en gång, sist.
  test := 'gpt-6-luna står i skriva exakt en gång, sist';
  ok := (select count(*) from zeus_routing where klass = 'skriva' and provider = 'openai' and model = luna) = 1
    and (select provider || '/' || model from zeus_routing where klass = 'skriva' order by ordning desc limit 1) = 'openai/' || luna;
  detalj := case when ok then 'ok' else coalesce((select string_agg(ordning || ':' || provider || '/' || model, ' ' order by ordning)
                                                    from zeus_routing where klass = 'skriva'), 'skriva är tom') end;
  return next;

  -- 3. skriva är tät (1..N) och har kvar minst en väg före luna.
  test := 'skriva är tät (1..N) och har vägar före luna';
  ok := (select count(*) from zeus_routing where klass = 'skriva') >= 2
    and not exists (select 1 from (select ordning, row_number() over (order by ordning, provider, model) as ny
                                     from zeus_routing where klass = 'skriva') x where x.ordning <> x.ny);
  detalj := case when ok then 'ok' else 'hål i ordningen eller bara luna kvar' end; return next;

  -- 4. luna går att välja i skriva: aktivt pris, 266:s lista, och 279:s rankning ger inte tools_incompatible; sol är
  --    ingen kandidat i skriva.
  msg := null;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'openai' and model = luna and aktiv) then
    msg := 'luna saknar aktivt pris';
  elsif not zeus_utredning_verktygskompatibel('openai', luna) then
    msg := 'luna står inte i 266:s lista';
  elsif not exists (select 1 from zeus_modell_ranking('zeus', 'skriva', true) r
                     where r.provider = 'openai' and r.model = luna and r.reason is distinct from 'tools_incompatible') then
    msg := 'luna saknas i rankningen för skriva eller tar inte verktyg';
  elsif exists (select 1 from zeus_modell_ranking('zeus', 'skriva', true) r where r.provider = 'openai' and r.model = sol) then
    msg := 'sol i rankningen för skriva';
  end if;
  test := 'luna kan rankas i skriva (pris, 266, 279) och sol är ingen kandidat';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. 335:s startväg kan lägga ett kontrollprov för luna: i en isolerad testyta med fungerande nycklar för skrivas
  --    leverantörer (som 335:s självtest del 2) är luna kandidat med behov prov och värsta fall högst 0,05 kr; sol är
  --    ingen kandidat. Allt rullas tillbaka.
  msg := null;
  begin
    v_slug := 'selftest-336-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (v_slug, '336 isolerad testyta', 'autonom', 100, 'aktiv', true, true,
            array(select distinct r.provider from zeus_routing r where r.klass = 'skriva'))
    returning id into w;
    perform set_config('zeus.secret_fn', '1', true);
    insert into zeus_secrets (grupp_id, workspace_id, kind, label, vault_secret_id, last4, status)
    select gen_random_uuid(), w, r.provider, 'selftest 336', gen_random_uuid(), 'xxxx', 'fungerar'
      from (select distinct provider from zeus_routing where klass = 'skriva') r;
    perform set_config('zeus.secret_fn', '', true);
    if not exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k
                    where k.provider = 'openai' and k.model = luna and k.behov = 'prov' and k.varsta_kr <= 0.05) then
      msg := 'luna är ingen kandidat för 335:s kontrollprov';
    elsif exists (select 1 from zeus_kvitto_startvag_kandidater_335(v_slug) k where k.provider = 'openai' and k.model = sol) then
      msg := 'sol är kandidat för 335:s kontrollprov';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '335:s startväg kan lägga ett kontrollprov för luna i skriva, aldrig för sol';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 6. Återställningskopian bär sol-raden och är stängd för API-rollerna; självtestet är stängt för API-rollerna.
  test := 'återställningskopian bär sol-raden och är stängd för API-rollerna';
  ok := to_regclass('public.zeus_routning_skriva_336') is not null
    and exists (select 1 from zeus_routning_skriva_336 k, jsonb_array_elements(k.rader) e
                 where k.tabell = 'zeus_routing' and e ->> 'model' = sol and e ->> 'klass' = 'skriva')
    and exists (select 1 from zeus_routning_skriva_336 where tabell = 'zeus_routing_ordning')
    and not has_table_privilege('anon', 'zeus_routning_skriva_336', 'select')
    and not has_table_privilege('authenticated', 'zeus_routning_skriva_336', 'select')
    and not has_table_privilege('service_role', 'zeus_routning_skriva_336', 'select')
    and not has_function_privilege('anon', 'zeus_selftest_routning_skriva_336()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_routning_skriva_336()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_routning_skriva_336()', 'execute');
  detalj := case when ok then 'ok' else 'kopian saknas, saknar raden eller är läsbar för en API-roll' end; return next;
end $$;
revoke all on function zeus_selftest_routning_skriva_336() from public, anon, authenticated, service_role;

-- ================================================================ 6. efterkontroll
do $efter336$
declare k jsonb := (select rader from zeus_routning_skriva_336 where tabell = 'kontroll');
begin
  if exists (select 1 from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6.1-sol') then
    raise exception 'zeus_spärr: 336: sol står kvar i skriva';
  end if;
  if (select count(*) from zeus_routing where klass = 'skriva' and provider = 'openai' and model = 'gpt-6-luna') <> 1
     or (select provider || '/' || model from zeus_routing where klass = 'skriva' order by ordning desc limit 1) <> 'openai/gpt-6-luna' then
    raise exception 'zeus_spärr: 336: luna står inte sist i skriva exakt en gång';
  end if;
  if exists (select 1 from (select ordning, row_number() over (order by ordning, provider, model) as ny
                              from zeus_routing where klass = 'skriva') x where x.ordning <> x.ny) then
    raise exception 'zeus_spärr: 336: skriva är inte tät';
  end if;
  if (select coalesce(jsonb_agg(q.id order by q.ordning), '[]'::jsonb) from zeus_routing q
       where q.klass = 'skriva' and not (q.provider = 'openai' and q.model = 'gpt-6-luna')) is distinct from k -> 'skriva' then
    raise exception 'zeus_spärr: 336: skrivas övriga rader har inte kvar sin ordning';
  end if;
  if (select md5(coalesce(string_agg(q.klass || ':' || q.ordning || ':' || q.provider || '/' || q.model || ':' || q.id,
                                     ',' order by q.klass, q.ordning), ''))
        from zeus_routing q where q.klass <> 'skriva') is distinct from k ->> 'ovriga' then
    raise exception 'zeus_spärr: 336: en annan klass än skriva ändrades';
  end if;
  if not exists (select 1 from zeus_routning_skriva_336 c, jsonb_array_elements(c.rader) e
                  where c.tabell = 'zeus_routing' and e ->> 'model' = 'gpt-6.1-sol') then
    raise exception 'zeus_spärr: 336: kopian saknar sol-raden';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_nya_leverantorer_225()')
                   and md5(pg_get_functiondef(p.oid)) = 'bba5ed7c425043ad5693cd8a874e6a36' and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres}' and not p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: zeus_selftest_nya_leverantorer_225 blev inte den väntade versionen';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_openai_aistudio_244()')
                   and md5(pg_get_functiondef(p.oid)) = '7a71a81a73b0e0dd15ce9d442e13d211' and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres}' and not p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: zeus_selftest_openai_aistudio_244 blev inte den väntade versionen';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_utan_sparr_241()')
                   and md5(pg_get_functiondef(p.oid)) = '4553b1388d5e32aa406a69ee4cdb2d91' and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres}' and not p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: zeus_selftest_utan_sparr_241 blev inte den väntade versionen';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_routning_skriva_336()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 336: självtestet har fel ägare, ACL, security eller search_path';
  end if;
end $efter336$;
