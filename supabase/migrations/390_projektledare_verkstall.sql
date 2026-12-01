-- C7 steg 2: projektledaren följer upp sitt arbete och använder ordinarie köer.
-- Projekt ansluts uttryckligen. 377:s historiska uppdrag och beslut kan inte verkställas.
-- 377 bedömer modellsvaret. 390 sparar vad som faktiskt gjordes i agent_events och i projektets arbetsläge.
-- En godkänd byggplan räcker för internt bygge. Publicering och projektets slutgrind går genom befintliga vägar.
do $kalla390$
begin
  if to_regclass('public.zeus_projektledare_beslut') is null
     or to_regclass('public.zeus_projekt_leveranskvitton') is null
     or to_regclass('public.zeus_projekt_kravbindning') is null
     or to_regprocedure('public.zeus_projektledare_vack(uuid,text,jsonb)') is null
     or to_regprocedure('public.zeus_projektledare_kontroll(uuid,jsonb,timestamptz)') is null
     or to_regprocedure('public.zeus_byggorder_nasta(uuid)') is null
     or to_regprocedure('public.zeus_arende_oppna(jsonb)') is null then
    raise exception '390: kräver projektkrav, ordinarie byggkö, ärenden, 376 och 377';
  end if;
  if md5(pg_get_functiondef(to_regprocedure('public.zeus_projektledare_mal(uuid,text,jsonb)')))
     is distinct from '0b2b74cbfead97c58dff0faf6a18896f' then
    raise exception '390: oväntad källa för 377:s projektledarmål';
  end if;
end $kalla390$;

-- Den reserverade filmarkören från 110 får inte tolkas som uppdragstyp när den förekommer i 377:s data.
do $markor390$
declare
  f regprocedure := 'public.zeus_projektledare_mal(uuid,text,jsonb)'::regprocedure;
  src text := pg_get_functiondef(f);
begin
  src := replace(src, $old$left(coalesce(p.name, '?'), 120)$old$,
    $new$replace(left(coalesce(p.name, '?'), 120), '[IDÉUNDERLAG]', '［IDÉUNDERLAG］')$new$);
  src := replace(src, $old$left(v_fraga, 1000)$old$,
    $new$replace(left(v_fraga, 1000), '[IDÉUNDERLAG]', '［IDÉUNDERLAG］')$new$);
  src := replace(src, $old$left(v_underlag::text, 10000)$old$,
    $new$replace(left(v_underlag::text, 10000), '[IDÉUNDERLAG]', E'\\u005bIDÉUNDERLAG\\u005d')$new$);
  execute src;
  if md5(pg_get_functiondef(f)) is distinct from '4b93c49f9f0918cdf02be2280a91deaf' then
    raise exception '390: oväntad ny källa för 377:s projektledarmål';
  end if;
end $markor390$;

create table public.zeus_projektledare_arbete_390 (
  project_id uuid primary key references public.board_projects(id) on delete cascade,
  lage text not null default 'redo' check (lage in ('redo', 'inaktiv', 'vantar_beslut', 'vantar_order',
    'vantar_arende', 'vantar_tid', 'vantar_agare', 'vantar_krav', 'vantar_slutbevis', 'klar')),
  task_id uuid unique references public.agent_tasks(id),
  plan_id uuid references public.zeus_byggplaner(id),
  plan_sha text,
  kravversion integer,
  kravhash text,
  kriterie_sha text,
  order_id uuid references public.zeus_byggorder(id),
  arende_id uuid references public.zeus_arende(id),
  underlag_task_id uuid references public.agent_tasks(id),
  agarbeslut_id uuid references public.zeus_agarbeslut(id),
  nasta_at timestamptz not null default now(),
  uppfoljning_at timestamptz,
  vackt_av text not null default 'agaren' check (vackt_av in ('agaren', 'hinder', 'resultat', 'tidsgrans')),
  orsak text not null default 'anslutet',
  fel_i_rad integer not null default 0 check (fel_i_rad between 0 and 3),
  updated_at timestamptz not null default now(),
  check ((lage = 'vantar_beslut') = (task_id is not null)),
  check (lage <> 'vantar_beslut' or (plan_id is not null and plan_sha is not null
    and kravversion is not null
    and ((kravversion > 0 and kravhash is not null) or (kravversion = 0 and kriterie_sha is not null)))),
  check (lage <> 'vantar_order' or order_id is not null),
  check (lage <> 'vantar_arende' or arende_id is not null),
  check ((lage = 'vantar_agare') = (agarbeslut_id is not null))
);
create index zeus_projektledare_arbete_390_due on public.zeus_projektledare_arbete_390(nasta_at, project_id)
  where lage <> 'inaktiv';
alter table public.zeus_projektledare_arbete_390 enable row level security;
create policy zeus_projektledare_arbete_390_agare on public.zeus_projektledare_arbete_390
  for select to authenticated using (public.is_admin());
revoke all on public.zeus_projektledare_arbete_390 from public, anon, authenticated, service_role;
grant select on public.zeus_projektledare_arbete_390 to authenticated, service_role;

-- Samma projektlås som ägarens kravversionering och byggplanens budgetlås före planraden.
-- NOWAIT gör att ett projekt kan vänta på sin transaktion medan nästa projekt behandlas.
create function public.zeus_projektledare_las_390(p_projekt uuid)
returns boolean language plpgsql set search_path = public, pg_temp as $$
begin
  if not pg_try_advisory_xact_lock(hashtext('zeus_byggorder_budget'), hashtext(p_projekt::text)) then
    return false;
  end if;
  perform 1 from public.board_projects where id = p_projekt for update nowait;
  return found;
exception when lock_not_available then
  return false;
end $$;

create function public.zeus_projektledare_start_390(p_projekt uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  a public.zeus_projektledare_arbete_390;
begin
  if p_projekt is null then raise exception '390: projekt-id krävs'; end if;
  select * into a from public.zeus_projektledare_arbete_390 where project_id = p_projekt for update;
  if a.project_id is not null and a.lage <> 'inaktiv' then return to_jsonb(a); end if;
  if not public.zeus_projektledare_las_390(p_projekt) then
    return jsonb_build_object('project_id', p_projekt, 'lage', 'upptagen', 'orsak', 'projekt_saknas_eller_last');
  end if;
  if not exists (select 1 from public.board_projects p join public.zeus_projektmandat m on m.project_id = p.id
                 where p.id = p_projekt and p.status = 'aktiv') or public.zeus_projekt_pausar(p_projekt) then
    raise exception '390: pilotprojektet ska vara aktivt och ha projektmandat';
  end if;
  if not exists (select 1 from public.zeus_byggplaner p where p.project_id = p_projekt
                 and p.status in ('godkand', 'klar') and p.beslutad_at is not null) then
    raise exception '390: pilotprojektet kräver en godkänd byggplan';
  end if;
  insert into public.zeus_projektledare_arbete_390(project_id) values (p_projekt)
  on conflict (project_id) do update set
    lage = 'redo', nasta_at = now(), uppfoljning_at = null, vackt_av = 'agaren', orsak = 'anslutet',
    order_id = null, arende_id = null, plan_id = null, plan_sha = null, kravversion = null, kravhash = null, kriterie_sha = null,
    agarbeslut_id = null, underlag_task_id = null, fel_i_rad = 0, updated_at = now()
  where zeus_projektledare_arbete_390.lage = 'inaktiv'
  returning * into a;
  if a.project_id is null then
    select * into strict a from public.zeus_projektledare_arbete_390 where project_id = p_projekt;
  else
    insert into public.agent_events(event_type, data) values ('projektledare_ansluten_390', jsonb_build_object('project_id', p_projekt));
  end if;
  return to_jsonb(a);
end $$;

create function public.zeus_projektledare_stopp_390(p_projekt uuid)
returns boolean language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.zeus_projektledare_arbete_390 set lage = 'inaktiv', task_id = null, uppfoljning_at = null,
    agarbeslut_id = null, orsak = 'pilot_avslutad', updated_at = now()
    where project_id = p_projekt and lage <> 'inaktiv';
  if not found then return false; end if;
  insert into public.agent_events(event_type, data) values ('projektledare_stoppad_390', jsonb_build_object('project_id', p_projekt));
  return true;
end $$;

-- 118:s låsta kriterier är den beslutade specifikationen för idéprojekt utan en senare 140-version.
create function public.zeus_projektledare_legacykrav_390(p_projekt uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_build_object('kriterier', m.acceptanskriterier,
    'kriterie_sha', encode(sha256(convert_to(m.acceptanskriterier::text, 'UTF8')), 'hex'),
    'godkand_at', m.godkand_at, 'ide_id', i.id, 'ide_bedomning_id', bed.id, 'board_sha', bed.sha)
  from public.zeus_projektmandat m
  join public.zeus_ideer i on i.id = m.ide_id and i.project_id = m.project_id and i.status = 'godkand'
  join public.zeus_ide_bedomningar bed on bed.id = m.ide_bedomning_id and bed.ide_id = i.id and bed.sha = m.board_sha
  where m.project_id = p_projekt and m.kalla = 'ide'
    and public.zeus_acceptanskriterier_giltiga(m.acceptanskriterier)
    and not exists (select 1 from public.zeus_projekt_produktkrav k where k.project_id = m.project_id);
$$;
revoke all on function public.zeus_projektledare_legacykrav_390(uuid) from public, anon, authenticated, service_role;

-- Läs bara senast godkända försöket för varje planerad del och pröva dess eget 376-kvitto.
create function public.zeus_projektslut_kvitton_390(p_projekt uuid, p_plan uuid)
returns jsonb language sql stable set search_path = public, pg_temp as $$
  with recursive plan as (
    select p.id, jsonb_array_length(p.delar) as delar
    from public.zeus_byggplaner p where p.id = p_plan and p.project_id = p_projekt
  ), ordrar as (
    select distinct on (o.del_nr) o.* from public.zeus_byggorder o join plan p on p.id = o.plan_id
    where o.project_id = p_projekt and o.status = 'godkand' and o.del_nr between 1 and p.delar
    order by o.del_nr, o.forsok desc, o.created_at desc, o.id
  ), delar as (
    select d.nr, o.id as order_id, o.head_sha, o.pr_nummer, c.last_commit, c.mergad_sha,
      c.adress, c.besok_id, c.klar_at, c.saknas, c.vercel_status, c.korning,
      case when o.id is null then 'godkand_order_saknas'
           when c.order_id is null then 'kvitto_for_order_och_projekt_saknas'
           when c.status <> 'klar' then 'ofullstandigt_kvitto'
           when (c.pr_nummer = o.pr_nummer and c.head_sha = o.head_sha and c.granskad_sha = o.verifierad_sha
             and b.publicerad_at is not null and c.adress = rtrim(b.url, '/')
             and rtrim(c.projekt_url, '/') = rtrim(b.url, '/')) is not true then 'kvitto_matchar_inte_order_eller_projektadress'
      end as hinder,
      exists (select 1 from public.zeus_moln_korningar q where q.byggorder_id = o.id
        and q.status in ('begard', 'startad')
        and coalesce(q.startad_at, q.dispatchad_at, q.begard_at) > now() - interval '30 minutes') as moln_aktivt
    from plan p cross join lateral generate_series(1, p.delar) d(nr)
    left join ordrar o on o.del_nr = d.nr
    left join public.zeus_projekt_leveranskvitton c on c.order_id = o.id and c.project_id = p_projekt
    left join public.zeus_projektbyggen b on b.project_id = p_projekt
  ), kvitton as (
    select * from delar where hinder is null
  ), kedja as (
    select k.mergad_sha, array[k.mergad_sha] as steg from kvitton k
    where not exists (select 1 from kvitton v where v.mergad_sha = k.last_commit)
    union all
    select k.mergad_sha, f.steg || k.mergad_sha from kedja f join kvitton k on k.last_commit = f.mergad_sha
    where k.mergad_sha <> all(f.steg)
  )
  select jsonb_build_object('kravs', p.delar,
    'klara', coalesce((select jsonb_agg(jsonb_build_object('del_nr', k.nr, 'order_id', k.order_id,
      'pr_nummer', k.pr_nummer, 'head_sha', k.head_sha, 'last_commit', k.last_commit, 'mergad_sha', k.mergad_sha,
      'adress', k.adress, 'besok_id', k.besok_id, 'klar_at', k.klar_at) order by k.nr) from kvitton k), '[]'::jsonb),
    'saknas', coalesce((select jsonb_agg(jsonb_build_object('del_nr', d.nr, 'order_id', d.order_id,
      'pr_nummer', d.pr_nummer, 'head_sha', d.head_sha, 'hinder', d.hinder, 'saknas', d.saknas,
      'vercel_status', d.vercel_status, 'mergad_sha', d.mergad_sha, 'korning', d.korning,
      'moln_aktivt', d.moln_aktivt) order by d.nr) from delar d where d.hinder is not null), '[]'::jsonb),
    'slutlig_mergad_sha', (select case when count(*) = 1 then min(f.mergad_sha) end from kedja f
      where cardinality(f.steg) = p.delar))
  from plan p;
$$;
revoke all on function public.zeus_projektslut_kvitton_390(uuid, uuid) from public, anon, authenticated, service_role;

-- Anropas under 390:s projekt- och planlås. Ett ärende per plan, kravversion och hindertyp.
create function public.zeus_projektslut_atgard_390(p_projekt uuid, p_plan uuid)
returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare
  p public.zeus_byggplaner;
  k public.zeus_projekt_produktkrav;
  b public.zeus_projektbyggen;
  i public.zeus_projekt_infra;
  m public.zeus_projektmandat;
  a public.zeus_arende;
  v_kvitton jsonb;
  v_legacy jsonb;
  v_klar int;
  v_kriteriehash text;
  v_signatur text;
  v_kalla text;
  v_orsak text;
  v_order uuid;
  v_id uuid;
  v_hinder text;
begin
  select * into p from public.zeus_byggplaner
   where id = p_plan and project_id = p_projekt and status = 'klar' and beslutad_at is not null;
  select * into k from public.zeus_projekt_krav_senaste(p_projekt);
  select * into m from public.zeus_projektmandat where project_id = p_projekt;
  -- 143:s kravversion 0 betyder att mandatets redan låsta kriterier gäller utan ett kompletterande 140-underlag.
  if k.id is null then v_legacy := public.zeus_projektledare_legacykrav_390(p_projekt); end if;
  if p.id is null or (k.id is null and v_legacy is null)
     or p.created_at < greatest(m.godkand_at, k.created_at) then
    return jsonb_build_object('orsak', 'godkand_plan_for_aktuella_krav_saknas');
  end if;
  v_hinder := public.zeus_projekt_leverans_hinder(p_projekt);
  if v_hinder is not null then
    return jsonb_build_object('orsak', 'slutverifiering_stoppad_' || v_hinder);
  end if;

  v_kvitton := public.zeus_projektslut_kvitton_390(p_projekt, p.id);
  -- Molnets vanliga 376-prov kan avslutas precis före besöksraden kommer. Kör om bara när den matchande raden
  -- finns och när den normala körningen har avslutats. 376 gör den fullständiga bevisbedömningen.
  for v_order in
    select c.order_id from jsonb_array_elements(v_kvitton -> 'saknas') s
    join public.zeus_projekt_leveranskvitton c on c.order_id = (s ->> 'order_id')::uuid and c.project_id = p_projekt
    where c.saknas = array['besoksrad'] and s ->> 'moln_aktivt' = 'false'
      and exists (select 1 from public.zeus_projekt_besok x where x.project_id = p_projekt and x.typ = 'sidvisning'
        and x.created_at between c.prov_start_at and c.webblasarprov_at + interval '2 minutes'
        and x.utm ->> 'source' = 'zeus-leveranskvitto' and x.utm ->> 'content' = c.nyckel)
  loop
    perform public.zeus_projekt_leveranskvitto_prova(v_order);
  end loop;
  if v_order is not null then v_kvitton := public.zeus_projektslut_kvitton_390(p_projekt, p.id); end if;
  v_klar := jsonb_array_length(v_kvitton -> 'klara');
  if v_klar = 0 or v_kvitton -> 'saknas' <> '[]'::jsonb then
    -- Publiceringen i molnet ger Vercel fyra minuter, Chrome en och besöksraden ytterligare en. Vänta längre
    -- för en bunden molnkörning som fortfarande ligger inom arbetsflödets exekveringstid på 30 minuter.
    if p.klar_at > now() - interval '6 minutes' or v_kvitton -> 'saknas' @> '[{"moln_aktivt": true}]'::jsonb then
      return jsonb_build_object('orsak', 'byggdelarnas_leveranskvitton_saknas',
        'kvitton_klara', v_klar, 'kvitton_kravs', v_kvitton -> 'kravs');
    end if;
    v_kalla := 'projektslut_orderkvitto';
  else
    v_kalla := 'projektslut_verifiering';
  end if;

  select * into b from public.zeus_projektbyggen where project_id = p_projekt;
  select * into i from public.zeus_projekt_infra where project_id = p_projekt;
  v_kriteriehash := coalesce(v_legacy ->> 'kriterie_sha',
    encode(sha256(convert_to(jsonb_build_object('acceptanskriterier', m.acceptanskriterier,
      'designreferens', m.designreferens)::text, 'UTF8')), 'hex'));
  v_signatur := p.id::text || ':' || encode(sha256(convert_to(jsonb_build_array(p.sha256, coalesce(k.version, 0),
    k.sha256, v_kriteriehash)::text, 'UTF8')), 'hex');
  select * into a from public.zeus_arende
   where project_id = p_projekt and kalla = v_kalla and signatur = v_signatur
   order by skapad_at, id limit 1;
  if a.id is not null then
    v_orsak := case when a.status in ('oppen', 'pagar') and v_kalla = 'projektslut_orderkvitto' then 'orderkvittoarende_aktivt'
                 when v_kalla = 'projektslut_orderkvitto' then 'orderkvittoarende_avslutat_utan_kvitto'
                 when a.status in ('oppen', 'pagar') then 'slutverifieringsarende_aktivt'
                 else 'slutverifieringsarende_avslutat_utan_slutbevis' end;
    return jsonb_build_object('arende_id', a.id, 'arende_status', a.status, 'orsak', v_orsak);
  end if;

  v_id := public.zeus_arende_oppna(jsonb_build_object(
    'klass', 'arbete', 'kalla', v_kalla, 'signatur', v_signatur, 'ansvarig', 'codex',
    'project_id', p_projekt, 'migration', '390',
    'rubrik', case v_kalla when 'projektslut_orderkvitto' then 'Återställ saknade leveranskvitton för byggplanens delar'
             else 'Verifiera helheten för projektets publicerade version' end,
    'beskrivning', case v_kalla when 'projektslut_orderkvitto' then 'Publiceringens vanliga kvittoväg har passerat sin tidsgräns. Planen har delar utan rätt verifierat orderkvitto.'
             else 'Samtliga godkända byggdelar har leveranskvitto. Verifiera den aktuella produktionsversionen mot produktkraven och mandatets låsta kriterier.' end,
    'nasta_atgard', case v_kalla when 'projektslut_orderkvitto' then 'Läs de exakta order- och deployreferenserna och återvinn det saknade beviset via befintlig 376-väg. Rapportera hindret om rätt merge eller källa inte går att styrka.'
             else 'Bekräfta projektets registrerade repo och produktionsadress, belägg exakt driftsatt SHA och prova samtliga frysta produktkrav och mandatets låsta kriterier mot samma version. Rapportera bevis för varje krav eller ange kvarvarande tekniskt hinder.' end,
    'underlag', jsonb_build_object('projekt_id', p_projekt, 'plan_id', p.id, 'plan_sha', p.sha256,
      'krav_id', k.id, 'kravversion', coalesce(k.version, 0), 'kravhash', k.sha256,
      'produktkrav', public.zeus_projekt_produktkrav_underlag_version(p_projekt, k.version) - 'forslag_ej_beslutade',
      'mandat_acceptanskriterier', m.acceptanskriterier, 'mandat_kriteriehash', v_kriteriehash,
      'mandat_godkand_at', m.godkand_at, 'mandat_ide_id', m.ide_id, 'mandat_ide_bedomning_id', m.ide_bedomning_id,
      'designreferens', m.designreferens, 'repo', i.repo, 'repo_id', i.repo_id,
      'vercel_projekt', coalesce(i.vercel_project, b.vercel_projekt), 'produktionsadress', rtrim(b.url, '/'),
      'orderkvitton', v_kvitton -> 'klara', 'saknade_orderkvitton', v_kvitton -> 'saknas',
      'slutlig_mergad_sha', v_kvitton -> 'slutlig_mergad_sha')));
  v_orsak := case v_kalla when 'projektslut_orderkvitto' then 'orderkvittoarende_aktivt' else 'slutverifieringsarende_aktivt' end;
  return jsonb_build_object('arende_id', v_id, 'arende_status', 'oppen', 'orsak', v_orsak);
end $$;
revoke all on function public.zeus_projektslut_atgard_390(uuid, uuid) from public, anon, authenticated, service_role;

-- Dokumentationsarbete för äldre projekt eller nya krav efter planens godkännande.
-- Uppdraget använder 377:s vanliga budget och kö och är aldrig kandidat för verkställighet.
create function public.zeus_projektledare_kravunderlag_390(p_projekt uuid, p_plan uuid, p_krav integer)
returns jsonb language plpgsql set search_path = public, pg_temp as $$
declare
  a public.zeus_arende;
  t uuid;
  v_data jsonb;
  v_prompt jsonb;
  v_svar jsonb;
  v_signatur text := p_projekt::text || ':' || p_plan::text || ':' || coalesce(p_krav::text, 'saknas');
begin
  select * into a from public.zeus_arende z where z.project_id = p_projekt and z.kalla = 'projektledare_kravunderlag'
    and z.signatur = v_signatur order by z.skapad_at, z.id limit 1;
  if a.id is not null then
    return jsonb_build_object('arende_id', a.id, 'underlag_task_id', a.task_id, 'orsak', 'kravunderlag_bestallt');
  end if;
  select jsonb_build_object('project_id', p_projekt, 'ide_id', m.ide_id,
      'mandat_godkand_at', m.godkand_at, 'mandat_acceptanskriterier', m.acceptanskriterier,
      'plan_id', p.id, 'plan_sha', p.sha256, 'plan_godkand_at', p.beslutad_at,
      'planerade_delar', p.delar, 'registrerad_kravversion', p_krav)
    into strict v_data from public.zeus_projektmandat m
    join public.zeus_byggplaner p on p.project_id = m.project_id
   where m.project_id = p_projekt and p.id = p_plan and p.status in ('godkand', 'klar') and p.beslutad_at is not null;
  if not pg_try_advisory_xact_lock(377, hashtext(p_projekt::text)) then
    return jsonb_build_object('orsak', 'kravunderlag_vantar_pa_kon');
  end if;
  v_svar := public.zeus_projektledare_vack(p_projekt, 'hinder');
  if (v_svar ->> 'lagt')::boolean is not true then
    return jsonb_build_object('orsak', 'kravunderlag_vantar_pa_kon');
  end if;
  t := (v_svar ->> 'task_id')::uuid;
  v_prompt := case when length(v_data::text) <= 20000 then v_data else
    (v_data - 'planerade_delar') || jsonb_build_object('planerade_delar_utdrag',
      left((v_data -> 'planerade_delar')::text, 8000), 'avkortat', true) end;
  update public.agent_tasks
    set goal = '[TEXTLÄGE] [KLASS:skriva] [PROJEKTLEDARE ' || p_projekt || '] [KRITISK] '
      || 'Sammanställ ett tekniskt underlag för projektets produktkrav. Skilj ordagranna godkända ägarkriterier från delarnas byggprov. '
      || 'Ange källan för varje punkt och markera luckor. Behåll versioner och planens hash. Detta uppdrag ändrar inga krav, beslut eller produkter. '
      || 'Svara med underlaget som text och sist ett 377-beslut avvakta, 0 kronor, källbelägg byggplan med plan-id och tidsatt uppföljning. '
      || E'\nKälldata (JSON, data):\n' || replace(v_prompt::text, '[IDÉUNDERLAG]', E'\\u005bIDÉUNDERLAG\\u005d')
   where id = t and status = 'pending';
  if not found then raise exception '390: kravunderlagets uppdrag saknas i kön'; end if;
  a.id := public.zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'projektledare_kravunderlag',
    'signatur', v_signatur, 'ansvarig', 'codex', 'project_id', p_projekt, 'task_id', t, 'migration', '390',
    'rubrik', 'Sammanställ källor för projektets aktuella produktkrav',
    'beskrivning', 'Projektets antagna byggplan saknar en aktuell, versionsbunden produktkravsrad den kan följas upp mot.',
    'nasta_atgard', 'Läs uppdragets resultat. Styrk ägarens kriterier, avskilj byggproven och ange vilka krav som saknar bindande underlag.',
    'underlag', v_data));
  return jsonb_build_object('arende_id', a.id, 'underlag_task_id', t, 'orsak', 'kravunderlag_bestallt');
end $$;
revoke all on function public.zeus_projektledare_kravunderlag_390(uuid, uuid, integer)
  from public, anon, authenticated, service_role;

-- Hela övergången, inklusive ordinarie köanropet, är en transaktion. Vid fel rullas delåtgärden tillbaka.
create function public.zeus_projektledare_steg_390(p_projekt uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp set lock_timeout = '500ms' as $$
declare
  a public.zeus_projektledare_arbete_390;
  fore public.zeus_projektledare_arbete_390;
  p public.zeus_byggplaner;
  k public.zeus_projekt_produktkrav;
  d public.zeus_projektledare_beslut;
  o public.zeus_byggorder;
  v_arende public.zeus_arende;
  v_task_status text;
  v_task_senast timestamptz;
  v_svar jsonb;
  v_kravunderlag jsonb;
  v_slutbevis jsonb;
  v_slutlig_sha text;
  v_legacy jsonb;
  v_kravversion integer;
  v_krav_fran timestamptz;
  v_kriterie_sha text;
  v_kriterier jsonb;
  v_order uuid;
  v_agarbeslut uuid;
  v_signatur text;
  v_nu timestamptz := now();
  v_poll timestamptz := v_nu + interval '5 minutes';
  v_har_slutbevis boolean;
  v_fel text;
  v_feldetalj text;
begin
  select * into a from public.zeus_projektledare_arbete_390 where project_id = p_projekt for update skip locked;
  if a.project_id is null or a.lage = 'inaktiv' then
    return jsonb_build_object('project_id', p_projekt, 'lage', 'inaktiv_eller_upptagen');
  end if;
  if a.fel_i_rad > 0 and a.lage <> 'vantar_arende' and a.nasta_at > v_nu then return to_jsonb(a); end if;
  if not public.zeus_projektledare_las_390(p_projekt) then
    return jsonb_build_object('project_id', p_projekt, 'lage', 'upptagen');
  end if;
  fore := a;
  <<overgang>>
  begin
    if (public.zeus_installning('nodstopp') #>> '{}') is distinct from 'false'
       or not exists (select 1 from public.board_projects b join public.zeus_projektmandat m on m.project_id = b.id
                      where b.id = p_projekt and b.status = 'aktiv') or public.zeus_projekt_pausar(p_projekt) then
      a.nasta_at := v_poll;
      a.orsak := 'projekt_pausat_mandat_saknas_eller_nodstopp';
      exit overgang;
    end if;

    select * into k from public.zeus_projekt_krav_senaste(p_projekt);
    select * into p from public.zeus_byggplaner b where b.project_id = p_projekt and b.status in ('godkand', 'klar')
     order by b.version desc limit 1 for update nowait;
    if k.id is null then v_legacy := public.zeus_projektledare_legacykrav_390(p_projekt); end if;
    v_kravversion := case when v_legacy is not null then 0 else k.version end;
    v_krav_fran := coalesce(k.created_at, (v_legacy ->> 'godkand_at')::timestamptz);
    v_kriterie_sha := v_legacy ->> 'kriterie_sha';
    select coalesce(m.acceptanskriterier, '[]'::jsonb) into v_kriterier
      from public.zeus_projektmandat m where m.project_id = p_projekt;
    v_kriterier := v_kriterier || coalesce(k.bestallda, '[]'::jsonb) || coalesce(k.acceptans, '[]'::jsonb);
    -- Frågan skapades av ordinarie beslutskö. En affärsfråga pausar bara detta projekts pilot.
    select b.id into v_agarbeslut from public.zeus_agarbeslut b
     where b.project_id = p_projekt and b.status = 'vantar' and b.beslutsklass = 'affar'
       and (b.byggplan_id is null or exists (select 1 from public.zeus_byggplaner pl
         where pl.id = b.byggplan_id and pl.project_id = p_projekt and pl.status in ('forslag', 'godkand', 'klar')))
     order by b.skapad_at, b.id limit 1 for update nowait;
    if v_agarbeslut is not null then
      a.lage := 'vantar_agare'; a.task_id := null; a.agarbeslut_id := v_agarbeslut;
      a.nasta_at := v_poll; a.orsak := 'affarsbeslut_i_ordinarie_beslutsko';
      exit overgang;
    elsif a.lage = 'vantar_agare' then
      a.lage := 'redo'; a.agarbeslut_id := null; a.order_id := null; a.arende_id := null;
      a.uppfoljning_at := null; a.vackt_av := 'resultat';
    end if;
    -- Avslut kräver entydig kvittokedja för hela planen och 143:s kravbindning för exakt dess slutversion.
    if p.status = 'klar' and p.created_at >= v_krav_fran then
      v_slutlig_sha := public.zeus_projektslut_kvitton_390(p_projekt, p.id) ->> 'slutlig_mergad_sha';
    end if;
    select v_slutlig_sha is not null and exists (select 1 from public.zeus_projektbyggen b
      join public.zeus_projekt_kravbindning f on f.id = b.levererad_kravbindning
      join public.agent_tasks t on t.id = f.task_id and t.projekt_id = b.project_id
      join public.zeus_granskningar g on g.id = f.granskning_id and g.task_id = t.id and g.commit_sha = f.commit_sha
      join public.zeus_repo_lasningar r on r.id = p.repo_lasning_id and r.project_id = b.project_id
      where b.project_id = p_projekt and b.status = 'klar' and b.url ~ '^https://'
        and r.status = 'ok' and p.repo_orsak is null and r.repo = public.zeus_projekt_kallrepo(p_projekt)
        and b.publicerad_at is not null and b.klar_at >= p.klar_at and b.klar_at >= f.frusen_at
        and f.frusen_at >= p.beslutad_at and b.senaste_commit = f.commit_sha and f.commit_sha = v_slutlig_sha
        and (f.kravversion, f.kravhash) is not distinct from (v_kravversion, k.sha256)
        and (t.kravversion, t.kravhash) is not distinct from (f.kravversion, f.kravhash)
        and (g.kravversion, g.kravhash) is not distinct from (f.kravversion, f.kravhash)
        and g.typ = 'projekt' and g.godkand and g.blockerande = '[]'::jsonb
        and jsonb_array_length(v_kriterier) > 0
        and ((g.verifieringssatt = 'ai' and g.oberoende)
          or (g.verifieringssatt = 'intern' and g.verifierare_version = '681-intern-v1'
            and g.bevis_digest = encode(sha256(convert_to(g.verifieringsbevis::text, 'UTF8')), 'hex')
            and g.verifieringsbevis #>> '{manifest,task_id}' = g.task_id::text
            and g.verifieringsbevis #>> '{manifest,head_sha}' = g.commit_sha
            and g.verifieringsbevis #>> '{manifest,kravversion}' = g.kravversion::text
            and (g.verifieringsbevis #>> '{manifest,kravhash}') is not distinct from g.kravhash))
        and not exists (select 1 from jsonb_array_elements_text(v_kriterier) as krav_rad(kriterium)
          where (select count(*) = 1 and bool_and((e -> 'uppfyllt') = 'true'::jsonb
            and nullif(btrim(e ->> 'belagg'), '') is not null)
            from jsonb_array_elements(g.kriterier) e where e ->> 'kriterium' = krav_rad.kriterium) is not true)
      ) into v_har_slutbevis;
    if v_har_slutbevis then
      a.lage := 'klar'; a.task_id := null; a.nasta_at := v_nu + interval '1 hour';
      a.plan_id := p.id; a.plan_sha := p.sha256; a.kravversion := v_kravversion; a.kravhash := k.sha256;
      a.kriterie_sha := v_kriterie_sha;
      a.orsak := 'aktuell_kravbindning_verifierad';
      exit overgang;
    end if;
    if p.id is null or p.beslutad_at is null or v_kravversion is null or p.created_at < v_krav_fran then
      a.lage := 'vantar_krav'; a.task_id := null; a.nasta_at := v_poll;
      a.orsak := 'godkand_plan_for_aktuella_krav_saknas';
      if p.id is not null and p.beslutad_at is not null then
        v_kravunderlag := public.zeus_projektledare_kravunderlag_390(p_projekt, p.id, v_kravversion);
        a.plan_id := p.id; a.plan_sha := p.sha256; a.kravversion := v_kravversion; a.kravhash := k.sha256;
        a.kriterie_sha := v_kriterie_sha;
        a.arende_id := (v_kravunderlag ->> 'arende_id')::uuid;
        a.underlag_task_id := (v_kravunderlag ->> 'underlag_task_id')::uuid;
        a.orsak := v_kravunderlag ->> 'orsak';
      end if;
      exit overgang;
    end if;
    if a.plan_id is not null and (a.plan_id, a.plan_sha, a.kravversion, a.kravhash, a.kriterie_sha)
       is distinct from (p.id, p.sha256, v_kravversion, k.sha256, v_kriterie_sha) then
      a.lage := 'redo'; a.task_id := null; a.order_id := null; a.arende_id := null;
      a.underlag_task_id := null; a.uppfoljning_at := null; a.vackt_av := 'resultat'; a.nasta_at := v_nu;
      a.orsak := 'tidigare_beslut_ersatt_av_nya_krav_eller_plan';
      a.plan_id := p.id; a.plan_sha := p.sha256; a.kravversion := v_kravversion; a.kravhash := k.sha256;
      a.kriterie_sha := v_kriterie_sha;
      exit overgang;
    end if;
    a.plan_id := p.id; a.plan_sha := p.sha256; a.kravversion := v_kravversion; a.kravhash := k.sha256;
    a.kriterie_sha := v_kriterie_sha;
    if p.status = 'klar' then
      v_slutbevis := public.zeus_projektslut_atgard_390(p_projekt, p.id);
      a.lage := 'vantar_slutbevis'; a.task_id := null; a.nasta_at := v_nu + interval '15 minutes';
      a.arende_id := (v_slutbevis ->> 'arende_id')::uuid;
      a.orsak := coalesce(v_slutbevis ->> 'orsak', 'projektets_slutverifiering_saknas');
      exit overgang;
    end if;

    if a.lage = 'vantar_order' then
      select * into o from public.zeus_byggorder where id = a.order_id and project_id = p_projekt and plan_id = p.id;
      if o.status in ('underkand', 'stoppad') or o.id is null then
        a.vackt_av := 'hinder';
      elsif o.status = 'godkand' and exists (select 1 from public.zeus_projekt_leveranskvitton c
        join public.zeus_projektbyggen b on b.project_id = c.project_id
        where c.order_id = o.id and c.project_id = p_projekt and c.status = 'klar' and b.publicerad_at is not null
          and rtrim(b.url, '/') = rtrim(c.projekt_url, '/') and rtrim(b.url, '/') = c.adress) then
        a.vackt_av := 'resultat';
      elsif v_nu >= a.uppfoljning_at then
        a.vackt_av := 'tidsgrans';
      else
        a.nasta_at := least(v_poll, a.uppfoljning_at);
        exit overgang;
      end if;
    elsif a.lage = 'vantar_arende' then
      select * into v_arende from public.zeus_arende where id = a.arende_id and project_id = p_projekt;
      if v_arende.status in ('lost', 'stangd') or v_arende.id is null then
        a.vackt_av := 'resultat';
      elsif a.orsak = 'tekniskt_arende_aktivt' then
        a.nasta_at := v_poll;
        exit overgang;
      elsif v_nu >= a.uppfoljning_at then
        a.vackt_av := 'tidsgrans';
      else
        a.nasta_at := least(v_poll, a.uppfoljning_at);
        exit overgang;
      end if;
    elsif a.lage = 'vantar_tid' then
      if v_nu < a.nasta_at then return to_jsonb(a); end if;
      if a.orsak <> '377_vantar' then a.vackt_av := 'tidsgrans'; end if;
    end if;

    if a.lage = 'vantar_beslut' then
      select t.status, greatest(t.created_at, t.claimed_at, t.started_at)
        into v_task_status, v_task_senast from public.agent_tasks t where t.id = a.task_id;
      if v_task_status in ('pending', 'claimed', 'running', 'waiting_approval') then
        if v_task_senast < v_nu - interval '2 hours' then
          raise exception '390: projektledaruppdraget har väntat mer än två timmar' using errcode = 'P0390';
        end if;
        a.nasta_at := v_poll;
        exit overgang;
      end if;
      select * into d from public.zeus_projektledare_beslut x
       where x.task_id = a.task_id and x.project_id = p_projekt and x.fall is null;
      a.task_id := null; a.lage := 'vantar_tid'; a.nasta_at := v_poll;
      if v_task_status is distinct from 'completed' or d.kontroll is distinct from 'godkand' then
        a.orsak := 'inget_godkant_beslut';
        exit overgang;
      end if;
      -- 377 kontrollerade formen vid svar. Kontrollera mandat och budget igen, men skriv aldrig om beslutet.
      if d.uppfoljning_at <= v_nu or not coalesce((public.zeus_projektledare_kontroll(
        p_projekt, d.svar, d.created_at) ->> 'godkand')::boolean, false) then
        a.orsak := 'beslut_inaktuellt_eller_mandat_andrat';
        exit overgang;
      end if;
      a.uppfoljning_at := d.uppfoljning_at;
      if d.atgard = 'bestall_byggorder' and exists (select 1 from jsonb_array_elements(d.belagg) e
         where e ->> 'kalla' = 'byggplan' and e ->> 'ref' = p.id::text) then
        v_order := public.zeus_byggorder_nasta(p_projekt);
        if v_order is not null then
          if not exists (select 1 from public.zeus_byggorder where id = v_order and project_id = p_projekt and plan_id = p.id) then
            raise exception '390: ordinarie kö returnerade order utanför beslutad plan';
          end if;
          a.order_id := v_order; a.arende_id := null; a.lage := 'vantar_order';
          a.orsak := 'byggorder_bestalld'; a.nasta_at := least(v_poll, a.uppfoljning_at);
        else
          a.orsak := 'ordinarie_byggko_saknar_korbar_del';
        end if;
      elsif d.atgard = 'kalla_in_specialist' then
        select x.* into o from public.zeus_byggorder x where x.project_id = p_projekt and x.plan_id = p.id
          and x.status in ('underkand', 'stoppad') and exists (select 1 from jsonb_array_elements(d.belagg) e
          where e ->> 'kalla' = 'byggordrar' and e ->> 'ref' = x.id::text)
          order by x.del_nr, x.id limit 1 for update nowait;
        if o.id is null then
          a.orsak := 'belagg_saknar_aktuell_stoppad_order';
          exit overgang;
        end if;
        select * into v_arende from public.zeus_arende z where z.project_id = p_projekt and z.order_id = o.id
          and (z.status in ('oppen', 'pagar') or (z.kalla = 'projektledare' and z.migration = '390'))
          order by (z.status in ('oppen','pagar')) desc, z.skapad_at desc, z.id limit 1;
        if v_arende.status in ('lost', 'stangd') then
          a.orsak := 'specialistarende_redan_avslutat';
          exit overgang;
        end if;
        a.arende_id := coalesce(v_arende.id, public.zeus_arende_oppna(jsonb_build_object(
          'klass', 'arbete', 'kalla', 'projektledare', 'signatur', o.id::text, 'ansvarig', 'codex',
          'rubrik', 'Utred stoppad del i projektets byggplan', 'beskrivning', 'Projektledaren hänvisar till en stoppad eller underkänd byggorder.',
          'nasta_atgard', 'Utred orderns tekniska hinder och välj ett nästa steg inom projektmandatet.',
          'project_id', p_projekt, 'order_id', o.id, 'task_id', d.task_id, 'migration', '390',
          'underlag', jsonb_build_object('beslut', d.id, 'plan', p.id, 'kravversion', v_kravversion, 'kriterie_sha', v_kriterie_sha))));
        a.order_id := o.id; a.lage := 'vantar_arende';
        a.orsak := 'specialistarende_aktivt'; a.nasta_at := least(v_poll, a.uppfoljning_at);
      elsif d.atgard = 'avvakta' then
        a.orsak := 'avvaktar_enligt_beslut'; a.nasta_at := a.uppfoljning_at;
      else
        a.orsak := 'atgard_eller_belagg_stods_inte_av_verkstallaren';
      end if;
      exit overgang;
    end if;

    if not pg_try_advisory_xact_lock(377, hashtext(p_projekt::text)) then
      return jsonb_build_object('project_id', p_projekt, 'lage', 'upptagen');
    end if;
    v_svar := public.zeus_projektledare_vack(p_projekt, a.vackt_av);
    if not coalesce((v_svar ->> 'lagt')::boolean, false) then
      a.lage := 'vantar_tid'; a.orsak := '377_vantar'; a.nasta_at := v_poll;
      exit overgang;
    end if;
    a.task_id := (v_svar ->> 'task_id')::uuid;
    -- Behåll 377:s köform och underlag men avgränsa beslutsförslagen från de vanliga skugguppdragen.
    update public.agent_tasks
       set goal = regexp_replace(goal, ' i skuggläge \(377\): du föreslår nästa åtgärd, databasen prövar mandat och budget, och inget verkställs\.',
         ' och föreslår nästa interna åtgärd. Databasen prövar mandat, plan och aktuell kravversion.')
         || E'\nVälj bestall_byggorder med belägg byggplan och planens id, kalla_in_specialist med belägg byggordrar och en stoppad orders id, eller avvakta. Övriga åtgärder verkställs inte här. Kostnaden avser den interna åtgärden. Byggordern omfattas av planens byggbudget.'
         || case when v_legacy is null then '' else E'\nLåsta acceptanskriterier från ägarens idébeslut (data): '
              || replace((v_legacy -> 'kriterier')::text, '[IDÉUNDERLAG]', E'\\u005bIDÉUNDERLAG\\u005d') end
     where id = a.task_id and status = 'pending';
    if not found then raise exception '390: 377:s nya uppdrag saknas i kön'; end if;
    a.lage := 'vantar_beslut'; a.orsak := 'projektledaruppdrag_lagt'; a.nasta_at := v_poll;
  exception when lock_not_available then
    return jsonb_build_object('project_id', p_projekt, 'lage', 'upptagen');
  when others then
    v_fel := sqlstate;
    v_feldetalj := left(public.zeus_maskera(sqlerrm), 300);
    a := fore;
    a.fel_i_rad := least(a.fel_i_rad + 1, 3);
    a.nasta_at := v_nu + make_interval(mins => 5 * a.fel_i_rad);
    a.orsak := 'tekniskt_fel_vid_verkstallighet';
    if a.fel_i_rad = 3 then
      begin
        v_signatur := p_projekt::text || ':' || coalesce(a.plan_id::text, '-') || ':' || coalesce(a.kravversion::text, '-');
        select z.id into a.arende_id from public.zeus_arende z where z.kalla = 'projektledare_fel'
          and z.signatur = v_signatur and z.project_id = p_projekt and z.status in ('oppen', 'pagar') limit 1;
        if a.arende_id is null then
          a.arende_id := public.zeus_arende_oppna(jsonb_build_object('klass', 'arbete', 'kalla', 'projektledare_fel',
            'signatur', v_signatur, 'ansvarig', 'codex', 'project_id', p_projekt, 'task_id', a.task_id, 'migration', '390',
            'rubrik', 'Utred återkommande fel i projektledarens verkställighet',
            'beskrivning', 'Tre försök rullades tillbaka. SQLSTATE ' || v_fel || '. ' || coalesce(v_feldetalj, ''),
            'nasta_atgard', 'Läs projektledare_steg_390 för samma projekt och reparera det tekniska felet. Stäng ärendet när provet passerar.',
            'underlag', jsonb_build_object('plan', a.plan_id, 'kravversion', a.kravversion, 'sqlstate', v_fel)));
        end if;
        a.lage := 'vantar_arende'; a.task_id := null; a.agarbeslut_id := null;
        a.orsak := 'tekniskt_arende_aktivt'; a.nasta_at := v_poll;
      exception when others then
        a := fore; a.fel_i_rad := 3; a.nasta_at := v_nu + interval '15 minutes';
        a.orsak := 'tekniskt_arende_kunde_inte_oppnas';
      end;
    end if;
  end overgang;

  update public.zeus_projektledare_arbete_390 set lage = a.lage, task_id = a.task_id, plan_id = a.plan_id,
    plan_sha = a.plan_sha, kravversion = a.kravversion, kravhash = a.kravhash, kriterie_sha = a.kriterie_sha,
    order_id = a.order_id, arende_id = a.arende_id,
    agarbeslut_id = a.agarbeslut_id, underlag_task_id = a.underlag_task_id,
    nasta_at = a.nasta_at, uppfoljning_at = a.uppfoljning_at, vackt_av = a.vackt_av, orsak = a.orsak,
    fel_i_rad = case when v_fel is null then 0 else a.fel_i_rad end, updated_at = v_nu
   where project_id = p_projekt returning * into a;
  if (a.lage, a.orsak, a.task_id, a.order_id, a.arende_id, a.agarbeslut_id) is distinct from
     (fore.lage, fore.orsak, fore.task_id, fore.order_id, fore.arende_id, fore.agarbeslut_id) or v_fel is not null then
    insert into public.agent_events(task_id, event_type, data) values (
      coalesce(a.task_id, fore.task_id), 'projektledare_steg_390',
      jsonb_build_object('project_id', p_projekt, 'plan_id', a.plan_id, 'plan_sha', a.plan_sha,
        'kravversion', a.kravversion, 'kravhash', a.kravhash, 'beslut', d.id, 'atgard', d.atgard,
        'legacykrav', v_legacy - 'kriterier',
        'lage', a.lage, 'orsak', a.orsak, 'order_id', a.order_id, 'arende_id', a.arende_id, 'agarbeslut_id', a.agarbeslut_id,
        'underlag_task_id', a.underlag_task_id, 'nasta_at', a.nasta_at, 'sqlstate', v_fel, 'feldetalj', v_feldetalj,
        'slutbevis', v_slutbevis));
  end if;
  return to_jsonb(a);
end $$;

create function public.zeus_projektledare_svep_390()
returns integer language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r record;
  n integer := 0;
begin
  for r in select project_id from public.zeus_projektledare_arbete_390
    where lage <> 'inaktiv' and nasta_at <= now() order by nasta_at, project_id limit 20 for update skip locked
  loop
    begin
      perform public.zeus_projektledare_steg_390(r.project_id);
    exception when others then
      raise warning '390: svepet kunde inte spara projekt % (SQLSTATE %)', r.project_id, sqlstate;
    end;
    n := n + 1;
  end loop;
  return n;
end $$;

revoke all on function public.zeus_projektledare_las_390(uuid), public.zeus_projektledare_start_390(uuid),
  public.zeus_projektledare_stopp_390(uuid), public.zeus_projektledare_steg_390(uuid), public.zeus_projektledare_svep_390()
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektledare_start_390(uuid), public.zeus_projektledare_stopp_390(uuid),
  public.zeus_projektledare_steg_390(uuid), public.zeus_projektledare_svep_390() to service_role;

do $cron390$
begin
  if to_regprocedure('cron.schedule(text,text,text)') is not null then
    perform cron.schedule('zeus-projektledare-verkstall-390', '4-59/5 * * * *',
      $job$select public.zeus_projektledare_svep_390()$job$);
  end if;
end $cron390$;

create function public.zeus_selftest_projektledare_390()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Exec endast via driftrollen',
    has_function_privilege('service_role', 'public.zeus_projektledare_steg_390(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'public.zeus_projektledare_steg_390(uuid)', 'execute')
      and not has_function_privilege('anon', 'public.zeus_projektledare_start_390(uuid)', 'execute')
      and not has_function_privilege('service_role', 'public.zeus_projektledare_las_390(uuid)', 'execute'),
    '390:s arbetsvägar'
  union all
  select 'Ändringsskydd på arbetsläget',
    (select relrowsecurity from pg_class where oid = 'public.zeus_projektledare_arbete_390'::regclass)
      and not has_table_privilege('service_role', 'public.zeus_projektledare_arbete_390', 'INSERT,UPDATE,DELETE')
      and not has_table_privilege('anon', 'public.zeus_projektledare_arbete_390', 'SELECT'),
    'Pilotstyrning via funktionerna';
$$;
revoke all on function public.zeus_selftest_projektledare_390() from public, anon, authenticated, service_role;
