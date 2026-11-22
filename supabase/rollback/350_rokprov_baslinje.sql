-- Återställning av 350: de tre grindarna får tillbaka sina källor ordagrant (237:s zeus_projekt_baslinje_godkand och
-- zeus_underlag_finns, 332:s zeus_byggplan_baslinje_guard), och undantaget zeus_rokprov_utan_baslinje_350 och självtestet
-- tas bort. Inga rader ändras. Efter återställningen väntar rökprovets sandlåda åter på ägarens Proceed (driftens fel
-- 2026-11-22). Körs före 343:s återställning. En andra körning ändrar ingenting.
--
--   zeus_projekt_baslinje_godkand(uuid)  b77e3a542ee5f873c65a23f15f044f38 -> 85af8653ecd2c2530e3d4f8b490cbc79
--   zeus_byggplan_baslinje_guard()       98d4fb8335d95fd4316bf92e0ee960ec -> 1bf0fc7940889a17dbff60aa142a57ef
--   zeus_underlag_finns(uuid)            9a028b475d60d6ccd76f2484a1afbdce -> d753b529452f3b3aedadd03c5a9e8c5e

-- ================================================================ kontroll överst, innan något ändras
do $kalla350r$
declare
  r record;
  v text;
begin
  for r in select * from (values
      ('public.zeus_projekt_baslinje_godkand(uuid)', '85af8653ecd2c2530e3d4f8b490cbc79', 'b77e3a542ee5f873c65a23f15f044f38'),
      ('public.zeus_byggplan_baslinje_guard()', '1bf0fc7940889a17dbff60aa142a57ef', '98d4fb8335d95fd4316bf92e0ee960ec'),
      ('public.zeus_underlag_finns(uuid)', 'd753b529452f3b3aedadd03c5a9e8c5e', '9a028b475d60d6ccd76f2484a1afbdce')) x(fn, fore, efter) loop
    v := md5(pg_get_functiondef(to_regprocedure(r.fn)));
    if v is distinct from r.fore and v is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 350: okänd källa för % (md5 %); ingenting ändrat', r.fn, coalesce(v, 'saknas');
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_rokprov_utan_baslinje_350(uuid)', 'e0e4f6bbac21da0d42682610c01b61b3'),
      ('public.zeus_selftest_rokprov_baslinje_350()', '6f4118222b499b7cf480a2d58f10d088')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: återställningen av 350: okänd källa för %; ingenting ändrat', r.fn;
    end if;
  end loop;
end $kalla350r$;

-- ================================================================ 237:s zeus_projekt_baslinje_godkand (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_projekt_baslinje_godkand(p uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = p)
      or exists (select 1 from zeus_malprofil m where m.project_id = p and m.status = 'gallande')
$function$;
revoke all on function public.zeus_projekt_baslinje_godkand(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 332:s zeus_byggplan_baslinje_guard (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_byggplan_baslinje_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  m zeus_malprofil;
  d jsonb;
  v_traff text;
begin
  if not exists (select 1 from zeus_projekt_forstaelse f where f.project_id = new.project_id) then
    return new;
  end if;
  m := zeus_startprofil_332(new.project_id);
  if m.id is null then
    raise exception 'zeus_spärr: ingen byggplan förrän ägaren har svarat Proceed på projektets baslinje';
  end if;
  if m.analys_id is not null and (case when m.status='utkast' then strpos(new.motivering, '[BASELINE ' || m.analys_id || ']') <> 1 else strpos(new.motivering, '[BASELINE ' || m.analys_id || ']') = 0 end) then
    raise exception 'zeus_spärr: planen hänvisar inte till den godkända baslinjen ([BASELINE %])', m.analys_id;
  end if;
  for d in select value from jsonb_array_elements(new.delar) loop
    if m.status='utkast' and not zeus_startdel_332(new.project_id,m.analys_id,d) then
      raise exception 'zeus_spärr: endast oberoende isolerade startsteg före ägarens riktningsbeslut';
    end if;
    if jsonb_typeof(d -> 'gap_steg') <> 'number'
       or not exists (select 1 from jsonb_array_elements(m.gap) s where (s ->> 'nr')::int = (d ->> 'gap_steg')::int) then
      raise exception 'zeus_spärr: del % spårar inte till ett steg i gapet (gap_steg)', d ->> 'nr';
    end if;
    if exists (select 1 from jsonb_array_elements(m.gap) s
                where (s ->> 'nr')::int = (d ->> 'gap_steg')::int and coalesce(s ->> 'typ', 'bygg') = 'agare') then
      raise exception 'zeus_spärr: del % bygger ett steg som är ägarens (BK-B/C) och ligger i beslutskön', d ->> 'nr';
    end if;
    -- Ett steg som kräver ett av ägarens steg (till exempel en skrivskyddad kontroll av live-läget) byggs först efter hans ja.
    if exists (select 1 from jsonb_array_elements(m.gap) s, jsonb_array_elements(coalesce(s -> 'kraver', '[]'::jsonb)) k
                where (s ->> 'nr')::int = (d ->> 'gap_steg')::int
                  and exists (select 1 from jsonb_array_elements(m.gap) f
                               where (f ->> 'nr')::int = (k #>> '{}')::int and f ->> 'typ' = 'agare')
                  and not exists (select 1 from zeus_agarbeslut a
                                   where a.project_id = new.project_id and a.bunt = 'gapsteg' and a.status in ('ja', 'verkstalld')
                                     and a.rubrik like '%, gapsteg ' || (k #>> '{}') || ': %')) then
      raise exception 'zeus_spärr: del % väntar på ägarens svar på ett gapsteg den kräver', d ->> 'nr';
    end if;
    v_traff := zeus_projekt_skyddad_traff(new.project_id, array(select jsonb_array_elements_text(d -> 'sokvagar')));
    if v_traff is not null then
      raise exception 'zeus_spärr: del % rör en skyddad sökväg: %', d ->> 'nr', v_traff;
    end if;
  end loop;
  return new;
end $function$;
revoke all on function public.zeus_byggplan_baslinje_guard() from public, anon, authenticated, service_role;

-- ================================================================ 237:s zeus_underlag_finns (ordagrant)
CREATE OR REPLACE FUNCTION public.zeus_underlag_finns(p uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from zeus_projekt_infra i where i.project_id = p and (i.importerad or zeus_underlag_repo_last(i)))
      or exists (select 1 from zeus_projektfiler f where f.project_id = p and f.anvand_i_ai and not f.radering_begard)
$function$;
revoke all on function public.zeus_underlag_finns(uuid) from public, anon, authenticated, service_role;

-- ================================================================ undantaget och självtestet bort (efter grindarna, som anropar undantaget)
drop function if exists public.zeus_selftest_rokprov_baslinje_350();
drop function if exists public.zeus_rokprov_utan_baslinje_350(uuid);

-- ================================================================ efterkontroll
do $efter350r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_projekt_baslinje_godkand(uuid)', '85af8653ecd2c2530e3d4f8b490cbc79'),
      ('public.zeus_byggplan_baslinje_guard()', '1bf0fc7940889a17dbff60aa142a57ef'),
      ('public.zeus_underlag_finns(uuid)', 'd753b529452f3b3aedadd03c5a9e8c5e')) x(fn, fore) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn) and md5(pg_get_functiondef(p.oid)) = r.fore
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = '{postgres=X/postgres}') then
      raise exception 'återställningen av 350: % har inte källan och rättigheterna från före 350', r.fn;
    end if;
  end loop;
  if to_regprocedure('public.zeus_rokprov_utan_baslinje_350(uuid)') is not null
     or to_regprocedure('public.zeus_selftest_rokprov_baslinje_350()') is not null then
    raise exception 'återställningen av 350: undantaget eller självtestet finns kvar';
  end if;
end $efter350r$;
