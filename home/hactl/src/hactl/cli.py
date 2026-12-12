"""hactl: manage Home Assistant /config from git.

  pull      device -> git (read-only on the device)
  diff      what a deploy would change on the device (dry run)
  check     validate locally with HA's own checker (never touches the device)
  deploy    check, back up, sync, verify on device, reload
  rollback  restore a backup made by deploy

Connection settings: HACTL_HOST, HACTL_PORT, HACTL_SSH_KEY (see hactl.device).
"""

import argparse
import shlex
import subprocess
import sys
from pathlib import Path

from hactl import check, deploy, device
from hactl.sync import format_itemized

LOCAL_DIR = Path(__file__).resolve().parents[3] / "homeassistant"


def cmd_pull(_: argparse.Namespace) -> int:
    """Copy managed files from the device into git (device is only read)."""
    rc = show(device.rsync(f"{device.HOST}:{device.REMOTE_DIR}/", f"{LOCAL_DIR}/",
                           capture=True))
    if rc == 0:
        rc = write_custom_components()
    return rc


def write_custom_components() -> int:
    """Record installed custom integrations and their versions (not their code)."""
    script = (
        "import json, glob\n"
        "for m in sorted(glob.glob('/config/custom_components/*/manifest.json')):\n"
        "    d = json.load(open(m))\n"
        "    print(d['domain'], d.get('version', '?'), d.get('documentation', ''))\n"
    )
    res = device.remote(f"python3 -c {shlex.quote(script)}")
    if res.returncode != 0:
        print(res.stderr, file=sys.stderr)
        return res.returncode
    header = "# Installed via the Marketplace (formerly HACS) on the device; recorded by `hactl pull`, not deployed.\n"
    (LOCAL_DIR / "custom_components.txt").write_text(header + res.stdout)
    return 0


def cmd_diff(_: argparse.Namespace) -> int:
    """Show what a deploy would change on the device (dry run, nothing written)."""
    return show(device.rsync(f"{LOCAL_DIR}/", f"{device.HOST}:{device.REMOTE_DIR}/",
                             "--dry-run", capture=True))


def show(res: subprocess.CompletedProcess) -> int:
    """Print rsync's itemized changes, summarising timestamp-only files."""
    if text := format_itemized(res.stdout):
        print(text)
    if res.stderr:
        print(res.stderr, end="", file=sys.stderr)
    return res.returncode


def cmd_check(_: argparse.Namespace) -> int:
    """Validate the config locally with HA's own checker (no device access)."""
    return check.run(LOCAL_DIR)


def cmd_deploy(args: argparse.Namespace) -> int:
    """Check, back up, sync, verify on the device, then reload (or --restart)."""
    return deploy.run(LOCAL_DIR, yes=args.yes, restart=args.restart,
                      allow_dirty=args.allow_dirty)


def cmd_rollback(args: argparse.Namespace) -> int:
    """Restore a deploy backup on the device (latest by default) and reload."""
    return deploy.rollback(args.backup, yes=args.yes)


def main() -> None:
    parser = argparse.ArgumentParser(prog="hactl", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(required=True)
    for name, fn in [("pull", cmd_pull), ("diff", cmd_diff), ("check", cmd_check),
                     ("deploy", cmd_deploy), ("rollback", cmd_rollback)]:
        p = sub.add_parser(name, help=fn.__doc__)
        p.set_defaults(func=fn)
        if name in ("deploy", "rollback"):
            p.add_argument("-y", "--yes", action="store_true", help="don't ask to confirm")
        if name == "deploy":
            p.add_argument("--restart", action="store_true",
                           help="restart Core instead of reloading YAML")
            p.add_argument("--allow-dirty", action="store_true",
                           help="deploy uncommitted changes")
        if name == "rollback":
            p.add_argument("backup", nargs="?", help="backup file name (default: latest)")
    args = parser.parse_args()
    sys.exit(args.func(args))


if __name__ == "__main__":
    main()
