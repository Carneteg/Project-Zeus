-- 147: arbetsläget i Kommandobryggan (Tobias 2026-10-22: "jag skulle vilja se tydligt vad som görs och vad
-- som är på halt eller väntar på något annat").
--
--   zeus_arbetslage            en rad per PR eller steg: läge, ansvarig, vad det väntar på och nästa steg,
--                              PR:ens läge och CI på dess head. Skrivs bara av zeus_arbetslage_synk.
--   zeus_arbetslage_synk       exekverarens enda väg in (service_role): en ögonblicksbild per källa.
--                              Rader från samma källa som inte finns i bilden tas bort; inga andra.
--                              Källan är synkskriptet scripts/arbetslage_synk.py (GitHub-PR:er och
--                              docs/arbetslage.json), kört av ett schemalagt jobb med GitHubs egen token.
--
-- Bara ägaren läser. Ingen pengar, inga mandat, inga flaggor; tabellen styr inget i Zeus.

create table zeus_arbetslage (
  nyckel text primary key check (nyckel ~ '^[a-z0-9][a-z0-9_-]{0,63}$'),
  typ text not null check (typ in ('pr', 'steg')),
  lage text not null check (lage in ('pagar', 'vantar', 'stoppad', 'ej_paborjad', 'klar')),
  sak text not null check (length(sak) between 1 and 200),
  omrade text check (omrade is null or length(omrade) <= 100),
  ansvarig text not null check (ansvarig in ('claude', 'codex', 'tobias')),
  vantar_pa text check (vantar_pa is null or length(vantar_pa) <= 300),
  nasta text check (nasta is null or length(nasta) <= 300),
  pr int check (pr is null or pr > 0),
  pr_lage text check (pr_lage is null or pr_lage in ('oppen', 'utkast', 'mergad', 'stangd')),
  ci text check (ci is null or ci in ('gron', 'rod', 'kor', 'okand')),
  head_sha text check (head_sha is null or head_sha ~ '^[0-9a-f]{40}$'),
  lank text check (lank is null or lank ~ '^https://github\.com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+$'),
  ordning int not null default 0,
  kalla text not null check (kalla ~ '^[a-z0-9][a-z0-9_-]{0,39}$'),
  andrad_at timestamptz,
  synkad_at timestamptz not null,
  check ((typ = 'pr') = (pr is not null)),
  check (typ = 'steg' or lank is not null)
);
create index zeus_arbetslage_lage on zeus_arbetslage (lage, ordning);
comment on table zeus_arbetslage is
  'Arbetsläget (147): vad som görs, väntar eller är stoppat. Ögonblicksbild från synkskriptet; styr inget i Zeus.';

create or replace function zeus_arbetslage_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if coalesce(current_setting('zeus.arbetslage_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: arbetsläget skrivs bara av zeus_arbetslage_synk';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end $$;
create trigger zeus_arbetslage_guard before insert or update or delete on zeus_arbetslage
  for each row execute function zeus_arbetslage_guard();
create trigger zeus_arbetslage_trunc before truncate on zeus_arbetslage
  for each statement execute function zeus_arbetslage_guard();

-- En ögonblicksbild från en källa: varje rad prövas, raderna skrivs, och källans rader som inte längre
-- finns tas bort. En ogiltig rad stoppar hela bilden (inget skrivs). Högst 200 rader per bild.
create or replace function zeus_arbetslage_synk(p_kalla text, p_rader jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r jsonb;
  v_nycklar text[] := '{}';
  v_skrivna int := 0;
  v_borttagna int;
  v_nu timestamptz := now();
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara synkjobbet skriver arbetsläget';
  end if;
  if coalesce(p_kalla, '') !~ '^[a-z0-9][a-z0-9_-]{0,39}$' then
    raise exception 'zeus_spärr: ogiltig källa';
  end if;
  if jsonb_typeof(p_rader) is distinct from 'array' or jsonb_array_length(p_rader) > 200 then
    raise exception 'zeus_spärr: raderna är en lista med högst 200 poster';
  end if;
  perform set_config('zeus.arbetslage_fn', '1', true);
  for r in select * from jsonb_array_elements(p_rader) loop
    if jsonb_typeof(r) <> 'object' or exists (select 1 from jsonb_object_keys(r) k where k not in
         ('nyckel', 'typ', 'lage', 'sak', 'omrade', 'ansvarig', 'vantar_pa', 'nasta', 'pr', 'pr_lage', 'ci',
          'head_sha', 'lank', 'ordning', 'andrad_at')) then
      raise exception 'zeus_spärr: en rad har okända fält';
    end if;
    if (r ->> 'nyckel') = any(v_nycklar) then
      raise exception 'zeus_spärr: nyckeln % finns två gånger i bilden', r ->> 'nyckel';
    end if;
    if exists (select 1 from zeus_arbetslage where nyckel = r ->> 'nyckel' and kalla <> p_kalla) then
      raise exception 'zeus_spärr: nyckeln % hör till en annan källa', r ->> 'nyckel';
    end if;
    v_nycklar := v_nycklar || (r ->> 'nyckel');
    insert into zeus_arbetslage (nyckel, typ, lage, sak, omrade, ansvarig, vantar_pa, nasta, pr, pr_lage, ci,
                                 head_sha, lank, ordning, kalla, andrad_at, synkad_at)
    values (r ->> 'nyckel', r ->> 'typ', r ->> 'lage', r ->> 'sak', nullif(r ->> 'omrade', ''), r ->> 'ansvarig',
            nullif(r ->> 'vantar_pa', ''), nullif(r ->> 'nasta', ''), (r ->> 'pr')::int, r ->> 'pr_lage', r ->> 'ci',
            r ->> 'head_sha', r ->> 'lank', coalesce((r ->> 'ordning')::int, 0), p_kalla,
            (r ->> 'andrad_at')::timestamptz, v_nu)
    on conflict (nyckel) do update set
      typ = excluded.typ, lage = excluded.lage, sak = excluded.sak, omrade = excluded.omrade,
      ansvarig = excluded.ansvarig, vantar_pa = excluded.vantar_pa, nasta = excluded.nasta, pr = excluded.pr,
      pr_lage = excluded.pr_lage, ci = excluded.ci, head_sha = excluded.head_sha, lank = excluded.lank,
      ordning = excluded.ordning, andrad_at = excluded.andrad_at, synkad_at = excluded.synkad_at;
    v_skrivna := v_skrivna + 1;
  end loop;
  delete from zeus_arbetslage where kalla = p_kalla and not (nyckel = any(v_nycklar));
  get diagnostics v_borttagna = row_count;
  perform set_config('zeus.arbetslage_fn', '', true);
  return jsonb_build_object('kalla', p_kalla, 'skrivna', v_skrivna, 'borttagna', v_borttagna, 'synkad_at', v_nu);
end $$;

alter table zeus_arbetslage enable row level security;
create policy zeus_arbetslage_agare on zeus_arbetslage for select to authenticated using (public.is_admin());
revoke all on zeus_arbetslage from public, anon, authenticated, service_role;
grant select on zeus_arbetslage to authenticated;

revoke all on function zeus_arbetslage_guard() from public, anon, authenticated, service_role;
revoke all on function zeus_arbetslage_synk(text, jsonb) from public, anon, authenticated;
grant execute on function zeus_arbetslage_synk(text, jsonb) to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_arbetslage();  Allt rullas tillbaka.
-- Inte security definer: testet byter roll för att pröva RLS som en vanlig användare (som 140).
create or replace function zeus_selftest_arbetslage()
returns table (test text, ok boolean, detalj text)
language plpgsql set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  pr jsonb := '{"nyckel": "selftest-pr-1", "typ": "pr", "lage": "vantar", "sak": "Självtest", "ansvarig": "claude",
                "vantar_pa": "Merge", "pr": 99999, "pr_lage": "utkast", "ci": "gron",
                "lank": "https://github.com/Carneteg/Project-Zeus/pull/99999", "ordning": 1}';
  steg jsonb := '{"nyckel": "selftest-steg", "typ": "steg", "lage": "stoppad", "sak": "Köra i drift", "ansvarig": "tobias",
                  "vantar_pa": "Ditt ja", "ordning": 2}';
  svar jsonb;
  msg text;
  n int;
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', agent_claims, true);
    svar := zeus_arbetslage_synk('selftest', jsonb_build_array(pr, steg));
    if (svar ->> 'skrivna')::int <> 2 or (select count(*) from zeus_arbetslage where kalla = 'selftest') <> 2 then
      msg := 'bilden skrevs inte: ' || svar::text;
    end if;
    -- Nästa bild utan steget tar bort det; PR:en uppdateras.
    svar := zeus_arbetslage_synk('selftest', jsonb_build_array(pr || '{"lage": "klar", "pr_lage": "mergad"}'));
    if msg is null and ((svar ->> 'borttagna')::int <> 1
        or (select lage from zeus_arbetslage where nyckel = 'selftest-pr-1') <> 'klar'
        or exists (select 1 from zeus_arbetslage where nyckel = 'selftest-steg')) then
      msg := 'nästa bild ersatte inte den förra';
    end if;
    -- En ogiltig rad stoppar hela bilden.
    for n in 1..4 loop
      begin
        case n
          when 1 then perform zeus_arbetslage_synk('selftest', jsonb_build_array(pr || '{"lage": "kanske"}'));
          when 2 then perform zeus_arbetslage_synk('selftest', jsonb_build_array(pr || '{"lank": "https://evil.example/pull/1"}'));
          when 3 then perform zeus_arbetslage_synk('selftest', jsonb_build_array(pr || '{"extra": 1}'));
          else perform zeus_arbetslage_synk('annan', jsonb_build_array(pr));
        end case;
        if msg is null then msg := 'ogiltig bild ' || n || ' släpptes igenom'; end if;
      exception when others then null;
      end;
    end loop;
    if msg is null and (select lage from zeus_arbetslage where nyckel = 'selftest-pr-1') <> 'klar' then
      msg := 'en nekad bild ändrade raden';
    end if;
    perform set_config('request.jwt.claims', '', true);
    begin
      insert into zeus_arbetslage (nyckel, typ, lage, sak, ansvarig, kalla, synkad_at)
      values ('selftest-direkt', 'steg', 'pagar', 'x', 'claude', 'selftest', now());
      if msg is null then msg := 'en direkt skrivning släpptes igenom'; end if;
    exception when others then null;
    end;
    -- Bara ägaren läser.
    perform set_config('request.jwt.claims', owner_claims, true);
    set local role authenticated;
    n := (select count(*) from zeus_arbetslage where kalla = 'selftest');
    reset role;
    if msg is null and n <> 1 then msg := 'ägaren ser inte arbetsläget'; end if;
    perform set_config('request.jwt.claims', other_claims, true);
    set local role authenticated;
    n := (select count(*) from zeus_arbetslage where kalla = 'selftest');
    reset role;
    if msg is null and n <> 0 then msg := 'någon annan ser arbetsläget'; end if;
    perform set_config('request.jwt.claims', other_claims, true);
    begin
      perform zeus_arbetslage_synk('selftest', '[]');
      if msg is null then msg := 'en webbläsarroll skrev arbetsläget'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    reset role;
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'arbetsläge: ögonblicksbild per källa, ogiltig bild nekas helt, bara synk skriver, bara ägaren läser';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: synken bara för service_role, ingen direkt skrivning';
  ok := has_function_privilege('service_role', 'zeus_arbetslage_synk(text,jsonb)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_arbetslage_synk(text,jsonb)', 'execute')
    and not has_function_privilege('anon', 'zeus_arbetslage_synk(text,jsonb)', 'execute')
    and not has_table_privilege('authenticated', 'zeus_arbetslage', 'insert')
    and not has_table_privilege('service_role', 'zeus_arbetslage', 'insert')
    and not has_table_privilege('anon', 'zeus_arbetslage', 'select');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke all on function zeus_selftest_arbetslage() from public, anon, authenticated, service_role;
