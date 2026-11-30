-- Ta bort X6:s grind och den tillhörande commitbindningen.
drop trigger zeus_byggplaner_z_repokvitto_383 on public.zeus_byggplaner;
drop function public.zeus_byggplan_repokvitto_383();
drop function public.zeus_selftest_planens_repokvitto_383();
alter table public.zeus_byggplaner drop column repo_last_sha;
