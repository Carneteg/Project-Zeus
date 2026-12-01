"""Cockpit evidence: real gate semantics, no network or database writes."""
import copy
import datetime as dt
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch, MagicMock
import contextlib
import io
import urllib.error

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
import cockpit_atgarder as c
import arbetslage_synk as sync

HEAD = 'a' * 40
NOW = dt.datetime(2026, 11, 8, 18, 0, tzinfo=dt.timezone.utc)


def checks(head=HEAD):
    return [{'id': i + 1, 'name': name, 'status': 'completed', 'conclusion': 'success', 'head_sha': head, 'app': {'id': 15368}}
            for i, name in enumerate((*c.REQUIRED, c.kvalitet.ANALYS))]


def pr():
    return {'number': 666, 'title': 'Baslinjefråga', 'html_url': c.WEB + '/pull/666', 'head': {'sha': HEAD, 'ref': 'codex/fix'},
            'base': {'ref': 'main'}, 'state': 'open', 'draft': False, 'mergeable_state': 'clean', 'merged': False}


def review(head=HEAD):
    return {'id': 10, 'commit_id': head, 'user': {'id': c.GEMINI_ID, 'login': 'gemini-code-assist[bot]'},
            'state': 'COMMENTED', 'body': 'Reviewed', 'html_url': c.WEB + '/pull/666#pullrequestreview-10'}


class Evidence(unittest.TestCase):
    def gateway(self, changes=None):
        values = {'pr': pr(), 'files': [{'filename': 'sites-admin/v3/src/styles.css', 'status': 'modified'}],
                  'reviews': [review()], 'comments': []}
        values.update(changes or {})
        def get(url, token):
            if '/check-runs' in url:
                return {'check_runs': checks('c' * 40)}
            for key in ('files', 'reviews', 'comments'):
                if '/' + key + '?' in url:
                    return values[key]
            return copy.deepcopy(values['pr'])
        return get

    def result(self, changes=None):
        return c.evidence(pr(), checks(), 'not-a-key', self.gateway(changes), NOW)

    def test_666_green_ci_without_exact_review_is_not_owner_ready(self):
        item = self.result({'reviews': [review('b' * 40)]})
        self.assertTrue(item['kallor_ok'])
        self.assertEqual(item['granskning'], 'saknas')
        self.assertTrue(item['redo'])
        row = c.apply_to_row({'lage': 'klar', 'ansvarig': 'tobias'}, item)
        self.assertEqual(row['ansvarig'], 'codex')
        self.assertIn('Avstämning mot beslutskön', row['vantar_pa'])

    def test_all_checks_and_actual_review_produce_readiness(self):
        item = self.result()
        self.assertTrue(item['redo'])
        self.assertFalse(item['agare_kravs'])
        self.assertEqual(item['granskning_url'], review()['html_url'])

    def test_fake_reviewer_and_quota_comment_do_not_count(self):
        forged = review();forged['user']['id'] = 42
        self.assertEqual(c.review([forged], [], HEAD), ('saknas', None))
        self.assertEqual(c.review([], [{'body': 'daily quota limit'}], HEAD), ('saknas', None))

    def test_high_findings_on_this_head_remain_blocking(self):
        item = self.result({'comments': [{'pull_request_review_id': 10, 'body': '![high](https://www.gstatic.com/codereviewagent/high-priority.svg)'}]})
        self.assertEqual(item['granskning'], 'fynd')
        self.assertFalse(item['redo'])

    def test_later_review_does_not_erase_unresolved_high_on_same_head(self):
        newer = review();newer['id'] = 11
        state, _ = c.review([review(), newer], [{'pull_request_review_id': 10, 'body': '[P1] flaw'}], HEAD)
        self.assertEqual(state, 'fynd')

    def test_new_head_does_not_erase_old_security_findings(self):
        old = review('b' * 40)
        old['state'] = 'CHANGES_REQUESTED'
        state, _ = c.review([old], [], HEAD)
        self.assertEqual(state, 'fynd')
        old['state'] = 'COMMENTED'
        state, _ = c.review([old], [{'pull_request_review_id': 10, 'body': '[P1] security flaw'}], HEAD)
        self.assertEqual(state, 'fynd')
        old['state'] = 'DISMISSED'
        self.assertEqual(c.review([old], [{'pull_request_review_id': 10, 'body': '[P1] security flaw'}], HEAD), ('saknas', None))

    def test_missing_required_checks_and_wrong_head_are_unknown(self):
        self.assertEqual(c.ci(checks()[:-2], HEAD), 'okand')
        self.assertEqual(c.ci(checks('b' * 40), HEAD), 'okand')
        runs = checks() + [{**checks()[0], 'id': 99, 'conclusion': 'failure'}]
        self.assertEqual(c.ci(runs, HEAD), 'rod')

    def test_github_error_or_invalid_files_stays_unknown(self):
        def fail(url, token):
            raise OSError('untrusted raw error')
        item = c.evidence(pr(), checks(), '', fail, NOW)
        self.assertFalse(item['kallor_ok']);self.assertFalse(item['redo'])
        self.assertNotIn('untrusted', str(item))
        self.assertFalse(self.result({'files': []})['kallor_ok'])

    def test_head_race_never_produces_a_ready_decision(self):
        normal = self.gateway();n = 0
        def get(url, token):
            nonlocal n
            value = normal(url, token)
            if url.endswith('/pulls/666'):
                n += 1
                if n == 2:value['head']['sha'] = 'b' * 40
            return value
        self.assertFalse(c.evidence(pr(), checks(), '', get, NOW)['redo'])

    def test_stacked_or_draft_or_behind_pr_still_waits_for_zeus(self):
        for change in ({'draft': True}, {'base': {'ref': 'other'}}, {'mergeable_state': 'behind'}):
            p = {**pr(), **change}
            self.assertFalse(self.result({'pr': p})['redo'])

    def test_read_error_is_not_an_empty_paginated_list(self):
        with self.assertRaises(ValueError):c.pages('https://example', '', lambda *a: {'message': 'denied'})
        with self.assertRaises(ValueError):c.pages('https://example', '', lambda *a: {}, 'check_runs')

    def test_merge_needs_checks_on_actual_merge_commit(self):
        p = {**pr(), 'merged': True, 'state': 'closed', 'merge_commit_sha': 'c' * 40, 'merged_at': '2026-11-08T17:59:00Z'}
        item = self.result({'pr': p})
        self.assertEqual(item['merge_ci'], 'gron')
        row = c.apply_to_row({}, {**item, 'merge_ci': 'okand'})
        self.assertEqual(row['lage'], 'vantar')
        self.assertIn('inte en verifierad leverans', row['nasta'])

    def test_unprotected_css_does_not_ask_for_owner_merge(self):
        self.assertFalse(self.result({'files': [{'filename': 'sites-admin/style.css', 'status': 'modified'}]})['agare_kravs'])

    def test_publish_is_a_narrow_rpc_not_a_github_merge_or_yes(self):
        seen = []
        c.publish({666: self.result()}, lambda item: seen.append(item) or {'head_sha': HEAD})
        self.assertEqual(len(seen), 1)
        self.assertNotIn('ja', seen[0])

    def test_only_missing_rpc_404_is_a_waiting_rollout_state(self):
        import json
        for status, code, expected in [(404, 'PGRST202', c.DatabaseNotReady),
                                       (403, '42501', urllib.error.HTTPError),
                                       (500, 'XX000', urllib.error.HTTPError)]:
            error = urllib.error.HTTPError('https://example.invalid', status, 'synthetic', {},
                                           io.BytesIO(json.dumps({'code': code}).encode()))
            with patch.dict('os.environ', {'SUPABASE_URL': 'https://example.invalid', 'SUPABASE_SERVICE_ROLE_KEY': 'synthetic'}), \
                 patch('urllib.request.urlopen', side_effect=error), self.assertRaises(expected):
                c.rpc(self.result())

    def test_code_merge_before_272_keeps_existing_sync_and_withholds_owner_actions(self):
        item = self.result();fake_path = MagicMock();fake_path.exists.return_value = False
        with patch.dict('os.environ', {'GITHUB_TOKEN': 'synthetic', 'GITHUB_REPOSITORY': c.REPO}), \
             patch.object(sync, 'STEG_FIL', fake_path), \
             patch.object(sync, 'hamta_github', return_value=([pr()], {666: checks()})), \
             patch.object(c, 'tracked_prs', return_value=set()), \
             patch.object(sync, 'vantande_cockpitfragor', return_value=[]), \
             patch.object(c, 'collect', return_value={666: item}), \
             patch.object(c, 'publish', side_effect=c.DatabaseNotReady()), \
             patch.object(sync, 'skriv', return_value={'skrivna': 1, 'borttagna': 0}) as write, \
             contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(sync.main([]), 0)
            row = write.call_args.args[0][0]
            self.assertEqual(row['ansvarig'], 'codex')
            self.assertNotEqual(row['vantar_pa'], 'Ditt beslut')

    def test_real_database_failure_is_not_mistaken_for_an_uninstalled_rpc(self):
        item = self.result();fake_path = MagicMock();fake_path.exists.return_value = False
        with patch.dict('os.environ', {'GITHUB_TOKEN': 'synthetic', 'GITHUB_REPOSITORY': c.REPO}), \
             patch.object(sync, 'STEG_FIL', fake_path), \
             patch.object(sync, 'hamta_github', return_value=([pr()], {666: checks()})), \
             patch.object(c, 'tracked_prs', return_value=set()), \
             patch.object(sync, 'vantande_cockpitfragor', return_value=[]), \
             patch.object(c, 'collect', return_value={666: item}), \
             patch.object(c, 'publish', side_effect=ValueError('no receipt')), \
             patch.object(sync, 'skriv') as write, self.assertRaises(ValueError):
            sync.main([])
        write.assert_not_called()

    def test_client_requirements_run_in_existing_python_ci(self):
        run = subprocess.run(['node', str(ROOT / 'sites-admin/test-v3-cockpit-atgarder.cjs')],
                             text=True, capture_output=True)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)



class AgarfragaUtanKvalitet316(unittest.TestCase):
    """316 (Tobias 2026-11-14: "Ja i Cockpit + följdmigration"): en C-listad, kritisk PR blir en ägarfråga när CI är
    grön på exakt headen och inga blockerande fynd finns, utan giltigt kvalitetsbevis."""
    gateway = Evidence.gateway
    result = Evidence.result
    C_FIL = [{'filename': 'scripts/merge_vakt.py', 'status': 'modified'}]

    def test_c_listad_med_gron_ci_blir_redo_utan_kvalitetsbevis(self):
        item = self.result({'files': self.C_FIL})
        self.assertTrue(item['kallor_ok'])
        self.assertTrue(item['agare_kravs'])
        self.assertEqual(item['kvalitet']['riskklass'], 'kritisk')
        self.assertFalse(c.kvalitet.giltig(item['kvalitet'], item['head_sha']))
        self.assertEqual(item['ci'], 'gron')
        self.assertTrue(item['redo'])
        row = c.apply_to_row({}, item)
        self.assertIn('Avstämning mot beslutskön', row['vantar_pa'])
        self.assertNotIn('ja', item)

    def test_blockerande_fynd_stoppar_fortfarande(self):
        hog = [{'pull_request_review_id': 10, 'body': '[P1] security flaw'}]
        item = self.result({'files': self.C_FIL, 'comments': hog})
        self.assertEqual(item['granskning'], 'fynd')
        self.assertTrue(item['kvalitet']['blockerande_fynd'])
        self.assertFalse(item['redo'])
        self.assertIn('granskningsfynd', c.apply_to_row({}, item)['vantar_pa'])
        andrad = {**item, 'granskning': 'saknas', 'redo': True}
        self.assertEqual(c.apply_to_row({}, andrad)['vantar_pa'], 'Riskbaserad verifiering återstår')

    def test_ci_som_inte_ar_gron_pa_headen_stoppar(self):
        for runs in (checks()[:-2], checks('b' * 40)):
            item = c.evidence(pr(), runs, '', self.gateway({'files': self.C_FIL}), NOW)
            self.assertNotEqual(item['ci'], 'gron')
            self.assertFalse(item['redo'])

    def test_utan_agarkrav_kravs_kvalitetsbeviset_som_forut(self):
        q = {'version': 1, 'policy_version': c.kvalitet.POLICY, 'head_sha': HEAD, 'riskklass': 'hog',
             'kontroller': {}, 'riskdokumentation': '', 'blockerande_fynd': False}
        self.assertFalse(c.agarfraga_utan_kvalitet_ok({'agare_kravs': False, 'kvalitet': q}, False))
        self.assertFalse(c.agarfraga_utan_kvalitet_ok({'agare_kravs': None, 'kvalitet': q}, False))
        self.assertTrue(c.agarfraga_utan_kvalitet_ok({'agare_kravs': True, 'kvalitet': q}, False))
        self.assertFalse(c.agarfraga_utan_kvalitet_ok({'agare_kravs': True, 'kvalitet': {**q, 'blockerande_fynd': True}}, False))
        self.assertTrue(c.agarfraga_utan_kvalitet_ok({'agare_kravs': False}, True))
        # Qodo: blockerande_fynd ska uttryckligen vara False; saknad bedömning ger ingen fråga.
        utan = {k: v for k, v in q.items() if k != 'blockerande_fynd'}
        for fall in (utan, {**q, 'blockerande_fynd': None}, {**q, 'blockerande_fynd': 'false'}, None, [], 'kvalitet'):
            self.assertFalse(c.agarfraga_utan_kvalitet_ok({'agare_kravs': True, 'kvalitet': fall}, False), fall)
        self.assertFalse(c.agarfraga_utan_kvalitet_ok({'agare_kravs': True}, False))
        self.assertEqual(c.apply_to_row({}, {'kallor_ok': True, 'pr_lage': 'oppen', 'granskning': 'saknas',
                                             'agare_kravs': False, 'kvalitet': q, 'head_sha': HEAD})['vantar_pa'],
                         'Riskbaserad verifiering återstår')

    def test_folj_codex_bara_fullstandigt_kritiskt_kvitto_ar_giltigt(self):
        # Tobias 2026-11-15: "Följ Codex". Ägarens ja ersätter aldrig kvalitetsbeviset: ett kritiskt kvitto är
        # giltigt bara med isolerad_provning och rollback True (Codex prov: false/false, true/false, false/true nekas).
        bas = {'version': 1, 'policy_version': c.kvalitet.POLICY, 'head_sha': HEAD, 'riskklass': 'kritisk',
               'kontroller': {k: True for k in c.kvalitet.KRAV['kritisk']},
               'riskdokumentation': 'Ändringen kan påverka körning, data eller leverans.', 'blockerande_fynd': False}
        self.assertTrue(c.kvalitet.giltig(bas, HEAD))
        for iso, rb in ((False, False), (True, False), (False, True)):
            fall = {**bas, 'kontroller': {**bas['kontroller'], 'isolerad_provning': iso, 'rollback': rb}}
            self.assertFalse(c.kvalitet.giltig(fall, HEAD), (iso, rb))
            # Frågan får ändå ställas före det fullständiga kvittot.
            self.assertTrue(c.agarfraga_utan_kvalitet_ok({'agare_kravs': True, 'kvalitet': fall}, False))
        for k in c.kvalitet.KRAV['kritisk']:
            self.assertFalse(c.kvalitet.giltig({**bas, 'kontroller': {**bas['kontroller'], k: False}}, HEAD), k)
            self.assertFalse(c.kvalitet.giltig({**bas, 'kontroller': {x: v for x, v in bas['kontroller'].items() if x != k}}, HEAD), k)
        # CI-producenten bevisar aldrig isolerad provning eller rollback.
        q = c.kvalitet.fran_ci(self.C_FIL, checks(), HEAD, protected=self.C_FIL, ci_gron=True)
        self.assertFalse(q['kontroller']['isolerad_provning'] or q['kontroller']['rollback'])
        self.assertFalse(c.kvalitet.giltig(q, HEAD))
        self.assertFalse(hasattr(c.kvalitet, 'giltig_med_agarja'))

    def test_ja_med_ogiltig_kvalitet_vantar_pa_bevis(self):
        # Qodo High / Codex på #827: frågan får ställas och besvaras tidigt, men merge uppmanas först med giltig
        # kvalitet på samma head. Cockpits arbetsvy uppmanar aldrig själv till merge; den följer databasens grupp.
        item = self.result({'files': self.C_FIL})
        self.assertTrue(item['redo'])
        self.assertFalse(c.kvalitet.giltig(item['kvalitet'], item['head_sha']))
        self.assertTrue(c.agarfraga_utan_kvalitet_ok(item, False))
        row = c.apply_to_row({}, item)
        self.assertNotRegex(row['nasta'] + row['vantar_pa'], r'(?i)merga|utför')
        mig = (ROOT / 'supabase/migrations/316_mergevakt_cockpit_ja.sql').read_text(encoding='utf-8')
        rapport = mig.split('$rapport316$', 2)[1]
        vantar = rapport.index("    if giltigt_ja and not kval_ok then")
        self.assertLess(vantar, rapport.index("'Giltigt ja finns redan. Öppna underlaget och utför den skyddade mergen själv.'"))
        self.assertIn("grupp:='vantar';ansvarig:='Zeus';", rapport[vantar:vantar + 120])
        komplett = {**item, 'kvalitet': {**item['kvalitet'], 'kontroller': {**item['kvalitet']['kontroller'],
                                                                          'isolerad_provning': True, 'rollback': True}}}
        self.assertTrue(c.kvalitet.giltig(komplett['kvalitet'], komplett['head_sha']))

    def test_utan_ai_granskning_ar_fragan_svarbar_i_vyn(self):
        # Codex P2 på #827: utan Gemini-granskning ger producenten granskning 'saknas'. Vyn ska då visa ägarfrågan;
        # bara 'klar' och 'saknas' är svarbara, 'fynd' och okända värden väntar.
        item = self.result({'files': self.C_FIL, 'reviews': [], 'comments': []})
        self.assertEqual(item['granskning'], 'saknas')
        self.assertIsNone(item['granskning_url'])
        self.assertTrue(item['redo'])
        vy = (ROOT / 'sites-admin/v3/src/js/60b-cockpit-atgarder.js').read_text(encoding='utf-8')
        self.assertIn("(m.granskning==='klar'||m.granskning==='saknas')&&m.agare_kravs===true;", vy)
        self.assertIn("(m.granskning==='klar'||m.granskning==='saknas')&&m.agare_kravs===true;",
                      (ROOT / 'sites-admin/v3/index.html').read_text(encoding='utf-8'))

    def test_samma_villkor_som_rapporten_i_databasen(self):
        mig = (ROOT / 'supabase/migrations/316_mergevakt_cockpit_ja.sql').read_text(encoding='utf-8')
        self.assertIn("and not (p->'agare_kravs' is not distinct from 'true'::jsonb\n"
                      "             and p#>'{kvalitet,blockerande_fynd}' is not distinct from 'false'::jsonb) then", mig)
        self.assertIn("and r.auto_bevis#>'{kvalitet,blockerande_fynd}'='false'::jsonb and zeus_kvalitet_giltig(r.auto_bevis->'kvalitet',r.auto_bevis->>'head_sha')", mig)


def fil(namn, status='modified', **extra):
    return {'filename': namn, 'status': status, **extra}


VANLIG_SQL = ('create table if not exists zeus_prov_999 (id bigserial primary key, namn text not null);\n'
              'alter table zeus_prov_999 enable row level security;\n'
              'revoke all on zeus_prov_999 from anon, authenticated;\n')
KONTRAKT_1209 = ('@@ -344,6 +344,8 @@ jobs:\n         run: deno check supabase/functions/vaxel/index.ts\n'
                 '       - name: Deno-tester mot kontraktet\n         run: deno test --allow-read supabase/functions/vaxel/\n'
                 '+      - name: X7-formkontroll i Växeln\n+        run: deno test --no-config --allow-read tests/x7/\n'
                 '       - name: Typkontroll och behörighetsprov för läskvitto\n')


class AgarkortGrans(unittest.TestCase):
    """Ägarbeslutet 2026-12-01 (Tobias: "ja, bygg gränsen"): ägarkort bara för styrfiler, Claudes grindar, pengar,
    nycklar och nödstopp, och radering av data. Osäker klassning ger kort."""
    gateway = Evidence.gateway
    result = Evidence.result

    def krav(self, filer, sql=None, antal=None):
        return c.agarkort_krav(filer, (lambda namn: sql) if sql is not None else None, antal)

    def assertKort(self, filer, ord_, sql=None):
        krav, skal = self.krav(filer, sql)
        self.assertTrue(krav, filer)
        self.assertTrue(any(ord_ in s for s in skal), skal)

    def assertInget(self, filer, sql=None):
        self.assertEqual(self.krav(filer, sql), (False, []), filer)

    def test_punkt1_styrfilerna(self):
        for namn in ('AGENTS.md', 'CLAUDE.md', 'docs/ZEUS-UPPDRAG.md', 'docs/zeus/AGARBESLUT.md'):
            self.assertKort([fil(namn)], 'styrfil')
        # också när styrfilen flyttas bort
        self.assertKort([fil('docs/gammal.md', 'renamed', previous_filename='AGENTS.md')], 'styrfil')

    def test_punkt2_claudes_grindar(self):
        for namn in ('scripts/merge_vakt.py', 'scripts/zeus_drift_godkand.py', 'scripts/drift_klassa.py',
                     'supabase/migrations/DRIFT_JA.json', '.github/workflows/zeus-drift-godkand.yml',
                     '.github/workflows/zeus-merge-vakt.yml', '.github/workflows/zeus-agarbeslut.yml',
                     'scripts/kvalitet.py', 'scripts/ci_databas_behovs.py', 'scripts/reservationer.py',
                     'docs/zeus/RESERVATIONER.json', 'tests/test_reservationer.py', 'scripts/cockpit_atgarder.py'):
            self.assertKort([fil(namn)], 'Claudes grind')
        self.assertKort([fil('supabase/migrations/999_prov.sql', 'added')], 'Claudes grind',
                        'create or replace function zeus_merge_vakt() returns jsonb language plpgsql as $$ begin '
                        'return null; end $$;\n')

    def test_punkt2_kontrollworkflow_bara_rena_tillagg_ar_fria(self):
        k = '.github/workflows/kontrakt.yml'
        self.assertInget([fil(k, patch=KONTRAKT_1209)])
        self.assertInget([fil('.github/workflows/zeus-quality.yml', patch=KONTRAKT_1209)])
        for patch in (KONTRAKT_1209 + '-      - run: pytest\n',                       # borttagen rad
                      KONTRAKT_1209 + '+        continue-on-error: true\n',           # tystar fel
                      KONTRAKT_1209 + '+    name: Kontrakt, Sites, databas och worker\n',  # jobbnivå
                      KONTRAKT_1209 + '+        run: pytest || true\n',
                      KONTRAKT_1209 + '+        env:\n+          T: ${{ secrets.X }}\n', None, ''):
            self.assertKort([fil(k, patch=patch)], 'obligatoriska kontroller')
        self.assertKort([fil(k, 'added', patch=KONTRAKT_1209)], 'obligatoriska kontroller')

    def test_punkt3_pengar_nycklar_nodstopp(self):
        for namn, ord_ in (('.env', 'nycklar'), ('cloud/nyckelkontroll.py', 'nycklar'), ('deploy/id_rsa', 'nycklar'),
                           ('tests/fixtur.pem', 'nycklar'), ('supabase/functions/stripe/index.ts', 'pengar'),
                           ('cloud/budget.py', 'pengar'), ('scripts/satt_tak.py', 'pengar'),
                           ('cloud/nodstopp.py', 'pengar'), ('contracts/moduler/betalning.json', 'pengar')):
            self.assertKort([fil(namn)], ord_)
        m = [fil('supabase/migrations/999_prov.sql', 'added')]
        self.assertKort(m, 'nödstopp', "update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';\n")
        self.assertKort(m, 'nycklar', "create or replace function zeus_x_999() returns int language sql security definer "
                        "set search_path = '' as $$ select count(*)::int from public.zeus_secrets $$;\n"
                        "revoke all on function zeus_x_999() from public, anon, authenticated;\n")
        self.assertKort(m, 'pengar', 'create or replace function zeus_budget_prov_999() returns int language sql '
                        'as $$ select 1 $$;\n')

    def test_punkt4_radering_enligt_driftklassaren(self):
        m = [fil('supabase/migrations/999_prov.sql', 'modified')]
        for sql in (VANLIG_SQL + 'delete from agent_events;\n', 'drop table zeus_gammal;\n',
                    'alter table agent_tasks drop column gammal;\n', 'truncate agent_events;\n'):
            self.assertKort(m, 'radering av data', sql)

    def test_inget_kort_for_ovrigt(self):
        for filer in ([fil('tests/test_x.py'), fil('tests/test_budget.py'), fil('cloud/test_workflow_secret_boundary.py')],
                      [fil('docs/zeus/x.md'), fil('docs/zeus/reservationer/uppdrag/claude-x.json', 'added')],
                      [fil('sites-admin/v3/src/js/40-hem.js'), fil('sites-admin/test-keys.cjs')],
                      [fil('cloud/projektpr.py'), fil('worker_v1_2.py'), fil('scripts/arbetslage_synk.py')],
                      [fil('.github/workflows/zeus-cloud-preflight.yml'), fil('supabase/migrations/STATUS.json'),
                       fil('supabase/rollback/999_prov.sql', 'added'), fil('docs/kontakt.md'), fil('cloud/takt.py')]):
            self.assertInget(filer)
        self.assertInget([fil('supabase/migrations/999_prov.sql', 'added'), fil('tests/db/prov_999.sql', 'added')],
                         VANLIG_SQL)

    def test_osaker_klassning_ger_kort(self):
        for filer in (None, [], 'x', [None], [{'status': 'modified'}], [fil('docs/x.md', 'okand')],
                      [{'filename': 'docs/x.md'}], [fil('docs/x.md', 'renamed')], [fil('../AGENTS.md')],
                      [fil('docs//x.md')], [fil('/etc/x')]):
            krav, skal = self.krav(filer)
            self.assertTrue(krav, filer)
            self.assertTrue(skal and all('osäker klassning' in s for s in skal), skal)
        self.assertTrue(self.krav([fil('docs/x.md')], antal=2)[0])
        m = [fil('supabase/migrations/999_prov.sql', 'added')]
        self.assertKort(m, 'kunde inte läsas')                                  # ingen hämtare
        self.assertKort(m, 'kunde inte läsas', '')
        def fel(_):
            raise OSError('nät')
        self.assertTrue(c.agarkort_krav(m, fel)[0])
        self.assertKort([fil('supabase/migrations/999_prov.sql', 'removed')], 'tas bort')
        self.assertKort(m, 'kan inte tolka', "select U&'\\0041';\n")
        with patch.object(c, 'migration_skal', side_effect=RuntimeError('trasig')):
            self.assertKort(m, 'misslyckades', VANLIG_SQL)

    def test_facit_2026_12_01(self):
        """Fillistorna ur GitHub 2026-12-01; migrationernas innehåll ersatt med en vanlig migration, utom 387 (#1210),
        vars U&-sträng driftklassaren inte kan tolka."""
        mig = lambda n: [fil('supabase/migrations/%s.sql' % n, 'added'), fil('supabase/migrations/STATUS.json'),
                         fil('supabase/rollback/%s.sql' % n, 'added')]
        self.assertInget([fil('.github/workflows/kontrakt.yml', patch=KONTRAKT_1209),
                          fil('docs/zeus/overlamning/codex-x7-deno-ci-20261201.md', 'added'),
                          fil('docs/zeus/reservationer/uppdrag/codex-x7-deno-ci-20261201.json', 'added')])  # 1209
        self.assertInget([fil('cloud/projektpr.py'), fil('cloud/test_reservgranskning_b9_b17.py', 'added'),
                          fil('docs/zeus/overlamning/codex-reservgranskning-b9-b17.md', 'added')])          # 1217
        self.assertInget(mig('390_projektledare_verkstall') + [fil('worker_v1_2.py'), fil('tests/db/selftest.sh'),
                         fil('docs/zeus/reservationer/migrationer/390.json', 'added')], VANLIG_SQL)       # 1214
        self.assertKort(mig('387_funktionskvitto') + [fil('.github/workflows/zeus-cloud-preflight.yml'),
                        fil('cloud/leveransprov.py', 'added')], 'kan inte tolka', "select U&'\\0041';\n")  # 1210
        self.assertKort([fil('supabase/migrations/DRIFT_JA.json'), fil('tests/test_zeus_drift_godkand.py')],
                        'DRIFT_JA')                                                                          # 1216
        self.assertKort([fil('AGENTS.md'), fil('docs/zeus/AGARBESLUT.md'), fil('sites-admin/index.html')]
                        + mig('389_projektstyrning_rapportgrindar'), 'styrfil', VANLIG_SQL)                # 1212
        self.assertInget([fil('scripts/arbetslage_synk.py'), fil('tests/test_arbetslage_synk.py'),
                          fil('tests/test_cockpit_atgarder.py')])                                            # 1224

    def test_evidence_bar_skalen_och_kritisk_ensam_ger_inget_kort(self):
        item = self.result({'files': [fil('Makefile')]})
        self.assertTrue(item['kallor_ok'])
        self.assertEqual(item['kvalitet']['riskklass'], 'kritisk')
        self.assertFalse(item['agare_kravs'])
        self.assertEqual(item['agare_skal'], [])
        self.assertFalse(item['redo'])
        item = self.result({'files': [fil('AGENTS.md')]})
        self.assertTrue(item['agare_kravs'])
        self.assertEqual(item['agare_skal'], ['styrfil: AGENTS.md'])
        # en migration hämtas på exakt head; utan läsbart innehåll blir det kort
        item = self.result({'files': [fil('supabase/migrations/999_prov.sql', 'added')]})
        self.assertTrue(item['agare_kravs'])
        self.assertIn('kunde inte läsas', item['agare_skal'][0])

    def test_hamta_fil_kraver_exakt_fil_pa_head(self):
        import base64
        anrop = []
        def get(url, token):
            anrop.append(url)
            return {'type': 'file', 'path': 'supabase/migrations/999_prov.sql', 'encoding': 'base64',
                    'content': base64.b64encode(VANLIG_SQL.encode()).decode()}
        self.assertEqual(c.hamta_fil('t', get, HEAD)('supabase/migrations/999_prov.sql'), VANLIG_SQL)
        self.assertEqual(anrop, [c.ROOT + '/contents/supabase/migrations/999_prov.sql?ref=' + HEAD])
        self.assertIsNone(c.hamta_fil('t', get, HEAD)('supabase/migrations/998_annan.sql'))


if __name__ == '__main__':unittest.main()
