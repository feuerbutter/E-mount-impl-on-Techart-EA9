# EA9 Updater for macOS

Updated 2026-12-13. The maintained checkout is
`~/Workspace/E-mount-impl-on-Techart-EA9` on the development Mac.
Branch `main` tracks [feuerbutter's fork](https://github.com/feuerbutter/E-mount-impl-on-Techart-EA9).
Upstream is [weiziqian](https://github.com/weiziqian/E-mount-impl-on-Techart-EA9),
with firmware sources at `d2a6317`. The Mac work is isolated to
[tools/macos](../tools/macos/README.md). Firmware and Windows sources are unchanged.

## Current status

The SwiftUI app builds for Apple silicon with ad hoc signing. Run
`tools/macos/build.sh` for the app and ZIP under `build/macos/`.
Run `tools/macos/test.sh` for offline checks after caching the two releases.
The references are upstream 2.4.0 stable and 2.5.0 prerelease.

Complete generated images match the upstream Python encoder for single,
multiple and three-slot profiles on both releases. Simulated 64-byte USB
sessions cover backup, pre-write checks, the 449-report transfer and
interruption. Live UI checks cover offline preview, reopening a simulated
backup, switching views and scoring manual and EXIF-tagged synthetic sets.

On 2026-12-13, one physical LM-EA9 returned 2.5.0 on CHECK. The initial
build and the rebuilt `cfa62e6` version made identical 110,592-byte USB
backups. The Windows release image with the decoded configuration packed
by `cfgblock.py` matched the 27,840-byte application exactly. The current
Mac app loaded the settings and reported all eight slots unchanged.

The same app then wrote 2.5.0 once with the existing hardware setting,
adding three comparison profiles to empty slots and retaining the original
fourth slot. The adapter acknowledged all 449 reports. A read-back after
USB reconnection is pending. Keep the app open and the adapter off camera.

## Next test

Reconnect the same adapter and choose **Read & Verify**. Do not repeat the
write. Compare the new backup with the intended application and the original
backup, including the preserved slot and saved selection, before camera use.

Use AF-C for on-camera comparisons. Keep the 35 mm baseline until repeat
off-axis tests support a different setting. The comparison ranks photographs
and cannot identify the physical exit pupil from the adapter.
