resource "google_compute_address" "static_ips" {
  for_each = var.instances

  name         = "${each.value.role}-static-ip"
  region       = var.region
  address_type = "EXTERNAL"
  network_tier = "PREMIUM"
}
