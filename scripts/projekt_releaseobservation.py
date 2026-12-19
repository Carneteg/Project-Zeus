#!/usr/bin/env python3
"""Read and recheck a project's production release around a separate verification run."""

import argparse
from dataclasses import asdict, fields
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import stat
import sys

ROOT = str(Path(__file__).resolve().parents[1])
if ROOT not in sys.path:
    sys.path.insert(0, ROOT)

from cloud.production_release import (  # noqa: E402
    ProductionObservation,
    ProductionReleaseError,
    ProductionReleaseObserver,
)


SCHEMA_VERSION = 1
MAX_BEFORE_BYTES = 16_384
TOKEN_ENV = "VERCEL_READ_TOKEN"
OBSERVATION_ERRORS = frozenset({
    "invalid_observation", "provider_denied", "provider_failed", "alias_unavailable",
    "deployment_unavailable", "invalid_alias", "invalid_deployment", "alias_changed",
    "invalid_rolling_release", "rolling_release_unavailable", "rolling_release_active", "rolling_release_changed",
})


class InvalidArguments(ValueError):
    pass


class Arguments(argparse.ArgumentParser):
    def error(self, message):
        # Argumentvärden kan innehålla hemligheter av misstag.
        raise InvalidArguments


def _arguments(argv):
    parser = Arguments(description=__doc__, allow_abbrev=False)
    parser.add_argument("phase", choices=("before", "after"))
    parser.add_argument("--team-id", required=True, help="Registered Vercel team ID")
    parser.add_argument("--project-id", required=True, help="Registered Vercel project ID")
    parser.add_argument("--repo-id", required=True, help="Registered GitHub repository ID")
    parser.add_argument("--git-sha", required=True, help="Expected full Git commit SHA")
    parser.add_argument("--alias", required=True, help="Production hostname without scheme or path")
    parser.add_argument("--before-file", type=Path, help="Local JSON emitted by the before phase")
    args = parser.parse_args(argv)
    if (args.phase == "after") != (args.before_file is not None):
        raise InvalidArguments
    return args


def _unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError("duplicate key")
        result[key] = value
    return result


def _utc_stamp(value):
    return value.isoformat(timespec="microseconds").removesuffix("+00:00") + "Z"


def _load_before(path):
    # En FIFO får inte blockera körningen. Symboliska länkar och andra specialfiler godtas inte.
    nofollow = getattr(os, "O_NOFOLLOW", 0)
    if not nofollow and path.is_symlink():
        raise ValueError("symbolic link")
    flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0) | nofollow
    with os.fdopen(os.open(path, flags), "rb") as source:
        if not stat.S_ISREG(os.fstat(source.fileno()).st_mode):
            raise ValueError("regular file required")
        payload = source.read(MAX_BEFORE_BYTES + 1)
    if len(payload) > MAX_BEFORE_BYTES:
        raise ValueError("observation too large")

    document = json.loads(payload.decode("utf-8"), object_pairs_hook=_unique_object)
    if (
        not isinstance(document, dict)
        or set(document) != {"schema_version", "status", "project_requirements_verified", "observation", "observed_at"}
        or type(document["schema_version"]) is not int
        or document["schema_version"] != SCHEMA_VERSION
        or document["status"] != "observed"
        or document["project_requirements_verified"] is not False
    ):
        raise ValueError("invalid before document")

    observed_at = document["observed_at"]
    if not isinstance(observed_at, str) or not observed_at.endswith("Z"):
        raise ValueError("UTC observation time required")
    if _utc_stamp(datetime.fromisoformat(observed_at[:-1] + "+00:00")) != observed_at:
        raise ValueError("invalid observation time")

    observation = document["observation"]
    if not isinstance(observation, dict) or set(observation) != {field.name for field in fields(ProductionObservation)}:
        raise ValueError("invalid observation fields")
    return ProductionObservation(**observation), observed_at


def _emit(status, **details):
    print(json.dumps({
        "schema_version": SCHEMA_VERSION,
        "status": status,
        "project_requirements_verified": False,
        **details,
    }, separators=(",", ":"), ensure_ascii=True))


def publiceringsprov(observation, checkout, krav):
    """Pröva bygget före slutavläsningen. CLI kontrollerar den publika adressen."""
    from scripts.publiceringsgrind import granska, kvittomapp
    return granska('https://' + observation['alias'], krav, kvittomapp(), rot=checkout)


def publik_grind(alias):
    from scripts.publiceringsgrind import granska, kvittomapp, strategi
    krav = (json.loads(os.environ['ZEUS_K1_KRAV']) if os.environ.get('ZEUS_K1_KRAV')
            else strategi(alias.split('.')[0].removeprefix('zeus-')))
    if krav.get('projektklass') not in ('prov','intakt') or krav.get('skugglage') is not False:
        raise ValueError('Release kräver beslutad projektklass och bekräftat öppet publiceringsläge')
    return granska('https://' + alias, krav, kvittomapp())


def main(argv=None):
    try:
        args = _arguments(argv)
    except InvalidArguments:
        _emit("configuration_error", code="invalid_arguments")
        return 2

    token = os.environ.get(TOKEN_ENV, "").strip()
    if not token:
        _emit("configuration_error", code="missing_read_token")
        return 2

    before = None
    before_observed_at = None
    if args.before_file is not None:
        try:
            before, before_observed_at = _load_before(args.before_file)
        except (OSError, ValueError, TypeError, RecursionError):
            _emit("inconclusive", code="invalid_before_file")
            return 1

    try:
        observer = ProductionReleaseObserver(
            token=token,
            alias=args.alias,
            team_id=args.team_id,
            project_id=args.project_id,
            repo_id=args.repo_id,
            sha=args.git_sha,
        )
        if before is not None and before_observed_at <= _utc_stamp(datetime.now(timezone.utc)):
            if before.alias != args.alias or before.sha != args.git_sha:
                _emit("inconclusive", code="invalid_before_file")
                return 1
            try:
                resultat = publik_grind(args.alias)
                if resultat['godkand'] is not True:
                    _emit("inconclusive", code="publiceringsgrind", fel=resultat['fel'][:30])
                    return 1
            except Exception:
                _emit("inconclusive", code="publiceringsprov_saknas")
                return 1
        observation = observer.observe() if before is None else observer.recheck(before)
    except ProductionReleaseError as error:
        code = error.code
        if code == "invalid_config":
            _emit("configuration_error", code=code)
            return 2
        safe_code = code if isinstance(code, str) and code in OBSERVATION_ERRORS else "observation_failed"
        _emit("inconclusive", code=safe_code)
        return 1

    observed_at = _utc_stamp(datetime.now(timezone.utc))
    if before is None:
        _emit("observed", observed_at=observed_at, observation=asdict(observation))
    elif before_observed_at > observed_at:
        _emit("inconclusive", code="invalid_observation_order")
        return 1
    else:
        _emit("same_release", observed_at=observed_at, before_observed_at=before_observed_at,
              observation=asdict(observation))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
