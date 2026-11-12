"""Isolated tool-argument policy tests; never changes the working MCP routes."""

from datetime import datetime, timedelta, timezone
import json
import time

from .configuration import ROOT
from .mcp_checks import gateway_token, rpc, rpc_result
from .native_mcp import NativeMcpConfiguration
from .observability_demo import gateway_query


class ValidatedMcpConfiguration(NativeMcpConfiguration):
    @classmethod
    def load_validated(cls) -> "ValidatedMcpConfiguration":
        native = NativeMcpConfiguration.load_native()
        values = json.loads((ROOT / ".local" / "validated-mcp.json").read_text(encoding="utf-8-sig"))
        if not isinstance(values, dict) or not all(isinstance(value, str) for value in values.values()):
            raise ValueError("Expected a string-valued validated MCP context.")
        for key in ("AZURE_TENANT_ID", "AZURE_SUBSCRIPTION_ID", "AZURE_RESOURCE_GROUP",
                    "APIM_NAME", "GATEWAY_RESOURCE_URI", "FOUNDRY_PROJECT_PRINCIPAL_ID"):
            if values.get(key) != native.require(key):
                raise ValueError(f"Validated MCP context differs from the native project: {key}")
        config = cls(values)
        if config.require("DEMO_READY") != "true" or config.require("NATIVE_API_TYPE") != "mcp":
            raise ValueError("Run Register-ValidatedMcp.ps1 in the deployment terminal first.")
        config.validate_endpoints()
        return config

    def validate_endpoints(self) -> None:
        values = dict(self.values, GATEWAY_API_ID="learn-mcp-native",
                      MCP_SERVER_URL=f"https://{self.require('APIM_NAME')}.azure-api.net/mcp/learn-native")
        NativeMcpConfiguration(values).validate_endpoints()
        expected = f"https://{self.require('APIM_NAME')}.azure-api.net/mcp/learn-validated"
        if self.require("MCP_SERVER_URL") != expected or self.require("GATEWAY_API_ID") != "learn-mcp-validated":
            raise ValueError("Refusing to send validation probes to another MCP endpoint.")


def argument_cases() -> list[tuple[str, object, str | None]]:
    return [
        ("valid search", {"query": "Azure API Management private endpoints"}, None),
        ("exactly 500 ASCII characters", {"query": "a" * 500}, None),
        ("501 ASCII characters", {"query": "a" * 501}, "at most 500"),
        ("empty string", {"query": ""}, "must not be empty"),
        ("whitespace", {"query": " \t\n"}, "must not be empty"),
        ("missing query", {}, "must be a string"),
        ("numeric query", {"query": 123}, "must be a string"),
        ("array query", {"query": ["private endpoints"]}, "must be a string"),
        ("arguments is not an object", [], "must be an object"),
    ]


def check_arguments(config: ValidatedMcpConfiguration) -> dict:
    config.validate_endpoints()
    token = gateway_token(config)
    started = datetime.now(timezone.utc)
    rows = []
    for request_id, (label, arguments, expected_error) in enumerate(argument_cases(), start=700):
        status, headers, body = rpc(config, {
            "jsonrpc": "2.0", "id": request_id, "method": "tools/call",
            "params": {"name": "microsoft_docs_search", "arguments": arguments},
        }, token=token)
        if expected_error is None:
            if status != 200:
                raise AssertionError(f"Valid case {label!r} returned HTTP {status}.")
            result = rpc_result(body, headers, request_id)
            if result.get("isError") or not result.get("content"):
                raise AssertionError(f"Valid case {label!r} did not return successful tool content.")
            reason = "accepted"
        else:
            payload = json.loads(body)
            error = payload.get("error", {})
            if (status != 400 or payload.get("jsonrpc") != "2.0" or payload.get("id") != request_id
                    or error.get("code") != -32602
                    or error.get("data", {}).get("source") != "apim-tool-argument-policy"
                    or expected_error not in error.get("message", "")):
                raise AssertionError(f"Case {label!r} did not receive the attributable gateway argument denial (HTTP {status}).")
            reason = error["message"]
        rows.append({"case": label, "rpc_id": request_id, "status": status, "reason": reason, "passed": True})
    result = {"started": started.isoformat(), "finished": datetime.now(timezone.utc).isoformat(),
              "mcp_server_url": config.require("MCP_SERVER_URL"), "cases": rows}
    (ROOT / ".local" / "argument-validation-result.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    return result


def argument_denials_observed(rows: list[dict], expected_ids: set[str]) -> bool:
    seen = set()
    for row in rows:
        if (row["ResponseCode"] != 400 or row.get("BackendResponseCode") not in (None, 0)
                or str(row["ApiId"]).rsplit("/", 1)[-1] != "learn-mcp-validated"):
            continue
        traces = row.get("TraceRecords")
        if isinstance(traces, str):
            traces = json.loads(traces)
        if not isinstance(traces, list):
            continue
        for trace in traces:
            if isinstance(trace, dict) and trace.get("source") == "enterprise-argument-policy":
                seen.add(str(trace.get("metadata", {}).get("rpc-id")))
    return bool(expected_ids) and expected_ids.issubset(seen)


def wait_for_argument_denials(config: ValidatedMcpConfiguration, result: dict, *, timeout: float = 300) -> list[dict]:
    if result["mcp_server_url"] != config.require("MCP_SERVER_URL") or timeout <= 0:
        raise ValueError("Expected this validation route and a positive timeout.")
    expected_ids = {str(case["rpc_id"]) for case in result["cases"] if case["status"] == 400}
    start = datetime.fromisoformat(result["started"]) - timedelta(seconds=2)
    end = datetime.fromisoformat(result["finished"]) + timedelta(seconds=2)
    query = """
ApiManagementGatewayLogs
| where ApiId =~ "learn-mcp-validated" or ApiId endswith "/learn-mcp-validated"
| project TimeGenerated, ApiId, ResponseCode, BackendResponseCode, CorrelationId,
    TraceRecords=column_ifexists("TraceRecords", dynamic(null))
"""
    deadline = time.monotonic() + timeout
    while True:
        rows = gateway_query(config, query, start=start, end=end)
        if argument_denials_observed(rows, expected_ids):
            return rows
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("Not all argument rejection IDs were observed with no backend response. No bypass-prevention pass claimed.")
        time.sleep(min(10, remaining))
