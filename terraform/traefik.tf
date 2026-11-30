# Allow google load balancer

resource "google_compute_firewall" "allow_traefik" {
  name = "devops-allow-traefik"
  network = google_compute_network.devops_vpc.name

  source_ranges = [
    "35.191.0.0/16",
    "130.211.0.0/22"
  ]

  target_tags = ["traefik"]

  allow {
    protocol = "tcp"
    ports = ["80"]
  }
}

# allow Jenkins test Traefik internal

resource "google_compute_firewall" "allow_traefik_test" {
  name = "devops-allow-traefik-test"
  network = google_compute_network.devops_vpc.name

  source_tags = ["jenkins"]
  target_tags = ["traefik"]

  allow {
    protocol = "tcp"
    ports = ["80"]
  }
}

# traefik instance template
resource "google_compute_instance_template" "traefik" {
  name_prefix = "devops-traefik-"
  machine_type = "e2-small"

  tags = ["traefik", "devops-server"]

  disk {
    source_image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
    disk_size_gb = 10
    disk_type = "pd-balanced"
    boot = true
    auto_delete = true
  }

  network_interface {
    subnetwork = google_compute_subnetwork.devops_subnet.id
  }

  metadata = {
    enable-oslogin = "FALSE"
    block-project-ssh-keys = "TRUE"
    ssh-keys = "ubuntu:${trimspace(file(pathexpand("~/.ssh/gcp-mini-project.pub")))}"
  }

  metadata_startup_script = templatefile(
    "${path.module}/../traefik/startup.sh.tftpl",
    {
      static_config  = filebase64("${path.module}/../traefik/traefik.yml")
      dynamic_config = filebase64("${path.module}/../traefik/dynamic.yml")
      compose_config = filebase64("${path.module}/../traefik/compose.yml")
    }
  )

  labels = {
    project = "devops-traefik"
    role = "traefik"
    managed_by = "terraform"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# health check

resource "google_compute_health_check" "traefik_autohealing" {
  name = "devops-traefik-autohealing"

  check_interval_sec  = 30
  timeout_sec = 5
  healthy_threshold   = 2
  unhealthy_threshold = 3

  http_health_check {
    port = 80
    request_path = "/ping"
  }
}

# regional manage instance group

resource "google_compute_region_instance_group_manager" "traefik" {
  name = "devops-traefik-mig"
  base_instance_name = "traefik"
  region = var.region

  distribution_policy_zones = [
    "${var.region}-a",
    "${var.region}-b"
  ]

  target_size = 2

  version {
    instance_template = google_compute_instance_template.traefik.self_link
  }

  named_port {
    name = "http"
    port = 80
  }

  auto_healing_policies {
    health_check = google_compute_health_check.traefik_autohealing.id
    initial_delay_sec = 600
  }

  depends_on = [
    google_compute_firewall.allow_traefik,
    google_compute_firewall.allow_traefik_test
  ]
}
