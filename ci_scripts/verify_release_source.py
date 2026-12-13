"""Reject release refs outside reviewed trunk or without successful build checks."""
import json
import os
import re
import subprocess


def verify(tag, repo):
    if not re.fullmatch(r'v[0-9]+\.[0-9]+\.[0-9]+', tag):
        raise ValueError('Release ref must be an existing semantic version tag')
    subprocess.run(['git', 'fetch', 'origin', 'main', f'refs/tags/{tag}:refs/tags/{tag}'], check=True)
    sha = subprocess.check_output(['git', 'rev-parse', f'{tag}^{{commit}}'], text=True).strip()
    subprocess.run(['git', 'merge-base', '--is-ancestor', sha, 'origin/main'], check=True)
    checks = json.loads(subprocess.check_output(['gh', 'api', f'repos/{repo}/commits/{sha}/check-runs?check_name=Build%20%26%20Test&per_page=100'], text=True))
    builds = [c for c in checks['check_runs'] if c['name'] == 'Build & Test' and c.get('app', {}).get('slug') == 'github-actions']
    if not builds or max(builds, key=lambda c: c['id'])['conclusion'] != 'success':
        raise ValueError('The exact tagged commit must have a successful Build & Test check')
    print(f'Verified reviewed trunk release {tag} at {sha}')


if __name__ == '__main__':
    verify(os.environ['RELEASE_TAG'], os.environ['GITHUB_REPOSITORY'])
