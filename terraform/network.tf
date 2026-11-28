resource "google_compute_network" "devops_vpc" {
  name                    = "devops-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "devops_subnet" {
  name          = "devops-subnet"
  region        = var.region
  ip_cidr_range = "10.10.0.0/24"

  network = google_compute_network.devops_vpc.id
}