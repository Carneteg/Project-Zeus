-- Återställning 364: arbetsfördelaren och självständighetsmåttet bort. zeus_parallelbygge_fyll (212) får tillbaka sin
-- källa från före 364 ordagrant (textersättningen baklänges; ägare, ACL, säkerhet, volatilitet och search_path
-- oförändrade), och cron-jobbet zeus-projekt-dispatch får tillbaka 081:s kommando 'select zeus_projekt_dispatch()'
-- (när cron.job finns; ett okänt kommando stoppar återställningen). Triggern zeus_uppdrag_zz_familj_364, de nya
-- funktionerna, självtestet, vyn zeus_sjalvstandighet_dygn, tabellerna zeus_fordelare_logg och zeus_familjebyte_364 och
-- inställningarna fordelare.* tas bort.
-- Före allt: varje funktion som finns ska ha 364:s källa (eller redan källan från före 364), annars stoppar
-- återställningen innan något ändras. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Data: uppdrag som 364 har avbrutit förblir avbrutna, och utredningar vars modell 364 bytte behåller den nya modellen
-- (historik i agent_events: fordelare364_projekt_avbrutet och fordelare364_familjebyte; låsraderna i
-- zeus_familjebyte_364 försvinner med tabellen). 364:s öppna köärenden (signatur fordelare364:ko:) stängs, eftersom
-- inget stänger dem efter återställningen; ärenden om projekt och familjebyten står kvar öppna, eftersom de gäller
-- något som fortfarande behöver göras. Inget annat raderas.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $kalla364$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_parallelbygge_fyll()', '527cc0141c0af82cf6be7e3e28740aaf', 'ed529829fce0d932640d8c7bab41cf57'),
      ('public.zeus_projekt_exekverare_finns_364()', 'b1a39077c81c8f0259eb3a83cf3be854', 'b1a39077c81c8f0259eb3a83cf3be854'),
      ('public.zeus_fordelare_modellfel_364(text)', '7ac663a40c4757314a827d54017a2e58', '7ac663a40c4757314a827d54017a2e58'),
      ('public.zeus_fordelare_lediga_364()', '415cad9921dfc764216cfeab6357f3f2', '415cad9921dfc764216cfeab6357f3f2'),
      ('public.zeus_fordelare_projekt_364()', '40410fcffdcd1562d9bcf7b258cc9270', '40410fcffdcd1562d9bcf7b258cc9270'),
      ('public.zeus_fordelare_planera_364()', '2ff878f94cb1bd5dca3f9165c5cfd6b3', '2ff878f94cb1bd5dca3f9165c5cfd6b3'),
      ('public.zeus_fordelare_ko_364()', 'b3268fb31b9e4bc0d0b5d47bb2ef2fb9', 'b3268fb31b9e4bc0d0b5d47bb2ef2fb9'),
      ('public.zeus_fordelare_svep_364()', 'd7559bee9eeb457dd2adcde90e0c3845', 'd7559bee9eeb457dd2adcde90e0c3845'),
      ('public.zeus_uppdrag_familj_364()', '3b51acbcd0d8a7dcb14b4e1b132372a1', '3b51acbcd0d8a7dcb14b4e1b132372a1'),
      ('public.zeus_selftest_arbetsfordelare_364()', '27c37b9d2c4e063ecfb8f6f21fa4e545', '27c37b9d2c4e063ecfb8f6f21fa4e545')) x(fn, fore, efter) loop
    if to_regprocedure(r.fn) is null then
      if r.fn = 'public.zeus_parallelbygge_fyll()' then
        raise exception 'återställning 364: % saknas. Ingenting ändrat.', r.fn;
      end if;
      continue;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'återställning 364: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
  if exists (select 1 from pg_trigger t where t.tgrelid = 'public.agent_tasks'::regclass and t.tgname = 'zeus_uppdrag_zz_familj_364'
               and t.tgfoid <> coalesce(to_regprocedure('public.zeus_uppdrag_familj_364()'), 0)) then
    raise exception 'återställning 364: en annan trigger heter zeus_uppdrag_zz_familj_364. Ingenting ändrat.';
  end if;
  if to_regclass('cron.job') is not null then
    execute $q$select count(*) from cron.job where jobname = 'zeus-projekt-dispatch' and schedule = '15 7 * * *'
                 and command in ('select zeus_projekt_dispatch()',
                                 'select zeus_projekt_dispatch() where zeus_projekt_exekverare_finns_364()')$q$ into v;
    if v <> '1' then
      raise exception 'återställning 364: cron-jobbet zeus-projekt-dispatch har ett okänt schema eller kommando. Ingenting ändrat.';
    end if;
  end if;
end $kalla364$;

-- Ersättningarna baklänges.
do $aterstall364$
declare
  r record;
  v_def text;
  v_md5 text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  n int;
begin
  for r in select * from (values
    ('public.zeus_parallelbygge_fyll()', '527cc0141c0af82cf6be7e3e28740aaf', 'ed529829fce0d932640d8c7bab41cf57',
     $g$    n := n + 1;
  end loop;
  return n;$g$,
     $n$    n := n + 1;
  end loop;
  -- 364: arbetsfördelaren var tionde minut (zeus_fordelare_logg), efter begäransloopen så att 342:s låsordning står kvar.
  -- Ett fel här stoppar aldrig fyllningen.
  if not exists (select 1 from zeus_fordelare_logg l where l.at > now() - interval '9 minutes') then
    begin
      perform zeus_fordelare_svep_364();
    exception when others then
      insert into agent_events (event_type, data) values ('fordelare364_fel', jsonb_build_object('del', 'svep', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end if;
  return n;$n$)
  ) x(sig, fore, efter, gammal, ny) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    v_md5 := md5(v_def);
    if v_md5 = r.fore then
      continue;  -- redan källan från före 364
    end if;
    if v_md5 is distinct from r.efter then
      raise exception 'återställning 364: % har md5 %, väntad %. Ingenting ändrat.', r.sig, v_md5, r.efter;
    end if;
    n := (length(v_def) - length(replace(v_def, r.ny, ''))) / length(r.ny);
    if n <> 1 then
      raise exception 'återställning 364: 364:s text finns % gånger i %. Ingenting ändrat.', n, r.sig;
    end if;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute replace(v_def, r.ny, r.gammal);
    if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.fore then
      raise exception 'återställning 364: % fick inte väntad källa (md5 %)', r.sig, md5(pg_get_functiondef(to_regprocedure(r.sig)));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception 'återställning 364: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end $aterstall364$;

-- Dispatchens cron-jobb: 081:s kommando igen.
do $cron364$
begin
  if to_regclass('cron.job') is not null then
    perform cron.schedule('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()');
    if (select count(*) from cron.job where jobname = 'zeus-projekt-dispatch' and schedule = '15 7 * * *'
          and command = 'select zeus_projekt_dispatch()') <> 1 then
      raise exception 'återställning 364: cron-jobbet zeus-projekt-dispatch fick inte tillbaka 081:s kommando';
    end if;
  end if;
end $cron364$;

-- 364:s öppna köärenden: inget stänger dem efter återställningen.
do $stang364$
declare a record;
begin
  for a in select z.id from zeus_arende z where z.kalla = 'fordelare' and z.signatur like 'fordelare364:ko:%' and z.status in ('oppen', 'pagar') loop
    perform zeus_arende_uppdatera(a.id, 'stangd', 'Arbetsfördelaren (364) återställdes; köärendet följs inte längre.');
  end loop;
end $stang364$;

drop trigger if exists zeus_uppdrag_zz_familj_364 on public.agent_tasks;
drop view if exists public.zeus_sjalvstandighet_dygn;
drop function if exists public.zeus_selftest_arbetsfordelare_364();
drop function if exists public.zeus_uppdrag_familj_364();
drop function if exists public.zeus_fordelare_svep_364();
drop function if exists public.zeus_fordelare_ko_364();
drop function if exists public.zeus_fordelare_planera_364();
drop function if exists public.zeus_fordelare_projekt_364();
drop function if exists public.zeus_fordelare_lediga_364();
drop function if exists public.zeus_fordelare_modellfel_364(text);
drop function if exists public.zeus_projekt_exekverare_finns_364();
drop table if exists public.zeus_familjebyte_364;
drop table if exists public.zeus_fordelare_logg;
delete from zeus_installningar where nyckel in ('fordelare.pa', 'fordelare.ko_max_min', 'fordelare.max_nya_per_svep', 'fordelare.modellfel');
