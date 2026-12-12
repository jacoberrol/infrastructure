# Home Assistant alerts. Device-level failures are pushed to the phone by HA
# itself (home/homeassistant/packages/health.yaml); these cover what HA can't
# report on its own, starting with HA itself going quiet.

resource "grafana_folder" "home" {
  title = "Home"
}

resource "grafana_rule_group" "home" {
  name             = "home"
  folder_uid       = grafana_folder.home.uid
  interval_seconds = 300

  # HA's device health check updates sensor.device_health every 15 minutes.
  # If it hasn't for 30, HA (or Alloy, or the network) is down. No data at all
  # (the series disappeared) alerts too.
  rule {
    name      = "Home Assistant silent"
    condition = "C"
    for       = "5m"

    no_data_state  = "Alerting"
    exec_err_state = "Alerting"

    annotations = {
      summary     = "Home Assistant hasn't reported device health for 30+ minutes"
      description = "sensor.device_health last updated {{ humanizeDuration $values.B.Value }} ago (or not at all). Check the HA Green is powered and online, and that Grafana Alloy is running."
    }
    labels = {
      project = "home"
    }

    notification_settings {
      contact_point = grafana_apps_notifications_receiver_v1beta1.email.spec.title
    }

    data {
      ref_id         = "A"
      datasource_uid = data.grafana_data_source.prometheus.uid
      relative_time_range {
        from = 600
        to   = 0
      }
      model = jsonencode({
        refId   = "A"
        expr    = "time() - homeassistant_last_updated_time_seconds{entity=\"sensor.device_health\"}"
        instant = true
      })
    }

    data {
      ref_id         = "B"
      datasource_uid = "__expr__"
      relative_time_range {
        from = 0
        to   = 0
      }
      model = jsonencode({
        refId      = "B"
        type       = "reduce"
        expression = "A"
        reducer    = "last"
      })
    }

    data {
      ref_id         = "C"
      datasource_uid = "__expr__"
      relative_time_range {
        from = 0
        to   = 0
      }
      model = jsonencode({
        refId      = "C"
        type       = "threshold"
        expression = "B"
        conditions = [{ evaluator = { type = "gt", params = [1800] } }]
      })
    }
  }
}
