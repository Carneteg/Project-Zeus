"""Nätlöst hemvist för G0:s första ordinarie inlämning mot det redan lästa repot."""

from pathlib import Path
import json
import subprocess

from cloud import github_app, projektbygge, projektpr
from cloud.test_projektbygge import FakeVaxel, tool


DELIVERABLE = "docs/specifikation.md"
PR_NUMBER = 7
RPC = {
    "zeus_byggorder_kontext": ":'p_task'::uuid",
    "zeus_byggorder_inlamnad": ":'p_order'::uuid, :'p_kostnad_sek'::numeric, :'p_pr'::integer, :'p_head'::text",
}
ORDER_SNAPSHOT = """
select jsonb_build_object('order', to_jsonb(o),
  'ordrar', (select count(*) from zeus_byggorder where plan_id=o.plan_id and del_nr=o.del_nr),
  'kvitton', (select count(*) from zeus_projekt_leveranskvitton where order_id=o.id))
  from zeus_byggorder o where o.id=:'order_id'::uuid;
"""


class _CiBoundary(Exception):
    """Provet lämnar det inlämnade arbetet vid första begäran om extern CI."""


class _BuildDatabase:
    def __init__(self, db):
        self.db = db
        self.submissions = []

    def rpc(self, name, args):
        value = self.db.json(f"select to_jsonb(public.{name}({RPC[name]}))::text;", service=True, **args)
        if name == "zeus_byggorder_inlamnad":
            self.submissions.append(dict(args))
        return value


class _LocalSubmission:
    def __init__(self, github, slug, run_id, *, number=PR_NUMBER):
        self.github = github
        self.remote = f"https://github.com/{github.repo}.git"
        self.prefix = f"/repos/{github.repo}"
        self.branch = f"zeus/p-{slug}-{run_id}"
        self.permissions = []
        self.pr = None
        self.number = number
        self.check_sha = None

    def token(self, permissions):
        self.permissions.append(dict(permissions))
        return "tok-lokal-fixtur"

    def run_git(self, cmd, **kwargs):
        assert cmd[0] == "git", cmd[0]
        if cmd[1] in ("fetch", "push"):
            assert cmd.count(self.remote) == 1, cmd[1]
        args = [str(self.github.directory) if part == self.remote else part for part in cmd]
        env = kwargs.pop("env") | {"GIT_ALLOW_PROTOCOL": "file"}
        return subprocess.run(args, env=env, **kwargs)

    def request(self, method, path, headers, body, maximum):
        assert headers.get("Authorization") == "Bearer tok-lokal-fixtur"
        if method == "POST" and path == self.prefix + "/pulls":
            assert self.pr is None, "fler än en lokal PR"
            data = json.loads(body)
            assert data["base"] == "main" and data["head"] == self.branch
            assert data["maintainer_can_modify"] is False
            head = self.github.git("rev-parse", f"refs/heads/{self.branch}").decode().strip()
            self.pr = {"number": self.number, "head": head}
            payload = {"number": self.number, "html_url": f"https://github.com/{self.github.repo}/pull/{self.number}"}
            raw = json.dumps(payload).encode()
            assert len(raw) <= maximum
            return 201, raw
        if self.pr is not None and method == "GET":
            head = self.pr["head"]
            if path == self.prefix + f"/commits/{head}/check-runs?per_page=100":
                self.check_sha = head
                raise _CiBoundary
        raise AssertionError(f"otillåtet providermoment i lokalt prov: {method} {path}")


def _forbid_shell(*_args, **_kwargs):
    raise AssertionError("det isolerade källprovet behöver inget modellanrop eller skalverktyg")


def _submit_replay(db, args, before):
    # Varje db-anrop öppnar en ny psql-session i provets egen databas.
    replay = _BuildDatabase(db)
    replay.rpc("zeus_byggorder_inlamnad", args)
    assert db.json(ORDER_SNAPSHOT, order_id=args["p_order"]) == before

    head = args["p_head"]
    other = ("0" if head[0] != "0" else "1") + head[1:]
    rejected = db.execute(
        f"select public.zeus_byggorder_inlamnad({RPC['zeus_byggorder_inlamnad']});",
        service=True, allowed_failure=True, **(args | {"p_head": other}),
    )
    assert rejected.returncode and "ordern är redan inlämnad" in rejected.stderr.decode()
    assert db.json(ORDER_SNAPSHOT, order_id=args["p_order"]) == before


def prove_submission(db, fixture, github, plan, order, checkout_dir):
    """Pröva riktig molninlämning från en startad order. GitHub och modell är lokala fixturer."""
    payload = dict(order["molnbygg_payload"])
    assert payload["order_id"] == order["id"] and payload["project_id"] == fixture["project"]
    assert payload["repo"] == github.repo and payload["forsok"] == 0
    assert payload["sokvagar"] == plan["del"]["sokvagar"] == [DELIVERABLE]
    assert payload["klart_nar"] == plan["del"]["klart_nar"]
    assert plan["status"] == "godkand" and plan["repo_orsak"] is None
    base = github.head().strip()
    assert base == plan["repo_last_sha"] and plan["repo_lasning_id"]
    initial = db.json(ORDER_SNAPSHOT, order_id=order["id"])
    assert initial["order"]["status"] == "byggs"
    assert initial["order"]["plan_id"] == plan["plan"] and initial["order"]["del_nr"] == payload["del_nr"]
    assert initial["order"]["head_sha"] is None and initial["order"]["pr_nummer"] is None
    assert initial["kvitton"] == 0
    projektbygge.validate_order(payload, github.repo.split("/")[0])
    run_id = db.json("""
select to_jsonb(github_run_id) from zeus_moln_korningar
where id=:'korning'::uuid and task_id=:'task'::uuid
  and byggorder_id=:'order_id'::uuid and status='startad';
""", korning=payload["korning_id"], task=payload["task_id"], order_id=order["id"])
    assert type(run_id) is int and run_id > 0

    criteria = "\n".join(f"- {item}" for item in payload["klart_nar"])
    specification = (f"# {payload['titel']}\n\n{payload['mal']}\n\n"
                     "Projektet visar vattenstånd och badtemperatur för platsen i den godkända baslinjen.\n\n"
                     f"## Klart när\n\n{criteria}\n")
    journal = projektbygge.journal_path(payload)
    order_file = projektbygge.order_path(payload)
    builder = FakeVaxel([
        [tool("write_file", 1, sokvag=DELIVERABLE, innehall=specification)],
        [tool("write_file", 2, sokvag=journal,
              innehall=f"# Byggjournal\n\n## Del {payload['del_nr']}: {payload['titel']}\n"
                       f"Skrev {DELIVERABLE} från den godkända plandelens kriterier.\n"),
         tool("klar", 3, sammanfattning="Specifikationen finns för den godkända plandelen.")],
    ], kostnad=0)
    builder.modeller = {"fixture/local"}

    def model(klass, version):
        assert klass == payload["klass"] and version == "zeus_projektbygge_v1"
        return builder

    adapter = _LocalSubmission(github, payload["slug"], run_id)
    db_adapter = _BuildDatabase(db)
    try:
        projektpr.run_order(
            payload, db=db_adapter, tokens=adapter.token, vaxel_factory=model, workroot=Path(checkout_dir),
            run_id=run_id, request=adapter.request, run=adapter.run_git, sandbox=_forbid_shell,
            bevis=None, granskarfamiljer=lambda: [], granskning_typad=True, publicering=None,
        )
    except _CiBoundary:
        pass
    else:
        raise AssertionError("provet nådde inte gränsen vid första CI-läsningen")

    assert adapter.permissions == [github_app.BUILD_READ_PERMISSIONS, github_app.PUBLISH_PERMISSIONS]
    assert adapter.pr is not None and adapter.check_sha == adapter.pr["head"]
    head = adapter.pr["head"]
    assert github.head().strip() == base
    assert github.git("rev-parse", f"{head}^").decode().strip() == base
    paths = set(github.git("diff", "--name-only", "--no-renames", base, head).decode().splitlines())
    assert paths == {DELIVERABLE, order_file, journal}, paths
    assert github.git("show", f"{head}:{DELIVERABLE}").decode().strip() == specification.strip()
    assert github.git("show", f"{head}:ORDER.md") == github.git("show", f"{base}:ORDER.md")

    assert len(db_adapter.submissions) == 1
    args = db_adapter.submissions[0]
    assert args == {"p_order": order["id"], "p_pr": PR_NUMBER, "p_head": head, "p_kostnad_sek": 0}
    submitted = db.json(ORDER_SNAPSHOT, order_id=order["id"])
    row = submitted["order"]
    assert row["status"] == "granskas" and row["pr_nummer"] == PR_NUMBER and row["head_sha"] == head
    assert row["verifierad_sha"] is None and submitted["kvitton"] == 0
    assert submitted["ordrar"] == initial["ordrar"] == 1
    _submit_replay(db, args, submitted)
    return {
        "project_id": fixture["project"], "plan_id": plan["plan"], "order_id": order["id"],
        "repo": github.repo, "base_sha": base, "head_sha": head, "pr_nummer": PR_NUMBER, "run_id": run_id,
        "status": "granskas", "ok": False, "ci": "ej_observerad", "conditional": True,
    }
