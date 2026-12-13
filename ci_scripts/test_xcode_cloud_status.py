import copy
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from ci_scripts import xcode_cloud_status as status

HEAD = "a" * 40
BUILD_A = "c6ef52f9-0f34-48c8-b5a7-c99ae2de647c"
BUILD_B = "d6ef52f9-0f34-48c8-b5a7-c99ae2de647c"


def check(platform="iOS", identifier=1, build=BUILD_A, conclusion="success"):
    return {"id": identifier, "name": status.CHECKS[platform], "head_sha": HEAD,
            "app": {"id": 117084, "slug": "xcode-cloud", "owner": {"login": "apple"}},
            "status": "completed", "conclusion": conclusion, "started_at": "2026-12-13T10:00:00Z",
            "details_url": "https://appstoreconnect.apple.com/teams/"
            "3b9b5368-9d65-455e-8338-f2c8223a11f0/apps/6761604666/ci/builds/"
            f"{build}/action/9f6a26f5-9079-49bc-8ec3-346e3dd0f9dc"}


class CloudStatusTests(unittest.TestCase):
    def test_requires_both_archives_in_one_run(self):
        self.assertEqual(status.archive_status([check()], HEAD)[0], "pending")
        self.assertEqual(status.archive_status([check(), check("tvOS", 2)], HEAD)[0], "success")

    def test_never_combines_two_different_builds(self):
        result, selected = status.archive_status([check(), check("tvOS", 2, BUILD_B)], HEAD)
        self.assertEqual(result, "pending")
        self.assertEqual(set(selected), {"tvOS"})

    def test_new_failure_cannot_be_hidden_by_old_success(self):
        checks = [check(), check("tvOS", 2), check(identifier=3, build=BUILD_B, conclusion="failure")]
        self.assertEqual(status.archive_status(checks, HEAD)[0], "failure")

    def test_latest_attempt_pending_cannot_reuse_old_platform_success(self):
        current = check(identifier=3, build=BUILD_B)
        current.update(status="in_progress", conclusion=None)
        self.assertEqual(status.archive_status([check(), check("tvOS", 2), current], HEAD)[0], "pending")

    def test_wrong_app_owner_source_or_action_cannot_impersonate_archive(self):
        for key, value in [("app", {"id": 15368, "slug": "xcode-cloud", "owner": {"login": "apple"}}),
                           ("app", {"id": 117084, "slug": "xcode-cloud", "owner": {"login": "attacker"}}),
                           ("head_sha", "b" * 40), ("name", "Mather | Other workflow | Archive - iOS")]:
            forged = check()
            forged[key] = value
            self.assertEqual(status.archive_status([forged], HEAD), ("pending", {}))

    def test_refuses_signed_or_external_urls_in_public_summary(self):
        original = check()["details_url"]
        for link in [original + "?token=private", original + "#private",
                     original.replace("appstoreconnect.apple.com", "attacker.example"),
                     original.replace("https://", "http://"),
                     original.replace("https://", "https://secret@"),
                     original.replace("6761604666", "12345")]:
            current = check()
            current["details_url"] = link
            with self.assertRaises(ValueError):
                status.archive_status([current], HEAD)

    def test_skipped_cancelled_and_unknown_results_are_not_success(self):
        for conclusion in ("skipped", "cancelled", "neutral", "timed_out", None):
            self.assertEqual(status.archive_status([check(conclusion=conclusion)], HEAD)[0], "failure")

    def test_new_tag_does_not_reuse_old_success_for_same_sha(self):
        floor = status.timestamp("2026-12-13T11:00:00Z")
        self.assertEqual(status.archive_status([check(), check("tvOS", 2)], HEAD, floor), ("pending", {}))
        self.assertEqual(status.timestamp("1797156000"), 1797156000)
        with self.assertRaises(ValueError):
            status.timestamp("2026-12-13T11:00:00")

    def test_injected_tags_are_rejected_before_git(self):
        with patch.object(status.subprocess, "run") as run:
            for tag in ("main", "--all", "v1.2.3\nprivate", "v1.2.3$(id)"):
                with self.assertRaises(ValueError):
                    status.tag_commit(tag)
            run.assert_not_called()

    def test_timeout_is_failure_with_explicit_unconfirmed_summary(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "summary.md"
            with patch.dict(os.environ, {"GITHUB_STEP_SUMMARY": str(path)}, clear=True), \
                 patch.object(status, "tag_commit", return_value=HEAD), \
                 patch.object(status, "github_checks", return_value=[]):
                self.assertEqual(status.monitor("v1.2.3", 0), 1)
            self.assertIn("pending", path.read_text())
            self.assertIn("does not confirm", path.read_text())

    def test_api_failure_never_assumes_success_or_prints_response(self):
        result = subprocess.CompletedProcess([], 403, stdout="PRIVATE", stderr="PRIVATE")
        with patch.object(status.subprocess, "run", return_value=result):
            with self.assertRaisesRegex(ValueError, "Cannot read GitHub checks") as raised:
                status.github_checks(HEAD)
            self.assertNotIn("PRIVATE", str(raised.exception))

    def test_summary_uses_only_selected_metadata_not_check_output(self):
        current = copy.deepcopy(check())
        current["output"] = {"summary": "PRIVATE feedback"}
        _, selected = status.archive_status([current], HEAD)
        self.assertNotIn("PRIVATE", status.summary("v1.2.3", HEAD, "pending", selected))


if __name__ == "__main__":
    unittest.main()
