#!/usr/bin/env python3
"""Apply the reviewed publishing protections; requires repository administration via gh."""
import argparse
import json
from pathlib import Path
import subprocess


def api(path, *, method="GET", payload=None):
    result = subprocess.run(["gh", "api", path, "--method", method] + (["--input", "-"] if payload is not None else []),
        input=json.dumps(payload) if payload is not None else None, capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(f"GitHub {method} {path} failed: {result.stderr.strip()}")
    return json.loads(result.stdout) if result.stdout.strip() else None


def protection(checks, *, independent_review):
    return {"required_status_checks": {"strict": True, "contexts": checks}, "enforce_admins": True,
        "required_pull_request_reviews": {"dismiss_stale_reviews": True, "require_code_owner_reviews": False,
            "required_approving_review_count": 1 if independent_review else 0,
            "require_last_push_approval": independent_review},
        "restrictions": None, "required_linear_history": True, "allow_force_pushes": False,
        "allow_deletions": False, "required_conversation_resolution": True}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--evidence", type=Path, default=Path(".artifacts/security/github-controls.json"))
    args = parser.parse_args()
    plans = {"ganesh47/mather": ["Build & Test", "Security regression checks", "Secret scan"], "ganesh47/mather-content": ["validate"]}
    evidence = {}
    for repo, checks in plans.items():
        desired = protection(checks, independent_review=repo != "ganesh47/mather")
        if args.apply:
            api(f"repos/{repo}/branches/main/protection", method="PUT", payload=desired)
            api(f"repos/{repo}/private-vulnerability-reporting", method="PUT")
            api(f"repos/{repo}/actions/permissions/workflow", method="PUT", payload={
                "default_workflow_permissions": "read", "can_approve_pull_request_reviews": False})
            # These features are free for public repositories; no paid product is enabled.
            api(f"repos/{repo}", method="PATCH", payload={"security_and_analysis": {
                "secret_scanning": {"status": "enabled"},
                "secret_scanning_push_protection": {"status": "enabled"}}})
            rulesets = api(f"repos/{repo}/rulesets")
            if not any(rule["name"] == "Immutable published tags" for rule in rulesets):
                api(f"repos/{repo}/rulesets", method="POST", payload={"name": "Immutable published tags",
                    "target": "tag", "enforcement": "active", "bypass_actors": [],
                    "conditions": {"ref_name": {"include": ["~ALL"], "exclude": []}},
                    "rules": [{"type": "update"}, {"type": "deletion"}]})
            evidence[repo] = {"branch": api(f"repos/{repo}/branches/main/protection"),
                "rulesets": api(f"repos/{repo}/rulesets"),
                "vulnerability_reporting": api(f"repos/{repo}/private-vulnerability-reporting"),
                "workflow_permissions": api(f"repos/{repo}/actions/permissions/workflow")}
        else:
            evidence[repo] = {"desired_branch_protection": desired,
                              "immutable_tags": True, "private_reporting": True, "read_only_default_token": True}
    args.evidence.parent.mkdir(parents=True, exist_ok=True)
    args.evidence.write_text(json.dumps(evidence, indent=2) + "\n")
    print(f"{'Applied and verified' if args.apply else 'Prepared'} protections for {len(plans)} repositories; evidence: {args.evidence}")


if __name__ == "__main__":
    main()
