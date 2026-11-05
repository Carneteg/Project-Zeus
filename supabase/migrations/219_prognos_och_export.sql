-- 219: paritet v3 etapp B (Tobias 2026-11-04: "Ja, bygg etapp B"). Två läsningar för ägaren, inga nya
-- skrivvägar och ingen ändrad befintlig funktion.
--
-- 1. zeus_prognos_utfall: prognos mot utfall per projektcell ur zeus_forsok (204/205). Bara försök med både
--    prognos och utfall jämförs; testfall räknas aldrig. Vyn är security_invoker, så RLS på zeus_forsok
--    (ägaren läser) gäller. Portföljen i Kommandobryggan visar avvikelsen per cell.
-- 2. zeus_projekt_export(p_projekt): cellens data som ett JSON-dokument för nedladdning. Funktionen är
--    security invoker: den läser bara det RLS ger den inloggade, och den nekar alla utom ägaren. Stripe-kontots
--    id och rådata om besökare (zeus_projekt_besok) tas aldrig med; besöken finns som sjudagarssumma.
--    Varje tabell har ett tak på 2 000 rader och listas i "trunkerade" när taket nås.
-- 3. zeus_selftest_paritet_219() prövar vyn, exporten och rättigheterna i en återrullad transaktion.

-- ------------------------------------------------------------------ prognos mot utfall

create or replace view zeus_prognos_utfall with (security_invoker = true) as
select f.project_id,
       count(*)::int as forsok,
       (count(*) filter (where f.prognos_sek is not null and f.kostnad_sek is not null))::int as jamforda,
       round(coalesce(sum(f.prognos_sek) filter (where f.prognos_sek is not null and f.kostnad_sek is not null), 0), 4) as prognos_sek,
       round(coalesce(sum(f.kostnad_sek) filter (where f.prognos_sek is not null and f.kostnad_sek is not null), 0), 4) as utfall_sek,
       round(100 * (sum(f.kostnad_sek) filter (where f.prognos_sek is not null and f.kostnad_sek is not null)
                    - sum(f.prognos_sek) filter (where f.prognos_sek is not null and f.kostnad_sek is not null))
             / nullif(sum(f.prognos_sek) filter (where f.prognos_sek is not null and f.kostnad_sek is not null), 0), 1) as avvikelse_procent,
       round(coalesce(sum(f.prognos_min) filter (where f.prognos_min is not null and f.minuter is not null), 0), 2) as prognos_min,
       round(coalesce(sum(f.minuter) filter (where f.prognos_min is not null and f.minuter is not null), 0), 2) as utfall_min,
       round(coalesce(sum(f.kostnad_sek), 0), 4) as kostnad_totalt_sek,
       max(f.skapad_at) as senast
  from zeus_forsok f
 where f.project_id is not null and not coalesce(f.testfall, false)
 group by f.project_id;

revoke all on zeus_prognos_utfall from public, anon;
grant select on zeus_prognos_utfall to authenticated, service_role;

-- ------------------------------------------------------------------ export

create or replace function zeus_projekt_export(p_projekt uuid)
returns jsonb language plpgsql stable security invoker set search_path = public as $$
declare
  v_tak constant int := 2000;
  v_tab jsonb := '{}'::jsonb;
  v_trunk text[] := '{}';
  v_proj jsonb;
  v_rader jsonb;
  v_antal int;
  t record;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'zeus_spärr: bara ägaren exporterar ett projekt';
  end if;
  select to_jsonb(p) - 'stripe_account_id' into v_proj from board_projects p where p.id = p_projekt;
  if v_proj is null then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  for t in select * from (values
      ('mandat', 'zeus_projektmandat', 'godkand_at'),
      ('byggplaner', 'zeus_byggplaner', 'version'),
      ('byggordrar', 'zeus_byggorder', 'created_at'),
      ('forsok', 'zeus_forsok', 'skapad_at'),
      ('tillagg', 'zeus_projekt_tillagg', 'created_at'),
      ('overstyrningar', 'zeus_overstyrningar', 'skapad_at'),
      ('kodaterstallningar', 'zeus_kod_aterstallningar', 'skapad_at'),
      ('projektfiler', 'zeus_projektfiler', 'skapad'),
      ('annonser', 'zeus_projekt_annonser', 'created_at'),
      ('roadmap', 'zeus_roadmap_poster', 'ordning'),
      ('styrelsearenden', 'board_requests', 'created_at'),
      ('kostnadsposter_styrelse', 'board_ledger', 'created_at'),
      ('besok_7d', 'zeus_projekt_besok_7d', 'project_id')) as v(nyckel, tabell, ordning)
  loop
    execute format('select count(*)::int, coalesce(jsonb_agg(to_jsonb(x) order by x.%1$I), ''[]''::jsonb)
                      from (select * from %2$I where project_id = $1 order by %1$I limit $2) x', t.ordning, t.tabell)
      into v_antal, v_rader using p_projekt, v_tak;
    v_tab := v_tab || jsonb_build_object(t.nyckel, v_rader);
    if v_antal >= v_tak then v_trunk := v_trunk || t.nyckel; end if;
  end loop;
  return jsonb_build_object('schema', 1, 'project_id', p_projekt, 'exporterad_at', now(),
                            'projekt', v_proj, 'tabeller', v_tab, 'trunkerade', to_jsonb(v_trunk),
                            'tak_per_tabell', v_tak);
end $$;

revoke all on function zeus_projekt_export(uuid) from public, anon;
grant execute on function zeus_projekt_export(uuid) to authenticated, service_role;

-- ------------------------------------------------------------------ självtest

create or replace function zeus_selftest_paritet_219()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  msg text; p1 uuid := gen_random_uuid(); p2 uuid := gen_random_uuid(); r record; e jsonb;
begin
  msg := null;
  begin
    insert into board_projects (id, name, status, stripe_account_id) values (p1, 'selftest-219 a', 'pausad', null), (p2, 'selftest-219 b', 'pausad', null);
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, roll, verktyg, kostnad_sek, prognos_sek, minuter, prognos_min, testfall)
    values (p1, 'bygg', 'godkand', 'bygg', '{}', 12, 10, 6, 5, false),
           (p1, 'bygg', 'godkand', 'bygg', '{}', 8, 10, 4, 5, false),
           (p1, 'bygg', 'fel', 'bygg', '{}', 3, null, 1, null, false),
           (p1, 'bygg', 'godkand', 'bygg', '{}', 100, 1, 1, 1, true),
           (p2, 'bygg', 'godkand', 'bygg', '{}', 1, 1, 1, 1, false);
    select * into r from zeus_prognos_utfall where project_id = p1;
    if r.forsok <> 3 or r.jamforda <> 2 or r.prognos_sek <> 20 or r.utfall_sek <> 20 or r.avvikelse_procent <> 0
       or r.kostnad_totalt_sek <> 23 or r.prognos_min <> 10 or r.utfall_min <> 10 then
      msg := 'vyn räknade fel: ' || row_to_json(r)::text;
    end if;
    update zeus_forsok set kostnad_sek = 18 where project_id = p1 and kostnad_sek = 12;
    select * into r from zeus_prognos_utfall where project_id = p1;
    if msg is null and r.avvikelse_procent <> 30 then msg := 'avvikelsen blev ' || r.avvikelse_procent || ', väntat 30'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'prognos mot utfall: bara jämförbara försök, testfall räknas aldrig, avvikelse i procent';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into board_projects (id, name, status, stripe_account_id) values (p1, 'selftest-219 a', 'pausad', null), (p2, 'selftest-219 b', 'pausad', null);
    insert into zeus_forsok (project_id, uppgiftstyp, resultat, roll, verktyg, kostnad_sek)
    values (p1, 'bygg', 'godkand', 'bygg', '{}', 1), (p2, 'bygg', 'godkand', 'bygg', '{}', 2);
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"tobias.carneteg@gmail.com"}', true);
    e := zeus_projekt_export(p1);
    if (e ->> 'project_id')::uuid <> p1 or e -> 'projekt' ->> 'name' <> 'selftest-219 a' then msg := 'fel projekt i exporten'; end if;
    -- to_jsonb tar med nyckeln även när värdet är null, så provet visar att den tas bort.
    if msg is null and (e -> 'projekt') ? 'stripe_account_id' then msg := 'Stripe-kontots id följde med'; end if;
    if msg is null and (jsonb_array_length(e -> 'tabeller' -> 'forsok') <> 1 or (e -> 'tabeller' -> 'forsok' -> 0 ->> 'project_id')::uuid <> p1) then
      msg := 'exporten tog med ett annat projekts försök';
    end if;
    if msg is null and (e -> 'tabeller') ? 'besok' then msg := 'rådata om besökare följde med'; end if;
    if msg is null and jsonb_array_length(e -> 'trunkerade') <> 0 then msg := 'en liten export markerades som trunkerad'; end if;
    begin
      perform zeus_projekt_export(gen_random_uuid());
      if msg is null then msg := 'ett okänt projekt gick att exportera'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    perform set_config('request.jwt.claims', '{"role":"authenticated","email":"selftest@example.invalid","sub":"00000000-0000-0000-0000-000000000001"}', true);
    begin
      perform zeus_projekt_export(p1);
      if msg is null then msg := 'en inloggad som inte är ägaren fick exportera'; end if;
    exception when others then if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg, sqlerrm); end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := coalesce(msg, sqlerrm); end if;
  end;
  test := 'export: bara ägaren, bara projektets rader, aldrig Stripe-kontots id eller rådata om besökare';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: anon läser inte vyn och exporterar inte; funktionen är security invoker';
  ok := not has_table_privilege('anon', 'zeus_prognos_utfall', 'select')
    and has_table_privilege('authenticated', 'zeus_prognos_utfall', 'select')
    and not has_function_privilege('anon', 'zeus_projekt_export(uuid)', 'execute')
    and has_function_privilege('authenticated', 'zeus_projekt_export(uuid)', 'execute')
    and not (select prosecdef from pg_proc where oid = 'zeus_projekt_export(uuid)'::regprocedure)
    and (select coalesce(reloptions, '{}') @> array['security_invoker=true'] from pg_class where oid = 'zeus_prognos_utfall'::regclass);
  detalj := case when ok then 'ok' else 'en roll har fel rättigheter' end; return next;
end $$;

revoke all on function zeus_selftest_paritet_219() from public, anon, authenticated, service_role;
