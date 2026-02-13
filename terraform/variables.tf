# ─────────────────────────────────────────────────────────────
# Variables — Auro Group ITSM Platform (GCP)
# ─────────────────────────────────────────────────────────────

# ── Project & Region ─────────────────────────────────────────

variable "project_id" {
  description = "GCP project ID"
  type        = string
  default     = "aurogroup-itsm"
}

variable "region" {
  description = "GCP region for all resources"
  type        = string
  default     = "asia-south1"
}

variable "zone" {
  description = "GCP zone for compute instances"
  type        = string
  default     = "asia-south1-a"
}

# ── Networking ───────────────────────────────────────────────

variable "vpc_name" {
  description = "Name of the VPC network"
  type        = string
  default     = "zammad-vpc"
}

variable "app_subnet_cidr" {
  description = "CIDR range for the application subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "data_subnet_cidr" {
  description = "CIDR range for the data subnet"
  type        = string
  default     = "10.0.2.0/24"
}

variable "serverless_subnet_cidr" {
  description = "CIDR range for the serverless VPC connector subnet"
  type        = string
  default     = "10.0.3.0/28"
}

# ── Domain & DNS ─────────────────────────────────────────────

variable "domain" {
  description = "Fully qualified domain name for the helpdesk"
  type        = string
  default     = "helpdesk.aurogroup.com"
}

variable "dns_zone_name" {
  description = "Cloud DNS managed zone name"
  type        = string
  default     = "aurogroup-zone"
}

variable "dns_domain" {
  description = "Top-level domain for the DNS zone"
  type        = string
  default     = "aurogroup.com."
}

# ── Compute ──────────────────────────────────────────────────

variable "zammad_machine_type" {
  description = "Machine type for the Zammad application server"
  type        = string
  default     = "e2-standard-4" # 4 vCPU, 16 GB RAM
}

variable "zammad_disk_size" {
  description = "Boot disk size (GB) for Zammad app server"
  type        = number
  default     = 50
}

variable "es_machine_type" {
  description = "Machine type for the Elasticsearch server"
  type        = string
  default     = "e2-standard-2" # 2 vCPU, 8 GB RAM
}

variable "es_disk_size" {
  description = "Boot disk size (GB) for Elasticsearch server"
  type        = number
  default     = 100
}

# ── Cloud SQL (PostgreSQL) ───────────────────────────────────

variable "db_tier" {
  description = "Cloud SQL instance tier"
  type        = string
  default     = "db-custom-2-8192" # 2 vCPU, 8 GB RAM
}

variable "db_disk_size" {
  description = "Cloud SQL disk size in GB"
  type        = number
  default     = 100
}

variable "db_name" {
  description = "Database name for Zammad"
  type        = string
  default     = "zammad_production"
}

variable "db_user" {
  description = "Database user for Zammad"
  type        = string
  default     = "zammad"
}

# ── Redis (Memorystore) ─────────────────────────────────────

variable "redis_memory_gb" {
  description = "Memorystore Redis memory size in GB"
  type        = number
  default     = 1
}

# ── Cloud Storage ────────────────────────────────────────────

variable "gcs_bucket_name" {
  description = "GCS bucket for ticket archives and report exports"
  type        = string
  default     = "aurogroup-itsm-storage"
}

variable "gcs_retention_days" {
  description = "Lifecycle deletion age in days for archived data"
  type        = number
  default     = 730 # ~24 months
}

# ── Reporting ────────────────────────────────────────────────

variable "report_recipient" {
  description = "Email address for bi-monthly analytics reports"
  type        = string
  default     = "vamsiganesh.k@aurogroup.com"
}

variable "report_schedule" {
  description = "Cron schedule for bi-monthly report (1st and 15th at 9 AM IST)"
  type        = string
  default     = "0 9 1,15 * *"
}

variable "report_timezone" {
  description = "Timezone for the Cloud Scheduler job"
  type        = string
  default     = "Asia/Kolkata"
}

# ── Monitoring ───────────────────────────────────────────────

variable "alert_email" {
  description = "Email address for monitoring alerts"
  type        = string
  default     = "vamsiganesh.k@aurogroup.com"
}

# ── Labels ───────────────────────────────────────────────────

variable "labels" {
  description = "Common labels applied to all resources"
  type        = map(string)
  default = {
    project     = "itsm"
    environment = "production"
    managed_by  = "terraform"
  }
}
