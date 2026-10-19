-- 117: pilot för marknadsdata via Glasser (Tobias 2026-10-18, TikTok-researchen
-- punkt 3). INGET ÄR AKTIVERAT. Taket är 0 kr, och ingenting kan köpas förrän
-- Tobias har sparat en Glasser-nyckel och satt ett tak i Kommandobryggan.
--
-- Kedjan (supabase/functions/marknadsdata):
--   1. inspektionen ger maxpriset i USD (gratis);
--   2. maxpriset blir kronor och reserveras här, där databasen avgör;
--   3. anropet görs med idempotensnyckel;
--   4. den verkliga kostnaden avräknas.
-- Källa, tid och kostnad sparas; svaret sparas inte (bara metadata i Zeus).
--
-- Spärrarna ligger i databasen, inte i koden:
--   - nödstoppet;
--   - arbetsytan aktiv;
--   - högst marknadsdata.max_sek_per_anrop per anrop;
--   - marknadsdata.tak_sek_per_dygn per arbetsyta och Stockholmsdygn,
--     räknat med verklig kostnad eller reservation (0 stänger allt);
--   - raderna går inte att radera, och ett avslutat köp ändras inte.
--
-- Nyckeltypen glasser läggs till (samma mönster som 046 och 081). Ingen data
-- tas bort eller skrivs över.

alter table zeus_secrets drop constraint if exists zeus_secrets_kind_check;
alter table zeus_secrets add constraint zeus_secrets_kind_check
  check (kind in ('anthropic', 'openai', 'gemini_aistudio', 'gemini_vertex_eu', 'moonshot', 'deepinfra', 'nebius', 'mistral', 'jev',
                  'composio', 'stripe', 'github', 'supabase', 'instantly', 'vercel', 'glasser', 'annan'));

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('marknadsdata.tak_sek_per_dygn', '0', '0', 'heltal', 0, 200, null, 'kr',
   'Högst så här mycket marknadsdata (Glasser) per arbetsyta och dygn (Stockholm), räknat med verklig kostnad eller reservation (117). 0 stänger köpen.'),
  ('marknadsdata.max_sek_per_anrop', '5', '5', 'heltal', 1, 50, null, 'kr',
   'Högsta tillåtna maxpris för ett enskilt köp av marknadsdata (117). Ett anrop vars maxpris är högre nekas innan något skickas.'),
  ('marknadsdata.kr_per_usd', '11', '11', 'heltal', 8, 20, null, 'kr',
   'Försiktig omräkning från Glassers USD-priser till kronor, avrundad uppåt (117).')
on conflict (nyckel) do nothing;

create table if not exists zeus_marknadsdata_kop (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces(id),
  task_id uuid references agent_tasks(id),
  leverantor text not null default 'glasser' check (leverantor = 'glasser'),
  endpoint text not null check (length(endpoint) between 2 and 200),
  status text not null check (status in ('reserverad', 'klar', 'fel')),
  max_sek numeric(12, 4) not null check (max_sek > 0),
  kostnad_sek numeric(12, 4) check (kostnad_sek >= 0),
  charge_usd text,
  run_id text,
  kalla_url text,
  idempotency_key text not null unique check (length(idempotency_key) between 8 and 200),
  fel text,
  created_at timestamptz not null default now(),
  updated_at timestamptz
);
create index if not exists zeus_marknadsdata_kop_dygn on zeus_marknadsdata_kop (workspace_id, created_at);

alter table zeus_marknadsdata_kop enable row level security;
create policy zeus_marknadsdata_kop_agare on zeus_marknadsdata_kop for select to authenticated using (is_admin());
revoke all on zeus_marknadsdata_kop from anon, authenticated;
grant select on zeus_marknadsdata_kop to authenticated;

create or replace function zeus_marknadsdata_kop_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  tak numeric := coalesce((zeus_installning('marknadsdata.tak_sek_per_dygn') #>> '{}')::numeric, 0);
  max_anrop numeric := coalesce((zeus_installning('marknadsdata.max_sek_per_anrop') #>> '{}')::numeric, 0);
  ws zeus_workspaces;
  idag numeric;
begin
  if tg_op = 'DELETE' then
    raise exception 'marknadsdata_spärr: köpen raderas inte (117)';
  end if;
  if tg_op = 'UPDATE' then
    if (new.workspace_id, new.task_id, new.leverantor, new.endpoint, new.max_sek, new.idempotency_key, new.created_at)
       is distinct from (old.workspace_id, old.task_id, old.leverantor, old.endpoint, old.max_sek, old.idempotency_key, old.created_at) then
      raise exception 'marknadsdata_spärr: ett köp kan inte skrivas om (117)';
    end if;
    if old.status <> 'reserverad' then
      raise exception 'marknadsdata_spärr: ett avslutat köp ändras inte (117)';
    end if;
    if new.status = 'klar' and new.kostnad_sek is null then
      raise exception 'marknadsdata_spärr: ett klart köp avräknas med verklig kostnad (117)';
    end if;
    new.updated_at := now();
    return new;
  end if;

  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'marknadsdata_spärr: nödstoppet är på; inga köp';
  end if;
  if new.status <> 'reserverad' then
    raise exception 'marknadsdata_spärr: ett köp reserveras innan det görs (117)';
  end if;
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found or ws.status <> 'aktiv' then
    raise exception 'marknadsdata_spärr: arbetsytan är inte aktiv';
  end if;
  if new.task_id is not null and not exists (select 1 from agent_tasks t where t.id = new.task_id and t.workspace_id = new.workspace_id) then
    raise exception 'marknadsdata_spärr: isolering, uppdraget hör till en annan arbetsyta';
  end if;
  if new.max_sek > max_anrop then
    raise exception 'marknadsdata_spärr: maxpriset % kr är över taket per anrop % kr (marknadsdata.max_sek_per_anrop)', new.max_sek, max_anrop;
  end if;
  select coalesce(sum(coalesce(k.kostnad_sek, k.max_sek)), 0) into idag from zeus_marknadsdata_kop k
  where k.workspace_id = new.workspace_id
    and (k.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date;
  if idag + new.max_sek > tak then
    raise exception 'marknadsdata_spärr: dygnets tak % kr räcker inte (förbrukat % kr, köpet upp till % kr; marknadsdata.tak_sek_per_dygn)',
      tak, round(idag, 2), round(new.max_sek, 2);
  end if;
  new.created_at := now();
  new.updated_at := null;
  new.kostnad_sek := null;
  return new;
end $$;

create trigger zeus_marknadsdata_kop_guard before insert or update or delete on zeus_marknadsdata_kop
  for each row execute function zeus_marknadsdata_kop_guard();

revoke execute on function zeus_marknadsdata_kop_guard() from public, anon, authenticated;

-- Kör: select * from zeus_selftest_marknadsdata();  Varje fall rullas tillbaka
-- och sätter själv de inställningar det prövar.
create or replace function zeus_selftest_marknadsdata()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  rad uuid;
  msg text;
begin
  -- 1. Taket 0 stänger alla köp.
  msg := null;
  begin
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = '0' where nyckel = 'marknadsdata.tak_sek_per_dygn';
    begin
      insert into zeus_marknadsdata_kop (workspace_id, endpoint, status, max_sek, idempotency_key)
      values (ws, '/test', 'reserverad', 0.05, 'selftest-117-' || gen_random_uuid());
      msg := 'ett köp gick igenom med taket 0';
    exception when others then if sqlerrm !~ 'dygnets tak' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'taket 0 stänger alla köp av marknadsdata';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. Inom taket går ett köp igenom och avräknas; dygnets summa och taket per anrop stoppar.
  msg := null;
  begin
    update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
    update zeus_installningar set varde = to_jsonb((select coalesce(ceil(sum(coalesce(k.kostnad_sek, k.max_sek))), 0)
      from zeus_marknadsdata_kop k where k.workspace_id = ws
        and (k.created_at at time zone 'Europe/Stockholm')::date = (now() at time zone 'Europe/Stockholm')::date) + 2)
     where nyckel = 'marknadsdata.tak_sek_per_dygn';
    update zeus_installningar set varde = '5' where nyckel = 'marknadsdata.max_sek_per_anrop';
    insert into zeus_marknadsdata_kop (workspace_id, endpoint, status, max_sek, idempotency_key)
    values (ws, '/test', 'reserverad', 1.5, 'selftest-117-' || gen_random_uuid()) returning id into rad;
    update zeus_marknadsdata_kop set status = 'klar', kostnad_sek = 0.4, charge_usd = '0.036' where id = rad;
    begin
      insert into zeus_marknadsdata_kop (workspace_id, endpoint, status, max_sek, idempotency_key)
      values (ws, '/test', 'reserverad', 1.7, 'selftest-117-' || gen_random_uuid());
      msg := 'dygnets tak stoppade inte ett köp över summan';
    exception when others then if sqlerrm !~ 'dygnets tak' then msg := 'fel orsak (dygn): ' || sqlerrm; end if;
    end;
    if msg is null then
      begin
        insert into zeus_marknadsdata_kop (workspace_id, endpoint, status, max_sek, idempotency_key)
        values (ws, '/test', 'reserverad', 6, 'selftest-117-' || gen_random_uuid());
        msg := 'taket per anrop stoppade inte 6 kr';
      exception when others then if sqlerrm !~ 'per anrop' then msg := 'fel orsak (anrop): ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        update zeus_marknadsdata_kop set kostnad_sek = 0 where id = rad;
        msg := 'ett avslutat köp ändrades';
      exception when others then if sqlerrm !~ 'avslutat' then msg := 'fel orsak (avslutat): ' || sqlerrm; end if;
      end;
    end if;
    if msg is null then
      begin
        delete from zeus_marknadsdata_kop where id = rad;
        msg := 'ett köp raderades';
      exception when others then if sqlerrm !~ 'raderas inte' then msg := 'fel orsak (radera): ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'inom taket: reservation, avräkning; dygnets tak, taket per anrop, inga ändringar eller raderingar';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Nödstoppet stänger köpen.
  msg := null;
  begin
    update zeus_installningar set varde = '200' where nyckel = 'marknadsdata.tak_sek_per_dygn';
    update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
    begin
      insert into zeus_marknadsdata_kop (workspace_id, endpoint, status, max_sek, idempotency_key)
      values (ws, '/test', 'reserverad', 0.05, 'selftest-117-' || gen_random_uuid());
      msg := 'ett köp gick igenom med nödstoppet på';
    exception when others then if sqlerrm !~ 'nödstoppet' then msg := 'fel orsak: ' || sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'nödstoppet stänger köpen av marknadsdata';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;
end $$;

revoke all on function zeus_selftest_marknadsdata() from public, anon, authenticated;
