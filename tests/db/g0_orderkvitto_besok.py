"""091:s riktiga Edge-handler i nätlös Node, med sitt PostgREST-anrop kopplat till kastbar PostgreSQL."""
import json
import os
from pathlib import Path
import selectors
import subprocess

from tests.db.g0_orderkvitto_git import NODE_IMAGE


ROOT = Path(__file__).resolve().parents[2]
PARAMS = {"p_slug", "p_typ", "p_url", "p_hanvisare", "p_utm", "p_klick_id", "p_ip", "p_webblasare"}


def receive_beacon(database, raw, browser):
    entry = ROOT / "supabase/functions/besok"
    bridge = Path(__file__).with_name("g0_orderkvitto_vatten") / "besok.mjs"
    command = ["docker", "run", "--rm", "-i", "--network", "none", "--read-only", "--cap-drop=ALL",
               "--security-opt=no-new-privileges", "--pids-limit=64", "--memory=160m", "--user", f"{os.getuid()}:{os.getgid()}",
               "--mount", f"type=bind,src={entry},dst=/edge,readonly",
               "--mount", f"type=bind,src={bridge},dst=/bridge.mjs,readonly",
               NODE_IMAGE, "node", "--no-warnings", "--experimental-strip-types", "/bridge.mjs"]
    if not isinstance(raw, str) or not isinstance(browser, str):
        raise ValueError("091-provet behöver webbläsarens oförändrade POST-text och User-Agent.")
    with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, bufsize=1) as proc, selectors.DefaultSelector() as selector:
        selector.register(proc.stdout, selectors.EVENT_READ)

        def send(value):
            proc.stdin.write(json.dumps(value) + "\n")
            proc.stdin.flush()

        def read():
            if not selector.select(timeout=25):
                raise TimeoutError("Inget svar från den nätlösa 091-handlern")
            line = proc.stdout.readline()
            if not line:
                raise RuntimeError(f"Den nätlösa 091-handlern avbröts: {proc.stderr.read()[-600:]}")
            return json.loads(line)

        try:
            send({"raw": raw, "browser": browser})
            event = read()
            called = event["event"] == "rpc"
            if called:
                args = event["args"]
                assert args.keys() == PARAMS and args["p_webblasare"] == browser
                reply = database.json("""
select public.zeus_besok_registrera(r.p_slug,r.p_typ,r.p_url,r.p_hanvisare,r.p_utm,r.p_klick_id,r.p_ip,r.p_webblasare)
from jsonb_to_record(:'request'::jsonb) r(p_slug text,p_typ text,p_url text,p_hanvisare text,p_utm jsonb,
    p_klick_id text,p_ip text,p_webblasare text);
""", service=True, request=args)
                assert reply == {"sparad": True}, reply
                send(reply)
                event = read()
            assert event == {"event": "response", "status": 204, "calls": int(called)}, event
            proc.stdin.close()
            assert proc.wait(timeout=10) == 0, proc.stderr.read()[-600:]
            return called
        finally:
            if proc.poll() is None:
                proc.kill()
