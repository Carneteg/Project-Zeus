-- 428: dygnstaket för Opus i skriva (363) delas i två pottar: en hög för byggplaner och en låg för loopar
-- (Tobias 2026-12-07 cirka 18:57 CET: "Det är ju en sak att ha en kvot om det är bara för loopar och en annan sak om det
-- stoppar bygget. Differera det. om det stoppar bygget så skall vi ha en väldigt hög kvot", och valet på kortet
-- "Bygge 500 kr, loopar 30 kr").
-- [C-listad: budgettak. Kräver Tobias eget ja i DRIFT_JA.json, bundet till filens sha256, innan drift.]
--
-- Läget i drift (läst med SELECT 2026-12-07, inget skrivet): kritisk.kr_per_dygn 50 kr. Pantinsamlingens planering
-- (24e540ad) föll 2026-12-07 med "växeln HTTP 409 ingen_modell: 1x kvot, 6x saknad rollbehörighet": Opus nekades av
-- 363:s tak och planeringen får bara gå till Opus. Opus i skriva per dygn och slag 4-7 december (kr):
--   byggplan (huvudet [BYGGPLAN …], också ägarens riktning): 14,06 / 28,53 / 31,14 / 39,54
--   omplanering, projektledare och utredningar:              8,60 / 16,73 / 17,15 / 11,18
-- Byggplanen är det som för bygget framåt; resten är omförsök och följdanrop.
--
-- 428 gör, och inget annat:
--   1. Källkontroll: zeus_kritisk_kvar(text) och zeus_vaxel_kritisk_tak_guard_363() är 363:s (md5, ägare, ACL, security,
--      volatilitet, search_path) eller redan 428:s; inställningen kritisk.kr_per_dygn är 363:s (standard 25, 0-100 kr);
--      de nya objekten saknas eller är 428:s. Okänd källa ger stopp innan något ändras.
--   2. Ny inställning kritisk.bygg_kr_per_dygn: 500 kr (standard 500, 0-1000). kritisk.kr_per_dygn sätts till 30 kr
--      (värdet; standarden 25 och intervallet 0-100 är 363:s, som 363:s självtest kräver). Beskrivningen av
--      kritisk.kr_per_dygn säger att byggplaner har en egen pott.
--   3. zeus_kritisk_byggplan_428(uuid): sant när uppdragets mål börjar med byggplanens huvud
--      "[TEXTLÄGE] [BYGGPLAN <uuid>] " (zeus_byggplan_planeringsmal, 327/363; ägarens riktning, 210, bygger sitt mål av det).
--      Omplaneringen ([OMPLANERA …]), projektledaren, utredningar, anrop utan uppdrag och allt annat är loopar.
--      Ett nytt planeringsuppdrag med byggplanens huvud räknas i byggpotten också när det lagts om: 356:s omförsök efter
--      ett nekat format (högst bygge.plan_omforsok_max per order), 367:s omplanering av en stoppad del och 423:s
--      supportbugg. De har egna gränser (356:s omförsök, en omplanering per stopp, ägarens ja per ny plan) och byggpottens
--      tak.
--   4. zeus_kritisk_kvar(text) (loopar): som 363:s, men använt räknar inte Opus-rader för byggplaner. Samma nycklar och
--      samma beteende för allt annat; bundet (utredningar) som förut. Utredningarnas val (363) och reservbytet (279/363)
--      läser den som förut, alltså loopernas pott.
--   5. zeus_kritisk_kvar_bygg(text) (ny, security definer, bara service_role): byggplanernas pott, samma nycklar
--      (tak, anvant, bundet 0, kvar, tillat, dygn_fran) och pott 'bygg'. Använt är arbetsytans Opus-rader i skriva för
--      byggplaner sedan Stockholmsdygnets början (reserverade med sitt värsta fall, hoppade räknas inte). En saknad,
--      oläslig eller ogiltig inställning ger taket 0, aldrig ett fel.
--   6. zeus_vaxel_kritisk_tak_guard_363(): en toppreservation för Opus i skriva för en byggplan prövas mot byggpotten,
--      allt annat mot loopernas pott som förut. Undantagen (utredningens eget anrop, modellås) som förut. Felet börjar
--      som förut med "budget_spärr: Opus i skriva har dygnets tak" och namnger inställningen. Triggern är oförändrad.
--   7. Självtest zeus_selftest_kritisk_pottar_428 (5 delar; skriver bara i block som rullas tillbaka).
-- Arbetaren (worker_v1_2.py, samma PR): ett kritiskt mål med byggplanens huvud läser zeus_kritisk_kvar_bygg före varje
-- anrop; finns den inte (före drift) eller ger fel läses zeus_kritisk_kvar som förut. Växeln och molnet ändras inte.
--
-- Loopskydd: loopernas pott 30 kr per arbetsyta och Stockholmsdygn (omförsök, omplanering, projektledare, utredningar).
-- Byggplanerna har dessutom kvar 343:s/356:s spärr (högst ett planeringsuppdrag per projekt och dygn utom ägarens
-- riktning) och uppdragens försöksgränser. Kostnad i värsta fall per dygn för Opus i skriva: 500 + 30 kr per arbetsyta,
-- räknat med reservationernas värsta fall under budgetlåset (363:s fönster för samtidiga svep gäller som förut);
-- månadstaket (budget.manadstak_totalt_sek) är oförändrat den hårda spärren.
--
-- Kräver: 363 (i drift).
-- Självtest: zeus_selftest_kritisk_pottar_428 (5/5; efterkontrollen kräver det) och zeus_selftest_kritisk_planering_363
-- (17/17; prövas i tests/db/kritisk_pottar_428.sh och efter drift, inte i efterkontrollen, som ska rymmas i driftflödets
-- 120 s).
-- Prov: tests/test_migration_428.py, tests/test_kritisk_pottar_428.py och kedjan i tests/db/selftest.sh.
-- Återställning: supabase/rollback/428_kritisk_pottar.sql.
-- Kör: select * from zeus_selftest_kritisk_pottar_428();

-- ================================================================ 1. källkontroll (ingenting ändras vid stopp)
do $kalla428$
declare f record;
begin
  for f in select * from (values
      ('public.zeus_kritisk_kvar(text)', '487119dcead3d848b63ab051395943af', 's', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_vaxel_kritisk_tak_guard_363()', 'c53d0548a32146ec9b312702519d3637', 'v', '{postgres=X/postgres}')
    ) as v(signatur, md5_363, vol, acl)
  loop
    if not exists (select 1 from pg_proc p
                    where p.oid = to_regprocedure(f.signatur)
                      and (md5(pg_get_functiondef(p.oid)) = f.md5_363
                           or position('-- 428:' in pg_get_functiondef(p.oid)) > 0)
                      and p.proacl::text = f.acl and p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres'
                      and p.proconfig = array['search_path=public'] and p.provolatile = f.vol) then
      raise exception 'zeus_spärr: 428: % är varken 363:s eller 428:s; ingenting ändrat', f.signatur;
    end if;
  end loop;
  if (select count(*) from pg_trigger t where t.tgrelid = 'public.zeus_vaxel_log'::regclass and not t.tgisinternal
        and t.tgname = 'zeus_vaxel_zzz_kritisk_tak_363' and t.tgenabled = 'O'
        and t.tgfoid = 'public.zeus_vaxel_kritisk_tak_guard_363()'::regprocedure) <> 1 then
    raise exception 'zeus_spärr: 428: 363:s spärr på zeus_vaxel_log saknas eller är avstängd; ingenting ändrat';
  end if;
  if not exists (select 1 from zeus_installningar where nyckel = 'kritisk.kr_per_dygn'
                   and standard = '25'::jsonb and typ = 'heltal' and min = 0 and max = 100 and enhet = 'kr') then
    raise exception 'zeus_spärr: 428: kritisk.kr_per_dygn är inte 363:s (standard 25, 0-100 kr); ingenting ändrat';
  end if;
  if exists (select 1 from zeus_installningar where nyckel = 'kritisk.bygg_kr_per_dygn'
               and (standard <> '500'::jsonb or typ <> 'heltal' or min <> 0 or max <> 1000)) then
    raise exception 'zeus_spärr: 428: kritisk.bygg_kr_per_dygn finns med en annan standard eller ett annat intervall; ingenting ändrat';
  end if;
  foreach f.signatur in array array['public.zeus_kritisk_byggplan_428(uuid)', 'public.zeus_kritisk_kvar_bygg(text)',
                                    'public.zeus_selftest_kritisk_pottar_428()'] loop
    if to_regprocedure(f.signatur) is not null
       and position('-- 428:' in pg_get_functiondef(to_regprocedure(f.signatur))) = 0 then
      raise exception 'zeus_spärr: 428: % finns med en okänd definition; ingenting ändrat', f.signatur;
    end if;
  end loop;
end $kalla428$;

-- ================================================================ 2. inställningarna
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('kritisk.bygg_kr_per_dygn', '500', '500', 'heltal', 0, 1000, null, 'kr',
   'Byggplanernas pott (428, Tobias 2026-12-07): högst så många kronor per arbetsyta och Stockholmsdygn för Opus i klassen skriva när uppdraget är en byggplan ([BYGGPLAN …], också ägarens riktning), räknat ur zeus_vaxel_log. Allt annat kritiskt (omplanering, projektledare, utredningar) räknas mot kritisk.kr_per_dygn. När potten är nådd skickar arbetaren inte kritisk för byggplanen och en toppreservation för Opus nekas. 0 stänger av; en oläslig inställning ger 0.')
on conflict (nyckel) do nothing;

update zeus_installningar set varde = '30', updated_at = now(),
  beskrivning = 'Loopernas pott (363, delad i 428, Tobias 2026-12-07): högst så många kronor per arbetsyta och Stockholmsdygn för Opus i klassen skriva utom byggplaner (de har kritisk.bygg_kr_per_dygn), kritisk eller inte (omplanering, projektledare och utredningar märks kritiska; Växeln går då till toppmodellerna först), räknat ur zeus_vaxel_log, plus det pågående utredningar låsta till Opus kan använda. När taket är nått skickar arbetaren inte kritisk, utredningarna väljer inte Opus och en toppreservation för Opus nekas (Växeln tar nästa modell). Utredningar får Opus först när taket är minst lika stort som utredningens tak (utredning.tak_sek). 0 stänger av; en oläslig inställning ger 0.'
 where nyckel = 'kritisk.kr_per_dygn'
   and not (beskrivning like 'Loopernas pott (363, delad i 428%');

-- ================================================================ 3. byggplanens huvud
create or replace function zeus_kritisk_byggplan_428(p_task uuid)
returns boolean language sql stable security definer set search_path = public as $$
  -- 428: uppdraget är en byggplan (zeus_byggplan_planeringsmal, 327/363; ägarens riktning, 210).
  select coalesce((select t.goal ~ '^\[TEXTLÄGE\] \[BYGGPLAN [0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\] '
                     from agent_tasks t where t.id = p_task), false)
$$;
revoke all on function zeus_kritisk_byggplan_428(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. loopernas pott
create or replace function zeus_kritisk_kvar(p_workspace text default 'zeus')
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_tak numeric;
  v_ws uuid;
  v_fran timestamptz := date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm';
  v_anvant numeric := 0;
  v_bundet numeric := 0;
begin
  -- 428: loopernas pott. Som 363:s, men Opus-rader för byggplaner räknas i kritisk.bygg_kr_per_dygn (zeus_kritisk_kvar_bygg).
  -- 363: dygnets tak (kritisk.kr_per_dygn, 0-100 kr). Saknad, oläslig eller ogiltig inställning (inte ett tal i 0-100):
  -- taket 0.
  begin
    v_tak := (zeus_installning('kritisk.kr_per_dygn') #>> '{}')::numeric;
    if v_tak is null or not (v_tak >= 0 and v_tak <= 100) then
      v_tak := 0;
    end if;
  exception when others then
    v_tak := 0;
  end;
  select w.id into v_ws from zeus_workspaces w where w.slug = p_workspace;
  if v_ws is not null then
    -- Använt: arbetsytans Opus-rader i skriva sedan Stockholmsdygnets början, kritiska eller inte (reserverade med sitt
    -- värsta fall; hoppade räknas inte), utom byggplaner (428).
    select coalesce(sum(l.kostnad_sek), 0) into v_anvant from zeus_vaxel_log l
     where l.workspace_id = v_ws and l.klass = 'skriva' and l.provider = 'anthropic' and l.model = 'claude-opus-5-5'
       and l.status in ('reserverad', 'klar', 'fel', 'osaker') and l.created_at >= v_fran
       and not zeus_kritisk_byggplan_428(l.task_id);
    -- Bundet: pågående utredningar låsta till Opus i arbetsytan, utredningens tak minus det den redan har använt av Opus
    -- i skriva (L5: samma rader som använt räknar, utan dygnsgränsen; det utredningen har använt i andra klasser dras
    -- inte av, så bundet blir aldrig mindre än det den kan använda i skriva enligt 261:s tak).
    select coalesce(sum(greatest(u.tak_sek - coalesce((select sum(x.kostnad_sek) from zeus_vaxel_log x
                                                         where x.task_id = u.task_id and x.klass = 'skriva'
                                                           and x.provider = 'anthropic' and x.model = 'claude-opus-5-5'
                                                           and x.status in ('reserverad', 'klar', 'fel', 'osaker')), 0), 0)), 0)
      into v_bundet
      from zeus_utredning u left join agent_tasks t on t.id = u.task_id
     where u.status = 'pagar' and u.leverantor = 'anthropic' and u.modell = 'claude-opus-5-5'
       and (t.workspace_id = v_ws or (u.task_id is null and p_workspace = 'zeus'));
  end if;
  return jsonb_build_object('tak', v_tak, 'anvant', v_anvant, 'bundet', v_bundet,
                            'kvar', case when v_ws is null then 0 else greatest(v_tak - v_anvant - v_bundet, 0) end,
                            'tillat', v_ws is not null and v_anvant + v_bundet < v_tak, 'dygn_fran', v_fran, 'pott', 'loopar');
end $$;
revoke all on function zeus_kritisk_kvar(text) from public, anon, authenticated, service_role;
grant execute on function zeus_kritisk_kvar(text) to service_role;

-- ================================================================ 5. byggplanernas pott (ny)
create or replace function zeus_kritisk_kvar_bygg(p_workspace text default 'zeus')
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_tak numeric;
  v_ws uuid;
  v_fran timestamptz := date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm';
  v_anvant numeric := 0;
begin
  -- 428: byggplanernas pott (kritisk.bygg_kr_per_dygn, 0-1000 kr). Saknad, oläslig eller ogiltig inställning: taket 0.
  begin
    v_tak := (zeus_installning('kritisk.bygg_kr_per_dygn') #>> '{}')::numeric;
    if v_tak is null or not (v_tak >= 0 and v_tak <= 1000) then
      v_tak := 0;
    end if;
  exception when others then
    v_tak := 0;
  end;
  select w.id into v_ws from zeus_workspaces w where w.slug = p_workspace;
  if v_ws is not null then
    select coalesce(sum(l.kostnad_sek), 0) into v_anvant from zeus_vaxel_log l
     where l.workspace_id = v_ws and l.klass = 'skriva' and l.provider = 'anthropic' and l.model = 'claude-opus-5-5'
       and l.status in ('reserverad', 'klar', 'fel', 'osaker') and l.created_at >= v_fran
       and zeus_kritisk_byggplan_428(l.task_id);
  end if;
  return jsonb_build_object('tak', v_tak, 'anvant', v_anvant, 'bundet', 0,
                            'kvar', case when v_ws is null then 0 else greatest(v_tak - v_anvant, 0) end,
                            'tillat', v_ws is not null and v_anvant < v_tak, 'dygn_fran', v_fran, 'pott', 'bygg');
end $$;
revoke all on function zeus_kritisk_kvar_bygg(text) from public, anon, authenticated, service_role;
grant execute on function zeus_kritisk_kvar_bygg(text) to service_role;

-- ================================================================ 6. spärren vid reservationen
create or replace function zeus_vaxel_kritisk_tak_guard_363()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v jsonb;
  v_slug text;
  v_bygg boolean;
begin
  -- 428: en byggplan prövas mot kritisk.bygg_kr_per_dygn, allt annat mot kritisk.kr_per_dygn (363).
  if new.status is distinct from 'reserverad' or new.klass is distinct from 'skriva' or new.provider is distinct from 'anthropic'
     or new.model is distinct from 'claude-opus-5-5' or new.topp is not true then
    return new;
  end if;
  if new.task_id is not null and exists (select 1 from zeus_utredning u where u.task_id = new.task_id and u.status = 'pagar') then
    return new;
  end if;
  if exists (select 1 from zeus_model_locks k where k.workspace_id = new.workspace_id and k.giltig_till > now()
               and (k.klass = new.klass or k.klass is null)) then
    return new;
  end if;
  perform zeus_budget_globalt_lasa();  -- redan taget av zeus_vaxel_z_modelbudget_guard (146)
  v_bygg := zeus_kritisk_byggplan_428(new.task_id);
  begin
    select w.slug into v_slug from zeus_workspaces w where w.id = new.workspace_id;
    v := case when v_bygg then zeus_kritisk_kvar_bygg(v_slug) else zeus_kritisk_kvar(v_slug) end;
  exception when others then
    v := null;
  end;
  if v is null or coalesce((v ->> 'anvant')::numeric, 0) + coalesce((v ->> 'bundet')::numeric, 0)
                  + coalesce(new.kostnad_sek, 0) > coalesce((v ->> 'tak')::numeric, 0) then
    raise exception 'budget_spärr: Opus i skriva har dygnets tak % kr (%, 428); använt % kr, bundet % kr, anropet upp till % kr',
      coalesce(v ->> 'tak', '?'), case when v_bygg then 'kritisk.bygg_kr_per_dygn' else 'kritisk.kr_per_dygn' end,
      coalesce(v ->> 'anvant', '?'), coalesce(v ->> 'bundet', '?'), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;
revoke all on function zeus_vaxel_kritisk_tak_guard_363() from public, anon, authenticated, service_role;

-- ================================================================ 7. självtest
create or replace function zeus_selftest_kritisk_pottar_428()
returns table(test text, ok boolean, detalj text) language plpgsql security definer set search_path = public as $$
declare
  msg text;
  v jsonb;
  vb jsonb;
  gv record;
  w uuid;
  v_slug text;
  t_bygg uuid;
  t_rikt uuid;
  t_om uuid;
  t_pl uuid;
  l uuid;
  r record;
  opus constant text := 'claude-opus-5-5';
begin
  -- 428: självtest för byggplanernas och loopernas pottar. Skriver bara i block som rullas tillbaka.
  -- 1. Objekt och rättigheter.
  msg := case
    when to_regprocedure('public.zeus_kritisk_kvar_bygg(text)') is null then 'zeus_kritisk_kvar_bygg saknas'
    when (select p.proacl::text <> '{postgres=X/postgres,service_role=X/postgres}' or not p.prosecdef or p.provolatile <> 's'
                 or pg_get_userbyid(p.proowner) <> 'postgres' or p.proconfig is distinct from array['search_path=public']
            from pg_proc p where p.oid = 'zeus_kritisk_kvar_bygg(text)'::regprocedure)
      then 'zeus_kritisk_kvar_bygg har fel ägare, ACL, security, volatilitet eller search_path'
    when exists (select 1 from unnest(array['anon', 'authenticated', 'service_role']) x(n)
                  where has_function_privilege(x.n, 'zeus_kritisk_byggplan_428(uuid)', 'execute')
                     or has_function_privilege(x.n, 'zeus_selftest_kritisk_pottar_428()', 'execute'))
      then 'klassningen eller självtestet är körbart av en API-roll'
    when not exists (select 1 from zeus_installningar where nyckel = 'kritisk.bygg_kr_per_dygn' and standard = '500'::jsonb
                       and typ = 'heltal' and min = 0 and max = 1000 and enhet = 'kr')
      then 'inställningen kritisk.bygg_kr_per_dygn saknas eller har fel standard eller intervall'
    when position('zeus_kritisk_byggplan_428(new.task_id)' in pg_get_functiondef('zeus_vaxel_kritisk_tak_guard_363()'::regprocedure)) = 0
      then 'spärren skiljer inte byggplaner från loopar'
    when (select count(*) from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
            and t.tgname = 'zeus_vaxel_zzz_kritisk_tak_363' and t.tgenabled = 'O'
            and t.tgfoid = 'zeus_vaxel_kritisk_tak_guard_363()'::regprocedure) <> 1
      then 'spärrens trigger på zeus_vaxel_log saknas eller är avstängd'
    else null end;
  test := '1. zeus_kritisk_kvar_bygg bara för service_role, klassningen och självtestet stängda, kritisk.bygg_kr_per_dygn standard 500 (0-1000 kr), spärren skiljer pottarna';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Klassningen: byggplanens huvud och ägarens riktning är byggplaner; omplanering, projektledare, utredning, okänt
  --    uppdrag och null är loopar.
  msg := null;
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    select id into w from zeus_workspaces where slug = 'zeus';
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || '] [KLASS:skriva] [KRITISK] Föreslå en byggplan (självtest 428)', w) returning id into t_bygg;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || '] ÄGARENS RIKTNING (självtest 428)', w) returning id into t_rikt;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [OMPLANERA ' || gen_random_uuid() || '] [KRITISK] Planera om (självtest 428)', w) returning id into t_om;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || gen_random_uuid() || '] [KRITISK] (självtest 428)', w) returning id into t_pl;
    if not zeus_kritisk_byggplan_428(t_bygg) or not zeus_kritisk_byggplan_428(t_rikt) then
      msg := 'en byggplan räknas inte som byggplan';
    elsif zeus_kritisk_byggplan_428(t_om) or zeus_kritisk_byggplan_428(t_pl) or zeus_kritisk_byggplan_428(null)
          or zeus_kritisk_byggplan_428(gen_random_uuid()) then
      msg := 'en loop räknas som byggplan';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '2. klassningen: [BYGGPLAN …] och ägarens riktning är byggplaner; omplanering, projektledare, null och okänt uppdrag är loopar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Pottarna räknar var sitt: i en testyta byggplan klar 100 kr och reserverad 3 kr, omplanering 6 kr, utan uppdrag
  --    5 kr, hoppad byggplan och sonnet för byggplan räknas inte. Loopar 30: använt 11, kvar 19. Bygg 500: använt 103,
  --    kvar 397. Bygg 103: inte tillåtet, looparna oförändrade. Bygg 0: inte tillåtet. Okänd arbetsyta: kvar 0.
  msg := null;
  begin
    select version, sha256 into gv from zeus_styrkontrakt_aktiv();
    v_slug := 'selftest-428-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (v_slug, '428 isolerad testyta', 'autonom', 1000, 'aktiv', true, true, array['anthropic'])
    returning id into w;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || '] [KLASS:skriva] [KRITISK] Självtest 428', w) returning id into t_bygg;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [OMPLANERA ' || gen_random_uuid() || '] [KRITISK] Självtest 428', w) returning id into t_om;
    perform set_config('zeus.modellbudget_prov', '1', true);
    for r in select * from (values (t_bygg, 'klar', 100.0, opus), (t_bygg, 'reserverad', 3.0, opus), (t_bygg, 'hoppad', 0.0, opus),
                                   (t_bygg, 'klar', 50.0, 'claude-sonnet-5-5'), (t_om, 'klar', 6.0, opus), (null::uuid, 'klar', 5.0, opus))
                          f(tid, st, kr, m) loop
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, status, kostnad_sek, idempotency_key,
                                  exekverare, styrkontrakt_version, styrkontrakt_sha256, fel)
      values (w, r.tid, 'skriva', 'anthropic', r.m, true, case when r.st = 'hoppad' then 'hoppad' else 'reserverad' end,
              case when r.st = 'hoppad' then 0 else r.kr end, gen_random_uuid()::text, 'selftest428', gv.version, gv.sha256,
              case when r.st = 'hoppad' then 'självtest 428' end)
      returning id into l;
      if r.st = 'klar' then
        update zeus_vaxel_log set status = 'klar', kostnad_sek = r.kr, tokens_in = 10, tokens_out = 10 where id = l;
      end if;
    end loop;
    perform set_config('zeus.modellbudget_prov', '', true);
    update zeus_installningar set varde = '30' where nyckel = 'kritisk.kr_per_dygn';
    update zeus_installningar set varde = '500' where nyckel = 'kritisk.bygg_kr_per_dygn';
    v := zeus_kritisk_kvar(v_slug);
    vb := zeus_kritisk_kvar_bygg(v_slug);
    if (v ->> 'tak')::numeric <> 30 or (v ->> 'anvant')::numeric <> 11 or (v ->> 'kvar')::numeric <> 19
       or (v ->> 'tillat')::boolean is not true or v ->> 'pott' is distinct from 'loopar' then
      msg := coalesce(msg || '; ', '') || 'looparna 30: ' || v::text;
    end if;
    if (vb ->> 'tak')::numeric <> 500 or (vb ->> 'anvant')::numeric <> 103 or (vb ->> 'kvar')::numeric <> 397
       or (vb ->> 'bundet')::numeric <> 0 or (vb ->> 'tillat')::boolean is not true or vb ->> 'pott' is distinct from 'bygg' then
      msg := coalesce(msg || '; ', '') || 'bygg 500: ' || vb::text;
    end if;
    update zeus_installningar set varde = '103' where nyckel = 'kritisk.bygg_kr_per_dygn';
    if (zeus_kritisk_kvar_bygg(v_slug) ->> 'tillat')::boolean is not false or (zeus_kritisk_kvar(v_slug) ->> 'kvar')::numeric <> 19 then
      msg := coalesce(msg || '; ', '') || 'bygg 103: ' || zeus_kritisk_kvar_bygg(v_slug)::text;
    end if;
    update zeus_installningar set varde = '0' where nyckel = 'kritisk.bygg_kr_per_dygn';
    if (zeus_kritisk_kvar_bygg(v_slug) ->> 'tillat')::boolean is not false then
      msg := coalesce(msg || '; ', '') || 'bygg 0 tillåter';
    end if;
    if (zeus_kritisk_kvar_bygg(v_slug || '-c') ->> 'tillat')::boolean is not false
       or (zeus_kritisk_kvar_bygg(v_slug || '-c') ->> 'kvar')::numeric <> 0 then
      msg := coalesce(msg || '; ', '') || 'okänd arbetsyta: ' || zeus_kritisk_kvar_bygg(v_slug || '-c')::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '3. pottarna: byggplaner i kritisk.bygg_kr_per_dygn, allt annat i kritisk.kr_per_dygn; hoppade och andra modeller räknas inte';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Spärren: loopar fulla (taket 10, använt 6 + 5) nekar en toppreservation för omplaneringen och för ett anrop utan
  --    uppdrag men släpper igenom byggplanen; byggpotten full (taket 104, använt 103) nekar byggplanen med
  --    kritisk.bygg_kr_per_dygn i felet men släpper igenom en loop när looparna har plats.
  msg := null;
  begin
    select version, sha256 into gv from zeus_styrkontrakt_aktiv();
    v_slug := 'selftest-428-' || left(gen_random_uuid()::text, 20);
    insert into zeus_workspaces (slug, name, mandate, monthly_budget_sek, status, is_test, vaxel_pa, tillatna_leverantorer)
    values (v_slug, '428 isolerad testyta', 'autonom', 1000, 'aktiv', true, true, array['anthropic'])
    returning id into w;
    perform set_config('zeus.moln_dispatch_av', '1', true);
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [BYGGPLAN ' || gen_random_uuid() || '] [KLASS:skriva] [KRITISK] Självtest 428', w) returning id into t_bygg;
    insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] [OMPLANERA ' || gen_random_uuid() || '] [KRITISK] Självtest 428', w) returning id into t_om;
    perform set_config('zeus.modellbudget_prov', '1', true);
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key,
                                exekverare, styrkontrakt_version, styrkontrakt_sha256)
    values (w, t_bygg, 'skriva', 'anthropic', opus, true, false, 'reserverad', 103, gen_random_uuid()::text, 'selftest428', gv.version, gv.sha256),
           (w, t_om, 'skriva', 'anthropic', opus, true, false, 'reserverad', 6, gen_random_uuid()::text, 'selftest428', gv.version, gv.sha256);
    update zeus_installningar set varde = '10' where nyckel = 'kritisk.kr_per_dygn';
    update zeus_installningar set varde = '500' where nyckel = 'kritisk.bygg_kr_per_dygn';
    -- r: (fall, uppdrag, kronor, nekas, inställningen i felet)
    for r in select * from (values
        ('omplanering över loopernas tak', t_om, 5.0, true, 'kritisk.kr_per_dygn'),
        ('utan uppdrag över loopernas tak', null::uuid, 5.0, true, 'kritisk.kr_per_dygn'),
        ('byggplan med loopernas tak fullt', t_bygg, 5.0, false, null)) f(fall, tid, kr, nekas, nyckel) loop
      begin
        insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek,
                                    idempotency_key, exekverare, styrkontrakt_version, styrkontrakt_sha256)
        values (w, r.tid, 'skriva', 'anthropic', opus, true, true, 'reserverad', r.kr, gen_random_uuid()::text, 'selftest428',
                gv.version, gv.sha256);
        if r.nekas then
          raise exception 'spärren släppte igenom: %', r.fall;
        end if;
      exception when others then
        if not r.nekas or sqlerrm not like 'budget_spärr: Opus i skriva har dygnets tak%(' || r.nyckel || ', 428)%' then
          raise exception '%: %', r.fall, sqlerrm;
        end if;
      end;
    end loop;
    -- Byggplanen ovan bokade 5 kr: använt 108. Byggpotten 110: 2 kr går, 0,01 kr till nekas.
    update zeus_installningar set varde = '110' where nyckel = 'kritisk.bygg_kr_per_dygn';
    update zeus_installningar set varde = '100' where nyckel = 'kritisk.kr_per_dygn';
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key,
                                exekverare, styrkontrakt_version, styrkontrakt_sha256)
    values (w, t_bygg, 'skriva', 'anthropic', opus, true, true, 'reserverad', 2, gen_random_uuid()::text, 'selftest428', gv.version, gv.sha256);
    begin
      insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key,
                                  exekverare, styrkontrakt_version, styrkontrakt_sha256)
      values (w, t_bygg, 'skriva', 'anthropic', opus, true, true, 'reserverad', 0.01, gen_random_uuid()::text, 'selftest428', gv.version, gv.sha256);
      raise exception 'spärren släppte igenom byggplanen över byggpotten';
    exception when others then
      if sqlerrm not like 'budget_spärr: Opus i skriva har dygnets tak%(kritisk.bygg_kr_per_dygn, 428)%' then
        raise exception 'byggpotten full: %', sqlerrm;
      end if;
    end;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kritisk, topp, status, kostnad_sek, idempotency_key,
                                exekverare, styrkontrakt_version, styrkontrakt_sha256)
    values (w, t_om, 'skriva', 'anthropic', opus, true, true, 'reserverad', 5, gen_random_uuid()::text, 'selftest428', gv.version, gv.sha256);
    perform set_config('zeus.modellbudget_prov', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '4. spärren: loopar och byggplaner nekas var mot sin pott, och en full pott stoppar inte den andra';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 5. Utan läsbar inställning är byggpotten 0 utan fel.
  msg := null;
  begin
    delete from zeus_installningar where nyckel = 'kritisk.bygg_kr_per_dygn';
    vb := zeus_kritisk_kvar_bygg('zeus');
    if (vb ->> 'tak')::numeric <> 0 or (vb ->> 'kvar')::numeric <> 0 or (vb ->> 'tillat')::boolean is not false then
      msg := 'utan inställning: ' || vb::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg || '; ', '') || sqlerrm; end if;
  end;
  test := '5. utan läsbar kritisk.bygg_kr_per_dygn är byggpotten 0, utan fel';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;
revoke all on function zeus_selftest_kritisk_pottar_428() from public, anon, authenticated, service_role;

-- ================================================================ 8. efterkontroll
do $efter428$
begin
  if (select count(*) from zeus_selftest_kritisk_pottar_428() s where s.ok) <> 5 then
    raise exception 'zeus_spärr: 428: efterkontrollen: självtestet är inte 5/5';
  end if;
end $efter428$;
