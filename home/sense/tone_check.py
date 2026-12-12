#!/usr/bin/env python3
"""Physically verify that Home Assistant can play sound on a speaker, using the Mac's microphone.

    python3 tone_check.py media_player.living_room
    python3 tone_check.py media_player.living_room media_player.kitchen media_player.living_room_soundbar

For each speaker in turn: start recording, have HA play a 4 s 1 kHz tone on it
as an announcement (Sonos plays it over whatever is on, then restores it, so
queues and groups are untouched), and compare the energy around 1 kHz in the
loudest second against a silent baseline recorded first. Room noise and speech
barely register in that narrow band; a speaker in the room is typically 10x+.

The tone is generated with sox and uploaded to /config/www/sense/tone_1k.wav on
the device (served at http://<HA LAN address>:8123/local/sense/tone_1k.wav),
since the speaker fetches it from HA itself, and deleted again at the end
(unless --keep-tone). That path is not managed by hactl.

Raises the Mac's input volume for the run and restores it afterwards.

Exits 0 if every speaker was heard, 1 if any wasn't (or HA rejected the call).
Recordings are kept in --out. Keep the room fairly quiet while it runs.

Needs macOS (`osascript`), sox (`rec`, `sox`) and ssh access to the HA SSH
add-on; see README.md. Stdlib only. Honours HACTL_HOST / HACTL_PORT /
HACTL_SSH_KEY.
"""

import argparse
import json
import os
import re
import shlex
import subprocess
import sys
import tempfile
import time
from pathlib import Path

HOST = os.environ.get("HACTL_HOST", "root@100.95.148.7")
PORT = os.environ.get("HACTL_PORT", "22")
SSH_KEY = os.environ.get("HACTL_SSH_KEY")

TONE_HZ = 1000
TONE_SECONDS = 4
DEVICE_TONE = "/config/www/sense/tone_1k.wav"
RECORD_SECONDS = 10
PLAY_AT = 2.0  # seconds into the recording to start the tone
BASELINE = 1.5  # seconds of silence at the start used as a baseline
TAIL = 2  # seconds of silence at the end (after the tone) used as a baseline
SUSTAINED = 3  # 1 s windows the tone must fill to count
MIN_RATIO = 3.0  # band RMS over baseline needed to count as heard


def ssh(cmd: str, stdin: bytes | None = None) -> str:
    args = ["ssh", "-o", "BatchMode=yes", "-p", PORT]
    if SSH_KEY:
        args += ["-i", SSH_KEY]
    return subprocess.run([*args, HOST, cmd], input=stdin, capture_output=True, check=True).stdout.decode()


def ha_api(method: str, path: str, body: dict | None = None) -> str:
    """Call the HA REST API from the SSH add-on (it has SUPERVISOR_TOKEN)."""
    curl = f'curl -sf -X {method} -H "Authorization: Bearer $SUPERVISOR_TOKEN" -H "Content-Type: application/json"'
    if body is not None:
        curl += " -d " + shlex.quote(json.dumps(body))
    curl += f" http://supervisor/core/api/{path}"
    return ssh(curl)


def ha_lan_url() -> str:
    """http://<primary LAN IPv4>:8123, as the speakers on the LAN see HA."""
    info = json.loads(ssh("ha network info --raw-json"))
    for iface in info["data"]["interfaces"]:
        if iface.get("primary") and iface["ipv4"]["address"]:
            return "http://" + iface["ipv4"]["address"][0].split("/")[0] + ":8123"
    raise SystemExit("couldn't find HA's LAN address; pass --ha-url")


def upload_tone(workdir: Path) -> None:
    wav = workdir / "tone_1k.wav"
    subprocess.run(
        ["sox", "-q", "-n", "-r", "48000", "-c", "1", "-b", "16", str(wav),
         "synth", str(TONE_SECONDS), "sine", str(TONE_HZ), "vol", "0.5", "fade", "0.05", str(TONE_SECONDS), "0.05"],
        check=True,
    )
    ssh(f"mkdir -p {shlex.quote(str(Path(DEVICE_TONE).parent))} && cat > {shlex.quote(DEVICE_TONE)}", wav.read_bytes())


def remove_tone() -> None:
    """Delete the tone, and its folder if nothing else is in it."""
    d = shlex.quote(str(Path(DEVICE_TONE).parent))
    ssh(f"rm -f {shlex.quote(DEVICE_TONE)}; rmdir {d} 2>/dev/null; true")


def band_rms(wav: Path, start: float, length: float) -> float:
    """RMS amplitude of the recording within +-50 Hz of the tone."""
    out = subprocess.run(
        ["sox", str(wav), "-n", "trim", str(start), str(length), "sinc", f"{TONE_HZ - 50}-{TONE_HZ + 50}", "stat"],
        capture_output=True, text=True,
    ).stderr
    m = re.search(r"RMS\s+amplitude:\s+([0-9.eE+-]+)", out)
    if not m:
        raise RuntimeError(f"sox stat output not understood: {out[:200]}")
    return float(m.group(1))


def input_volume() -> int:
    return int(subprocess.run(["osascript", "-e", "input volume of (get volume settings)"],
                              capture_output=True, text=True, check=True).stdout.strip())


def set_input_volume(v: int) -> None:
    subprocess.run(["osascript", "-e", f"set volume input volume {v}"], check=True)


def check(entity: str, url: str, volume: int, out: Path) -> bool:
    wav = out / f"{entity.split('.', 1)[1]}.wav"
    rec = subprocess.Popen(["rec", "-q", "-r", "48000", "-c", "1", str(wav), "trim", "0", str(RECORD_SECONDS)])
    try:
        time.sleep(PLAY_AT)
        try:
            ha_api("POST", "services/media_player/play_media", {
                "entity_id": entity,
                "media_content_id": url,
                "media_content_type": "music",
                "announce": True,
                "extra": {"volume": volume},  # Sonos announcement volume, 0-100
            })
            api = "ok"
        except subprocess.CalledProcessError:
            api = "rejected"
    finally:
        rec.wait()
    # Baseline: the quieter of the silence before the tone and the silence
    # after it, so someone talking at the start can't inflate it.
    base = min(band_rms(wav, 0, BASELINE), band_rms(wav, RECORD_SECONDS - TAIL, TAIL))
    # Score the 3rd-loudest 1 s window after the request: the tone lasts 4 s,
    # so it fills at least 3 windows, while a one-off noise fills one.
    windows = sorted((band_rms(wav, t, 1) for t in range(int(PLAY_AT), RECORD_SECONDS - TAIL)), reverse=True)
    ratio = windows[SUSTAINED - 1] / max(base, 1e-9)
    ok = api == "ok" and ratio >= MIN_RATIO
    print(f"{'PASS' if ok else 'FAIL'} {entity:<40} HA {api:<8} 1 kHz {ratio:5.1f}x baseline")
    return ok


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("entities", nargs="+", help="media_player.* entity ids, checked one at a time")
    p.add_argument("--volume", type=int, default=25, help="announcement volume, 0-100 (default 25)")
    p.add_argument("--ha-url", help="base URL the speakers use to reach HA (default: its LAN address)")
    p.add_argument("--input-volume", type=int, default=80, help="Mac input volume during the run (restored after)")
    p.add_argument("--keep-tone", action="store_true", help="leave the tone file on the device afterwards")
    p.add_argument("--out", type=Path, default=Path(tempfile.mkdtemp(prefix="tone_check-")))
    a = p.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)

    url = (a.ha_url or ha_lan_url()).rstrip("/") + "/local/" + DEVICE_TONE.removeprefix("/config/www/")
    upload_tone(a.out)

    original = input_volume()
    set_input_volume(a.input_volume)
    failed = 0
    try:
        for i, entity in enumerate(a.entities):
            if i:
                time.sleep(3)  # let the previous announcement finish and restore
            failed += not check(entity, url, a.volume, a.out)
    finally:
        set_input_volume(original)
        if not a.keep_tone:
            remove_tone()
    print(f"recordings: {a.out}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
