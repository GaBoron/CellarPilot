"""Read the pinned community Repentance+ profile without touching a game slot.

Default to ~/.cellarpilot/rep-plus-dead-god.dat. PILOT_TEST_SAVE may select
another copy with the same name and contents for the offline simulator.
Run python test/play.py check_unlocked '{}' to compare against negative
controls. inventory_matrix and switch_matrix also honor the grants.
Source: https://github.com/Zamiell/isaac-save-installer/blob/3a3f073c443138cca3ae24344176d3d2f0b1b601/saves/Repentance%2B/persistentgamedata.dat
Layout: https://github.com/TeamREPENTOGON/REPENTOGON/blob/1.1.2g/repentogon/SaveSyncing/SaveFile.h
No slot discovery, Steam access, save installation or game launch.
"""
import hashlib
import os
from pathlib import Path
import struct

EXPECTED = "c070f089e613455c509e8108f42c072264caa77ded8896aa51e5889eb10512a6"
DEFAULT = Path.home() / ".cellarpilot" / "rep-plus-dead-god.dat"
# In selectable player order, starting with Isaac (always available).
CHARACTERS = (0, 1, 2, 3, 32, 42, 67, 79, 80, 81, 82, 199, 251, 340, 390, 404, 405, *range(474, 491))
GATES = (34, 57, 78, 234, 320, 341, 407, 635)
GRANTS = (29, 191, 236, 237, 245, 248, 250, 331, 334)
REQUIRED = sorted({637, *CHARACTERS[1:], *GATES, *GRANTS})


def verified(path):
    path = path.resolve(strict=True)
    if path.name != "rep-plus-dead-god.dat" or path.stat().st_size != 18036:
        raise ValueError("Expected the isolated Repentance+ test fixture")
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != EXPECTED:
        raise ValueError("Unexpected community save revision")
    if data[:16] != b"ISAACNGSAVE09R  ":
        raise ValueError("Unexpected save format")
    offset = 20
    for index in range(1, 12):
        tag, size, count = struct.unpack_from("<III", data, offset)
        offset += 12
        if tag != index:
            raise ValueError("Unexpected chunk order")
        if tag == 11:
            start = offset
            for section in (4, 2, 3, 1):
                number, length = struct.unpack_from("<II", data, offset)
                if section != number or length % 4:
                    raise ValueError("Invalid bestiary")
                offset += 8 + length * 2
            if count != 4 or offset - start != 32 + size * 2:
                raise ValueError("Unexpected bestiary size")
        else:
            # Some boolean arrays declare four bytes per entry but store one.
            if size != count * (1 if tag == 1 else 4):
                raise ValueError("Invalid chunk length")
            if tag == 1:
                unlocked = data[offset:offset+count]
            offset += count * (4 if tag in (2, 3, 8, 9) else 1)
    if offset != len(data) - 8 or unlocked != bytes([0]) + bytes([1]) * 641:
        raise ValueError("Incomplete Repentance+ profile")
    return data, unlocked


def read():
    return verified(Path(os.environ.get("PILOT_TEST_SAVE", DEFAULT)))[1]


def benefits(flags):
    """Return only the grant IDs understood by the reduced Lua host."""
    return "," + ",".join(str(i) for i in GRANTS if flags[i]) + ","


def check(load_game):
    flags = read()
    results = {}
    for effect, flag in (("d6", 29), ("paperClip", 245), ("woodenNickel", 236)):
        control_flags = bytearray(flags)
        control_flags[flag] = 0
        actual = load_game().unlockCase(effect, benefits(flags))
        control = load_game().unlockCase(effect, benefits(control_flags))
        if not actual or control:
            raise AssertionError(f"Unexpected unlock-dependent input for {effect}: {actual}, {control}")
        results[effect] = {"with_unlock": actual, "without_unlock": control}
    return {"achievements": sum(flags), "deadGod": bool(flags[637]),
            "roles": sum(not i or bool(flags[i]) for i in CHARACTERS),
            "gate_flags": sum(flags[i] for i in GATES), "simulated_inputs": results}
