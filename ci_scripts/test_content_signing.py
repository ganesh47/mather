import base64
import json
import os
from pathlib import Path
import tempfile
import unittest

from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from scripts import sign_content_release as signing
from scripts.scrub_public_feedback import scrub


class ContentSigningTests(unittest.TestCase):
    def test_signature_covers_exact_descriptor_and_manifest_hash(self):
        key = Ed25519PrivateKey.generate()
        manifest = b'{"schemaVersion":1,"contentVersion":4}'
        for feed in signing.FEEDS:
            envelope = json.loads(signing.sign_release(key, "test", feed, "a" * 40, manifest))
            payload = base64.b64decode(envelope["payload"])
            key.public_key().verify(base64.b64decode(envelope["signature"]), signing.DOMAIN + payload)
            self.assertEqual(json.loads(payload)["feed"], feed)
            self.assertIn("/" + "a" * 40 + "/", json.loads(payload)["manifestURL"])

    def test_rejects_mutable_commits_invalid_versions_and_untrusted_inputs(self):
        key = Ed25519PrivateKey.generate()
        for commit in ("main", "v4", "../main", "A" * 40):
            with self.assertRaises(ValueError):
                signing.sign_release(key, "test", "memory-gallery", commit, b'{"schemaVersion":1,"contentVersion":4}')
        for version in (True, 0, -1, 2**63):
            with self.assertRaises(ValueError):
                signing.sign_release(key, "test", "memory-gallery", "a" * 40,
                    json.dumps({"schemaVersion": 1, "contentVersion": version}).encode())

    def test_keygen_is_exclusive_owner_only_and_refuses_symlinks(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "private.pem"
            signing.generate_key(path)
            self.assertEqual(path.stat().st_mode & 0o777, 0o600)
            signing.load_key(path)
            with self.assertRaises(FileExistsError):
                signing.generate_key(path)
            path.chmod(0o644)
            with self.assertRaises(ValueError):
                signing.load_key(path)
            link = Path(directory) / "link.pem"
            link.symlink_to(path)
            with self.assertRaises(OSError):
                signing.load_key(link)

    def test_scrubber_removes_raw_sections_preserves_reviewed_notes_and_is_idempotent(self):
        body = "## Feedback\nPrivate child name\n\n## Screenshots\n![photo](https://tf-feedback.itunes.apple.com/x?Signature=SECRET)\n\n## Reviewed reproduction\nUse synthetic cards.\n"
        result = scrub(body)
        self.assertNotIn("Private child name", result)
        self.assertNotIn("SECRET", result)
        self.assertIn("Use synthetic cards.", result)
        self.assertEqual(scrub(result), result)


if __name__ == "__main__":
    unittest.main()
