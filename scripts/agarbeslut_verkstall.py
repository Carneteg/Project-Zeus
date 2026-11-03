"""Verkställer ägarens ja i beslutskön (183) för frågor av typen merge_pr.

Körs av .github/workflows/zeus-agarbeslut.yml: direkt när Tobias svarar ja (databasen startar
workflowet) och på schema som reserv. För varje fråga med svaret ja:

- PR:en redan mergad            -> verkstalld
- PR:en stängd                  -> misslyckad
- utkast                        -> markeras klar för granskning, mergas vid nästa körning
- efter main (behind)           -> väntar; Claude uppdaterar grenen (en push med workflowets
                                   token startar inte CI), sedan mergas den vid nästa körning
- konflikt (dirty)              -> misslyckad, Claude löser konflikten och frågar igen
- CI röd                        -> väntar; efter 72 timmar utan grön CI -> misslyckad
- CI grön och clean             -> squash-merge med exakt head, -> verkstalld

En väntande fråga (inget svar än) vars PR har mergats eller stängts utanför kön blir inaktuell.

211 (självbygget, docs/plan/SJALVBYGGE.md): en fråga som hör till en order i Zeus egen cell har en rad i
zeus_sjalvbygge_pr med orderns id och den head som CI och granskaren godkände. Då mergas bara exakt den headen
(har grenen ändrats efter granskningen blir frågan misslyckad), och efter mergen rapporteras den med
zeus_sjalv_mergad så att ordern blir godkänd med verifierad sha och nästa del planeras. Rapporten görs före
verkstalld; misslyckas den står frågan kvar som ja och nästa körning rapporterar igen. Övriga frågor som förut.
Ett nej och en obesvarad fråga verkställs aldrig. Skriptet läser och skriver bara via
REST/RPC med service-nyckeln och GitHub-token som workflowet ger det; inget av dem loggas.
"""
import datetime
import json
import os
import sys
import urllib.error
import urllib.request

REPO = os.environ.get("GITHUB_REPOSITORY", "Carneteg/Project-Zeus")
GRON = {"success", "neutral", "skipped"}
VANTA_MAX = datetime.timedelta(hours=72)


def _req(url, method="GET", headers=None, body=None):
    data = None if body is None else json.dumps(body).encode("utf-8")
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw)
        except Exception:
            return e.code, {"message": raw.decode("utf-8", "replace")[:300]}


class GitHub:
    def __init__(self, token):
        self.h = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
                  "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "zeus-agarbeslut"}

    def get(self, path):
        return _req("https://api.github.com/repos/" + REPO + path, headers=self.h)

    def call(self, method, path, body=None):
        return _req("https://api.github.com/repos/" + REPO + path, method, self.h, body)

    def graphql(self, query, variables):
        return _req("https://api.github.com/graphql", "POST", self.h, {"query": query, "variables": variables})


class Zeus:
    def __init__(self, url, key):
        self.url = url.rstrip("/")
        self.h = {"apikey": key, "Authorization": "Bearer " + key}

    def fragor(self):
        urval = "&typ=eq.merge_pr&status=in.(ja,vantar)&order=skapad_at"
        status, rows = _req(self.url + "/rest/v1/zeus_agarbeslut?select=id,typ,pr_nummer,status,besvarad_at,"
                            "zeus_sjalvbygge_pr(order_id,head_sha)" + urval, headers=self.h)
        if status != 200:
            # Före migration 211 finns inte zeus_sjalvbygge_pr; då finns inga självbyggda frågor heller.
            status, rows = _req(self.url + "/rest/v1/zeus_agarbeslut?select=id,typ,pr_nummer,status,besvarad_at"
                                + urval, headers=self.h)
        if status != 200 or not isinstance(rows, list):
            raise RuntimeError("beslutskön kunde inte läsas (HTTP %s)" % status)
        return rows

    def verkstall(self, fraga_id, status, resultat):
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_agarbeslut_verkstall", "POST", self.h,
                          {"p_id": fraga_id, "p_status": status, "p_resultat": resultat[:2000]})
        if code != 200:
            raise RuntimeError("resultatet kunde inte skrivas (HTTP %s): %s" % (code, (svar or {}).get("message")))

    def sjalv_mergad(self, order_id, sha):
        """211: ordern i Zeus egen cell blir godkänd med verifierad sha (zeus_sjalv_mergad)."""
        code, svar = _req(self.url + "/rest/v1/rpc/zeus_sjalv_mergad", "POST", self.h,
                          {"p_order": order_id, "p_sha": sha})
        if code != 200:
            raise RuntimeError("mergen kunde inte rapporteras (HTTP %s): %s" % (code, (svar or {}).get("message")))
        return svar


def sjalvbygge(fraga):
    """211: {'order_id', 'head_sha'} om frågan hör till en order i Zeus egen cell, annars None."""
    rad = fraga.get("zeus_sjalvbygge_pr")
    if isinstance(rad, list):
        rad = rad[0] if rad else None
    if isinstance(rad, dict) and rad.get("order_id") and rad.get("head_sha"):
        return rad
    return None


def ci_lage(gh, sha):
    """'gron', 'vantar' eller 'rod' för alla check runs på exakt den här commiten."""
    code, svar = gh.get("/commits/%s/check-runs?per_page=100" % sha)
    if code != 200:
        return "vantar", []
    runs = svar.get("check_runs") or []
    if not runs:
        return "vantar", []
    roda = [r["name"] for r in runs if r.get("status") == "completed" and r.get("conclusion") not in GRON]
    if roda:
        return "rod", roda
    if any(r.get("status") != "completed" for r in runs):
        return "vantar", []
    return "gron", []


def hantera(gh, zeus, fraga, nu):
    nr = fraga["pr_nummer"]
    sjalv = sjalvbygge(fraga)
    code, pr = gh.get("/pulls/%d" % nr)
    if code != 200:
        return "PR #%d kunde inte läsas (HTTP %s)" % (nr, code)
    if pr.get("merged"):
        if fraga["status"] == "vantar":
            zeus.verkstall(fraga["id"], "inaktuell", "PR #%d mergades utanför beslutskön." % nr)
        elif sjalv and pr["head"]["sha"] != sjalv["head_sha"]:
            zeus.verkstall(fraga["id"], "misslyckad", "PR #%d mergades med en annan head än den granskade." % nr)
        else:
            if sjalv:
                # En tidigare körning mergade men hann inte rapportera; samma rapport igen är ofarlig.
                zeus.sjalv_mergad(sjalv["order_id"], sjalv["head_sha"])
            zeus.verkstall(fraga["id"], "verkstalld", "PR #%d var redan mergad (%s)." % (nr, pr.get("merge_commit_sha", "")[:7]))
        return "#%d redan mergad" % nr
    if pr.get("state") == "closed":
        if fraga["status"] == "vantar":
            zeus.verkstall(fraga["id"], "inaktuell", "PR #%d stängdes utan merge." % nr)
        else:
            zeus.verkstall(fraga["id"], "misslyckad", "PR #%d är stängd och kan inte mergas." % nr)
        return "#%d stängd" % nr
    if fraga["status"] != "ja":
        return "#%d väntar på ditt svar" % nr

    if pr.get("draft"):
        code, _ = gh.graphql("mutation($id:ID!){markPullRequestReadyForReview(input:{pullRequestId:$id}){clientMutationId}}",
                             {"id": pr["node_id"]})
        return "#%d markerad klar för granskning (HTTP %s)" % (nr, code)

    head = pr["head"]["sha"]
    if sjalv and head != sjalv["head_sha"]:
        zeus.verkstall(fraga["id"], "misslyckad",
                       "PR #%d har ändrats efter Zeus granskning (%s, granskad %s); den mergas inte." %
                       (nr, head[:7], sjalv["head_sha"][:7]))
        return "#%d ändrad efter granskningen" % nr
    lage, roda = ci_lage(gh, head)
    besvarad = datetime.datetime.fromisoformat(fraga["besvarad_at"].replace("Z", "+00:00"))
    if lage != "gron":
        if nu - besvarad > VANTA_MAX:
            zeus.verkstall(fraga["id"], "misslyckad",
                           "PR #%d fick inte grön CI inom 72 timmar efter ditt ja%s." %
                           (nr, (" (röd: " + ", ".join(roda[:5]) + ")") if roda else ""))
            return "#%d gav upp efter 72 h" % nr
        return "#%d väntar på CI (%s)" % (nr, ", ".join(roda[:5]) or "körs")

    state = pr.get("mergeable_state")
    if state == "behind":
        # En push med workflowets token startar inte CI, så grenen uppdateras av Claude (som bevakar
        # sina PR:er) och inte här; frågan väntar under tiden.
        return "#%d ligger efter main; väntar på att grenen uppdateras" % nr
    if state == "dirty":
        zeus.verkstall(fraga["id"], "misslyckad", "PR #%d har en konflikt mot main. Claude löser den och frågar igen." % nr)
        return "#%d konflikt" % nr
    if state not in ("clean", "unstable", "has_hooks"):
        return "#%d väntar (merge-läge %s)" % (nr, state)

    code, svar = gh.call("PUT", "/pulls/%d/merge" % nr, {"merge_method": "squash", "sha": head})
    if code == 200 and (svar or {}).get("merged"):
        if sjalv:
            zeus.sjalv_mergad(sjalv["order_id"], head)
        zeus.verkstall(fraga["id"], "verkstalld",
                       "PR #%d mergad som %s efter grön CI på %s." % (nr, svar.get("sha", "")[:7], head[:7]))
        return "#%d mergad" % nr
    return "#%d kunde inte mergas nu (HTTP %s: %s)" % (nr, code, (svar or {}).get("message", "")[:200])


def main():
    gh = GitHub(os.environ["GITHUB_TOKEN"])
    zeus = Zeus(os.environ["SUPABASE_URL"], os.environ["SUPABASE_SERVICE_ROLE_KEY"])
    nu = datetime.datetime.now(datetime.timezone.utc)
    fel = 0
    for fraga in zeus.fragor():
        try:
            print(hantera(gh, zeus, fraga, nu))
        except Exception as e:  # en fråga får inte stoppa de andra
            fel += 1
            print("fråga %s: %s" % (fraga.get("id"), e), file=sys.stderr)
    return 1 if fel else 0


if __name__ == "__main__":
    sys.exit(main())
