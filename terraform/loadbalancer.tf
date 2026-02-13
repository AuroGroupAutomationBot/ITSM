# ─────────────────────────────────────────────────────────────
# Load Balancer — HTTPS with Google-Managed SSL Certificate
# ─────────────────────────────────────────────────────────────

# ── Static External IP ───────────────────────────────────────

resource "google_compute_global_address" "helpdesk_ip" {
  name        = "helpdesk-ip"
  description = "Static external IP for the ITSM load balancer"
}

# ── Google-Managed SSL Certificate ───────────────────────────

resource "google_compute_managed_ssl_certificate" "helpdesk_cert" {
  name = "helpdesk-ssl-cert"

  managed {
    domains = [var.domain]
  }
}

# ── Health Check ─────────────────────────────────────────────

resource "google_compute_health_check" "zammad" {
  name                = "zammad-health-check"
  check_interval_sec  = 10
  timeout_sec         = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port         = 8080
    request_path = "/api/v1/monitoring/health_check"
  }
}

# ── Instance Group ───────────────────────────────────────────

resource "google_compute_instance_group" "zammad" {
  name = "zammad-group"
  zone = var.zone

  instances = [
    google_compute_instance.zammad_app.id,
  ]

  named_port {
    name = "http"
    port = 8080
  }
}

# ── Backend Service ──────────────────────────────────────────

resource "google_compute_backend_service" "zammad" {
  name                  = "zammad-backend"
  protocol              = "HTTP"
  port_name             = "http"
  timeout_sec           = 300
  health_checks         = [google_compute_health_check.zammad.id]
  load_balancing_scheme = "EXTERNAL"

  backend {
    group = google_compute_instance_group.zammad.id
  }

  log_config {
    enable      = true
    sample_rate = 0.5
  }
}

# ── URL Map (HTTPS) ─────────────────────────────────────────

resource "google_compute_url_map" "zammad" {
  name            = "zammad-url-map"
  default_service = google_compute_backend_service.zammad.id
}

# ── HTTPS Target Proxy ──────────────────────────────────────

resource "google_compute_target_https_proxy" "zammad" {
  name             = "zammad-https-proxy"
  url_map          = google_compute_url_map.zammad.id
  ssl_certificates = [google_compute_managed_ssl_certificate.helpdesk_cert.id]
}

# ── HTTPS Forwarding Rule ───────────────────────────────────

resource "google_compute_global_forwarding_rule" "https" {
  name       = "zammad-https-rule"
  target     = google_compute_target_https_proxy.zammad.id
  port_range = "443"
  ip_address = google_compute_global_address.helpdesk_ip.address
}

# ── HTTP → HTTPS Redirect ───────────────────────────────────

resource "google_compute_url_map" "http_redirect" {
  name = "zammad-http-redirect"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  name    = "zammad-http-proxy"
  url_map = google_compute_url_map.http_redirect.id
}

resource "google_compute_global_forwarding_rule" "http" {
  name       = "zammad-http-rule"
  target     = google_compute_target_http_proxy.redirect.id
  port_range = "80"
  ip_address = google_compute_global_address.helpdesk_ip.address
}
