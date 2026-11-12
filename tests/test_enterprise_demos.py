import ast
from datetime import datetime, timezone
import json
import unittest
from unittest.mock import patch
from xml.etree import ElementTree

from demo.argument_validation_demo import (
    ValidatedMcpConfiguration, argument_cases, argument_denials_observed, check_arguments,
)
from demo.configuration import Configuration, ROOT
from demo.observability_demo import gateway_query, model_metrics, native_run_evidence, route_id


def configuration():
    return Configuration({
        "AZURE_SUBSCRIPTION_ID": "sub", "AZURE_RESOURCE_GROUP": "rg", "FOUNDRY_ACCOUNT_NAME": "ai-test",
        "accountId": "/subscriptions/sub/resourceGroups/rg/providers/Microsoft.CognitiveServices/accounts/ai-test",
        "MODEL_DEPLOYMENT_NAME": "gpt-4.1-mini", "GATEWAY_API_ID": "learn-mcp-native",
    })


class ObservationTests(unittest.TestCase):
    def test_api_id_cannot_inject_kql(self):
        config = Configuration(dict(configuration().values, GATEWAY_API_ID='native" | take 1'))
        with self.assertRaises(ValueError):
            route_id(config)

    def test_missing_account_identity_never_queries_arm(self):
        config = Configuration(dict(configuration().values, accountId="/accounts/other"))
        with patch("demo.observability_demo._arm_get") as arm:
            with self.assertRaises(ValueError):
                model_metrics(config)
            arm.assert_not_called()

    @patch("demo.observability_demo.Configuration.operator_credential")
    @patch("demo.observability_demo._arm_get")
    def test_no_model_samples_are_not_zero_usage(self, arm, credential):
        arm.side_effect = [
            {"value": [{"name": {"value": "InputTokens"}, "unit": "Count",
                        "dimensions": [{"value": "ModelDeploymentName"}]}]},
            {"value": [{"unit": "Count", "timeseries": [{"data": [{"timeStamp": "now"}]}]}]},
        ]
        result = model_metrics(configuration())
        self.assertIn("no samples", result[0]["state"])
        self.assertNotIn("total", result[0])
        self.assertEqual(arm.call_args.args[3]["$filter"], "ModelDeploymentName eq 'gpt-4.1-mini'")
        self.assertRegex(arm.call_args.args[3]["timespan"], r"Z/.+Z$")
        self.assertNotIn("+", arm.call_args.args[3]["timespan"])

    @patch("demo.observability_demo.Configuration.operator_credential")
    @patch("demo.observability_demo._arm_get")
    def test_token_total_and_latency_samples_keep_distinct_units(self, arm, credential):
        arm.side_effect = [
            {"value": [
                {"name": {"value": "InputTokens"}, "unit": "Count", "dimensions": [{"value": "ModelDeploymentName"}]},
                {"name": {"value": "TimeToResponse"}, "unit": "MilliSeconds", "dimensions": [{"value": "ModelDeploymentName"}]},
            ]},
            {"value": [{"unit": "Count", "timeseries": [{"data": [{"total": 10}, {"total": 20}]}]}]},
            {"value": [{"unit": "MilliSeconds", "timeseries": [{"data": [{"timeStamp": "now", "average": 25}]}]}]},
        ]
        result = model_metrics(configuration())
        self.assertEqual(result[0]["total"], 30)
        latency = next(item for item in result if item["label"] == "Time to response")
        self.assertEqual(latency["minute_averages"], [{"time": "now", "average": 25}])
        self.assertNotIn("total", latency)

    def test_bad_windows_or_bounds_fail_explicitly(self):
        with self.assertRaises(ValueError):
            model_metrics(configuration(), hours=0)
        with self.assertRaises(ValueError):
            gateway_query(configuration(), "query", start=datetime.now(), end=datetime.now())
        with self.assertRaises(ValueError):
            native_run_evidence(configuration(), {}, timeout=0)

    @patch("demo.observability_demo.Configuration.operator_credential")
    @patch("demo.observability_demo._arm_get")
    def test_zero_filled_latency_is_not_zero_request_latency(self, arm, credential):
        arm.side_effect = [
            {"value": [{"name": {"value": "TimeToResponse"}, "dimensions": [{"value": "ModelDeploymentName"}]}]},
            {"value": [{"timeseries": [{"data": [{"timeStamp": "now", "average": 0}]}]}]},
        ]
        result = model_metrics(configuration())
        latency = next(item for item in result if item["label"] == "Time to response")
        self.assertIn("only zero-valued", latency["state"])
        self.assertEqual(latency["minute_averages"], [])


class ArgumentTests(unittest.TestCase):
    def config(self):
        return ValidatedMcpConfiguration({
            "NETWORK_MODE": "public", "FOUNDRY_ACCOUNT_NAME": "ai-test", "FOUNDRY_PROJECT_NAME": "public-demo",
            "APIM_NAME": "apim-test", "GATEWAY_API_ID": "learn-mcp-validated",
            "AZURE_AI_PROJECT_ENDPOINT": "https://ai-test.services.ai.azure.com/api/projects/public-demo",
            "APIM_GATEWAY_URL": "https://apim-test.azure-api.net",
            "MCP_SERVER_URL": "https://apim-test.azure-api.net/mcp/learn-validated",
        })

    def test_isolated_endpoint_is_valid(self):
        self.config().validate_endpoints()

    def test_probe_cannot_target_working_native_api(self):
        values = dict(self.config().values, MCP_SERVER_URL="https://apim-test.azure-api.net/mcp/learn-native")
        with self.assertRaises(ValueError):
            ValidatedMcpConfiguration(values).validate_endpoints()

    def test_exact_500_501_boundary_and_invalid_types_exist(self):
        cases = argument_cases()
        self.assertIn(("exactly 500 ASCII characters", {"query": "a" * 500}, None), cases)
        self.assertIn(("501 ASCII characters", {"query": "a" * 501}, "at most 500"), cases)
        self.assertTrue(any(isinstance(arguments, list) for _, arguments, _ in cases))

    def test_policy_rejects_before_backend_and_uses_matching_jsonrpc_id(self):
        policy = ElementTree.parse(ROOT / "infra" / "policies" / "tool-arguments.xml")
        text = (ROOT / "infra" / "policies" / "tool-arguments.xml").read_text()
        self.assertIn("text.Length &gt; 500", text)
        self.assertIn("JTokenType.String", text)
        self.assertIn("String.IsNullOrWhiteSpace", text)
        self.assertIn("-32602", text)
        self.assertIn("apim-tool-argument-policy", text)
        self.assertIsNotNone(policy.find(".//return-response"))
        template = (ROOT / "infra" / "validated-mcp.bicep").read_text()
        self.assertIn('fragment-id="validated-search-arguments"', template)
        self.assertNotIn("name: 'learn-mcp-native'", template)

    def test_backend_or_wrong_identity_trace_cannot_prove_prebackend_denial(self):
        row = {"ApiId": "learn-mcp-validated", "ResponseCode": 400, "BackendResponseCode": None,
               "TraceRecords": json.dumps([{"source": "enterprise-argument-policy", "metadata": {"rpc-id": "702"}}])}
        self.assertTrue(argument_denials_observed([row], {"702"}))
        self.assertFalse(argument_denials_observed([dict(row, BackendResponseCode=400)], {"702"}))
        self.assertFalse(argument_denials_observed([row], {"703"}))
        self.assertFalse(argument_denials_observed([], set()))

    @patch("demo.argument_validation_demo.argument_cases", return_value=[("oversized", {"query": "a" * 501}, "at most 500")])
    @patch("demo.argument_validation_demo.gateway_token", return_value="not-real")
    @patch("demo.argument_validation_demo.rpc")
    def test_unrelated_jsonrpc_error_cannot_pass_as_policy(self, rpc, token, cases):
        rpc.return_value = (400, {}, b'{"jsonrpc":"2.0","id":700,"error":{"code":-32602,"message":"at most 500"}}')
        with self.assertRaisesRegex(AssertionError, "attributable"):
            check_arguments(self.config())


class NotebookTests(unittest.TestCase):
    def test_three_separate_additive_notebooks_parse(self):
        names = ["05-model-and-gateway-metrics.ipynb", "06-native-foundry-agent.ipynb",
                 "07-mcp-tool-argument-validation.ipynb"]
        for name in names:
            notebook = json.loads((ROOT / "notebooks" / name).read_text())
            for cell in notebook["cells"]:
                if cell["cell_type"] == "code":
                    ast.parse("".join(cell["source"]), filename=name)
                    self.assertEqual(cell["outputs"], [])
        metrics = (ROOT / "notebooks" / names[0]).read_text()
        self.assertNotIn("run_agent(", metrics)
        self.assertNotIn("-Apply", metrics)
        agent = (ROOT / "notebooks" / names[1]).read_text()
        self.assertIn("native_run_evidence", agent)
        self.assertIn("native_agent(config)", agent)


if __name__ == "__main__":
    unittest.main()
