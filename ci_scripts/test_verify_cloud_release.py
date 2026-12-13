import os
import subprocess
import unittest
from unittest.mock import patch

from ci_scripts import verify_cloud_release as gate

HEAD = "a" * 40


def passing(name="Build & Test", identifier=1):
    return {"id": identifier, "name": name, "head_sha": HEAD,
            "app": {"id": 15368, "slug": "github-actions"},
            "status": "completed", "conclusion": "success"}


class CloudReleaseGateTests(unittest.TestCase):
    def test_explicit_version_tag_is_required_before_any_command(self):
        with patch.object(gate.subprocess, "check_output") as output:
            for tag in ("", "main", "v1.2.3\nprivate", "v1.2.3$(id)", "v1.2.3-dev"):
                with patch.dict(os.environ, {"CI_TAG": tag}), self.assertRaises(ValueError):
                    gate.verify()
            output.assert_not_called()

    def test_tag_must_match_exact_checkout(self):
        with patch.dict(os.environ, {"CI_TAG": "v1.2.3"}), \
             patch.object(gate.subprocess, "check_output", side_effect=[HEAD, f"{'b' * 40} refs/tags/v1.2.3\n"]), \
             patch.object(gate, "public_checks") as checks, self.assertRaises(ValueError):
            gate.verify()
        checks.assert_not_called()

    def test_non_trunk_source_stops_before_api(self):
        with patch.dict(os.environ, {"CI_TAG": "v1.2.3"}), \
             patch.object(gate.subprocess, "check_output", side_effect=[HEAD, f"{HEAD} refs/tags/v1.2.3\n"]), \
             patch.object(gate.subprocess, "run", side_effect=[None, subprocess.CalledProcessError(1, "git")]), \
             patch.object(gate, "public_checks") as checks, self.assertRaises(subprocess.CalledProcessError):
            gate.verify()
        checks.assert_not_called()

    def test_requires_all_build_and_security_checks(self):
        with patch.dict(os.environ, {"CI_TAG": "v1.2.3"}), \
             patch.object(gate.subprocess, "check_output", side_effect=[HEAD, f"{HEAD} refs/tags/v1.2.3\n"]), \
             patch.object(gate.subprocess, "run"), \
             patch.object(gate, "public_checks", side_effect=lambda sha, name: [passing(name)]) as checks:
            gate.verify()
        self.assertEqual([call.args[1] for call in checks.call_args_list], list(gate.REQUIRED_CHECKS))

    def test_stale_or_wrong_source_success_does_not_authorize_release(self):
        failed = passing(identifier=2)
        failed.update(conclusion="failure")
        other = passing(identifier=3)
        other["head_sha"] = "b" * 40
        with self.assertRaises(ValueError):
            gate.require_success([passing(), failed, other], "Build & Test", HEAD)
        for patch_values in ({"status": "in_progress"}, {"app": {"id": 9, "slug": "github-actions"}}):
            current = passing()
            current.update(patch_values)
            with self.assertRaises(ValueError):
                gate.require_success([current], "Build & Test", HEAD)

    def test_public_read_does_not_send_environment_credentials(self):
        response = unittest.mock.MagicMock()
        response.__enter__.return_value.read.return_value = b'{"check_runs": []}'
        with patch.dict(os.environ, {"GH_TOKEN": "PRIVATE", "GITHUB_TOKEN": "PRIVATE"}), \
             patch.object(gate, "urlopen", return_value=response) as request:
            self.assertEqual(gate.public_checks(HEAD, "Build & Test"), [])
        self.assertNotIn("authorization", {name.lower() for name, _ in request.call_args.args[0].header_items()})


if __name__ == "__main__":
    unittest.main()
