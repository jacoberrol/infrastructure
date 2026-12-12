"""Which integrations the YAML config sets up, so deploy can tell when it adds
one that Home Assistant hasn't loaded.

`homeassistant.reload_all` only reloads integrations that are already loaded.
A top-level key for an integration that isn't loaded yet (say `group:`)
deploys and passes `ha core check`, but nothing appears until Core restarts.

An integration is set up by a top-level key in configuration.yaml or in any
package under packages/ (loaded with `!include_dir_named`, so each file is one
package whose top-level keys are integration domains). The files use HA's
custom YAML tags (`!include`, `!secret`, ...), so rather than parse YAML this
reads the keys off unindented lines, which is all that's needed here.

The comparison is against what Core has actually loaded (the `components` of
GET /api/config), not against the device's YAML: `default_config` and UI
config entries load many integrations without a YAML key (input_number,
timer, light, ...), and adding a key for one of those reloads fine.
"""

import json
import re
from pathlib import Path

# `domain:` or `domain label:` (HA allows labelled duplicates such as
# `automation manual:`) at the start of a line.
TOP_LEVEL_KEY = re.compile(r"^([a-z_][a-z0-9_]*)(?:[ \t]+[^:#]*)?:(?:[ \t]|$)")

# Top-level keys that aren't integrations: `homeassistant:` is core config
# (packages, name, units, customize) and is always loaded.
NOT_INTEGRATIONS = {"homeassistant"}


def top_level_keys(text: str) -> set[str]:
    """Integration domains named by the unindented keys of one YAML file."""
    keys = set()
    for line in text.splitlines():
        if m := TOP_LEVEL_KEY.match(line):
            keys.add(m.group(1))
    return keys - NOT_INTEGRATIONS


def config_domains(config_dir: Path) -> set[str]:
    """Domains set up by configuration.yaml plus every package file."""
    files = [config_dir / "configuration.yaml"]
    packages = config_dir / "packages"
    if packages.is_dir():
        files += sorted(packages.rglob("*.yaml"))
    domains: set[str] = set()
    for f in files:
        if f.is_file():
            domains |= top_level_keys(f.read_text())
    return domains


def loaded_domains(api_config: str) -> set[str]:
    """Integration domains Core has loaded, from the JSON of GET /api/config.
    Its `components` also lists platforms as "sensor.gtfs"; keep the domains."""
    return {c for c in json.loads(api_config)["components"] if "." not in c}


def not_loaded(config: set[str], loaded: set[str]) -> list[str]:
    """Domains the config sets up that Core hasn't loaded (need a restart)."""
    return sorted(config - loaded)


def restart_message(new: list[str]) -> str:
    """Why deploy refuses to just reload when integrations would be added."""
    one = len(new) == 1
    return (f"This deploy sets up {'an integration' if one else 'integrations'} "
            f"Home Assistant hasn't loaded: {', '.join(new)}.\n"
            "Reloading only reloads integrations that are already loaded, so "
            f"{'it' if one else 'they'} would not start until Core restarts. "
            "Rerun with --restart.")
