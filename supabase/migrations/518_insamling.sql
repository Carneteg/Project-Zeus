-- #1540, efter 516. Kör i transaktion. Ingen historisk inläsning.
-- Sammanfattningen läses bara för det fasta K1-beskedet i cloud/projektpr.py.
create function public.zeus_lardom_klass_518(resultat text, signatur text, sammanfattning text)
returns text language sql immutable set search_path = pg_catalog, public, pg_temp as $kod$
  select case when resultat in ('fel','underkand') and signatur='ovrigt'
                   and starts_with(sammanfattning,'K1 stoppar publicering. ')
              then 'publicering_k1'
              else public.zeus_lardom_klass_510(resultat,signatur) end
$kod$;
revoke all on function public.zeus_lardom_klass_518(text,text,text) from public, anon, authenticated, service_role;

-- Endast vid misslyckad återkallelse. Separat lås från 510, ingen projekttext.
create table public.zeus_lardom_sparr_518 (forsok_id bigint primary key);
alter table public.zeus_lardom_sparr_518 enable row level security;
revoke all on public.zeus_lardom_sparr_518 from public, anon, authenticated, service_role;

alter table public.zeus_lardom_belagg_510
  drop constraint zeus_lardom_belagg_510_kod_check,
  add constraint zeus_lardom_belagg_510_kod_check
    check (kod in ('ci_verifiering','ci_infrastruktur','slutkvitto','orderkrav','publicering_k1'));

-- Ändra bara kända funktionskroppar. Behåll 510:s ägare och rättigheter.
do $byt$
declare
  bakat constant boolean := false;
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

-- Loggarens behörighet räcker. Ge inte andra skrivare nya rättigheter.
create function public.zeus_lardom_samla_518()
returns trigger language plpgsql security invoker
set search_path = pg_catalog, public, pg_temp
set lock_timeout = '250ms' as $samla$
begin
  if tg_op = 'INSERT' then
    if new.roll = 'bygg' and new.uppgiftstyp = 'bygg' and new.testfall is false
       and new.resultat in ('underkand','fel') then
      perform public.zeus_lardom_registrera_510(new.id);
    end if;
  elsif row(old.id,old.project_id,old.order_id,old.task_id,old.roll,old.uppgiftstyp,
            old.testfall,old.resultat,old.felsignatur)
     is distinct from
        row(new.id,new.project_id,new.order_id,new.task_id,new.roll,new.uppgiftstyp,
            new.testfall,new.resultat,new.felsignatur)
     or public.zeus_lardom_klass_518(old.resultat,old.felsignatur,old.sammanfattning)
        is distinct from public.zeus_lardom_klass_518(new.resultat,new.felsignatur,new.sammanfattning) then
    -- En ändrad källa får inte återanvända tidigare stöd, ens om den ändras tillbaka.
    -- 510 behåller nyckeln även efter återkallelse. Ingen ny röst vid omklassning.
    begin
      perform public.zeus_lardom_aterkalla_510(old.id);
    exception when others then
      -- En låst rad får inte återfå stöd när källan ändras tillbaka.
      insert into public.zeus_lardom_sparr_518(forsok_id) values(old.id)
        on conflict (forsok_id) do nothing;
      raise warning '518: separat spärr för återkallelse (%)', sqlstate;
    end;
  end if;
  return null;
exception when others then
  -- Bara insamlingen rullas tillbaka. Ingen feltext med projektdata.
  raise warning '518: insamlingen misslyckades (%)', sqlstate;
  return null;
end $samla$;
revoke all on function public.zeus_lardom_samla_518() from public, anon, authenticated, service_role;

create trigger zeus_lardom_samla_518
after insert or update on public.zeus_forsok
for each row execute function public.zeus_lardom_samla_518();

create function public.zeus_selftest_insamling_518()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = pg_catalog, public, pg_temp as $prov$
  select 'Planering', count(*)=4 and bool_and(ok is true), '516 med 510'
    from public.zeus_selftest_planeringsrad_516()
  union all
  select 'Försökslogg', exists (
    select from pg_trigger where tgrelid='public.zeus_forsok'::regclass
      and tgname='zeus_lardom_samla_518' and tgenabled='O' and tgtype=21
      and tgfoid='public.zeus_lardom_samla_518()'::regprocedure
  ), 'AFTER INSERT OR UPDATE per rad'
  union all
  select 'Behörighet', not exists (
    select from unnest(array['anon','authenticated','service_role']) r
    cross join unnest(array['public.zeus_lardom_klass_518(text,text,text)','public.zeus_lardom_samla_518()','public.zeus_selftest_insamling_518()']) f
    where has_function_privilege(r,f,'EXECUTE')
       or has_table_privilege(r,'public.zeus_lardom_sparr_518','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
       or has_any_column_privilege(r,'public.zeus_lardom_sparr_518','SELECT,INSERT,UPDATE,REFERENCES')
  ) and (select relrowsecurity from pg_class where oid='public.zeus_lardom_sparr_518'::regclass)
    and not (select prosecdef from pg_proc where oid='public.zeus_lardom_samla_518()'::regprocedure), 'intern'
$prov$;
revoke all on function public.zeus_selftest_insamling_518() from public, anon, authenticated, service_role;

do $kontroll$
begin
  if (select count(*) from public.zeus_selftest_insamling_518() where ok) <> 3 then
    raise exception '518: självtest underkänt';
  end if;
end $kontroll$;
