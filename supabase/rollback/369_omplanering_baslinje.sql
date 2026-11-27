-- Återställning 369: omplaneringen av en stoppad del är åter exakt 367:s. zeus_stopp_omplanera_367 och
-- zeus_stopp_omplanerbar_367 får tillbaka 367:s källor ordagrant (textersättningarna baklänges, i omvänd ordning; ägare,
-- ACL, säkerhet, volatilitet och search_path oförändrade), och zeus_stopp_baslinje_dela_369 och självtestet tas bort.
-- 369 lade inga tabeller, inställningar, triggrar eller cron-jobb.
-- Före allt: varje funktion som finns ska ha 369:s källa (eller redan 367:s), annars stoppar återställningen innan
-- något ändras. Körs med psql -1 (en transaktion). Idempotent: en andra körning ändrar ingenting.
-- Följd: med 367:s källor faller omplaneringen igen för projekt med baslinje (felet som 369 rättar), och räknaren
-- "två tekniska fel i rad" räknar åter alla fel efter det senaste lagda omplaneringsuppdraget.
-- Data: händelsen stopp369_nollstallning står kvar (den läses inte av 367), liksom planeringsuppdrag som är lagda med
-- 369 (ett förslag går till ägaren som vanligt) och ärendena. Inget ändras eller raderas. En ny installation av 369
-- efter återställningen nollställer inte räknaren en gång till (händelsen finns redan).
-- Ordning: 369 återställs före 367 (367:s återställning stoppar på 369:s källor).
-- Produktion endast via giltig ägarprövning och ordinarie driftflöde.
do $kalla369$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_stopp_omplanera_367(uuid)', 'be81d5cd76012b2dacbfbbaae6ec97a2', '14ab4a4a185c6916d602d8a1a5082bab'),
      ('public.zeus_stopp_omplanerbar_367(uuid)', '3d00dc17cde8bb7d0f24d6f2d40a75bd', 'a9071e8f229ac4092ada2668aab1b185'),
      ('public.zeus_stopp_baslinje_dela_369(uuid,text)', 'b4971ebe616ba563a1adaa095d226836', 'b4971ebe616ba563a1adaa095d226836'),
      ('public.zeus_selftest_omplanering_baslinje_369()', 'aaad36dd5bf6f3a8fc560c310ea41f71', 'aaad36dd5bf6f3a8fc560c310ea41f71')) x(fn, fore, efter) loop
    if to_regprocedure(r.fn) is null then
      if r.fn not like '%\_369(%' then
        raise exception 'återställning 369: % saknas. Ingenting ändrat.', r.fn;
      end if;
      continue;
    end if;
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'återställning 369: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn, v;
    end if;
  end loop;
end $kalla369$;

-- Ersättningarna baklänges, i omvänd ordning.
do $aterstall369$
declare
  r record;
  e record;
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
    ('public.zeus_stopp_omplanerbar_367(uuid)', '3d00dc17cde8bb7d0f24d6f2d40a75bd', 'a9071e8f229ac4092ada2668aab1b185'),
    ('public.zeus_stopp_omplanera_367(uuid)', 'be81d5cd76012b2dacbfbbaae6ec97a2', '14ab4a4a185c6916d602d8a1a5082bab')
  ) x(sig, fore, efter) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    v_md5 := md5(v_def);
    if v_md5 = r.fore then
      continue;  -- redan 367:s källa
    end if;
    if v_md5 is distinct from r.efter then
      raise exception 'återställning 369: % har md5 %, väntad %. Ingenting ändrat.', r.sig, v_md5, r.efter;
    end if;
    for e in select * from (values
      -- (1) variabeln för delningen
      ('public.zeus_stopp_omplanera_367(uuid)', 1,
       $g$  v_lamnas int := 0;
$g$,
       $n$  v_lamnas int := 0;
  -- 369: det insatta målet delat i grunden (före baslinjegrinden), grindens block och baslinjens krav.
  v_b369 jsonb;
$n$),
      -- (2) 367:s logik arbetar på grunden
      ('public.zeus_stopp_omplanera_367(uuid)', 2,
       $g$      select t.goal into v_mal from agent_tasks t where t.id = v_task;
$g$,
       $n$      select t.goal into v_mal from agent_tasks t where t.id = v_task;
      -- 369: triggern zeus_237_uppdrag_baslinje har skrivit om målet för ett projekt med baslinje (ett block före den
      -- första regelraden och baslinjens krav sist). Allt nedan arbetar på grunden, alltså målet som det var före
      -- triggern: 363:s text och eventuellt 356:s stycke. Är målet inte exakt grindens text kastar delningen, och inget
      -- uppdrag läggs (tekniskt fel). Ett projekt utan baslinje har ett tomt block och ett tomt krav.
      v_b369 := zeus_stopp_baslinje_dela_369(o.project_id, v_mal);
      v_mal := v_b369 ->> 'grund';
$n$),
      -- (3) målet sätts ihop med blocket före 367:s stycke och baslinjens krav sist, och läses tillbaka
      ('public.zeus_stopp_omplanera_367(uuid)', 3,
       $g$      update agent_tasks t set goal = v_mal || v_not || v_svans where t.id = v_task;
$g$,
       $n$      -- 369: baslinjegrindens block står direkt före 367:s stycke och reglerna, och baslinjens krav står sist, efter
      -- svarsformatet och 356:s stycke (där triggern lägger det). Triggern körs igen vid den här ändringen; den lägger
      -- inte in blocket en gång till, eftersom målet redan har det. Målet läses tillbaka: har en trigger ändrat det,
      -- eller nekat ändringen, läggs inget uppdrag (tekniskt fel).
      v_mal := v_mal || (v_b369 ->> 'block') || v_not || v_svans || (v_b369 ->> 'krav');
      update agent_tasks t set goal = v_mal where t.id = v_task;
      if (select t.goal from agent_tasks t where t.id = v_task) is distinct from v_mal then
        raise exception 'planeringsmålet blev inte det väntade när det skrevs (en trigger på agent_tasks ändrade det)';
      end if;
$n$),
      -- (4) räknaren i omplaneringen: en nollställning (369) räknas som ett lagt uppdrag
      ('public.zeus_stopp_omplanera_367(uuid)', 4,
       $g$            and e.id > coalesce((select max(y.id) from agent_events y where y.event_type = 'stopp367_omplanering'
                                   and y.data -> 'ordrar' ? x::text), 0)) >= 2 then$g$,
       $n$            -- 369: också efter den senaste nollställningen för ordern (stopp369_nollstallning).
            and e.id > coalesce((select max(y.id) from agent_events y where y.event_type in ('stopp367_omplanering', 'stopp369_nollstallning')
                                   and y.data -> 'ordrar' ? x::text), 0)) >= 2 then$n$),
      -- (5) räknaren i omplanerbarheten: samma regel
      ('public.zeus_stopp_omplanerbar_367(uuid)', 1,
       $g$        and x.id > coalesce((select max(y.id) from agent_events y where y.event_type = 'stopp367_omplanering'
                               and y.data -> 'ordrar' ? o.id::text), 0)) >= 2 then$g$,
       $n$        -- 369: också efter den senaste nollställningen för ordern (stopp369_nollstallning).
        and x.id > coalesce((select max(y.id) from agent_events y where y.event_type in ('stopp367_omplanering', 'stopp369_nollstallning')
                               and y.data -> 'ordrar' ? o.id::text), 0)) >= 2 then$n$)
    ) y(sig, nr, gammal, ny) where y.sig = r.sig order by y.nr desc loop
      n := (length(v_def) - length(replace(v_def, e.ny, ''))) / length(e.ny);
      if n <> 1 then
        raise exception 'återställning 369: 369:s text (%) finns % gånger i %. Ingenting ändrat.', e.nr, n, r.sig;
      end if;
      v_def := replace(v_def, e.ny, e.gammal);
    end loop;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute v_def;
    if md5(pg_get_functiondef(to_regprocedure(r.sig))) is distinct from r.fore then
      raise exception 'återställning 369: % fick inte väntad källa (md5 %)', r.sig, md5(pg_get_functiondef(to_regprocedure(r.sig)));
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception 'återställning 369: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end $aterstall369$;

drop function if exists public.zeus_selftest_omplanering_baslinje_369();
drop function if exists public.zeus_stopp_baslinje_dela_369(uuid, text);
