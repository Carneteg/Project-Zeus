"""G0:s lokala GitHub-gräns. Produktens egna tester kör från den exakta Git-revisionen före varje checks-svar."""
import io
import json
import os
from pathlib import Path
import subprocess
import tarfile
import tempfile

from tests.db.g0_forsta_byggorder_git import _LocalSubmission, DELIVERABLE, PR_NUMBER


NODE_IMAGE = "node:22-bookworm-slim@sha256:4b150b48b4116e2a22f2c39cc27025fbf4f153e2078fd3b14d159fdb5c7279da"


def specification_text(payload):
    criteria = "\n".join(f"- {item}" for item in payload["klart_nar"])
    return (f"# {payload['titel']}\n\n{payload['mal']}\n\n"
            "## Datamodell och flöde\n\n"
            "Läs senaste observationen för stationsorten från datakällan. Bind stationens identitet till orten "
            "före presentation. Spara vattenståndet i centimeter och badtemperaturen i grader Celsius. "
            "Varje observation innehåller mättid i ISO 8601 med tidszon. Vyn visar ort och mättid intill värdet. "
            "När ett mätvärde saknas visas \u201dData saknas\u201d för mätningen. Ett saknat värde får aldrig bli noll.\n\n"
            f"## Klart när\n\n{criteria}\n")


def document_facts(github, head):
    contents = github.git("show", f"{head}:{DELIVERABLE}").decode()
    design = contents.partition("## Datamodell och flöde")[2].partition("## Klart när")[0].casefold()
    expected = {"dataflöde": "senaste observationen för stationsorten från datakällan",
                "vattenstånd": "vattenståndet i centimeter", "temperatur": "badtemperaturen i grader celsius",
                "mättid": "iso 8601 med tidszon", "ort": "visar ort och mättid",
                "saknad data": "ett saknat värde får aldrig bli noll"}
    return {field: text in design for field, text in expected.items()}


def project_ci(github, head):
    workflow = github.git("show", f"{head}:.github/workflows/ci.yml").decode()
    assert NODE_IMAGE in workflow and "npm ci --ignore-scripts --no-audit --no-fund" in workflow and "run: npm test" in workflow
    with tempfile.TemporaryDirectory() as tmp:
        with tarfile.open(fileobj=io.BytesIO(subprocess.check_output(["git","-C",str(github.directory),"archive","--format=tar",head]))) as archive:
            assert all(member.isfile() or member.isdir() for member in archive.getmembers())
            archive.extractall(tmp, filter="data")
        result = subprocess.run(["docker", "run", "--rm", "--network", "none", "--read-only",
            "--cap-drop=ALL", "--security-opt=no-new-privileges", "--pids-limit=128", "--memory=512m",
            "--user", f"{os.getuid()}:{os.getgid()}", "--mount", f"type=bind,src={tmp},dst=/source,readonly",
            "--tmpfs", "/tmp:rw,mode=1777", "--tmpfs", "/job:rw,mode=1777",
            "-e", "HOME=/tmp", "-w", "/job", NODE_IMAGE, "sh", "-ec",
            "cp -R /source/. .; if [ -f package-lock.json ]; then npm ci --offline --ignore-scripts --no-audit --no-fund; fi; npm test"],
            capture_output=True, timeout=100)
        details = (result.stdout + result.stderr).decode(errors="replace")
        print(f"G0 projekt-CI på {head}: Node 22, exit {result.returncode}\n{details[-1000:]}", flush=True)
        assert "# tests" in details and "# pass" in details, details[-2300:]
        return result.returncode == 0


class LocalChecks(_LocalSubmission):
    def __init__(self, github, slug, run_id, *, on_submitted, facts=document_facts, number=PR_NUMBER):
        super().__init__(github, slug, run_id, number=number)
        self.check_facts = facts
        self.on_submitted = on_submitted
        self.slug = slug
        self.base = github.head()
        self.ci_ok = self.facts = self.merge_sha = None
        self.comments = []

    def request(self, method, path, headers, body, maximum):
        assert headers.get("Authorization") == "Bearer tok-lokal-fixtur"
        if self.pr is None:
            return super().request(method, path, headers, body, maximum)
        head = self.pr["head"]
        if method == "GET" and path == self.prefix + f"/commits/{head}/check-runs?per_page=100":
            assert self.github.git("rev-parse", f"refs/heads/{self.branch}").decode() == head
            self.on_submitted(head)
            if self.ci_ok is None:
                self.ci_ok = project_ci(self.github, head)
                self.facts = self.check_facts(self.github, head)
            return 200, json.dumps({"check_runs":[{"name":"test","app":{"slug":"github-actions"},
                       "status":"completed","conclusion":"success" if self.ci_ok else "failure"}]}).encode()
        if method == "GET" and path == self.prefix + f"/commits/{head}/status":
            return 200, b'{"statuses":[]}'
        if method == "POST" and path == self.prefix + f"/issues/{self.pr['number']}/comments":
            self.comments.append(json.loads(body)["body"])
            return 201, b'{}'
        if method == "PUT" and path == self.prefix + f"/pulls/{self.pr['number']}/merge":
            request = json.loads(body)
            assert request["merge_method"] == "squash" and request["sha"] == head and self.ci_ok is True
            assert self.github.head() == self.base
            tree = self.github.git("rev-parse", head+"^{tree}").decode()
            self.merge_sha = self.github.git("commit-tree", tree, "-p", self.base, data=request["commit_title"].encode()).decode()
            self.github.git("update-ref","refs/heads/main",self.merge_sha,self.base)
            assert self.github.head() == self.merge_sha
            return 200, json.dumps({"merged":True,"sha":self.merge_sha}).encode()
        if method == "GET" and self.merge_sha and path == self.prefix + f"/commits/{self.merge_sha}/status":
            assert self.github.head() == self.merge_sha
            return 200, json.dumps({"statuses":[{"context":"Vercel – zeus-"+self.slug,"state":"success"}]}).encode()
        raise AssertionError(f"Oväntat lokalt GitHub-gränsanrop: {method} {path}")
