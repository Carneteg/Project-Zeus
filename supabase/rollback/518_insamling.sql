-- Kör i transaktion före rollback av 516. Sparade belägg tillhör 510.
drop trigger zeus_lardom_samla_518 on public.zeus_forsok;
drop function public.zeus_lardom_samla_518();
drop function public.zeus_selftest_insamling_518();
-- För över spärrarna innan 510:s ordinarie läsning återställs.
-- Vid fel avbryts hela återställningen, inklusive borttagningen av triggern.
do $sparr$
begin
  perform public.zeus_lardom_aterkalla_510(s.forsok_id) from public.zeus_lardom_sparr_518 s;
  if exists (select from public.zeus_lardom_sparr_518 s
             join public.zeus_lardom_belagg_510 b using (forsok_id) where b.aktiv) then
    raise exception '518: ej verkställd spärr';
  end if;
end $sparr$;

-- Ändra bara kända funktionskroppar. Behåll 510:s ägare och rättigheter.
do $byt$
declare
  bakat constant boolean := true;
  rad record;
  fn regprocedure;
  kropp text;
  ny text;
begin
  for rad in select * from (values
    ('public.zeus_lardom_klass_510(text,text)', '9a60e64f57ddeb6ee3c71c45c430ba21', '8a7c7b595077c345453faec5a3d36931',
     $s$when 'ci_rod' then 'ci_verifiering'$s$, $s$when 'blockerad' then 'orderkrav'
      when 'ci_rod' then 'ci_verifiering'$s$),
    ('public.zeus_lardom_kalla_510(bigint)', '1138591fed48c926ff5acb3e8c5be685', 'fac36ec2006bc1c96a69987b29de9e36',
     $s$public.zeus_lardom_klass_510(f.resultat,f.felsignatur)$s$, $s$case when not exists (select from public.zeus_lardom_sparr_518 s where s.forsok_id=f.id)
              then public.zeus_lardom_klass_518(f.resultat,f.felsignatur,f.sammanfattning) end$s$),
    ('public.zeus_lardom_regel_510(text)', '080782535764df11a257da3d10abe774', '880898c8b2005f9e7e6ab202a3ad63d9',
     $s$select case p_kod$s$, $s$select case p_kod
    when 'orderkrav' then 'Kontrollera före beställning att varje krav kan uppfyllas inom orderns sökvägar och klarar de låsta kravproven.'
    when 'publicering_k1' then 'Ta med avsändare, standardsidor, metadata och målytor i planen från början.'$s$),
    ('public.zeus_selftest_gemensamma_lardomar_510()', '70bcafc05f5ea47024b551c30987e9ca', '9504b63b38c267387e8ca7e08feddf9e',
     $s$, 'fast lista'$s$, $s$
    and public.zeus_lardom_klass_510('fel','blockerad') is not distinct from 'orderkrav'
    and public.zeus_lardom_klass_518('underkand','ovrigt','K1 stoppar publicering. prov') is not distinct from 'publicering_k1'
    and public.zeus_lardom_klass_518('fel','miljo','K1 stoppar publicering. prov') is null
    and public.zeus_lardom_klass_518('godkand','ovrigt','K1 stoppar publicering. prov') is null
    and public.zeus_lardom_klass_518('underkand','ovrigt','K1 stoppar publicering! prov') is null
    and public.zeus_lardom_regel_510('orderkrav') is not null
    and public.zeus_lardom_regel_510('publicering_k1') is not null, 'fast lista'$s$)
  ) v(namn, fore, efter, gammal, ersattning) loop
    fn := rad.namn::regprocedure;
    select prosrc into strict kropp from pg_proc where oid=fn;
    if md5(kropp) <> (case when bakat then rad.efter else rad.fore end) then
      raise exception '518: oväntad källa för %', fn;
    end if;
    ny := case when bakat then replace(kropp,rad.ersattning,rad.gammal)
               else replace(kropp,rad.gammal,rad.ersattning) end;
    execute replace(pg_get_functiondef(fn),kropp,ny);
    if (select md5(prosrc) from pg_proc where oid=fn) <> (case when bakat then rad.fore else rad.efter end) then
      raise exception '518: fel slutversion för %', fn;
    end if;
  end loop;
end $byt$;
drop table public.zeus_lardom_sparr_518;
drop function public.zeus_lardom_klass_518(text,text,text);

-- Bevara befintliga koder och möjligheten att återkalla dem. Återställd
-- 510 kan varken skapa eller visa de två koderna, även med kvarvarande rader.
do $bevara$
begin
  lock table public.zeus_lardom_belagg_510 in access exclusive mode;
  if not exists (select from public.zeus_lardom_belagg_510 where kod in ('orderkrav','publicering_k1')) then
    alter table public.zeus_lardom_belagg_510
      drop constraint zeus_lardom_belagg_510_kod_check,
      add constraint zeus_lardom_belagg_510_kod_check
        check (kod in ('ci_verifiering','ci_infrastruktur','slutkvitto'));
  end if;
end $bevara$;
do $kontroll$
begin
  if (select count(*) from public.zeus_selftest_planeringsrad_516() where ok) <> 4 then
    raise exception '518: kontrollera 516 efter återställning';
  end if;
end $kontroll$;
