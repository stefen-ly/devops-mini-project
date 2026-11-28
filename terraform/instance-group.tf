resource "google_compute_instance_group" "workers" {
  name = "devops-worker-group"
  zone = var.zone

  instances = [
    google_compute_instance.servers["machine-02"].self_link,
    google_compute_instance.servers["machine-03"].self_link
  ]

  named_port {
    name = "sonarqube"
    port = 9000
  }

  named_port {
    name = "nexus"
    port = 8081
  }
}