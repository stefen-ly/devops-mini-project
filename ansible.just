p2_project := "onyx-zodiac-516007-k1"
p2_region := "asia-southeast1"
p2_zone := "asia-southeast1-b"
p2_domain := "kokoly.site"

p2-test: p2-vms p2-ping p2-syntax p2-docker p2-jenkins p2-sonarqube p2-nexus p2-health p2-ssl p2-https p2-traefik
    @echo "PASS: All Project II and Traefik integration checks passed."

p2-test-full: p2-test p2-renew
    @echo "PASS: Integration checks and certificate renewal simulation passed."

p2-vms:
    #!/usr/bin/env bash
    set -euo pipefail

    for vm in machine-01 machine-02 machine-03; do
        status=$(gcloud compute instances describe "$vm" --project="{{p2_project}}" --zone="{{p2_zone}}" --format='value(status)')
        printf '%s: %s\n' "$vm" "$status"

        if [[ "$status" != RUNNING ]]; then
            echo "FAIL: $vm is not RUNNING" >&2
            exit 1
        fi
    done

p2-ping:
    cd ansible && ansible all -m ping

p2-syntax:
    cd ansible && ansible-playbook site.yml --syntax-check
    cd ansible && ansible-playbook site.yml --list-hosts
    cd ansible && ansible-playbook site.yml --list-tags

p2-docker:
    cd ansible && ansible all -b -m command -a 'docker --version'
    cd ansible && ansible all -b -m command -a 'docker compose version'
    cd ansible && ansible all -m command -a 'systemctl is-active docker'

p2-jenkins:
    cd ansible && ansible jenkins -m command -a 'systemctl is-active jenkins'
    cd ansible && ansible jenkins -m command -a 'systemctl is-active nginx'
    cd ansible && ansible jenkins -b -m command -a 'nginx -t'
    cd ansible && ansible jenkins -m command -a 'systemctl is-enabled certbot.timer'
    cd ansible && ansible jenkins -m command -a 'systemctl is-active certbot.timer'
    cd ansible && ansible jenkins -b -m command -a 'certbot certificates'

p2-sonarqube:
    cd ansible && ansible sonarqube -b -m command -a 'docker compose --project-directory /opt/sonarqube ps'
    cd ansible && ansible sonarqube -b -m command -a 'docker exec sonarqube-db pg_isready -U sonar -d sonar'
    cd ansible && ansible sonarqube -m command -a 'sysctl vm.max_map_count fs.file-max'
    cd ansible && ansible sonarqube -m shell -a 'test "$(sysctl -n vm.max_map_count)" -ge 524288 && test "$(sysctl -n fs.file-max)" -ge 131072'
    cd ansible && ansible sonarqube -m command -a 'curl -fsS --max-time 15 http://10.10.0.20:9000/api/system/status'

p2-nexus:
    cd ansible && ansible nexus -b -m command -a 'docker compose --project-directory /opt/nexus ps'
    cd ansible && ansible nexus -m shell -a 'code=$(curl -fsS --max-time 15 -o /dev/null -w "%{http_code}" http://10.10.0.30:8081/service/rest/v1/status) && echo "Nexus HTTP $code" && test "$code" = 200'

p2-health:
    #!/usr/bin/env bash
    set -euo pipefail

    for service in sonarqube nexus; do
        gcloud compute backend-services get-health "devops-internal-${service}-backend" --project="{{p2_project}}" --region="{{p2_region}}" --format=json | python3 -c 'import json,sys; service=sys.argv[1]; rows=json.load(sys.stdin); actual={h["instance"].rsplit("/",1)[-1]:(h.get("healthState"),h.get("port")) for r in rows for h in r.get("status",{}).get("healthStatus",[])}; port=9000 if service=="sonarqube" else 8081; expected={"machine-02":("HEALTHY" if service=="sonarqube" else "UNHEALTHY",port),"machine-03":("HEALTHY" if service=="nexus" else "UNHEALTHY",port)}; print(service, actual); sys.exit(0 if actual==expected else "FAIL: expected "+str(expected))' "$service"
    done

    echo "PASS: Internal application backend health"

p2-traefik:
    #!/usr/bin/env bash
    set -euo pipefail

    echo "===== Traefik Backend Health ====="

    gcloud compute backend-services get-health devops-traefik-backend --project="{{p2_project}}" --global --format=json | python3 -c 'import json,sys; rows=json.load(sys.stdin); hosts=[h for r in rows for h in r.get("status",{}).get("healthStatus",[])]; print([(h["instance"].rsplit("/",1)[-1], h.get("healthState")) for h in hosts]); sys.exit(0 if len(hosts)==2 and all(h.get("healthState")=="HEALTHY" and h.get("port")==80 for h in hosts) else "FAIL: Expected two healthy Traefik instances")'

    echo "===== Traefik Public Routing ====="

    for service in sonarqube nexus; do
        url="https://${service}.{{p2_domain}}/ping"
        response=$(curl -fsS --max-time 15 "$url")

        if [[ "$response" != "OK" ]]; then
            echo "FAIL: $url did not reach Traefik" >&2
            exit 1
        fi

        echo "$url -> $response"
    done

    echo "PASS: Traefik backends and public routing"

p2-ssl:
    #!/usr/bin/env bash
    set -euo pipefail

    gcloud compute ssl-certificates describe devops-workers-ssl --project="{{p2_project}}" --global --format=json | python3 -c 'import json,sys; m=json.load(sys.stdin).get("managed",{}); domains=m.get("domainStatus",{}); print("Certificate:",m.get("status"),"Domains:",domains); sys.exit(0 if m.get("status")=="ACTIVE" and all(domains.get(s+"."+sys.argv[1])=="ACTIVE" for s in ("sonarqube","nexus")) else "FAIL: certificate or domain not ACTIVE")' "{{p2_domain}}"

p2-https:
    #!/usr/bin/env bash
    set -euo pipefail

    check_200() {
        local code

        code=$(curl -fsS --max-time 20 -o /dev/null -w '%{http_code}' "$1")

        printf '%s -> HTTP %s\n' "$1" "$code"

        test "$code" = 200
    }

    check_200 "https://jenkins.{{p2_domain}}/login"

    curl -fsS --max-time 20 "https://sonarqube.{{p2_domain}}/api/system/status" | python3 -c 'import json,sys; d=json.load(sys.stdin); print("SonarQube:",d); sys.exit(0 if d.get("status")=="UP" else 1)'

    check_200 "https://nexus.{{p2_domain}}/service/rest/v1/status"

p2-renew:
    cd ansible && ansible jenkins -b -m command -a 'certbot renew --dry-run'

p2-playbook:
    cd ansible && ansible-playbook site.yml -e @secrets/vault.yml --ask-vault-pass

p2-idempotency: p2-playbook
    @echo "Review PLAY RECAP: failed=0 and unreachable=0; ideally changed=0. APT cache refresh may report changed=1."

p2-plan:
    terraform -chdir=terraform fmt -check
    terraform -chdir=terraform validate
    terraform -chdir=terraform plan -detailed-exitcode

p2-help:
    @echo 'just p2-test         : Run all integration checks'
    @echo 'just p2-test-full    : Include certificate renewal simulation'
    @echo 'just p2-playbook     : Execute full Ansible configuration'
    @echo 'just p2-idempotency  : Re-run and review play recap'
    @echo 'just p2-plan         : Check Terraform formatting, validity and drift'
    @echo 'just p2-traefik      : Check Traefik health and public routing'
    @echo 'just p2-vms / p2-ping / p2-syntax / p2-docker'
    @echo 'just p2-jenkins / p2-sonarqube / p2-nexus'
    @echo 'just p2-health / p2-ssl / p2-https / p2-renew'

p2-apply-common:
    cd ansible && ansible-playbook playbooks/common.yml

p2-apply-docker:
    cd ansible && ansible-playbook playbooks/docker.yml

p2-apply-jenkins:
    cd ansible && ansible-playbook playbooks/jenkins.yml

p2-apply-sonarqube:
    cd ansible && ansible-playbook playbooks/sonarqube.yml -e @secrets/vault.yml --ask-vault-pass

p2-apply-nexus:
    cd ansible && ansible-playbook playbooks/nexus.yml

p2-validate:
    cd ansible && ansible-playbook site.yml --syntax-check
    cd ansible && ansible-playbook site.yml --list-hosts
    cd ansible && ansible-playbook site.yml --list-tags
    cd ansible && ansible-playbook site.yml --list-tasks
