"""Push the managed config to the device and apply it.

Steps, stopping at the first failure:
  1. refuse if homeassistant/ has uncommitted changes (what's deployed is
     always a commit)
  2. local config check (hactl check)
  3. dry run: show exactly which files would change; without --restart,
     refuse if the config sets up an integration Core hasn't loaded
     (reloading can't start it); then ask to confirm
  4. back up the managed files on the device to /config/.hactl/backups/
  5. rsync the managed files
  6. `ha core check` on the device; if it fails, restore the backup
  7. reload YAML config (homeassistant.reload_all), or restart Core with
     --restart. Reloading does not run any automations.
"""

import shlex
import subprocess
import sys
import time
from pathlib import Path

from hactl import check, device, domains
from hactl.sync import format_itemized, managed_names, parse_itemized

BACKUP_DIR = ".hactl/backups"
KEEP_BACKUPS = 10

# Changes to these need a Core restart; reload_all only covers reloadable
# integrations (automations, scripts, scenes, templates, groups, ...).
RESTART_HINTS = ("configuration.yaml",)


def git_dirty(path: Path) -> bool:
    out = subprocess.run(["git", "status", "--porcelain", "--", str(path)],
                         capture_output=True, text=True, check=True).stdout
    return bool(out.strip())


def remote_ok(command: str, what: str) -> bool:
    res = device.remote(command)
    if res.returncode != 0:
        print(f"{what} failed:\n{res.stdout}{res.stderr}", file=sys.stderr)
        return False
    return True


def backup() -> str | None:
    name = f"{BACKUP_DIR}/{time.strftime('%Y%m%d-%H%M%S')}.tgz"
    names = " ".join(shlex.quote(n) for n in managed_names())
    cmd = (
        f"cd {device.REMOTE_DIR} && mkdir -p {BACKUP_DIR} && "
        f"tar czf {name} $(ls -d {names} 2>/dev/null) && "
        f"ls -1t {BACKUP_DIR}/*.tgz | tail -n +{KEEP_BACKUPS + 1} | xargs -r rm -f"
    )
    return name if remote_ok(cmd, "Backup") else None


def restore(name: str) -> bool:
    names = " ".join(shlex.quote(n) for n in managed_names())
    cmd = f"cd {device.REMOTE_DIR} && rm -rf {names} && tar xzf {name}"
    return remote_ok(cmd, "Restore")


def unloaded_domains(config_dir: Path) -> list[str] | None:
    """Domains the config sets up that Core hasn't loaded (None on error)."""
    res = device.remote(device.core_api_get("config"))
    try:
        loaded = domains.loaded_domains(res.stdout)
    except (ValueError, KeyError, TypeError):
        print(f"Can't read the loaded integrations from Core (is it running?)\n"
              f"{res.stderr}Rerun with --restart to deploy anyway.", file=sys.stderr)
        return None
    return domains.not_loaded(domains.config_domains(config_dir), loaded)


def run(config_dir: Path, *, yes: bool, restart: bool, allow_dirty: bool) -> int:
    if git_dirty(config_dir) and not allow_dirty:
        print("homeassistant/ has uncommitted changes; commit first "
              "(or pass --allow-dirty).", file=sys.stderr)
        return 1

    local_version = (config_dir / ".HA_VERSION").read_text().strip()
    res = device.remote(f"cat {device.REMOTE_DIR}/.HA_VERSION")
    if res.returncode != 0:
        print(f"Can't reach the device:\n{res.stderr}", file=sys.stderr)
        return 1
    if res.stdout.strip() != local_version:
        print(f"Device runs HA {res.stdout.strip()} but git has {local_version}; "
              "run `hactl pull` and commit so the check uses the right version.",
              file=sys.stderr)
        return 1

    if check.run(config_dir) != 0:
        print("Local config check failed; nothing was deployed.", file=sys.stderr)
        return 1

    dry = device.rsync(f"{config_dir}/", f"{device.HOST}:{device.REMOTE_DIR}/",
                       "--dry-run", capture=True)
    if dry.returncode != 0:
        print(dry.stderr, file=sys.stderr)
        return dry.returncode
    changes = parse_itemized(dry.stdout)
    if not changes:
        print("Device already matches git; nothing to deploy.")
        return 0

    print("\nFiles that will change on the device:")
    print(format_itemized(dry.stdout, indent="  "))
    if not restart:
        new = unloaded_domains(config_dir)
        if new is None:
            return 1
        if new:
            print(f"\n{domains.restart_message(new)}\nNothing was changed.",
                  file=sys.stderr)
            return 1
    needs_restart = any(c in RESTART_HINTS for c in changes)
    apply = "restart Home Assistant Core" if restart else "reload YAML config"
    if needs_restart and not restart:
        print("\nNote: configuration.yaml changed. Reloading may not pick up every "
              "change; rerun with --restart if something doesn't apply.")
    if not yes and input(f"\nDeploy and {apply}? [y/N] ").strip().lower() != "y":
        print("Aborted; nothing was changed.")
        return 1

    name = backup()
    if not name:
        return 1
    print(f"Backed up current config to {device.REMOTE_DIR}/{name}")

    if device.rsync(f"{config_dir}/", f"{device.HOST}:{device.REMOTE_DIR}/").returncode != 0:
        print("Sync failed; restoring backup.", file=sys.stderr)
        restore(name)
        return 1

    if not remote_ok("ha core check", "Device config check"):
        print("Restoring backup; Home Assistant was not reloaded.", file=sys.stderr)
        return 1 if restore(name) else 2

    if restart:
        ok = remote_ok("ha core restart", "Restart")
    else:
        ok = remote_ok(device.core_api_post("services/homeassistant/reload_all"), "Reload")
    if ok:
        print(f"Deployed. Undo with: hactl rollback {Path(name).name}")
    return 0 if ok else 1


def rollback(backup_name: str | None, *, yes: bool) -> int:
    """Restore a backup made by deploy (latest by default) and reload."""
    if backup_name is None:
        res = device.remote(f"ls -1t {device.REMOTE_DIR}/{BACKUP_DIR}/*.tgz 2>/dev/null | head -1")
        if not res.stdout.strip():
            print("No backups found on the device.", file=sys.stderr)
            return 1
        backup_name = Path(res.stdout.strip()).name
    name = f"{BACKUP_DIR}/{backup_name}"
    if not yes and input(f"Restore {name} and reload? [y/N] ").strip().lower() != "y":
        print("Aborted; nothing was changed.")
        return 1
    if not restore(name) or not remote_ok("ha core check", "Device config check"):
        return 1
    return 0 if remote_ok(device.core_api_post("services/homeassistant/reload_all"),
                          "Reload") else 1
