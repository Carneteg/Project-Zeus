"""376 kör mot lokal Git och riktig Chrome på den tillåtna, arkiverade mallsidan."""
import mimetypes
from pathlib import Path
import sys
import subprocess
import tempfile
from urllib.parse import urlsplit

if __name__ == "__main__":
    # Behåll ordinarie DOM-läsare, Chrome-sandlåda och tidsbudget. Ge webbläsaren
    # endast arkivets filer via Playwright, utan file-åtkomst eller nätserver.
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
    from cloud import webblasare_dom
    from playwright.sync_api import Browser
    from unittest.mock import patch

    root = Path(sys.argv.pop(1))
    origin = urlsplit(sys.argv[2])
    assets = {"/" + f.name: f for f in root.iterdir() if f.is_file()}
    assets["/"] = assets["/index.html"]

    def svar(route):
        url = urlsplit(route.request.url)
        if (route.request.method != "GET" or (url.scheme, url.netloc) != (origin.scheme, origin.netloc)
                or url.path not in assets):
            return route.abort()
        fil = assets[url.path]
        route.fulfill(body=fil.read_bytes(), content_type=mimetypes.guess_type(fil.name)[0] or "application/octet-stream")

    ny = Browser.new_context

    def arkiv(browser, **kwargs):
        context = ny(browser, service_workers="block", **kwargs)
        context.route("**/*", svar)
        return context

    with patch.object(Browser, "new_context", arkiv):
        sys.exit(webblasare_dom.main(sys.argv))

from cloud import projektpr


def publication_for(database, github, state):
    def publication(order, db, gh, sha, *, sleep):
        assert sha == github.head() == state["adapter"].merge_sha
        original = state["base"]
        product = state["product"]
        assert (github.git("show", sha+":index.html") != github.git("show", original+":index.html")) == product
        rules = github.git("show", sha+":.vercelignore").decode().splitlines()
        filer = {"index.html", "zeus-besok.js", "zeus-vantelista.js", "zeus-kontakt.js",
                 "stil.css", "ikon.svg", "delning.svg", "robots.txt", "datakallor.json",
                 "vercel.json", "sitemap.xml", "om.html", "kontakt.html", "integritet.html"}
        assert "/*" in rules and {rad[1:] for rad in rules if rad.startswith("!")} == {"/" + f for f in filer}
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            for entry in sorted(filer):
                asset = subprocess.check_output(["git", "-C", str(github.directory), "show", f"{sha}:{entry}"])
                if entry != "index.html" or not product:
                    assert github.git("rev-parse", sha+":"+entry) == github.git("rev-parse", original+":"+entry), entry
                (directory / entry).write_bytes(asset)
            assert not (directory / "docs/specifikation.md").exists()
            def observe(url):
                def mapped(args, **kw):
                    # webblasare_dom.py: <python> <skript> <chrome> <adress> <budget_ms> <user-agent>
                    assert args[1] == str(projektpr.WEBBLASARE_SKRIPT) and args[3] == url
                    assert url.startswith(projektpr.produktionsadress(order["slug"])+"/?")
                    assert set(kw["env"]) == {"PATH","HOME"}
                    shot = subprocess.run([args[0], __file__, str(directory), *args[2:]], **kw)
                    if shot.returncode != 0:
                        print(shot.stderr.decode(errors="replace")[-800:], flush=True)
                    assert shot.returncode == 0
                    expected = "Göteborg" if product else "Det finns ännu inga resultat att visa."
                    assert expected.encode() in shot.stdout
                    return shot
                probe = projektpr.webblasarprov(url, run=mapped)
                assert probe["gick"] and probe["priser"] == 0 and probe["exempel"] == [], probe
                return probe
            result = projektpr.registrera_publicering(order, db, gh, sha, sleep=sleep, prov=observe,
                                                      vanta_s=0, besok_vanta_s=0)
        receipt = result["kvitto"]
        assert result["utfall"] == "ofullstandig" and result["klar"] is False
        assert receipt["status"] == "ofullstandig" and "besoksrad" in receipt["saknas"], receipt
        row = database.json("""select to_jsonb(q) from zeus_projekt_leveranskvitton q
                             where q.order_id=:'o'::uuid;""", o=order["order_id"])
        assert row["project_id"] == order["project_id"] and row["last_commit"] == original
        assert row["mergad_sha"] == sha and row["status"] == "ofullstandig", row
        assert row["webblasarprov"]["gick"] and row["webblasarprov"]["priser"] == 0
        print("G0 376: ordinarie RPC sparade ofullständigt kvitto i klonen. Saknas:", receipt["saknas"], flush=True)
        return result
    return publication
