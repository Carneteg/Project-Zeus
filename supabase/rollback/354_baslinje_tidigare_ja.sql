-- Återställning av 354: 332:s rapportgrind, 337:s ärende, 270:s svep, 337:s projektläge och 337:s självtest får
-- tillbaka sina källor ordagrant; 354:s hjälpare och självtest tas bort; 337:s tabell godtar åter bara codex och
-- öppna baslinjehinder (337 och zeus_arende) går tillbaka till Codex. Omprovens logg zeus_baslinje_omprov_354 står kvar
-- som historik (ingen rad tas bort), liksom stängda ärenden och händelser. Efter återställningen beställs inget nytt
-- försök på ett tidigare ja (driftens läge före 354). En andra körning ändrar ingenting. Körs före 346:s och 337:s.
--
--   zeus_projektanalys_ur_uppdrag()          929f0f241eb1a8bb71ec89f63a714041 -> da9cd8e61a0404d028f9f06113eb591d
--   zeus_baslinjehinder_arende_337(uuid)     e58acf6e02eb1ee0756b806c172ceedf -> 116390ea4e2dab19a0fc4cbafb8c9105
--   zeus_baslinjehinder_svep_270()           6d2ccbe521a03519eb9cfe5c20660c02 -> 88154f0a44b31fbcc5b9cd9a688ce537
--   zeus_projektens_lage()                   6b312a0e61439674674205b63b9d9475 -> 25a5bab0da74ed5170f685f847613fc6
--   zeus_selftest_baslinjehinder_337()       9af7989f6cae6307e4a852b28b0b2ee4 -> 1de5daae4ee15a998cc5db687a7e24e7
-- isolerat-prov: kvar tabell public.zeus_baslinje_omprov_354

do $kalla354r$
declare r record;
begin
  for r in select * from (values
      ('public.zeus_projektanalys_ur_uppdrag()', array['da9cd8e61a0404d028f9f06113eb591d','929f0f241eb1a8bb71ec89f63a714041']),
      ('public.zeus_baslinjehinder_arende_337(uuid)', array['116390ea4e2dab19a0fc4cbafb8c9105','e58acf6e02eb1ee0756b806c172ceedf']),
      ('public.zeus_baslinjehinder_svep_270()', array['88154f0a44b31fbcc5b9cd9a688ce537','6d2ccbe521a03519eb9cfe5c20660c02']),
      ('public.zeus_projektens_lage()', array['25a5bab0da74ed5170f685f847613fc6','6b312a0e61439674674205b63b9d9475']),
      ('public.zeus_selftest_baslinjehinder_337()', array['1de5daae4ee15a998cc5db687a7e24e7','9af7989f6cae6307e4a852b28b0b2ee4'])
    ) v(sig, kallor) loop
    if not exists (select 1 from pg_catalog.pg_proc p where p.oid = to_regprocedure(r.sig) and md5(p.prosrc) = any (r.kallor)) then
      raise exception 'zeus_spärr: 354 (återställning): okänd källa för %', r.sig;
    end if;
  end loop;
end $kalla354r$;

do $grind354r$
declare
  fn regprocedure := 'public.zeus_projektanalys_ur_uppdrag()'::regprocedure;
  body text;
  next_body text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  if md5(body) = 'da9cd8e61a0404d028f9f06113eb591d' then return; end if;
  if md5(body) is distinct from '929f0f241eb1a8bb71ec89f63a714041' then raise exception 'zeus_spärr: 354 (återställning): okänd källa för %', fn; end if;
  next_body := body;
  next_body := replace(next_body, $a$                    else '{}'::jsonb end
            || case when cardinality(v_rattat)>0 then jsonb_build_object('rattat_354', to_jsonb(v_rattat)) else '{}'::jsonb end);  -- 354
  end;
  return null;$a$,
    $b$                    else '{}'::jsonb end);
  end;
  return null;$b$);
  next_body := replace(next_body, $a$    values (new.id, 'projektanalys_sparad', jsonb_build_object('project_id', p, 'analys_id', v_id, 'version', v_version, 'citat', n)
            || case when cardinality(v_rattat)>0 then jsonb_build_object('rattat_354', to_jsonb(v_rattat)) else '{}'::jsonb end);
    if cardinality(v_rattat)>0 then
      perform zeus_baslinje_rattat_arende_354(p, new.id, v_rattat);
    end if;$a$,
    $b$    values (new.id, 'projektanalys_sparad', jsonb_build_object('project_id', p, 'analys_id', v_id, 'version', v_version, 'citat', n));$b$);
  next_body := replace(next_body, $a$    -- 354: ett ägarsteg vars ägarberoende står i vantar_pa får inga icke-numeriska kraver; rättningen listas.
    if v_kort then
      v_rattat := zeus_gap_agarsteg_rattningar_354(j->'gap');
      if cardinality(v_rattat)>0 then
        j := jsonb_set(j, '{gap}', zeus_gap_agarsteg_354(j->'gap'));
      end if;
    end if;
    if v_kort then
      if length(j::text)>11000 then$a$,
    $b$    if v_kort then
      if length(j::text)>11000 then$b$);
  next_body := replace(next_body, $a$  v_fel text[] := array[]::text[];
  v_rattat text[] := array[]::text[];  -- 354
begin$a$,
    $b$  v_fel text[] := array[]::text[];
begin$b$);
  if md5(next_body) is distinct from 'da9cd8e61a0404d028f9f06113eb591d' then
    raise exception 'zeus_spärr: 354 (återställning): oväntad källa efter ändring för %', fn;
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $grind354r$;

-- 337:s ärende ordagrant.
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

-- 270:s svep ordagrant.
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
revoke all on function zeus_baslinjehinder_svep_270() from public, anon, authenticated, service_role;

do $lage354r$
declare
  fn regprocedure := 'public.zeus_projektens_lage()'::regprocedure;
  body text;
  next_body text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  if md5(body) = '25a5bab0da74ed5170f685f847613fc6' then return; end if;
  if md5(body) is distinct from '6b312a0e61439674674205b63b9d9475' then raise exception 'zeus_spärr: 354 (återställning): okänd källa för %', fn; end if;
  next_body := body;
  next_body := replace(next_body, $a$      v_nasta := 'Tekniskt ärende hos Claude';
      v_varfor := 'Ditt ja gäller. Försöket gav ingen sparad baslinje; Claude hanterar det tekniska hindret.';$a$,
    $b$      v_nasta := 'Tekniskt ärende hos Codex';
      v_varfor := 'Ditt ja gav ingen sparad baslinje. Codex behöver hantera det tekniska hindret.';$b$);
  if md5(next_body) is distinct from '25a5bab0da74ed5170f685f847613fc6' then
    raise exception 'zeus_spärr: 354 (återställning): oväntad källa efter ändring för %', fn;
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $lage354r$;

do $self337r$
declare
  fn regprocedure := 'public.zeus_selftest_baslinjehinder_337()'::regprocedure;
  body text;
  next_body text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  if md5(body) = '1de5daae4ee15a998cc5db687a7e24e7' then return; end if;
  if md5(body) is distinct from '9af7989f6cae6307e4a852b28b0b2ee4' then raise exception 'zeus_spärr: 354 (återställning): okänd källa för %', fn; end if;
  next_body := body;
  next_body := replace(next_body, $a$and status='oppen' and ansvarig='claude' and antal=1)=1$a$,
    $b$and status='oppen' and ansvarig='codex' and antal=1)=1$b$);
  if md5(next_body) is distinct from '1de5daae4ee15a998cc5db687a7e24e7' then
    raise exception 'zeus_spärr: 354 (återställning): oväntad källa efter ändring för %', fn;
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $self337r$;

drop function if exists public.zeus_selftest_baslinje_omprov_354();
drop function if exists public.zeus_baslinje_omprov_svep_354();
drop function if exists public.zeus_baslinje_omprov_354(uuid);
drop function if exists public.zeus_baslinje_rattat_arende_354(uuid, uuid, text[]);
drop function if exists public.zeus_gap_agarsteg_rattningar_354(jsonb);
drop function if exists public.zeus_gap_agarsteg_354(jsonb);

-- 337:s tabell som förut: bara codex.
update public.zeus_baslinjehinder_arenden_337 set ansvarig = 'codex', uppdaterad_at = clock_timestamp() where ansvarig <> 'codex';
alter table public.zeus_baslinjehinder_arenden_337 drop constraint if exists zeus_baslinjehinder_arenden_337_ansvarig_check;
alter table public.zeus_baslinjehinder_arenden_337 add constraint zeus_baslinjehinder_arenden_337_ansvarig_check
  check (ansvarig = 'codex');
alter table public.zeus_baslinjehinder_arenden_337 alter column ansvarig set default 'codex';
update public.zeus_arende set ansvarig = 'codex', uppdaterad_at = clock_timestamp(),
       nasta_atgard = 'Codex utreder varför analysen avslutades utan sparad baslinje.'
 where kalla = 'baslinjehinder' and status in ('oppen', 'pagar') and ansvarig <> 'codex';
