"""Regressionsprov för frågan i leverans.sql. Testdata är aldrig leveranskvitton."""

import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


HERE = Path(__file__).resolve().parent

# En session per fall. Temp-tabellerna innehåller bara de kolumner frågan läser.
# Projekt A och plan B delar både projekt, repo, revision och ordertyp.
FIXTURE = r"""
\set ON_ERROR_STOP on
select md5('projekt')::uuid as p, md5('arende')::uuid as incident,
       md5('original')::uuid as t, md5('annan')::uuid as annan,
       md5('omtag A')::uuid as retry_a, md5('omtag B')::uuid as retry_b,
       md5('plan A')::uuid as pa, md5('plan B')::uuid as pb,
       md5('order A')::uuid as oa, md5('order B')::uuid as ob,
       md5('bestallare')::uuid as bestallare, md5('rapportor')::uuid as manager,
       'vatten/repo' as repo, repeat('a', 40) as sha, 'sjatte' as stopptrace \gset
begin;
create temp table zeus_arende (
  id uuid, project_id uuid, task_id uuid, order_id uuid, status text,
  kalla text, signatur text, skapad_at timestamptz, stangd_at timestamptz
);
create temp table zeus_vaxel_log (
  id uuid, task_id uuid, trace_id text, provider text, model text, klass text,
  status text, fel text, tokens_out integer, kostnad_sek numeric, created_at timestamptz
);
create temp table agent_events (id bigint generated always as identity, task_id uuid,
                               event_type text, data jsonb, created_at timestamptz);
create temp table zeus_byggplaner (
  id uuid, project_id uuid, foreslagen_av_task uuid, status text, repo_lasning_id uuid,
  repo_orsak text, sha256 text, created_at timestamptz
);
create temp table zeus_repo_lasningar (id uuid, task_id uuid, project_id uuid, status text, sha text, repo text);
create temp table zeus_byggorder (id uuid, plan_id uuid, project_id uuid, status text, sokvagar text[]);
create temp table agent_tasks (id uuid, goal text, status text);
create temp table zeus_utredning (task_id uuid, arende_id uuid);
create temp table zeus_projektledare_beslut (
  id bigint, project_id uuid, task_id uuid, atgard text, kontroll text, fall text,
  vackt_av text, belagg jsonb, created_at timestamptz
);

insert into zeus_arende values (:'incident', :'p', :'t', null, 'lost', 'byggplan_omforsok',
                                'byggplan356:' || :'p', '2026-01-01', '2026-01-09');
insert into zeus_vaxel_log (id, task_id, trace_id, provider, model, klass, status, fel, created_at)
select md5('hopp' || n)::uuid, :'t', :'stopptrace',
       case when n = 1 then 'anthropic' else 'leverantor' || n end,
       case when n = 1 then 'opus' else 'modell' || n end, 'skriva', 'hoppad',
       case when n = 1 then 'kvot' else 'policy' end, '2026-01-01'
from generate_series(1, 7) n;
-- Modellen på den sista betalningen efter stoppet är just reserven. Den betalningen får inte byta ut kvotmodellen.
insert into zeus_vaxel_log values
  (md5('senare')::uuid, :'t', 'senare', 'deepseek', 'reserv', 'skriva', 'klar', null, 10, 1, '2026-01-08');
insert into agent_events (task_id, event_type, data, created_at) values
  (:'t', 'byggplan_tekniskt_stopp_409', jsonb_build_object('arende', :'incident', 'project_id', :'p',
    'ansvarig', 'zeus', 'lage', jsonb_build_object('stopp','kvot','blockerad','anthropic/opus')), '2026-01-01');

create temp table planer (task_id uuid, predecessor uuid, plan_id uuid, order_id uuid);
insert into planer values (:'retry_a', :'t', :'pa', :'oa'), (:'retry_b', :'annan', :'pb', :'ob');
insert into agent_events (task_id, event_type, data, created_at)
select task_id, 'byggplan_planering', jsonb_build_object('project_id', :'p', 'via','omforsok_356',
       'omforsok_356',jsonb_build_object('senaste_task',predecessor,'stopp','kvot','tillats',true,
                                         'blockerad','anthropic/opus','reserv','deepseek/reserv')), '2026-01-02' from planer;
insert into zeus_repo_lasningar select md5('las' || task_id)::uuid, task_id, :'p', 'ok', :'sha', :'repo' from planer;
insert into zeus_byggplaner select plan_id, :'p', task_id, 'godkand', md5('las' || task_id)::uuid,
                                  null, repeat('d',64), '2026-01-04' from planer;
insert into zeus_byggorder select order_id, plan_id, :'p', 'godkand', array['index.html'] from planer;
insert into zeus_vaxel_log select md5('reserv' || task_id)::uuid, task_id, 'omtag', 'deepseek', 'reserv',
                                 'skriva', 'klar', null, 7, 1, '2026-01-03' from planer;
insert into agent_events (task_id, event_type, data, created_at)
select task_id, 'modellval', jsonb_build_object('phase','attempt','trace_id','omtag',
       'selected',jsonb_build_object('provider','deepseek','model','reserv')), '2026-01-03' from planer;
insert into agent_events (task_id, event_type, data, created_at)
select task_id, 'byggplan_foreslagen', jsonb_build_object('plan_id',plan_id), '2026-01-04' from planer;

insert into agent_tasks values (:'bestallare','Lägg order','completed'), (:'manager','Rapportera utfallet','completed');
insert into zeus_projektledare_beslut values
  (10, :'p', :'bestallare','bestall_byggorder','godkand',null,'hinder',
   jsonb_build_array(jsonb_build_object('kalla','byggplan','ref',:'pa')), '2026-01-05'),
  (11, :'p', :'manager','avvakta','godkand',null,'resultat',
   jsonb_build_array(jsonb_build_object('kalla','arenden','ref',:'incident'),
                     jsonb_build_object('kalla','byggordrar','ref',:'oa')), '2026-01-06');
insert into agent_events (task_id, event_type, data, created_at)
select task_id, 'projektledare_beslut', jsonb_build_object('beslut',id,'project_id',project_id,
       'kontroll',kontroll,'atgard',atgard,'lage','skugga'), created_at from zeus_projektledare_beslut;
insert into agent_events (task_id, event_type, data, created_at)
select task_id, 'projektledare_steg_390',
       jsonb_build_object('beslut',id,'project_id',project_id,'plan_id',:'pa','plan_sha',repeat('d',64),
                          'order_id',:'oa','atgard',atgard,'sqlstate',null,
                          'lage',case when id=10 then 'vantar_order' else 'vantar_tid' end,
                          'orsak',case when id=10 then 'byggorder_bestalld' else 'avvaktar_enligt_beslut' end),
       created_at from zeus_projektledare_beslut;
"""


class LeveransSQL(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory(dir="/tmp", prefix="zeus-1334-sql-")
        cls.addClassCleanup(cls.temp.cleanup)
        root = Path(cls.temp.name)
        pg = root / "pg"
        # libpq, psql och PG-servern ärver inga PGHOSTADDR-, PGSERVICE- eller init-filsval.
        cls.env = dict(PATH=os.environ["PATH"], HOME=str(root), LC_ALL="C",
                       PGHOST=str(root), PGUSER="postgres", PGDATABASE="postgres", PGPORT="5432")
        subprocess.run(["initdb", "-U", "postgres", "-A", "trust", "--no-locale",
                        "--encoding=UTF8", "-D", str(pg)], env=cls.env, check=True, stdout=subprocess.DEVNULL)
        subprocess.run(["pg_ctl", "-D", str(pg), "-l", str(root / "pg.log"), "-w", "-o",
                        f"-k {root} -c listen_addresses=''", "start"], env=cls.env, check=True, stdout=subprocess.DEVNULL)
        cls.addClassCleanup(subprocess.run, ["pg_ctl", "-D", str(pg), "-m", "immediate", "-w", "stop"],
                            env=cls.env, check=True, stdout=subprocess.DEVNULL)
        cls.psql = ["psql", "-XAtq", "-v", "ON_ERROR_STOP=1"]
        values = subprocess.check_output([*cls.psql, "-c",
            "select current_setting('data_directory'), current_setting('server_version_num'), inet_server_addr() is null"],
            env=cls.env, text=True).strip().split("|")
        if Path(values[0]).resolve() != pg.resolve() or int(values[1]) // 10000 != 16 or values[2] != "t":
            raise RuntimeError("Regressionen kräver privat PG16 via egen Unix-socket.")

    def query(self, mutation=""):
        # Fixturetransaktionen slutförs i den privata sessionen. Leveransfrågan
        # startar sedan sin egen READ ONLY-transaktion och rullar tillbaka den.
        script = FIXTURE + "\n" + mutation + "\ncommit;\n\\i leverans.sql\n"
        output = subprocess.check_output(self.psql, env=self.env, cwd=HERE, input=script, text=True)
        return json.loads(output)

    def test_omtag_och_senare_betalning(self):
        result = self.query()
        self.assertEqual(len(result["planer"]), 1)
        plan = result["planer"][0]
        self.assertEqual(plan["blockerad"], "anthropic/opus")
        self.assertEqual([r["plan"] for r in result["reserv"]], [plan["id"]])
        self.assertEqual([o["plan_id"] for o in result["ordrar"]], [plan["id"]])
        self.assertEqual(len(result["aterreport"]), 1)

    def test_bara_parallell_plan_i_samma_repo(self):
        result = self.query("delete from zeus_byggplaner where id = :'pa';")
        for field in ("planer", "reserv", "ordrar", "aterreport"):
            self.assertEqual(result[field], [], field)

    def test_fel_stopptrace(self):
        result = self.query(r"\set stopptrace senare")
        self.assertEqual(result["reserv"], [])

    def test_skugga_utan_verkstallighet(self):
        result = self.query("delete from agent_events where event_type = 'projektledare_steg_390' and task_id = :'manager';")
        self.assertEqual(result["aterreport"], [])

    def test_nekat_beslut_med_belagg(self):
        result = self.query("update zeus_projektledare_beslut set kontroll = 'nekad' where task_id = :'manager';")
        self.assertEqual(result["aterreport"], [])

    def test_belagg_for_annan_order(self):
        result = self.query("update zeus_projektledare_beslut set belagg = jsonb_set(belagg, '{1,ref}', to_jsonb(:'ob'::text)) where id = 11;")
        self.assertEqual(result["aterreport"], [])

    def test_sjalvstandig_stangning_efter_rapport(self):
        result = self.query()
        self.assertEqual(result["arende"]["status"], "lost")
        self.assertEqual(len(result["aterreport"]), 1)
        self.assertEqual(result["stangningar"], [])


if __name__ == "__main__":
    unittest.main()
