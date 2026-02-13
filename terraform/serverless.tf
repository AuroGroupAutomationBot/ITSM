# ─────────────────────────────────────────────────────────────
# Serverless — VPC Connector, Cloud Function, Cloud Scheduler
# ─────────────────────────────────────────────────────────────

# ── VPC Access Connector (Cloud Functions → private VPC) ────

resource "google_vpc_access_connector" "zammad_connector" {
  name   = "zammad-vpc-connector"
  region = var.region

  subnet {
    name = google_compute_subnetwork.serverless_subnet.name
  }

  min_instances = 2
  max_instances = 3
}

# ── Service Account for Report Generator ────────────────────

resource "google_service_account" "report_generator" {
  account_id   = "report-generator"
  display_name = "Bi-Monthly Report Generator"
  description  = "SA for the Cloud Function that generates and emails analytics reports"
}

resource "google_project_iam_member" "report_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.report_generator.email}"
}

resource "google_project_iam_member" "report_storage_viewer" {
  project = var.project_id
  role    = "roles/storage.objectViewer"
  member  = "serviceAccount:${google_service_account.report_generator.email}"
}

# ── Cloud Function (Gen2) — Bi-Monthly Report ───────────────

resource "google_storage_bucket" "function_source" {
  name          = "${var.project_id}-function-source"
  location      = var.region
  force_destroy = true

  uniform_bucket_level_access = true
}

data "archive_file" "report_function" {
  type        = "zip"
  source_dir  = "${path.module}/../cloud-functions/bimonthly-report"
  output_path = "${path.module}/.tmp/bimonthly-report.zip"
}

resource "google_storage_bucket_object" "report_function_source" {
  name   = "bimonthly-report-${data.archive_file.report_function.output_md5}.zip"
  bucket = google_storage_bucket.function_source.name
  source = data.archive_file.report_function.output_path
}

resource "google_cloudfunctions2_function" "report_generator" {
  name     = "itsm-bimonthly-report"
  location = var.region

  build_config {
    runtime     = "python312"
    entry_point = "generate_report"

    source {
      storage_source {
        bucket = google_storage_bucket.function_source.name
        object = google_storage_bucket_object.report_function_source.name
      }
    }
  }

  service_config {
    max_instance_count = 1
    available_memory   = "512Mi"
    timeout_seconds    = 300

    service_account_email = google_service_account.report_generator.email

    environment_variables = {
      ZAMMAD_URL = "https://${var.domain}"
    }

    vpc_connector                 = google_vpc_access_connector.zammad_connector.id
    vpc_connector_egress_settings = "PRIVATE_RANGES_ONLY"
  }

  labels = var.labels
}

# ── Service Account for Cloud Scheduler ─────────────────────

resource "google_service_account" "scheduler" {
  account_id   = "scheduler-sa"
  display_name = "Cloud Scheduler Service Account"
  description  = "SA for Cloud Scheduler to invoke the report Cloud Function"
}

resource "google_cloud_run_service_iam_member" "scheduler_invoker" {
  location = var.region
  service  = google_cloudfunctions2_function.report_generator.name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.scheduler.email}"
}

# ── Cloud Scheduler — Bi-Monthly Trigger ────────────────────

resource "google_cloud_scheduler_job" "bimonthly_report" {
  name        = "itsm-bimonthly-report"
  description = "Trigger bi-monthly ITSM analytics report on 1st and 15th of each month"
  schedule    = var.report_schedule
  time_zone   = var.report_timezone
  region      = var.region

  http_target {
    uri         = google_cloudfunctions2_function.report_generator.service_config[0].uri
    http_method = "POST"

    headers = {
      "Content-Type" = "application/json"
    }

    body = base64encode(jsonencode({
      recipient = var.report_recipient
    }))

    oidc_token {
      service_account_email = google_service_account.scheduler.email
    }
  }
}
