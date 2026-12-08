-- Återställ 426: triggern och 426:s funktioner bort, och zeus_utredning_agarfraga_269 (md5 daa3b4aedbd3123049871d96806a4f6a)
-- och zeus_selftest_kontrollprov_335 (94fbcb27f64f5820f97debd544c5d468) tillbaka till sina källor före 426 med exakt
-- omvänd textersättning. Källan ska vara 426:s (15d1a358e62a9de8c1912ad8948185ab, f5d8f587315c0935eaf0490ab53adf38)
-- eller redan den gamla, annars stoppar återställningen. Kan köras igen.
-- 269 först: den anropar zeus_utredning_till_projektledare_426, som tas bort efteråt. Cron-jobbet
-- zeus-teknisk-plan-omprov-426 tas bort före zeus_teknisk_plan_omprova_426, som det anropar.
-- Bevaras som historik: planer som Zeus godkände (de står kvar som godkända eller ersatta, med kortets svar "ja" och
-- svar_av zeus_teknisk_omplanering_426, låst av 317), projektledarens arbetsläge (390), och händelserna
-- plan_teknisk_omplanering_426 (också vantar_syskon), utredning_till_projektledare_426 och migration_426_installerad. Utan 426 går varje ny
-- plan och varje nytt utredningskort till ägaren som före 426.
do $ater426$
declare
  f regprocedure := to_regprocedure('public.zeus_utredning_agarfraga_269(uuid)');
  v text;
  s_gammal constant text := $g$  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object($g$;
  s_ny constant text := $n$  -- 426: ett tekniskt utredningsärende i ett projekt med projektledare går till projektledaren, inte till ägaren.
  if zeus_utredning_till_projektledare_426(a.id, v_kategori, v_orsak) then
    return null;
  end if;
  v_id := zeus_agarbeslut_skapa_v2(jsonb_build_object($n$;
begin
  if f is null then
    raise exception '426 återställning: zeus_utredning_agarfraga_269 saknas; ingenting ändrat';
  end if;
  v := pg_get_functiondef(f);
  if md5(v) not in ('15d1a358e62a9de8c1912ad8948185ab', 'daa3b4aedbd3123049871d96806a4f6a') then
    raise exception '426 återställning: oväntad källa för zeus_utredning_agarfraga_269 (md5 %); ingenting ändrat', md5(v);
  end if;
  if md5(v) = '15d1a358e62a9de8c1912ad8948185ab' then
    execute replace(v, s_ny, s_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from 'daa3b4aedbd3123049871d96806a4f6a' then
    raise exception '426 återställning: oväntad zeus_utredning_agarfraga_269 efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $ater426$;

do $kontrollprov_ater426$
declare
  f regprocedure := to_regprocedure('public.zeus_selftest_kontrollprov_335()');
  v text;
  s_gammal constant text := $g$        or md5((select prosrc from pg_proc where oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure)) <> '51e8a2693029681173a395b99f5c5754'$g$;
  s_ny constant text := $n$        or md5((select prosrc from pg_proc where oid = 'zeus_utredning_agarfraga_269(uuid)'::regprocedure)) not in ('51e8a2693029681173a395b99f5c5754', 'eb87e62fb72de477895b4d920800aa21')  -- 426$n$;
begin
  if f is null then
    raise exception '426 återställning: zeus_selftest_kontrollprov_335 saknas; ingenting ändrat';
  end if;
  v := pg_get_functiondef(f);
  if md5(v) not in ('f5d8f587315c0935eaf0490ab53adf38', '94fbcb27f64f5820f97debd544c5d468') then
    raise exception '426 återställning: oväntad källa för zeus_selftest_kontrollprov_335 (md5 %); ingenting ändrat', md5(v);
  end if;
  if md5(v) = 'f5d8f587315c0935eaf0490ab53adf38' then
    execute replace(v, s_ny, s_gammal);
  end if;
  if md5(pg_get_functiondef(f)) is distinct from '94fbcb27f64f5820f97debd544c5d468' then
    raise exception '426 återställning: oväntad zeus_selftest_kontrollprov_335 efter återställning (md5 %)', md5(pg_get_functiondef(f));
  end if;
end $kontrollprov_ater426$;

do $cron_ater426$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-teknisk-plan-omprov-426') then
      perform cron.unschedule('zeus-teknisk-plan-omprov-426');
    end if;
  end if;
end $cron_ater426$;

drop trigger if exists zeus_agarbeslut_agarkort_plan_z426 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_teknisk_plan_426();
drop function if exists public.zeus_utredning_till_projektledare_426(uuid, text, text);
drop function if exists public.zeus_teknisk_plan_omprova_426();
drop function if exists public.zeus_teknisk_plan_svep_426();
drop function if exists public.zeus_teknisk_plan_kort_426();
drop function if exists public.zeus_teknisk_plan_prova_426(uuid, text);
drop function if exists public.zeus_teknisk_plan_svara_426(uuid, text);
drop function if exists public.zeus_teknisk_plan_jamfor_426(uuid);
drop function if exists public.zeus_teknisk_plan_i_sjalvtest_426(text);
drop function if exists public.zeus_teknisk_plan_kanaler_426(text);
drop function if exists public.zeus_teknisk_plan_vardar_426(text);
