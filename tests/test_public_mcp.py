import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from xml.etree import ElementTree

from demo.configuration import Configuration, ROOT, WindowsCliCredential, command
from demo.evidence import public_mcp_observed
from demo.mcp_checks import gateway_token, handshake, rpc_result


def public_configuration():
    return Configuration({
        "NETWORK_MODE": "public", "DEMO_READY": "true", "AZURE_ENV_NAME": "test-public",
        "AZURE_TENANT_ID": "tenant", "AZURE_SUBSCRIPTION_ID": "sub", "AZURE_RESOURCE_GROUP": "rg",
        "FOUNDRY_ACCOUNT_NAME": "ai-public", "FOUNDRY_PROJECT_NAME": "public-demo", "APIM_NAME": "apim-test",
        "AZURE_AI_PROJECT_ENDPOINT": "https://ai-public.services.ai.azure.com/api/projects/public-demo",
        "APIM_GATEWAY_URL": "https://apim-test.azure-api.net",
        "MCP_SERVER_URL": "https://apim-test.azure-api.net/mcp/learn-public",
        "MCP_CONNECTION_ID": "/subscriptions/sub/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/ai-public/projects/public-demo/connections/governed-learn-public",
        "GATEWAY_API_ID": "learn-mcp-public", "ALLOWED_TOOLS": "microsoft_docs_search",
        "FOUNDRY_PROJECT_PRINCIPAL_ID": "project-principal",
    })


def result(request_id, value):
    return 200, {"Content-Type": "application/json"}, json.dumps(
        {"jsonrpc": "2.0", "id": request_id, "result": value}
    ).encode()


class PublicConfigurationTests(unittest.TestCase):
    @patch("demo.configuration.shutil.which", return_value=r"C:\Azure\wbin\az.cmd")
    @patch("demo.configuration._windows_cli_python", return_value=Path(r"C:\Azure\python.exe"))
    @patch("demo.configuration.subprocess.run")
    def test_msi_uses_its_own_python_and_installer_environment(self, run, cli_python, which):
        run.return_value.returncode = 0
        run.return_value.stdout = "user"
        self.assertEqual(command(["az", "account", "show"]), "user")
        self.assertEqual(run.call_args.args[0], [str(cli_python.return_value), "-IBm", "azure.cli", "account", "show"])
        self.assertEqual(run.call_args.kwargs["env"]["AZ_INSTALLER"], "MSI")
        self.assertEqual(run.call_args.kwargs["timeout"], 120)

    @patch("demo.configuration.command", return_value='{"accessToken":"fake","expires_on":1900000000}')
    def test_windows_credential_uses_expected_resource_and_tenant(self, cmd):
        with WindowsCliCredential("tenant") as credential:
            token = credential.get_token("https://api.loganalytics.io/.default")
        self.assertEqual(token.expires_on, 1900000000)
        cmd.assert_called_once_with(["az", "account", "get-access-token", "--resource", "https://api.loganalytics.io",
                                     "--tenant", "tenant", "--output", "json", "--only-show-errors"])

    def test_windows_credential_rejects_cross_tenant_and_claims(self):
        credential = WindowsCliCredential("tenant")
        with self.assertRaisesRegex(ValueError, "Cross-tenant"):
            credential.get_token("api://gateway/.default", tenant_id="other")
        with self.assertRaisesRegex(ValueError, "claims/CAE"):
            credential.get_token("api://gateway/.default", claims="challenge")

    def test_explicit_public_route_is_valid(self):
        public_configuration().validate_endpoints()

    def test_public_context_cannot_forward_to_private_route(self):
        config = Configuration(dict(public_configuration().values, MCP_SERVER_URL="https://apim-test.azure-api.net/mcp/learn"))
        with self.assertRaises(ValueError):
            config.validate_endpoints()

    @patch("demo.configuration.Configuration.validate_operator_session")
    @patch("pathlib.Path.read_text")
    def test_public_context_rejects_foreign_project_connection(self, read, operator):
        read.return_value = json.dumps(dict(public_configuration().values, MCP_CONNECTION_ID="/connections/foreign"))
        with self.assertRaisesRegex(ValueError, "not owned"):
            Configuration.load_public()
        operator.assert_not_called()

    @patch("demo.configuration.Configuration.validate_operator_session")
    @patch("pathlib.Path.read_text")
    def test_public_context_loads_without_azd_fallback(self, read, operator):
        read.return_value = json.dumps(public_configuration().values)
        with patch("demo.configuration.command") as cmd:
            config = Configuration.load_public()
        cmd.assert_not_called()
        self.assertEqual(config.require("NETWORK_MODE"), "public")
        operator.assert_called_once()

    def test_public_notebooks_cannot_mutate_original_gateway(self):
        with self.assertRaisesRegex(ValueError, "separate deployment terminal"):
            public_configuration().configure_gateway(apply=True)


class HandshakeTests(unittest.TestCase):
    @patch("demo.configuration.Configuration.operator_credential")
    def test_gateway_credential_requests_resource_default_not_delegated_scope_as_resource(self, credential):
        config = Configuration(dict(public_configuration().values, GATEWAY_RESOURCE_URI="api://gateway"))
        token = credential.return_value.__enter__.return_value.get_token
        token.return_value.token = "not-a-real-token"
        self.assertEqual(gateway_token(config), "not-a-real-token")
        token.assert_called_once_with("api://gateway/.default")

    def test_sse_result_and_matching_request(self):
        data = b'event: message\r\ndata: {"jsonrpc":"2.0","id":10,"result":{"ok":true}}\r\n\r\n'
        self.assertEqual(rpc_result(data, {"content-type": "text/event-stream"}, 10), {"ok": True})

    def test_http_success_without_rpc_result_is_not_handshake(self):
        for data in (b'{"jsonrpc":"2.0","id":99,"result":{}}',
                     b'{"jsonrpc":"2.0","id":10,"error":{"code":-32000}}'):
            with self.assertRaises(ValueError):
                rpc_result(data, {}, 10)

    @patch("demo.mcp_checks.gateway_token", return_value="never-persist-this")
    @patch("demo.mcp_checks.rpc")
    def test_complete_handshake_propagates_session_and_version(self, rpc, token):
        init = result(10, {"protocolVersion": "2025-06-18", "serverInfo": {"name": "test", "version": "1"},
                           "capabilities": {"tools": {}}})
        init[1]["Mcp-Session-Id"] = "never-persist-session"
        rpc.side_effect = [
            init, (202, {}, b""),
            result(20, {"tools": [{"name": "microsoft_docs_search"}], "nextCursor": "next"}),
            result(21, {"tools": [{"name": "microsoft_docs_fetch"}]}),
        ]
        with tempfile.TemporaryDirectory() as directory, patch("demo.configuration.ROOT", Path(directory)):
            summary = handshake(public_configuration())
            persisted = next((Path(directory) / ".local" / "handshakes").glob("*.json")).read_text()
        self.assertEqual(summary["tools_list"], "passed")
        self.assertNotIn("never-persist", persisted)
        self.assertEqual(rpc.call_args_list[1].kwargs["session_id"], "never-persist-session")
        self.assertEqual(rpc.call_args_list[3].args[1]["params"], {"cursor": "next"})

    @patch("demo.mcp_checks.gateway_token", return_value="test")
    @patch("demo.mcp_checks.rpc")
    def test_wrong_notification_status_fails(self, rpc, token):
        rpc.side_effect = [
            result(10, {"protocolVersion": "2025-06-18", "serverInfo": {}, "capabilities": {"tools": {}}}),
            (200, {}, b""),
        ]
        with self.assertRaisesRegex(AssertionError, "202"):
            handshake(public_configuration())


class PublicEvidenceTests(unittest.TestCase):
    def ledger(self):
        config = public_configuration()
        return {
            "project_endpoint": config.require("AZURE_AI_PROJECT_ENDPOINT"),
            "mcp_server_url": config.require("MCP_SERVER_URL"), "status": "completed",
            "tools": [{"name": "microsoft_docs_search", "error": None}],
        }

    def test_successful_public_route_requires_backend_and_tool_success(self):
        rows = [{"ApiId": "learn-mcp-public", "ResponseCode": 200, "BackendResponseCode": 200,
                 "TraceRecords": json.dumps([{"source": "enterprise-gateway",
                     "metadata": {"caller-oid": "project-principal", "route-permission": "Tools.Invoke"}}])}]
        self.assertTrue(public_mcp_observed(public_configuration(), self.ledger(), rows))
        rows[0]["BackendResponseCode"] = 403
        self.assertFalse(public_mcp_observed(public_configuration(), self.ledger(), rows))

    def test_operator_or_missing_identity_trace_cannot_pass_as_agent(self):
        rows = [{"ApiId": "learn-mcp-public", "ResponseCode": 200, "BackendResponseCode": 200}]
        self.assertFalse(public_mcp_observed(public_configuration(), self.ledger(), rows))
        rows[0]["TraceRecords"] = [{"source": "enterprise-gateway",
                                  "metadata": {"caller-oid": "operator", "route-permission": "Tools.Invoke"}}]
        self.assertFalse(public_mcp_observed(public_configuration(), self.ledger(), rows))

    def test_empty_logs_or_other_route_do_not_pass(self):
        self.assertFalse(public_mcp_observed(public_configuration(), self.ledger(), []))
        rows = [{"ApiId": "learn-mcp", "ResponseCode": 200, "BackendResponseCode": 200}]
        self.assertFalse(public_mcp_observed(public_configuration(), self.ledger(), rows))

    def test_other_project_rejected(self):
        with self.assertRaisesRegex(ValueError, "different Foundry project"):
            public_mcp_observed(public_configuration(), dict(self.ledger(), project_endpoint="other"), [])


class PublicArtifactTests(unittest.TestCase):
    def test_every_notebook_explicitly_loads_public_profile(self):
        for path in (ROOT / "notebooks").glob("*.ipynb"):
            notebook = json.loads(path.read_text())
            source = "\n".join("".join(cell["source"]) for cell in notebook["cells"])
            self.assertIn("Configuration.load_public()", source)
            self.assertNotIn("Configuration.load()", source)
            self.assertNotIn("configure_gateway(apply=True", source)

    def test_public_route_reuses_enforcement_without_mutating_global_policy(self):
        template = (ROOT / "infra" / "public-gateway.bicep").read_text()
        self.assertNotIn("Microsoft.ApiManagement/service/policies@", template)
        self.assertIn("name: 'learn-mcp-public'", template)
        self.assertIn("path: 'mcp/learn-public'", template)
        self.assertIn("loadTextContent('policies/mcp.xml')", template)
        self.assertIn("loadTextContent('policies/authentication.xml')", template)
        auth = ElementTree.parse(ROOT / "infra" / "policies" / "authentication.xml")
        self.assertIsNotNone(auth.find("validate-azure-ad-token/required-claims/claim"))
        self.assertIsNotNone(auth.find("ip-filter"))


if __name__ == "__main__":
    unittest.main()
