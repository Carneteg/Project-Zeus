"""Exercise real agent, council policy and switchboard client without external calls."""
import contextlib
import io
import json
import tempfile
import urllib.error
from pathlib import Path
from types import SimpleNamespace
from unittest import mock
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tests'))
import test_vaxel_klient as suite

agent, worker = suite.agent, suite.worker
results = []
role_outputs = {}

# Exercise the real intake tool before handing its card to the PostgreSQL scenario.
brief = 'Bygg en sida som visar dagens vattenstånd och badtemperatur vid tre svenska badplatser, med prov.'
intake_db = suite.base.FakeDB()
submitted_cards = []
original_rpc = intake_db.rpc


def intake_rpc(name, args):
    if name == 'zeus_ide_skapa':
        submitted_cards.append(args['p_kort'])
        return SimpleNamespace(execute=lambda: suite.base.Res({'ide_id': 'synthetic-water'}))
    return original_rpc(name, args)


intake_db.rpc = intake_rpc
intake_fixture = suite.AgentLoop()
intake_fixture.setUp()
card = {'titel': 'G0 lokalt vattenstånd', 'problem': 'Det är svårt att hitta mätvärden för badplatser.',
        'malgrupp': 'ANTAGANDE (Zeus): badgäster', 'konkurrenter': 'ANTAGANDE (Zeus): observationstjänster',
        'intaktsmodell': 'ANTAGANDE (Zeus): okänd intäktsväg', 'kostnad': 'ANTAGANDE (Zeus): provbudget',
        'risker': 'ANTAGANDE (Zeus): källor kan saknas', 'stoppvillkor': 'ANTAGANDE (Zeus): okänd station',
        'efterfragan': []}


def call(name, args, reason='tool_use'):
    return {'stop_reason': reason, 'content': [{'type': 'tool_use', 'id': 'tool_sim',
                                             'name': name, 'input': args}]}


def verdict(text='VERIFIED', reason='end_turn'):
    return {'stop_reason': reason, 'content': [{'type': 'text', 'text': text}]}


try:
    marked = {**card, 'problem': 'ANTAGANDE (Zeus): ' + card['problem']}
    intake_fixture.replies = [call('idea_submit', card), call('idea_submit', marked),
                             call('finish_task', {'summary': 'Ett idékort har sparats med synliga antaganden.'}),
                             verdict()]
    intake_client = worker.VaxelClient('https://x.supabase.co', 'synthetic', 'zeus', 'synthetic-intake',
                                       'skriva', 'zeus-cloud', 4000)
    with contextlib.redirect_stdout(io.StringIO()), mock.patch.object(agent.time, 'sleep'):
        outcome = agent._run_agent(brief, model_client=intake_client, max_verify_attempts=1,
            board_ops=worker.make_underlag_ops(intake_db, 'synthetic-intake', underlag={
                'text': brief, 'anteckning': '', 'tidigare': []}))
    assert outcome['status'] == 'completed' and len(submitted_cards) == 1
    assert submitted_cards[0]['problem'] == marked['problem']
    role_outputs['kort'] = submitted_cards[0]
    results.append({'role': 'intake', 'case': 'unmarked_need_corrected_before_submission', 'pass': True,
                    'status': outcome['status'], 'card_count': len(submitted_cards)})
finally:
    intake_fixture.tearDown()


def run_case(role, case):
    fixture = suite.AgentLoop()
    fixture.setUp()
    events = []
    try:
        with tempfile.TemporaryDirectory() as root:
            folder = 'docs/rad/simulation-water'
            filename = {'expert': 'butik.md', 'domare': 'utlatande.md', 'board': 'the-board.md'}[role]
            path = folder + '/' + filename
            report = 'VERIFIED FACT Källor har lästs i provet.\nASSUMPTION Datatillgång behöver prövas.\nVÄNTA.'
            write = call('write_file', {'path': path, 'content': report})
            finish = call('finish_task', {'summary': 'VÄNTA. Tre badplatser behöver verifierade mätvärden.'})
            clipped = call('write_file', {'path': path, 'content': 'AVBRUTET-HEMLIGT'}, 'max_tokens')
            replies = [write, finish, verdict()]
            expected = 'completed'
            options = {}
            if case == 'normal':
                pass
            elif case == 'recover_truncation':
                replies = [clipped, write, finish, verdict()]
            elif case == 'second_truncation':
                replies = [clipped, clipped]
                expected = 'max_tokens'
            elif case == 'budget_denied':
                replies = [clipped, urllib.error.HTTPError('https://x.supabase.co', 402, '', {},
                           io.BytesIO(b'{"fel":"budget_sparr"}'))]
                expected = 'exception'
            elif case == 'cancelled':
                replies = [clipped]
                options['abort_check'] = mock.Mock(side_effect=[False, False, True])
                expected = 'aborted'
            elif case == 'last_step':
                replies = [clipped]
                expected = 'max_tokens'
            elif case == 'lower_class_cap':
                pass
            elif case.startswith('verifier_'):
                reason = case[len('verifier_'):]
                reason = None if reason == 'unknown' else reason
                replies = [write, finish, verdict('VERIFIED: avbrutet', reason)]
                expected = 'verification_failed'
            elif case == 'negative_verdict':
                replies = [write, finish, verdict('UNDERKÄND: belägg saknas')]
                expected = 'verification_failed'
            elif case.startswith('worker_'):
                reason = case[len('worker_'):]
                reason = None if reason == 'unknown' else reason
                replies = [call('write_file', {'path': path, 'content': 'FRÅN-FELSVAR'}, reason), finish, verdict()]
                expected = 'no_invalid_action'
            elif case == 'forbidden_path':
                replies = [call('write_file', {'path': '../forbidden.md', 'content': 'NEVER'}),
                           finish, verdict('UNDERKÄND: filskrivning nekades')]
                expected = 'verification_failed'
            fixture.replies = list(replies)
            cap = 1250 if case == 'lower_class_cap' else 8000
            client = worker.VaxelClient('https://x.supabase.co', 'synthetic', 'zeus',
                                        suite.TASK, 'skriva', 'zeus-cloud', cap)
            goal = f'RÅDET {role}: bedöm dagens vattenstånd vid tre svenska badplatser. Spara {path}.'
            out = None
            error = None
            try:
                with contextlib.redirect_stdout(io.StringIO()), mock.patch.object(agent.time, 'sleep'), \
                     mock.patch.object(agent, 'MAX_STEPS', 1 if case == 'last_step' else 32):
                    out = agent._run_agent(goal, model_client=client, board_truncation_retry=True,
                        max_verify_attempts=1, tool_policy=worker.make_rad_tool_policy(Path(root), folder),
                        on_event=lambda kind, payload: events.append((kind, payload)), **options)
            except Exception as exc:
                error = str(exc)
            actual = out['status'] if out else 'exception'
            stored = Path(root, path).read_text() if Path(root, path).exists() else None
            requests = fixture.sent
            passed = (actual == expected if expected != 'no_invalid_action' else stored is None)
            passed = passed and all(x['request']['max_tokens'] <= min(4000, cap) for x in requests)
            passed = passed and all(x['task_id'] == suite.TASK for x in requests)
            if case in ('second_truncation', 'budget_denied', 'cancelled', 'last_step'):
                passed = passed and stored is None
            if case == 'recover_truncation':
                passed = passed and stored == report and len(requests) == 4
                passed = passed and 'AVBRUTET-HEMLIGT' not in str((requests, events, out))
            if case.startswith('verifier_'):
                passed = passed and len(requests) == 3 and out['summary'] == finish['content'][0]['input']['summary']
            results.append({'role': role, 'case': case, 'pass': passed,
                            'status': actual, 'requests': len(requests),
                            'file_written': stored is not None, 'error': error})
    finally:
        fixture.tearDown()


cases = ['normal', 'recover_truncation', 'second_truncation', 'budget_denied', 'cancelled',
         'last_step', 'lower_class_cap', 'negative_verdict', 'forbidden_path',
         'verifier_max_tokens', 'verifier_error', 'verifier_tool_use', 'verifier_refusal', 'verifier_unknown',
         'worker_error', 'worker_refusal', 'worker_unknown']
for role in ('expert', 'domare', 'board'):
    for case in cases:
        run_case(role, case)

# Real council preparation and handoff, with controlled model replies and actual files.
import hashlib
db = suite.base.FakeDB()
folder = 'docs/rad/simulation-water'
db.rows['zeus_rad'] = [{'id': 'simulation', 'ide_id': 'water', 'fraga':
    'IDÉ ATT BEDÖMA: Bygg en sida som visar dagens vattenstånd och badtemperatur vid tre svenska badplatser, med prov.',
    'mapp': folder, 'skills': ['butik']}]
db.rows['zeus_rad_skills'] = []
db.rows['agent_tasks'] = []
with tempfile.TemporaryDirectory() as root:
    for role, name in [('expert', 'butik'), ('domare', 'domaren'), ('board', 'the-board')]:
        text = f'Du är {role}. Bedöm bara den beställda vattenståndssidan.'
        db.rows['zeus_rad_skills'].append({'id': name, 'namn': name, 'roll': role, 'aktiv': True,
            'text': text, 'sha': hashlib.sha256(text.encode()).hexdigest()})
        task = {'id': name, 'rad_id': 'simulation', 'rad_roll': role, 'rad_skill': name}
        goal, policy = worker.prepare_rad_task(db, task, Path(root))
        for earlier in db.rows['agent_tasks']:
            assert earlier['result'] in goal, (role, earlier)
        filename = {'expert': 'butik.md', 'domare': 'utlatande.md', 'board': 'the-board.md'}[role]
        summary = f'KÖR (medel): SYNTETISKT {role}-svar för tre provbadplatser. Verkliga mätkällor återstår.'
        if role == 'board':
            summary += "\n" + "\n".join([
                'Budget: bygge 10 kr, verktyg 0 kr, annonser 0 kr.',
                'Produktprov: Vattenstånd i centimeter visas',
                'Produktprov: Badtemperatur i grader Celsius visas med mättid och ort',
                'Produktprov: Saknad data visas tydligt',
                'Stoppvillkor: mätstationen inte kan anges.',
                'Effort: S — en lässida.',
                'Teknisk svårighet: Låg — två observationsvärden.',
                'Affärspotential: Osäker — kundbevis ingår inte.'])
        fixture = suite.AgentLoop()
        fixture.setUp()
        fixture.replies = [call('write_file', {'path': folder+'/'+filename, 'content': summary}),
                           call('finish_task', {'summary': summary}), verdict()]
        try:
            client = worker.VaxelClient('https://x.supabase.co', 'synthetic', 'zeus', name,
                                       'skriva', 'zeus-cloud', 8000)
            with contextlib.redirect_stdout(io.StringIO()), mock.patch.object(agent.time, 'sleep'):
                out = agent._run_agent(goal, model_client=client, board_truncation_retry=True,
                                       tool_policy=policy)
            assert out['status'] == 'completed'
            role_outputs[role] = out['summary']
            assert Path(root, folder, filename).read_text() == summary
            db.rows['agent_tasks'].append({**task, 'status': 'completed', 'result': summary, 'created_at': name})
            results.append({'role': role, 'case': 'chained_handoff', 'pass': True,
                            'status': out['status'], 'requests': len(fixture.sent), 'file_written': True})
        finally:
            fixture.tearDown()

    db.rows['agent_tasks'][0].update(status='failed', result=None, error='syntetiskt fel')
    goal, _ = worker.prepare_rad_task(db, {'rad_id':'simulation','rad_roll':'domare','rad_skill':'domaren'}, Path(root))
    assert 'SAKNAS: failed' in goal
    results.append({'role': 'domare', 'case': 'failed_expert_is_explicitly_missing', 'pass': True})

Path('g0-rad-simulation-results.json').write_text(json.dumps(results, ensure_ascii=False, indent=2))
print(json.dumps({'total': len(results), 'passed': sum(r['pass'] for r in results),
                  'failures': [r for r in results if not r['pass']]}, ensure_ascii=False, indent=2))

if all(row['pass'] for row in results):
    Path('g0-rad-rolloutputs.json').write_text(json.dumps(role_outputs, ensure_ascii=False))
raise SystemExit(0 if all(row['pass'] for row in results) else 1)
