# ─────────────────────────────────────────────────────────────
# Monitoring — Uptime Checks & Alert Policies
# ─────────────────────────────────────────────────────────────

# ── Notification Channel (Email) ─────────────────────────────

resource "google_monitoring_notification_channel" "admin_email" {
  display_name = "Super Admin Email"
  type         = "email"

  labels = {
    email_address = var.alert_email
  }
}

# ── Uptime Checks ────────────────────────────────────────────

# Zammad Web UI uptime check
resource "google_monitoring_uptime_check_config" "zammad_web_ui" {
  display_name = "Zammad Web UI"
  timeout      = "10s"
  period       = "60s" # Every 1 minute

  http_check {
    path         = "/"
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = var.domain
    }
  }
}

# Zammad API health check
resource "google_monitoring_uptime_check_config" "zammad_api_health" {
  display_name = "Zammad API Health"
  timeout      = "10s"
  period       = "60s"

  http_check {
    path         = "/api/v1/monitoring/health_check"
    port         = 443
    use_ssl      = true
    validate_ssl = true
  }

  monitored_resource {
    type = "uptime_url"
    labels = {
      project_id = var.project_id
      host       = var.domain
    }
  }
}

# ── Alert Policies ───────────────────────────────────────────

# Uptime check alert (fires after 3 consecutive failures)
resource "google_monitoring_alert_policy" "uptime_alert" {
  display_name = "ITSM Uptime Failure Alert"
  combiner     = "OR"

  conditions {
    display_name = "Zammad Web UI Down"

    condition_threshold {
      filter          = "metric.type=\"monitoring.googleapis.com/uptime_check/check_passed\" AND resource.type=\"uptime_url\""
      comparison      = "COMPARISON_GT"
      threshold_value = 1
      duration        = "180s" # 3 consecutive failures (60s interval)

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_NEXT_OLDER"
      }

      trigger {
        count = 1
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.admin_email.id]

  alert_strategy {
    auto_close = "1800s" # Auto-close after 30 minutes of recovery
  }
}

# CPU utilization alert (Zammad app VM)
resource "google_monitoring_alert_policy" "cpu_alert" {
  display_name = "High CPU — Zammad App"
  combiner     = "OR"

  conditions {
    display_name = "CPU > 80% for 5 minutes"

    condition_threshold {
      filter          = "metric.type=\"compute.googleapis.com/instance/cpu/utilization\" AND resource.type=\"gce_instance\" AND resource.labels.instance_id=\"${google_compute_instance.zammad_app.instance_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0.8
      duration        = "300s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.admin_email.id]
}

# Memory utilization alert (Zammad app VM)
resource "google_monitoring_alert_policy" "memory_alert" {
  display_name = "High Memory — Zammad App"
  combiner     = "OR"

  conditions {
    display_name = "Memory > 85% for 5 minutes"

    condition_threshold {
      filter          = "metric.type=\"agent.googleapis.com/memory/percent_used\" AND resource.type=\"gce_instance\" AND resource.labels.instance_id=\"${google_compute_instance.zammad_app.instance_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 85
      duration        = "300s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.admin_email.id]
}

# Disk utilization alert
resource "google_monitoring_alert_policy" "disk_alert" {
  display_name = "High Disk Usage — Zammad App"
  combiner     = "OR"

  conditions {
    display_name = "Disk > 80%"

    condition_threshold {
      filter          = "metric.type=\"agent.googleapis.com/disk/percent_used\" AND resource.type=\"gce_instance\" AND resource.labels.instance_id=\"${google_compute_instance.zammad_app.instance_id}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 80
      duration        = "0s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.admin_email.id]
}

# Cloud SQL CPU alert
resource "google_monitoring_alert_policy" "cloudsql_cpu_alert" {
  display_name = "High CPU — Cloud SQL"
  combiner     = "OR"

  conditions {
    display_name = "Cloud SQL CPU > 70% for 10 minutes"

    condition_threshold {
      filter          = "metric.type=\"cloudsql.googleapis.com/database/cpu/utilization\" AND resource.type=\"cloudsql_database\" AND resource.labels.database_id=\"${var.project_id}:${google_sql_database_instance.zammad_db.name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0.7
      duration        = "600s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.admin_email.id]
}

# Cloud SQL storage alert
resource "google_monitoring_alert_policy" "cloudsql_storage_alert" {
  display_name = "High Storage — Cloud SQL"
  combiner     = "OR"

  conditions {
    display_name = "Cloud SQL Storage > 80%"

    condition_threshold {
      filter          = "metric.type=\"cloudsql.googleapis.com/database/disk/utilization\" AND resource.type=\"cloudsql_database\" AND resource.labels.database_id=\"${var.project_id}:${google_sql_database_instance.zammad_db.name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0.8
      duration        = "0s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  }

  notification_channels = [google_monitoring_notification_channel.admin_email.id]
}
