"""Guard the release trust boundary against reintroducing persistent CI credentials."""
from pathlib import Path
import re
import unittest


class CICredentialBoundaryTests(unittest.TestCase):
    def test_github_workflows_do_not_request_apple_credentials(self):
        root = Path(__file__).resolve().parents[1] / '.github' / 'workflows'
        forbidden = re.compile(r'APP_STORE_CONNECT_(?:PRIVATE_KEY|KEY_ID|ISSUER_ID)|ASC_PRIVATE_KEY', re.I)
        for path in root.glob('*.y*ml'):
            with self.subTest(workflow=path.name):
                self.assertIsNone(forbidden.search(path.read_text()),
                                  'Apple credential consumers must stay outside GitHub runners')

    def test_status_observer_has_no_inherited_or_named_secret_inputs(self):
        root = Path(__file__).resolve().parents[1]
        observer = (root / '.github/workflows/xcode-cloud-status.yml').read_text()
        self.assertNotRegex(observer, r'(?m)^\s*secrets\s*:')
        self.assertNotIn('secrets.', observer)
        for path in (root / '.github/workflows').glob('*.y*ml'):
            text = path.read_text()
            if 'uses: ./.github/workflows/xcode-cloud-status.yml' in text:
                self.assertNotRegex(text, r'(?m)^\s*secrets:\s*inherit')


if __name__ == '__main__':
    unittest.main()
