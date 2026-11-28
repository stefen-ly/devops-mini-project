# read public key (ssh)
locals {
  local_key = trimspace(file(pathexpand("~/.ssh/gcp-mini-project.pub")))

  controller_key = trimspace(file(pathexpand("~/.ssh/gcp-ansible-controller.pub")))
}

# create VM machince
resource "google_compute_instance" "servers" {
  for_each = var.instances

  name         = each.key
  machine_type = var.machine_type
  zone         = var.zone

  allow_stopping_for_update = true

  # network tag
  tags = concat(
    ["devops-server", each.value.role],
    each.value.role == "jenkins" ? [] : ["worker"]
  )

  # OS and disk
  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
      size  = each.value.disk_size
      type  = "pd-balanced"
    }

    auto_delete = true
  }

  # private and public IP
  network_interface {
    subnetwork = google_compute_subnetwork.devops_subnet.id
    network_ip = each.value.private_ip

    access_config {
      nat_ip = google_compute_address.static_ips[each.key].address
    }
  }

  # ssh access
  metadata = {
    enable-oslogin         = "FALSE"
    block-project-ssh-keys = "TRUE"

    ssh-keys = join("\n", concat(
      ["ubuntu:${local.local_key}"],
      each.value.role == "jenkins" ? [] : [
        "ubuntu:${local.controller_key}"
      ]
    ))
  }

  # ISO type
  scheduling {
    provisioning_model = each.value.provisioning_model

    preemptible         = each.value.provisioning_model == "SPOT"
    automatic_restart   = each.value.provisioning_model == "STANDARD"
    on_host_maintenance = each.value.provisioning_model == "SPOT" ? "TERMINATE" : "MIGRATE"

    instance_termination_action = each.value.provisioning_model == "SPOT" ? "STOP" : null
  }

  labels = {
    project     = "devops-mini-project"
    environment = "dev"
    managed_by  = "terraform"
    role        = each.value.role
    model       = lower(each.value.provisioning_model)
  }
}

# config jenkin for access to worker
resource "terraform_data" "controller_ssh" {
  triggers_replace = [
    google_compute_instance.servers["machine-01"].instance_id,
    sha256(local.controller_key)
  ]

  depends_on = [
    google_compute_firewall.allow_ssh
  ]

  provisioner "local-exec" {
    interpreter = ["/bin/bash", "-c"]

    environment = {
      JENKINS_IP = google_compute_instance.servers["machine-01"].network_interface[0].access_config[0].nat_ip
    }

    command = <<-EOT
      set -e

      for i in $(seq 1 30); do
        if ssh -i "$HOME/.ssh/gcp-mini-project" \
          -o IdentitiesOnly=yes \
          -o BatchMode=yes \
          -o StrictHostKeyChecking=accept-new \
          -o ConnectTimeout=5 \
          ubuntu@"$JENKINS_IP" \
          'set -e
           umask 077
           mkdir -p ~/.ssh
           chmod 700 ~/.ssh
           tmp=$(mktemp ~/.ssh/controller.XXXXXX)
           cat > "$tmp"
           test -s "$tmp"
           mv "$tmp" ~/.ssh/ansible-controller
           chmod 600 ~/.ssh/ansible-controller' \
          < "$HOME/.ssh/gcp-ansible-controller"; then

          echo "Controller SSH configured successfully"
          exit 0
        fi

        sleep 5
      done

      echo "Controller SSH setup failed"
      exit 1
    EOT
  }
}