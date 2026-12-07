#!/usr/bin/env python3
"""Read GitHub-side publication proof for a registered 390 case."""
import argparse
from dataclasses import asdict
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud import projekt_publiceringsbevis


def _load_underlag(path):
    with path.open("rb") as stream:
        raw = stream.read(96_001)
    if len(raw) > 96_000:
        raise ValueError("case too large")
    case = json.loads(raw)
    if not isinstance(case, dict) or case.get("saknade_orderkvitton") != []:
        raise ValueError("missing order evidence")
    return case


def main(argv=None, *, env=None, observe=projekt_publiceringsbevis.observe):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("--underlag", type=Path, required=True, help="Local JSON export of the exact 390 case underlag")
    parser.add_argument("--kodunderlag", action="store_true", help="Include verified changed paths for code review")
    args = parser.parse_args(argv)
    if env is None:
        env = os.environ
    try:
        underlag = _load_underlag(args.underlag)
    except (OSError, ValueError):
        print(json.dumps({"code": "invalid_underlag", "project_requirements_verified": False}))
        return 2
    options = {"include_code_input": True} if args.kodunderlag else {}
    try:
        result = observe(underlag.get("repo"), underlag.get("repo_id"), underlag.get("orderkvitton"),
                         underlag.get("slutlig_mergad_sha"),
                         app_id=env.get("ZEUS_BYGGARE_APP_ID", ""),
                         app_key=env.get("ZEUS_BYGGARE_APP_KEY", ""), **options)
    except projekt_publiceringsbevis.PublicationError as exc:
        print(json.dumps({"code": str(exc), "project_requirements_verified": False}))
        return 1
    observation = result.observation if args.kodunderlag else result
    output = {"code": "publication_chain_observed", "observation": asdict(observation),
              "project_requirements_verified": False}
    if args.kodunderlag:
        output["code_review_input"] = asdict(result.code_review_input) if result.code_review_input else None
        output["code_review_input_error"] = result.code_review_input_error
    print(json.dumps(output))
    return int(args.kodunderlag and result.code_review_input_error is not None)


if __name__ == "__main__":
    raise SystemExit(main())
