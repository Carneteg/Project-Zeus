-- 342: molnsvepet och avslutet tar begäranslåset före budgetlåset, samma ordning som begäran och fyllningen.
-- [Rött i drift (R1-undantag): deadlock (40P01) i molnsvepet sedan 315. Planens steg 3b (Utredning 20 november 2026).
-- Ingen ny tabell, inga nya rättigheter, inga nya inställningar, inga data ändras. Drift-ja från Tobias bundet till
-- filens sha256 i DRIFT_JA.json (inte i den här ändringen).]
--
-- Läget i drift (zxxxmxrhvhxpvgqebqhb, bara SELECT, 2026-11-20):
--   * agent_events moln_begaran_fel med sqlstate 40P01 och efter = zeus_moln_svep: 152 gånger från 2026-11-16 12:22 UTC
--     (tre minuter efter att 315 gick i drift) till 2026-11-20 07:00 UTC. Ingen har efter = zeus_moln_klar, och ingen
--     kommer från triggern zeus_moln_uppdrag_vantar.
--   * cron.job_run_details: zeus-parallelbygge-fyll har fallit med "deadlock detected" (process väntar på advisory-lås
--     [..,0,92944186,1], "while locking tuple (0,1) in relation zeus_budget_globalt_las ... zeus_moln_begar_intern()"),
--     och zeus-moln-svep har fått statement timeout på budgetlåset.
--
-- Orsaken är två lås som tas i olika ordning:
--   A = pg_advisory_xact_lock(hashtext('zeus_moln_begar'))   (begäranslåset, 172/281)
--   B = zeus_budget_globalt_lasa()                           (radlåset på zeus_budget_globalt_las, 252)
--   * zeus_parallelbygge_fyll -> zeus_moln_begar_intern (281): A, sedan byggorderns rad, sedan B.
--   * zeus_moln_svep (315): B först ("global budget lock before run rows"), sedan zeus_moln_begar_intern: A.
--   * zeus_moln_klar (315): samma som svepet, B först och A sist.
--   Båda cron-jobben går varje minut. När fyllningen håller A och väntar på B medan svepet håller B och väntar på A
--   bryter Postgres den ena (40P01).
--
-- 342 ändrar två funktioner (samma signatur, ägare, ACL, säkerhet, volatilitet och search_path), en sats i var:
--   1. zeus_moln_svep (315; md5 98769411 i drift): första satsen tar A, före B.
--   2. zeus_moln_klar (315; md5 6516c356 i drift): första satsen tar A, före B.
--   Advisory-låset är återinträdande i samma transaktion: zeus_moln_begar_intern får det direkt när svepet eller
--   avslutet redan håller det. Ordningen är därmed A före B i svepet, avslutet, begäran och fyllningen. Allt annat i
--   de två funktionerna är driftens text, rad för rad.
-- Inte ändrat: zeus_moln_begar_intern (281), zeus_moln_begar_bygge_intern (252), zeus_parallelbygge_fyll (212),
-- zeus_moln_begar, zeus_moln_start, zeus_budget_globalt_lasa, triggern zeus_moln_uppdrag_vantar och cron-jobben.
-- Kvar att veta (inte ändrat här): en transaktion som redan håller B och sedan gör ett uppdrag väntande når A genom
-- triggern zeus_moln_uppdrag_vantar (B före A). Ingen sådan händelse finns i drift (se ovan), och triggern fångar felet.
--
-- Källkontroll före allt: zeus_moln_svep och zeus_moln_klar har driftens md5(pg_get_functiondef) (lästa med SELECT i
-- drift 2026-11-20, lika med 315 i en PG16-kedja) eller redan 342:s, med driftens ägare, ACL, säkerhet, volatilitet och
-- search_path; ett befintligt 342-självtest har 342:s källa. Annars stannar migrationen innan något ändras. En andra
-- körning ändrar ingenting.
-- Självtest: zeus_selftest_moln_lasordning_342() (5 delar, rullas tillbaka, ingen API-roll, inga antaganden om tomma
-- tabeller; nattpasset tar det med via zeus_natt.catalog()). Efterkontrollen kör det.
-- Prov: tests/db/moln_lasordning_342.sh (i tests/db/selftest.sh; två samtidiga sessioner) och
-- tests/test_migration_342.py.
-- Återställning: supabase/rollback/342_moln_lasordning.sql (driftens två kroppar ordagrant, självtestet bort; inga
-- data ändras).
-- Driftordning: kräver 212, 252, 281 och 315 (i drift). Oberoende av 335, 339, 340 och 341 (de rör inte molnets
-- begäran, svep eller avslut).
-- Kör: select * from zeus_selftest_moln_lasordning_342();

-- ================================================================ 1. källkontroll (före allt; inget ändras vid ett stopp)
do $kalla342$
declare
  f record;
  d text;
begin
  if to_regprocedure('public.zeus_moln_begar_intern()') is null or to_regprocedure('public.zeus_moln_begar_bygge_intern()') is null
     or to_regprocedure('public.zeus_parallelbygge_fyll()') is null or to_regprocedure('public.zeus_budget_globalt_lasa()') is null
     or to_regclass('public.zeus_budget_globalt_las') is null then
    raise exception 'zeus_spärr: 342 kräver 212, 252, 281 och 315; ingenting ändrat';
  end if;
  for f in select * from (values
      ('zeus_moln_svep()', '987694119de954cbb36d5d2c85ee080c', 'c7b3e23f3489abbad28bf35d62ab81c5', '{postgres=X/postgres}'),
      ('zeus_moln_klar(uuid,text,integer,text)', '6516c3561f317e3d20f8a76244dc3d15', 'ebbf8deb2dd364560c746608b8f777db', '{postgres=X/postgres,service_role=X/postgres}')
    ) v(sig, drift, egen, acl)
  loop
    if to_regprocedure('public.' || f.sig) is null then
      raise exception 'zeus_spärr: 342: % saknas; ingenting ändrat', f.sig;
    end if;
    select md5(pg_get_functiondef(p.oid)) into d from pg_proc p where p.oid = to_regprocedure('public.' || f.sig);
    if d is distinct from f.drift and d is distinct from f.egen then
      raise exception 'zeus_spärr: 342: okänd källa för % (md5 %); ingenting ändrat', f.sig, d;
    end if;
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = f.acl and p.prosecdef
                     and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: 342: oväntad ägare, ACL, security, volatilitet eller search_path för %; ingenting ändrat', f.sig;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_moln_lasordning_342()') is not null
     and (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_moln_lasordning_342()'))
         is distinct from '91704c02e50eea9c1369baae588cbfce' then
    raise exception 'zeus_spärr: 342: okänd källa för zeus_selftest_moln_lasordning_342(); ingenting ändrat';
  end if;
end $kalla342$;

-- ================================================================ 2. zeus_moln_svep (315 med 342:s första sats)
-- md5 987694119de954cbb36d5d2c85ee080c -> c7b3e23f3489abbad28bf35d62ab81c5. Ägare, ACL och search_path bevaras av create or replace.
CREATE OR REPLACE FUNCTION public.zeus_moln_svep()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  -- 342: begäranslåset (A) före budgetlåset (B), samma ordning som zeus_moln_begar_intern (281) och
  -- zeus_parallelbygge_fyll. 315 tog B först och A sist (i zeus_moln_begar_intern), vilket gav deadlock mot fyllningen.
  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));
  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows.
  perform set_config('zeus.moln_korning_fn', '1', true);
  -- Startad längre än tidsgränsen plus 5 minuter: GitHub har stoppat jobbet. Kostnaden bokförs på
  -- tidsgränsen, och uppdraget som molnet hade tagit går den vanliga felvägen i 042 (omförsök eller
  -- felkön). recover_interrupted_tasks tar det aldrig, eftersom zeus-cloud alltid har samma worker-id.
  for h in
    update zeus_moln_korningar k
       set status = 'avbruten', klar_at = now(), sekunder = zeus_moln_korning_timeout_min(k.id) * 60, ore_per_minut = v_ore,
           kostnad_sek = zeus_moln_korning_timeout_min(k.id) * v_ore / 100.0,
           -- Hann körningen inte claima uppdraget kan det begäras igen med samma försök.
           orsak = case when exists (select 1 from agent_tasks t where t.id = k.task_id
                                        and t.status in ('claimed', 'running') and t.claimed_by is not distinct from v_moln)
                        then 'hangd' else 'hangd_fore_claim' end
     where status = 'startad' and startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id) + 5)
    returning id, task_id, zeus_moln_korning_timeout_min(id) as tmin
  loop
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = 'timeout: molnkörningen stoppades vid tidsgränsen (' || h.tmin || ' min)'
     where id = h.task_id and status in ('claimed', 'running') and claimed_by is not distinct from v_moln;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (h.task_id, v_moln, 'moln_hangd', jsonb_build_object('korning_id', h.id));
  end loop;
  -- Begärd men aldrig startad inom 15 minuter: ingen runner kördes, ingen kostnad.
  update zeus_moln_korningar
     set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = v_ore, kostnad_sek = 0,
         orsak = 'start_uteblev'
   where status = 'begard' and begard_at < now() - interval '15 minutes';
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Bästa möjliga, som i zeus_moln_klar: ett fel i nästa begäran får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (event_type, data)
    values ('moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_svep'));
  end;
  -- 262: underlagskön (237) startar provisioneringen här, varje minut, i stället för bara GitHubs schema. Bästa
  -- möjliga: ett fel i starten får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_underlag_start('svep');
  exception when others then
    insert into agent_events (event_type, data)
    values ('underlag_start_fel', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
end $function$;
-- Samma rättigheter som 315 (bara ägaren; cron kör svepet); ACL:en är oförändrad (efterkontrollen prövar den).
revoke all on function public.zeus_moln_svep() from public, anon, authenticated, service_role;

-- ================================================================ 3. zeus_moln_klar (315 med 342:s första sats)
-- md5 6516c3561f317e3d20f8a76244dc3d15 -> ebbf8deb2dd364560c746608b8f777db. Ägare, ACL och search_path bevaras av create or replace.
CREATE OR REPLACE FUNCTION public.zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder integer, p_orsak text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  k zeus_moln_korningar;
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
begin
  -- 342: begäranslåset (A) före budgetlåset (B), samma ordning som zeus_moln_begar_intern (281) och
  -- zeus_parallelbygge_fyll. 315 tog B först och A sist (i zeus_moln_begar_intern), vilket gav deadlock mot fyllningen.
  perform pg_advisory_xact_lock(hashtext('zeus_moln_begar'));
  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows.
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet avslutar en molnkörning';
  end if;
  if p_utfall not in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: okänt utfall';
  end if;
  if p_sekunder is null or p_sekunder < 0 or p_sekunder > 86400 then
    raise exception 'zeus_spärr: ogiltig tid';
  end if;
  if p_orsak is not null and p_orsak !~ '^[a-z0-9_:]{1,80}$' then
    raise exception 'zeus_spärr: orsaken ska vara en fast kod, aldrig en logg';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then
    raise exception 'zeus_spärr: okänd molnkörning';
  end if;
  if k.status = p_utfall then
    return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
  end if;
  if k.status <> 'startad' then
    raise exception 'zeus_spärr: molnkörningen är %', k.status;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar
     set status = p_utfall, klar_at = now(), sekunder = p_sekunder, ore_per_minut = v_ore,
         kostnad_sek = ceil(p_sekunder / 60.0) * v_ore / 100.0, orsak = p_orsak
   where id = p_korning
  returning * into k;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Nästa begäran är bästa möjliga: ett fel där (till exempel i dispatch) får aldrig rulla tillbaka avslutet.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_klar'));
  end;
  return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
end $function$;
-- Samma rättigheter som 315 (utöver ägaren bara service_role); ACL:en är oförändrad (efterkontrollen prövar den).
revoke all on function public.zeus_moln_klar(uuid, text, integer, text) from public, anon, authenticated;

-- ================================================================ 4. självtest
create or replace function public.zeus_selftest_moln_lasordning_342()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  rubriker text[] := array[
    '1. källorna: svepet och avslutet har driftens ägare, rättigheter, säkerhet och search_path',
    '2. svepet: första satsen tar begäranslåset (A), nästa budgetlåset (B), och begäran kommer efter båda',
    '3. avslutet: första satsen tar begäranslåset (A), nästa budgetlåset (B), och begäran kommer efter båda',
    '4. begäran och fyllningen: begäran tar A före B och före byggorderns rad, fyllningen tar inte B själv, och ingen annan funktion begär efter B utan A först',
    '5. svepet tar A självt: med begäran avstängd håller sessionen begäranslåset efter svepet'];
  m text[] := array_fill(null::text, array[5]);
  -- Låsen som de står i källan (utan kommentarer).
  la constant text := 'pg_advisory_xact_lock(hashtext(''zeus_moln_begar''))';
  lb constant text := 'zeus_budget_globalt_lasa()';
  -- Funktionens första två satser: A, sedan B.
  forst constant text := '^begin\s+perform pg_advisory_xact_lock\(hashtext\(''zeus_moln_begar''\)\);\s+perform (public\.)?zeus_budget_globalt_lasa\(\);';
  v_nyckel bigint := hashtext('zeus_moln_begar')::bigint;
  s text;
  pa int;
  pb int;
  pc int;
  del int;
  po int;
  r record;
  v_fore boolean;
  v_efter boolean;
begin
  -- 1. Bara läsning.
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_moln_svep()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}' and p.prosecdef
                   and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
    m[1] := 'zeus_moln_svep har fel ägare, rättigheter, säkerhet, volatilitet eller search_path';
  elsif not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_moln_klar(uuid,text,integer,text)')
                      and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                      and p.prosecdef and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
    m[1] := 'zeus_moln_klar har fel ägare, rättigheter, säkerhet, volatilitet eller search_path';
  end if;

  -- 2 och 3. Bara läsning: källan utan kommentarer.
  for r in select * from (values (2, 'public.zeus_moln_svep()'), (3, 'public.zeus_moln_klar(uuid,text,integer,text)')) v(del, sig)
  loop
    select regexp_replace(p.prosrc, '-{2}[^\n]*', '', 'g') into s from pg_proc p where p.oid = to_regprocedure(r.sig);
    if s is null then
      m[r.del] := r.sig || ' saknas';
    else
      pa := position(la in s); pb := position(lb in s); pc := position('zeus_moln_begar_intern()' in s);
      if pa = 0 then
        m[r.del] := 'begäranslåset (A) tas inte';
      elsif pb = 0 or pb < pa then
        m[r.del] := 'budgetlåset (B) tas före begäranslåset (A)';
      elsif substring(s from '\mbegin\M.*') !~ forst then
        m[r.del] := 'A och B är inte funktionens två första satser';
      elsif pc = 0 or pc < pb then
        m[r.del] := 'begäran kommer inte efter båda låsen';
      end if;
    end if;
  end loop;

  -- 4. Bara läsning.
  select regexp_replace(p.prosrc, '-{2}[^\n]*', '', 'g') into s from pg_proc p where p.oid = to_regprocedure('public.zeus_moln_begar_intern()');
  pa := position(la in s); pb := position(lb in s); pc := position('zeus_moln_begar_bygge_intern()' in s);
  po := position('for update' in lower(s));
  if s is null then
    m[4] := 'zeus_moln_begar_intern saknas';
  elsif pa = 0 or (pb > 0 and pb < pa) then
    m[4] := 'begäran tar budgetlåset (B) före begäranslåset (A)';
  elsif (pc > 0 and pc < pa) or (po > 0 and po < pa) then
    m[4] := 'begäran låser byggorderns rad eller en annan rad före begäranslåset (A)';
  end if;
  if m[4] is null then
    select regexp_replace(p.prosrc, '-{2}[^\n]*', '', 'g') into s from pg_proc p where p.oid = to_regprocedure('public.zeus_parallelbygge_fyll()');
    if s is null or position('zeus_moln_begar_intern()' in s) = 0 then
      m[4] := 'fyllningen begär inte genom zeus_moln_begar_intern';
    elsif position(lb in s) > 0 then
      m[4] := 'fyllningen tar budgetlåset (B) själv, före begäran';
    end if;
  end if;
  if m[4] is null then
    -- Byggbegäran (byggorderns rad, sedan B) nås bara genom begäran, alltså under A.
    select string_agg(p.proname, ', ' order by p.proname) into s
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prokind = 'f' and p.proname not like '%selftest%'
       and p.proname <> 'zeus_moln_begar_intern'
       and regexp_replace(p.prosrc, '-{2}[^\n]*', '', 'g') like '%zeus_moln_begar_bygge_intern(%';
    if s is not null then
      m[4] := 'byggbegäran anropas utanför begäran (utan A): ' || left(s, 300);
    end if;
  end if;
  if m[4] is null then
    -- Varje funktion som tar B och efter det begär (direkt, genom zeus_moln_begar eller genom fyllningen) tar A före B.
    select string_agg(x.proname, ', ' order by x.proname) into s
      from (select p.proname, regexp_replace(p.prosrc, '-{2}[^\n]*', '', 'g') as src
              from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.prokind = 'f' and p.proname not like '%selftest%') x
     where position(lb in x.src) > 0
       and substr(x.src, position(lb in x.src)) ~ '\m(zeus_moln_begar_intern|zeus_moln_begar|zeus_parallelbygge_fyll)\(\)'
       and not (position(la in x.src) > 0 and position(la in x.src) < position(lb in x.src));
    if s is not null then
      m[4] := 'tar budgetlåset (B) och begär sedan utan begäranslåset (A) först: ' || left(s, 300);
    end if;
  end if;

  -- 5. Svepet körs i en subtransaktion som rullas tillbaka (låsen och inställningarna släpps med den).
  -- zeus.moln_bygge_uppdrag = 1 gör att zeus_moln_begar_intern (också genom triggern) lämnar direkt, före sitt eget A:
  -- håller sessionen A efter svepet har svepet tagit det självt. Inget anrop utåt.
  begin
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('zeus.moln_bygge_uppdrag', '1', true);
    perform set_config('request.jwt.claims', '', true);
    v_fore := exists (select 1 from pg_locks l where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted
                        and l.objsubid = 1 and l.database = (select d.oid from pg_database d where d.datname = current_database())
                        and ((l.classid::bigint << 32) | l.objid::bigint) = v_nyckel);
    perform zeus_moln_svep();
    v_efter := exists (select 1 from pg_locks l where l.locktype = 'advisory' and l.pid = pg_backend_pid() and l.granted
                         and l.objsubid = 1 and l.database = (select d.oid from pg_database d where d.datname = current_database())
                         and ((l.classid::bigint << 32) | l.objid::bigint) = v_nyckel);
    -- Höll anroparen redan A före provet säger låstabellen ingenting; då gäller källprovet i del 2.
    if not v_efter then
      m[5] := 'sessionen håller inte begäranslåset (A) efter svepet';
    elsif v_fore and m[2] is not null then
      m[5] := 'A hölls redan före provet, och källprovet i del 2 är rött';
    end if;
    raise exception using errcode = 'ZK342', message = 'prov 342 rullas tillbaka';
  exception
    when sqlstate 'ZK342' then null;
    when others then m[5] := left(coalesce(m[5] || '; ', '') || 'avbröts: ' || sqlerrm, 500);
  end;

  for del in 1..5 loop
    test := rubriker[del]; ok := m[del] is null; detalj := coalesce(m[del], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_moln_lasordning_342() from public, anon, authenticated, service_role;

-- ================================================================ 5. efterkontroll
do $efter342$
declare
  f record;
  st record;
begin
  for f in select * from (values
      ('zeus_moln_svep()', 'c7b3e23f3489abbad28bf35d62ab81c5', '{postgres=X/postgres}'),
      ('zeus_moln_klar(uuid,text,integer,text)', 'ebbf8deb2dd364560c746608b8f777db', '{postgres=X/postgres,service_role=X/postgres}')
    ) v(sig, egen, acl)
  loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.' || f.sig)
                     and md5(pg_get_functiondef(p.oid)) = f.egen
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = f.acl and p.prosecdef
                     and p.provolatile = 'v' and p.proconfig = array['search_path=public']) then
      raise exception '342: % har inte 342:s källa, ägare, ACL, security, volatilitet och search_path', f.sig;
    end if;
  end loop;
  if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = 'public.zeus_selftest_moln_lasordning_342()'::regprocedure)
       is distinct from '91704c02e50eea9c1369baae588cbfce'
     or has_function_privilege('anon', 'public.zeus_selftest_moln_lasordning_342()', 'execute')
     or has_function_privilege('authenticated', 'public.zeus_selftest_moln_lasordning_342()', 'execute')
     or has_function_privilege('service_role', 'public.zeus_selftest_moln_lasordning_342()', 'execute') then
    raise exception '342: självtestet har en annan källa eller kan köras av en API-roll';
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_moln_lasordning_342() s;
  if st.alla <> 5 or st.gron <> 5 then
    raise exception '342: självtestet är %/% efter installationen: %', st.gron, st.alla, left(coalesce(st.roda, ''), 1500);
  end if;
end $efter342$;
