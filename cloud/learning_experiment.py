"""Run the same benchmark on separate immutable baseline/candidate trees.

Uses the established secret-free, network-free Docker runner. Results are
quality evidence, never a deployment decision. Production is never modified,
so rejecting a candidate needs no production rollback.
"""
import hashlib
import json
import re
from pathlib import Path


def suite_hash(tree):
    root = Path(tree) / 'tests'
    if not root.is_dir() or root.is_symlink():
        raise ValueError('benchmark missing')
    h = hashlib.sha256()
    files = sorted(root.rglob('*'))
    if len(files) > 1000:
        raise ValueError('benchmark too large')
    total = 0
    for path in files:
        if path.is_symlink():
            raise ValueError('benchmark links denied')
        if path.is_file():
            data = path.read_bytes()
            total += len(data)
            if total > 1000000:
                raise ValueError('benchmark too large')
            name = path.relative_to(root).as_posix().encode()
            h.update(len(name).to_bytes(4, 'big') + name)
            h.update(len(data).to_bytes(8, 'big') + data)
    return h.hexdigest()


def compare(task, *, baseline_tree, candidate_tree, baseline_commit,
            candidate_commit, expected_suite_hash, minimum_tests, authorize, run=None):
    if task.metric != 'pass_rate':
        raise ValueError('unsupported benchmark metric')
    if not all(isinstance(c, str) and re.fullmatch('[0-9a-f]{40}', c)
               for c in (baseline_commit, candidate_commit)):
        raise ValueError('invalid commit identity')
    if Path(baseline_tree).resolve() == Path(candidate_tree).resolve():
        raise ValueError('separate experiment trees required')
    if type(minimum_tests) is not int or minimum_tests < 1:
        raise ValueError('benchmark test count required')
    if (suite_hash(baseline_tree) != expected_suite_hash
            or suite_hash(candidate_tree) != expected_suite_hash):
        raise ValueError('benchmark changed')
    # Trusted exporter/authorization port verifies tree contents against each
    # commit and task artifact hash, reserves costs and checks current fence.
    if authorize(task, baseline_tree, candidate_tree,
                 baseline_commit, candidate_commit) is not True:
        raise PermissionError('experiment authorization denied')
    if run is None:
        from cloud.sandlada import run_tests
        run = run_tests
    results = []
    for tree, commit in ((baseline_tree, baseline_commit),
                         (candidate_tree, candidate_commit)):
        result = run(tree, commit)
        if (result.get('commit') != commit
                or type(result.get('antal')) is not int
                or result['antal'] < minimum_tests
                or type(result.get('misslyckade')) is not int
                or not 0 <= result['misslyckade'] <= result['antal']
                or result.get('hoppade', 0) or result.get('forvantade_fel', 0)):
            raise ValueError('incomplete benchmark receipt')
        results.append(result)
    before, after = results
    if before['antal'] != after['antal']:
        raise ValueError('incomparable benchmark counts')
    score = lambda r: (r['antal'] - r['misslyckade']) / r['antal']
    gain = score(after) - score(before)
    accepted = after.get('ok') is True and gain >= task.min_gain
    receipt = {'task_id': task.task_id, 'project_id': task.project_id,
               'requirement_hash': task.requirement_hash,
               'baseline_hash': task.baseline_hash,
               'candidate_hash': task.candidate_hash,
               'baseline_commit': baseline_commit, 'candidate_commit': candidate_commit,
               'suite_hash': expected_suite_hash, 'metric': 'pass_rate',
               'baseline_score': score(before), 'candidate_score': score(after),
               'status': 'ready_for_review' if accepted else 'rejected',
               'execution_authorized': False}
    receipt['receipt_hash'] = hashlib.sha256(
        json.dumps(receipt, sort_keys=True).encode()).hexdigest()
    return receipt
