-- Återställning av 421: 416:s två källor ordagrant (omvänd exakt textersättning med källkontroll före och efter) och
-- 421:s självtest bort. Kan köras flera gånger: utan 421 ändras inget. Återställ 421 före 416.
do $aterstall421$
declare
  f_a constant regprocedure := 'public.zeus_radslag_avgor_416(uuid)'::regprocedure;
  f_s constant regprocedure := 'public.zeus_selftest_radslag_416()'::regprocedure;
  a_ny constant text := $n$  elsif ka ->> 'val' = kb ->> 'val' and not v_affar and v_mandat then
    v_status := 'enig';
    v_res := ka ->> 'val';
  elsif not v_affar and v_mandat then
    -- 421: oeniga i en fråga som inte är en affärsfråga, inom mandatet: samma projekts projekt-vd avgör, inte ägaren.
    v_status := 'ofullstandigt';
    v_orsaker := v_orsaker || ('oeniga: A valde ' || (ka ->> 'val') || ', B valde ' || (kb ->> 'val'));
    select x ->> 'text' into v_alt_a from jsonb_array_elements(r.alternativ) x where x ->> 'id' = ka ->> 'val';
    select x ->> 'text' into v_alt_b from jsonb_array_elements(r.alternativ) x where x ->> 'id' = kb ->> 'val';
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'radslag', 'signatur', 'radslag:' || r.id,
      'rubrik', left('Rådslaget är oenigt (' || r.kategori || '): ' || (r.fraga ->> 'rubrik'), 200),
      'beskrivning', left((r.fraga ->> 'beskrivning') || E'\n\nLinje A (' || r.familjer[1] || '): ' || coalesce(v_alt_a, '-')
                          || E'\nA motiverar: ' || coalesce(zeus_roll_svar_415(ta.id) -> 'svar' ->> 'motivering', '-')
                          || E'\nLinje B (' || r.familjer[2] || '): ' || coalesce(v_alt_b, '-')
                          || E'\nB motiverar: ' || coalesce(zeus_roll_svar_415(tb.id) -> 'svar' ->> 'motivering', '-'), 4000),
      'ansvarig', 'zeus',
      'nasta_atgard', 'Projekt-vd avgör frågan inom projektets mandat; det är ingen ägarfråga. Rådslaget verkställer inget.',
      'project_id', r.project_id, 'task_id', r.task_a,
      'underlag', jsonb_build_object('radslag', r.id, 'kategori', r.kategori, 'val_a', ka ->> 'val', 'val_b', kb ->> 'val',
                                     'orsaker', to_jsonb(v_orsaker))));
  else
$n$;
  a_gammal constant text := $g$  elsif ka ->> 'val' = kb ->> 'val' and not v_affar and v_mandat then
    v_status := 'enig';
    v_res := ka ->> 'val';
  else
$g$;
  s_ny constant text := $n$zeus_radslag_starta(pid, 'kanal', fr, alt, 'zeus', 'selftest:2', null)$n$;
  s_gammal constant text := $g$zeus_radslag_starta(pid, 'teknik', fr, alt, 'zeus', 'selftest:2', null)$g$;
  v text;
begin
  if to_regprocedure('public.zeus_selftest_radslag_teknik_421()') is null then
    raise notice '421 är inte installerad; ingenting ändrat.';
    return;
  end if;
  if md5(pg_get_functiondef(f_a)) is distinct from '0418f546f9275fbd73b3974b9461dccc'
     or md5(pg_get_functiondef(f_s)) is distinct from '3752d42ab377740ca0eb59884892fc57' then
    raise exception 'zeus_spärr: återställning 421: källorna är inte 421:s (avgörandet %, självtestet %). Ingenting ändrat.',
      md5(pg_get_functiondef(f_a)), md5(pg_get_functiondef(f_s));
  end if;
  v := pg_get_functiondef(f_a);
  execute replace(v, a_ny, a_gammal);
  v := pg_get_functiondef(f_s);
  execute replace(v, s_ny, s_gammal);
  if md5(pg_get_functiondef(f_a)) is distinct from '8fae86caf01cd3d37408fd0450918946'
     or md5(pg_get_functiondef(f_s)) is distinct from '2fc2def79e5317473daeac694cb4e2b9' then
    raise exception 'zeus_spärr: återställning 421: 416:s källor blev inte ordagranna.';
  end if;
  drop function public.zeus_selftest_radslag_teknik_421();
end $aterstall421$;
