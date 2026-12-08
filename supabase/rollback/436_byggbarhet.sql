-- Återställ 436: kallhindret tillbaka till 429:s källa (exakt omvänd textändring), 436:s funktioner och inställningen bort.
-- Källan ska vara 436:s eller redan den gamla, annars stoppar återställningen. Kan köras igen. Ingen driftdata rörs utom
-- inställningsraden byggbarhet.aktiv, som 436 själv lade in.
do $ater436$
declare
  k_bort constant text :=
       E'  -- 436 (Tobias 2026-12-08 "Förslag 1–3"): klart-när som byggaren inte kan uppfylla blir ett hinder före ordern.\n'
    || E'  if zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya))) is not null then\n'
    || E'    return zeus_byggdel_obyggbar_436(p_del || jsonb_build_object(''nya'', to_jsonb(v_nya)));\n'
    || E'  end if;\n';
  v_def text;
  v text;
begin
  v_def := pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure);
  if strpos(v_def, k_bort) > 0 then
    if (length(v_def) - length(replace(v_def, k_bort, ''))) / length(k_bort) <> 1 then
      raise exception 'återställning 436: 436:s insättning står mer än en gång i zeus_byggdel_kallhinder. Ingenting ändrat.';
    end if;
    execute replace(v_def, k_bort, '');
  end if;
  v := md5(pg_get_functiondef('public.zeus_byggdel_kallhinder(uuid,jsonb)'::regprocedure));
  if v is distinct from '8a04906de3a98472c84791bbf06d4990' then
    raise exception 'återställning 436: zeus_byggdel_kallhinder har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;
end $ater436$;
drop function if exists public.zeus_selftest_byggbarhet_436();
drop function if exists public.zeus_byggdel_obyggbar_436(jsonb);
drop function if exists public.zeus_byggdel_obyggbar_regler_436(jsonb);
delete from public.zeus_installningar where nyckel = 'byggbarhet.aktiv';
