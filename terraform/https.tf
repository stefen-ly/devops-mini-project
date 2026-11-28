
# certificate config
resource "google_compute_managed_ssl_certificate" "workers" {
  name = "devops-workers-ssl"

  managed {
    domains = [
      "sonarqube.${var.domain_name}",
      "nexus.${var.domain_name}"
    ]
  }
}

# HTTPS Proxy
resource "google_compute_target_https_proxy" "workers" {
  name    = "devops-https-proxy"
  url_map = google_compute_url_map.workers.id

  ssl_certificates = [
    google_compute_managed_ssl_certificate.workers.id
  ]
}

# HTTPS forward port
resource "google_compute_global_forwarding_rule" "https" {
  name                  = "devops-https-forwarding-rule"
  ip_address            = google_compute_global_address.lb_ip.address
  target                = google_compute_target_https_proxy.workers.id
  port_range            = "443"
  ip_protocol           = "TCP"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  network_tier          = "PREMIUM"
}
