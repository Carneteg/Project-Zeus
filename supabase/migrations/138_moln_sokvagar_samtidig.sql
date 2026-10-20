-- 138: Samtidiga identiska första sparningar av Zeus sökvägspolicy (137) blir idempotenta.
-- Codex-reviewn av 137 noterade att två samtidiga första sparningar av samma lista kunde ge
-- nyckelfel (23505) i stället för ny=false. 137 är redan installerad, därför en ny migration.
-- Bara funktionen byts; signatur, rättigheter, tabell och RLS är oförändrade.
-- Radräkningen läses med get diagnostics direkt efter insert: perform set_config nollställer FOUND.

create or replace function zeus_moln_zeus_sokvagar_satt(p_godkannande uuid, p_sokvagar text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare v text[]; befintlig text[]; p text; fel text; n int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren anger vilka filer ett Zeus-bygge får ändra';
  end if;
  if not exists (select 1 from zeus_bygggodkannanden where id = p_godkannande and status = 'giltig') then
    raise exception 'zeus_spärr: bygggodkännandet finns inte eller är återkallat';
  end if;
  if p_sokvagar is null or cardinality(p_sokvagar) not between 1 and 200 or array_position(p_sokvagar, null) is not null then
    raise exception 'zeus_spärr: ange mellan 1 och 200 filer';
  end if;
  v := array(select distinct x from unnest(p_sokvagar) x order by x);
  if cardinality(v) <> cardinality(p_sokvagar) then
    raise exception 'zeus_spärr: samma fil står flera gånger';
  end if;
  foreach p in array v loop
    fel := zeus_moln_sokvag_fel(p);
    if fel is not null then raise exception 'zeus_spärr: %: %', left(p, 80), fel; end if;
  end loop;
  select sokvagar into befintlig from zeus_moln_zeus_sokvagar where godkannande_id = p_godkannande;
  if found then
    if befintlig = v then
      return jsonb_build_object('godkannande_id', p_godkannande, 'sokvagar', to_jsonb(v), 'ny', false);
    end if;
    raise exception 'zeus_spärr: listan är fryst för godkännandet; en ny lista kräver ett nytt godkännande';
  end if;
  perform set_config('zeus.sokvagar_fn', '1', true);
  -- Två samtidiga första sparningar: den ena vinner, den andra läser vinnaren i stället för att få nyckelfel.
  insert into zeus_moln_zeus_sokvagar(godkannande_id, sokvagar) values (p_godkannande, v)
  on conflict (godkannande_id) do nothing;
  get diagnostics n = row_count;
  perform set_config('zeus.sokvagar_fn', '', true);
  if n = 0 then
    select sokvagar into befintlig from zeus_moln_zeus_sokvagar where godkannande_id = p_godkannande;
    if befintlig = v then
      return jsonb_build_object('godkannande_id', p_godkannande, 'sokvagar', to_jsonb(v), 'ny', false);
    end if;
    raise exception 'zeus_spärr: listan är fryst för godkännandet; en ny lista kräver ett nytt godkännande';
  end if;
  insert into agent_events(event_type, data) values ('moln_zeus_sokvagar_satt',
    jsonb_build_object('godkannande', p_godkannande, 'antal', cardinality(v)));
  return jsonb_build_object('godkannande_id', p_godkannande, 'sokvagar', to_jsonb(v), 'ny', true);
end $$;

revoke all on function zeus_moln_zeus_sokvagar_satt(uuid, text[]) from public, anon, authenticated, service_role;
grant execute on function zeus_moln_zeus_sokvagar_satt(uuid, text[]) to authenticated;

-- Självtest: rättigheter oförändrade och den sekventiella vägen oförändrad. Konkurrensfallet
-- (två sessioner) kan inte köras i en transaktion; det är bevisat lokalt och står i PR:en.
create function zeus_selftest_moln_sokvagar_samtidig()
returns table(test text, ok boolean, detalj text) language plpgsql set search_path = public as $$
declare msg text; src text;
begin
  msg := null;
  if has_function_privilege('service_role','zeus_moln_zeus_sokvagar_satt(uuid,text[])','execute')
     or has_function_privilege('anon','zeus_moln_zeus_sokvagar_satt(uuid,text[])','execute')
     or not has_function_privilege('authenticated','zeus_moln_zeus_sokvagar_satt(uuid,text[])','execute')
     or not (select prosecdef from pg_proc where oid='zeus_moln_zeus_sokvagar_satt(uuid,text[])'::regprocedure) then
    msg := 'rättigheter eller security definer ändrades';
  end if;
  test := 'ägar-RPC:ns rättigheter oförändrade'; ok := msg is null; detalj := coalesce(msg,'ok'); return next;
  select prosrc into src from pg_proc where oid='zeus_moln_zeus_sokvagar_satt(uuid,text[])'::regprocedure;
  msg := case when src !~ 'on conflict \(godkannande_id\) do nothing' or src !~ 'get diagnostics n = row_count'
              then 'konfliktvägen saknas' end;
  test := 'konflikt läser vinnaren i stället för nyckelfel'; ok := msg is null; detalj := coalesce(msg,'ok'); return next;
end $$;
revoke all on function zeus_selftest_moln_sokvagar_samtidig() from public, anon, authenticated, service_role;
