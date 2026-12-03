#!/usr/bin/env python3
"""Verify that Elpriskollen serves one of the exact bundles tested for K1."""

import argparse
from dataclasses import asdict
from datetime import datetime, timezone
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from cloud.preview_http import bounded_get  # noqa: E402
from cloud.production_release import ProductionReleaseError, ProductionReleaseObserver  # noqa: E402
from cloud.publish_flow import PublicationPending  # noqa: E402


ALIAS = "zeus-elpriskollen.vercel.app"
PROJECT_ID = "prj_CXVTv4RCVyMjOCkLPvnYz3BI41M7"
REPO_ID = "1474406672"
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
# Exact handoff manifests for combined patches, serialized in ASSETS order.
COMBINED_VARIANTS = {
    "fb6ae0f75020f8d237a9f4b72a906425a829c8f27077f99d041460c7b543b56a": "fixed_with_delivery_day",
    "a7d63082bd5b0d7e81e9d73b8a1762641f988a158016136c1310a59595b6c47e": "fixed_with_tomorrow_error_handling",
    "b43959fce6c9418e42529eef01a2cc5a3c28f5016c62db36fab26cb662715bf1": "fixed_with_price_intervals",
    "e8a03d033f407c2086cecea5ee47d5b3e5d73b818fd331c9eaa14ea6fb343e7e": "fixed_with_open_day",
}
FIXED_VARIANTS = {"fixed", *COMBINED_VARIANTS.values()}
REPLAY_SHA = "ddcaf61588981749b373f8a168afdbd18fd4c3f7d47387e5657ce7c20a0b225b"
REPLAY_CASES = ("older_success_last", "older_error_first", "same_area_again")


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


def asset_variant(digests, reference):
    baseline, fixed = reference
    if digests == fixed:
        return "fixed"
    if digests == baseline:
        return "baseline"
    if digests.keys() == ASSETS.keys():
        manifest = "".join(f"{digests[name]}  {name}\n" for name in ASSETS)
        return COMBINED_VARIANTS.get(sha256(manifest.encode("ascii")).hexdigest(), "different")
    return "different"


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
        observed[filename] = body
    return observed


def replay_journey(assets):
    """Replay the original #1253 scenarios with known bytes and no inherited credentials."""
    digests = {name: sha256(body).hexdigest() for name, body in assets.items()}
    if asset_variant(digests, expected_assets()) not in FIXED_VARIANTS:
        raise EvidenceError("journey_source_changed")
    try:
        probe = (SOURCE / "prova.py").read_bytes()
    except OSError:
        raise EvidenceError("journey_source_unavailable") from None
    if sha256(probe).hexdigest() != REPLAY_SHA:
        raise EvidenceError("journey_source_changed")
    if os.getuid() == 0:
        raise EvidenceError("journey_sandbox_unavailable")
    browsers = os.environ.get("PLAYWRIGHT_BROWSERS_PATH", str(Path.home() / ".cache/ms-playwright"))
    with tempfile.TemporaryDirectory(prefix="elpriskollen-k1-") as temporary:
        root = Path(temporary)
        for filename in ASSETS:
            (root / filename).write_bytes(assets[filename])
        script = root / "prova.py"
        script.write_bytes(probe)
        env = {"PATH": "/usr/bin:/bin", "HOME": temporary, "LANG": "C.UTF-8",
               "PLAYWRIGHT_BROWSERS_PATH": browsers}
        command = ["sudo", "-n", "unshare", "--net", "--pid", "--fork", "--mount-proc", "--kill-child", "--", "setpriv",
                   "--reuid", str(os.getuid()), "--regid", str(os.getgid()), "--clear-groups", "--",
                   "env", "-i", *(f"{name}={value}" for name, value in env.items()),
                   sys.executable, "-I", str(script), temporary, "--expect", "fixed"]
        try:
            result = subprocess.run(command, cwd=root, env=env, stdin=subprocess.DEVNULL,
                                    capture_output=True, timeout=90, check=False)
        except (OSError, subprocess.TimeoutExpired):
            raise EvidenceError("journey_sandbox_unavailable") from None
    if result.returncode:
        raise EvidenceError("journey_replay_incomplete")
    try:
        observations = [json.loads(line) for line in result.stdout.splitlines()]
        cases = tuple(row["case"] for row in observations)
    except (ValueError, KeyError, TypeError):
        raise EvidenceError("journey_replay_incomplete") from None
    if cases != REPLAY_CASES:
        raise EvidenceError("journey_replay_incomplete")
    return {"status": "passed", "cases": observations, "probe_sha256": REPLAY_SHA}


def verify(*, observer=None, get=bounded_get, replay=None):
    reference = expected_assets()
    release = observer.observe() if observer is not None else None
    live = read_assets(ALIAS, get)
    if release is not None:
        deployment = release.deployment_url.removeprefix("https://")
        if read_assets(deployment, get) != live:
            raise EvidenceError("alias_and_deployment_assets_disagree")
    digests = {filename: sha256(body).hexdigest() for filename, body in live.items()}
    variant = asset_variant(digests, reference)
    journey = None
    if replay is not None and release is not None and variant in FIXED_VARIANTS:
        try:
            journey = replay(live)
        except EvidenceError as error:
            journey = {"status": "inconclusive", "code": str(error)}
    if read_assets(ALIAS, get) != live:
        raise EvidenceError("alias_assets_changed")
    if release is not None:
        if read_assets(deployment, get) != live:
            raise EvidenceError("deployment_assets_changed")
        observer.recheck(release)
    status = "observed"
    if release is not None and variant in FIXED_VARIANTS:
        if replay is None:
            status = "verified_fixed_bytes"
        elif journey is not None and journey.get("status") == "passed":
            status = "replayed_fixed_journey"
        else:
            status = "journey_unverified"
    return {
        "status": status,
        "variant": variant,
        "asset_sha256": digests,
        "production_release_verified": release is not None,
        "production_release": asdict(release) if release is not None else None,
        "synthetic_customer_journey": journey,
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
    release.add_argument("--replay", action="store_true", help="Run the original three #1253 Chromium scenarios")
    args = parser.parse_args(argv)
    started_at = datetime.now(timezone.utc).isoformat()
    try:
        observer = None
        if args.mode == "release":
            if (args.project_id, args.repo_id) != (PROJECT_ID, REPO_ID):
                raise EvidenceError("unregistered_product_scope")
            token = os.environ.get("VERCEL_READ_TOKEN")
            if not token:
                raise EvidenceError("missing_read_token")
            observer = ReleaseObserver(token=token, alias=ALIAS, team_id=args.team_id, project_id=args.project_id,
                                       repo_id=args.repo_id, sha=args.git_sha)
        result = verify(observer=observer, replay=replay_journey if getattr(args, "replay", False) else None)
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
    return 0 if result["status"] in ("verified_fixed_bytes", "replayed_fixed_journey") else 1


if __name__ == "__main__":
    raise SystemExit(main())
