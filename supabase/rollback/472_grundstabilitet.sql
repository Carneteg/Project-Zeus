-- 472 klass C. Stoppa G1-workern först. Kör i en transaktion.
-- Bevara eventuella utkast och bilder i ett stängt arkiv. Utkast får aldrig bli äldre, giltiga förslag.
drop function public.zeus_selftest_grundstabilitet_472();
drop trigger endast_bekraftat_472 on public.zeus_fordelning_utfall;
drop trigger endast_bekraftat_472 on public.zeus_fordelning_beslut;
drop trigger endast_bekraftat_472 on public.zeus_budgetbegaran;
drop function public.zeus_endast_bekraftat_472();
drop trigger zzz_koppla_felko_472 on public.agent_tasks;
drop function public.zeus_koppla_felko_472();
drop trigger zeus_styrflagga_472 on public.zeus_vaxel_log;
drop trigger zzz_felko_472 on public.agent_tasks;
drop trigger zeus_bekrafta_472 on public.agent_tasks;
drop function public.zeus_styrflagga_472(),public.zeus_felko_472(),public.zeus_bekrafta_472(),
  public.zeus_uppdragstyp_472(text,text),public.zeus_signatur_472(text,text,text),
  public.zeus_fordelning_utkast_472(uuid,text,jsonb),public.zeus_fordelning_bild_472(uuid,uuid,jsonb);

do $patch$
declare
  r record;
  d text;
begin
  for r in select * from (values
    ('zeus_tillfalligt_fel(text)', 'return p_fel ~*',
     $ny$if zeus_felklass_472(p_fel) in ('verifiering','max_tokens','styrflagga') then return false; end if;
  return zeus_felklass_472(p_fel)='ingen_modell' or p_fel ~*$ny$),
    -- 261:s reservväg får förbruka högst två omtag och aldrig lägga dem ovanpå 042.
    ('zeus_utredning_tillfalligt_svep()', $g$'tillfalligt_omforsok_261') < v_max$g$,
     $ny$'tillfalligt_omforsok_261') < least(v_max,2)$ny$),
    ('zeus_utredning_tillfalligt_svep()', 'and zeus_utredning_tillfalligt_fel(x.error)',
     $ny$and zeus_utredning_tillfalligt_fel(x.error)
       and not exists (select from agent_events e where e.task_id=x.id and e.event_type='task_retry_scheduled')
       and not (zeus_tillfalligt_fel(x.error) and x.forsok>0)$ny$),
    ('zeus_utredning_felko(uuid,boolean)', 'if p_kor_igen then',
     $ny$if p_kor_igen and exists (select from agent_tasks x where x.id=s.task_id and
        (zeus_felklass_472(x.error) in ('verifiering','max_tokens','styrflagga')
         or zeus_tillfalligt_fel(x.error) or zeus_utredning_tillfalligt_fel(x.error))) then
      perform set_config('zeus.uppdrag_fn', '', true);
      continue;
    end if;
    if p_kor_igen then$ny$)
  ) v(fn,fore,efter) loop
    d := pg_get_functiondef(('public.'||r.fn)::regprocedure);
    if strpos(d,r.efter)=0 then raise exception '472: oväntad källa %', r.fn; end if;
    execute replace(d,r.efter,r.fore);
  end loop;
end $patch$;
CREATE OR REPLACE FUNCTION public.zeus_utredning_tillfalligt_fel(p_fel text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_fel, '') ~* '(HTTP 5[0-9][0-9]|växeln HTTP 5|leverantor_fel|leverantorssvar_osakert|leverantören svarade inte|växeln svarade inte|overloaded|rate.?limit|HTTP 429)'
      or (coalesce(p_fel, '') ~* 'budget_sp(ä|a)rr' and coalesce(p_fel, '') !~* 'gemensamt månadstak')
$function$;
drop function public.zeus_felklass_472(text);
update public.zeus_installningar set varde='3'::jsonb,updated_at=clock_timestamp()
 where nyckel='exekverare.omforsok' and varde='2'::jsonb and max>=3
   and updated_at in (select andrad_at from public.zeus_installningskvitto_472);
drop table public.zeus_installningskvitto_472;
drop trigger bild_skrivskydd on public.zeus_fordelning_bild;
drop function public.zeus_bild_skrivskydd_472();
do $$
begin
  if exists(select from public.zeus_fordelning_bild) then
    create table if not exists public.zeus_arkiv_472 (
      sparad_at timestamptz not null default now(), bild jsonb, forslag jsonb, board jsonb, verifierad boolean
    );
    alter table public.zeus_arkiv_472 enable row level security;
    revoke all on public.zeus_arkiv_472 from public,anon,authenticated,service_role;
    insert into public.zeus_arkiv_472(bild,forslag,board,verifierad)
      select to_jsonb(b),to_jsonb(f),(select jsonb_agg(d) from public.zeus_boardutkast d where d.bild_id=b.id),
             exists(select from public.agent_tasks t where t.verifierad_bild=b.id)
        from public.zeus_fordelning_bild b left join public.zeus_fordelning_forslag f on f.bild_id=b.id;
    delete from public.zeus_fordelning_forslag where status='utkast';
  end if;
end $$;
alter policy zeus_fordelning_forslag_agare on public.zeus_fordelning_forslag using (public.is_admin());
alter table public.zeus_fordelning_forslag drop column status,drop column bild_id;
alter table public.agent_tasks drop column verifierad_bild,drop column felklass,drop column felsignatur,
  drop constraint agent_tasks_kalla_472,alter column source drop default;
drop table public.zeus_boardutkast,public.zeus_fordelning_bild;
do $$
declare
  r record;
begin
  for r in select * from public.zeus_acl_472 loop
    execute format('grant %s on %s %s to service_role%s',r.ratt,r.typ,
      case when r.typ='table' then r.objekt::regclass::text else r.objekt::regprocedure::text end,
      case when r.delegerbar then ' with grant option' else '' end);
  end loop;
end $$;
drop table public.zeus_acl_472;

do $projekt$
declare
  r record;
  d text;
begin
  for r in select * from (values
    ('public.zeus_stillestand_diagnos_434(uuid,timestamptz)',
     'c1ceee4463b29d8ed500003c790a26f4','239428e13cc4f92066f901fb9be1f276',
     $g$if p.id is null or p.status = 'dödad' or a.project_id is null then$g$,
     $n$if p.id is null or a.project_id is null then$n$),
    ('public.zeus_stillestand_svep_434(timestamptz)',
     'd5deee046ebbde29c74df8207616357f','e8934749eee7d5196f53b859c5c42b8f',
     $g$where p.status <> 'dödad' and a.lage not in ('inaktiv', 'klar') order by a.project_id for share of p skip locked$g$,
     $n$where a.lage not in ('inaktiv', 'klar') order by a.project_id$n$)
  ) v(fn,fore,efter,gammal,ny) loop
    d:=pg_get_functiondef(r.fn::regprocedure);
    if md5(d) is distinct from r.fore then raise exception '472: oväntad källa %',r.fn; end if;
    execute replace(d,r.gammal,r.ny);
    if md5(pg_get_functiondef(r.fn::regprocedure)) is distinct from r.efter then
      raise exception '472: fel slutkälla %',r.fn;
    end if;
  end loop;
end $projekt$;
drop trigger projektledare_startvakt_472 on public.zeus_projektledare_arbete_390;
drop trigger avsluta_projektledare_472 on public.board_projects;
drop function public.zeus_projektledare_startvakt_472(),public.zeus_avsluta_projektledare_472();
-- Återställ den äldre kolumnregeln utan att återstarta dödade projekt.
update public.zeus_projektledare_arbete_390 set nasta_at=updated_at where nasta_at is null;
alter table public.zeus_projektledare_arbete_390
  alter column nasta_at set not null, drop constraint projektledare_tid_472;
