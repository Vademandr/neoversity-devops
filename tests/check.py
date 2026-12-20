import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import yaml


def render(name, path, *args):
    data = subprocess.check_output(["helm", "template", name, path, *args])
    return {doc["kind"]: doc for doc in yaml.safe_load_all(data) if doc}


argo = render("gitops", "modules/argo_cd/charts", "-n", "argocd")
spec = argo["Application"]["spec"]
assert spec["source"]["repoURL"] == argo["Secret"]["stringData"]["url"]
assert spec["source"]["targetRevision"] == "main"
assert spec["syncPolicy"]["automated"] == {"prune": True, "selfHeal": True}
path = spec["source"]["path"]
assert "Deployment" not in render("django", path)
repo = "123456789012.dkr.ecr.us-west-2.amazonaws.com/lesson-8-9-ecr"
tag = "abcdef123456-42"
with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    chart = root / "gitops" / path
    shutil.copytree(path, chart)
    # Record Git arguments without writing commits or contacting GitHub.
    git = root / "git"
    git.write_text('#!/bin/sh\necho "$@" >> ../calls\n')
    git.chmod(0o755)
    env = dict(os.environ, ECR_REPO=repo, IMAGE_TAG=tag, PATH=temp + ":" + os.environ["PATH"])
    script = Path("ci/publish.sh").resolve()
    subprocess.run(["sh", script], cwd=root, env=env, check=True)
    assert (root / "calls").read_text().splitlines()[-1] == "push origin HEAD:main"
    for enabled in ("true", "false"):
        docs = render("django", chart, "--set", "autoscaling.enabled=" + enabled)
        deploy = docs["Deployment"]["spec"]
        assert ("HorizontalPodAutoscaler" in docs) == (enabled == "true")
        assert ("replicas" in deploy) == (enabled == "false")
        assert deploy["template"]["spec"]["containers"][0]["image"] == repo + ":" + tag
        assert docs["ConfigMap"]["data"]["APP_VERSION"] == tag
    env["IMAGE_TAG"] = "bad/tag"
    assert subprocess.run(["sh", script], cwd=root, env=env).returncode != 0
print("GitOps and chart checks passed")
