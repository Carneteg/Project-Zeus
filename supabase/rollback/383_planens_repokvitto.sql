-- Ta bort X6:s grind och den tillhörande commitbindningen.
-- Kör hela filen i en transaktion. Spärra nya reservationer under återställningen.
lock table public.zeus_planrepo_383 in access exclusive mode;

drop function public.zeus_planrepo_forlagg_383();
drop trigger zeus_projekt_infra_repokvitto_383 on public.zeus_projekt_infra;
drop function public.zeus_projekt_infra_repokvitto_383();
drop trigger zeus_byggplaner_z_repokvitto_383 on public.zeus_byggplaner;
drop function public.zeus_byggplan_repokvitto_383();
drop function public.zeus_selftest_planens_repokvitto_383();
alter table public.zeus_byggplaner drop column repo_last_sha;

do $kallrepo383$
declare
  f regprocedure := 'public.zeus_projekt_kallrepo(uuid)'::regprocedure;
  v text := pg_get_functiondef(f);
  efter text := md5(v);
  fore constant text := '43d873ed4eebb1575adfe22750d59f5e';
  v_byggplan regprocedure := 'public.zeus_byggplan_kalla_327(jsonb)'::regprocedure;
  efter_byggplan text := md5(pg_get_functiondef(v_byggplan));
  fore_byggplan constant text := '293098611e9dcbee8b59138dc074cb4c';
  v_test regprocedure := 'public.zeus_selftest_kallrepo_import_330()'::regprocedure;
  startpos int := strpos(v, '  -- 383: privat repo');
  slutpos int := strpos(v, '  limit 1');
begin
  if startpos = 0 or slutpos <= startpos then raise exception '383: källgrinden kan inte återställas'; end if;
  v := overlay(v placing '' from startpos for slutpos - startpos);
  if md5(v) <> fore then raise exception '383: okänd källa för återställning'; end if;
  execute v;
  execute replace(pg_get_functiondef(v_byggplan), efter, fore);
  if md5(pg_get_functiondef(v_byggplan)) <> fore_byggplan
     or strpos(pg_get_functiondef(v_test), efter_byggplan) = 0 then
    raise exception '383: okänd version av planens källkontroll eller importens självtest';
  end if;
  execute replace(replace(pg_get_functiondef(v_test), efter, fore), efter_byggplan, fore_byggplan);
end
$kallrepo383$;
drop function public.zeus_planrepo_resultat_383(uuid,uuid,bigint,jsonb);
drop function public.zeus_planrepo_kontrollera_383(uuid,uuid,bigint);
drop function public.zeus_planrepo_ta_383(bigint);
drop function public.zeus_planrepo_mal_383(uuid);
-- Behåll markören i den stängda tabellen om ett repo kan vara delvis skapat.
-- En ominstallation återanvänder då samma markör. Tabellen är otillgänglig för API-rollerna.
do $kvitton$
begin
  if not exists (select 1 from public.zeus_planrepo_383 where sha is null) then
    drop table public.zeus_planrepo_383;
  end if;
end
$kvitton$;
