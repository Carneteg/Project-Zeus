"""Pure agent delegation validation, before database-side atomic checks."""
from dataclasses import dataclass
from decimal import Decimal
from enum import Enum

class LearningMode(str, Enum):
    SIMULATION = "simulation"
    SHADOW = "shadow"
    EXPERIMENT = "experiment"
    PRODUCTION = "production"

@dataclass(frozen=True)
class Scope:
    project: str
    mandate_version: str
    capabilities: frozenset[str]
    available_sek: Decimal
    stopped: bool = False

@dataclass(frozen=True)
class Assignment:
    project: str
    mandate_version: str
    capabilities: frozenset[str]
    reserve_sek: Decimal
    mode: LearningMode
    stopped_ancestor: bool = False

EXTERNAL = frozenset({"publicera", "annonser", "utskick", "salja", "kop"})

def validate_assignment(parent: Scope, child: Assignment) -> None:
    """Reject privilege amplification; actual reservation belongs in Supabase."""
    if parent.stopped or child.stopped_ancestor:
        raise ValueError("Stopped mandate")
    if child.project != parent.project or child.mandate_version != parent.mandate_version:
        raise ValueError("Different project or mandate version")
    if not child.capabilities.issubset(parent.capabilities):
        raise ValueError("Capability amplification")
    if not isinstance(child.mode, LearningMode):
        raise ValueError("Unknown learning mode")
    if not child.reserve_sek.is_finite() or not parent.available_sek.is_finite():
        raise ValueError("Invalid budget")
    if not (Decimal("0") <= child.reserve_sek <= parent.available_sek):
        raise ValueError("Budget exceeded")
    if child.mode in (LearningMode.SIMULATION, LearningMode.SHADOW) and child.capabilities & EXTERNAL:
        raise ValueError("External effects prohibited in simulation/shadow")
