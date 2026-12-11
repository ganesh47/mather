# ADR-0012: Authenticate downloadable content releases

Date: 2026-12-11
Status: Proposed for the security-hardening PR

## Context

The iOS and TV loaders trust mutable JSON on GitHub. Artwork hashes detect corruption, but a writer who replaces the manifest can also replace its hashes. A public content repository must not hold the authority to sign new learning material.

## Decision

Use an Ed25519-signed release descriptor for each existing feed. The app pins the publisher's public key. The private key stays outside both repositories and outside GitHub Actions secrets, in a local owner-only key file. A local signing command never prints private material and refuses insecure key permissions or a key within a Git checkout.

The descriptor carries a base64 payload and signature. Sign the exact payload bytes with the domain prefix `Mather.ContentRelease.v1\n`; no JSON reserialization is used during verification. The authenticated payload identifies the feed, an immutable 40-character content commit, manifest URL, SHA-256 and content version. Only the expected feed's path in `ganesh47/mather-content` on `raw.githubusercontent.com` is permitted. Download artwork relative to that immutable manifest, retaining existing path, size, PNG and digest validation.

Verify before parsing a downloaded manifest, and verify the saved descriptor and manifest again before restoring a cache. Unsigned legacy caches fall back to bundled content. Saved activity snapshots carry a content-trust epoch; legacy snapshots without the epoch restart instead of restoring unsigned content. New verified snapshots retain normal weekly-update resume behavior. Bump the epoch when revoking a publisher trust policy. A failed verification preserves the current verified pack or bundled fallback. Activation remains at activity boundaries. Old/equal versions cannot replace newer content; restore known-good content by signing a higher content version.

The signing public key and initial signed feed descriptors are reviewable PR changes. No app binary or public release is published as part of this change. Protect both repositories' publishing branches and release tags, and keep raw TestFlight feedback in App Store Connect.

## Consequences

Content authors retain the weekly PR/review workflow. Publishing now requires an independent local signing step. Existing installed binaries still use their old loader until upgraded; branch protections immediately reduce their supply-chain exposure. Key rotation/revocation requires an app update with the new trusted public key. Losing the private key requires rotation; owners must keep a secure offline backup. A compromised signing machine or an authorized malicious signer remains within the trust boundary. Signatures do not certify facts, artwork rights, age suitability, or parser correctness.
