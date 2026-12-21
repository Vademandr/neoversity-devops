"""Check the cached Metrics Server chart without access to Kubernetes."""
from pathlib import Path
import re
import subprocess
import sys

import yaml

root = Path(__file__).resolve().parents[1]
module = root / "modules/metrics-server"
cache = Path(sys.argv[1]) if len(sys.argv) > 1 else root / ".local/charts"
version = re.search(r'version\s*=\s*"([^"]+)"', (module / "main.tf").read_text())[1]
manifest = subprocess.check_output([
    "helm", "template", "metrics-server", cache / f"metrics-server-{version}.tgz",
    "--namespace", "kube-system", "--kube-version", "1.36.0", "-f", module / "values.yaml",
])
docs = {obj["kind"]: obj for obj in yaml.safe_load_all(manifest) if obj}
api = docs["APIService"]
assert api["metadata"]["name"] == "v1beta1.metrics.k8s.io"
assert api["spec"]["service"]["namespace"] == "kube-system"
assert api["spec"]["service"]["name"] == docs["Service"]["metadata"]["name"]
assert api["spec"]["caBundle"] and not api["spec"].get("insecureSkipTLSVerify")
container = docs["Deployment"]["spec"]["template"]["spec"]["containers"][0]
assert "--metric-resolution=15s" in container["args"]
assert not any(arg.startswith("--kubelet-insecure-tls") for arg in container["args"])
print("Metrics Server API, TLS and resolution OK")
