# Security hardening — 2026-12-11

## Changes and validation

An isolated branch based on public main preserves the unrelated feature/release checkout.
The linked app and content PRs must pass required CI. Under the owner's approved
sole-maintainer policy, the maintainer reviews diffs and test evidence without an
independent human-approval requirement. This cutover does not publish an app binary,
version tag, or App Store submission; signed-content PR #3 has been merged separately.

- App content loaders authenticate Ed25519-signed descriptors, immutable manifest URLs,
  exact manifest digests and versions before parsing learning content. Cache restoration
  repeats signature and digest validation. Invalid updates keep verified/bundled fallback.
- The signing private key is owner-only, outside Git and GitHub; only the public key is
  pinned in app code. Initial descriptors cover the existing c5173e3 version-3 content.
- Legacy saved activity snapshots restart under the new content-trust epoch instead of
  restoring unsigned content. New verified snapshots retain normal resume behavior.
- TestFlight publication now allowlists build references only. Raw comments, screenshots,
  signed URLs, metadata and diagnostics stay in App Store Connect. Legacy diagnostic
  publishing helpers were removed. Both old sync workflows remain disabled during review.
- Raw sections in older bot-created TestFlight issues are scrubbed without logging their
  content; reviewed reproduction sections are preserved. GitHub edit histories and cached
  copies cannot be guaranteed erased by issue-body edits.
- Actions use read-only default tokens, do not retain checkout credentials unnecessarily,
  and pin action revisions. The secret scanner binary is version/checksum pinned and logs
  only redacted findings. Dependabot covers Actions and pinned Python dependencies.
- CodeQL adds Swift app and Python automation analysis to Actions analysis. Release source
  verification requires a semantic-version tag on trunk and a successful exact-commit build.

Local evidence under .artifacts/security (ignored): 978 Swift Testing tests in 110 suites
and 91 XCTest cases passed; 88 Python tests passed. Both signed-content smoke tools and real HTTPS signed-descriptor verification pass;
the TV app builds; generated project consistency, workflow lint and whitespace checks pass.
Both repositories' complete available Git histories contain no detected credentials.
One exact historical scanner false positive on a runtime-generated Swift test signer
type annotation is documented in .gitleaksignore; other findings remain scanned. This is
not a claim that every possible secret format or exploitable bug was detected.

## Live GitHub controls

Both main branches require PRs, current passing checks, resolved conversations and
linear history, including administrators. On 2026-12-13 the owner explicitly approved
a sole-maintainer exception: zero independent approvals and no last-push approval.
Other protections remain in force. Main force pushes/deletion are blocked. Existing tags are immutable;
new tags require an administrator. Private vulnerability reporting and secret scanning/push
protection are enabled. Actions cannot approve PRs and full-SHA action pinning is enforced.
The TestFlight environment requires owner review and only main/version-tag deployment refs.

## Remaining owner actions

GitHub cannot reveal existing secret values, and the original Apple key file is unavailable.
The preferred [pull release design](Xcode-Cloud-Release-Security.md) avoids installing an
Apple key in GitHub at all. A read-only Actions archive observer and an opt-in public
source gate are implemented, and the cutover removes all GitHub Apple credential
consumers. Native settings are saved on a paused workflow pending final integration
and validation. A new Developer key was created in App Store Connect
while investigating migration, but has not been installed in GitHub. Do not delete the
existing repository secret before the replacement release path is verified. Other App
Store identifiers are not signing credentials. Keep public feedback sync disabled until
it has a separately scoped credential and an appropriate protected environment.

Use a security key/passkey and protect recovery codes on the GitHub/Apple accounts. Account
factor enrollment cannot be done on the owner's behalf. Keep an encrypted offline backup
of the new content signing key. Only upgraded binaries enforce content signatures; existing
installed versions gain immediate protection from repository controls but still use their
legacy loader. Review/merge both security PRs before producing the next signed app candidate.
