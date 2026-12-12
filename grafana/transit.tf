# M57 bus arrivals at West End Av/W 61 St (eastbound), from the Home Assistant
# sensors in home/homeassistant/packages/transit.yaml: each time a bus passes
# the stop, HA bumps sensor.m57_arrivals and updates sensor.m57_arrival_delay
# (minutes vs the timetable) and sensor.m57_headway (minutes since the
# previous bus). Prometheus metric names depend on the unit, so queries match
# on the entity label.

locals {
  ds = { type = "prometheus", uid = data.grafana_data_source.prometheus.uid }

  m57 = {
    arrivals = "{__name__=~\"homeassistant_sensor_.*\", entity=\"sensor.m57_arrivals\"}"
    delay    = "{__name__=~\"homeassistant_sensor_.*\", entity=\"sensor.m57_arrival_delay\"}"
    headway  = "{__name__=~\"homeassistant_sensor_.*\", entity=\"sensor.m57_headway\"}"
    next_bus = "homeassistant_sensor_timestamp_seconds{entity=\"sensor.m57_next_bus\"}"
  }

  # Delay and headway hold their last value between buses; keep only the
  # samples taken right after an arrival so each bus is one point.
  at_arrival = "and on() (changes(max(${local.m57.arrivals})[2m:]) > 0)"
}

resource "grafana_dashboard" "transit" {
  folder = grafana_folder.home.uid

  config_json = jsonencode({
    title    = "M57 arrivals"
    uid      = "m57-arrivals"
    timezone = "browser"
    time     = { from = "now-7d", to = "now" }
    refresh  = "1m"

    panels = [
      {
        id         = 1
        type       = "stat"
        title      = "Next bus in"
        gridPos    = { x = 0, y = 0, w = 6, h = 5 }
        datasource = local.ds
        targets = [{
          refId   = "A"
          expr    = "(max(${local.m57.next_bus}) - time()) / 60"
          instant = true
        }]
        fieldConfig = {
          defaults = { unit = "m", decimals = 0, noValue = "no bus" }
        }
      },
      {
        id          = 2
        type        = "barchart"
        title       = "Buses per hour of day (average, last 14 days)"
        description = "Typical number of buses passing the stop in each hour, averaged over the days in range."
        gridPos     = { x = 6, y = 0, w = 18, h = 10 }
        datasource  = local.ds
        timeFrom    = "14d"
        targets = [{
          refId        = "A"
          expr         = "sum(increase(${local.m57.arrivals}[1h]))"
          interval     = "1h"
          legendFormat = "buses"
        }]
        transformations = [
          { id = "formatTime", options = { timeField = "Time", outputFormat = "HH", useTimezone = true } },
          {
            id = "groupBy"
            options = {
              fields = {
                Time  = { operation = "groupby", aggregations = [] }
                buses = { operation = "aggregate", aggregations = ["mean"] }
              }
            }
          },
          { id = "sortBy", options = { sort = [{ field = "Time" }] } },
        ]
        options     = { xField = "Time", showValue = "never", legend = { showLegend = false } }
        fieldConfig = { defaults = { decimals = 1 } }
      },
      {
        id          = 3
        type        = "timeseries"
        title       = "Buses per 15 minutes"
        description = "Arrivals at the stop over time; over a week the daily rhythm and gaps show up."
        gridPos     = { x = 0, y = 10, w = 24, h = 8 }
        datasource  = local.ds
        targets = [{
          refId        = "A"
          expr         = "sum(increase(${local.m57.arrivals}[15m]))"
          interval     = "15m"
          legendFormat = "buses"
        }]
        fieldConfig = {
          defaults = { custom = { drawStyle = "bars", fillOpacity = 60 }, decimals = 0 }
        }
      },
      {
        id          = 4
        type        = "timeseries"
        title       = "Delay vs timetable at each arrival"
        description = "Minutes late (positive) or early (negative) when each bus passed the stop."
        gridPos     = { x = 0, y = 18, w = 12, h = 9 }
        datasource  = local.ds
        targets = [{
          refId        = "A"
          expr         = "max(${local.m57.delay}) ${local.at_arrival}"
          legendFormat = "delay"
        }]
        fieldConfig = {
          defaults = {
            unit   = "m"
            custom = { drawStyle = "points", pointSize = 6 }
          }
        }
      },
      {
        id          = 5
        type        = "timeseries"
        title       = "Headway (minutes since previous bus)"
        description = "Short gaps right after long ones mean buses are bunching."
        gridPos     = { x = 12, y = 18, w = 12, h = 9 }
        datasource  = local.ds
        targets = [{
          refId        = "A"
          expr         = "max(${local.m57.headway}) ${local.at_arrival}"
          legendFormat = "headway"
        }]
        fieldConfig = {
          defaults = {
            unit   = "m"
            custom = { drawStyle = "points", pointSize = 6 }
          }
        }
      },
    ]
  })
}
