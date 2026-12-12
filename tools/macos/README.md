# EA9 for macOS

This native Mac port uses the LM-EA9 USB protocol from [ea9flash.py](../ea9flash.py)
and the configuration format from the [Windows updater](../win_updater).
It leaves the firmware source and the Windows updater unchanged.

## Verify the update path

From the repository root on a Mac with Xcode, run `tools/macos/test.sh`.
The first run downloads Ziqian Wei's [2.4.0 stable and 2.5.0 prerelease
packages](https://github.com/weiziqian/E-mount-impl-on-Techart-EA9/releases)
into `build/upstream`. The packages are read as data and never executed.
For an offline build, supply the original files as `2.4.0.exe` and
`2.5.0.exe` in that directory. The build checks the GitHub asset SHA-256,
the embedded firmware SHA-256, application vectors, camera version and default
lens block. It generates the optical lookup table with [gen_optical.py](../gen_optical.py).
All build products stay in the ignored `build/` directory.

Tests compare complete images with the [reference encoder](../win_updater/cfgblock.py)
and simulate the USB exchanges, including failed reads and interrupted writes.
They do not contact an adapter. For a separate, read-only version request, connect
only the adapter via its USB cap and run `build/macos/tests/EA9Tests --probe`.
A CHECK value of 0.0.0 can occur and does not establish the installed firmware.

## USB protocol

The native transport uses IOKit for one USB HID device with VID 0483 and
PID 575A. Reports are 64 bytes with report ID zero passed separately. The
backup is the raw 108 KiB at 0x5000 through 0x1ffff, including persistent
configuration. It excludes the bootloader. Never send this entire dump through
the firmware writer. A version check, saved backup and re-read of the affected
area precede START. After START, each complete acknowledgement permits one
further chunk. Both releases send 449 reports including zero padding. A lost
acknowledgement stops the transfer. Do not reconnect during a transfer.

USB acknowledgements alone do not verify flash contents. Reconnect *after*
completion and compare the installed bytes before using the camera. An interrupted
transfer may leave the application unusable. Keep the adapter off the camera and
use the [upstream Windows updater](https://github.com/weiziqian/E-mount-impl-on-Techart-EA9/releases)
for recovery if the Mac cannot read a valid installed application.

## Credits

Firmware and optical model by Ziqian Wei, under the repository's [MIT license](../../LICENSE).
[@chantskevin’s upstream pull request](https://github.com/weiziqian/E-mount-impl-on-Techart-EA9/pull/3)
documents earlier Apple silicon experiments with HIDAPI, including the CHECK caveat.
This implementation uses Swift and IOKit.
