# Public release readiness — 2026-12-11

Mather is being prepared as a public release candidate. This document records the December 11 audit; the December 12 integration note below describes subsequent trunk integration. This review covers the current working checkout, including the existing Memory Adventures and World Quest work. It does not certify an App Store submission, a signed build, or physical-device sensor behavior.

The release channel is still to be selected: App Store, public TestFlight, or a GitHub sideloading release. Existing version tags already reach v2.15.0; the first public release should use a deliberately selected next version, not reset the project's version history. Development builds intentionally retain `0.1.0-dev`; the release workflow stamps a clean version from the chosen tag.

## Product assessment

The strongest first-release story is hands-on learning with an easy entry point: Targets for number composition, Labs for subject exploration, Games for direct play, and Game Night for the TV. Deterministic learning rules, bundled content, and local progress are useful foundations. The release work should finish these paths instead of adding more subjects.

The original project brief and family-only distribution notes are historical. The implemented product includes iPhone/iPad layouts, multiple profiles, sensor activities, staged learning threads, picture adventures, and Apple TV games.

## Changes made in this pass

| Area | Finding | Result |
|---|---|---|
| Child profiles | Explorer Lab mastery used a device-wide key and could appear under another child | Mastery is scoped to the active profile; the original default child's legacy record is preserved; changing profiles refreshes the visible mastery |
| Data controls | Clearing session history left learning schedules and mastery behind with no full progress reset | History clearing remains separate; a confirmed per-child learning reset removes six SwiftData record types plus guided progress and mastery, preserving other children and shared room setup |
| Audio | The session introduction bypassed the parent's audio preference | Introductions honor mute; disabling prompts stops current speech |
| TV audio | TV narration always spoke and had no in-app mute | The launcher provides a persistent audio switch, honored throughout TV narration |
| First launch | Home depended on reading the launcher labels | Home speaks navigation guidance and provides a repeat button; Labs/Games announce their purpose |
| Contrast | White launcher labels and symbols were faint over vivid gradients | Home, Labs, and primary actions use dark ink on vivid surfaces; the neutral Physics tile follows light/dark text; celebration banners also retain readable text |
| Touch controls | Common actions and guided-path buttons were small; compact counter cells were the only direct input for small targets | Common primary actions and guided launchers are at least 80 pt high; number building has 80×80 add/remove controls alongside the ten-frame; split quick-add controls are 80 pt high |
| Accessibility | Story, split, and legacy Water Cycle containers could override their child controls' identifiers | Containers now expose their children separately; parent unlock has an assistive action and a scrollable, resizable sheet |
| Reduced motion | Shared learning cards always bounced, rotated, and shook | Shared learning cards and feedback banners respect Reduce Motion for these effects |
| Parent unlock | A long press could be consumed by the surrounding scrolling sheet | The hold gesture runs simultaneously with the button; regression coverage requires the sheet to disappear before proceeding |
| TV matching | Selecting a picture inserted an Explore control and shifted the board; matching could move focus unexpectedly | The Explore control keeps its space, the board uses two even rows, and matching retains the child's focus until completion; remote tests target stable card IDs |
| Privacy | No privacy manifest, no in-app policy, outdated public network description | Both app bundles include required API reasons; offline Privacy & About explains storage, sensors, AI, diagnostics, deletion, and TV downloads |
| Artwork | Source credit records were outside the shipped UI | Both app bundles include the 100 existing artwork credit records and an offline credits screen |
| Release regression checks | Main CI did not exercise the new parent/privacy and picture-adventure flows | CI now runs and uploads a focused iOS release smoke suite; TV checks include launcher privacy and audio persistence |

No new backend, advertising, analytics, accounts, purchases, or cloud synchronization was introduced. Project changes were made through XcodeGen.

## Reviewed flow

Screenshots are retained locally in `.artifacts/public-release/2026-12-11/`, with `index.html` for the visual walkthrough and `index.md` for the validation record. These are test evidence, not final App Store marketing screenshots. The named result bundles retain the original screenshots and event traces.

| Step | Surface | Assessment and evidence limit |
|---|---|---|
| 1 | Home and profile choice | Large launchers, readable contrast, repeatable spoken guidance; profile isolation has persistence and AppModel regression coverage |
| 2 | Targets setup and story | Theme/target selection, spoken story, and Start building are exercised; story controls now remain independently accessible |
| 3 | Make → split → sums → bonds | Engine rules have unit coverage; UI checks exercise number input, split progression, shuffled cards, and the four-target session path |
| 4 | Labs and Games | All 22 direct routes are launched in the crash sweep and screenshotted; this is navigation/render coverage, not completion of every activity |
| 5 | Memory Adventures | Picture pairs, hints, completion, replay, and hidden-card modes are exercised on phone and iPad; TV is checked with remote input |
| 6 | Parent Summary and Settings | Saved histories, parent unlock, feedback preferences, reset confirmation, and cancellation are exercised; reset tests verify other profiles survive |
| 7 | Privacy, version, and credits | Offline policy and artwork credits open on touch and TV; bundle checks verify privacy/resource inclusion |
| 8 | TV Game Night | Launcher, focus, Menu return, narration, audio persistence, Angle Arcade, Compare Camp, Gallery, and the gated World Quest route have automated coverage |

## Validation record

The detailed completion results and screenshot index are saved with the local review evidence. Exploratory failures are retained separately from final focused reruns; a prior passing run is not used to hide a later failure.

- Swift Testing: 801 tests in 93 suites pass, including profile isolation, reset preservation, muted introductions, privacy manifests, and bundled credits. The 91 existing XCTest tests also pass.
- Release helper: 47 Python tests pass.
- Offline World Quest content: 3 Python checks pass.
- Memory Gallery content smoke: 100 PNG assets and all categories validate; an injected newer pack restores offline; an older/equal public feed retains the newer bundled content.
- iPhone/iPad and tvOS Release configurations compile for devices without signing.
- The generated iOS and tvOS Release app bundles contain valid privacy manifests and artwork attribution resources.
- iOS icon is 1024×1024 without alpha. XcodeGen generation, plist validation, workflow lint, and whitespace checks pass.

The final focused UI results are recorded in the local evidence index. They include the complete four-target learning journey, reachable counter/split/Bond controls, Water Cycle completion, saved-history navigation, parent/privacy controls, Memory Adventures, iPad appearance/layout checks, and the three-test TV release smoke suite. The 22-route sweep passes as navigation/render coverage. Broad exploratory bundles contain failures from stale UI assertions, inaccessible container identifiers, and remote test targeting; the evidence index identifies their focused reruns rather than labeling those entire bundles as passing.

Direct interactive Simulator inspection was unavailable while the host was locked. The saved visual evidence comes from XCTest captures inspected during this review. Mid-transition screenshots, the SpringBoard, and earlier blank/incorrect states were rejected. No physical-device or VoiceOver approval is implied.

## Remaining release decisions and device checks

1. Confirm audience/age metadata and final iOS/tvOS scope. The December 12 release request uses the established GitHub + iOS/tvOS TestFlight workflow and selects v2.16.0. World Quest is enabled on current trunk; real-device acceptance remains required.
2. Integrate the existing uncommitted feature work and this polish into a reviewed commit on current trunk. The checkout began with substantial unrelated changes, which were preserved. Run CI against that exact commit before tagging.
3. Run physical-device checks for audible narration, mute and interruption handling, camera/location permission denial and fallback, microphone metering, heading/steps/tilt, and the Siri Remote. Simulators do not establish hardware correctness. Available local runtimes were iOS/tvOS 26.5 and 27; the minimum OS 18 runtime was unavailable.
4. Finish a real VoiceOver, large Dynamic Type, Reduce Motion, and compact-screen pass. Screenshots and automated element checks are not accessibility certification. The five-column ten-frame still has compact cells; the larger add/remove controls provide an alternative input path.
5. Review App Store Connect privacy answers, age/category choices, support/privacy pages, review notes, and screenshots for the selected channel. The existing hold-to-open parent control is a convenience lock; no claim is made that it proves parental consent or App Review acceptance. The new privacy/credits screens do not contain outbound links.
6. Produce the signed candidate from the reviewed tag, verify installation/upgrade and local-data retention, and confirm platform delivery. `IN_BETA_TESTING` verifies TestFlight delivery; a successful unsigned build or GitHub release does not. App Store publication additionally requires App Review and the owner's final release decision.

The live GitHub iPhone screenshot job inspected during this pass failed while acquiring an app background assertion; its iPad leg passed. That infrastructure result does not certify this uncommitted working tree. Historical TestFlight feedback also needs triage against the new signed candidate rather than blanket closure.

## Submission draft

- Name: **Mather**
- Subtitle: **Numbers, shapes and discovery**
- Keywords: `math,numbers,addition,geometry,shapes,science,memory,learning,angles`
- Support: `https://ganesh47.github.io/mather/`
- Privacy: `https://ganesh47.github.io/mather/privacy.html`
- Description: “Turn learning into hands-on play. Build numbers with counters, find matching pairs, explore shapes and angles, and discover the world through picture cards. Choose a short activity, hear the instructions, and try again at your own pace. Parents can review locally saved progress and control audio, motion, and optional sensor activities. Mather includes bundled learning content for offline play. On Apple TV, Mather Game Night brings picture matching, addition, angles, comparisons, and shape clues to the big screen.”
- Review notes: No sign-in or purchase is required. Choose a local child profile when asked. Targets opens Make & Break; Labs and Games offer direct activity entry. Parent Settings opens by holding its unlock button. Optional sensors may be declined; manual/touch alternatives remain available. Apple TV uses Select to play, Menu to return, and Play/Pause to repeat supported prompts. Privacy and bundled artwork credits are available inside both editions.

This is draft metadata for owner review, not a submitted listing. Do not claim a tested age range, App Store Kids-category suitability, or hardware capability coverage beyond the available evidence.

## References

- [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- [Required reason API declarations](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api)
- [Approved API reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
- [App Store Connect privacy settings](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)
- [App privacy details](https://developer.apple.com/app-store/app-privacy-details/)

## December 12 integration for release

The owner requested commit, push, merge, and release. The existing release channel is GitHub Releases plus signed iOS/tvOS TestFlight delivery, with v2.16.0 selected after v2.15.0. App Store publication is a separate action.

The audit checkout was behind trunk. Integration preserves the newer learning quests, TV family controls, item-level evidence, recovery controls, TV matching session/timer, published iOS learning content, and World Quest fixes. Trunk enables World Quest by default. Trunk's versioned per-child mastery format is retained; unattributed legacy device history stays readable without being assigned to a child. The confirmed Settings learning-data deletion includes the six SwiftData learning record types and the newer quest/report/companion stores. Offline and hosted privacy text now discloses GitHub content downloads on both platforms.

The December 11 test totals and screenshots describe the pre-integration checkout. Fresh integration tests and the PR/release workflow results establish the release commit's status; prior local evidence alone does not certify it. Physical-device and accessibility limitations above remain.

Fresh integration validation on December 12: 977 Swift Testing tests in 110 suites, 91 XCTest tests, two iOS release smoke tests, three TV release smoke tests, and 77 Python release-helper tests pass. Both unsigned device Release builds pass. PR [#1371](https://github.com/ganesh47/mather/pull/1371) carries the integrated polish. The repository now enforces an independent approval and security check contexts supplied by separate draft [#1370](https://github.com/ganesh47/mather/pull/1370); that security work is not silently included or bypassed. Remote CI and the required review determine merge readiness. No release tag or signed delivery has been produced by this task yet.

## December 13 sole-maintainer release integration

The owner explicitly approved removing the independent human-approval requirement while retaining required PRs and all CI/security protections. The change sets the approval count to zero and disables last-push approval; a full before/after comparison verified every other main-protection field unchanged. AGENTS.md and the security configuration helper now reflect that policy.

The owner also approved including security PR #1370. The release branch integrates authenticated content loading, privacy-preserving TestFlight publication, complete-history secret scanning, expanded CodeQL analysis, and exact-tag source verification. Required security checks remain enforced. Fresh validation and signed delivery must complete before a release is reported as delivered.

The owner separately approved the same narrow review exception for mather-content and merging signed-feed PR #3. Its required validate check and all other protections remain unchanged. Full-history scanning identified the known Swift type-annotation false positive in the imported test helper under the integration commit; the parameter is renamed, and only that exact historical fingerprint is excepted. No credential file, rule, or directory is excluded.

The owner subsequently selected the credential-free Xcode Cloud cutover first and a hold on v2.16.0. The combined candidate incorporates the public exact-tag/trunk/check gate, read-only native archive observer, and retirement of Apple credential consumers from GitHub workflows. Native signing and internal TestFlight post-actions are managed in Xcode Cloud. Archive checks alone do not prove TestFlight delivery. The security thread owns verification of the paused native workflow and retirement of obsolete repository secrets after merged main is validated. No tag, signed build, or publication may be started until the cutover is complete and the owner confirms the release decision.

The December 13 release smoke run exposed a touch-layout defect: selecting the first Memory Adventures card inserted the contextual Explore control above the board, moving the next card's target into an Explore button. The iOS control now keeps its space and uses a constant visual label with the selected card named for accessibility. Per-card Explore controls also reserve their space while hidden cards are concealed, without exposing unavailable actions. The smoke test checks card positions after selection in picture-pair and hidden-card modes and retains the real matching, completion, replay, and hint assertions. Fresh CI on this correction determines merge readiness.
