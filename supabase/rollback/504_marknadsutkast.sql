do $kontroll$
begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_roller_svep_415()'::regprocedure)
      is distinct from '199969e85067e654e12d585c31f4beab' then raise exception '504: okänt rollsvep'; end if;
end $kontroll$;
create or replace function public.zeus_roller_svep_415()
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k record;
  r jsonb;
  v_lagt int := 0;
begin
  if not coalesce((zeus_installning('qa.automatisk') #>> '{}') = 'true', false) then
    return jsonb_build_object('qa', 0, 'hoppat', 'qa.automatisk');
  end if;
  for k in select x.order_id from zeus_projekt_leveranskvitton x
            where x.status = 'klar' and x.klar_at > now() - interval '7 days'
              and not exists (select 1 from zeus_qa_prov q where q.order_id = x.order_id and q.utfall <> 'nekad'
                                and q.kvitto_uppdaterad_at is not distinct from x.uppdaterad_at)
            order by x.klar_at limit 20 loop
    begin
      r := zeus_qa_vack_415(k.order_id, 'svep');
      if (r ->> 'lagt')::boolean then v_lagt := v_lagt + 1; end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('qa_fel', jsonb_build_object('order_id', k.order_id, 'orsak', left(sqlerrm, 300)));
    end;
  end loop;
  return jsonb_build_object('qa', v_lagt);
end $$;
drop function public.zeus_marknad_svep_504();
drop function public.zeus_marknad_svar_504(jsonb);
drop function public.zeus_selftest_marknad_504();
