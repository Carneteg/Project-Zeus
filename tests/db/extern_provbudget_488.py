"""Synthetic PostgreSQL16 fixture: no provider calls, live identifiers or credentials."""
import json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def sql():
 base='''do $$begin
 if not exists(select from pg_roles where rolname='anon') then create role anon;end if;
 if not exists(select from pg_roles where rolname='authenticated') then create role authenticated;end if;
 if not exists(select from pg_roles where rolname='service_role') then create role service_role;end if;
 if not exists(select from pg_roles where rolname='authenticator') then create role authenticator noinherit;end if;end$$;
 grant anon,authenticated,service_role to authenticator;
 create table board_projects(id uuid primary key,workspace_id uuid,slug text);
 create table zeus_projekt_import(project_id uuid,repo text);
 create table zeus_vaxel_log(created_at timestamptz,workspace_id uuid,task_id uuid,kostnad_sek numeric);
 create table zeus_modul_anrop(created_at timestamptz,workspace_id uuid,kostnad_sek numeric);
 create table agent_tasks(id uuid,workspace_id uuid,cost_sek numeric,created_at timestamptz);
 create table board_ledger(project_id uuid,kind text,status text,created_at timestamptz,amount_sek numeric);
 create table zeus_workspaces(id uuid,slug text);
 create table zeus_bestallningar(id uuid,workspace_id uuid);
 create table zeus_v5_piloter(id uuid,bestallning_id uuid,reservationslage text,max_total_sek numeric,runner_faktisk_sek numeric,runner_avstamd_at timestamptz);
 create table zeus_uppdrag_reservation(status text,belopp_sek numeric);
 create table zeus_installningar(nyckel text primary key,varde jsonb);insert into zeus_installningar values('nodstopp','false');
 create function zeus_installning(p_key text) returns jsonb language sql as $$select varde from zeus_installningar where nyckel=p_key$$;
 create function is_admin() returns boolean language sql as $$select coalesce(current_setting('fixture.admin',true),'0')='1'$$;
 create table fixture488_global_lock(id boolean primary key);insert into fixture488_global_lock values(true);
 create function zeus_budget_globalt_lasa() returns void language plpgsql as $$begin perform 1 from fixture488_global_lock where id for update;end$$;
 create function zeus_budget_globalt_tak() returns numeric language sql as 'select 5000::numeric';
 create function zeus_moln_manad_kostnad() returns numeric language sql as 'select 0::numeric';
'''
 for f in json.loads((ROOT/'tests/fixtures/budget_488.json').read_text()):base+=f['def']+';\n'
 base+='''create function zeus_budget_global_total() returns numeric language sql as
 $$select zeus_manad_kostnad(null)+zeus_budget_reserverat()+zeus_moln_manad_kostnad()$$;
 create function zeus_budget_globalt_prova(p_ny numeric) returns void language plpgsql as $$begin
 if zeus_budget_global_total()+p_ny>zeus_budget_globalt_tak() then raise exception 'global budget exceeded';end if;end$$;
'''
 base+=(ROOT/'supabase/migrations/488_extern_provbudget.sql').read_text()
 # Migration reversibility is proven before any audit/financial row exists.
 base+=(ROOT/'supabase/rollback/488_extern_provbudget.sql').read_text()
 base+=(ROOT/'supabase/migrations/488_extern_provbudget.sql').read_text()
 base+='create table zeus_selftest_logg(funktion text,ok int,totalt int,fel jsonb);\n'
 nightly=(ROOT/'supabase/migrations/145_nightly_selftests.sql').read_text().split('CREATE OR REPLACE FUNCTION public.zeus_kor_sjalvtester_natt()',1)[1].split('end $$;',1)[0]+'end $$;'
 base+='CREATE OR REPLACE FUNCTION public.zeus_kor_sjalvtester_natt()'+nightly+'\n'
 base+='''do $$declare r record;begin
 select * into strict r from zeus_kor_sjalvtester_natt() where funktion='zeus_selftest_extern_budget_488';
 if r.ok<>6 or r.totalt<>6 or exists(select from zeus_selftest_logg where fel<>'[]'::jsonb) then raise exception 'Nightly consumer contract failed';end if;
 end$$;\n'''
 base+=(Path(__file__).with_suffix('.sql')).read_text()
 return base
if __name__=='__main__':print(sql())
