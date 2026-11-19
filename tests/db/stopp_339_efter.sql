-- 339: efter-läget på fixturen (tests/db/stopp_339_fixtur.sql) med 339 installerad. Varje block är en egen
-- transaktion, som stoppvaktens körningar i drift. Första felet stoppar provet (339 FEL: ...).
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
  raise notice '339 OK: oberoende del: Q del 2 fick order %, Q del 3 (beror på del 1) och P (inga beroenden) ingen', x;
end $e0$;

-- 1. Första svepet efter installationen.
do $e1$
declare
  zp uuid := (select id from prov339 where namn = 'Z_plan');
  pp uuid := (select id from prov339 where namn = 'P_plan');
  qp uuid := (select id from prov339 where namn = 'Q_plan');
  ny uuid; b zeus_agarbeslut; v jsonb;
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
  -- Z del 2: ägarens modellval gäller, så en fråga.
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(zp, 2);
  if b.id is null or b.status <> 'vantar' or b.beslutsklass <> 'affar' or b.kategori <> 'riktning'
     or jsonb_array_length(b.alternativ) <> 3 or b.rekommendation not like 'Ja – dela upp delen%'
     or b.forklaring not like '%Ditt modellval för delen (anthropic/claude-sonnet-5-5) gäller%'
     or b.forklaring not like '%Under tiden: del 3, 4, 5 kan fortsätta, eftersom de inte beror på den här delen.%' then
    raise exception '339 FEL: Z del 2 fick inte rätt fråga: %', to_jsonb(b);
  end if;
  if exists (select 1 from zeus_byggorder where plan_id = zp and del_nr = 2 and forsok > 2) then
    raise exception '339 FEL: Z del 2 fick en ny order trots ägarens modellval';
  end if;
  -- P del 1: ingen annan familj än anthropic och moonshot (som redan byggt) är valbar för koda-stor: en fråga.
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(pp, 1);
  if b.id is null or b.status <> 'vantar'
     or b.forklaring not like '%Ingen annan modellfamilj än anthropic, moonshot har en fungerande nyckel och klarar klassen koda-stor%'
     or b.forklaring not like '%planen anger inga beroenden mellan delarna%'
     or b.forklaring not like '%efter 4 försök med anthropic/claude-sonnet-5-5, moonshot/kimi-k3%' then
    raise exception '339 FEL: P del 1 fick inte rätt fråga: %', to_jsonb(b);
  end if;
  if array_length(regexp_split_to_array(b.forklaring, E'\n'), 1) > 5 then
    raise exception '339 FEL: frågans förklaring har fler än 5 rader';
  end if;
  if exists (select 1 from zeus_byggorder where plan_id = pp and forsok > 3) then
    raise exception '339 FEL: P fick en ny order';
  end if;
  -- Q del 1: ett försök med en annan familj (anthropic misslyckades; moonshot är valbar för koda-liten).
  if not exists (select 1 from zeus_byggorder where plan_id = qp and del_nr = 1 and forsok = 1 and status = 'planerad') then
    raise exception '339 FEL: Q del 1 fick inget nytt försök';
  end if;
  -- R: en väntande fråga om delen: varken försök eller fråga från 339.
  if exists (select 1 from zeus_agarbeslut where bunt like 'stopp339:%' and project_id = (select id from prov339 where namn = 'R'))
     or exists (select 1 from zeus_byggorder where project_id = (select id from prov339 where namn = 'R') and forsok > 0) then
    raise exception '339 FEL: R fick ett försök eller en fråga trots en väntande fråga om delen';
  end if;
  -- Projektläget: P och Z väntar på ägaren (frågan syns).
  for v in select e from jsonb_array_elements(zeus_projektens_lage()) e
            where (e ->> 'project_id')::uuid in (select id from prov339 where namn in ('P', 'Z')) loop
    if v ->> 'lage' <> 'vantar_dig' or (v ->> 'antal_vantar')::int < 1 then
      raise exception '339 FEL: projektläget visar inte frågan: %', v;
    end if;
  end loop;
  -- Stillastående: S (inget har hänt på 16 timmar) får ett ärende hos ägaren; F, P och Z inget.
  if (select count(*) from zeus_arende where kalla = 'stillastaende_vakt' and status = 'oppen' and ansvarig = 'agaren'
        and klass = 'info' and project_id = (select id from prov339 where namn = 'S')) <> 1 then
    raise exception '339 FEL: S fick inget ärende om stillastående';
  end if;
  if exists (select 1 from zeus_arende where kalla = 'stillastaende_vakt'
               and project_id in (select id from prov339 where namn in ('F', 'P', 'Z'))) then
    raise exception '339 FEL: F, P eller Z fick ett ärende om stillastående';
  end if;
  raise notice '339 OK: svepet: Z del 3 nytt försök % (utredningsorder, moonshot utesluten), Z del 2 och P del 1 en fråga var, Q del 1 nytt försök, R väntar på sin fråga, S ett ärende, F inget', ny;
end $e1$;

-- 2. Svepet igen: inga dubbletter.
do $e2$
declare a int; o int; r int;
begin
  select count(*) into a from zeus_agarbeslut where bunt like 'stopp339:%';
  select count(*) into o from zeus_byggorder where project_id in (select id from prov339);
  select count(*) into r from zeus_arende where kalla = 'stillastaende_vakt';
  perform zeus_stoppvakt();
  perform zeus_stoppvakt();
  if (select count(*) from zeus_agarbeslut where bunt like 'stopp339:%') <> a
     or (select count(*) from zeus_byggorder where project_id in (select id from prov339)) <> o
     or (select count(*) from zeus_arende where kalla = 'stillastaende_vakt') <> r then
    raise exception '339 FEL: svepet två gånger till gav dubbletter';
  end if;
  raise notice '339 OK: idempotent: två svep till gav inga nya frågor (%), ordrar (%) eller ärenden (%)', a, o, r;
end $e2$;

-- 3. Försöket med den andra familjen stoppas också: en fråga, inget tredje försök.
do $e3$
declare zp uuid := (select id from prov339 where namn = 'Z_plan'); b zeus_agarbeslut;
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
  if b.id is null or b.forklaring not like '%redan gjort sitt enda försök med en annan modellfamilj%'
     or b.forklaring not like '%Under tiden: inget annat i planen kan byggas%' then
    raise exception '339 FEL: Z del 3 fick ingen fråga när försöket stoppades: %', to_jsonb(b);
  end if;
  if (select count(*) from zeus_byggorder where plan_id = zp and del_nr = 3) <> 2 then
    raise exception '339 FEL: Z del 3 fick ett tredje försök';
  end if;
  raise notice '339 OK: när försöket med den andra familjen stoppas kommer en fråga, inget tredje försök';
end $e3b$;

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

-- 5. Ägarens nej: verkställt, och samma fråga ställs aldrig igen.
do $e5$
declare pp uuid := (select id from prov339 where namn = 'P_plan'); b uuid := (select id from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(pp, 1));
begin
  perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
  update zeus_agarbeslut set status = 'nej', besvarad_at = now() where id = b;
  perform set_config('request.jwt.claims', '', true);
end $e5$;
do $e5b$
declare pp uuid := (select id from prov339 where namn = 'P_plan'); b zeus_agarbeslut;
begin
  perform zeus_stoppvakt();
  select * into b from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(pp, 1);
  if b.status <> 'verkstalld' or b.svar <> 'nej' or b.resultat not like 'Delen står kvar stoppad%' then
    raise exception '339 FEL: ägarens nej verkställdes inte: %', to_jsonb(b);
  end if;
  if (select count(*) from zeus_agarbeslut where bunt = zeus_stopp_bunt_339(pp, 1)) <> 1 then
    raise exception '339 FEL: P del 1 frågades igen efter nej';
  end if;
  raise notice '339 OK: ägarens nej verkställt; svepet frågar inte igen';
end $e5b$;

-- 6. Ägarens ja: ett planeringsuppdrag med den stoppade delen i målet (eller misslyckad med orsaken).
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
     and position('Stoppad del (339)' in t) < position(E'\n\nRegler:' in t) then
    raise notice '339 OK: ägarens ja lade ett planeringsuppdrag med den stoppade delen före reglerna';
  elsif b.status = 'misslyckad' and coalesce(b.resultat, '') <> '' then
    raise notice '339 OK: ägarens ja blev misslyckad med orsaken: %', b.resultat;
  else
    raise exception '339 FEL: ägarens ja gav %', to_jsonb(b);
  end if;
end $e6b$;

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
  if b.id is null or b.forklaring not like '%Under tiden: del 2 kan fortsätta%' then
    raise exception '339 FEL: Q del 1 frågades inte efter nödstoppet, eller utan raden om del 2: %', to_jsonb(b);
  end if;
  raise notice '339 OK: nödstoppet: inget svep; efteråt en fråga om Q del 1 där del 2 kan fortsätta';
end $e8c$;

-- 9. Utan godkänd baslinje (237/332) säger frågan att ett ja inte kan lägga planeringsuppdraget (R, rullas tillbaka).
begin;
do $e9$
declare r uuid := (select id from prov339 where namn = 'R'); f uuid;
begin
  perform zeus_forstaelse_skriv_in(r, 'import');
  if zeus_startklar_332(r) then
    raise exception '339 FEL: fixturen R blev inte utan baslinje';
  end if;
  f := zeus_stopp_fraga_339((select id from prov339 where namn = 'R1_0'), 'Prov 339.');
  if (select forklaring from zeus_agarbeslut where id = f) not like '%Obs: projektets baslinje väntar på ditt Proceed eller Adjust (237)%' then
    raise exception '339 FEL: frågan saknar raden om baslinjen';
  end if;
  raise notice '339 OK: utan godkänd baslinje säger frågan att ett ja inte kan lägga planeringsuppdraget';
end $e9$;
rollback;

select '339 efter: ' || count(*) filter (where ok) || '/' || count(*) from zeus_selftest_stopp_339();
