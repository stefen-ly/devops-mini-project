# cloud router
resource "google_compute_router" "nat" {
  name = "devops-router"
  region = var.region
  network = google_compute_network.devops_vpc.id
}

# shared external IP

resource "google_compute_address" "nat" {
  name = "devops-nat-ip"
  region = var.region
  address_type = "EXTERNAL"
}

# cloud NAT
resource "google_compute_router_nat" "traefik" {
  name = "devops-nat"
  router = google_compute_router.nat.name
  region = var.region

  nat_ip_allocate_option = "MANUAL_ONLY"
  nat_ips = [google_compute_address.nat.self_link]

  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name = google_compute_subnetwork.devops_subnet.id
    source_ip_ranges_to_nat = ["PRIMARY_IP_RANGE"]
  }
}
