"""Offline checks for IAM templates and optional private drafts. Never echo identifiers."""
import json
from fnmatch import fnmatchcase
from pathlib import Path
import re
import sys
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from prepare_iam import NAMES, ROLE, render, save


def check(account, docs):
    role = f"arn:aws:iam::{account}:role/{ROLE}"
    user = f"arn:aws:iam::{account}:user/ecr-user"
    assert set(docs) == {*NAMES, "trust"}
    assert json.loads(docs["trust"])["Statement"] == [
        dict(Effect="Allow", Principal={"AWS": user}, Action="sts:AssumeRole")]
    grants = []
    for name in NAMES:
        for rule in json.loads(docs[name])["Statement"]:
            targets = rule["Resource"]
            targets = targets if isinstance(targets, list) else [targets]
            for action in rule["Action"]:
                assert "*" not in action
                if action.startswith("sts:"):
                    grants.append((name, action, targets))
                if action.startswith("iam:"):
                    assert not any(fnmatchcase(role, pattern) for pattern in targets)
                if action == "eks:CreateAccessEntry":
                    assert rule["Condition"]["StringEquals"] == {
                        "eks:principalArn": role, "eks:accessEntryType": "STANDARD"}
                if action == "eks:AssociateAccessPolicy":
                    assert targets == [f"arn:aws:eks:us-west-2:{account}:access-entry/lesson-7/role/{account}/{ROLE}/*"]
                    assert rule["Condition"]["StringEquals"] == {
                        "eks:accessScope": "cluster",
                        "eks:policyArn": "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"}
    assert grants == [("roles", "sts:AssumeRole", [role])]


def private(root):
    folder = root / ".local/iam"
    trust = folder / "trust" / (ROLE + ".json")
    caller = json.loads(trust.read_text())["Statement"][0]["Principal"]["AWS"]
    account = caller.split(":")[4]
    bucket = re.search(r"neoversity-lesson-7-[a-z0-9]{12,32}",
                       (folder / "lesson-7-storage.json").read_text())[0]
    docs = render(account, caller, bucket)
    assert len(list(folder.rglob("*.json"))) == 6
    for name, text in docs.items():
        path = trust if name == "trust" else folder / f"lesson-7-{name}.json"
        assert not path.is_symlink() and path.stat().st_mode & 0o777 == 0o600
        assert path.read_text() == text
    check(account, docs)


account = "0" * 12
caller = f"arn:aws:iam::{account}:user/ecr-user"
bucket = "neoversity-lesson-7-" + "x" * 24
for args in [("bad", caller, bucket), (account, caller, "../"),
             (account, caller.replace("user/ecr-user", "root"), bucket),
             (account, caller + "-other", bucket), ("1" * 12, caller, bucket)]:
    try:
        render(*args)
    except ValueError:
        continue
    raise AssertionError("Invalid input accepted")
with TemporaryDirectory() as tmp:
    root = Path(tmp)
    docs = render(account, caller, bucket)
    save(root, docs)
    private(root)
    try:
        save(root, docs)
    except FileExistsError:
        pass
    else:
        raise AssertionError("Overwrite allowed")
if sys.argv[1:] == ["--private"]:
    private(Path.cwd())
print("OK: JSON, limits, 0600, identity, trust, single role, EKS scope and no overwrite")
