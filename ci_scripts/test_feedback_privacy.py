import unittest
from unittest.mock import patch

from ci_scripts import testflight_feedback_to_issues as sync


class FeedbackPrivacyTests(unittest.TestCase):
    def setUp(self):
        self.config = sync.Config("6761604666", "issuer", "key", "PRIVATE", "TOKEN", "ganesh47/mather")
        self.feedback = {"id": "safe-ref_123", "attributes": {
            "comment": "My daughter Asha lives at 12 Hill Road", "notes": "PRIVATE NOTES",
            "screenshots": [{"url": "https://tf-feedback.itunes.apple.com/private?Signature=SECRET"}],
            "deviceModel": "PRIVATE DEVICE", "incidentId": "PRIVATE INCIDENT", "locale": "PRIVATE LOCALE",
        }, "relationships": {"build": {"data": {"type": "builds", "id": "b"}}},
            "_included_map": {("builds", "b"): {"attributes": {"version": "169"}}}}

    def test_only_allowlisted_references_are_published_for_both_kinds(self):
        for kind in ("crash", "screenshot"):
            with self.subTest(kind=kind), patch.object(sync, "github_request", side_effect=AssertionError("Must not fetch logs")):
                body = sync.build_issue_body(self.config, self.feedback, kind)
                self.assertIn("Build number: 169", body)
                self.assertIn("<!-- ASC Feedback ID: safe-ref_123 -->", body)
                for secret in ("Asha", "Hill Road", "PRIVATE", "Signature=", "tf-feedback.itunes", "SECRET", "!["):
                    self.assertNotIn(secret, body)

    def test_versions_cannot_inject_markdown_or_urls(self):
        self.feedback["_included_map"][("builds", "b")]["attributes"]["version"] = "1\n![photo](https://private)"
        body = sync.build_issue_body(self.config, self.feedback, "screenshot")
        self.assertIn("Build number: unknown", body)
        self.assertNotIn("https://private", body)

    def test_invalid_ids_and_kinds_are_rejected(self):
        for ref in ("name@example.com", "ref\nPRIVATE", "<script>", "a" * 129):
            self.feedback["id"] = ref
            with self.assertRaises(ValueError):
                sync.build_issue_body(self.config, self.feedback, "screenshot")
        with self.assertRaises(ValueError):
            sync.build_issue_title({"id": "safe"}, "PRIVATE")

    def test_existing_crash_issues_never_receive_automatic_diagnostics(self):
        with patch.object(sync, "github_request", side_effect=AssertionError("Must not write diagnostics")):
            self.assertFalse(sync.update_existing_crash_issue_if_possible(self.config, feedback=self.feedback,
                issue={"number": 1, "state": "open", "body": "existing"}))


if __name__ == "__main__":
    unittest.main()
