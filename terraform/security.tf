# remote from local to all node server
resource "google_compute_firewall" "allow_ssh" {
  name    = "devops-allow-ssh"
  network = google_compute_network.devops_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = [var.admin_cidr]
  target_tags   = ["devops-server"]
}

# jenkin remote worker
resource "google_compute_firewall" "allow_controller_ssh" {
  name    = "devops-allow-controller-ssh"
  network = google_compute_network.devops_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_tags = ["jenkins"]
  target_tags = ["worker"]
}

# jenkin access sonarqube and nexus
resource "google_compute_firewall" "allow_worker_services" {
  name    = "devops-allow-worker-services"
  network = google_compute_network.devops_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["9000", "8081"]
  }

  source_tags = ["jenkins"]
  target_tags = ["worker"]
}

# administrator access jenkin web proxy
resource "google_compute_firewall" "allow_web" {
  name    = "devops-allow-web"
  network = google_compute_network.devops_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }

  source_ranges = [var.admin_cidr]
  target_tags   = ["jenkins"]
}

# google load balancer and check healthy
resource "google_compute_firewall" "allow_load_balancer" {
  name    = "devops-allow-load-balancer"
  network = google_compute_network.devops_vpc.name

  allow {
    protocol = "tcp"
    ports    = ["9000", "8081"]
  }

  source_ranges = [
    "35.191.0.0/16",
    "130.211.0.0/22"
  ]

  target_tags = ["worker"]
}