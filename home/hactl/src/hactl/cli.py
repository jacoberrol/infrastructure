"""hactl: manage Home Assistant /config from git.

Connection defaults can be overridden with environment variables:
  HACTL_HOST     ssh destination (default root@100.95.148.7, the HA Green on Tailscale)
  HACTL_PORT     ssh port (default 22)
  HACTL_SSH_KEY  private key path (default: none, use ssh-agent / ~/.ssh/config)
"""

import argparse
import os
import shlex
import subprocess
import sys
from pathlib import Path

from hactl.sync import filter_args

LOCAL_DIR = Path(__file__).resolve().parents[3] / "homeassistant"
REMOTE_DIR = "/config"

HOST = os.environ.get("HACTL_HOST", "root@100.95.148.7")
PORT = os.environ.get("HACTL_PORT", "22")
SSH_KEY = os.environ.get("HACTL_SSH_KEY")


def ssh_base() -> list[str]:
    cmd = ["ssh", "-o", "BatchMode=yes", "-p", PORT]
    if SSH_KEY:
        cmd += ["-i", os.path.expanduser(SSH_KEY)]
    return cmd


def rsync(src: str, dst: str, *extra: str) -> int:
    cmd = [
        "rsync", "-rlt", "--omit-dir-times", "--itemize-changes", "--checksum", "--delete",
        "-e", shlex.join(ssh_base()),
        *filter_args(), *extra, src, dst,
    ]
    return subprocess.call(cmd)


def remote(command: str) -> subprocess.CompletedProcess:
    return subprocess.run([*ssh_base(), HOST, command], capture_output=True, text=True)


def cmd_pull(_: argparse.Namespace) -> int:
    """Copy managed files from the device into git (device is only read)."""
    rc = rsync(f"{HOST}:{REMOTE_DIR}/", f"{LOCAL_DIR}/")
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
    res = remote(f"python3 -c {shlex.quote(script)}")
    if res.returncode != 0:
        print(res.stderr, file=sys.stderr)
        return res.returncode
    header = "# Installed via HACS on the device; recorded by `hactl pull`, not deployed.\n"
    (LOCAL_DIR / "custom_components.txt").write_text(header + res.stdout)
    return 0


def cmd_diff(_: argparse.Namespace) -> int:
    """Show what a deploy would change on the device (dry run, nothing written)."""
    return rsync(f"{LOCAL_DIR}/", f"{HOST}:{REMOTE_DIR}/", "--dry-run")


def cmd_check(_: argparse.Namespace) -> int:
    """Validate the git config with HA's own checker on the device (not yet implemented)."""
    print("hactl check: not implemented yet (phase 3)", file=sys.stderr)
    return 2


def cmd_deploy(_: argparse.Namespace) -> int:
    """Check, push managed files, and reload (not yet implemented)."""
    print("hactl deploy: not implemented yet (phase 3)", file=sys.stderr)
    return 2


def main() -> None:
    parser = argparse.ArgumentParser(prog="hactl", description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(required=True)
    for name, fn in [("pull", cmd_pull), ("diff", cmd_diff),
                     ("check", cmd_check), ("deploy", cmd_deploy)]:
        p = sub.add_parser(name, help=fn.__doc__)
        p.set_defaults(func=fn)
    args = parser.parse_args()
    sys.exit(args.func(args))


if __name__ == "__main__":
    main()
