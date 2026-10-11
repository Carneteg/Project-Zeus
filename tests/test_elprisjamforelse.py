"""Kör produkttesterna för Elprisjämförelse i den vanliga testkörningen."""
import importlib.util
import sys
import unittest
from pathlib import Path

PRODUCT = Path(__file__).resolve().parents[1] / "products" / "elprisjamforelse"


def load_tests(loader, tests, pattern):
    sys.path.insert(0, str(PRODUCT))
    suite = unittest.TestSuite()
    for path in sorted((PRODUCT / "tests").glob("test_*.py")):
        spec = importlib.util.spec_from_file_location(f"elpris_{path.stem}", path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        suite.addTests(loader.loadTestsFromModule(module))
    return suite
