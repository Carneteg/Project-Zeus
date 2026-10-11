"""Kör produkttesterna för Elprisjämförelse i den vanliga testkörningen."""
import importlib.util
import sys
from pathlib import Path

PRODUCT = Path(__file__).resolve().parents[1] / "products" / "elprisjamforelse"


def load_tests(loader, tests, pattern):
    sys.path.insert(0, str(PRODUCT))
    spec = importlib.util.spec_from_file_location(
        "elpris_product_tests", PRODUCT / "tests" / "test_elpris.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return loader.loadTestsFromModule(module)
