"""Minimal MCP client for Zeus (streamable HTTP, stdlib only).

Why hand-rolled: every capability the agent gains must pass through the
safety gate in code. Letting the model's provider run MCP servers on its
side would execute tool calls outside classify_action_v2 and outside the
owner's approval flow — so Zeus speaks the protocol itself, and an MCP
call is just another gated tool call.

Scope (deliberate): remote HTTP servers only, JSON-RPC over POST, with
SSE responses tolerated. No local stdio servers (nothing to install on
the PC), no sampling, no subscriptions. The agent can only name servers
from the owner's registry — never supply a URL.
"""

from __future__ import annotations

import json
import urllib.error
import urllib.request

PROTOCOL_VERSION = "2025-03-26"
TIMEOUT_SECONDS = 45
MAX_READ_BYTES = 2_000_000
MAX_RESULT_CHARS = 40_000


class McpError(Exception):
    pass


def _parse_body(body: str, content_type: str):
    """Return the JSON-RPC message from a plain or SSE response body."""
    if "text/event-stream" in (content_type or ""):
        last = None
        for line in body.splitlines():
            line = line.strip()
            if line.startswith("data:"):
                chunk = line[5:].strip()
                if not chunk:
                    continue
                try:
                    parsed = json.loads(chunk)
                except ValueError:
                    continue
                if isinstance(parsed, dict) and ("result" in parsed or "error" in parsed):
                    last = parsed
        return last
    body = body.strip()
    if not body:
        return None
    try:
        return json.loads(body)
    except ValueError as e:
        raise McpError(f"Server sent unparseable JSON: {e}")


class McpServer:
    """One registered remote server. Lazy init; caches the tool list."""

    def __init__(self, name: str, url: str):
        self.name = name
        self.url = url
        self.session_id = None
        self._initialized = False
        self._tools = None
        self._next_id = 0

    def _rpc(self, method: str, params=None, is_notification: bool = False):
        message = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            message["params"] = params
        if not is_notification:
            self._next_id += 1
            message["id"] = self._next_id
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
        }
        if self.session_id:
            headers["Mcp-Session-Id"] = self.session_id
        if self._initialized:
            headers["MCP-Protocol-Version"] = PROTOCOL_VERSION
        request = urllib.request.Request(
            self.url, data=json.dumps(message).encode("utf-8"),
            headers=headers, method="POST",
        )
        try:
            with urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS) as resp:
                sid = resp.headers.get("Mcp-Session-Id")
                if sid:
                    self.session_id = sid
                body = resp.read(MAX_READ_BYTES).decode("utf-8", "replace")
                content_type = resp.headers.get("Content-Type", "")
        except urllib.error.HTTPError as e:
            detail = ""
            try:
                detail = e.read(500).decode("utf-8", "replace")
            except Exception:
                pass
            raise McpError(f"HTTP {e.code} from {self.name}: {detail[:300]}")
        except urllib.error.URLError as e:
            raise McpError(f"Cannot reach {self.name}: {e.reason}")

        if is_notification:
            return None
        parsed = _parse_body(body, content_type)
        if parsed is None:
            raise McpError(f"{self.name} returned no JSON-RPC response.")
        if "error" in parsed:
            err = parsed["error"] or {}
            raise McpError(
                f"{self.name} error {err.get('code')}: {err.get('message')}"
            )
        return parsed.get("result")

    def ensure_initialized(self):
        if self._initialized:
            return
        self._rpc("initialize", {
            "protocolVersion": PROTOCOL_VERSION,
            "capabilities": {},
            "clientInfo": {"name": "zeus-agent", "version": "1.0"},
        })
        self._initialized = True
        try:
            self._rpc("notifications/initialized", {}, is_notification=True)
        except McpError:
            # Some servers reject the notification; the session still works.
            pass

    def list_tools(self):
        if self._tools is not None:
            return self._tools
        self.ensure_initialized()
        result = self._rpc("tools/list", {}) or {}
        tools = []
        for tool in result.get("tools", []) or []:
            tools.append({
                "name": str(tool.get("name") or ""),
                "description": str(tool.get("description") or "")[:400],
                "input_schema": tool.get("inputSchema") or {},
            })
        self._tools = tools
        return tools

    def call_tool(self, tool_name: str, arguments: dict):
        self.ensure_initialized()
        result = self._rpc("tools/call", {
            "name": tool_name,
            "arguments": arguments or {},
        }) or {}
        parts = []
        for item in result.get("content", []) or []:
            if isinstance(item, dict) and item.get("type") == "text":
                parts.append(str(item.get("text") or ""))
        text = "\n".join(parts).strip()
        truncated = len(text) > MAX_RESULT_CHARS
        return {
            "text": text[:MAX_RESULT_CHARS],
            "truncated": truncated,
            "is_error": bool(result.get("isError")),
        }
