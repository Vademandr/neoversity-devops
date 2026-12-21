"""Exercise the Django Service in the explicitly selected Kubernetes context."""
import argparse
import json
from pathlib import Path
import subprocess
import time

parser = argparse.ArgumentParser()
parser.add_argument("--context", required=True)
args = parser.parse_args()


def kube(*command, body=None):
    raw = subprocess.check_output(
        ["kubectl", "--context", args.context, "--request-timeout=20s", "-n", "django",
         *command, "-o", "json"], input=body, text=True,
    )
    return json.loads(raw)


def sample():
    hpa = kube("get", "hpa", "django")
    deploy = kube("get", "deployment", "django")
    metric = next((item["resource"]["current"].get("averageUtilization")
                   for item in (hpa.get("status", {}).get("currentMetrics") or [])
                   if item.get("resource", {}).get("name") == "cpu"), None)
    ready = deploy["status"].get("readyReplicas", 0)
    desired = deploy["spec"]["replicas"]
    print(time.strftime("%H:%M:%S"), f"CPU={metric}% desired={desired} ready={ready}", flush=True)
    return metric, desired, ready


spec = kube("get", "hpa", "django")["spec"]
minimum, maximum = spec["minReplicas"], spec["maxReplicas"]
assert spec["scaleTargetRef"]["name"] == "django" and minimum < maximum
for _ in range(24):
    cpu, desired, ready = sample()
    if cpu is not None and desired == ready == minimum:
        break
    time.sleep(5)
else:
    raise RuntimeError("Wait for a healthy baseline with CPU metrics before testing")

image = kube("get", "deployment", "django")["spec"]["template"]["spec"]["containers"][0]["image"]
job = {
    "apiVersion": "batch/v1", "kind": "Job",
    "metadata": {"generateName": "django-load-"},
    "spec": {
        "ttlSecondsAfterFinished": 180, "backoffLimit": 0, "activeDeadlineSeconds": 150,
        "template": {"spec": {
            "automountServiceAccountToken": False, "restartPolicy": "Never",
            "containers": [{
                "name": "load", "image": image,
                "command": ["python", "-c", Path(__file__).with_name("traffic.py").read_text()],
                "resources": {"requests": {"cpu": "50m", "memory": "32Mi"},
                              "limits": {"cpu": "400m", "memory": "96Mi"}},
                "securityContext": {"runAsNonRoot": True, "allowPrivilegeEscalation": False,
                                    "capabilities": {"drop": ["ALL"]}},
            }],
        }},
    },
}
name = kube("create", "-f", "-", body=json.dumps(job))["metadata"]["name"]
print("Load job:", name, flush=True)
peak = minimum
for _ in range(48):
    status = kube("get", "job", name).get("status", {})
    if status.get("failed"):
        raise RuntimeError("Load failed, inspect logs for " + name)
    cpu, desired, ready = sample()
    assert minimum <= desired <= maximum
    peak = max(peak, ready)
    if status.get("succeeded"):
        break
    time.sleep(5)
else:
    raise RuntimeError("Load job did not finish")
if peak <= minimum:
    raise RuntimeError("No additional ready replicas under load")
for _ in range(48):
    cpu, desired, ready = sample()
    if cpu is not None and desired == ready == minimum:
        print(f"PASS: {minimum} → {peak} → {minimum} ready replicas")
        break
    time.sleep(5)
else:
    raise RuntimeError("Deployment did not return to its baseline")
