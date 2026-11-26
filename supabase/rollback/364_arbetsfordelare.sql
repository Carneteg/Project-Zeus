-- Återställning 364: arbetsfördelaren och självständighetsmåttet bort. zeus_parallelbygge_fyll (212) får tillbaka sin
-- källa från före 364 ordagrant (textersättningen baklänges; ägare, ACL, säkerhet, volatilitet och search_path
-- oförändrade), och cron-jobben zeus-projekt-dispatch och zeus-projekt-komponenter får tillbaka 081:s och 097:s kommandon
-- 'select zeus_projekt_dispatch()' och 'select zeus_projekt_komponent_dispatch()' (när cron.job finns), med cron.alter_job
-- på jobbets id som i 364; ett okänt kommando eller schema, ett avstängt jobb, ett jobb som en annan roll äger eller fler
-- än ett jobb per namn stoppar återställningen innan något ändras, och efteråt ska det finnas exakt ett jobb per namn
-- (komponentjobbet får saknas). Triggern zeus_uppdrag_zz_familj_364, de nya
-- funktionerna, självtestet, vyn zeus_sjalvstandighet_dygn, tabellerna zeus_fordelare_logg och zeus_familjebyte_364 och
-- inställningarna fordelare.* tas bort.
-- Före allt: varje funktion som finns ska ha 364:s källa (eller redan källan från före 364), annars stoppar
-- återställningen innan något ändras. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Data: uppdrag som 364 har avbrutit förblir avbrutna (återställningen ångrar inte avbrytandet; de startas inte igen),
-- och utredningar vars modell 364 bytte behåller den nya modellen
-- (historik i agent_events: fordelare364_projekt_avbrutet och fordelare364_familjebyte; låsraderna i
-- zeus_familjebyte_364 försvinner med tabellen). 364:s öppna köärenden (signatur fordelare364:ko:) stängs, eftersom
-- inget stänger dem efter återställningen; ärenden om projekt och familjebyten står kvar öppna, eftersom de gäller
-- något som fortfarande behöver göras. Inget annat raderas.
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $kalla364$
declare
  r record;
  v text;
  n int;
begin
  for r in select * from (values
      ('public.zeus_parallelbygge_fyll()', '527cc0141c0af82cf6be7e3e28740aaf', 'ed529829fce0d932640d8c7bab41cf57'),
      ('public.zeus_projekt_exekverare_finns_364()', 'f9e23b654a42082a40db755145bf2aad', 'f9e23b654a42082a40db755145bf2aad'),
      ('public.zeus_fordelare_modellfel_364(text)', '7ac663a40c4757314a827d54017a2e58', '7ac663a40c4757314a827d54017a2e58'),
      ('public.zeus_fordelare_lediga_364()', '415cad9921dfc764216cfeab6357f3f2', '415cad9921dfc764216cfeab6357f3f2'),
      ('public.zeus_fordelare_avbrytbart_364(uuid)', 'f2185be5fc6c29d55fd93f9aee6d4ad8', 'f2185be5fc6c29d55fd93f9aee6d4ad8'),
      ('public.zeus_fordelare_projekt_364()', '3170ca213845fe1a7b2dcdf304e049ae', '3170ca213845fe1a7b2dcdf304e049ae'),
      ('public.zeus_fordelare_planera_364()', '2ff878f94cb1bd5dca3f9165c5cfd6b3', '2ff878f94cb1bd5dca3f9165c5cfd6b3'),
      ('public.zeus_fordelare_ko_364()', '14d32b16b9ea9c1ca067b53c9cbc262c', '14d32b16b9ea9c1ca067b53c9cbc262c'),
      ('public.zeus_fordelare_stang_364()', '41a334df1fbbd90961f2eed52e072969', '41a334df1fbbd90961f2eed52e072969'),
      ('public.zeus_fordelare_svep_364()', '0410e5fa8a3bab7fd4d9959b1e545f42', '0410e5fa8a3bab7fd4d9959b1e545f42'),
      ('public.zeus_uppdrag_familj_364()', '648a365d94315909222862d5f28f1888', '648a365d94315909222862d5f28f1888'),
      ('public.zeus_selftest_arbetsfordelare_364()', '647af86525ad8371d2fb2d9ebb0a5602', '647af86525ad8371d2fb2d9ebb0a5602')) x(fn, fore, efter) loop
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
    if to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
      raise exception 'återställning 364: cron.alter_job saknas. Ingenting ändrat.';
    end if;
    for r in select * from (values
        ('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', true),
        ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', false)) j(namn, tid, kommando, kravs) loop
      execute 'select count(*) from cron.job where jobname = $1' into v using r.namn;
      continue when v = '0' and not r.kravs;
      execute 'select count(*) from cron.job where jobname = $1 and active and username = current_user and schedule = $2
                 and command in ($3, $3 || '' where zeus_projekt_exekverare_finns_364()'')' into n using r.namn, r.tid, r.kommando;
      if v <> '1' or n <> 1 then
        raise exception 'återställning 364: cron-jobbet % är inte exakt ett påslaget jobb med sitt schema och kommando, ägt av %. Ingenting ändrat.', r.namn, current_user;
      end if;
    end loop;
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

-- Dispatcharnas cron-jobb: 081:s och 097:s kommandon igen, med cron.alter_job på jobbets id.
do $cron364$
declare
  r record;
  v_id bigint;
  n int;
begin
  if to_regclass('cron.job') is null then
    return;
  end if;
  for r in select * from (values
      ('zeus-projekt-dispatch', '15 7 * * *', 'select zeus_projekt_dispatch()', true),
      ('zeus-projekt-komponenter', '15 12 * * 3', 'select zeus_projekt_komponent_dispatch()', false)) j(namn, tid, kommando, kravs) loop
    execute 'select count(*) from cron.job where jobname = $1' into n using r.namn;
    continue when n = 0 and not r.kravs;
    v_id := null;
    execute 'select jobid from cron.job where jobname = $1 and active and username = current_user and schedule = $2 and command in ($3, $4)'
      into v_id using r.namn, r.tid, r.kommando, r.kommando || ' where zeus_projekt_exekverare_finns_364()';
    if n <> 1 or v_id is null then
      raise exception 'återställning 364: cron-jobbet % är inte exakt ett påslaget jobb med sitt schema och kommando', r.namn;
    end if;
    perform cron.alter_job(job_id := v_id, command := r.kommando);
    execute 'select count(*) from cron.job where jobname = $1' into n using r.namn;
    if n <> 1 then
      raise exception 'återställning 364: cron-jobbet % finns % gånger efter ändringen', r.namn, n;
    end if;
    execute 'select count(*) from cron.job where jobid = $1 and jobname = $2 and active and username = current_user and schedule = $3 and command = $4'
      into n using v_id, r.namn, r.tid, r.kommando;
    if n <> 1 then
      raise exception 'återställning 364: cron-jobbet % fick inte tillbaka sitt kommando (081/097)', r.namn;
    end if;
  end loop;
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
drop function if exists public.zeus_fordelare_stang_364();
drop function if exists public.zeus_fordelare_ko_364();
drop function if exists public.zeus_fordelare_planera_364();
drop function if exists public.zeus_fordelare_projekt_364();
drop function if exists public.zeus_fordelare_lediga_364();
drop function if exists public.zeus_fordelare_avbrytbart_364(uuid);
drop function if exists public.zeus_fordelare_modellfel_364(text);
drop function if exists public.zeus_projekt_exekverare_finns_364();
drop table if exists public.zeus_familjebyte_364;
drop table if exists public.zeus_fordelare_logg;
delete from zeus_installningar where nyckel in ('fordelare.pa', 'fordelare.ko_max_min', 'fordelare.max_nya_per_svep', 'fordelare.modellfel');
