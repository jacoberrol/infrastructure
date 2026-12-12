import json
from pathlib import Path

import pytest

from hactl.domains import (config_domains, loaded_domains, not_loaded, restart_message,
                           top_level_keys)

REPO_CONFIG = Path(__file__).resolve().parents[2] / "homeassistant"

CONFIGURATION = """\
# Loads default set of integrations. Do not remove.
default_config:

homeassistant:
  packages: !include_dir_named packages
  name: Home

frontend:
  themes: !include_dir_merge_named themes

automation: !include automations.yaml
automation manual: !include manual.yaml
script: !include scripts.yaml
"""

PACKAGE = """\
# A package: comments and nested keys are not integrations.
#group:
group:
  main_lights:
    name: Main Lights
    entities:
      - light.lamp

sensor:
  - platform: gtfs
    data: !secret gtfs_feed
    template: "not: top-level"
template:
  - sensor:
      - name: x
        state: >
          {{ 'automation: no' }}
---
input_boolean: {}
"""


def test_top_level_keys_of_configuration():
    assert top_level_keys(CONFIGURATION) == {
        "default_config", "frontend", "automation", "script",
    }


def test_homeassistant_is_not_an_integration():
    assert "homeassistant" not in top_level_keys("homeassistant:\n  name: x\n")


def test_top_level_keys_of_package():
    assert top_level_keys(PACKAGE) == {"group", "sensor", "template", "input_boolean"}


def test_top_level_keys_ignores_values_and_urls():
    text = "a: b\n  nested: 1\nhttp://example.com\n- item: 1\nprometheus:\n"
    assert top_level_keys(text) == {"a", "prometheus"}


def write_config(root: Path, configuration: str, packages: dict[str, str]) -> Path:
    (root / "packages").mkdir(parents=True)
    (root / "configuration.yaml").write_text(configuration)
    for name, text in packages.items():
        (root / "packages" / name).write_text(text)
    return root


def test_config_domains_merges_configuration_and_packages(tmp_path):
    root = write_config(tmp_path, CONFIGURATION, {
        "lighting.yaml": PACKAGE,
        "monitoring.yaml": "prometheus:\n",
    })
    assert config_domains(root) == {
        "default_config", "frontend", "automation", "script",
        "group", "sensor", "template", "input_boolean", "prometheus",
    }


def test_config_domains_without_packages_dir(tmp_path):
    (tmp_path / "configuration.yaml").write_text("default_config:\n")
    assert config_domains(tmp_path) == {"default_config"}


def test_config_domains_of_repo_config():
    domains = config_domains(REPO_CONFIG)
    assert {"default_config", "automation", "script", "scene"} <= domains
    assert "homeassistant" not in domains


API_CONFIG = json.dumps({
    "version": "2026.12.0",
    "components": ["automation", "default_config", "input_number", "sensor",
                   "sensor.gtfs", "template", "light.hue", "prometheus"],
})


def test_loaded_domains_drops_platforms():
    assert loaded_domains(API_CONFIG) == {
        "automation", "default_config", "input_number", "sensor", "template", "prometheus",
    }


def test_loaded_domains_rejects_bad_responses():
    for bad in ("", "<html>502</html>"):
        with pytest.raises(ValueError):
            loaded_domains(bad)
    with pytest.raises(KeyError):
        loaded_domains("{}")


def test_not_loaded():
    loaded = loaded_domains(API_CONFIG)
    # group is new; input_number has no YAML key on the device but default_config
    # already loaded it, so reloading is enough.
    config = {"automation", "sensor", "group", "input_number", "zz_new"}
    assert not_loaded(config, loaded) == ["group", "zz_new"]
    assert not_loaded({"automation", "sensor"}, loaded) == []


def test_new_package_domain_is_not_loaded(tmp_path):
    root = write_config(tmp_path, CONFIGURATION, {"lighting.yaml": PACKAGE})
    loaded = {"default_config", "frontend", "automation", "script", "sensor", "template"}
    assert not_loaded(config_domains(root), loaded) == ["group", "input_boolean"]


def test_restart_message():
    one = restart_message(["group"])
    assert "an integration Home Assistant hasn't loaded: group." in one
    assert " it would not start" in one
    assert one.endswith("Rerun with --restart.")
    two = restart_message(["group", "input_boolean"])
    assert "integrations Home Assistant hasn't loaded: group, input_boolean." in two
    assert " they would not start" in two
