# ─────────────────────────────────────────────────────────────
# DNS — Cloud DNS Zone & Records
# ─────────────────────────────────────────────────────────────

resource "google_dns_managed_zone" "aurogroup" {
  name        = var.dns_zone_name
  dns_name    = var.dns_domain
  description = "DNS zone for Auro Group services"
}

resource "google_dns_record_set" "helpdesk_a" {
  name         = "${var.domain}."
  type         = "A"
  ttl          = 300
  managed_zone = google_dns_managed_zone.aurogroup.name

  rrdatas = [google_compute_global_address.helpdesk_ip.address]
}
