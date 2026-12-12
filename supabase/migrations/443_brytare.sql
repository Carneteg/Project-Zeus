-- 443: brytare per uppdragstyp och projekt (H1 i docs/zeus/HARNESS-PLAN.md). Samma felorsak två gånger i rad för
-- samma uppdragstyp i samma projekt pausar uppdragstypens nya uppdrag där en stund och lägger ett ärende, i stället
-- för att Zeus lägger nya uppdrag som faller på samma sak. Tobias 2026-12-10 kl. 13:26 svensk tid (beslutskort):
-- "Ja, i planens ordning"; 2026-12-11 kl. 05:34 svensk tid om bredare brytare och torrkörning: "bra, då kör vi på detta".
--
-- Läget i drift (läst med SELECT 2026-12-12 07:05–08:30 UTC, inget skrivet): på 30 dagar 252 misslyckade
-- agentuppdrag utanför byggordrarna (status failed). Samma uppdragstyp i samma projekt med samma felorsak två gånger i
-- rad hände 116 gånger i 46 episoder (räknat per id i uppdragets huvud: 62 gällde ett projekt, 36 en utredning eller
-- omplanering och 18 arbetsytan), och cirka 90 av de misslyckade uppdragen kom efter en sådan upprepning, utan att
-- något av samma typ och objekt lyckades emellan. Projektet står nästan alltid bara i uppdragets huvud (till exempel
-- [ROLL:qa <projekt>]); projekt_id och board_project_id är tomma för de här uppdragen. Störst: QA-rollen med "saknad rollbehörighet" (25 upprepningar),
-- [UTREDNING] [KRITISK] med "tidigare verkställighet eller debitering måste stämmas av" (20) och produktförslagen (pm)
-- med verifierarens nej (14).
-- Nästan alla episoder löste sig till slut av sig själva (kvoten nollställdes, en rättning driftsattes), så en
-- brytare som väntar på en människa skulle ha stoppat arbete; därför pausar 443 en stund och provar sedan igen.
--
-- 443 gör, och inget annat:
--   1. Inställningen brytare.lage (text: av, skugga, pa; standard skugga). Skugga: brytaren registrerar vad den
--      skulle ha gjort men skjuter inte upp något och lägger inget ärende. Pa: den skjuter upp och lägger ärende.
--   2. Tabellen zeus_brytare_443: en rad per episod (uppdragstyp och projekt). RLS på, bara ägaren läser, ingen
--      skriver direkt. Högst en aktiv episod per uppdragstyp och projekt.
--   3. Hjälpfunktioner: zeus_brytare_typ_443(goal) (uppdragets huvud, de första hakparenteserna med id ersatta av
--      <uuid>; byggordrar och uppdrag utan huvud räknas inte, de har egen stopphantering i 384/424/425),
--      zeus_brytare_orsak_443(error) (felet med id och tal ersatta, högst 160 tecken), zeus_brytare_scope_443
--      (projekt_id, annars board_project_id, annars det första id:t i uppdragets huvud, annars workspace_id; så blir
--      två projekts uppdrag av samma typ två olika brytare) och zeus_brytare_paus_443(typ, scope) (aktiv paus eller
--      null).
--   4. zeus_brytare_bedom_443(typ, scope, projekt, task, orsak, föregående status, föregående orsak, läge, nu):
--      när det misslyckade uppdraget och det föregående avslutade uppdraget av samma typ i samma projekt har samma
--      orsak öppnas en episod (steg 1, paus 1 timme) eller trappas den aktiva upp (steg 2: 4 timmar, steg 3: 24
--      timmar, sedan 24 timmar). I läge pa läggs ett info-ärende (kalla brytare, ett per episod och orsak, 253:s
--      zeus_arende_oppna), ansvarig claude när felet kommer från Växeln, annars zeus.
--      zeus_brytare_lyckat_443(typ, scope, nu): ett uppdrag av samma typ i samma projekt gick igenom; episoden avslutas
--      och dess ärende blir löst.
--   5. Två triggrar på agent_tasks, som inte ska stoppa uppdragets egen ändring (fel fångas och loggas som händelsen
--      brytare_443_fel; brytarens egna radlås tas med skip locked eller nowait, så att de inte väntar på andra;
--      bara det unika indexet och ärendets on conflict kan vänta kort på en samtidig transaktion):
--      zeus_zz_brytare_efter_443 (AFTER UPDATE OF status, till failed eller completed): letar upp det föregående
--        avslutade uppdraget av samma typ i samma projekt (14 dagar bakåt) och anropar bedom eller lyckat.
--      zeus_zz_brytare_fore_443 (BEFORE INSERT): finns en aktiv paus för uppdragets typ och projekt räknas
--        skulle_vanta upp; i läge pa sätts nasta_forsok_at till pausens slut, så att exekveraren (claim_next_task_ws
--        väntar redan på nasta_forsok_at) tar uppdraget först då. Uppdraget läggs alltså ändå och inget anrop nekas,
--        så en loop som lägger uppdrag åt flera projekt stoppas aldrig av ett annat projekts brytare.
--   6. zeus_selftest_brytare_443() (8 delar, rullas tillbaka; del 7 går genom triggrarna med två projekt som bara
--      står i huvudet).
-- Inga ersatta funktioner, inga ändrade befintliga triggrar, tabeller eller rader, inga cron-jobb, inga modellanrop.
--
-- När läget slås på (pa): efter minst 48 timmar i skugga och minst 3 skuggepisoder, om ingen skuggepisod följdes av
-- ett lyckat uppdrag av samma typ i samma projekt medan pausen skulle ha gällt (felaktig paus = 0), läst med
--   select count(*) as episoder, count(*) filter (where lyckat_inom_paus) as felaktiga
--     from zeus_brytare_443 where lage = 'skugga';
-- Färre än 3 episoder efter 48 timmar: skuggan fortsätter (inget att mäta på än).
-- Inställningen ändras i Kommandobryggan eller av en senare migration med samma drift-ja.
--
-- Kräver 042 (agent_tasks med nasta_forsok_at), 253 (zeus_arende, zeus_arende_oppna, zeus_arende_uppdatera) och
-- zeus_installningar/zeus_installning(text), is_admin().
-- Självtest: select * from zeus_selftest_brytare_443(); väntat 8/8.
-- Återställning: supabase/rollback/443_brytare.sql. Prov: tests/test_migration_443.py.

-- ================================================================ kontroll överst, innan något ändras
do $kontroll443$
begin
  if to_regprocedure('public.zeus_selftest_brytare_443()') is not null or to_regclass('public.zeus_brytare_443') is not null then
    raise exception '443: redan installerad; ingenting ändrat.';
  end if;
  if to_regclass('public.agent_tasks') is null or to_regclass('public.agent_events') is null
     or to_regclass('public.zeus_arende') is null or to_regclass('public.zeus_installningar') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null
     or to_regprocedure('public.zeus_arende_uppdatera(uuid,text,text,text,text)') is null
     or to_regprocedure('public.zeus_installning(text)') is null or to_regprocedure('public.is_admin()') is null then
    raise exception '443 kräver 042 och 253 (agent_tasks, zeus_arende, zeus_arende_oppna, zeus_arende_uppdatera), zeus_installning(text) och is_admin(). Ingenting ändrat.';
  end if;
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'agent_tasks'
                   and column_name = 'nasta_forsok_at') then
    raise exception '443 kräver agent_tasks.nasta_forsok_at (042). Ingenting ändrat.';
  end if;
  if exists (select 1 from pg_trigger where tgrelid = 'public.agent_tasks'::regclass
               and tgname in ('zeus_zz_brytare_efter_443', 'zeus_zz_brytare_fore_443')) then
    raise exception '443: triggrarna finns redan. Ingenting ändrat.';
  end if;
  if exists (select 1 from zeus_installningar where nyckel = 'brytare.lage') then
    raise exception '443: inställningen brytare.lage finns redan. Ingenting ändrat.';
  end if;
end $kontroll443$;

-- ================================================================ 1. inställningen
insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('brytare.lage', '"skugga"', '"skugga"', 'text', null, null, '^(av|skugga|pa)$', null,
   'Brytaren (443, H1 i harness-planen): samma felorsak två gånger i rad för samma uppdragstyp i samma projekt. Skugga registrerar bara vad brytaren skulle ha gjort. Pa skjuter upp uppdragstypens nya uppdrag i projektet (1, 4 och sedan 24 timmar) och lägger ett info-ärende. Av stänger av den. Tobias 2026-12-10: "Ja, i planens ordning".');

-- ================================================================ 2. tabellen
create table public.zeus_brytare_443 (
  id uuid primary key default gen_random_uuid(),
  typ text not null check (length(typ) between 3 and 400),
  scope_id uuid not null,
  project_id uuid references public.board_projects(id) on delete set null,
  orsak text not null check (length(orsak) between 1 and 160),
  lage text not null check (lage in ('skugga', 'pa')),
  steg integer not null default 1 check (steg between 1 and 3),
  upprepningar integer not null default 1 check (upprepningar >= 1),
  forsta_at timestamptz not null,
  senast_at timestamptz not null,
  paus_till timestamptz not null,
  senaste_task uuid,
  skulle_vanta integer not null default 0 check (skulle_vanta >= 0),
  lyckat_inom_paus boolean not null default false,
  arende_id uuid,
  upphavd_at timestamptz,
  upphavd_orsak text check (upphavd_orsak is null or upphavd_orsak in ('lyckat')),
  check ((upphavd_at is null) = (upphavd_orsak is null))
);
comment on table public.zeus_brytare_443 is '443: en episod per uppdragstyp och projekt där samma felorsak kom två gånger i rad. Skrivs bara av 443:s triggrar. paus_till = när uppdragstypens nästa uppdrag i projektet får tas (i läge pa). lyckat_inom_paus = ett uppdrag av samma typ lyckades medan pausen gällde (en felaktig paus; avgör när läget slås på).';
create unique index zeus_brytare_443_aktiv on public.zeus_brytare_443 (typ, scope_id) where upphavd_at is null;
create index zeus_brytare_443_tid on public.zeus_brytare_443 (forsta_at);
alter table public.zeus_brytare_443 enable row level security;
create policy zeus_brytare_443_agare on public.zeus_brytare_443 for select to authenticated using (public.is_admin());
revoke all on public.zeus_brytare_443 from public, anon, authenticated, service_role;
grant select on public.zeus_brytare_443 to authenticated, service_role;

-- ================================================================ 3. hjälpfunktioner
create function public.zeus_brytare_typ_443(p_goal text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case
    when t is null or t = '' or t like '[BYGGORDER%' then null
    else left(t, 400) end
  from (select btrim(regexp_replace(
                 substring(coalesce(p_goal, '') from '^((?:\[[^\]]{1,80}\]\s*){1,4})'),
                 '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', '<uuid>', 'g')) as t) x
$$;

create function public.zeus_brytare_orsak_443(p_error text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select nullif(left(btrim(regexp_replace(regexp_replace(coalesce(p_error, ''),
           '[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', '<id>', 'g'), '[0-9]+', 'N', 'g')), 160), '')
$$;

create function public.zeus_brytare_scope_443(p_goal text, p_projekt uuid, p_board uuid, p_workspace uuid)
returns uuid language sql immutable set search_path = public, pg_temp as $$
  select coalesce(p_projekt, p_board,
           (substring(substring(coalesce(p_goal, '') from '^((?:\[[^\]]{1,80}\]\s*){1,4})')
                      from '[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}'))::uuid,
           p_workspace)
$$;

create function public.zeus_brytare_paus_443(p_typ text, p_scope uuid, p_nu timestamptz default now())
returns timestamptz language sql stable security definer set search_path = public, pg_temp as $$
  select b.paus_till from zeus_brytare_443 b
   where b.typ = p_typ and b.scope_id = p_scope and b.upphavd_at is null and b.paus_till > p_nu
$$;

-- ================================================================ 4. bedömningen
create function public.zeus_brytare_bedom_443(p_typ text, p_scope uuid, p_projekt uuid, p_task uuid, p_orsak text,
                                               p_fore_status text, p_fore_orsak text, p_lage text,
                                               p_nu timestamptz default now())
returns uuid language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  b zeus_brytare_443;
  v_steg int;
  v_paus timestamptz;
  v_proj uuid;
  v_arende uuid;
begin
  if p_lage not in ('skugga', 'pa') or p_typ is null or p_scope is null or p_orsak is null
     or p_fore_status is distinct from 'failed' or p_fore_orsak is distinct from p_orsak then
    return null;
  end if;
  v_proj := (select bp.id from board_projects bp where bp.id = coalesce(p_projekt, p_scope));
  select * into b from zeus_brytare_443 x where x.typ = p_typ and x.scope_id = p_scope and x.upphavd_at is null for update nowait;
  if b.id is null then
    v_steg := 1;
  else
    v_steg := least(b.steg + 1, 3);
  end if;
  v_paus := p_nu + case v_steg when 1 then interval '1 hour' when 2 then interval '4 hours' else interval '24 hours' end;
  if b.id is null then
    insert into zeus_brytare_443 (typ, scope_id, project_id, orsak, lage, steg, forsta_at, senast_at, paus_till, senaste_task)
    values (p_typ, p_scope, v_proj, p_orsak, p_lage, 1, p_nu, p_nu, v_paus, p_task)
    returning * into b;
  else
    update zeus_brytare_443
       set orsak = p_orsak, lage = case when p_lage = 'pa' then 'pa' else lage end, steg = v_steg,
           upprepningar = upprepningar + 1, senast_at = p_nu, paus_till = v_paus, senaste_task = p_task
     where id = b.id
    returning * into b;
  end if;
  if p_lage = 'pa' then
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'info', 'kalla', 'brytare',
      'signatur', left('brytare443:' || p_scope || ':' || md5(p_typ || '|' || p_orsak), 200),
      'rubrik', left('Brytare: ' || p_typ || ' föll två gånger i rad på samma sak', 200),
      'beskrivning', left('Brytaren (443): uppdragstypen ' || p_typ || ' föll två gånger i rad med samma orsak: '
                          || p_orsak || '. Nya uppdrag av typen i det här projektet väntar till '
                          || to_char(v_paus at time zone 'Europe/Stockholm', 'YYYY-MM-DD HH24:MI')
                          || ' svensk tid (steg ' || v_steg || ' av 3; 1, 4 och sedan 24 timmar). Ett lyckat uppdrag av samma typ häver brytaren.', 4000),
      'ansvarig', case when p_orsak like 'växeln HTTP%' then 'claude' else 'zeus' end,
      'nasta_atgard', 'Rätta orsaken; brytaren släpper själv nästa uppdrag när pausen är slut, och ett lyckat uppdrag häver den.',
      'project_id', v_proj, 'task_id', p_task, 'migration', '443',
      'underlag', jsonb_build_object('brytare', b.id, 'typ', p_typ, 'scope', p_scope, 'orsak', p_orsak, 'steg', v_steg)));
    update zeus_brytare_443 set arende_id = v_arende where id = b.id;
  end if;
  insert into agent_events (event_type, data) values ('brytare_443',
    jsonb_build_object('brytare', b.id, 'lage', p_lage, 'typ', p_typ, 'scope', p_scope, 'orsak', p_orsak,
                       'steg', v_steg, 'paus_till', v_paus, 'task', p_task, 'arende', v_arende));
  return b.id;
end $fn$;

create function public.zeus_brytare_lyckat_443(p_typ text, p_scope uuid, p_nu timestamptz default now())
returns uuid language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  b zeus_brytare_443;
begin
  if p_typ is null or p_scope is null then
    return null;
  end if;
  update zeus_brytare_443
     set upphavd_at = p_nu, upphavd_orsak = 'lyckat', lyckat_inom_paus = (p_nu < paus_till)
   where id = (select x.id from zeus_brytare_443 x
                where x.typ = p_typ and x.scope_id = p_scope and x.upphavd_at is null for update nowait)
  returning * into b;
  if b.id is null then
    return null;
  end if;
  if b.arende_id is not null then
    begin
      perform zeus_arende_uppdatera(b.arende_id, 'lost',
        'Löst av brytaren (443): ett uppdrag av samma typ i samma projekt gick igenom.', null, null);
    exception when others then
      insert into agent_events (event_type, data) values ('brytare_443_fel',
        jsonb_build_object('brytare', b.id, 'steg', 'arende_lost', 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end if;
  insert into agent_events (event_type, data) values ('brytare_443_havd',
    jsonb_build_object('brytare', b.id, 'typ', p_typ, 'scope', p_scope, 'lyckat_inom_paus', b.lyckat_inom_paus));
  return b.id;
end $fn$;

-- ================================================================ 5. triggrarna
create function public.zeus_brytare_efter_443()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_lage text;
  v_typ text;
  v_scope uuid;
  f record;
begin
  begin
    v_lage := coalesce(zeus_installning('brytare.lage') #>> '{}', 'skugga');
    if v_lage not in ('skugga', 'pa') then
      return null;
    end if;
    if new.projekt_typ is not distinct from 'bygg' then
      return null;
    end if;
    v_typ := zeus_brytare_typ_443(new.goal);
    v_scope := zeus_brytare_scope_443(new.goal, new.projekt_id, new.board_project_id, new.workspace_id);
    if v_typ is null or v_scope is null then
      return null;
    end if;
    if new.status = 'completed' then
      perform zeus_brytare_lyckat_443(v_typ, v_scope, now());
      return null;
    end if;
    select t.status, t.error into f
      from agent_tasks t
     where t.id <> new.id and t.status in ('completed', 'failed')
       and t.created_at < new.created_at and t.created_at > new.created_at - interval '14 days'
       and zeus_brytare_scope_443(t.goal, t.projekt_id, t.board_project_id, t.workspace_id) = v_scope
       and zeus_brytare_typ_443(t.goal) = v_typ
       and t.projekt_typ is distinct from 'bygg'
     order by t.created_at desc
     limit 1;
    if found then
      perform zeus_brytare_bedom_443(v_typ, v_scope, coalesce(new.projekt_id, new.board_project_id, v_scope), new.id,
                                     zeus_brytare_orsak_443(new.error), f.status, zeus_brytare_orsak_443(f.error),
                                     v_lage, now());
    end if;
  exception when others then
    insert into agent_events (event_type, data) values ('brytare_443_fel',
      jsonb_build_object('task', new.id, 'steg', 'efter', 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  return null;
end $fn$;

create function public.zeus_brytare_fore_443()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_lage text;
  v_typ text;
  v_scope uuid;
  v_paus timestamptz;
begin
  begin
    v_lage := coalesce(zeus_installning('brytare.lage') #>> '{}', 'skugga');
    if v_lage not in ('skugga', 'pa') or new.projekt_typ is not distinct from 'bygg' then
      return new;
    end if;
    v_typ := zeus_brytare_typ_443(new.goal);
    v_scope := zeus_brytare_scope_443(new.goal, new.projekt_id, new.board_project_id, new.workspace_id);
    if v_typ is null or v_scope is null then
      return new;
    end if;
    v_paus := zeus_brytare_paus_443(v_typ, v_scope, now());
    if v_paus is null then
      return new;
    end if;
    update zeus_brytare_443 set skulle_vanta = skulle_vanta + 1
     where id = (select x.id from zeus_brytare_443 x
                  where x.typ = v_typ and x.scope_id = v_scope and x.upphavd_at is null for update skip locked);
    if v_lage = 'pa' then
      new.nasta_forsok_at := greatest(coalesce(new.nasta_forsok_at, now()), v_paus);
    end if;
    insert into agent_events (event_type, data) values ('brytare_443_vantar',
      jsonb_build_object('task', new.id, 'lage', v_lage, 'typ', v_typ, 'scope', v_scope, 'paus_till', v_paus,
                         'uppskjutet', v_lage = 'pa'));
  exception when others then
    insert into agent_events (event_type, data) values ('brytare_443_fel',
      jsonb_build_object('task', new.id, 'steg', 'fore', 'sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
  return new;
end $fn$;

create trigger zeus_zz_brytare_efter_443 after update of status on public.agent_tasks
  for each row when (new.status in ('failed', 'completed') and old.status is distinct from new.status)
  execute function public.zeus_brytare_efter_443();
create trigger zeus_zz_brytare_fore_443 before insert on public.agent_tasks
  for each row execute function public.zeus_brytare_fore_443();

revoke all on function public.zeus_brytare_typ_443(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_orsak_443(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_scope_443(text, uuid, uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_paus_443(text, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_bedom_443(text, uuid, uuid, uuid, text, text, text, text, timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_lyckat_443(text, uuid, timestamptz) from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_efter_443() from public, anon, authenticated, service_role;
revoke all on function public.zeus_brytare_fore_443() from public, anon, authenticated, service_role;

-- ================================================================ 6. självtest
create function public.zeus_selftest_brytare_443()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  v_scope uuid := gen_random_uuid();
  v_annan uuid := gen_random_uuid();
  v_typ text := '[TEXTLÄGE] [KLASS:granska] [ROLL:qa <uuid>]';
  v_id uuid;
  v_id2 uuid;
  b zeus_brytare_443;
  v_arende uuid;
  v_status text;
  v_nu timestamptz := now();
  v_fel text;
  v_lage text;
  v_ws uuid;
  v_pa uuid;
  v_pb uuid;
  v_ta uuid;
  v_tb uuid;
  v_vantar_a timestamptz;
  v_vantar_b timestamptz;
begin
  test := 'uppdragstypen: huvudet med id ersatta; byggorder och uppdrag utan huvud räknas inte';
  ok := zeus_brytare_typ_443('[TEXTLÄGE] [KLASS:granska] [ROLL:qa 34892b56-0000-4000-8000-000000000001] Gör QA') = v_typ
        and zeus_brytare_typ_443('[TEXTLÄGE] [KLASS:skriva] [UTREDNING 34892b56-0000-4000-8000-000000000001] [KRITISK] x')
            = '[TEXTLÄGE] [KLASS:skriva] [UTREDNING <uuid>] [KRITISK]'
        and zeus_brytare_typ_443('[BYGGORDER 34892b56-0000-4000-8000-000000000001] bygg') is null
        and zeus_brytare_typ_443('Skriv en text') is null and zeus_brytare_typ_443(null) is null;
  detalj := coalesce(zeus_brytare_typ_443('[TEXTLÄGE] [KLASS:granska] [ROLL:qa 34892b56-0000-4000-8000-000000000001] Gör QA'), 'null');
  return next;

  test := 'felorsaken: id och tal ersatta, högst 160 tecken, tomt fel ger null';
  ok := zeus_brytare_orsak_443('växeln HTTP 409 ingen_modell: 3x saknad rollbehörighet')
          = 'växeln HTTP N ingen_modell: Nx saknad rollbehörighet'
        and zeus_brytare_orsak_443('uppdraget 34892b56-0000-4000-8000-000000000001 föll') = 'uppdraget <id> föll'
        and length(zeus_brytare_orsak_443(repeat('a', 500))) = 160
        and zeus_brytare_orsak_443('') is null and zeus_brytare_orsak_443(null) is null;
  detalj := coalesce(zeus_brytare_orsak_443('växeln HTTP 409 ingen_modell: 3x saknad rollbehörighet'), 'null');
  return next;

  begin
    test := 'olika orsak, ett lyckat föregående eller läget av ger ingen episod';
    ok := zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'failed', 'fel B', 'pa', v_nu) is null
          and zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'completed', null, 'pa', v_nu) is null
          and zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'failed', 'fel A', 'av', v_nu) is null
          and not exists (select 1 from zeus_brytare_443 x where x.scope_id = v_scope);
    detalj := '';
    return next;

    test := 'skugga: samma orsak två gånger ger steg 1 (1 timme) utan ärende; paus gäller bara samma typ och projekt';
    v_id := zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'failed', 'fel A', 'skugga', v_nu);
    select * into b from zeus_brytare_443 x where x.id = v_id;
    ok := b.steg = 1 and b.lage = 'skugga' and b.arende_id is null and b.paus_till = v_nu + interval '1 hour'
          and zeus_brytare_paus_443(v_typ, v_scope, v_nu) = b.paus_till
          and zeus_brytare_paus_443(v_typ, v_annan, v_nu) is null
          and zeus_brytare_paus_443('[TEXTLÄGE] [BYGGPLAN <uuid>]', v_scope, v_nu) is null
          and zeus_brytare_paus_443(v_typ, v_scope, v_nu + interval '2 hours') is null;
    detalj := coalesce(b.steg::text, 'null') || ' ' || coalesce(b.lage, 'null');
    return next;

    test := 'upprepning trappar upp: steg 2 (4 timmar), steg 3 (24 timmar), sedan kvar på 24 timmar; samma episod';
    v_id2 := zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'failed', 'fel A', 'skugga', v_nu);
    select * into b from zeus_brytare_443 x where x.id = v_id2;
    ok := v_id2 = v_id and b.steg = 2 and b.paus_till = v_nu + interval '4 hours';
    perform zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'failed', 'fel A', 'skugga', v_nu);
    perform zeus_brytare_bedom_443(v_typ, v_scope, null, null, 'fel A', 'failed', 'fel A', 'skugga', v_nu);
    select * into b from zeus_brytare_443 x where x.id = v_id;
    ok := ok and b.steg = 3 and b.upprepningar = 4 and b.paus_till = v_nu + interval '24 hours'
          and (select count(*) from zeus_brytare_443 x where x.scope_id = v_scope) = 1;
    detalj := coalesce(b.steg::text, 'null') || ' ' || coalesce(b.upprepningar::text, 'null');
    return next;

    test := 'pa: ärende (info, brytare) läggs; ett lyckat uppdrag häver episoden, markerar felaktig paus och löser ärendet';
    v_id2 := zeus_brytare_bedom_443(v_typ, v_annan, null, null, 'växeln HTTP N ingen_modell: x', 'failed',
                                    'växeln HTTP N ingen_modell: x', 'pa', v_nu);
    select * into b from zeus_brytare_443 x where x.id = v_id2;
    v_arende := b.arende_id;
    ok := b.lage = 'pa' and v_arende is not null
          and exists (select 1 from zeus_arende a where a.id = v_arende and a.klass = 'info' and a.kalla = 'brytare'
                        and a.ansvarig = 'claude' and a.status = 'oppen' and a.migration = '443');
    perform zeus_brytare_lyckat_443(v_typ, v_annan, v_nu + interval '10 minutes');
    select * into b from zeus_brytare_443 x where x.id = v_id2;
    select a.status into v_status from zeus_arende a where a.id = v_arende;
    ok := ok and b.upphavd_orsak = 'lyckat' and b.lyckat_inom_paus and v_status = 'lost'
          and zeus_brytare_paus_443(v_typ, v_annan, v_nu) is null
          and zeus_brytare_lyckat_443(v_typ, v_annan, v_nu) is null;
    detalj := coalesce(v_status, 'null');
    return next;

    test := 'genom triggrarna: två projekt som bara står i huvudet får var sin brytare; ett lyckat uppdrag häver bara sitt';
    v_lage := coalesce(zeus_installning('brytare.lage') #>> '{}', 'skugga');
    if v_lage not in ('skugga', 'pa') then
      ok := true; detalj := 'läget är ' || v_lage || '; triggrarna gör ingenting';
    else
      select w.id into v_ws from zeus_workspaces w where w.slug = 'zeus';
      -- Som 172/188:s självtester: provets uppdrag ska inte begära någon molnkörning.
      perform set_config('zeus.moln_dispatch_av', '1', true);
      v_pa := gen_random_uuid(); v_pb := gen_random_uuid();
      insert into agent_tasks (goal, workspace_id, created_at) values
        ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || v_pa || '] Självtest 443 A1', v_ws, v_nu - interval '5 minutes'),
        ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || v_pa || '] Självtest 443 A2', v_ws, v_nu - interval '4 minutes'),
        ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || v_pb || '] Självtest 443 B1', v_ws, v_nu - interval '4 minutes');
      update agent_tasks set status = 'failed', error = 'självtest 443: samma fel 1'
       where goal like '[TEXTLÄGE] [KLASS:granska] [ROLL:qa %] Självtest 443 _1' and goal like '%' || v_pa || '%';
      update agent_tasks set status = 'failed', error = 'självtest 443: samma fel 2'
       where goal like '%] Självtest 443 A2' and goal like '%' || v_pa || '%';
      update agent_tasks set status = 'failed', error = 'självtest 443: samma fel 3'
       where goal like '%] Självtest 443 B1' and goal like '%' || v_pb || '%';
      ok := (select count(*) from zeus_brytare_443 x where x.scope_id = v_pa and x.upphavd_at is null
               and x.typ = v_typ and x.orsak = 'självtest N: samma fel N') = 1
            and not exists (select 1 from zeus_brytare_443 x where x.scope_id = v_pb);
      insert into agent_tasks (goal, workspace_id, created_at) values
        ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || v_pa || '] Självtest 443 A3', v_ws, v_nu - interval '3 minutes')
        returning id, nasta_forsok_at into v_ta, v_vantar_a;
      insert into agent_tasks (goal, workspace_id, created_at) values
        ('[TEXTLÄGE] [KLASS:granska] [ROLL:qa ' || v_pb || '] Självtest 443 B2', v_ws, v_nu - interval '3 minutes')
        returning id, nasta_forsok_at into v_tb, v_vantar_b;
      ok := ok and (select x.skulle_vanta from zeus_brytare_443 x where x.scope_id = v_pa and x.upphavd_at is null) = 1
            and v_vantar_b is null
            and (case when v_lage = 'pa' then v_vantar_a > v_nu else v_vantar_a is null end);
      update agent_tasks set status = 'failed', error = 'självtest 443: samma fel 4' where id = v_tb;
      update agent_tasks set status = 'completed' where id = v_ta;
      perform set_config('zeus.moln_dispatch_av', '', true);
      ok := ok and exists (select 1 from zeus_brytare_443 x where x.scope_id = v_pa and x.upphavd_orsak = 'lyckat')
            and exists (select 1 from zeus_brytare_443 x where x.scope_id = v_pb and x.upphavd_at is null);
      detalj := v_lage || ' ' || (select count(*) from zeus_brytare_443 x where x.scope_id in (v_pa, v_pb))::text;
    end if;
    return next;

    raise exception 'zeus_selftest_443_rulla_tillbaka';
  exception when others then
    if sqlerrm <> 'zeus_selftest_443_rulla_tillbaka' then
      v_fel := sqlerrm;
      test := 'beteendet kördes utan oväntat fel'; ok := false; detalj := v_fel; return next;
    end if;
  end;

  test := 'rättigheter och triggrar: ingen API-roll kör funktionerna, RLS på, triggrarna fångar sina fel';
  ok := not exists (
          select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and p.proname like 'zeus\_brytare\_%\_443'
             and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute')
                  or has_function_privilege('service_role', p.oid, 'execute')))
        and (select relrowsecurity from pg_class where oid = 'public.zeus_brytare_443'::regclass)
        and not has_table_privilege('authenticated', 'public.zeus_brytare_443', 'insert')
        and not has_table_privilege('service_role', 'public.zeus_brytare_443', 'update')
        and (select count(*) from pg_trigger where tgrelid = 'public.agent_tasks'::regclass
               and tgname in ('zeus_zz_brytare_efter_443', 'zeus_zz_brytare_fore_443') and tgenabled = 'O') = 2
        and position('exception when others' in pg_get_functiondef('public.zeus_brytare_efter_443()'::regprocedure)) > 0
        and position('exception when others' in pg_get_functiondef('public.zeus_brytare_fore_443()'::regprocedure)) > 0;
  detalj := '';
  return next;
end
$fn$;
revoke all on function public.zeus_selftest_brytare_443() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt
do $efter443$
declare
  st record;
begin
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_brytare_443() s;
  if st.alla <> 8 or st.gron <> 8 then
    raise exception '443: självtestet är inte 8/8 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
  if exists (select 1 from public.zeus_brytare_443) then
    raise exception '443: självtestet lämnade rader i zeus_brytare_443';
  end if;
end $efter443$;
