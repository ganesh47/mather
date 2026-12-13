---
title: Mather Privacy Policy
layout: default
---

# Mather Privacy Policy

_Last updated: 2026-12-13_

Mather is a children's learning app for iPhone, iPad, and Apple TV. Activities and available sensors differ by platform. This policy describes the release candidate being prepared for public distribution.

## Short version

Mather is designed to be **local-first** and **child-safe**:

- The app does **not** sell personal information.
- The app does **not** show third-party advertising.
- The app does **not** use cross-app tracking.
- Learning progress, profiles, session summaries, and gameplay telemetry are stored on the device in the current implementation.
- Sensor features are used only for gameplay and have fallback paths when unavailable or disabled.

## Information the app may store on device

Mather may save local data so a child can resume play and a parent can review progress:

- child profile nickname/emoji selected in the app;
- gameplay session summaries;
- mastery/progress records;
- spaced-repetition exposure records;
- local telemetry events such as completed stages, attempts, timing summaries, and feature settings used for a session;
- Room Quest reference data if a parent sets up room/place-based play.

This data is stored locally on the device using Apple platform storage such as SwiftData/UserDefaults in the current codebase.

Apple device backups may include app data, depending on device settings. Deleting the app removes its local data; restoring a device backup may restore that data. Mather does not provide account-based or cross-device progress synchronization.

## Sensors and permissions

Some activities can use device capabilities to make learning physical and playful:

- **Motion / Fitness** for tilt, shake, direction, and step-style activities.
- **Microphone** for optional sound-reaction play such as clap detection or a sound meter. Audio is processed locally for simple signal values; raw audio is not stored or transmitted by the current implementation.
- **Camera** for optional Room Quest scanning/reference photos.
- **Location** for optional Room Quest place matching when parents enable that setup.
- **Speech/audio output** for spoken prompts and sound examples.
- **Haptics** for tactile feedback.

When a sensor is unavailable, disabled, or permission-gated, Mather aims to provide an honest fallback instead of marking the child wrong.

## Network and third parties

Gameplay and learning records are local. The iPhone/iPad app checks a public GitHub-hosted learning-content feed, and Apple TV Memory Gallery checks a public GitHub-hosted picture feed. Both can download updated content and artwork over HTTPS. These requests do not include child nicknames, profiles, photos, locations, learning records, or gameplay events. GitHub receives ordinary connection information, including the device's IP address, under its own privacy practices. Bundled games remain available offline, and a failed content update keeps the last usable content. Downloaded packs stay in local app storage on the relevant device.

The repository uses GitHub, Xcode Cloud, and App Store Connect/TestFlight for development, CI, release, and tester feedback workflows. Those development services do not receive the app's local child profiles or learning telemetry from Mather.

On supported devices, Mather may use Apple's on-device Foundation Models framework to rewrite an embedded Memory Match description in simpler child-friendly language. The prompt contains only Mather's bundled card name, curated description, and curated facts. Prompts, model transcripts, and generated descriptions are not sent to Mather servers, included in Mather telemetry, or persisted by Mather. If the model is unavailable or its output does not pass Mather's checks, the app keeps the embedded description.

Parents can turn off Smart card descriptions in Settings. The Apple TV edition does not use this feature or request camera, microphone, or location access.

TestFlight and App Store Connect may collect crash reports, diagnostics, and tester feedback under Apple’s terms and privacy practices. Public GitHub issues intentionally avoid raw crash payloads, tester identity/contact details, exact device identifiers, and signed Apple feedback URLs.

## Children’s privacy

Mather is intended for children and is built with a conservative privacy posture:

- no behavioral advertising;
- no data selling;
- no social features for children;
- no public leaderboards;
- parent-facing controls for saved progress and feature toggles;
- local-first learning records.

On iPhone and iPad, the confirmed **Clear session history** action in parent Settings removes the selected child's summaries, game scores, telemetry, fact-practice and gameplay review records, thread sessions, guided quest checkpoints, Explorer and Angle progress, parent offscreen reports, and companion assignment. Other child profiles and shared Room Quest station setup are preserved. Anonymous consumed mission receipts remain so a consumed assignment cannot be replayed. If a stored report or checkpoint cannot be read safely, the app preserves it and explains the recovery/deletion options.

Parent reports and companion assignments are local data. A parent may intentionally share a companion assignment; recipients receive the information in that assignment. Mather does not automatically synchronize child learning history between devices.

Room Quest reference photos and place coordinates are shared room setup rather than per-child learning records. Deleting the app removes that local setup as well. Apple TV family controls offer learning-data deletion. Deleting the Apple TV app also removes local passports and downloaded packs.

Privacy information and bundled artwork credits are available offline in **Settings → Read privacy information** on iPhone/iPad, and **Privacy & About** on the Apple TV launcher.

## Changes

This policy may change as Mather evolves. Material privacy changes should be reflected in this page and in app/release notes before broad distribution.

## Contact

For privacy or security concerns involving personal information, use the private security reporting form. Public bug reports must use synthetic data:

<https://github.com/ganesh47/mather/security/advisories/new>

For ordinary bug reports, use synthetic data in public GitHub issues. Do not include child names, photos, exact locations, raw diagnostics, or other private information.
