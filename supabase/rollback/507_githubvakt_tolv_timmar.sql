-- 507: gränsen för GitHub-vaktens hjärtslag tillbaka till två timmar, ordagrant som före 507, och självtestet bort.
-- Stoppar om en senare migration har ändrat funktionen. Inga rader rörs. Kör i en transaktion. En andra körning ändrar
-- ingenting.
do $ater507$
declare
  k text;
begin
  if to_regprocedure('public.zeus_selftest_githubvakt_507()') is null then
    return;
  end if;
  k := pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure);
  if md5(k) <> '57d1cbb26b53d1c63a8b53d597dc70fc' then
    raise exception '507: oväntad version av zeus_morgonrapport_476';
  end if;
  k := replace(k, $a507$event_type='action_puls_476')<=now()-interval '12 hours'$a507$, $b507$event_type='action_puls_476')<=now()-interval '2 hours'$b507$);
  execute k;
  if md5(pg_get_functiondef('public.zeus_morgonrapport_476()'::regprocedure)) <> 'd96b60d55f01ae5d87a4e06bbaed576a' then
    raise exception '507: fick inte den förväntade versionen av zeus_morgonrapport_476';
  end if;
end $ater507$;
drop function if exists public.zeus_selftest_githubvakt_507();
