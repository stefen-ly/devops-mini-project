output "vm_details" {
  value = {
    for name, vm in google_compute_instance.servers :
    name => {
      role       = var.instances[name].role
      model      = var.instances[name].provisioning_model
      private_ip = vm.network_interface[0].network_ip
      public_ip  = vm.network_interface[0].access_config[0].nat_ip
    }
  }
}

output "jenkins_public_ip" {
  value = google_compute_instance.servers["machine-01"].network_interface[0].access_config[0].nat_ip
}

output "sonarqube_public_ip" {
  value = google_compute_instance.servers["machine-02"].network_interface[0].access_config[0].nat_ip
}

output "nexus_public_ip" {
  value = google_compute_instance.servers["machine-03"].network_interface[0].access_config[0].nat_ip
}

output "instance_group" {
  value = google_compute_instance_group.workers.name
}

output "load_balancer_ip" {
  value = google_compute_global_address.lb_ip.address
}

output "sonarqube_https_url" {
  description = "SonarQube HTTPS endpoint"
  value       = "https://sonarqube.${var.domain_name}"
}

output "nexus_https_url" {
  description = "Nexus HTTPS endpoint"
  value       = "https://nexus.${var.domain_name}"
}

output "ssl_certificate_name" {
  description = "Google-managed SSL certificate"
  value       = google_compute_managed_ssl_certificate.workers.name
}