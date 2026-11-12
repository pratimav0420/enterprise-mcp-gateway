"""Read-only model and gateway evidence for notebooks 05 and 06."""

from datetime import datetime, timedelta, timezone
import json
import re
import time

from azure.monitor.query import LogsQueryClient, LogsQueryStatus
import requests

from .configuration import Configuration, ROOT
from .evidence import public_mcp_observed


def gateway_query(config: Configuration, query: str, *, start: datetime, end: datetime) -> list[dict]:
    if start.tzinfo is None or end.tzinfo is None or start >= end:
        raise ValueError("An ordered timezone-aware telemetry window is required.")
    with config.operator_credential() as credential, LogsQueryClient(credential) as client:
        result = client.query_workspace(
            config.require("LOG_ANALYTICS_WORKSPACE_ID"), query, timespan=(start, end)
        )
    if result.status != LogsQueryStatus.SUCCESS:
        raise RuntimeError(f"Telemetry query did not fully succeed: {result.partial_error}")
    return [dict(zip(table.columns, row, strict=True)) for table in result.tables for row in table.rows]


def route_id(config: Configuration) -> str:
    value = config.require("GATEWAY_API_ID")
    if not re.fullmatch(r"[a-z0-9-]+", value):
        raise ValueError("Unexpected gateway API identifier.")
    return value


def gateway_dashboard(config: Configuration, *, hours: int = 4) -> list[dict]:
    if not 1 <= hours <= 24:
        raise ValueError("Use a dashboard window of 1-24 hours.")
    end = datetime.now(timezone.utc)
    query = """
ApiManagementGatewayLogs
| where ApiId in~ ("learn-mcp-public", "learn-mcp-native", "learn-mcp-validated")
| summarize HttpRequests=count(),
    SuccessfulHttp=countif(ResponseCode between (200 .. 299)),
    Unauthorized401=countif(ResponseCode == 401),
    Forbidden403=countif(ResponseCode == 403),
    Throttled429=countif(ResponseCode == 429),
    BackendErrors=countif(BackendResponseCode >= 400),
    AverageMs=avg(TotalTime), P95Ms=percentile(TotalTime, 95)
    by ApiId
| order by ApiId asc
"""
    return gateway_query(config, query, start=end - timedelta(hours=hours), end=end)


def response_usage(config: Configuration) -> list[dict]:
    summaries = []
    for path in sorted((ROOT / ".local" / "runs").glob("*.json")):
        ledger = json.loads(path.read_text(encoding="utf-8"))
        if ledger.get("project_endpoint") != config.require("AZURE_AI_PROJECT_ENDPOINT"):
            continue
        usage = ledger.get("usage")
        summaries.append({
            "response_id": ledger["response_id"], "route": ledger.get("gateway_api_id"),
            "status": ledger["status"], "started": ledger["started"],
            "duration_seconds": (
                datetime.fromisoformat(ledger["finished"]) - datetime.fromisoformat(ledger["started"])
            ).total_seconds(),
            "input_tokens": usage.get("input_tokens") if usage else None,
            "output_tokens": usage.get("output_tokens") if usage else None,
            "total_tokens": usage.get("total_tokens") if usage else None,
            "successful_search_calls": sum(
                call["name"] == "microsoft_docs_search" and not call["error"]
                for call in ledger.get("tools", [])
            ),
        })
    return summaries


def _arm_get(credential, resource_id: str, suffix: str, params: dict) -> dict:
    token = credential.get_token("https://management.azure.com/.default")
    response = requests.get(
        f"https://management.azure.com{resource_id}/{suffix}",
        params=params, headers={"Authorization": f"Bearer {token.token}"},
        timeout=(10, 60), allow_redirects=False,
    )
    if response.status_code != 200:
        detail = response.json() if "json" in response.headers.get("Content-Type", "") else response.text[:500]
        raise RuntimeError(
            f"Read-only Azure Monitor request failed: HTTP {response.status_code}, {suffix}, "
            f"metric={params.get('metricnames')}: {detail}"
        )
    return response.json()


def model_metrics(config: Configuration, *, hours: int = 4) -> list[dict]:
    if not 1 <= hours <= 24:
        raise ValueError("Use a model metrics window of 1-24 hours.")
    resource_id = (
        f"/subscriptions/{config.require('AZURE_SUBSCRIPTION_ID')}"
        f"/resourceGroups/{config.require('AZURE_RESOURCE_GROUP')}"
        f"/providers/Microsoft.CognitiveServices/accounts/{config.require('FOUNDRY_ACCOUNT_NAME')}"
    )
    if resource_id.lower() != config.require("accountId").lower():
        raise ValueError("Model metrics resource ID does not match the public Foundry account.")
    end = datetime.now(timezone.utc)
    window = (
        f"{(end - timedelta(hours=hours)).strftime('%Y-%m-%dT%H:%M:%SZ')}/"
        f"{end.strftime('%Y-%m-%dT%H:%M:%SZ')}"
    )
    candidates = [
        ("Input tokens", ["InputTokens", "ProcessedPromptTokens"], "Total"),
        ("Output tokens", ["OutputTokens", "GeneratedTokens"], "Total"),
        ("Total tokens", ["TotalTokens", "TokenTransaction"], "Total"),
        ("Model requests", ["ModelRequests", "AzureOpenAIRequests"], "Total"),
        ("Time to response", ["TimeToResponse"], "Average"),
        ("Time to last byte", ["TimeToLastByte"], "Average"),
    ]
    summaries = []
    with config.operator_credential() as credential:
        definitions = _arm_get(credential, resource_id, "providers/Microsoft.Insights/metricDefinitions",
                               {"api-version": "2018-01-01"})["value"]
        by_name = {item["name"]["value"]: item for item in definitions}
        deployment = config.require("MODEL_DEPLOYMENT_NAME")
        if not re.fullmatch(r"[a-zA-Z0-9_.-]+", deployment):
            raise ValueError("Unexpected model deployment name.")
        for label, names, aggregation in candidates:
            found = False
            for name in names:
                definition = by_name.get(name)
                if definition is None:
                    continue
                found = True
                dimensions = {item["value"] for item in definition.get("dimensions", [])}
                if "ModelDeploymentName" not in dimensions:
                    summaries.append({"label": label, "metric": name, "state": "no deployment dimension; not queried"})
                    continue
                params = {
                    "api-version": "2018-01-01", "metricnames": name, "timespan": window,
                    "interval": "PT1M", "aggregation": aggregation,
                    "$filter": f"ModelDeploymentName eq '{deployment}'",
                }
                data = _arm_get(credential, resource_id, "providers/Microsoft.Insights/metrics", params)
                metrics = data["value"]
                points = []
                unit = definition.get("unit")
                for metric in metrics:
                    error = metric.get("errorCode")
                    if error and error != "Success":
                        raise RuntimeError(f"Metric {name} query failed: {error}")
                    unit = metric.get("unit", unit)
                    for series in metric.get("timeseries", []):
                        points.extend(point for point in series.get("data", [])
                                      if point.get(aggregation.lower()) is not None)
                summary = {"label": label, "metric": name, "unit": unit, "deployment": deployment,
                           "window_start": (end - timedelta(hours=hours)).isoformat(),
                           "window_end": end.isoformat(), "nonempty_samples": len(points)}
                if not points:
                    summary["state"] = "no samples; not evidence of zero usage"
                elif aggregation == "Total":
                    summary.update(state="observed", total=sum(p["total"] for p in points))
                else:
                    positive = [point for point in points if point["average"] > 0]
                    summary.update(
                        state="observed" if positive else "only zero-valued latency buckets; no positive latency observation",
                        positive_samples=len(positive),
                        minute_averages=[
                            {"time": p["timeStamp"], "average": p["average"]} for p in positive[-10:]
                        ],
                        note="Last 10 positive minute averages, not a weighted whole-window average. Zero-filled buckets are not proof of zero request latency.",
                    )
                summaries.append(summary)
            if not found:
                summaries.append({"label": label, "state": "metric not exposed by this resource"})
    return summaries


def display_rows(rows: list[dict]) -> None:
    """Render a local table without adding plotting or dataframe dependencies."""
    from html import escape
    from IPython.display import HTML, display
    if not rows:
        print("No rows returned. No observation is claimed.")
        return
    columns = list(dict.fromkeys(key for row in rows for key in row))
    header = "".join(f"<th>{escape(key)}</th>" for key in columns)
    cells = []
    for row in rows:
        values = []
        for key in columns:
            value = row.get(key)
            if isinstance(value, (dict, list)):
                text = json.dumps(value, default=str)
            else:
                text = str(value) if value is not None else "not available"
            values.append(f"<td>{escape(text)}</td>")
        cells.append("<tr>" + "".join(values) + "</tr>")
    display(HTML(
        '<div style="overflow-x:auto"><table style="border-collapse:collapse;text-align:left">'
        f"<thead><tr>{header}</tr></thead><tbody>{''.join(cells)}</tbody></table></div>"
    ))


def native_run_evidence(config: Configuration, ledger: dict, *, timeout: float = 300) -> list[dict]:
    if timeout <= 0:
        raise ValueError("A positive evidence timeout is required.")
    api_id = route_id(config)
    start = datetime.fromisoformat(ledger["started"]) - timedelta(seconds=2)
    end = datetime.fromisoformat(ledger["finished"]) + timedelta(seconds=2)
    query = f"""
ApiManagementGatewayLogs
| where ApiId =~ "{api_id}" or ApiId endswith "/{api_id}"
| project TimeGenerated, ApiId, OperationId, ResponseCode, BackendResponseCode,
    CallerIpAddress, CorrelationId, TraceRecords=column_ifexists("TraceRecords", dynamic(null))
| order by TimeGenerated asc
"""
    deadline = time.monotonic() + timeout
    while True:
        rows = gateway_query(config, query, start=start, end=end)
        if public_mcp_observed(config, ledger, rows):
            return rows
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("No matching successful native route/backend record with project identity was observed.")
        time.sleep(min(10, remaining))
