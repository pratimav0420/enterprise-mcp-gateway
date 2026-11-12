"""Notebook 04 support, isolated from the working public-proxy configuration."""

import json
from uuid import uuid4

from azure.ai.projects import AIProjectClient
from azure.ai.projects.models import (
    AgentEndpointConfig, FixedRatioVersionSelectionRule, ProtocolConfiguration,
    ResponsesProtocolConfiguration, VersionSelector,
)

from .agent import definition
from .configuration import Configuration, ROOT
from .mcp_checks import gateway_token, rpc, rpc_result


class NativeMcpConfiguration(Configuration):
    @classmethod
    def load_native(cls) -> "NativeMcpConfiguration":
        public = Configuration.load_public()
        values = json.loads((ROOT / ".local" / "native-mcp.json").read_text(encoding="utf-8-sig"))
        if not isinstance(values, dict) or not all(isinstance(value, str) for value in values.values()):
            raise ValueError("Expected a string-valued native MCP context.")
        for key in ("AZURE_SUBSCRIPTION_ID", "AZURE_RESOURCE_GROUP", "AZURE_TENANT_ID",
                    "APIM_NAME", "GATEWAY_RESOURCE_URI", "FOUNDRY_ACCOUNT_NAME",
                    "FOUNDRY_PROJECT_NAME", "FOUNDRY_PROJECT_PRINCIPAL_ID"):
            if values.get(key) != public.require(key):
                raise ValueError(f"Native MCP context does not match the existing public project: {key}")
        config = cls(values)
        if config.require("DEMO_READY") != "true" or config.require("NATIVE_API_TYPE") != "mcp":
            raise ValueError("Register-NativeMcp.ps1 must verify native registration first.")
        if config.require("NATIVE_TRANSPORT") != "streamable":
            raise ValueError("Expected native Streamable HTTP registration.")
        config.validate_endpoints()
        expected_connection = f"{public.require('projectId')}/connections/governed-learn-native"
        if config.require("MCP_CONNECTION_ID").lower() != expected_connection.lower():
            raise ValueError("Native connection must belong to this public Foundry project.")
        return config

    def validate_endpoints(self) -> None:
        # Validate all inherited host/project constraints using the unchanged public validator.
        values = dict(self.values, MCP_SERVER_URL=f"https://{self.require('APIM_NAME')}.azure-api.net/mcp/learn-public")
        Configuration(values).validate_endpoints()
        expected = f"https://{self.require('APIM_NAME')}.azure-api.net/mcp/learn-native"
        if self.require("MCP_SERVER_URL") != expected:
            raise ValueError("Refusing credentials to an unexpected native MCP endpoint.")
        if self.require("GATEWAY_API_ID") != "learn-mcp-native":
            raise ValueError("Expected the isolated native API, not an existing proxy.")


def allowed_search(config: NativeMcpConfiguration) -> dict:
    status, headers, body = rpc(config, {
        "jsonrpc": "2.0", "id": 44, "method": "tools/call",
        "params": {"name": "microsoft_docs_search",
                   "arguments": {"query": "Azure API Management inbound private endpoints"}},
    }, token=gateway_token(config))
    if status != 200:
        raise AssertionError(f"Native MCP search returned HTTP {status}.")
    result = rpc_result(body, headers, 44)
    if result.get("isError") or not result.get("content"):
        raise AssertionError("Native MCP search did not return successful content.")
    return {"tool": "microsoft_docs_search", "http_status": status, "is_error": False,
            "content_blocks": len(result["content"]), "endpoint": config.require("MCP_SERVER_URL")}


def native_agent(config: NativeMcpConfiguration) -> dict:
    path = ROOT / ".local" / "native-mcp-agent.json"
    if path.is_file():
        agent = json.loads(path.read_text(encoding="utf-8"))
        if (agent.get("project_endpoint") != config.require("AZURE_AI_PROJECT_ENDPOINT")
                or agent.get("mcp_server_url") != config.require("MCP_SERVER_URL")):
            raise ValueError("Saved native agent belongs to another project or route.")
        return agent
    name = f"gateway-demo-native-{uuid4().hex[:8]}"
    with config.operator_credential() as credential:
        with AIProjectClient(endpoint=config.require("AZURE_AI_PROJECT_ENDPOINT"), credential=credential) as client:
            version = client.agents.create_version(
                agent_name=name, definition=definition(config), metadata={"experiment": "notebook04-native-mcp"}
            )
            client.agents.update_details(
                agent_name=name,
                agent_endpoint=AgentEndpointConfig(
                    version_selector=VersionSelector(version_selection_rules=[
                        FixedRatioVersionSelectionRule(agent_version=version.version, traffic_percentage=100)
                    ]),
                    protocol_configuration=ProtocolConfiguration(responses=ResponsesProtocolConfiguration()),
                ),
            )
    agent = {"name": name, "version": version.version,
             "project_endpoint": config.require("AZURE_AI_PROJECT_ENDPOINT"),
             "mcp_server_url": config.require("MCP_SERVER_URL")}
    # Keep it outside .local/agents so notebook 02's project-based cache cannot adopt it.
    path.write_text(json.dumps(agent, indent=2), encoding="utf-8")
    return agent
