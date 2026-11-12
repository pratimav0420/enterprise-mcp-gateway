import ast
import json
import unittest
from unittest.mock import patch

from demo.configuration import ROOT
from demo.native_mcp import NativeMcpConfiguration, allowed_search, native_agent


def native_config():
    return NativeMcpConfiguration({
        "NETWORK_MODE": "public", "FOUNDRY_ACCOUNT_NAME": "ai-test", "FOUNDRY_PROJECT_NAME": "public-demo",
        "APIM_NAME": "apim-test", "GATEWAY_API_ID": "learn-mcp-native",
        "AZURE_AI_PROJECT_ENDPOINT": "https://ai-test.services.ai.azure.com/api/projects/public-demo",
        "APIM_GATEWAY_URL": "https://apim-test.azure-api.net",
        "MCP_SERVER_URL": "https://apim-test.azure-api.net/mcp/learn-native",
    })


class NativeMcpTests(unittest.TestCase):
    def test_native_endpoint_is_separate_and_validated(self):
        native_config().validate_endpoints()

    def test_wrong_host_or_old_proxy_rejected(self):
        for url in ("https://attacker.example/mcp", "https://apim-test.azure-api.net/mcp/learn-public"):
            with self.assertRaises(ValueError):
                NativeMcpConfiguration(dict(native_config().values, MCP_SERVER_URL=url)).validate_endpoints()

    @patch("demo.native_mcp.gateway_token", return_value="not-real")
    @patch("demo.native_mcp.rpc")
    def test_search_requires_matching_rpc_success(self, rpc, token):
        rpc.return_value = (200, {}, b'{"jsonrpc":"2.0","id":44,"result":{"content":[{"type":"text","text":"ok"}]}}')
        self.assertEqual(allowed_search(native_config())["content_blocks"], 1)

    @patch("demo.native_mcp.gateway_token", return_value="not-real")
    @patch("demo.native_mcp.rpc")
    def test_backend_tool_error_is_not_a_pass(self, rpc, token):
        rpc.return_value = (200, {}, b'{"jsonrpc":"2.0","id":44,"result":{"isError":true,"content":[]}}')
        with self.assertRaises(AssertionError):
            allowed_search(native_config())

    def test_template_registers_native_type_without_http_operations(self):
        template = (ROOT / "infra" / "native-mcp.bicep").read_text()
        self.assertIn("type: 'mcp'", template)
        self.assertIn("transportType: 'streamable'", template)
        self.assertIn("name: 'learn-mcp-native'", template)
        self.assertIn("name: 'governed-learn-native'", template)
        self.assertNotIn("/operations@", template)
        self.assertNotIn("Microsoft.ApiManagement/service/policies@", template)
        self.assertNotIn("Microsoft.ApiManagement/service/namedValues@", template)

    def test_notebook_is_opt_in_for_billable_agent_and_does_not_apply_infrastructure(self):
        path = ROOT / "notebooks" / "04-native-mcp-registration.ipynb"
        notebook = json.loads(path.read_text())
        for cell in notebook["cells"]:
            if cell["cell_type"] == "code":
                ast.parse("".join(cell["source"]))
                self.assertEqual(cell["outputs"], [])
        source = "\n".join("".join(c["source"]) for c in notebook["cells"] if c["cell_type"] == "code")
        self.assertIn("Configuration.load_public()", source)
        self.assertIn("RUN_NATIVE_AGENT = False", source)
        self.assertNotIn("subprocess", source)
        self.assertNotIn("-Apply", source)

    def test_native_agent_cache_cannot_be_adopted_by_notebook02(self):
        source = (ROOT / "demo" / "native_mcp.py").read_text()
        self.assertIn('ROOT / ".local" / "native-mcp-agent.json"', source)
        self.assertNotIn('ROOT / ".local" / "agents"', source)

    @patch("demo.native_mcp.AIProjectClient")
    @patch("pathlib.Path.is_file", return_value=True)
    @patch("pathlib.Path.read_text")
    def test_saved_agent_from_proxy_cannot_be_reused(self, read, exists, client):
        read.return_value = json.dumps({
            "project_endpoint": native_config().require("AZURE_AI_PROJECT_ENDPOINT"),
            "mcp_server_url": "https://apim-test.azure-api.net/mcp/learn-public",
        })
        with self.assertRaisesRegex(ValueError, "another project or route"):
            native_agent(native_config())
        client.assert_not_called()


if __name__ == "__main__":
    unittest.main()
