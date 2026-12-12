"""Build offline app resources from pinned upstream releases, without running an exe."""
from hashlib import sha256
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tools"), str(ROOT / "tools/win_updater")]
import cfgblock
import gen_optical
import verify_image

# GitHub asset digest, file offset of the .NET firmware.bin length, resource digest.
# Offsets are valid only for these exact files. Reject a replaced release asset.
RELEASES = {
    "2.4.0": ("228caae7581219f6bceab087e185bebb938f7c6a3f39ee4c6258b3eca7e82ee0",
              0xc09c, "722e8718c3f353433e5ed7359b16c42059ada116090e8da04ccdcbb457e85960"),
    "2.5.0": ("ff8dd2d5fb7ad5cc647019c657c0a16c77f96ec7c07f681f8923a6dd719cdfcb",
              0xb870, "0380f7a6b1a556c8e6fb994fc76b0beac8c36059eef469369265d91335c917ed"),
}
SOURCE = "https://github.com/weiziqian/E-mount-impl-on-Techart-EA9/releases/download"


def extract(version, cache):
    package_hash, offset, image_hash = RELEASES[version]
    package = cache / f"{version}.exe"
    if not package.exists():
        url = f"{SOURCE}/v{version}/Community.EA9.Firmware.Updater.v{version}.exe"
        raw = subprocess.check_output(["curl", "-fsSL", "--retry", "2", url])
        if sha256(raw).hexdigest() == package_hash:
            package.write_bytes(raw)
    else:
        raw = package.read_bytes()
    if sha256(raw).hexdigest() != package_hash:
        raise ValueError(f"Unexpected GitHub asset for {version}. Check {package}.")
    length, = struct.unpack_from("<I", raw, offset)
    image = raw[offset + 4:offset + 4 + length]
    if sha256(image).hexdigest() != image_hash or not verify_image.check(image, version):
        raise ValueError(f"Bad firmware image for {version}")
    frame, = re.findall(rb"\xf0\x2b\x00\x02\x00\x07.{36}\x55", image, re.DOTALL)
    if (frame[12] != int(version.replace(".", "")[:2], 16) or
            sum(frame[1:-3]) != int.from_bytes(frame[-3:-1], "little")):
        raise ValueError("Camera version or 0x07 checksum mismatch")
    start = cfgblock.find(image)
    block = image[start:start + cfgblock.SIZE]
    if cfgblock.pack(*cfgblock.parse(block)) != block:
        raise ValueError("Invalid default lens table")
    print(f"  configuration at 0x{start:x}, SHA-256 {image_hash}")
    return image


def prepare(out):
    cache = ROOT / "build/upstream"
    cache.mkdir(exist_ok=True, parents=True)
    out.mkdir(exist_ok=True, parents=True)
    for version in RELEASES:
        (out / f"{version}.bin").write_bytes(extract(version, cache))
    # Both releases use the same 296-byte encoder. The older UI allowed a
    # subset of the pupil distances. Generate all rows once with upstream code.
    optics = b"".join(gen_optical.build(mm, xpd) for mm in range(8, 601)
                      for xpd in gen_optical.XPD_CHOICES)
    (out / "optics.bin").write_bytes(optics)
    print("Optics:", len(optics), sha256(optics).hexdigest())
    shutil.copyfile(ROOT / "tools/win_updater/assets/hw_version.jpg", out / "hw_version.jpg")
    shutil.copyfile(ROOT / "LICENSE", out / "LICENSE.txt")


if __name__ == "__main__":
    prepare(Path(sys.argv[1]))
