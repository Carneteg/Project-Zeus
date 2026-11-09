"""Worker regression: missing evidence finishes a blocked report, never a delivered goal or paid retry."""
import contextlib
import io
import unittest
from unittest import mock

from tests import test_board_os as base
from cloud import utredning_underlag as u

worker, agent, FakeDB = base.worker, base.agent, base.FakeDB
GOAL = '[TEXTLÄGE] [KLASS:skriva] [UTREDNING 00000000-0000-4000-8000-000000000003] Utred.'


class Session:
    def __init__(self): self.read=False; self.fail=False
    def ops(self): return {'repo_lista':lambda a:{'success':True}, 'repo_las':self.las}
    def las(self,args): self.read=True; return {'success':not self.fail,'innehall':'private body'}
    def evidence(self):
        return {'evidence_status':'blocked' if self.fail else 'ready' if self.read else 'incomplete',
                'delivery_verified':False,'report_kind':'utredning'}
    report=u.Evidence.report
    def finish(self,fields):self.db.rows['agent_tasks'][0].update(fields);return True


class WorkerEvidenceTests(unittest.TestCase):
    def run_case(self, prepare, runner, goal=GOAL):
        db=FakeDB();events=[]
        task={'id':'k1','goal':goal}
        db.rows['agent_tasks']=[{**task,'status':'claimed','claimed_by':'w1'}]
        def bound_prepare(*a,**kw):
            try: session=prepare(*a)
            except u.UnderlagBlocked as exc:
                if exc.session:exc.session.db=db
                raise
            if session:session.db=db
            return session
        with mock.patch.object(u,'prepare',side_effect=bound_prepare), \
             mock.patch.object(agent,'run_agent',side_effect=runner) as model, \
             mock.patch.object(worker,'sync_reports'), \
             mock.patch.object(worker,'log_db_event',side_effect=lambda c,n,d=None,**kw:events.append((n,d))), \
             contextlib.redirect_stdout(io.StringIO()) as output:
            worker.run_task(db,'w1',task,5)
        return db.rows['agent_tasks'][0],events,model,output.getvalue()

    def test_unreadable_binding_never_calls_model_and_report_ends_wait(self):
        def blocked(*a):
            exc=u.UnderlagBlocked('access');exc.session=Session();exc.session.fail=True;raise exc
        row,events,model,out=self.run_case(blocked,lambda *a,**kw:self.fail('paid model called'))
        self.assertEqual(model.call_count,0)
        self.assertEqual(row['status'],'completed')
        self.assertTrue(row['result'].endswith(u.WAIT))
        self.assertEqual(next(d for n,d in events if n=='task_finished')['report_status'],'blocked_on_evidence')
        self.assertNotIn('TASK COMPLETED',out)
        self.assertNotIn('task_failed',[n for n,d in events])

    def test_unproven_ownership_never_writes_terminal_state_or_finished_event(self):
        def lost(*a):raise u.UnderlagBlocked('binding')
        row,events,model,_=self.run_case(lost,lambda *a,**kw:self.fail('model called'))
        self.assertEqual(row['status'],'claimed');self.assertFalse(model.called)
        self.assertNotIn('task_finished',[n for n,d in events])

    def test_bound_tools_supplied_and_false_close_is_overridden_if_not_read(self):
        session=Session()
        def run(goal,**kw):
            self.assertEqual(set(kw['board_ops']),{'repo_lista','repo_las'})
            self.assertIn('LÅSTA KODUNDERLAG',goal)
            self.assertEqual(kw['verification_evidence']()['evidence_status'],'incomplete')
            return {'status':'completed','summary':'Klart!\nÅTGÄRD: STÄNG\nORSAK: TEKNISK'}
        row,events,_,_=self.run_case(lambda *a:session,run)
        self.assertEqual(row['status'],'completed');self.assertTrue(row['result'].endswith(u.WAIT))
        self.assertFalse(next(d for n,d in events if n=='task_finished')['delivery_verified'])

    def test_valid_report_is_not_labeled_verified_delivery(self):
        session=Session()
        def run(goal,**kw):
            kw['board_ops']['repo_las']({'sokvag':'src/a.py'})
            return {'status':'completed','summary':'Analys.\nÅTGÄRD: VÄNTA\nORSAK: TEKNISK'}
        row,events,_,out=self.run_case(lambda *a:session,run)
        self.assertIn('leveransmålet är inte verifierat',row['result'])
        final=next(d for n,d in events if n=='task_finished')
        self.assertEqual(final['report_status'],'report_finished');self.assertFalse(final['delivery_verified'])
        self.assertIn('TASK REPORT COMPLETED',out)

    def test_incident_data_cannot_route_to_legacy_context_handler(self):
        session=Session()
        goal=GOAL+' '+worker.IDEA_UNDERLAG_MARKER+' '+worker.FORDELNING_UTFALL_MARKER
        row,events,model,_=self.run_case(lambda *a:session,lambda *a,**kw:{'status':'completed','summary':'Analys'},goal)
        self.assertEqual(model.call_count,1)
        self.assertEqual(row['status'],'completed')
        self.assertTrue(row['result'].endswith(u.WAIT))

    def test_safe_runtime_categories_preserve_gateway_fallback_and_retries(self):
        for raw,expected in (
            ('växeln: utredning_modell_otillganglig (saldo_slut); se Växelns logg','utredning_modell_otillganglig (saldo_slut)'),
            ('växeln HTTP 429: leverantor_taktgrans; invänta ordinarie omförsök','HTTP 429'),
            ('växeln HTTP 503 PRIVATE-TEXT','HTTP 503'),
            ('växeln HTTP 409 budget_spärr: PRIVATE-TEXT','budget_spärr'),
            ('växeln HTTP 409 budget_spärr: gemensamt månadstak PRIVATE-TEXT','budget_spärr: gemensamt månadstak'),
            ('PRIVATE-TEXT','utredning_runtime_fel')):
            session=Session()
            def run(*a,**kw):raise RuntimeError(raw)
            row,events,_,_=self.run_case(lambda *a:session,run)
            self.assertIn(expected,row['error'])
            self.assertNotIn('PRIVATE-TEXT',row['error'])

    def test_reads_are_recorded_even_on_agent_exception(self):
        session=Session()
        def run(goal,**kw):
            kw['board_ops']['repo_las']({'sokvag':'src/a.py'});raise RuntimeError('model failed')
        row,events,_,_=self.run_case(lambda *a:session,run)
        self.assertEqual(row['status'],'failed')
        self.assertTrue(any(n=='utredning_evidence' and d['evidence_status']=='ready' for n,d in events))


if __name__=='__main__': unittest.main()
