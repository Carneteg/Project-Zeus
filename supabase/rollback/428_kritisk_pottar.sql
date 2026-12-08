-- Återställ 428: byggplanernas pott bort; zeus_kritisk_kvar(text) och zeus_vaxel_kritisk_tak_guard_363() tillbaka till
-- 363:s källor (ordagrant ur 363, md5 487119dcead3d848b63ab051395943af och c53d0548a32146ec9b312702519d3637), och
-- beskrivningen av kritisk.kr_per_dygn tillbaka till 363:s. Värdet av kritisk.kr_per_dygn lämnas (ägarens inställning).
-- Varje källa ska vara 428:s eller redan 363:s, annars stoppar återställningen. Kan köras igen.

do $kalla_ater428$
declare f record;
begin
  for f in select * from (values ('public.zeus_kritisk_kvar(text)', '487119dcead3d848b63ab051395943af'),
                                 ('public.zeus_vaxel_kritisk_tak_guard_363()', 'c53d0548a32146ec9b312702519d3637')) v(signatur, md5_363)
  loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(f.signatur)
                     and (md5(pg_get_functiondef(p.oid)) = f.md5_363 or position('-- 428:' in pg_get_functiondef(p.oid)) > 0)) then
      raise exception 'zeus_spärr: återställningen av 428: % är varken 428:s eller 363:s; ingenting ändrat', f.signatur;
    end if;
  end loop;
end $kalla_ater428$;

-- 363:s källor (ordagrant ur supabase/migrations/363_kritisk_planering.sql).
create or replace function zeus_kritisk_kvar(p_workspace text default 'zeus')
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  v_tak numeric;
  v_ws uuid;
  v_fran timestamptz := date_trunc('day', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm';
  v_anvant numeric := 0;
  v_bundet numeric := 0;
begin
  -- 363: dygnets tak (kritisk.kr_per_dygn, 0-100 kr). Saknad, oläslig eller ogiltig inställning (inte ett tal i 0-100):
  -- taket 0.
  begin
    v_tak := (zeus_installning('kritisk.kr_per_dygn') #>> '{}')::numeric;
    if v_tak is null or not (v_tak >= 0 and v_tak <= 100) then
      v_tak := 0;
    end if;
  exception when others then
    v_tak := 0;
  end;
  select w.id into v_ws from zeus_workspaces w where w.slug = p_workspace;
  if v_ws is not null then
    -- Använt: arbetsytans Opus-rader i skriva sedan Stockholmsdygnets början, kritiska eller inte (reserverade med sitt
    -- värsta fall; hoppade räknas inte).
    select coalesce(sum(l.kostnad_sek), 0) into v_anvant from zeus_vaxel_log l
     where l.workspace_id = v_ws and l.klass = 'skriva' and l.provider = 'anthropic' and l.model = 'claude-opus-5-5'
       and l.status in ('reserverad', 'klar', 'fel', 'osaker') and l.created_at >= v_fran;
    -- Bundet: pågående utredningar låsta till Opus i arbetsytan, utredningens tak minus det den redan har använt av Opus
    -- i skriva (L5: samma rader som använt räknar, utan dygnsgränsen; det utredningen har använt i andra klasser dras
    -- inte av, så bundet blir aldrig mindre än det den kan använda i skriva enligt 261:s tak).
    select coalesce(sum(greatest(u.tak_sek - coalesce((select sum(x.kostnad_sek) from zeus_vaxel_log x
                                                         where x.task_id = u.task_id and x.klass = 'skriva'
                                                           and x.provider = 'anthropic' and x.model = 'claude-opus-5-5'
                                                           and x.status in ('reserverad', 'klar', 'fel', 'osaker')), 0), 0)), 0)
      into v_bundet
      from zeus_utredning u left join agent_tasks t on t.id = u.task_id
     where u.status = 'pagar' and u.leverantor = 'anthropic' and u.modell = 'claude-opus-5-5'
       and (t.workspace_id = v_ws or (u.task_id is null and p_workspace = 'zeus'));
  end if;
  return jsonb_build_object('tak', v_tak, 'anvant', v_anvant, 'bundet', v_bundet,
                            'kvar', case when v_ws is null then 0 else greatest(v_tak - v_anvant - v_bundet, 0) end,
                            'tillat', v_ws is not null and v_anvant + v_bundet < v_tak, 'dygn_fran', v_fran);
end $$;
revoke all on function zeus_kritisk_kvar(text) from public, anon, authenticated, service_role;
grant execute on function zeus_kritisk_kvar(text) to service_role;

create or replace function zeus_vaxel_kritisk_tak_guard_363()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v jsonb;
  v_slug text;
begin
  if new.status is distinct from 'reserverad' or new.klass is distinct from 'skriva' or new.provider is distinct from 'anthropic'
     or new.model is distinct from 'claude-opus-5-5' or new.topp is not true then
    return new;
  end if;
  if new.task_id is not null and exists (select 1 from zeus_utredning u where u.task_id = new.task_id and u.status = 'pagar') then
    return new;
  end if;
  if exists (select 1 from zeus_model_locks k where k.workspace_id = new.workspace_id and k.giltig_till > now()
               and (k.klass = new.klass or k.klass is null)) then
    return new;
  end if;
  perform zeus_budget_globalt_lasa();  -- redan taget av zeus_vaxel_z_modelbudget_guard (146)
  begin
    select w.slug into v_slug from zeus_workspaces w where w.id = new.workspace_id;
    v := zeus_kritisk_kvar(v_slug);
  exception when others then
    v := null;
  end;
  if v is null or coalesce((v ->> 'anvant')::numeric, 0) + coalesce((v ->> 'bundet')::numeric, 0)
                  + coalesce(new.kostnad_sek, 0) > coalesce((v ->> 'tak')::numeric, 0) then
    raise exception 'budget_spärr: Opus i skriva har dygnets tak % kr (kritisk.kr_per_dygn, 363); använt % kr, bundet % kr, anropet upp till % kr',
      coalesce(v ->> 'tak', '?'), coalesce(v ->> 'anvant', '?'), coalesce(v ->> 'bundet', '?'), round(coalesce(new.kostnad_sek, 0), 4);
  end if;
  return new;
end $$;
revoke all on function zeus_vaxel_kritisk_tak_guard_363() from public, anon, authenticated, service_role;

drop function if exists zeus_selftest_kritisk_pottar_428();
drop function if exists zeus_kritisk_kvar_bygg(text);
drop function if exists zeus_kritisk_byggplan_428(uuid);
delete from zeus_installningar where nyckel = 'kritisk.bygg_kr_per_dygn';
update zeus_installningar set updated_at = now(),
  beskrivning = 'Kritisk planering (363): högst så många kronor per arbetsyta och Stockholmsdygn för Opus i klassen skriva, kritisk eller inte (planering, omplanering och utredningar märks kritiska; Växeln går då till toppmodellerna först), räknat ur zeus_vaxel_log, plus det pågående utredningar låsta till Opus kan använda. När taket är nått skickar arbetaren inte kritisk, utredningarna väljer inte Opus och en toppreservation för Opus nekas (Växeln tar nästa modell). Utredningar får Opus först när taket är minst lika stort som utredningens tak (utredning.tak_sek); med standardvärdena 25 kr och 20 kr får de Opus (Tobias 2026-11-26), med 15 kr och 20 kr aldrig. 0 stänger av; en oläslig inställning ger 0.'
 where nyckel = 'kritisk.kr_per_dygn' and beskrivning like 'Loopernas pott (363, delad i 428%';

do $efter_ater428$
begin
  if md5(pg_get_functiondef('public.zeus_kritisk_kvar(text)'::regprocedure)) <> '487119dcead3d848b63ab051395943af'
     or md5(pg_get_functiondef('public.zeus_vaxel_kritisk_tak_guard_363()'::regprocedure)) <> 'c53d0548a32146ec9b312702519d3637' then
    raise exception 'zeus_spärr: återställningen av 428: källorna är inte 363:s efter återställningen';
  end if;
end $efter_ater428$;
