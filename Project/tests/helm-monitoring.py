"""Render cached Helm charts and verify service discovery without a cluster."""
import json
from pathlib import Path
import re
import subprocess
import sys

import yaml

root = Path(__file__).resolve().parents[1]
module = root / "modules/monitoring"
version = re.search(r'default\s*=\s*"([^"]+)"', (module / "variables.tf").read_text())[1]
cache = Path(sys.argv[1]) if len(sys.argv) > 1 else root / ".local/charts"
chart = cache / f"kube-prometheus-stack-{version}.tgz"
dashboard = (module / "django.json").read_text()


def render(name, chart_path, *args, values=None):
    raw = subprocess.check_output(
        ["helm", "template", name, chart_path, "-n", name, "--kube-version", "1.36.0", *args],
        input=json.dumps(values or {}), text=True,
    )
    docs = {}
    for obj in yaml.safe_load_all(raw):
        if not obj:
            continue
        for item in obj["items"] if obj["kind"] == "List" else [obj]:
            docs[item["kind"], item["metadata"]["name"]] = item
    return docs


stack = render("monitoring", chart, "-f", module / "values.yaml", "-f", "-", values={
    "extraManifests": [{
        "apiVersion": "v1", "kind": "ConfigMap",
        "metadata": {"name": "django-dashboard", "labels": {"grafana_dashboard": "1"}},
        "data": {"django.json": dashboard},
    }]
})
app = render("django", root / "charts/django-app", "--set", "image.repository=local,image.tag=test")
service = app["Service", "django"]
web = app["Deployment", "django"]["spec"]["template"]["spec"]["containers"][0]
assert any(e["name"] == "POD_IP" and e["valueFrom"]["fieldRef"]["fieldPath"] == "status.podIP"
           for e in web["env"])
monitor = stack["ServiceMonitor", "django"]
prom = next(obj["spec"] for (kind, _), obj in stack.items() if kind == "Prometheus")
assert prom["serviceMonitorSelector"]["matchLabels"].items() <= monitor["metadata"]["labels"].items()
spec = monitor["spec"]
assert spec["namespaceSelector"]["matchNames"] == ["django"]
assert spec["selector"]["matchLabels"].items() <= service["metadata"]["labels"].items()
assert spec["endpoints"][0]["port"] == service["spec"]["ports"][0]["name"] == "http"
assert spec["endpoints"][0]["path"] == "/metrics"
grafana = stack["Service", "grafana"]["spec"]
assert grafana["type"] == "ClusterIP" and grafana["ports"][0]["port"] == 80
assert any(kind == "Alertmanager" for kind, _ in stack)
assert ("DaemonSet", "monitoring-prometheus-node-exporter") in stack
assert ("Deployment", "monitoring-kube-state-metrics") in stack
config = stack["ConfigMap", "django-dashboard"]
assert config["metadata"]["labels"]["grafana_dashboard"] == "1"
assert json.loads(config["data"]["django.json"]) == json.loads(dashboard)
assert len([obj for (kind, _), obj in stack.items() if kind == "ConfigMap" and
            obj["metadata"].get("labels", {}).get("grafana_dashboard") == "1"]) > 1
print("Monitoring chart, dashboards and Django ServiceMonitor OK")
