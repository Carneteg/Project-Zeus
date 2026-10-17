"""Steg 2 (migration 081): ett godkänt projekt byggs i det gemensamma repot
zeus-produkter, i mappen <slug>/, och publiceras på Vercel.

Workern (inte agenten) gör en arbetskopia av zeus-produkter per uppdrag.
Agenten skriver bara i projektets mapp. Efter körningen kontrollerar workern
filerna, committar bara mappen, ser till att Vercel-projektet finns (Edge
Function publicera) och pushar till main, vilket publicerar. Projektet har
mandatet publicera, så ingen merge väntar på ägaren; taket är byggbudgeten.

Repot ligger utcheckat på workerns dator (ZEUS_PRODUKTER_REPO i .env).
"""
import re
from pathlib import Path

import leverans
import sokvagar

BRANCH_PREFIX = "zeus/p-"
AUTHOR_NAME = leverans.AUTHOR_NAME
AUTHOR_EMAIL = leverans.AUTHOR_EMAIL
MAX_FILE_BYTES = 2_000_000
# Sådant som aldrig får publiceras: nycklar, hemligheter, privata nycklar.
SECRET = re.compile(r"(sk_live_|sk_test_|rk_live_|whsec_|sb_secret_|eyJhbGciOi|-----BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16})")
SLUG = re.compile(r"^[a-z0-9]([a-z0-9-]{1,28}[a-z0-9])$")

# 091: besöksräknaren. Inga cookies, ingen lagring i webbläsaren; Do Not Track
# respekteras. Sidvisning vid laddning, köpklick på länkar till Stripe; klicket
# får ett slumpat klick-id som följer med till Stripe som client_reference_id.
# Mönstret kommer från Umami (MIT); ingen kod kopierad.
BESOK_FIL = "zeus-besok.js"
BESOK_JS = r"""/* Zeus besöksräknare (091): inga cookies, ingen lagring, Do Not Track respekteras. */
(function () {
  var s = document.currentScript;
  if (!s || navigator.doNotTrack === "1") return;
  var p = s.getAttribute("data-projekt"), u = s.getAttribute("data-url");
  if (!p || !u) return;
  var q = new URLSearchParams(location.search), utm = {};
  ["source", "medium", "campaign", "content", "term"].forEach(function (k) {
    var v = q.get("utm_" + k); if (v) utm[k] = v.slice(0, 100);
  });
  function skicka(typ, klick) {
    var d = JSON.stringify({ projekt: p, typ: typ, url: location.href.split("#")[0].slice(0, 500),
                             referrer: document.referrer.slice(0, 500), utm: utm, klick_id: klick || null });
    try {
      if (!(navigator.sendBeacon && navigator.sendBeacon(u, new Blob([d], { type: "text/plain" })))) {
        fetch(u, { method: "POST", body: d, keepalive: true, credentials: "omit", headers: { "content-type": "text/plain" } });
      }
    } catch (e) {}
  }
  function id() {
    var a = new Uint8Array(12); crypto.getRandomValues(a);
    return Array.prototype.map.call(a, function (b) { return ("0" + b.toString(16)).slice(-2); }).join("");
  }
  skicka("sidvisning");
  document.addEventListener("click", function (e) {
    var a = e.target && e.target.closest ? e.target.closest('a[href^="https://buy.stripe.com/"]') : null;
    if (!a) return;
    var k = id();
    try {
      var l = new URL(a.href);
      l.searchParams.set("client_reference_id", k);
      Object.keys(utm).forEach(function (x) { l.searchParams.set("utm_" + x, utm[x]); });
      a.href = l.toString();
    } catch (_) {}
    skicka("kopklick", k);
  }, true);
})();
"""


class ProjektLeverans(leverans.Leverans):
    def __init__(self, repo_root, task_id, slug, **kw):
        if not SLUG.match(slug or ""):
            raise ValueError("projektets mapp är ogiltig")
        super().__init__(repo_root, task_id, **kw)
        self.slug = slug
        self.branch = BRANCH_PREFIX + self.task_id[:8]
        self.dir = self.repo.parent / "zeus-projekt" / self.task_id[:8]

    @property
    def mapp(self):
        return self.dir / self.slug

    def prepare(self):
        """En ny arbetskopia från origin/main, och projektets mapp."""
        super().prepare()
        self.mapp.mkdir(parents=True, exist_ok=True)
        return self.dir

    def build_policy(self):
        """read_file i arbetskopian, write_file bara i <slug>/; aldrig .git,
        symlänkar eller hemliga filer (sokvagar)."""
        mapp = self.mapp.resolve()

        def deny():
            return {"success": False,
                    "message": f"Projektet skriver bara i sin egen mapp {self.slug}/ och läser bara i arbetskopian."}

        def policy(name, args):
            if name not in ("write_file", "read_file"):
                return None
            p = sokvagar.inom(self.dir, args.get("path"))
            if p is None:
                return deny()
            if name == "write_file":
                try:
                    p.relative_to(mapp)
                except ValueError:
                    return deny()
            return None

        return policy

    def kontroll(self):
        """Före publicering: index.html finns, inga för stora filer och inga hemligheter."""
        fel = []
        if not (self.mapp / "index.html").is_file():
            fel.append(f"{self.slug}/index.html saknas")
        for f in sorted(self.mapp.rglob("*")):
            if not f.is_file():
                continue
            rel = f.relative_to(self.dir).as_posix()
            if f.stat().st_size > MAX_FILE_BYTES:
                fel.append(f"{rel} är större än 2 MB")
                continue
            try:
                if SECRET.search(f.read_text(encoding="utf-8", errors="ignore")):
                    fel.append(f"{rel} innehåller något som liknar en nyckel")
            except OSError:
                fel.append(f"{rel} gick inte att läsa")
        return {"ok": not fel, "fel": fel[:20]}

    def lagg_in_besoksraknare(self, supabase_url):
        """Skriver zeus-besok.js i projektets mapp och lägger in den i varje
        html-sida som saknar den. Ger antalet sidor som ändrades."""
        url = str(supabase_url or "").rstrip("/")
        if not url.startswith("https://"):
            return 0
        (self.mapp / BESOK_FIL).write_text(BESOK_JS, encoding="utf-8")
        andrade = 0
        for sida in sorted(self.mapp.rglob("*.html"))[:200]:
            text = sida.read_text(encoding="utf-8", errors="replace")
            if BESOK_FIL in text:
                continue
            upp = "../" * (len(sida.relative_to(self.mapp).parts) - 1)
            tagg = (f'<script src="{upp}{BESOK_FIL}" data-projekt="{self.slug}" '
                    f'data-url="{url}/functions/v1/besok" defer></script>')
            i = text.lower().rfind("</body>")
            text = text[:i] + tagg + "\n" + text[i:] if i >= 0 else text + "\n" + tagg + "\n"
            sida.write_text(text, encoding="utf-8")
            andrade += 1
        return andrade

    def commit(self):
        """Bara projektets mapp. (sha, filer) eller None om inget ändrats."""
        self.git("add", "-A", "--", self.slug)
        staged = [f for f in self.git("diff", "--cached", "--name-only").splitlines() if f]
        if not staged:
            return None
        if any(not f.startswith(self.slug + "/") for f in staged):
            raise RuntimeError("projektet försökte ändra filer utanför sin mapp")
        sha = self._commit(f"Projekt {self.slug}: uppdrag {self.task_id[:8]}")
        return sha, staged

    def atersta(self, sha, base, main):
        ok = super().atersta(sha, base, main)
        if ok:
            self.mapp.mkdir(parents=True, exist_ok=True)
        return ok

    def huvud(self):
        """(sha, filer) i projektets mapp sedan base, eller None."""
        sha = self.git("rev-parse", "HEAD")
        filer = [f for f in self.git("diff", "--name-only", self.base, sha, "--", self.slug).splitlines() if f]
        return (sha, filer) if sha != self.base and filer else None

    def aterstall_till(self, mal):
        """107: projektets mapp får exakt innehållet från den verifierade
        commiten mal, som en ny commit ovanpå HEAD; historiken skrivs aldrig om
        och andra mappar rörs inte. (sha, filer) eller None om inget skiljer."""
        if not re.fullmatch(r"[0-9a-f]{7,40}", str(mal or "")):
            raise RuntimeError("återställningen kräver en commit")
        try:
            self.git("cat-file", "-e", mal + "^{commit}")
        except Exception:
            self.git("fetch", "--no-tags", "origin", "main")
            self.git("cat-file", "-e", mal + "^{commit}")
        self.git("rm", "-r", "-q", "--ignore-unmatch", "--", self.slug)
        self.git("checkout", mal, "--", self.slug)
        staged = [f for f in self.git("diff", "--cached", "--name-only").splitlines() if f]
        if any(not f.startswith(self.slug + "/") for f in staged):
            raise RuntimeError("återställningen försökte ändra filer utanför projektets mapp")
        if not staged:
            return None
        sha = self._commit(f"Återställning {self.slug}: till {mal[:12]} efter misslyckad efterkontroll "
                           f"i uppdrag {self.task_id[:8]}")
        return sha, staged

    def push(self):
        """Till main i zeus-produkter (det publicerar). Andra projekt kan ha
        pushat under tiden; deras mappar rörs inte, så en rebase räcker."""
        for forsok in range(2):
            self.git("fetch", "--no-tags", "origin", "main")
            self.git("rebase", "FETCH_HEAD")
            try:
                self.git("push", "origin", "HEAD:refs/heads/main")
                return self.git("rev-parse", "HEAD")
            except Exception:
                if forsok == 1:
                    raise
        raise RuntimeError("push misslyckades")
