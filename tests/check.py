"""Offline checks for a test render. No cluster or AWS access."""
import ast
import os
from pathlib import Path
import subprocess
import sys

import yaml

docs = list(yaml.safe_load_all(sys.stdin))
items = {(d["kind"], d["metadata"]["name"]): d for d in docs}
assert len(items) == len(docs) == 7
web = items["Deployment", "lab-web"]["spec"]
pod = web["template"]["spec"]
app = pod["containers"][0]
assert app["image"] == "example.invalid/test-ecr:test-7"
assert app["resources"]["requests"] == {"cpu": "250m", "memory": "256Mi"}
assert "replicas" not in web
assert app["readinessProbe"]["httpGet"]["path"] == "/"
assert "migrate --check" in pod["initContainers"][0]["command"][-1]
service = items["Service", "lab-web"]
spec = service["spec"]
assert spec["selector"] == web["selector"]["matchLabels"] == web["template"]["metadata"]["labels"]
assert spec["type"] == "LoadBalancer" and spec["loadBalancerClass"] == "service.k8s.aws/nlb"
assert spec["loadBalancerSourceRanges"] == [os.environ["TEST_CLIENT"] + "/32"]
assert spec["ports"] == [{"port": 80, "targetPort": "http"}]
annotations = service["metadata"]["annotations"]
prefix = "service.beta.kubernetes.io/aws-load-balancer-"
assert annotations[prefix + "scheme"] == "internet-facing"
assert annotations[prefix + "nlb-target-type"] == "ip"
hpa = items["HorizontalPodAutoscaler", "lab-web"]
assert hpa["apiVersion"] == "autoscaling/v2"
scale = hpa["spec"]
assert scale["scaleTargetRef"]["name"] == "lab-web"
assert (scale["minReplicas"], scale["maxReplicas"]) == (2, 6)
metric = scale["metrics"][0]["resource"]
assert metric == {"name": "cpu", "target": {"type": "Utilization", "averageUtilization": 70}}
data = items["ConfigMap", "lab-config"]["data"]
assert data == dict(POSTGRES_DB="django_db", POSTGRES_USER="django_user",
                    POSTGRES_HOST="db", POSTGRES_PORT="5432",
                    DJANGO_ALLOWED_HOSTS="localhost,127.0.0.1")
assert app["envFrom"] == [{"configMapRef": {"name": "lab-config"}},
                          {"secretRef": {"name": "django-credentials"}}]
db = items["Deployment", "lab-postgres"]["spec"]
db_service = items["Service", data["POSTGRES_HOST"]]["spec"]
assert db_service["type"] == "ClusterIP" and db["replicas"] == 1
assert db_service["selector"] == db["template"]["metadata"]["labels"] != spec["selector"]
postgres = db["template"]["spec"]["containers"][0]
assert postgres["image"] == "postgres:16-alpine"
assert postgres["env"][0]["valueFrom"]["secretKeyRef"] == dict(
    name="django-credentials", key="POSTGRES_PASSWORD")
job = items["Job", "lab-migrate-1"]["spec"]
assert job["completions"] == job["parallelism"] == 1
migration = job["template"]["spec"]["containers"][0]
assert migration["command"] == ["python", "manage.py", "migrate", "--noinput"]
assert migration["envFrom"] == app["envFrom"] and migration["image"] == app["image"]
assert "migrate" not in Path("app/Dockerfile").read_text()
for path in Path("app").rglob("*.py"):
    ast.parse(path.read_text())
for path in (".env", "app/.env.local", "terraform.tfstate.backup", "plan.tfplan",
             "terraform.tfvars", "backend.tf", ".terraform/cache", "kubeconfig", "secret.yaml"):
    subprocess.run(["git", "check-ignore", "-q", path], check=True)
print("OK: 7 objects, Django syntax, routing, ECR override, HPA, env, DB, migration, Git exclusions")

assert app["livenessProbe"]["tcpSocket"]["port"] == "http"
assert annotations[prefix + "target-group-attributes"] == "preserve_client_ip.enabled=true"
assert "helm.sh/hook" not in items["Job", "lab-migrate-1"]["metadata"].get("annotations", {})
assert "pg_isready" in job["template"]["spec"]["initContainers"][0]["args"][0]
