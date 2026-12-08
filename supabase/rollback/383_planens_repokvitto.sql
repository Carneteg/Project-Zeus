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
  fore constant text := '43d873ed4eebb1575adfe22750d59f5e';
  efter constant text := '1d20d90b132ec8b26d49bc13a173b2dc';
  plan regprocedure := 'public.zeus_byggplan_kalla_327(jsonb)'::regprocedure;
  prov regprocedure := 'public.zeus_selftest_kallrepo_import_330()'::regprocedure;
  -- 330 bär 327:s ursprungliga kontrollsumma även efter 425, som lägger till en andra.
  plan_fore constant text := '293098611e9dcbee8b59138dc074cb4c';
  plan_efter constant text := 'b2d8e67a045cf919b7c25aba8260efaf';
  plan_425_fore constant text := '52de19078d0bf309ed82a4f5a6c9e0bc';
  plan_425_efter constant text := '4e23f9276c4cb432c35cfd58e39b25d1';
  par record;
  startpos int := strpos(v, '  -- 383: privat repo');
  slutpos int := strpos(v, '  limit 1');
begin
  select * into par from (values
    (plan_fore, plan_efter, 'a0e7c42dc732af613e8e132200460e73', '051237b6ecdc9989d6ce13e4270614d9'),
    (plan_425_fore, plan_425_efter, '624eacba63d3d714e7354411d413c76f', 'a8567a12fc75b6e9534bfffa25efba04')
  ) p(plan_fore, plan_efter, prov_fore, prov_efter)
  where p.plan_efter = md5(pg_get_functiondef(plan)) and p.prov_efter = md5(pg_get_functiondef(prov));
  if not found or md5(v) <> efter or startpos = 0 or slutpos <= startpos then
    raise exception '383: oväntad källgrind eller källpar för 327 och 330 före återställning';
  end if;
  execute overlay(v placing '' from startpos for slutpos - startpos);
  execute replace(pg_get_functiondef(plan), efter, fore);
  execute replace(replace(replace(pg_get_functiondef(prov), efter, fore),
                          plan_efter, plan_fore), plan_425_efter, plan_425_fore);
  if md5(pg_get_functiondef(f)) <> fore or md5(pg_get_functiondef(plan)) <> par.plan_fore
     or md5(pg_get_functiondef(prov)) <> par.prov_fore then
    raise exception '383: oväntade källor efter återställning';
  end if;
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
