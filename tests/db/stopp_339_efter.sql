-- 339: efter-läget på fixturen (tests/db/stopp_339_fixtur.sql) med 339 installerad. Varje block är en egen
-- transaktion, som stoppvaktens körningar i drift; block mellan begin och rollback prövar ett fall och lämnar inget
-- kvar. Första felet stoppar provet (339 FEL: ...).
\set ON_ERROR_STOP on
-- 0. Oberoende del: med beror_pa lägger zeus_byggorder_nasta Q:s del 2 trots stoppet i del 1; P (utan beror_pa) inget.
do $e0$
declare x uuid; n int;
begin
  perform set_config('zeus.modellbudget_prov', '1', true);
  if zeus_byggorder_nasta((select id from prov339 where namn = 'P')) is not null then
    raise exception '339 FEL: zeus_byggorder_nasta lade en order i P (sekventiell plan med ett stopp)';
  end if;
  x := zeus_byggorder_nasta((select id from prov339 where namn = 'Q'));
  select del_nr into n from zeus_byggorder where id = x;
  if x is null or n <> 2 then
    raise exception '339 FEL: Q:s oberoende del 2 fick ingen order (%, del %)', x, n;
  end if;
  if exists (select 1 from zeus_byggorder where plan_id = (select id from prov339 where namn = 'Q_plan') and del_nr = 3) then
    raise exception '339 FEL: Q:s del 3 (beror på den stoppade del 1) fick en order';
  end if;
  perform set_config('zeus.modellbudget_prov', '', true);
  insert into prov339 values ('Q2_0', x) on conflict (namn) do update set id = excluded.id;
  raise notice '339 OK: oberoende del: Q del 2 fick order %, Q del 3 (beror på del 1) och P (inga beroenden) ingen', x;
end $e0$;

-- 0b. Utdelningen och projektläget (granskningen M5): med infrastruktur delar zeus_moln_nasta_bygge ut Q del 2 men inte
-- P:s äldre planerade del 2 (sekventiell plan med ett stopp); utan stoppet delas P:s del ut. Projektläget visar Q del 2
-- som på tur.
begin;
do $e0b$
declare x uuid; p2 uuid; v jsonb;
  pp uuid := (select id from prov339 where namn = 'P'); qp uuid := (select id from prov339 where namn = 'Q');
begin
  update zeus_installningar set varde = '"prov339-org"' where nyckel = 'projekt.github_org';
  insert into zeus_projekt_infra (project_id, slug, repo, team_id, status, sjalv)
  values (qp, 'prov339-q', 'prov339-org/prov339-q', 'team_prov339', 'klar', false),
         (pp, 'prov339-p', 'prov339-org/prov339-p', 'team_prov339', 'klar', false);
  perform set_config('zeus.modellbudget_prov', '1', true);
  perform set_config('zeus.byggorder_fn', '1', true);
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek)
  select pl.id, pp, 2, 0, d ->> 'titel', d ->> 'mal', array['provet går igenom'], array(select jsonb_array_elements_text(d -> 'sokvagar')), 15
    from zeus_byggplaner pl cross join lateral jsonb_array_elements(pl.delar) d
   where pl.id = (select id from prov339 where namn = 'P_plan') and (d ->> 'nr')::int = 2
  returning id into p2;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set created_at = now() - interval '11 days', klass = 'koda-liten' where id = p2;
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.modellbudget_prov', '', true);
  x := zeus_moln_nasta_bygge();
  if x is distinct from (select id from prov339 where namn = 'Q2_0') then
    raise exception '339 FEL: utdelningen gav % (väntad Q del 2 %, inte P del 2 %)', x, (select id from prov339 where namn = 'Q2_0'), p2;
  end if;
  select e into v from jsonb_array_elements(zeus_projektens_lage()) e where (e ->> 'project_id')::uuid = qp;
  -- Väntar en fråga om nästa steg (före-provets stoppvakt) står delen i varför ("Stationen: Står på tur: ...").
  if coalesce(v ->> 'nasta_steg', '') || ' ' || coalesce(v ->> 'varfor', '') not like '%Står på tur: del 2 av 3: Q del 2%' then
    raise exception '339 FEL: projektläget visar inte Q del 2 på tur: %', v;
  end if;
  -- Utan stoppet i P delas P:s äldre del 2 ut först: det är stoppet som håller P.
  begin
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand' where id = (select id from prov339 where namn = 'P1_3');
    perform set_config('zeus.byggorder_fn', '', true);
    x := zeus_moln_nasta_bygge();
    if x is distinct from p2 then
      raise exception '339 FEL: utan stoppet delades P del 2 inte ut (%), så provet visar inte att stoppet håller P', x;
    end if;
    raise exception '339 inre';
  exception when others then
    if sqlerrm <> '339 inre' then raise; end if;
  end;
  raise notice '339 OK: utdelningen ger Q del 2 men inte P:s äldre del 2 (som delas ut utan stoppet); projektläget visar Q del 2 på tur';
end $e0b$;
rollback;

-- 0c. Hinder som prövas direkt: molnet av och bygge.order_max_sek (M5), och 251:s gjorda utredning (B1): inget försök.
begin;
do $e0c$
declare q1 uuid := (select id from prov339 where namn = 'Q1_0'); qp uuid := (select id from prov339 where namn = 'Q_plan');
begin
  update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
  if coalesce(zeus_stopp_forsok_hinder_339(q1), '') <> 'Molnbyggen är avstängda (bygge.molnet).' then
    raise exception '339 FEL: molnet av hindrade inte försöket: %', zeus_stopp_forsok_hinder_339(q1);
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
  update zeus_installningar set varde = '10' where nyckel = 'bygge.order_max_sek';
  if coalesce(zeus_stopp_forsok_hinder_339(q1), '') not like 'Delens budget (15.00 kr) är över bygge.order_max_sek (10 kr).' then
    raise exception '339 FEL: bygge.order_max_sek hindrade inte försöket: %', zeus_stopp_forsok_hinder_339(q1);
  end if;
  update zeus_installningar set varde = '100' where nyckel = 'bygge.order_max_sek';
  if zeus_stopp_forsok_hinder_339(q1) is not null then
    raise exception '339 FEL: Q del 1 har ett hinder utan molnet av och budgettaket: %', zeus_stopp_forsok_hinder_339(q1);
  end if;
  -- B1: Q del 1 har redan haft 251:s utredning; svepet lägger ingen utredning till.
  insert into zeus_sjalvandring (vad, project_id, nyckel, fran, till, motivering, bevis)
  values ('nasta_atgard', (select id from prov339 where namn = 'Q'), 'utredning:' || q1, 'stopp', 'utredningsorder ' || q1,
          'Prov 339: 251:s utredning är gjord.', jsonb_build_object('typ', 'order', 'order', q1, 'plan', qp, 'del_nr', 1, 'klass', 'A'));
  if coalesce(zeus_stopp_forsok_hinder_339(q1), '') not like 'Zeus har redan utrett delen med en annan leverantör (251: 1 utredning, högst 1 per del%' then
    raise exception '339 FEL: 251:s gjorda utredning hindrade inte försöket: %', zeus_stopp_forsok_hinder_339(q1);
  end if;
  perform zeus_stoppvakt();
  if exists (select 1 from zeus_byggorder where plan_id = qp and del_nr = 1 and forsok > 0) or zeus_nasta_atgard_antal(q1) <> 1 then
    raise exception '339 FEL: Q del 1 fick ett 339-försök trots 251:s utredning (antal %)', zeus_nasta_atgard_antal(q1);
  end if;
  if (select forklaring from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(qp, 1)) not like '%Därför inget nytt försök: Zeus har redan utrett delen%' then
    raise exception '339 FEL: Q del 1 fick ingen fråga med orsaken 251';
  end if;
  -- En familj som redan har byggt delen utesluts, också när den bara föll på miljöfel (moonshot i P del 1). Prövas med
  -- 251:s utredning bortkopplad i provet, så att hindret efter B1 syns.
  update zeus_sjalvandring set bevis = bevis || '{"del_nr": "prov339"}'::jsonb
   where vad = 'nasta_atgard' and nyckel = 'utredning:' || (select id from prov339 where namn = 'P1_3');
  if coalesce(zeus_stopp_forsok_hinder_339((select id from prov339 where namn = 'P1_3')), '')
     <> 'Ingen annan modellfamilj än anthropic, moonshot har en fungerande nyckel och klarar klassen koda-stor just nu.' then
    raise exception '339 FEL: en familj som redan byggt P del 1 uteslöts inte: %', zeus_stopp_forsok_hinder_339((select id from prov339 where namn = 'P1_3'));
  end if;
  raise notice '339 OK: molnet av och bygge.order_max_sek hindrar försöket; en del som redan har haft 251:s utredning får inget 339-försök utan en fråga; en familj som redan byggt delen utesluts';
end $e0c$;
rollback;

-- 0d. Ett pausat projekt: svepet gör inget med dess stopp.
begin;
do $e0d$
declare qp uuid := (select id from prov339 where namn = 'Q_plan');
begin
  update board_projects set phase = 'Pausat' where id = (select id from prov339 where namn = 'Q');
  if zeus_stopp_hantera_339((select id from prov339 where namn = 'Q1_0')) ->> 'atgard' <> 'inget' then
    raise exception '339 FEL: ett pausat projekts stopp hanterades';
  end if;
  perform zeus_stoppvakt();
  if exists (select 1 from zeus_byggorder where plan_id = qp and del_nr = 1 and forsok > 0)
     or exists (select 1 from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(qp, 1)) then
    raise exception '339 FEL: svepet gjorde ett försök eller frågade i ett pausat projekt';
  end if;
  raise notice '339 OK: ett pausat projekts stopp får varken försök eller fråga';
end $e0d$;
rollback;

-- 0e. M1: ett tillfälligt hinder (molnet av) låser inte delen. Första svepet frågar om Z del 3; när molnet är på igen
-- görs försöket och frågan blir inaktuell; ett tredje svep frågar inte igen.
begin;
do $e0e$
begin
  update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
  perform zeus_stoppvakt();
end $e0e$;
do $e0e2$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b zeus_agarbeslut;
begin
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3);
  if b.id is null or b.status <> 'vantar' or b.forklaring not like '%Därför inget nytt försök: Molnbyggen är avstängda (bygge.molnet).%' then
    raise exception '339 FEL: Z del 3 fick ingen fråga med hindret molnet: %', to_jsonb(b);
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
  perform zeus_stoppvakt();
  select * into b from zeus_agarbeslut where id = b.id;
  if not exists (select 1 from zeus_byggorder where plan_id = zp and del_nr = 3 and forsok = 1 and status = 'planerad')
     or b.status <> 'inaktuell' or b.resultat not like 'Hindret för ett nytt försök är borta%' then
    raise exception '339 FEL: när hindret försvann gjordes inget försök, eller frågan blev inte inaktuell: %', to_jsonb(b);
  end if;
  perform zeus_stoppvakt();
  if (select count(*) from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3)) <> 1
     or (select count(*) from zeus_byggorder where plan_id = zp and del_nr = 3) <> 2 then
    raise exception '339 FEL: efter försöket frågades Z del 3 igen eller fick ett försök till';
  end if;
  raise notice '339 OK: ett tillfälligt hinder (molnet av) låser inte delen: försöket kom när molnet var på igen, frågan blev inaktuell';
end $e0e2$;
rollback;

-- 0f. M2: kan ett ja inte verkställas ställs ingen fråga utan ett ärende hos Claude som säger exakt varför. Zeus egen
-- cell (basens project-zeus, där planeraren saknar källa enligt 327) ger orsaken med de nekade planeringsförslagen. Z utan
-- godkänd baslinje (inskriven, ingen Proceed): Z del 2 och Z del 3 (molnet av) får ärenden, inget dubbelt ärende om
-- stillastående, och ett tillfälligt hinder i ett ärende (molnet av) låser inte delen heller.
begin;
do $e0f$
declare zid uuid := (select id from prov339 where namn = 'Z');
  cell uuid := (select i.project_id from zeus_projekt_infra i where i.sjalv); t uuid;
begin
  insert into agent_tasks (goal, workspace_id, status)
  values ('[TEXTLÄGE] [BYGGPLAN ' || cell || '] Prov 339: ett nekat planeringsförslag.', (select id from zeus_workspaces where slug = 'zeus'), 'completed')
  returning id into t;
  insert into agent_events (task_id, event_type, data, created_at)
  values (t, 'byggplan_forslag_nekat', '{"orsak": "zeus_spärr: svaret saknar ett JSON-block med planen"}'::jsonb, '2026-11-16 12:00+00');
  if coalesce(zeus_stopp_ja_hinder_339(cell), '') not like 'Zeus egen cell: planeraren kan inte läsa Zeus egen kod (327: zeus_egen_cell), och 1 planeringsförslag för cellen har nekats sedan 2026-11-16 (svaret saknar ett JSON-block). Ett ja skulle ge ett betalt planeringsuppdrag utan plan.' then
    raise exception '339 FEL: egen cell gav inte orsaken: %', zeus_stopp_ja_hinder_339(cell);
  end if;
  if zeus_stopp_ja_hinder_339(zid) is not null then
    raise exception '339 FEL: ett ja för Z går att verkställa men gav hindret %', zeus_stopp_ja_hinder_339(zid);
  end if;
  perform zeus_forstaelse_skriv_in(zid, 'migration');
  update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
  perform zeus_stoppvakt();
end $e0f$;
do $e0f2$
declare zid uuid := (select id from prov339 where namn = 'Z'); zp uuid := (select id from prov339 where namn = 'Z_plan');
  a2 zeus_arende; a3 zeus_arende;
begin
  select * into a2 from zeus_arende where kalla = 'stoppad_del' and order_id = (select id from prov339 where namn = 'Z2_2');
  select * into a3 from zeus_arende where kalla = 'stoppad_del' and order_id = (select id from prov339 where namn = 'Z3_0');
  if a2.id is null or a2.ansvarig <> 'claude' or a2.klass <> 'arbete' or a2.status <> 'oppen' or a2.underlag ->> 'typ' <> 'hinder'
     or a2.beskrivning not like '%Därför inget nytt försök: Ditt modellval för delen (anthropic/claude-sonnet-5-5) gäller%'
     or a2.beskrivning not like '%Därför ingen fråga till ägaren: ett ja kan inte verkställas i dag. Projektets baslinje är inte godkänd (237/332)%' then
    raise exception '339 FEL: Z del 2 (utan baslinje) fick inte ett ärende hos Claude med orsaken: %', to_jsonb(a2);
  end if;
  if a3.id is null or a3.status <> 'oppen' or a3.beskrivning not like '%Därför inget nytt försök: Molnbyggen är avstängda%' then
    raise exception '339 FEL: Z del 3 (utan baslinje, molnet av) fick inget hinderärende: %', to_jsonb(a3);
  end if;
  if exists (select 1 from zeus_agarbeslut where bunt like 'stopp339:' || zp || ':%') then
    raise exception '339 FEL: en fråga ställdes om Z fast ett ja inte kan verkställas';
  end if;
  if exists (select 1 from zeus_arende where kalla = 'stillastaende_vakt' and project_id = zid) then
    raise exception '339 FEL: stillastående-vakten fyrade också för Z';
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
  perform zeus_stoppvakt();
  perform zeus_stoppvakt();
  select * into a3 from zeus_arende where id = a3.id;
  select * into a2 from zeus_arende where id = a2.id;
  if not exists (select 1 from zeus_byggorder where plan_id = zp and del_nr = 3 and forsok = 1 and status = 'planerad')
     or a3.status <> 'lost' or a3.utfall not like 'Hindret är borta%' then
    raise exception '339 FEL: när molnet var på igen gjordes inget försök för Z del 3, eller ärendet stängdes inte: %', to_jsonb(a3);
  end if;
  if a2.status <> 'oppen' or a2.antal <> 1 or (select count(*) from zeus_arende where kalla = 'stoppad_del' and project_id = zid) <> 2 then
    raise exception '339 FEL: ärendet för Z del 2 ändrades eller kom igen: %', to_jsonb(a2);
  end if;
  raise notice '339 OK: egen cell och utan baslinje: ärenden hos Claude med orsaken i stället för frågor, inget ärende om stillastående; molnet på igen: försöket gjordes och hinderärendet stängdes';
end $e0f2$;
rollback;

-- 0g. Ett tekniskt fel i försöket blir ett ärende hos Claude, inte en fråga (L2).
begin;
do $e0g$
begin
  create or replace function public.zeus_stopp_forsok_339(p_order uuid) returns uuid language plpgsql
    security definer set search_path = public as $f$ begin raise exception 'Prov 339: tekniskt fel'; end $f$;
  perform zeus_stoppvakt();
  if (select count(*) from zeus_arende where kalla = 'stoppad_del' and underlag ->> 'typ' = 'tekniskt_fel' and ansvarig = 'claude'
        and beskrivning like '%kunde inte läggas (tekniskt fel): Prov 339: tekniskt fel%'
        and order_id in (select id from prov339 where namn in ('Z3_0', 'Q1_0'))) <> 2 then
    raise exception '339 FEL: ett tekniskt fel blev inte ett ärende hos Claude för Z del 3 och Q del 1';
  end if;
  if exists (select 1 from zeus_agarbeslut where bunt in (zeus_stopp_bunt_339((select id from prov339 where namn = 'Z_plan'), 3),
                                                         zeus_stopp_bunt_339((select id from prov339 where namn = 'Q_plan'), 1))) then
    raise exception '339 FEL: ett tekniskt fel blev en fråga';
  end if;
  raise notice '339 OK: ett tekniskt fel i försöket blev ett ärende hos Claude, ingen fråga';
end $e0g$;
rollback;

-- 0g2. Ett tekniskt fel i försöket när ett tillfälligt hinder har försvunnit (M1): ett ärende hos Claude, frågan står
-- kvar, och svepet gör inte om försöket.
begin;
do $e0g2$
begin
  update zeus_installningar set varde = 'false' where nyckel = 'bygge.molnet';
  perform zeus_stoppvakt();
  create or replace function public.zeus_stopp_forsok_339(p_order uuid) returns uuid language plpgsql
    security definer set search_path = public as $f$ begin raise exception 'Prov 339: tekniskt fel'; end $f$;
  update zeus_installningar set varde = 'true' where nyckel = 'bygge.molnet';
  perform zeus_stoppvakt();
  perform zeus_stoppvakt();
end $e0g2$;
do $e0g3$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); z3 uuid := (select id from prov339 where namn = 'Z3_0');
begin
  if (select status from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3)) <> 'vantar'
     or (select count(*) from zeus_arende where kalla = 'stoppad_del' and order_id = z3 and underlag ->> 'typ' = 'tekniskt_fel'
           and beskrivning like '%Hindret var borta, men försöket med en annan modellfamilj kunde inte läggas (tekniskt fel): Prov 339: tekniskt fel%') <> 1
     or (select count(*) from agent_events where event_type = 'stopp339_fel' and data ->> 'del' = 'forsok' and data ->> 'order' = z3::text) <> 1 then
    raise exception '339 FEL: ett tekniskt fel när hindret var borta gav inte ett ärende en gång (eller försöket gjordes om)';
  end if;
  raise notice '339 OK: ett tekniskt fel när hindret var borta blev ett ärende hos Claude en gång; frågan står kvar och försöket görs inte om';
end $e0g3$;
rollback;

-- 0h. L1: ett fel när hindret räknas ut för en order stoppar inte svepet; felet blir händelsen stopp339_fel.
begin;
do $e0h$
begin
  alter function public.zeus_stopp_forsok_hinder_339(uuid) rename to zeus_stopp_forsok_hinder_339_prov;
  execute format($f$create function public.zeus_stopp_forsok_hinder_339(p_order uuid) returns text language plpgsql
    security definer set search_path = public as $b$ begin
      if p_order = %L then raise exception 'Prov 339: fel i hindret'; end if;
      return zeus_stopp_forsok_hinder_339_prov(p_order); end $b$$f$, (select id from prov339 where namn = 'Z3_0'));
  perform zeus_stoppvakt();
  if not exists (select 1 from agent_events where event_type = 'stopp339_fel' and data ->> 'order' = (select id from prov339 where namn = 'Z3_0')::text
                   and data ->> 'fel' = 'Prov 339: fel i hindret') then
    raise exception '339 FEL: felet i hindret för Z del 3 loggades inte som stopp339_fel';
  end if;
  if not exists (select 1 from zeus_byggorder where plan_id = (select id from prov339 where namn = 'Q_plan') and del_nr = 1 and forsok = 1) then
    raise exception '339 FEL: ett fel i en rad stoppade svepet (Q del 1 fick inget försök)';
  end if;
  raise notice '339 OK: ett fel i hindret för en order loggas som stopp339_fel och stoppar inte svepet';
end $e0h$;
rollback;

-- 0i. B2: ägarens ja på "Byggorder stoppad" om R del 1 (utan project_id, som i drift): inget försök och ingen 339-fråga,
-- ett ärende hos Claude en gång (två svep).
begin;
do $e0i$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  perform zeus_agarbeslut_svara((select id from prov339 where namn = 'R_fraga'), 'ja', null);
  perform set_config('request.jwt.claims', '', true);
end $e0i$;
do $e0i2$
declare rid uuid := (select id from prov339 where namn = 'R'); a zeus_arende;
begin
  perform zeus_stoppvakt();
  perform zeus_stoppvakt();
  select * into a from zeus_arende where kalla = 'stoppad_del' and project_id = rid;
  if a.id is null or a.ansvarig <> 'claude' or a.underlag ->> 'typ' <> 'agarens_ja' or a.antal <> 1
     or a.beskrivning not like '%Du svarade ja på "Byggorder stoppad: R del 1"%ingen kod verkställer det ja:et (253 regel 44)%' then
    raise exception '339 FEL: ägarens ja på Byggorder stoppad gav inte ett ärende hos Claude: %', to_jsonb(a);
  end if;
  if (select count(*) from zeus_arende where kalla = 'stoppad_del' and project_id = rid) <> 1
     or exists (select 1 from zeus_byggorder where project_id = rid and forsok > 0)
     or (select status from zeus_byggorder where id = (select id from prov339 where namn = 'R1_0')) <> 'stoppad'
     or exists (select 1 from zeus_agarbeslut where bunt like 'stopp339:%' and project_id = rid) then
    raise exception '339 FEL: ägarens ja gav ett försök, en fråga eller ett andra ärende';
  end if;
  raise notice '339 OK: ägarens ja på Byggorder stoppad: inget försök, ingen fråga, ett ärende hos Claude en gång';
end $e0i2$;
rollback;

-- 1. Första svepet efter installationen.
do $e1$
declare
  zp uuid := (select id from prov339 where namn = 'Z_plan');
  pp uuid := (select id from prov339 where namn = 'P_plan');
  qp uuid := (select id from prov339 where namn = 'Q_plan');
  pid uuid := (select id from prov339 where namn = 'P');
  ny uuid; b zeus_agarbeslut; a zeus_arende; v jsonb;
begin
  perform zeus_stoppvakt();
  -- Z del 3: ett försök med en annan familj (moonshot misslyckades; anthropic är valbar för koda-stor).
  select id into ny from zeus_byggorder where plan_id = zp and del_nr = 3 and forsok = 1
     and foregaende = (select id from prov339 where namn = 'Z3_0') and status = 'planerad';
  if ny is null then
    raise exception '339 FEL: Z del 3 fick inget nytt försök: %',
      (select jsonb_agg(jsonb_build_object('h', e.data)) from agent_events e where e.event_type like 'stopp339%');
  end if;
  if (select status from zeus_byggorder where id = (select id from prov339 where namn = 'Z3_0')) <> 'underkand'
     or (select utfall from zeus_byggorder where id = (select id from prov339 where namn = 'Z3_0')) not like '%339: stoppet hävs%' then
    raise exception '339 FEL: Z del 3:s stoppade order blev inte underkänd med 339:s utfall';
  end if;
  if not zeus_nasta_atgard_ar_utredning(ny) or not exists (select 1 from agent_events e where e.event_type = 'stopp339_forsok'
       and e.data ->> 'ny' = ny::text and e.data -> 'misslyckade' = '["moonshot"]'::jsonb) then
    raise exception '339 FEL: Z del 3:s försök är ingen utredningsorder (251) eller saknar händelsen med den uteslutna familjen';
  end if;
  insert into prov339 values ('Z3_ny', ny) on conflict (namn) do update set id = excluded.id;
  -- Z del 2: ägarens modellval gäller, så en fråga med ja och nej.
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 2);
  if b.id is null or b.status <> 'vantar' or b.beslutsklass <> 'affar' or b.kategori <> 'riktning'
     or b.alternativ <> '["Ja: Zeus föreslår en ny plan där delen delas upp eller tas bort", "Nej: delen står kvar stoppad; att hoppa över delen eller stoppa planen gör du i Styrning"]'::jsonb
     or b.rekommendation not like 'Ja – Zeus föreslår en ny plan där delen delas upp eller tas bort%'
     or b.forklaring not like '%Därför inget nytt försök: Ditt modellval för delen (anthropic/claude-sonnet-5-5) gäller%'
     or b.forklaring not like '%Under tiden: del 3, 4, 5 kan byggas när deras egna beroenden är klara; de beror inte på en stoppad del.%'
     or b.vid_nej not like '%Att hoppa över delen eller stoppa planen gör du i Styrning.' then
    raise exception '339 FEL: Z del 2 fick inte rätt fråga: %', to_jsonb(b);
  end if;
  if array_length(regexp_split_to_array(b.forklaring, E'\n'), 1) > 5 then
    raise exception '339 FEL: frågans förklaring har fler än 5 rader';
  end if;
  if exists (select 1 from zeus_byggorder where plan_id = zp and del_nr = 2 and forsok > 2) then
    raise exception '339 FEL: Z del 2 fick en ny order trots ägarens modellval';
  end if;
  -- P del 1: 251:s utredning är gjord (B1) och projektet saknar godkänd baslinje (M2): ingen fråga utan ett ärende hos
  -- Claude som säger varför; P:s väntande "inget nästa steg" blir inaktuell och stoppvaktens del c) frågar inte igen.
  select * into a from zeus_arende where kalla = 'stoppad_del' and project_id = pid;
  if a.id is null or a.ansvarig <> 'claude' or a.klass <> 'arbete' or a.status <> 'oppen' or a.underlag ->> 'typ' <> 'hinder'
     or a.beskrivning not like '%efter 4 försök med anthropic/claude-sonnet-5-5, moonshot/kimi-k3%'
     or a.beskrivning not like '%Därför inget nytt försök: Zeus har redan utrett delen med en annan leverantör (251: 1 utredning%'
     or a.beskrivning not like '%Därför ingen fråga till ägaren: ett ja kan inte verkställas i dag. Projektets baslinje är inte godkänd (237/332), så ett planeringsuppdrag nekas:%' then
    raise exception '339 FEL: P del 1 fick inte ett ärende hos Claude med orsaken: %', to_jsonb(a);
  end if;
  if exists (select 1 from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(pp, 1)) then
    raise exception '339 FEL: P del 1 fick en fråga fast ett ja inte kan verkställas';
  end if;
  if (select status from zeus_agarbeslut where id = (select id from prov339 where namn = 'P_nasta_steg')) <> 'inaktuell'
     or (select count(*) from zeus_agarbeslut where project_id = pid and rubrik like 'Projektet har inget nästa steg:%') <> 1 then
    raise exception '339 FEL: P:s fråga om nästa steg blev inte inaktuell, eller stoppvakten frågade igen';
  end if;
  if exists (select 1 from zeus_byggorder where plan_id = pp and forsok > 3) then
    raise exception '339 FEL: P fick en ny order';
  end if;
  -- Q del 1: ett försök med en annan familj (anthropic misslyckades; moonshot är valbar för koda-liten).
  if not exists (select 1 from zeus_byggorder where plan_id = qp and del_nr = 1 and forsok = 1 and status = 'planerad') then
    raise exception '339 FEL: Q del 1 fick inget nytt försök';
  end if;
  -- R: en väntande "Byggorder stoppad" om delen (utan project_id): varken försök, fråga eller ärende från 339.
  if exists (select 1 from zeus_agarbeslut where bunt like 'stopp339:%' and project_id = (select id from prov339 where namn = 'R'))
     or exists (select 1 from zeus_arende where kalla = 'stoppad_del' and project_id = (select id from prov339 where namn = 'R'))
     or exists (select 1 from zeus_byggorder where project_id = (select id from prov339 where namn = 'R') and forsok > 0) then
    raise exception '339 FEL: R fick ett försök, en fråga eller ett ärende trots en väntande fråga om delen';
  end if;
  -- Projektläget: Z väntar på ägaren (frågan syns).
  select e into v from jsonb_array_elements(zeus_projektens_lage()) e where (e ->> 'project_id')::uuid = (select id from prov339 where namn = 'Z');
  if v ->> 'lage' <> 'vantar_dig' or (v ->> 'antal_vantar')::int < 1 then
    raise exception '339 FEL: projektläget visar inte frågan: %', v;
  end if;
  -- Stillastående: S (inget har hänt på 16 timmar) får ett ärende hos ägaren; F, P och Z inget.
  if (select count(*) from zeus_arende where kalla = 'stillastaende_vakt' and status = 'oppen' and ansvarig = 'agaren'
        and klass = 'info' and project_id = (select id from prov339 where namn = 'S')) <> 1 then
    raise exception '339 FEL: S fick inget ärende om stillastående';
  end if;
  if exists (select 1 from zeus_arende where kalla = 'stillastaende_vakt'
               and project_id in (select id from prov339 where namn in ('F', 'P', 'Z'))) then
    raise exception '339 FEL: F, P eller Z fick ett ärende om stillastående';
  end if;
  raise notice '339 OK: svepet: Z del 3 nytt försök % (utredningsorder, moonshot utesluten), Z del 2 en fråga (ja/nej), P del 1 ett ärende hos Claude (251 och baslinjen) och dess fråga om nästa steg inaktuell, Q del 1 nytt försök, R väntar på sin fråga, S ett ärende, F inget', ny;
end $e1$;

-- 2. Svepet igen: inga dubbletter, och ärendena räknas inte upp.
do $e2$
declare a int; o int; r int; s int; h int;
begin
  select count(*) into a from zeus_agarbeslut where bunt like 'stopp339:%';
  select count(*) into o from zeus_byggorder where project_id in (select id from prov339);
  select count(*) into r from zeus_arende where kalla in ('stillastaende_vakt', 'stoppad_del');
  select coalesce(sum(antal), 0) into s from zeus_arende where kalla in ('stillastaende_vakt', 'stoppad_del');
  select count(*) into h from agent_events where event_type in ('stillastaende_vakt', 'stopp339_arende', 'stopp339_fraga', 'stopp339_forsok');
  perform zeus_stoppvakt();
  perform zeus_stoppvakt();
  if (select count(*) from zeus_agarbeslut where bunt like 'stopp339:%') <> a
     or (select count(*) from zeus_byggorder where project_id in (select id from prov339)) <> o
     or (select count(*) from zeus_arende where kalla in ('stillastaende_vakt', 'stoppad_del')) <> r
     or (select coalesce(sum(antal), 0) from zeus_arende where kalla in ('stillastaende_vakt', 'stoppad_del')) <> s
     or (select count(*) from agent_events where event_type in ('stillastaende_vakt', 'stopp339_arende', 'stopp339_fraga', 'stopp339_forsok')) <> h then
    raise exception '339 FEL: svepet två gånger till gav dubbletter';
  end if;
  raise notice '339 OK: idempotent: två svep till gav inga nya frågor (%), ordrar (%) eller ärenden (%)', a, o, r;
end $e2$;

-- 3. Försöket med den andra familjen stoppas också: en fråga, inget tredje försök.
do $e3$
begin
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = 'Ägaren avfärdade orderns uppdrag.'
   where id = (select id from prov339 where namn = 'Z3_ny');
  perform set_config('zeus.byggorder_fn', '', true);
end $e3$;
do $e3b$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b zeus_agarbeslut;
begin
  perform zeus_stoppvakt();
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3);
  if b.id is null or b.forklaring not like '%Därför inget nytt försök: Zeus har redan gjort sitt enda försök med en annan modellfamilj%'
     or b.forklaring not like '%Under tiden: inget annat i planen kan byggas, eftersom de delar som återstår beror på en stoppad del.%' then
    raise exception '339 FEL: Z del 3 fick ingen fråga när försöket stoppades: %', to_jsonb(b);
  end if;
  if (select count(*) from zeus_byggorder where plan_id = zp and del_nr = 3) <> 2 then
    raise exception '339 FEL: Z del 3 fick ett tredje försök';
  end if;
  raise notice '339 OK: när försöket med den andra familjen stoppas kommer en fråga, inget tredje försök';
end $e3b$;

-- 3c. En fråga vars stopp inte längre finns blir inaktuell i svepet, och det unika indexet nekar en andra väntande fråga.
begin;
do $e3c$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b zeus_agarbeslut;
begin
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3);
  begin
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kategori, bunt,
                                 rekommendation, risk, alternativ)
    select typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kategori, bunt, rekommendation, risk, alternativ
      from zeus_agarbeslut where id = b.id;
    raise exception '339 FEL: en andra väntande fråga med samma bunt lades in';
  exception when unique_violation then null;
  end;
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'underkand' where id = (select id from prov339 where namn = 'Z3_ny');
  perform set_config('zeus.byggorder_fn', '', true);
  perform zeus_stopp_svep_339();
  select * into b from zeus_agarbeslut where id = b.id;
  if b.status <> 'inaktuell' or b.resultat not like 'Delen är inte längre stoppad%' then
    raise exception '339 FEL: frågan blev inte inaktuell när stoppet försvann: %', to_jsonb(b);
  end if;
  raise notice '339 OK: det unika indexet nekar en andra väntande fråga; en fråga utan stopp blir inaktuell';
end $e3c$;
rollback;

-- 4. Ett ja utan ägarens svar (tjänsten) verkställs inte.
begin;
do $e4$
declare b uuid := (select id from zeus_agarbeslut where bunt = zeus_stopp_bunt_339((select id from prov339 where namn = 'Z_plan'), 3));
begin
  update zeus_agarbeslut set status = 'ja' where id = b;
  if (select status from zeus_agarbeslut where id = b) <> 'ja'
     or exists (select 1 from agent_events e where e.event_type = 'byggplan_planering' and e.data ->> 'beslut' = b::text) then
    raise exception '339 FEL: ett ja utan ägarens svar verkställdes';
  end if;
  raise notice '339 OK: ett ja utan ägarens svar verkställs inte';
end $e4$;
rollback;

-- 4b. Ägarens ja när ett planeringsuppdrag för projektet redan väntar: inget andra uppdrag.
begin;
do $e4b$
declare zid uuid := (select id from prov339 where namn = 'Z');
begin
  insert into agent_tasks (goal, workspace_id)
  values ('[TEXTLÄGE] [BYGGPLAN ' || zid || '] Prov 339: ett väntande planeringsuppdrag.', (select id from zeus_workspaces where slug = 'zeus'));
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  update zeus_agarbeslut set status = 'ja', besvarad_at = now() where bunt = zeus_stopp_bunt_339((select id from prov339 where namn = 'Z_plan'), 2);
  perform set_config('request.jwt.claims', '', true);
end $e4b$;
do $e4b2$
declare zid uuid := (select id from prov339 where namn = 'Z'); b zeus_agarbeslut;
begin
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339((select id from prov339 where namn = 'Z_plan'), 2);
  if b.status <> 'verkstalld' or b.resultat not like 'Ett planeringsuppdrag för projektet väntar redan%'
     or (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || zid || ']%') <> 1 then
    raise exception '339 FEL: ägarens ja lade ett andra planeringsuppdrag när ett väntade: %', to_jsonb(b);
  end if;
  raise notice '339 OK: ägarens ja lägger inget andra planeringsuppdrag när ett redan väntar';
end $e4b2$;
rollback;

-- 5. Ägarens nej: verkställt, och samma fråga ställs aldrig igen.
do $e5$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b uuid := (select id from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3));
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  update zeus_agarbeslut set status = 'nej', besvarad_at = now() where id = b;
  perform set_config('request.jwt.claims', '', true);
end $e5$;
do $e5b$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b zeus_agarbeslut;
begin
  perform zeus_stoppvakt();
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3);
  if b.status <> 'verkstalld' or b.svar <> 'nej' or b.resultat not like 'Delen står kvar stoppad%Styrning.' then
    raise exception '339 FEL: ägarens nej verkställdes inte: %', to_jsonb(b);
  end if;
  if (select count(*) from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 3)) <> 1
     or exists (select 1 from zeus_arende where kalla = 'stoppad_del' and order_id = (select id from prov339 where namn = 'Z3_ny')) then
    raise exception '339 FEL: Z del 3 frågades igen eller fick ett ärende efter nej';
  end if;
  raise notice '339 OK: ägarens nej verkställt; svepet frågar inte igen';
end $e5b$;

-- 6. Ägarens ja: ett planeringsuppdrag där delen delas upp eller tas bort (eller misslyckad med ett ärende hos Claude).
do $e6$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b uuid := (select id from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 2));
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  update zeus_agarbeslut set status = 'ja', besvarad_at = now() where id = b;
  perform set_config('request.jwt.claims', '', true);
end $e6$;
do $e6b$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b zeus_agarbeslut; t text;
begin
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 2);
  select x.goal into t from agent_events e join agent_tasks x on x.id = e.task_id
   where e.event_type = 'byggplan_planering' and e.data ->> 'beslut' = b.id::text;
  if b.status = 'verkstalld' and t like '[TEXTLÄGE] [BYGGPLAN %' and t like '%Stoppad del (339): del 2 "Z del 2" i plan v5%'
     and t like '%antingen delas upp i mindre steg%eller tas bort om den inte behövs%'
     and position('Stoppad del (339)' in t) < position(E'\n\nRegler:' in t) then
    raise notice '339 OK: ägarens ja lade ett planeringsuppdrag där delen delas upp eller tas bort, före reglerna';
  elsif b.status = 'misslyckad' and coalesce(b.resultat, '') <> ''
        and exists (select 1 from zeus_arende where kalla = 'stoppad_del' and order_id = (select id from prov339 where namn = 'Z2_2')
                      and underlag ->> 'typ' = 'agarens_ja') then
    raise notice '339 OK: ägarens ja blev misslyckad med orsaken och ett ärende hos Claude: %', b.resultat;
  else
    raise exception '339 FEL: ägarens ja gav %', to_jsonb(b);
  end if;
end $e6b$;

-- 6c. B2: ägarens nej på "Byggorder stoppad" om R del 1: ingen åtgärd från 339.
do $e6c$
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  perform zeus_agarbeslut_svara((select id from prov339 where namn = 'R_fraga'), 'nej', null);
  perform set_config('request.jwt.claims', '', true);
end $e6c$;
do $e6d$
declare rid uuid := (select id from prov339 where namn = 'R');
begin
  perform zeus_stoppvakt();
  perform zeus_stoppvakt();
  if (select status from zeus_byggorder where id = (select id from prov339 where namn = 'R1_0')) <> 'stoppad'
     or exists (select 1 from zeus_byggorder where project_id = rid and forsok > 0)
     or exists (select 1 from zeus_agarbeslut where bunt like 'stopp339:%' and project_id = rid)
     or exists (select 1 from zeus_arende where kalla = 'stoppad_del' and project_id = rid)
     or exists (select 1 from agent_events where event_type like 'stopp339%' and data ->> 'project_id' = rid::text) then
    raise exception '339 FEL: ägarens nej på Byggorder stoppad gav en åtgärd från 339';
  end if;
  raise notice '339 OK: ägarens nej på Byggorder stoppad gäller: inget försök, ingen fråga och inget ärende';
end $e6d$;

-- 7. Stillastående stängs när projektet rör sig (en fråga väntar).
do $e7$
begin
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
  values ('ovrigt', 'Prov 339: S rör sig', 'En fråga med kostnad (253:s regel 92).', 'Inget.', 'Inget.', 'zeus',
          (select id from prov339 where namn = 'S'), 'normal', 1);
end $e7$;
do $e7b$
begin
  perform zeus_stoppvakt();
  if exists (select 1 from zeus_arende where kalla = 'stillastaende_vakt' and status = 'oppen'
               and project_id = (select id from prov339 where namn = 'S')) then
    raise exception '339 FEL: ärendet om stillastående stängdes inte när projektet rörde sig';
  end if;
  raise notice '339 OK: ärendet om stillastående stängdes när en fråga kom';
end $e7b$;

-- 8. Nödstoppet: svepet gör inget; efteråt frågas det stoppade.
do $e8$
begin
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  perform set_config('zeus.byggorder_fn', '1', true);
  update zeus_byggorder set status = 'stoppad', utfall = 'Ägaren avfärdade orderns uppdrag.'
   where plan_id = (select id from prov339 where namn = 'Q_plan') and del_nr = 1 and forsok = 1;
  perform set_config('zeus.byggorder_fn', '', true);
end $e8$;
do $e8b$
declare qp uuid := (select id from prov339 where namn = 'Q_plan');
begin
  perform zeus_stoppvakt();
  if exists (select 1 from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(qp, 1)) then
    raise exception '339 FEL: svepet frågade under nödstoppet';
  end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
end $e8b$;
do $e8c$
declare qp uuid := (select id from prov339 where namn = 'Q_plan'); b zeus_agarbeslut;
begin
  perform zeus_stoppvakt();
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(qp, 1);
  if b.id is null or b.forklaring not like '%Under tiden: del 2 kan byggas när deras egna beroenden är klara%' then
    raise exception '339 FEL: Q del 1 frågades inte efter nödstoppet, eller utan raden om del 2: %', to_jsonb(b);
  end if;
  raise notice '339 OK: nödstoppet: inget svep; efteråt en fråga om Q del 1 där del 2 kan byggas';
end $e8c$;

-- 8d. Ett ja som inte kan verkställas när ägaren svarar (Q har fått en baslinje som väntar): frågan blir misslyckad
-- med orsaken, och ett ärende hos Claude öppnas (R4), aldrig samma fråga igen.
begin;
do $e8d$
begin
  perform zeus_forstaelse_skriv_in((select id from prov339 where namn = 'Q'), 'migration');
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  update zeus_agarbeslut set status = 'ja', besvarad_at = now() where bunt = zeus_stopp_bunt_339((select id from prov339 where namn = 'Q_plan'), 1);
  perform set_config('request.jwt.claims', '', true);
end $e8d$;
do $e8d2$
declare qp uuid := (select id from prov339 where namn = 'Q_plan'); b zeus_agarbeslut; a zeus_arende;
begin
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(qp, 1);
  select * into a from zeus_arende where kalla = 'stoppad_del' and project_id = (select id from prov339 where namn = 'Q');
  if b.status <> 'misslyckad' or b.resultat not like '%ja:et kan inte verkställas i dag: Projektets baslinje är inte godkänd%Ett ärende hos Claude är öppnat.'
     or a.id is null or a.ansvarig <> 'claude' or a.underlag ->> 'typ' <> 'agarens_ja' then
    raise exception '339 FEL: ett ja som inte kan verkställas gav inte misslyckad och ett ärende hos Claude: % %', to_jsonb(b), to_jsonb(a);
  end if;
  perform zeus_stoppvakt();
  if (select count(*) from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(qp, 1)) <> 1
     or (select count(*) from zeus_arende where kalla = 'stoppad_del' and project_id = (select id from prov339 where namn = 'Q')) <> 1 then
    raise exception '339 FEL: efter ett misslyckat ja frågades Q del 1 igen eller fick ett ärende till';
  end if;
  raise notice '339 OK: ett ja som inte kan verkställas blir misslyckad med orsaken och ett ärende hos Claude, ingen ny fråga';
end $e8d2$;
rollback;

-- 9. zeus_stopp_fraga_339 ställer aldrig en fråga vars ja inte kan verkställas (P saknar godkänd baslinje).
begin;
do $e9$
begin
  perform zeus_stopp_fraga_339((select id from prov339 where namn = 'P1_3'), 'Prov 339.');
  raise exception '339 FEL: en fråga ställdes fast ett ja inte kan verkställas';
exception when others then
  if sqlerrm not like 'zeus_spärr: 339: ett ja kan inte verkställas, så ingen fråga: Projektets baslinje är inte godkänd%' then
    raise;
  end if;
  raise notice '339 OK: zeus_stopp_fraga_339 ställer ingen fråga när ett ja inte kan verkställas';
end $e9$;
rollback;

select '339 efter: ' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_stopp_339();
