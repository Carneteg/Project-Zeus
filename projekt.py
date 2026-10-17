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

BRANCH_PREFIX = "zeus/p-"
AUTHOR_NAME = leverans.AUTHOR_NAME
AUTHOR_EMAIL = leverans.AUTHOR_EMAIL
MAX_FILE_BYTES = 2_000_000
# Sådant som aldrig får publiceras: nycklar, hemligheter, privata nycklar.
SECRET = re.compile(r"(sk_live_|sk_test_|rk_live_|whsec_|sb_secret_|eyJhbGciOi|-----BEGIN [A-Z ]*PRIVATE KEY|AKIA[0-9A-Z]{16})")
SLUG = re.compile(r"^[a-z0-9]([a-z0-9-]{1,28}[a-z0-9])$")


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
        """write_file bara i <slug>/ i arbetskopian, aldrig .git eller symlänkar."""
        root = self.mapp.resolve()

        def deny():
            return {"success": False,
                    "message": f"Projektet skriver bara i sin egen mapp {self.slug}/."}

        def policy(name, args):
            if name != "write_file":
                return None
            try:
                raw = Path(str(args.get("path", "")))
                p = raw if raw.is_absolute() else self.dir / raw
                if any(x.is_symlink() for x in [p, *p.parents] if x != self.dir):
                    return deny()
                p.resolve().relative_to(root)
            except (ValueError, TypeError, OSError):
                return deny()
            if ".git" in p.parts:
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

    def commit(self):
        """Bara projektets mapp. (sha, filer) eller None om inget ändrats."""
        self.git("add", "-A", "--", self.slug)
        staged = [f for f in self.git("diff", "--cached", "--name-only").splitlines() if f]
        if not staged:
            return None
        if any(not f.startswith(self.slug + "/") for f in staged):
            raise RuntimeError("projektet försökte ändra filer utanför sin mapp")
        self.git("-c", f"user.name={AUTHOR_NAME}", "-c", f"user.email={AUTHOR_EMAIL}",
                 "commit", "-q", "-m", f"Projekt {self.slug}: uppdrag {self.task_id[:8]}")
        sha = self.git("rev-parse", "HEAD")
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
