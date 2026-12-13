# ADR-0019: Xcode Cloud pulls release source; Actions observes

Date: 2026-12-13
Status: Accepted by owner for the credential-free cutover on 2026-12-13

## Context

GitHub release automation currently holds an App Store Connect signing key, changes
Xcode Cloud start conditions, downloads signed exports, and manages TestFlight builds.
Moving the key to a protected environment narrows access but still leaves an Apple
credential on a general-purpose CI runner. The owner also requires build results to
remain visible in GitHub Actions when Apple pulls source directly.

The existing Apple-owned `xcode-cloud` GitHub App (ID 117084) already reports Mather's
iOS and tvOS archive checks. Its published permissions are contents/metadata/pull
requests read, and checks/statuses write. These are vendor-defined integration
permissions, not a personal access token to put into a build script.

## Decision

1. Xcode Cloud uses its existing GitHub integration to pull immutable protected
   version tags. Keep signing and TestFlight post-actions inside Apple's service.
   Separate release archives from untrusted PR builds. Restrict release workflow
   editing using Apple's native Admin/App Manager restriction. The UI does not offer
   an Account-Holder-only workflow setting. Keep the GitHub App's installation limited to
   repositories actually needed by the owner's projects; do not broaden access.
2. Before any release build tools run, an opt-in Cloud release gate requires an
   explicit semantic-version `CI_TAG`, the exact checked-out tag commit on public
   `main`, and successful GitHub Actions build/security checks for that commit.
   Public read requests need no stored GitHub token; API errors/rate limits stop
   the release. Set `MATHER_RELEASE_PULL_MODE=1` only on the dedicated release
   workflow; keep that workflow paused until the merged code and settings are verified.
3. An Actions status workflow watches Apple's existing GitHub checks with only
   `contents: read` and `checks: read` on its ephemeral `GITHUB_TOKEN`. It always
   executes code from protected `main`, never the monitored tag's scripts. Show
   links, exact commit, both platform results, failures, and timeout in the job
   summary. Match the Apple App ID, workflow check names, source SHA and one Cloud
   build ID; never combine successful archives from different runs.
4. Use a tag-triggered bounded read-only monitor rather than require a custom
   callback from Cloud. GitHub's check-event recursion rules make a check-event
   callback alone insufficient as a delivery guarantee. No Apple API key, PAT,
   `repository_dispatch` credential, or custom inbound webhook is needed for
   GitHub visibility. A manual Actions dispatch can recheck an existing tag.
5. The status workflow reports **archive checks**, not confirmed TestFlight delivery
   or App Store approval. Apple post-action/TestFlight processing must be verified
   in App Store Connect. Keep any external beta review/submission manual unless its
   exact channel, version and review have been explicitly approved.

## Cutover sequence

- Review/merge the gate, observer and credential-consumer removal, then configure the paused Cloud export
  workflow (currently `Math & Play - CI TestFlight Export`) with only protected `v`
  tag changes, the opt-in gate, and the intended TestFlight post-actions. Preserve
  the monitored workflow name or update the observer's allowlist in a reviewed PR.
- Confirm no PR/unrestricted branch/manual start can reach signed distribution.
  The gate rejects a missing tag even for manual builds. Owner-created tags are
  the publication approval boundary; GitHub environment approval cannot gate an
  Apple build that has already started independently.
- `release.yml` now verifies source and calls the reusable read-only monitor. The
  old poller calls that same monitor, and both public-feedback workflow files are
  retired. GitHub release notes retain a separate protected `contents: write` job;
  manual status rechecks do not publish notes unless explicitly selected.
- Verify that the merged workflows have no Apple credential consumer, run the
  Actions observer on historical native checks, and verify the saved paused Cloud
  configuration. Then remove repository/environment Apple credential secrets before
  re-enabling native release starts. A new public release is not needed to prove
  the credential boundary; the next owner-approved version validates actual delivery.
  Revoke unused Apple keys only after
  checking other repositories/tools; the old generic CI keys may be shared.
- A replacement Developer key named `Mather TestFlight Release` was created while
  investigating migration, but has not been installed in GitHub. Prefer revoking
  that unused key after the keyless cutover decision. Do not increase its role.

## Consequences

The target design removes Apple credentials and signed IPA handling from GitHub
runners, but still trusts Apple, the GitHub integration, reviewed source/dependencies,
and the Account Holder. It does not make arbitrary build scripts harmless. A malicious
reviewed change or compromised owner can still publish. A public GitHub API outage
can block the Cloud gate. The read-only Actions watcher uses a Linux runner while it
waits and fails visibly if Cloud checks never arrive. A green archive check does not
establish version metadata, processing, tester delivery, or App Store approval.

## References

- [Apple distribution workflows](https://developer.apple.com/documentation/xcode/creating-a-workflow-that-builds-your-app-for-distribution)
- [Apple GitHub integration](https://developer.apple.com/documentation/xcode/connecting-xcode-cloud-to-github)
- [GitHub check-event limitations](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#check_run)
- [Apple GitHub App](https://github.com/apps/xcode-cloud)
