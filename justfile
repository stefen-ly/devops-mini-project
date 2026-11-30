# GCP config
project := "onyx-zodiac-516007-k1"
region := "asia-southeast1"
zone := "asia-southeast1-b"

machines := "machine-01 machine-02 machine-03"
mig := "devops-traefik-mig"

default:
    @just --list

# List all project machines
list:
    gcloud compute instances list --project={{project}} --filter="labels.project=devops-mini-project OR labels.project=devops-traefik"



# Start all machines
start vm="all":
    gcloud compute instances start {{if vm == "all" { machines } else { quote(vm) }}} --project={{project}} --zone={{zone}}
    @if [ {{quote(vm)}} = "all" ]; then \
        gcloud compute instance-groups managed resize {{mig}} --size=2 --project={{project}} --region={{region}} && \
        gcloud compute instance-groups managed wait-until {{mig}} --stable --project={{project}} --region={{region}} --timeout=900; \
    fi

# Stop all machines
stop vm="all":
    @if [ {{quote(vm)}} = "all" ]; then \
        gcloud compute instance-groups managed resize {{mig}} --size=0 --project={{project}} --region={{region}} && \
        gcloud compute instance-groups managed wait-until {{mig}} --stable --project={{project}} --region={{region}} --timeout=900; \
    fi
    gcloud compute instances stop {{if vm == "all" { machines } else { quote(vm) }}} --project={{project}} --zone={{zone}}

# Restart machines 1
restart vm="all":
    just stop {{quote(vm)}}
    just start {{quote(vm)}}

# Show machine status
status vm:
    gcloud compute instances describe {{quote(vm)}} --project={{project}} --zone={{zone}} --format="value(status)"

# Show IP addresses
ips:
    gcloud compute instances list --project={{project}} --filter="labels.project=devops-mini-project OR labels.project=devops-traefik" --format="table(name,zone,networkInterfaces[0].networkIP:label=PRIVATE_IP,networkInterfaces[0].accessConfigs[0].natIP:label=PUBLIC_IP,status)"

# SSH using current public IP
ssh vm:
    @ip="$(gcloud compute instances describe {{quote(vm)}} --project={{project}} --zone={{zone}} --format='get(networkInterfaces[0].accessConfigs[0].natIP)')" && test -n "$ip" && ssh -i ~/.ssh/gcp-mini-project ubuntu@"$ip"

# Show instance groups
group:
    @echo "===== Worker Instance Group ====="
    gcloud compute instance-groups unmanaged list-instances devops-worker-group --project={{project}} --zone={{zone}}
    @echo "===== Traefik Managed Instance Group ====="
    gcloud compute instance-groups managed list-instances {{mig}} --project={{project}} --region={{region}}

# Show firewall rules
firewall:
    gcloud compute firewall-rules list --project={{project}} --filter="network:devops-vpc"

# Show load balancers
lb:
    @echo "===== External Load Balancer ====="
    gcloud compute forwarding-rules list --project={{project}} --global
    @echo "===== Internal Load Balancer ====="
    gcloud compute forwarding-rules list --project={{project}} --regions={{region}}

# Check backend health
health:
    @echo "===== External Traefik Backend ====="
    gcloud compute backend-services get-health devops-traefik-backend --project={{project}} --global
    @echo "===== Internal SonarQube Backend ====="
    gcloud compute backend-services get-health devops-internal-sonarqube-backend --project={{project}} --region={{region}}
    @echo "===== Internal Nexus Backend ====="
    gcloud compute backend-services get-health devops-internal-nexus-backend --project={{project}} --region={{region}}

# Terraform commands
init:
    terraform -chdir=terraform init

fmt:
    terraform -chdir=terraform fmt

validate:
    terraform -chdir=terraform validate

plan:
    terraform -chdir=terraform plan -out=mini-project.tfplan

output:
    terraform -chdir=terraform output

# Show static IP addresses
static-ips:
    gcloud compute addresses list --project={{project}}

# Show current public IP
my-ip:
    curl -4 -fsS https://api.ipify.org
    @echo

# Update Terraform admin CIDR
update-ip:
    #!/usr/bin/env bash
    set -euo pipefail

    ip=$(curl -4 -fsS https://api.ipify.org)

    echo "Current Public IP: $ip"

    sed -i '' -E \
      "s/^([[:space:]]*admin_cidr[[:space:]]*=).*/\1 \"$ip\/32\"/" \
      terraform/terraform.tfvars

    terraform -chdir=terraform plan

# Check SSL certificate
ssl:
    gcloud compute ssl-certificates describe devops-workers-ssl --global --project={{project}} --format="yaml(name,managed.status,managed.domainStatus)"

# Check HTTPS proxy
https:
    gcloud compute target-https-proxies describe devops-https-proxy --global --project={{project}}

# Test both HTTP endpoints
test-http:
    curl -I --max-time 15 http://sonarqube.kokoly.site
    curl -I --max-time 15 http://nexus.kokoly.site

import 'ansible.just'