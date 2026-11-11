import json
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse

from azure.identity import AzureCliCredential
from azure.core.credentials import AccessToken

ROOT = Path(__file__).resolve().parents[1]


def _windows_cli_python() -> Path | None:
    if sys.platform != "win32":
        return None
    launcher = shutil.which("az")
    if not launcher or Path(launcher).suffix.lower() != ".cmd":
        return None
    python = Path(launcher).parent.parent / "python.exe"
    return python if python.is_file() else None


def command(arguments: list[str]) -> str:
    executable = shutil.which(arguments[0])
    if executable is None:
        raise FileNotFoundError(f"{arguments[0]} was not found on PATH in the notebook environment.")
    argv = [executable, *arguments[1:]]
    environment = None
    if arguments[0] == "az":
        cli_python = _windows_cli_python()
        if cli_python is not None:
            import os
            argv = [str(cli_python), "-IBm", "azure.cli", *arguments[1:]]
            environment = dict(os.environ, AZ_INSTALLER="MSI")
    result = subprocess.run(argv, cwd=ROOT, text=True, capture_output=True, check=False,
                            env=environment, timeout=120)
    if result.returncode:
        raise RuntimeError(f"{arguments[0]} failed ({result.returncode}): {result.stderr.strip()}")
    return result.stdout


class WindowsCliCredential:
    """Use the installed MSI CLI entry point without its timeout-prone batch wrapper."""

    def __init__(self, tenant_id: str):
        self.tenant_id = tenant_id

    def get_token(self, *scopes: str, claims: str | None = None, tenant_id: str | None = None,
                  enable_cae: bool = False, **kwargs: object) -> AccessToken:
        if claims or enable_cae:
            raise ValueError("CLI notebook authentication cannot satisfy a claims/CAE challenge. Sign in interactively.")
        if tenant_id is not None and tenant_id != self.tenant_id:
            raise ValueError("Cross-tenant notebook token requests are not allowed.")
        if len(scopes) != 1 or not scopes[0].endswith("/.default"):
            raise ValueError("Expected one resource /.default scope for CLI notebook authentication.")
        output = command(["az", "account", "get-access-token", "--resource", scopes[0][:-9],
                          "--tenant", self.tenant_id, "--output", "json", "--only-show-errors"])
        token = json.loads(output)
        if not isinstance(token.get("accessToken"), str) or not isinstance(token.get("expires_on"), (str, int)):
            raise ValueError("Azure CLI did not return a valid token and expires_on timestamp; token output is not displayed.")
        return AccessToken(token["accessToken"], int(token["expires_on"]))

    def __enter__(self) -> "WindowsCliCredential":
        return self

    def __exit__(self, *args: object) -> None:
        pass


def _environment_values() -> dict[str, str]:
    values = json.loads(command(["azd", "env", "get-values", "--output", "json"]))
    if not isinstance(values, dict) or not all(isinstance(v, str) for v in values.values()):
        raise ValueError("Expected a JSON object of string azd environment values.")
    return values


@dataclass(frozen=True)
class Configuration:
    values: dict[str, str]

    def require(self, key: str) -> str:
        value = self.values.get(key)
        if not isinstance(value, str) or not value.strip():
            raise ValueError(f"Missing azd environment output {key}; finish provisioning first.")
        return value

    @classmethod
    def load(cls) -> "Configuration":
        config = cls(_environment_values())
        if config.require("DEMO_READY") != "true":
            raise ValueError("Provisioning/configuration is incomplete. Do not treat this as runtime readiness.")
        config.validate_endpoints()
        config.validate_operator_session()
        return config

    @classmethod
    def load_public(cls) -> "Configuration":
        path = ROOT / ".local" / "public-foundry.json"
        values = json.loads(path.read_text(encoding="utf-8-sig"))
        if not isinstance(values, dict) or not all(isinstance(v, str) for v in values.values()):
            raise ValueError("Expected a public context object containing only string values.")
        config = cls(values)
        if config.require("NETWORK_MODE") != "public" or config.require("DEMO_READY") != "true":
            raise ValueError("Run Configure-PublicGateway.ps1 in the deployment terminal first.")
        config.validate_endpoints()
        connection = (
            f"/subscriptions/{config.require('AZURE_SUBSCRIPTION_ID')}"
            f"/resourceGroups/{config.require('AZURE_RESOURCE_GROUP')}"
            f"/providers/Microsoft.CognitiveServices/accounts/{config.require('FOUNDRY_ACCOUNT_NAME')}"
            f"/projects/{config.require('FOUNDRY_PROJECT_NAME')}/connections/governed-learn-public"
        )
        if config.require("MCP_CONNECTION_ID").lower() != connection.lower():
            raise ValueError("MCP connection is not owned by the configured public project.")
        config.validate_operator_session()
        return config

    @classmethod
    def deployment_status(cls) -> dict[str, str]:
        config = cls(_environment_values())
        mode = config.values.get("DEPLOYMENT_AUTH_MODE", "user")
        if mode not in ("user", "servicePrincipal"):
            raise ValueError("DEPLOYMENT_AUTH_MODE must be user or servicePrincipal.")
        ready = config.values.get("DEMO_READY")
        if ready not in (None, "true", "false"):
            raise ValueError("DEMO_READY must be true or false.")
        return {
            "Environment": config.require("AZURE_ENV_NAME"),
            "Deployment identity mode": mode,
            "Deployment SP client ID configured": "yes" if config.values.get("DEPLOYER_CLIENT_ID") else "no",
            "Deployment completion flag": ready if ready is not None else "NOT SET",
            "Deployer authentication / Graph grants": "NOT VALIDATED by this local status cell",
            "Live agent / private MCP evidence": "NOT RUN by this cell",
        }

    def validate_operator_session(self) -> None:
        account = json.loads(command(["az", "account", "show", "--output", "json"]))
        if account.get("user", {}).get("type") != "user":
            raise ValueError("Notebooks require a human operator Azure CLI session, not the deployment service principal.")
        if account.get("tenantId") != self.require("AZURE_TENANT_ID"):
            raise ValueError("Notebook operator is signed into a different tenant.")

    def operator_credential(self) -> AzureCliCredential | WindowsCliCredential:
        self.validate_operator_session()
        if _windows_cli_python() is not None:
            return WindowsCliCredential(self.require("AZURE_TENANT_ID"))
        return AzureCliCredential(tenant_id=self.require("AZURE_TENANT_ID"), process_timeout=60)

    def validate_endpoints(self) -> None:
        account = self.require("FOUNDRY_ACCOUNT_NAME")
        project = self.require("FOUNDRY_PROJECT_NAME")
        apim = self.require("APIM_NAME")
        mode = self.values.get("NETWORK_MODE", "private")
        if mode not in ("private", "public"):
            raise ValueError("NETWORK_MODE must be private or public.")
        route = "mcp/learn-public" if mode == "public" else "mcp/learn"
        expected = {
            "AZURE_AI_PROJECT_ENDPOINT": f"https://{account}.services.ai.azure.com/api/projects/{project}",
            "APIM_GATEWAY_URL": f"https://{apim}.azure-api.net",
            "MCP_SERVER_URL": f"https://{apim}.azure-api.net/{route}",
        }
        for key, url in expected.items():
            if self.require(key).rstrip("/") != url:
                raise ValueError(f"{key} does not match the deployed Azure resource; refusing credential forwarding.")
            if urlparse(url).scheme != "https":
                raise ValueError("HTTPS is required.")

    def configure_gateway(self, *, apply: bool = False, allowed_tools: str = "microsoft_docs_search",
                          rate_limit: int = 20) -> str:
        if self.values.get("NETWORK_MODE") == "public":
            raise ValueError("Public-route configuration belongs in the separate deployment terminal, not the notebooks.")
        if allowed_tools not in ("microsoft_docs_search", "microsoft_docs_search,microsoft_docs_fetch"):
            raise ValueError("Unsupported tool configuration.")
        if not 1 <= rate_limit <= 60:
            raise ValueError("Rate limit must be between 1 and 60.")
        if apply and self.values.get("DEPLOYMENT_AUTH_MODE") == "servicePrincipal":
            raise ValueError("Apply gateway policy changes from the separate SP deployment terminal, not the operator notebook.")
        args = ["pwsh", "-NoProfile", "-File", str(ROOT / "scripts" / "Configure-Gateway.ps1"),
                "-AllowedTools", allowed_tools, "-McpRateLimit", str(rate_limit)]
        if apply:
            args.append("-Apply")
        return command(args)
