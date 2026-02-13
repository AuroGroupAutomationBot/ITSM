# ─────────────────────────────────────────────────────────────
# Data Services — Cloud SQL (PostgreSQL) & Memorystore (Redis)
# ─────────────────────────────────────────────────────────────

# ── Private Service Access (for Cloud SQL) ───────────────────

resource "google_compute_global_address" "private_ip_range" {
  name          = "private-ip-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
  network       = google_compute_network.vpc.id
}

resource "google_service_networking_connection" "private_vpc_connection" {
  network                 = google_compute_network.vpc.id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_range.name]
}

# ── Cloud SQL for PostgreSQL ─────────────────────────────────

resource "google_sql_database_instance" "zammad_db" {
  name             = "zammad-postgres"
  database_version = "POSTGRES_15"
  region           = var.region

  depends_on = [google_service_networking_connection.private_vpc_connection]

  settings {
    tier      = var.db_tier
    disk_size = var.db_disk_size
    disk_type = "PD_SSD"

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      start_time                     = "20:30" # 20:30 UTC = 2:00 AM IST
      transaction_log_retention_days = 7
    }

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.vpc.id
    }

    maintenance_window {
      day  = 7 # Sunday
      hour = 4 # 4 AM UTC = 9:30 AM IST
    }

    database_flags {
      name  = "max_connections"
      value = "200"
    }

    user_labels = var.labels
  }

  deletion_protection = true
}

resource "google_sql_database" "zammad" {
  name     = var.db_name
  instance = google_sql_database_instance.zammad_db.name
}

resource "google_sql_user" "zammad" {
  name     = var.db_user
  instance = google_sql_database_instance.zammad_db.name
  password = random_password.db_password.result
}

resource "random_password" "db_password" {
  length  = 32
  special = true
}

# ── Memorystore for Redis ────────────────────────────────────

resource "google_redis_instance" "zammad_redis" {
  name               = "zammad-redis"
  tier               = "BASIC"
  memory_size_gb     = var.redis_memory_gb
  region             = var.region
  redis_version      = "REDIS_7_0"
  authorized_network = google_compute_network.vpc.id

  labels = var.labels

  depends_on = [google_compute_network.vpc]
}
