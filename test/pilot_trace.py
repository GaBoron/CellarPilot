"""Compare aligned live and accelerated input records without guessing missing frames."""
from pathlib import Path


def read(path, seed):
    data = None
    with Path(path).open(encoding="utf-8", errors="replace") as log:
        recording = False
        for line in log:
            parts = line.partition("[PilotTrace] ")[2].split()
            if not parts:
                continue
            if parts[0] == "start":
                # A later F8 session may already be past the fault.
                if recording and data["masks"]:
                    break
                recording = int(parts[1]) == seed
                if recording:
                    data = dict(seed=seed, start=parts[2:], masks=[], digests={})
            elif recording and int(parts[0]) == seed:
                _, tick, digest, masks = parts
                tick = int(tick)
                if len(masks) % 3 or tick != len(data["masks"]) + len(masks)//3:
                    raise ValueError("missing or duplicated trace frames")
                data["masks"].extend(int(masks[i:i+3], 16) for i in range(0, len(masks), 3))
                data["digests"][tick] = int(digest)
    if not data or not data["masks"]:
        raise ValueError("No complete trace block for this seed")
    return data


def compare(reference, candidate, seed):
    left, right = read(reference, seed), read(candidate, seed)
    if left["start"] != right["start"]:
        return {"status": "different-start", "reference": left["start"], "candidate": right["start"]}
    compared = 0
    for i, (a, b) in enumerate(zip(left["masks"], right["masks"]), 1):
        if a != b:
            return {"status": "input-diverged", "frame": i, "reference": a, "candidate": b}
        digest = left["digests"].get(i)
        if digest is not None and i in right["digests"]:
            if right["digests"][i] != digest:
                return {"status": "trajectory-diverged", "after": compared, "by": i}
            compared = i
    complete = compared == len(left["masks"]) == len(right["masks"])
    return {"status": "matching-records" if complete else "partial", "checked_through": compared}
