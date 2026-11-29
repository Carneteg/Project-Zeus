-- Återställning av 373 (granskarprov i återprovskedjan). Körs med psql -1.
-- Ger exakt före-läget för funktionerna: 273:s zeus_modellanslutning_slutfor och zeus_modellanslutning_kandidat (källan
-- ordagrant ur 273, samma ägare, ACL och search_path), och 373:s zeus_granskarprov_version, zeus_granskarprov_bestall och
-- zeus_selftest_granskarprov_368 tas bort.
--   zeus_modellanslutning_slutfor(uuid,uuid,boolean)           a6e715dcecf86d8e011b9e34770890cb -> 918de89c4bc3ea5635dc53da4cb6249f
--   zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)   31099423ff07119f5320d3477c9a141e -> 7709f06b2742c69a8803afca9792adbc
--   zeus_granskarprov_version(text,text)                       8decb6b6a6769d2df99c0c1d18d413e6 -> finns inte
--   zeus_granskarprov_bestall(text,text)                       3e39cba41057168564acac36803e5138 -> finns inte
--   zeus_selftest_granskarprov_368()                           00da5663bed1c8fdb6caaf423ca8196a -> finns inte
-- Rader som 373 har skrivit eller ändrat står kvar och ändras inte tillbaka:
--   - godkännandena i zeus_modell_godkannande (klass granska, promptversion 'granskarprov-v1 pris ...'), godkända och
--     underkända, med klarade och totalt;
--   - anslutningsraderna i arbetsytan zeus som beställningen har skapat (klass granska, förmåga tools) eller gjort redo
--     (status ready_to_probe, manual_probe, next_probe_at, signal_at, den aktuella nyckeln bunden, blocked_step), och
--     de prov och statusbyten som 273:s kedja har gjort med dem (available, unavailable eller reconcile);
--   - kvittona i zeus_vaxel_log med prompt_version granskarprov-v1.
-- En rad som står som ready_to_probe provas av 273:s kedja också efter återställningen; ska den inte det pausas den av
-- ägaren i Kommandobryggan. Efter återställningen
-- godtar 273:s kandidatgrind ett godkänt granskarprov utan att pröva provets version eller priset; ska det inte gälla
-- sätts godkand = false för de raderna för hand. Växeln med provets recovery.ts fortsätter att skicka granskningsprovet för
-- klassen granska; med 273:s slutfor avgör då granskningens utfall anslutningens status (ett underkänt granskarprov gör
-- anslutningen otillgänglig), så Växeln återställs också om 373 återställs.

-- ================================================================ kontroll överst
do $kalla373r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)', 'a6e715dcecf86d8e011b9e34770890cb', '918de89c4bc3ea5635dc53da4cb6249f'),
      ('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)', '31099423ff07119f5320d3477c9a141e', '7709f06b2742c69a8803afca9792adbc')) x(fn, efter, fore) loop
    if md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter
       and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.fore then
      raise exception 'zeus_spärr: återställning 373: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
  end loop;
  for r in select * from (values
      ('public.zeus_granskarprov_version(text,text)', '8decb6b6a6769d2df99c0c1d18d413e6'),
      ('public.zeus_granskarprov_bestall(text,text)', '3e39cba41057168564acac36803e5138'),
      ('public.zeus_selftest_granskarprov_368()', '00da5663bed1c8fdb6caaf423ca8196a')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: återställning 373: % har en annan källa än 373:s. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kalla373r$;

-- ================================================================ 273:s källa, ordagrant
create or replace function zeus_modellanslutning_slutfor(p_probe uuid,p_anrop_id uuid,p_capability_ok boolean default false)
returns jsonb language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;c zeus_modellanslutningar;l zeus_vaxel_log;good boolean;uncertain boolean;
begin
  perform zeus_modellanslutning_service();
  select * into p from zeus_modellanslutning_prov where id=p_probe;
  select * into c from zeus_modellanslutningar where id=p.connection_id for update;
  select * into p from zeus_modellanslutning_prov where id=p_probe for update;
  select * into l from zeus_vaxel_log where id=p_anrop_id;
  if p.id is null or p.status not in ('transport','reconcile') or p.anrop_id is distinct from p_anrop_id or l.id is null
    or (l.workspace_id,l.provider,l.model,l.klass,l.idempotency_key)
      is distinct from(c.workspace_id,c.provider,c.model,c.klass,'connection-probe:'||p.id) then
    raise exception 'zeus_spärr: kontrollprovets kvitto matchar inte';end if;
  uncertain:=l.status in ('reserverad','osaker') or l.kostnad_sek is null;
  good:=l.status='klar' and l.kostnad_sek>=0 and l.tokens_out>0 and p_capability_ok is true
    and c.status='probing' and c.version=p.connection_version and p.lease_until>now()
    and zeus_modellanslutning_nyckel_gallande(c.id);
  update zeus_modellanslutning_prov set status=case when uncertain then 'reconcile' when good then 'success' else 'failed' end,
    capability_ok=p_capability_ok,finished_at=case when uncertain then null else now() end where id=p.id;
  update zeus_modellanslutningar set
    status=case when status='paused' then 'paused' when uncertain then 'reconcile' when good then 'available' else 'unavailable' end,
    next_probe_at=case when status='paused' or uncertain or good then null else
      zeus_modellanslutning_nasta(reason,provider_reset_at,owner_reset_at,temporary_attempts,now(),p.claimed_at) end,
    last_success_at=case when good then l.created_at else last_success_at end,
    blocked_step=case when uncertain then 'Avstämning av möjlig verkställighet eller kostnad'
      when good then null when status='paused' then 'Anslutningen är pausad av ägaren'
      else 'Kontrollprovet verifierade inte förmågan' end,
    version=version+1,updated_at=now() where id=c.id;
  return jsonb_build_object('available',coalesce(good,false),'reconcile',uncertain);
end $$;
revoke all on function zeus_modellanslutning_slutfor(uuid,uuid,boolean) from public,anon,authenticated,service_role;
grant execute on function zeus_modellanslutning_slutfor(uuid,uuid,boolean) to service_role;

create or replace function zeus_modellanslutning_kandidat(p_workspace uuid,p_provider text,p_model text,p_klass text,p_task uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare eligible boolean;o zeus_byggorder;
begin
  perform zeus_modellanslutning_service();
  select exists(select 1 from zeus_modell_godkannande g
    join zeus_model_prices_idag mp on mp.provider=g.provider and mp.model=g.model and mp.aktiv
    join zeus_providers p on p.id=g.provider and p.aktiv
    join zeus_workspaces w on w.id=p_workspace and w.status='aktiv' and w.vaxel_pa and g.provider=any(w.tillatna_leverantorer)
    where g.klass=p_klass and g.provider=p_provider and g.model=p_model and g.godkand
      and p_provider=any(zeus_vaxel_implementerade()) and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
      and exists(select 1 from zeus_routing where klass=p_klass and provider=p_provider and model=p_model)
      and exists(select 1 from zeus_vaxel_log l where l.klass=p_klass and l.provider=p_provider
        and l.model=p_model and l.status='klar' and l.kostnad_sek is not null and l.tokens_out>0)) into eligible;
  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
      and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
  end if;
  if p_task is not null and not exists(select 1 from agent_tasks where id=p_task and workspace_id=p_workspace) then eligible:=false;end if;
  return jsonb_build_object('allowed',coalesce(eligible,false));
end $$;
revoke all on function zeus_modellanslutning_kandidat(uuid,text,text,text,uuid) from public,anon,authenticated;
grant execute on function zeus_modellanslutning_kandidat(uuid,text,text,text,uuid) to service_role;

-- ================================================================ 373:s nya funktioner
drop function if exists public.zeus_selftest_granskarprov_368();
drop function if exists public.zeus_granskarprov_bestall(text, text);
drop function if exists public.zeus_granskarprov_version(text, text);

-- ================================================================ kontroll efteråt
do $efter373r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_modellanslutning_slutfor(uuid,uuid,boolean)', '918de89c4bc3ea5635dc53da4cb6249f'),
      ('public.zeus_modellanslutning_kandidat(uuid,text,text,text,uuid)', '7709f06b2742c69a8803afca9792adbc')) x(fn, fore) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.fore and p.prosecdef and pg_get_userbyid(p.proowner) = 'postgres'
                     and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                     and p.proconfig = array['search_path=public']) then
      raise exception 'zeus_spärr: återställning 373: % har inte 273:s källa, ägare, ACL och search_path', r.fn;
    end if;
  end loop;
  if to_regprocedure('public.zeus_granskarprov_version(text,text)') is not null
     or to_regprocedure('public.zeus_granskarprov_bestall(text,text)') is not null
     or to_regprocedure('public.zeus_selftest_granskarprov_368()') is not null then
    raise exception 'zeus_spärr: återställning 373: en av 373:s funktioner finns kvar';
  end if;
end $efter373r$;
