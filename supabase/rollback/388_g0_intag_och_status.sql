-- Återställ 388: zeus_ide_underlag_skicka(text,text) får tillbaka 385:s definition ordagrant, anropet med begärande-ID,
-- kolumnen begaran_id, triggern på leveranskvittona och 388:s hjälpfunktioner tas bort, zeus_steg_auto_max() blir 357:s
-- (1), 357:s tre självtester och 262:s zeus_beteende_fas_fast får tillbaka sin text (exakta textersättningar baklänges). Underlag, idéer, kvitton och
-- projektbyggen bevaras: ett projektbygge som 388 har satt till klar står kvar som klart, och ett projekt som Zeus höjt
-- till Bygge ångras med zeus_sjalvandring_angra. Begärande-ID:n i kolumnen begaran_id försvinner med kolumnen.
-- Inget annat objekt ändras. Återställ 388 före 385.
do $kontroll$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_ide_underlag_skicka(text,text)', '59bc1c207cb703a481148d163925cdaa'),
      ('public.zeus_steg_auto_max()', '101ae94b5c6da3fa9122a65a0470e525'),
      ('public.zeus_selftest_nasta_steg_230()', '941d49cacae9f1c89c01ddeda4b28f6a'),
      ('public.zeus_selftest_beteende_262()', '7e4298251107c0658dfd6fd57416df7d'),
      ('public.zeus_selftest_fasgrind_357()', 'c5cd8ec892a5e406af0afa7065facf4e'),
      ('public.zeus_beteende_fas_fast(uuid[],timestamptz)', '38dcdff87c9688eeeb1a36b1d5cf022c')) x(fn, efter) loop
    if (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.fn)) is distinct from r.efter then
      raise exception '388 rollback: okänd källa för %', r.fn;
    end if;
  end loop;
  if to_regprocedure('public.zeus_selftest_g0_388()') is null
     or to_regprocedure('public.zeus_ide_underlag_skicka(text,text,uuid)') is null then
    raise exception '388 rollback: 388 är inte installerad';
  end if;
end
$kontroll$;

-- 357:s självtester och 262:s fas_fast tillbaka (388:s text byts mot 357:s; md5(prosrc) prövas före och efter).
do $ater388$
declare
  r record;
  v_def text;
  v_agare oid;
  v_acl text;
  v_sec boolean;
  v_vol "char";
  v_cfg text[];
  i int;
  n int;
begin
  for r in select * from (values
    ('public.zeus_selftest_nasta_steg_230()', '941d49cacae9f1c89c01ddeda4b28f6a', 'dc71c8c17eac7c07079d1cdc8abda690',
     array[$n$      -- 388 (Tobias 2026-11-27, "Zeus sköter steget till bygge."): Validering -> Bygge höjer Zeus själv. Både via svepet
      -- med tom jwt och som service_role blir fasen Bygge, loggad i zeus_sjalvandring, utan fråga i beslutskön.$n$, $n$        if (select phase from board_projects where id = q) <> 'Bygge'
           or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and fran = 'Validering' and till = 'Bygge') then
          msg := 'Zeus höjde inte Validering -> Bygge själv (388) ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif exists (select 1 from zeus_agarbeslut where project_id = q) or exists (select 1 from zeus_steg_begaran where project_id = q) then
          msg := 'Validering -> Bygge frågade ägaren (388) ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end;$n$, $n$    test := '5. fasgrinden: Idé till Validering sker själv, loggas och kan ångras; Validering till Bygge sker själv (388) och Lansering ger en fråga, Lansering igen först efter sju dagar';$n$],
     array[$g$      -- 357 (Tobias 2026-11-25, "Zeus höjer till Validering"): Validering -> Bygge kräver ägarens ja. Både via svepet med tom
      -- jwt och som service_role blir steget en fråga i beslutskön, och fasen står kvar i Validering.$g$, $g$        if (select phase from board_projects where id = q) <> 'Validering'
           or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and till = 'Bygge') then
          msg := 'Validering -> Bygge skedde utan ägarens ja ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end
                 || ': ' || (select phase from board_projects where id = q);
        elsif not exists (select 1 from zeus_agarbeslut a join zeus_steg_begaran s on s.agarbeslut_id = a.id
                           where s.project_id = q and s.till_steg = 2 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
          msg := 'Validering -> Bygge gav ingen fråga ' || case when i = 1 then 'via svepet med tom jwt' else 'som service_role' end;$g$, $g$    test := '5. fasgrinden: Idé till Validering sker själv, loggas och kan ångras; Validering till Bygge (357) och Lansering ger en fråga, Lansering igen först efter sju dagar';$g$]),
    ('public.zeus_selftest_beteende_262()', '7e4298251107c0658dfd6fd57416df7d', '50dfc26ad3aa41f68f3867770dd4714f',
     array[$n$    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga, och 357 tog bort kraven på plan och efterfrågebevis:
    --    projektet utan plan höjs också. Validering -> Bygge höjer Zeus själv, loggat och utan fråga (388, Tobias
    --    2026-11-27: "Zeus sköter steget till bygge.").$n$, $n$        if zeus_steg_auto_max() <> 2 then
          msg2 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
        elsif r ->> 'status' <> 'hojd' or (select phase from board_projects where id = p) <> 'Bygge' then
          msg2 := 'Zeus höjde inte Validering -> Bygge själv (388): ' || r::text;
        elsif not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Validering' and till = 'Bygge') then
          msg2 := 'Bygge loggades inte som Zeus självändring (388)';
        elsif exists (select 1 from zeus_agarbeslut where project_id = p and fragat_av = 'fasgrind')
              or exists (select 1 from zeus_steg_begaran where project_id = p) then
          msg2 := 'Validering -> Bygge frågade ägaren (388)';
        end if;$n$, $n$      if zeus_steg_auto_max() <> 2 then  -- 388: Tobias 2026-11-27
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';$n$, $n$  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge höjer Zeus själv, loggat och utan fråga (388)';$n$],
     array[$g$    -- 5. Svepet höjer Idé -> Validering av sig själv, loggat och utan fråga, och 357 tog bort kraven på plan och efterfrågebevis:
    --    projektet utan plan höjs också. Validering -> Bygge är en fråga till ägaren (357, Tobias 2026-11-25) och höjs efter
    --    ja utan efterfrågebevis.$g$, $g$        if zeus_steg_auto_max() <> 1 then
          msg2 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
        elsif r ->> 'status' <> 'fraga' or (select phase from board_projects where id = p) <> 'Validering' then
          msg2 := 'Validering -> Bygge blev ingen fråga till ägaren (357): ' || r::text;
        elsif exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and till = 'Bygge') then
          msg2 := 'Bygge loggades som ett automatiskt fassteg';
        else
          perform set_config('request.jwt.claims', owner_claims, true);
          perform zeus_agarbeslut_svara((r ->> 'beslut_id')::uuid, 'ja', null);
          r := zeus_steg_verkstall((r ->> 'begaran_id')::uuid);
          perform set_config('request.jwt.claims', '', true);
          if r ->> 'status' <> 'verkstalld' or (select phase from board_projects where id = p) <> 'Bygge' then
            msg2 := 'ägarens ja höjde inte Validering -> Bygge utan efterfrågebevis (357): ' || r::text;
          end if;
        end if;$g$, $g$      if zeus_steg_auto_max() <> 1 then  -- 357: Tobias 2026-11-25
        msg3 := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';$g$, $g$  test := '5. svepet höjer Idé -> Validering av sig själv (loggat, utan fråga); Validering -> Bygge är en fråga och höjs efter ägarens ja utan efterfrågebevis (357)';$g$]),
    ('public.zeus_selftest_fasgrind_357()', 'c5cd8ec892a5e406af0afa7065facf4e', 'b85b98d47c80000bbd2a6b5cfd6b4eaf',
     array[$n$  -- 8. Zeus höjer själv Idé -> Validering och Validering -> Bygge (388, Tobias 2026-11-27: "Zeus sköter steget till bygge.",
  --    som ersätter valet 2026-11-25): svepet höjer båda stegen loggat och utan fråga; Lansering höjs aldrig av svepet.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 idé', 'Prov för steghöjningen.', 'aktiv', 'Idé')
      returning id into p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 validering', 'Prov för steghöjningen.', 'aktiv', 'Validering')
      returning id into q;
    if zeus_steg_auto_max() <> 2 then
      msg := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 2 (Bygge)';
    end if;
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering'
         or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Idé' and till = 'Validering') then
        msg := 'svepet höjde inte Idé -> Validering av sig själv: ' || (select phase from board_projects where id = p);
      elsif (select phase from board_projects where id = q) <> 'Bygge'
            or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q and fran = 'Validering' and till = 'Bygge') then
        msg := 'svepet höjde inte Validering -> Bygge av sig själv (388): ' || (select phase from board_projects where id = q);
      elsif exists (select 1 from zeus_agarbeslut where project_id in (p, q))
            or exists (select 1 from zeus_steg_begaran where project_id in (p, q)) then
        msg := 'ett automatiskt steg frågade ägaren';
      end if;
    end if;
    -- Ett andra svep: projektet som nyss blev Validering höjs till Bygge; projektet i Bygge går inte vidare (grinden till
    -- Lansering kräver en klar byggplan, och Lansering är alltid en fråga).
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Bygge' then
        msg := 'andra svepet höjde inte Validering -> Bygge: ' || (select phase from board_projects where id = p);
      elsif (select phase from board_projects where id = q) <> 'Bygge'
            or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id in (p, q) and till = 'Lansering') then
        msg := 'svepet höjde Bygge -> Lansering';
      elsif exists (select 1 from zeus_agarbeslut where project_id in (p, q))
            or exists (select 1 from zeus_steg_begaran where project_id in (p, q)) then
        msg := 'svepet frågade ägaren om ett steg till Bygge';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. svepet höjer Idé -> Validering och Validering -> Bygge av sig själv, loggat och utan fråga (388, ägarbeslut 2026-11-27); Lansering höjs inte av svepet';$n$],
     array[$g$  -- 8. Zeus höjer själv bara Idé -> Validering (Tobias 2026-11-25, "Zeus höjer till Validering"): svepet höjer Idé -> Validering
  --    (loggat, utan fråga) men inte Validering -> Bygge; Bygge blir en fråga i beslutskön och höjs först efter ägarens ja.
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 idé', 'Prov för steghöjningen.', 'aktiv', 'Idé')
      returning id into p;
    insert into board_projects (name, thesis, status, phase) values ('Självtest 357 validering', 'Prov för steghöjningen.', 'aktiv', 'Validering')
      returning id into q;
    if zeus_steg_auto_max() <> 1 then
      msg := 'zeus_steg_auto_max är ' || zeus_steg_auto_max() || ', inte 1 (Validering)';
    end if;
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering'
         or not exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = p and fran = 'Idé' and till = 'Validering') then
        msg := 'svepet höjde inte Idé -> Validering av sig själv: ' || (select phase from board_projects where id = p);
      elsif exists (select 1 from zeus_agarbeslut where project_id = p) then
        msg := 'Idé -> Validering frågade ägaren';
      elsif (select phase from board_projects where id = q) <> 'Validering'
            or exists (select 1 from zeus_sjalvandring where vad = 'fas' and project_id = q) then
        msg := 'svepet höjde Validering -> Bygge utan ägarens ja: ' || (select phase from board_projects where id = q);
      elsif not exists (select 1 from zeus_steg_begaran s join zeus_agarbeslut a on a.id = s.agarbeslut_id
                          where s.project_id = q and s.till_steg = 2 and a.status = 'vantar' and a.fragat_av = 'fasgrind') then
        msg := 'Validering -> Bygge blev ingen fråga i beslutskön';
      end if;
    end if;
    -- Ett andra svep: projektet som nyss blev Validering höjs inte vidare, och frågan om Bygge ställs inte två gånger.
    if msg is null then
      perform zeus_fasgrind_svep();
      if (select phase from board_projects where id = p) <> 'Validering' then
        msg := 'andra svepet höjde Validering -> Bygge';
      elsif (select count(*) from zeus_steg_begaran where project_id = q) <> 1 then
        msg := 'frågan om Bygge ställdes två gånger';
      end if;
    end if;
    -- Efter ägarens ja och Höj steget: Bygge.
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      select s.id, s.agarbeslut_id into beg, bes from zeus_steg_begaran s where s.project_id = q;
      perform zeus_agarbeslut_svara(bes, 'ja', null);
      r := zeus_steg_verkstall(beg);
      if r ->> 'status' <> 'verkstalld' or (select phase from board_projects where id = q) <> 'Bygge' then
        msg := 'ägarens ja höjde inte Validering -> Bygge: ' || r::text;
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := '8. svepet höjer Idé -> Validering av sig själv men inte Validering -> Bygge; Bygge blir en fråga och höjs efter ägarens ja (zeus_steg_auto_max = 1)';$g$]),
    ('public.zeus_beteende_fas_fast(uuid[],timestamptz)', '38dcdff87c9688eeeb1a36b1d5cf022c', 'a105eaa4a0fe6a706a5935e507471cfa',
     array[$n$             and not zeus_ar_egen_cell(bp.id) and not zeus_projekt_pausar(bp.id)
             -- 388: bara ett projekt vars grind är grön och som inte väntar på ägaren (öppen begäran) står still av ett fel i
             -- Zeus; ett rött krav (till exempel rökprovets sandlåda) eller en obesvarad fråga är inget incidentärende.
             and coalesce((select c.grind_gron and coalesce(c.begaran_status, '') not in ('vantar', 'ja')
                             from zeus_cell_styrning c where c.project_id = bp.id), false)$n$],
     array[$g$             and not zeus_ar_egen_cell(bp.id) and not zeus_projekt_pausar(bp.id)$g$])
  ) x(sig, fore, efter, gammal, ny) loop
    v_def := pg_get_functiondef(to_regprocedure(r.sig));
    for i in 1 .. cardinality(r.gammal) loop
      n := (length(v_def) - length(replace(v_def, r.gammal[i], ''))) / length(r.gammal[i]);
      if n <> 1 then
        raise exception '388 rollback: text % att ersätta finns % gånger i %', i, n, r.sig;
      end if;
      v_def := replace(v_def, r.gammal[i], r.ny[i]);
    end loop;
    select p.proowner, coalesce(p.proacl::text, ''), p.prosecdef, p.provolatile, p.proconfig
      into v_agare, v_acl, v_sec, v_vol, v_cfg from pg_proc p where p.oid = to_regprocedure(r.sig);
    execute v_def;
    if (select md5(prosrc) from pg_proc where oid = to_regprocedure(r.sig)) is distinct from r.efter then
      raise exception '388 rollback: % fick inte 357:s källa', r.sig;
    end if;
    if exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.sig)
                 and (p.proowner <> v_agare or coalesce(p.proacl::text, '') <> v_acl or p.prosecdef <> v_sec
                      or p.provolatile <> v_vol or p.proconfig is distinct from v_cfg)) then
      raise exception '388 rollback: % ändrade ägare, rättigheter, säkerhet, volatilitet eller search_path', r.sig;
    end if;
  end loop;
end
$ater388$;

-- 357:s värde (rättigheterna behålls av create or replace).
create or replace function zeus_steg_auto_max()
returns int language sql immutable set search_path = '' as $$ select 1 $$;

drop trigger zeus_projektbygge_klar_388 on public.zeus_projekt_leveranskvitton;
drop function public.zeus_projektbygge_klar_388_trigger();
drop function public.zeus_projektbygge_klar_388(uuid);

drop function public.zeus_selftest_g0_388();
drop function public.zeus_ide_underlag_skicka(text,text,uuid);

-- 385:s definition ordagrant (rättigheterna behålls av create or replace).
create or replace function public.zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o record;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_filnamn text;
  v_typ text;
  v_mime text;
  v_vantad text;
  v_storlek bigint;
  v_id uuid;
  v_task uuid;
  per_dygn int := (zeus_installning('ide.underlag_per_dygn') #>> '{}')::int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lämnar ett underlag';
  end if;
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    raise exception 'zeus_spärr: nödstoppet är på; inga nya uppdrag';
  end if;
  if coalesce(p_sokvag, '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$' then
    raise exception 'zeus_spärr: sökvägen ska vara <uuid>/<filnamn> med bara a–z, 0–9, punkt, bindestreck och understreck';
  end if;
  if length(coalesce(p_anteckning, '')) > 500 then
    raise exception 'zeus_spärr: anteckningen är högst 500 tecken';
  end if;
  select name, metadata into o from storage.objects where bucket_id = 'zeus-ideunderlag' and name = p_sokvag;
  if not found then
    raise exception 'zeus_spärr: filen finns inte i zeus-ideunderlag';
  end if;
  v_filnamn := split_part(p_sokvag, '/', 2);
  v_typ := lower(substring(v_filnamn from '\.([A-Za-z]+)$'));
  v_mime := lower(split_part(coalesce(o.metadata ->> 'mimetype', ''), ';', 1));
  v_storlek := coalesce((o.metadata ->> 'size')::bigint, 0);
  if v_typ is null or v_typ not in ('txt', 'md', 'pdf', 'docx') then
    raise exception 'zeus_spärr: bara txt, md, pdf och docx';
  end if;
  v_vantad := case v_typ when 'txt' then 'text/plain' when 'md' then 'text/markdown'
                         when 'pdf' then 'application/pdf'
                         else 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' end;
  if v_mime <> v_vantad and not (v_typ = 'md' and v_mime = 'text/plain') then
    raise exception 'zeus_spärr: filtypen stämmer inte med filändelsen';
  end if;
  if v_storlek < 1 or v_storlek > 10485760 then
    raise exception 'zeus_spärr: filen ska vara 1 byte till 10 MB';
  end if;
  if exists (select 1 from zeus_ide_underlag where sokvag = p_sokvag) then
    raise exception 'zeus_spärr: filen är redan lämnad';
  end if;
  if (select count(*) from zeus_ide_underlag where created_at > now() - interval '24 hours') >= per_dygn then
    raise exception 'zeus_spärr: dygnets tak för underlag (%) är nått (ide.underlag_per_dygn)', per_dygn;
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek, anteckning)
  values (v_ws, p_sokvag, v_filnamn, v_typ, v_storlek, nullif(btrim(p_anteckning), ''))
  returning id into v_id;
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [IDÉUNDERLAG] ' || v_id || ' Tobias har lämnat ett underlag för en egen affärsidé. '
          || 'Underlaget står efter målet. Fyll idékortet och lämna in det med idea_submit. Ta varje fält ur underlaget '
          || 'eller ur egen sökning på webben; hitta aldrig på efterfrågan, kunder eller siffror. Efterfrågan tar bara upp '
          || 'källor som du faktiskt har sett, med url; finns inga lämnas efterfragan som en tom lista, och Zeus märker den '
          || 'som inte belagd (ägarbeslut 2026-11-28: bevis krävs inte före bygget). Fält som underlaget inte ger fyller du '
          || 'med ditt eget utkast som börjar med ANTAGANDE (Zeus):. Anropa idea_incomplete bara om titel eller problem '
          || 'inte går att utläsa. Inget byggs, publiceras eller skickas.',
          v_ws, 'ide_underlag')
  returning id into v_task;
  update zeus_ide_underlag set task_id = v_task where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'task_id', v_task, 'status', 'vantar');
end $$;

drop function public.zeus_ide_underlag_lika_388(text);
drop function public.zeus_ide_underlag_innehall_388(jsonb);
drop function public.zeus_ide_underlag_fonster_388();
drop index public.zeus_ide_underlag_begaran_388;
alter table public.zeus_ide_underlag drop column begaran_id;

do $efter$
begin
  if (select md5(prosrc) from pg_proc
       where oid = to_regprocedure('public.zeus_ide_underlag_skicka(text,text)')) is distinct from '60a3ba269daef67e3a526dc185f64aee'
     or (select md5(prosrc) from pg_proc where oid = to_regprocedure('public.zeus_steg_auto_max()')) is distinct from '6ebceba1516d1b8c52d508dc3039fc26' then
    raise exception '388 rollback: 385:s eller 357:s källa kom inte tillbaka';
  end if;
end
$efter$;
