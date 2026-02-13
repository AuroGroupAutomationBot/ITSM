# ─────────────────────────────────────────────────────────────
# Outputs — Key Infrastructure Values
# ─────────────────────────────────────────────────────────────

output "load_balancer_ip" {
  description = "External IP address of the Cloud Load Balancer"
  value       = google_compute_global_address.helpdesk_ip.address
}

output "helpdesk_url" {
  description = "URL for the ITSM helpdesk"
  value       = "https://${var.domain}"
}

output "cloud_sql_private_ip" {
  description = "Private IP of the Cloud SQL PostgreSQL instance"
  value       = google_sql_database_instance.zammad_db.private_ip_address
}

output "cloud_sql_connection_name" {
  description = "Connection name for Cloud SQL instance"
  value       = google_sql_database_instance.zammad_db.connection_name
}

output "redis_host" {
  description = "Private IP of the Memorystore Redis instance"
  value       = google_redis_instance.zammad_redis.host
}

output "redis_port" {
  description = "Port of the Memorystore Redis instance"
  value       = google_redis_instance.zammad_redis.port
}

output "zammad_app_internal_ip" {
  description = "Internal IP of the Zammad application GCE instance"
  value       = google_compute_instance.zammad_app.network_interface[0].network_ip
}

output "elasticsearch_internal_ip" {
  description = "Internal IP of the Elasticsearch GCE instance"
  value       = google_compute_instance.elasticsearch.network_interface[0].network_ip
}

output "gcs_bucket" {
  description = "GCS bucket name for attachments and archives"
  value       = google_storage_bucket.itsm_storage.name
}

output "cloud_function_url" {
  description = "URL of the bi-monthly report Cloud Function"
  value       = google_cloudfunctions2_function.report_generator.service_config[0].uri
}

output "dns_name_servers" {
  description = "Cloud DNS name servers (delegate from your registrar)"
  value       = google_dns_managed_zone.aurogroup.name_servers
}

output "db_password_secret" {
  description = "Secret Manager secret ID for the database password"
  value       = google_secret_manager_secret.db_password.secret_id
}
