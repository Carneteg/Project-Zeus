"""Workerns läsning av projektanalysens databasgrind mot riktiga händelser (granskningen av projektanalysen, L5).

Läser en JSON-rad per fall på stdin (tests/db/projektanalys_grind_319.sh: målets början, rapporterna och 319:s
händelser ur en riktig PG) och kör worker_v1_2.logga_baslinje_provning mot en klient med samma frågeform som PostgREST
(eq, order desc på created_at, limit). Inga nycklar, inga anrop utåt; workern laddas med stubbarna i
tests/test_board_os.py. Avslutar med kod 1 vid första avvikelsen.
"""
import contextlib
import io
import json
import sys
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
with contextlib.redirect_stdout(io.StringIO()):
    import test_board_os as base  # stubbar skrivbordsmodulerna och laddar workern

worker, agent = base.worker, base.agent


class Svar:
    def __init__(self, data):
        self.data = data


class Fraga:
    """Bara det logga_baslinje_provning använder: select, eq, order(desc), limit, execute."""

    def __init__(self, rader):
        self.rader, self.filter, self.ordning, self.max = rader, [], None, None

    def select(self, *_a, **_k):
        return self

    def eq(self, kol, varde):
        self.filter.append((kol, varde))
        return self

    def order(self, kol, desc=False):
        self.ordning = (kol, desc)
        return self

    def limit(self, n):
        self.max = n
        return self

    def execute(self):
        rader = [r for r in self.rader if all(r.get(k) == v for k, v in self.filter)]
        if self.ordning:
            rader.sort(key=lambda r: str(r.get(self.ordning[0]) or ""), reverse=self.ordning[1])
        return Svar(rader[: self.max] if self.max is not None else rader)


class Klient:
    def __init__(self, handelser):
        self.handelser = handelser

    def table(self, namn):
        if namn != "agent_events":
            raise AssertionError("workern läste " + namn)
        return Fraga(self.handelser)


def kor(fall):
    loggat = []
    with mock.patch.object(worker, "log_db_event",
                           side_effect=lambda c, typ, data=None, **k: loggat.append((typ, data, k))), \
            contextlib.redirect_stdout(io.StringIO()):
        utfall = worker.logga_baslinje_provning(Klient(fall["handelser"]), fall["task_id"], "w-grind", fall["goal"])
    return utfall, loggat


def fel(text):
    print("PA-grind FEL: " + text, file=sys.stderr)
    sys.exit(1)


def main():
    fallen = {f["namn"]: f for f in (json.loads(r) for r in sys.stdin if r.startswith("{"))}
    if set(fallen) != {"sparad", "nekad", "versal"}:
        fel("fallen saknas: %s" % sorted(fallen))
    typer = {n: [h["event_type"] for h in f["handelser"]] for n, f in fallen.items()}

    s = fallen["sparad"]
    if typer["sparad"] != ["projektanalys_sparad"] or len(s["rapporter"]) != 1:
        fel("en giltig rapport gav inte en sparad rapport: %s %s" % (typer["sparad"], s["rapporter"]))
    utfall, loggat = kor(s)
    vantat = {"utfall": "sparad", "analys_id": s["rapporter"][0]["id"], "version": s["rapporter"][0]["version"]}
    if utfall != vantat or [x[0] for x in loggat] != ["projektanalys_provning"] or loggat[0][1] != vantat \
            or loggat[0][2] != {"task_id": s["task_id"], "worker_id": "w-grind"}:
        fel("workern läste den sparade rapporten som %s (väntat %s)" % (utfall, vantat))
    print("PA-grind OK: en giltig rapport sparas av triggern (version %s), och workern loggar sparad med samma analys_id"
          % vantat["version"])

    n = fallen["nekad"]
    if typer["nekad"] != ["projektanalys_nekad"] or n["rapporter"]:
        fel("ogiltig JSON gav inte ett nekande utan rapport: %s %s" % (typer["nekad"], n["rapporter"]))
    data = n["handelser"][0]["data"]
    if data.get("kod") != "22P02" or not str(data.get("orsak") or "").startswith("zeus_spärr:"):
        fel("nekandet saknar felkoden 22P02 eller den fasta orsaken: %s" % data)
    utfall, loggat = kor(n)
    vantat = {"utfall": "nekad", "kod": "22P02", "orsak": str(data["orsak"])[:300]}
    if utfall != vantat or loggat[0][1] != vantat:
        fel("workern läste nekandet som %s (väntat %s)" % (utfall, vantat))
    print("PA-grind OK: ogiltig JSON nekas av triggern (22P02, fast orsak), och workern loggar nekad med samma kod och orsak")

    v = fallen["versal"]
    if v["rapporter"] or typer["versal"] != ["projektanalys_nekad"]:
        fel("målet med versala hexsiffror sparades eller nekades inte: %s %s" % (typer["versal"], v["rapporter"]))
    utfall, loggat = kor(v)
    if agent._is_baseline_goal(v["goal"]):
        kod = v["handelser"][0]["data"].get("kod")
        if not utfall or utfall.get("utfall") != "nekad" or utfall.get("kod") != kod:
            fel("workern godtar målet med versaler som baslinje men loggade %s, inte grindens nekande" % utfall)
        print("PA-grind OK: versala hexsiffror: triggern nekar (%s) och sparar inget; workern godtar målet och loggar nekad"
              % kod)
    else:
        if utfall is not None or loggat:
            fel("workern godtar inte målet med versaler men loggade %s" % utfall)
        print("PA-grind OK: versala hexsiffror: triggern nekar och sparar inget; workern läser inte målet som baslinje")


if __name__ == "__main__":
    main()
