-- 182: Utkast till kompletteringen av ett ofullständigt underlag (Tobias 2026-10-30, punkt 4:
-- "låt Zeus föreslå svar på det som saknas").
--
-- När analysagenten markerar ett underlag ofullständigt får den också lämna ett utkast per
-- saknat fält: det den fann i underlaget eller i sin egen sökning, skrivet som förslag. Utkasten
-- sparas på underlaget och visas för ägaren i Komplettera-rutan, där Tobias rättar och skickar.
-- Ett utkast är aldrig belägg: idékortet skapas först när kompletteringen har analyserats.
--
--   zeus_ide_underlag.utkast           jsonb {fält: text}, bara saknade fält, högst 2 000 tecken per text
--   zeus_ide_underlag_ofullstandigt     ny form (p_task, p_saknas, p_utkast); den gamla formen med två
--                                       argument finns kvar och sparar inga utkast
--   zeus_ide_underlag_status            får kolumnen utkast sist (bara ägaren, som förut)
--   zeus_selftest_underlag_utkast()     prov, allt rullas tillbaka

alter table zeus_ide_underlag add column if not exists utkast jsonb
  check (utkast is null or (jsonb_typeof(utkast) = 'object' and length(utkast::text) <= 20000));

create or replace function zeus_ide_underlag_ofullstandigt(p_task uuid, p_saknas text[], p_utkast jsonb)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_id uuid;
  v_saknas text[];
  v_utkast jsonb := '{}'::jsonb;
  k text;
  v jsonb;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren rapporterar ett ofullständigt underlag';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running') or t.goal !~ '\[IDÉUNDERLAG\]' then
    raise exception 'zeus_spärr: bara ett pågående uppdrag för ett underlag';
  end if;
  if coalesce(cardinality(p_saknas), 0) = 0
     or not (p_saknas <@ array['titel', 'problem', 'malgrupp', 'efterfragan', 'konkurrenter',
                               'intaktsmodell', 'kostnad', 'risker', 'stoppvillkor']) then
    raise exception 'zeus_spärr: ange de fält som saknas, bara fältnamn';
  end if;
  v_saknas := (select array_agg(distinct s order by s) from unnest(p_saknas) s);
  if p_utkast is not null and jsonb_typeof(p_utkast) <> 'null' then
    if jsonb_typeof(p_utkast) <> 'object' then
      raise exception 'zeus_spärr: utkasten ska vara ett objekt {fält: text}';
    end if;
    for k, v in select * from jsonb_each(p_utkast) loop
      if not (k = any (v_saknas)) then
        raise exception 'zeus_spärr: utkast bara för fält som saknas (%)', left(k, 40);
      end if;
      if jsonb_typeof(v) <> 'string' or length(btrim(v #>> '{}')) not between 1 and 2000 then
        raise exception 'zeus_spärr: ett utkast är en text på 1–2 000 tecken (%)', k;
      end if;
      v_utkast := v_utkast || jsonb_build_object(k, btrim(v #>> '{}'));
    end loop;
  end if;
  select id into v_id from zeus_ide_underlag where task_id = p_task and status = 'vantar';
  if v_id is null then
    raise exception 'zeus_spärr: underlaget har redan sitt utfall';
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  update zeus_ide_underlag set status = 'ofullstandigt', saknas = v_saknas,
         utkast = nullif(v_utkast, '{}'::jsonb)
   where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'status', 'ofullstandigt',
                            'utkast', (select count(*) from jsonb_object_keys(v_utkast)));
end $$;

revoke all on function zeus_ide_underlag_ofullstandigt(uuid, text[], jsonb) from public, anon, authenticated;
grant execute on function zeus_ide_underlag_ofullstandigt(uuid, text[], jsonb) to service_role;

-- Den gamla formen (110) sparar inga utkast; samma kontroller via den nya.
create or replace function zeus_ide_underlag_ofullstandigt(p_task uuid, p_saknas text[])
returns jsonb
language sql security definer set search_path = public as $$
  select zeus_ide_underlag_ofullstandigt(p_task, p_saknas, null::jsonb) - 'utkast';
$$;

revoke all on function zeus_ide_underlag_ofullstandigt(uuid, text[]) from public, anon, authenticated;
grant execute on function zeus_ide_underlag_ofullstandigt(uuid, text[]) to service_role;

create or replace view zeus_ide_underlag_status with (security_invoker = true) as
select u.id as underlag_id, u.filnamn, u.typ, u.storlek, u.status, u.saknas, u.ide_id,
       t.status as uppdrag_status,
       case when u.status <> 'vantar' then u.status
            when t.status in ('failed', 'cancelled') then 'misslyckad'
            when t.status = 'completed' then 'utan_ide'
            else 'analyseras' end as lage,
       u.created_at, u.updated_at, u.utkast
  from zeus_ide_underlag u
  left join agent_tasks t on t.id = u.task_id;

revoke all on zeus_ide_underlag_status from anon;
grant select on zeus_ide_underlag_status to authenticated;

-- Kör: select * from zeus_selftest_underlag_utkast();  Allt rullas tillbaka.
create or replace function zeus_selftest_underlag_utkast()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  sokvag text := gen_random_uuid() || '/utkastprov.md';
  msg text;
  svar jsonb;
  u uuid;
  tid uuid;
begin
  msg := null;
  begin
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, null);
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    update agent_tasks set status = 'running' where id = tid;
    begin
      perform zeus_ide_underlag_ofullstandigt(tid, array['malgrupp'], '{"malgrupp": "Byråer"}'::jsonb);
      msg := 'ägaren fick spara utkast som exekveraren';
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['malgrupp'], '{"kostnad": "100 kr"}'::jsonb);
        msg := 'ett utkast för ett fält som inte saknas godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['malgrupp'], jsonb_build_object('malgrupp', repeat('x', 2001)));
        msg := 'ett för långt utkast godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      begin
        perform zeus_ide_underlag_ofullstandigt(tid, array['malgrupp'], '{"malgrupp": {"text": "inbäddat"}}'::jsonb);
        msg := 'ett utkast som inte är text godtogs';
      exception when others then null;
      end;
    end if;
    if msg is null then
      svar := zeus_ide_underlag_ofullstandigt(tid, array['malgrupp', 'kostnad'],
                '{"malgrupp": "  Byråer med 5–20 utvecklare. ", "kostnad": "Cirka 300 kr i modeller per månad."}'::jsonb);
      if (svar ->> 'utkast')::int <> 2
         or (select utkast ->> 'malgrupp' from zeus_ide_underlag where id = u) <> 'Byråer med 5–20 utvecklare.' then
        msg := 'utkasten sparades fel: ' || svar::text;
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      if (select utkast ->> 'kostnad' from zeus_ide_underlag_status where underlag_id = u)
           is distinct from 'Cirka 300 kr i modeller per månad.' then
        msg := 'ägaren ser inte utkasten i vyn';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekveraren sparar utkast bara för saknade fält, som text, och ägaren ser dem';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    update zeus_installningar set varde = to_jsonb(least(20, (select count(*) from zeus_ide_underlag
                                                            where created_at > now() - interval '24 hours') + 5))
     where nyckel = 'ide.underlag_per_dygn';
    insert into storage.objects (bucket_id, name, metadata)
    values ('zeus-ideunderlag', sokvag, '{"size": 1200, "mimetype": "text/markdown"}');
    perform set_config('request.jwt.claims', owner_claims, true);
    svar := zeus_ide_underlag_skicka(sokvag, null);
    u := (svar ->> 'underlag_id')::uuid;
    tid := (svar ->> 'task_id')::uuid;
    update agent_tasks set status = 'running' where id = tid;
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_ide_underlag_ofullstandigt(tid, array['efterfragan']);
    if svar ? 'utkast' or (select utkast from zeus_ide_underlag where id = u) is not null
       or (select status from zeus_ide_underlag where id = u) <> 'ofullstandigt' then
      msg := 'den gamla formen ändrade beteende: ' || svar::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'den gamla formen med två argument fungerar som förut, utan utkast';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: webbläsaren kan inte rapportera ofullständigt eller spara utkast';
  ok := not has_function_privilege('authenticated', 'zeus_ide_underlag_ofullstandigt(uuid,text[],jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_ide_underlag_ofullstandigt(uuid,text[],jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_ide_underlag_ofullstandigt(uuid,text[])', 'execute')
    and not has_table_privilege('anon', 'zeus_ide_underlag_status', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke all on function zeus_selftest_underlag_utkast() from public, anon, authenticated;
grant execute on function zeus_selftest_underlag_utkast() to service_role;
