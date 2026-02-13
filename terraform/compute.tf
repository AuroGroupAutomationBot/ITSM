# ─────────────────────────────────────────────────────────────
# Compute — GCE Instances for Zammad App & Elasticsearch
# ─────────────────────────────────────────────────────────────

# ── Service Account for Zammad App ───────────────────────────

resource "google_service_account" "zammad_app" {
  account_id   = "zammad-app-sa"
  display_name = "Zammad Application Service Account"
  description  = "SA for Zammad app VM — access to Secret Manager, GCS, Cloud Logging"
}

resource "google_project_iam_member" "zammad_app_log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.zammad_app.email}"
}

resource "google_project_iam_member" "zammad_app_metric_writer" {
  project = var.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.zammad_app.email}"
}

resource "google_project_iam_member" "zammad_app_secret_accessor" {
  project = var.project_id
  role    = "roles/secretmanager.secretAccessor"
  member  = "serviceAccount:${google_service_account.zammad_app.email}"
}

resource "google_project_iam_member" "zammad_app_storage_admin" {
  project = var.project_id
  role    = "roles/storage.objectAdmin"
  member  = "serviceAccount:${google_service_account.zammad_app.email}"
}

# ── Zammad Application Server ───────────────────────────────

resource "google_compute_instance" "zammad_app" {
  name         = "zammad-app-01"
  machine_type = var.zammad_machine_type
  zone         = var.zone

  tags = ["zammad-app", "allow-health-check", "https-server"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = var.zammad_disk_size
      type  = "pd-ssd"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.app_subnet.self_link
    # No external IP — accessed via Cloud Load Balancer
  }

  service_account {
    email  = google_service_account.zammad_app.email
    scopes = ["cloud-platform"]
  }

  metadata = {
    enable-oslogin = "TRUE"
  }

  metadata_startup_script = file("${path.module}/../scripts/install_zammad.sh")

  labels = var.labels

  # Prevent accidental deletion
  deletion_protection = true

  lifecycle {
    ignore_changes = [metadata_startup_script]
  }
}

# ── Elasticsearch Server ────────────────────────────────────

resource "google_compute_instance" "elasticsearch" {
  name         = "zammad-es-01"
  machine_type = var.es_machine_type
  zone         = var.zone

  tags = ["data-tier", "elasticsearch"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = var.es_disk_size
      type  = "pd-ssd"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.data_subnet.self_link
    # No external IP — internal access only
  }

  service_account {
    email  = google_service_account.zammad_app.email
    scopes = ["cloud-platform"]
  }

  metadata = {
    enable-oslogin = "TRUE"
  }

  metadata_startup_script = file("${path.module}/../scripts/install_elasticsearch.sh")

  labels = var.labels

  deletion_protection = true

  lifecycle {
    ignore_changes = [metadata_startup_script]
  }
}
