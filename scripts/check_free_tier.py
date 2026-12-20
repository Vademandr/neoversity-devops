"""Verify node instance type eligibility before creating any resources."""
import json
import os
import subprocess
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
default = re.search(r'default\s*=\s*\{\s*instance_type\s*=\s*"([^"]+)"', (root / "main.tf").read_text())
if not default:
    raise SystemExit("Cannot determine default node instance type")
node_type = json.loads(os.environ["TF_VAR_nodes"])["instance_type"] if "TF_VAR_nodes" in os.environ else default.group(1)
result = subprocess.run(
    ["aws", "ec2", "describe-instance-types", "--region", "us-west-2",
     "--instance-types", node_type, "--output", "json"],
    check=True, capture_output=True, text=True,
)
instances = json.loads(result.stdout)["InstanceTypes"]
if len(instances) != 1 or instances[0].get("FreeTierEligible") is not True:
    raise SystemExit(f"{node_type}: FreeTierEligible is not true")
if "x86_64" not in instances[0]["ProcessorInfo"]["SupportedArchitectures"]:
    raise SystemExit(f"{node_type}: incompatible architecture")
print(f"{node_type}: FreeTierEligible=true, x86_64")
