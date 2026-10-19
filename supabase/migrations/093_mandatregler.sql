-- 093: Mandatregler (ADR-002, femte omgången; mönster från OPA, Apache-2.0,
-- ingen kod kopierad). Färre återkommande godkännanden inom mandat som ägaren
-- redan gett, utan att något blir friare än ägaren bestämt.
--
--   zeus_mandatregler   ägarens regler: handling (run_shell eller write_file),
--                       villkor (kommandoprefix eller sökvägsprefix) och tak per
--                       dygn. Gäller ett projekt (projektuppdrag i ett aktivt
--                       projekt med mandat) eller, utan projekt, Zeus egna byggen
--                       med giltigt bygggodkännande. Bara ägaren skapar och
--                       stänger regler; en ändring är en ny version.
--   zeus_regel_besluta  workern frågar innan den ber ägaren om lov. Allt som
--                       ingen regel tillåter är nej, och då går frågan till ägaren
--                       som förut. Kedjade kommandon, omdirigering och sökvägar
--                       utanför arbetskopian tillåts aldrig av en regel; det som
--                       safety_v2 blockerar når aldrig hit.
--   zeus_beslutslogg    varje beslut med maskerad input, regel och version, och
--                       skälen. Ändras eller tas aldrig bort.
--
-- Budgeten berörs inte: modellanrop reserveras som förut i växeln, i samma
-- transaktion som anropet. Inga data tas bort eller skrivs över.
-- Självtestet ligger i 094.

create table zeus_mandatregler (
  id uuid primary key default gen_random_uuid(),
  project_id uuid references board_projects (id),
  handling text not null check (handling in ('run_shell', 'write_file')),
  villkor jsonb not null check (jsonb_typeof(villkor -> 'prefix') = 'array'
                                and jsonb_array_length(villkor -> 'prefix') between 1 and 20),
  tak_per_dygn int not null check (tak_per_dygn between 1 and 500),
  version int not null default 1 check (version >= 1),
  ersatter uuid references zeus_mandatregler (id),
  aktiv boolean not null default true,
  motivering text not null check (length(btrim(motivering)) between 5 and 500),
  skapad_av text not null,
  created_at timestamptz not null default now(),
  stangd_at timestamptz
);
create index zeus_mandatregler_aktiva on zeus_mandatregler (handling, project_id) where aktiv;

comment on table zeus_mandatregler is
  'Ägarens mandatregler (093): vilka run_shell- och write_file-åtgärder som inte behöver ett eget godkännande inom ett projekt eller Zeus egna byggen. Skapas och stängs bara av ägaren; en ändring är en ny version.';

create table zeus_beslutslogg (
  id bigint generated always as identity primary key,
  task_id uuid references agent_tasks (id),
  project_id uuid references board_projects (id),
  handling text not null,
  input jsonb not null,
  tillat boolean not null,
  regel_id uuid references zeus_mandatregler (id),
  regel_version int,
  skal text[] not null,
  created_at timestamptz not null default now()
);
create index zeus_beslutslogg_tid on zeus_beslutslogg (created_at desc);
create index zeus_beslutslogg_regel on zeus_beslutslogg (regel_id, created_at) where tillat;

comment on table zeus_beslutslogg is
  'Varje beslut av zeus_regel_besluta (093), med maskerad input och skäl. Ändras eller tas aldrig bort.';

create or replace function zeus_mandatregel_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: % tas aldrig bort', tg_table_name;
  end if;
  if coalesce(current_setting('zeus.regel_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: % skrivs bara av databasens funktioner för mandatregler', tg_table_name;
  end if;
  if tg_op = 'UPDATE' then
    if tg_table_name = 'zeus_beslutslogg' then
      raise exception 'zeus_spärr: beslutsloggen ändras aldrig';
    end if;
    if (new.id, new.project_id, new.handling, new.villkor, new.tak_per_dygn, new.version, new.ersatter,
        new.motivering, new.skapad_av, new.created_at)
       is distinct from (old.id, old.project_id, old.handling, old.villkor, old.tak_per_dygn, old.version, old.ersatter,
                         old.motivering, old.skapad_av, old.created_at)
       or not (old.aktiv and not new.aktiv) then
      raise exception 'zeus_spärr: en mandatregel kan bara stängas; en ändring är en ny version';
    end if;
  end if;
  return new;
end $$;

create trigger zeus_mandatregel_guard before insert or update or delete on zeus_mandatregler
  for each row execute function zeus_mandatregel_guard();
create trigger zeus_mandatregel_guard before insert or update or delete on zeus_beslutslogg
  for each row execute function zeus_mandatregel_guard();

-- ================================================================ ägarens knappar

-- En ny regel, eller en ny version av en regel (p_ersatter stängs).
create or replace function zeus_mandatregel_spara(p_project uuid, p_handling text, p_prefix text[], p_tak int,
                                                  p_motivering text, p_ersatter uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  gammal zeus_mandatregler;
  v_id uuid;
  p text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren skapar mandatregler';
  end if;
  if p_project is not null and not exists (select 1 from zeus_projektmandat where project_id = p_project) then
    raise exception 'zeus_spärr: projektet har inget mandat';
  end if;
  foreach p in array coalesce(p_prefix, '{}') loop
    if p is null or length(btrim(p)) < 2 or length(p) > 200 then
      raise exception 'zeus_spärr: ett prefix är 2–200 tecken';
    end if;
    if p_handling = 'run_shell' and p ~ '[;&|<>`$\n\r]' then
      raise exception 'zeus_spärr: ett kommandoprefix får inte innehålla ; & | < > ` $ eller radbrytning';
    end if;
    if p_handling = 'write_file' and (p ~ '(^/|^[A-Za-z]:|\.\.|\\)' or p !~ '/$') then
      raise exception 'zeus_spärr: ett sökvägsprefix är en relativ mapp som slutar med /';
    end if;
  end loop;
  if p_ersatter is not null then
    select * into gammal from zeus_mandatregler where id = p_ersatter and aktiv for update;
    if not found or gammal.handling <> p_handling or gammal.project_id is distinct from p_project then
      raise exception 'zeus_spärr: regeln som ersätts finns inte, är stängd eller gäller något annat';
    end if;
  end if;
  perform set_config('zeus.regel_fn', '1', true);
  if gammal.id is not null then
    update zeus_mandatregler set aktiv = false, stangd_at = now() where id = gammal.id;
  end if;
  insert into zeus_mandatregler (project_id, handling, villkor, tak_per_dygn, version, ersatter, motivering, skapad_av)
  values (p_project, p_handling, jsonb_build_object('prefix', to_jsonb(p_prefix)), p_tak,
          coalesce(gammal.version, 0) + 1, gammal.id, btrim(p_motivering), 'ägaren')
  returning id into v_id;
  perform set_config('zeus.regel_fn', '', true);
  return jsonb_build_object('regel_id', v_id, 'version', coalesce(gammal.version, 0) + 1);
end $$;

create or replace function zeus_mandatregel_stang(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren stänger mandatregler';
  end if;
  perform set_config('zeus.regel_fn', '1', true);
  update zeus_mandatregler set aktiv = false, stangd_at = now() where id = p_id and aktiv;
  if not found then
    raise exception 'zeus_spärr: regeln finns inte eller är redan stängd';
  end if;
  perform set_config('zeus.regel_fn', '', true);
  return jsonb_build_object('regel_id', p_id, 'aktiv', false);
end $$;

-- ================================================================ beslutet

-- Maskerar det som liknar nycklar innan input loggas.
create or replace function zeus_regel_maskera(p text)
returns text language sql immutable set search_path = public as $$
  select left(regexp_replace(coalesce(p, ''),
    '(sk_live_|sk_test_|rk_live_|whsec_|sb_secret_|eyJhbGciOi|AKIA)[A-Za-z0-9_\-\.]*', '\1***', 'g'), 300)
$$;

-- Workerns fråga före ett godkännande. {tillat, regel_id, skal[]}.
create or replace function zeus_regel_besluta(p_task uuid, p_handling text, p_input jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_projekt uuid;
  v_omfattas boolean := false;
  v_varde text;
  r zeus_mandatregler;
  v_skal text[] := '{}';
  v_tillat boolean := false;
  v_regel zeus_mandatregler;
  p text;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren frågar mandatreglerna';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running', 'waiting_approval') then
    raise exception 'zeus_spärr: beslutet gäller ett pågående uppdrag';
  end if;
  v_varde := btrim(coalesce(p_input ->> case p_handling when 'run_shell' then 'command' else 'path' end, ''));

  -- Vilka regler omfattar uppdraget?
  if t.projekt_id is not null then
    v_projekt := t.projekt_id;
    v_omfattas := exists (select 1 from board_projects b join zeus_projektmandat m on m.project_id = b.id
                          where b.id = v_projekt and b.status = 'aktiv');
    if not v_omfattas then v_skal := array_append(v_skal, 'projektet är inte aktivt eller saknar mandat'); end if;
  elsif t.bygg_godkannande_id is not null and t.source = 'bygge' then
    v_omfattas := exists (select 1 from zeus_bygggodkannanden where id = t.bygg_godkannande_id and status = 'giltig');
    if not v_omfattas then v_skal := array_append(v_skal, 'byggets godkännande är inte giltigt'); end if;
  else
    v_skal := array_append(v_skal, 'uppdraget omfattas inte av mandatregler (bara projektuppdrag och godkända byggen)');
  end if;

  if v_omfattas then
    if p_handling not in ('run_shell', 'write_file') then
      v_skal := array_append(v_skal, ('ingen regel kan gälla ' || coalesce(p_handling, 'okänd handling')));
    elsif v_varde = '' or length(v_varde) > 1000 then
      v_skal := array_append(v_skal, 'åtgärden saknar kommando eller sökväg');
    elsif p_handling = 'run_shell' and v_varde ~ '[;&|<>`$\n\r]|\.\.' then
      v_skal := array_append(v_skal, 'kedjade kommandon, omdirigering, variabler och .. godkänns aldrig av en regel');
    elsif p_handling = 'write_file' and v_varde ~ '(^/|^[A-Za-z]:|\.\.|\\)' then
      v_skal := array_append(v_skal, 'sökvägen ska vara relativ till arbetskopian, utan ..');
    else
      for r in select * from zeus_mandatregler
               where aktiv and handling = p_handling and project_id is not distinct from v_projekt
               order by created_at loop
        for p in select jsonb_array_elements_text(r.villkor -> 'prefix') loop
          if (p_handling = 'run_shell' and (v_varde = p or v_varde like p || ' %'))
             or (p_handling = 'write_file' and v_varde like p || '%') then
            v_regel := r;
            exit;
          end if;
        end loop;
        exit when v_regel.id is not null;
      end loop;
      if v_regel.id is null then
        v_skal := array_append(v_skal, 'ingen aktiv regel matchar');
      elsif (select count(*) from zeus_beslutslogg where regel_id = v_regel.id and tillat
             and created_at > now() - interval '1 day') >= v_regel.tak_per_dygn then
        v_skal := array_append(v_skal, ('regelns tak på ' || v_regel.tak_per_dygn || ' per dygn är nått'));
      else
        v_tillat := true;
        v_skal := array_append(v_skal, ('regel version ' || v_regel.version || ': ' || v_regel.motivering));
      end if;
    end if;
  end if;

  perform set_config('zeus.regel_fn', '1', true);
  insert into zeus_beslutslogg (task_id, project_id, handling, input, tillat, regel_id, regel_version, skal)
  values (p_task, v_projekt, coalesce(p_handling, '?'), jsonb_build_object('varde', zeus_regel_maskera(v_varde)),
          v_tillat, case when v_tillat then v_regel.id end, case when v_tillat then v_regel.version end, v_skal);
  perform set_config('zeus.regel_fn', '', true);
  return jsonb_build_object('tillat', v_tillat, 'regel_id', case when v_tillat then v_regel.id end, 'skal', to_jsonb(v_skal));
end $$;

-- ================================================================ rättigheter

alter table zeus_mandatregler enable row level security;
alter table zeus_beslutslogg enable row level security;
create policy zeus_mandatregler_agare on zeus_mandatregler for select to authenticated using (public.is_admin());
create policy zeus_beslutslogg_agare on zeus_beslutslogg for select to authenticated using (public.is_admin());
revoke all on zeus_mandatregler, zeus_beslutslogg from anon, authenticated, service_role;
grant select on zeus_mandatregler, zeus_beslutslogg to authenticated;

revoke execute on function zeus_mandatregel_guard() from public, anon, authenticated, service_role;
revoke execute on function zeus_mandatregel_spara(uuid, text, text[], int, text, uuid) from public, anon, service_role;
grant execute on function zeus_mandatregel_spara(uuid, text, text[], int, text, uuid) to authenticated;
revoke execute on function zeus_mandatregel_stang(uuid) from public, anon, service_role;
grant execute on function zeus_mandatregel_stang(uuid) to authenticated;
revoke execute on function zeus_regel_maskera(text) from public, anon, authenticated, service_role;
revoke execute on function zeus_regel_besluta(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function zeus_regel_besluta(uuid, text, jsonb) to service_role;
