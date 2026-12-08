-- Återställ 429: kallhindret tillbaka till 250:s källa (exakt omvänd textborttagning) och 429:s två funktioner bort.
-- Källan ska vara 429:s eller redan den gamla, annars stoppar återställningen. Kan köras igen. Ingen driftdata rörs.
-- Utan 429 ger ett antagande med blanksteg åter hindret ogiltig_sokvag (Vattens plan 07aa854b del 4 väntar då igen).
do $ater429$
declare
  k_bort constant text :=
       E'  -- 429 (Tobias 2026-12-08: ett antagande ska inte kräva en fil): ett antagande med blanksteg är fritext och tas\n'
    || E'  -- bort innan kontrollerna. En sökväg har aldrig blanksteg (185), så andra antaganden prövas som förut.\n'
    || E'  p_del := zeus_byggdel_antaganden_429(p_del);\n';
  v_def text;
  v text;
begin
  v_def := pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure);
  if strpos(v_def, k_bort) > 0 then
    if (length(v_def) - length(replace(v_def, k_bort, ''))) / length(k_bort) <> 1 then
      raise exception 'återställning 429: 429:s insättning står mer än en gång i zeus_byggdel_kallhinder. Ingenting ändrat.';
    end if;
    execute replace(v_def, k_bort, '');
  end if;
  v := md5(pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure));
  if v is distinct from '5839e39881a11a0350c2f13124b8bec8' then
    raise exception 'återställning 429: zeus_byggdel_kallhinder har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;
end $ater429$;
drop function if exists public.zeus_selftest_antaganden_fritext_429();
drop function if exists public.zeus_byggdel_antaganden_429(jsonb);
