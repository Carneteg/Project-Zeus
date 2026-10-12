-- 045: Funktionsmoduler som adaptrar, efterfrågebevis och stoppkriterier
-- (docs/PLAN.md fas 1, Arbetsplan B7 del 1). Tobias beslut 2026-10-12:
--   1. Kontrakten och 045 byggs nu; Mistral blir 046.
--   2. Affiliate har ett kontrakt men är avstängt i alla arbetsytor tills
--      Tobias själv slår på det i Kommandobryggan.
--
-- Inget kopplas till en extern tjänst och inget slås på. Det här är reglerna
-- som modulerna senare körs genom:
--   zeus_moduler, zeus_modul_operationer  samma moduler och operationer som
--                                          contracts/moduler/*.json (testet jämför)
--   zeus_workspace_moduler                 av/på och adapter per arbetsyta (styrande, 0.10)
--   zeus_modul_anrop                       varje anrop loggas; spärren nekar klass D,
--                                          kräver godkänt beslutskort för klass C,
--                                          idempotensnyckel för sidoeffekter och
--                                          håller arbetsytans budget
--   zeus_efterfragebevis, zeus_projekt_status, zeus_stoppforslag()
--                                          efterfrågebevis med källa, stoppkriterier som
--                                          blir förslag i beslutskön, aldrig ett stopp
--   zeus_kop_bevis_guard                   köp för ett projekt utan bevis nekas över gränsen

-- ================================================================ inställningar

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('projekt.bevis_betalningar', '3', '3', 'heltal', 1, 1000, null, 'betalningar',
   'Efterfrågebevis: minst så många betalningar eller förbeställningar.'),
  ('projekt.bevis_registreringar', '20', '20', 'heltal', 1, 100000, null, 'registreringar',
   'Efterfrågebevis: minst så många registreringar från riktad trafik.'),
  ('projekt.bevis_svar', '5', '5', 'heltal', 1, 1000, null, 'svar',
   'Efterfrågebevis: minst så många dokumenterade svar från målgruppen som bekräftar betalningsviljan vid angivet pris.'),
  ('projekt.bevis_grans_sek', '500', '500', 'heltal', 0, 100000, null, 'kr',
   'Köp för ett projekt utan efterfrågebevis nekas när projektets köp tillsammans skulle överstiga detta.'),
  ('projekt.bevis_grans_dagar', '7', '7', 'heltal', 1, 365, null, 'dagar',
   'Efter så många dagar utan efterfrågebevis läggs ett förslag i beslutskön: lägg in bevis eller pausa.'),
  ('projekt.stopp_efterfragan_dagar', '90', '90', 'heltal', 1, 3650, null, 'dagar',
   'Stoppkriterium: ingen efterfrågan (inget uppfyllt bevis) så här många dagar efter start.'),
  ('projekt.stopp_intakt_manader', '6', '6', 'heltal', 1, 120, null, 'månader',
   'Stoppkriterium: ingen verifierad intäkt så här många månader efter start.'),
  ('projekt.stopp_lag_intakt_manader', '12', '12', 'heltal', 1, 120, null, 'månader',
   'Stoppkriterium: efter så här många månader prövas intäkten mot gränsen nedan.'),
  ('projekt.stopp_lag_intakt_sek', '3000', '3000', 'heltal', 0, 10000000, null, 'kr per månad',
   'Stoppkriterium: verifierad intäkt förra kalendermånaden under detta belopp.');

-- ================================================================ moduler (samma som contracts/moduler/)

-- Katalogen följer kontrakten och ändras bara i en migration (ägarens klick på koden).
create table zeus_moduler (
  modul text primary key,
  namn text not null,
  fas int not null,
  adaptrar text[] not null check (cardinality(adaptrar) > 0),
  avstangd_fran_start boolean not null default false,
  ej_tillatet text[] not null default '{}'
);

create table zeus_modul_operationer (
  modul text not null references zeus_moduler (modul),
  operation text not null,
  riskklass text not null check (riskklass in ('A', 'B', 'C')),
  sidoeffekt boolean not null,
  kraver text not null check (kraver in ('inget', 'budget', 'beslutskort')),
  primary key (modul, operation),
  check (riskklass <> 'C' or kraver = 'beslutskort')
);

insert into zeus_moduler (modul, namn, fas, adaptrar, avstangd_fran_start, ej_tillatet) values
  ('analys', 'Analys', 1, array['plausible', 'ga4', 'vercel_analytics', 'search_console'], false, array[]::text[]),
  ('betalning', 'Betalning', 1, array['stripe'], false, array['utbetalning']::text[]),
  ('affiliate', 'Affiliate', 1, array['adtraction', 'awin'], true, array[]::text[]),
  ('epost', 'E-post', 1, array['resend'], false, array[]::text[]),
  ('notiser', 'Notiser', 1, array['kommandobryggan', 'epost_tobias'], false, array[]::text[]);

insert into zeus_modul_operationer (modul, operation, riskklass, sidoeffekt, kraver) values
  ('analys', 'las_besok', 'A', false, 'inget'),
  ('analys', 'las_kallor', 'A', false, 'inget'),
  ('betalning', 'las_betalningar', 'A', false, 'inget'),
  ('betalning', 'skapa_produkt', 'C', true, 'beslutskort'),
  ('betalning', 'skapa_betallank', 'C', true, 'beslutskort'),
  ('betalning', 'aterbetala', 'C', true, 'beslutskort'),
  ('affiliate', 'las_provision', 'A', false, 'inget'),
  ('affiliate', 'ansok_program', 'C', true, 'beslutskort'),
  ('affiliate', 'publicera_lank', 'C', true, 'beslutskort'),
  ('epost', 'utkast', 'B', false, 'inget'),
  ('epost', 'skicka_till_kund', 'C', true, 'beslutskort'),
  ('epost', 'skicka_nyhetsbrev', 'C', true, 'beslutskort'),
  ('notiser', 'till_tobias', 'B', true, 'inget');

create or replace function zeus_modulkatalog_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if zeus_request_role() <> '' then
    raise exception 'zeus_spärr: modulerna följer contracts/moduler/ och ändras bara i en migration';
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_moduler_katalog before insert or update or delete on zeus_moduler
  for each row execute function zeus_modulkatalog_guard();
create trigger zeus_modul_operationer_katalog before insert or update or delete on zeus_modul_operationer
  for each row execute function zeus_modulkatalog_guard();

-- ================================================================ av/på per arbetsyta (styrande, 0.10)

-- Saknas en rad är modulen av. Bara ägaren ändrar; ändringen loggas och kan ångras.
create table zeus_workspace_moduler (
  workspace_id uuid not null references zeus_workspaces (id) on delete cascade,
  modul text not null references zeus_moduler (modul),
  adapter text not null,
  pa boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (workspace_id, modul)
);

-- Alla moduler finns i varje arbetsyta, avstängda, med första adaptern vald.
insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa)
select w.id, m.modul, m.adaptrar[1], false
from zeus_workspaces w cross join zeus_moduler m
where not w.is_test;

create or replace function zeus_workspace_moduler_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  m zeus_moduler;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren slår på moduler och väljer adapter (0.10). Agenter lägger ett förslag i beslutskön.';
  end if;
  if tg_op = 'DELETE' then
    return old;
  end if;
  select * into m from zeus_moduler where modul = new.modul;
  if not (new.adapter = any(m.adaptrar)) then
    raise exception 'zeus_spärr: % är ingen adapter i modulen % (contracts/moduler/%.json)', new.adapter, new.modul, new.modul;
  end if;
  -- Affiliate (avstängd från start) slås bara på av ägaren själv, aldrig av en migration.
  if m.avstangd_fran_start and new.pa and (tg_op = 'INSERT' or not old.pa) and not public.is_admin() then
    raise exception 'zeus_spärr: % slås bara på av ägaren i Kommandobryggan (beslut 2026-10-12)', m.namn;
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger zeus_workspace_moduler_guard before insert or update or delete on zeus_workspace_moduler
  for each row execute function zeus_workspace_moduler_guard();
create trigger zeus_workspace_moduler_logg after insert or update or delete on zeus_workspace_moduler
  for each row execute function zeus_installning_logga('workspace_id,modul');

-- ================================================================ anropen

create table zeus_modul_anrop (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces (id),
  modul text not null,
  operation text not null,
  adapter text not null,
  riskklass text not null,
  idempotensnyckel text,
  beslut_id uuid references board_requests (id) on delete set null,
  project_id uuid references board_projects (id) on delete set null,
  task_id uuid references agent_tasks (id) on delete set null,
  kostnad_sek numeric not null default 0 check (kostnad_sek >= 0),
  status text not null default 'startad' check (status in ('startad', 'klar', 'fel')),
  extern_id text,
  fel text,
  aktor text not null,
  created_at timestamptz not null default now(),
  klar_at timestamptz,
  foreign key (modul, operation) references zeus_modul_operationer (modul, operation),
  unique (workspace_id, modul, operation, idempotensnyckel)
);

create unique index zeus_modul_anrop_beslut on zeus_modul_anrop (beslut_id) where beslut_id is not null;
create index zeus_modul_anrop_tid on zeus_modul_anrop (workspace_id, created_at desc);

comment on table zeus_modul_anrop is
  'Varje modulanrop (docs/PLAN.md Funktionsmoduler). Bara metadata: inget innehåll från projektet sparas, bara en extern referens och ett felmeddelande.';

-- Månadens förbrukning per arbetsyta: växeln och modulerna delar budgeten.
create or replace function zeus_workspace_month_spend(p_workspace uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select sum(kostnad_sek) from zeus_vaxel_log
                   where workspace_id = p_workspace
                     and created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm')
                                        at time zone 'Europe/Stockholm')), 0)
       + coalesce((select sum(kostnad_sek) from zeus_modul_anrop
                   where workspace_id = p_workspace
                     and created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm')
                                        at time zone 'Europe/Stockholm')), 0)
$$;

create or replace function zeus_modul_anrop_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  ws zeus_workspaces;
  m zeus_moduler;
  op zeus_modul_operationer;
  wm zeus_workspace_moduler;
  br board_requests;
  spent numeric;
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: modulanrop raderas inte';
  end if;

  if tg_op = 'UPDATE' then
    if coalesce(current_setting('zeus.modul_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: ett modulanrop avslutas med zeus_modul_anrop_klar';
    end if;
    if old.status <> 'startad' then
      raise exception 'zeus_spärr: anropet är redan avslutat (%)', old.status;
    end if;
    if (to_jsonb(new) - 'status' - 'extern_id' - 'fel' - 'klar_at' - 'kostnad_sek')
       is distinct from (to_jsonb(old) - 'status' - 'extern_id' - 'fel' - 'klar_at' - 'kostnad_sek') then
      raise exception 'zeus_spärr: bara status, extern_id, fel och kostnad ändras när ett anrop avslutas';
    end if;
    return new;
  end if;

  select * into ws from zeus_workspaces where id = new.workspace_id;
  if not found then
    raise exception 'modul_spärr: okänd arbetsyta';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'modul_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  select * into m from zeus_moduler where modul = new.modul;
  if not found then
    raise exception 'modul_spärr: okänd modul %', new.modul;
  end if;
  if new.operation = any(m.ej_tillatet) then
    raise exception 'modul_spärr: %.% är klass D och görs aldrig av en agent, bara av Tobias utanför Zeus', new.modul, new.operation;
  end if;
  select * into op from zeus_modul_operationer where modul = new.modul and operation = new.operation;
  if not found then
    raise exception 'modul_spärr: operationen %.% finns inte i kontraktet', new.modul, new.operation;
  end if;
  select * into wm from zeus_workspace_moduler where workspace_id = ws.id and modul = new.modul;
  if not found or not wm.pa then
    raise exception 'modul_spärr: modulen % är av i arbetsytan %. Ägaren slår på den i Kommandobryggan.', m.namn, ws.slug;
  end if;
  new.adapter := wm.adapter;
  new.riskklass := op.riskklass;

  if op.sidoeffekt and coalesce(btrim(new.idempotensnyckel), '') = '' then
    raise exception 'modul_spärr: %.% har en sidoeffekt och kräver en idempotensnyckel', new.modul, new.operation;
  end if;

  if op.kraver = 'beslutskort' then
    if new.beslut_id is null then
      raise exception 'modul_spärr: %.% är klass C och kräver ett godkänt beslutskort (beslut_id)', new.modul, new.operation;
    end if;
    select * into br from board_requests where id = new.beslut_id;
    if not found or br.status <> 'godkänd' then
      raise exception 'modul_spärr: beslutskortet är inte godkänt av ägaren';
    end if;
    if br.project_id is not null and new.project_id is not null and br.project_id <> new.project_id then
      raise exception 'modul_spärr: beslutskortet gäller ett annat projekt';
    end if;
    new.project_id := coalesce(new.project_id, br.project_id);
  end if;

  if op.kraver = 'budget' or new.kostnad_sek > 0 then
    if ws.monthly_budget_sek <= 0 then
      raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
    end if;
    spent := zeus_workspace_month_spend(ws.id);
    if spent + new.kostnad_sek > ws.monthly_budget_sek then
      raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
        ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
    end if;
  end if;

  new.status := 'startad';
  new.extern_id := null;
  new.fel := null;
  new.klar_at := null;
  new.created_at := now();
  new.aktor := case when zeus_request_role() = '' then 'sql' when public.is_admin() then 'Tobias' else zeus_request_role() end;
  return new;
end $$;

create trigger zeus_modul_anrop_guard before insert or update or delete on zeus_modul_anrop
  for each row execute function zeus_modul_anrop_guard();

-- Börja ett anrop. Samma idempotensnyckel igen ger samma anrop tillbaka
-- (ny = false), så en omkörning gör aldrig sidoeffekten två gånger.
create or replace function zeus_modul_anrop_borja(p_workspace_id uuid, p_modul text, p_operation text,
                                                  p_idempotensnyckel text default null, p_beslut_id uuid default null,
                                                  p_project_id uuid default null, p_task_id uuid default null,
                                                  p_kostnad_sek numeric default 0)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_modul_anrop;
begin
  if p_idempotensnyckel is not null then
    select * into r from zeus_modul_anrop
    where workspace_id = p_workspace_id and modul = p_modul and operation = p_operation
      and idempotensnyckel = p_idempotensnyckel;
    if found then
      return jsonb_build_object('id', r.id, 'ny', false, 'status', r.status, 'extern_id', r.extern_id);
    end if;
  end if;
  begin
    insert into zeus_modul_anrop (workspace_id, modul, operation, adapter, riskklass, idempotensnyckel,
                                  beslut_id, project_id, task_id, kostnad_sek, aktor)
    values (p_workspace_id, p_modul, p_operation, '', '', p_idempotensnyckel,
            p_beslut_id, p_project_id, p_task_id, coalesce(p_kostnad_sek, 0), '')
    returning * into r;
  exception when unique_violation then
    -- Samtidigt anrop med samma nyckel: det andra vann.
    select * into r from zeus_modul_anrop
    where workspace_id = p_workspace_id and modul = p_modul and operation = p_operation
      and idempotensnyckel = p_idempotensnyckel;
    if not found then
      raise;
    end if;
    return jsonb_build_object('id', r.id, 'ny', false, 'status', r.status, 'extern_id', r.extern_id);
  end;
  return jsonb_build_object('id', r.id, 'ny', true, 'status', r.status, 'extern_id', null);
end $$;

create or replace function zeus_modul_anrop_klar(p_id uuid, p_status text, p_extern_id text default null,
                                                 p_fel text default null, p_kostnad_sek numeric default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_modul_anrop;
begin
  if p_status not in ('klar', 'fel') then
    raise exception 'zeus_spärr: status är klar eller fel';
  end if;
  perform set_config('zeus.modul_fn', '1', true);
  update zeus_modul_anrop
  set status = p_status, extern_id = left(p_extern_id, 200), fel = left(p_fel, 500),
      klar_at = now(), kostnad_sek = coalesce(p_kostnad_sek, kostnad_sek)
  where id = p_id
  returning * into r;
  perform set_config('zeus.modul_fn', '', true);
  if not found then
    raise exception 'zeus_spärr: okänt modulanrop';
  end if;
  return jsonb_build_object('id', r.id, 'status', r.status);
end $$;

-- ================================================================ efterfrågebevis

create table zeus_efterfragebevis (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references board_projects (id) on delete cascade,
  typ text not null check (typ in ('betalningar', 'registreringar', 'svar')),
  antal int not null check (antal > 0),
  kalla text not null check (length(btrim(kalla)) >= 5),
  beskrivning text,
  aktor text not null default '',
  created_at timestamptz not null default now()
);

create index zeus_efterfragebevis_projekt on zeus_efterfragebevis (project_id);

comment on table zeus_efterfragebevis is
  'Efterfrågebevis per projekt (docs/PLAN.md Regler per projekt). Källan är tvingande: en länk, ett Stripe-id eller var svaren finns. Agenter och ägaren lägger till; bara ägaren ändrar eller tar bort.';

create or replace function zeus_efterfragebevis_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if not (zeus_is_owner_or_sql() or zeus_request_role() = 'service_role') then
      raise exception 'zeus_spärr: efterfrågebevis läggs in av ägaren eller en agent';
    end if;
    new.aktor := case when zeus_request_role() = '' then 'sql' when public.is_admin() then 'Tobias' else zeus_request_role() end;
    new.created_at := now();
    return new;
  end if;
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren ändrar eller tar bort efterfrågebevis';
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_efterfragebevis_guard before insert or update or delete on zeus_efterfragebevis
  for each row execute function zeus_efterfragebevis_guard();

create or replace function zeus_har_efterfragebevis(p_project uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(sum(antal) filter (where typ = 'betalningar'), 0) >= zeus_boardos_tal('projekt.bevis_betalningar')
      or coalesce(sum(antal) filter (where typ = 'registreringar'), 0) >= zeus_boardos_tal('projekt.bevis_registreringar')
      or coalesce(sum(antal) filter (where typ = 'svar'), 0) >= zeus_boardos_tal('projekt.bevis_svar')
  from zeus_efterfragebevis where project_id = p_project
$$;

-- Köp för ett projekt utan efterfrågebevis: högst projekt.bevis_grans_sek totalt.
create or replace function zeus_kop_bevis_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  grans numeric := zeus_boardos_tal('projekt.bevis_grans_sek');
  tidigare numeric;
begin
  if new.kind <> 'köp' or new.project_id is null or new.status = 'nekad' then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.kind = 'köp' and old.status <> 'nekad' and new.amount_sek <= old.amount_sek
     and old.project_id is not distinct from new.project_id then
    return new;
  end if;
  if zeus_har_efterfragebevis(new.project_id) then
    return new;
  end if;
  select coalesce(sum(amount_sek), 0) into tidigare from board_ledger
  where project_id = new.project_id and kind = 'köp' and status in ('föreslagen', 'godkänd', 'bokförd') and id <> new.id;
  if tidigare + new.amount_sek > grans then
    raise exception 'zeus_spärr: projektet saknar efterfrågebevis; köp över % kr totalt nekas (redan föreslaget eller köpt: % kr). Lägg in bevis med källa först.',
      grans, round(tidigare);
  end if;
  return new;
end $$;

create trigger zeus_kop_bevis_guard before insert or update on board_ledger
  for each row execute function zeus_kop_bevis_guard();

-- ================================================================ projektens status och stoppkriterier

create view zeus_projekt_status with (security_invoker = true) as
with idag as (select (now() at time zone 'Europe/Stockholm')::date as d),
bev as (
  select project_id,
         sum(antal) filter (where typ = 'betalningar') as betalningar,
         sum(antal) filter (where typ = 'registreringar') as registreringar,
         sum(antal) filter (where typ = 'svar') as svar
  from zeus_efterfragebevis group by 1),
kop as (
  select project_id, sum(amount_sek) as sek
  from board_ledger where kind = 'köp' and status in ('föreslagen', 'godkänd', 'bokförd') group by 1),
rev as (
  select r.project_id,
         sum(r.amount_sek) as totalt,
         sum(r.amount_sek) filter (where r.occurred_on >= (date_trunc('month', idag.d) - interval '1 month')::date
                                     and r.occurred_on < date_trunc('month', idag.d)::date) as forra_manaden
  from board_revenue r, idag where r.kind = 'verifierad' group by 1),
bas as (
  select p.id, p.name, p.status, p.phase, w.slug, p.created_at,
         idag.d - (p.created_at at time zone 'Europe/Stockholm')::date as dagar,
         coalesce(bev.betalningar, 0) as betalningar,
         coalesce(bev.registreringar, 0) as registreringar,
         coalesce(bev.svar, 0) as svar,
         zeus_har_efterfragebevis(p.id) as bevis,
         coalesce(kop.sek, 0) as kop_sek,
         coalesce(rev.totalt, 0) as intakt,
         coalesce(rev.forra_manaden, 0) as forra_manaden
  from board_projects p
  cross join idag
  left join zeus_workspaces w on w.id = p.workspace_id
  left join bev on bev.project_id = p.id
  left join kop on kop.project_id = p.id
  left join rev on rev.project_id = p.id)
select b.id as project_id, b.name as namn, b.status, b.phase as fas, b.slug as arbetsyta,
       b.created_at as startad, b.dagar as dagar_sedan_start,
       b.betalningar, b.registreringar, b.svar,
       b.bevis as bevis_uppfyllt,
       (not b.bevis and b.dagar > zeus_boardos_tal('projekt.bevis_grans_dagar')) as bevis_forfallet,
       b.kop_sek,
       case when b.bevis then null else zeus_boardos_tal('projekt.bevis_grans_sek') end as kop_utan_bevis_max_sek,
       b.intakt as intakt_verifierad_sek,
       b.forra_manaden as intakt_forra_manaden_sek,
       array_remove(array[
         case when not b.bevis and b.dagar >= zeus_boardos_tal('projekt.stopp_efterfragan_dagar')
              then 'ingen_efterfragan' end,
         case when b.intakt <= 0 and b.created_at <= now() - make_interval(months => zeus_boardos_tal('projekt.stopp_intakt_manader')::int)
              then 'ingen_intakt' end,
         case when b.created_at <= now() - make_interval(months => zeus_boardos_tal('projekt.stopp_lag_intakt_manader')::int)
                   and b.forra_manaden < zeus_boardos_tal('projekt.stopp_lag_intakt_sek')
              then 'lag_intakt' end
       ], null) as stoppkriterier
from bas b;

-- Ett förslag per projekt och kriterium, någonsin. Ett avslag frågas inte igen.
create table zeus_stoppforslag_logg (
  project_id uuid not null references board_projects (id) on delete cascade,
  kriterium text not null check (kriterium in ('bevis_saknas', 'ingen_efterfragan', 'ingen_intakt', 'lag_intakt')),
  request_id uuid references board_requests (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (project_id, kriterium)
);

-- Körs varje natt. Lägger förslag i beslutskön; stoppar eller pausar aldrig något själv.
create or replace function zeus_stoppforslag()
returns table (project_id uuid, kriterium text, request_id uuid)
language plpgsql security definer set search_path = public as $$
declare
  s record;
  k text;
  rid uuid;
  rubrik text;
  motiv text;
begin
  if zeus_request_role() not in ('', 'service_role') then
    raise exception 'zeus_spärr: stoppförslagen körs av natten (pg_cron) eller en agent';
  end if;
  for s in select * from zeus_projekt_status where status = 'aktiv' loop
    foreach k in array (case when s.bevis_forfallet then array['bevis_saknas'] else array[]::text[] end) || s.stoppkriterier loop
      if exists (select 1 from zeus_stoppforslag_logg l where l.project_id = s.project_id and l.kriterium = k) then
        continue;
      end if;
      rubrik := case k
        when 'bevis_saknas' then 'Efterfrågebevis saknas: ' || s.namn
        when 'ingen_efterfragan' then 'Stoppkriterium: ingen efterfrågan i ' || s.namn
        when 'ingen_intakt' then 'Stoppkriterium: ingen intäkt i ' || s.namn
        else 'Stoppkriterium: låg intäkt i ' || s.namn end;
      motiv := case k
        when 'bevis_saknas' then format('Projektet startade för %s dagar sedan och har inget efterfrågebevis. Regeln: bevis innan mer än %s dagars arbete eller %s kr.',
                                        s.dagar_sedan_start, zeus_boardos_tal('projekt.bevis_grans_dagar'), zeus_boardos_tal('projekt.bevis_grans_sek'))
        when 'ingen_efterfragan' then format('Inget uppfyllt efterfrågebevis %s dagar efter start (gräns %s dagar).',
                                             s.dagar_sedan_start, zeus_boardos_tal('projekt.stopp_efterfragan_dagar'))
        when 'ingen_intakt' then format('Ingen verifierad intäkt %s månader efter start.', zeus_boardos_tal('projekt.stopp_intakt_manader'))
        else format('Verifierad intäkt förra månaden: %s kr, under %s kr efter %s månader.',
                    round(s.intakt_forra_manaden_sek), zeus_boardos_tal('projekt.stopp_lag_intakt_sek'),
                    zeus_boardos_tal('projekt.stopp_lag_intakt_manader')) end;
      insert into board_requests (project_id, kind, title, recommendation, motivation, consequence, status)
      values (s.project_id, 'beslut', rubrik,
              case when k = 'bevis_saknas' then 'Lägg in efterfrågebevis med källa, eller pausa projektet.'
                   else 'Pausa eller avveckla projektet, eller skriv varför det ska fortsätta.' end,
              motiv,
              'Ett förslag, inget stopp. Inget ändras förrän ägaren svarar. Plats och budget frigörs om projektet pausas.',
              'öppen')
      returning id into rid;
      insert into zeus_stoppforslag_logg (project_id, kriterium, request_id) values (s.project_id, k, rid);
      project_id := s.project_id; kriterium := k; request_id := rid; return next;
    end loop;
  end loop;
end $$;

-- pg_cron: varje natt 02:30 UTC. Finns cron inte (lokal test) hoppas det över.
do $cron$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.schedule('zeus-stoppforslag', '30 2 * * *', 'select zeus_stoppforslag()');
  end if;
end $cron$;

-- ================================================================ RLS och rättigheter

alter table zeus_moduler enable row level security;
alter table zeus_modul_operationer enable row level security;
alter table zeus_workspace_moduler enable row level security;
alter table zeus_modul_anrop enable row level security;
alter table zeus_efterfragebevis enable row level security;
alter table zeus_stoppforslag_logg enable row level security;

create policy zeus_moduler_owner_read on zeus_moduler for select to authenticated using (is_admin());
create policy zeus_modul_operationer_owner_read on zeus_modul_operationer for select to authenticated using (is_admin());
create policy zeus_workspace_moduler_owner on zeus_workspace_moduler for all to authenticated
  using (is_admin()) with check (is_admin());
-- Anropen skrivs bara av agenterna (service_role) genom funktionerna; ägaren läser.
create policy zeus_modul_anrop_owner_read on zeus_modul_anrop for select to authenticated using (is_admin());
create policy zeus_efterfragebevis_owner on zeus_efterfragebevis for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_stoppforslag_logg_owner_read on zeus_stoppforslag_logg for select to authenticated using (is_admin());

revoke all on zeus_moduler, zeus_modul_operationer, zeus_workspace_moduler, zeus_modul_anrop,
              zeus_efterfragebevis, zeus_stoppforslag_logg, zeus_projekt_status from anon;
revoke insert, update, delete on zeus_moduler, zeus_modul_operationer, zeus_modul_anrop, zeus_stoppforslag_logg
  from authenticated;

revoke execute on function zeus_modulkatalog_guard() from public, anon, authenticated;
revoke execute on function zeus_workspace_moduler_guard() from public, anon, authenticated;
revoke execute on function zeus_modul_anrop_guard() from public, anon, authenticated;
revoke execute on function zeus_efterfragebevis_guard() from public, anon, authenticated;
revoke execute on function zeus_kop_bevis_guard() from public, anon, authenticated;
revoke execute on function zeus_modul_anrop_borja(uuid, text, text, text, uuid, uuid, uuid, numeric) from public, anon, authenticated;
revoke execute on function zeus_modul_anrop_klar(uuid, text, text, text, numeric) from public, anon, authenticated;
revoke execute on function zeus_stoppforslag() from public, anon, authenticated;
revoke execute on function zeus_har_efterfragebevis(uuid) from public, anon;
grant execute on function zeus_har_efterfragebevis(uuid) to authenticated, service_role;
revoke execute on function zeus_workspace_month_spend(uuid) from public, anon;
grant execute on function zeus_modul_anrop_borja(uuid, text, text, text, uuid, uuid, uuid, numeric) to service_role;
grant execute on function zeus_modul_anrop_klar(uuid, text, text, text, numeric) to service_role;
grant execute on function zeus_stoppforslag() to service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_moduler();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_moduler()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text; n int; j jsonb; j2 jsonb; pid uuid; rid uuid;
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  test := 'katalogen: fem moduler, inga klass D-operationer, klass C kräver beslutskort';
  ok := (select count(*) from zeus_moduler) = 5
    and not exists (select 1 from zeus_modul_operationer o join zeus_moduler m using (modul) where o.operation = any(m.ej_tillatet))
    and not exists (select 1 from zeus_modul_operationer where riskklass = 'C' and kraver <> 'beslutskort')
    and (select avstangd_fran_start from zeus_moduler where modul = 'affiliate');
  detalj := case when ok then 'ok' else 'katalogen stämmer inte med kontrakten' end; return next;

  -- Förbered: betalning och e-post på i zeus (som SQL), sedan anrop som agent.
  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'betalning', 'stripe', false)
      on conflict (workspace_id, modul) do update set pa = false;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'las_betalningar');
      msg := 'ett anrop till en avstängd modul släpptes igenom';
    exception when others then
      if sqlerrm not like '%är av i arbetsytan%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en modul som är av nekas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'betalning', 'stripe', true)
      on conflict (workspace_id, modul) do update set pa = true;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'utbetalning', 'x');
      msg := 'en utbetalning (klass D) släpptes igenom';
    exception when others then
      if sqlerrm not like '%klass D%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'klass D nekas alltid';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'betalning', 'stripe', true)
      on conflict (workspace_id, modul) do update set pa = true;
    insert into board_requests (kind, title, status) values ('beslut', 'selftest', 'öppen') returning id into rid;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'skapa_betallank', 'k1');
      msg := 'klass C utan beslutskort släpptes igenom';
    exception when others then
      if sqlerrm not like '%kräver ett godkänt beslutskort%' then msg := sqlerrm; end if;
    end;
    begin
      perform zeus_modul_anrop_borja(ws, 'betalning', 'skapa_betallank', 'k1', rid);
      if msg is null then msg := 'klass C med ett obesvarat kort släpptes igenom'; end if;
    exception when others then
      if msg is null and sqlerrm not like '%inte godkänt%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    update board_requests set status = 'godkänd' where id = rid;
    perform set_config('request.jwt.claims', agent_claims, true);
    j := zeus_modul_anrop_borja(ws, 'betalning', 'skapa_betallank', 'k1', rid);
    if msg is null and not (j ->> 'ny')::boolean then msg := 'klass C med godkänt kort gick inte igenom'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'klass C kräver ett beslutskort som ägaren godkänt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'notiser', 'kommandobryggan', true)
      on conflict (workspace_id, modul) do update set pa = true;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'notiser', 'till_tobias');
      msg := 'en sidoeffekt utan idempotensnyckel släpptes igenom';
    exception when others then
      if sqlerrm not like '%kräver en idempotensnyckel%' then msg := sqlerrm; end if;
    end;
    j := zeus_modul_anrop_borja(ws, 'notiser', 'till_tobias', 'n1');
    j2 := zeus_modul_anrop_borja(ws, 'notiser', 'till_tobias', 'n1');
    if msg is null and (j ->> 'id' <> j2 ->> 'id' or (j2 ->> 'ny')::boolean) then
      msg := 'samma idempotensnyckel gav två anrop';
    end if;
    perform zeus_modul_anrop_klar((j ->> 'id')::uuid, 'klar', 'notis-1');
    begin
      perform zeus_modul_anrop_klar((j ->> 'id')::uuid, 'fel');
      if msg is null then msg := 'ett avslutat anrop kunde avslutas igen'; end if;
    exception when others then null;
    end;
    begin
      update zeus_modul_anrop set riskklass = 'A' where id = (j ->> 'id')::uuid;
      if msg is null then msg := 'ett anrop kunde ändras direkt'; end if;
    exception when others then null;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'sidoeffekter kräver idempotensnyckel; samma nyckel ger samma anrop';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'analys', 'plausible', true)
      on conflict (workspace_id, modul) do update set pa = true;
    update zeus_workspaces set monthly_budget_sek = 1 where id = ws;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      perform zeus_modul_anrop_borja(ws, 'analys', 'las_besok', null, null, null, null, 1000000);
      msg := 'ett anrop över arbetsytans budget släpptes igenom';
    exception when others then
      if sqlerrm not like 'budget_spärr%' then msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'anropen går mot arbetsytans budget';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    begin
      insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'affiliate', 'awin', true)
        on conflict (workspace_id, modul) do update set pa = true;
      msg := 'Affiliate slogs på av en migration (SQL)';
    exception when others then
      if sqlerrm not like '%slås bara på av ägaren%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      update zeus_workspace_moduler set pa = true where workspace_id = ws and modul = 'analys';
      if msg is null then msg := 'en agent slog på en modul'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    begin
      update zeus_workspace_moduler set adapter = 'stripe' where workspace_id = ws and modul = 'analys';
      if msg is null then msg := 'en adapter utanför kontraktet godtogs'; end if;
    exception when others then null;
    end;
    insert into zeus_workspace_moduler (workspace_id, modul, adapter, pa) values (ws, 'affiliate', 'awin', true)
      on conflict (workspace_id, modul) do update set pa = true;
    if msg is null and not exists (select 1 from zeus_installning_logg where tabell = 'zeus_workspace_moduler'
                                   and nyckel ->> 'modul' = 'affiliate' and transaktion = txid_current()) then
      msg := 'ägarens ändring loggades inte';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'bara ägaren slår på Affiliate och moduler; adaptern följer kontraktet; loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into board_projects (name, status, created_at) values ('selftest-gammal', 'aktiv', now() - interval '100 days')
      returning id into pid;
    select count(*) into n from zeus_stoppforslag() s where s.project_id = pid;
    if n <> 2 then msg := 'första körningen gav ' || n || ' förslag (väntat 2: bevis_saknas, ingen_efterfragan)'; end if;
    select count(*) into n from zeus_stoppforslag() s where s.project_id = pid;
    if msg is null and n <> 0 then msg := 'andra körningen gav nya förslag'; end if;
    if msg is null and (select count(*) from board_requests where project_id = pid and status = 'öppen') <> 2 then
      msg := 'förslagen hamnade inte öppna i beslutskön';
    end if;
    if msg is null and (select status from board_projects where id = pid) <> 'aktiv' then
      msg := 'projektet ändrades av stoppförslaget';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'stoppkriterier blir förslag en gång, aldrig ett stopp';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    insert into board_projects (name, status) values ('selftest-kop', 'pausad') returning id into pid;
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (pid, 'köp', 400, 'selftest');
    begin
      insert into board_ledger (project_id, kind, amount_sek, purpose) values (pid, 'köp', 200, 'selftest');
      msg := 'köp över gränsen utan efterfrågebevis släpptes igenom';
    exception when others then
      if sqlerrm not like '%saknar efterfrågebevis%' then msg := sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', agent_claims, true);
    begin
      insert into zeus_efterfragebevis (project_id, typ, antal, kalla) values (pid, 'betalningar', 3, '');
      if msg is null then msg := 'bevis utan källa godtogs'; end if;
    exception when others then null;
    end;
    insert into zeus_efterfragebevis (project_id, typ, antal, kalla) values (pid, 'betalningar', 3, 'Stripe-export selftest');
    begin
      delete from zeus_efterfragebevis where project_id = pid;
      if msg is null then msg := 'en agent tog bort efterfrågebevis'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', '', true);
    insert into board_ledger (project_id, kind, amount_sek, purpose) values (pid, 'köp', 200, 'selftest');
    if msg is null and not (select bevis_uppfyllt from zeus_projekt_status where project_id = pid) then
      msg := 'vyn visar inte beviset';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'köp utan efterfrågebevis spärras över gränsen; beviset kräver källa';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'spärrarna och agentfunktionerna är stängda för webbläsaren; anon läser inget';
  ok := not has_function_privilege('authenticated', 'zeus_modul_anrop_borja(uuid,text,text,text,uuid,uuid,uuid,numeric)', 'execute')
    and not has_function_privilege('anon', 'zeus_modul_anrop_borja(uuid,text,text,text,uuid,uuid,uuid,numeric)', 'execute')
    and has_function_privilege('service_role', 'zeus_modul_anrop_borja(uuid,text,text,text,uuid,uuid,uuid,numeric)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_stoppforslag()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_modul_anrop_guard()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kop_bevis_guard()', 'execute')
    and not has_table_privilege('anon', 'zeus_projekt_status', 'select')
    and not has_table_privilege('anon', 'zeus_workspace_moduler', 'select')
    and not has_table_privilege('anon', 'zeus_modul_anrop', 'select')
    and not has_table_privilege('authenticated', 'zeus_modul_anrop', 'insert');
  detalj := case when ok then 'ok' else 'en rättighet är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_moduler() from public, anon, authenticated;
