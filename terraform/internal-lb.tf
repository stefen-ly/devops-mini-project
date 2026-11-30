
resource "google_compute_subnetwork" "proxy_subnet" {
  name = "devops-proxy-subnet"
  region = var.region
  network = google_compute_network.devops_vpc.id
  ip_cidr_range = "10.10.10.0/23"

  purpose = "REGIONAL_MANAGED_PROXY"
  role = "ACTIVE"
}

# internal proxy rule

resource "google_compute_firewall" "allow_internal_proxy" {
  name = "devops-allow-internal-proxy"
  network = google_compute_network.devops_vpc.name
  direction = "INGRESS"

  source_ranges = [
    google_compute_subnetwork.proxy_subnet.ip_cidr_range
  ]

  target_tags = ["worker"]

  allow {
    protocol = "tcp"
    ports    = ["9000", "8081"]
  }
}

# internal static IP

resource "google_compute_address" "internal_lb" {
  name = "devops-internal-lb-ip"
  region = var.region
  address_type = "INTERNAL"
  subnetwork = google_compute_subnetwork.devops_subnet.id
}

# regional health check

resource "google_compute_region_health_check" "internal_apps" {
  for_each = local.services
  name = "devops-internal-${each.key}-health"
  region = var.region

  tcp_health_check {
    port = each.value
  }
}

# regional backend service

resource "google_compute_region_backend_service" "internal_apps" {
  for_each = local.services

  name = "devops-internal-${each.key}-backend"
  region = var.region
  protocol = "HTTP"
  load_balancing_scheme = "INTERNAL_MANAGED"
  port_name = each.key
  timeout_sec = 120

  health_checks = [
    google_compute_region_health_check.internal_apps[each.key].id
  ]

  backend {
    group = google_compute_instance_group.workers.id
    balancing_mode  = "UTILIZATION"
    max_utilization = 0.8
    capacity_scaler = 1.0
  }
}

# host-based rout

resource "google_compute_region_url_map" "internal" {
  name = "devops-internal-url-map"
  region = var.region

  default_service = google_compute_region_backend_service.internal_apps["sonarqube"].id

  host_rule {
    hosts = ["sonarqube.${var.domain_name}"]
    path_matcher = "sonarqube"
  }

  host_rule {
    hosts = ["nexus.${var.domain_name}"]
    path_matcher = "nexus"
  }

  path_matcher {
    name = "sonarqube"
    default_service = google_compute_region_backend_service.internal_apps["sonarqube"].id
  }

  path_matcher {
    name  = "nexus"
    default_service = google_compute_region_backend_service.internal_apps["nexus"].id
  }
}

# target HTTP proxy

resource "google_compute_region_target_http_proxy" "internal" {
  name = "devops-internal-http-proxy"
  region = var.region
  url_map = google_compute_region_url_map.internal.id
}

# internal forward rule

resource "google_compute_forwarding_rule" "internal" {
  name = "devops-internal-forwarding-rule"
  region = var.region

  load_balancing_scheme = "INTERNAL_MANAGED"
  ip_protocol = "TCP"
  port_range = "80"
  network_tier = "PREMIUM"

  network = google_compute_network.devops_vpc.id
  subnetwork = google_compute_subnetwork.devops_subnet.id
  ip_address = google_compute_address.internal_lb.address
  target = google_compute_region_target_http_proxy.internal.id

  depends_on = [
    google_compute_subnetwork.proxy_subnet,
    google_compute_firewall.allow_internal_proxy
  ]
}

# internal output load balancer

output "internal_lb_ip" {
  description = "Private IP of the internal application load balancer"
  value = google_compute_address.internal_lb.address
}
