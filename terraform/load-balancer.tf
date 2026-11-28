locals {
  services = {
    sonarqube = 9000
    nexus     = 8081
  }
}

# static public IP
resource "google_compute_global_address" "lb_ip" {
  name = "devops-lb-ip"
}

# check healthy
resource "google_compute_health_check" "services" {
  for_each = local.services

  name = "devops-${each.key}-health-check"

  tcp_health_check {
    port = each.value
  }
}

# backend services
resource "google_compute_backend_service" "services" {
  for_each = local.services

  name                  = "devops-${each.key}-backend"
  protocol              = "HTTP"
  port_name             = each.key
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec           = 120

  health_checks = [
    google_compute_health_check.services[each.key].id
  ]

  backend {
    group           = google_compute_instance_group.workers.self_link
    balancing_mode  = "UTILIZATION"
    max_utilization = 0.8
    capacity_scaler = 1.0
  }
}

# routing
resource "google_compute_url_map" "workers" {
  name = "devops-url-map"

  default_service = google_compute_backend_service.services["sonarqube"].id

  host_rule {
    hosts        = ["sonarqube.${var.domain_name}"]
    path_matcher = "sonarqube"
  }

  path_matcher {
    name            = "sonarqube"
    default_service = google_compute_backend_service.services["sonarqube"].id
  }

  host_rule {
    hosts        = ["nexus.${var.domain_name}"]
    path_matcher = "nexus"
  }

  path_matcher {
    name            = "nexus"
    default_service = google_compute_backend_service.services["nexus"].id
  }
}

# HTTP proxy
resource "google_compute_target_http_proxy" "workers" {
  name    = "devops-http-proxy"
  url_map = google_compute_url_map.workers.id
}

# forward client requests
resource "google_compute_global_forwarding_rule" "workers" {
  name                  = "devops-forwarding-rule"
  load_balancing_scheme = "EXTERNAL_MANAGED"

  ip_protocol  = "TCP"
  port_range   = "80"
  network_tier = "PREMIUM"

  ip_address = google_compute_global_address.lb_ip.address
  target     = google_compute_target_http_proxy.workers.id
}