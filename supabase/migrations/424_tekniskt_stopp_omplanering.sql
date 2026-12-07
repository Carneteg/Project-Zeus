-- 424: ett tekniskt byggstopp som inte löses av en omkörning leder till omplanering, inte till en återvändsgränd.
-- Ägaren 2026-12-07: "Zeus gör ingenting just nu utan order och det skall denna göra när det gäller tekniska frågor".
-- Tekniska stopp ska leda till att Zeus själv tar nästa steg.
--
-- Läget i drift (läst med SELECT 2026-12-07, inget skrivet): projekt 6d8f06ac (G0, vattenstånd), plan fa296b2a v4
-- godkand, byggorder 7963a7cb (del 1) planerad sedan 07:34 UTC. Uppdraget f981b0c2 är failed och i felkön med
-- felko_orsak "Felet går inte att lösa genom att köra igen." och felet "Bygget stoppades: byggaren stoppade: ordern går
-- inte att bygga: ..." (zeus_felsignatur 'blockerad'; byggaren säger att ordern kräver en ändring som
-- tests/skeleton.test.js, utanför orderns tillåtna sökvägar, förbjuder). Inget felko_krav_419 (inga saknade filer).
-- zeus_stopp_lage_367 ger null och zeus_nasta_plan_hinder "vantar: en plan väntar på ja eller byggs". Samma läge:
-- Lokal pantinsamling (88e3febe), order cd056d51 (del 4), uppdrag cd81c875, i felkön sedan 2026-12-06 13:34 UTC.
--
-- Rotorsaken (origin/main f4636b8a):
--   * cloud/projektbygge.py:773 gör byggarens blockerad till "byggaren stoppade: ordern går inte att bygga: <skäl>";
--     cloud/projektpr.py:1434 skriver uppdraget failed med "Bygget stoppades: ..." (avsluta_uppdrag, rad 136–143).
--   * 042_exekverare_steg5.sql:101–130 (zeus_uppdrag_forsok_guard, BEFORE): felet är inte tillfälligt, så uppdraget
--     läggs i felkön i samma uppdatering (i_felko, felko_at, "Felet går inte att lösa genom att köra igen.").
--   * 188_moln_projektbygge.sql:321–340 (zeus_byggorder_folj_uppdrag, AFTER UPDATE OF status): för failed sätts ordern
--     tillbaka till planerad med utfallet "Körningen avbröts: ..."; bara cancelled ger stoppad. Ordern står kvar som
--     planerad med task_id på det misslyckade uppdraget.
--   * Ordern byggs aldrig igen (zeus_moln_nasta_bygge väljer en order med task_id bara när uppdraget väntar och inte
--     står i felkön, och zeus_byggorder_uppdrag skapar ett uppdrag bara utan task_id; samma fynd som i 384).
--     367/370 planerar bara om en order med status stoppad (zeus_stopp_lage_367, zeus_stopp_omplanerbar_367), och 419
--     kör bara om ett uppdrag vars blockerade försök lämnade ett krav med saknade filer. Felet sitter i ordern, inte i
--     repot, så ingenting tar nästa steg.
--
-- 424 gör, och inget annat:
--   1. zeus_tekniskt_stopp_hantera_424(uppdrag): för ett byggorderuppdrag (projekt_typ bygg) som är failed och i
--      felkön efter byggarens stopp (zeus_tekniskt_stopp_ar_424: zeus_felsignatur 'blockerad', eller felet börjar med
--      "Bygget stoppades: byggaren stoppade: ordern går inte att bygga", också när skälet ger en annan felklass som
--      journal eller skyddsregel), UTAN 419:s krav (zeus_felko_krav_419 null), vars senaste order står planerad i en
--      godkänd plan:
--        a. ordern blir stoppad med byggarens skäl i utfall ("Byggaren stoppade (424): <skäl>", högst 2000
--           tecken; prefixet ur molnet tas bort så att skälet står först, eftersom 367:s planeringsstycke tar de första
--           160 tecknen och 363:s lärdomar (zeus_bygg_lardomar) de första 300);
--        b. uppdraget lämnar felkön som cancelled ("Avfärdad av Zeus ... (424)"), som 365 och stoppvakten gör: det kan
--           inte lösas av en omkörning, så stoppvakten (261) ska inte utreda det eller fråga ägaren om Kör igen. Ordern
--           är redan stoppad, så 188:s gren för cancelled ändrar den inte;
--        c. stoppvaktens ärende för uppdraget (zeus_stoppvakt typ felko, 261) blir löst med zeus_arende_uppdatera, om
--           inget annat uppdrag i ärendet står kvar i felkön, och väntande frågor (utredning269:<ärende> och
--           stoppvaktens egen fråga) blir inaktuella, som i 365 och 339:s svep. Ett fel här loggas och stoppar inte stoppet;
--        d. händelserna byggorder_tekniskt_stopp_424 (order, plan, del, skälet, antal lösta ärenden och inaktuella
--           frågor) och felko_avfarda (via 424, bara när uppdraget faktiskt lämnade felkön).
--      Med ett 419-krav (saknade_filer) görs ingenting: där sitter hindret i repot, och 419 kör om när filerna finns på
--      main. Andra felklasser (miljö, CI, tak, budget, skyddsregel, förbedömning, granskningshinder, styrstopp) rörs
--      inte; de har egna vägar (249, 245, 229, 261, 365, 384) och kan lösas utan att ordern ändras.
--   2. Triggern zeus_z_felko_tekniskt_stopp_424 (AFTER UPDATE på agent_tasks, när uppdraget just gick in i felkön),
--      efter zeus_byggorder_folj_uppdrag och zeus_z_felko_granskningshinder_365 i namnordning. Ett fel stoppar aldrig
--      statusskrivningen; det loggas som tekniskt_stopp424_fel, och stoppvaktens svep tar ordern inom tio minuter.
--   3. zeus_tekniskt_stopp_kandidater_424() och zeus_tekniskt_stopp_svep_424(): samma urval och hantering för uppdrag
--      som redan står i felkön. Svepet körs en gång vid installationen (engångsdelen: 7963a7cb och cd056d51 i drift)
--      och därefter från zeus_stoppvakt (cron zeus-stoppvakt var tionde minut), i ett eget felblock före 339:s svep;
--      det är idempotent. Inget nytt cron-jobb.
--   4. zeus_stopp_forsok_hinder_339(order) får ett hinder först: en order som 424 har stoppat får inget 339-försök med
--      en annan modellfamilj (samma order byggs av en annan modell och stoppas igen, en onödig betald körning). Då är
--      zeus_stopp_omplanerbar_367 null när 367:s övriga villkor gäller, och 367:s svep (via zeus_stopp_svep_339) lägger
--      ett planeringsuppdrag med orderns utfall som data (zeus_stopp_omplaneringsnot_367: "Senaste utfall", och 363:s
--      lärdomar). Ägaren godkänner den nya planen innan något byggs (367, oförändrat).
--   4b. zeus_nasta_plan_hinder: dygnsspärren (högst ett planeringsuppdrag per projekt och dygn) gäller inte i 367:s eget
--      anrop (zeus.omplanering_367 = projektet) för en order som 424 har stoppat och som 367 kan planera om, en gång per
--      stopphändelse: när 367 har lagt omplaneringsuppdraget för ordern efter händelsen (stopp367_omplanering) gäller
--      spärren igen. Ingen slinga: 367 lägger ändå bara ett uppdrag per stoppad order, och ett nytt stopp kräver en ny
--      order, alltså att ägaren har godkänt en ny plan. Övriga spärrar (nödstopp, baslinje, mandat, budget, pågående
--      planering, 356, nej utan kommentar) gäller oförändrat.
--   5. zeus_selftest_flode_224() (224/252) prövade att byggarens stopp blir liggande i felkön och att ordern "vilar"
--      (zeus_byggorder_vilar) medan andra delar fortsätter. Med 424 stoppas ordern i stället och uppdraget lämnar felkön;
--      del 3 startar fortfarande (en stoppad order håller inga sökvägar). Självtestets del 4 prövar nu 424:s utfall.
--      zeus_byggorder_vilar ändras inte (den gäller fortfarande ett stopp i en plan som inte är godkänd, och 419:s fall).
--   6. Två självtester använde byggarens stopp som fixtur och förutsatte att uppdraget står kvar i felkön:
--      zeus_selftest_modellval_uppgift (del 4) godtar nu 424:s väg (felkön, sedan omplanering), och
--      zeus_selftest_rokprov_inlamning_365 (del 8) använder ett annat äkta fel ("byggaren ändrade inga filer").
-- Ersätter (md5(pg_get_functiondef), lika med driftens 2026-12-07 och med den driftlika kedjan):
--   zeus_stopp_forsok_hinder_339(uuid)   019a06460a6580de97ca8f146cab06c6 -> 45c85692a9d54129cf3a670482708066
--   zeus_selftest_flode_224()            681006b0c981aa70e9f887d9a30d2126 -> 4cf0d513b4b615c442172ffee9cb4d80
--   zeus_selftest_modellval_uppgift()    3ce5d50b65ffb5086c39889e66d02111 -> 41c45cd5fcd449af660028cdf9e9b305
--   zeus_selftest_rokprov_inlamning_365() a4ff07ceb06ca5fd27be578d02bf9201 -> 438cc695fcd8de1c22a4361de9ead706
--   zeus_nasta_plan_hinder(uuid)         3d187ee74c1fbe2d0ff2c0ddff64fbd4 -> e12dcd94d2f84d4fdb13c8cef348a8ec
--   zeus_stoppvakt()                     492b9bacf373aa68572c578bcef9072b -> cd973731b8a5c8764e331cbdbd6d86c9
--   vaktkedjan (självtester som bär källornas md5; bara md5-strängarna byts):
--   zeus_selftest_rokprov_343()          b2f974fb91ed95bdbf7235b6039c2756 -> 72cb5860ebe3c187bb8b777443a454f5
--   zeus_selftest_platstak_355()         42a0890641bf131fe8c44dc256a8213f -> 6ee4e2baddc4dcc7a425d0b94139f40d
--   zeus_selftest_stoppad_omplanering_367() e445ad5cccfae1d81d1728d44c04a505 -> e4186ae216070cc06242686f42309530
--   zeus_selftest_borttagning_407()      792c52be14852f176c65d49c635d371d -> eb6786d316fc6883aed4fbbb92d06607
-- Ägare, ACL, security och search_path för de ersatta prövas i kontrollen överst och är oförändrade.
-- Nya: zeus_tekniskt_stopp_skal_424(text), zeus_tekniskt_stopp_ar_424(text), zeus_tekniskt_stopp_kandidater_424(),
-- zeus_tekniskt_stopp_hantera_424(uuid,text),
-- zeus_felko_tekniskt_stopp_424() (trigger), zeus_tekniskt_stopp_svep_424() och zeus_selftest_tekniskt_stopp_424().
-- Ingen API-roll får köra någon av dem (som 384); inga nya rättigheter, inga nya tabeller, kolumner, inställningar,
-- ägarkort eller cron-jobb. Inget mandat eller budgettak ändras; ingen modell anropas av 424 själv. Det som kan kosta är
-- 367:s planeringsuppdrag (uppdragets budget), högst ett per stoppad order; dygnsspärren släpps bara enligt 4b.
-- Inte ändrat: zeus_byggorder_folj_uppdrag, zeus_byggorder_vilar, 042:s felkö, 367/370:s omplanering, 419, 365:s
-- hinderlogik, 384, stoppvaktens övriga steg och molnet.
-- Kräver 042, 188, 253, 261, 339, 367 och 419 i drift. Kontrollen överst stoppar vid en annan källa innan något ändras.
-- Självtest: select * from zeus_selftest_tekniskt_stopp_424();
-- Återställning: supabase/rollback/424_tekniskt_stopp_omplanering.sql. Prov: tests/db/tekniskt_stopp_424.sh och .sql
-- (slutprov 424 i tests/db/selftest.sh) och tests/test_migration_424.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll424$
declare
  r record;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_tekniskt_stopp_424()') is not null then
    raise exception '424: redan installerad; ingenting ändrat.';
  end if;
  foreach v in array array['public.zeus_felsignatur(text)', 'public.zeus_felko_krav_419(uuid)',
      'public.zeus_selftest_felko_omkorning_419()', 'public.zeus_stopp_omplanerbar_367(uuid)',
      'public.zeus_stopp_omplaneringsnot_367(uuid)', 'public.zeus_bygg_lardomar(uuid,integer,uuid)'] loop
    if to_regprocedure(v) is null then
      raise exception '424 kräver %. Ingenting ändrat.', v;
    end if;
  end loop;
  -- 188:s trigger och 042:s felkö är det 424 bygger på: oförändrade källor.
  for r in select * from (values
      ('public.zeus_byggorder_folj_uppdrag()', 'd9e2eb97182576e1195de83bfb20be01', '{postgres=X/postgres}'),
      ('public.zeus_stopp_forsok_hinder_339(uuid)', '019a06460a6580de97ca8f146cab06c6', '{postgres=X/postgres}'))
      x(fn, fore, acl) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '424: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from r.acl || '|postgres|true|search_path=public' then
      raise exception '424: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_selftest_modellval_uppgift()', '3ce5d50b65ffb5086c39889e66d02111', '{postgres=X/postgres,service_role=X/postgres}|postgres|false'),
      ('public.zeus_selftest_rokprov_inlamning_365()', 'a4ff07ceb06ca5fd27be578d02bf9201', '{postgres=X/postgres}|postgres|true'))
      x(fn, fore, acl) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '424: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from r.acl || '|search_path=public' then
      raise exception '424: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_nasta_plan_hinder(uuid)', '3d187ee74c1fbe2d0ff2c0ddff64fbd4', '{postgres=X/postgres}|postgres|true'),
      ('public.zeus_stoppvakt()', '492b9bacf373aa68572c578bcef9072b', '{postgres=X/postgres}|postgres|true'),
      ('public.zeus_selftest_rokprov_343()', 'b2f974fb91ed95bdbf7235b6039c2756', '{postgres=X/postgres}|postgres|false'),
      ('public.zeus_selftest_platstak_355()', '42a0890641bf131fe8c44dc256a8213f', '{postgres=X/postgres}|postgres|false'),
      ('public.zeus_selftest_stoppad_omplanering_367()', 'e445ad5cccfae1d81d1728d44c04a505', '{postgres=X/postgres}|postgres|false'))
      x(fn, fore, acl) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore then
      raise exception '424: okänd källa för % (md5 %). Ingenting ändrat.', r.fn, coalesce(v, 'saknas');
    end if;
    if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
               || coalesce(array_to_string(p.proconfig, ','), '')
          from pg_proc p where p.oid = to_regprocedure(r.fn))
       is distinct from r.acl || '|search_path=public' then
      raise exception '424: oväntad ägare, ACL, security eller search_path för %. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  v := md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_borttagning_407()')));
  if v is distinct from '792c52be14852f176c65d49c635d371d'
     or (select coalesce(p.proacl::text, '') || '|' || p.prosecdef::text || '|' || coalesce(array_to_string(p.proconfig, ','), '')
           from pg_proc p where p.oid = 'public.zeus_selftest_borttagning_407()'::regprocedure)
        is distinct from '{postgres=X/postgres,service_role=X/postgres}|true|search_path=public, pg_temp' then
    raise exception '424: okänd källa, ACL eller security för zeus_selftest_borttagning_407() (md5 %). Ingenting ändrat.', coalesce(v, 'saknas');
  end if;
  if to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regclass('public.zeus_stoppvakt') is null then
    raise exception '424 kräver zeus_arende_uppdatera (253) och zeus_stoppvakt (197/261). Ingenting ändrat.';
  end if;
  v := md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_flode_224()')));
  if v is distinct from '681006b0c981aa70e9f887d9a30d2126' then
    raise exception '424: okänd källa för zeus_selftest_flode_224() (md5 %). Ingenting ändrat.', coalesce(v, 'saknas');
  end if;
  if (select coalesce(p.proacl::text, '') || '|' || pg_get_userbyid(p.proowner) || '|' || p.prosecdef::text || '|'
             || coalesce(array_to_string(p.proconfig, ','), '')
        from pg_proc p where p.oid = 'public.zeus_selftest_flode_224()'::regprocedure)
     is distinct from '{postgres=X/postgres}|postgres|false|search_path=public' then
    raise exception '424: oväntad ägare, ACL, security eller search_path för zeus_selftest_flode_224(). Ingenting ändrat.';
  end if;
  if not exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass
                   and t.tgname = 'zeus_byggorder_folj_uppdrag' and t.tgenabled = 'O')
     or not exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass
                      and t.tgname = 'zeus_uppdrag_forsok_guard' and t.tgenabled = 'O') then
    raise exception '424 kräver triggrarna zeus_byggorder_folj_uppdrag (188) och zeus_uppdrag_forsok_guard (042). Ingenting ändrat.';
  end if;
  foreach v in array array['public.zeus_tekniskt_stopp_skal_424(text)', 'public.zeus_tekniskt_stopp_kandidater_424()',
      'public.zeus_tekniskt_stopp_hantera_424(uuid,text)', 'public.zeus_felko_tekniskt_stopp_424()',
      'public.zeus_tekniskt_stopp_ar_424(text)',
      'public.zeus_tekniskt_stopp_svep_424()'] loop
    if to_regprocedure(v) is not null then
      raise exception '424: % finns redan. Ingenting ändrat.', v;
    end if;
  end loop;
  if exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass
               and t.tgname = 'zeus_z_felko_tekniskt_stopp_424') then
    raise exception '424: triggern finns redan. Ingenting ändrat.';
  end if;
end $kontroll424$;

-- ================================================================ 1. skälet
-- Byggarens skäl ur felet: texten efter "ordern går inte att bygga:" (molnets prefix "Bygget stoppades: byggaren
-- stoppade: " bort), så att skälet står först i utfallet. Utan den markören hela felet. Högst 1800 tecken.
create function public.zeus_tekniskt_stopp_skal_424(p_fel text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select left(btrim(case when position('ordern går inte att bygga:' in lower(coalesce(p_fel, ''))) > 0
                         then substr(p_fel, position('ordern går inte att bygga:' in lower(p_fel))
                                            + length('ordern går inte att bygga:'))
                         else coalesce(p_fel, '') end), 1800)
$$;
revoke all on function public.zeus_tekniskt_stopp_skal_424(text) from public, anon, authenticated, service_role;

-- ================================================================ 2. urvalet och hanteringen
-- Byggarens stopp: felklassen blockerad, eller felet börjar med molnets text för byggarens stopp (också när skälet
-- innehåller ord som ger en annan felklass, som "byggjournalen", "Skyddsregeln", "max_tokens" eller "Förbedömningen").
create function public.zeus_tekniskt_stopp_ar_424(p_fel text)
returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(zeus_felsignatur(p_fel) = 'blockerad'
                  or p_fel like 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga%'
                  or p_fel like 'byggaren stoppade: ordern går inte att bygga%', false)
$$;
revoke all on function public.zeus_tekniskt_stopp_ar_424(text) from public, anon, authenticated, service_role;

-- Uppdrag i felkön som 424 ska hantera: byggorderuppdrag, failed och i felkön, byggarens stopp, inget 419-krav, och
-- uppdragets senaste order står planerad i en godkänd plan. Läser bara.
create function public.zeus_tekniskt_stopp_kandidater_424()
returns setof uuid language sql stable security definer set search_path = public, pg_temp as $$
  select t.id
    from agent_tasks t
    join lateral (select o.id, o.status, o.plan_id from zeus_byggorder o where o.task_id = t.id
                   order by o.created_at desc limit 1) o on true
    join zeus_byggplaner pl on pl.id = o.plan_id
   where t.status = 'failed' and t.i_felko and t.projekt_typ = 'bygg'
     and zeus_tekniskt_stopp_ar_424(t.error)
     and o.status = 'planerad' and pl.status = 'godkand'
     and zeus_felko_krav_419(t.id) is null
   order by t.felko_at nulls last, t.id
$$;
revoke all on function public.zeus_tekniskt_stopp_kandidater_424() from public, anon, authenticated, service_role;

-- Returnerar 'stoppad' när ordern stoppades och uppdraget lämnade felkön, annars null (inget att göra).
create function public.zeus_tekniskt_stopp_hantera_424(p_task uuid, p_via text default 'trigger')
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare
  t agent_tasks;
  o zeus_byggorder;
  v_skal text;
  v_flagga text := coalesce(current_setting('zeus.uppdrag_fn', true), '');
  n int;
  v_avf int := 0;
  v_arenden int := 0;
  v_fragor int := 0;
  m int;
  sv record;
begin
  select * into t from agent_tasks where id = p_task;
  if t.id is null or t.status is distinct from 'failed' or not coalesce(t.i_felko, false)
     or coalesce(t.projekt_typ, '') <> 'bygg' then
    return null;
  end if;
  -- Bara byggarens stopp: ordern går inte att bygga som den står. Andra felklasser har egna vägar.
  if not zeus_tekniskt_stopp_ar_424(t.error) then
    return null;
  end if;
  -- 419: saknade filer i repot. Där gäller omkörningen när filerna finns på main; ordern ändras inte.
  if zeus_felko_krav_419(t.id) is not null then
    return null;
  end if;
  select * into o from zeus_byggorder where task_id = t.id order by created_at desc limit 1;
  if o.id is null or o.status <> 'planerad'
     or not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
    return null;
  end if;
  v_skal := zeus_tekniskt_stopp_skal_424(t.error);
  -- a. Ordern stoppas med byggarens skäl först i utfallet.
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder
     set status = 'stoppad', uppdaterad_at = now(),
         utfall = left('Byggaren stoppade (424): ' || v_skal, 2000)
   where id = o.id and status = 'planerad';
  get diagnostics n = row_count;
  perform set_config('zeus.byggorder_fn', '', true);
  if n <> 1 then
    return null;
  end if;
  -- b. Uppdraget lämnar felkön: en omkörning löser det inte, och delen planeras om (367).
  perform set_config('zeus.uppdrag_fn', '1', true);
  update agent_tasks
     set status = 'cancelled', i_felko = false,
         felko_orsak = left(coalesce(felko_orsak, '') || ' Avfärdad av Zeus: byggaren stoppade för att ordern inte går '
                            || 'att bygga som den står; ordern är stoppad och delen planeras om (424). Uppdraget körs '
                            || 'inte igen.', 2000)
   where id = t.id and i_felko and status = 'failed';
  get diagnostics v_avf = row_count;
  perform set_config('zeus.uppdrag_fn', v_flagga, true);
  -- c. Stoppvaktens ärende för uppdraget i felkön (261/269) och dess väntande frågor gäller inte längre: ärendet blir
  --    löst och frågorna inaktuella (som 365 och 339:s svep). Bara när inget annat uppdrag i ärendet står kvar i felkön.
  --    Ett fel här stoppar inte stoppet; det loggas, och stoppvakten stänger frågan själv när uppdraget lämnat felkön.
  for sv in select s.arende_id, s.agarbeslut_id from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = t.id loop
    begin
      if sv.arende_id is not null
         and exists (select 1 from zeus_arende a where a.id = sv.arende_id and a.status in ('oppen', 'pagar'))
         and not exists (select 1 from zeus_stoppvakt s2 join agent_tasks x on x.id = s2.task_id
                          where s2.arende_id = sv.arende_id and s2.task_id <> t.id and x.status = 'failed' and x.i_felko) then
        perform zeus_arende_uppdatera(sv.arende_id, 'lost',
          'Byggaren stoppade för att ordern inte går att bygga som den står; ordern är stoppad och delen planeras om (424).',
          'Inget kvar här: 367 planerar om delen, och ägaren godkänner den nya planen.');
        v_arenden := v_arenden + 1;
      end if;
      update zeus_agarbeslut
         set status = 'inaktuell', verkstalld_at = now(),
             resultat = left('Uppdraget lämnade felkön (424): byggaren stoppade för att ordern inte går att bygga som den '
                             || 'står, ordern är stoppad och delen planeras om. Frågan gäller inte längre.', 2000)
       where status = 'vantar'
         and ((sv.arende_id is not null and bunt = 'utredning269:' || sv.arende_id::text
               and not exists (select 1 from zeus_arende a where a.id = sv.arende_id and a.status in ('oppen', 'pagar')))
              or id = sv.agarbeslut_id);
      get diagnostics m = row_count;
      v_fragor := v_fragor + m;
    exception when others then
      insert into agent_events (task_id, event_type, data)
      values (t.id, 'tekniskt_stopp424_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'kod', sqlstate, 'del', 'arende',
              'arende', sv.arende_id));
    end;
  end loop;
  -- d. Händelserna. felko_avfarda bara när uppdraget faktiskt lämnade felkön.
  insert into agent_events (task_id, event_type, data) values
    (t.id, 'byggorder_tekniskt_stopp_424', jsonb_build_object(
       'order', o.id, 'project_id', o.project_id, 'plan_id', o.plan_id, 'del_nr', o.del_nr, 'forsok', o.forsok,
       'felsignatur', zeus_felsignatur(t.error), 'felko_at', t.felko_at, 'via', left(coalesce(p_via, 'trigger'), 40),
       'uppdrag_avfardat', v_avf = 1, 'arenden_losta', v_arenden, 'fragor_inaktuella', v_fragor,
       'skal', left(v_skal, 1000)));
  if v_avf = 1 then
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'zeus', 'orsak', 'tekniskt_stopp', 'via', '424', 'order', o.id));
  end if;
  return 'stoppad';
end $$;
revoke all on function public.zeus_tekniskt_stopp_hantera_424(uuid, text) from public, anon, authenticated, service_role;

-- ================================================================ 3. triggern
create function public.zeus_felko_tekniskt_stopp_424()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  begin
    perform zeus_tekniskt_stopp_hantera_424(new.id, 'trigger');
  exception when others then
    -- Statusen stoppas aldrig; svepet (zeus_tekniskt_stopp_svep_424) tar uppdraget.
    begin
      insert into agent_events (task_id, event_type, data)
      values (new.id, 'tekniskt_stopp424_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'kod', sqlstate, 'del', 'trigger'));
    exception when others then null;
    end;
  end;
  return null;
end $$;
revoke all on function public.zeus_felko_tekniskt_stopp_424() from public, anon, authenticated, service_role;

-- Efter zeus_byggorder_folj_uppdrag (ordern är då planerad) och zeus_z_felko_granskningshinder_365 i namnordning. Urvalet
-- prövas i hanteringen (security definer), inte i WHEN: villkoret körs med rollen som skriver statusen.
create trigger zeus_z_felko_tekniskt_stopp_424 after update on public.agent_tasks
  for each row when (new.i_felko and not coalesce(old.i_felko, false) and new.status = 'failed'
                     and new.projekt_typ = 'bygg')
  execute function public.zeus_felko_tekniskt_stopp_424();

-- ================================================================ 4. svepet (engångsdelen och efter ett triggerfel)
create function public.zeus_tekniskt_stopp_svep_424()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n int := 0;
begin
  for r in select k as id from zeus_tekniskt_stopp_kandidater_424() k limit 50 loop
    begin
      if zeus_tekniskt_stopp_hantera_424(r.id, 'svep') is not null then
        n := n + 1;
      end if;
    exception when others then
      begin
        insert into agent_events (task_id, event_type, data)
        values (r.id, 'tekniskt_stopp424_fel', jsonb_build_object('fel', left(sqlerrm, 300), 'kod', sqlstate, 'del', 'svep'));
      exception when others then null;
      end;
    end;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_tekniskt_stopp_svep_424() from public, anon, authenticated, service_role;

-- ================================================================ 5. inget 339-försök för en order som 424 stoppade
do $forsok424$
declare
  f constant regprocedure := 'public.zeus_stopp_forsok_hinder_339(uuid)'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$  if o.id is null or o.status <> 'stoppad' then
    return 'Ordern är inte stoppad.';
  end if;
$g$;
  s_ny constant text := $n$  if o.id is null or o.status <> 'stoppad' then
    return 'Ordern är inte stoppad.';
  end if;
  -- 424: byggaren stoppade för att ordern inte går att bygga som den står. En annan modell bygger samma order.
  if exists (select 1 from agent_events e where e.event_type = 'byggorder_tekniskt_stopp_424'
               and e.data ->> 'order' = o.id::text) then
    return 'Ordern går inte att bygga som den står (byggarens stopp, 424); en annan modell bygger samma order, så delen planeras om.';
  end if;
$n$;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1 then
    raise exception '424: 339:s kontroll av stoppad order finns inte exakt en gång';
  end if;
  execute replace(fore, s_gammal, s_ny);
  if md5(pg_get_functiondef(f)) is distinct from '45c85692a9d54129cf3a670482708066' then
    raise exception '424: oväntad zeus_stopp_forsok_hinder_339 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $forsok424$;

-- ================================================================ 6. 224:s självtest prövar 424:s utfall för byggarens stopp
do $flode424$
declare
  f constant regprocedure := 'public.zeus_selftest_flode_224()'::regprocedure;
  fore text := pg_get_functiondef(f);
  s_gammal constant text := $g$    res := res || (case when not (select status = 'failed' and i_felko from agent_tasks where id = tk1)
                          or exists (select 1 from agent_events where task_id = tk1 and event_type = 'sjalv_omforsok')
                          or zeus_sjalv_fel(stopp) or zeus_modell_fel(stopp)
                        then 'stoppet kördes igen av Zeus själv eller lämnade felkön'
                        when not zeus_byggorder_vilar(o1) then 'stoppet räknades inte som vilande'
                        else 'ok' end);
$g$;
  s_ny constant text := $n$    -- 424: byggarens stopp utan 419-krav stoppar ordern och tar uppdraget ur felkön; delen planeras om (367).
    res := res || (case when exists (select 1 from agent_events where task_id = tk1 and event_type = 'sjalv_omforsok')
                          or zeus_sjalv_fel(stopp) or zeus_modell_fel(stopp)
                        then 'stoppet kördes igen av Zeus själv'
                        when not coalesce((select o.status = 'stoppad' and t.status = 'cancelled' and not t.i_felko
                                             from zeus_byggorder o join agent_tasks t on t.id = o.task_id where o.id = o1), false)
                          or not exists (select 1 from agent_events where task_id = tk1
                                           and event_type = 'byggorder_tekniskt_stopp_424')
                        then 'stoppet stoppade inte ordern för omplanering (424)'
                        else 'ok' end);
$n$;
  t_gammal constant text := $g$'vilande: byggarens stopp körs inte igen av Zeus och ordern vilar'$g$;
  t_ny constant text := $n$'vilande: byggarens stopp körs inte igen av Zeus; ordern stoppas för omplanering (424)'$n$;
  v text;
begin
  if (length(fore) - length(replace(fore, s_gammal, ''))) / length(s_gammal) <> 1
     or (length(fore) - length(replace(fore, t_gammal, ''))) / length(t_gammal) <> 1 then
    raise exception '424: 224:s prov av byggarens stopp finns inte exakt en gång';
  end if;
  v := replace(replace(fore, s_gammal, s_ny), t_gammal, t_ny);
  execute v;
  if md5(pg_get_functiondef(f)) is distinct from '4cf0d513b4b615c442172ffee9cb4d80' then
    raise exception '424: oväntad zeus_selftest_flode_224 efter ändring (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $flode424$;

-- ================================================================ 7. två självtester som använde byggarens stopp som fixtur
-- zeus_selftest_modellval_uppgift (del 4: ingen modell byts när ordern inte går att bygga) godtar nu att uppdraget gick
-- via felkön till 424:s omplanering. zeus_selftest_rokprov_inlamning_365 (del 8: ett äkta fel utan granskningshinder
-- avfärdas inte av 365) använder ett äkta fel som inte är byggarens stopp, så att 424 inte avfärdar det.
do $sjalvtest424$
declare
  r record;
  fore text;
begin
  for r in select * from (values
      ('public.zeus_selftest_modellval_uppgift()', $g1$    elsif not (select i_felko from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön';
$g1$, $n1$    elsif not (select i_felko or (status = 'cancelled'
                                  and exists (select 1 from agent_events e where e.task_id = tk and e.event_type = 'task_to_felko')
                                  and exists (select 1 from agent_events e where e.task_id = tk
                                                and e.event_type = 'byggorder_tekniskt_stopp_424'))
                 from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön och stoppades inte för omplanering (424)';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön (424: ordern stoppas för omplanering)';
$n1$, '41c45cd5fcd449af660028cdf9e9b305'),
      ('public.zeus_selftest_rokprov_inlamning_365()', $g2$  akta constant text := 'Bygget stoppades: ordern går inte att bygga (självtest 365)';
$g2$, $n2$  akta constant text := 'Bygget stoppades: byggaren ändrade inga filer (självtest 365)';  -- 424: inte byggarens stopp
$n2$, '438cc695fcd8de1c22a4361de9ead706'))
      x(fn, gammal, ny, efter) loop
    fore := pg_get_functiondef(to_regprocedure(r.fn));
    if (length(fore) - length(replace(fore, r.gammal, ''))) / length(r.gammal) <> 1 then
      raise exception '424: texten i % finns inte exakt en gång', r.fn;
    end if;
    execute replace(fore, r.gammal, r.ny);
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '424: oväntad % efter ändring (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $sjalvtest424$;

-- ================================================================ 8. dygnsspärren och stoppvakten
-- zeus_nasta_plan_hinder: 424:s undantag från dygnsspärren i 367:s eget anrop, en gång per stopphändelse.
-- zeus_stoppvakt (cron zeus-stoppvakt var tionde minut): 424:s svep före 339:s.
do $hinder424$
declare
  r record;
  fore text;
begin
  for r in select * from (values
      ('public.zeus_nasta_plan_hinder(uuid)', $g1$  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id)) then
    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';
$g1$, $n1$  -- 424: en order som byggaren stoppade (byggorder_tekniskt_stopp_424) planeras om direkt i 367:s eget anrop, utan
  -- dygnsspärren, en gång per stopphändelse: när 367 har lagt omplaneringsuppdraget för ordern efter händelsen
  -- (stopp367_omplanering) gäller spärren igen. Ett nytt stopp kräver en ny order, alltså att ägaren godkänt en ny plan.
  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.created_at > now() - interval '24 hours' and not zeus_plan_formatfel_356(t.id))
     and not (coalesce(current_setting('zeus.omplanering_367', true), '') = p_projekt::text
              and exists (select 1 from agent_events e
                            join zeus_byggorder o on o.id::text = e.data ->> 'order'
                           where e.event_type = 'byggorder_tekniskt_stopp_424' and o.project_id = p_projekt
                             and o.status = 'stoppad'
                             and o.id = any(coalesce(zeus_stopp_omplanera_ordrar_367(p_projekt), '{}'::uuid[]))
                             and not exists (select 1 from agent_events x where x.event_type = 'stopp367_omplanering'
                                               and x.data -> 'ordrar' ? o.id::text and x.id > e.id))) then
    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';
$n1$, 'e12dcd94d2f84d4fdb13c8cef348a8ec'),
      ('public.zeus_stoppvakt()', $g2$  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
$g2$, $n2$  -- 424: byggarens stopp utan 419-krav som triggern inte hann hantera (ett fel i triggern) stoppas här, före 339:s och
  -- 367:s svep, så att delen planeras om i samma varv. Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_tekniskt_stopp_svep_424();
  exception when others then
    insert into agent_events (event_type, data) values ('tekniskt_stopp424_fel', jsonb_build_object('del', 'stoppvakt', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
$n2$, 'cd973731b8a5c8764e331cbdbd6d86c9'))
      x(fn, gammal, ny, efter) loop
    fore := pg_get_functiondef(to_regprocedure(r.fn));
    if (length(fore) - length(replace(fore, r.gammal, ''))) / length(r.gammal) <> 1 then
      raise exception '424: texten i % finns inte exakt en gång', r.fn;
    end if;
    execute replace(fore, r.gammal, r.ny);
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '424: oväntad % efter ändring (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $hinder424$;

-- ================================================================ 9. vaktkedjan: självtester som bär källornas md5
-- 343:s självtest vaktar md5 för zeus_nasta_plan_hinder och zeus_stoppvakt, 355:s vaktar 343:s, 367:s vaktar
-- hindret, 343:s och 355:s, och 407:s vaktar md5(prosrc) för zeus_stoppvakt (c601626a… -> a430df33…). Varje gammal md5
-- byts mot den nya, i den ordningen; inget annat i självtesterna ändras.
do $vakt424$
declare
  r record;
  p record;
  fore text;
  ny text;
begin
  for r in select * from (values
      (1, 'public.zeus_selftest_rokprov_343()', '72cb5860ebe3c187bb8b777443a454f5'),
      (2, 'public.zeus_selftest_platstak_355()', '6ee4e2baddc4dcc7a425d0b94139f40d'),
      (3, 'public.zeus_selftest_stoppad_omplanering_367()', 'e4186ae216070cc06242686f42309530'),
      (4, 'public.zeus_selftest_borttagning_407()', 'eb6786d316fc6883aed4fbbb92d06607')) x(nr, fn, efter) order by 1 loop
    fore := pg_get_functiondef(to_regprocedure(r.fn));
    ny := fore;
    for p in select * from (values
        ('3d187ee74c1fbe2d0ff2c0ddff64fbd4', 'e12dcd94d2f84d4fdb13c8cef348a8ec'), ('492b9bacf373aa68572c578bcef9072b', 'cd973731b8a5c8764e331cbdbd6d86c9'),
        ('b2f974fb91ed95bdbf7235b6039c2756', '72cb5860ebe3c187bb8b777443a454f5'), ('42a0890641bf131fe8c44dc256a8213f', '6ee4e2baddc4dcc7a425d0b94139f40d'),
        ('c601626ac1d52d469d89fe53012044b4', 'a430df336581ce807c173f3c318d1e70')) y(g, n) loop
      ny := replace(ny, p.g, p.n);
    end loop;
    if ny = fore then
      raise exception '424: % bär ingen av källornas md5', r.fn;
    end if;
    execute ny;
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '424: oväntad % efter ändring (md5 %)', r.fn, md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $vakt424$;

-- ================================================================ självtestet (läser bara schemat och urvalet; inga rader)
create function public.zeus_selftest_tekniskt_stopp_424()
returns table(test text, ok boolean, detalj text)
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  st record;
begin
  test := '1. källan';
  ok := md5(pg_get_functiondef('public.zeus_stopp_forsok_hinder_339(uuid)'::regprocedure)) = '45c85692a9d54129cf3a670482708066'
        and md5(pg_get_functiondef('public.zeus_selftest_flode_224()'::regprocedure)) = '4cf0d513b4b615c442172ffee9cb4d80'
        and md5(pg_get_functiondef('public.zeus_selftest_modellval_uppgift()'::regprocedure)) = '41c45cd5fcd449af660028cdf9e9b305'
        and md5(pg_get_functiondef('public.zeus_selftest_rokprov_inlamning_365()'::regprocedure)) = '438cc695fcd8de1c22a4361de9ead706'
        and md5(pg_get_functiondef('public.zeus_nasta_plan_hinder(uuid)'::regprocedure)) = 'e12dcd94d2f84d4fdb13c8cef348a8ec'
        and md5(pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure)) = 'cd973731b8a5c8764e331cbdbd6d86c9'
        and md5(pg_get_functiondef('public.zeus_selftest_rokprov_343()'::regprocedure)) = '72cb5860ebe3c187bb8b777443a454f5'
        and md5(pg_get_functiondef('public.zeus_selftest_platstak_355()'::regprocedure)) = '6ee4e2baddc4dcc7a425d0b94139f40d'
        and md5(pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure)) = 'e4186ae216070cc06242686f42309530'
        and md5(pg_get_functiondef('public.zeus_selftest_borttagning_407()'::regprocedure)) = 'eb6786d316fc6883aed4fbbb92d06607'
        and md5(pg_get_functiondef('public.zeus_byggorder_folj_uppdrag()'::regprocedure)) = 'd9e2eb97182576e1195de83bfb20be01';
  detalj := '339:s försökshinder har 424:s hinder, och 224:s, modellvalets och 365:s självtester har 424:s ändring; 188:s zeus_byggorder_folj_uppdrag är oförändrad';
  return next;

  test := '2. triggern';
  ok := exists (select 1 from pg_trigger t
                 where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_z_felko_tekniskt_stopp_424'
                   and t.tgenabled = 'O' and t.tgfoid = 'public.zeus_felko_tekniskt_stopp_424()'::regprocedure)
        and 'zeus_byggorder_folj_uppdrag' < 'zeus_z_felko_tekniskt_stopp_424'
        and 'zeus_z_felko_granskningshinder_365' < 'zeus_z_felko_tekniskt_stopp_424';
  detalj := 'uppdrag som går in i felkön hanteras efter 188:s och 365:s triggrar';
  return next;

  test := '3. felklassen och skälet';
  ok := zeus_tekniskt_stopp_skal_424('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: Provet förbjuder ändringen.')
          = 'Provet förbjuder ändringen.'
        and zeus_felsignatur('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: x') = 'blockerad'
        and zeus_tekniskt_stopp_ar_424('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: byggjournalen saknas')
        and zeus_tekniskt_stopp_ar_424('byggaren stoppade: ordern går inte att bygga: Skyddsregeln X')
        and not zeus_tekniskt_stopp_ar_424('CI är röd: npm test')
        and not zeus_tekniskt_stopp_ar_424(null)
        and zeus_felsignatur('CI är röd: npm test') <> 'blockerad'
        and zeus_felsignatur('Stoppad vid kostnadstak (5 kr)') <> 'blockerad';
  detalj := 'bara byggarens stopp för en order som inte går att bygga, och skälet står först';
  return next;

  test := '4. rättigheter';
  ok := not exists (
          select 1 from unnest(array['zeus_tekniskt_stopp_skal_424(text)', 'zeus_tekniskt_stopp_kandidater_424()',
                                     'zeus_tekniskt_stopp_hantera_424(uuid,text)', 'zeus_felko_tekniskt_stopp_424()',
                                     'zeus_tekniskt_stopp_svep_424()', 'zeus_selftest_tekniskt_stopp_424()',
                                     'zeus_tekniskt_stopp_ar_424(text)',
                                     'zeus_stopp_forsok_hinder_339(uuid)']) f
           cross join unnest(array['anon', 'authenticated', 'service_role']) r
           where has_function_privilege(r, to_regprocedure('public.' || f), 'execute'))
        and not exists (
          select 1 from pg_proc p where p.oid in ('public.zeus_tekniskt_stopp_kandidater_424()'::regprocedure,
                                                  'public.zeus_tekniskt_stopp_hantera_424(uuid,text)'::regprocedure,
                                                  'public.zeus_felko_tekniskt_stopp_424()'::regprocedure,
                                                  'public.zeus_tekniskt_stopp_svep_424()'::regprocedure)
             and (not p.prosecdef or coalesce(array_to_string(p.proconfig, ','), '') <> 'search_path=public, pg_temp'));
  detalj := 'ingen API-roll kör 424:s funktioner; search_path satt';
  return next;

  test := '5. 419 oförändrad';
  select count(*) filter (where s.ok is true) as gron, count(*) as alla into st from public.zeus_selftest_felko_omkorning_419() s;
  ok := st.alla = 6 and st.gron = 6;
  detalj := '419:s självtest ' || st.gron || '/' || st.alla || ' (saknade filer körs om vid ny main)';
  return next;

  test := '6. inget fastnat';
  ok := not exists (select 1 from zeus_tekniskt_stopp_kandidater_424());
  detalj := 'inget byggarstopp utan 419-krav står i felkön med en planerad order i en godkänd plan';
  return next;
end $$;
revoke all on function public.zeus_selftest_tekniskt_stopp_424() from public, anon, authenticated, service_role;

-- ================================================================ engångsdelen: redan fastnade ordrar
-- Idempotent: bara uppdrag som fortfarande uppfyller urvalet hanteras. Markören bär antalet och ordrarna.
do $engang424$
declare
  v_fore uuid[];
  n int;
begin
  select coalesce(array_agg(k), '{}'::uuid[]) into v_fore from zeus_tekniskt_stopp_kandidater_424() k;
  n := zeus_tekniskt_stopp_svep_424();
  insert into agent_events (event_type, data)
  values ('migration_424_installerad', jsonb_build_object('migration', '424', 'kandidater', to_jsonb(v_fore), 'stoppade', n));
end $engang424$;

-- ================================================================ kontroll efteråt
do $efter424$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_tekniskt_stopp_424() s;
  if st.alla <> 6 or st.gron <> 6 then
    raise exception '424: självtestet är inte 6/6 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter424$;
