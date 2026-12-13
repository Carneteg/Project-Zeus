-- Kör i en transaktion. Återställ exakt 211 och 250, inga planrader.
do $ater446$
declare
  f text := pg_get_functiondef('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)'::regprocedure);
  o text := pg_get_functiondef('public.zeus_byggdel_omplanera(uuid,uuid,jsonb)'::regprocedure);
begin
  if md5(f) <> 'ca9d927dc3df272f2509d06bff1c47cd' or md5(o) <> '81608bd7f6bf88d82e1b71ed67d0b91c'
     or md5(pg_get_functiondef('public.zeus_gap_steg_446(uuid,jsonb,jsonb)'::regprocedure))
        is distinct from '3e481fa231d4af3fd882a4147b822fed'
     or md5(pg_get_functiondef('public.zeus_selftest_gap_steg_446()'::regprocedure))
        is distinct from '3c6a207098f8e0af033445e798b4d5a8' then
    raise exception '446: oväntad källa, avbryter återställningen';
  end if;
  execute replace(f, E'\n  perform zeus_gap_steg_446(p_projekt, case when p_task is not null then p_delar end, p_delar);', '');
  execute replace(o,
$del$    if exists (select 1 from jsonb_array_elements(pl.delar) x where x ? 'gap_steg') then
      perform zeus_gap_steg_446(pl.project_id, pl.delar, jsonb_build_array(gammal));
    end if;
    ny := jsonb_strip_nulls(jsonb_build_object(
      'gap_steg', gammal -> 'gap_steg',$del$,
    '    ny := jsonb_strip_nulls(jsonb_build_object(');
  if md5(pg_get_functiondef('public.zeus_byggplan_foresla(uuid,jsonb,text,uuid)'::regprocedure))
        is distinct from '787405fb1163d2b3794645b546a33c1a'
     or md5(pg_get_functiondef('public.zeus_byggdel_omplanera(uuid,uuid,jsonb)'::regprocedure))
        is distinct from '1cb7198f762f07e8e62e5a3fe8cf551a' then
    raise exception '446: återställningen gav fel källa';
  end if;
end $ater446$;
drop function public.zeus_selftest_gap_steg_446();
drop function public.zeus_gap_steg_446(uuid,jsonb,jsonb);
