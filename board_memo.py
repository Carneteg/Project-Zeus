"""Format evidence for the idea council's catalogued Board memo."""

import hashlib
import os
import re
from pathlib import Path


ROLE_RULE = "Tag every line VERIFIED FACT, ASSUMPTION, AGENT OPINION, QUESTION, or RECOMMENDATION."
LABEL = re.compile(r"\b(?:VERIFIED FACT|ASSUMPTION|AGENT OPINION|QUESTION|RECOMMENDATION)\b")


def applies(rad, skill):
    return (bool(rad.get("ide_id")) and skill.get("roll") == "board"
            and skill.get("id") == "the-board" and ROLE_RULE in skill.get("text", ""))


class BoardMemoReceipt:
    """One council run. Only its trusted tool policy records a successful write."""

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

    def evidence(self):
        proof = {"path": self.path, "scope": "Counts an exact catalog term anywhere on each nonempty file line, including in prose. "
                 "Whether the term serves as a label, memo content and finish_task.summary require independent review."}
        if self.digest is None:
            return dict(proof, error="Styrelsens rapport saknar kvitterad write_file i denna körning.")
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
            lines = data.decode("utf-8").splitlines()
        except (OSError, ValueError, RuntimeError):
            return dict(proof, error="Styrelsens aktuella fil stämmer inte med skrivkvittot.")
        nonempty = 0
        missing = 0
        examples = []
        for number, line in enumerate(lines, start=1):
            if line.strip():
                nonempty += 1
                if not LABEL.search(line):
                    missing += 1
                    if len(examples) < 5:
                        examples.append(number)
        proof.update(sha256=self.digest, bytes=self.size, nonempty_lines=nonempty,
                     missing_labels=missing, first_missing_lines=examples)
        if not nonempty:
            proof["error"] = "Styrelsens kvitterade rapport är tom."
        elif missing:
            proof["error"] = f"{missing} rapportrader saknar rolletikett. Första radnummer: {examples}."
        return proof
