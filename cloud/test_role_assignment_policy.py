import unittest
from decimal import Decimal
from cloud.role_assignment_policy import Assignment, LearningMode, Scope, validate_assignment

class PolicyTests(unittest.TestCase):
    def setUp(self):
        self.parent = Scope("p1", "v2", frozenset({"research", "bygge", "publicera"}), Decimal("10"))

    def child(self, **changes):
        values = dict(project="p1", mandate_version="v2", capabilities=frozenset({"research"}),
                      reserve_sek=Decimal("3"), mode=LearningMode.EXPERIMENT)
        values.update(changes)
        return Assignment(**values)

    def test_subset_allowed(self):
        validate_assignment(self.parent, self.child())

    def test_privilege_amplification_denied(self):
        with self.assertRaises(ValueError):
            validate_assignment(self.parent, self.child(capabilities=frozenset({"utskick"})))

    def test_stopped_parent_denied(self):
        with self.assertRaises(ValueError):
            validate_assignment(Scope("p1", "v2", frozenset({"research"}), Decimal("10"), stopped=True), self.child())

    def test_stopped_ancestor_denied(self):
        with self.assertRaises(ValueError):
            validate_assignment(self.parent, self.child(stopped_ancestor=True))

    def test_budget_denied(self):
        for amount in ("11", "-1", "NaN"):
            with self.subTest(amount=amount), self.assertRaises(ValueError):
                validate_assignment(self.parent, self.child(reserve_sek=Decimal(amount)))

    def test_cross_project_denied(self):
        with self.assertRaises(ValueError):
            validate_assignment(self.parent, self.child(project="p2"))

    def test_shadow_cannot_publish(self):
        with self.assertRaises(ValueError):
            validate_assignment(self.parent, self.child(mode=LearningMode.SHADOW, capabilities=frozenset({"publicera"})))

if __name__ == "__main__":
    unittest.main()
