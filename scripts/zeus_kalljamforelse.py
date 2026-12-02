"""Läs och jämför de två godkända versionerna av F0:s referensdokument.

Kör från Project-Zeus med en befintlig GitHub-läsnyckel i GITHUB_TOKEN:
python -m scripts.zeus_kalljamforelse > kalljamforelse.html
"""
from dataclasses import dataclass
from datetime import datetime
import difflib
from functools import lru_cache
import hashlib
from html import escape
import json
import os
import sys

from cloud.preview_http import bounded_request
from cloud.repo_aterbruk import Link, PinnedReader, ReuseError


REPO = "statelyai/xstate"
REPO_ID = 42455934
DOCUMENT = "docs/durable-execution.md"
BEFORE = "975ba721932b5bc84f77c50a467ae6093e1392cf"
AFTER = "71b6b6dcccba785b2ca68e992bd30fe231b560fa"
APPROVED_BLOBS = {
    BEFORE: "b5d7834743627ddb21cff95039104abd67c85c77",
    AFTER: "2ba08c7ae0b934f02d51aaf7145c3d4827333edc",
}


@dataclass(frozen=True)
class Version:
    commit: str
    date: str
    sha256: str
    text: str

    @property
    def url(self):
        return f"https://github.com/{REPO}/blob/{self.commit}/{DOCUMENT}"


def read_versions(get):
    """Läs ett uttryckligen valt dokument och bind båda versionerna till samma källrepo."""
    cached = lru_cache(maxsize=7)(get)
    base = f"/repos/{REPO}"
    status, metadata = cached(base)
    if (status != 200 or not isinstance(metadata, dict) or metadata.get("id") != REPO_ID
            or metadata.get("full_name") != REPO or metadata.get("private") is not False):
        raise ReuseError("repository_mismatch")

    versions = []
    for ref in (BEFORE, AFTER):
        reader = PinnedReader(Link(REPO, ref), cached).pin()
        if reader.entries.get(DOCUMENT, {}).get("sha") != APPROVED_BLOBS[ref]:
            raise ReuseError("document_version_mismatch")
        text = reader.read(DOCUMENT)
        _, commit = cached(f"{base}/commits/{ref}")
        try:
            date = commit["commit"]["committer"]["date"]
            when = datetime.strptime(date, "%Y-%m-%dT%H:%M:%SZ")
        except (KeyError, TypeError, ValueError):
            raise ReuseError("invalid_commit_date") from None
        versions.append((when, Version(ref, date, hashlib.sha256(text.encode("utf-8")).hexdigest(), text)))

    if versions[0][0] >= versions[1][0]:
        raise ReuseError("invalid_version_order")
    return versions[0][1], versions[1][1]


def render(before, after):
    """Visa riktiga rader som text. Källdokument kan inte skapa HTML eller skript."""
    diff = list(difflib.unified_diff(before.text.splitlines(), after.text.splitlines(), n=2, lineterm=""))
    added = sum(row.startswith("+") for row in diff[2:])
    removed = sum(row.startswith("-") for row in diff[2:])
    replacements = {"+": "added", "-": "removed", "@": "range"}
    rows = "\n".join(
        f'<span class="{replacements.get(row[:1], "context")}">{escape(row)}</span>' for row in diff[2:]
    )
    citations = "".join(
        f'<li><strong>{label}</strong> · <time datetime="{escape(version.date)}">{escape(version.date[:10])}</time>'
        f'<br><a href="{escape(version.url)}"><code>{escape(version.commit)}</code></a>'
        f'<br>Innehålls-SHA-256 <code>{escape(version.sha256)}</code></li>'
        for label, version in (("Tidigare", before), ("Senare", after))
    )
    if diff:
        result = (f"<p>{added} tillagda rader · {removed} borttagna rader</p>"
                  '<p><span class="added">+ Tillagd</span> · <span class="removed">− Borttagen</span></p>'
                  f'<pre aria-label="Ändrade rader">{rows}</pre>')
    elif before.sha256 == after.sha256:
        result = "<p>Dokumentet har samma innehåll i båda versionerna.</p>"
    else:
        result = "<p>Innehållets byte skiljer sig. De läsbara raderna har samma text.</p>"

    return f"""<!doctype html>
<html lang="sv">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Källjämförelse · XState</title>
<style>
:root {{color-scheme:light dark;font:100%/1.5 system-ui,sans-serif}}
body {{max-width:68rem;margin:2rem auto;padding:0 1rem}}
h1,h2 {{line-height:1.2}}
li {{margin-block:0 .9rem}}
code,pre {{overflow-wrap:anywhere}}
pre {{white-space:pre-wrap;padding:.75rem;border:1px solid GrayText}}
.added {{background:#d6f1dc;color:#133b23}}
.removed {{background:#f9dddc;color:#501f1d}}
.range {{font-weight:650}}
</style></head>
<body><main>
<h1>Vad har ändrats i källan?</h1>
<p><code>{REPO}/{DOCUMENT}</code> · GitHub-repo-ID {REPO_ID}</p>
<h2>Källversioner</h2><p>Datumen avser de länkade Git-revisionerna.</p><ul>{citations}</ul>
<h2>Skillnader</h2>{result}
</main></body></html>
"""


def main():
    token = os.environ.get("GITHUB_TOKEN", "").strip()
    if not token:
        print("GITHUB_TOKEN saknas. Använd en befintlig GitHub-läsnyckel.", file=sys.stderr)
        return 2

    def get(path):
        status, raw = bounded_request(
            "api.github.com", path,
            {"Authorization": f"Bearer {token}", "User-Agent": "Zeus-kalljamforelse",
             "Accept": "application/vnd.github+json"},
            4_000_000, method="GET",
        )
        return status, json.loads(raw)

    try:
        report = render(*read_versions(get))
    except ReuseError as error:
        print(f"Källjämförelsen kunde inte verifieras ({error}).", file=sys.stderr)
        return 1
    except Exception:
        print("Källjämförelsen kunde inte hämta verifierbart underlag.", file=sys.stderr)
        return 1
    sys.stdout.buffer.write(report.encode("utf-8"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
