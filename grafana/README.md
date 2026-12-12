# grafana

Grafana Cloud configuration as code: alert rules and where they notify.
Home Assistant metrics arrive in Grafana Cloud's Prometheus through Grafana
Alloy on the HA Green (see `home/homeassistant/packages/monitoring.yaml`).

| File | What |
|---|---|
| `main.tf` | Provider, the `grafanacloud-prom` data source lookup, the email contact point |
| `home.tf` | `Home` folder and the `home` rule group |

## Alerts

| Rule | Fires when | Notifies |
|---|---|---|
| Home Assistant silent | `sensor.device_health` hasn't updated for 30+ minutes, or the series is gone (HA, Alloy or the network is down) | email |

Device-level failures don't alert here. HA pushes those to the phone itself
(`home/homeassistant/packages/health.yaml`).

Rules notify their contact point directly (`notification_settings`), so this
stack doesn't manage the stack-wide notification policy tree.

## Credentials

The provider reads two environment variables:

| Variable | What | In CI |
|---|---|---|
| `GRAFANA_URL` | The stack URL, `https://<stack>.grafana.net` | Repo variable `GRAFANA_URL` |
| `GRAFANA_AUTH` | A service account token | Repo secret `GRAFANA_AUTH` |

Both are kept out of the code because this repo is public. CI passes them only
to jobs running the `grafana` stack. The alert email address comes from the
same `ALERT_EMAIL` secret as the AWS budget alerts (`TF_VAR_alert_email`).

The token belongs to a service account named `terraform` (Administration >
Users and access > Service accounts) with the **Admin** role. The alerting
provisioning API and the data source lookup need it.

Run locally:

```
export GRAFANA_URL=https://<stack>.grafana.net GRAFANA_AUTH=<token> TF_VAR_alert_email=<address>
terraform init && terraform plan
```

Merges to main that touch `grafana/**` apply it (the push trigger in
`.github/workflows/terraform.yml` lists both `aws/**` and `grafana/**`; a new
top-level stack directory needs adding there too).

State is in the same S3 bucket as the AWS stacks (`grafana/terraform.tfstate`),
so a local run also needs AWS credentials (`aws sso login`).
