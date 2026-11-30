-- X6. Bind uppdragsgenererade planer till 250:s läskvitto när förslaget sparas.
alter table public.zeus_byggplaner
  add column repo_last_sha text check (repo_last_sha ~ '^[0-9a-f]{40}$');

create function public.zeus_byggplan_repokvitto_383()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'INSERT' then
    -- Triggern körs efter zeus_byggplaner_kalla, som binder kvittots id.
    select l.sha into new.repo_last_sha
      from zeus_repo_lasningar l
     where l.id = new.repo_lasning_id and l.task_id = new.foreslagen_av_task
       and l.project_id = new.project_id and l.status = 'ok'
       and l.repo = zeus_projekt_kallrepo(new.project_id)
     for share;
  elsif new.repo_last_sha is distinct from old.repo_last_sha
        or new.repo_lasning_id is distinct from old.repo_lasning_id
        or new.foreslagen_av_task is distinct from old.foreslagen_av_task
        or new.project_id is distinct from old.project_id then
    raise exception 'zeus_spärr: byggplanens källbindning får inte skrivas om';
  elsif old.status = 'godkand' then
    return new;
  end if;

  if new.status = 'godkand' and new.foreslagen_av_task is not null then
    perform 1 from zeus_repo_lasningar l
     where l.id = new.repo_lasning_id and l.task_id = new.foreslagen_av_task
       and l.project_id = new.project_id and l.status = 'ok'
       and l.sha = new.repo_last_sha and l.repo = zeus_projekt_kallrepo(new.project_id)
     for share;
    if not found then
      raise exception 'zeus_spärr: byggplanen saknar ett giltigt läskvitto för sin commit; läs repot och lämna ett nytt planförslag';
    end if;
  end if;
  return new;
end $$;
revoke all on function public.zeus_byggplan_repokvitto_383() from public, anon, authenticated, service_role;

create trigger zeus_byggplaner_z_repokvitto_383
  before insert or update on public.zeus_byggplaner
  for each row execute function public.zeus_byggplan_repokvitto_383();

create function public.zeus_selftest_planens_repokvitto_383()
returns table(del text, ok boolean, detalj text)
language sql stable set search_path = public, pg_temp as $$
  select 'Källbindning', exists (
    select 1 from pg_attribute where attrelid = 'public.zeus_byggplaner'::regclass
      and attname = 'repo_last_sha' and not attisdropped
  ), 'Planen kan spara repots commit'
  union all
  select 'Godkännande', exists (
    select 1 from pg_trigger where tgrelid = 'public.zeus_byggplaner'::regclass
      and tgname = 'zeus_byggplaner_z_repokvitto_383' and tgenabled = 'O'
      and tgfoid = 'public.zeus_byggplan_repokvitto_383()'::regprocedure
  ), 'Databasgrinden prövar planens läskvitto';
$$;
revoke all on function public.zeus_selftest_planens_repokvitto_383() from public, anon, authenticated, service_role;
