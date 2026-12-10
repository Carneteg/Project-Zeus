-- Återställ 440: zeus_projektledare_mal och zeus_projektledare_steg_390 tillbaka till 425:s läge (exakt omvända
-- textändringar), 410:s och 425:s självtester tillbaka till sina md5-värden, och 440:s självtest bort.
-- Källan ska vara 440:s eller redan den gamla, annars stoppar återställningen. Kan köras igen. Ingen driftdata rörs.
-- Utan 440 kapas hela underlaget åter vid 10 000 tecken (även tidigare beslut) och visar inte om ett beslut blev utfört, och en omkörning som nattfönstret nekade
-- väntar till uppföljningen, som förut.
-- Ordning: återställ 440 före 425 (425:s återställning kräver 425:s md5 för zeus_projektledare_steg_390).
do $ater440$
declare
  m_bort constant text := $n$                                                 'id', d.id, 'verkstalld', d.verkstalld,
                                                 'utfall', (select jsonb_build_object('orsak', e.data ->> 'orsak',
                                                     'detalj', left(e.data ->> 'detalj', 200), 'tid', e.created_at)
                                                   from agent_events e
                                                  where e.event_type in ('projektledare_agerar_425', 'projektledare_steg_390')
                                                    and e.data ->> 'beslut' = d.id::text
                                                    and e.data ->> 'project_id' = p_project::text
                                                  order by e.event_type = 'projektledare_agerar_425' desc, e.created_at desc, e.id desc
                                                  limit 1),  -- 440
$n$;
  t_bort constant text := $t$left((v_underlag - 'tidigare_beslut')::text, 16000)
      || coalesce(E'\nTidigare beslut (440; JSON, alltid hela, nyast först): ' || (v_underlag -> 'tidigare_beslut')::text, '')$t$;
  s_bort constant text := $n$        if a.orsak = 'omkorning_nekad_425' and public.zeus_felko_nattfonster_419(v_nu) then
          -- 440: nekad av nattfönstret; nytt beslut när fönstret har stängt, inte först vid uppföljningen.
          a.nasta_at := least(a.uppfoljning_at,
            ((v_nu at time zone 'Europe/Stockholm')::date + time '03:46') at time zone 'Europe/Stockholm');
        end if;
$n$;
  f regprocedure;
  v_def text;
  v text;
begin
  f := 'public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, m_bort) > 0 then
    if (length(v_def) - length(replace(v_def, m_bort, ''))) / length(m_bort) <> 1 then
      raise exception 'återställning 440: 440:s insättning står mer än en gång i zeus_projektledare_mal. Ingenting ändrat.';
    end if;
    execute replace(v_def, m_bort, '');
  end if;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, t_bort) > 0 then
    execute replace(v_def, t_bort, $t$left(v_underlag::text, 10000)$t$);
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from '4b93c49f9f0918cdf02be2280a91deaf' then
    raise exception 'återställning 440: zeus_projektledare_mal har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;

  f := 'public.zeus_projektledare_steg_390(uuid)'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, s_bort) > 0 then
    if (length(v_def) - length(replace(v_def, s_bort, ''))) / length(s_bort) <> 1 then
      raise exception 'återställning 440: 440:s insättning står mer än en gång i zeus_projektledare_steg_390. Ingenting ändrat.';
    end if;
    execute replace(v_def, s_bort, '');
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from '3ffadf93e257c9716f887aaf93d3fcbb' then
    raise exception 'återställning 440: zeus_projektledare_steg_390 har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;

  f := 'public.zeus_selftest_projektledare_fore_plan_410()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, '781ee3613e8cffcb56ab0a475722cd63') > 0 then
    execute replace(v_def, '781ee3613e8cffcb56ab0a475722cd63', '3ffadf93e257c9716f887aaf93d3fcbb');
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from '27f855b5349c3867dd0b5a7317d9cdf3' then
    raise exception 'återställning 440: zeus_selftest_projektledare_fore_plan_410 har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;

  f := 'public.zeus_selftest_projektledare_agerar_425()'::regprocedure;
  v_def := pg_get_functiondef(f);
  if strpos(v_def, '781ee3613e8cffcb56ab0a475722cd63') > 0 or strpos(v_def, '6098a3e06209c300c8b6e3fadb9a12d3') > 0 then
    execute replace(replace(v_def, '781ee3613e8cffcb56ab0a475722cd63', '3ffadf93e257c9716f887aaf93d3fcbb'),
                    '6098a3e06209c300c8b6e3fadb9a12d3', '27f855b5349c3867dd0b5a7317d9cdf3');
  end if;
  v := md5(pg_get_functiondef(f));
  if v is distinct from 'f59a564bca68099f498418594ec60d98' then
    raise exception 'återställning 440: zeus_selftest_projektledare_agerar_425 har en okänd källa (md5 %). Ingenting ändrat.', v;
  end if;
end $ater440$;
drop function if exists public.zeus_selftest_beslut_utfall_440();
