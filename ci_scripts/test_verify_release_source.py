import json
import subprocess
import unittest
from unittest.mock import patch
from ci_scripts.verify_release_source import REQUIRED_CHECKS, verify

HEAD = 'a' * 40


def build_check(name='Build & Test', identifier=1, conclusion='success', app_id=15368, sha=HEAD):
    return {'id': identifier, 'name': name, 'head_sha': sha,
            'app': {'id': app_id, 'slug': 'github-actions'},
            'status': 'completed', 'conclusion': conclusion}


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
            checks = {'check_runs': [build_check(), build_check(identifier=2, conclusion=conclusion),
                                     build_check(identifier=3, app_id=999),
                                     build_check(identifier=4, sha='b' * 40)]}
            responses = [HEAD, json.dumps(checks)] + [
                json.dumps({'check_runs': [build_check(name)]}) for name in REQUIRED_CHECKS[1:]]
            with patch('ci_scripts.verify_release_source.subprocess.run'), \
                 patch('ci_scripts.verify_release_source.subprocess.check_output', side_effect=responses) as output:
                if conclusion == 'success':
                    verify('v1.2.3', 'ganesh47/mather')
                else:
                    with self.assertRaises(ValueError):
                        verify('v1.2.3', 'ganesh47/mather')
                self.assertIn('/' + 'a' * 40 + '/check-runs', output.call_args.args[0][-1])

    def test_missing_security_checks_block_after_successful_build(self):
        with patch('ci_scripts.verify_release_source.subprocess.run'), \
             patch('ci_scripts.verify_release_source.subprocess.check_output', side_effect=[
                 HEAD, json.dumps({'check_runs': [build_check()]}), json.dumps({'check_runs': []})]), \
             self.assertRaisesRegex(ValueError, 'Security regression checks'):
            verify('v1.2.3', 'ganesh47/mather')

    def test_fork_repository_is_rejected_before_commands(self):
        with patch('ci_scripts.verify_release_source.subprocess.run') as run, self.assertRaises(ValueError):
            verify('v1.2.3', 'attacker/mather')
        run.assert_not_called()


if __name__ == '__main__':
    unittest.main()
