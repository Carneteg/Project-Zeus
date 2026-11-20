-- 339: före-läget på fixturen (tests/db/stopp_339_fixtur.sql), utan 339. Stoppvakten körs som i drift; inget av de
-- stoppade stoppen ger en ny order eller en ny fråga, projektläget säger för Z blockerad hos ägaren utan något som
-- väntar och för P bara stoppvaktens fråga "inget nästa steg" (som Zeus och Polymorphic i drift), och en oberoende del
-- i en plan med beroenden startar inte. Allt detta är felet som 339 rättar.
\set ON_ERROR_STOP on
do $fore339$
declare
  v jsonb;
  n_ord int := (select count(*) from zeus_byggorder where project_id in (select id from prov339));
  n_fr int := (select count(*) from zeus_agarbeslut where project_id in (select id from prov339 where namn in ('P', 'Z')));
  x uuid;
begin
  if to_regprocedure('zeus_stopp_svep_339()') is not null then
    raise exception '339 FEL: före-läget har redan 339';
  end if;
  perform zeus_stoppvakt();
  if (select count(*) from zeus_byggorder where project_id in (select id from prov339)) <> n_ord then
    raise exception '339 FEL: före 339 lade stoppvakten en order';
  end if;
  if (select count(*) from zeus_agarbeslut where project_id in (select id from prov339 where namn in ('P', 'Z'))) <> n_fr
     or exists (select 1 from zeus_agarbeslut where status = 'vantar' and project_id = (select id from prov339 where namn = 'Z'))
     or (select status from zeus_agarbeslut where id = (select id from prov339 where namn = 'P_nasta_steg')) <> 'vantar' then
    raise exception '339 FEL: före 339 frågade stoppvakten om P eller Z, eller P:s fråga om nästa steg väntar inte';
  end if;
  select e into v from jsonb_array_elements(zeus_projektens_lage()) e
   where (e ->> 'project_id')::uuid = (select id from prov339 where namn = 'Z');
  if v ->> 'lage' <> 'blockerad' or v ->> 'vem' <> 'tobias' or (v ->> 'antal_vantar')::int <> 0
     or v ->> 'nasta_steg' not like 'Ta ställning till den stoppade del%' then
    raise exception '339 FEL: före 339 är projektläget för Z inte som i drift: %', v;
  end if;
  select e into v from jsonb_array_elements(zeus_projektens_lage()) e
   where (e ->> 'project_id')::uuid = (select id from prov339 where namn = 'P');
  if v ->> 'lage' <> 'vantar_dig' or (v ->> 'antal_vantar')::int <> 1 or v ->> 'nasta_steg' not like '%Projektet har inget nästa steg%' then
    raise exception '339 FEL: före 339 är projektläget för P inte som i drift: %', v;
  end if;
  perform set_config('zeus.modellbudget_prov', '1', true);
  x := zeus_byggorder_nasta((select id from prov339 where namn = 'Q'));
  if x is not null then
    raise exception '339 FEL: före 339 lade zeus_byggorder_nasta en order i Q trots stoppet';
  end if;
  if zeus_byggorder_nasta((select id from prov339 where namn = 'P')) is not null then
    raise exception '339 FEL: före 339 lade zeus_byggorder_nasta en order i P';
  end if;
  perform set_config('zeus.modellbudget_prov', '', true);
  if exists (select 1 from zeus_arende where project_id in (select id from prov339) and status in ('oppen', 'pagar')) then
    raise exception '339 FEL: före 339 finns ett öppet ärende i fixturen';
  end if;
  raise notice '339 OK: före 339: stoppvakten lade ingen order och ingen ny fråga om P och Z; projektläget för Z blockerad/tobias med 0 väntande och för P bara frågan om nästa steg (som i drift); Q:s oberoende del 2 startar inte; inget ärende';
end $fore339$;
