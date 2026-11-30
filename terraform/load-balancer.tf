locals {
  services = {
    sonarqube = 9000
    nexus = 8081
  }
}

# Static public IP
resource "google_compute_global_address" "lb_ip" {
  name = "devops-lb-ip"
}

# Routing through Traefik
resource "google_compute_url_map" "workers" {
  name = "devops-url-map"
  default_service = google_compute_backend_service.traefik.id
}

# HTTP proxy
resource "google_compute_target_http_proxy" "workers" {
  name = "devops-http-proxy"
  url_map = google_compute_url_map.workers.id
}

# Forward client requests
resource "google_compute_global_forwarding_rule" "workers" {
  name = "devops-forwarding-rule"
  load_balancing_scheme = "EXTERNAL_MANAGED"

  ip_protocol = "TCP"
  port_range = "80"
  network_tier = "PREMIUM"

  ip_address = google_compute_global_address.lb_ip.address
  target = google_compute_target_http_proxy.workers.id
}