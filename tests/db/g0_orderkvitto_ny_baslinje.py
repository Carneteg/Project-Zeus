"""Den andra ordern kommer från en ny ägargodkänd baslinje i samma nätlösa G0-projekt."""
import base64
import json

from cloud import provision
from tests.db.g0_forsta_byggorder import owner_request
from tests.db.g0_repokvitto_worker import SYNTHETIC_REPO_ID, claim, plan_for, read_repo, run


SPEC = "docs/specifikation.md"
PRODUCT = "index.html"
CITATIONS = {
    SPEC: "Spara vattenståndet i centimeter och badtemperaturen i grader Celsius.",
    PRODUCT: "Det finns ännu inga resultat att visa.",
}
TITLE = "Bygg den lokala vattensidan för ortens mätvärden"
PROBE_RUN = 123702


def git_read_transport(repo, head):
    base = f"/repos/{repo.repo}"

    def request(host, path, headers, maximum, *, method="GET", body=None):
        assert host == "api.github.com" and method == "GET" and body is None and repo.head() == head
        if path == base + "/git/trees/" + head + "?recursive=1":
            entries = []
            for line in repo.git("ls-tree", "-r", "-l", head).decode().splitlines():
                meta, filename = line.split("\t", 1)
                mode, kind, sha, size = meta.split()
                assert kind == "blob"
                entries.append({"mode": mode, "type": kind, "sha": sha, "size": int(size), "path": filename})
            status, value = 200, {"tree": entries, "truncated": False,
                                  "sha": repo.git("rev-parse", head + "^{tree}").decode()}
        elif path == base + "/commits?sha=" + head + "&per_page=15":
            records = repo.git("log", "-15", "--format=%H%x09%cI%x09%s", head).decode().splitlines()
            commits = [line.split("\t", 2) for line in records]
            status, value = 200, [{"sha": sha, "commit": {"message": msg, "committer": {"date": dt}}}
                                  for sha, dt, msg in commits]
        elif path.startswith(base + "/git/blobs/"):
            sha = path.rsplit("/", 1)[-1]
            blob = run(["git", "-C", str(repo.directory), "cat-file", "blob", sha]).stdout
            status, value = 200, {"encoding": "base64", "content": base64.b64encode(blob).decode()}
        else:
            assert path == base or path.startswith(base + "/")
            status, value = repo.dispatch(path.split("?", 1)[0].split("/")[1:],
                                          {"ref": [head]} if path.endswith("?ref=" + head) else {},
                                          method, {}, headers)
            if status == 200 and path.startswith(base + "/contents/"):
                value["encoding"] = "base64"
                filename = path.split("/contents/", 1)[1].split("?", 1)[0]
                value["sha"] = repo.git("rev-parse", f"{head}:{filename}").decode()
        raw = json.dumps(value).encode()
        assert len(raw) <= maximum
        return status, raw

    return request


def collect_underlag(db, project, repo, head):
    """Kör riktig insamlingskod. Endast GitHub-HTTP ersätts av läsning från samma lokala Git-revision."""
    signatures = {
        "zeus_projekt_underlag_ta": "p_run_id bigint",
        "zeus_projekt_underlag_fil": "p_project uuid,p_lease uuid,p_run_id bigint,p_fil jsonb",
        "zeus_projekt_underlag_klar": "p_project uuid,p_lease uuid,p_run_id bigint,p_result jsonb",
    }
    active = {}

    def rpc(name, args):
        signature = signatures[name]
        keys = [field.split()[0] for field in signature.split(",")]
        assert args.keys() == set(keys)
        params = ", ".join(f"{key} => r.{key}" for key in keys)
        row = db.json(f"""select to_jsonb(public.{name}({params}))
from jsonb_to_record(:'args'::jsonb) r({signature});""", service=True, args=args)
        if name == "zeus_projekt_underlag_ta":
            assert row and row["project_id"] == project and row["repo"] == repo.repo, row
            assert row["repo_id"] == str(SYNTHETIC_REPO_ID) and row["djup"] == "djup" and row["filer"] == [], row
            active.update(row)
        return row

    receipt = provision.run_underlag_one(run_id=PROBE_RUN, rpc=rpc, github_token=lambda _: "lokalt-prov",
                                         storage=lambda path: None, request=git_read_transport(repo, head))
    assert receipt["status"] == "klar" and receipt["project_id"] == project, receipt
    found = db.json("""
select jsonb_object_agg(sokvag,jsonb_build_object('text',text,'sha',sha))
from zeus_projekt_utdrag where project_id=:'pid'::uuid and omgang=:'round'::int and kalla='repo' and last
and sokvag in ('docs/specifikation.md','index.html');
""", pid=project, round=str(active["omgang"]))
    assert found and set(found) == set(CITATIONS), found
    for path, quote in CITATIONS.items():
        assert found[path]["sha"] == repo.git("rev-parse", f"{head}:{path}").decode()
        content = run(["git", "-C", str(repo.directory), "show", f"{head}:{path}"]).stdout.decode()
        assert found[path]["text"] == content and quote in content, path
    return active["omgang"]


def model_result(document):
    return "Syntetiskt svar för detta G0-prov.\n\x60\x60\x60json\n" + json.dumps(document, ensure_ascii=False) + "\n\x60\x60\x60"


def complete_task(db, task, worker, output):
    result = db.json("""
update agent_tasks set status='completed', completed_at=clock_timestamp(), result=:'resultat'
where id=:'task'::uuid and claimed_by=:'w'::uuid and status='running' returning to_jsonb(id);
""", service=True, task=task, w=worker, resultat=model_result(output))
    assert result == task


def active_control_runs(db):
    return db.json("""
select coalesce(jsonb_agg(jsonb_build_object('id',k.id,'task',t.id,'status',k.status,
    'task_status',t.status,'source',t.source,
    'ide',case when t.source='systemkarta' then zeus_systemkarta_ide(t.id) end,
    'project',case when t.source='systemkarta' then zeus_systemkarta_projekt(t.id) end)),'[]')
from zeus_moln_korningar k join agent_tasks t on t.id=k.task_id
where k.byggorder_id is null and k.status in ('begard','startad');
""")


def start_control_run(db, task, run_id):
    """Följ den molnbegäran som den ordinarie textuppgiftskön redan skapade."""
    jobs = active_control_runs(db)
    assert len(jobs) == 1 and (jobs[0]["task"], jobs[0]["status"], jobs[0]["task_status"]) == (
        task, "begard", "pending"), jobs
    job = jobs[0]["id"]
    started = db.json("select to_jsonb(zeus_moln_start(:'job'::uuid,:'run'::bigint));",
                      service=True, job=job, run=str(run_id))
    assert started == task, (task, job, started)
    return job


def finish_control_run(db, job):
    result = db.json("select zeus_moln_klar(:'job'::uuid,'klar',0,null);", service=True, job=job)
    persisted = db.json("""
select jsonb_build_object('status',status,'kostnad_sek',kostnad_sek)
from zeus_moln_korningar where id=:'job'::uuid;
""", job=job)
    assert result == persisted == {"status": "klar", "kostnad_sek": None}, (job, result, persisted)
    print(f"G0 kontrollkörning {job} avslutad, oavräknad utan GitHub:s körningskvitto.", flush=True)


def claim_control_task(db, task, worker):
    assert db.json("select to_jsonb(id) from claim_specific_task_ws(:'w'::uuid,array['zeus'],:'task'::uuid);",
                   service=True, w=worker, task=task) == task
    assert db.json("""
update agent_tasks set status='running', started_at=clock_timestamp()
where id=:'task'::uuid and claimed_by=:'w'::uuid and status='claimed' returning to_jsonb(id);
""", service=True, w=worker, task=task) == task


def finish_queued_systemmaps(db, project, mandate, worker, tested):
    """Arbeta bara på den egna idéns/projektets kartuppgifter om de redan står först i kön."""
    while True:
        jobs = active_control_runs(db)
        if not jobs or all(row["source"] != "systemkarta" for row in jobs):
            return
        job, = jobs
        assert job["source"] == "systemkarta", jobs
        expect = (job["ide"], job["project"])
        if expect == (mandate["ide_id"], None):
            kind, run_id = "ide", PROBE_RUN + 10
        elif expect == (None, project):
            kind, run_id = "projekt", PROBE_RUN + 11
        else:
            raise AssertionError(f"En systemkarta för annat underlag står först: {job}")
        assert kind not in tested, (tested, job)
        task = job["task"]
        started = start_control_run(db, task, run_id)
        assert started == job["id"]
        claim_control_task(db, task, worker)
        source = db.json("select zeus_systemkarta_underlag(:'task'::uuid);", service=True, task=task)
        assert (source.get("ide_id"), source.get("project_id")) == expect and source["inventering"], source.keys()
        if kind == "projekt":
            assert source["acceptanskriterier"] == mandate["acceptanskriterier"]
        mapping = {
            "sammanfattning": "Syntetisk lokal systemkarta. En läsbar vattensida behöver ordnade observationer.",
            "komponenter": [{"id": "vattenvy", "namn": "Vattensida för ortens mätvärden", "lager": "gransnitt",
                            "status": "saknas", "utforande": "blockerat",
                            "atgard": "Bygg och prova lokal index.html för vattenstånd och badtemperatur."}],
            "kanter": [],
        }
        saved = db.json("select zeus_systemkarta_spara(:'task'::uuid,:'mapping'::jsonb);",
                        service=True, task=task, mapping=mapping)
        assert saved["systemkarta_id"] and saved["saknas"] == 1, saved
        assert db.json("""
select jsonb_build_array(ide_id,project_id) from zeus_systemkartor
where id=:'id'::uuid and task_id=:'task'::uuid;
""", id=saved["systemkarta_id"], task=task) == list(expect)
        complete_task(db, task, worker, {"systemkarta_id": saved["systemkarta_id"]})
        finish_control_run(db, started)
        tested.add(kind)
        print(f"G0 ordinarie systemkarta för {kind}: uppdrag {task}, molnkörning {started} avslutad.", flush=True)


def new_baseline(db, project, repo, head, round_number, previous, worker):
    task = db.json("""
select to_jsonb(id) from agent_tasks
where status='pending' and goal like '[TEXTLÄGE] [PROJEKTANALYS '||:'pid'||'] omgång '||:'round'||' mall %';
""", pid=project, round=str(round_number))
    assert task, "Insamlingskvittot köade ingen ny ordinarie baslinjeanalys"
    job = start_control_run(db, task, PROBE_RUN + 1)
    claim_control_task(db, task, worker)
    known = db.json("""
select jsonb_object_agg(nyckel,'känd – se ägarens avsikt'::text)
from zeus_projekt_avsikt where project_id=:'pid'::uuid and status='gallande' and kalla='agaren';
""", pid=project)
    assert known and len(known) == 9, known
    stage = {"nr": 1, "steg": TITLE,
             "utfall": "Lokal sida som visar vattenstånd och badtemperatur med mättid, ort och tydlig markering av saknad data.",
             "flyttar": "validering", "typ": "bygg", "klass": "A", "arbetsform": "isolerad",
             "kraver": [], "avsikt": ["hemsida"], "vantar_pa": []}
    report = {"format": "kort_v1", "projektets_namn": previous["rapport"]["projektets_namn"],
              "nulage": {"finns": [
                  {"text": "Den godkända specifikationen beskriver de två mätvärdenas enheter.",
                   "kallor": [{"sokvag": SPEC, "citat": CITATIONS[SPEC]}]},
                  {"text": "Startsidan är ännu projektmallen.", "kallor": [{"sokvag": PRODUCT, "citat": CITATIONS[PRODUCT]}]},
              ]}, "action_plan": [{"nr": 1, "text": stage["utfall"]}],
              "oppna_fragor": [], "agarens_avsikt": known}
    assert repo.head() == head
    complete_task(db, task, worker, {"rapport": report, "framtid": previous["framtid"], "gap": [stage]})
    row = db.json("""
select jsonb_build_object('id',a.id,'gap',a.gap,'decision',d.id,'version',a.version,'citat',a.citat)
from zeus_projektanalys a join zeus_agarbeslut d on d.id=a.agarbeslut_id and d.project_id=a.project_id
where a.task_id=:'task'::uuid and a.project_id=:'pid'::uuid and a.omgang=:'round'::int
and a.status='vantar_svar' and d.bunt='baslinje' and d.status='vantar';
""", task=task, pid=project, round=str(round_number))
    if not row:
        events = db.json("select jsonb_agg(data) from agent_events where task_id=:'task'::uuid;", task=task)
        raise AssertionError(f"Ny baslinje gav ingen riktig Proceed-fråga: {events}")
    assert row["version"] == previous["version"] + 1 and row["citat"] == 2 and row["gap"] == [stage], row
    finish_control_run(db, job)
    return row, stage


def next_product_order(db, fixture, repo, old_plan, owner, *, webbprov=()):
    project, head = fixture["project"], repo.head()
    required_db = ('zeus_selftest_g0_med_produkttester_order_b18' if webbprov
                   else 'zeus_selftest_g0_med_produkttester_order_gron')
    guard = db.json("""
select to_jsonb(current_database()=:'database'
and current_setting('zeus.g0_fixture',true)='local-only' and inet_server_addr() is null
and to_regclass('supabase_migrations.schema_migrations') is null);
""", database=required_db)
    if guard is not True:
        raise RuntimeError("Andra G0-ordern kräver den markerade, nätlösa kopian av det gröna provet.")
    previous = db.json("select to_jsonb(a) from zeus_projektanalys a where id=:'a'::uuid and project_id=:'pid'::uuid;",
                       a=fixture["baseline"], pid=project)
    assert previous["status"] == "godkand" and previous["gap"] == fixture["gap"]
    mandate = "select to_jsonb(m) from zeus_projektmandat m where project_id=:'pid'::uuid;"
    before = db.json(mandate, pid=project)
    mandate_criteria = before["acceptanskriterier"]
    assert before["board_sha"] == fixture["board_sha"] and len(mandate_criteria) == 3, before
    criteria = [*mandate_criteria, *webbprov]
    # Den ordinarie ägarfunktionen för djup läsning begär samtidigt nästa underlagsomgång.
    request = db.json(owner_request("select public.zeus_projekt_underlag_djup(:'pid'::uuid,'djup');"),
                      agare=owner, pid=project)
    assert request == {"project_id": project, "djup": "djup"}, request
    print(f"G0 simulerad ägarhandling: beställde ny djup baslinjeläsning för {project}.", flush=True)
    round_number = collect_underlag(db, project, repo, head)
    worker = db.json("select to_jsonb(id) from agent_workers where name='zeus-cloud' and enabled;")
    assert worker
    assert db.json("""
select count(*) from agent_tasks where claimed_by=:'w'::uuid and status in ('claimed','running');
""", w=fixture["worker"]) == 0
    db.execute("select zeus_exekverare_las_slapp(:'w'::uuid);", service=True, w=fixture["worker"])
    maps = set()
    finish_queued_systemmaps(db, project, before, worker, maps)
    basis, stage = new_baseline(db, project, repo, head, round_number, previous, worker)
    finish_queued_systemmaps(db, project, before, worker, maps)
    assert db.json("select to_jsonb(zeus_nasta_plan_hinder(:'pid'::uuid));", pid=project) == (
        "vantar: högst ett planeringsuppdrag per projekt och dygn")
    db.json(owner_request("select public.zeus_agarbeslut_svara(:'q'::uuid,'ja',:'text');"), agare=owner,
            q=basis["decision"], text="Simulerat Proceed för samma tre produktkrav och den lokala vattensidan.")
    print(f"G0 simulerad ägarhandling: Proceed för baslinje {basis['id']} via {basis['decision']}.", flush=True)
    assert db.json("""
select to_jsonb(count(*)=1) from zeus_malprofil m
join zeus_projektanalys a on a.id=m.analys_id and a.project_id=m.project_id
join zeus_agarbeslut d on d.id=a.agarbeslut_id and d.project_id=a.project_id
where m.project_id=:'pid'::uuid and m.analys_id=:'id'::uuid and m.status='gallande'
and m.kalla='agare_proceed' and a.status='godkand' and m.gap=a.gap and d.status='verkstalld';
""", pid=project, id=basis["id"])
    assert db.json("select to_jsonb(zeus_byggplan_planera());") is None
    # Samma dygnsfixtur som X6. Endast klockan hos den avslutade planeringsuppgiften flyttas.
    assert db.json("""
update agent_tasks t set created_at=now()-interval '24 hours 1 minute'
from zeus_byggplaner p where p.id=:'plan'::uuid and p.project_id=:'pid'::uuid
and t.id=p.foreslagen_av_task and t.status='completed' and p.status='klar' returning to_jsonb(t.id);
""", plan=old_plan["plan"], pid=project)
    task = db.json("select to_jsonb(zeus_byggplan_planera());")
    assert task, db.json("select to_jsonb(zeus_nasta_plan_hinder(:'pid'::uuid));", pid=project)
    bound = fixture | {"baseline": basis["id"], "worker": worker}
    job = start_control_run(db, task, PROBE_RUN + 2)
    claim(db, bound, task)
    proof = read_repo(db, bound, task, repo, path=PRODUCT)
    assert proof["lasta"] == [PRODUCT]
    plan_reply = {"motivering": f"[BASELINE {basis['id']}] Bygg nästa del med samma tre låsta kriterier.",
                  "delar": [{"nr": 1, "gap_steg": stage["nr"], "titel": TITLE, "mal": stage["utfall"],
                             "klart_nar": criteria, "sokvagar": [PRODUCT], "nya": [],
                             "uppskattad_sek": 3, "klass": "koda-liten"}]}
    complete_task(db, task, worker, plan_reply)
    plan = plan_for(db, task)
    if not plan:
        events = db.json("select jsonb_agg(data) from agent_events where task_id=:'task'::uuid;", task=task)
        raise AssertionError(f"Den andra planeringen gav inget riktigt förslag: {events}")
    assert plan["plan"] != old_plan["plan"] and plan["status"] == "forslag", plan
    assert (plan["repo_orsak"], plan["repo_last_sha"], plan["repo_lasning_id"]) == (None, head, proof["id"]), plan
    assert plan["del"]["sokvagar"] == [PRODUCT] and plan["del"]["klart_nar"] == criteria
    finish_control_run(db, job)
    order_query = """
select coalesce(jsonb_agg(to_jsonb(o) order by o.del_nr),'[]') from zeus_byggorder o
where o.project_id=:'pid'::uuid and o.plan_id=:'plan'::uuid;
"""
    assert db.json(order_query, pid=project, plan=plan["plan"]) == []
    db.json(owner_request("select public.zeus_agarbeslut_svara(:'q'::uuid,'ja',:'text');"), agare=owner,
            q=plan["fraga"], text="Simulerat JA till den isolerade vattensidan inom samma projektmandat.")
    plan = plan_for(db, task)
    order, = db.json(order_query, pid=project, plan=plan["plan"])
    assert plan["status"] == "godkand" and plan["fragestatus"] == "verkstalld", plan
    assert order["status"] == "planerad" and order["sokvagar"] == [PRODUCT] and order["klart_nar"] == criteria, order
    assert db.json("select to_jsonb(zeus_byggorder_nasta(:'pid'::uuid));", pid=project) is None
    assert db.json(order_query, pid=project, plan=plan["plan"]) == [order]
    assert db.json(mandate, pid=project) == before
    saved = db.json("select to_jsonb(a) from zeus_projektanalys a where id=:'id'::uuid;", id=previous["id"])
    assert saved == previous
    print("G0 simulerat plan-JA: " + json.dumps({"plan": plan["plan"], "order": order["id"], "repo_sha": head,
          "baslinje": basis["id"], "underlagsomgang": round_number, "sokvag": PRODUCT, "webbprov": list(webbprov)}, ensure_ascii=False), flush=True)
    return plan, order
