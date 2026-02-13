# ─────────────────────────────────────────────────────────────
# Main — Auro Group ITSM Platform (GCP)
# Provider configuration, VPC, subnets, firewall rules
# ─────────────────────────────────────────────────────────────

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }

  # Remote backend (uncomment and configure for team use)
  # backend "gcs" {
  #   bucket = "aurogroup-itsm-tfstate"
  #   prefix = "terraform/state"
  # }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

# ─────────────────────────────────────────────────────────────
# VPC Network
# ─────────────────────────────────────────────────────────────

resource "google_compute_network" "vpc" {
  name                    = var.vpc_name
  auto_create_subnetworks = false
  description             = "Custom VPC for Auro Group ITSM platform"
}

# ── Subnets ──────────────────────────────────────────────────

resource "google_compute_subnetwork" "app_subnet" {
  name          = "app-subnet"
  ip_cidr_range = var.app_subnet_cidr
  region        = var.region
  network       = google_compute_network.vpc.id
  description   = "Application tier — Zammad app server, Nginx"
}

resource "google_compute_subnetwork" "data_subnet" {
  name          = "data-subnet"
  ip_cidr_range = var.data_subnet_cidr
  region        = var.region
  network       = google_compute_network.vpc.id
  description   = "Data tier — Elasticsearch"
}

resource "google_compute_subnetwork" "serverless_subnet" {
  name          = "serverless-subnet"
  ip_cidr_range = var.serverless_subnet_cidr
  region        = var.region
  network       = google_compute_network.vpc.id
  description   = "Serverless VPC connector for Cloud Functions"
}

# ─────────────────────────────────────────────────────────────
# Firewall Rules
# ─────────────────────────────────────────────────────────────

# Allow HTTPS from internet → Load Balancer
resource "google_compute_firewall" "allow_https_ingress" {
  name    = "allow-https-ingress"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["443"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["https-server"]
  description   = "Allow HTTPS traffic from internet to load balancer"
}

# Allow HTTP for redirect (80 → 443)
resource "google_compute_firewall" "allow_http_redirect" {
  name    = "allow-http-redirect"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["80"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["https-server"]
  description   = "Allow HTTP traffic for HTTPS redirect"
}

# Allow Load Balancer health checks → App tier
resource "google_compute_firewall" "allow_health_checks" {
  name    = "allow-health-checks"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["8080"]
  }

  # Google Cloud health check IP ranges
  source_ranges = ["130.211.0.0/22", "35.191.0.0/16"]
  target_tags   = ["zammad-app", "allow-health-check"]
  description   = "Allow GCP health check probes to reach Zammad on port 8080"
}

# Allow App tier → Data tier (PostgreSQL, Redis, Elasticsearch)
resource "google_compute_firewall" "allow_app_to_data" {
  name    = "allow-app-to-data"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["5432", "6379", "9200"]
  }

  source_tags = ["zammad-app"]
  target_tags = ["data-tier"]
  description = "Allow application tier to connect to PostgreSQL (5432), Redis (6379), Elasticsearch (9200)"
}

# Allow egress to internet (HTTPS + SMTP for M365)
resource "google_compute_firewall" "allow_egress_internet" {
  name      = "allow-egress-internet"
  network   = google_compute_network.vpc.id
  direction = "EGRESS"

  allow {
    protocol = "tcp"
    ports    = ["443", "587"]
  }

  destination_ranges = ["0.0.0.0/0"]
  description        = "Allow outbound HTTPS (443) and SMTP (587) for M365 email"
}

# Deny all other ingress (lowest priority)
resource "google_compute_firewall" "deny_all_ingress" {
  name     = "deny-all-ingress"
  network  = google_compute_network.vpc.id
  priority = 65534

  deny {
    protocol = "all"
  }

  source_ranges = ["0.0.0.0/0"]
  description   = "Default deny for all ingress traffic not matching higher-priority rules"
}
