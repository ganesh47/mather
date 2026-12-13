# Xcode Cloud pull releases and GitHub visibility

Reviewed: 2026-12-13. Architecture: [ADR-0019](../ADRs/ADR-0019-xcode-cloud-pull-releases.md).

## Current evidence

The Apple-owned `xcode-cloud` GitHub App is already connected. GitHub reports its App
ID as 117084, with contents/metadata/pull requests read and checks/statuses write.
For `v2.15.0`, both native archive checks succeeded for commit
`d9d8c84280f3f06a15368e731a982403d25a6e8e` and Cloud build
`c6ef52f9-0f34-48c8-b5a7-c99ae2de647c`. This is historical archive evidence, not a
new release or confirmation of TestFlight processing/delivery.

The existing workflow `Math & Play - CI TestFlight Export` (ID
`08111c64-7aa6-4651-b181-b86c25543bc5`) was paused with the owner's approval to hold
v2.16.0 during the security cutover. Saved native settings at 17:47 IST:

- Only automatic tag changes beginning with `v`; no branch, PR, or manual start.
- `MATHER_RELEASE_PULL_MODE=1`, with no stored API token in the workflow.
- Clean builds and the native Admin/App Manager editing restriction enabled. The
  UI does not support an Account-Holder-only workflow restriction.
- iOS and tvOS archives remain prepared for App Store Connect. Each now has an
  internal TestFlight post-action for the existing `Math & Play - Alpha` group
  (three existing members). No testers/groups or external submission were added.

The save timestamp was confirmed. Reload verification, merged-code verification,
the live Actions observer run and secret removal remain cutover tasks. Keep native
release starts paused until those checks are complete.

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

## Implementation

`Release` starts an Actions run for each version-tag push and calls the reusable
`Xcode Cloud Archive Status` workflow. The old poller uses that same observer. It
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
stop the build. The flag is saved on the **paused** native workflow.

## Live cutover still required

Follow ADR-0019's ordered cutover after review and CI. The owner explicitly approved
a sole-maintainer exception: PRs, current required build/security checks and other
protections remain mandatory; an independent approving user is not required.
Merge the gate, observer and credential-consumer removal, verify a live Actions
observer run against historical checks, and verify the saved paused native settings.
Then delete the obsolete GitHub Apple credentials and re-enable the native workflow.
The next explicitly approved version validates actual native TestFlight delivery.
An Actions environment approval does not gate an independently started Cloud build;
the owner must approve the channel/version and create the protected release tag.

No new version tag, TestFlight publication or App Store submission is created during
the security cutover. The unused replacement Developer key created in App Store
Connect has not been installed in GitHub. Revoke that unused key with the required
confirmation; check ownership/use before revoking any pre-existing generic CI key.

## References

- [Apple distribution workflows and TestFlight post-actions](https://developer.apple.com/documentation/xcode/creating-a-workflow-that-builds-your-app-for-distribution)
- [Apple API key roles and scope](https://developer.apple.com/help/app-store-connect/get-started/app-store-connect-api)
- [GitHub event trigger limitations](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#check_run)
