"""Kontraktstester (spec v4 avsnitt 0.3). Claude Code äger contracts/.

Testerna körs vid varje push i GitHub Actions (.github/workflows/kontrakt.yml)
och prövar båda sidor av gränssnittet mot samma kontrakt:

* contracts/   scheman är giltiga, exemplen beter sig som de heter
               (*.ok.json godkänns, *.fel.*.json underkänns), och inget
               kontrakt kan ändras utan att kontrollsummorna här ändras
* Sites        sites-admin/ anropar bara RPC:er och läser bara tabeller som
               står i contracts/sites-access.json, med rätt argument, och
               bär aldrig en serverhemlig nyckel
* databasen    varje RPC i kontraktet finns i supabase/migrations med samma
               parameternamn
* växeln       Edge Functionen har samma kontraktsversion och samma scheman
               (Deno-testerna i supabase/functions/vaxel prövar beteendet)
"""
import base64
import hashlib
import json
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
CONTRACTS = REPO / "contracts"
SITES = REPO / "sites-admin" / "index.html"
MIGRATIONS = REPO / "supabase" / "migrations"
VAXEL = REPO / "supabase" / "functions" / "vaxel"

try:
    import jsonschema
except ImportError:  # i Actions installeras jsonschema; lokalt hoppas valideringen över
    jsonschema = None

# Ändrar du ett kontrakt måste du ändra raden här i samma commit. Det är
# avsikten: ett kontrakt ändras aldrig utan att testerna ändras.
CHECKSUMS = {
    "VERSION": "4355a46b19d348dc2f57c046f8ef63d4538ebb936000f3c9ee954a27460dd865",
    "rpc/zeus_contract_version.response.schema.json": "5c844c7ea8ca59b4d0fefcd25a024f5f8a543ef423fe8d77e193c1daa8b375bc",
    "rpc/zeus_key_ui_state.response.schema.json": "a3729d6fb7f87fa5cae767d676315c411afaa0355b691eae2880c78fd2b720b8",
    "rpc/zeus_save_workspace_secret.args.schema.json": "a60d3146acfecbb5adc6abbb19e41cbfbd8f1e7ded43bc08ac461288f960f0b6",
    "rpc/zeus_save_workspace_secret.response.schema.json": "7dd71eae087a6202520bba3d511477b5337821c6a9027286470a8d43ca7a2755",
    "sites-access.json": "556418cd5e1f46485d674205fbf6bebede76d5d61113ae3a049ce2ec3449bcde",
    "vaxel/error.schema.json": "6b4276a32efc9604736fd3ad90e265465a0da14d917c2eac962aee70fe50dd5c",
    "vaxel/request.schema.json": "ead17c4a13e883529fee18a814221cd5b90e4b35ef8cd97c9abeb26ca0527680",
    "vaxel/response.schema.json": "da1f8de3084693409be88945b378dbefdaff6b80b629c172d6fdcda403966b39",
    "views/zeus_routing.row.schema.json": "06c59830cb5e781726b7970aa1a1d3dd0bc055cc59632401134fcdedab54c4cc",
    "views/zeus_vaxel_log.row.schema.json": "fa7e9897cc3b9423c15c279d969fdb91f02210e0d7423150c26900bee13b680c",
    "views/zeus_vaxel_statistik.row.schema.json": "92b59daa93ee239a4aabb5a3a130213e0b3aa5fdab88913db0c7be4463a742b2",
    "views/zeus_workspace_oversikt.row.schema.json": "f5515b6c97d70ef41becb9467ac2a606d1daa077b69b72ade0fbcfa40c774401",
}


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(rel):
    return json.loads((CONTRACTS / rel).read_text(encoding="utf-8"))


class Kontrakten(unittest.TestCase):
    def test_every_contract_file_has_a_checksum_and_it_matches(self):
        files = sorted(p.relative_to(CONTRACTS).as_posix()
                       for p in CONTRACTS.rglob("*")
                       if p.is_file() and "examples" not in p.parts and p.name != "README.md")
        self.assertEqual(files, sorted(CHECKSUMS), "nytt eller borttaget kontrakt: uppdatera CHECKSUMS")
        for rel, expected in CHECKSUMS.items():
            self.assertEqual(sha(CONTRACTS / rel), expected,
                             f"{rel} har ändrats utan att testet ändrats (uppdatera CHECKSUMS i samma commit)")

    @unittest.skipIf(jsonschema is None, "jsonschema saknas (installeras i Actions)")
    def test_schemas_are_valid(self):
        for p in CONTRACTS.rglob("*.schema.json"):
            jsonschema.Draft202012Validator.check_schema(json.loads(p.read_text(encoding="utf-8")))

    @unittest.skipIf(jsonschema is None, "jsonschema saknas (installeras i Actions)")
    def test_examples_pass_or_fail_as_named(self):
        checked = 0
        for ex in CONTRACTS.rglob("examples/*.json"):
            # request.ok.json -> request.schema.json; zeus_x.args.fel.y.json -> zeus_x.args.schema.json
            stem = ex.name.split(".ok.")[0].split(".fel.")[0]
            schema = json.loads((ex.parent.parent / f"{stem}.schema.json").read_text(encoding="utf-8"))
            errors = list(jsonschema.Draft202012Validator(schema).iter_errors(
                json.loads(ex.read_text(encoding="utf-8"))))
            if ".ok." in ex.name:
                self.assertEqual(errors, [], f"{ex.name} borde godkännas: {errors[:1]}")
            else:
                self.assertTrue(errors, f"{ex.name} borde underkännas")
            checked += 1
        self.assertGreaterEqual(checked, 7)

    def test_version_file_is_the_integer_in_every_schema(self):
        version = int((CONTRACTS / "VERSION").read_text().strip())
        for rel in ("vaxel/request.schema.json", "vaxel/response.schema.json", "vaxel/error.schema.json",
                    "rpc/zeus_key_ui_state.response.schema.json"):
            self.assertEqual(load(rel)["properties"]["contract_version"]["const"], version, rel)


class SitesSidan(unittest.TestCase):
    """ChatGPT:s gränssnitt prövas mot kontraktet."""

    @classmethod
    def setUpClass(cls):
        cls.html = SITES.read_text(encoding="utf-8")
        cls.access = load("sites-access.json")

    def test_only_contracted_rpcs_with_contracted_arguments(self):
        calls = re.findall(r'sb\.rpc\(\s*"([a-z0-9_]+)"\s*(?:,\s*\{([^}]*)\})?', self.html)
        self.assertTrue(calls)
        for name, args in calls:
            self.assertIn(name, self.access["rpc"], f"Sites anropar {name}, som inte finns i kontraktet")
            schema_rel = self.access["rpc"][name]
            if schema_rel:
                allowed = set(load(schema_rel)["properties"])
                sent = set(re.findall(r'(p_[a-z_]+)\s*:', args or ""))
                self.assertTrue(sent <= allowed, f"{name}: okända argument {sent - allowed}")
                self.assertEqual(sent, set(load(schema_rel)["required"]), f"{name}: argument saknas")

    def test_only_contracted_tables(self):
        for table in set(re.findall(r'from\(\s*"([a-z0-9_]+)"\s*\)', self.html)):
            self.assertIn(table, self.access["tables"], f"Sites läser {table}, som inte finns i kontraktet")

    def test_never_touches_keys_or_server_secrets(self):
        code = "\n".join(re.findall(r"<script[^>]*>(.*?)</script>", self.html, re.S))
        for name in re.findall(r'(?:rpc|from)\(\s*"([a-z0-9_.]+)"', code):
            for bad in self.access["forbidden"]:
                self.assertNotIn(bad, name, f"Sites rör {name}")
        self.assertNotIn("sb_secret_", code)
        m = re.search(r'SUPABASE_PUBLISHABLE_KEY\s*=\s*"([^"]+)"', code)
        self.assertIsNotNone(m, "publishable-nyckeln hittades inte")
        key = m.group(1)
        if key.count(".") == 2:  # gammal JWT-nyckel: rollen måste vara anon
            payload = key.split(".")[1]
            role = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))["role"]
            self.assertEqual(role, "anon", "Sites bär en nyckel som inte är anon")
        else:
            self.assertTrue(key.startswith("sb_publishable_"), "okänd nyckeltyp i Sites")


class Databasen(unittest.TestCase):
    """Varje RPC i kontraktet finns i migrationerna med samma parametrar."""

    def latest_signature(self, name):
        sig = None
        for path in sorted(MIGRATIONS.glob("*.sql")):
            text = path.read_text(encoding="utf-8")
            for m in re.finditer(rf"create\s+or\s+replace\s+function\s+(?:public\.)?{name}\s*\((.*?)\)\s*returns",
                                 text, re.S | re.I):
                sig = m.group(1)
        return sig

    def test_contracted_rpcs_exist_with_contracted_parameters(self):
        access = load("sites-access.json")
        for name, schema_rel in access["rpc"].items():
            if not name.startswith("zeus_"):
                continue
            sig = self.latest_signature(name)
            self.assertIsNotNone(sig, f"{name} saknas i supabase/migrations")
            params = {p.split()[0] for p in sig.split(",") if p.strip()}
            if schema_rel:
                self.assertEqual(params, set(load(schema_rel)["properties"]), f"{name}: parametrar skiljer sig")
            else:
                self.assertEqual(params, set(), f"{name}: kontraktet säger inga parametrar")


class Vaxeln(unittest.TestCase):
    def test_edge_function_uses_the_contract_version_and_schemas(self):
        src = (VAXEL / "contract.ts").read_text(encoding="utf-8")
        version = int((CONTRACTS / "VERSION").read_text().strip())
        self.assertIn(f"CONTRACT_VERSION = {version}", src)
        for rel in ("vaxel/request.schema.json", "vaxel/response.schema.json", "vaxel/error.schema.json"):
            copy = VAXEL / "schemas" / Path(rel).name
            self.assertTrue(copy.exists(), f"{copy} saknas")
            self.assertEqual(sha(copy), sha(CONTRACTS / rel), f"Edge Functionens kopia av {rel} skiljer sig")


if __name__ == "__main__":
    unittest.main()


class Rattigheter(unittest.TestCase):
    """Rättigheter på databasfunktioner (fel upptäckt 2026-10-11: 034 gav
    växelns tokenfunktioner till anon och authenticated och tog aldrig bort
    PUBLIC, och rättelsen i 036 var aldrig körd).

    Testet räknar fram rättigheterna i drift genom att gå igenom
    migrationerna i ordning: en ny funktion får PUBLIC samt Supabase
    standardrätt (anon, authenticated, service_role), och grant/revoke
    ändrar sedan. Bara migrationer som är körda räknas
    (supabase/migrations/STATUS.json; alla före 033 är körda). En ej körd
    migration prövas ovanpå driften, som om den kördes härnäst."""

    BROWSER = {"public", "anon", "authenticated"}
    STMT = re.compile(
        r"create\s+or\s+replace\s+function\s+(?:public\.)?(?P<create>\w+)\s*\((?P<head>.*?)\$\$(?P<body>.*?)\$\$"
        r"|(?P<op>grant|revoke)\s+(?:execute|all)(?:\s+privileges)?\s+on\s+function\s+(?:public\.)?(?P<fn>\w+)\s*\([^)]*\)\s+(?:to|from)\s+(?P<roles>[^;]+);",
        re.S | re.I)

    @classmethod
    def setUpClass(cls):
        status = json.loads((MIGRATIONS / "STATUS.json").read_text(encoding="utf-8"))
        cls.i_drift = set(status["i_drift"])
        cls.ej_i_drift = set(status["ej_i_drift"])
        cls.files = {p.name[:3]: p.read_text(encoding="utf-8") for p in sorted(MIGRATIONS.glob("[0-9][0-9][0-9]_*.sql"))}

    @classmethod
    def _apply(cls, text, acl, info):
        for m in cls.STMT.finditer(text):
            if m.group("create"):
                name = m.group("create")
                acl.setdefault(name, {"public", "anon", "authenticated", "service_role"})
                info[name] = {
                    "definer": bool(re.search(r"security\s+definer", m.group("head"), re.I)),
                    "vault": "decrypted_secret" in m.group("body"),
                }
            else:
                name = m.group("fn")
                roles = {r.strip().lower() for r in m.group("roles").split(",")}
                cur = acl.setdefault(name, set())
                if m.group("op").lower() == "grant":
                    cur |= roles
                else:
                    cur -= roles

    def _live(self):
        acl, info = {}, {}
        for num, text in self.files.items():
            if num < "033" or num in self.i_drift:
                self._apply(text, acl, info)
        return acl, info

    def _scenarios(self):
        """Driften som den är, och driften plus varje ej körd migration."""
        yield "drift", self._live()
        for num in sorted(self.ej_i_drift):
            acl, info = self._live()
            self._apply(self.files[num], acl, info)
            yield f"drift+{num}", (acl, info)

    @staticmethod
    def _sensitive(name, meta):
        return meta["vault"] or name.startswith(("zeus_vaxel_", "zeus_edge_")) or name.endswith("_guard")

    def test_every_migration_from_033_has_a_status(self):
        unknown = sorted(n for n in self.files if n >= "033" and n not in self.i_drift | self.ej_i_drift)
        self.assertEqual(unknown, [], "migration saknas i supabase/migrations/STATUS.json")

    def test_secret_vaxel_and_guard_functions_closed_for_browser_roles(self):
        """Ingen funktion som läser hemligheter, ingen zeus_vaxel_*/zeus_edge_*
        och ingen guard-funktion får kunna köras av anon eller authenticated."""
        for label, (acl, info) in self._scenarios():
            open_ = sorted(f"{n}: {sorted(acl[n] & self.BROWSER)}" for n, meta in info.items()
                           if self._sensitive(n, meta) and acl[n] & self.BROWSER)
            self.assertEqual(open_, [], f"{label}: känslig funktion öppen för webbläsarens roller")

    def test_the_known_sensitive_functions_are_covered(self):
        """Skydd mot att testet tyst slutar hitta funktionerna."""
        acl, info = self._live()
        for name in ("zeus_vaxel_read_secret", "zeus_vaxel_read_secret_for_check", "zeus_vaxel_reserve",
                     "zeus_workspaces_guard", "zeus_secret_tables_guard"):
            self.assertIn(name, info)
            self.assertTrue(self._sensitive(name, info[name]), name)
        self.assertTrue(info["zeus_vaxel_read_secret"]["vault"])

    def test_security_definer_functions_not_open_to_public(self):
        for label, (acl, info) in self._scenarios():
            open_ = sorted(n for n, meta in info.items() if meta["definer"] and "public" in acl[n])
            self.assertEqual(open_, [], f"{label}: SECURITY DEFINER-funktion öppen för PUBLIC")
