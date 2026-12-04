-- Återställ 409: zeus_plan_omforsok_356, zeus_nasta_plan_lagg och zeus_byggplan_planera får tillbaka 400:s respektive
-- 356:s källa (md5 0530a48b2a83a0a4dffb9762ceb924f3, 9146c01989a2a2ff639d33c24a365c74, 2c54584a06859209526e56fe1aa4f5ed),
-- 400:s självtest sina md5-värden (1a203a7acaf419da89be14648f3fc4a5), och 409:s funktioner tas bort. Exakta omvända
-- textersättningar; varje källa ska vara 409:s eller redan den gamla, annars ändras ingenting. Kan köras igen.
-- Det som 409 redan har gjort bevaras som historik: ärenden byggplan356:<projekt> som ligger hos zeus (ansvarig, klass,
-- rubrik och nästa åtgärd), händelserna byggplan_tekniskt_stopp_409 och planeringsuppdrag som lades efter ett tekniskt
-- stopp. Efter återställningen behandlar 356 och 400 ett tekniskt stopp som före 409.
do $ater409$
declare
  f regprocedure;
  v text;
  o_gammal1 constant text := $g$    return jsonb_build_object('nekad', false, 'tillats', true, 'max', v_max);
  end if;
$g$;
  o_ny1 constant text := $n$    return jsonb_build_object('nekad', false, 'tillats', true, 'max', v_max);
  end if;
  -- 409: kvot, otillgänglighet och policyspärr är inget nekat planförslag; läget räknas ur projektets och uppdragets
  -- egna rader, aldrig ur Växelns färskaste rankning i arbetsytan.
  if zeus_plan_tekniskt_stopp_409(v_senaste) then
    return zeus_plan_vantelage_409(p_projekt, v_senaste);
  end if;
$n$;
  o_gammal2 constant text := $g$and not zeus_plan_verifierarfel_400(t.id)$g$;
  o_ny2 constant text := $n$and not zeus_plan_verifierarfel_400(t.id) and not zeus_plan_tekniskt_stopp_409(t.id)$n$;
  o_gammal3 constant text := $g$                            'val_belagt', v_belagt);$g$;
  o_ny3 constant text := $n$                            'val_belagt', v_belagt, 'stopp', zeus_plan_stopp_409(v_senaste));  -- 409$n$;
  l_gammal constant text := $g$    v_mal := v_mal || E'\n\nOmförsök (356): förra planförslaget för projektet nekades ('
             || left(coalesce(v_nekat, 'okänd orsak'), 200) || '). Avsluta svaret med planen i ett enda JSON-block '
             || 'mellan ```json och ``` enligt formatet ovan. En sammanfattning utan blocket nekas igen.';$g$;
  l_ny constant text := $n$    if v356 ->> 'stopp' in ('kvot', 'otillganglig', 'policy', 'verifierare') then  -- 409
      v_mal := v_mal || E'\n\nOmförsök (356): förra planeringsuppdraget för projektet stoppades av ett tekniskt fel ('
               || (v356 ->> 'stopp') || ', 409); inget planförslag underkändes. Avsluta svaret med planen i ett enda '
               || 'JSON-block mellan ```json och ``` enligt formatet ovan.';
    else
    v_mal := v_mal || E'\n\nOmförsök (356): förra planförslaget för projektet nekades ('
             || left(coalesce(v_nekat, 'okänd orsak'), 200) || '). Avsluta svaret med planen i ett enda JSON-block '
             || 'mellan ```json och ``` enligt formatet ovan. En sammanfattning utan blocket nekas igen.';
    end if;$n$;
  p_gammal constant text := $g$      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
$g$;
  p_ny constant text := $n$      perform zeus_plan_arende_356(r.id, zeus_plan_omforsok_356(r.id), null);
    end loop;
    perform zeus_plan_arenden_409();  -- 409: ett tekniskt stopp ligger hos zeus
$n$;
begin
  -- Kontroll först: ingenting ändras vid en okänd källa.
  if md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure))
       not in ('aa78a356371fe2c50a39de2ef61488de', '0530a48b2a83a0a4dffb9762ceb924f3')
     or md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure))
       not in ('f8440cef727c817ee97527c84208e5de', '9146c01989a2a2ff639d33c24a365c74')
     or md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure))
       not in ('53b6561d56b6155df1ec24c6b43f94dd', '2c54584a06859209526e56fe1aa4f5ed')
     or md5(pg_get_functiondef('public.zeus_selftest_g0_kedja_400()'::regprocedure))
       not in ('b604d8a0f4eeadd46faddfe5462aa2dd', '1a203a7acaf419da89be14648f3fc4a5') then
    raise exception '409 återställning: oväntad källa; ingenting ändrat';
  end if;

  f := 'public.zeus_plan_omforsok_356(uuid)'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = 'aa78a356371fe2c50a39de2ef61488de' then
    execute replace(replace(replace(v, o_ny3, o_gammal3), o_ny2, o_gammal2), o_ny1, o_gammal1);
  end if;
  f := 'public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = 'f8440cef727c817ee97527c84208e5de' then
    execute replace(v, l_ny, l_gammal);
  end if;
  f := 'public.zeus_byggplan_planera()'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = '53b6561d56b6155df1ec24c6b43f94dd' then
    execute replace(v, p_ny, p_gammal);
  end if;
  f := 'public.zeus_selftest_g0_kedja_400()'::regprocedure;
  v := pg_get_functiondef(f);
  if md5(v) = 'b604d8a0f4eeadd46faddfe5462aa2dd' then
    execute replace(replace(v, 'aa78a356371fe2c50a39de2ef61488de', '0530a48b2a83a0a4dffb9762ceb924f3'),
                    '53b6561d56b6155df1ec24c6b43f94dd', '2c54584a06859209526e56fe1aa4f5ed');
  end if;

  if md5(pg_get_functiondef('public.zeus_plan_omforsok_356(uuid)'::regprocedure)) <> '0530a48b2a83a0a4dffb9762ceb924f3'
     or md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)) <> '9146c01989a2a2ff639d33c24a365c74'
     or md5(pg_get_functiondef('public.zeus_byggplan_planera()'::regprocedure)) <> '2c54584a06859209526e56fe1aa4f5ed'
     or md5(pg_get_functiondef('public.zeus_selftest_g0_kedja_400()'::regprocedure)) <> '1a203a7acaf419da89be14648f3fc4a5' then
    raise exception '409 återställning: källorna blev inte 400:s och 356:s';
  end if;
end $ater409$;

drop function if exists public.zeus_selftest_planstopp_409();
drop function if exists public.zeus_plan_arenden_409();
drop function if exists public.zeus_plan_vantelage_409(uuid, uuid);
drop function if exists public.zeus_plan_tekniskt_stopp_409(uuid);
drop function if exists public.zeus_plan_stopp_409(uuid);
