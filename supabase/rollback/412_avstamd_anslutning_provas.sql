-- Återställ 412: zeus_tekniska_kort_403 får tillbaka 403:s källa (md5 a72c81987ddb6034d5094b4c59f0ce62), och 412:s
-- funktioner tas bort. Källan ska vara 412:s eller redan 403:s, annars ändras ingenting. Inga rader ändras; ett kort som
-- 412 redan flyttat till ready_to_probe står kvar där (273:s vanliga väg). Kan köras igen.
do $ater412$
declare
  v_src text;
begin
  select p.prosrc into v_src from pg_proc p where p.oid = to_regprocedure('public.zeus_tekniska_kort_403()');
  if v_src is null then
    raise exception 'återställning 412: zeus_tekniska_kort_403 saknas; ingenting ändrat.';
  end if;
  if position('zeus_avstamda_anslutningar_412()' in v_src) = 0 and md5(v_src) <> 'a72c81987ddb6034d5094b4c59f0ce62' then
    raise exception 'återställning 412: zeus_tekniska_kort_403 är varken 412:s eller 403:s (md5 %); ingenting ändrat.', md5(v_src);
  end if;
end $ater412$;

create or replace function public.zeus_tekniska_kort_403()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r record;
  v jsonb;
  v_avst int := 0;
  v_cockpit int := 0;
  v_utredning int := 0;
  v_fel int := 0;
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: svepet för tekniska kort körs bara av pulsen (403)';
  end if;
  if zeus_avstamning_troskel_403() > 0 then
    for r in select l.id from zeus_vaxel_log l
              where l.status = 'osaker' and l.kostnad_sek < zeus_avstamning_troskel_403()
              order by l.created_at limit 50 loop
      begin
        v := zeus_avstamning_auto_403(r.id);
        if (v ->> 'avstamd')::boolean then
          v_avst := v_avst + 1;
        end if;
      exception when others then
        v_fel := v_fel + 1;
        insert into agent_events (event_type, data)
        values ('tekniska_kort403_fel', jsonb_build_object('del', 'avstamning', 'anrop_id', r.id, 'fel', left(sqlerrm, 300)));
      end;
    end loop;
  end if;
  begin
    v_cockpit := zeus_cockpit_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'cockpit', 'fel', left(sqlerrm, 300)));
  end;
  begin
    v_utredning := zeus_utredning_kort_403();
  exception when others then
    v_fel := v_fel + 1;
    insert into agent_events (event_type, data)
    values ('tekniska_kort403_fel', jsonb_build_object('del', 'utredning', 'fel', left(sqlerrm, 300)));
  end;
  v := jsonb_build_object('avstamda', v_avst, 'cockpit', v_cockpit, 'utredning', v_utredning, 'fel', v_fel);
  if v_avst + v_cockpit + v_utredning + v_fel > 0 then
    insert into agent_events (event_type, data) values ('tekniska_kort_403', v);
  end if;
  return v;
end $$;
revoke all on function public.zeus_tekniska_kort_403() from public, anon, authenticated, service_role;

drop function if exists public.zeus_selftest_avstamd_anslutning_412();
drop function if exists public.zeus_avstamda_anslutningar_412();
