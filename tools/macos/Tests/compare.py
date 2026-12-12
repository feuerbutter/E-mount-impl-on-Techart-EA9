"""Check the complete Swift outputs against upstream's independent reference packer."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "win_updater"))
import cfgblock

resources, output = map(Path, sys.argv[1:])
empty = (0, "", 0)
lens = (35, "Voigtlander VM Nokton 35mm F1.2 III", 35)
for version in ["2.4.0", "2.5.0"]:
    base = (resources / f"{version}.bin").read_bytes()
    pos = cfgblock.find(base)
    for name in ["nokton", "multi", "sweep"]:
        slots = [empty] * 8
        if name == "nokton":
            slots[0] = lens
            hw = 2
        elif name == "sweep":
            for i, pupil in enumerate([30, 35, 40]):
                slots[i] = (35, f"VM 35mm F1.2 III XPD{pupil}", pupil)
            hw = 2
        else:
            slots[1], slots[3] = (8, "Community EA9 Adapter", 30), lens
            slots[7] = (600, "a" * 63, 37.5 if version == "2.5.0" else 70)
            hw = 1
        expected = base[:pos] + cfgblock.pack(hw, slots) + base[pos + cfgblock.SIZE:]
        if (output / f"{version}-{name}.bin").read_bytes() != expected:
            raise SystemExit(f"Mismatch in {version} {name}")
        print(f"{version} {name} matches cfgblock.pack and every surrounding firmware byte")
