"""Observe Apple's existing GitHub archive checks without an Apple credential."""
import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import re
import subprocess
import time
from urllib.parse import urlsplit

REPOSITORY = "ganesh47/mather"
APPLE_APP_ID = 117084
WORKFLOW = "Math & Play - CI TestFlight Export"
CHECKS = {platform: f"Mather | {WORKFLOW} | Archive - {platform}"
          for platform in ("iOS", "tvOS")}
VERSION_TAG = re.compile(r"v[0-9]+\.[0-9]+\.[0-9]+")
SHA = re.compile(r"[0-9a-f]{40}")
BUILD_PATH = re.compile(
    r"/teams/3b9b5368-9d65-455e-8338-f2c8223a11f0/apps/6761604666/ci/builds/"
    r"([0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})/action/"
    r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}"
)


def tag_commit(tag):
    if not VERSION_TAG.fullmatch(tag):
        raise ValueError("Use a semantic-version tag such as v2.15.0")
    subprocess.run(["git", "fetch", "--no-tags", "origin", f"refs/tags/{tag}"],
                   check=True, capture_output=True, timeout=60)
    sha = subprocess.check_output(["git", "rev-parse", "FETCH_HEAD^{commit}"],
                                  text=True, timeout=15).strip()
    if not SHA.fullmatch(sha):
        raise ValueError("Git did not resolve an exact source commit")
    return sha


def github_checks(sha):
    if not SHA.fullmatch(sha):
        raise ValueError("Invalid source commit")
    checks = []
    for page in range(1, 21):
        endpoint = (f"repos/{REPOSITORY}/commits/{sha}/check-runs"
                    f"?app_id={APPLE_APP_ID}&filter=all&per_page=100&page={page}")
        result = subprocess.run(["gh", "api", endpoint], capture_output=True,
                                text=True, timeout=30)
        if result.returncode:
            raise ValueError("Cannot read GitHub checks; no successful result assumed")
        batch = json.loads(result.stdout)["check_runs"]
        checks.extend(batch)
        if len(batch) < 100:
            return checks
    raise ValueError("Too many checks to establish the latest Cloud run safely")


def timestamp(value):
    if value.isdigit():
        return int(value)
    parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if parsed.tzinfo is None:
        raise ValueError("An explicit UTC offset is required")
    return parsed.timestamp()


def archive_status(checks, sha, since=None):
    """Use only the latest observed build, never one success from each of two builds."""
    candidates = []
    for check in checks:
        app = check.get("app") or {}
        if (app.get("id") != APPLE_APP_ID or app.get("slug") != "xcode-cloud"
                or (app.get("owner") or {}).get("login") != "apple"
                or check.get("head_sha") != sha or check.get("name") not in CHECKS.values()):
            continue
        url = urlsplit(check.get("details_url") or "")
        match = BUILD_PATH.fullmatch(url.path)
        if (url.scheme != "https" or url.netloc != "appstoreconnect.apple.com"
                or url.query or url.fragment or not match):
            raise ValueError("Unexpected Apple check link; refusing to publish it")
        if type(check.get("id")) is not int or check["id"] <= 0:
            raise ValueError("Invalid Apple check identifier")
        # A new tag may reuse an older commit. Historical success must not make its
        # new Actions run green before Apple has started new archives.
        if since is not None and (not check.get("started_at")
                                  or timestamp(check["started_at"]) < since):
            continue
        candidates.append((check, match[1]))
    if not candidates:
        return "pending", {}
    latest_build = max(candidates, key=lambda item: item[0]["id"])[1]
    selected = {}
    for platform, name in CHECKS.items():
        matches = [check for check, build in candidates
                   if build == latest_build and check["name"] == name]
        if matches:
            selected[platform] = max(matches, key=lambda check: check["id"])
    for check in selected.values():
        if check.get("status") == "completed" and check.get("conclusion") != "success":
            return "failure", selected
        if check.get("status") not in ("queued", "in_progress", "completed"):
            raise ValueError("Unexpected Apple check state")
    if len(selected) == len(CHECKS) and all(
            check.get("status") == "completed" for check in selected.values()):
        return "success", selected
    return "pending", selected


def summary(tag, sha, outcome, selected):
    # Tag/SHA were validated and links were allowlisted; never render check output/logs.
    lines = ["## Xcode Cloud archive checks", "",
             f"Tag reference: `{tag}`", f"Source: [{sha}](https://github.com/{REPOSITORY}/commit/{sha})",
             f"Archive status: **{outcome}**", "",
             "| Platform | Archive check | Details |", "| --- | --- | --- |"]
    for platform in CHECKS:
        check = selected.get(platform)
        state = ("success" if check and check.get("conclusion") == "success"
                 and check.get("status") == "completed" else
                 "failed" if check and check.get("status") == "completed" else "pending")
        link = f"[Open Xcode Cloud]({check['details_url']})" if check else "Waiting for Apple"
        lines.append(f"| {platform} | {state} | {link} |")
    lines.extend(["", "Both archive checks must belong to the same Cloud build.", "",
                  "These are checks for the source commit. A green result does not confirm "
                  "the tag/version metadata, TestFlight processing or tester delivery. "
                  "Verify the Cloud post-actions and TestFlight build in App Store Connect."])
    return "\n".join(lines) + "\n"


def monitor(tag, timeout_seconds=3600, interval=60):
    if os.environ.get("GITHUB_REPOSITORY", REPOSITORY) != REPOSITORY:
        raise ValueError("This observer is scoped to the Mather repository")
    sha = tag_commit(tag)
    since = None
    if os.environ.get("GITHUB_EVENT_NAME") == "push":
        # GitHub supplies this from the push event, not the runner's queue time.
        since = timestamp(os.environ.get("CLOUD_OBSERVE_SINCE", "")) - 300
    deadline = time.monotonic() + timeout_seconds
    while True:
        outcome, selected = archive_status(github_checks(sha), sha, since)
        report = summary(tag, sha, outcome, selected)
        if path := os.environ.get("GITHUB_STEP_SUMMARY"):
            Path(path).write_text(report, encoding="utf-8")
        print(f"Xcode Cloud archive status: {outcome}", flush=True)
        if outcome != "pending":
            return 0 if outcome == "success" else 1
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            print("Timed out waiting for both Apple archive checks; release delivery is unconfirmed.")
            return 1
        time.sleep(min(interval, remaining))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tag", required=True)
    parser.add_argument("--timeout-seconds", type=int, default=3600)
    args = parser.parse_args()
    if not 0 <= args.timeout_seconds <= 4800:
        parser.error("timeout-seconds must be between 0 and 4800")
    try:
        return monitor(args.tag, args.timeout_seconds)
    except (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError):
        # API/error bodies can contain diagnostics; do not copy them into public logs.
        message = "Could not verify Xcode Cloud archive checks; delivery remains unconfirmed."
        print(message)
        if path := os.environ.get("GITHUB_STEP_SUMMARY"):
            Path(path).write_text(message + "\n", encoding="utf-8")
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
