"""Public, credential-free source gate for an opt-in Xcode Cloud release workflow."""
import json
import os
import re
import subprocess
from urllib.parse import quote
from urllib.request import Request, urlopen

from ci_scripts.resolve_cloud_release_tag import release_tag_for_commit

REPOSITORY_URL = "https://github.com/ganesh47/mather.git"
REQUIRED_CHECKS = ("Build & Test", "Security regression checks", "Secret scan")


def require_success(checks, name, sha):
    trusted = [check for check in checks if check.get("name") == name
               and check.get("head_sha") == sha
               and (check.get("app") or {}).get("id") == 15368
               and (check.get("app") or {}).get("slug") == "github-actions"]
    if not trusted:
        raise ValueError(f"Missing trusted {name} check for the exact release source")
    latest = max(trusted, key=lambda check: check["id"])
    if latest.get("status") != "completed" or latest.get("conclusion") != "success":
        raise ValueError(f"Latest {name} check has not succeeded")


def public_checks(sha, name):
    url = (f"https://api.github.com/repos/ganesh47/mather/commits/{sha}/check-runs"
           f"?check_name={quote(name, safe='')}&per_page=100")
    request = Request(url, headers={"Accept": "application/vnd.github+json",
                                   "User-Agent": "mather-cloud-release-gate",
                                   "X-GitHub-Api-Version": "2022-11-28"})
    # No token, custom callback or cloud-stored GitHub secret is needed for public reads.
    with urlopen(request, timeout=30) as response:
        payload = response.read(1_000_001)
    if len(payload) > 1_000_000:
        raise ValueError("Unexpectedly large GitHub check response")
    return json.loads(payload)["check_runs"]


def verify():
    tag = os.environ.get("CI_TAG", "")
    if not re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag):
        raise ValueError("Pull release builds require an explicit semantic-version CI_TAG")
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True, timeout=15).strip()
    if not re.fullmatch(r"[0-9a-f]{40}", head):
        raise ValueError("Invalid release source commit")
    refs = subprocess.check_output(
        ["git", "ls-remote", "--tags", REPOSITORY_URL, f"refs/tags/{tag}", f"refs/tags/{tag}^{{}}"],
        text=True, timeout=60)
    release_tag_for_commit(head, refs, tag)
    subprocess.run(["git", "fetch", "--no-tags", REPOSITORY_URL, "refs/heads/main"],
                   check=True, capture_output=True, timeout=60)
    subprocess.run(["git", "merge-base", "--is-ancestor", head, "FETCH_HEAD"],
                   check=True, capture_output=True, timeout=15)
    for name in REQUIRED_CHECKS:
        require_success(public_checks(head, name), name, head)
    print(f"Verified protected release source {tag} at {head}")


if __name__ == "__main__":
    try:
        verify()
    except (ValueError, KeyError, TypeError, OSError, subprocess.SubprocessError):
        raise SystemExit("Release source verification failed; refusing the Cloud build") from None
