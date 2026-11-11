import argparse
import json
import os
from pathlib import Path
import sys

from jupyter_client import KernelManager

ROOT = Path(__file__).resolve().parents[1]
NOTEBOOKS = (
    "01-configure-gateway.ipynb",
    "02-run-foundry-agent.ipynb",
    "03-trace-and-controls.ipynb",
)


def execute(name: str) -> None:
    notebook = json.loads((ROOT / "notebooks" / name).read_text(encoding="utf-8"))
    output_path = ROOT / ".local" / "notebook-runs" / name
    output_path.parent.mkdir(parents=True, exist_ok=True)
    manager = KernelManager(kernel_name="python3", ip="127.0.0.1")
    spec = manager.kernel_spec
    if spec is None:
        raise RuntimeError("No Python Jupyter kernel spec is available.")
    spec.argv = [sys.executable, "-m", "ipykernel_launcher", "-f", "{connection_file}"]
    manager.start_kernel(cwd=str(ROOT), env=dict(os.environ))
    client = manager.client()
    client.start_channels()
    try:
        client.wait_for_ready(timeout=90)
        for cell in notebook["cells"]:
            if cell["cell_type"] != "code":
                continue
            print(f"RUN {name}: {cell['id']}", flush=True)
            cell["outputs"] = []
            message_id = client.execute("".join(cell["source"]), stop_on_error=True)
            failed = False
            while True:
                message = client.get_iopub_msg(timeout=360)
                if message["parent_header"].get("msg_id") != message_id:
                    continue
                kind, content = message["msg_type"], message["content"]
                if kind == "execute_input":
                    cell["execution_count"] = content["execution_count"]
                elif kind == "stream":
                    cell["outputs"].append({
                        "output_type": "stream", "name": content["name"], "text": content["text"],
                    })
                    print(content["text"], end="", flush=True)
                elif kind in ("execute_result", "display_data"):
                    output = {"output_type": kind, "data": content["data"], "metadata": content["metadata"]}
                    if kind == "execute_result":
                        output["execution_count"] = content["execution_count"]
                    cell["outputs"].append(output)
                    print(content["data"].get("text/plain", ""), flush=True)
                elif kind == "error":
                    failed = True
                    cell["outputs"].append({
                        "output_type": "error", "ename": content["ename"],
                        "evalue": content["evalue"], "traceback": content["traceback"],
                    })
                    print(f"{content['ename']}: {content['evalue']}", flush=True)
                elif kind == "status" and content["execution_state"] == "idle":
                    break
            output_path.write_text(json.dumps(notebook, indent=2) + "\n", encoding="utf-8")
            if failed:
                raise RuntimeError(f"Cell {cell['id']} failed. Actual output: {output_path}")
        print(f"PASS {name}. Executed copy: {output_path}", flush=True)
    finally:
        client.stop_channels()
        manager.shutdown_kernel(now=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Run public demo notebooks in fresh human-operator kernels.")
    parser.add_argument("notebooks", nargs="*", metavar="NOTEBOOK")
    args = parser.parse_args()
    if any(name not in NOTEBOOKS for name in args.notebooks):
        parser.error(f"Choose only from: {', '.join(NOTEBOOKS)}")
    for selected in args.notebooks or NOTEBOOKS:
        execute(selected)
