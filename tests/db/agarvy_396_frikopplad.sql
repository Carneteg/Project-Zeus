-- Fristående CI använder PostgreSQL:s faktiska transaktioner, triggers och RLS.
create role anon;
create role authenticated;
create role service_role;
create function public.is_admin() returns boolean language sql stable as $$
  select current_setting('fixture.agare',true) = 'ja'
$$;
create table public.board_projects(id uuid, name text);
create table public.board_revenue(id uuid, name text);
create table public.board_requests(id uuid, name text);
create table public.agent_approvals(id uuid, name text);
create table public.zeus_agarbeslut(id uuid, name text);
create table public.zeus_arende(id uuid, name text);
create table public.zeus_budgetbegaran(id uuid, name text);
create table public.zeus_eskaleringar(id uuid, name text);
create table public.zeus_bestallningar(id uuid, name text);
create table public.zeus_ideer(id uuid, name text);
create table public.zeus_leveranssteg(id uuid, name text);
create table public.zeus_bygggodkannanden(id uuid, name text);
create table public.zeus_byggorder(id uuid, name text);
create table public.zeus_byggplaner(id uuid, name text);
create table public.zeus_projektbyggen(id uuid, name text);
create table public.zeus_rollhandelse(id uuid, name text);
create table public.zeus_projektledare_beslut(id uuid, name text);
create table public.zeus_projektledare_arbete_390(id uuid, name text);
create table public.zeus_projekt_leveranskvitton(id uuid, name text);
