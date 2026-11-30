-- Återställ källorna ordagrant. Inga order, händelser eller ägarsvar tas bort.
-- Sparade ja väntar tills 370 återinstalleras. Stoppvakten verkställer dem då igen.
-- Teckenpositionerna gäller exakt den installerade definitionen som verifieras med md5.
-- Ersätt bakifrån så att återstående teckenpositioner inte flyttas.
do $rollback370$
declare
  v text;
begin
  v := pg_get_functiondef('public.zeus_moln_nasta_bygge()'::regprocedure);
  if md5(v) = '813edc1b8374a0afc29c203468735be0' then
    v := overlay(v placing $source$         or zeus_byggplan_beroenden_angivna_339(pl.delar))
$source$ from 2011 for 530);
    v := overlay(v placing $source$    -- Ett stopp kräver ägarbeslut: inte ens redan planerade syskon eller rättningsförsök får starta. 339: utom när
    -- planen anger beroenden (beror_pa på varje del); då har zeus_byggorder_nasta bara lagt delar vars beroenden är godkända.
$source$ from 1821 for 84);
    if md5(v) <> '6a8c7d05d062e8435ca45123d1c559d7' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_moln_nasta_bygge()';
    end if;
    execute v;
  elsif md5(v) <> '6a8c7d05d062e8435ca45123d1c559d7' then
    raise exception '370 rollback: okänd källa för zeus_moln_nasta_bygge()';
  end if;

  v := pg_get_functiondef('public.zeus_stopp_omplanerbar_367(uuid)'::regprocedure);
  if md5(v) = '21ad9513db0034471c80c63ae2b8643b' then
    v := overlay(v placing $source$                               and y.data -> 'ordrar' ? o.id::text), 0)) >= 2 then
$source$ from 3134 for 124);
    v := overlay(v placing $source$$source$ from 2969 for 55);
    v := overlay(v placing $source$  if a.id is not null and (a.status not in ('oppen', 'pagar') or coalesce(a.underlag ->> 'typ', '') not in ('hinder', 'omplanering')) then
$source$ from 2315 for 155);
    v := overlay(v placing $source$  if exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.status in ('byggs', 'granskas')) then
    return 'En annan del i planen byggs eller granskas; omplaneringen väntar tills den är klar.';
  end if;
$source$ from 1230 for 0);
    if md5(v) <> '3d00dc17cde8bb7d0f24d6f2d40a75bd' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_stopp_omplanerbar_367(uuid)';
    end if;
    execute v;
  elsif md5(v) <> '3d00dc17cde8bb7d0f24d6f2d40a75bd' then
    raise exception '370 rollback: okänd källa för zeus_stopp_omplanerbar_367(uuid)';
  end if;

  v := pg_get_functiondef('public.zeus_stopp_omplanera_367(uuid)'::regprocedure);
  if md5(v) = '9252bc7b15fa0ce99fe844339bb72312' then
    v := overlay(v placing $source$          'Zeus skulle planera om delen, men planeringsuppdraget kunde inte läggas två gånger i rad (tekniskt fel): ' || v_fel,
$source$ from 11603 for 150);
    v := overlay(v placing $source$      if (select count(*) from agent_events e where e.event_type = 'stopp367_fel' and e.data ->> 'del' = 'lagg'
            and e.data ->> 'order' = x::text
            and e.id > coalesce((select max(y.id) from agent_events y where y.event_type = 'stopp367_omplanering'
                                   and y.data -> 'ordrar' ? x::text), 0)) >= 2 then
$source$ from 11464 for 48);
    if md5(v) <> 'be81d5cd76012b2dacbfbbaae6ec97a2' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_stopp_omplanera_367(uuid)';
    end if;
    execute v;
  elsif md5(v) <> 'be81d5cd76012b2dacbfbbaae6ec97a2' then
    raise exception '370 rollback: okänd källa för zeus_stopp_omplanera_367(uuid)';
  end if;

  v := pg_get_functiondef('public.zeus_byggplan_godkann_intern(uuid,text)'::regprocedure);
  if md5(v) = '98257c8f4980176dd3fdcfe942d92708' then
    v := overlay(v placing $source$$source$ from 1045 for 771);
    if md5(v) <> '2b261d323dfe204560920768d31177f5' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_byggplan_godkann_intern(uuid,text)';
    end if;
    execute v;
  elsif md5(v) <> '2b261d323dfe204560920768d31177f5' then
    raise exception '370 rollback: okänd källa för zeus_byggplan_godkann_intern(uuid,text)';
  end if;

  v := pg_get_functiondef('public.zeus_byggplan_fran_beslutsko()'::regprocedure);
  if md5(v) = 'cc024fda5271b81be9742311bb2795cc' then
    v := overlay(v placing $source$  exception when others then
$source$ from 1124 for 188);
    if md5(v) <> '18024e9b76b4044b5e6f4a699218daf8' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_byggplan_fran_beslutsko()';
    end if;
    execute v;
  elsif md5(v) <> '18024e9b76b4044b5e6f4a699218daf8' then
    raise exception '370 rollback: okänd källa för zeus_byggplan_fran_beslutsko()';
  end if;

  v := pg_get_functiondef('public.zeus_stoppvakt()'::regprocedure);
  if md5(v) = '492b9bacf373aa68572c578bcef9072b' then
    v := overlay(v placing $source$$source$ from 20242 for 172);
    if md5(v) <> '4f51ddb75fd6ef58a50aeaa20a9934b4' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_stoppvakt()';
    end if;
    execute v;
  elsif md5(v) <> '4f51ddb75fd6ef58a50aeaa20a9934b4' then
    raise exception '370 rollback: okänd källa för zeus_stoppvakt()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_rokprov_343()'::regprocedure);
  if md5(v) = 'b2f974fb91ed95bdbf7235b6039c2756' then
    v := overlay(v placing $source$          ('zeus_moln_nasta_bygge()', '6a8c7d05d062e8435ca45123d1c559d7')) x(fn, m) loop
$source$ from 7932 for 89);
    v := overlay(v placing $source$          ('zeus_stoppvakt()', '4f51ddb75fd6ef58a50aeaa20a9934b4'),
$source$ from 7385 for 68);
    if md5(v) <> 'ed8133d894351b40f7158d5901c34c6f' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_selftest_rokprov_343()';
    end if;
    execute v;
  elsif md5(v) <> 'ed8133d894351b40f7158d5901c34c6f' then
    raise exception '370 rollback: okänd källa för zeus_selftest_rokprov_343()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_platstak_355()'::regprocedure);
  if md5(v) = '42a0890641bf131fe8c44dc256a8213f' then
    v := overlay(v placing $source$        ('public.zeus_selftest_rokprov_343()', 'ed8133d894351b40f7158d5901c34c6f')) x(f, d) loop
$source$ from 2710 for 97);
    if md5(v) <> '41f8b58657f591bfeaa51bc21a1c08d0' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_selftest_platstak_355()';
    end if;
    execute v;
  elsif md5(v) <> '41f8b58657f591bfeaa51bc21a1c08d0' then
    raise exception '370 rollback: okänd källa för zeus_selftest_platstak_355()';
  end if;

  v := pg_get_functiondef('public.zeus_selftest_stoppad_omplanering_367()'::regprocedure);
  if md5(v) = 'da928f05f60dde45df2d923bbce6e383' then
    v := overlay(v placing $source$      if zeus_stopp_omplanerbar_367(ord[1]) is distinct from 'En annan del i planen byggs eller granskas; omplaneringen väntar tills den är klar.'
         or exists (select 1 from agent_tasks x where x.goal like planmal) then
        m[4] := coalesce(m[4], 'planen planerades om medan en annan del byggs');
$source$ from 44886 for 275);
    v := overlay(v placing $source$$source$ from 41626 for 235);
    v := overlay(v placing $source$      -- Ett tekniskt fel är tillfälligt (nästa svep försöker igen); två i rad stoppar.
$source$ from 40122 for 299);
    v := overlay(v placing $source$      ('public.zeus_selftest_rokprov_343()', 'ed8133d894351b40f7158d5901c34c6f'),
      ('public.zeus_selftest_platstak_355()', '41f8b58657f591bfeaa51bc21a1c08d0'),
$source$ from 5867 for 165);
    v := overlay(v placing $source$    '4. antingen omplanering eller fråga, aldrig båda: en väntande fråga och ägarens nej gäller, ett ärende av annan typ eller ett stängt ärende lämnas, en del som byggs väntas ut, och en ny stoppad del utan ärende planeras om och får ett ärende utan att någon fråga ställs',
$source$ from 1072 for 298);
    if md5(v) <> 'd2dde4927ca8da5d5ea121cc4887f5a1' then
      raise exception '370 rollback: återställd källa stämmer inte för zeus_selftest_stoppad_omplanering_367()';
    end if;
    execute v;
  elsif md5(v) <> 'd2dde4927ca8da5d5ea121cc4887f5a1' then
    raise exception '370 rollback: okänd källa för zeus_selftest_stoppad_omplanering_367()';
  end if;

end
$rollback370$;
drop function if exists public.zeus_selftest_omplanering_utan_syskonlas_370();
drop function if exists public.zeus_verkstall_plan_370();
drop function if exists public.zeus_tekniskt_omforsok_370(uuid);
