"""Run only after explicit approval against the isolated lesson-7 cluster."""
import json
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / ".local/kubeconfig"
NAME = "lesson-7"
JOB = "lab-hpa-check"
# No variable URL, proxy, redirects, public DNS or credentials.
LOAD = """
set -eu
worker() {
  end=$(($(date +%s) + $1))
  while [ "$(date +%s)" -lt "$end" ]; do
    curl -fsS --noproxy '*' --max-time 2 -o /dev/null -H 'Host: localhost' http://lab-web.lesson-7.svc.cluster.local/ || exit 1
    sleep 0.1
  done
}
for count in 1 2 4 6 4 2 1; do
  pids=""
  for i in $(seq 1 "$count"); do
    worker 30 &
    pids="$pids $!"
  done
  for pid in $pids; do wait "$pid" || exit 1; done
done
"""


def kube(*args, body=None):
    cmd = ["kubectl", "--kubeconfig", str(CONFIG), "--namespace", NAME,
           "--request-timeout=8s", *args]
    return subprocess.run(cmd, input=body, text=True, capture_output=True,
                          timeout=12, check=True).stdout.strip()


def get(kind, name):
    return json.loads(kube("get", kind, name, "-o", "json"))


def record(out, start, samples):
    hpa = get("hpa", "lab-web")
    status = hpa.get("status", {})
    cpu = next((m["resource"]["current"].get("averageUtilization")
                for m in status.get("currentMetrics", [])
                if m.get("resource", {}).get("name") == "cpu"), None)
    if cpu is None and not samples:
        sys.exit("CPU metrics unavailable")
    sample = dict(seconds=int(time.monotonic() - start), cpu=cpu,
                  current=status["currentReplicas"], desired=status["desiredReplicas"])
    samples.append(sample)
    print(json.dumps(sample), file=out, flush=True)


def events():
    data = json.loads(kube("get", "events", "--field-selector",
                           "involvedObject.kind=HorizontalPodAutoscaler,involvedObject.name=lab-web",
                           "-o", "json"))
    return {e["metadata"]["uid"]: (e.get("count") or 1, e.get("lastTimestamp") or e.get("eventTime"))
            for e in data["items"] if e["reason"] == "SuccessfulRescale"}


def main():
    if sys.argv[1:] != ["--approved-lesson-7"] or not CONFIG.is_file() or CONFIG.is_symlink():
        sys.exit("Explicit approval and isolated kubeconfig required")
    if kube("config", "current-context") != NAME:
        sys.exit("Wrong context")
    cluster = kube("config", "view", "--minify", "-o", "jsonpath={.clusters[0].name}")
    if not cluster.startswith("arn:aws:eks:us-west-2:") or not cluster.endswith(":cluster/lesson-7"):
        sys.exit("Wrong cluster")
    service = get("service", "lab-web")["spec"]
    hpa = get("hpa", "lab-web")["spec"]
    if (service["selector"] != {"app.kubernetes.io/instance": "lab",
                                "app.kubernetes.io/component": "web"}
            or service["type"] != "LoadBalancer" or hpa["scaleTargetRef"]["name"] != "lab-web"
            or (hpa["minReplicas"], hpa["maxReplicas"]) != (2, 6)
            or hpa["metrics"][0]["resource"]["name"] != "cpu"
            or hpa["metrics"][0]["resource"]["target"]["averageUtilization"] != 70):
        sys.exit("Unexpected Service or HPA")
    spec = {"activeDeadlineSeconds": 255, "backoffLimit": 0, "ttlSecondsAfterFinished": 600,
            "template": {"spec": {"automountServiceAccountToken": False, "restartPolicy": "Never",
                "containers": [{"name": "load", "image": "curlimages/curl:8.14.1",
                                "command": ["sh", "-ec", LOAD],
                                "resources": {"limits": {"cpu": "250m", "memory": "128Mi"}}}]}}}
    manifest = dict(apiVersion="batch/v1", kind="Job", metadata={"name": JOB, "namespace": NAME}, spec=spec)
    start = time.monotonic()
    samples = []
    before = events()
    os.umask(0o077)
    with (ROOT / ".local" / time.strftime("hpa-%Y%m%d-%H%M%S.jsonl")).open("x") as out:
        record(out, start, samples)
        kube("create", "-f", "-", body=json.dumps(manifest))
        try:
            while time.monotonic() - start < 270:
                time.sleep(15)
                record(out, start, samples)
                status = get("job", JOB).get("status", {})
                if status.get("failed"):
                    sys.exit("Job failed, discard partial result")
                if status.get("succeeded"):
                    break
            else:
                sys.exit("Deadline reached, discard partial result")
        finally:
            kube("delete", "job", JOB, "--ignore-not-found", "--wait=false")
        for _ in range(24):
            time.sleep(15)
            record(out, start, samples)
        replicas = [s["current"] for s in samples]
        changes = [{"count": count - before.get(key, (0,))[0], "time": stamp}
                   for key, (count, stamp) in events().items() if before.get(key, (0,))[0] < count]
        summary = dict(minObserved=min(replicas), maxObserved=max(replicas),
                       over70=any((s["cpu"] or 0) > 70 for s in samples),
                       missing=sum(s["cpu"] is None for s in samples), scalingEvents=changes)
        print(json.dumps(summary), file=out)
        print(json.dumps(summary))


if __name__ == "__main__":
    main()
