-- 337: tidigare ja + nekad baslinje blir tekniskt ärende, inte samma fråga igen.
-- KedjestegK2. Tobias18nov: Codex tar över337 när Claude är kvotstoppad.
-- Ingen analys, Proceed, modellkostnad, mandatändring eller automatisk omstart.
-- Kräver270/319. Förändrad mall/grind markerar ärendet redo_for_omprov; ärendeägaren hanterar nästa försök.
-- Kör atomiskt (apply_migration eller psql -1). Historiska ärenden bevaras även vid återställning.
do $source337$ begin
 if not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_baslinjehinder_fraga_270(uuid)')
 and md5(prosrc) in ('b4aacc6a5488a55ca48bbc38621f8f82','36d0ef443bdef52247545b4d92c06510')
 and proacl::text='{postgres=X/postgres}' and pg_get_userbyid(proowner)='postgres'
 and prosecdef and proconfig=array['search_path=public']) then raise exception '337: unknown source or privileges'; end if;
 if to_regprocedure('public.zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)') is null
 then raise exception '337 requires319'; end if;
end $source337$;
do $helpers337$ begin
 if to_regprocedure('public.zeus_baslinjehinder_signatur_337()') is not null and not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_baslinjehinder_signatur_337()') and md5(prosrc)='1aa4cf93a79d3f16c9f87a8d2c0a16f6' and proacl::text='{postgres=X/postgres}' and pg_get_userbyid(proowner)='postgres' and not prosecdef and proconfig=array['search_path=public']) then raise exception '337 unknown helper zeus_baslinjehinder_signatur_337()'; end if;
 if to_regprocedure('public.zeus_baslinjehinder_arende_337(uuid)') is not null and not exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_baslinjehinder_arende_337(uuid)') and md5(prosrc)='116390ea4e2dab19a0fc4cbafb8c9105' and proacl::text='{postgres=X/postgres}' and pg_get_userbyid(proowner)='postgres' and not prosecdef and proconfig=array['search_path=public']) then raise exception '337 unknown helper zeus_baslinjehinder_arende_337(uuid)'; end if;
end $helpers337$;
do $table337$ begin
 if to_regclass('public.zeus_baslinjehinder_arenden_337') is not null then
 if (select array_agg(attname::text order by attnum) from pg_attribute where attrelid='public.zeus_baslinjehinder_arenden_337'::regclass and attnum>0 and not attisdropped)
 is distinct from array['project_id','agarsvar_id','task_id','event_id','ansvarig','status','kod','orsak','kallsignatur','skapad_at','uppdaterad_at']
 or not exists(select 1 from pg_class where oid='public.zeus_baslinjehinder_arenden_337'::regclass and relrowsecurity and pg_get_userbyid(relowner)='postgres')
 or exists(select 1 from (values('anon'),('authenticated'),('service_role'))r(n) where has_table_privilege(r.n,'public.zeus_baslinjehinder_arenden_337','insert,update,delete,truncate'))
 then raise exception '337 unknown issue table or privileges';end if;end if;
end $table337$;
create table if not exists public.zeus_baslinjehinder_arenden_337(
 project_id uuid primary key references board_projects(id),
 agarsvar_id uuid not null references zeus_agarbeslut(id),
 task_id uuid not null references agent_tasks(id),event_id bigint references agent_events(id),
 ansvarig text not null default 'codex' check(ansvarig='codex'),
 status text not null default 'oppen' check(status in ('oppen','redo_for_omprov','lost')),
 kod text not null check(kod ~ '^[A-Z0-9]{5}$'),orsak text not null check(length(orsak) between 1 and 500),
 kallsignatur text not null check(kallsignatur ~ '^[a-f0-9]{32}$'),
 skapad_at timestamptz not null default clock_timestamp(),uppdaterad_at timestamptz not null default clock_timestamp()
);
alter table public.zeus_baslinjehinder_arenden_337 enable row level security;
revoke all on public.zeus_baslinjehinder_arenden_337 from public,anon,authenticated,service_role;
grant select on public.zeus_baslinjehinder_arenden_337 to authenticated;
drop policy if exists zeus_baslinjehinder_agare_337 on public.zeus_baslinjehinder_arenden_337;
create policy zeus_baslinjehinder_agare_337 on public.zeus_baslinjehinder_arenden_337 for select to authenticated using(public.is_admin());
create or replace function public.zeus_baslinjehinder_signatur_337()
returns text language sql stable set search_path=public as $$
 select md5(coalesce((select sha256 from zeus_promptmall('projekt_baseline')),'saknas')||'|'||
 coalesce((select string_agg(x.sig||':'||coalesce(md5(p.prosrc),'saknas'),'|' order by x.sig)
 from unnest(array['zeus_projektanalys_ur_uppdrag()','zeus_baslinje_kontroll(uuid,integer,jsonb)',
 'zeus_framtid_kontroll(jsonb,jsonb)','zeus_kort_rapport_kontroll_332(uuid,integer,jsonb)',
 'zeus_kort_framtid_kontroll_332(jsonb,jsonb)']) x(sig)
 left join pg_proc p on p.oid=to_regprocedure('public.'||x.sig)),''))
$$;
revoke all on function public.zeus_baslinjehinder_signatur_337() from public,anon,authenticated,service_role;
create or replace function public.zeus_baslinjehinder_arende_337(p uuid)
returns boolean language plpgsql set search_path=public as $$
declare b zeus_agarbeslut; t agent_tasks; e agent_events; v_sig text; v_code text; v_reason text; v_omgang int;
begin
 -- Caller holds the project's row lock. A prior executed YES is evidence, not a new approval.
 select * into b from zeus_agarbeslut where project_id=p and bunt like 'baslinjehinder270:'||p||':%'
 and status='verkstalld' and svar='ja' and verkstalld_at is not null
 order by verkstalld_at desc,id desc limit 1;
 if not found then return false; end if;
 -- A saved report ends this approval's retry cycle, even after Adjust.
 if exists(select 1 from zeus_projektanalys where project_id=p
           and skapad_at>=coalesce(b.besvarad_at,b.verkstalld_at)) then return false; end if;
 select * into t from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS '||p||']%'
 and status in ('completed','failed','cancelled') and created_at>=coalesce(b.besvarad_at,b.verkstalld_at)
 order by coalesce(completed_at,created_at) desc,created_at desc,id desc limit 1;
 if not found then return false; end if;
 select * into e from agent_events where task_id=t.id and event_type in ('projektanalys_nekad','projektanalys_sparad')
 order by created_at desc,(event_type='projektanalys_nekad') desc,id desc limit 1;
 if e.event_type='projektanalys_sparad' then return false; end if;
 v_sig:=zeus_baslinjehinder_signatur_337();
 v_code:=case when e.data->>'kod' ~ '^[A-Z0-9]{5}$' then e.data->>'kod' else 'P0001' end;
 v_omgang:=coalesce(substring(t.goal from ' omgång ([0-9]{1,9}) mall ')::int,0);
 -- Sanitize through the actual fixed-reason whitelist; never copy model text/error/result into an issue.
 v_reason:=case when e.event_type='projektanalys_nekad' then
 coalesce(nullif(left(zeus_projektanalys_nekad_orsak_319(p,v_omgang,v_code,e.data->>'orsak'),500),''),
          'Analysen avslutades med okänd felorsak.')
 else 'Analysen avslutades utan sparad rapport; teknisk felsökning krävs.' end;
 insert into zeus_baslinjehinder_arenden_337(project_id,agarsvar_id,task_id,event_id,kod,orsak,kallsignatur)
 values(p,b.id,t.id,e.id,v_code,v_reason,v_sig)
 on conflict(project_id) do update set
 agarsvar_id=excluded.agarsvar_id,task_id=excluded.task_id,event_id=excluded.event_id,kod=excluded.kod,orsak=excluded.orsak,
 status=case when zeus_baslinjehinder_arenden_337.kallsignatur<>excluded.kallsignatur
 and zeus_baslinjehinder_arenden_337.task_id=excluded.task_id then 'redo_for_omprov' else 'oppen' end,
 uppdaterad_at=clock_timestamp()
 where (zeus_baslinjehinder_arenden_337.agarsvar_id,zeus_baslinjehinder_arenden_337.task_id,zeus_baslinjehinder_arenden_337.event_id,
 zeus_baslinjehinder_arenden_337.kod,zeus_baslinjehinder_arenden_337.orsak,
 zeus_baslinjehinder_arenden_337.status) is distinct from
 (excluded.agarsvar_id,excluded.task_id,excluded.event_id,excluded.kod,excluded.orsak,
 case when zeus_baslinjehinder_arenden_337.kallsignatur<>excluded.kallsignatur
 and zeus_baslinjehinder_arenden_337.task_id=excluded.task_id then 'redo_for_omprov' else 'oppen' end);
 -- One ordinary information case per blocked project, updated only when its evidence changes.
 update zeus_arende set task_id=t.id,beskrivning=v_reason,uppdaterad_at=clock_timestamp()
 where kalla='baslinjehinder' and signatur='baslinjehinder337:'||p and status in ('oppen','pagar')
 and (task_id,beskrivning) is distinct from (t.id,v_reason);
 if not exists(select 1 from zeus_arende where kalla='baslinjehinder' and signatur='baslinjehinder337:'||p
               and status in ('oppen','pagar')) then
   perform zeus_arende_oppna(jsonb_build_object('klass','info','kalla','baslinjehinder',
     'signatur','baslinjehinder337:'||p,'ansvarig','codex','project_id',p,'task_id',t.id,
     'rubrik','Tekniskt baslinjehinder','beskrivning',v_reason,
     'nasta_atgard','Codex utreder varför analysen avslutades utan sparad baslinje.'));
 end if;
 -- Keep the original signature until a genuinely new attempt: changed policy does not silently spend money.
 if exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and task_id<>t.id) then
 raise exception '337 issue update failed'; end if;
 update zeus_baslinjehinder_arenden_337 set kallsignatur=v_sig where project_id=p and status='oppen'
 and kallsignatur<>v_sig;
 update zeus_agarbeslut set status='inaktuell',resultat='Tidigare ja gäller; tekniskt ärende 337 hos Codex. Ingen ny analys beställd.'
 where id in(select id from zeus_agarbeslut where project_id=p and status='vantar'
 and bunt like 'baslinjehinder270:'||p||':%' for update skip locked);
 return true;
end $$;
revoke all on function public.zeus_baslinjehinder_arende_337(uuid) from public,anon,authenticated,service_role;
create or replace function zeus_baslinjehinder_fraga_270(p_projekt uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare bp board_projects; q zeus_projekt_underlag_ko; a zeus_projektanalys; v_id uuid; v_bunt text;
begin
  select * into bp from board_projects where id=p_projekt for update;
  if bp.id is null then return null; end if;
  select * into q from zeus_projekt_underlag_ko where project_id=bp.id for update;
  if q.project_id is null then return null; end if;
  select * into a from zeus_projektanalys where project_id=bp.id order by version desc limit 1;
  if a.status in ('vantar_svar','godkand') then
    update zeus_baslinjehinder_arenden_337 set status='lost',uppdaterad_at=clock_timestamp()
    where project_id=bp.id and status<>'lost';
    update zeus_arende set status='lost',stangd_at=clock_timestamp(),uppdaterad_at=clock_timestamp(),
      utfall='En baslinjerapport har sparats.'
    where kalla='baslinjehinder' and signatur='baslinjehinder337:'||bp.id and status in ('oppen','pagar');
  end if;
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
  if zeus_baslinjehinder_arende_337(bp.id) then return null; end if;
  v_bunt := 'baslinjehinder270:' || bp.id || ':' || q.begaran;
  select id into v_id from zeus_agarbeslut where bunt=v_bunt and status<>'inaktuell' order by skapad_at limit 1;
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
-- Projektläget behåller 313/339:s övriga beteende och prioritering.
do $lage337$
declare
  fn regprocedure := 'public.zeus_projektens_lage()'::regprocedure;
  body text;
  next_body text;
  source_hash text;
  target_hash text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  source_hash := md5(body);
  select v.target into target_hash from (values
      ('976a6b52a4daf89cfa18da7b81b1060a', '51210ec5b51d896f354c60d7e0974afe'),
      ('f4c21f6985901b966d6d0a61a3561c9c', '25a5bab0da74ed5170f685f847613fc6')
  ) v(source, target) where v.source = source_hash or v.target = source_hash;
  if not found then raise exception '337: okänd källa för projektläget'; end if;
  if target_hash = source_hash then return; end if;
  next_body := replace(body, $old337$    -- Väntar något på ägaren gäller det före Zeus eget arbete (som Hem); ett hinder står kvar som varför.$old337$, $new337$    -- Den tekniska väntan syns utan att beställa en analys eller en ny ägarfråga.
    if v_station = 'baslinje' and not v_bas_svar
       and exists (select 1 from zeus_baslinjehinder_arenden_337 a
                   where a.project_id = bp.id and a.status in ('oppen', 'redo_for_omprov'))
       and not exists (select 1 from zeus_projekt_underlag_ko u where u.project_id = bp.id
                       and (u.behovs or u.pagaende_omgang is not null))
       and not exists (select 1 from agent_tasks t
                       where t.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || bp.id || ']%'
                         and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
      v_lage := 'blockerad'; v_vem := 'zeus';
      v_nasta := 'Tekniskt ärende hos Codex';
      v_varfor := 'Ditt ja gav ingen sparad baslinje. Codex behöver hantera det tekniska hindret.';
    end if;

    -- Väntar något på ägaren gäller det före Zeus eget arbete (som Hem); ett hinder står kvar som varför.$new337$);
  if md5(next_body) is distinct from target_hash then
    raise exception '337: oväntat projektläge efter ändring';
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $lage337$;

do $backfill337$ declare p uuid;begin
 for p in select distinct project_id from zeus_agarbeslut where status='vantar' and bunt like 'baslinjehinder270:%'
 and project_id is not null loop
 perform zeus_baslinjehinder_fraga_270(p);
 end loop;
end $backfill337$;

create or replace function public.zeus_selftest_baslinjehinder_337()
returns table(test text, ok boolean, detalj text)
language plpgsql set search_path=public as $self337$
declare p uuid; ws uuid; first_question uuid; same_question boolean; no_issue boolean; handled boolean;
begin
  begin
    perform set_config('zeus.moln_dispatch_av','1',true);
    select id into strict ws from zeus_workspaces where slug='projekt';
    insert into board_projects(name,thesis,status,workspace_id)
      values('Självtest337 '||gen_random_uuid(),'Endast återrullad fixtur','aktiv',ws) returning id into p;
    perform set_config('zeus.forstaelse_fn','1',true);
    insert into zeus_projekt_forstaelse(project_id,kalla) values(p,'migration');
    insert into zeus_projekt_underlag_ko(project_id,behovs,omgang,begaran) values(p,false,1,1);
    insert into agent_tasks(goal,workspace_id,status)
      values('[TEXTLÄGE] [PROJEKTANALYS '||p||'] omgång 1 mall 3 Självtest337',ws,'cancelled');
    perform set_config('zeus.forstaelse_fn','',true);
    first_question:=zeus_baslinjehinder_fraga_270(p);
    same_question:=first_question is not null and first_question=zeus_baslinjehinder_fraga_270(p)
      and (select count(*) from zeus_agarbeslut where project_id=p and bunt like 'baslinjehinder270:%')=1;
    no_issue:=not exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p);
    -- Synthetic executed approval with a terminal task, wholly inside the rollback fixture.
    perform set_config('zeus.svar_backfill','1',true);
    update zeus_agarbeslut
       set status='verkstalld',svar='ja',besvarad_at=now()-interval '1 second',
           verkstalld_at=now()-interval '1 second'
     where id=first_question;
    perform set_config('zeus.svar_backfill','',true);
    handled:=zeus_baslinjehinder_fraga_270(p) is null;
    perform zeus_baslinjehinder_fraga_270(p);
    handled:=handled and (select count(*) from zeus_baslinjehinder_arenden_337
      where project_id=p and status='oppen' and agarsvar_id=first_question)=1
      and (select count(*) from zeus_arende where project_id=p and kalla='baslinjehinder'
        and status='oppen' and ansvarig='codex' and antal=1)=1
      and not exists(select 1 from zeus_agarbeslut where project_id=p and status='vantar');
    raise exception using errcode='Z0337',message='rollback_selftest337';
  exception when sqlstate 'Z0337' then
    if sqlerrm<>'rollback_selftest337' then raise; end if;
  end;
  return query select '337: första ägarfrågan är unik', coalesce(same_question,false), null::text
   union all select '337: inget ärende utan tidigare ja', coalesce(no_issue,false), null::text
   union all select '337: verkställt ja ger ett ärende efter avslutad analys och två svep', coalesce(handled,false), null::text
   union all select '337: testprojektet är återrullat', not exists(select 1 from board_projects where id=p), null::text;
end $self337$;
revoke all on function public.zeus_selftest_baslinjehinder_337() from public,anon,authenticated,service_role;
