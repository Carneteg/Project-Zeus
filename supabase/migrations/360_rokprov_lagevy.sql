-- K4: projektläget använder samma baslinjebesked som bygget.
do $lage360$
declare
  fn regprocedure := 'public.zeus_projektens_lage()'::regprocedure;
  body text;
  definition text;
  old_check constant text := $old$    if exists (select 1 from zeus_projekt_forstaelse f where f.project_id = bp.id)
       and not exists (select 1 from zeus_malprofil s where s.project_id = bp.id and s.status = 'gallande') then$old$;
  new_check constant text := '    if not zeus_projekt_baslinje_godkand(bp.id) then';
begin
  if to_regprocedure('public.zeus_rokprov_utan_baslinje_350(uuid)') is null
     or position('zeus_rokprov_utan_baslinje_350' in pg_get_functiondef('public.zeus_projekt_baslinje_godkand(uuid)'::regprocedure)) = 0 then
    raise exception '360 kräver 350:s baslinjeundantag';
  end if;
  select prosrc, pg_get_functiondef(oid) into strict body, definition from pg_proc where oid = fn;
  if position(new_check in body) > 0 and position(old_check in body) = 0 then return; end if;
  if position(new_check in body) > 0
     or length(body) - length(replace(body, old_check, '')) <> length(old_check) then
    raise exception '360: oväntad baslinjegren i projektläget';
  end if;
  execute replace(definition, body, replace(body, old_check, new_check));
end $lage360$;

create or replace function public.zeus_selftest_rokprov_lagevy_360()
returns table(test text, ok boolean, detalj text)
language sql stable set search_path = public as $$
  select 'rökprovets sandlåda syns utan baslinjestation',
         zeus_rokprov_utan_baslinje_350(s.id) is true and coalesce(r.rad->>'station' <> 'baslinje', false),
         case
           when zeus_rokprov_utan_baslinje_350(s.id) is not true then '350:s undantag gäller inte sandlådan'
           else coalesce(r.rad->>'station', 'sandlådan saknas i projektläget')
         end
    from (select zeus_rokprov_projekt() as id) s
    left join lateral (
      select e as rad from jsonb_array_elements(zeus_projektens_lage()) e
       where e->>'project_id' = s.id::text
    ) r on true
  union all
  select 'projektläget läser den gemensamma baslinjegrinden',
         position('if not zeus_projekt_baslinje_godkand(bp.id) then' in p.prosrc) > 0,
         null::text
    from pg_proc p where p.oid = 'public.zeus_projektens_lage()'::regprocedure;
$$;
revoke all on function public.zeus_selftest_rokprov_lagevy_360() from public, anon, authenticated, service_role;
