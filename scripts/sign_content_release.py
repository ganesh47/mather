#!/usr/bin/env python3
"""Create offline Ed25519 content releases. Never upload or print the private key."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import stat
import subprocess

from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

DOMAIN = b"Mather.ContentRelease.v1\n"
FEEDS = {"memory-gallery": "memory-gallery/pack.json", "ios-learning": "ios/catalog.json"}


def outside_git(path: Path) -> None:
    parent = path.resolve().parent
    while not parent.exists():
        parent = parent.parent
    result = subprocess.run(["git", "-C", str(parent), "rev-parse", "--is-inside-work-tree"],
                            capture_output=True, text=True, check=False)
    if result.returncode == 0 and result.stdout.strip() == "true":
        raise ValueError("Private signing keys must be kept outside Git checkouts")


def generate_key(path: Path) -> str:
    outside_git(path)
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    key = Ed25519PrivateKey.generate()
    encoded = key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                                serialization.NoEncryption())
    # O_EXCL prevents overwriting an existing key; O_NOFOLLOW refuses symlinks.
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "wb") as stream:
        stream.write(encoded)
    return base64.b64encode(key.public_key().public_bytes_raw()).decode("ascii")


def load_key(path: Path) -> Ed25519PrivateKey:
    outside_git(path)
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as stream:
        info = os.fstat(stream.fileno())
        if not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077 or info.st_uid != os.getuid():
            raise ValueError("Private key must be an owner-only regular file (chmod 600)")
        key = serialization.load_pem_private_key(stream.read(4096), password=None)
    if not isinstance(key, Ed25519PrivateKey):
        raise ValueError("Expected an Ed25519 private key")
    return key


def sign_release(key: Ed25519PrivateKey, key_id: str, feed: str, commit: str, manifest: bytes) -> bytes:
    if not re.fullmatch(r"[a-zA-Z0-9_-]{1,64}", key_id):
        raise ValueError("Invalid key ID")
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise ValueError("Use an immutable full Git commit, never a branch or tag")
    if feed not in FEEDS or len(manifest) > 5_000_000:
        raise ValueError("Invalid feed or oversized manifest")
    pack = json.loads(manifest)
    version = pack.get("contentVersion")
    if pack.get("schemaVersion") != 1 or type(version) is not int or not 0 < version <= 2**31 - 1:
        raise ValueError("Invalid manifest schema or content version")
    payload = json.dumps({"formatVersion": 1, "feed": feed, "contentVersion": version,
        "manifestURL": f"https://raw.githubusercontent.com/ganesh47/mather-content/{commit}/{FEEDS[feed]}",
        "manifestSHA256": hashlib.sha256(manifest).hexdigest()}, sort_keys=True, separators=(",", ":")).encode()
    envelope = {"keyID": key_id, "payload": base64.b64encode(payload).decode("ascii"),
                "signature": base64.b64encode(key.sign(DOMAIN + payload)).decode("ascii")}
    return (json.dumps(envelope, indent=2, sort_keys=True) + "\n").encode()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    keygen = commands.add_parser("keygen")
    keygen.add_argument("--private-key", required=True, type=Path)
    sign = commands.add_parser("sign")
    sign.add_argument("--private-key", required=True, type=Path)
    sign.add_argument("--key-id", required=True)
    sign.add_argument("--feed", required=True, choices=FEEDS)
    sign.add_argument("--commit", required=True)
    sign.add_argument("--manifest", required=True, type=Path)
    sign.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if args.command == "keygen":
        print(generate_key(args.private_key))  # Public key only.
    else:
        result = sign_release(load_key(args.private_key), args.key_id, args.feed, args.commit,
                              args.manifest.read_bytes())
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_bytes(result)
        print(f"Signed {args.feed} content descriptor; private key remains local")


if __name__ == "__main__":
    main()
