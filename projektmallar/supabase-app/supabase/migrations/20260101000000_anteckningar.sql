-- Exempel: varje inloggad användare ser och ändrar bara sina egna rader (RLS).
create table public.anteckningar (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  text text not null check (char_length(text) between 1 and 2000),
  skapad timestamptz not null default now()
);
create index anteckningar_user_id on public.anteckningar (user_id);

alter table public.anteckningar enable row level security;

create policy "egna rader läses" on public.anteckningar
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "egna rader skapas" on public.anteckningar
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "egna rader ändras" on public.anteckningar
  for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "egna rader tas bort" on public.anteckningar
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on public.anteckningar from anon;
