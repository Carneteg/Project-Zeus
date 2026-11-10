"""A waiting build reuses its scope-bound assessment without another paid call."""
import copy
import unittest
from unittest.mock import Mock
from cloud import forbedomning as fb


BED = {'typ': 'kod', 'svarighet': 'lag', 'min_niva': 1, 'tokens_in': 1000,
       'tokens_out': 100, 'minuter': 5, 'risk_tid': 'lag', 'dela': False,
       'motivering': 'Ett avgränsat bygge med ett tydligt krav.', 'delningsforslag': []}
ORDER = {'order_id': 'order-1', 'task_id': 'task-1'}
BINDING = {'order_id': 'order-1', 'task_id': 'task-1', 'order_revision': 'a' * 64}


class Checkpoint(unittest.TestCase):
    def underlag(self):
        return {**BINDING, 'checkpoint': {**BINDING, 'bedomning': copy.deepcopy(BED)}}

    def run_checkpoint(self, underlag, save=None):
        client = Mock()
        db = Mock()
        db.rpc.side_effect = [underlag, save if save is not None else {'bygg': True}]
        result = fb.forbedom(ORDER, None, client, db)
        client.create.assert_not_called()
        self.assertEqual(db.rpc.call_count, 2)
        self.assertEqual(db.rpc.call_args.args[1]['p_bedomning'], {**BED, '_checkpoint_binding': BINDING})
        return result

    def test_repeated_wait_uses_saved_assessment_and_never_model(self):
        self.assertEqual(self.run_checkpoint(self.underlag(), {'bygg': False, 'vanta': True}),
                         {'bygg': False, 'vanta': True})
        self.assertEqual(self.run_checkpoint(self.underlag()), {'bygg': True})

    def test_changed_task_order_scope_or_incomplete_identity_stops_before_paid_call(self):
        for key, value in [('task_id', 'other'), ('order_id', 'other'), ('order_revision', 'b' * 64),
                           ('order_revision', ''), ('order_revision', None)]:
            with self.subTest(key=key, value=value):
                underlag = self.underlag()
                underlag['checkpoint'][key] = value
                db, client = Mock(), Mock()
                db.rpc.return_value = underlag
                with self.assertRaises(fb.CheckpointFel):
                    fb.forbedom(ORDER, None, client, db)
                client.create.assert_not_called()
                self.assertEqual(db.rpc.call_count, 1)

    def test_bad_checkpoint_never_falls_back_to_paid_assessment_or_old_builder(self):
        for checkpoint in ['', [], {}, {**BINDING, 'bedomning': {}}, {**BINDING, 'bedomning': 'bad'}]:
            with self.subTest(checkpoint=checkpoint):
                db, client = Mock(), Mock()
                db.rpc.return_value = {**BINDING, 'checkpoint': checkpoint}
                with self.assertRaises(fb.CheckpointFel):
                    fb.forbedom(ORDER, None, client, db)
                client.create.assert_not_called()
                self.assertEqual(db.rpc.call_count, 1)

    def test_server_rejects_late_scope_change_without_new_paid_call(self):
        db, client = Mock(), Mock()
        db.rpc.side_effect = [self.underlag(), RuntimeError('revision changed')]
        with self.assertRaisesRegex(fb.CheckpointFel, 'checkpoint_save_rejected'):
            fb.forbedom(ORDER, None, client, db)
        client.create.assert_not_called()

    def test_missing_resume_ack_never_continues_with_old_model(self):
        for reply in (None, {}, False, {'bygg': 'true'}):
            with self.subTest(reply=reply):
                db, client = Mock(), Mock()
                db.rpc.side_effect = [self.underlag(), reply]
                with self.assertRaisesRegex(fb.CheckpointFel, 'checkpoint_reply_unverified'):
                    fb.forbedom(ORDER, None, client, db)
                client.create.assert_not_called()

    def test_corrupt_resume_uses_fenced_failure_not_already_parked_signal(self):
        self.assertTrue(issubclass(fb.CheckpointFel, fb.pb.ByggFel))
        self.assertFalse(issubclass(fb.CheckpointFel, fb.UppdragetInteIgang))

    def test_conflicting_order_alias_cannot_resume(self):
        db, client = Mock(), Mock()
        db.rpc.return_value = self.underlag()
        with self.assertRaises(fb.CheckpointFel):
            fb.forbedom({**ORDER, 'id': 'other-order'}, None, client, db)
        client.create.assert_not_called()

    def test_no_checkpoint_keeps_existing_first_assessment(self):
        db, client = Mock(), Mock()
        db.rpc.side_effect = [{'risk': [], 'modeller': []}, {'bygg': True}]
        client.create.return_value = {'content': [{'type': 'text', 'text': __import__('json').dumps(BED)}]}
        from unittest.mock import patch
        with patch.object(fb, 'underlag_md', return_value='bounded test input'):
            self.assertEqual(fb.forbedom(ORDER, None, client, db), {'bygg': True})
        client.create.assert_called_once()
        self.assertNotIn('_checkpoint_binding', db.rpc.call_args.args[1]['p_bedomning'])
