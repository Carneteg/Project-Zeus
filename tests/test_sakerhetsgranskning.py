"""Regressionstester för ChatGPT:s säkerhetsgranskning 2026-10-17.

1. run_shell: exakta kommandon och argument, inte prefix; läsningar skiljs
   från ändringar; variabler är aldrig gröna (POSIX och Windows).
2. Skalet ärver inte workerns nycklar.
3. fetch_url når bara publika adresser, även efter DNS och omdirigering
   (attrapp-DNS och en lokal server; inga riktiga interna tjänster).
4. Inget hemligt hamnar i audit.jsonl eller i godkännandets beskrivning.
5. Bara en saknad 095 ger det gamla godkännandeflödet.
"""
import http.server
import json
import os
import socket
import sys
import tempfile
import threading
import types
import unittest
import urllib.error
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_board_os as base  # stubs the desktop modules and loads the worker

worker, agent = base.worker, base.agent
REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO))
import nathamtning  # noqa: E402
import safety_v2 as s  # noqa: E402

HEMLIS = "sk-ant-api03-SYNTETISKTESTVARDE0123456789abcdef"


def niva(action, args):
    return s.classify_action_v2(action, args, {})[0]


class Skal(unittest.TestCase):
    def setUp(self):
        self.env = os.environ.pop("SHELL_ALLOWLIST", None)

    def tearDown(self):
        os.environ.pop("SHELL_ALLOWLIST", None)
        if self.env is not None:
            os.environ["SHELL_ALLOWLIST"] = self.env

    def test_the_reported_commands_need_the_owner(self):
        for c in ("git branch -D demo-branch", "git remote remove origin", "lsanything", "echo $HOME",
                  "git branch ny-gren", "git remote add x https://e.se", "git diff --output=x", "git log --output=x",
                  "date -s 2020-01-01", "git statusx", "pip install requests", "npm ls; rm -rf x"):
            self.assertNotEqual(niva("run_shell", {"command": c}), s.GREEN, c)

    def test_variables_and_quotes_are_never_green_on_posix_or_windows(self):
        for c in ("echo $HOME", "echo ${PATH}", "echo %USERPROFILE%", "ls ~", "echo 'x'", 'echo "x"'):
            self.assertEqual(niva("run_shell", {"command": c}), s.RED, c)

    def test_reads_stay_green(self):
        for c in ("git status", "git status -s", "git log --oneline -n 5", "git log -20", "git diff --stat",
                  "git diff --cached", "git branch", "git branch -a", "git remote -v", "ls", "ls -la src",
                  "dir", "dir /b", "dir src\\sub", "pwd", "whoami", "cd ..", "echo hej", "python --version",
                  "pip list", "npm ls", "GIT STATUS"):
            self.assertEqual(niva("run_shell", {"command": c}), s.GREEN, c)

    def test_the_owners_additions_are_exact_unless_they_end_with_a_star(self):
        os.environ["SHELL_ALLOWLIST"] = "npm test, pytest *"
        self.assertEqual(niva("run_shell", {"command": "npm test"}), s.GREEN)
        self.assertEqual(niva("run_shell", {"command": "npm test --watch"}), s.RED)
        self.assertEqual(niva("run_shell", {"command": "pytest -q tests"}), s.GREEN)
        self.assertEqual(niva("run_shell", {"command": "pytestx"}), s.RED)
        self.assertEqual(niva("run_shell", {"command": "pytest -q && rm x"}), s.RED)
        self.assertEqual(niva("run_shell", {"command": "pytest $X"}), s.RED)
        self.assertIn("npm test", s.get_shell_allowlist())


class Miljo(unittest.TestCase):
    def test_the_shell_does_not_inherit_keys(self):
        fake = {"PATH": "/bin", "SUPABASE_SERVICE_ROLE_KEY": "x", "STRIPE_KEY_LIVE": "x", "ANTHROPIC_API_KEY": "x",
                "ZEUS_PRODUKTER_REPO": "x", "Path": "C:\\Windows", "SystemRoot": "C:\\Windows"}
        miljo = agent.skal_miljo(fake)
        self.assertEqual(set(miljo) - {"PYTHONDONTWRITEBYTECODE", "GIT_TERMINAL_PROMPT"}, {"PATH", "Path", "SystemRoot"})

    def test_a_real_command_cannot_read_a_secret_from_the_worker(self):
        os.environ["ZEUS_TEST_HEMLIS"] = HEMLIS
        try:
            cmd = f'"{sys.executable}" -c "import os; print(os.environ.get(\'ZEUS_TEST_HEMLIS\', \'saknas\'))"'
            res = agent.run_shell_killable(cmd, timeout=30)
        finally:
            del os.environ["ZEUS_TEST_HEMLIS"]
        self.assertTrue(res["success"], res)
        self.assertEqual(res["stdout"].strip(), "saknas")


class _Server(http.server.BaseHTTPRequestHandler):
    traffar = []
    user_agents = []

    def do_GET(self):
        _Server.traffar.append(self.path)
        _Server.user_agents.append(self.headers.get("User-Agent"))
        if self.path == "/vidare":
            self.send_response(302)
            self.send_header("Location", "http://10.0.0.5/admin")
            self.end_headers()
            return
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")

    def log_message(self, *a):
        pass


class ByggetsTester(unittest.TestCase):
    def test_a_builds_own_suite_does_not_see_the_workers_keys(self):
        import leverans
        seen = {}

        def run(cmd, **kw):
            seen.update(kw["env"])
            return types.SimpleNamespace(returncode=0, stdout="Ran 1 test\n\nOK\n", stderr="")
        lev = leverans.Leverans(REPO, "8e8e8e8e-0000-4000-8000-000000000000", run=run)
        lev.env = {"PATH": "/bin", "SUPABASE_SERVICE_ROLE_KEY": HEMLIS, "STRIPE_KEY_LIVE": HEMLIS}
        self.assertTrue(lev.run_tests()["ok"])
        self.assertNotIn(HEMLIS, json.dumps(seen))
        self.assertEqual(seen.get("PYTHONDONTWRITEBYTECODE"), "1")


class Hamtning(unittest.TestCase):
    def test_private_ranges_and_odd_forms_are_blocked(self):
        for u in ("http://172.17.0.1/", "http://[fd00::1]/", "http://[::1]/", "http://[::ffff:10.0.0.1]/",
                  "http://169.254.169.254/latest/meta-data", "http://100.64.0.1/", "http://2130706433/",
                  "http://0x7f.1/", "http://127.1/", "http://0.0.0.0/", "http://localhost./", "http://db.internal/",
                  "http://router/", "http://evil@127.0.0.1/", "file:///etc/passwd", "gopher://x.se/"):
            self.assertEqual(niva("fetch_url", {"url": u}), s.BLOCKED, u)

    def test_public_addresses_and_names_pass(self):
        for u in ("https://example.com/", "https://10.example.com/x", "http://[2606:4700:4700::1111]/",
                  "https://raw.githubusercontent.com/a/b/c/LICENSE"):
            self.assertEqual(niva("fetch_url", {"url": u}), s.GREEN, u)

    def setUp(self):
        _Server.traffar = []
        _Server.user_agents = []
        self.server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), _Server)
        self.port = self.server.server_address[1]
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.dns = socket.getaddrinfo

    def tearDown(self):
        socket.getaddrinfo = self.dns
        self.server.shutdown()
        self.server.server_close()

    def lura_dns(self):
        """publik.example pekar på 127.0.0.1 (som vid DNS-rebinding)."""
        def getaddrinfo(host, *a, **k):
            return self.dns("127.0.0.1" if host == "publik.example" else host, *a, **k)
        socket.getaddrinfo = getaddrinfo

    def test_a_public_name_that_resolves_locally_gets_no_request(self):
        self.lura_dns()
        with self.assertRaises(urllib.error.URLError) as e:
            nathamtning.urlopen(f"http://publik.example:{self.port}/", timeout=5)
        self.assertIn("lokal eller privat adress; ingen begäran skickades", str(e.exception))
        self.assertEqual(_Server.traffar, [])

    def test_every_redirect_is_checked(self):
        self.lura_dns()
        saved = s.ip_tillaten
        s.ip_tillaten = lambda ip: ip == "127.0.0.1"  # bara i testet: servern räknas som publik
        try:
            with nathamtning.urlopen(f"http://publik.example:{self.port}/", timeout=5) as r:
                self.assertEqual(r.read(), b"ok")
            with self.assertRaises(urllib.error.URLError) as e:
                nathamtning.urlopen(f"http://publik.example:{self.port}/vidare", timeout=5)
        finally:
            s.ip_tillaten = saved
        self.assertIn("omdirigeringen nekades", str(e.exception))
        self.assertEqual(_Server.traffar, ["/", "/vidare"])

    def test_unicode_request_is_encoded_and_preserves_headers(self):
        self.lura_dns()
        saved = s.ip_tillaten
        s.ip_tillaten = lambda ip: ip == "127.0.0.1"  # bara i testet: servern räknas som publik
        request = urllib.request.Request(
            f"http://publik.example:{self.port}/sök?q=små företag",
            headers={"User-Agent": "Mozilla/5.0 (Zeus)"},
        )
        try:
            with nathamtning.urlopen(request, timeout=5) as response:
                self.assertEqual(response.read(), b"ok")
        finally:
            s.ip_tillaten = saved
        self.assertEqual(
            _Server.traffar,
            ["/s%C3%B6k?q=sm%C3%A5%20f%C3%B6retag"],
        )
        self.assertEqual(_Server.user_agents, ["Mozilla/5.0 (Zeus)"])

    def test_search_queries_get_distinct_one_shot_keys(self):
        first = agent._normalize_url(
            "https://www.bing.com/search?q=svenska+småföretag&utm_source=test"
        )
        second = agent._normalize_url(
            "https://www.bing.com/search?q=betalningspåminnelse"
        )
        decorated = agent._normalize_url(
            "https://www.bing.com/search?q=svenska+småföretag#resultat"
        )
        self.assertNotEqual(first, second)
        self.assertEqual(first, decorated)
        self.assertNotEqual(
            agent._normalize_url("https://example.com/produkt"),
            agent._normalize_url("https://example.com/produkt/"),
        )
        self.assertEqual(
            agent._normalize_url("https://räksmörgås.se/sök?q=små"),
            agent._normalize_url(
                "https://xn--rksmrgs-5wao1o.se/s%C3%B6k?q=sm%C3%A5"
            ),
        )

    def test_the_agent_uses_the_checked_fetch(self):
        self.assertIn("nathamtning.urlopen(req", (REPO / "desktop_agent_v1_2.py").read_text(encoding="utf-8"))


class Loggning(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.saved = s.AUDIT_LOG
        s.AUDIT_LOG = Path(self.tmp.name) / "audit.jsonl"

    def tearDown(self):
        s.AUDIT_LOG = self.saved
        self.tmp.cleanup()

    def logg(self):
        return s.AUDIT_LOG.read_text(encoding="utf-8")

    def test_a_blocked_input_is_logged_without_the_secret(self):
        res = s.safety_check_v2("run_shell", {"command": f"echo {HEMLIS} > .env"}, {"page_excerpt": HEMLIS},
                                description=f"Args: {HEMLIS}")
        self.assertFalse(res["allowed"])
        self.assertNotIn(HEMLIS, self.logg())
        self.assertNotIn("SYNTETISK", self.logg())

    def test_file_contents_and_form_values_become_length_and_hash(self):
        s.safety_check_v2("write_file", {"path": "docs/a.md", "content": f"text {HEMLIS} 19900101-1234"}, {})
        s.safety_check_v2("browser_fill", {"label": "Namn", "text": "Anna Andersson 0701234567"}, {})
        logg = self.logg()
        self.assertNotIn(HEMLIS, logg)
        self.assertNotIn("19900101-1234", logg)
        self.assertNotIn("Anna Andersson", logg)
        self.assertIn("sha256:", logg)

    def test_the_approval_description_is_masked(self):
        seen = []

        def handler(action, description, reason, args=None):
            seen.append(description)
            return False
        handler.tar_args = True
        saved = agent.current_context
        agent.current_context = lambda: {}
        try:
            agent.execute_tool("write_file", {"path": "products/x/a.py", "content": f"KEY = '{HEMLIS}'"}, handler)
            agent.execute_tool("run_shell", {"command": f"curl -H 'Authorization: Bearer {HEMLIS}' https://e.se"}, handler)
        finally:
            agent.current_context = saved
        self.assertEqual(len(seen), 2)
        for d in seen:
            self.assertNotIn(HEMLIS, d)
        self.assertIn("products/x/a.py", seen[0])
        self.assertIn("curl", seen[1])
        self.assertNotIn(HEMLIS, self.logg())

    def test_events_to_the_database_are_masked(self):
        src = (REPO / "desktop_agent_v1_2.py").read_text(encoding="utf-8")
        self.assertIn('"args": maskera(args)', src)
        self.assertIn('"result": maskera(result)', src)
        self.assertNotIn(HEMLIS, json.dumps(s.maskera({"result": {"stdout": HEMLIS, "message": HEMLIS}})))
        for pnr in ("19900101-1234", "900101-1234", "199001011234", "4111 1111 1111 1111"):
            self.assertNotIn(pnr, s.maskera_text(f"orsak: {pnr} slut"), pnr)


class Godkannandet(unittest.TestCase):
    class DB(base.FakeDB):
        def __init__(self, fel):
            super().__init__()
            self.fel = fel

        def rpc(self, name, args):
            if name == "zeus_godkannande_begar":
                raise RuntimeError(self.fel)
            if name == "zeus_regel_besluta":
                return types.SimpleNamespace(execute=lambda: base.Res({"tillat": False}))
            return super().rpc(name, args)

    def fraga(self, fel):
        saved = worker._approval_legacy
        worker._approval_legacy = lambda *a: "gammalt"
        try:
            h = worker.make_approval_handler(self.DB(fel), "w1", "t1", 5)
            return h("run_shell", "d", "r", {"command": "npm test"})
        finally:
            worker._approval_legacy = saved

    def test_only_a_missing_function_falls_back(self):
        self.assertEqual(self.fraga("{'code': 'PGRST202', 'message': 'Could not find the function "
                                    "public.zeus_godkannande_begar(p_action, p_beskrivning, p_hash, p_task)'}"), "gammalt")
        self.assertEqual(self.fraga("function zeus_godkannande_begar(uuid, text, text, text) does not exist"), "gammalt")

    def test_other_errors_stop_with_the_reason(self):
        for fel in ("timed out", "permission denied for function zeus_godkannande_begar",
                    "zeus_spärr: bara exekveraren begär godkännanden", "function zeus_annat does not exist"):
            with self.assertRaises(RuntimeError) as e:
                self.fraga(fel)
            self.assertIn("Godkännandet kunde inte begäras", str(e.exception))


if __name__ == "__main__":
    unittest.main()
