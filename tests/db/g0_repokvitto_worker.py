"""Provadapter för X6 och den ordinarie workern, utan GitHub- eller modelltrafik."""
import base64
from contextlib import ExitStack
import json
from pathlib import Path
import re
import subprocess
import sys
from types import SimpleNamespace
from urllib.parse import parse_qs, unquote, urlsplit

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "tests")]
from cloud import provision, repo_las
from test_board_os import worker

READY_SQL = ROOT / "tests/db/g0_repokvitto_383.sql"
ROLLBACK_SQL = ROOT / "tests/db/g0_repokvitto_383_ater.sql"
PROBE_DB = "zeus_selftest_g0_med_produkttester"
REPO_ORG = "zeus-projekt-kvitto-prov"
SYNTHETIC_REPO_ID = 38301232
TEMPLATE_FILE = "ORDER.md"
LEVERABEL = "docs/specifikation.md"
FEL_MODELL = ("deepseek", "deepseek-flash")
ALTERNATIV_MODELL = ("anthropic", "claude-sonnet-5-5")
RPC = {
    "zeus_planrepo_ta_383": ":'p_run_id'::bigint",
    "zeus_planrepo_kontrollera_383": ":'p_project'::uuid, :'p_lease'::uuid, :'p_run_id'::bigint",
    "zeus_planrepo_resultat_383": ":'p_project'::uuid, :'p_lease'::uuid, :'p_run_id'::bigint, :'p_result'::jsonb",
    "zeus_planrepo_forlagg_383": "",
    "zeus_repo_for_uppdrag": ":'p_task'::uuid, :'p_worker'::uuid",
    "zeus_repo_lasning_spara": ":'p_task'::uuid, :'p_worker'::uuid, :'p_lasning'::jsonb",
}


def run(args, *, data=None, allowed_failure=False):
    result = subprocess.run(args, input=data, capture_output=True, check=False)
    if result.returncode and not allowed_failure:
        raise RuntimeError(f"{args[0]} misslyckades: {result.stderr.decode(errors='replace')}")
    return result


class Database:
    def __init__(self, container, name):
        self.container, self.name = container, name

    def execute(self, query, *, service=False, allowed_failure=False, **variables):
        command = ["docker", "exec", "-i", self.container, "psql", "-XAtq", "-v",
                   "ON_ERROR_STOP=1", "-U", "postgres", "-d", self.name]
        for key, value in variables.items():
            raw = value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)
            command.extend(["-v", f"{key}={raw}"])
        start = "set zeus.moln_dispatch_av = '1';\nset statement_timeout = '20s';\n"
        if service:
            start += """set role service_role;
set request.jwt.claims to '{"role":"service_role"}';
"""
        return run(command, data=(start + query + "\n").encode(), allowed_failure=allowed_failure)

    def json(self, query, **variables):
        result = self.execute(query, **variables).stdout.strip()
        return json.loads(result) if result else None

    def rpc(self, name, args):
        value = self.json(f"select to_jsonb(public.{name}({RPC[name]}))::text;", service=True, **args)
        return value

    def schema(self):
        dump = run(["docker", "exec", self.container, "pg_dump", "--schema-only", "--no-owner",
                    "-U", "postgres", self.name]).stdout
        return [line for line in dump.splitlines() if not line.startswith((b"\\restrict ", b"\\unrestrict "))]


class LocalGitHub:
    """Den minsta GitHub-ytan provisioneraren och läsaren använder i de här fallen."""

    def __init__(self, directory):
        self.directory = directory
        self.repo = None
        self.description = ""
        self.creates = 0

    def git(self, *args, data=None, allowed_failure=False):
        result = run(["git", "-C", str(self.directory), *args], data=data, allowed_failure=allowed_failure)
        return result.stdout.strip() if result.returncode == 0 else None

    def head(self):
        return self.git("rev-parse", "refs/heads/main").decode()

    def __call__(self, host, path, headers, maximum, *, method="GET", body=None):
        assert host == "api.github.com" and headers["Authorization"] == "Bearer lokalt-prov"
        endpoint = urlsplit(path)
        parts = endpoint.path.split("/")[1:]
        query = parse_qs(endpoint.query)
        payload = json.loads(body) if body is not None else {}
        status, response = self.dispatch(parts, query, method, payload, headers)
        raw = response if isinstance(response, bytes) else json.dumps(response).encode()
        assert len(raw) <= maximum
        return status, raw

    def dispatch(self, parts, query, method, data, headers):
        if parts == ["orgs", REPO_ORG, "repos"] and method == "POST":
            assert self.repo is None and data["private"] is True and data["auto_init"] is True
            assert re.fullmatch(r"[a-z0-9-]+", data["name"])
            self.repo = f"{REPO_ORG}/{data['name']}"
            self.description = data["description"]
            self.creates += 1
            self.directory.mkdir()
            self.git("init", "--quiet", "--initial-branch=main")
            self.git("config", "user.name", "G0 lokal testfixtur")
            self.git("config", "user.email", "g0-fixture@example.invalid")
            (self.directory / "README.md").write_text(f"# {data['name']}\n")
            self.git("add", "README.md")
            self.git("commit", "--quiet", "-m", "Initial commit")
            return 201, {"id": SYNTHETIC_REPO_ID}

        assert parts[0] == "repos" and parts[1] == REPO_ORG
        request_repo = "/".join(parts[1:3])
        if self.repo is None:
            assert len(parts) == 3 and method == "GET"
            return 404, {}
        assert request_repo == self.repo
        p = parts[3:]
        if not p and method == "GET":
            return 200, {"id": SYNTHETIC_REPO_ID, "full_name": self.repo, "private": True,
                         "default_branch": "main", "description": self.description, "size": 1}
        if p == ["git", "ref", "heads", "main"] and method == "GET":
            return 200, {"object": {"sha": self.head()}}
        if p == ["commits"] and method == "GET":
            assert query == {"sha": ["main"], "per_page": ["2"]}
            return 200, [{"sha": sha} for sha in self.git("rev-list", "--max-count=2", "main").decode().splitlines()]
        if p == ["commits", "main"] and method == "GET":
            return 200, {"sha": self.head()}
        if len(p) == 3 and p[:2] == ["git", "commits"] and method == "GET":
            assert p[2] == self.head()
            return 200, {"tree": {"sha": self.git("rev-parse", p[2] + "^{tree}").decode()}}
        if p == ["git", "trees"] and method == "POST":
            self.git("read-tree", data["base_tree"])
            for entry in data["tree"]:
                assert entry["type"] == "blob" and entry["mode"] == "100644"
                assert repo_las.sokvag_ok(entry["path"])
                blob = self.git("hash-object", "-w", "--stdin", data=entry["content"].encode()).decode()
                self.git("update-index", "--add", "--cacheinfo", "100644", blob, entry["path"])
            return 201, {"sha": self.git("write-tree").decode()}
        if p == ["git", "commits"] and method == "POST":
            assert data["parents"] == [self.head()] and "[skip ci]" in data["message"]
            commit = self.git("commit-tree", data["tree"], "-p", self.head(), data=data["message"].encode())
            return 201, {"sha": commit.decode()}
        if p == ["git", "refs", "heads", "main"] and method == "PATCH":
            assert data["force"] is False
            old = self.head()
            assert self.git("rev-parse", data["sha"] + "^").decode() == old
            self.git("update-ref", "refs/heads/main", data["sha"], old)
            return 200, {"object": {"sha": self.head()}}
        if len(p) == 3 and p[:2] == ["git", "trees"] and method == "GET":
            assert p[2] == self.head() and query == {"recursive": ["1"]}
            entries = []
            for line in self.git("ls-tree", "-r", p[2]).decode().splitlines():
                meta, filename = line.split("\t", 1)
                mode, kind, _ = meta.split(" ")
                entries.append({"mode": mode, "type": kind, "path": filename})
            return 200, {"tree": entries, "truncated": False}
        if p[0] == "contents" and method == "GET":
            relative = unquote("/".join(p[1:]))
            ref, = query["ref"]
            assert repo_las.sokvag_ok(relative) and ref in ("main", self.head())
            result = run(["git", "-C", str(self.directory), "show", f"{ref}:{relative}"], allowed_failure=True)
            if result.returncode:
                return 404, {}
            if "github.raw" in headers["Accept"]:
                return 200, result.stdout
            return 200, {"type": "file", "content": base64.b64encode(result.stdout).decode()}
        raise AssertionError(f"Oväntat lokalt Githubanrop: {method} {p}")


def read_fixture(db):
    local = db.json("""
select to_jsonb(current_database()=:'name'
and current_setting('zeus.g0_fixture', true) = 'local-only' and inet_server_addr() is null
and to_regclass('supabase_migrations.schema_migrations') is null);
""", name=db.name)
    if local is not True:
        raise RuntimeError("G0/X6 kräver den markerade kastbara databasen via lokal socket.")
    value = db.json("""
select jsonb_build_object('project', m.project_id, 'worker', w.id, 'board_sha', m.board_sha,
                          'baseline', a.id, 'gap', a.gap)
from zeus_projektmandat m join zeus_ideer i on i.id = m.ide_id and i.project_id = m.project_id
join zeus_malprofil k on k.project_id = m.project_id and k.status = 'gallande' and k.kalla = 'agare_proceed'
join zeus_projektanalys a on a.project_id = m.project_id and a.id = k.analys_id and a.status = 'godkand'
join zeus_agarbeslut b on b.id = a.agarbeslut_id and b.project_id = m.project_id and b.status = 'verkstalld'
cross join agent_workers w
where i.titel = 'G0 lokalt vattenstånd' and w.name = 'g0-mandat-fixture'
and zeus_projekt_baslinje_godkand(m.project_id)
and (zeus_installning('bygge.planera_auto') #>> '{}') = 'false';
""")
    if not isinstance(value, dict) or not all(value.get(key) for key in ("project", "worker", "board_sha", "baseline")):
        raise RuntimeError("Samma aktiva Proceed, beslut och projektmandat måste finnas före provet.")
    gaps = value.get("gap", [])
    technical = [step for step in gaps if step.get("typ") == "bygg" and step.get("klass") == "A"
                 and step.get("steg") == "Teknisk specifikation och databasdesign"
                 and step.get("utfall") == "Specifikation som textdokument"]
    if len(technical) != 1 or type(technical[0].get("nr")) is not int:
        raise RuntimeError("Den sparade baslinjen saknar det entydiga tekniska steget för textleverabeln.")
    return value | {"gap_step": technical[0]}


def setup(db, med_408=False):
    value = read_fixture(db)
    # 408 (Tobias 2026-12-04, "kör borttagning 1–4"): ägarens ja på idékortet räknas som Proceed, avsikt och planens ja
    # inom idébudgeten. Basen har redan gått den vägen: Proceed besvarades med källan agarkort_408 (read_fixture), och
    # avsiktsfrågorna lades in som omklassificerade eftersom inget i projektet väntade på avsikten. Kräv det läget.
    state = db.json("""
select jsonb_build_object(
  'proceed', (select count(*) from zeus_agarbeslut where project_id=:'p'::uuid and bunt='baslinje'
                and status='verkstalld' and svar='ja' and svar_av like 'agarkort_408%'),
  'avsikt_dolda', (select count(*) from zeus_agarbeslut where project_id=:'p'::uuid and bunt='agarens_avsikt'
                     and status='omklassificerad' and omklassificerad_skal like 'agarkort_408:%'),
  'vantar', (select count(*) from zeus_agarbeslut where project_id=:'p'::uuid and status='vantar'));
""", p=value["project"])
    assert state["proceed"] == 1 and state["avsikt_dolda"] >= 1 and state["vantar"] == 0, state
    if med_408:
        db.execute("update zeus_installningar set varde=to_jsonb(:'org'::text) where nyckel='projekt.github_org';",
                   org=REPO_ORG)
        return value
    # Övriga körningar gäller 383:s läskvitto och ägarens egna vägar efter planen: 390:s projektledare som väntar på
    # en affärsfråga i den ordinarie kön, ägarens svar på avsikten, Proceed på en ny baslinje och ägarens ja på planen
    # (g0_forsta_byggorder, g0_orderkvitto_*). 408:s egen väg prövas i prove_408 (klonen _med_408) och i
    # tests/db/agarkort_408.sh. I den databas setup() körs på (fallets kastbara projektdatabas, som g0_mandat.sh tar bort
    # efteråt, och de kloner som skapas ur den efter setup) står därför 408:s fyra triggrar av, och avsiktsfrågan ställs
    # av sin ordinarie producent (zeus_avsikt_fraga), som före 408.
    db.execute("""
do $$begin
  if to_regprocedure('public.zeus_agarkort_plan_408()') is not null then
    alter table public.zeus_agarbeslut disable trigger zeus_agarbeslut_s_agarkort_408;
    alter table public.zeus_agarbeslut disable trigger zeus_agarbeslut_agarkort_plan_408;
    alter table public.zeus_projektanalys disable trigger zeus_projektanalys_agarkort_408;
    alter table public.zeus_projektanalys disable trigger zeus_projektanalys_agarkort_plan_408;
  end if;
end$$;
""")
    question = db.json("select to_jsonb(zeus_avsikt_fraga(:'p'::uuid));", p=value["project"])
    assert question and db.json("""
select to_jsonb(cardinality(r.nycklar)=9 and b.status='vantar' and b.beslutsklass='affar')
from zeus_avsikt_fraga_rad r join zeus_agarbeslut b on b.id=r.agarbeslut_id where r.agarbeslut_id=:'q'::uuid;
""", q=question), question
    db.execute("update zeus_installningar set varde=to_jsonb(:'org'::text) where nyckel='projekt.github_org';",
               org=REPO_ORG)
    assert db.json("select to_jsonb(zeus_projekt_kallrepo(:'p'::uuid));", p=value["project"]) is None
    return value


def private_repo(db, fixture, github):
    bound = provision.run_planrepo_one(run_id=123201, rpc=db.rpc, github_token=lambda *_: "lokalt-prov",
                                       request=github)
    assert bound == {"project_id": fixture["project"], "status": "repo_klar"}, bound
    assert provision.run_planrepo_one(run_id=123202, rpc=db.rpc, github_token=lambda *_: "lokalt-prov",
                                      request=github) is None
    assert github.creates == 1
    row = db.json("""
select jsonb_build_object('repo', k.repo, 'sha', k.sha, 'repo_id', k.repo_id,
                          'kallrepo', zeus_projekt_kallrepo(k.project_id))
from zeus_planrepo_383 k where k.project_id=:'p'::uuid;
""", p=fixture["project"])
    assert row == {"repo": github.repo, "sha": github.head(), "repo_id": str(SYNTHETIC_REPO_ID),
                   "kallrepo": github.repo}, row
    return row


def queue(db, fixture):
    db.execute("update zeus_installningar set varde='true' where nyckel='bygge.planera_auto';")
    task = db.json("select to_jsonb(zeus_byggplan_planera());")
    assert task, db.execute("select zeus_nasta_plan_hinder(:'p'::uuid);", p=fixture["project"]).stdout
    return task


def claim(db, fixture, task):
    goal = db.json("select to_jsonb(goal) from agent_tasks where id=:'task'::uuid;", task=task)
    assert goal.startswith(f"[TEXTLÄGE] [BYGGPLAN {fixture['project']}]"), goal
    assert f"[BASELINE {fixture['baseline']}]" in goal and "vattenstånd och badtemperatur" in goal.lower(), goal
    claimed = db.json("""
select to_jsonb(id) from claim_specific_task_ws(:'w'::uuid, array['zeus'], :'task'::uuid);
""", service=True, w=fixture["worker"], task=task)
    assert claimed == task
    result = db.json("""
update agent_tasks set status='running', started_at=clock_timestamp()
where id=:'task'::uuid and claimed_by=:'w'::uuid and status='claimed' returning to_jsonb(id);
""", service=True, w=fixture["worker"], task=task)
    assert result == task


def plansvar(fixture, *, bound=True, gap_number=None):
    stage = fixture["gap_step"]
    prefix = f"[BASELINE {fixture['baseline']}] " if bound else ""
    plan = {
        "motivering": prefix + "Ta fram den tekniska specifikationen och databasdesignen först.",
        "delar": [{"nr": 1, "gap_steg": stage["nr"] if gap_number is None else gap_number,
                   "titel": stage["steg"], "mal": "Beskriv designen för vattenstånd och badtemperatur för en ort.",
                   "klart_nar": [f"{LEVERABEL} beskriver dataflöde, centimeter, Celsius, mättid, ort och saknad data."],
                   "sokvagar": [LEVERABEL], "nya": [LEVERABEL], "uppskattad_sek": 3, "klass": "koda-liten"}],
    }
    return "Syntetiskt plansvar.\n\u0060\u0060\u0060json\n" + json.dumps(plan, ensure_ascii=False) + "\n\u0060\u0060\u0060"


def check_rejected_plan(db, fixture, task, reply, reason):
    observed = db.json("""
begin;
update agent_tasks set status='completed', completed_at=clock_timestamp(), result=:'resultat'
where id=:'task'::uuid and claimed_by=:'w'::uuid and status='running';
reset role;
select jsonb_build_object('orsak', e.data->>'orsak',
  'planer', (select count(*) from zeus_byggplaner where foreslagen_av_task=:'task'::uuid))
from agent_events e where e.task_id=:'task'::uuid and e.event_type='byggplan_forslag_nekat';
rollback;
""", service=True, w=fixture["worker"], task=task, resultat=reply)
    assert observed == {"orsak": reason, "planer": 0}, observed


def submit_plan(db, fixture, task):
    result = db.json("""
update agent_tasks set status='completed', completed_at=clock_timestamp(), result=:'resultat'
where id=:'task'::uuid and claimed_by=:'w'::uuid and status='running' returning to_jsonb(id);
""", service=True, w=fixture["worker"], task=task,
        resultat=plansvar(fixture))
    assert result == task
    proposal = plan_for(db, task)
    if proposal is None:
        evidence = db.json("""
select jsonb_build_object(
  'uppdrag', jsonb_build_object('id', t.id, 'status', t.status, 'svar', t.result),
  'handelser', (select jsonb_agg(jsonb_build_object('typ', e.event_type, 'data', e.data) order by e.created_at, e.id)
    from agent_events e where e.task_id=t.id),
  'planer', (select jsonb_agg(jsonb_build_object('plan', p.id, 'status', p.status, 'repo_orsak', p.repo_orsak))
    from zeus_byggplaner p where p.foreslagen_av_task=t.id))
from agent_tasks t where t.id=:'task'::uuid;
""", task=task)
        raise AssertionError(f"Det ordinarie plansvaret skapade inget förslag med beslutsfråga: {evidence}")
    return proposal


def plan_for(db, task):
    return db.json("""
select jsonb_build_object('plan', p.id, 'status', p.status, 'sha', p.sha256, 'repo_orsak', p.repo_orsak,
                          'repo_last_sha', p.repo_last_sha, 'repo_lasning_id', p.repo_lasning_id,
                          'fraga', a.id, 'fragestatus', a.status,
                          'fraga_text', a.forklaring, 'del', p.delar->0)
from zeus_byggplaner p join zeus_agarbeslut a on a.byggplan_id=p.id
where p.foreslagen_av_task=:'task'::uuid;
""", task=task)


def read_repo(db, fixture, task, github, *, path=TEMPLATE_FILE):
    client = SimpleNamespace(rpc=lambda name, args: SimpleNamespace(
        execute=lambda: SimpleNamespace(data=db.rpc(name, args))))
    def open_local(org, slug, *_):
        assert f"{org}/{slug}" == github.repo and org == REPO_ORG
        return repo_las.oppna(org, slug, "", "", request=github, token_fn=lambda: "lokalt-prov")

    read, block, run_model = worker.forbered_repo_lasning(client, task, fixture["worker"], env={}, oppna=open_local)
    assert read is not None and run_model and github.repo in block
    tools = repo_las.repo_ops(read)
    listing = tools["repo_lista"]({})
    source = tools["repo_las"]({"sokvag": path})
    git_content = run(["git", "-C", str(github.directory), "show",
                       f"{github.head()}:{path}"]).stdout.decode()
    assert listing["sha"] == github.head() and path in listing["sokvagar"]
    assert source["success"] and source["sha"] == github.head() and source["sokvag"] == path
    assert not source["avkortad"] and source["innehall"] == git_content
    if path == TEMPLATE_FILE:
        assert git_content == dict(provision.template_files(github.repo.split("/")[1]))[TEMPLATE_FILE]
    worker.spara_repo_lasta(client, task, fixture["worker"], read)
    proof = db.json("""
select jsonb_build_object('id', id, 'repo', repo, 'sha', sha, 'status', status, 'lasta', lasta)
from zeus_repo_lasningar where project_id=:'p'::uuid and task_id=:'task'::uuid;
""", p=fixture["project"], task=task)
    assert proof["repo"] == github.repo and proof["sha"] == github.head()
    assert proof["status"] == "ok" and proof["lasta"] == [path], proof
    return proof


def count_and_mandate(db, fixture):
    return db.json("""
select jsonb_build_object(
  'mandat', (select board_sha from zeus_projektmandat where project_id=:'p'::uuid),
  'uppdrag', (select count(*) from agent_tasks where goal like '[TEXTLÄGE] [BYGGPLAN ' || :'p' || ']%'),
  'planer', (select count(*) from zeus_byggplaner where project_id=:'p'::uuid),
  'bundna_planer', (select count(*) from zeus_byggplaner where project_id=:'p'::uuid and repo_lasning_id is not null),
  'vantar', (select count(*) from zeus_agarbeslut a join zeus_byggplaner p on p.id=a.byggplan_id
             where p.project_id=:'p'::uuid and a.status='vantar'),
  'byggplats', (select count(*) from zeus_projektbyggen where project_id=:'p'::uuid),
  'infra', (select count(*) from zeus_projekt_infra where project_id=:'p'::uuid),
  'vercel', (select count(*) from zeus_moln_deployment_mal where projekt_id=:'p'::uuid),
  'order', (select count(*) from zeus_byggorder where project_id=:'p'::uuid));
""", p=fixture["project"])


def prove_408(db, directory):
    """408 påslaget i samma G0-kedja: planen med 383:s läskvitto får idékortets ja när producenten kopplar kortet."""
    fixture = setup(db, med_408=True)
    before = apply_x6(db)
    github = LocalGitHub(directory)
    private_repo(db, fixture, github)
    task = queue(db, fixture)
    claim(db, fixture, task)
    proof = read_repo(db, fixture, task, github)
    plan = submit_plan(db, fixture, task)
    assert plan["repo_orsak"] is None and plan["repo_last_sha"] == proof["sha"], plan
    assert plan["repo_lasning_id"] == proof["id"], plan
    assert plan["status"] == "godkand" and plan["fragestatus"] == "verkstalld", plan
    answer = db.json("""
select jsonb_build_object('svar', a.svar, 'kalla', a.svar_av,
  'ordrar', (select count(*) from zeus_byggorder o where o.plan_id=p.id and o.project_id=p.project_id and o.status='planerad'),
  'kon', (select count(*) from zeus_beslutsko q where q.project_id=p.project_id),
  'avsikt_vantar', (select count(*) from zeus_agarbeslut x where x.project_id=p.project_id and x.bunt='agarens_avsikt'
                      and x.status='vantar'))
from zeus_byggplaner p join zeus_agarbeslut a on a.byggplan_id=p.id where p.id=:'plan'::uuid;
""", plan=plan["plan"])
    assert answer["svar"] == "ja" and answer["kalla"].startswith("agarkort_408: ja på idékortet "), answer
    assert answer["ordrar"] == 1 and answer["kon"] == 0 and answer["avsikt_vantar"] == 0, answer
    counts = count_and_mandate(db, fixture)
    assert counts["mandat"] == fixture["board_sha"] and counts["vantar"] == 0 and counts["order"] == 1, counts
    print("G0/408: planen med 383:s läskvitto fick idékortets ja (agarkort_408) när producenten kopplade kortet: "
          + json.dumps({"plan": plan["plan"], "lasning": proof["id"], "sha": proof["sha"], "lage": counts},
                       ensure_ascii=False), flush=True)
    check_rollbacks(db, before, fixture, counts["planer"])


def check_rollbacks(db, before, fixture, count, receipts=1):
    db.execute("begin;\n" + ROLLBACK_SQL.read_text() + "\ncommit;")
    assert db.schema() == before, "383 återgav inte exakt föreschema"
    assert db.json("select count(*) from zeus_repo_lasningar where project_id=:'p'::uuid;", p=fixture["project"]) == receipts
    assert db.json("select to_jsonb(board_sha) from zeus_projektmandat where project_id=:'p'::uuid;", p=fixture["project"]) == fixture["board_sha"]
    assert db.json("select count(*) from zeus_byggplaner where project_id=:'p'::uuid;", p=fixture["project"]) == count
    print("G0/X6: rollback återgav föreschema och bevarade mandat, läskvitto och planposter.", flush=True)


def apply_x6(db):
    before = db.schema()
    db.execute("begin;\n" + READY_SQL.read_text() + "\ncommit;")
    test = db.json("select to_jsonb(count(*)=2 and bool_and(ok)) from zeus_selftest_planens_repokvitto_383();")
    assert test is True
    return before


def prove(db, directory, early):
    fixture = setup(db)
    before = apply_x6(db)
    github = LocalGitHub(directory)

    if early:
        old_task = queue(db, fixture)
        assert db.json("""
select to_jsonb(exists (select 1 from agent_events where task_id=:'task'::uuid and event_type='byggplan_utan_repo'
and data->>'project_id'=:'p' and data->>'orsak'='repo_saknas'));
""", task=old_task, p=fixture["project"])
        claim(db, fixture, old_task)
        old_plan = submit_plan(db, fixture, old_task)
        assert old_plan["repo_orsak"] == "repo_saknas" and old_plan["fragestatus"] == "vantar"
        denied = db.execute("select zeus_byggplan_godkann_intern(:'plan'::uuid, :'sha');",
                            allowed_failure=True, plan=old_plan["plan"], sha=old_plan["sha"])
        assert denied.returncode and "saknar ett giltigt läskvitto" in denied.stderr.decode(), denied.stderr
        private_repo(db, fixture, github)
        # Behåll ordinarie dygnsram. En lokal tidsfixtur går först till strax före,
        # sedan strax efter gränsen. Den tidiga planen och ägarfrågan måste överleva väntan.
        assert db.rpc("zeus_planrepo_forlagg_383", {}) is None
        assert plan_for(db, old_task) == old_plan
        db.execute("""update agent_tasks set created_at=now()-interval '23 hours 59 minutes'
where id=:'task'::uuid and status='completed';""", task=old_task)
        assert db.rpc("zeus_planrepo_forlagg_383", {}) is None
        assert plan_for(db, old_task) == old_plan
        blocker = db.json("""
begin;
set local zeus.byggorder_fn='1';
update zeus_byggplaner set status='ersatt', beslutad_at=now() where id=:'plan'::uuid and status='forslag';
select to_jsonb(zeus_nasta_plan_hinder(:'p'::uuid));
rollback;
""", plan=old_plan["plan"], p=fixture["project"])
        assert blocker == "vantar: högst ett planeringsuppdrag per projekt och dygn", blocker
        print("G0/X6: samma tidiga plan väntar strax innanför den ordinarie dygnsramen.", flush=True)
        db.execute("""update agent_tasks set created_at=now()-interval '24 hours 1 minute'
where id=:'task'::uuid and status='completed';""", task=old_task)
        task = db.rpc("zeus_planrepo_forlagg_383", {})
        assert task and task != old_task, "383 köade inte om när den verifierade tidsgränsen passerats"
        settled = plan_for(db, old_task)
        assert settled["status"] == "ersatt" and settled["fragestatus"] == "inaktuell", settled
        assert db.rpc("zeus_planrepo_forlagg_383", {}) is None
    else:
        private_repo(db, fixture, github)
        task = queue(db, fixture)

    claim(db, fixture, task)
    proof = read_repo(db, fixture, task, github)
    print(f"G0/X6: ordinarie worker sparade läskvitto för {github.repo} vid lokal Git-SHA {proof['sha']}.", flush=True)
    if not early:
        baseline_reason = f"zeus_spärr: planen hänvisar inte till den godkända baslinjen ([BASELINE {fixture['baseline']}])"
        check_rejected_plan(db, fixture, task, plansvar(fixture, bound=False), baseline_reason)
        missing_gap = max(step["nr"] for step in fixture["gap"]) + 1
        check_rejected_plan(db, fixture, task, plansvar(fixture, gap_number=missing_gap),
                            "zeus_spärr: del 1 spårar inte till ett steg i gapet (gap_steg)")
        print("G0/X6: den ordinarie grinden nekade utelämnad baslinjereferens och okänt gapsteg.", flush=True)
        record_model(db, task, ALTERNATIV_MODELL)
    assert db.json("select count(*) from zeus_byggplaner where foreslagen_av_task=:'t'::uuid;", t=task) == 0
    plan = submit_plan(db, fixture, task)
    assert plan["repo_orsak"] is None and plan["repo_last_sha"] == proof["sha"]
    assert plan["repo_lasning_id"] == proof["id"] and plan["status"] == "forslag", plan
    stage = fixture["gap_step"]
    assert plan["fragestatus"] == "vantar" and stage["steg"] in plan["fraga_text"], plan
    assert plan["del"]["gap_steg"] == stage["nr"] and plan["del"]["titel"] == stage["steg"], plan
    assert plan["del"]["sokvagar"] == [LEVERABEL] and LEVERABEL in plan["del"]["klart_nar"][0], plan
    assert db.rpc("zeus_planrepo_forlagg_383", {}) is None
    db.execute("select zeus_byggplan_planera();")
    expected = {"mandat": fixture["board_sha"], "uppdrag": 2 if early else 1, "planer": 2 if early else 1,
                "bundna_planer": 1, "vantar": 1, "byggplats": 0, "infra": 0, "vercel": 0, "order": 0}
    assert count_and_mandate(db, fixture) == expected
    name = "Tidig plan fick avslag och exakt ett omtag" if early else "Privat repo och korrekt läskvitto före plan"
    print(f"G0/X6: {name}. Repo {github.repo}, verifierad lokal Git-SHA {proof['sha']}.", flush=True)
    if not early:
        from tests.db.g0_forsta_byggorder import prove_in_clone
        prove_in_clone(db, fixture, github, plan, directory)
    check_rollbacks(db, before, fixture, expected["planer"])
    if not early:
        return db.json("""
select jsonb_build_object('task', e.task_id, 'data', e.data, 'model', jsonb_build_array(l.provider,l.model))
from agent_events e
join zeus_byggplaner p on p.id::text=e.data->>'plan_id' and p.foreslagen_av_task=e.task_id and p.status='forslag'
join zeus_vaxel_log l on l.task_id=e.task_id and l.status='klar' and l.klass='skriva'
where e.task_id=:'task'::uuid and e.event_type='byggplan_foreslagen';
""", task=task)


def record_model(db, task, model):
    # Samma bokföringsövergång som Växelns normala reservation och kvittens.
    # Ingen leverantör anropas. Belopp och tokens kommer från provfixturen.
    db.execute("""
begin;
insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, status, kostnad_sek, exekverare,
                            styrkontrakt_version, styrkontrakt_sha256)
select t.workspace_id,t.id,'skriva',:'provider',:'model','reserverad',0.01,'g0-lokal-fixtur',
       t.styrkontrakt_version,t.styrkontrakt_sha256
from agent_tasks t where t.id=:'task'::uuid;
update zeus_vaxel_log set status='klar', kostnad_sek=0.01, tokens_in=10,tokens_out=10
where task_id=:'task'::uuid and status='reserverad' and exekverare='g0-lokal-fixtur';
commit;
""", service=True, task=task, provider=model[0], model=model[1])


def seed_actual_model_history(db, history):
    # Händelsen kommer från det lyckade, körda plansvaret i en systerklon.
    # Replikera den som lokal historik för att prova det ordinarie modellvalet.
    model = tuple(history["model"])
    assert model == ALTERNATIV_MODELL and history["data"]["plan_id"], history
    db.execute("""
insert into agent_tasks (id, goal, workspace_id, status, created_at, completed_at)
select :'task'::uuid, 'Tidigare lokalt verifierat modellförsök', w.id, 'completed',
       now()-interval '3 days', now()-interval '3 days' from zeus_workspaces w where w.slug='zeus';
""", task=history["task"])
    record_model(db, history["task"], model)
    db.execute("""
insert into agent_events (task_id,event_type,data)
values (:'task'::uuid,'byggplan_foreslagen',:'evidence'::jsonb);
insert into agent_events (event_type,data)
select 'modellval', jsonb_build_object('phase','ranking','klass','skriva','workspace_id',w.id,
  'locked',false,'selected',jsonb_build_object('provider',:'provider','model',:'model'))
from zeus_workspaces w where w.slug='zeus';
""", task=history["task"], evidence=history["data"], provider=model[0], model=model[1])


def prove_model_error(db, directory, missing_baseline, history=None):
    fixture = setup(db)
    before = apply_x6(db)
    github = LocalGitHub(directory)
    private_repo(db, fixture, github)
    if history:
        seed_actual_model_history(db, history)
    task = queue(db, fixture)
    claim(db, fixture, task)
    read_repo(db, fixture, task, github)
    owners = db.json("""
select coalesce(jsonb_agg(to_jsonb(a) order by a.id), '[]'::jsonb)
from zeus_agarbeslut a where a.project_id=:'p'::uuid;
""", p=fixture["project"])
    missing_gap = max(step["nr"] for step in fixture["gap"]) + 1
    reply = (plansvar(fixture, bound=False) if missing_baseline
             else plansvar(fixture, gap_number=missing_gap))
    reason = (f"zeus_spärr: planen hänvisar inte till den godkända baslinjen ([BASELINE {fixture['baseline']}])"
              if missing_baseline else "zeus_spärr: del 1 spårar inte till ett steg i gapet (gap_steg)")
    record_model(db, task, FEL_MODELL)
    db.execute("""
update agent_tasks set status='completed', completed_at=clock_timestamp(), result=:'resultat'
where id=:'task'::uuid and claimed_by=:'w'::uuid and status='running';
""", service=True, w=fixture["worker"], task=task, resultat=reply)
    if not history:
        # Två nya svep får inte skapa ett dubblettärende.
        assert db.json("select to_jsonb(zeus_byggplan_planera());") is None
        assert db.json("select to_jsonb(zeus_byggplan_planera());") is None
    result = db.json("""
select jsonb_build_object('status',t.status, 'reason',e.data->>'orsak',
  'budgetrad', (select count(*)=1 and bool_and(l.kostnad_sek=0.01) from zeus_vaxel_log l
     where l.task_id=t.id and l.status='klar'),
  'oppna', (select count(*) from zeus_arende a where a.project_id=:'p'::uuid and a.task_id=t.id
     and a.kalla='byggplan_omforsok' and a.migration='356' and a.status='oppen'
     and a.ansvarig='claude' and a.klass='arbete' and a.beskrivning like '%' || (e.data->>'orsak') || '%'),
  'oppna_totalt', (select count(*) from zeus_arende a where a.project_id=:'p'::uuid
     and a.kalla='byggplan_omforsok' and a.migration='356' and a.status in ('oppen','pagar')),
  'resultat356', (select count(*) from agent_events x where x.task_id=t.id
     and x.event_type='byggplan_planering_misslyckad' and x.data->>'orsak'=e.data->>'orsak'
     and (x.data#>>'{lage,tillats}')::boolean=:'retry'::boolean),
  'plans', (select count(*) from zeus_byggplaner p where p.project_id=:'p'::uuid),
  'uppdrag', (select count(*) from agent_tasks x where x.goal like '[TEXTLÄGE] [BYGGPLAN ' || :'p' || ']%'),
  'owner', (select coalesce(jsonb_agg(to_jsonb(a) order by a.id), '[]'::jsonb)
     from zeus_agarbeslut a where a.project_id=:'p'::uuid))
from agent_tasks t left join agent_events e on e.task_id=t.id and e.event_type='byggplan_forslag_nekat'
where t.id=:'task'::uuid;
""", task=task, p=fixture["project"], retry=bool(history))
    open_count = 0 if history else 1
    assert result == {"status": "failed", "reason": reason, "budgetrad": True, "oppna": open_count,
                      "oppna_totalt": open_count, "resultat356": 1, "plans": 0, "uppdrag": 1, "owner": owners}, result
    if not history:
        print(f"G0/356 beständigt felutfall: {reason}. En kostnadsbokföring, ett tekniskt ärende, ingen ny ägarfråga.", flush=True)
        check_rollbacks(db, before, fixture, 0)
        return
    retry = db.json("select to_jsonb(zeus_byggplan_planera());")
    assert retry and retry != task
    retry_evidence = db.json("""
select jsonb_build_object('via', e.data->>'via', 'orsak', t.goal,
  'belagt', e.data#>'{omforsok_356,val_belagt}', 'val', e.data#>>'{omforsok_356,vaxelns_val}')
from agent_events e join agent_tasks t on t.id=e.task_id
where e.task_id=:'retry'::uuid and e.event_type='byggplan_planering';
""", retry=retry)
    assert retry_evidence["via"] == "omforsok_356" and retry_evidence["belagt"] is True, retry_evidence
    assert reason in retry_evidence["orsak"] and retry_evidence["val"] == "/".join(history["model"]), retry_evidence
    assert db.json("select to_jsonb(zeus_byggplan_planera());") is None
    claim(db, fixture, retry)
    proof = read_repo(db, fixture, retry, github)
    record_model(db, retry, ALTERNATIV_MODELL)
    fixed = submit_plan(db, fixture, retry)
    assert fixed["repo_last_sha"] == proof["sha"] and fixed["repo_lasning_id"] == proof["id"]
    assert fixed["del"]["sokvagar"] == [LEVERABEL] and fixed["del"]["gap_steg"] == fixture["gap_step"]["nr"]
    assert fixed["fragestatus"] == "vantar"
    saved_model = db.json("""
select jsonb_agg(jsonb_build_object('model',l.provider||'/'||l.model,'cost',l.kostnad_sek))
from agent_tasks t join agent_events e on e.task_id=t.id and e.event_type='byggplan_foreslagen'
join zeus_vaxel_log l on l.task_id=t.id and l.klass='skriva' and l.status='klar'
where t.id=:'task'::uuid and t.status='completed' and e.data->>'plan_id'=:'plan';
""", task=retry, plan=fixed["plan"])
    assert saved_model == [{"model": retry_evidence["val"], "cost": 0.01}], saved_model
    assert db.json("select to_jsonb(zeus_byggplan_planera());") is None
    counters = count_and_mandate(db, fixture)
    assert counters == {"mandat": fixture["board_sha"], "uppdrag": 2, "planer": 1, "bundna_planer": 1,
                        "vantar": 1, "byggplats": 0, "infra": 0, "vercel": 0, "order": 0}, counters
    print(f"G0/356 beständigt felutfall: {reason}. Ett ordinarie omtag med belagd alternativ modell gav rätt plan.", flush=True)
    check_rollbacks(db, before, fixture, 1, receipts=2)


def clone_fixture(admin, stack, suffix):
    name = PROBE_DB + suffix
    admin.execute(f"create database {name} template {PROBE_DB};")
    stack.callback(admin.execute, f"drop database {name};")
    admin.execute(f"alter database {name} set zeus.g0_fixture = 'local-only';")
    return Database(admin.container, name)


def main():
    container, name, temp_dir = sys.argv[1:]
    if name != PROBE_DB or not re.fullmatch(r"zeus-g0-mandat-[a-zA-Z0-9]+", container):
        raise RuntimeError("G0/X6 kräver den ordinarie provbehållaren och exakta projektdatabasen.")
    network = run(["docker", "inspect", "--format", "{{.HostConfig.NetworkMode}}", container]).stdout.strip()
    if network != b"none":
        raise RuntimeError("G0/X6 kräver en PostgreSQL-behållare utan nätverk.")
    original = Database(container, name)
    read_fixture(original)
    admin = Database(container, "postgres")
    with ExitStack() as stack:
        med_408 = clone_fixture(admin, stack, "_med_408")
        late = clone_fixture(admin, stack, "_tidig_plan")
        missing_baseline = clone_fixture(admin, stack, "_saknad_baslinje")
        wrong_gap = clone_fixture(admin, stack, "_fel_gap")
        prove_408(med_408, Path(temp_dir) / "med-408")
        history = prove(original, Path(temp_dir) / "repo-forst", early=False)
        prove(late, Path(temp_dir) / "tidig-plan", early=True)
        prove_model_error(missing_baseline, Path(temp_dir) / "saknad-baslinje", missing_baseline=True)
        prove_model_error(wrong_gap, Path(temp_dir) / "fel-gap", missing_baseline=False, history=history)


if __name__ == "__main__":
    main()
