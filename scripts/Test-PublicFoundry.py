import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from azure.ai.projects import AIProjectClient

from demo.configuration import Configuration


def main() -> None:
    values = json.loads((ROOT / ".local" / "public-foundry.json").read_text(encoding="utf-8-sig"))
    config = Configuration(values)
    endpoint = config.require("AZURE_AI_PROJECT_ENDPOINT")
    expected = (
        f"https://{config.require('FOUNDRY_ACCOUNT_NAME')}.services.ai.azure.com"
        f"/api/projects/{config.require('FOUNDRY_PROJECT_NAME')}"
    )
    if endpoint != expected:
        raise ValueError("Public project endpoint does not match the provisioned account and project.")
    with config.operator_credential() as credential:
        with AIProjectClient(endpoint=endpoint, credential=credential) as client:
            next(iter(client.agents.list()), None)
            print("PASS: human operator can list agents on the new public project.", flush=True)
            with client.get_openai_client() as inference:
                response = inference.responses.create(
                    model=config.require("MODEL_DEPLOYMENT_NAME"),
                    input="Reply with exactly PUBLIC_FOUNDRY_OK and nothing else.",
                )
            if response.status != "completed" or response.output_text.strip() != "PUBLIC_FOUNDRY_OK":
                raise RuntimeError(
                    f"Model probe failed: status={response.status}, response={response.output_text!r}"
                )
            result = {
                "project_endpoint": endpoint,
                "agent_list": "passed",
                "model_response": response.output_text,
                "response_id": response.id,
                "mcp_test": "not run",
            }
            (ROOT / ".local" / "public-foundry-result.json").write_text(
                json.dumps(result, indent=2), encoding="utf-8"
            )
            print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
