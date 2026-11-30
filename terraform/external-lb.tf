# traefik load balancer health check

resource "google_compute_health_check" "traefik" {
  name = "devops-traefik-health-check"

  http_health_check {
    port = 80
    request_path = "/ping"
  }
}

# traefik backend service
resource "google_compute_backend_service" "traefik" {
  name = "devops-traefik-backend"
  protocol = "HTTP"
  port_name = "http"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  timeout_sec = 120

  health_checks = [
    google_compute_health_check.traefik.id
  ]

  backend {
    group = google_compute_region_instance_group_manager.traefik.instance_group
    balancing_mode = "UTILIZATION"
    max_utilization = 0.8
    capacity_scaler = 1.0
  }
}
