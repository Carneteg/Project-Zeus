"""Read-back receipts for council reports, and line evidence for the catalogued Board memo."""

import hashlib
import json
import os
import re
from pathlib import Path


# Rollens obligatoriska rubriker och metadata tar ensamma cirka 2 400 byte som JSON, och Styrelsens första fullständiga
# memo 2027-01-02 tog 3 400. Taket släpper igenom strukturen men stoppar ett memo vars sakrader saknar etikett
# (de otaggade rapporterna före 2026-12-03 tog minst 13 000).
MAX_UNPREFIXED_EVIDENCE_BYTES = 6000
ROLE_RULE = "Tag every line VERIFIED FACT, ASSUMPTION, AGENT OPINION, QUESTION, or RECOMMENDATION."
# Strip common Markdown prefixes only for locating the first words. An
# unprefixed line may be a valid heading, title or metadata in the Board role.
# The role also requires CURRENT DATA NOT VERIFIED for missing data and calls it a tag.
PREFIX = re.compile(r"^[\s|>#*+_\[(-]*(?:VERIFIED FACT|ASSUMPTION|AGENT OPINION|QUESTION|RECOMMENDATION|"
                    r"CURRENT DATA NOT VERIFIED)\b")


def applies(rad, skill):
    return (bool(rad.get("ide_id")) and skill.get("roll") == "board"
            and skill.get("id") == "the-board" and ROLE_RULE in skill.get("text", ""))


class ReportReceipt:
    """The report one council run must deliver. Only its trusted tool policy records a write.

    evidence() reads the file from disk each time and compares it with the last recorded write.
    """

    missing = "Rapporten {path} saknar kvitterad write_file i denna körning."
    mismatch = "Rapporten {path} på disk stämmer inte med skrivkvittot."
    empty = "Rapporten {path} är tom."

    def __init__(self, root, path):
        self.root = Path(root).resolve()
        self.path = path
        self.digest = None
        self.size = 0

    def written(self, path, text):
        if path == self.path:
            # Path.write_text with its default newline setting writes platform line endings.
            data = text.replace("\n", os.linesep).encode("utf-8")
            self.digest = hashlib.sha256(data).hexdigest()
            self.size = len(data)

    def forget(self):
        """A refused or failed rewrite cannot reuse the previous submission."""
        self.digest = None

    def read_back(self):
        """Return (text, None) from disk, or (None, reason) when the receipt does not hold."""
        if self.digest is None:
            return None, self.missing.format(path=self.path)
        path = self.root / self.path
        try:
            path.resolve().relative_to(self.root)
            if (not path.is_file() or
                    any(p.is_symlink() for p in (path, *path.parents) if p != self.root)):
                raise ValueError("rapportväg")
            with path.open("rb") as report:
                data = report.read(self.size + 1)
            if hashlib.sha256(data).hexdigest() != self.digest:
                raise ValueError("rapportversion")
            return data.decode("utf-8"), None
        except (OSError, ValueError, RuntimeError):
            return None, self.mismatch.format(path=self.path)

    def evidence(self):
        text, error = self.read_back()
        if error is None and not text.strip():
            error = self.empty.format(path=self.path)
        if error:
            return {"path": self.path, "error": error}
        return {"path": self.path, "read_from_disk_after_last_write": True, "matches_last_write": True,
                "sha256": self.digest, "bytes": self.size, "characters": len(text)}


class BoardMemoReceipt(ReportReceipt):
    """The Board's report, with evidence about its line labels."""

    missing = "Styrelsens rapport saknar kvitterad write_file i denna körning."
    mismatch = "Styrelsens aktuella fil stämmer inte med skrivkvittot."

    def evidence(self, *, excerpts=True):
        proof = {
            "path": self.path,
            "scope": "Prefix counts are lexical. Unprefixed lines can be titles, headings, metadata or "
                     "substantive statements. Apply the Board role to the current memo and separate summary.",
        }
        text, error = self.read_back()
        if error:
            return dict(proof, error=error)
        lines = text.splitlines()
        nonempty = 0
        unprefixed = []
        for number, line in enumerate(lines, start=1):
            if line.strip():
                nonempty += 1
                if not PREFIX.match(line):
                    unprefixed.append(number)
        # The write receipt uses a short sample of line numbers. Verification needs every line.
        sample = unprefixed if len(unprefixed) <= 5 else unprefixed[:2] + unprefixed[-3:]
        proof.update(read_from_disk_after_last_write=True, matches_last_write=True, sha256=self.digest,
                     bytes=self.size, nonempty_lines=nonempty, unprefixed_count=len(unprefixed),
                     sample_line_numbers=sample)
        evidence = [{"line": number, "text": lines[number - 1]} for number in unprefixed]
        if len(json.dumps(evidence, ensure_ascii=False).encode("utf-8")) > MAX_UNPREFIXED_EVIDENCE_BYTES:
            proof["error"] = ("Styrelsens rader utan inledande etikett ryms inte i verifieringsunderlaget. "
                              "Märk sakraderna, korta strukturraderna och skriv om rapporten.")
        elif excerpts:
            # Only the trusted verifier receives file text. The durable write receipt has numbers only.
            proof["unprefixed_excerpts"] = evidence
        if not nonempty:
            proof["error"] = "Styrelsens kvitterade rapport är tom."
        return proof
