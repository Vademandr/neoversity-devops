"""Generate private drafts using only STS GetCallerIdentity. Never print identifiers."""
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
NAMES = ("storage", "network", "registry", "cluster", "roles")
ROLE = "lesson-7-kube-admin"


def render(account, caller, bucket):
    if not re.fullmatch(r"[0-9]{12}", account) or caller != f"arn:aws:iam::{account}:user/ecr-user":
        raise ValueError
    if not re.fullmatch(r"neoversity-lesson-7-[a-z0-9]{12,32}", bucket):
        raise ValueError
    docs = {}
    for name in (*NAMES, "trust"):
        path = ROOT / ("trust/" + ROLE if name == "trust" else "policies/" + name)
        text = path.with_suffix(".json").read_text().replace("<ACCOUNT_ID>", account)
        text = text.replace("<BUCKET_NAME>", bucket)
        doc = json.loads(text)
        limit = 2048 if name == "trust" else 6144
        if "<" in text or ">" in text or len(json.dumps(doc, separators=(",", ":"))) > limit:
            raise ValueError
        if doc["Version"] != "2012-10-17" or not doc["Statement"]:
            raise ValueError
        if name == "trust":
            if doc["Statement"] != [dict(Effect="Allow", Principal={"AWS": caller}, Action="sts:AssumeRole")]:
                raise ValueError
        docs[name] = text
    return docs


def save(root, docs):
    local = root / ".local"
    if local.is_symlink():
        raise ValueError
    local.mkdir(mode=0o700, exist_ok=True)
    target = local / "iam"
    target.mkdir(mode=0o700, exist_ok=False)
    for name, body in docs.items():
        path = target / ("lesson-7-" + name + ".json")
        if name == "trust":
            path = target / "trust" / (ROLE + ".json")
            path.parent.mkdir(mode=0o700)
        with os.fdopen(os.open(path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600), "w") as f:
            f.write(body)


if __name__ == "__main__":
    os.umask(0o077)
    try:
        if (ROOT / ".local/iam").exists():
            sys.exit("Drafts already exist. No overwrite.")
        result = subprocess.run(
            ["aws", "sts", "get-caller-identity", "--region", "us-west-2", "--output", "json"],
            env=dict(os.environ, AWS_IGNORE_CONFIGURED_ENDPOINT_URLS="true", AWS_PAGER="",
                     AWS_EC2_METADATA_DISABLED="true", AWS_MAX_ATTEMPTS="1", AWS_CLI_AUTO_PROMPT="off"),
            check=True, capture_output=True, timeout=25)
        identity = json.loads(result.stdout)
        save(ROOT, render(identity["Account"], identity["Arn"],
                          "neoversity-lesson-7-" + secrets.token_hex(12)))
    except (ValueError, KeyError, OSError, subprocess.SubprocessError):
        sys.exit("Stopped. Check STS, exact ecr-user identity, templates and local permissions.")
    print("Five policies and a separate trust document saved privately.")
