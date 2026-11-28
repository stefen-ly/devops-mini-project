variable "project_id" {
  type = string
}

variable "region" {
  type = string
}

variable "zone" {
  type = string
}

variable "admin_cidr" {
  type = string

  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "Use a valid public IPv4 address with /32."
  }
}

variable "domain_name" {
  type = string
}

variable "machine_type" {
  type    = string
  default = "e2-standard-2"
}

variable "instances" {
  type = map(object({
    role               = string
    private_ip         = string
    disk_size          = number
    provisioning_model = string
  }))
}