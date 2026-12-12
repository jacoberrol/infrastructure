#!/usr/bin/env python3
"""Physically verify that Home Assistant can switch a light, using the Mac's camera.

    python3 light_check.py light.living_room [--cycles 3]
    python3 light_check.py switch.kitchen_switch

Works for any `light.*` or `switch.*` entity that drives a visible light.

1. Calibrate: twice, turn the light off and take a frame, then on and take a
   frame. The patch that brightens most in both pairs is the bulb, and the
   on/off threshold is halfway between its brightness levels. This runs on every
   invocation, so a nudged laptop is fine as long as the light is in view.
2. Cycle: turn the light off and on through HA, and after each change check
   both HA's reported state and what the camera sees.

Exits 0 if every step agrees, 1 on any mismatch, 2 if calibration can't find
the light (not in frame, or it didn't respond). Frames are kept in --out for
review. Keep people out of frame while it runs.

Needs macOS (`sips`), `imagesnap` and ssh access to the HA SSH add-on; see
README.md. Stdlib only. Honours HACTL_HOST / HACTL_PORT / HACTL_SSH_KEY.
"""

import argparse
import json
import os
import shlex
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HOST = os.environ.get("HACTL_HOST", "root@100.95.148.7")
PORT = os.environ.get("HACTL_PORT", "22")
SSH_KEY = os.environ.get("HACTL_SSH_KEY")

W, H = 480, 270  # analysis resolution (frames are downscaled to this)
PATCH = 8  # bulb patch size at analysis resolution
MIN_CONTRAST = 30  # on/off brightness gap below which calibration fails
SETTLE = 3.0  # default seconds to wait after a command before looking


def ha_api(method: str, path: str, body: dict | None = None) -> str:
    """Call the HA REST API from the SSH add-on (it has SUPERVISOR_TOKEN)."""
    curl = f'curl -sf -X {method} -H "Authorization: Bearer $SUPERVISOR_TOKEN" -H "Content-Type: application/json"'
    if body is not None:
        curl += " -d " + shlex.quote(json.dumps(body))
    curl += f" http://supervisor/core/api/{path}"
    ssh = ["ssh", "-o", "BatchMode=yes", "-p", PORT]
    if SSH_KEY:
        ssh += ["-i", SSH_KEY]
    return subprocess.run([*ssh, HOST, curl], capture_output=True, text=True, check=True).stdout


def set_light(entity: str, state: str) -> None:
    domain = entity.split(".")[0]  # light.turn_on, switch.turn_on, ...
    ha_api("POST", f"services/{domain}/turn_{state}", {"entity_id": entity})


def ha_state(entity: str) -> str:
    return json.loads(ha_api("GET", f"states/{entity}"))["state"]


def capture(path: Path) -> list[list[float]]:
    """Take a frame and return its luma as rows of floats at W x H."""
    subprocess.run(["imagesnap", "-q", "-w", "1.5", str(path)], check=True, capture_output=True)
    bmp = path.with_suffix(".bmp")
    subprocess.run(
        ["sips", "-z", str(H), str(W), "-s", "format", "bmp", str(path), "--out", str(bmp)],
        check=True, capture_output=True,
    )
    b = bmp.read_bytes()
    off = struct.unpack("<I", b[10:14])[0]
    w, h = struct.unpack("<ii", b[18:26])
    bpp = struct.unpack("<H", b[28:30])[0] // 8
    stride = (w * bpp + 3) // 4 * 4
    rows = []
    for y in range(abs(h)):
        r = off + y * stride
        rows.append([0.299 * b[r + x * bpp + 2] + 0.587 * b[r + x * bpp + 1] + 0.114 * b[r + x * bpp] for x in range(w)])
    return rows if h < 0 else rows[::-1]  # top-down


def patch_mean(img, x: int, y: int) -> float:
    return sum(sum(img[y + j][x : x + PATCH]) for j in range(PATCH)) / PATCH**2


def find_bulb(pairs) -> tuple[int, int, float]:
    """Top-left of the patch that brightened most in every (off, on) pair.

    Scoring by the smallest brightening across pairs means something that
    changed only once (a chair moved, someone walked past) can't win.
    """
    best = (0, 0, -1e9)
    step = PATCH // 2
    for y in range(0, H - PATCH, step):
        for x in range(0, W - PATCH, step):
            d = min(patch_mean(on, x, y) - patch_mean(off, x, y) for off, on in pairs)
            if d > best[2]:
                best = (x, y, d)
    return best


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("entity", help="light.* or switch.* entity id")
    p.add_argument("--cycles", type=int, default=3)
    p.add_argument("--settle", type=float, default=SETTLE, help="seconds to wait after each command (raise for cloud integrations)")
    p.add_argument("--out", type=Path, default=Path(tempfile.mkdtemp(prefix="light_check-")))
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)

    pairs = []
    for n in (1, 2):
        frames = []
        for state in ("off", "on"):
            set_light(a.entity, state)
            time.sleep(a.settle)
            frames.append(capture(a.out / f"calib{n}-{state}.jpg"))
        pairs.append(tuple(frames))
    x, y, gap = find_bulb(pairs)
    lo = max(patch_mean(off, x, y) for off, _ in pairs)
    hi = min(patch_mean(on, x, y) for _, on in pairs)
    print(f"calibration: bulb at ({x * 1920 // W}, {y * 1080 // H}) in a 1920x1080 frame, off {lo:.0f} / on {hi:.0f}")
    if gap < MIN_CONTRAST:
        print(f"FAIL calibration: brightest change is only {gap:.0f}; is the light in frame and did it turn on?")
        print(f"frames: {a.out}")
        return 2
    threshold = (lo + hi) / 2

    failed = 0
    for i in range(1, a.cycles + 1):
        for want in ("off", "on"):
            set_light(a.entity, want)
            time.sleep(a.settle)
            lum = patch_mean(capture(a.out / f"cycle{i}-{want}.jpg"), x, y)
            seen = "on" if lum > threshold else "off"
            state = ha_state(a.entity)
            ok = seen == want and state == want
            failed += not ok
            print(f"{'PASS' if ok else 'FAIL'} cycle {i}: asked {want:<3}  HA {state:<11} camera {seen:<3} ({lum:.0f})")
    print(f"frames: {a.out}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
