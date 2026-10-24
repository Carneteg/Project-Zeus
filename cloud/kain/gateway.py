"""Utgående klient mot kain-gateway (Supabase Edge Function).

Regler: token bara i Authorization-header (aldrig i URL), bara https,
inga retries mot icke-idempotenta anrop utanför claim, alla felmeddelanden
som lämnar funktionen är redigerade, och klienten läser aldrig någon
Supabase-nyckel eller annan hemlighet utöver sin egen bearer-token.
"""

from __future__ import annotations

import json
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from typing import Any

from .redact import redact

TOKEN_FORMAT_PREFIX = "zkain_"
TOKEN_FORMAT_REST = "0123456789abcdef"
CONTRACT_VERSION = 2
TIMEOUT_S = 30


class GatewayError(Exception):
    """Generellt gateway-fel (nätverk, 5xx, oväntat svar). Meddelandet är redigerat."""


class GatewaySparr(Exception):
    """RPC-spärr (409). Meddelandet är redigerat och kommer från kain_spärr."""


class GatewayObehorig(Exception):
    """401: token nekades. Poller ska avbryta — fel konfiguration eller återkallad token."""


@dataclass
class Gateway:
    url: str
    token: str
    instance: str

    def __post_init__(self) -> None:
        if not self.url.startswith("https://"):
            raise GatewayError("gateway-url måste vara https")
        if urllib.parse.urlparse(self.url).query:
            raise GatewayError("gateway-url får inte innehålla frågesträng (token i URL är förbjudet)")
        if not self._token_ok():
            # Medvetet vagt: säg aldrig exakt vad som är fel.
            raise GatewayError("bearer-token har fel format")

    def _token_ok(self) -> bool:
        return (self.token.startswith(TOKEN_FORMAT_PREFIX)
                and len(self.token) == len(TOKEN_FORMAT_PREFIX) + 64
                and all(c in TOKEN_FORMAT_REST for c in self.token[len(TOKEN_FORMAT_PREFIX):]))

    def _post(self, kropp: dict[str, Any]) -> dict[str, Any]:
        kropp = {"contract_version": CONTRACT_VERSION, "instance": self.instance, **kropp}
        data = json.dumps(kropp).encode("utf-8")
        # Token i headern, aldrig i URL:en. urllib lägger inte till query.
        request = urllib.request.Request(
            self.url,
            data=data,
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {self.token}",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=TIMEOUT_S) as svar:
                parsed = json.loads(svar.read().decode("utf-8"))
                if not isinstance(parsed, dict) or parsed.get("contract_version") != CONTRACT_VERSION:
                    raise GatewayError("gateway-svaret har fel kontraktsversion")
                if not isinstance(parsed.get("resultat"), dict):
                    raise GatewayError("gateway-svaret saknar resultat")
                return parsed
        except urllib.error.HTTPError as fel:
            meddelande = f"HTTP {fel.code}"
            try:
                kropp_svar = json.loads(fel.read().decode("utf-8"))
                if isinstance(kropp_svar, dict) and kropp_svar.get("contract_version") == CONTRACT_VERSION:
                    meddelande = str(kropp_svar.get("fel", {}).get("meddelande", meddelande))
            except (ValueError, UnicodeDecodeError):
                pass
            meddelande = redact(meddelande)
            if fel.code == 401:
                raise GatewayObehorig(meddelande) from None
            if fel.code == 409:
                raise GatewaySparr(meddelande) from None
            if fel.code == 413:
                raise GatewaySparr(meddelande) from None
            if fel.code >= 500:
                raise GatewayError(meddelande) from None
            raise GatewayError(f"ogiltigt anrop: {meddelande}") from None
        except OSError as fel:
            # URLError/TimeoutError/ConnectionError ingår i OSError. Aldrig
            # underliggande orsak i meddelandet (kan läcka interna detaljer).
            raise GatewayError(f"nätverksfel mot gateway ({type(fel).__name__})") from None

    def claim(self, lease_seconds: int = 300) -> dict[str, Any] | None:
        svar = self._post({"action": "claim", "lease_seconds": lease_seconds})
        return (svar.get("resultat") or {}).get("job")

    def heartbeat(self, job_id: str, fence: int, lease_seconds: int = 300) -> dict[str, Any]:
        return self._post({"action": "heartbeat", "job_id": job_id, "fence": fence, "lease_seconds": lease_seconds}).get("resultat") or {}

    def kor(self, job_id: str, fence: int) -> dict[str, Any]:
        return self._post({"action": "run", "job_id": job_id, "fence": fence}).get("resultat") or {}

    def complete(self, job_id: str, fence: int, status: str, resultat: dict[str, Any] | None = None,
                 fel: str | None = None, tokens_in: int = 0, tokens_out: int = 0,
                 cost_sek: float | None = None) -> dict[str, Any]:
        kropp: dict[str, Any] = {
            "action": "complete", "job_id": job_id, "fence": fence, "status": status,
            "tokens_in": tokens_in, "tokens_out": tokens_out,
        }
        if cost_sek is not None:
            kropp["cost_sek"] = cost_sek
        if status == "completed":
            kropp["result"] = resultat if resultat is not None else {}
        else:
            kropp["error"] = (fel or "okänt fel")[:2000]
        return self._post(kropp).get("resultat") or {}

    def release(self, job_id: str, fence: int, anledning: str, backoff_seconds: int = 120) -> dict[str, Any]:
        return self._post({
            "action": "release", "job_id": job_id, "fence": fence,
            "reason": anledning[:500], "backoff_seconds": backoff_seconds,
        }).get("resultat") or {}

    def progress(self, job_id: str, fence: int, data: dict[str, Any], cost_sek: float | None = None) -> dict[str, Any]:
        kropp: dict[str, Any] = {"action": "progress", "job_id": job_id, "fence": fence, "data": data}
        if cost_sek is not None:
            kropp["cost_sek"] = cost_sek
        return self._post(kropp).get("resultat") or {}
