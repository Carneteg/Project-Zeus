"""Owner decision #681: deterministic quality evidence, never execution authority.

Only trusted CI/sync producers call this module. PR prose and model opinions
cannot supply checks. Internal verification is not independent review.
"""
from __future__ import annotations

import re
import json

POLICY = '681-v1'
RISKER = ('lag', 'medel', 'hog', 'kritisk')
SHA = re.compile(r'^[0-9a-f]{40}$')
REQUIRED = (
    'Kontrakt, Sites, databas och worker',
    'Kommandobryggans klienttester',
    'Växeln (Edge Function)',
    'Migrationer och självtester (Postgres 16 med Supabase-stubbar)',
)
ANALYS = 'Kvalitetsverifiering (681)'
KRAV = {
    'lag': ('ci', 'relevanta_tester'),
    'medel': ('ci', 'relevanta_tester', 'funktionstester', 'kodanalys'),
    'hog': ('ci', 'relevanta_tester', 'funktionstester', 'kodanalys', 'sakerhetstester', 'negativa_tester'),
    'kritisk': ('ci', 'relevanta_tester', 'funktionstester', 'kodanalys', 'sakerhetstester', 'negativa_tester',
                'isolerad_provning', 'rollback'),
}


def riskklass(files, protected=()):
    """Conservative floor; quality classes never change mandate/C-list classes.

    Unknown paths, missing/truncated lists and malformed rename records escalate.
    Protected paths are supplied by the existing C-list, not redefined here.
    """
    if protected or not isinstance(files, list) or not files:
        return 'kritisk'
    paths = []
    for item in files:
        if not isinstance(item, dict):
            return 'kritisk'
        names = [item.get('filename')]
        if item.get('status') == 'renamed' and not item.get('previous_filename'):
            return 'kritisk'
        if item.get('previous_filename'):
            names.append(item['previous_filename'])
        for path in names:
            if (not isinstance(path, str) or path.startswith('/') or '\\' in path
                    or any(p in ('', '.', '..') for p in path.split('/'))):
                return 'kritisk'
            paths.append(path)
    if all(p.startswith('docs/') and p.endswith(('.md', '.json')) for p in paths):
        return 'lag'
    if all(p.startswith(('tests/', 'cloud/test_')) for p in paths):
        return 'medel'
    if all(p == 'supabase/migrations/STATUS.json' or p.startswith(('docs/', 'sites-admin/', 'admin/', 'ship/', 'cloud/', 'scripts/'))
           or p.endswith(('.py', '.js', '.mjs', '.cjs', '.ts', '.html', '.css')) for p in paths):
        return 'hog'
    return 'kritisk'


def giltig(receipt, head):
    """Quality readiness only. Critical still needs separate owner authorization."""
    if (not isinstance(head, str) or not SHA.fullmatch(head) or not isinstance(receipt, dict)
            or type(receipt.get('version')) is not int or receipt['version'] != 1
            or receipt.get('policy_version') != POLICY or receipt.get('head_sha') != head
            or receipt.get('riskklass') not in RISKER or receipt.get('blockerande_fynd') is not False):
        return False
    try:
        if len(json.dumps(receipt, ensure_ascii=False).encode('utf-8')) > 12000:
            return False
    except (TypeError, ValueError):
        return False
    checks = receipt.get('kontroller')
    if not isinstance(checks, dict) or any(checks.get(k) is not True for k in KRAV[receipt['riskklass']]):
        return False
    if receipt['riskklass'] in ('hog', 'kritisk'):
        risk = receipt.get('riskdokumentation')
        if not isinstance(risk, str) or not 10 <= len(risk.strip(' \t\r\n\v\f')) <= 4000:
            return False
    return True


def tillaten(receipt, head, *, agare_kravs=False, agarbeslut=False):
    """Does not create a mandate: existing authorizers must still authorize."""
    return (giltig(receipt, head)
            and (not agare_kravs and receipt['riskklass'] != 'kritisk' or agarbeslut is True))


def fran_ci(files, runs, head, *, protected=(), ci_gron=False, blockerande_fynd=False):
    """Build a receipt from checked same-head GitHub Actions evidence only.

    The four suites contain functional, security and negative tests; the quality
    job adds syntax/static analysis. No CI name can prove a real rollback or
    Supabase isolated trial. Those fields remain false until separately proved.
    """
    risk = riskklass(files, protected)
    latest = {}
    for r in runs:
        app = r.get('app') or {}
        if r.get('head_sha') != head or app.get('id') != 15368:
            continue
        name = r.get('name')
        if name not in latest or int(r.get('id', 0)) > int(latest[name].get('id', 0)):
            latest[name] = r
    def ok(name):
        r = latest.get(name, {})
        return r.get('status') == 'completed' and r.get('conclusion') == 'success'
    suites = ci_gron is True and all(ok(n) for n in REQUIRED)
    return {'version': 1, 'policy_version': POLICY, 'head_sha': head, 'riskklass': risk,
            'kontroller': {'ci': suites, 'relevanta_tester': suites, 'funktionstester': suites,
                           'kodanalys': ok(ANALYS), 'sakerhetstester': suites, 'negativa_tester': suites,
                           'isolerad_provning': False, 'rollback': False},
            'riskdokumentation': ('Ändringen kan påverka körning, data eller leverans. Säkerhets- och negativa '
                                  'regressionssviter krävs; skyddade ändringar kräver separat ägarbeslut.')
                                 if risk in ('hog', 'kritisk') else '',
            'blockerande_fynd': blockerande_fynd is not False}
