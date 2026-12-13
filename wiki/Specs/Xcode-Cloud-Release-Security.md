# Xcode Cloud pull releases and GitHub visibility

Reviewed: 2026-12-13. Architecture: [ADR-0019](../ADRs/ADR-0019-xcode-cloud-pull-releases.md).

## Current evidence

The Apple-owned `xcode-cloud` GitHub App is already connected. GitHub reports its App
ID as 117084, with contents/metadata/pull requests read and checks/statuses write.
For `v2.15.0`, both native archive checks succeeded for commit
`d9d8c84280f3f06a15368e731a982403d25a6e8e` and Cloud build
`c6ef52f9-0f34-48c8-b5a7-c99ae2de647c`. This is historical archive evidence, not a
new release or confirmation of TestFlight processing/delivery.

The current enabled workflow is named `Math & Play - CI TestFlight Export`; its
description says GitHub drives manual exports. Native start conditions and
post-actions still need review before changing the live publication path. No
workflow start conditions, tester groups or distribution settings were changed.

## Minimum access

| Component | Access | Stored credential |
| --- | --- | --- |
| Xcode Cloud source integration | Existing Apple GitHub App; repository selection only as needed | Managed by Apple/GitHub; no custom PAT |
| Cloud source gate | Anonymous reads of this public repository/checks | None |
| Actions archive observer | `contents: read`, `checks: read` | Ephemeral job `GITHUB_TOKEN` only |
| Apple archive signing and TestFlight post-actions | Managed inside Xcode Cloud | No Apple API key on a GitHub runner |
| Optional GitHub release notes | Separate protected job, `contents: write` | Ephemeral job token only |

Apple team API keys are role-based and cover all apps on the team. Developer is the
existing CI role, but eliminating the key from GitHub is a smaller authority boundary
than retaining a Developer key there. Feedback sync must not reuse a release key.

## Staged implementation

`Xcode Cloud Archive Status` starts an Actions run for each version-tag push. It
checks only Apple's allowlisted archive results for the exact source commit and
requires iOS/tvOS checks from one Cloud build. New tag pushes exclude archives that
started before that push (with five minutes of clock skew), preventing an old green
build of the same commit from confirming a new push. Failures and missing/expired
results fail visibly. A manual dispatch can recheck historical archive results:

```sh
gh workflow run xcode-cloud-status.yml --ref main -f tag=v2.15.0
```

The workflow must first be merged into `main`. It checks out `main` rather than the
monitored tag, prints no check output/diagnostics, and publishes only validated
source and App Store Connect links in its job summary. It neither starts builds nor
publishes anything. It polls GitHub's native check feed; no callback credential or
custom webhook is placed in Cloud. GitHub check events alone have recursion-related
delivery limitations, so they are not the only notification mechanism.

`MATHER_RELEASE_PULL_MODE=1` opts the dedicated Cloud release workflow into the
post-clone source gate before tools run. This requires an explicit version `CI_TAG`
matching the checkout and immutable remote tag, ancestry on canonical public main,
and the latest successful `Build & Test`, `Security regression checks`, and `Secret
scan` from the GitHub Actions App for that exact commit. No token is sent by these
public API reads. Missing checks, API failures/rate limits, and missing/invalid tags
stop the build. The flag is currently **not enabled in live Cloud configuration**.

## Live cutover still required

Follow ADR-0019's ordered cutover after independent review and CI. Configure tag-only
release starts and Apple-native TestFlight post-actions, restrict workflow editing,
enable the source gate, and retire the GitHub Apple orchestration/credential consumers.
Then validate one explicitly approved version before deleting the old repository key.
An Actions environment approval does not gate an independently started Cloud build;
the owner must approve the channel/version and create the protected release tag.

No new version tag, TestFlight publication, App Store submission, or Apple secret
deletion is part of this review. The unused replacement Developer key created in
App Store Connect has not been installed in GitHub. Revoke it if the keyless design
is adopted; check ownership/use before revoking any pre-existing generic CI key.

## References

- [Apple distribution workflows and TestFlight post-actions](https://developer.apple.com/documentation/xcode/creating-a-workflow-that-builds-your-app-for-distribution)
- [Apple API key roles and scope](https://developer.apple.com/help/app-store-connect/get-started/app-store-connect-api)
- [GitHub event trigger limitations](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#check_run)
