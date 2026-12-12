# home

Home Assistant configuration as code, for the Home Assistant Green.

- `homeassistant/` mirrors the git-managed subset of `/config` on the device.
- `hactl/` is a small Python CLI that syncs that subset with the device over SSH.

## Connecting to the device

The HA Green is on Tailscale as `homeassistant` (100.95.148.7). SSH goes to the
SSH add-on as `root` on port 22:

```
ssh root@100.95.148.7
```

Use the IP, not the name `homeassistant`: `known_hosts` has the host key under
the IP. Authorized keys are managed in the add-on's Configuration UI
(Settings > Add-ons > SSH > Configuration). Keys added under `/etc/ssh` are
wiped when the add-on restarts.

The visualizer repo (`jacoberrol/visualizer`) deploys to `/config/www/` from
CI with its own deploy key and Tailscale OAuth client.

## Layout

Automations, scripts and scenes are edited in code only, grouped by feature in
`homeassistant/packages/` (loaded with `!include_dir_named`, so each file is
one package and can mix any domains):

| Package | Contents |
|---|---|
| `lighting.yaml` | All Lights button, Lights In Dark, scenes Lights Out and Secret Mode |
| `presence.yaml` | Enter / Exit (lights follow people arriving and leaving) |
| `media.yaml` | Visualizer (Fire TV kiosk), Play Turntable script |
| `transit.yaml` | GTFS next-departure sensor |
| `monitoring.yaml` | Prometheus endpoint (scraped by Grafana Alloy) |
| `bubble_card.yaml` | Template sensor that stores Bubble Card modules |

`automations.yaml`, `scripts.yaml` and `scenes.yaml` are kept empty. Anything
created in the UI lands there, so `hactl pull` shows it as drift to move into a
package. Keep the original `id`s when moving things: they tie automations and
scenes to their entity ids and history.

## What is managed here

Synced (see `hactl/src/hactl/sync.py`, the single source of truth):
`configuration.yaml`, `automations.yaml`, `scripts.yaml`, `scenes.yaml`,
`packages/`, `blueprints/`, `themes/`, `streamline_templates/`, `.HA_VERSION`.

Never touched by hactl:

| Path | Why |
|---|---|
| `secrets.yaml` | Stays on the device; key names are in `secrets.example.yaml` |
| `.storage/` | UI-owned state (integrations, devices, entities, dashboards) |
| `*.db*`, logs | Runtime state (recorder history, Zigbee network) |
| `www/` | Owned by the visualizer repo |
| `custom_components/` | Installed by HACS; versions recorded in `custom_components.txt` |
| `gtfs/` | ~600MB transit feed data |
| `config.alloy` | Grafana Alloy config with plaintext credentials |

## Usage

```
cd home/hactl
uv run hactl pull     # device -> git (read-only on the device)
uv run hactl diff     # what a deploy would change (dry run)
uv run hactl check    # phase 3
uv run hactl deploy   # phase 3
```

Set `HACTL_SSH_KEY` if the key isn't in your ssh-agent; `HACTL_HOST` and
`HACTL_PORT` override the defaults.
