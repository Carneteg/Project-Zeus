-- Återställning av 356 (ett nekat planförslag stannar aldrig tyst). zeus_nasta_plan_hinder (343), zeus_nasta_plan_lagg (230),
-- zeus_byggplan_planera (230) och zeus_stoppvakt (270/306/339/343) får tillbaka sina källor ordagrant, 343:s självtest får
-- tillbaka 355:s källa (hindrets och stoppvaktens gamla md5 i källvakten) och 355:s självtest sin källa (343:s md5 från
-- 355), och triggern zeus_zz_byggplan_nekad_356, hjälparna och självtestet tas bort. Inga rader ändras eller tas bort:
-- uppdrag som 356 satte till failed står kvar så, ärenden (kalla byggplan_omforsok, också stängda och plan356fel:<del>),
-- frågor som stoppvakten gjorde inaktuella och händelser (byggplan_planering_misslyckad, plan356_fel) står kvar som
-- historik. Efter återställningen räknar dygnsspärren åter ett nekat planförslag, ingen väntar på 356:s villkor, och
-- stoppvakten frågar åter "inget nästa steg" om ett projekt vars planförslag nekades. En andra körning ändrar ingenting.
-- Ingen inställningsrad lades av 356.
--
-- md5 av pg_get_functiondef, efter 356 -> före 356 (driftens, med 352 och 355):
--   zeus_nasta_plan_hinder(uuid)       fd2e44124654014171ddd6420d9bba91 -> ea1bf7abaa1b8ea57a1211035ed16bcb
--   zeus_nasta_plan_lagg(uuid,text)    9146c01989a2a2ff639d33c24a365c74 -> 7fdfe365993568b83fbd5bbafe2b7b24
--   zeus_byggplan_planera()            506446cf6c4489d2fe4da3da5fd7a9e5 -> 626f1276f522ade0b0145b2ef2ffba0a
--   zeus_stoppvakt()                   4f51ddb75fd6ef58a50aeaa20a9934b4 -> cf4a3a682a3c029d9b0eed4be5b6df3d
--   zeus_selftest_rokprov_343()        ce5da0b530cbc392f9ceb99823399b22 -> feaff9fae55f71932c5901f63e1e96ce
--   zeus_selftest_platstak_355()       c0a0a679ad7c2741b37df3f9d86e5741 -> 28b260a83c8f4ac6266337a754491d5e

-- ================================================================ kontroll överst, innan något ändras
do $kalla356r$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_nasta_plan_hinder(uuid)', 'ea1bf7abaa1b8ea57a1211035ed16bcb', 'fd2e44124654014171ddd6420d9bba91'),
      ('public.zeus_nasta_plan_lagg(uuid,text)', '7fdfe365993568b83fbd5bbafe2b7b24', '9146c01989a2a2ff639d33c24a365c74'),
      ('public.zeus_byggplan_planera()', '626f1276f522ade0b0145b2ef2ffba0a', '506446cf6c4489d2fe4da3da5fd7a9e5'),
      ('public.zeus_stoppvakt()', 'cf4a3a682a3c029d9b0eed4be5b6df3d', '4f51ddb75fd6ef58a50aeaa20a9934b4'),
      ('public.zeus_selftest_rokprov_343()', 'feaff9fae55f71932c5901f63e1e96ce', 'ce5da0b530cbc392f9ceb99823399b22'),
      ('public.zeus_selftest_platstak_355()', '28b260a83c8f4ac6266337a754491d5e', 'c0a0a679ad7c2741b37df3f9d86e5741')) x(fn, fore, efter) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 356: okänd källa för % (md5 %); ingenting ändrat', r.fn, coalesce(v, 'saknas');
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_plan_formatfel_356(uuid)', '0597fd89dfcf76e04550b84a147108d2'),
      ('public.zeus_plan_omforsok_356(uuid)', '975fe98559d0707167b5cf18a92db6ec'),
      ('public.zeus_plan_arende_356(uuid,jsonb,uuid)', 'eb0367e5baa0bdf93b0bba36ba7365c6'),
      ('public.zeus_plan_misslyckad_356(uuid,text)', '1f9fbb3230180aa514264baa53870035'),
      ('public.zeus_plan_fel_356(uuid,text,text,text)', '3891d3ec1cf19c32abcb5218f928d9e7'),
      ('public.zeus_byggplan_nekad_356()', '85afc19246b4a869432a389eeb1eb520'),
      ('public.zeus_selftest_plan_omforsok_356()', 'a62191b52d1ae2cfe2c446e00a9700e0')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 356: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
end $kalla356r$;

-- ================================================================ triggern först, sedan källorna
drop trigger if exists zeus_zz_byggplan_nekad_356 on public.agent_tasks;

CREATE OR REPLACE FUNCTION public.zeus_nasta_plan_hinder(p_projekt uuid)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_min int := greatest(coalesce((zeus_installning('bygge.nasta_plan_min_timmar') #>> '{}')::int, 1), 0);
  bp board_projects;
  pl zeus_byggplaner;
begin
  if p_projekt = zeus_rokprov_projekt() then
    return 'vantar: rökprovets sandlåda planeras av rökprovet (343)';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'vantar: nödstoppet är på';
  end if;
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false) then
    return 'vantar: Zeus planerar inte själv (bygge.planera_auto är av)';
  end if;
  select * into bp from board_projects where id = p_projekt;
  if bp.id is null or bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(p_projekt) then
    return 'vantar: projektet är inte aktivt eller pausas';
  end if;
  -- Zeus egen cell planeras av självbygget (211), inte här.
  if exists (select 1 from zeus_projekt_infra i where i.project_id = p_projekt and i.sjalv) then
    return 'vantar: Zeus egen cell planeras av självbygget (211)';
  end if;
  -- 237: ett projekt som följer baslinjen planeras först efter ägarens Proceed.
  if not zeus_startklar_332(p_projekt) and not zeus_underlag_finns(p_projekt)
     and not exists (select 1 from zeus_projektanalys a where a.project_id = p_projekt and a.status = 'vantar_svar') then
    return 'vantar: projektets baslinje behöver en ägarfil (repot kan inte läsas och projektet har inga filer) (237)';
  end if;
  if not zeus_startklar_332(p_projekt) then
    -- 306 (Tobias 2026-11-13): har underlaget aldrig kunnat läsas är det orsaken, inte ett Proceed som inget
    -- finns att svara på. Hindret är köns fasta text (provisioneringens orsak).
    if exists (select 1 from zeus_projekt_underlag_ko q where q.project_id = p_projekt and q.omgang < 1 and q.code is not null)
       and not exists (select 1 from zeus_projektanalys x where x.project_id = p_projekt and x.status = 'vantar_svar') then
      return (select 'vantar: projektets underlag kunde inte läsas (' || q.code || '): ' || coalesce(q.hinder, 'okänt hinder')
                from zeus_projekt_underlag_ko q where q.project_id = p_projekt);
    end if;
    return 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)';
  end if;
  if not exists (select 1 from zeus_projektmandat m where m.project_id = p_projekt and m.budget_bygge_sek > 0) then
    return 'budget: projektet har inget mandat med byggbudget';
  end if;
  if zeus_byggplan_kvar(p_projekt) < 5 then
    return 'budget: mindre än 5 kr återstår av byggbudgeten (' || round(zeus_byggplan_kvar(p_projekt), 2) || ' kr)';
  end if;
  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status in ('forslag', 'godkand')) then
    return 'vantar: en plan väntar på ja eller byggs';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    return 'vantar: ett planeringsuppdrag pågår';
  end if;
  if exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p_projekt || ']%'
               and t.created_at > now() - interval '24 hours') then
    return 'vantar: högst ett planeringsuppdrag per projekt och dygn';
  end if;
  -- Ett nej utan kommentar: Zeus väntar 7 dagar. Ett nej med kommentar, eller ny information efteråt (ägarens
  -- kommentar på ett beslut eller en riktning, samma regel som timspärren), släpper spärren: Zeus föreslår en ny
  -- inom ett dygn med kommentaren som underlag (189).
  if exists (select 1 from zeus_byggplaner b where b.project_id = p_projekt and b.status = 'avslagen'
               and b.beslutad_at > now() - interval '7 days'
               and not exists (select 1 from zeus_agarbeslut a where a.byggplan_id = b.id
                                 and nullif(btrim(coalesce(a.kommentar, '')), '') is not null)
               and not exists (select 1 from zeus_agarbeslut a where a.project_id = p_projekt
                                 and nullif(btrim(coalesce(a.kommentar, '')), '') is not null and a.besvarad_at > b.beslutad_at)
               and not exists (select 1 from zeus_overstyrningar o where o.project_id = p_projekt and o.kontroll = 'riktning'
                                 and o.skapad_at > b.beslutad_at)) then
    return 'vantar: ägaren sa nej till ett planförslag utan kommentar för mindre än 7 dagar sedan';
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  if pl.status = 'klar' and coalesce(pl.klar_at, pl.created_at) > now() - make_interval(hours => v_min)
     and not exists (select 1 from zeus_agarbeslut a where a.project_id = p_projekt and a.kommentar is not null
                       and a.besvarad_at > coalesce(pl.klar_at, pl.created_at))
     and not exists (select 1 from zeus_overstyrningar o where o.project_id = p_projekt and o.kontroll = 'riktning'
                       and o.skapad_at > coalesce(pl.klar_at, pl.created_at)) then
    return 'vantar: plan v' || pl.version || ' blev klar för mindre än ' || v_min || ' timmar sedan och ingen ny information har kommit';
  end if;
  return null;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_nasta_plan_lagg(p_projekt uuid, p_via text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_mal text;
  pl zeus_byggplaner;
begin
  if zeus_nasta_plan_hinder(p_projekt) is not null then
    return null;
  end if;
  v_mal := zeus_byggplan_planeringsmal(p_projekt);
  if v_mal is null then
    return null;
  end if;
  select * into pl from zeus_byggplaner where project_id = p_projekt order by version desc limit 1;
  insert into agent_tasks (goal, workspace_id)
  values (v_mal, (select id from zeus_workspaces where slug = 'zeus'))
  returning id into v_id;
  insert into agent_events (task_id, event_type, data)
  values (v_id, 'byggplan_planering',
          jsonb_build_object('project_id', p_projekt, 'via', p_via, 'klass', 'A',
                             'uppfoljning', pl.status = 'klar', 'foregaende_plan', pl.id, 'foregaende_version', pl.version));
  return v_id;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_byggplan_planera()
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_projekt uuid;
  v_id uuid;
begin
  if not coalesce((zeus_installning('bygge.planera_auto') #>> '{}')::boolean, false)
     or coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return null;
  end if;
  select p.id into v_projekt
    from board_projects p join zeus_projektmandat m on m.project_id = p.id
   where p.status = 'aktiv' and m.budget_bygge_sek > 0
     and zeus_byggplan_kvar(p.id) >= 5
     and not exists (select 1 from zeus_byggplaner b where b.project_id = p.id and b.status in ('forslag', 'godkand'))
     and not exists (select 1 from agent_tasks t
                      where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'
                        and (t.status in ('pending', 'claimed', 'running', 'waiting_approval')
                             or t.created_at > now() - interval '24 hours'))
     -- 230: också projekt vars senaste plan är klar, med spärren mot loopar (zeus_nasta_plan_hinder)
     and zeus_nasta_plan_hinder(p.id) is null
   order by p.created_at
   limit 1;
  if v_projekt is null then
    return null;
  end if;
  -- 230: samma väg som stoppvakten; uppdraget och händelsen läggs av zeus_nasta_plan_lagg.
  v_id := zeus_nasta_plan_lagg(v_projekt, 'planera');
  return v_id;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_stoppvakt()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t record;
  p record;
  v_id uuid;
  v_n int := 0;
  v_timmar int := coalesce((zeus_installning('zeus.stoppvakt_timmar') #>> '{}')::int, 2);
  v_forsok int;
  v_orsak text;
  v_senast timestamptz;
  v_rek text;
  v_varfor text;
  v_mal text;
  v_delar int;
  v_klara int;
  v_plan text;
  v_plan_id uuid;
  v_plan_status text;
  v_version int;
  v_hinder text;
  v_uppdrag uuid;
begin
  begin
    perform zeus_baslinjehinder_svep_270();
  exception when others then
    insert into agent_events(event_type,data) values('baslinjehinder270_fel',jsonb_build_object('kod',sqlstate,'fel','Baslinjesvepet avbröts; övrig stoppvakt fortsätter.'));
  end;
  -- 339: en stoppad del stoppar aldrig ett projekt tyst: ett försök med en annan modellfamilj eller en fråga. Före
  -- a)-c), så att "inget nästa steg" inte frågas om ett stopp. Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_stopp_svep_339();
  exception when others then
    insert into agent_events (event_type, data) values ('stopp339_fel', jsonb_build_object('del', 'svep', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  -- 261: Zeus kör själv igen uppdrag i felkön med ett tillfälligt fel, före stoppvaktens frågor. Ett fel här stoppar
  -- aldrig stoppvakten.
  begin
    perform zeus_utredning_tillfalligt_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('utredning_261_fel', jsonb_build_object('del', 'tillfalligt', 'fel', left(sqlerrm, 300)));
  end;
  -- 210: en paus vid säkert checkpoint blir pausad när inget pågår längre (triggrarna gör det oftast först).
  for t in select z.project_id as id from zeus_projekt_paus z where z.lage = 'pausar' loop
    perform zeus_projekt_paus_slutfor(t.id);
  end loop;

  -- 206: uppdrag i felkön som hör till en ersatt byggplan avfärdas direkt. Planen gäller inte längre,
  -- så det finns inget att fråga om. Frågan som redan ligger i kön blir inaktuell nedan.
  for t in
    select x.id from agent_tasks x
      join zeus_byggorder o on o.task_id = x.id
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'ersatt'
     where x.i_felko and x.status = 'failed'
  loop
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = coalesce(felko_orsak, '') || ' Avfärdad av stoppvakten: delen hör till en ersatt byggplan.'
     where id = t.id and i_felko and status = 'failed';
    perform set_config('zeus.uppdrag_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (t.id, 'felko_avfarda', jsonb_build_object('aktor', 'stoppvakt', 'orsak', 'ersatt_plan'));
  end loop;

  -- 229: ordrar i felkön som stoppades på budget löser Zeus själv (höjer och kör igen) i stället för att fråga
  -- ägaren; deras frågor om felkön blir inaktuella nedan. Ett fel i svepet stoppar aldrig stoppvakten.
  begin
    perform zeus_byggorder_budget_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('byggorder_budget_svep_fel', jsonb_build_object('fel', left(sqlerrm, 300)));
  end;

  -- Frågor som inte längre gäller: uppdraget har lämnat felkön, eller projektet har rört sig.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Uppdraget hanterades på annat sätt (Kör igen eller Avfärda i felkön, eller av Zeus själv).'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'felko' and a.status = 'vantar'
     and not exists (select 1 from agent_tasks x where x.id = s.task_id and x.i_felko and x.status = 'failed'
                       and x.felko_at = s.felko_at);
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet rörde sig igen innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and (exists (select 1 from agent_tasks x where x.projekt_id = s.project_id and x.created_at > s.skapad_at)
          or exists (select 1 from zeus_moln_korningar k join zeus_byggorder o on o.id = k.byggorder_id
                      where o.project_id = s.project_id and k.begard_at > s.skapad_at));

  -- 208: en fråga om ett stillastående projekt gäller inte längre när projektet har pausats, i status eller fas.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet pausades eller avvecklades innan du svarade.'
    from zeus_stoppvakt s, board_projects bp
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and a.status = 'vantar'
     and bp.id = s.project_id and (bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat')
                                   or zeus_projekt_pausar(bp.id));  -- 210: pausas vid säkert checkpoint
  -- 208: frågan "inget nästa steg" (c) gäller inte längre när projektet har fått en byggdel att arbeta på.
  update zeus_agarbeslut a
     set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Projektet fick ett nästa steg innan du svarade.'
    from zeus_stoppvakt s
   where s.agarbeslut_id = a.id and s.typ = 'stillastaende' and s.order_id is null and a.status = 'vantar'
     and a.rubrik like 'Projektet har inget nästa steg:%'
     and exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                  where o.project_id = s.project_id and o.status in ('byggs', 'granskas', 'planerad'));

  -- a) Uppdrag som ligger kvar i felkön, båda arbetsytorna. Zeus egna försök syns i frågan.
  for t in
    select x.id, x.goal, x.error, x.felko_orsak, x.felko_at, x.cost_sek, x.projekt_id, w.slug as arbetsyta
      from agent_tasks x left join zeus_workspaces w on w.id = x.workspace_id
     where x.i_felko and x.status = 'failed' and x.felko_at is not null
       -- 203: förbedömningen, körningstaket och skyddsreglerna har redan frågat
       and coalesce(x.error, '') !~* '(Förbedömningen|Stoppad vid (kostnads|tids|steg)tak|Skyddsregeln)'
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'felko' and s.task_id = x.id and s.felko_at = x.felko_at)
       and not exists (select 1 from zeus_utredning u where u.task_id = x.id)  -- 261: utredningens försök räknas av svepet
     order by x.felko_at
     limit 20
  loop
    select count(*) into v_forsok from agent_events where task_id = t.id and event_type = 'sjalv_omforsok';
    -- 206: rekommendation och varför först, kort (Tobias 2026-11-02).
    v_mal := regexp_replace(regexp_replace(coalesce(t.goal, t.id::text), '^\[BYGGORDER [0-9a-f-]+\]\s*', ''), '\s+', ' ', 'g');
    if zeus_sjalv_fel(t.error) and v_forsok < 2 then
      v_rek := 'Ja – kör igen';
      v_varfor := 'Felet ser tillfälligt ut och Zeus har bara försökt ' || v_forsok || ' gång' || case when v_forsok = 1 then '' else 'er' end || '.';
    elsif zeus_sjalv_fel(t.error) then
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Zeus har själv försökt igen ' || v_forsok || ' gånger utan att lyckas.';
    else
      v_rek := 'Nej – avfärda och be Claude utreda';
      v_varfor := 'Felet ligger i uppdraget och försvinner inte av att köra igen. Svara ja bara om orsaken har rättats.';
    end if;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Zeus har stannat: ' || left(v_mal, 140), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_varfor
                 || chr(10) || 'Fel: ' || left(coalesce(t.error, 'inget felmeddelande'), 200)
                 || chr(10) || 'Kostnad hittills: ' || zeus_uppdrag_kostnad_sek(t.id, t.cost_sek)::text || ' kr.', 4000),
            'Zeus kör uppdraget igen (som Kör igen i felkön). Tidigare kostnad ligger kvar.',
            'Uppdraget avfärdas (som Avfärda i felkön). En byggorder som hör till det stoppas.',
            'stoppvakt', t.projekt_id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, task_id, felko_at, project_id)
    values ('felko', v_id, t.id, t.felko_at, t.projekt_id);
    v_n := v_n + 1;
  end loop;

  -- b) Aktiva projekt vars nästa byggdel inte har rört sig: en planerad order utan uppdrag i felkön.
  for p in
    select distinct on (bp.id) bp.id, bp.name, o.id as order_id, o.titel, o.del_nr, o.task_id, o.budget_sek,
           o.bygg_leverantor, o.bygg_modell, o.granskare_leverantor, o.granskare_modell, o.uppdaterad_at
      from board_projects bp
      join zeus_byggplaner pl on pl.project_id = bp.id and pl.status = 'godkand'
      join zeus_byggorder o on o.plan_id = pl.id and o.status = 'planerad'
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')  -- 208: fasen pausad eller avvecklad räknas som pausad
       and not zeus_projekt_pausar(bp.id)  -- 210: pausas vid säkert checkpoint
       and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan
       and not exists (select 1 from agent_tasks x where x.id = o.task_id and x.i_felko)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.id, o.del_nr
  loop
    v_senast := greatest(p.uppdaterad_at,
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x where x.projekt_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_orsak := zeus_stopp_orsak(p.order_id);
    v_rek := case
      when v_orsak like 'Nödstoppet%' then 'Nej – stäng av nödstoppet först'
      when v_orsak like 'Molnbyggen%' then 'Nej – slå på molnbyggen först'
      when v_orsak like 'Byggbudgeten%' then 'Nej – höj budgeten i Styrning först'
      else 'Ja – starta delen' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet står still: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: ' || v_orsak
                 || chr(10) || 'Del ' || p.del_nr || ', "' || p.titel || '", har stått still sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.', 4000),
            'Zeus väljer modell igen om den saknas och släpper ett väntande omförsök, så att delen kan starta.',
            'Inget görs nu. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, p.order_id);
    v_n := v_n + 1;
  end loop;

  -- c) 208: aktiva projekt utan nästa steg. Regeln: ett aktivt projekt har alltid ett körande uppdrag, en
  -- planerad körning eller en synlig blockerare. Saknas allt och har det varit så längre än gränsen, frågar
  -- stoppvakten. 230: ett projekt vars plan är klar får nästa planeringsuppdrag direkt, utan fråga (klass A).
  for p in
    select bp.id, bp.name, bp.created_at
      from board_projects bp
     where bp.status = 'aktiv'
       and bp.phase not in ('Pausat', 'Avvecklat')
       and not zeus_projekt_pausar(bp.id)  -- 210
       and bp.id is distinct from zeus_rokprov_projekt()  -- 343: rökprovets hälsoregel prövar sandlådan
       -- ett uppdrag som väntar eller pågår, i projektet eller som planerar det (189)
       and not exists (select 1 from agent_tasks x
                        where (x.projekt_id = bp.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || bp.id || ']%')
                          and x.status in ('pending', 'claimed', 'running', 'waiting_approval'))
       -- en byggorder som byggs, granskas eller är planerad i en godkänd plan
       and not exists (select 1 from zeus_byggorder o join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
                        where o.project_id = bp.id and o.status in ('byggs', 'granskas', 'planerad'))
       -- en molnkörning som är begärd eller startad
       and not exists (select 1 from zeus_moln_korningar k
                         left join zeus_byggorder o on o.id = k.byggorder_id
                         left join agent_tasks x on x.id = k.task_id
                        where k.status in ('begard', 'startad') and (o.project_id = bp.id or x.projekt_id = bp.id))
       -- en väntande fråga till ägaren (blockeraren syns redan)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = bp.id and b.status = 'vantar')
       -- 339: ett öppet ärende om en stoppad del (hos Claude) är projektets synliga blockerare; ingen fråga om nästa steg
       and not exists (select 1 from zeus_arende a where a.project_id = bp.id and a.kalla = 'stoppad_del'
                         and a.status in ('oppen', 'pagar'))
       -- högst en fråga per projekt och dygn, samma gräns som del b)
       and not exists (select 1 from zeus_stoppvakt s where s.typ = 'stillastaende' and s.project_id = bp.id
                         and s.skapad_at > now() - interval '24 hours')
     order by bp.created_at
     limit 20
  loop
    -- 230: den gällande planen, annars den senast klara (samma definition av klara delar som förut).
    v_plan_id := zeus_byggplan_gallande(p.id);
    select coalesce(jsonb_array_length(pl.delar), 0),
           (select count(distinct o.del_nr) from zeus_byggorder o where o.plan_id = pl.id and o.status = 'godkand'),
           pl.status, pl.version
      into v_delar, v_klara, v_plan_status, v_version
      from zeus_byggplaner pl
     where pl.id = v_plan_id;
    v_delar := coalesce(v_delar, 0); v_klara := coalesce(v_klara, 0);
    v_hinder := null;
    if v_delar > 0 and v_klara >= v_delar then
      -- 230: alla delar är klara. En godkänd plan som triggern missade markeras klar här.
      if v_plan_status = 'godkand' then
        perform zeus_byggplan_markera_klar(v_plan_id);
      end if;
      -- Zeus egen cell planeras av självbygget (211), inte här; som förut frågas den inte.
      continue when exists (select 1 from zeus_projekt_infra i where i.project_id = p.id and i.sjalv);
      v_hinder := zeus_nasta_plan_hinder(p.id);
      if v_hinder is null then
        -- Samma väg som ägarens ja på frågan "inget nästa steg" (208), men utan fråga: klass A.
        v_uppdrag := zeus_nasta_plan_lagg(p.id, 'stoppvakt');
        if v_uppdrag is not null then
          v_n := v_n + 1;
        end if;
        continue;
      end if;
      -- En spärr mot loopar eller ett uppdrag som redan pågår: Zeus väntar själv, ingen fråga.
      continue when v_hinder not like 'budget:%';
    end if;
    -- 306 (Tobias 2026-11-13): utan godkänd plan frågas inte "inget nästa steg" när spärren svarar att projektets
    -- baslinje väntar (läsningen eller Proceed): ägarens ja skulle bara stoppas av samma spärr (237). Budgetfallet
    -- och övriga hinder (till exempel bygge.planera_auto av) frågas som förut.
    continue when v_delar = 0
                  and (coalesce(zeus_nasta_plan_hinder(p.id), '') like 'vantar: projektets underlag kunde inte läsas%'
                       or zeus_nasta_plan_hinder(p.id) = 'vantar: projektets baslinje väntar på ägarens Proceed eller Adjust (237)');
    v_senast := greatest(p.created_at,
      (select max(o.uppdaterad_at) from zeus_byggorder o where o.project_id = p.id),
      (select max(coalesce(x.completed_at, x.started_at, x.created_at)) from agent_tasks x
        where x.projekt_id = p.id or x.goal like '[TEXTLÄGE] [BYGGPLAN ' || p.id || ']%'),
      (select max(coalesce(b.verkstalld_at, b.besvarad_at, b.skapad_at)) from zeus_agarbeslut b where b.project_id = p.id),
      (select max(k.begard_at) from zeus_moln_korningar k join zeus_byggorder o2 on o2.id = k.byggorder_id
        where o2.project_id = p.id));
    continue when v_senast is not null and v_senast > now() - make_interval(hours => v_timmar);
    v_plan := case when v_hinder is not null then
                     'Alla ' || v_delar || ' delar i plan v' || v_version || ' är klara, men Zeus kan inte lägga nästa plan: '
                     || substr(v_hinder, 9) || '.'
                   when v_delar = 0 then 'Projektet har ingen godkänd byggplan.'
                   else v_klara || ' av ' || v_delar || ' delar är klara, och nästa del har ingen byggorder.' end;
    v_rek := case when v_hinder is not null then 'Nej – höj byggbudgeten i Styrning först'
                  else 'Ja – låt Zeus föreslå nästa del' end;
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, forfaller_at, rekommendation)
    values ('ovrigt',
            left('Projektet har inget nästa steg: ' || split_part(p.name, ':', 1), 200),
            left('Rekommendation: ' || v_rek || '.'
                 || chr(10) || 'Varför: projektet är aktivt men inget uppdrag körs, ingen del eller körning är planerad och ingen fråga väntar på dig sedan '
                 || coalesce(to_char(v_senast at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI'), 'start') || '.'
                 || chr(10) || v_plan
                 || chr(10) || 'Vill du inte fortsätta nu: svara nej och pausa projektet i cellens Styrning.', 4000),
            'Zeus lägger ett planeringsuppdrag som föreslår nästa del. Förslaget kommer som en ny fråga till dig.',
            'Inget görs nu. Pausa projektet i Styrning om det ska vila. Stoppvakten frågar tidigast om 24 timmar igen.',
            'stoppvakt', p.id, 'hog', now() + interval '2 days', v_rek)
    returning id into v_id;
    insert into zeus_stoppvakt (typ, agarbeslut_id, project_id, order_id) values ('stillastaende', v_id, p.id, null);
    v_n := v_n + 1;
  end loop;
  -- 339: ett projekt med godkänd plan där inget har hänt på 6 timmar blir ett ärende hos ägaren (efter a)-c), så att
  -- stoppvaktens egna frågor kommer först). Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_stillastaende_339(6);
  exception when others then
    insert into agent_events (event_type, data) values ('stopp339_fel', jsonb_build_object('del', 'stillastaende', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_utredning_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('utredning_261_fel', jsonb_build_object('del', 'svep', 'fel', left(sqlerrm, 300)));
  end;
  return v_n;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_rokprov_343()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  agare text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  namn text[] := array[
    '1. rättigheter och registrering: ingen API-roll kör rökprovets funktioner, vyn bara service_role, triggrarna i rätt ordning, inställningarna, åtta hälsoregler, cron-scheman som hälsan tolkar, de nio ersatta källorna',
    '2. sandlådan: projektet, idén och mandatet (utan publicera, med byggbudget), inget systemkarteuppdrag, stoppförslagen förmarkerade, bindningen gäller bara utanför API:t',
    '3. Mingle: projektet mingle med importerat repo Carneteg/Mingle har en rad i zeus_projektbyggen med en adress',
    '4. drivaren: en natt ger en godkänd plan med en del (15 kr) och en planerad order med nattens markör; en andra start gör ingenting; avstängt och nödstopp startar inget; ingen plan köps och ingen fråga ställs',
    '5. bindningen: Carneteg/zeus-produkter, ett importerat repo, Zeus egen cell, ett annat repo, ett pausat projekt, en tom organisation och organisationen Carneteg nekas; en nekad natt får en rad med hindret och ingen plan',
    '6. stegen: order, moln, bygge, pr och mergad läses ur ordern och molnkörningen och sparas av svepet; en begärd körning räknas med hela tidsgränsen; ett nått steg backar inte',
    '7. taket: reservationer upp till taket går igenom, nästa nekas (budget_spärr), en molnkörning som inte ryms nekas och väljs inte (räknad med orderns tidsgräns, 51 min med 30 godkända), en överhoppad modell och ett annat projekts uppdrag räknas inte; svepet stoppar ordern, ersätter planen och avbryter uppdraget',
    '8. svepet: natten står öppen före sluttiden, stängs efter den (ordern stoppad, planen ersatt), en andra gång ändras inget, en avgjord natt stängs direkt, en plan utanför natten stängs, och en äldre öppen natt stänger inte den nya nattens order',
    '9. hälsoregeln: grön när målet nåddes och före första natten, röd när natten saknas, när den inte nådde målet (med steget som brast), när taket nåddes och när sandlådan inte går att använda; tyst när rökprovet är av; svepet ger ett ärende hos Claude och ingen fråga',
    '10. inga ägarfrågor: en fråga om sandlådan (också med kostnad, via en order i texten eller nattens deltitel) blir ett ärende hos Claude och ingen rad; en annan fråga, och en fråga i en bunt som också nämner ett annat projekts order, släpps in; stoppvakten och planeringen hoppar över sandlådan'];
  fel text[] := array_fill(null::text, array[10]);
  notis text[] := array_fill(null::text, array[10]);
  v_sand constant uuid := 'c0a80343-7f3b-4d2e-9b1a-343000000001';
  v_natt date := (now() at time zone 'UTC')::date;
  t_in timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) - interval '2 hours';
  t_ut timestamptz := zeus_rokprov_sluttid((now() at time zone 'UTC')::date) + interval '1 minute';
  t_fore timestamptz;
  pid uuid;
  ide uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'projekt');
  plan uuid;
  o1 uuid;
  tk uuid;
  t2 uuid;
  pid2 uuid;
  o2 uuid;
  q uuid;
  a uuid;
  r jsonb;
  n int;
  n2 int;
  v text;
  i int;
  rad record;
  pr zeus_model_prices;
  rulla text := 'självtest 343: rullas tillbaka';
begin
  perform set_config('zeus.rokprov_prov_projekt', '', true);

  -- 1
  begin
    if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                 and (p.proname like 'zeus\_rokprov\_%' or p.proname in ('zeus_halsa_regel_rokprov', 'zeus_selftest_rokprov_343'))
                 and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                      or has_function_privilege('service_role', p.oid, 'execute'))) then
      fel[1] := 'en av rökprovets funktioner kan köras av en API-roll';
    elsif has_table_privilege('service_role', 'zeus_rokprov', 'select') or has_table_privilege('authenticated', 'zeus_rokprov', 'select')
       or has_table_privilege('authenticated', 'zeus_rokprov_lage', 'select') or has_table_privilege('anon', 'zeus_rokprov_lage', 'select')
       or not has_table_privilege('service_role', 'zeus_rokprov_lage', 'select')
       or has_table_privilege('service_role', 'zeus_rokprov_lage', 'insert') then
      fel[1] := 'tabellen eller vyn har fel rättigheter';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_vaxel_zzz_rokprov_tak' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_vaxel_log'::regclass and not t.tgisinternal
                    and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and t.tgname > 'zeus_vaxel_zzz_rokprov_tak') then
      fel[1] := 'takets trigger saknas, är avstängd eller går inte sist';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_moln_zz_rokprov_tak' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and t.tgname = 'zeus_moln_z_parallel_guard')
       or exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_moln_korningar'::regclass and not t.tgisinternal
                    and (t.tgtype & 2) = 2 and (t.tgtype & 4) = 4 and t.tgname > 'zeus_moln_zz_rokprov_tak') then
      fel[1] := 'molnkörningarnas tak-trigger saknas, är avstängd eller går inte sist';
    elsif (select count(*) from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and not t.tgisinternal
              and t.tgname = 'zeus_agarbeslut_q_rokprov_343' and t.tgenabled = 'O' and t.tgtype = 7) <> 1
       or not ('zeus_agarbeslut_projekt_fran_plan' < 'zeus_agarbeslut_q_rokprov_343' and 'zeus_agarbeslut_q_rokprov_343' < 'zeus_agarbeslut_routning')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_routning')
       or not exists (select 1 from pg_trigger t where t.tgrelid = 'zeus_agarbeslut'::regclass and t.tgname = 'zeus_agarbeslut_projekt_fran_plan') then
      fel[1] := 'frågornas trigger saknas, är avstängd eller ligger i fel ordning';
    elsif (select string_agg(i2.nyckel || ':' || i2.typ, ',' order by i2.nyckel) from zeus_installningar i2 where i2.nyckel like 'rokprov.%')
          is distinct from 'rokprov.mal_steg:text,rokprov.pa:bool,rokprov.tak_sek_per_natt:heltal' then
      fel[1] := 'inställningarna: ' || coalesce((select string_agg(i2.nyckel, ',') from zeus_installningar i2 where i2.nyckel like 'rokprov.%'), 'inga');
    elsif cardinality(zeus_halsa_regelnamn()) <> 8 or (zeus_halsa_regelnamn())[8] <> 'rokprov'
       or zeus_halsa_rubrik('rokprov') <> 'Nattens rökprov' then
      fel[1] := 'hälsoregeln rokprov är inte registrerad som den åttonde regeln';
    elsif zeus_halsa_cron_minuter('20 0 * * *') is distinct from 1440 or zeus_halsa_cron_minuter('*/5 * * * *') is distinct from 5 then
      fel[1] := 'hälsan tolkar inte rökprovets cron-scheman';
    else
      for rad in select * from (values
          ('zeus_nasta_plan_hinder(uuid)', 'ea1bf7abaa1b8ea57a1211035ed16bcb'),
          ('zeus_stoppvakt()', 'cf4a3a682a3c029d9b0eed4be5b6df3d'),
          ('zeus_projekt_dispatch()', '20ae529d987c69022ca80652abd2b48f'),
          ('zeus_projekt_komponent_dispatch()', '4b7e9cd2e22d771e61b1a61d0e7af168'),
          ('zeus_halsa_regelnamn()', '71d0b5f5dccce6c6332bc52212c7420b'),
          ('zeus_halsa_rubrik(text)', '312bf6fab58de3bcd4263a97e96d7711'),
          ('zeus_halsa_fynd(timestamp with time zone)', 'beca5dc06516fd77e982a03d0e2681d4'),
          ('zeus_selftest_halsa_341()', '8b7873bd9cfc6829c474da292aa47ab7'),
          ('zeus_moln_nasta_bygge()', '6a8c7d05d062e8435ca45123d1c559d7')) x(fn, m) loop
        if md5(pg_get_functiondef(to_regprocedure('public.' || rad.fn))) is distinct from rad.m then
          fel[1] := coalesce(fel[1] || '; ', '') || rad.fn || ' har inte 343:s källa';
        end if;
      end loop;
    end if;
    if fel[1] is null and to_regclass('cron.job') is not null then
      execute $q$select string_agg(j.jobname || '=' || j.schedule || '=' || j.active, ',' order by j.jobname)
                   from cron.job j where j.jobname in ('zeus-rokprov-start', 'zeus-rokprov-svep')$q$ into v;
      if v is distinct from 'zeus-rokprov-start=20 0 * * *=true,zeus-rokprov-svep=*/5 * * * *=true' then
        fel[1] := 'cron: ' || coalesce(v, 'inga jobb');
      end if;
    end if;
  exception when others then fel[1] := sqlerrm;
  end;

  -- 2
  begin
    if not exists (select 1 from board_projects p where p.id = v_sand and p.slug = 'rokprov-sandlada') then
      fel[2] := 'sandlådans projekt finns inte med slugen rokprov-sandlada';
    elsif not exists (select 1 from zeus_projektmandat m join zeus_ideer i2 on i2.id = m.ide_id
                       where m.project_id = v_sand and m.budget_bygge_sek > 0 and not ('publicera' = any (m.mandat))
                         and m.kalla = 'import' and i2.project_id = v_sand and i2.status = 'godkand') then
      fel[2] := 'sandlådans idé eller mandat saknas, saknar byggbudget eller har publicera';
    elsif exists (select 1 from agent_tasks t where t.source = 'systemkarta' and t.goal like '%[SYSTEMKARTA] ' || v_sand::text || '%'
                    and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      fel[2] := 'ett systemkarteuppdrag för sandlådan väntar eller körs';
    elsif (select count(distinct l.kriterium) from zeus_stoppforslag_logg l where l.project_id = v_sand
              and l.kriterium in ('bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt')) <> 4 then
      fel[2] := 'stoppförslagen är inte förmarkerade';
    elsif exists (select 1 from zeus_projekt_infra x where x.project_id = v_sand
                    and (x.sjalv or x.importerad or lower(split_part(x.repo, '/', 1)) = 'carneteg')) then
      fel[2] := 'sandlådans infra pekar på Zeus egen cell, ett importerat repo eller Carneteg';
    elsif zeus_rokprov_projekt() <> v_sand then
      fel[2] := 'zeus_rokprov_projekt ger inte sandlådan';
    else
      -- Via API:t (en roll i JWT) gäller aldrig provvärdet.
      perform set_config('zeus.rokprov_prov_projekt', gen_random_uuid()::text, true);
      perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
      if zeus_rokprov_projekt() <> v_sand then
        fel[2] := 'provvärdet för projektet gällde via API:t';
      end if;
      perform set_config('request.jwt.claims', '', true);
      if fel[2] is null and zeus_rokprov_projekt() = v_sand then
        fel[2] := 'provvärdet för projektet gällde inte utanför API:t';
      end if;
      perform set_config('zeus.rokprov_prov_projekt', '', true);
      -- Med en giltig organisation och ett aktivt projekt har sandlådan inget hinder.
      update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
      if fel[2] is null and exists (select 1 from board_projects p where p.id = v_sand and p.status = 'aktiv'
                                      and p.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(p.id))
         and not exists (select 1 from zeus_projekt_infra x where x.project_id = v_sand and x.status = 'blockerad')
         and zeus_rokprov_hinder(v_sand) is not null then
        fel[2] := 'sandlådan har ett hinder: ' || zeus_rokprov_hinder(v_sand);
      end if;
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then fel[2] := coalesce(fel[2], sqlerrm); end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);

  -- 3
  begin
    select string_agg(p.id::text, ',') into v
      from board_projects p join zeus_projekt_infra x on x.project_id = p.id
     where p.slug = 'mingle' and x.importerad and not x.sjalv and x.repo = 'Carneteg/Mingle'
       and not exists (select 1 from zeus_projektbyggen b where b.project_id = p.id and b.slug = 'mingle' and b.url ~ '^https://');
    if v is not null then
      fel[3] := 'Mingle saknar raden i zeus_projektbyggen med en adress';
    end if;
  exception when others then fel[3] := sqlerrm;
  end;

  -- 4-10: fixturen, ett eget projekt som pekas ut som sandlåda
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    update zeus_installningar set varde = '100000' where nyckel = 'budget.manadstak_totalt_sek';
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
    update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
    update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
    update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
    update zeus_installningar set varde = '15' where nyckel = 'bygge.order_budget_min_liten_sek';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 343', 'Fixtur för självtest 343. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 343.', 'selftest-rokprov-343')
    returning id into pid;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 343', '{"sammanfattning":"Fixtur för självtest 343."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 600, 0, 0, '{}', 'Fixtur för självtest 343.', 'import');
    perform set_config('zeus.rokprov_prov_projekt', pid::text, true);
    if zeus_rokprov_projekt() <> pid then
      raise exception 'fixturprojektet pekas inte ut som sandlåda';
    end if;

    -- 4
    begin
      update zeus_installningar set varde = 'false' where nyckel = 'rokprov.pa';
      r := zeus_rokprov_starta(t_in);
      if r is distinct from '{"av": true}'::jsonb or exists (select 1 from zeus_rokprov x where x.project_id = pid) then
        fel[4] := 'avstängt rökprov startade: ' || r::text;
      end if;
      update zeus_installningar set varde = 'true' where nyckel = 'rokprov.pa';
      update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
      r := zeus_rokprov_starta(t_in);
      if fel[4] is null and (r is distinct from '{"nodstopp": true}'::jsonb or exists (select 1 from zeus_rokprov x where x.project_id = pid)) then
        fel[4] := 'nödstoppet stoppade inte starten: ' || r::text;
      end if;
      update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[4] is not null then
        null;
      elsif plan is null or o1 is null or rad.plan_id is distinct from plan or rad.order_id is distinct from o1
         or rad.steg <> 'order' or rad.avslutad_at is not null or rad.markor !~ ('^rokprov-' || to_char(v_natt, 'YYYYMMDD') || '-[0-9a-f]{8}$') then
        fel[4] := 'starten gav ' || r::text || ' och raden ' || coalesce(to_jsonb(rad)::text, 'saknas');
      elsif not exists (select 1 from zeus_byggplaner b where b.id = plan and b.project_id = pid and b.status = 'godkand'
                          and jsonb_array_length(b.delar) = 1 and b.total_sek = 15 and b.foreslagen_av_task is null) then
        fel[4] := 'planen är inte godkänd med en del på 15 kr';
      elsif not exists (select 1 from zeus_byggorder o where o.id = o1 and o.plan_id = plan and o.project_id = pid and o.status = 'planerad'
                          and o.budget_sek = 15 and o.sokvagar = array['index.html', 'tests/rokprov.test.js']
                          and o.titel = 'Rökprovets nattmarkör ' || v_natt and position(rad.markor in o.mal) > 0
                          and cardinality(o.klart_nar) = 2) then
        fel[4] := 'ordern har fel form: ' || coalesce((select to_jsonb(o)::text from zeus_byggorder o where o.id = o1), 'saknas');
      elsif zeus_rokprov_nadd(plan) <> 'order' then
        fel[4] := 'nått steg efter starten: ' || zeus_rokprov_nadd(plan);
      elsif not exists (select 1 from zeus_projekt_infra x where x.project_id = pid and x.repo = 'zeus-projekt/selftest-rokprov-343'
                          and not x.sjalv and not x.importerad) or zeus_rokprov_hinder(pid) is not null then
        fel[4] := 'provisioneringen köades inte i projektets eget repo: ' || coalesce(zeus_rokprov_hinder(pid), 'ingen rad');
      else
        r := zeus_rokprov_starta(t_in);
        if r ->> 'redan' is distinct from 'true' or (select count(*) from zeus_byggplaner b where b.project_id = pid) <> 1
           or (select count(*) from zeus_rokprov x where x.project_id = pid) <> 1 then
          fel[4] := 'en andra start samma natt gjorde något: ' || r::text;
        elsif exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || pid::text || ']%') then
          fel[4] := 'ett planeringsuppdrag lades för sandlådan';
        elsif exists (select 1 from zeus_agarbeslut b where b.project_id = pid) then
          fel[4] := 'en ägarfråga ställdes om sandlådan';
        elsif exists (select 1 from agent_tasks t where t.projekt_id = pid and t.source = 'projekt' and t.goal like '[TEXTLÄGE] [PROJEKT]%') then
          fel[4] := 'ett projektuppdrag (zeus-produkter) lades för sandlådan';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[4] := coalesce(fel[4], sqlerrm); end if;
    end;

    -- 5
    begin
      insert into zeus_projekt_infra (project_id, slug, repo, team_id, status)
      values (pid, 'selftest-rokprov-343', 'Carneteg/zeus-produkter', 'team_selftest', 'klar');
      if coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans repo är Carneteg/zeus-produkter%' then
        fel[5] := 'Carneteg/zeus-produkter: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      r := zeus_rokprov_starta(t_in);
      if fel[5] is null and (r ->> 'hinder' is null or exists (select 1 from zeus_byggplaner b where b.project_id = pid)
           or not exists (select 1 from zeus_rokprov x where x.natt = v_natt and x.project_id = pid and x.avslut = 'hinder'
                            and x.steg = 'start' and x.plan_id is null and x.hinder like 'sandlådans repo är%')) then
        fel[5] := 'en nekad natt: ' || r::text;
      end if;
      update zeus_projekt_infra set repo = 'zeus-projekt/nagot-annat' where project_id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans repo är zeus-projekt/nagot-annat%' then
        fel[5] := 'ett annat repo: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_projekt_infra set repo = 'Carneteg/Mingle', importerad = true where project_id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans infra är ett importerat repo%' then
        fel[5] := 'ett importerat repo: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_projekt_infra set repo = 'zeus-projekt/selftest-rokprov-343', importerad = false where project_id = pid;
      if fel[5] is null and zeus_rokprov_hinder(pid) is not null then
        fel[5] := 'projektets eget repo nekades: ' || zeus_rokprov_hinder(pid);
      end if;
      update zeus_installningar set varde = '""' where nyckel = 'projekt.github_org';
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'projekt.github_org%' then
        fel[5] := 'en tom organisation: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_installningar set varde = '"Carneteg"' where nyckel = 'projekt.github_org';
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'projekt.github_org%' then
        fel[5] := 'organisationen Carneteg: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      update zeus_installningar set varde = '"zeus-projekt"' where nyckel = 'projekt.github_org';
      -- Zeus egen cell (raden med sjalv, Carneteg/Project-Zeus). 228:s vakt binder sjalv till projektet project-zeus,
      -- som slugkontrollen redan nekar; provet sätter därför markeringen på fixturens rad med triggrarna avstängda för
      -- två satser (session_replication_role, bara i den här deltransaktionen). Får rollen inte sätta värdet (42501,
      -- fångat i en egen deltransaktion kring just det anropet) hoppas fallet över och utfallet säger det;
      -- databasprovet (tests/db/rokprov_343.sh) kör det alltid.
      begin
        begin
          perform set_config('session_replication_role', 'replica', true);
        exception when insufficient_privilege then
          notis[5] := 'ok; Zeus egen cell: hoppat (42501)';
        end;
        if notis[5] is null then
          update zeus_projekt_infra set sjalv = false where sjalv and project_id <> pid;
          update zeus_projekt_infra set repo = 'Carneteg/Project-Zeus', slug = 'project-zeus', sjalv = true where project_id = pid;
          perform set_config('session_replication_role', 'origin', true);
          if fel[5] is null and zeus_rokprov_hinder(pid) is distinct from 'sandlådans infra är Zeus egen cell' then
            fel[5] := 'Zeus egen cell: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
          end if;
        end if;
        raise exception '%', rulla;
      exception when others then
        if sqlerrm <> rulla then fel[5] := coalesce(fel[5], 'Zeus egen cell: ' || sqlerrm); end if;
      end;
      update board_projects set status = 'pausad' where id = pid;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(pid), '') not like 'sandlådans projekt är inte aktivt%' then
        fel[5] := 'ett pausat projekt: ' || coalesce(zeus_rokprov_hinder(pid), 'inget hinder');
      end if;
      if fel[5] is null and coalesce(zeus_rokprov_hinder(gen_random_uuid()), '') <> 'sandlådans projekt finns inte' then
        fel[5] := 'ett projekt som inte finns nekades inte';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[5] := coalesce(fel[5], sqlerrm); end if;
    end;

    -- 6
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      -- En begärd molnkörning: steget moln, uppdraget hör till sandlådan, och körningen räknas med hela tidsgränsen.
      update zeus_installningar set varde = '30' where nyckel = 'bygge.tid_auto_max_min';
      update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: molnkörningens uppdrag', ws, 'pending')
      returning id into tk;
      perform set_config('zeus.moln_korning_fn', '1', true);
      insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
      perform set_config('zeus.moln_korning_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if rad.steg <> 'moln' or rad.kostnad_sek <> 2.40 or not zeus_rokprov_ar_uppdrag(tk, pid) then
        fel[6] := 'en begärd molnkörning gav steget ' || rad.steg || ' och kostnaden ' || rad.kostnad_sek;
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'byggs' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'bygge' then
        fel[6] := 'en order som byggs gav steget ' || (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (select x.steg || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'pr' then
        fel[6] := 'en inlämnad order gav ' || (select x.steg || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      -- Underkänd med PR: steget pr står kvar (läst ur pr_nummer), och ett nått steg backar inte när ordern stoppas.
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'planerad', pr_nummer = 343 where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if fel[6] is null and zeus_rokprov_nadd(plan) <> 'pr' then
        fel[6] := 'en order med PR-nummer gav steget ' || zeus_rokprov_nadd(plan);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set pr_nummer = null where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and (zeus_rokprov_nadd(plan) <> 'moln'
                             or (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'pr') then
        fel[6] := 'ett nått steg backade: ' || (select x.steg from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
      end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[6] is null and ((select x.steg || ':' || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 'mergad:klar'
                             or (select b.status from zeus_byggplaner b where b.id = plan) = 'ersatt'
                             or (select o.status from zeus_byggorder o where o.id = o1) <> 'godkand') then
        fel[6] := 'en godkänd order gav ' || (select x.steg || ':' || coalesce(x.avslut, '') from zeus_rokprov x where x.natt = v_natt and x.project_id = pid)
                  || ', plan ' || (select b.status from zeus_byggplaner b where b.id = plan);
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[6] := coalesce(fel[6], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.moln_korning_fn', '', true);

    -- 7
    begin
      select * into pr from zeus_model_prices x
       where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
         and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any (w.tillatna_leverantorer))
         and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
       order by x.model limit 1;
      if pr.provider is null then
        perform zeus_testhjalp_projekt_nycklar();
        select * into pr from zeus_model_prices x
         where x.aktiv and x.provider = 'anthropic' and x.tier <> 'abonnemang'
           and exists (select 1 from zeus_workspaces w where w.id = ws and x.provider = any (w.tillatna_leverantorer))
           and coalesce((zeus_modellanslutning_gate_intern_279(ws, x.provider, x.model) ->> 'allowed')::boolean, false)
         order by x.model limit 1;
      end if;
      update zeus_workspaces set status = 'aktiv', vaxel_pa = true, monthly_budget_sek = zeus_workspace_month_spend(id) + 1000 where id = ws;
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: orderns uppdrag i sandlådan', ws, 'pending')
      returning id into tk;
      insert into agent_tasks (goal, workspace_id, status)
      values ('Självtest 343: ett annat projekts uppdrag', ws, 'pending')
      returning id into t2;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set task_id = tk where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      if pr.provider is null then
        fel[7] := 'ingen modell att reservera med i arbetsytan projekt';
      elsif not zeus_rokprov_ar_uppdrag(tk, pid) or zeus_rokprov_ar_uppdrag(t2, pid) or zeus_rokprov_ar_uppdrag(tk, v_sand) then
        fel[7] := 'uppdragen hänförs fel till sandlådan';
      else
        -- Godkänd tid 30 min (224:s automatiska tak): körningens tidsgräns är 207:s 51 min, alltså 4,08 kr, inte 2,40.
        -- Vid 15 kr ryms den (19,08 av 20 kr) och räknas sedan med 4,08 kr medan den pågår; vid 16 kr nekas den
        -- (20,08 kr), också av urvalet. Rullas tillbaka.
        begin
          perform set_config('zeus.byggorder_fn', '1', true);
          update zeus_byggorder set godkand_min = 30 where id = o1;
          perform set_config('zeus.byggorder_fn', '', true);
          if zeus_moln_order_timeout_min(o1) <> 51 then
            fel[7] := 'tidsgränsen för en order med 30 godkända minuter är ' || zeus_moln_order_timeout_min(o1) || ' min, inte 51';
          end if;
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 15, 'selftest-343:g1');
          if fel[7] is null and zeus_rokprov_moln_hinder(pid, o1) is not null then
            fel[7] := 'en molnkörning med 30 godkända minuter som ryms (15 + 4,08 av 20 kr) nekades: ' || zeus_rokprov_moln_hinder(pid, o1);
          end if;
          if fel[7] is null then
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              perform set_config('zeus.moln_korning_fn', '', true);
              if zeus_rokprov_natt_kostnad(v_natt, pid) <> 19.08 then
                fel[7] := 'en pågående körning med 30 godkända minuter räknas med '
                          || (zeus_rokprov_natt_kostnad(v_natt, pid) - 15) || ' kr, inte 4,08';
              end if;
              raise exception '%', rulla;
            exception when others then
              perform set_config('zeus.moln_korning_fn', '', true);
              if sqlerrm <> rulla then fel[7] := coalesce(fel[7], 'en molnkörning som ryms (15 + 4,08 av 20 kr) nekades: ' || sqlerrm); end if;
            end;
          end if;
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-343:g2');
          if fel[7] is null and coalesce(zeus_rokprov_moln_hinder(pid, o1), '') not like '%molnkörningen kan kosta upp till 4.08 kr' then
            fel[7] := 'molnkörningens hinder vid 16 kr och 30 godkända minuter: ' || coalesce(zeus_rokprov_moln_hinder(pid, o1), 'inget');
          end if;
          if fel[7] is null then
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              fel[7] := 'en molnkörning med 30 godkända minuter över taket (16 + 4,08 av 20 kr) gick igenom';
            exception when others then
              if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 4.08 kr (343)' then
                fel[7] := 'fel nej för en molnkörning med 30 godkända minuter: ' || sqlerrm;
              end if;
            end;
            perform set_config('zeus.moln_korning_fn', '', true);
          end if;
          raise exception '%', rulla;
        exception when others then
          if sqlerrm <> rulla then fel[7] := coalesce(fel[7], 'godkänd tid 30 min: ' || sqlerrm); end if;
        end;
        perform set_config('zeus.byggorder_fn', '', true);
        perform set_config('zeus.moln_korning_fn', '', true);
        begin
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 12, 'selftest-343:1');
          insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
          values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 7, 'selftest-343:2');
        exception when others then fel[7] := 'en reservation under taket nekades: ' || sqlerrm;
        end;
        if fel[7] is null and zeus_rokprov_natt_kostnad(v_natt, pid) <> 19 then
          fel[7] := 'nattens kostnad efter 12 + 7 kr: ' || zeus_rokprov_natt_kostnad(v_natt, pid);
        end if;
        -- Molnkörningarna: vid 19 kr ryms ingen körning (värsta fall 30 min x 8 öre = 2,40 kr). Triggern nekar,
        -- urvalet zeus_moln_nasta_bygge prövar samma hinder, ett annat projekt nekas inte, och med taket 22 kr ryms den.
        if fel[7] is null then
          if zeus_rokprov_moln_hinder(pid, o1) is null or zeus_rokprov_moln_hinder(gen_random_uuid(), o1) is not null
             or zeus_rokprov_moln_hinder(null, o1) is not null then
            fel[7] := 'molnkörningens hinder vid 19 kr: ' || coalesce(zeus_rokprov_moln_hinder(pid, o1), 'inget');
          elsif position('and zeus_rokprov_moln_hinder(o.project_id, o.id) is null'
                         in pg_get_functiondef(to_regprocedure('public.zeus_moln_nasta_bygge()'))) = 0 then
            fel[7] := 'urvalet zeus_moln_nasta_bygge prövar inte rökprovets tak';
          else
            begin
              perform set_config('zeus.moln_korning_fn', '1', true);
              insert into zeus_moln_korningar (task_id, forsok, byggorder_id) values (tk, 0, o1);
              fel[7] := 'en molnkörning över taket (19 + 2,40 av 20 kr) gick igenom';
            exception when others then
              if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%molnkörningen kan kosta upp till 2.40 kr (343)' then
                fel[7] := 'fel nej för en molnkörning över taket: ' || sqlerrm;
              end if;
            end;
            perform set_config('zeus.moln_korning_fn', '', true);
            update zeus_installningar set varde = '22' where nyckel = 'rokprov.tak_sek_per_natt';
            if fel[7] is null and zeus_rokprov_moln_hinder(pid, o1) is not null then
              fel[7] := 'en molnkörning som ryms (19 + 2,40 av 22 kr) nekades: ' || zeus_rokprov_moln_hinder(pid, o1);
            end if;
            update zeus_installningar set varde = '20' where nyckel = 'rokprov.tak_sek_per_natt';
          end if;
        end if;
        if fel[7] is null then
          begin
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1.01, 'selftest-343:3');
            fel[7] := 'en reservation över taket (19 + 1,01 av 20 kr) gick igenom';
          exception when others then
            if sqlerrm not like 'budget_spärr: rökprovets tak är 20 kr per natt%' then fel[7] := 'fel nej över taket: ' || sqlerrm; end if;
          end;
        end if;
        if fel[7] is null then
          begin
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, fel, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'hoppad', 0, 'självtest 343: överhoppad', 'selftest-343:4');
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, t2, 'koda-liten', pr.provider, pr.model, 'reserverad', 50, 'selftest-343:5');
            insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, trace_id)
            values (ws, tk, 'koda-liten', pr.provider, pr.model, 'reserverad', 1, 'selftest-343:6');
          exception when others then fel[7] := 'en överhoppad modell, ett annat uppdrag eller exakt taket nekades: ' || sqlerrm;
          end;
        end if;
        if fel[7] is null and zeus_rokprov_natt_kostnad(v_natt, pid) <> 20 then
          fel[7] := 'nattens kostnad vid taket: ' || zeus_rokprov_natt_kostnad(v_natt, pid);
        end if;
        if fel[7] is null then
          r := zeus_rokprov_svep(t_in);
          select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
          if rad.avslut is distinct from 'tak' or not rad.tak_natt or rad.kostnad_sek <> 20 or rad.avslutad_at is null then
            fel[7] := 'svepet vid taket: ' || to_jsonb(rad)::text;
          elsif (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1) not like 'stoppad Rökprovet: nattens tak är nått (20%' then
            fel[7] := 'ordern stoppades inte av taket: ' || (select o.status || ' ' || coalesce(o.utfall, '') from zeus_byggorder o where o.id = o1);
          elsif (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt' then
            fel[7] := 'planen ersattes inte';
          elsif (select t.status from agent_tasks t where t.id = tk) <> 'cancelled' then
            fel[7] := 'orderns väntande uppdrag avbröts inte: ' || (select t.status from agent_tasks t where t.id = tk);
          elsif (select t.status from agent_tasks t where t.id = t2) <> 'pending' then
            fel[7] := 'ett annat projekts uppdrag ändrades';
          end if;
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[7] := coalesce(fel[7], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);

    -- 8
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_in);
      if (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is not null
         or (select o.status from zeus_byggorder o where o.id = o1) <> 'planerad' then
        fel[8] := 'natten stängdes före sluttiden: ' || r::text;
      end if;
      r := zeus_rokprov_svep(t_ut);
      select * into rad from zeus_rokprov x where x.natt = v_natt and x.project_id = pid;
      if fel[8] is null and (rad.avslut is distinct from 'sluttid' or rad.avslutad_at is distinct from t_ut or rad.steg <> 'order'
           or (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1) <> 'stoppad Rökprovet: nattens sluttid 04:30 UTC har passerat (343).'
           or (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt') then
        fel[8] := 'efter sluttiden: ' || to_jsonb(rad)::text || ' order ' || (select o.status from zeus_byggorder o where o.id = o1);
      end if;
      r := zeus_rokprov_svep(t_ut + interval '5 minutes');
      if fel[8] is null and ((r ->> 'stangda')::int <> 0
           or (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is distinct from t_ut) then
        fel[8] := 'ett andra svep ändrade något: ' || r::text;
      end if;
      -- En plan som läggs utanför natten (till exempel ett nytt försök från 339) stängs av nästa svep.
      r := zeus_byggplan_foresla(pid, (select b.delar from zeus_byggplaner b where b.id = plan), 'Självtest 343: en plan utanför natten.', null);
      r := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
      o1 := (r ->> 'forsta_order')::uuid;
      r := zeus_rokprov_svep(t_ut + interval '10 minutes');
      if fel[8] is null and ((r ->> 'stangda')::int < 2 or (select o.status || ' ' || o.utfall from zeus_byggorder o where o.id = o1)
                               <> 'stoppad Rökprovet: ingen natt pågår (343).'
           or exists (select 1 from zeus_byggplaner b where b.project_id = pid and b.status in ('forslag', 'godkand'))) then
        fel[8] := 'en plan utanför natten stängdes inte: ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    begin
      -- En äldre natt som står öppen (svepet har inte gått): nästa start avslutar den, och svepet efteråt låter den
      -- nya nattens order vara.
      r := zeus_rokprov_starta(t_in - interval '1 day');
      r := zeus_rokprov_starta(t_in);
      o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_in);
      if (select x.avslut from zeus_rokprov x where x.natt = v_natt - 1 and x.project_id = pid) is distinct from 'sluttid'
         or (select x.avslutad_at from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is not null
         or (select o.status from zeus_byggorder o where o.id = o1) is distinct from 'planerad'
         or (select count(*) from zeus_byggorder o where o.project_id = pid and o.status = 'stoppad') <> 1 then
        fel[8] := coalesce(fel[8], 'en äldre öppen natt stängde den nya nattens order: ' || r::text);
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    begin
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = 'Självtest 343: underkänd.' where id = o1;
      perform set_config('zeus.byggorder_fn', '', true);
      r := zeus_rokprov_svep(t_in);
      if fel[8] is null and ((select x.avslut from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) is distinct from 'avgjord'
           or (select b.status from zeus_byggplaner b where b.id = plan) <> 'ersatt') then
        fel[8] := 'en avgjord natt stängdes inte: ' || coalesce((select x.avslut from zeus_rokprov x where x.natt = v_natt and x.project_id = pid), 'öppen');
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[8] := coalesce(fel[8], sqlerrm); end if;
    end;
    perform set_config('zeus.byggorder_fn', '', true);

    -- 9
    begin
      perform set_config('zeus.halsa_prov_cron', '[]', true);
      update zeus_installningar set varde = '50' where nyckel = 'halsa.max_nya_per_svep';
      -- Före första natten (projektet skapades nyss): grönt. Två dygn senare utan rad: rött.
      -- 355: "före första natten" räknas från fixturens första natt som hälsoregeln gör (den första starten 00:20 UTC
      -- efter att projektet skapades), inte från klockan nu: skapad 00:00-00:20 UTC är dagens natt redan den första.
      t_fore := zeus_rokprov_sluttid((select case when b.created_at <= ((b.created_at at time zone 'UTC')::date::timestamp
                                                                      + interval '20 minutes') at time zone 'UTC'
                                                  then (b.created_at at time zone 'UTC')::date
                                                  else (b.created_at at time zone 'UTC')::date + 1 end
                                        from board_projects b where b.id = pid)) - interval '1 minute';
      if t_fore is null
         or exists (select 1 from zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov' and f.lage = 'rott')
         or not exists (select 1 from zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov' and f.lage = 'ok' and f.signatur = 'halsa:rokprov') then
        fel[9] := 'före första natten var regeln röd: ' || coalesce((select string_agg(f.detalj, ' | ') from zeus_halsa_fynd(t_fore) f where f.regel = 'rokprov'), 'ingen rad');
      elsif (select string_agg(f.signatur, ',') from zeus_halsa_fynd(t_ut + interval '2 days') f where f.regel = 'rokprov' and f.lage = 'rott'
                and f.detalj like 'Rökprovet för natten ' || (v_natt + 2) || ' startade inte%') is distinct from 'halsa:rokprov:natt' then
        fel[9] := 'en natt utan rad var inte röd: ' || coalesce((select string_agg(f.signatur || ' ' || f.detalj, ' | ') from zeus_halsa_fynd(t_ut + interval '2 days') f where f.regel = 'rokprov'), 'ingen rad');
      end if;
      r := zeus_rokprov_starta(t_in);
      plan := (r ->> 'plan')::uuid; o1 := (r ->> 'order')::uuid;
      r := zeus_rokprov_svep(t_ut);
      select f.detalj into v from zeus_halsa_fynd(t_ut) f where f.signatur = 'halsa:rokprov:natt' and f.lage = 'rott';
      if fel[9] is not null then
        null;
      elsif v is null or v not like 'Rökprovet natten ' || v_natt || ' nådde steget order; målet är pr. Det brast före steget moln.%'
         or v not like '%Senaste ordern: stoppad%' or v not like '%Avslut: sluttid.' then
        fel[9] := 'en natt under målet: ' || coalesce(v, 'inget fynd');
      elsif exists (select 1 from zeus_halsa_fynd(t_in) f where f.signatur = 'halsa:rokprov:natt') then
        fel[9] := 'natten var röd före sin sluttid';
      else
        n := (select count(*) from zeus_agarbeslut);
        r := zeus_halsa_kor(t_ut);
        if not exists (select 1 from zeus_arende x where x.kalla = 'halsa' and x.signatur = 'halsa:rokprov:natt' and x.status = 'oppen'
                         and x.klass = 'arbete' and x.ansvarig = 'claude' and x.rubrik like 'Hälsan: Nattens rökprov:%'
                         and x.beskrivning like 'Vad: Rökprovet natten%' and x.underlag ->> 'regel' = 'rokprov') then
          fel[9] := 'hälsans svep gav inget ärende hos Claude för rökprovet: ' || left(r::text, 300);
        elsif (select count(*) from zeus_agarbeslut) <> n then
          fel[9] := 'hälsans svep lade en ägarfråga';
        end if;
        -- Målet order är nått: grönt. Avstängt: tyst.
        update zeus_installningar set varde = '"order"' where nyckel = 'rokprov.mal_steg';
        if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott') then
          fel[9] := 'en natt som nådde målet var röd';
        end if;
        update zeus_installningar set varde = '"pr"' where nyckel = 'rokprov.mal_steg';
        update zeus_rokprov set tak_natt = true, kostnad_sek = 20, steg = 'pr', fragor = 2 where natt = v_natt and project_id = pid;
        if fel[9] is null and (select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott')
             is distinct from 'halsa:rokprov:fragor,halsa:rokprov:tak' then
          fel[9] := 'taket och frågorna: ' || coalesce((select string_agg(f.signatur, ',' order by f.signatur) from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott'), 'inga fynd');
        end if;
        update board_projects set status = 'pausad' where id = pid;
        if fel[9] is null and not exists (select 1 from zeus_halsa_fynd(t_ut) f where f.signatur = 'halsa:rokprov:sandlada'
                                            and f.detalj like 'Rökprovets sandlåda kan inte användas: sandlådans projekt är inte aktivt%') then
          fel[9] := 'en sandlåda som inte går att använda var inte röd';
        end if;
        update zeus_installningar set varde = 'false' where nyckel = 'rokprov.pa';
        if fel[9] is null and exists (select 1 from zeus_halsa_fynd(t_ut) f where f.regel = 'rokprov' and f.lage = 'rott') then
          fel[9] := 'ett avstängt rökprov var rött';
        end if;
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[9] := coalesce(fel[9], sqlerrm); end if;
    end;
    perform set_config('zeus.halsa_prov_cron', '', true);

    -- 10
    begin
      r := zeus_rokprov_starta(t_in);
      o1 := (r ->> 'order')::uuid;
      n := (select count(*) from zeus_agarbeslut);
      insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, rekommendation)
      values ('ovrigt', 'Projektet har inget nästa steg: Självtest 343', 'Prov för 343: stoppvaktens fråga om sandlådan.',
              'Zeus föreslår nästa del.', 'Inget görs nu.', 'stoppvakt', pid, 'hog', 'Ja – låt Zeus föreslå nästa del')
      returning id into q;
      a := nullif(current_setting('zeus.beslut_arende', true), '')::uuid;
      if q is not null or (select count(*) from zeus_agarbeslut) <> n then
        fel[10] := 'en fråga om sandlådan släpptes in i beslutskön';
      elsif not exists (select 1 from zeus_arende x where x.id = a and x.kalla = 'rokprov' and x.klass = 'arbete' and x.ansvarig = 'claude'
                          and x.status = 'oppen' and x.project_id = pid and x.signatur like 'rokprov:fraga:stoppvakt:%'
                          and x.rubrik = 'Rökprovet: Projektet har inget nästa steg: Självtest 343') then
        fel[10] := 'frågan blev inget ärende hos Claude';
      elsif (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> 1 then
        fel[10] := 'dämpningen loggades inte';
      else
        -- Med kostnad (253 routar aldrig en kostnadsfråga som teknisk), via en order i texten och via nattens deltitel.
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, prioritet, kostnad_sek)
        values ('ovrigt', 'Budgeten räcker inte för Del 1: Rökprovets nattmarkör', 'Order ' || o1 || '. Prov för 343: en fråga med kostnad.',
                'Claude höjer orderns budget.', 'Ordern väntar.', 'modellbudget', pid, 'hog', 12);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
        values ('ovrigt', 'Självtest 343: en fråga utan projekt', 'Order ' || o1 || ' står still. Prov för 343.', 'Något händer.', 'Inget händer.', 'zeus');
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av)
        values ('ovrigt', left('Zeus har stannat: Del 1: Rökprovets nattmarkör ' || v_natt, 200), 'Prov för 343: felköns fråga utan projekt.',
                'Zeus kör uppdraget igen.', 'Uppdraget avfärdas.', 'stoppvakt');
        if (select count(*) from zeus_agarbeslut) <> n
           or (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> 4 then
          fel[10] := 'en fråga med kostnad, med en order i texten eller med nattens deltitel släpptes in';
        end if;
        r := zeus_rokprov_svep(t_in);
        if fel[10] is null and (select x.fragor from zeus_rokprov x where x.natt = v_natt and x.project_id = pid) <> 4 then
          fel[10] := 'svepet räknade inte de dämpade frågorna: ' || (select x.fragor from zeus_rokprov x where x.natt = v_natt and x.project_id = pid);
        end if;
        -- En annan fråga släpps in som förut (en ägaråtgärd som 253:s routning låter stå i beslutskön, som i 341:s
        -- självtest), och en rad om sandlådan som inte väntar rörs inte.
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, status, bunt, pr_nummer, kategori)
        values ('ovrigt', 'Skyddad merge: #999943 självtest 343', 'Exakt kodversion: ' || repeat('a', 40), 'Ditt ja sparas.', 'Ingen merge.',
                'cockpit_atgard', 'vantar', 'cockpit272:999943:' || repeat('a', 40), 999943, 'mandat')
        returning id into q;
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, project_id, status, verkstalld_at, resultat)
        values ('ovrigt', 'Självtest 343: en avslutad rad', 'Prov för 343: en rad om sandlådan som inte väntar.', 'Något händer.', 'Inget händer.',
                'zeus', pid, 'inaktuell', now(), 'Prov.');
        if fel[10] is null and (q is null or (select b.status from zeus_agarbeslut b where b.id = q) <> 'vantar'
                                or (select count(*) from zeus_agarbeslut) <> n + 2) then
          fel[10] := 'en fråga som inte rör sandlådan, eller en rad som inte väntar, släpptes inte in';
        end if;
      end if;
      -- En fråga i en bunt dämpas bara när varje order som den nämner tillhör sandlådan: med ett annat projekts order
      -- går den förbi dämpningen, med bara sandlådans order dämpas den.
      if fel[10] is null then
        perform set_config('request.jwt.claims', agare, true);
        insert into board_projects (name, thesis, status, phase, next_action, slug)
        values ('Självtest 343 b', 'Fixtur för självtest 343. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 343.', 'selftest-rokprov-343-b')
        returning id into pid2;
        perform set_config('request.jwt.claims', '', true);
        insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
        values (ws, 'Självtest 343 b', '{"sammanfattning":"Fixtur för självtest 343."}'::jsonb, 'tobias', 'godkand', pid2)
        returning id into ide;
        insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
        values (pid2, ide, 600, 0, 0, '{}', 'Fixtur för självtest 343.', 'import');
        r := zeus_byggplan_foresla(pid2, (select b.delar from zeus_byggplaner b where b.project_id = pid order by b.created_at desc limit 1),
                                   'Självtest 343: ett annat projekts plan.', null);
        r := zeus_byggplan_godkann_intern((r ->> 'plan_id')::uuid, r ->> 'sha256');
        o2 := (r ->> 'forsta_order')::uuid;
        n2 := (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text);
        insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt)
        values ('ovrigt', 'Självtest 343: en bunt med två projekt', 'Order ' || o1 || ' och order ' || o2 || ' står still. Prov för 343.',
                'Något händer.', 'Inget händer.', 'zeus', 'selftest343:bunt:' || o2);
        if o2 is null or (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> n2 then
          fel[10] := 'en fråga i en bunt som också nämner ett annat projekts order dämpades (order ' || coalesce(o2::text, 'saknas') || ')';
        else
          insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, fragat_av, bunt)
          values ('ovrigt', 'Självtest 343: en bunt med sandlådans order', 'Order ' || o1 || ' står still. Prov för 343.',
                  'Något händer.', 'Inget händer.', 'zeus', 'selftest343:bunt:' || o1);
          if (select count(*) from agent_events e where e.event_type = 'rokprov_fraga_dampad' and e.data ->> 'project_id' = pid::text) <> n2 + 1 then
            fel[10] := 'en fråga i en bunt med bara sandlådans order dämpades inte';
          end if;
        end if;
      end if;
      -- Planeringen och stoppvakten: hindret gäller sandlådan och bara den.
      if fel[10] is null and zeus_nasta_plan_hinder(pid) is distinct from 'vantar: rökprovets sandlåda planeras av rökprovet (343)' then
        fel[10] := 'planeringens hinder för sandlådan: ' || coalesce(zeus_nasta_plan_hinder(pid), 'inget');
      elsif fel[10] is null and coalesce(zeus_nasta_plan_hinder(gen_random_uuid()), '') like '%rökprovets sandlåda%' then
        fel[10] := 'planeringens hinder gällde ett annat projekt';
      elsif fel[10] is null and (select count(*) from regexp_matches(
               (select p.prosrc from pg_proc p where p.oid = to_regprocedure('public.zeus_stoppvakt()')),
               'and bp\.id is distinct from zeus_rokprov_projekt\(\)', 'g')) <> 2 then
        fel[10] := 'stoppvaktens två slingor hoppar inte över sandlådan';
      end if;
      raise exception '%', rulla;
    exception when others then if sqlerrm <> rulla then fel[10] := coalesce(fel[10], sqlerrm); end if;
    end;

    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for i in 4 .. 10 loop
        fel[i] := coalesce(fel[i], 'fixturen: ' || sqlerrm);
      end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.rokprov_prov_projekt', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.halsa_prov_cron', '', true);

  for i in 1 .. 10 loop
    test := namn[i]; ok := fel[i] is null; detalj := coalesce(fel[i], notis[i], 'ok');
    return next;
  end loop;
end $function$
;

CREATE OR REPLACE FUNCTION public.zeus_selftest_platstak_355()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  rubriker text[] := array[
    '1. källorna och rättigheterna: grinden, beslutet och kontrollen vid commit har 355:s källa och grindens rättigheter, kontrollen är en uppskjuten trigger som är på, ingen API-roll kör de nya funktionerna',
    '2. beslutet: undantaget gäller bara inuti ett självtest (en ram zeus_selftest_*), aldrig utan självtest, för ett namn på samma rad i en SQL-text, för null eller i ett självtest som prövar taket självt; en ram förfalskad med en radbrytning i SQL-texten ger sant (beslutet är en grovsil, kontrollen vid commit nekar, del 4)',
    '3. full portfölj: 350:s självtest är grönt och 330:s och 317:s faller inte på taket fast alla platser är upptagna; en fixtur över taket märks i transaktionen',
    '4. taket gäller fortfarande: självtesterna som väntar sig nekandet är gröna med full portfölj, och en märkt fixtur över taket kan aldrig committas, inte heller med en förfalskad ram och märkningen nollställd efter grinden',
    '5. inget blir kvar: märkningen är tom, inga fixturer finns och inställningarna är oförändrade'];
  m text[] := array[null, null, null, null, null];
  rulla constant text := 'zeus_selftest_rollback';
  grind constant text := 'PL/pgSQL function enforce_active_project_cap() line 11 at GET DIAGNOSTICS' || chr(10)
    || 'SQL statement "insert into board_projects (name, thesis, status) values ($1, $2, ''aktiv'')"' || chr(10);
  riktig constant text := 'PL/pgSQL function zeus_ide_godkann_kriterier(uuid,text,numeric,numeric,numeric,numeric,text[],jsonb,uuid,jsonb) line 40 at SQL statement';
  sjalv constant text := 'PL/pgSQL function zeus_selftest_rokprov_baslinje_350() line 63 at SQL statement';
  forfalskad constant text := 'insert into board_projects (name, thesis, status) values (''Självtest 355 förfalskad'', '
    || '''Fixtur för självtest 355. Rullas tillbaka.'', ''aktiv'') /*' || chr(10) || 'PL/pgSQL function zeus_selftest_forfalskad_355() line 1' || chr(10) || '*/';
  fore_inst text;
  provare text;
  fn text;
  k int;
  cap int;
  a int;
  b int;
  n int;
  v_over uuid;
  v text;
begin
  select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) into fore_inst from zeus_installningar x;

  -- 1 (bara katalogen)
  begin
    for fn, v in select * from (values
        ('public.enforce_active_project_cap()', '5fb89d59736727deb3e8685fcf83e944'),
        ('public.zeus_platstak_sjalvtest_355(text)', '7064ef193f0976b30718249a0450e470'),
        ('public.zeus_platstak_commit_355()', '81e3a1e52185a5fa9ed698378736ef0b'),
        ('public.zeus_selftest_rokprov_343()', 'feaff9fae55f71932c5901f63e1e96ce')) x(f, d) loop
      if (select md5(pg_get_functiondef(p.oid)) from pg_proc p where p.oid = to_regprocedure(fn)) is distinct from v then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har inte 355:s källa';
      end if;
    end loop;
    if not exists (select 1 from pg_proc p where p.oid = 'public.enforce_active_project_cap()'::regprocedure
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                     and p.prosecdef and p.proconfig = array['search_path=public']) then
      m[1] := coalesce(m[1] || '; ', '') || 'grinden har andra rättigheter än 044';
    end if;
    foreach fn in array array['public.zeus_platstak_sjalvtest_355(text)', 'public.zeus_platstak_commit_355()',
                              'public.zeus_selftest_platstak_355()'] loop
      if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(fn) and pg_get_userbyid(p.proowner) = 'postgres'
                       and p.proacl::text = '{postgres=X/postgres}'
                       and p.proconfig = array[case when fn = 'public.zeus_platstak_commit_355()' then 'search_path=public, pg_temp'
                                                    else 'search_path=public' end])
         or has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        m[1] := coalesce(m[1] || '; ', '') || fn || ' har andra rättigheter än väntat';
      end if;
    end loop;
    if (select count(*) from pg_trigger t where t.tgrelid = 'public.board_projects'::regclass and t.tgname = 'zeus_platstak_355'
          and t.tgfoid = 'public.zeus_platstak_commit_355()'::regprocedure and t.tgenabled = 'O' and t.tgconstraint <> 0
          and t.tgdeferrable and t.tginitdeferred and t.tgtype = 21
          and pg_get_triggerdef(t.oid) like '%WHEN ((strpos(COALESCE(current_setting(''zeus.platstak_355''::text, true), ''''::text), ((new.id)::text || '',''::text)) > 0))%') <> 1
       or (select count(*) from pg_trigger t where t.tgrelid = 'public.board_projects'::regclass and t.tgname = 'board_projects_cap'
             and t.tgfoid = 'public.enforce_active_project_cap()'::regprocedure and t.tgenabled = 'O' and t.tgtype = 23) <> 1 then
      m[1] := coalesce(m[1] || '; ', '') || 'grindens trigger eller kontrollen vid commit saknas, är avstängd eller har fel form';
    end if;
  exception when others then m[1] := coalesce(m[1], sqlerrm);
  end;

  -- 2 (bara beslutet, med påhittade stackar)
  begin
    select p.proname into provare from pg_proc p
     where p.pronamespace = 'public'::regnamespace and p.proname like 'zeus\_selftest\_%'
       and p.proname not in ('zeus_selftest_platstak_355') and strpos(p.prosrc, 'Platstaket ' || 'är nått') > 0
     order by p.proname limit 1;
    if zeus_platstak_sjalvtest_355(grind || riktig) then
      m[2] := 'undantaget gällde utan självtest';
    elsif not zeus_platstak_sjalvtest_355(grind || riktig || chr(10) || sjalv) then
      m[2] := 'undantaget gällde inte inuti ett självtest';
    elsif not zeus_platstak_sjalvtest_355(grind || replace(sjalv, 'function ', 'function public.')) then
      m[2] := 'undantaget gällde inte för ett schemakvalificerat självtest';
    elsif zeus_platstak_sjalvtest_355(grind || 'SQL statement "select 1 from x; PL/pgSQL function zeus_selftest_x() line 1"' || chr(10) || riktig) then
      m[2] := 'ett självtests namn inne i en SQL-text gav undantaget';
    elsif not zeus_platstak_sjalvtest_355('PL/pgSQL function enforce_active_project_cap() line 11 at GET DIAGNOSTICS' || chr(10)
                                          || 'SQL statement "' || forfalskad || '"' || chr(10) || riktig) then
      m[2] := 'en ram förfalskad med en radbrytning i SQL-texten gav inte sant; delen räknar med att beslutet är en grovsil';
    elsif zeus_platstak_sjalvtest_355(grind || 'PL/pgSQL function annat_zeus_selftest_x() line 1 at SQL statement') then
      m[2] := 'en funktion som inte heter zeus_selftest_* gav undantaget';
    elsif zeus_platstak_sjalvtest_355(null) or zeus_platstak_sjalvtest_355('') then
      m[2] := 'null eller en tom stack gav undantaget';
    elsif provare is null then
      m[2] := 'inget självtest prövar taket; beslutets andra villkor går inte att pröva';
    elsif zeus_platstak_sjalvtest_355(grind || 'PL/pgSQL function ' || provare || '() line 9 at SQL statement' || chr(10) || sjalv) then
      m[2] := 'undantaget gällde i ' || provare || ', som prövar taket självt';
    end if;
  exception when others then m[2] := coalesce(m[2], sqlerrm);
  end;

  -- 3: full portfölj med driftens tak; fixturerna i 350, 330 och 317 får plats, och en fixtur över taket märks.
  begin
    perform set_config('request.jwt.claims', '', true);
    cap := board_slot_cap();
    k := (select count(*) from board_projects where status = 'aktiv');
    while k < cap loop
      insert into board_projects (name, thesis, status) values ('Platsfyllnad 355 ' || k, 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv');
      k := k + 1;
    end loop;
    if coalesce(current_setting('zeus.platstak_355', true), '') <> '' then
      m[3] := 'märkningen sattes under taket';
    end if;
    if to_regprocedure('public.zeus_selftest_rokprov_baslinje_350()') is null then
      m[3] := coalesce(m[3], '350:s självtest saknas');
    else
      execute 'select count(*) filter (where ok is true), count(*) from public.zeus_selftest_rokprov_baslinje_350()' into a, b;
      if b = 0 or a <> b then
        m[3] := coalesce(m[3], '350:s självtest är ' || a || '/' || b || ' med full portfölj');
      end if;
    end if;
    if to_regprocedure('public.zeus_selftest_kallrepo_import_330()') is not null then
      execute 'select count(*) from public.zeus_selftest_kallrepo_import_330() t where t.ok is not true and t.detalj ilike ''%platstak%''' into n;
      if n > 0 then m[3] := coalesce(m[3], '330:s självtest föll på taket i ' || n || ' delar'); end if;
    end if;
    if to_regprocedure('public.zeus_selftest_frys_agarbeslut_317()') is not null then
      execute 'select count(*) from public.zeus_selftest_frys_agarbeslut_317() t where t.ok is not true and t.detalj ilike ''%platstak%''' into n;
      if n > 0 then m[3] := coalesce(m[3], '317:s självtest föll på taket i ' || n || ' delar'); end if;
    end if;
    if coalesce(current_setting('zeus.platstak_355', true), '') <> '' then
      m[3] := coalesce(m[3], 'märkningen blev kvar efter de andra självtesternas rollback');
    end if;
    insert into board_projects (name, thesis, status) values ('Självtest 355 över', 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv')
    returning id into v_over;
    if strpos(coalesce(current_setting('zeus.platstak_355', true), ''), v_over::text || ',') = 0 then
      m[3] := coalesce(m[3], 'fixturen över taket märktes inte');
    end if;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then m[3] := coalesce(m[3], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 4: självtesterna som väntar sig nekandet (237, 141, 142) med full portfölj, och kontrollen vid commit.
  begin
    perform set_config('request.jwt.claims', '', true);
    cap := board_slot_cap();
    k := (select count(*) from board_projects where status = 'aktiv');
    while k < cap loop
      insert into board_projects (name, thesis, status) values ('Platsfyllnad 355 ' || k, 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv');
      k := k + 1;
    end loop;
    n := 0;
    foreach fn in array array['zeus_selftest_projektimport_237', 'zeus_selftest_moln_vercel_nyckel', 'zeus_selftest_projekt_produktkrav'] loop
      if to_regprocedure('public.' || fn || '()') is not null then
        begin
          execute format('select count(*), string_agg(t.test || '': '' || coalesce(t.detalj, ''''), ''; '') filter (where t.ok is not true)
                            from public.%I() t where t.test like ''full portfölj%%'' or t.test like ''platstaket är%%''', fn) into a, v;
          if v is not null then m[4] := coalesce(m[4] || '; ', '') || fn || ': ' || v; end if;
          n := n + a;
        end;
      end if;
    end loop;
    if m[4] is null and n = 0 then
      m[4] := 'inget självtest prövar nekandet med full portfölj';
    end if;
    -- En fixtur med förfalskad ram (en radbrytning i en kommentar i SQL-texten) och märkningen nollställd efter grinden:
    -- händelsen köades när raden var märkt, så kontrollen vid commit (här omedelbart) nekar den ändå.
    begin
      execute forfalskad;
      if coalesce(current_setting('zeus.platstak_355', true), '') = '' then
        m[4] := coalesce(m[4], 'den förfalskade fixturen märktes inte');
      end if;
      perform set_config('zeus.platstak_355', '', true);
      set constraints zeus_platstak_355 immediate;
      m[4] := coalesce(m[4], 'en fixtur över taket med märkningen nollställd efter grinden hade kunnat committas');
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla and sqlerrm not like 'Platstaket %' then
        m[4] := coalesce(m[4], 'nollställd märkning: ' || sqlerrm);
      end if;
    end;
    -- En märkt fixtur över taket: kontrollen vid commit (här omedelbart) nekar den.
    insert into board_projects (name, thesis, status) values ('Självtest 355 commit', 'Fixtur för självtest 355. Rullas tillbaka.', 'aktiv')
    returning id into v_over;
    begin
      set constraints zeus_platstak_355 immediate;
      m[4] := coalesce(m[4], 'en märkt fixtur över taket hade kunnat committas');
    exception when others then
      if sqlerrm not like 'Platstaket %' then m[4] := coalesce(m[4], 'kontrollen vid commit: ' || sqlerrm); end if;
    end;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then m[4] := coalesce(m[4], 'fixturen föll: ' || sqlerrm); end if;
  end;

  -- 5 (läser bara)
  if coalesce(current_setting('zeus.platstak_355', true), '') <> '' then
    m[5] := 'märkningen blev kvar: ' || current_setting('zeus.platstak_355', true);
  elsif exists (select 1 from board_projects b where b.name like 'Platsfyllnad 355 %' or b.name like 'Självtest 355 %') then
    m[5] := 'en fixtur blev kvar';
  elsif (select md5(string_agg(x.nyckel || '=' || x.varde::text, '|' order by x.nyckel)) from zeus_installningar x) is distinct from fore_inst then
    m[5] := 'inställningarna ändrades';
  end if;

  for k in 1..5 loop
    test := rubriker[k]; ok := m[k] is null; detalj := coalesce(m[k], 'ok'); return next;
  end loop;
end $function$
;

drop function if exists public.zeus_selftest_plan_omforsok_356();
drop function if exists public.zeus_byggplan_nekad_356();
drop function if exists public.zeus_plan_fel_356(uuid, text, text, text);
drop function if exists public.zeus_plan_misslyckad_356(uuid, text);
drop function if exists public.zeus_plan_arende_356(uuid, jsonb, uuid);
drop function if exists public.zeus_plan_omforsok_356(uuid);
drop function if exists public.zeus_plan_formatfel_356(uuid);

-- ================================================================ kontroll efteråt
do $efter356r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_nasta_plan_hinder(uuid)', 'ea1bf7abaa1b8ea57a1211035ed16bcb'),
      ('public.zeus_nasta_plan_lagg(uuid,text)', '7fdfe365993568b83fbd5bbafe2b7b24'),
      ('public.zeus_byggplan_planera()', '626f1276f522ade0b0145b2ef2ffba0a'),
      ('public.zeus_stoppvakt()', 'cf4a3a682a3c029d9b0eed4be5b6df3d'),
      ('public.zeus_selftest_rokprov_343()', 'feaff9fae55f71932c5901f63e1e96ce'),
      ('public.zeus_selftest_platstak_355()', '28b260a83c8f4ac6266337a754491d5e')) x(fn, fore) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception 'zeus_spärr: återställningen av 356 gav inte källan från före 356 för %', r.fn;
    end if;
  end loop;
end $efter356r$;
