import json
import subprocess
import unittest
from unittest.mock import patch
from ci_scripts.verify_release_source import verify


class ReleaseSourceTests(unittest.TestCase):
    def test_rejects_injected_or_non_version_refs_before_running_commands(self):
        with patch('ci_scripts.verify_release_source.subprocess.run') as run:
            for tag in ('main', 'v1.2.3\nPRIVATE', 'v1.2.3$(id)', '--all', 'v1.2'):
                with self.assertRaises(ValueError):
                    verify(tag, 'ganesh47/mather')
            run.assert_not_called()

    def test_non_trunk_commit_stops_before_any_release_checks(self):
        with patch('ci_scripts.verify_release_source.subprocess.run', side_effect=[None, subprocess.CalledProcessError(1, 'git')]), \
             patch('ci_scripts.verify_release_source.subprocess.check_output', return_value='a' * 40) as output:
            with self.assertRaises(subprocess.CalledProcessError):
                verify('v1.2.3', 'ganesh47/mather')
            self.assertEqual(output.call_count, 1)

    def test_requires_latest_successful_check_from_github_actions_for_exact_commit(self):
        for conclusion in ('failure', None, 'cancelled', 'success'):
            checks = {'check_runs': [
                {'id': 1, 'name': 'Build & Test', 'app': {'slug': 'github-actions'}, 'conclusion': 'success'},
                {'id': 2, 'name': 'Build & Test', 'app': {'slug': 'github-actions'}, 'conclusion': conclusion},
                {'id': 3, 'name': 'Build & Test', 'app': {'slug': 'untrusted'}, 'conclusion': 'success'}]}
            with patch('ci_scripts.verify_release_source.subprocess.run'), \
                 patch('ci_scripts.verify_release_source.subprocess.check_output', side_effect=['a' * 40, json.dumps(checks)]) as output:
                if conclusion == 'success':
                    verify('v1.2.3', 'ganesh47/mather')
                else:
                    with self.assertRaises(ValueError):
                        verify('v1.2.3', 'ganesh47/mather')
                self.assertIn('/' + 'a' * 40 + '/check-runs', output.call_args.args[0][-1])


if __name__ == '__main__':
    unittest.main()
