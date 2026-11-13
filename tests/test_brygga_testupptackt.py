"""The cockpit CI entry point must discover every browser journey exactly once."""
import unittest


class BryggaTestupptackt(unittest.TestCase):
    def test_explicit_modules_and_single_ci_entry_have_same_unique_journeys(self):
        # Flatten without executing browsers or sharing loader state between calls.
        def flatten(suite):
            for item in suite:
                if isinstance(item, unittest.TestSuite):
                    yield from flatten(item)
                else:
                    yield item.id()
        together=list(flatten(unittest.TestLoader().loadTestsFromNames(['tests.test_cockpit_live','tests.test_forenklad_brygga'])))
        single=list(flatten(unittest.TestLoader().loadTestsFromName('tests.test_cockpit_live')))
        self.assertEqual(len(together),len(set(together)), 'Browser journeys must not execute twice')
        self.assertEqual(set(together),set(single), 'The existing CI entry must include every journey')
        self.assertTrue(any('.ForenkladBrygga.test_' in name for name in single))
