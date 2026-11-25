-- 354: Tobias tidigare ja räcker. Ett projekt som har fått ägarens ja till en ny baslinje men aldrig fått en sparad
-- rapport får ett nytt försök en gång, utan ny ägarfråga; det godkända sparas, felen listas och resten blir ett
-- ärende hos Claude. Kedjesteg K2. Kräver 270, 332, 337, 345 och 346 (i drift).
--
-- Tobias 2026-11-24 om "Mingle fastnar på baslinjen trots att jag redan svarat ja": "ja, bygg båda rättningarna".
--
-- Läst i drift 2026-11-24 (bara SELECT): Mingle (492f5cfd) har ingen rad i zeus_projektanalys. Åtta analyser
-- (omgång 1–8) har körts; omgång 5–8 nekades av grinden, senast omgång 8 mall 4 (uppdrag 3768419b, agent_events 53376)
-- med "zeus_spärr: ett steg får bara kräva tidigare steg": gapsteg 3 (typ agare, klass B, arbetsform agarbeslut,
-- vantar_pa [1,2,3]) hade kraver ["agarsvar"]. Delrapporten för mall 4 sparade de sju avsnitten, men 332:s grind
-- sparar ingen rapport om något fel finns. 337 gjorde nästa fråga inaktuell och lade ärendet hos Codex
-- (zeus_baslinjehinder_arenden_337); 345 ändrade grinden (ny mall 5), så att ärendet blev redo_for_omprov 18:30 den
-- 23 november. Ingen kod läser redo_for_omprov: 337 lämnar nästa försök åt ärendeägaren, så inget nytt försök körs.
--
-- 354 ändrar (inga nya rättigheter för API-rollerna, inga tak, ingen RLS-ändring på befintliga tabeller):
--   1. zeus_gap_agarsteg_354 och zeus_gap_agarsteg_rattningar_354: ett ägarsteg (typ agare, klass B, arbetsform
--      agarbeslut) vars ägarberoende står i en icke-tom vantar_pa får inga icke-numeriska värden i kraver; de tas
--      bort och rättningen listas med fast text (aldrig modellens text). Byggsteg rörs aldrig.
--   2. zeus_projektanalys_ur_uppdrag (332): det korta formatet rättar ägarstegen före kontrollen, sparar rapporten om
--      resten godkänns och lägger rättningarna i projektanalys_sparad och i ett infoärende hos Claude. Rapporten får
--      sin vanliga Proceed/Adjust-fråga (237); inget godkänns av rättningen.
--   3. zeus_baslinjehinder_arende_337: ärendet ligger hos Claude, beskrivningen listar alla felorsaker (genom 319:s
--      filter) och de avsnitt delrapporten sparade; ägarens fråga blir inaktuell som förut, med texten "hos Claude".
--      Tabellen zeus_baslinjehinder_arenden_337 godtar ansvarig claude (standard claude).
--   4. zeus_baslinje_omprov_354 och tabellen zeus_baslinje_omprov_354: ett ärende i redo_for_omprov (mall eller grind
--      ändrad sedan försöket) med ägarens verkställda ja ger exakt ett nytt försök per ja (unikt på projekt och ja;
--      en senare ändring av mall eller grind ger inget nytt betalt försök på samma ja), på samma
--      väg som zeus_projektanalys_igen (237): underlaget begärs igen. Ingen ny ägarfråga. Följer upp: sparad rapport,
--      nytt nekat försök (ärendet hos Claude) eller inget försök inom 12 timmar (eget ärende hos Claude).
--   5. zeus_baslinjehinder_svep_270 (stoppvakten var tionde minut) kör omprovssvepet efter frågesvepet; ett fel blir
--      en händelse och ett ärende hos Claude, aldrig tystnad.
--   6. zeus_projektens_lage (337) och zeus_selftest_baslinjehinder_337 säger Claude i stället för Codex.
-- Proceed: zeus_projekt_baslinje_godkand och 237:s Proceed/Adjust ändras inte. Inget bygge följer av 354.
-- Självtest zeus_selftest_baslinje_omprov_354 (rullas tillbaka). Kör atomiskt (apply_migration eller psql -1).

-- ---------------------------------------------------------------- källkontroll före ändring
do $kalla354$
declare r record;
begin
  for r in select * from (values
      ('public.zeus_projektanalys_ur_uppdrag()', array['da9cd8e61a0404d028f9f06113eb591d','929f0f241eb1a8bb71ec89f63a714041'], true),
      ('public.zeus_baslinjehinder_arende_337(uuid)', array['116390ea4e2dab19a0fc4cbafb8c9105','e58acf6e02eb1ee0756b806c172ceedf'], false),
      ('public.zeus_baslinjehinder_svep_270()', array['88154f0a44b31fbcc5b9cd9a688ce537','6d2ccbe521a03519eb9cfe5c20660c02'], true),
      ('public.zeus_projektens_lage()', array['25a5bab0da74ed5170f685f847613fc6','6b312a0e61439674674205b63b9d9475'], true),
      ('public.zeus_selftest_baslinjehinder_337()', array['1de5daae4ee15a998cc5db687a7e24e7','9af7989f6cae6307e4a852b28b0b2ee4'], false),
      ('public.zeus_baslinjehinder_fraga_270(uuid)', array['36d0ef443bdef52247545b4d92c06510'], true),
      ('public.zeus_baslinjehinder_signatur_337()', array['1aa4cf93a79d3f16c9f87a8d2c0a16f6'], false),
      ('public.zeus_kort_framtid_kontroll_332(jsonb,jsonb)', array['edfb9c4d15df321f9c0e779a41ec5a52'], false),
      ('public.zeus_startprofil_332(uuid)', array['efc498ff8831fbcca19d30889df79b05'], true)
    ) v(sig, kallor, definer) loop
    if not exists (select 1 from pg_catalog.pg_proc p where p.oid = to_regprocedure(r.sig)
                   and md5(p.prosrc) = any (r.kallor)) then
      raise exception 'zeus_spärr: 354: okänd källa för %', r.sig;
    end if;
    if not exists (select 1 from pg_catalog.pg_proc p where p.oid = to_regprocedure(r.sig)
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.prosecdef = r.definer
                   and p.proconfig = array['search_path=public']
                   and (p.proacl::text = '{postgres=X/postgres}'
                        or (r.sig = 'public.zeus_projektens_lage()'
                            and p.proacl::text = '{postgres=X/postgres,authenticated=X/postgres,service_role=X/postgres}'))) then
      raise exception 'zeus_spärr: 354: oväntad ägare, ACL, security eller search_path för %', r.sig;
    end if;
  end loop;
  if to_regclass('public.zeus_baslinjehinder_arenden_337') is null
     or to_regprocedure('public.zeus_projektanalys_nekad_orsak_319(uuid,integer,text,text)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null then
    raise exception 'zeus_spärr: 354 kräver 253, 319 och 337';
  end if;
  -- Hjälparna finns inte, eller är 354:s egna (omkörning).
  for r in select * from (values
      ('public.zeus_gap_agarsteg_354(jsonb)', '2d67879536c8053ccabbcc35ec403bca'),
      ('public.zeus_gap_agarsteg_rattningar_354(jsonb)', '9b90833ffa270325fbd4b419ec21be7d'),
      ('public.zeus_baslinje_rattat_arende_354(uuid,uuid,text[])', '6abc785491ebafadcd2a16a2c1025554'),
      ('public.zeus_baslinje_omprov_354(uuid)', '3ded9119fc97508e860474d2ce47430f'),
      ('public.zeus_baslinje_omprov_svep_354()', '1fa377a63f9a302b52fd0b8c05267f85'),
      ('public.zeus_selftest_baslinje_omprov_354()', 'd6fc89b90a3b27374b1eed2ad5dfd507')
    ) v(sig, efter) loop
    if to_regprocedure(r.sig) is not null and not exists (
         select 1 from pg_catalog.pg_proc p where p.oid = to_regprocedure(r.sig) and md5(p.prosrc) = r.efter
           and p.proacl::text = '{postgres=X/postgres}' and pg_get_userbyid(p.proowner) = 'postgres') then
      raise exception 'zeus_spärr: 354: okänd källa för %', r.sig;
    end if;
  end loop;
  if to_regclass('public.zeus_baslinje_omprov_354') is not null and (
       (select array_agg(attname::text order by attnum) from pg_attribute
         where attrelid = to_regclass('public.zeus_baslinje_omprov_354') and attnum > 0 and not attisdropped)
         is distinct from array['project_id','agarsvar_id','fore_task_id','begaran','status','task_id','analys_id',
                                'bestalld_at','uppdaterad_at']
       or (select array_agg(a.attname::text order by a.attname) from pg_index i
             join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any (i.indkey)
            where i.indrelid = to_regclass('public.zeus_baslinje_omprov_354') and i.indisprimary)
          is distinct from array['agarsvar_id','project_id']
       or not exists (select 1 from pg_class where oid = to_regclass('public.zeus_baslinje_omprov_354') and relrowsecurity
                      and pg_get_userbyid(relowner) = 'postgres')
       or exists (select 1 from (values ('anon'), ('authenticated'), ('service_role')) x(n)
                  where has_table_privilege(x.n, 'public.zeus_baslinje_omprov_354', 'insert,update,delete,truncate'))) then
    raise exception 'zeus_spärr: 354: okänd tabell zeus_baslinje_omprov_354 eller rättigheter';
  end if;
end $kalla354$;

-- ---------------------------------------------------------------- 337:s ärenden ligger hos Claude
alter table public.zeus_baslinjehinder_arenden_337 drop constraint if exists zeus_baslinjehinder_arenden_337_ansvarig_check;
alter table public.zeus_baslinjehinder_arenden_337 add constraint zeus_baslinjehinder_arenden_337_ansvarig_check
  check (ansvarig in ('codex', 'claude'));
alter table public.zeus_baslinjehinder_arenden_337 alter column ansvarig set default 'claude';
update public.zeus_baslinjehinder_arenden_337 set ansvarig = 'claude', uppdaterad_at = clock_timestamp()
 where ansvarig <> 'claude' and status in ('oppen', 'redo_for_omprov');
update public.zeus_arende
   set ansvarig = 'claude', uppdaterad_at = clock_timestamp(),
       nasta_atgard = 'Claude följer upp: Tobias tidigare ja gäller (354). Ett nytt försök beställs en gång när mallen eller grinden har ändrats; annars utreder Claude felen.'
 where kalla = 'baslinjehinder' and status in ('oppen', 'pagar') and ansvarig <> 'claude';

-- ---------------------------------------------------------------- omprovens logg (ett försök per projekt och ja)
create table if not exists public.zeus_baslinje_omprov_354(
  project_id uuid not null references board_projects(id),
  agarsvar_id uuid not null references zeus_agarbeslut(id),
  fore_task_id uuid not null references agent_tasks(id),
  begaran integer not null check (begaran >= 1),
  status text not null default 'bestalld' check (status in ('bestalld', 'sparad', 'nekad', 'fastnat')),
  task_id uuid references agent_tasks(id),
  analys_id uuid,
  bestalld_at timestamptz not null default clock_timestamp(),
  uppdaterad_at timestamptz not null default clock_timestamp(),
  primary key (project_id, agarsvar_id)
);
alter table public.zeus_baslinje_omprov_354 enable row level security;
revoke all on public.zeus_baslinje_omprov_354 from public, anon, authenticated, service_role;
grant select on public.zeus_baslinje_omprov_354 to authenticated;
drop policy if exists zeus_baslinje_omprov_agare_354 on public.zeus_baslinje_omprov_354;
create policy zeus_baslinje_omprov_agare_354 on public.zeus_baslinje_omprov_354 for select to authenticated
  using (public.is_admin());

-- ---------------------------------------------------------------- 1. ägarsteg med ägarberoende i vantar_pa
create or replace function public.zeus_gap_agarsteg_354(g jsonb)
returns jsonb language sql immutable set search_path = public as $$
  select case when jsonb_typeof(g) is distinct from 'array' then g else coalesce((
    select jsonb_agg(case
      when jsonb_typeof(s) = 'object' and s->>'typ' = 'agare' and s->>'klass' = 'B' and s->>'arbetsform' = 'agarbeslut'
       and jsonb_typeof(s->'kraver') = 'array' and jsonb_typeof(s->'vantar_pa') = 'array'
       and jsonb_array_length(s->'vantar_pa') > 0
       and exists (select 1 from jsonb_array_elements(s->'kraver') k where jsonb_typeof(k) <> 'number')
      then jsonb_set(s, '{kraver}', coalesce((select jsonb_agg(k order by o) from jsonb_array_elements(s->'kraver')
                                                with ordinality x(k, o) where jsonb_typeof(k) = 'number'), '[]'::jsonb))
      else s end order by n)
    from jsonb_array_elements(g) with ordinality e(s, n)), g) end
$$;
revoke all on function public.zeus_gap_agarsteg_354(jsonb) from public, anon, authenticated, service_role;

create or replace function public.zeus_gap_agarsteg_rattningar_354(g jsonb)
returns text[] language sql immutable set search_path = public as $$
  -- Fast text med stegets nummer och antal: modellens värden loggas aldrig.
  select coalesce(array_agg(format('steg %s: ägarstegets kraver hade %s värden som inte är steg; ägarberoendet står i vantar_pa',
                                   n, (select count(*) from jsonb_array_elements(s->'kraver') k where jsonb_typeof(k) <> 'number'))
                            order by n), array[]::text[])
  from jsonb_array_elements(case when jsonb_typeof(g) = 'array' then g else '[]'::jsonb end) with ordinality e(s, n)
  where jsonb_typeof(s) = 'object' and s->>'typ' = 'agare' and s->>'klass' = 'B' and s->>'arbetsform' = 'agarbeslut'
    and jsonb_typeof(s->'kraver') = 'array' and jsonb_typeof(s->'vantar_pa') = 'array'
    and jsonb_array_length(s->'vantar_pa') > 0
    and exists (select 1 from jsonb_array_elements(s->'kraver') k where jsonb_typeof(k) <> 'number')
$$;
revoke all on function public.zeus_gap_agarsteg_rattningar_354(jsonb) from public, anon, authenticated, service_role;

create or replace function public.zeus_baslinje_rattat_arende_354(p uuid, p_task uuid, p_rattat text[])
returns uuid language plpgsql set search_path = public as $$
begin
  return zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'baslinje_rattning',
    'signatur', 'baslinjerattning354:' || p_task, 'ansvarig', 'claude', 'project_id', p, 'task_id', p_task,
    'rubrik', 'Baslinjen sparad med rättade ägarsteg',
    'beskrivning', left('Det godkända sparades och väntar på ägarens Proceed eller Adjust. Rättat: '
                        || array_to_string(p_rattat, '; '), 4000),
    'nasta_atgard', 'Claude kontrollerar rättningen. Ingen ny ägarfråga; rapporten besvaras som vanligt.'));
end $$;
revoke all on function public.zeus_baslinje_rattat_arende_354(uuid, uuid, text[]) from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- 2. 332:s rapportgrind: rätta ägarsteg, spara det godkända
do $grind354$
declare
  fn regprocedure := 'public.zeus_projektanalys_ur_uppdrag()'::regprocedure;
  body text;
  next_body text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  if md5(body) = '929f0f241eb1a8bb71ec89f63a714041' then return; end if;
  next_body := replace(body, $a$  v_fel text[] := array[]::text[];
begin$a$, $b$  v_fel text[] := array[]::text[];
  v_rattat text[] := array[]::text[];  -- 354
begin$b$);
  next_body := replace(next_body, $a$    if v_kort then
      if length(j::text)>11000 then$a$, $b$    -- 354: ett ägarsteg vars ägarberoende står i vantar_pa får inga icke-numeriska kraver; rättningen listas.
    if v_kort then
      v_rattat := zeus_gap_agarsteg_rattningar_354(j->'gap');
      if cardinality(v_rattat)>0 then
        j := jsonb_set(j, '{gap}', zeus_gap_agarsteg_354(j->'gap'));
      end if;
    end if;
    if v_kort then
      if length(j::text)>11000 then$b$);
  next_body := replace(next_body, $a$    values (new.id, 'projektanalys_sparad', jsonb_build_object('project_id', p, 'analys_id', v_id, 'version', v_version, 'citat', n));$a$,
    $b$    values (new.id, 'projektanalys_sparad', jsonb_build_object('project_id', p, 'analys_id', v_id, 'version', v_version, 'citat', n)
            || case when cardinality(v_rattat)>0 then jsonb_build_object('rattat_354', to_jsonb(v_rattat)) else '{}'::jsonb end);
    if cardinality(v_rattat)>0 then
      perform zeus_baslinje_rattat_arende_354(p, new.id, v_rattat);
    end if;$b$);
  -- 354: rättningen syns också när svaret ändå nekas (spårbarhet).
  next_body := replace(next_body, $a$                    else '{}'::jsonb end);
  end;
  return null;$a$,
    $b$                    else '{}'::jsonb end
            || case when cardinality(v_rattat)>0 then jsonb_build_object('rattat_354', to_jsonb(v_rattat)) else '{}'::jsonb end);  -- 354
  end;
  return null;$b$);
  if md5(next_body) is distinct from '929f0f241eb1a8bb71ec89f63a714041' then
    raise exception 'zeus_spärr: 354: oväntad rapportgrind efter ändring (%)', md5(next_body);
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $grind354$;

-- ---------------------------------------------------------------- 3. 337:s ärende hos Claude, alla felen listade
create or replace function public.zeus_baslinjehinder_arende_337(p uuid)
returns boolean language plpgsql set search_path=public as $$
declare b zeus_agarbeslut; t agent_tasks; e agent_events; v_sig text; v_code text; v_reason text; v_omgang int;
  v_lista text; v_mall int; v_sparat text;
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
 v_mall:=substring(t.goal from ' omgång [0-9]{1,9} mall ([0-9]{1,9})')::int;
 -- 354: every reason, each through the actual fixed-reason whitelist; never model text/error/result.
 if e.event_type='projektanalys_nekad' then
   select string_agg(coalesce(nullif(zeus_projektanalys_nekad_orsak_319(p,v_omgang,v_code,x.v),''),
                              'Analysen avslutades med okänd felorsak.'), '; ' order by x.n)
     into v_lista
     from jsonb_array_elements_text(case when jsonb_typeof(e.data->'orsaker')='array' and jsonb_array_length(e.data->'orsaker')>0
                                         then e.data->'orsaker' else jsonb_build_array(coalesce(e.data->>'orsak','')) end)
          with ordinality x(v,n);
 end if;
 v_reason:=coalesce(nullif(left(v_lista,500),''),
   case when e.event_type='projektanalys_nekad' then 'Analysen avslutades med okänd felorsak.'
        else 'Analysen avslutades utan sparad rapport; teknisk felsökning krävs.' end);
 select 'Sparat i delrapporten (mall '||d.mall_version||'): '||array_to_string(d.sparade,', ')||'.' into v_sparat
   from zeus_projektanalys_delrapport d where d.project_id=p and d.mall_version=v_mall and cardinality(d.sparade)>0;
 v_lista:=left('Fel: '||coalesce(nullif(v_lista,''),v_reason)||coalesce(' '||v_sparat,''),4000);
 insert into zeus_baslinjehinder_arenden_337(project_id,agarsvar_id,task_id,event_id,ansvarig,kod,orsak,kallsignatur)
 values(p,b.id,t.id,e.id,'claude',v_code,v_reason,v_sig)
 on conflict(project_id) do update set
 agarsvar_id=excluded.agarsvar_id,task_id=excluded.task_id,event_id=excluded.event_id,kod=excluded.kod,orsak=excluded.orsak,
 ansvarig='claude',
 status=case when zeus_baslinjehinder_arenden_337.kallsignatur<>excluded.kallsignatur
 and zeus_baslinjehinder_arenden_337.task_id=excluded.task_id then 'redo_for_omprov' else 'oppen' end,
 uppdaterad_at=clock_timestamp()
 where (zeus_baslinjehinder_arenden_337.agarsvar_id,zeus_baslinjehinder_arenden_337.task_id,zeus_baslinjehinder_arenden_337.event_id,
 zeus_baslinjehinder_arenden_337.kod,zeus_baslinjehinder_arenden_337.orsak,
 zeus_baslinjehinder_arenden_337.status,zeus_baslinjehinder_arenden_337.ansvarig) is distinct from
 (excluded.agarsvar_id,excluded.task_id,excluded.event_id,excluded.kod,excluded.orsak,
 case when zeus_baslinjehinder_arenden_337.kallsignatur<>excluded.kallsignatur
 and zeus_baslinjehinder_arenden_337.task_id=excluded.task_id then 'redo_for_omprov' else 'oppen' end,'claude');
 -- One ordinary information case per blocked project, updated only when its evidence changes.
 update zeus_arende set task_id=t.id,beskrivning=v_lista,ansvarig='claude',uppdaterad_at=clock_timestamp(),
   nasta_atgard='Claude utreder felen. Tobias tidigare ja gäller; ingen ny ägarfråga. Ett nytt försök beställs en gång när mallen eller grinden har ändrats (354).'
 where kalla='baslinjehinder' and signatur='baslinjehinder337:'||p and status in ('oppen','pagar')
 and (task_id,beskrivning,ansvarig) is distinct from (t.id,v_lista,'claude');
 if not exists(select 1 from zeus_arende where kalla='baslinjehinder' and signatur='baslinjehinder337:'||p
               and status in ('oppen','pagar')) then
   perform zeus_arende_oppna(jsonb_build_object('klass','info','kalla','baslinjehinder',
     'signatur','baslinjehinder337:'||p,'ansvarig','claude','project_id',p,'task_id',t.id,
     'rubrik','Tekniskt baslinjehinder','beskrivning',v_lista,
     'nasta_atgard','Claude utreder felen. Tobias tidigare ja gäller; ingen ny ägarfråga. Ett nytt försök beställs en gång när mallen eller grinden har ändrats (354).'));
 end if;
 -- Keep the original signature until a genuinely new attempt: changed policy does not silently spend money.
 if exists(select 1 from zeus_baslinjehinder_arenden_337 where project_id=p and task_id<>t.id) then
 raise exception '337 issue update failed'; end if;
 update zeus_baslinjehinder_arenden_337 set kallsignatur=v_sig where project_id=p and status='oppen'
 and kallsignatur<>v_sig;
 update zeus_agarbeslut set status='inaktuell',resultat='Tidigare ja gäller; tekniskt ärende hos Claude (354). Ingen ny fråga.'
 where id in(select id from zeus_agarbeslut where project_id=p and status='vantar'
 and bunt like 'baslinjehinder270:'||p||':%' for update skip locked);
 return true;
end $$;
revoke all on function public.zeus_baslinjehinder_arende_337(uuid) from public,anon,authenticated,service_role;

-- ---------------------------------------------------------------- 4. ett nytt försök en gång per ja, på ägarens tidigare ja
create or replace function public.zeus_baslinje_omprov_354(p uuid)
returns text language plpgsql set search_path = public as $$
declare bp board_projects; q zeus_projekt_underlag_ko; h zeus_baslinjehinder_arenden_337; o zeus_baslinje_omprov_354;
  b zeus_agarbeslut; t agent_tasks; v_analys uuid;
begin
  select * into bp from board_projects where id = p for update;
  if bp.id is null then return null; end if;
  select * into q from zeus_projekt_underlag_ko where project_id = p for update;
  if q.project_id is null then return null; end if;
  select * into h from zeus_baslinjehinder_arenden_337 where project_id = p for update;

  -- Uppföljning av ett beställt försök.
  select * into o from zeus_baslinje_omprov_354 where project_id = p and status in ('bestalld', 'fastnat')
   order by bestalld_at desc limit 1 for update;
  if found then
    select a.id into v_analys from zeus_projektanalys a where a.project_id = p and a.skapad_at >= o.bestalld_at
     order by a.version desc limit 1;
    if v_analys is not null then
      update zeus_baslinje_omprov_354 set status = 'sparad', analys_id = v_analys, uppdaterad_at = clock_timestamp()
       where project_id = o.project_id and agarsvar_id = o.agarsvar_id and fore_task_id = o.fore_task_id;
      update zeus_arende set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
             utfall = 'En baslinjerapport har sparats; Proceed eller Adjust väntar på ägaren.'
       where kalla = 'baslinje_omprov' and signatur = 'baslinjeomprov354:' || p and status in ('oppen', 'pagar');
      return 'sparad';
    end if;
    select * into t from agent_tasks where goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
       and status in ('completed', 'failed', 'cancelled') and created_at >= o.bestalld_at
     order by coalesce(completed_at, created_at) desc, created_at desc, id desc limit 1;
    if found then
      update zeus_baslinje_omprov_354 set status = 'nekad', task_id = t.id, uppdaterad_at = clock_timestamp()
       where project_id = o.project_id and agarsvar_id = o.agarsvar_id and fore_task_id = o.fore_task_id;
      if not zeus_baslinjehinder_arende_337(p) then
        perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'baslinje_omprov',
          'signatur', 'baslinjeomprov354:' || p, 'ansvarig', 'claude', 'project_id', p, 'task_id', t.id,
          'rubrik', 'Nytt baslinjeförsök gav ingen rapport',
          'beskrivning', 'Försöket på ägarens tidigare ja avslutades utan sparad rapport och utan läsbar felorsak.',
          'nasta_atgard', 'Claude utreder försöket. Ingen ny ägarfråga.'));
      else
        update zeus_arende set status = 'lost', stangd_at = clock_timestamp(), uppdaterad_at = clock_timestamp(),
               utfall = 'Försöket kördes; felen står i ärendet om baslinjehindret.'
         where kalla = 'baslinje_omprov' and signatur = 'baslinjeomprov354:' || p and status in ('oppen', 'pagar');
      end if;
      return 'nekad';
    end if;
    if o.status = 'bestalld' and o.bestalld_at < clock_timestamp() - interval '12 hours' then
      update zeus_baslinje_omprov_354 set status = 'fastnat', uppdaterad_at = clock_timestamp()
       where project_id = o.project_id and agarsvar_id = o.agarsvar_id and fore_task_id = o.fore_task_id;
      perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'baslinje_omprov',
        'signatur', 'baslinjeomprov354:' || p, 'ansvarig', 'claude', 'project_id', p,
        'rubrik', 'Nytt baslinjeförsök har inte körts',
        'beskrivning', left(format('Ny baslinje beställd %s på ägarens tidigare ja; efter 12 timmar finns varken rapport eller avslutat analysuppdrag. Underlag: behovs %s, pågående omgång %s, hinder %s, felkod %s.',
                                   to_char(o.bestalld_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI "UTC"'), q.behovs,
                                   coalesce(q.pagaende_omgang::text, 'ingen'), coalesce(q.hinder, 'inget'), coalesce(q.code, 'ingen')), 4000),
        'nasta_atgard', 'Claude utreder varför underlaget eller analysen inte har körts. Ingen ny ägarfråga.'));
      return 'fastnat';
    end if;
    return 'vantar';
  end if;

  -- Ett nytt försök: bara ett ärende som väntar på omprov, med ägarens verkställda ja.
  if h.project_id is null or h.status <> 'redo_for_omprov' then return null; end if;
  if bp.status <> 'aktiv' or bp.phase in ('Pausat', 'Avvecklat') or zeus_projekt_pausar(p)
     or zeus_projekt_baslinje_godkand(p) or q.behovs or q.pagaende_omgang is not null then return null; end if;
  select * into b from zeus_agarbeslut where id = h.agarsvar_id and project_id = p
     and status = 'verkstalld' and svar = 'ja' and bunt like 'baslinjehinder270:' || p || ':%';
  if not found then return null; end if;
  if exists (select 1 from zeus_projektanalys a where a.project_id = p
             and (a.status in ('vantar_svar', 'godkand') or a.skapad_at >= coalesce(b.besvarad_at, b.verkstalld_at)))
     or exists (select 1 from agent_tasks x where x.goal like '[TEXTLÄGE] [PROJEKTANALYS ' || p || ']%'
                and x.status in ('pending', 'claimed', 'running', 'waiting_approval'))
     or exists (select 1 from zeus_baslinje_omprov_354 r where r.project_id = p and r.agarsvar_id = b.id) then
    return null;
  end if;
  insert into zeus_baslinje_omprov_354(project_id, agarsvar_id, fore_task_id, begaran)
  values (p, b.id, h.task_id, q.begaran + 1);
  -- Samma väg som zeus_projektanalys_igen (237), på ägarens tidigare ja i stället för en ny fråga.
  perform set_config('zeus.forstaelse_fn', '1', true);
  update zeus_projekt_underlag_ko set behovs = true, orsak = 'agaren', begaran = begaran + 1, retry_at = now(),
         uppdaterad_at = now()
   where project_id = p;
  perform set_config('zeus.forstaelse_fn', '', true);
  insert into agent_events(event_type, data) values ('baslinje_omprov_354', jsonb_build_object('project_id', p,
    'agarsvar_id', b.id, 'fore_task_id', h.task_id, 'begaran', q.begaran + 1));
  update zeus_arende set status = 'pagar', ansvarig = 'claude', uppdaterad_at = clock_timestamp(),
         forsok = forsok + case when status <> 'pagar' then 1 else 0 end,
         nasta_atgard = 'Ny baslinje beställd en gång på Tobias tidigare ja (354). Claude följer upp; ingen ny ägarfråga. Rapporten kräver Proceed.'
   where kalla = 'baslinjehinder' and signatur = 'baslinjehinder337:' || p and status in ('oppen', 'pagar');
  update zeus_agarbeslut set status = 'inaktuell', resultat = 'Tidigare ja gäller; ny baslinje beställd (354). Ingen ny fråga.'
   where id in (select x.id from zeus_agarbeslut x where x.project_id = p and x.status = 'vantar'
                and x.bunt like 'baslinjehinder270:' || p || ':%' for update skip locked);
  return 'bestalld';
end $$;
revoke all on function public.zeus_baslinje_omprov_354(uuid) from public, anon, authenticated, service_role;

create or replace function public.zeus_baslinje_omprov_svep_354()
returns integer language plpgsql set search_path = public as $$
declare r record; v text; n integer := 0;
begin
  for r in select x.project_id from (
             select project_id from zeus_baslinjehinder_arenden_337 where status = 'redo_for_omprov'
             union select project_id from zeus_baslinje_omprov_354 where status in ('bestalld', 'fastnat')) x
           join board_projects bp on bp.id = x.project_id order by bp.created_at, x.project_id loop
    begin
      v := zeus_baslinje_omprov_354(r.project_id);
      if v in ('bestalld', 'sparad', 'nekad', 'fastnat') then n := n + 1; end if;
    exception when others then
      insert into agent_events(event_type, data) values ('baslinje_omprov_354_fel',
        jsonb_build_object('project_id', r.project_id, 'kod', sqlstate, 'fel', 'Omprovet kunde inte köras.'));
      begin
        perform zeus_arende_oppna(jsonb_build_object('klass', 'info', 'kalla', 'baslinje_omprov',
          'signatur', 'baslinjeomprov354:' || r.project_id, 'ansvarig', 'claude', 'project_id', r.project_id,
          'rubrik', 'Nytt baslinjeförsök kunde inte köras',
          'beskrivning', 'Omprovet avbröts med felkod ' || sqlstate || '. Ingen ny ägarfråga.',
          'nasta_atgard', 'Claude utreder felet.'));
      exception when others then null;
      end;
    end;
  end loop;
  return n;
end $$;
revoke all on function public.zeus_baslinje_omprov_svep_354() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- 5. stoppvaktens svep kör omprovet
create or replace function public.zeus_baslinjehinder_svep_270()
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
  -- 354: efter frågorna (som uppdaterar 337:s ärenden) följer omprovet; ett fel blir ett ärende, aldrig tystnad.
  begin
    perform zeus_baslinje_omprov_svep_354();
  exception when others then
    insert into agent_events(event_type,data) values('baslinje_omprov_354_fel',
      jsonb_build_object('kod',sqlstate,'fel','Omprovssvepet avbröts; övrig stoppvakt fortsätter.'));
    begin
      perform zeus_arende_oppna(jsonb_build_object('klass','info','kalla','baslinje_omprov',
        'signatur','baslinjeomprov354:svep','ansvarig','claude','rubrik','Omprovssvepet avbröts',
        'beskrivning','Omprovssvepet avbröts med felkod '||sqlstate||'.','nasta_atgard','Claude utreder felet.'));
    exception when others then null;
    end;
  end;
end $$;
revoke all on function public.zeus_baslinjehinder_svep_270() from public, anon, authenticated, service_role;

-- ---------------------------------------------------------------- 6. projektläget och 337:s självtest säger Claude
do $lage354$
declare
  fn regprocedure := 'public.zeus_projektens_lage()'::regprocedure;
  body text;
  next_body text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  if md5(body) = '6b312a0e61439674674205b63b9d9475' then return; end if;
  next_body := replace(body, $a$      v_nasta := 'Tekniskt ärende hos Codex';
      v_varfor := 'Ditt ja gav ingen sparad baslinje. Codex behöver hantera det tekniska hindret.';$a$,
    $b$      v_nasta := 'Tekniskt ärende hos Claude';
      v_varfor := 'Ditt ja gäller. Försöket gav ingen sparad baslinje; Claude hanterar det tekniska hindret.';$b$);
  if md5(next_body) is distinct from '6b312a0e61439674674205b63b9d9475' then
    raise exception 'zeus_spärr: 354: oväntat projektläge efter ändring (%)', md5(next_body);
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $lage354$;

do $self337$
declare
  fn regprocedure := 'public.zeus_selftest_baslinjehinder_337()'::regprocedure;
  body text;
  next_body text;
begin
  select prosrc into strict body from pg_proc where oid = fn;
  if md5(body) = '9af7989f6cae6307e4a852b28b0b2ee4' then return; end if;
  next_body := replace(body, $a$and status='oppen' and ansvarig='codex' and antal=1)=1$a$,
                             $b$and status='oppen' and ansvarig='claude' and antal=1)=1$b$);
  if md5(next_body) is distinct from '9af7989f6cae6307e4a852b28b0b2ee4' then
    raise exception 'zeus_spärr: 354: oväntat självtest 337 efter ändring (%)', md5(next_body);
  end if;
  execute replace(pg_get_functiondef(fn), body, next_body);
end $self337$;

-- ---------------------------------------------------------------- självtest (rullas tillbaka)
create or replace function public.zeus_selftest_baslinje_omprov_354()
returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public as $self354$
declare
  ws uuid; p uuid; p2 uuid; t uuid; t2 uuid; q uuid; a uuid; r jsonb; f jsonb; g jsonb; j jsonb;
  ok1 boolean; ok2 boolean; ok3 boolean; ok4 boolean; ok5 boolean; ok6 boolean; ok7 boolean; ok8 boolean;
  d2 text; d3 text; d5 text; d6 text; d7 text; v text;
begin
  begin
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.moln_dispatch_av', '1', true);
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'exekverare.molnet');
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    select id into strict ws from zeus_workspaces where slug = 'projekt';

    -- 1. Ägarsteget: icke-numeriska kraver tas bort när ägarberoendet står i vantar_pa; byggsteg rörs aldrig.
    g := jsonb_build_array(
      jsonb_build_object('nr', 1, 'typ', 'bygg', 'klass', 'B', 'arbetsform', 'agarbeslut', 'kraver', '["agarsvar"]'::jsonb, 'vantar_pa', '[1]'::jsonb),
      jsonb_build_object('nr', 2, 'typ', 'agare', 'klass', 'B', 'arbetsform', 'agarbeslut', 'kraver', '[1, "agarsvar"]'::jsonb, 'vantar_pa', '[1,2]'::jsonb),
      jsonb_build_object('nr', 3, 'typ', 'agare', 'klass', 'B', 'arbetsform', 'agarbeslut', 'kraver', '["agarsvar"]'::jsonb, 'vantar_pa', '[]'::jsonb));
    ok1 := zeus_gap_agarsteg_354(g) -> 0 = g -> 0 and zeus_gap_agarsteg_354(g) #> '{1,kraver}' = '[1]'::jsonb
       and zeus_gap_agarsteg_354(g) -> 2 = g -> 2 and cardinality(zeus_gap_agarsteg_rattningar_354(g)) = 1
       and (zeus_gap_agarsteg_rattningar_354(g))[1] like 'steg 2: %' and strpos((zeus_gap_agarsteg_rattningar_354(g))[1], 'agarsvar') = 0
       and zeus_gap_agarsteg_354('[]'::jsonb) = '[]'::jsonb and zeus_gap_agarsteg_354('null'::jsonb) = 'null'::jsonb;

    -- 2. Den verkliga rapportgrinden sparar det korta underlaget med Minglemönstret (ägarsteg med kraver ["agarsvar"]),
    --    listar rättningen, öppnar ett ärende hos Claude och ställer bara 237:s Proceed/Adjust-fråga.
    insert into board_projects(name, thesis, status, workspace_id) values ('ZK354 ' || gen_random_uuid(), 'Endast återrullad fixtur', 'aktiv', ws)
      returning id into p;
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_forstaelse(project_id, kalla) values (p, 'svep') on conflict do nothing;
    insert into zeus_projekt_underlag_ko(project_id, behovs, omgang, retry_at) values (p, false, 1, now() + interval '1 day')
      on conflict (project_id) do update set behovs = false, omgang = 1, retry_at = now() + interval '1 day';
    insert into zeus_projekt_utdrag(project_id, omgang, kalla, sokvag, sha, text, last) values
      (p, 1, 'repo', 'README.md', repeat('a', 40), 'Projektet har en fungerande lokal testsvit. Kund och intäktsmodell är inte beslutade.', true),
      (p, 1, 'struktur', '(struktur)', null, E'README.md\ntests/smoke.py', true);
    perform set_config('zeus.forstaelse_fn', '', true);
    r := jsonb_build_object('format', 'kort_v1', 'projektets_namn', 'ZK354', 'nulage', jsonb_build_object('finns', jsonb_build_array(
      jsonb_build_object('text', 'Lokala tester finns.', 'kallor', jsonb_build_array(jsonb_build_object('sokvag', 'README.md', 'citat', 'Projektet har en fungerande lokal testsvit.'))))),
      'action_plan', jsonb_build_array(jsonb_build_object('nr', 1, 'text', 'Verifiera testsviten; klart när utfallet är dokumenterat.')),
      'oppna_fragor', jsonb_build_array('Vem är kunden?', 'Hur ska projektet tjäna pengar?'),
      'agarens_avsikt', (select jsonb_object_agg(nyckel, 'okänt – fråga ägaren') from zeus_avsikt_nycklar()));
    f := jsonb_build_object('format', 'kort_v1', 'malkund', 'okänt – fråga ägaren', 'intaktsmodell', jsonb_build_object(
      'vem_betalar', 'okänt – fråga ägaren', 'for_vad', 'okänt – fråga ägaren', 'pris_ungefar', 'okänt – fråga ägaren'),
      'intakt_3m_sek', null, 'intakt_12m_sek', null, 'aldrig', jsonb_build_array('Inga externa effekter utan godkännande.'), 'karaktar', 'Kompletteras av ägaren.');
    g := jsonb_build_array(
      jsonb_build_object('nr', 1, 'steg', 'Inventera befintliga tester', 'utfall', 'Testläget dokumenterat', 'flyttar', 'validering', 'typ', 'bygg', 'klass', 'A', 'arbetsform', 'isolerad', 'kraver', '[]'::jsonb, 'avsikt', '[]'::jsonb, 'vantar_pa', '[]'::jsonb),
      jsonb_build_object('nr', 2, 'steg', 'Ägaren fastställer kund och pris', 'utfall', 'Avsikten är ifylld', 'flyttar', 'intakt', 'typ', 'agare', 'klass', 'B', 'arbetsform', 'agarbeslut', 'kraver', '["agarsvar"]'::jsonb, 'avsikt', '["intaktsmodell"]'::jsonb, 'vantar_pa', '[1,2]'::jsonb));
    -- 3. Ett annat fel nekas som förut och alla fel listas; inget sparas (före det godkända försöket).
    t2 := zeus_projektanalys_begar(p, null);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'completed', completed_at = now(),
           result = '```json' || jsonb_build_object('rapport', jsonb_set(r, '{action_plan}', '[]'), 'framtid', f - 'intakt_3m_sek', 'gap', g)::text || '```'
     where id = t2;
    perform set_config('zeus.uppdrag_fn', '', true);
    select left(coalesce((select data::text from agent_events where task_id = t2 and event_type = 'projektanalys_nekad' limit 1), 'inget'), 400) into d3;
    ok3 := not exists (select 1 from zeus_projektanalys where task_id = t2)
       and exists (select 1 from agent_events e where e.task_id = t2 and e.event_type = 'projektanalys_nekad'
                   and jsonb_array_length(e.data -> 'orsaker') = 2);

    -- 2 (forts.). Minglemönstret på ett nytt uppdrag.
    t := zeus_projektanalys_begar(p, null);
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks set status = 'completed', completed_at = now(),
           result = '```json' || jsonb_build_object('rapport', r, 'framtid', f, 'gap', g)::text || '```' where id = t;
    perform set_config('zeus.uppdrag_fn', '', true);
    select id into a from zeus_projektanalys where task_id = t;
    select left(string_agg(coalesce(data ->> 'orsak', '') || coalesce(data ->> 'orsaker', ''), ' | '), 400) into d2
      from agent_events where task_id = t and event_type = 'projektanalys_nekad';
    ok2 := a is not null
       and exists (select 1 from zeus_projektanalys x where x.id = a and x.status = 'vantar_svar' and x.gap #> '{1,kraver}' = '[]'::jsonb
                   and x.gap #> '{1,vantar_pa}' = '[1,2]'::jsonb)
       and exists (select 1 from agent_events e where e.task_id = t and e.event_type = 'projektanalys_sparad'
                   and jsonb_array_length(e.data -> 'rattat_354') = 1)
       and exists (select 1 from zeus_arende z where z.project_id = p and z.kalla = 'baslinje_rattning' and z.ansvarig = 'claude'
                   and z.status = 'oppen' and z.task_id = t)
       and exists (select 1 from zeus_projektanalys x join zeus_agarbeslut b on b.id = x.agarbeslut_id
                   where x.id = a and b.status = 'vantar' and b.bunt = 'baslinje')
       and not zeus_projekt_baslinje_godkand(p)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = p and b.bunt like 'baslinjehinder270:%');

    -- 4. Omprovet: ett tidigare verkställt ja och ett nekat försök, sedan ändrad mall eller grind (redo_for_omprov).
    insert into board_projects(name, thesis, status, workspace_id) values ('Självtest354 ' || gen_random_uuid(), 'Endast återrullad fixtur', 'aktiv', ws)
      returning id into p2;
    perform set_config('zeus.forstaelse_fn', '1', true);
    insert into zeus_projekt_forstaelse(project_id, kalla) values (p2, 'migration');
    insert into zeus_projekt_underlag_ko(project_id, behovs, omgang, begaran) values (p2, false, 1, 1);
    insert into agent_tasks(goal, workspace_id, status)
      values ('[TEXTLÄGE] [PROJEKTANALYS ' || p2 || '] omgång 1 mall 3 Självtest354', ws, 'cancelled') returning id into t;
    perform set_config('zeus.forstaelse_fn', '', true);
    q := zeus_baslinjehinder_fraga_270(p2);
    perform set_config('zeus.svar_backfill', '1', true);
    update zeus_agarbeslut set status = 'verkstalld', svar = 'ja', besvarad_at = now() - interval '1 second',
           verkstalld_at = now() - interval '1 second' where id = q;
    perform set_config('zeus.svar_backfill', '', true);
    perform zeus_baslinjehinder_fraga_270(p2);
    ok4 := q is not null
       and exists (select 1 from zeus_baslinjehinder_arenden_337 h where h.project_id = p2 and h.status = 'oppen' and h.ansvarig = 'claude')
       and exists (select 1 from zeus_arende z where z.project_id = p2 and z.kalla = 'baslinjehinder' and z.ansvarig = 'claude'
                   and z.status = 'oppen')
       and zeus_baslinje_omprov_354(p2) is null
       and (select not behovs and begaran = 1 from zeus_projekt_underlag_ko where project_id = p2);
    update zeus_baslinjehinder_arenden_337 set status = 'redo_for_omprov' where project_id = p2;
    v := zeus_baslinje_omprov_354(p2);
    select v || ' ' || coalesce((select behovs || '/' || begaran from zeus_projekt_underlag_ko where project_id = p2), '?') into d5;
    ok5 := v = 'bestalld'
       and (select behovs and begaran = 2 and orsak = 'agaren' from zeus_projekt_underlag_ko where project_id = p2)
       and exists (select 1 from zeus_baslinje_omprov_354 o where o.project_id = p2 and o.status = 'bestalld' and o.agarsvar_id = q
                   and o.fore_task_id = t and o.begaran = 2)
       and exists (select 1 from zeus_arende z where z.project_id = p2 and z.kalla = 'baslinjehinder' and z.status = 'pagar'
                   and z.ansvarig = 'claude')
       and zeus_baslinje_omprov_354(p2) = 'vantar'
       and (select begaran = 2 from zeus_projekt_underlag_ko where project_id = p2)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = p2 and b.status = 'vantar')
       and not zeus_projekt_baslinje_godkand(p2);

    -- 5. Försöket nekas: ärendet hos Claude med alla felen, ingen ny fråga och inget tredje försök.
    perform set_config('zeus.forstaelse_fn', '1', true);
    update zeus_projekt_underlag_ko set behovs = false, omgang = 2 where project_id = p2;
    insert into agent_tasks(goal, workspace_id, status, created_at, completed_at)
      values ('[TEXTLÄGE] [PROJEKTANALYS ' || p2 || '] omgång 2 mall 5 Självtest354', ws, 'completed', clock_timestamp(), clock_timestamp())
      returning id into t2;
    perform set_config('zeus.forstaelse_fn', '', true);
    insert into agent_events(task_id, event_type, data, created_at) values (t2, 'projektanalys_nekad', jsonb_build_object('project_id', p2,
      'kod', 'P0001', 'orsak', 'zeus_spärr: ett steg får bara kräva tidigare steg', 'format', 'kort_v1', 'omgang', 2, 'mall', 5,
      'orsaker', jsonb_build_array('zeus_spärr: ett steg får bara kräva tidigare steg', 'zeus_spärr: okänd avsiktsnyckel i startsteget', 'privat354 modelltext')),
      clock_timestamp());
    perform zeus_baslinjehinder_fraga_270(p2);
    v := zeus_baslinje_omprov_354(p2);
    select v || ' ' || coalesce((select beskrivning from zeus_arende z where z.project_id = p2 and z.kalla = 'baslinjehinder'
                                 and z.status in ('oppen', 'pagar')), '?') into d6;
    ok6 := v = 'nekad'
       and exists (select 1 from zeus_baslinje_omprov_354 o where o.project_id = p2 and o.status = 'nekad' and o.task_id = t2)
       and exists (select 1 from zeus_baslinjehinder_arenden_337 h where h.project_id = p2 and h.task_id = t2 and h.status = 'oppen'
                   and h.ansvarig = 'claude')
       and exists (select 1 from zeus_arende z where z.project_id = p2 and z.kalla = 'baslinjehinder' and z.status in ('oppen', 'pagar')
                   and z.ansvarig = 'claude' and z.task_id = t2
                   and strpos(z.beskrivning, 'ett steg får bara kräva tidigare steg') > 0
                   and strpos(z.beskrivning, 'okänd avsiktsnyckel') > 0 and strpos(z.beskrivning, 'privat354') = 0)
       and zeus_baslinje_omprov_354(p2) is null
       and (select not behovs and begaran = 2 from zeus_projekt_underlag_ko where project_id = p2)
       and not exists (select 1 from zeus_agarbeslut b where b.project_id = p2 and b.status = 'vantar');
    perform zeus_baslinjehinder_fraga_270(p2);
    -- En andra ändring av mall eller grind ger inget nytt försök på samma ja.
    update zeus_baslinjehinder_arenden_337 set status = 'redo_for_omprov' where project_id = p2;
    ok6 := ok6 and zeus_baslinje_omprov_354(p2) is null
       and (select not behovs and begaran = 2 from zeus_projekt_underlag_ko where project_id = p2)
       and (select count(*) from zeus_agarbeslut b where b.project_id = p2 and b.bunt like 'baslinjehinder270:%') = 1;

    -- 6. Ett nytt försök som inte har körts efter 12 timmar blir ett ärende hos Claude, aldrig tystnad.
    update zeus_baslinjehinder_arenden_337 set status = 'redo_for_omprov', task_id = t where project_id = p2;
    delete from zeus_baslinje_omprov_354 where project_id = p2;
    update agent_tasks set created_at = created_at - interval '2 days' where id in (t, t2);
    v := coalesce(zeus_baslinje_omprov_354(p2), 'null');
    update zeus_baslinje_omprov_354 set bestalld_at = clock_timestamp() - interval '13 hours' where project_id = p2;
    d7 := v || '/' || coalesce(zeus_baslinje_omprov_354(p2), 'null');
    d7 := d7 || '/' || coalesce(zeus_baslinje_omprov_354(p2), 'null');
    ok7 := d7 = 'bestalld/fastnat/vantar'
       and exists (select 1 from zeus_arende z where z.project_id = p2 and z.kalla = 'baslinje_omprov' and z.ansvarig = 'claude'
                   and z.status = 'oppen')
       and (select count(*) from zeus_arende z where z.project_id = p2 and z.kalla = 'baslinje_omprov') = 1;

    -- 7. Rättigheter: inget nytt för API-rollerna; tabellen bara för ägaren att läsa.
    ok8 := not has_function_privilege('authenticated', 'public.zeus_baslinje_omprov_354(uuid)', 'execute')
       and not has_function_privilege('service_role', 'public.zeus_baslinje_omprov_svep_354()', 'execute')
       and not has_function_privilege('anon', 'public.zeus_gap_agarsteg_354(jsonb)', 'execute')
       and not has_table_privilege('service_role', 'public.zeus_baslinje_omprov_354', 'insert')
       and not has_table_privilege('anon', 'public.zeus_baslinje_omprov_354', 'select');
    raise exception using errcode = 'Z0354', message = 'rollback_selftest354';
  exception when sqlstate 'Z0354' then
    if sqlerrm <> 'rollback_selftest354' then raise; end if;
  end;
  return query select '354: ägarsteget rättas, byggsteg rörs inte', coalesce(ok1, false), null::text
    union all select '354: Minglemönstret sparas med rättningen listad, ärende hos Claude och bara Proceed-frågan', coalesce(ok2, false), d2
    union all select '354: andra fel nekas och listas som förut', coalesce(ok3, false), d3
    union all select '354: inget omprov utan ändrad mall eller grind; ärendet hos Claude', coalesce(ok4, false), null::text
    union all select '354: tidigare ja ger ett nytt försök en gång, ingen ny fråga', coalesce(ok5, false), d5
    union all select '354: nekat försök ger ärende hos Claude med alla felen, inget tredje försök', coalesce(ok6, false), d6
    union all select '354: försök som inte körs blir ärende efter 12 timmar', coalesce(ok7, false), d7
    union all select '354: rättigheter och återrullade fixturer', coalesce(ok8, false)
                and not exists (select 1 from board_projects where id in (p, p2)), null::text;
end $self354$;
revoke all on function public.zeus_selftest_baslinje_omprov_354() from public, anon, authenticated, service_role;
