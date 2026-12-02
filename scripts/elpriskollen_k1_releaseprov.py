#!/usr/bin/env python3
"""Verify that Elpriskollen serves the exact static bundle tested in #1253."""

import argparse
from dataclasses import asdict
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud.preview_http import bounded_get  # noqa: E402
from cloud.production_release import ProductionReleaseError, ProductionReleaseObserver  # noqa: E402
from cloud.publish_flow import PublicationPending  # noqa: E402


ALIAS = "zeus-elpriskollen.vercel.app"
ASSETS = {
    "index.html": "/",
    "app.js": "/app.js",
    "elpris.js": "/elpris.js",
    "stil.css": "/stil.css",
    "zeus-besok.js": "/zeus-besok.js",
}
MAX_ASSET_BYTES = 65_536
SOURCE = ROOT / "docs/zeus/overlamning/elpriskollen-omradesbyte"
MANIFEST_SHA = "b57483108cf871fe5a6f2d7100ee53d4606a07eb027870b9d0feb05c0c269317"
PATCH_SHA = "c775d09db48221c2aeb06feba3599a715976f90f842a9567c10797a21d1e12c8"
FIXED_APP_SHA = "ebf8203d9bf0e5ff835f259487ac2ac321b3d13f75674595dda215b9795e9421"


class EvidenceError(ValueError):
    pass


class ReleaseObserver(ProductionReleaseObserver):
    """Keep #1215's checks and require Vercel's alias change timestamp."""

    def _read(self, path, unavailable):
        body = super()._read(path, unavailable)
        if path.startswith("/v4/aliases/") and (
            not isinstance(body, dict) or type(body.get("updatedAt")) is not int
        ):
            raise EvidenceError("alias_updated_at_missing")
        return body


def expected_assets():
    try:
        manifest = (SOURCE / "kallfiler.sha256").read_bytes()
        patch = (SOURCE / "omradesbyte.patch").read_bytes()
    except OSError:
        raise EvidenceError("reference_unavailable") from None
    if sha256(manifest).hexdigest() != MANIFEST_SHA or sha256(patch).hexdigest() != PATCH_SHA:
        raise EvidenceError("reference_changed")
    baseline = {}
    for line in manifest.decode("ascii").splitlines():
        digest, filename = line.split()
        baseline[filename] = digest
    return baseline, {**baseline, "app.js": FIXED_APP_SHA}


def read_assets(host, get):
    observed = {}
    for filename, path in ASSETS.items():
        try:
            status, body = get(host, path, {"Cache-Control": "no-cache"}, MAX_ASSET_BYTES)
        except (PublicationPending, OSError, ValueError):
            raise EvidenceError("asset_unavailable") from None
        if (type(status) is not int or status != 200 or not isinstance(body, bytes)
                or not 0 < len(body) <= MAX_ASSET_BYTES):
            raise EvidenceError("asset_unavailable")
        observed[filename] = sha256(body).hexdigest()
    return observed


def verify(*, observer=None, get=bounded_get):
    baseline, fixed = expected_assets()
    release = observer.observe() if observer is not None else None
    live = read_assets(ALIAS, get)
    if release is not None:
        deployment = release.deployment_url.removeprefix("https://")
        if read_assets(deployment, get) != live:
            raise EvidenceError("alias_and_deployment_assets_disagree")
    if read_assets(ALIAS, get) != live:
        raise EvidenceError("alias_assets_changed")
    if release is not None:
        if read_assets(deployment, get) != live:
            raise EvidenceError("deployment_assets_changed")
        observer.recheck(release)
    variant = "fixed" if live == fixed else "baseline" if live == baseline else "different"
    return {
        "status": "verified_fixed_bytes" if release is not None and variant == "fixed" else "observed",
        "variant": variant,
        "asset_sha256": live,
        "production_release_verified": release is not None,
        "production_release": asdict(release) if release is not None else None,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    modes.add_parser("public", help="Read public bytes without asserting release identity")
    release = modes.add_parser("release", help="Verify the registered Vercel release using VERCEL_READ_TOKEN")
    release.add_argument("--team-id", required=True)
    release.add_argument("--project-id", required=True)
    release.add_argument("--repo-id", required=True)
    release.add_argument("--git-sha", required=True)
    args = parser.parse_args(argv)
    started_at = datetime.now(timezone.utc).isoformat()
    try:
        observer = None
        if args.mode == "release":
            token = os.environ.get("VERCEL_READ_TOKEN")
            if not token:
                raise EvidenceError("missing_read_token")
            observer = ReleaseObserver(token=token, alias=ALIAS, team_id=args.team_id, project_id=args.project_id,
                                       repo_id=args.repo_id, sha=args.git_sha)
        result = verify(observer=observer)
    except EvidenceError as error:
        result = {"status": "inconclusive", "code": str(error), "production_release_verified": False}
    except ProductionReleaseError as error:
        result = {"status": "inconclusive", "code": error.code, "production_release_verified": False}
    print(json.dumps({
        "schema_version": 1,
        "started_at": started_at,
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "project_requirements_verified": False,
        **result,
    }, indent=2))
    return 0 if result["status"] == "verified_fixed_bytes" else 1


if __name__ == "__main__":
    raise SystemExit(main())
