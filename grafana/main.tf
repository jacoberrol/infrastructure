terraform {
  required_version = ">= 1.10"

  required_providers {
    grafana = {
      source  = "grafana/grafana"
      version = "~> 5.2"
    }
  }

  # Same state bucket as the AWS stacks (see aws/bootstrap).
  backend "s3" {
    bucket       = "tfstate-220580890051-us-east-1"
    key          = "grafana/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

# Grafana Cloud: alerting for things that live outside AWS (Home Assistant
# metrics arrive here through Grafana Alloy on the HA box).
#
# The provider reads GRAFANA_URL (the stack URL, kept out of this public repo
# as a GitHub variable) and GRAFANA_AUTH (a service account token, a GitHub
# secret) from the environment. Locally: export both, see README.md.
provider "grafana" {}

variable "alert_email" {
  description = "Address alerts are emailed to. No default: this repo is public. CI sets TF_VAR_alert_email from a secret."
  type        = string
  sensitive   = true
}

# Grafana Cloud's built-in Prometheus (Mimir) data source, where Alloy sends
# Home Assistant's /api/prometheus metrics. Looked up so a wrong uid fails at
# plan time rather than when an alert first evaluates.
data "grafana_data_source" "prometheus" {
  uid = "grafanacloud-prom"
}

# Contact point that rules notify directly through notification_settings, so
# the stack-wide notification policy tree is left alone (managing it would take
# over every route, including Grafana Cloud's own defaults).
#
# grafana_contact_point is deprecated in provider 5.x in favour of
# grafana_apps_notifications_receiver_v1beta1, but that App Platform API
# returns 403 for this stack's Admin service account (tried 2026-12-12).
# Migrate when it works; the legacy API is due for removal in Grafana 14.
resource "grafana_contact_point" "email" {
  name = "email (terraform)"

  email {
    addresses    = [var.alert_email]
    single_email = true
  }
}
