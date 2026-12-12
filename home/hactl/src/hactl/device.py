"""SSH and rsync access to the Home Assistant device.

Connection defaults can be overridden with environment variables:
  HACTL_HOST     ssh destination (default root@100.95.148.7, the HA Green on Tailscale)
  HACTL_PORT     ssh port (default 22)
  HACTL_SSH_KEY  private key path (default: none, use ssh-agent / ~/.ssh/config)
"""

import os
import shlex
import subprocess

from hactl.sync import filter_args

REMOTE_DIR = "/config"

HOST = os.environ.get("HACTL_HOST", "root@100.95.148.7")
PORT = os.environ.get("HACTL_PORT", "22")
SSH_KEY = os.environ.get("HACTL_SSH_KEY")


def ssh_base() -> list[str]:
    cmd = ["ssh", "-o", "BatchMode=yes", "-p", PORT]
    if SSH_KEY:
        cmd += ["-i", os.path.expanduser(SSH_KEY)]
    return cmd


def rsync(src: str, dst: str, *extra: str, capture: bool = False) -> subprocess.CompletedProcess:
    push = dst.startswith(f"{HOST}:")
    cmd = [
        "rsync", "-rlt", "--omit-dir-times", "--itemize-changes", "--checksum", "--delete",
        "-e", shlex.join(ssh_base()),
        *filter_args(push=push), *extra, src, dst,
    ]
    return subprocess.run(cmd, capture_output=capture, text=True)


def remote(command: str, capture: bool = True) -> subprocess.CompletedProcess:
    """Run a shell command in the SSH add-on (which has the `ha` CLI and
    $SUPERVISOR_TOKEN for the Supervisor and Core APIs)."""
    return subprocess.run([*ssh_base(), HOST, command], capture_output=capture, text=True)


def core_api_get(path: str) -> str:
    """Shell snippet that GETs from the Core REST API through the Supervisor proxy."""
    return (
        'curl -sf -H "Authorization: Bearer $SUPERVISOR_TOKEN" '
        f"http://supervisor/core/api/{path}"
    )


def core_api_post(path: str) -> str:
    """Shell snippet that POSTs to the Core REST API through the Supervisor proxy."""
    return (
        'curl -sf -X POST -H "Authorization: Bearer $SUPERVISOR_TOKEN" '
        f"http://supervisor/core/api/{path}"
    )
