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

# Contact point ("receiver") that rules notify directly through
# notification_settings, so the stack-wide notification policy tree is left
# alone (managing it would take over every route, including Grafana Cloud's
# own defaults).
resource "grafana_apps_notifications_receiver_v1beta1" "email" {
  metadata {
    uid = "terraform-email"
  }
  spec {
    title = "email (terraform)"
    email_v1 {
      uid          = "terraform-email"
      addresses    = [var.alert_email]
      single_email = true
    }
  }
}
