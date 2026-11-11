-- 270: punkt 3, Tobias 2026-11-08. Ingen Proceed utan rapport; synligt ägarhinder.
-- Kräver 237/265. Ingen automatisk återstart, ny modell eller ändrad bygggrind.
do $ordning$ begin
  if to_regprocedure('zeus_projektanalys_igen(uuid)') is null
    or to_regprocedure('zeus_baslinje_fraga(uuid)') is null then raise exception '270 kräver 237'; end if;
end $ordning$;

create or replace function zeus_baslinjehinder_fraga_270(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare bp board_projects; q zeus_projekt_underlag_ko; a zeus_projektanalys; v_id uuid; v_bunt text;
begin
  select * into bp from board_projects where id=p_projekt for update;
  if bp.id is null then return null; end if;
  select * into q from zeus_projekt_underlag_ko where project_id=bp.id for update;
  if q.project_id is null then return null; end if;
  select * into a from zeus_projektanalys where project_id=bp.id order by version desc limit 1;
  -- Överspelade frågor ska lämna kön. SKIP LOCKED väntar inte på ett pågående ägarsvar.
  update zeus_agarbeslut set status='inaktuell',resultat='Baslinjeläget har ändrats; se aktuell läsning eller rapport.'
   where id in(select b.id from zeus_agarbeslut b where b.project_id=bp.id and b.status='vantar'
    and b.bunt like 'baslinjehinder270:%'
    and (b.bunt is distinct from 'baslinjehinder270:' || bp.id || ':' || q.begaran
      or q.behovs or q.pagaende_omgang is not null or bp.status<>'aktiv' or bp.phase in ('Pausat','Avvecklat')
      or zeus_projekt_pausar(bp.id) or zeus_projekt_baslinje_godkand(bp.id) or coalesce(a.status,'')='vantar_svar'
      or exists(select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
                  and t.status in ('pending','claimed','running','waiting_approval')))
    for update skip locked);
  if bp.status<>'aktiv' or bp.phase in ('Pausat','Avvecklat') or zeus_projekt_pausar(bp.id)
    or zeus_projekt_baslinje_godkand(bp.id) then return null; end if;
  if a.id is not null then
    -- En färdig, obesvarad rapport ska alltid ha sin riktiga Proceed/Adjust-fråga.
    if a.status='vantar_svar' and not exists(select 1 from zeus_agarbeslut b
                                              where b.id=a.agarbeslut_id and b.status in ('vantar','ja')) then
      perform set_config('zeus.forstaelse_fn','1',true);
      update zeus_projektanalys set agarbeslut_id=null where id=a.id;
      perform set_config('zeus.forstaelse_fn','',true);
      return zeus_baslinje_fraga(a.id);
    end if;
    if a.status='vantar_svar' then return a.agarbeslut_id; end if;
    -- Justeras/ersatt är ingen aktuell svarbar rapport. Ett avslutat ersättningsförsök
    -- ska gå vidare till samma saknad-rapport-fråga som första försöket.
  end if;
  -- En beställd/pågående läsning eller analys är arbete, inte en ny ägarfråga.
  if q.behovs or q.pagaende_omgang is not null then return null; end if;
  if exists(select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
              and t.status in ('pending','claimed','running','waiting_approval')) then return null; end if;
  -- En tidigare avslutad analys utan sparad rapport är den verifierade luckan (Polymorphic).
  if not exists(select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
                  and t.status in ('failed','cancelled','completed')) then return null; end if;
  v_bunt := 'baslinjehinder270:' || bp.id || ':' || q.begaran;
  select id into v_id from zeus_agarbeslut where bunt=v_bunt order by skapad_at limit 1;
  if v_id is not null then return v_id; end if;
  return zeus_agarbeslut_skapa_v2(jsonb_build_object(
    'typ','ovrigt','fragat_av','zeus','project_id',bp.id,'prioritet','hog','kategori','riktning','bunt',v_bunt,
    'rubrik','Baslinjerapport saknas: ' || left(bp.name,150),
    'forklaring','Den tidigare analysen avslutades utan sparad baslinjerapport. Det finns därför ingen rapport att svara Proceed på. Projektet är blockerat.',
    'rekommendation','Beställ en ny baslinje med den aktiva mallen. Läs sedan den nya rapporten och svara Proceed eller Adjust.',
    'risk','En ny analys har modellkostnad inom det gemensamma taket. Inget bygge tillåts av detta svar.',
    'alternativ',jsonb_build_array('Beställ ny baslinje','Behåll stoppet'),
    'vid_ja','En ny läsning beställs via samma ägarfunktion som Starta ny baslinje. Den färdiga rapporten kräver ett separat Proceed.',
    'vid_nej','Ingen ny läsning beställs. Projektets baslinjegrind och stopp står kvar.'));
end $$;
revoke all on function zeus_baslinjehinder_fraga_270(uuid) from public, anon, authenticated, service_role;

create or replace function zeus_baslinjehinder_svep_270()
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select f.project_id from zeus_projekt_forstaelse f join board_projects bp on bp.id=f.project_id
    where bp.status='aktiv' or exists(select 1 from zeus_agarbeslut b where b.project_id=bp.id
      and b.status='vantar' and b.bunt like 'baslinjehinder270:%') order by bp.created_at loop
    begin
      perform zeus_baslinjehinder_fraga_270(r.project_id);
    exception when others then
      insert into agent_events(event_type,data) values('baslinjehinder270_fel',
        jsonb_build_object('project_id',r.project_id,'kod',sqlstate,'fel','Baslinjefrågan kunde inte säkerställas.'));
    end;
  end loop;
end $$;
revoke all on function zeus_baslinjehinder_svep_270() from public, anon, authenticated, service_role;

create or replace function zeus_baslinjehinder_svar_270()
returns trigger language plpgsql security definer set search_path = public as $$
declare q zeus_projekt_underlag_ko; bp board_projects;
begin
  if not zeus_agarens_session() then raise exception 'zeus_spärr: bara ägaren svarar på baslinjehindret'; end if;
  select * into bp from board_projects where id=new.project_id for update;
  if bp.id is null or bp.status<>'aktiv' or bp.phase in ('Pausat','Avvecklat') or zeus_projekt_pausar(bp.id) then
    raise exception 'zeus_spärr: projektet är inte aktivt eller är pausat';
  end if;
  select * into q from zeus_projekt_underlag_ko where project_id=new.project_id for update;
  if q.project_id is null or new.bunt is distinct from 'baslinjehinder270:' || new.project_id || ':' || q.begaran then
    raise exception 'zeus_spärr: baslinjehindret har ändrats; läs aktuellt läge';
  end if;
  if new.status='ja' then
    if zeus_projekt_baslinje_godkand(new.project_id)
      or exists(select 1 from zeus_projektanalys where project_id=new.project_id and status='vantar_svar') then
      raise exception 'zeus_spärr: en rapport finns nu; läs och besvara den i stället';
    end if;
    if not q.behovs and q.pagaende_omgang is null then perform zeus_projektanalys_igen(new.project_id); end if;
    update zeus_agarbeslut set status='verkstalld',verkstalld_at=now(),
      resultat='Ny baslinje beställd. Inget bygge godkänt; separat Proceed krävs när rapporten finns.' where id=new.id;
  elsif new.status='nej' then
    update zeus_agarbeslut set status='verkstalld',verkstalld_at=now(),
      resultat='Ingen ny läsning beställs. Projektets baslinjegrind och stopp står kvar.' where id=new.id;
  end if;
  return null;
end $$;
revoke all on function zeus_baslinjehinder_svar_270() from public, anon, authenticated, service_role;
drop trigger if exists zeus_baslinjehinder_svar_270 on zeus_agarbeslut;
create trigger zeus_baslinjehinder_svar_270 after update of status on zeus_agarbeslut for each row
  when (new.bunt like 'baslinjehinder270:%' and old.status='vantar' and new.status in ('ja','nej'))
  execute function zeus_baslinjehinder_svar_270();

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
  -- 261: ärendena utreds, avslutas och sammanfattas (regel 1). Ett fel här stoppar aldrig stoppvakten.
  begin
    perform zeus_utredning_svep();
  exception when others then
    insert into agent_events (event_type, data) values ('utredning_261_fel', jsonb_build_object('del', 'svep', 'fel', left(sqlerrm, 300)));
  end;
  return v_n;
end $function$;
