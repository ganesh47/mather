# Security policy

Mather is an open-source learning app for iPhone, iPad and Apple TV. Security scope
includes Swift application code, sensors and local child records, downloaded content,
GitHub Actions, release automation, dependencies, and accidental credential exposure.

## Report privately

Use [private vulnerability reporting](https://github.com/ganesh47/mather/security/advisories/new).
Do not put exploit details, child names, room photographs, coordinates, credentials,
raw TestFlight feedback or diagnostics in public issues. Ordinary bug reports should
use synthetic data. Initial security triage target: seven days. Coordinate public
disclosure after remediation; urgent high-severity reports receive priority.

## Official distribution and identity

The canonical project is https://github.com/ganesh47/mather. Follow distribution links
published by the maintainer there; source forks are independently distributed software.
Publishing source does not grant access to the official Apple signing identity. Never
install an unsolicited build or a configuration profile claiming to be a Mather update.
Public release channel and signed candidate remain subject to the owner's release decision.

## Content trust

Compatible builds verify Ed25519-signed release descriptors using public keys embedded
in the application. The signature authenticates the feed, full content Git commit,
manifest digest and monotonically increasing version. Artwork hashes and resource limits
are checked separately. Unsigned, forged, corrupted or incompatible releases leave
bundled or last-verified content in place. Unsigned legacy caches are not trusted.

Private signing material stays outside both repositories and GitHub Actions. Back it up
encrypted and offline. Key rotation/revocation requires a reviewed app update. Repository
writers cannot authorize a new publisher merely by changing a public key in the content
repository. Signatures authenticate the publisher; they do not establish factual accuracy,
child suitability or artwork rights. Existing binaries need an app update to gain verification.

## Maintainer controls

The app repository requires PRs, passing build/security checks and resolved conversations
before merging to main, including for administrators. The sole maintainer reviews diffs
and test evidence; independent human approval is not required. The content repository
requires PRs, passing content checks and its separately configured review policy.
Force pushes and main deletion are disabled. Published tags cannot be changed or deleted.
Repository tokens default to read-only and cannot approve PRs. Secret scanning, push
protection and private vulnerability reporting are enabled. Security workflows scan Git
history, Swift, Python and Actions. Tests and scans reduce risk; they are not a guarantee
that no exploitable defect exists.

TestFlight sync publishes only validated build references. Raw comments, screenshots,
signed URLs, device metadata and crash diagnostics remain in App Store Connect. The old
sync stays disabled until the reviewed privacy fix is merged. Historical public issue edits
cannot retract copies already downloaded or guarantee removal of GitHub edit histories;
request GitHub support assistance if an actual personal-data exposure is identified.
