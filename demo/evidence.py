from datetime import datetime, timedelta, timezone
import time
from ipaddress import ip_address, ip_network

from azure.monitor.query import LogsQueryClient, LogsQueryStatus

from .configuration import Configuration, ROOT


def query_gateway(config: Configuration, ledger: dict) -> list[dict]:
    start = datetime.fromisoformat(ledger["started"])
    end = datetime.fromisoformat(ledger["finished"])
    query = (ROOT / "queries" / "gateway-flow.kql").read_text(encoding="utf-8")
    with config.operator_credential() as credential:
        with LogsQueryClient(credential) as client:
            result = client.query_workspace(
                config.require("LOG_ANALYTICS_WORKSPACE_ID"), query,
                timespan=(start - timedelta(seconds=2), end + timedelta(seconds=2)),
            )
    if result.status != LogsQueryStatus.SUCCESS:
        raise RuntimeError(f"Telemetry query did not completely succeed: {result.partial_error}")
    return [dict(zip(table.columns, row, strict=True)) for table in result.tables for row in table.rows]


def private_mcp_observed(rows: list[dict]) -> bool:
    successful = {str(row["ApiId"]).rsplit("/", 1)[-1] for row in rows
                  if 200 <= int(row["ResponseCode"]) < 300
                  and ip_address(row["CallerIpAddress"]) in ip_network("10.72.0.0/24")}
    return "learn-mcp" in successful


def wait_for_gateway(config: Configuration, ledger: dict, *, timeout: float = 180, interval: float = 10) -> list[dict]:
    if timeout <= 0 or interval <= 0:
        raise ValueError("Telemetry polling bounds must be positive.")
    deadline = time.monotonic() + timeout
    while True:
        rows = query_gateway(config, ledger)
        if config.values.get("NETWORK_MODE") == "public":
            observed = public_mcp_observed(config, ledger, rows)
        else:
            observed = private_mcp_observed(rows)
        if observed:
            return rows
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("Successful MCP gateway traffic was not observed in the run window. This is NOT a passed flow test.")
        time.sleep(min(interval, remaining))


def public_mcp_observed(config: Configuration, ledger: dict, rows: list[dict]) -> bool:
    if ledger.get("project_endpoint") != config.require("AZURE_AI_PROJECT_ENDPOINT"):
        raise ValueError("Run ledger belongs to a different Foundry project.")
    if ledger.get("mcp_server_url") != config.require("MCP_SERVER_URL"):
        raise ValueError("Run ledger belongs to a different gateway route.")
    if ledger.get("status") != "completed" or not any(
        call["name"] == "microsoft_docs_search" and not call["error"] for call in ledger.get("tools", [])
    ):
        return False
    return any(
        str(row["ApiId"]).rsplit("/", 1)[-1] == config.require("GATEWAY_API_ID")
        and 200 <= int(row["ResponseCode"]) < 300
        and 200 <= int(row["BackendResponseCode"]) < 300
        and gateway_identity_verified(row, config.require("FOUNDRY_PROJECT_PRINCIPAL_ID"))
        for row in rows
    )


def gateway_identity_verified(row: dict, principal_id: str) -> bool:
    import json
    traces = row.get("TraceRecords")
    if isinstance(traces, str):
        traces = json.loads(traces)
    if not isinstance(traces, list):
        return False
    return any(
        trace.get("source") == "enterprise-gateway"
        and trace.get("metadata", {}).get("caller-oid") == principal_id
        and trace.get("metadata", {}).get("route-permission") == "Tools.Invoke"
        for trace in traces if isinstance(trace, dict)
    )


def latest_ledger(config: Configuration | None = None) -> dict:
    import json
    files = sorted((ROOT / ".local" / "runs").glob("*.json"), key=lambda p: p.stat().st_mtime)
    if not files:
        raise FileNotFoundError("Run notebook 02 first; there is no persisted run ledger.")
    candidates = [json.loads(path.read_text(encoding="utf-8")) for path in reversed(files)]
    if config is not None:
        candidates = [entry for entry in candidates
                      if entry.get("project_endpoint") == config.require("AZURE_AI_PROJECT_ENDPOINT")
                      and entry.get("mcp_server_url") == config.require("MCP_SERVER_URL")]
    if not candidates:
        raise FileNotFoundError("Run notebook 02 for this project and route first; no matching ledger exists.")
    ledger = candidates[0]
    if datetime.fromisoformat(ledger["finished"]) > datetime.now(timezone.utc):
        raise ValueError("Run ledger timestamp is in the future.")
    return ledger
