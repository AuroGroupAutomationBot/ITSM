# ─────────────────────────────────────────────────────────────
# Storage — GCS Bucket & Secret Manager
# ─────────────────────────────────────────────────────────────

# ── GCS Bucket for Attachments, Archives, Report Exports ────

resource "google_storage_bucket" "itsm_storage" {
  name          = var.gcs_bucket_name
  location      = var.region
  storage_class = "STANDARD"
  force_destroy = false

  uniform_bucket_level_access = true

  versioning {
    enabled = true
  }

  lifecycle_rule {
    action {
      type = "Delete"
    }
    condition {
      age = var.gcs_retention_days # 730 days (~24 months)
    }
  }

  labels = var.labels
}

# Grant the Zammad app SA write access to the bucket
resource "google_storage_bucket_iam_member" "zammad_app_writer" {
  bucket = google_storage_bucket.itsm_storage.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${google_service_account.zammad_app.email}"
}

# ── Secret Manager — Sensitive Credentials ──────────────────

resource "google_secret_manager_secret" "db_password" {
  secret_id = "zammad-db-password"

  replication {
    auto {}
  }

  labels = var.labels
}

resource "google_secret_manager_secret_version" "db_password" {
  secret      = google_secret_manager_secret.db_password.id
  secret_data = random_password.db_password.result
}

resource "google_secret_manager_secret" "smtp_app_password" {
  secret_id = "smtp-app-password"

  replication {
    auto {}
  }

  labels = var.labels
}

# NOTE: The SMTP app password version must be created manually
# after M365 App Registration (Phase 3), using:
#   echo -n "YOUR_SMTP_PASSWORD" | gcloud secrets versions add smtp-app-password --data-file=-

resource "google_secret_manager_secret" "zammad_api_token" {
  secret_id = "zammad-api-token"

  replication {
    auto {}
  }

  labels = var.labels
}

# NOTE: The Zammad API token version must be created manually
# after initial Zammad setup (Phase 2), using:
#   echo -n "YOUR_API_TOKEN" | gcloud secrets versions add zammad-api-token --data-file=-
