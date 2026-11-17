-- 326: Fable 5.1 tas bort ur koda-stor (Tobias 2026-11-16 "3 ja", 2026-11-17 "Ta bort för alla (Rekommenderas)").
-- [C-listad: modellroutning. Tobias eget ja i DRIFT_JA.json.]
--
-- Beslutet: anthropic/claude-fable-5-1 ska aldrig väljas för koda-stor, inte heller om anslutningskortet i projekt
-- (91577961, unavailable sedan 2026-11-12) skulle bli available. Underlag: scratchpad-utredningen UTREDNING-326-FABLE
-- (bara SELECT i drift 2026-11-17). zeus_routing har ingen arbetsytekolumn och det finns ingen befintlig uteslutning
-- per arbetsyta och klass (zeus_model_locks är ett positivt lås, tillatna_leverantorer gäller hela leverantören och
-- kortet är inte permanent). Routningsraden är den minsta befintliga mekanismen: utan den väljer varken
-- zeus_modell_ranking/zeus_modell_forslag (279), zeus_modell_valbar (och därmed valj_modell, egen_modell, fri_modell,
-- omval och moln_*), reserven och kandidaten (273), startprovet (287), provbänken (293) eller Växeln Fable i koda-stor,
-- och zeus_modellanslutning_prov_tillaten nekar kontrollprov för ett kort vars (klass, modell) saknas i routningen.
-- Tobias har godkänt sidoeffekten: raden är global, så provbänken och alla arbetsytor tappar Fable i koda-stor
-- ("Ta bort för alla"). Fable finns inte i någon annan klass.
--
-- Bara data och självtester. Ingen produktionsfunktion ändras, kortgrinden (273/279: zeus_modellanslutning_gate_intern_279,
-- zeus_modellanslutning_gate, zeus_modellanslutning_atgard) rörs inte, och Växeln (Edge) behöver ingen ändring: den
-- läser routningen per klass vid varje anrop. Ingen EXECUTE. Pris, prisschema, modellbudget, förmåga, kort, kontrollprov
-- och historik (zeus_vaxel_log, zeus_byggorder_modellfel) står kvar.
--
-- Ordning:
--   1. Källkontroll innan något ändras: 199, 303 och 325 är installerade; zeus_selftest_modellval_uppgift är exakt 325:s
--      (md5 1ef1b060efb1240328e3abadb282ef25) eller redan 326:s, med ägare postgres, 325:s ACL, invoker och
--      search_path=public; Fable har en prisrad; Fable står i koda-stor exakt en gång, eller saknas där och 326:s kopia
--      finns (omkörning); Fable står inte i någon annan klass.
--   2. Återställningskopian zeus_fable_borttag_326 (RLS, alla API-rättigheter återkallade): Fable-raden och koda-stors
--      hela ordningsläge (id, ordning, updated_at), skrivna bara vid första körningen. Varje körning skriver dessutom sin
--      kontrollpunkt (övriga klassers routning och koda-stors ordning utan Fable) som efterkontrollen jämför med.
--   3. Fable-raden tas bort ur koda-stor och koda-stors ordning täts (1..N) med samma inbördes ordning; bara rader vars
--      ordning ändras skjuts förbi unikvillkoret (klass, ordning), som i 303. Övriga klasser rörs inte.
--   4. zeus_selftest_modellval_uppgift (325) ersätts: bara test 1 ändras (Fable har pris men står inte i koda-stor; Opus
--      och Sonnet före Kimi). Samma signatur, ägare, ACL, security och search_path.
--   5. Nytt självtest zeus_selftest_fable_koda_stor_326 (6 delar; bara läsning utom en del som rullas tillbaka).
--   6. Efterkontroll: Fable saknas i koda-stor, koda-stor är tät med samma inbördes ordning, övriga klasser oförändrade,
--      självtesternas källor och rättigheter.
--
-- Driftordning: kräver 199, 273, 279, 287, 293, 303 och 325 (325 före 326: modellval_uppgift ska vara 325:s).
-- Självtest: zeus_selftest_fable_koda_stor_326 (6/6) och zeus_selftest_modellval_uppgift; 303:s
-- zeus_selftest_leverantorsborttag_303 (tät ordning) förblir grönt.
-- Prov: tests/db/fable_326.sh (i tests/db/selftest.sh) och tests/test_migration_326.py.
-- Återställning: supabase/rollback/326_fable_bort_koda_stor.sql (Fable tillbaka med samma id på sin plats, koda-stors
-- ordningsläge ur kopian, 325:s zeus_selftest_modellval_uppgift ordagrant, 326:s självtest bort).

-- ================================================================ 1. källkontroll
do $kalla326$
declare d text; n int;
begin
  if to_regclass('public.zeus_routing') is null or to_regclass('public.zeus_model_prices') is null
     or to_regclass('public.zeus_modellanslutningar') is null or to_regclass('public.zeus_model_locks') is null
     or to_regprocedure('public.zeus_modell_ranking(text,text,boolean)') is null
     or to_regprocedure('public.zeus_modell_forslag(text)') is null
     or to_regprocedure('public.zeus_modell_valbar(text,text,text)') is null
     or to_regprocedure('public.zeus_provbank_kandidater(text)') is null
     or to_regprocedure('public.zeus_modellanslutning_prov_tillaten(uuid)') is null
     or to_regprocedure('public.zeus_selftest_leverantorsborttag_303()') is null
     or to_regprocedure('public.zeus_selftest_modellval_uppgift()') is null then
    raise exception 'zeus_spärr: 326 kräver 199, 273, 279, 287, 293, 303 och 325; ingenting ändrat';
  end if;
  select md5(pg_get_functiondef(p.oid)) into d from pg_proc p
   where p.oid = to_regprocedure('public.zeus_selftest_modellval_uppgift()');
  if d is distinct from '1ef1b060efb1240328e3abadb282ef25' and d is distinct from '88ede4b694194c77024174db6efd86d0' then
    raise exception 'zeus_spärr: 326: okänd källa för zeus_selftest_modellval_uppgift() (md5 %); 325 ska vara installerad; ingenting ändrat', d;
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_modellval_uppgift()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 326: oväntad ägare, ACL, security eller search_path för zeus_selftest_modellval_uppgift(); ingenting ändrat';
  end if;
  if to_regprocedure('public.zeus_selftest_fable_koda_stor_326()') is not null
     and to_regclass('public.zeus_fable_borttag_326') is null then
    raise exception 'zeus_spärr: 326: självtestet finns men inte kopian; ingenting ändrat';
  end if;
  if not exists (select 1 from zeus_model_prices where provider = 'anthropic' and model = 'claude-fable-5-1') then
    raise exception 'zeus_spärr: 326: Fable 5.1 saknar prisrad (återställningen behöver den); ingenting ändrat';
  end if;
  if exists (select 1 from zeus_routing where provider = 'anthropic' and model = 'claude-fable-5-1' and klass <> 'koda-stor') then
    raise exception 'zeus_spärr: 326: Fable 5.1 står i en annan klass än koda-stor; ingenting ändrat';
  end if;
  select count(*) into n from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-fable-5-1';
  if n = 0 and to_regclass('public.zeus_fable_borttag_326') is null then
    raise exception 'zeus_spärr: 326: Fable 5.1 står inte i koda-stor och 326:s kopia saknas; ingenting ändrat';
  end if;
  if n > 1 then
    raise exception 'zeus_spärr: 326: Fable 5.1 står % gånger i koda-stor; ingenting ändrat', n;
  end if;
end $kalla326$;

-- ================================================================ 2. återställningskopian
create table if not exists zeus_fable_borttag_326 (
  tabell text primary key,
  rader jsonb not null
);
comment on table zeus_fable_borttag_326 is
  'Före-tillståndet för 326 (Fable ur koda-stor), för supabase/rollback/326_fable_bort_koda_stor.sql.';
alter table zeus_fable_borttag_326 enable row level security;
drop policy if exists zeus_fable_borttag_326_owner_read on zeus_fable_borttag_326;
create policy zeus_fable_borttag_326_owner_read on zeus_fable_borttag_326 for select to authenticated
  using (public.is_admin());
revoke all on zeus_fable_borttag_326 from public, anon, authenticated, service_role;

do $kopia326$
begin
  -- Före-tillståndet skrivs bara vid första körningen (en omkörning eller en ny körning efter återställningen behåller
  -- det ursprungliga läget, som 303).
  if not exists (select 1 from zeus_fable_borttag_326 where tabell = 'zeus_routing') then
    insert into zeus_fable_borttag_326 (tabell, rader)
    select 'zeus_routing', coalesce(jsonb_agg(to_jsonb(r)), '[]'::jsonb)
      from zeus_routing r where r.klass = 'koda-stor' and r.provider = 'anthropic' and r.model = 'claude-fable-5-1';
    insert into zeus_fable_borttag_326 (tabell, rader)
    select 'zeus_routing_ordning',
           coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'ordning', r.ordning, 'updated_at', r.updated_at)
                              order by r.ordning), '[]'::jsonb)
      from zeus_routing r where r.klass = 'koda-stor';
  end if;
  -- Den här körningens kontrollpunkt för efterkontrollen.
  insert into zeus_fable_borttag_326 (tabell, rader)
  select 'kontroll',
         jsonb_build_object(
           'ovriga', (select md5(coalesce(string_agg(q.klass || ':' || q.ordning || ':' || q.provider || '/' || q.model || ':' || q.id,
                                                      ',' order by q.klass, q.ordning), ''))
                        from zeus_routing q where q.klass <> 'koda-stor'),
           'koda_stor', (select coalesce(jsonb_agg(q.id order by q.ordning), '[]'::jsonb) from zeus_routing q
                          where q.klass = 'koda-stor' and not (q.provider = 'anthropic' and q.model = 'claude-fable-5-1')))
  on conflict (tabell) do update set rader = excluded.rader;
end $kopia326$;

-- ================================================================ 3. Fable ur koda-stor, ordningen täts
delete from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-fable-5-1';
-- Först en skjuv förbi unikvillkoret (klass, ordning) för de rader vars ordning ändras, sedan 1..N.
update zeus_routing set ordning = ordning + 10000
 where klass = 'koda-stor'
   and id in (select x.id from (select q.id, q.ordning, row_number() over (order by q.ordning, q.provider, q.model) as ny
                                  from zeus_routing q where q.klass = 'koda-stor') x
               where x.ordning <> x.ny);
with n as (select q.id, row_number() over (order by q.ordning, q.provider, q.model) as ny
             from zeus_routing q where q.klass = 'koda-stor')
update zeus_routing r set ordning = n.ny from n where r.id = n.id and r.ordning is distinct from n.ny;

-- ================================================================ 4. 325:s modellval_uppgift, test 1 efter 326
CREATE OR REPLACE FUNCTION public.zeus_selftest_modellval_uppgift()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  tk uuid;
  msg text;
  v text;
  v2 text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
  -- 1. Modellerna: Fable 5.1 har kvar sitt pris men står inte i koda-stor (326, Tobias "3 ja"), och koda-stor har
  --    Opus 5.5 och Sonnet 5.5 före Kimi K3.
  msg := null;
  if not exists (select 1 from zeus_model_prices_idag where provider = 'anthropic' and model = 'claude-fable-5-1'
                   and aktiv and sek_per_mtok_in = 110 and sek_per_mtok_out = 550) then
    msg := 'Fable 5.1 saknar pris';
  elsif exists (select 1 from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-fable-5-1') then
    msg := 'Fable 5.1 står i koda-stor (326 tog bort den)';
  elsif (select string_agg(model, ',' order by ordning) from zeus_routing
          where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%')
        <> 'claude-opus-5-5,claude-sonnet-5-5' then
    msg := 'koda-stor saknar Opus 5.5 och Sonnet 5.5 i den ordningen';
  elsif (select min(ordning) from zeus_routing where klass = 'koda-stor' and model ilike '%kimi%')
        < (select max(ordning) from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model like 'claude-%-5%') then
    msg := 'Kimi K3 står före Claude-modellerna i koda-stor';
  elsif not zeus_modell_fel('Bygget stoppades: växeln HTTP 402 budget_sparr: slut')
     or not zeus_modell_fel('Bygget stoppades: byggaren slutade utan att anropa klar')
     or zeus_modell_fel('Bygget stoppades: byggaren stoppade: ordern går inte att bygga: motsägelse')
     or zeus_modell_fel('Bygget stoppades: repot är inte projektets eget repo') then
    msg := 'fel klassning av vilka fel som byter modell';
  end if;
  test := 'modellerna: Fable 5.1 har pris men står inte i koda-stor (326); Opus och Sonnet före Kimi i koda-stor; rätt fel byter modell';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    -- 325: projektets riktiga anslutningskort läggs undan inom provets rollback (access_path byts), så att provet inte
    -- beror på kortens läge i drift. Inget kort ändras utanför provet.
    update zeus_modellanslutningar set access_path = 'selftest325:' || access_path
     where workspace_id = (select id from zeus_workspaces where slug = 'projekt') and access_path = 'vaxel';
    -- 325: provets egen dyrare koda-stor-modell (fixtur), så att prisgränsen i test 3 prövas oberoende av driftens
    -- modeller och kort.
    insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla)
    values ('anthropic', 'selftest-325-dyr', 'topp', 2000, 10000, true, 'selftest 325');
    insert into zeus_routing (klass, ordning, provider, model)
    select 'koda-stor', coalesce(max(q.ordning), 0) + 1, 'anthropic', 'selftest-325-dyr' from zeus_routing q where q.klass = 'koda-stor';
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'bygge.planera_auto');
    update zeus_installningar set varde = 'true' where nyckel = 'bygge.modellval_auto';
    update zeus_installningar set varde = '0' where nyckel in ('bygge.sjalv_omforsok', 'bygge.modell_utforska_procent');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('Modellval självtest 199', jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/199')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 199: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;

    -- 2. Storleken: en liten del är liten; samma del med fem krav och många mappar är stor, och då väljs
    --    en stor modell före Kimi.
    if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-liten' then
      msg := 'en liten del bedömdes som stor: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
    end if;
    if msg is null then
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder
         set klart_nar = array['a', 'b', 'c', 'd', 'e'],
             sokvagar = array['src/', 'tests/', 'docs/*.md', 'a.ts', 'b.ts', 'c.ts']
       where id = o;
      perform set_config('zeus.byggorder_fn', '', true);
      if zeus_byggorder_bedom_klass(o) ->> 'klass' <> 'koda-stor' then
        msg := 'en stor del bedömdes som liten: ' || (zeus_byggorder_bedom_klass(o) ->> 'skal');
      else
        perform zeus_byggorder_valj_auto(o);
        select klass || ' ' || bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
        select 'koda-stor ' || (k ->> 'leverantor') || '/' || (k ->> 'modell') into v2
          from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k limit 1;
        if v is distinct from v2 then
          msg := 'den stora delen fick ' || coalesce(v, 'ingen modell') || ', inte ' || coalesce(v2, '?');
        elsif not zeus_modell_valbar('koda-stor',split_part(split_part(v,' ',2),'/',1),split_part(split_part(v,' ',2),'/',2)) then
          msg := 'den stora modellen saknar verifierad rollförmåga: '||v;
        elsif (select valmotivering from zeus_byggorder where id = o) not like '%Zeus bedömer delen som stor%' then
          msg := 'motiveringen säger inte varför delen är stor';
        end if;
      end if;
    end if;
    test := 'Zeus bedömer storleken själv och väljer verifierad rollförmåga med objektiv kostnad';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 3. Ett misslyckat försök byter modell; en modell som misslyckats väljs inte igen för ordern.
    msg := null;
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set klart_nar = array['CI grön'], sokvagar = array['index.html'] where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 199: modellval.');
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status)
    values ('[BYGGORDER ' || o || '] Del 1: Skelett', (select id from zeus_workspaces where slug = 'projekt'),
            'projekt', 5, p, 'bygg', 'pending')
    returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set task_id = tk where id = o;
    perform set_config('zeus.byggorder_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren blev inte klar på 40 varv' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v from zeus_byggorder where id = o;
    if not exists (select 1 from zeus_byggorder_modellfel where order_id = o and leverantor = bl and modell = bm) then
      msg := 'den misslyckade modellen sparades inte';
    elsif v = bl || '/' || bm then
      msg := 'samma modell valdes igen efter ett misslyckat försök';
    elsif (select klass from zeus_byggorder where id = o) <> 'koda-stor' then
      msg := 'efter ett misslyckat försök gick Zeus inte upp till de starkare modellerna';
    elsif not exists (select 1 from agent_events where task_id = tk and event_type = 'byggorder_modellbyte'
                        and data ->> 'till' like v || '%') then
      msg := 'modellbytet loggades inte';
    end if;
    if msg is null then
      -- 200: ett budgetstopp med den nya modellen. Både en dyrare och en billigare oprövad modell finns
      -- kvar; Zeus väljer aldrig den dyrare.
      perform set_config('zeus.uppdrag_fn', '1', true);
      update agent_tasks set status = 'pending', i_felko = false where id = tk;
      perform set_config('zeus.uppdrag_fn', '', true);
      update agent_tasks set status = 'running', started_at = now() where id = tk;
      update agent_tasks set status = 'failed', completed_at = now(),
             error = 'Bygget stoppades: växeln HTTP 402 budget_sparr: budget_spärr: uppdraget har förbrukat 5 av 5 kr' where id = tk;
      select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
      if v2 in (v, bl || '/' || bm) then
        msg := 'en modell som redan misslyckats valdes igen: ' || v2;
      elsif (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v2)
          > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v) then
        msg := 'efter budgetstoppet valdes en dyrare modell: ' || v2 || ' i stället för ' || v;
      elsif not exists (select 1 from jsonb_array_elements(zeus_modell_forslag('koda-stor') -> 'kandidater') k
                          where (k ->> 'leverantor') || '/' || (k ->> 'modell') not in (v, coalesce(v2,''), bl || '/' || bm)
                            and (select p.sek_per_mtok_out from zeus_model_prices_idag p
                                  where p.provider = k ->> 'leverantor' and p.model = k ->> 'modell')
                                > (select p.sek_per_mtok_out from zeus_model_prices_idag p where p.provider || '/' || p.model = v)) then
        msg := 'provet saknar en dyrare oprövad modell och prövar därför inte prisgränsen';
      elsif (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 2 then
        msg := 'fel antal sparade misslyckanden';
      end if;
    end if;
    test := 'ett misslyckat försök byter till en starkare modell; efter budgetstopp aldrig en dyrare (200); en misslyckad modell väljs inte igen';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- A budget-exhausted selection correctly leaves no assigned builder.
    -- Establish an independent, explicit fixture attempt before testing
    -- a later non-budget failure; do not simulate a paid attempt with NULL model.
    if v2 is null then
      select k->>'leverantor',k->>'modell' into gl,gm from jsonb_array_elements(zeus_modell_forslag('koda-stor')->'kandidater') k
        where not exists(select 1 from zeus_byggorder_modellfel mf where mf.order_id=o and mf.leverantor=k->>'leverantor' and mf.modell=k->>'modell') limit 1;
      if gm is null then raise exception '199 fixture has no independent third model';end if;
      perform zeus_byggorder_valj_modell(o,'koda-stor',gl,gm,null,null,'Selftest279: explicit independent third fixture attempt.');
      v2:=gl||'/'||gm;
    end if;
    -- 3b. Ett modellfel därefter: Zeus byter igen, till en modell som inte prövats.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    v := v2;
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren slutade utan att anropa klar' where id = tk;
    select bygg_leverantor || '/' || bygg_modell into v2 from zeus_byggorder where id = o;
    if v2 = v or exists (select 1 from zeus_byggorder_modellfel f where f.order_id = o
                           and f.leverantor || '/' || f.modell = v2) then
      msg := 'en modell som redan misslyckats valdes igen: ' || v2;
    end if;
    test := 'ett nytt modellfel byter igen till en oprövad modell';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    -- 4. Ordern går inte att bygga: ingen modell byts, inget sparas.
    msg := null;
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'pending', i_felko = false where id = tk;
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks set status = 'running', started_at = now() where id = tk;
    update agent_tasks set status = 'failed', completed_at = now(),
           error = 'Bygget stoppades: byggaren stoppade: ordern går inte att bygga: klart-när kräver filer utanför sökvägarna'
     where id = tk;
    if (select bygg_leverantor || '/' || bygg_modell from zeus_byggorder where id = o) <> v2
       or (select count(*) from zeus_byggorder_modellfel where order_id = o) <> 3 then
      msg := 'ett fel i ordern bytte modell';
    elsif not (select i_felko from agent_tasks where id = tk) then
      msg := 'ett fel i ordern hamnade inte i felkön';
    end if;
    test := 'när byggaren säger att ordern inte går att bygga byts ingen modell och uppdraget går till felkön';
    ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kördes klart'; ok := false; detalj := sqlerrm; return next;
    end if;
  end;

  -- 5. Rättigheter.
  test := 'rättigheter: ägaren läser misslyckandena, ingen skriver direkt, funktionerna är inte öppna för webben';
  ok := (select relrowsecurity from pg_class where oid = 'zeus_byggorder_modellfel'::regclass)
    and has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'select')
    and not has_table_privilege('authenticated', 'zeus_byggorder_modellfel', 'insert')
    and not has_table_privilege('anon', 'zeus_byggorder_modellfel', 'select')
    and not has_function_privilege('authenticated', 'zeus_byggorder_bedom_klass(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_byggorder_valj_auto(uuid)', 'execute')
    and not has_function_privilege('anon', 'zeus_modell_fel(text)', 'execute')
    and exists (select 1 from pg_trigger where tgname = 'zeus_modellbyte_vid_fel' and tgrelid = 'agent_tasks'::regclass);
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $function$
;

-- ================================================================ 5. självtest
create or replace function zeus_selftest_fable_koda_stor_326()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  msg text;
  n int;
  kort int := 0;
  fable constant text := 'claude-fable-5-1';
begin
  -- 1. Routningen: Fable står inte i koda-stor.
  select count(*) into n from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = fable;
  test := 'Fable 5.1 står inte i koda-stor (Tobias "3 ja")';
  ok := n = 0; detalj := n || ' rader'; return next;

  -- 2. koda-stor är tät (1..N) och har kvar Opus 5.5 och Sonnet 5.5.
  test := 'koda-stor är tät och har kvar Opus 5.5 och Sonnet 5.5';
  ok := exists (select 1 from zeus_routing where klass = 'koda-stor')
    and not exists (select 1 from (select ordning, row_number() over (order by ordning, provider, model) as ny
                                     from zeus_routing where klass = 'koda-stor') x where x.ordning <> x.ny)
    and exists (select 1 from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-opus-5-5')
    and exists (select 1 from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-sonnet-5-5');
  detalj := case when ok then 'ok' else 'hål i ordningen eller en modell saknas' end; return next;

  -- 3. Valet: Fable är ingen kandidat i koda-stor, varken i rankningen för projekt (279), förslagen (kandidater och
  --    uteslutna), provbänken (293) eller valbar (som valj_modell, egen_modell, fri_modell och omval kräver).
  msg := null;
  if exists (select 1 from zeus_modell_ranking('projekt', 'koda-stor', true) r where r.provider = 'anthropic' and r.model = fable) then
    msg := 'Fable i rankningen för projekt';
  elsif position(fable in zeus_modell_forslag('koda-stor')::text) > 0 then
    msg := 'Fable i förslagen för koda-stor';
  elsif exists (select 1 from zeus_provbank_kandidater('koda-stor') c where c.provider = 'anthropic' and c.model = fable) then
    msg := 'Fable bland provbänkens kandidater';
  elsif zeus_modell_valbar('koda-stor', 'anthropic', fable) then
    msg := 'Fable valbar i koda-stor';
  end if;
  test := 'Fable är ingen kandidat i koda-stor: rankning, förslag, provbänk och valbar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Kortet avgör inte: med Fables kort i projekt satt till available (och kontrollprov påslagna) är Fable fortfarande
  --    ingen kandidat, och inget kontrollprov tillåts för ett Fable-kort. Allt rullas tillbaka.
  msg := null;
  begin
    update zeus_installningar set varde = 'true' where nyckel = 'vaxel.connection_recovery.v1';
    update zeus_modellanslutningar set status = 'available', last_success_at = now()
     where provider = 'anthropic' and model = fable
       and workspace_id = (select id from zeus_workspaces where slug = 'projekt');
    get diagnostics kort = row_count;
    if exists (select 1 from zeus_modell_ranking('projekt', 'koda-stor', true) r where r.provider = 'anthropic' and r.model = fable) then
      msg := 'med kortet available: Fable i rankningen';
    elsif position(fable in zeus_modell_forslag('koda-stor')::text) > 0 then
      msg := 'med kortet available: Fable i förslagen';
    elsif zeus_modell_valbar('koda-stor', 'anthropic', fable) then
      msg := 'med kortet available: Fable valbar';
    elsif exists (select 1 from zeus_modellanslutningar c where c.provider = 'anthropic' and c.model = fable
                    and zeus_modellanslutning_prov_tillaten(c.id)) then
      msg := 'ett kontrollprov tillåts för ett Fable-kort';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'kortet avgör inte: Fable väljs inte och provas inte ens när kortet är available';
  ok := msg is null; detalj := coalesce(msg, 'ok (' || kort || ' kort i projekt)'); return next;

  -- 5. Inget gällande lås i projekt pekar på Fable (ett lås är ägarens egen väg förbi routningen; larm, inget val).
  select count(*) into n from zeus_model_locks l join zeus_workspaces w on w.id = l.workspace_id
   where w.slug = 'projekt' and l.provider = 'anthropic' and l.model = fable and l.giltig_till > now();
  test := 'inget gällande modellås i projekt pekar på Fable';
  ok := n = 0; detalj := n || ' lås'; return next;

  -- 6. Återställningskopian bär Fable-raden och är stängd för API-rollerna; självtestet är stängt för API-rollerna.
  test := 'återställningskopian bär Fable-raden och är stängd för API-rollerna';
  ok := to_regclass('public.zeus_fable_borttag_326') is not null
    and exists (select 1 from zeus_fable_borttag_326 k, jsonb_array_elements(k.rader) e
                 where k.tabell = 'zeus_routing' and e ->> 'model' = fable and e ->> 'klass' = 'koda-stor')
    and exists (select 1 from zeus_fable_borttag_326 where tabell = 'zeus_routing_ordning')
    and not has_table_privilege('anon', 'zeus_fable_borttag_326', 'select')
    and not has_table_privilege('authenticated', 'zeus_fable_borttag_326', 'select')
    and not has_table_privilege('service_role', 'zeus_fable_borttag_326', 'select')
    and not has_function_privilege('anon', 'zeus_selftest_fable_koda_stor_326()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_selftest_fable_koda_stor_326()', 'execute')
    and not has_function_privilege('service_role', 'zeus_selftest_fable_koda_stor_326()', 'execute');
  detalj := case when ok then 'ok' else 'kopian saknas, saknar raden eller är läsbar för en API-roll' end; return next;
end $$;
revoke all on function zeus_selftest_fable_koda_stor_326() from public, anon, authenticated, service_role;

-- ================================================================ 6. efterkontroll
do $efter326$
declare k jsonb := (select rader from zeus_fable_borttag_326 where tabell = 'kontroll');
begin
  if exists (select 1 from zeus_routing where klass = 'koda-stor' and provider = 'anthropic' and model = 'claude-fable-5-1') then
    raise exception 'zeus_spärr: 326: Fable står kvar i koda-stor';
  end if;
  if exists (select 1 from (select ordning, row_number() over (order by ordning, provider, model) as ny
                              from zeus_routing where klass = 'koda-stor') x where x.ordning <> x.ny) then
    raise exception 'zeus_spärr: 326: koda-stor är inte tät';
  end if;
  if (select coalesce(jsonb_agg(q.id order by q.ordning), '[]'::jsonb) from zeus_routing q where q.klass = 'koda-stor')
       is distinct from k -> 'koda_stor' then
    raise exception 'zeus_spärr: 326: koda-stors övriga rader har inte kvar sin ordning';
  end if;
  if (select md5(coalesce(string_agg(q.klass || ':' || q.ordning || ':' || q.provider || '/' || q.model || ':' || q.id,
                                     ',' order by q.klass, q.ordning), ''))
        from zeus_routing q where q.klass <> 'koda-stor') is distinct from k ->> 'ovriga' then
    raise exception 'zeus_spärr: 326: en annan klass än koda-stor ändrades';
  end if;
  if not exists (select 1 from zeus_fable_borttag_326 c, jsonb_array_elements(c.rader) e
                  where c.tabell = 'zeus_routing' and e ->> 'model' = 'claude-fable-5-1') then
    raise exception 'zeus_spärr: 326: kopian saknar Fable-raden';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_modellval_uppgift()')
                   and md5(pg_get_functiondef(p.oid)) = '88ede4b694194c77024174db6efd86d0' and pg_get_userbyid(p.proowner) = 'postgres'
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}' and not p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 326: zeus_selftest_modellval_uppgift blev inte den väntade versionen';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_selftest_fable_koda_stor_326()')
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}'
                   and not p.prosecdef and p.proconfig = array['search_path=public']) then
    raise exception 'zeus_spärr: 326: självtestet har fel ägare, ACL, security eller search_path';
  end if;
end $efter326$;
