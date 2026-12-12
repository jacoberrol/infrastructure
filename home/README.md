# home

Home Assistant configuration as code, for the Home Assistant Green.

- `homeassistant/` mirrors the git-managed subset of `/config` on the device.
- `hactl/` is a small Python CLI that syncs that subset with the device over SSH.
- `sense/` has physical checks that use the Mac's camera and microphone to
  confirm a light or speaker really responds (see `sense/README.md` for the
  `imagesnap` / `sox` toolchain).

## Connecting to the device

The HA Green is on Tailscale as `homeassistant` (100.95.148.7). SSH goes to the
SSH add-on as `root` on port 22:

```
ssh root@100.95.148.7
```

Use the IP, not the name `homeassistant`: `known_hosts` has the host key under
the IP. Authorized keys are managed in the add-on's Configuration UI
(Settings > Add-ons > SSH > Configuration). Keys added under `/etc/ssh` are
wiped when the add-on restarts. Only the owner's personal key is authorized;
the old CI deploy key was removed when the visualizer was retired, and nothing
in CI connects to the device.

Off the tailnet but on the home network, connect to the device's LAN address
instead (`HACTL_HOST=root@<lan-ip>` for hactl and the `sense/` scripts), after
adding the LAN address to `known_hosts` with the same host key.

To change the add-on's options from its own shell, use the Supervisor API
(`/addons/<slug>/options`) and restart it through Core
(`hassio.addon_restart`). The Supervisor refuses to let the add-on update or
restart itself directly.

## Layout

Automations, scripts and scenes are edited in code only, grouped by feature in
`homeassistant/packages/` (loaded with `!include_dir_named`, so each file is
one package and can mix any domains):

| Package | Contents |
|---|---|
| `lighting.yaml` | Main Lights group, All Lights button (helper + automation), Lights In Dark, scenes Lights Out and Secret Mode |
| `presence.yaml` | Enter / Exit: Main Lights follow people arriving and leaving |
| `media.yaml` | Play Turntable script |
| `transit.yaml` | Eastbound M57: GTFS timetable sensor (weekly feed refresh via `shell/gtfs_refresh.py`), live MTA Bus Time arrivals and an arrival log |
| `monitoring.yaml` | Prometheus endpoint (scraped by Grafana Alloy) |
| `health.yaml` | Device health check every 15 min (availability + no-op command), `sensor.device_health`, push on change |
| `bubble_card.yaml` | Template sensor that stores Bubble Card modules |

`automations.yaml`, `scripts.yaml` and `scenes.yaml` are kept empty. Anything
created in the UI lands there, so `hactl pull` shows it as drift to move into a
package. Keep the original `id`s when moving things: they tie automations and
scenes to their entity ids and history.

## What is managed here

Synced (see `hactl/src/hactl/sync.py`, the single source of truth):
`configuration.yaml`, `automations.yaml`, `scripts.yaml`, `scenes.yaml`,
`packages/`, `blueprints/`, `themes/`, `shell/` (scripts run by `shell_command`),
`.HA_VERSION`.

Never touched by hactl:

| Path | Why |
|---|---|
| `secrets.yaml` | Stays on the device; key names are in `secrets.example.yaml` |
| `.storage/` | UI-owned state (integrations, devices, entities, dashboards) |
| `*.db*`, logs | Runtime state (recorder history, Zigbee network) |
| `www/` | Static files served at `/local/`: `community/` (Lovelace cards installed by HACS) and files uploaded by tools such as `sense/`; not managed here |
| `custom_components/` | Installed by HACS; versions recorded in `custom_components.txt` |
| `gtfs/` | ~600MB transit feed data |
| `config.alloy` | Grafana Alloy config with plaintext credentials |

## Usage

```
cd home/hactl
uv run hactl pull       # device -> git (read-only on the device)
uv run hactl diff       # what a deploy would change (dry run)
uv run hactl check      # validate locally with HA's own checker (no device access)
uv run hactl deploy     # check, back up, sync, verify on device, reload
uv run hactl rollback   # restore the latest deploy backup and reload
```

Set `HACTL_SSH_KEY` if the key isn't in your ssh-agent; `HACTL_HOST` and
`HACTL_PORT` override the defaults.

### Workflow

1. Edit files under `homeassistant/packages/`, run `hactl check`, commit.
2. `hactl deploy`. It refuses to run if `homeassistant/` has uncommitted
   changes or the device's HA version differs from `.HA_VERSION`, shows the
   files that will change and asks before touching anything.
3. If something misbehaves: `hactl rollback`.

`hactl check` runs `hass --script check_config` from the exact HA version in
`.HA_VERSION` (via `uvx`, Python >= 3.14.2), against a copy of the config with
`secrets.yaml` generated from `secrets.example.yaml`, so every `!secret` you
use must be listed there. HA's checker exits 0 when an automation or script is
invalid (it only logs `ERROR` and disables it), so hactl treats any `ERROR`
line as a failure. CI (`.github/workflows/home-assistant.yml`) runs the same
check on every PR that touches `home/`.

### What deploy does on the device

- Backs up the managed files to `/config/.hactl/backups/<timestamp>.tgz`
  (keeps the last 10; these are included in HA's own backups).
- Syncs the managed files (`.HA_VERSION` is pull-only: HA writes it).
- Runs `ha core check`; if that fails, restores the backup and stops.
- Calls `homeassistant.reload_all` through the Supervisor API, which reloads
  YAML for automations, scripts, scenes, templates, etc. Reloading does not
  run automations. Changes that need a full restart (new integrations,
  `configuration.yaml` top-level changes) need `--restart`.
- Before any of that, without `--restart`, deploy refuses if the config sets
  up an integration Core hasn't loaded: a top-level key in
  `configuration.yaml` or a package (say `group:`) whose domain isn't among
  the loaded components (`GET /api/config`). `reload_all` can't start a new
  integration, so the deploy would succeed but its entities wouldn't appear.
  It names the integrations and asks you to rerun with `--restart`. Domains
  that `default_config` or a UI integration already loaded (`input_number`,
  `light`, ...) reload fine and don't trigger this.

### Upgrading Home Assistant

Run `hactl check` against the new version before upgrading by temporarily
editing `.HA_VERSION`, fix anything it reports, upgrade, then `hactl pull`.
