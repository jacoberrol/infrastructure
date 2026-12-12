"""Validate the config locally with Home Assistant's own checker.

Runs `hass --script check_config` from the exact HA version in .HA_VERSION,
via uvx, against a copy of homeassistant/ with secrets.yaml generated from
secrets.example.yaml. Nothing touches the device, so this is safe to run any
time and is what CI runs.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path

# HA 2026.x needs a recent Python; uv fetches it if it isn't installed.
PYTHON = os.environ.get("HACTL_CHECK_PYTHON", ">=3.14.2")

CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "hactl"


def prepare(config_dir: Path, version: str) -> Path:
    """Copy the config into a per-version work dir, keeping its deps/ cache
    (check_config pip-installs integration requirements there)."""
    work = CACHE / f"check-{version}"
    work.mkdir(parents=True, exist_ok=True)
    for child in work.iterdir():
        if child.name == "deps":
            continue
        shutil.rmtree(child) if child.is_dir() else child.unlink()
    shutil.copytree(config_dir, work, dirs_exist_ok=True)
    shutil.copy(config_dir / "secrets.example.yaml", work / "secrets.yaml")
    return work


def run(config_dir: Path) -> int:
    version = (config_dir / ".HA_VERSION").read_text().strip()
    work = prepare(config_dir, version)
    print(f"Checking config with Home Assistant {version} (local, first run is slow)...",
          flush=True)
    proc = subprocess.run(
        ["uvx", "-q", "--python", PYTHON, "--from", f"homeassistant=={version}",
         "hass", "--script", "check_config", "-c", str(work)],
        capture_output=True, text=True,
    )
    errors = 0
    for line in (proc.stdout + proc.stderr).splitlines():
        if "Attempting install of" in line or "Testing configuration at" in line:
            continue
        # check_config exits 0 when an automation or script is invalid: HA just
        # logs an ERROR and disables it. Treat those as failures too.
        if line.startswith(("ERROR:", "CRITICAL:")):
            errors += 1
        print(line.replace(str(work) + "/", ""))
    failed = proc.returncode != 0 or errors > 0
    print("Config check FAILED." if failed else "Config OK.")
    return 1 if failed else 0
