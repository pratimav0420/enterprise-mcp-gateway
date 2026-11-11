import ast
import json
import unittest
from unittest.mock import patch
from xml.etree import ElementTree

from demo.agent import definition
from demo.configuration import Configuration, ROOT, command
from demo.evidence import private_mcp_observed, wait_for_gateway
from demo.mcp_checks import NoRedirect, forbidden_tool, missing_credential


def configuration() -> Configuration:
    return Configuration({
        "AZURE_AI_PROJECT_ENDPOINT": "https://ai-test.services.ai.azure.com/api/projects/enterprise-demo",
        "FOUNDRY_ACCOUNT_NAME": "ai-test", "FOUNDRY_PROJECT_NAME": "enterprise-demo", "APIM_NAME": "apim-test",
        "APIM_GATEWAY_URL": "https://apim-test.azure-api.net",
        "MCP_SERVER_URL": "https://apim-test.azure-api.net/mcp/learn",
        "MCP_CONNECTION_ID": "/subscriptions/test/connections/governed-learn",
        "MODEL_DEPLOYMENT_NAME": "test-deployment",
        "AZURE_TENANT_ID": "test-tenant",
    })


class ConfigurationTests(unittest.TestCase):
    @patch("demo.configuration.shutil.which", return_value=r"C:\Azure CLI\az.CMD")
    @patch("demo.configuration.subprocess.run")
    @patch("demo.configuration._windows_cli_python", return_value=None)
    def test_command_resolves_windows_cli_launcher(self, cli_python, run, which):
        run.return_value.returncode = 0
        run.return_value.stdout = "user"
        self.assertEqual(command(["az", "account", "show"]), "user")
        which.assert_called_once_with("az")
        run.assert_called_once_with(
            [r"C:\Azure CLI\az.CMD", "account", "show"],
            cwd=ROOT, text=True, capture_output=True, check=False, env=None, timeout=120,
        )

    @patch("demo.configuration.shutil.which", return_value=None)
    def test_command_reports_missing_cli(self, which):
        with self.assertRaisesRegex(FileNotFoundError, "az was not found on PATH"):
            command(["az", "account", "show"])

    def test_endpoints_match_deployed_resources(self):
        configuration().validate_endpoints()

    def test_refuses_credential_forwarding_to_another_host(self):
        values = dict(configuration().values, MCP_SERVER_URL="https://attacker.example/mcp")
        with self.assertRaises(ValueError):
            Configuration(values).validate_endpoints()

    def test_missing_output_fails(self):
        with self.assertRaisesRegex(ValueError, "Missing"):
            Configuration({}).require("APIM_NAME")

    def test_bad_limit_does_not_run_a_command(self):
        with patch("demo.configuration.command") as cmd:
            with self.assertRaises(ValueError):
                configuration().configure_gateway(rate_limit=0)
            cmd.assert_not_called()

    def test_supported_sdk_definition_serializes(self):
        data = definition(configuration()).as_dict()
        self.assertEqual(data["model"], "test-deployment")
        self.assertEqual(data["tools"][0]["project_connection_id"], configuration().require("MCP_CONNECTION_ID"))
        self.assertEqual(data["tools"][0]["allowed_tools"], ["microsoft_docs_search"])
        self.assertNotIn("authorization", data["tools"][0])

    @patch("demo.configuration.command")
    def test_operator_session_rejects_deployment_sp(self, cmd):
        cmd.return_value = json.dumps({"tenantId": "test-tenant", "user": {"type": "servicePrincipal"}})
        with self.assertRaisesRegex(ValueError, "human operator"):
            configuration().operator_credential()

    @patch("demo.configuration.command")
    def test_operator_session_rejects_wrong_tenant(self, cmd):
        cmd.return_value = json.dumps({"tenantId": "another-tenant", "user": {"type": "user"}})
        with self.assertRaisesRegex(ValueError, "different tenant"):
            configuration().operator_credential()

    @patch("demo.configuration.AzureCliCredential")
    @patch("demo.configuration.command")
    @patch("demo.configuration._windows_cli_python", return_value=None)
    def test_operator_session_uses_explicit_human_tenant(self, cli_python, cmd, credential):
        cmd.return_value = json.dumps({"tenantId": "test-tenant", "user": {"type": "user"}})
        self.assertIs(configuration().operator_credential(), credential.return_value)
        credential.assert_called_once_with(tenant_id="test-tenant", process_timeout=60)

    @patch("demo.configuration.command")
    def test_operator_lookup_errors_propagate(self, cmd):
        cmd.side_effect = RuntimeError("CLI lookup failed")
        with self.assertRaisesRegex(RuntimeError, "CLI lookup failed"):
            configuration().operator_credential()

    @patch("demo.configuration.command")
    def test_sp_policy_mutation_never_uses_notebook_credentials(self, cmd):
        config = Configuration(dict(configuration().values, DEPLOYMENT_AUTH_MODE="servicePrincipal"))
        with self.assertRaisesRegex(ValueError, "separate SP deployment terminal"):
            config.configure_gateway(apply=True)
        cmd.assert_not_called()

    @patch("demo.configuration.command", return_value="preview")
    def test_sp_environment_still_allows_notebook_policy_preview(self, cmd):
        config = Configuration(dict(configuration().values, DEPLOYMENT_AUTH_MODE="servicePrincipal"))
        self.assertEqual(config.configure_gateway(), "preview")
        self.assertNotIn("-Apply", cmd.call_args.args[0])

    @patch("demo.configuration.command")
    def test_status_works_before_provisioning_without_exposing_credentials(self, cmd):
        cmd.return_value = json.dumps({
            "AZURE_ENV_NAME": "test", "DEPLOYMENT_AUTH_MODE": "servicePrincipal",
            "DEMO_READY": "false", "DEPLOYER_CLIENT_ID": "private-client",
            "CLIENT_SECRET": "never-display-this", "OPERATOR_PUBLIC_IP": "private-ip",
        })
        status = Configuration.deployment_status()
        self.assertEqual(status["Deployment completion flag"], "false")
        self.assertEqual(status["Deployment SP client ID configured"], "yes")
        for sensitive in ("private-client", "never-display-this", "private-ip"):
            self.assertNotIn(sensitive, json.dumps(status))
        cmd.assert_called_once_with(["azd", "env", "get-values", "--output", "json"])

    @patch("demo.configuration.command")
    def test_status_retains_legacy_mode_and_reports_unconfigured_values(self, cmd):
        cmd.return_value = json.dumps({"AZURE_ENV_NAME": "test"})
        status = Configuration.deployment_status()
        self.assertEqual(status["Deployment identity mode"], "user")
        self.assertEqual(status["Deployment completion flag"], "NOT SET")
        self.assertEqual(status["Deployment SP client ID configured"], "no")

    @patch("demo.configuration.command", return_value='{"AZURE_ENV_NAME": 7}')
    def test_status_rejects_malformed_environment_values(self, cmd):
        with self.assertRaisesRegex(ValueError, "JSON object of string"):
            Configuration.deployment_status()

    @patch("demo.configuration.command", side_effect=RuntimeError("azd lookup failed"))
    def test_status_lookup_errors_are_not_success_shaped(self, cmd):
        with self.assertRaisesRegex(RuntimeError, "azd lookup failed"):
            Configuration.deployment_status()

    @patch("demo.configuration.command")
    def test_status_rejects_unknown_mode(self, cmd):
        cmd.return_value = json.dumps({"AZURE_ENV_NAME": "test", "DEPLOYMENT_AUTH_MODE": "typo"})
        with self.assertRaisesRegex(ValueError, "must be user or servicePrincipal"):
            Configuration.deployment_status()

    @patch("demo.configuration.command")
    def test_ready_flag_does_not_claim_live_evidence(self, cmd):
        cmd.return_value = json.dumps({"AZURE_ENV_NAME": "test", "DEMO_READY": "true"})
        status = Configuration.deployment_status()
        self.assertEqual(status["Deployment completion flag"], "true")
        self.assertIn("NOT VALIDATED", status["Deployer authentication / Graph grants"])
        self.assertIn("NOT RUN", status["Live agent / private MCP evidence"])


class EvidenceTests(unittest.TestCase):
    def test_successful_private_mcp_route_required(self):
        rows = [{"ApiId": name, "ResponseCode": 200, "CallerIpAddress": "10.72.0.8"}
                for name in ("model", "learn-mcp")]
        self.assertTrue(private_mcp_observed(rows))
        self.assertFalse(private_mcp_observed(rows[:1]))
        self.assertTrue(private_mcp_observed(rows[1:]))
        rows[1]["ResponseCode"] = 403
        self.assertFalse(private_mcp_observed(rows))

    def test_operator_traffic_does_not_prove_agent_path(self):
        rows = [{"ApiId": name, "ResponseCode": 200, "CallerIpAddress": "8.8.8.8"}
                for name in ("model", "learn-mcp")]
        self.assertFalse(private_mcp_observed(rows))

    def test_empty_telemetry_never_passes(self):
        with patch("demo.evidence.query_gateway", return_value=[]), \
             patch("demo.evidence.time.monotonic", side_effect=[0, 2]):
            with self.assertRaises(TimeoutError):
                wait_for_gateway(configuration(), {}, timeout=1)

    def test_query_errors_propagate(self):
        with patch("demo.evidence.query_gateway", side_effect=RuntimeError("query failed")):
            with self.assertRaisesRegex(RuntimeError, "query failed"):
                wait_for_gateway(configuration(), {})


class ProtocolTests(unittest.TestCase):
    @patch("demo.mcp_checks.gateway_token", return_value="not-a-real-token")
    @patch("demo.mcp_checks.rpc", return_value=(403, {}, b'{"jsonrpc":"2.0","id":41,"error":{"code":-32003}}'))
    def test_direct_denial_requires_gateway_error_and_matching_id(self, rpc, token):
        self.assertTrue(forbidden_tool(configuration())["passed"])

    @patch("demo.mcp_checks.gateway_token", return_value="not-a-real-token")
    @patch("demo.mcp_checks.rpc", return_value=(403, {}, b'{"id":99,"error":{"code":-32003}}'))
    def test_unrelated_error_is_not_a_pass(self, rpc, token):
        with self.assertRaises(AssertionError):
            forbidden_tool(configuration())

    @patch("demo.mcp_checks.rpc", return_value=(403, {}, b""))
    def test_ip_denial_is_not_an_authentication_pass(self, rpc):
        with self.assertRaises(AssertionError):
            missing_credential(configuration())

    def test_redirects_cannot_forward_gateway_credentials(self):
        self.assertIsNone(NoRedirect().redirect_request(None, None, 302, "", {}, "https://external.example"))


class ArtifactTests(unittest.TestCase):
    def test_public_baseline_is_separate_and_has_no_private_dependencies(self):
        template = (ROOT / "infra" / "public-foundry.bicep").read_text()
        self.assertIn("publicNetworkAccess: 'Enabled'", template)
        self.assertIn("defaultAction: 'Allow'", template)
        self.assertIn("disableLocalAuth: true", template)
        self.assertIn("dependsOn: [model]", template)
        for excluded in ("networkInjections:", "privateEndpoints", "capabilityHosts",
                         "Microsoft.Storage/", "Microsoft.Search/", "Microsoft.DocumentDB/"):
            self.assertNotIn(excluded, template)
        probe = (ROOT / "scripts" / "Test-PublicFoundry.py").read_text()
        ast.parse(probe)
        self.assertLess(probe.index("client.agents.list()"), probe.index("inference.responses.create"))
        self.assertIn("config.operator_credential()", probe)
        setup = (ROOT / "scripts" / "New-PublicFoundry.ps1").read_text()
        self.assertIn("53ca6127-db72-4b80-b1b0-d745d6d5456d", setup)
        self.assertNotIn("operatorRoleId = @{ value = Assert-DemoValue $e 'OPERATOR_ROLE_ID' }", setup)

    def test_notebooks_only_save_safe_status_output_and_have_valid_python(self):
        notebooks = list((ROOT / "notebooks").glob("*.ipynb"))
        self.assertEqual(len(notebooks), 3)
        for path in notebooks:
            notebook = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(notebook["nbformat"], 4)
            for cell in notebook["cells"]:
                if cell["cell_type"] == "code":
                    if path.name == "01-configure-gateway.ipynb" and cell["id"] == "setup-status":
                        for output in cell["outputs"]:
                            self.assertEqual(output["output_type"], "stream")
                            self.assertEqual(output["name"], "stdout")
                            text = "".join(output["text"])
                            for line in text.splitlines():
                                self.assertTrue(line.startswith((
                                    "Observed UTC:", "Environment:", "Deployment identity mode:",
                                    "Deployment SP client ID configured:", "Deployment completion flag:",
                                    "Deployer authentication / Graph grants:", "Live agent / private MCP evidence:",
                                    "Next:",
                                )), line)
                    else:
                        self.assertEqual(cell["outputs"], [])
                        self.assertIsNone(cell["execution_count"])
                    ast.parse("".join(cell["source"]), filename=path.name)

    def test_policy_xml_and_streaming(self):
        for path in (ROOT / "infra" / "policies").glob("*.xml"):
            ElementTree.parse(path)
        mcp = ElementTree.parse(ROOT / "infra" / "policies" / "mcp.xml")
        self.assertEqual(mcp.find("backend/forward-request").attrib["buffer-response"], "false")
        removed = {element.attrib["name"] for element in mcp.findall("inbound/set-header")
                   if element.attrib["exists-action"] == "delete"}
        self.assertIn("Authorization", removed)
        self.assertIn("Ocp-Apim-Subscription-Key", removed)

    def test_initial_gateway_is_closed(self):
        template = (ROOT / "infra" / "modules" / "foundation.bicep").read_text()
        self.assertIn('reason="Gateway configuration pending"', template)
        self.assertIn("disableLocalAuth: true", template)

    def test_developer_uses_private_endpoint_without_vnet_injection(self):
        template = (ROOT / "infra" / "modules" / "foundation.bicep").read_text()
        self.assertIn("sku: { name: 'Developer', capacity: 1 }", template)
        self.assertIn("virtualNetworkType: 'None'", template)
        self.assertIn("group: 'Gateway'", template)
        self.assertNotIn("virtualNetworkConfiguration:", template)

    def test_foundry_account_child_writes_are_serialized(self):
        template = (ROOT / "infra" / "modules" / "foundation.bicep").read_text()
        project = template.split("resource project '", 1)[1].split("\nresource ", 1)[0]
        monitoring = template.split("resource monitoringConnection '", 1)[1].split("\noutput ", 1)[0]
        self.assertIn("dependsOn: [monitoringConnection]", project)
        self.assertIn("dependsOn: [model]", monitoring)

    def test_gateway_is_mcp_only(self):
        template = (ROOT / "infra" / "gateway.bicep").read_text()
        self.assertNotIn("resource model", template)
        self.assertNotIn("CONNECTED_MODEL", template)
        identity = (ROOT / "scripts" / "Configure-Identity.ps1").read_text()
        self.assertNotIn("Models.Invoke", identity)

    def test_gateway_scope_is_persisted_before_preauthorization(self):
        script = (ROOT / "scripts" / "Configure-Identity.ps1").read_text()
        patches = script.split('$null = Invoke-DemoGraph PATCH "applications/$appObjectId"')
        self.assertEqual(len(patches), 3)
        self.assertIn("oauth2PermissionScopes = $scopes", patches[1])
        self.assertNotIn("preAuthorizedApplications", patches[1])
        self.assertIn("Invoke-DemoGraph POST 'servicePrincipals'", patches[1])
        self.assertIn("preAuthorizedApplications", patches[2])

    def test_azure_monitor_diagnostics_exclude_insights_only_correlation(self):
        template = (ROOT / "infra" / "gateway.bicep").read_text()
        self.assertIn("loggerType: 'azureMonitor'", template)
        self.assertNotIn("httpCorrelationProtocol:", template)

    def test_gateway_exports_normalize_cli_output_casing(self):
        script = (ROOT / "scripts" / "Configure-Gateway.ps1").read_text()
        self.assertIn("$outputs = @{}", script)
        self.assertIn("$outputs[$name] = $deployment.properties.outputs[$name]", script)
        self.assertIn("$outputs.ContainsKey($key)", script)
        self.assertNotIn("$deployment.properties.outputs[$key].value", script)

    def test_denial_body_is_captured_before_return_response(self):
        policy = ElementTree.parse(ROOT / "infra" / "policies" / "mcp.xml")
        denied = next(element for element in policy.findall(".//when")
                      if "{{allowed-tools}}" in element.attrib["condition"])
        self.assertEqual(denied[0].tag, "set-variable")
        self.assertEqual(denied[0].attrib["name"], "mcp-denial-body")
        self.assertIn("request[\"id\"]", denied[0].attrib["value"])
        body = denied.find("return-response/set-body").text
        self.assertIn('context.Variables["mcp-denial-body"]', body)
        self.assertNotIn("context.Request.Body", body)


if __name__ == "__main__":
    unittest.main()
