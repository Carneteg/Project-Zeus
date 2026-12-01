-- Återställ 386: triggern, svepet och 386:s funktioner bort, och de tre ändrade funktionerna tillbaka till sina källor
-- före 386 (md5 före och efter prövas; en okänd källa stoppar innan något ändras). Kan köras igen.
-- Händelser (baslinje_omforsok_386, baslinje_omforsok_386_arende, baslinje386_fel, migration_386_installerad),
-- beställda analysuppdrag och ärenden bevaras som historik. Efter återställningen nekas ett citat ur ide/efterfragan i
-- nuläget som före 386, och ett nytt nej ger 270:s fråga eller 337:s ärende som före 386.
do $kontroll$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)', '8f2bb4a62454a6f0a43f7fe7135b641f', 'a15fff97f91a08d7501bb62825a52e7b'),
      ('public.zeus_baslinjehinder_fraga_270(uuid)', '7c77b5c0680c3725a2735b53fa2b69ca', 'f21d8f7ae820d523e97e86fbf93e584b'),
      ('public.zeus_selftest_underlag_ide_352()', '1443d3ed3f2be29b27e20d5b2d407af3', '0ccccd0b46b71fa4e02384fb3b5d4248')) x(fn, fore, efter) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception '386 rollback: okänd källa för % (md5 %); ingenting ändrat', r.fn, v;
    end if;
  end loop;
end
$kontroll$;

do $cron386$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-baslinje-omforsok') then
      perform cron.unschedule('zeus-baslinje-omforsok');
    end if;
  end if;
end $cron386$;

drop trigger if exists zeus_projektanalys_ur_uppdrag_z386 on public.agent_tasks;

-- 270 före 386 (innan zeus_baslinje_omforsok_galler_386 tas bort).
do $fraga386$
declare
  fn constant regprocedure := 'public.zeus_baslinjehinder_fraga_270(uuid)'::regprocedure;
  nu text := pg_get_functiondef(fn);
  fore text;
begin
  if md5(nu) = '7c77b5c0680c3725a2735b53fa2b69ca' then
    return;
  end if;
  fore := replace(nu,
    $n$  -- 386: ett nej efter 386:s installation får ett nytt försök eller ett ärende hos claude, ingen ägarfråga.
  if zeus_baslinje_omforsok_galler_386(bp.id) then return null; end if;
  if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;
$n$,
    $o$  if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;
$o$);
  if md5(fore) is distinct from '7c77b5c0680c3725a2735b53fa2b69ca' then
    raise exception '386 rollback: zeus_baslinjehinder_fraga_270 blev inte källan före 386 (md5 %)', md5(fore);
  end if;
  execute fore;
end
$fraga386$;

do $sjalvtest352$
declare
  fn constant regprocedure := 'public.zeus_selftest_underlag_ide_352()'::regprocedure;
  nu text := pg_get_functiondef(fn);
  fore text;
begin
  if md5(nu) = '1443d3ed3f2be29b27e20d5b2d407af3' then
    return;
  end if;
  fore := nu;
  fore := replace(fore, $n$'a15fff97f91a08d7501bb62825a52e7b'$n$, $o$'8f2bb4a62454a6f0a43f7fe7135b641f'$o$);
  fore := replace(fore,
    $n$'3. citaten: nuläget och syftet beläggs ur ide/kort; nuläget också ordagrant ur ide/efterfragan (386), syftet inte; ett påhittat citat nekas',$n$,
    $o$'3. citaten: nuläget och syftet beläggs ur ide/kort, inte ur ide/efterfragan; ett påhittat citat nekas',$o$);
  fore := replace(fore,
    $n$      -- Efterfrågan (webbcitat ur idéns research) belägger inte syftet, men nuläget ordagrant (386) och annat.
      if m[3] is null and zeus_pastaende_kontroll(pi, 1, 'nulage.finns', jsonb_build_object('text', 'Omvärlden: en förebild har många stjärnor.',
           'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat', 'Appen har redan tiotusen stjärnor på GitHub'))), true) <> 1 then
        m[3] := 'ett ordagrant citat ur efterfrågan belade inte nuläget (386)';
      end if;
      begin
        perform zeus_pastaende_kontroll(pi, 1, 'nulage.finns', jsonb_build_object('text', 'Ett påhittat påstående.',
          'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'ide/efterfragan', 'citat', 'Appen har redan tiotusen betalande kunder i Sverige'))), true);
        m[3] := coalesce(m[3], 'ett påhittat citat ur efterfrågan godtogs för nuläget');
      exception when others then
        if sqlerrm not like 'zeus_spärr: citatet "Appen har redan tiotusen betalande%" står inte i ide/efterfragan' then
          m[3] := coalesce(m[3], 'det påhittade citatet ur efterfrågan nekades av annat skäl: ' || sqlerrm);
        end if;
      end;
      foreach fn in array array['primart_syfte'] loop
$n$,
    $o$      -- Efterfrågan (webbcitat ur idéns research) belägger inte nuläget eller syftet, men får beläggas för annat.
      foreach fn in array array['nulage.finns', 'primart_syfte'] loop
$o$);
  if md5(fore) is distinct from '1443d3ed3f2be29b27e20d5b2d407af3' then
    raise exception '386 rollback: zeus_selftest_underlag_ide_352 blev inte källan före 386 (md5 %)', md5(fore);
  end if;
  execute fore;
end
$sjalvtest352$;

do $citat386$
declare
  fn constant regprocedure := 'public.zeus_pastaende_kontroll(uuid,integer,text,jsonb,boolean)'::regprocedure;
  nu text := pg_get_functiondef(fn);
  fore text;
begin
  if md5(nu) = '8f2bb4a62454a6f0a43f7fe7135b641f' then
    return;
  end if;
  fore := replace(replace(nu,
    $n$    -- 386: nuläget (inte syftet) får också beläggas ordagrant ur ide/efterfragan, som bara databasen skriver.
$n$, ''),
    $n$                      and (u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort')
                           or (u.kalla = 'ide' and u.sokvag = 'ide/efterfragan' and p_falt like 'nulage.%')
                           or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))
$n$,
    $o$                      and (u.kalla in ('repo', 'agarfil') or (u.kalla = 'ide' and u.sokvag = 'ide/kort') or not (p_falt like 'nulage.%' or p_falt = 'primart_syfte'))
$o$);
  if md5(fore) is distinct from '8f2bb4a62454a6f0a43f7fe7135b641f' then
    raise exception '386 rollback: zeus_pastaende_kontroll blev inte källan före 386 (md5 %)', md5(fore);
  end if;
  execute fore;
end
$citat386$;

drop function if exists public.zeus_selftest_baslinje_omforsok_386();
drop function if exists public.zeus_baslinje_omforsok_svep_386();
drop function if exists public.zeus_projektanalys_omforsok_386();
drop function if exists public.zeus_baslinje_omforsok_hantera_386(uuid);
drop function if exists public.zeus_baslinje_omforsok_galler_386(uuid);
drop function if exists public.zeus_baslinje_omforsok_fran_386();
