import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import xml.etree.ElementTree as ET

import yaml


def render(name, path, *args):
    data = subprocess.check_output(["helm", "template", name, path, *args])
    return {doc["kind"]: doc for doc in yaml.safe_load_all(data) if doc}


job_config = ET.parse("ci/jenkins-job.xml")
assert job_config.findtext(".//branches/*/name") == "*/final-project"
assert job_config.findtext(".//url") == "https://github.com/Vademandr/neoversity-devops.git"
pipeline = (Path("..") / job_config.findtext(".//scriptPath")).read_text()
pod = yaml.safe_load(pipeline.split("yaml " + "'" * 3)[1].split("'" * 3)[0])
assert pod["spec"]["serviceAccountName"] == "builder"
assert {c["name"] for c in pod["spec"]["containers"]} == {"git", "kaniko", "python"}
assert pipeline.index("ci/test.sh") < pipeline.index("/kaniko/executor") < pipeline.index("ci/publish.sh")
assert "credentialsId: 'gitops-write'" in pipeline
assert "--dockerfile=$WORKSPACE" in pipeline.replace('"', '')
assert 'Project/Django/Dockerfile' in pipeline

argo = render("gitops", "modules/argo_cd/charts", "-n", "argocd")
spec = argo["Application"]["spec"]
assert spec["source"]["repoURL"] == argo["Secret"]["stringData"]["url"]
assert spec["source"]["targetRevision"] == "main"
assert spec["syncPolicy"]["automated"] == {"prune": True, "selfHeal": True}
path = spec["source"]["path"]
assert path == "final-project/charts/django-app"
assert spec["destination"]["namespace"] == "django"
assert not {"Deployment", "Job"}.intersection(render("django", "charts/django-app"))
repo = "123456789012.dkr.ecr.us-west-2.amazonaws.com/neoversity-final-project-ecr"
tag = "abcdef123456-42"
with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    chart = root / "gitops" / path
    checkout = root / "gitops"
    url = spec["source"]["repoURL"]
    env = dict(PATH=temp + ":" + os.environ["PATH"], HOME=temp, GIT_CONFIG_NOSYSTEM="1",
               GIT_ALLOW_PROTOCOL="file", GITOPS_URL=url, ECR_REPO=repo, IMAGE_TAG=tag,
               REAL_GIT=shutil.which("git"))
    # Use a real local index. No commits, credentials or network operations.
    def local_git(*args):
        return subprocess.check_output([env["REAL_GIT"], *args], cwd=checkout, env=env, text=True)

    checkout.mkdir()
    local_git("init", "-q", "-b", "main")
    local_git("remote", "add", "origin", url)
    previous = checkout / "charts/django-app/values.yaml"
    previous.parent.mkdir(parents=True)
    previous.write_text("unchanged")
    local_git("add", "charts")
    git = root / "git"
    git.write_text("""#!/bin/sh
set -eu
case "$1" in
    status) "$REAL_GIT" diff --name-only ;;
    remote|branch|add) exec "$REAL_GIT" "$@" ;;
    diff) test -f ../tree && test "$("$REAL_GIT" write-tree)" = "$(cat ../tree)" ;;
    -c) "$REAL_GIT" write-tree > ../tree ;;
    push) echo "$@" >> ../calls ;;
    *) exit 2 ;;
esac
""")
    git.chmod(0o755)
    script = Path("ci/publish.sh").resolve()

    def publish(**overrides):
        return subprocess.run(["sh", script], cwd=root, env={**env, **overrides}).returncode

    assert publish(IMAGE_TAG="bad/tag") != 0
    assert publish(IMAGE_TAG=tag + chr(10) + "other") != 0
    assert publish(ECR_REPO=repo + "-other") != 0
    assert publish(GITOPS_URL="https://github.com/example/wrong.git") != 0
    assert not chart.exists()
    assert publish() == publish() == 0
    assert previous.read_text() == "unchanged"
    assert (root / "calls").read_text().splitlines() == ["push origin HEAD:main"]
    assert path + "/templates/migrate.yaml" in local_git("ls-files").splitlines()
    for enabled in ("true", "false"):
        docs = render("django", chart, "--set", "autoscaling.enabled=" + enabled)
        deploy = docs["Deployment"]["spec"]
        assert ("HorizontalPodAutoscaler" in docs) == (enabled == "true")
        assert ("replicas" in deploy) == (enabled == "false")
        assert deploy["template"]["spec"]["containers"][0]["image"] == repo + ":" + tag
        web = deploy["template"]["spec"]["containers"][0]
        job = docs["Job"]
        migration = job["spec"]["template"]["spec"]["containers"][0]
        assert job["metadata"]["annotations"]["argocd.argoproj.io/hook"] == "PreSync"
        assert migration["command"] == ["python", "manage.py", "migrate", "--noinput"]
        assert migration["image"] == web["image"] and migration["env"] == web["env"][:-1]
        env_vars = {entry["name"]: entry for entry in web["env"]}
        for key in ("DB_HOST", "DB_PASSWORD"):
            assert env_vars[key]["valueFrom"]["secretKeyRef"] == {"name": "django-db", "key": key}
        assert env_vars["DB_SSLMODE"]["value"] == "require"
        assert "DB_PASSWORD" not in docs["ConfigMap"]["data"]
        assert web["readinessProbe"]["httpGet"]["path"] == "/ready/"
        assert docs["ConfigMap"]["data"]["APP_VERSION"] == tag
    next_tag = "123456abcdef-43"
    assert publish(IMAGE_TAG=next_tag) == 0
    assert render("django", chart)["ConfigMap"]["data"]["APP_VERSION"] == next_tag
    assert len((root / "calls").read_text().splitlines()) == 2
print("GitOps and chart checks passed")

# Exercise the exact default chart settings published by Jenkins.
release = render(
    "django", "charts/django-app", "--set", "image.repository=local,image.tag=test"
)
hpa = release["HorizontalPodAutoscaler"]["spec"]
deployment = release["Deployment"]
assert "replicas" not in deployment["spec"]
assert hpa["scaleTargetRef"] == {"apiVersion": "apps/v1", "kind": "Deployment",
                                 "name": deployment["metadata"]["name"]}
assert (hpa["minReplicas"], hpa["maxReplicas"]) == (2, 4)
assert hpa["behavior"]["scaleDown"]["stabilizationWindowSeconds"] == 60
assert hpa["metrics"][0]["resource"] == {
    "name": "cpu", "target": {"type": "Utilization", "averageUtilization": 70}
}
resources = deployment["spec"]["template"]["spec"]["containers"][0]["resources"]
assert resources["requests"]["cpu"] == "100m" and resources["limits"]["cpu"] == "500m"
for override in ("replicas=5", "autoscaling.targetCPU=0"):
    invalid = subprocess.run(["helm", "template", "django", "charts/django-app", "--set",
                              "image.repository=local,image.tag=test," + override], capture_output=True)
    assert invalid.returncode != 0 and b"execution error" in invalid.stderr
print("HPA defaults and invalid overrides checked")
