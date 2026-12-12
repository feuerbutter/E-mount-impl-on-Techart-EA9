# EA9 for macOS

This native Mac port uses the LM-EA9 USB protocol from [ea9flash.py](../ea9flash.py)
and the configuration format from the [Windows updater](../win_updater).
It leaves the firmware source and the Windows updater unchanged.

**Physical USB testing on one LM-EA9.** On 2026-12-13, two independent
108 KiB backups agreed byte for byte. The Windows release template for 2.5.0
and the upstream encoder reproduced all 27,840 installed application bytes
using the recovered settings. The Mac review marked all eight slots unchanged.
The adapter acknowledged all 449 reports during one macOS write that added
three lens profiles and retained a fourth. Read-back after reconnecting is
pending. On-camera autofocus performance remains untested.
Start with a USB read and keep the Windows updater available.

## Build and open

On macOS 13 or later with Xcode and Python 3, run from the repository root.

```sh
tools/macos/build.sh
open "build/macos/EA9 Updater.app"
```

The build targets the host CPU. It produces a self-contained, ad hoc signed
app and `build/macos/EA9-Updater-<architecture>.zip`. This build has been
tested on Apple silicon. The app works offline without Python, a driver or
a Windows installation. It has no Developer ID signature or Apple notarization.

## First connection

1. Disconnect the camera and lens. Fit the LM-EA9 USB cap, use a data cable
   and connect one adapter. Close other updaters. Launching the app sends no
   USB commands. **Read & Back Up** only queries and reads the adapter.
2. The backup lives under `~/Library/Application Support/EA9 Updater/Backups/`.
   **Show backup in Finder** selects it. **Load Settings** copies a recognized
   release, hardware setting and all eight slots to the draft. The hardware
   setting comes from the firmware. Confirm it against your adapter and the
   photo under the question-mark button. USB cannot identify the mechanical
   revision. If recognition fails, keep the backup and check the installed
   version before considering a write.
3. The initial draft uses **2.4.0 stable**. Keep the version already working
   on the adapter for a controlled lens comparison. The **2.5.0 prerelease**
   changes homing, addresses battery drain and adds a homing reset at f/6.3.
   Upstream has not tested its new homing on version 1 hardware. Use **AF-C**
   for both releases. Upstream reports AF-S focus errors.
4. Pick the hardware setting to enable an offline **Preview**. To change an
   adapter after backing it up, open **Review Write** and check the firmware,
   hardware and every slot. The final **Write Firmware** confirmation replaces
   the application and the full lens table. Blank rows clear previous slots.
   Until that confirmation, all changes are local. An identical image is skipped.
5. Leave the Mac awake and USB connected throughout the transfer. Wait for
   all reports to be acknowledged. Keep the app open, reconnect the **same**
   adapter by USB and choose **Read & Verify**. This compares the application
   byte for byte with the exact image just sent. A failed or mismatched
   verification needs investigation before mounting the adapter on a camera.

**Load Backup** can also open a previous 108 KiB snapshot and restore the
settings to the draft if the application matches a bundled release. This
reconstructs the configuration from a known template. It never streams a raw
dump or restores motor calibration, logs or the bootloader. A fresh USB read
is required before writing to a reconnected device.

### Review all eight slots offline

Use **Load Backup** to start from a recognized file, edit the draft and open
**Preview**. The dialog names the comparison file. When a USB backup is
present, **Review Write** always compares against that USB read, even after
you load another file into the draft. A file alone never enables writing.

Each camera selector shows the existing and proposed lens name, focal length
and exit pupil. **Add**, **Change** and **Clear** identify the affected
selectors above the table. Scroll to read long names. **Empty** means a known
blank slot. Without a recognized reference the existing values are **Unknown**,
and a proposed blank says **May clear**.

The proposed column shows the actual prepared settings. It resolves **Auto**
and default names. Firmware 2.4.0 places a lone lens at f/2.5 even when you
entered it in a different row.

## Exit pupil distance (出瞳距)

Look into the back of the lens. The apparent aperture is the
[exit pupil](https://www.rp-photonics.com/entrance_and_exit_pupil.html).
EA9 uses its distance from the sensor at infinity, in millimetres. The
camera uses the optical profile for phase detection, particularly off-axis.
The mechanical VM lens has no electronic way to report this distance. The
physical aperture is still set on the lens ring. The f/1.2 in the preset is
part of the lens name. Upstream's optical model retains its f/1.8 reference.

**Auto** follows the [upstream estimate](../gen_optical.py). It starts a
35 mm lens at 35 mm. [Cosina's specifications for the VM III](https://www.cosina.co.jp/wp-content/uploads/2021/10/VM-35_12III-ENG-V1_0.pdf#page=7)
do not specify a measured exit pupil distance. Keep 35 mm if focus is reliable.
The firmware's lookup table already accounts for up to 4.5 mm of adapter
extension. It cannot learn the lens's infinity value by itself.

### Compare AF results on the Nokton 35 mm F1.2 III

The **30 / 35 / 40 mm test** preset replaces the draft with three slots.
All three use a 35 mm focal length. A single installation lets you switch
on the camera. No firmware writes are needed between sets of photos.
The preset leaves all five other slots blank. To retain an existing profile
in any of those slots, copy it back into the draft before writing and check
the review for any unintended **Clear** or **Change** entries.

| Camera selector | Exit pupil setting | Lens name suffix |
| --- | ---: | --- |
| f/2.5 | 30 mm | XPD30 |
| f/2.8 | 35 mm | XPD35 |
| f/3.2 | 40 mm | XPD40 |

1. Install and verify the test configuration only when ready for a firmware
   change. On the camera, set the selector f-stop and take one shot to switch.
   Allow the adapter to restart, then return the **camera** to its widest
   setting. Exclude each switch shot. Leave the **lens ring** at one actual
   aperture and keep its focus ring at infinity.
2. Use a tripod, stable light, fixed exposure, fixed processing and a flat
   textured target. Use AF-C with the same small focus area. Target centers
   are at 20%, 50% or 80% of the frame width, halfway down. Start off-center.
   Reacquire focus independently for each exposure. Take equal numbers per
   setting, at least three and preferably five or more. Avoid one long burst.
3. In **Compare photos**, choose the matching area. **Import by EXIF**
   groups all test shots when the camera preserves the exact preset names
   in `LensModel`. Otherwise load the groups separately. Use matching full-size
   JPEG, HEIC, PNG or TIFF files. Reset the groups before changing the area.
   Processing stays on this Mac.
4. If the same setting wins a repeat set, select that slot in camera or use
   **Use … in Draft** for a single-lens configuration. Check center focus as
   well. If the results disagree, keep the baseline. Applying the suggestion
   edits only the draft. It never initiates a transfer.

The app ranks relative sharpness for this body, lens, focus area and scene.
It decodes a common orientation at up to 3200 pixels on the long side, takes
a square one sixth of the short side and divides mean squared Sobel gradient
by 64 times grayscale variance. It shows median and median absolute deviation
(MAD). A recommendation requires the median to beat each alternative by more
than both 5% of the other median and twice the sum of their MADs. These are
heuristic thresholds. Low contrast, exposure differences, noise, changing
framing, field curvature and sharpening can bias the comparison. This test
does not measure an optical distance or establish statistical significance.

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

Tests compare all eight review rows against synthetic backups, including
unknown settings and single-lens placement. They compare complete single,
multiple and test-slot images with the
[reference encoder](../win_updater/cfgblock.py), simulate USB exchanges including
failed reads and interrupted writes, and check ranking, inconclusive cases
and EXIF grouping with synthetic PNG and JPEG targets.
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
