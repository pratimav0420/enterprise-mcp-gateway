import json
from urllib.error import HTTPError
from urllib.request import HTTPRedirectHandler, Request, build_opener
from uuid import uuid4

from .configuration import Configuration


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def gateway_token(config: Configuration) -> str:
    with config.operator_credential() as credential:
        return credential.get_token(f"{config.require('GATEWAY_RESOURCE_URI')}/.default").token


def rpc(config: Configuration, message: dict, *, token: str | None,
        session_id: str | None = None, protocol_version: str = "2025-06-18") -> tuple[int, dict[str, str], bytes]:
    config.validate_endpoints()
    headers = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream",
               "MCP-Protocol-Version": protocol_version}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if session_id:
        headers["Mcp-Session-Id"] = session_id
    request = Request(config.require("MCP_SERVER_URL"), json.dumps(message).encode(), headers, method="POST")
    try:
        with build_opener(NoRedirect()).open(request, timeout=100) as response:
            data = response.read(65_537)
            if len(data) > 65_536:
                raise ValueError("Protocol-check response exceeds the safe display limit.")
            return response.status, dict(response.headers.items()), data
    except HTTPError as error:
        return error.code, dict(error.headers.items()), error.read(65_536)


def rpc_result(body: bytes, headers: dict[str, str], request_id: int) -> dict:
    content_type = next((value for key, value in headers.items() if key.lower() == "content-type"), "")
    text = body.decode("utf-8-sig")
    if "text/event-stream" in content_type.lower():
        messages = []
        for event in text.replace("\r\n", "\n").split("\n\n"):
            data = "\n".join(line[5:].lstrip(" ") for line in event.splitlines() if line.startswith("data:"))
            if data:
                messages.append(json.loads(data))
    else:
        messages = [json.loads(text)]
    matches = [item for item in messages
               if isinstance(item, dict) and item.get("jsonrpc") == "2.0" and item.get("id") == request_id]
    if len(matches) != 1 or "error" in matches[0] or not isinstance(matches[0].get("result"), dict):
        raise ValueError(f"No unique successful JSON-RPC result for request {request_id}.")
    return matches[0]["result"]


def handshake(config: Configuration) -> dict:
    token = gateway_token(config)
    status, headers, body = rpc(config, {
        "jsonrpc": "2.0", "id": 10, "method": "initialize",
        "params": {"protocolVersion": "2025-06-18", "capabilities": {},
                   "clientInfo": {"name": "enterprise-gateway-notebook", "version": "1.0"}},
    }, token=token)
    if status != 200:
        raise AssertionError(f"MCP initialize failed with HTTP {status}; not a passed handshake.")
    result = rpc_result(body, headers, 10)
    version = result.get("protocolVersion")
    if version not in ("2025-06-18", "2025-11-25"):
        raise ValueError(f"Unsupported negotiated MCP version: {version!r}")
    if not isinstance(result.get("serverInfo"), dict) or not isinstance(result.get("capabilities"), dict):
        raise ValueError("MCP initialize result is missing serverInfo or capabilities.")
    if "tools" not in result["capabilities"]:
        raise ValueError("MCP server did not advertise tools capability.")
    session_id = next((value for key, value in headers.items() if key.lower() == "mcp-session-id"), None)
    status, _, _ = rpc(config, {"jsonrpc": "2.0", "method": "notifications/initialized"},
                       token=token, session_id=session_id, protocol_version=version)
    if status != 202:
        raise AssertionError(f"Expected HTTP 202 for initialized notification, got {status}.")
    tools = []
    cursor = None
    seen = set()
    for page in range(10):
        params = {"cursor": cursor} if cursor else {}
        status, headers, body = rpc(config, {
            "jsonrpc": "2.0", "id": 20 + page, "method": "tools/list", "params": params,
        }, token=token, session_id=session_id, protocol_version=version)
        if status != 200:
            raise AssertionError(f"MCP tools/list failed with HTTP {status}.")
        listing = rpc_result(body, headers, 20 + page)
        if not isinstance(listing.get("tools"), list) or not all(
            isinstance(tool, dict) and isinstance(tool.get("name"), str) for tool in listing["tools"]
        ):
            raise ValueError("MCP tools/list did not return valid tool names.")
        tools.extend(tool["name"] for tool in listing["tools"])
        cursor = listing.get("nextCursor")
        if not cursor:
            break
        if not isinstance(cursor, str) or cursor in seen:
            raise ValueError("Invalid or repeated MCP tool-list cursor.")
        seen.add(cursor)
    else:
        raise ValueError("MCP tool discovery exceeded 10 pages.")
    if "microsoft_docs_search" not in tools:
        raise AssertionError("MCP discovery did not expose microsoft_docs_search.")
    summary = {
        "mcp_server_url": config.require("MCP_SERVER_URL"),
        "initialize": "passed", "protocol_version": version, "server": result["serverInfo"],
        "capabilities": sorted(result["capabilities"]),
        "initialized_notification": "accepted (202)", "session_established": session_id is not None,
        "discovered_tools": tools, "gateway_call_allowlist": config.require("ALLOWED_TOOLS").split(","),
        "tools_list": "passed",
        "note": "Discovery is not tool-call authorization. No token or session ID is displayed.",
    }
    from .configuration import ROOT
    directory = ROOT / ".local" / "handshakes"
    directory.mkdir(parents=True, exist_ok=True)
    (directory / f"{uuid4()}.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    return summary


def forbidden_tool(config: Configuration) -> dict:
    status, _, body = rpc(config, {
        "jsonrpc": "2.0", "id": 41, "method": "tools/call",
        "params": {"name": "microsoft_docs_fetch", "arguments": {"url": "https://learn.microsoft.com/azure/api-management/"}},
    }, token=gateway_token(config))
    payload = json.loads(body)
    if status != 403 or payload.get("error", {}).get("code") != -32003 or payload.get("id") != 41:
        raise AssertionError(f"Expected attributable gateway tool denial, got HTTP {status}.")
    return {"test": "forbidden tool direct invocation", "status": status, "passed": True}


def missing_credential(config: Configuration) -> dict:
    status, _, _ = rpc(config, {"jsonrpc": "2.0", "id": 1, "method": "tools/list"}, token=None)
    if status != 401:
        raise AssertionError(f"Expected HTTP 401 from an allowlisted laptop; got {status}. Check IP and policy configuration.")
    return {"test": "missing credential", "status": status, "passed": True}


def throttling(config: Configuration, *, requests: int = 4) -> dict:
    if config.require("MCP_RATE_LIMIT") != "1":
        raise ValueError("Explicitly deploy MCP rate limit 1 before this controlled test.")
    token = gateway_token(config)
    statuses = [
        rpc(config, {"jsonrpc": "2.0", "id": i, "method": "tools/list"}, token=token)[0]
        for i in range(requests)
    ]
    if 429 not in statuses:
        raise AssertionError(f"No throttling observed: {statuses}")
    return {"test": "MCP throttling", "statuses": statuses, "passed": True}
