"""Check templates against downloaded AWS Service Authorization Reference files."""
import json
import re
import sys
from pathlib import Path

directory = Path(sys.argv[1])
actions = set()
errors = []
refs = {}
for path in sorted(Path("policies").glob("*.json")):
    doc = json.loads(path.read_text())
    assert len(json.dumps(doc, separators=(",", ":"))) < 6144
    for statement in doc["Statement"]:
        resources = statement["Resource"]
        if isinstance(resources, str):
            resources = [resources]
        for action in statement["Action"]:
            actions.add(action)
            service, name = action.split(":")
            if service not in refs:
                refs[service] = json.loads((directory / (service + ".json")).read_text())
            ref = refs[service]
            spec = next((a for a in ref["Actions"] if a["Name"] == name), None)
            if not spec or "*" in action:
                errors.append(action)
                continue
            types = {r["Name"]: r for r in spec.get("Resources", [])}
            for arn in resources:
                if arn == "*":
                    if types or "Condition" not in statement:
                        errors.append((action, arn))
                    continue
                matches = []
                for item in ref["Resources"]:
                    if item["Name"] not in types:
                        continue
                    for fmt in item["ARNFormats"]:
                        pattern = re.sub(r"\$\{[^}]+\}", ".+", fmt)
                        if re.fullmatch(pattern, arn):
                            matches.append(item)
                if not matches:
                    errors.append((action, arn, list(types)[:4]))
                keys = set(spec.get("ActionConditionKeys", []))
                for item in matches:
                    keys.update(item.get("ConditionKeys", []))
                    keys.update(types[item["Name"]].get("ConditionKeys", []))
                for op in statement.get("Condition", {}).values():
                    for key in op:
                        if not key.startswith("aws:") and key not in keys:
                            errors.append((action, key))
print(len(actions), "unique actions,", len(errors), "errors")
for error in errors:
    print(error)
if errors:
    sys.exit(1)

# Compare every AWS CLI operation documented for the operator with the five grants.
operator = set()
for name in ("storage", "network", "registry", "cluster", "roles"):
    rules = json.loads(Path(f"policies/{name}.json").read_text())["Statement"]
    for rule in rules:
        operator.update(rule["Action"])
        if any(a.startswith("elasticloadbalancing:") for a in rule["Action"]):
            assert rule["Condition"] == {"StringEquals": {"aws:RequestedRegion": "us-west-2"}}
assert not operator.intersection({"iam:CreatePolicy", "iam:CreatePolicyVersion",
                                  "iam:AttachUserPolicy", "iam:DeletePolicy"})
aliases = {"elbv2": "elasticloadbalancing", "s3api": "s3"}
special = {("eks", "wait"): "DescribeCluster", ("eks", "update-kubeconfig"): "DescribeCluster",
           ("ecr", "get-login-password"): "GetAuthorizationToken"}
commands = re.findall(r"\baws ([a-z0-9]+) ([a-z-]+)", Path("README.md").read_text())
for service, command in commands:
    method = special.get((service, command), "".join(x.title() for x in command.split("-")))
    action = aliases.get(service, service) + ":" + method
    assert action in operator, action
assert "elasticloadbalancing" in refs and commands
print(len(commands), "README AWS command occurrences covered by operator templates")
assert "sts" in refs and "sts:AssumeRole" in operator
assert {a for a in operator if a.startswith("sts:")} == {"sts:AssumeRole"}
assert "sts:AssumeRole" == json.loads(Path("trust/lesson-7-kube-admin.json").read_text())["Statement"][0]["Action"]
