"""Reject release refs outside reviewed trunk or without successful build checks."""
import json
import os
import re
import subprocess
from urllib.parse import quote

REQUIRED_CHECKS = ('Build & Test', 'Security regression checks', 'Secret scan')


def verify(tag, repo):
    if repo != 'ganesh47/mather':
        raise ValueError('Release verification is scoped to the Mather repository')
    if not re.fullmatch(r'v[0-9]+\.[0-9]+\.[0-9]+', tag):
        raise ValueError('Release ref must be an existing semantic version tag')
    subprocess.run(['git', 'fetch', 'origin', 'main', f'refs/tags/{tag}:refs/tags/{tag}'], check=True)
    sha = subprocess.check_output(['git', 'rev-parse', f'{tag}^{{commit}}'], text=True).strip()
    subprocess.run(['git', 'merge-base', '--is-ancestor', sha, 'origin/main'], check=True)
    for name in REQUIRED_CHECKS:
        endpoint = f'repos/{repo}/commits/{sha}/check-runs?check_name={quote(name, safe="")}&per_page=100'
        checks = json.loads(subprocess.check_output(['gh', 'api', endpoint], text=True))
        trusted = [check for check in checks['check_runs'] if check.get('name') == name
                   and check.get('head_sha') == sha
                   and check.get('app', {}).get('id') == 15368
                   and check.get('app', {}).get('slug') == 'github-actions']
        latest = max(trusted, key=lambda check: check['id']) if trusted else None
        if not latest or latest.get('status') != 'completed' or latest.get('conclusion') != 'success':
            raise ValueError(f'The exact tagged commit must have a successful {name} check')
    print(f'Verified reviewed trunk release {tag} at {sha}')
    return sha


if __name__ == '__main__':
    verify(os.environ['RELEASE_TAG'], os.environ['GITHUB_REPOSITORY'])
