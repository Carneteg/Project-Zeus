"""Kains gateway-klient (Project Zeus 149).

Endast utgående HTTPS mot Supabase Edge Function kain-gateway. Poller
behöver aldrig Supabase service_role och lagrar bara sin bearer-token i
EnvironmentFile utanför repot (chmod 600, se install.sh).
"""

from .gateway import Gateway, GatewayError, GatewaySparr
from .poller import Poller, PollerConfig, load_config

__all__ = [
    "Gateway",
    "GatewayError",
    "GatewaySparr",
    "Poller",
    "PollerConfig",
    "load_config",
]
