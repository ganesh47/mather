#!/usr/bin/env python3
"""Remove raw sections from robot-generated TestFlight issues without printing private content."""
import argparse
import json
import re
import subprocess
import time


def api(path, payload=None):
    cmd = ["gh", "api", path]
    if payload is not None:
        cmd += ["--method", "PATCH", "--input", "-"]
    result = subprocess.run(cmd, input=json.dumps(payload) if payload is not None else None,
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout)



def update_batch(updates):
    declarations = ", ".join(f"$input{i}: UpdateIssueInput!" for i in range(len(updates)))
    fields = " ".join(f"issue{i}: updateIssue(input: $input{i}) {{ issue {{ id }} }}" for i in range(len(updates)))
    payload = {"query": "mutation(" + declarations + ") { " + fields + " }",
               "variables": {f"input{i}": {"id": issue_id, "body": body} for i, (issue_id, body) in enumerate(updates)}}
    result = subprocess.run(["gh", "api", "graphql", "--input", "-"], input=json.dumps(payload),
                            capture_output=True, text=True, check=True)
    response = json.loads(result.stdout)
    if response.get("errors") or len(response.get("data", {})) != len(updates):
        raise RuntimeError("Feedback cleanup mutation was not fully confirmed; rerun safely")
    # Limit content mutations as well as HTTP requests; no private bodies are logged.
    time.sleep(8.5)


def scrub(body):
    for heading in ("Feedback", "Screenshots", "Crash context", "Privacy-safe crash log summary"):
        body = re.sub(r"(?ms)^## " + re.escape(heading) + r"\n.*?(?=^## |\Z)",
            f"## {heading}\nRaw feedback is kept privately in App Store Connect.\n\n", body)
    body = re.sub(r"https://tf-feedback\.itunes\.apple\.com/[^\s)<>]+", "[private feedback URL removed]", body)
    body = body.replace("Screenshots embedded here use temporary signed Apple feedback URLs and may expire.",
                        "Raw screenshots and signed feedback URLs are not published here.")
    return body


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    page, changed, reviewed = 1, 0, 0
    pending = []
    while True:
        issues = api(f"repos/ganesh47/mather/issues?state=all&labels=source:testflight&per_page=100&page={page}")
        for issue in issues:
            body = issue.get("body") or ""
            if issue.get("user", {}).get("login") != "github-actions[bot]" or "<!-- ASC Feedback Sync -->" not in body:
                continue
            reviewed += 1
            updated = scrub(body)
            if updated != body:
                if args.apply:
                    pending.append((issue["node_id"], updated))
                    if len(pending) == 10:
                        update_batch(pending)
                        pending.clear()
                changed += 1
                if args.apply and changed % 50 == 0:
                    print(f"Scrubbed {changed} automated issue bodies", flush=True)
        if len(issues) < 100:
            break
        page += 1
    if args.apply and pending:
        update_batch(pending)
    print(f"Reviewed {reviewed} automated issues; {'scrubbed' if args.apply else 'would scrub'} {changed}. No private bodies were logged.")


if __name__ == "__main__":
    main()
